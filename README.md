
A decentralized smart contract system for shared home financing through tokenized mortgage pools on the Stacks blockchain.

## Overview

MortPool enables multiple investors to pool funds together to finance mortgages, creating a decentralized alternative to traditional mortgage lending. The system tokenizes mortgage ownership, allowing for fractional investment and transparent, programmable financing.

## Key Features

### 🏠 **Mortgage Pool Creation**
- Create mortgage pools for specific properties
- Set loan terms, interest rates, and funding goals  
- Define repayment schedules and pool parameters

### 💰 **Investment & Tokenization**
- Investors contribute STX tokens to mortgage pools
- Receive proportional mortgage tokens representing ownership share
- Tokens represent claims on future mortgage payments

### 📊 **Pool Management**
- Track funding progress and pool status
- Handle loan disbursement when fully funded
- Manage repayments and distribute returns to token holders

### 🔒 **Secure Operations**
- Built-in access controls and validation
- Transparent fund tracking and accounting
- Automated distribution mechanisms

## System Architecture

The system consists of two main smart contracts:

### 1. **Mortgage Pool Contract** (`mortgage-pool.clar`)
- Core pool management functionality
- Handles pool creation, funding, and loan disbursement
- Manages repayments and pool lifecycle
- Controls access and permissions

### 2. **Mortgage Token Contract** (`mortgage-token.clar`)
- Tokenization of mortgage ownership
- Transfer and ownership management  
- Balance tracking and token metadata
- Integration with pool contract for distributions

## Contract Functions

### Mortgage Pool Operations

**Pool Management:**
- `create-mortgage-pool` - Create new mortgage financing pool
- `contribute-to-pool` - Add funds to existing pool
- `disburse-loan` - Release funds when pool is fully funded
- `make-payment` - Process mortgage payments

**Information Queries:**
- `get-pool-info` - Retrieve pool details and status
- `get-contributor-balance` - Check investor contributions
- `get-pool-status` - View current pool state

### Token Operations

**Token Management:**
- `mint-tokens` - Issue mortgage tokens to investors
- `transfer-tokens` - Transfer ownership between parties
- `burn-tokens` - Remove tokens from circulation

**Balance Queries:**
- `get-token-balance` - Check token holdings
- `get-total-supply` - View total tokens in circulation

## Usage Workflow

### For Pool Creators (Borrowers)
1. Create mortgage pool with property details and loan terms
2. Set funding goal, interest rate, and repayment schedule
3. Wait for pool to reach funding target
4. Receive loan disbursement when fully funded
5. Make regular payments to the pool

### For Investors
1. Browse available mortgage pools
2. Contribute STX to pools that match investment criteria
3. Receive mortgage tokens representing ownership share
4. Earn returns through mortgage payments
5. Trade tokens or hold until maturity

## Technical Specifications

- **Blockchain:** Stacks 2.0
- **Language:** Clarity
- **Token Standard:** Custom mortgage tokens
- **Minimum Investment:** Configurable per pool
- **Interest Calculation:** Fixed-rate with compound interest support

## Pool States

- **PENDING**: Recently created, accepting contributions
- **ACTIVE**: Fully funded, loan disbursed, collecting payments  
- **COMPLETED**: All payments made, pool closed
- **DEFAULT**: Payment missed, default procedures initiated

## Security Features

- Multi-signature requirements for large operations
- Time locks on critical functions
- Input validation and overflow protection  
- Emergency pause functionality for administrators

## Development Setup

### Prerequisites
- Clarinet CLI installed
- Node.js and npm/yarn
- Stacks wallet for testing

### Installation
```bash
# Clone the repository
git clone <repository-url>
cd MortPool

# Install dependencies  
npm install

# Run syntax check
clarinet check

# Run tests
clarinet test
```

### Testing
```bash
# Check all contracts
clarinet check

# Run unit tests
npm test

# Generate coverage report  
npm run coverage
```

## Configuration

Pool parameters are configurable in `Clarinet.toml`:

```toml
[contracts.mortgage-pool]
path = "contracts/mortgage-pool.clar"
depends_on = []

[contracts.mortgage-token] 
path = "contracts/mortgage-token.clar"
depends_on = []
```

## API Reference

### Error Codes
- `ERR-UNAUTHORIZED (u100)` - Insufficient permissions
- `ERR-POOL-NOT-FOUND (u101)` - Invalid pool ID
- `ERR-INSUFFICIENT-FUNDS (u102)` - Not enough balance
- `ERR-POOL-CLOSED (u103)` - Pool no longer active
- `ERR-INVALID-AMOUNT (u104)` - Invalid contribution amount

## Contributing

1. Fork the repository
2. Create feature branch
3. Write tests for new functionality
4. Ensure all tests pass with `clarinet test`
5. Submit pull request

## Roadmap

- [ ] Multi-collateral support
- [ ] Automated payment scheduling
- [ ] Integration with price oracles
- [ ] Mobile wallet support
- [ ] Advanced analytics dashboard

## License

MIT License - see LICENSE file for details

## Disclaimer

This is experimental software for educational purposes. Not audited for production use. Mortgage investments carry inherent risks including default, interest rate changes, and liquidity constraints.