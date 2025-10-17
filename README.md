
## Overview

MangaNet is a decentralized platform built on the Stacks blockchain that enables direct royalty payments to comic and manga artists. The system provides transparent, automated distribution of earnings whenever their content is purchased or accessed, eliminating the need for traditional publishing intermediaries.

## Features

### Core Functionality
- **Manga Registration**: Artists can register their comics/manga with metadata including title, description, price, and royalty rates
- **Ownership Management**: Secure ownership tracking and transfer capabilities
- **Direct Royalty Distribution**: Automated payment distribution to artists and collaborators
- **Transparent Pricing**: On-chain pricing and royalty percentage management
- **Revenue Tracking**: Complete transaction history and earnings analytics

### Smart Contracts

#### 1. Manga Registry Contract (`manga-registry.clar`)
- Handles manga registration and metadata storage
- Manages ownership and transfer operations
- Controls pricing and availability
- Tracks manga statistics and engagement

#### 2. Royalty Distributor Contract (`royalty-distributor.clar`)
- Processes payments and purchases
- Distributes royalties to artists and collaborators
- Manages payment splitting for multiple creators
- Handles refunds and dispute resolution

## Architecture

```
┌─────────────────────┐    ┌──────────────────────┐
│   Manga Registry    │    │  Royalty Distributor │
│                     │    │                      │
│ • Register Manga    │◄──►│ • Process Payments   │
│ • Store Metadata    │    │ • Distribute Royalty │
│ • Manage Ownership  │    │ • Track Earnings     │
│ • Set Pricing       │    │ • Handle Refunds     │
└─────────────────────┘    └──────────────────────┘
```

## Data Structures

### Manga Info
```clarity
{
  id: uint,
  title: string-ascii,
  description: string-ascii,
  artist: principal,
  price: uint,
  royalty-rate: uint,
  status: string-ascii,
  created-at: uint,
  total-sold: uint,
  total-revenue: uint
}
```

### Payment Record
```clarity
{
  manga-id: uint,
  buyer: principal,
  amount: uint,
  artist-share: uint,
  timestamp: uint,
  status: string-ascii
}
```

## Usage Examples

### For Artists
1. **Register New Manga**
   ```clarity
   (contract-call? .manga-registry register-manga 
     "My Amazing Manga" 
     "Epic adventure story" 
     u100000000  ;; 1 STX price
     u8500)      ;; 85% royalty rate
   ```

2. **Update Pricing**
   ```clarity
   (contract-call? .manga-registry update-price u1 u150000000) ;; 1.5 STX
   ```

### For Readers/Buyers
1. **Purchase Manga**
   ```clarity
   (contract-call? .royalty-distributor purchase-manga u1 u100000000)
   ```

2. **Check Purchase History**
   ```clarity
   (contract-call? .royalty-distributor get-user-purchases tx-sender)
   ```

## Error Codes

| Code | Description |
|------|-------------|
| u100 | Unauthorized access |
| u101 | Manga not found |
| u102 | Insufficient payment |
| u103 | Already purchased |
| u104 | Invalid royalty rate |
| u105 | Transfer failed |
| u106 | Invalid manga status |

## Development

### Prerequisites
- Clarinet CLI
- Node.js (for testing)
- Stacks Wallet for testnet interactions

### Setup
```bash
# Clone and setup
cd MangaNet
clarinet check          # Verify contracts
clarinet test           # Run tests
clarinet console        # Interactive testing
```

### Testing
The project includes comprehensive tests for:
- Manga registration and management
- Royalty calculation and distribution
- Payment processing and validation
- Error handling and edge cases

## Economic Model

### Royalty Distribution
- **Artist Share**: 85% (configurable per manga)
- **Platform Fee**: 15% (covers infrastructure and development)
- **Automatic Distribution**: Payments processed instantly on-chain

### Revenue Streams
1. **Primary Sales**: Initial manga purchases
2. **Resale Royalties**: Secondary market transactions
3. **Premium Features**: Enhanced visibility and promotion

## Security Considerations

- All ownership changes require explicit authorization
- Payment amounts are validated against set prices
- Royalty rates are capped to prevent exploitation
- Emergency pause functionality for critical issues

## Roadmap

### Phase 1 (Current)
- ✅ Basic manga registration
- ✅ Simple royalty distribution
- ✅ Ownership management

### Phase 2
- [ ] Multi-creator collaborations
- [ ] Subscription-based access
- [ ] Enhanced metadata (cover art, chapters)

### Phase 3
- [ ] NFT integration for collectible editions
- [ ] Cross-chain compatibility
- [ ] Advanced analytics dashboard

## Contributing

We welcome contributions from the community! Please see our contributing guidelines and submit pull requests for any improvements.

## License

This project is licensed under the MIT License - see the LICENSE file for details.

## Support

For questions, issues, or feature requests:
- GitHub Issues: Submit technical problems
- Discord: Join our community for discussions
- Email: support@manganet.xyz

---

**MangaNet** - Empowering creators through decentralized royalty distribution 🚀