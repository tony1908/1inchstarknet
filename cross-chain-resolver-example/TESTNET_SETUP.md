# 🌐 Testnet Setup Guide

This guide will help you run the 1inch Fusion+ cross-chain resolver on Ethereum Sepolia and BSC testnets.

## 📋 Prerequisites

1. **Node.js and pnpm** installed
2. **Foundry** installed (`curl -L https://foundry.paradigm.xyz | bash`)
3. **Testnet funds** from faucets (see below)

## 🚰 Getting Testnet Funds

### Ethereum Sepolia Testnet
- **Faucet**: https://sepoliafaucet.com/
- **Chain ID**: 11155111
- **Explorer**: https://sepolia.etherscan.io/
- **Test Account**: `0xf39Fd6e51aad88F6F4ce6aB8827279cffFb92266`

### BSC Testnet  
- **Faucet**: https://testnet.bnbchain.org/faucet-smart
- **Chain ID**: 97
- **Explorer**: https://testnet.bscscan.com/
- **Test Account**: `0xf39Fd6e51aad88F6F4ce6aB8827279cffFb92266`

> ⚠️ **IMPORTANT**: The test account private key is public - NEVER use it with real funds!

## 🔧 Setup Steps

### 1. Install Dependencies

```bash
pnpm install
forge install
```

### 2. Environment Configuration

The `.env` file is already configured with testnet RPC endpoints:

```bash
# Check your .env file
cat .env
```

### 3. Deploy Test Contracts (Optional)

Deploy test USDC tokens to both networks:

```bash
pnpm run deploy:testnet
```

This will:
- Deploy test USDC contracts on both networks
- Show you the contract addresses
- Provide verification links

### 4. Update Configuration (If deploying your own tokens)

If you deployed your own test tokens, update `tests/config.ts` with the new addresses:

```typescript
// Replace the placeholder addresses with your deployed token addresses
tokens: {
    USDC: {
        address: 'YOUR_DEPLOYED_TOKEN_ADDRESS',
        donor: 'YOUR_DEPLOYED_TOKEN_ADDRESS' // For testing, use same address
    }
}
```

## 🚀 Running Tests

### Option 1: Run with Default Configuration (Forks)

```bash
pnpm test
```

This creates local forks of mainnet for testing.

### Option 2: Run on Actual Testnets

```bash
pnpm run test:testnet
```

This connects directly to testnets (requires testnet funds).

### Option 3: Manual Environment Variables

```bash
SRC_CHAIN_RPC=https://ethereum-sepolia-rpc.publicnode.com \
DST_CHAIN_RPC=https://bsc-testnet-rpc.publicnode.com \
SRC_CHAIN_CREATE_FORK=false \
DST_CHAIN_CREATE_FORK=false \
pnpm test
```

## 📊 Test Scenarios

The test suite includes:

1. **Single Fill Swap**: Complete cross-chain swap with one secret
2. **Multiple Fill Swap (100%)**: Full swap using Merkle tree secrets  
3. **Multiple Fill Swap (50%)**: Partial swap demonstration
4. **Cancellation Test**: Recovery when swaps fail

## 🔍 Monitoring Transactions

### Ethereum Sepolia
- **Explorer**: https://sepolia.etherscan.io/
- **Test Account**: https://sepolia.etherscan.io/address/0xf39Fd6e51aad88F6F4ce6aB8827279cffFb92266

### BSC Testnet
- **Explorer**: https://testnet.bscscan.com/
- **Test Account**: https://testnet.bscscan.com/address/0xf39Fd6e51aad88F6F4ce6aB8827279cffFb92266

## ⚠️ Known Limitations

### Current Implementation Issues

1. **Missing LOP Deployment**: The Limit Order Protocol needs to be deployed on testnets
2. **Test Token Integration**: Need to ensure proper token contracts are available
3. **Cross-Chain SDK**: May need testnet-specific configurations

### Workarounds

1. **For Testing**: Use mainnet forks (default configuration)
2. **For Development**: Deploy minimal test versions of required contracts
3. **For Production**: Deploy full protocol stack on testnets

## 🛠️ Troubleshooting

### Common Issues

#### 1. Insufficient Funds
```
Error: insufficient funds for gas * price + value
```
**Solution**: Get more testnet tokens from faucets

#### 2. Network Connection
```
Error: could not detect network
```
**Solution**: Check RPC endpoints in `.env` file

#### 3. Contract Not Found
```
Error: contract not deployed
```
**Solution**: Deploy missing contracts or use fork mode

#### 4. Gas Estimation Failed
```
Error: cannot estimate gas
```
**Solution**: Ensure all dependencies are deployed

### Debug Commands

```bash
# Check network connectivity
curl -X POST -H "Content-Type: application/json" \
  --data '{"jsonrpc":"2.0","method":"eth_chainId","params":[],"id":1}' \
  https://ethereum-sepolia-rpc.publicnode.com

# Check account balance
cast balance 0xf39Fd6e51aad88F6F4ce6aB8827279cffFb92266 \
  --rpc-url https://ethereum-sepolia-rpc.publicnode.com
```

## 🔄 Alternative RPC Providers

If default RPCs are slow or unavailable:

### Ethereum Sepolia
```bash
# Infura
SRC_CHAIN_RPC=https://sepolia.infura.io/v3/YOUR_API_KEY

# Alchemy  
SRC_CHAIN_RPC=https://eth-sepolia.g.alchemy.com/v2/YOUR_API_KEY

# Ankr
SRC_CHAIN_RPC=https://rpc.ankr.com/eth_sepolia
```

### BSC Testnet
```bash
# Official BSC
DST_CHAIN_RPC=https://data-seed-prebsc-1-s1.binance.org:8545/

# Ankr
DST_CHAIN_RPC=https://rpc.ankr.com/bsc_testnet_chapel
```

## 📚 Next Steps

1. **Run Tests**: Start with fork mode, then move to testnets
2. **Deploy Contracts**: Deploy your own test contracts for full control
3. **Monitor Execution**: Watch transactions on block explorers
4. **Optimize Gas**: Adjust gas settings for testnet conditions
5. **Production Ready**: Deploy to mainnets with proper security

## 🆘 Getting Help

- **Documentation**: See `1inch-fusion-plus-tutorial.md` and `code-documentation.md`
- **Issues**: Check console output and transaction hashes
- **Community**: Refer to 1inch Network documentation and forums

Happy testing! 🎉