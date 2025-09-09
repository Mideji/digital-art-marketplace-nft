# Digital Art Marketplace

A decentralized marketplace for artists to sell and trade digital art NFTs built on the Stacks blockchain using Clarity smart contracts.

## Overview

The Digital Art Marketplace is a comprehensive platform that enables artists to tokenize their digital artworks as NFTs and sell them in a decentralized manner. The system includes automated royalty distribution to ensure artists continue to benefit from secondary sales of their work.

## Features

### Core Functionality
- **Art Tokenization**: Convert digital artworks into unique NFTs
- **Marketplace Trading**: Buy, sell, and transfer digital art NFTs
- **Royalty System**: Automatic royalty payments to original artists on resales
- **Ownership Verification**: Immutable proof of ownership and authenticity
- **Creator Attribution**: Permanent record of original artists

### Smart Contract Architecture
The marketplace consists of two main smart contracts:

1. **Art Tokenization Contract** (`art-tokenization.clar`)
   - Mints NFTs representing digital artworks
   - Manages metadata and artwork properties
   - Handles ownership transfers
   - Maintains creator information

2. **Royalty System Contract** (`royalty-system.clar`)
   - Calculates and distributes royalties to artists
   - Manages royalty percentages and recipients
   - Handles payment distribution on resales
   - Tracks royalty payment history

## Technical Stack

- **Blockchain**: Stacks
- **Smart Contract Language**: Clarity
- **Development Framework**: Clarinet
- **Testing**: Clarinet Test Framework

## Getting Started

### Prerequisites
- [Clarinet](https://github.com/hirosystems/clarinet) installed
- Node.js and npm
- Git

### Installation

1. Clone the repository:
```bash
git clone https://github.com/Mideji/digital-art-marketplace.git
cd digital-art-marketplace
```

2. Install dependencies:
```bash
npm install
```

3. Check contract syntax:
```bash
clarinet check
```

4. Run tests:
```bash
clarinet test
```

## Contract Usage

### Art Tokenization

#### Minting an NFT
```clarity
;; Mint a new artwork NFT
(contract-call? .art-tokenization mint-artwork 
  "Artwork Title" 
  "ipfs://artwork-metadata-hash" 
  u1000) ;; price in STX microunits
```

#### Transferring Ownership
```clarity
;; Transfer NFT to new owner
(contract-call? .art-tokenization transfer-artwork 
  u1 ;; token-id
  'SP2RECIPIENT-ADDRESS)
```

### Royalty System

#### Setting Royalty Percentage
```clarity
;; Set royalty percentage for an artwork (5% = 500 basis points)
(contract-call? .royalty-system set-royalty-rate 
  u1 ;; token-id
  u500) ;; 5% in basis points
```

#### Distributing Royalties
```clarity
;; Distribute royalties on a sale
(contract-call? .royalty-system distribute-royalties 
  u1 ;; token-id
  u10000) ;; sale price in STX microunits
```

## Project Structure

```
digital-art-marketplace/
├── contracts/
│   ├── art-tokenization.clar     # Main NFT contract
│   └── royalty-system.clar       # Royalty distribution contract
├── tests/
│   ├── art-tokenization_test.ts  # Unit tests for tokenization
│   └── royalty-system_test.ts    # Unit tests for royalties
├── settings/
│   ├── Devnet.toml              # Development network settings
│   ├── Testnet.toml             # Testnet settings
│   └── Mainnet.toml             # Mainnet settings
├── Clarinet.toml                # Clarinet configuration
├── package.json                 # Node.js dependencies
└── README.md                    # This file
```

## Development Workflow

### Adding New Features
1. Create a new branch: `git checkout -b feature/new-feature`
2. Implement your changes in the appropriate contract
3. Add comprehensive tests
4. Run `clarinet check` to validate syntax
5. Run `clarinet test` to ensure all tests pass
6. Commit and push your changes
7. Create a pull request

### Testing
The project includes comprehensive unit tests for both contracts:
- **Art Tokenization Tests**: Validate minting, transferring, and metadata management
- **Royalty System Tests**: Test royalty calculation and distribution logic

## Security Considerations

- All contracts include proper access controls
- Ownership verification is enforced for sensitive operations
- Royalty percentages are capped to prevent exploitation
- Input validation is implemented for all public functions

## Contributing

1. Fork the repository
2. Create a feature branch
3. Make your changes
4. Add tests for new functionality
5. Ensure all tests pass
6. Submit a pull request

## License

This project is open source and available under the [MIT License](LICENSE).

## Support

For questions or issues, please:
1. Check existing issues on GitHub
2. Create a new issue with detailed information
3. Join our community discussions

## Roadmap

- [ ] Enhanced metadata standards support
- [ ] Multi-signature marketplace operations
- [ ] Auction functionality
- [ ] Batch operations for artists
- [ ] Integration with IPFS for decentralized storage
- [ ] Mobile wallet compatibility

---

Built with ❤️ on Stacks blockchain using Clarity smart contracts.
