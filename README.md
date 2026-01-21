# TournamentVault

A competitive gaming protocol built on the Stacks blockchain for issuing synthetic instruments pegged to professional play revenue, spectator platform growth, and tournament economy capitalization metrics.

## Overview

TournamentVault enables participants to gain synthetic exposure to the performance metrics of competitive gaming tournaments. Users can deposit STX into tournament pools and receive tokenized positions that track key esports economy indicators. The protocol mints both fungible synthetic shares and non-fungible position tokens to represent user stakes.

## Features

### Synthetic Instrument Issuance
- Mint fungible `tournament-share` tokens representing proportional tournament economy exposure
- Issue non-fungible `tournament-position` NFTs as proof of participation and claim rights
- Automatic share calculation based on deposit amount and current metric values

### Multi-Metric Tournament Tracking
- **Revenue Metrics** - Track professional play revenue streams
- **Spectator Growth** - Monitor spectator platform expansion
- **Market Capitalization** - Follow tournament economy capitalization

### Position Management
- Deposit STX to enter tournament pools with automatic fee deduction
- Transfer positions and shares between participants
- Claim returns after tournament settlement based on metric performance

### Oracle-Driven Price Feeds
- Configurable oracle address for metric updates
- Real-time metric value tracking per tournament
- Performance-based payout calculations

### Administrative Controls
- Protocol pause functionality for emergency situations
- Authorized operator system for delegated management
- Treasury withdrawal for protocol fee collection
- Emergency tournament closure capability

## Technical Specifications

| Parameter | Value |
|-----------|-------|
| Blockchain | Stacks |
| Language | Clarity 3 |
| Protocol Fee | 2.5% (250 BPS) |
| Minimum Deposit | 1 STX (1,000,000 microSTX) |
| Max Positions per Tournament | 1,000 |
| Cooldown Period | 144 blocks (~24 hours) |

### Token Standards
- **Fungible Token**: `tournament-share` - Represents synthetic exposure to tournament metrics
- **Non-Fungible Token**: `tournament-position` - Unique position identifier with claim rights

### Error Codes

| Code | Constant | Description |
|------|----------|-------------|
| u100 | ERR-NOT-AUTHORIZED | Caller lacks required permissions |
| u101 | ERR-INVALID-AMOUNT | Invalid deposit or withdrawal amount |
| u102 | ERR-INSUFFICIENT-BALANCE | Insufficient balance for operation |
| u103 | ERR-TOURNAMENT-NOT-FOUND | Tournament ID does not exist |
| u104 | ERR-TOURNAMENT-CLOSED | Tournament is closed or inactive |
| u105 | ERR-POSITION-NOT-FOUND | Position ID does not exist |
| u106 | ERR-ALREADY-CLAIMED | Position already claimed |
| u107 | ERR-INVALID-METRIC | Invalid metric type specified |
| u108 | ERR-ORACLE-NOT-SET | Oracle address not configured |
| u109 | ERR-COOLDOWN-ACTIVE | Withdrawal cooldown in effect |
| u110 | ERR-MAX-POSITIONS-REACHED | Tournament position limit exceeded |

## Installation

### Prerequisites
- [Clarinet](https://github.com/hirosystems/clarinet) (latest version)
- [Stacks CLI](https://docs.stacks.co/references/stacks-cli) (optional, for deployment)

### Setup

1. Clone the repository:
```bash
git clone https://github.com/your-org/TournamentVault.git
cd TournamentVault
```

2. Navigate to the contract directory:
```bash
cd TournamentVault_contract
```

3. Install dependencies and validate:
```bash
clarinet check
```

4. Run tests:
```bash
clarinet test
```

5. Start local development console:
```bash
clarinet console
```

## Usage Examples

### Creating a Tournament

```clarity
;; Create a tournament tracking revenue metrics for 1000 blocks
(contract-call? .TournamentVault create-tournament
    "World Championship 2024"  ;; name
    u1                         ;; metric-type (METRIC-REVENUE)
    u1000000                   ;; base-metric-value
    u1000                      ;; duration-blocks
)
;; Returns: (ok u1) - tournament-id
```

### Depositing to a Tournament

```clarity
;; Deposit 10 STX to tournament #1
(contract-call? .TournamentVault deposit-to-tournament
    u1           ;; tournament-id
    u10000000    ;; amount (10 STX in microSTX)
)
;; Returns: (ok { position-id: u1, shares: u... })
```

### Claiming Returns

```clarity
;; Claim position after tournament settlement
(contract-call? .TournamentVault claim-position u1)
;; Returns: (ok { payout: u..., shares-burned: u... })
```

### Transferring Positions

```clarity
;; Transfer shares to another user
(contract-call? .TournamentVault transfer-shares
    u500000                                    ;; amount
    'SP2J6ZY48GV1EZ5V2V5RB9MP66SW86PYKKNRV9EJ7  ;; recipient
)

;; Transfer position NFT
(contract-call? .TournamentVault transfer-position
    u1                                          ;; position-id
    'SP2J6ZY48GV1EZ5V2V5RB9MP66SW86PYKKNRV9EJ7  ;; recipient
)
```

### Reading Tournament Data

```clarity
;; Get tournament details
(contract-call? .TournamentVault get-tournament u1)

;; Get position details
(contract-call? .TournamentVault get-position u1)

;; Estimate payout for a position
(contract-call? .TournamentVault estimate-payout u1)

;; Get tournament performance metrics
(contract-call? .TournamentVault get-tournament-performance u1)
```

## Contract Functions Documentation

### Public Functions

#### `create-tournament`
Creates a new tournament with specified parameters.

```clarity
(create-tournament
    (name (string-ascii 64))
    (metric-type uint)
    (base-metric-value uint)
    (duration-blocks uint)
) -> (response uint uint)
```

**Parameters:**
- `name`: Tournament name (max 64 ASCII characters)
- `metric-type`: Metric type (1=Revenue, 2=Spectator Growth, 3=Market Cap)
- `base-metric-value`: Starting metric value for performance calculations
- `duration-blocks`: Tournament duration in Stacks blocks

---

#### `deposit-to-tournament`
Deposits STX into a tournament and mints position tokens.

```clarity
(deposit-to-tournament
    (tournament-id uint)
    (amount uint)
) -> (response { position-id: uint, shares: uint } uint)
```

**Parameters:**
- `tournament-id`: Target tournament ID
- `amount`: Deposit amount in microSTX (minimum 1 STX)

---

#### `claim-position`
Claims returns after tournament ends or is settled.

```clarity
(claim-position (position-id uint)) -> (response { payout: uint, shares-burned: uint } uint)
```

---

#### `update-metric`
Updates tournament metric value (oracle-only function).

```clarity
(update-metric
    (tournament-id uint)
    (new-value uint)
) -> (response uint uint)
```

---

#### `settle-tournament`
Settles a tournament after its end block, enabling claims.

```clarity
(settle-tournament (tournament-id uint)) -> (response bool uint)
```

---

#### `transfer-shares`
Transfers fungible tournament shares to another address.

```clarity
(transfer-shares
    (amount uint)
    (recipient principal)
) -> (response bool uint)
```

---

#### `transfer-position`
Transfers a position NFT to another address.

```clarity
(transfer-position
    (position-id uint)
    (recipient principal)
) -> (response bool uint)
```

### Administrative Functions

| Function | Description | Access |
|----------|-------------|--------|
| `set-oracle` | Configure oracle address for metric updates | Owner only |
| `add-operator` | Add authorized operator | Owner only |
| `remove-operator` | Remove authorized operator | Owner only |
| `set-protocol-paused` | Pause/unpause protocol operations | Owner only |
| `withdraw-treasury` | Withdraw accumulated protocol fees | Owner only |
| `emergency-close-tournament` | Emergency close a tournament | Owner only |

### Read-Only Functions

| Function | Description | Returns |
|----------|-------------|---------|
| `get-tournament` | Get tournament details | Tournament data or none |
| `get-position` | Get position details | Position data or none |
| `get-user-tournament-positions` | Get user's positions in a tournament | Position list or none |
| `get-metric-feed` | Get metric feed data | Feed data or none |
| `get-total-deposits` | Get total vault deposits | uint |
| `get-total-tournaments` | Get total tournament count | uint |
| `get-treasury-balance` | Get protocol treasury balance | uint |
| `is-protocol-paused` | Check if protocol is paused | bool |
| `get-oracle` | Get configured oracle address | optional principal |
| `estimate-payout` | Estimate payout for a position | response uint |
| `get-share-balance` | Get share balance for account | uint |
| `get-position-owner` | Get position NFT owner | optional principal |
| `is-operator-authorized` | Check operator authorization | bool |
| `get-tournament-performance` | Get tournament performance metrics | response with metrics |

## Deployment Guide

### Testnet Deployment

1. Configure testnet settings in `settings/Testnet.toml`

2. Deploy using Clarinet:
```bash
clarinet deployments generate --testnet
clarinet deployments apply -p deployments/default.testnet-plan.yaml
```

### Mainnet Deployment

1. Configure mainnet settings in `settings/Mainnet.toml`

2. Generate deployment plan:
```bash
clarinet deployments generate --mainnet
```

3. Review the deployment plan carefully

4. Apply deployment:
```bash
clarinet deployments apply -p deployments/default.mainnet-plan.yaml
```

### Post-Deployment Setup

After deployment, the contract owner should:

1. **Set Oracle Address**: Configure the trusted oracle for metric updates
```clarity
(contract-call? .TournamentVault set-oracle 'SP...)
```

2. **Add Operators** (optional): Add authorized operators for tournament management
```clarity
(contract-call? .TournamentVault add-operator 'SP...)
```

3. **Verify Configuration**: Check all settings are correct
```clarity
(contract-call? .TournamentVault get-oracle)
(contract-call? .TournamentVault is-protocol-paused)
```

## Security Notes

### Access Control
- The contract owner is set at deployment time and cannot be changed
- Only the contract owner can configure the oracle, manage operators, and withdraw treasury funds
- Operators have limited permissions for tournament settlement

### Oracle Security
- Metric updates are restricted to the configured oracle address only
- Ensure the oracle address is a trusted, secure contract or multisig
- Consider implementing additional oracle validation mechanisms for production

### Position Safety
- Positions can only be claimed by their owners
- Each position can only be claimed once (protected by `is-claimed` flag)
- Protocol pause functionality exists for emergency situations

### Financial Considerations
- 2.5% protocol fee is deducted from deposits
- Minimum deposit of 1 STX prevents dust attacks
- Maximum 1,000 positions per tournament limits gas costs

### Recommended Practices
- Conduct thorough testing on testnet before mainnet deployment
- Consider a security audit before handling significant value
- Implement monitoring for unusual activity patterns
- Use multisig for contract owner and oracle addresses in production
- Document and communicate the oracle update schedule to users

## Project Structure

```
TournamentVault/
├── README.md
└── TournamentVault_contract/
    ├── Clarinet.toml
    ├── contracts/
    │   └── TournamentVault.clar
    └── settings/
        ├── Devnet.toml
        ├── Testnet.toml
        └── Mainnet.toml
```

## License

This project is provided as-is. Review the code and conduct appropriate audits before use in production environments.
