# ⚡ Flash Loan Playground

🚀 Learn instant, atomic borrowing with this educational Clarity smart contract

## 📖 Overview

Flash Loan Playground is an educational smart contract that teaches the concept of **instant, atomic borrowing** on the Stacks blockchain. Users can borrow STX tokens instantly without collateral, as long as they repay within the same transaction block.

## ✨ Features

- 💸 **Instant Borrowing**: Borrow STX tokens without collateral
- ⚡ **Atomic Transactions**: Loans must be repaid in the same transaction
- 📊 **Fee Structure**: Configurable borrowing fees (default 0.5%)
- 🔍 **Loan Tracking**: Complete history and statistics
- 🏦 **Arbitrage Examples**: Built-in arbitrage functionality
- 💼 **Liquidation Support**: Flash loan liquidation helpers
- 🎯 **Simulation Mode**: Test loans without execution

## 🎯 Core Concepts

### What is a Flash Loan?
Flash loans allow you to borrow assets instantly without collateral, with the requirement that you must repay the loan plus fees within the same transaction. If you can't repay, the entire transaction reverts.

### Why Use Flash Loans?
- **Arbitrage**: Profit from price differences across exchanges
- **Liquidations**: Liquidate undercollateralized positions
- **Collateral Swapping**: Change collateral types without selling
- **Refinancing**: Move positions between protocols

## 🛠️ Usage

### 1. Deposit Funds (Liquidity Provider)
```clarity
(contract-call? .flash-loan-playground deposit-funds u1000000)
```

### 2. Request Flash Loan
```clarity
(contract-call? .flash-loan-playground request-flash-loan u500000 'SP1EXAMPLE...)
```

### 3. Repay Flash Loan
```clarity
(contract-call? .flash-loan-playground repay-flash-loan)
```

### 4. Simulate Flash Loan
```clarity
(contract-call? .flash-loan-playground simulate-flash-loan u100000)
```

### 5. Flash Loan Arbitrage
```clarity
(contract-call? .flash-loan-playground flash-loan-arbitrage u200000 'SP1TARGET...)
```

## 📚 Function Reference

### Public Functions

#### 💰 Core Operations
- `deposit-funds(amount)` - Add liquidity to the pool
- `withdraw-funds(amount)` - Remove liquidity (owner only)
- `request-flash-loan(amount, recipient)` - Borrow funds instantly
- `repay-flash-loan()` - Repay active loan with fees

#### 🎯 Advanced Features
- `flash-loan-arbitrage(amount, target-contract)` - Execute arbitrage
- `flash-loan-liquidation(amount, target-position)` - Liquidate positions
- `simulate-flash-loan(amount)` - Test loan parameters
- `emergency-repay(user)` - Emergency loan clearing (owner only)

#### ⚙️ Configuration
- `set-flash-loan-fee(new-fee)` - Update borrowing fee (owner only)

### Read-Only Functions

#### 📊 Statistics
- `get-contract-balance()` - Current pool balance
- `get-flash-loan-fee()` - Current fee rate
- `get-total-fees-collected()` - Total fees earned
- `get-total-loans-executed()` - Total loan count
- `get-contract-stats()` - Complete contract statistics

#### 👤 User Data
- `get-user-loan-stats(user)` - User borrowing history
- `get-active-loan-info(user)` - Current loan details
- `get-loan-history(loan-id)` - Historical loan data

#### 🔍 Utilities
- `calculate-loan-cost(amount)` - Calculate fees for amount
- `get-max-loan-amount()` - Maximum borrowable amount
- `is-loan-available(amount)` - Check if loan is possible

## 🚀 Quick Start

1. **Clone the repository**
```bash
git clone <repo-url>
cd Flash-Loan-Playground
```

2. **Install dependencies**
```bash
npm install
```

3. **Deploy to testnet**
```bash
clarinet integrate
```

4. **Try your first flash loan**
```clarity
;; Deposit some funds first
(contract-call? .flash-loan-playground deposit-funds u1000000)

;; Simulate a loan
(contract-call? .flash-loan-playground simulate-flash-loan u100000)

;; Request actual flash loan
(contract-call? .flash-loan-playground request-flash-loan u100000 tx-sender)

;; Repay the loan
(contract-call? .flash-loan-playground repay-flash-loan)
```

## 💡 Example Scenarios

### Arbitrage Opportunity
```clarity
;; Borrow 100,000 STX to buy cheap tokens on DEX A
;; Sell expensive tokens on DEX B
;; Repay loan + fees, keep profit
(contract-call? .flash-loan-playground flash-loan-arbitrage u100000 .dex-arbitrage-contract)
```

### Liquidation
```clarity
;; Borrow funds to liquidate undercollateralized position
;; Receive liquidation reward
;; Repay loan + fees, keep remaining reward
(contract-call? .flash-loan-playground flash-loan-liquidation u50000 .lending-position)
```

## ⚠️ Important Notes

- 🔐 **Atomic Requirement**: All flash loans must be repaid in the same transaction
- 💸 **Fee Structure**: Default fee is 0.5% (50 basis points)
- 🚫 **No Collateral**: Flash loans require no upfront collateral
- ⏰ **Time Limit**: Loans must be repaid within the same block
- 🎯 **Single Active Loan**: One active loan per user at a time

## 🔧 Configuration

### Fee Structure
- Default fee: 0.5% (50 basis points)
- Adjustable by contract owner
- Maximum fee: 10% (1000 basis points)

### Error Codes
- `u100`: Unauthorized
- `u101`: Insufficient balance
- `u102`: Loan not repaid
- `u103`: Invalid amount
- `u104`: Loan already active
- `u105`: No active loan
- `u106`: Invalid recipient
- `u107`: Transfer failed

## 🎓 Learning Resources

Flash loans are a powerful DeFi primitive that enables:
- **Capital Efficiency**: No upfront capital required
- **Risk Management**: Failed transactions revert automatically
- **Innovation**: New financial strategies and products
- **Accessibility**: Anyone can access large amounts of capital

## 🤝 Contributing

Contributions are welcome! Please feel free to submit pull requests or open issues for improvements.

## 📄 License

This project is for educational purposes. Use at your own risk.

---

*Built with ❤️ for the Stacks community*
