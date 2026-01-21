;; title: TournamentVault
;; version: 1.0.0
;; summary: Competitive gaming protocol for synthetic instruments
;; description: Issues synthetic instruments pegged to professional play revenue,
;;              spectator platform growth, and tournament economy capitalization metrics

;; ============================================
;; TRAITS
;; ============================================

;; ============================================
;; TOKEN DEFINITIONS
;; ============================================

;; Synthetic token representing tournament economy shares
(define-fungible-token tournament-share)

;; NFT for tournament participation rights
(define-non-fungible-token tournament-position uint)

;; ============================================
;; CONSTANTS
;; ============================================

;; Error codes
(define-constant ERR-NOT-AUTHORIZED (err u100))
(define-constant ERR-INVALID-AMOUNT (err u101))
(define-constant ERR-INSUFFICIENT-BALANCE (err u102))
(define-constant ERR-TOURNAMENT-NOT-FOUND (err u103))
(define-constant ERR-TOURNAMENT-CLOSED (err u104))
(define-constant ERR-POSITION-NOT-FOUND (err u105))
(define-constant ERR-ALREADY-CLAIMED (err u106))
(define-constant ERR-INVALID-METRIC (err u107))
(define-constant ERR-ORACLE-NOT-SET (err u108))
(define-constant ERR-COOLDOWN-ACTIVE (err u109))
(define-constant ERR-MAX-POSITIONS-REACHED (err u110))

;; Protocol constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant PROTOCOL-FEE-BPS u250) ;; 2.5% fee
(define-constant MAX-POSITIONS-PER-TOURNAMENT u1000)
(define-constant MIN-DEPOSIT u1000000) ;; 1 STX minimum (in microSTX)
(define-constant COOLDOWN-PERIOD u144) ;; ~24 hours in blocks

;; Metric types
(define-constant METRIC-REVENUE u1)
(define-constant METRIC-SPECTATOR-GROWTH u2)
(define-constant METRIC-MARKET-CAP u3)

;; ============================================
;; DATA VARIABLES
;; ============================================

;; Global state
(define-data-var total-vault-deposits uint u0)
(define-data-var total-tournaments uint u0)
(define-data-var total-positions uint u0)
(define-data-var protocol-treasury uint u0)
(define-data-var oracle-address (optional principal) none)
(define-data-var protocol-paused bool false)

;; ============================================
;; DATA MAPS
;; ============================================

;; Tournament registry
(define-map tournaments
    uint ;; tournament-id
    {
        name: (string-ascii 64),
        creator: principal,
        total-pool: uint,
        metric-type: uint,
        base-metric-value: uint,
        current-metric-value: uint,
        start-block: uint,
        end-block: uint,
        is-active: bool,
        is-settled: bool,
        position-count: uint
    }
)

;; User positions in tournaments
(define-map positions
    uint ;; position-id (NFT token-id)
    {
        owner: principal,
        tournament-id: uint,
        deposit-amount: uint,
        shares-minted: uint,
        entry-metric-value: uint,
        entry-block: uint,
        is-claimed: bool
    }
)

;; User's positions per tournament
(define-map user-tournament-positions
    { user: principal, tournament-id: uint }
    { position-ids: (list 10 uint), total-deposited: uint }
)

;; User cooldowns for withdrawals
(define-map user-cooldowns
    principal
    uint ;; block height when cooldown started
)

;; Oracle price feeds for metrics
(define-map metric-feeds
    { tournament-id: uint, metric-type: uint }
    { value: uint, last-updated: uint }
)

;; Authorized operators
(define-map authorized-operators
    principal
    bool
)

;; ============================================
;; PRIVATE FUNCTIONS
;; ============================================

;; Check if caller is contract owner
(define-private (is-contract-owner)
    (is-eq tx-sender CONTRACT-OWNER)
)

;; Check if caller is authorized operator
(define-private (is-authorized)
    (or (is-contract-owner)
        (default-to false (map-get? authorized-operators tx-sender)))
)

;; Calculate protocol fee
(define-private (calculate-fee (amount uint))
    (/ (* amount PROTOCOL-FEE-BPS) u10000)
)

;; Calculate shares based on deposit and current metric
(define-private (calculate-shares (deposit uint) (metric-value uint))
    (if (is-eq metric-value u0)
        deposit
        (/ (* deposit u1000000) metric-value)
    )
)

;; Calculate payout based on metric performance
(define-private (calculate-payout (shares uint) (entry-metric uint) (exit-metric uint))
    (let (
        (performance-ratio (if (is-eq entry-metric u0)
            u1000000
            (/ (* exit-metric u1000000) entry-metric)))
    )
        (/ (* shares performance-ratio) u1000000)
    )
)

;; ============================================
;; PUBLIC FUNCTIONS
;; ============================================

;; Create a new tournament
(define-public (create-tournament
    (name (string-ascii 64))
    (metric-type uint)
    (base-metric-value uint)
    (duration-blocks uint))
    (let (
        (tournament-id (+ (var-get total-tournaments) u1))
        (start-block stacks-block-height)
        (end-block (+ stacks-block-height duration-blocks))
    )
        ;; Validate inputs
        (asserts! (or (is-eq metric-type METRIC-REVENUE)
                      (is-eq metric-type METRIC-SPECTATOR-GROWTH)
                      (is-eq metric-type METRIC-MARKET-CAP))
                  ERR-INVALID-METRIC)
        (asserts! (> base-metric-value u0) ERR-INVALID-AMOUNT)
        (asserts! (not (var-get protocol-paused)) ERR-NOT-AUTHORIZED)

        ;; Create tournament
        (map-set tournaments tournament-id {
            name: name,
            creator: tx-sender,
            total-pool: u0,
            metric-type: metric-type,
            base-metric-value: base-metric-value,
            current-metric-value: base-metric-value,
            start-block: start-block,
            end-block: end-block,
            is-active: true,
            is-settled: false,
            position-count: u0
        })

        ;; Update counter
        (var-set total-tournaments tournament-id)

        (ok tournament-id)
    )
)

;; Deposit STX and mint synthetic position
(define-public (deposit-to-tournament (tournament-id uint) (amount uint))
    (let (
        (tournament (unwrap! (map-get? tournaments tournament-id) ERR-TOURNAMENT-NOT-FOUND))
        (fee (calculate-fee amount))
        (net-amount (- amount fee))
        (position-id (+ (var-get total-positions) u1))
        (shares (calculate-shares net-amount (get current-metric-value tournament)))
        (user-positions (default-to
            { position-ids: (list), total-deposited: u0 }
            (map-get? user-tournament-positions { user: tx-sender, tournament-id: tournament-id })))
    )
        ;; Validations
        (asserts! (get is-active tournament) ERR-TOURNAMENT-CLOSED)
        (asserts! (not (get is-settled tournament)) ERR-TOURNAMENT-CLOSED)
        (asserts! (>= amount MIN-DEPOSIT) ERR-INVALID-AMOUNT)
        (asserts! (< (get position-count tournament) MAX-POSITIONS-PER-TOURNAMENT) ERR-MAX-POSITIONS-REACHED)
        (asserts! (not (var-get protocol-paused)) ERR-NOT-AUTHORIZED)
        (asserts! (<= stacks-block-height (get end-block tournament)) ERR-TOURNAMENT-CLOSED)

        ;; Transfer STX to contract
        (try! (stx-transfer? amount tx-sender (as-contract tx-sender)))

        ;; Update treasury with fee
        (var-set protocol-treasury (+ (var-get protocol-treasury) fee))

        ;; Mint NFT position
        (try! (nft-mint? tournament-position position-id tx-sender))

        ;; Mint synthetic shares
        (try! (ft-mint? tournament-share shares tx-sender))

        ;; Record position
        (map-set positions position-id {
            owner: tx-sender,
            tournament-id: tournament-id,
            deposit-amount: net-amount,
            shares-minted: shares,
            entry-metric-value: (get current-metric-value tournament),
            entry-block: stacks-block-height,
            is-claimed: false
        })

        ;; Update user positions
        (map-set user-tournament-positions
            { user: tx-sender, tournament-id: tournament-id }
            {
                position-ids: (unwrap! (as-max-len? (append (get position-ids user-positions) position-id) u10) ERR-MAX-POSITIONS-REACHED),
                total-deposited: (+ (get total-deposited user-positions) net-amount)
            })

        ;; Update tournament pool
        (map-set tournaments tournament-id (merge tournament {
            total-pool: (+ (get total-pool tournament) net-amount),
            position-count: (+ (get position-count tournament) u1)
        }))

        ;; Update globals
        (var-set total-positions position-id)
        (var-set total-vault-deposits (+ (var-get total-vault-deposits) net-amount))

        (ok { position-id: position-id, shares: shares })
    )
)

;; Claim returns after tournament ends
(define-public (claim-position (position-id uint))
    (let (
        (position (unwrap! (map-get? positions position-id) ERR-POSITION-NOT-FOUND))
        (tournament (unwrap! (map-get? tournaments (get tournament-id position)) ERR-TOURNAMENT-NOT-FOUND))
        (payout (calculate-payout
            (get shares-minted position)
            (get entry-metric-value position)
            (get current-metric-value tournament)))
    )
        ;; Validations
        (asserts! (is-eq (get owner position) tx-sender) ERR-NOT-AUTHORIZED)
        (asserts! (not (get is-claimed position)) ERR-ALREADY-CLAIMED)
        (asserts! (or (get is-settled tournament)
                      (> stacks-block-height (get end-block tournament))) ERR-TOURNAMENT-CLOSED)

        ;; Burn synthetic shares
        (try! (ft-burn? tournament-share (get shares-minted position) tx-sender))

        ;; Transfer payout
        (try! (as-contract (stx-transfer? payout tx-sender (get owner position))))

        ;; Mark position as claimed
        (map-set positions position-id (merge position { is-claimed: true }))

        ;; Update vault deposits
        (var-set total-vault-deposits (- (var-get total-vault-deposits) (get deposit-amount position)))

        (ok { payout: payout, shares-burned: (get shares-minted position) })
    )
)

;; Update metric value (oracle only)
(define-public (update-metric (tournament-id uint) (new-value uint))
    (let (
        (tournament (unwrap! (map-get? tournaments tournament-id) ERR-TOURNAMENT-NOT-FOUND))
        (oracle (unwrap! (var-get oracle-address) ERR-ORACLE-NOT-SET))
    )
        ;; Only oracle can update
        (asserts! (is-eq tx-sender oracle) ERR-NOT-AUTHORIZED)
        (asserts! (get is-active tournament) ERR-TOURNAMENT-CLOSED)
        (asserts! (> new-value u0) ERR-INVALID-AMOUNT)

        ;; Update metric feed
        (map-set metric-feeds
            { tournament-id: tournament-id, metric-type: (get metric-type tournament) }
            { value: new-value, last-updated: stacks-block-height })

        ;; Update tournament metric
        (map-set tournaments tournament-id (merge tournament {
            current-metric-value: new-value
        }))

        (ok new-value)
    )
)

;; Settle tournament (finalize and allow claims)
(define-public (settle-tournament (tournament-id uint))
    (let (
        (tournament (unwrap! (map-get? tournaments tournament-id) ERR-TOURNAMENT-NOT-FOUND))
    )
        ;; Only creator or authorized can settle
        (asserts! (or (is-eq tx-sender (get creator tournament)) (is-authorized)) ERR-NOT-AUTHORIZED)
        (asserts! (>= stacks-block-height (get end-block tournament)) ERR-TOURNAMENT-CLOSED)
        (asserts! (not (get is-settled tournament)) ERR-ALREADY-CLAIMED)

        ;; Mark as settled
        (map-set tournaments tournament-id (merge tournament {
            is-active: false,
            is-settled: true
        }))

        (ok true)
    )
)

;; Transfer synthetic shares
(define-public (transfer-shares (amount uint) (recipient principal))
    (begin
        (asserts! (> amount u0) ERR-INVALID-AMOUNT)
        (asserts! (not (var-get protocol-paused)) ERR-NOT-AUTHORIZED)
        (try! (ft-transfer? tournament-share amount tx-sender recipient))
        (ok true)
    )
)

;; Transfer position NFT
(define-public (transfer-position (position-id uint) (recipient principal))
    (let (
        (position (unwrap! (map-get? positions position-id) ERR-POSITION-NOT-FOUND))
    )
        (asserts! (is-eq (get owner position) tx-sender) ERR-NOT-AUTHORIZED)
        (asserts! (not (get is-claimed position)) ERR-ALREADY-CLAIMED)
        (asserts! (not (var-get protocol-paused)) ERR-NOT-AUTHORIZED)

        ;; Transfer NFT
        (try! (nft-transfer? tournament-position position-id tx-sender recipient))

        ;; Update position owner
        (map-set positions position-id (merge position { owner: recipient }))

        (ok true)
    )
)

;; ============================================
;; ADMIN FUNCTIONS
;; ============================================

;; Set oracle address
(define-public (set-oracle (oracle principal))
    (begin
        (asserts! (is-contract-owner) ERR-NOT-AUTHORIZED)
        (var-set oracle-address (some oracle))
        (ok true)
    )
)

;; Add authorized operator
(define-public (add-operator (operator principal))
    (begin
        (asserts! (is-contract-owner) ERR-NOT-AUTHORIZED)
        (map-set authorized-operators operator true)
        (ok true)
    )
)

;; Remove authorized operator
(define-public (remove-operator (operator principal))
    (begin
        (asserts! (is-contract-owner) ERR-NOT-AUTHORIZED)
        (map-delete authorized-operators operator)
        (ok true)
    )
)

;; Pause/unpause protocol
(define-public (set-protocol-paused (paused bool))
    (begin
        (asserts! (is-contract-owner) ERR-NOT-AUTHORIZED)
        (var-set protocol-paused paused)
        (ok true)
    )
)

;; Withdraw protocol fees
(define-public (withdraw-treasury (amount uint) (recipient principal))
    (begin
        (asserts! (is-contract-owner) ERR-NOT-AUTHORIZED)
        (asserts! (<= amount (var-get protocol-treasury)) ERR-INSUFFICIENT-BALANCE)
        (try! (as-contract (stx-transfer? amount tx-sender recipient)))
        (var-set protocol-treasury (- (var-get protocol-treasury) amount))
        (ok amount)
    )
)

;; Emergency close tournament
(define-public (emergency-close-tournament (tournament-id uint))
    (let (
        (tournament (unwrap! (map-get? tournaments tournament-id) ERR-TOURNAMENT-NOT-FOUND))
    )
        (asserts! (is-contract-owner) ERR-NOT-AUTHORIZED)
        (map-set tournaments tournament-id (merge tournament {
            is-active: false
        }))
        (ok true)
    )
)

;; ============================================
;; READ-ONLY FUNCTIONS
;; ============================================

;; Get tournament details
(define-read-only (get-tournament (tournament-id uint))
    (map-get? tournaments tournament-id)
)

;; Get position details
(define-read-only (get-position (position-id uint))
    (map-get? positions position-id)
)

;; Get user positions for a tournament
(define-read-only (get-user-tournament-positions (user principal) (tournament-id uint))
    (map-get? user-tournament-positions { user: user, tournament-id: tournament-id })
)

;; Get metric feed
(define-read-only (get-metric-feed (tournament-id uint) (metric-type uint))
    (map-get? metric-feeds { tournament-id: tournament-id, metric-type: metric-type })
)

;; Get total vault deposits
(define-read-only (get-total-deposits)
    (var-get total-vault-deposits)
)

;; Get total tournaments
(define-read-only (get-total-tournaments)
    (var-get total-tournaments)
)

;; Get protocol treasury balance
(define-read-only (get-treasury-balance)
    (var-get protocol-treasury)
)

;; Check if protocol is paused
(define-read-only (is-protocol-paused)
    (var-get protocol-paused)
)

;; Get oracle address
(define-read-only (get-oracle)
    (var-get oracle-address)
)

;; Calculate estimated payout for a position
(define-read-only (estimate-payout (position-id uint))
    (let (
        (position (map-get? positions position-id))
    )
        (match position
            pos (let (
                (tournament (map-get? tournaments (get tournament-id pos)))
            )
                (match tournament
                    tour (ok (calculate-payout
                        (get shares-minted pos)
                        (get entry-metric-value pos)
                        (get current-metric-value tour)))
                    ERR-TOURNAMENT-NOT-FOUND
                )
            )
            ERR-POSITION-NOT-FOUND
        )
    )
)

;; Get share balance
(define-read-only (get-share-balance (account principal))
    (ft-get-balance tournament-share account)
)

;; Get position owner
(define-read-only (get-position-owner (position-id uint))
    (nft-get-owner? tournament-position position-id)
)

;; Check if operator is authorized
(define-read-only (is-operator-authorized (operator principal))
    (default-to false (map-get? authorized-operators operator))
)

;; Get tournament performance (current vs base metric)
(define-read-only (get-tournament-performance (tournament-id uint))
    (let (
        (tournament (map-get? tournaments tournament-id))
    )
        (match tournament
            tour (ok {
                base-metric: (get base-metric-value tour),
                current-metric: (get current-metric-value tour),
                performance-bps: (/ (* (get current-metric-value tour) u10000)
                                    (get base-metric-value tour))
            })
            ERR-TOURNAMENT-NOT-FOUND
        )
    )
)
