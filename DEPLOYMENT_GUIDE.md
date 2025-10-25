# Deployment Guide - HederaYield Protocol

This guide provides step-by-step instructions for deploying HederaYield Protocol to Hedera networks.

## Table of Contents
1. [Prerequisites](#prerequisites)
2. [Environment Setup](#environment-setup)
3. [Testnet Deployment](#testnet-deployment)
4. [Contract Verification](#contract-verification)
5. [Configuration](#configuration)
6. [Mainnet Deployment](#mainnet-deployment)
7. [Troubleshooting](#troubleshooting)

---

## Prerequisites

### Required Tools
- Node.js v18 or higher
- npm or yarn
- Git
- Code editor (VS Code recommended)

### Hedera Account Setup
1. Create a Hedera account:
   - Visit [Hedera Portal](https://portal.hedera.com/)
   - Create a new account
   - Save your Account ID and Private Key securely

2. Fund your account:
   - **Testnet**: Use [Hedera Faucet](https://portal.hedera.com/faucet)
   - Request 1000 HBAR (or as much as available)
   - **Mainnet**: Transfer HBAR from an exchange or wallet

### Get Oracle/Bridge Addresses
- **Chainlink Feeds**: Check [Chainlink Hedera Feeds](https://docs.chain.link/data-feeds/price-feeds/addresses?network=hedera)
- **Pyth Network**: Visit [Pyth Deployments](https://docs.pyth.network/price-feeds/contract-addresses/evm)
- **Supra Oracles**: Check [Supra Docs](https://supraoracles.com/docs/evm-addresses)

---

## Environment Setup

### 1. Clone and Install

```bash
git clone <your-repo-url>
cd hardhat-bounty
npm install
```

### 2. Configure Environment

```bash
cp .env.example .env
```

Edit `.env`:

```env
# Hedera Testnet
HEDERA_TESTNET_RPC_URL=https://testnet.hashio.io/api
HEDERA_TESTNET_PRIVATE_KEY=0x... # Your EVM private key

# Oracle Addresses (Testnet)
CHAINLINK_HBAR_USD_FEED=0x... # Get from Chainlink docs
PYTH_ORACLE_ADDRESS=0x... # Get from Pyth docs
SUPRA_ORACLE_ADDRESS=0x... # Get from Supra docs

# Bridge Addresses
CHAINLINK_CCIP_ROUTER=0x... # CCIP router address
LAYERZERO_ENDPOINT=0x... # LayerZero endpoint

# Hashscan API Key (for verification)
HASHSCAN_API_KEY=your_api_key
```

### 3. Verify Setup

```bash
# Compile contracts
npx hardhat compile

# Run tests
npx hardhat test

# Check network connection
npx hardhat run scripts/check-balance.ts --network hederaTestnet
```

---

## Testnet Deployment

### Step 1: Deploy Contracts

```bash
# Deploy all contracts to testnet
NETWORK=hederaTestnet npm run deploy

# Or use Hardhat directly
npx hardhat run scripts/deploy.ts --network hederaTestnet
```

**Expected Output:**
```
🚀 Deploying HederaYield Protocol to hederaTestnet...

📍 Deploying from address: 0xYourAddress
💰 Balance: 950.5 HBAR

📊 Deploying MultiOracleAggregator...
✅ MultiOracleAggregator deployed at: 0xABC123...

🌉 Deploying BridgeManager...
✅ BridgeManager deployed at: 0xDEF456...

🔄 Deploying HTSTokenWrapper...
✅ HTSTokenWrapper deployed at: 0xGHI789...

🏦 Deploying CrossChainYieldVault...
✅ CrossChainYieldVault deployed at: 0xJKL012...

═══════════════════════════════════════════════════════════
🎉 DEPLOYMENT SUCCESSFUL!
═══════════════════════════════════════════════════════════

📝 Deployed Contracts:
   MultiOracleAggregator: 0xABC123...
   BridgeManager:         0xDEF456...
   HTSTokenWrapper:       0xGHI789...
   CrossChainYieldVault:  0xJKL012...

💾 Deployment info saved to deployments-hederaTestnet.json
```

### Step 2: Save Deployment Addresses

The deployment script automatically saves addresses to `deployments-hederaTestnet.json`:

```json
{
  "network": "hederaTestnet",
  "timestamp": "2024-01-15T10:30:00.000Z",
  "deployer": "0xYourAddress",
  "contracts": {
    "multiOracleAggregator": "0xABC123...",
    "bridgeManager": "0xDEF456...",
    "htsTokenWrapper": "0xGHI789...",
    "crossChainYieldVault": "0xJKL012..."
  }
}
```

---

## Contract Verification

### Method 1: Automated Verification (Recommended)

```bash
# Install hardhat-verify plugin
npm install --save-dev @nomicfoundation/hardhat-verify

# Add to hardhat.config.ts
etherscan: {
  apiKey: {
    hederaTestnet: process.env.HASHSCAN_API_KEY
  },
  customChains: [
    {
      network: "hederaTestnet",
      chainId: 296,
      urls: {
        apiURL: "https://testnet.hashscan.io/api",
        browserURL: "https://hashscan.io/testnet"
      }
    }
  ]
}

# Verify each contract
npx hardhat verify --network hederaTestnet \
  0xABC123... \
  "0xPythOracle" \
  "0xSupraOracle"
```

### Method 2: Manual Verification on Hashscan

1. **Visit Hashscan**
   - Go to https://hashscan.io/testnet
   - Search for your contract address

2. **Start Verification**
   - Click "Contract" tab
   - Click "Verify & Publish"

3. **Fill Contract Details**
   - Compiler Type: Solidity (Single file)
   - Compiler Version: v0.8.28
   - Open Source License: MIT

4. **Optimization Settings**
   - Optimization: Yes
   - Runs: 200
   - EVM Version: london

5. **Flatten Contract**
   ```bash
   npx hardhat flatten contracts/MultiOracleAggregator.sol > flattened/MultiOracleAggregator.sol
   ```

6. **Submit**
   - Copy flattened code
   - Paste into Hashscan
   - Enter constructor arguments (ABI-encoded)
   - Submit for verification

### Constructor Arguments (ABI-encoded)

**MultiOracleAggregator:**
```bash
# Arguments: (address _pythOracle, address _supraOracle)
cast abi-encode "constructor(address,address)" 0xPythOracle 0xSupraOracle
```

**BridgeManager:**
```bash
# Arguments: (address _ccipRouter, address _layerZeroEndpoint)
cast abi-encode "constructor(address,address)" 0xCCIPRouter 0xLZEndpoint
```

**HTSTokenWrapper:**
```bash
# No constructor arguments
```

**CrossChainYieldVault:**
```bash
# Arguments: (address _oracle, address _bridge, address _hts)
cast abi-encode "constructor(address,address,address)" \
  0xOracleAddress \
  0xBridgeAddress \
  0x0000000000000000000000000000000000000167
```

---

## Configuration

### Step 1: Configure Oracles

```bash
npx hardhat run scripts/configure.ts --network hederaTestnet
```

Or configure manually:

```javascript
import { ethers } from "hardhat";

async function main() {
  const oracle = await ethers.getContractAt(
    "MultiOracleAggregator",
    "0xABC123..."
  );

  // Configure HBAR/USD
  await oracle.configureOracle(
    "HBAR/USD",
    "0xChainlinkFeed",
    "0x0000...0001", // Pyth price ID
    1, // Supra pair index
    8  // Decimals
  );

  // Configure ETH/USD
  await oracle.configureOracle(
    "ETH/USD",
    "0xChainlinkFeed",
    "0x0000...0002",
    2,
    8
  );
}

main();
```

### Step 2: Configure Bridges

```javascript
const bridge = await ethers.getContractAt(
  "BridgeManager",
  "0xDEF456..."
);

// Configure Ethereum bridge
await bridge.configureBridge(
  1, // Ethereum chain ID
  "0xBridgeAddress",
  12345n, // CCIP selector
  101, // LayerZero chain ID
  ethers.parseEther("10"), // Min amount
  ethers.parseEther("10000"), // Max amount
  ethers.parseEther("0.01") // Bridge fee
);

// Configure Polygon bridge
await bridge.configureBridge(
  137, // Polygon
  "0xBridgeAddress",
  67890n,
  109,
  ethers.parseEther("10"),
  ethers.parseEther("10000"),
  ethers.parseEther("0.01")
);
```

### Step 3: Configure Vault

```javascript
const vault = await ethers.getContractAt(
  "CrossChainYieldVault",
  "0xJKL012..."
);

// Add supported token
await vault.addSupportedToken(
  "0xTokenAddress",
  false // isHTS
);

// Add yield strategy
await vault.addStrategy(
  "0xStrategyAddress",
  5000, // 50% allocation
  1200, // 12% APY
  "Ethereum"
);

// Set vault in bridge manager
await bridge.setVault("0xJKL012...");
```

### Step 4: Register HTS Tokens

```javascript
const wrapper = await ethers.getContractAt(
  "HTSTokenWrapper",
  "0xGHI789..."
);

// Register HTS token
await wrapper.registerToken(
  "0xHTSTokenAddress",
  "Hedera Token",
  "HTOKEN",
  8
);
```

---

## Mainnet Deployment

### Pre-Deployment Checklist

- [ ] All contracts verified on testnet
- [ ] Comprehensive testing completed
- [ ] Security audit performed
- [ ] Economic model validated
- [ ] Emergency procedures documented
- [ ] Sufficient HBAR for deployment (~50-100 HBAR)
- [ ] Mainnet oracle addresses confirmed
- [ ] Bridge addresses confirmed
- [ ] Multi-sig wallet setup (recommended)

### Deployment Steps

1. **Update Environment**
   ```env
   HEDERA_MAINNET_RPC_URL=https://mainnet.hashio.io/api
   HEDERA_MAINNET_PRIVATE_KEY=0x...
   ```

2. **Deploy to Mainnet**
   ```bash
   NETWORK=hederaMainnet npm run deploy
   ```

3. **Verify Contracts**
   ```bash
   npx hardhat verify --network hederaMainnet 0xAddress... "args"
   ```

4. **Configure**
   ```bash
   NETWORK=hederaMainnet npm run configure
   ```

5. **Test Basic Functions**
   ```bash
   NETWORK=hederaMainnet npm run interact
   ```

6. **Transfer Ownership** (if using multi-sig)
   ```javascript
   await vault.transferOwnership("0xMultiSigAddress");
   ```

### Post-Deployment

1. **Monitor Contracts**
   - Set up alerts for critical events
   - Monitor gas usage
   - Track transaction volume

2. **Create Frontend**
   - Deploy web interface
   - Add wallet integration
   - Enable contract interactions

3. **Documentation**
   - Update README with mainnet addresses
   - Create user guides
   - Publish API documentation

---

## Troubleshooting

### Common Issues

**Issue: "Insufficient balance"**
```
Solution: Fund your account with more HBAR
- Testnet: Use faucet
- Mainnet: Transfer from exchange
```

**Issue: "Nonce too high"**
```
Solution: Reset your account nonce
npx hardhat run scripts/reset-nonce.ts --network hederaTestnet
```

**Issue: "Contract verification failed"**
```
Solutions:
1. Ensure compiler version matches (0.8.28)
2. Check optimization settings (enabled, 200 runs)
3. Verify constructor arguments are ABI-encoded correctly
4. Remove SPDX license duplicates in flattened code
```

**Issue: "Transaction reverted"**
```
Solutions:
1. Check gas limit
2. Verify function parameters
3. Ensure account has sufficient balance
4. Check contract is not paused
```

**Issue: "Oracle price feed not available"**
```
Solutions:
1. Verify oracle contract addresses
2. Check oracle is active on Hedera
3. Fallback to manual price updates for testing
```

### Getting Help

- **Hedera Discord**: [discord.gg/hedera](https://discord.gg/hedera)
- **GitHub Issues**: Report bugs and request features
- **Documentation**: [docs.hedera.com](https://docs.hedera.com)
- **Stack Overflow**: Tag `hedera`

---

## Security Best Practices

1. **Private Key Management**
   - Never commit `.env` file
   - Use hardware wallet for mainnet
   - Rotate keys regularly

2. **Multi-Sig Wallets**
   - Use Gnosis Safe or similar
   - Require 2-of-3 or 3-of-5 signatures
   - Document recovery procedures

3. **Gradual Rollout**
   - Start with low deposit limits
   - Gradually increase over time
   - Monitor for anomalies

4. **Emergency Procedures**
   - Document pause procedures
   - Test emergency withdrawal
   - Have recovery plan

---

## Next Steps

After successful deployment:

1. ✅ Test all core functions
2. ✅ Verify contracts on Hashscan
3. ✅ Configure oracles and bridges
4. ✅ Add initial strategies
5. ✅ Deploy frontend interface
6. ✅ Create demo video
7. ✅ Submit bounty application
8. ✅ Launch marketing campaign

---

## Resources

- **Hedera Docs**: https://docs.hedera.com
- **Hashscan Explorer**: https://hashscan.io
- **Hardhat Docs**: https://hardhat.org
- **Viem Docs**: https://viem.sh

---

**Good luck with your deployment! 🚀**

