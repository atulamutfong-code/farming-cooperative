
A decentralized profit-sharing system enabling community members to stake tokens into communal farms and receive proportional rewards based on farm performance and their stake weight.

## Overview

This smart contract implements a tokenized farming cooperative where members pool resources into shared agricultural ventures. Participants stake tokens to join farms, contribute to collective operations, and receive profit distributions proportional to their stake and duration of participation.

## Core Mechanics

### Farm Creation
- Cooperative administrators establish new farm pools
- Each farm has configurable parameters: minimum stake, profit rate, duration
- Farms track total staked amounts and participant contributions

### Member Staking
- Members commit tokens to specific farms
- Stake amounts are locked for the farm cycle duration
- Early withdrawal incurs penalties that redistribute to remaining members

### Profit Distribution
- Farm yields generate distributable profits
- Rewards calculated based on stake weight and time-locked duration
- Members claim accumulated profits at any time
- Unclaimed rewards continue accruing until withdrawal

### Governance Rights
- Stake weight determines voting power in farm decisions
- Members propose and vote on farm management changes
- Quorum requirements ensure democratic participation

## Key Features

- **Multi-Farm Support**: Multiple concurrent farm pools with independent operations
- **Proportional Rewards**: Fair distribution based on stake size and commitment duration
- **Penalty Mechanism**: Discourages early withdrawal while protecting cooperative stability
- **Claim Flexibility**: Members withdraw profits without unstaking principal
- **Transparent Accounting**: On-chain tracking of all contributions and distributions

## Technical Architecture

Built with Clarity smart contract language on Stacks blockchain, ensuring:
- Immutable record of all transactions
- Trustless profit calculation and distribution
- Decentralized governance without intermediaries
- Secure fund custody through protocol-level guarantees

## Usage Flow

1. Administrator creates farm with parameters
2. Members stake tokens to join farm
3. Farm operates and generates yields
4. Profits distributed proportionally to stakers
5. Members claim rewards or compound by restaking
6. Cycle concludes and members can unstake principal

## Security Considerations

- All stake and profit calculations use integer arithmetic to prevent rounding exploits
- Time-locked stakes prevent gaming through rapid stake/unstake cycles
- Owner controls limited to administrative functions, not fund access
- No external dependencies or cross-contract calls minimize attack surface

## Development

Built using Clarinet development environment for Clarity smart contracts.

### Prerequisites
- Clarinet CLI installed
- Stacks wallet for deployment

### Local Testing
```bash
clarinet check
clarinet test
```

### Deployment
Configure network settings in `settings/` directory and deploy via Clarinet or Hiro Platform.
