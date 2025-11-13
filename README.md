# Community Microgrid Settlement Layer

A blockchain-based peer-to-peer energy settlement system for community solar and storage microgrids, enabling transparent, automated energy trading and settlements at the distribution level.

## Overview

The Community Microgrid Settlement Layer is a decentralized platform built on the Stacks blockchain using Clarity smart contracts. It enables community members with solar panels and battery storage systems to trade energy directly with each other, with automated settlements based on real-time meter data and locational pricing.

## System Architecture

The system consists of three core smart contracts:

### 1. Metering Aggregator
Handles the ingestion and validation of smart meter and inverter telemetry data. This contract:
- Collects real-time energy production and consumption data
- Performs anomaly detection to identify unusual patterns
- Maintains a secure, tamper-proof record of all meter readings
- Validates data integrity from multiple sources

### 2. Locational Pricing
Calculates distribution-level Locational Marginal Pricing (LMP) and manages tariff structures. This contract:
- Estimates real-time energy prices based on local grid conditions
- Maps tariff structures to specific locations within the microgrid
- Accounts for transmission losses and congestion
- Provides pricing signals to optimize energy flow

### 3. Settlement Engine
Executes periodic peer-to-peer netting, manages escrow accounts, and handles disputes. This contract:
- Performs automated settlement calculations based on meter data and pricing
- Manages escrow accounts for secure transactions
- Handles dispute resolution mechanisms
- Executes P2P netting to optimize transaction efficiency
- Provides transparent settlement records for all participants

## Key Features

- **Trustless Energy Trading**: Automated settlements without intermediaries
- **Real-Time Pricing**: Dynamic pricing based on local grid conditions
- **Anomaly Detection**: Built-in validation to ensure data integrity
- **Dispute Resolution**: Fair mechanisms for handling conflicts
- **Transparent Records**: All transactions recorded on-chain
- **Community-Owned**: Designed for cooperative energy communities

## Use Cases

- Community solar cooperatives
- Residential microgrids with distributed storage
- Multi-tenant buildings with shared renewable resources
- Campus-scale energy sharing networks
- Rural cooperative utilities

## Technical Stack

- **Blockchain**: Stacks
- **Smart Contract Language**: Clarity
- **Development Framework**: Clarinet

## Getting Started

### Prerequisites

- Clarinet installed ([Installation Guide](https://docs.hiro.so/clarinet/getting-started))
- Node.js and npm
- Basic understanding of Clarity smart contracts

### Installation

```bash
git clone <repository-url>
cd Community-Microgrid-Settlement-Layer
npm install
```

### Testing

```bash
clarinet check
clarinet test
```

### Deployment

```bash
clarinet integrate
```

## Contract Interactions

### Metering Aggregator
- Submit meter readings
- Query historical data
- Detect anomalies

### Locational Pricing
- Get current LMP for a location
- Update tariff structures
- Calculate transmission costs

### Settlement Engine
- Execute settlements
- Query account balances
- Initiate dispute resolution

## Security Considerations

- All contracts undergo rigorous testing
- Anomaly detection prevents fraudulent data
- Multi-signature requirements for critical operations
- Time-locked settlements for dispute windows
- Escrow mechanisms protect participant funds

## Future Enhancements

- Machine learning-based load forecasting
- Integration with weather APIs for solar prediction
- Mobile app for participants
- Dashboard for community administrators
- Cross-microgrid trading capabilities

## Contributing

Contributions are welcome! Please read our contributing guidelines before submitting pull requests.

## License

MIT License - see LICENSE file for details

## Contact

For questions or support, please open an issue in the repository.

## Acknowledgments

Built for communities committed to sustainable, decentralized energy systems.
