# 🎁 Giftnet - Digital Gift Token Contract

A Clarity smart contract for creating, sending, and claiming digital gifts with customizable unlock conditions on the Stacks blockchain.

## ✨ Features

- 🎯 **Create Digital Gifts**: Send tokens as gifts to any recipient
- ⏰ **Time-locked Gifts**: Set unlock conditions based on block height
- 🔐 **Secret Gifts**: Create gifts that require a secret to unlock
- 📊 **Gift Tracking**: Monitor sent, received, and claimed gifts
- 🚫 **Gift Cancellation**: Cancel unclaimed gifts and recover tokens
- 📈 **Statistics**: View contract and user statistics

## 🚀 Getting Started

### Prerequisites

- [Clarinet](https://github.com/hirosystems/clarinet) installed
- Basic understanding of Clarity and Stacks blockchain

### Installation

1. Clone or download the contract files
2. Place `Giftnet.clar` in your `contracts/` directory
3. Deploy using Clarinet

```bash
clarinet deploy
```

## 📖 Usage

### Minting Tokens (Contract Owner Only)

```clarity
(contract-call? .Giftnet mint-tokens u1000 'SP1234...)
```

### Creating a Basic Gift

```clarity
(contract-call? .Giftnet create-gift 
  'SP1234...  ;; recipient
  u100        ;; amount
  "Happy Birthday!" ;; message
  u1000       ;; unlock at block height
  "birthday"  ;; gift type
)
```

### Creating a Secret Gift

```clarity
(contract-call? .Giftnet create-secret-gift
  'SP1234...  ;; recipient
  u50         ;; amount
  "Guess the secret!" ;; message
  u1000       ;; unlock height
  0x1234...   ;; secret hash (sha256)
)
```

### Claiming Gifts

**Regular Gift:**
```clarity
(contract-call? .Giftnet claim-gift u1)
```

**Secret Gift:**
```clarity
(contract-call? .Giftnet claim-secret-gift u1 0xsecret...)
```

### Canceling a Gift

```clarity
(contract-call? .Giftnet cancel-gift u1)
```

## 🔍 Read-Only Functions

### Get Gift Information
```clarity
(contract-call? .Giftnet get-gift u1)
```

### Check User Statistics
```clarity
(contract-call? .Giftnet get-user-stats 'SP1234...)
```

### View Contract Statistics
```clarity
(contract-call? .Giftnet get-contract-stats)
```

### Check if Gift is Claimable
```clarity
(contract-call? .Giftnet can-claim-gift u1)
```

## 🎮 Gift Types

- **🎂 Birthday**: Birthday gifts
- **🎄 Holiday**: Holiday celebrations  
- **🎓 Achievement**: Milestone rewards
- **🔐 Secret**: Puzzle or secret-based gifts
- **💝 Surprise**: General surprise gifts

## 🛡️ Security Features

- ✅ Prevents self-gifting
- ✅ Validates unlock conditions
- ✅ Protects against double claiming
- ✅ Ensures sufficient balance before gift creation
- ✅ Owner-only minting controls

## 📊 Error Codes

| Code | Description |
|------|-------------|
| u100 | Not authorized |
| u101 | Gift not found |
| u102 | Gift already claimed |
| u103 | Unlock conditions not met |
| u104 | Insufficient balance |
| u105 | Invalid amount |
| u106 | Invalid unlock height |
| u107 | Cannot gift self |

## 🧪 Testing

Run tests using Clarinet:

```bash
clarinet test
```

## 🤝 Contributing

1. Fork the repository
2. Create a feature branch
3. Make your changes
4. Add tests
5. Submit a pull request

## 📄 License

This project is open source and available under the MIT License.

