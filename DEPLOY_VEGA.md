# VEGA Protocole Token Deployment Guide

## Token Information
- **Name**: VEGA Protocole Token
- **Symbol**: VEGA  
- **Total Supply**: 1,000,000,000 (1 Billion)
- **Decimals**: 18
- **Owner**: 0x232a3f981F3347a9DCCd446c81CEc1d6B120AAF6
- **Website**: www.vega-dev.com
- **Contact**: brahim@vega-dev.com

## Pre-Deployment Checklist

### 1. Environment Setup
- [ ] Private key is set in `.env` file
- [ ] RPC URLs are configured for Base and BSC
- [ ] API keys for Basescan and BSCscan are set

### 2. Verify Configuration
```bash
# Check your .env file contains:
PRIVATE_KEY=your_private_key_here
BASESCAN_API_KEY=your_basescan_api_key
BSCSCAN_API_KEY=your_bscscan_api_key
```

### 3. Fund Deployer Wallet
- [ ] Base Mainnet: Need ~0.01 ETH for deployment
- [ ] BSC Mainnet: Need ~0.05 BNB for deployment

## Deployment Commands

### Deploy to Base Mainnet
```bash
# Deploy and verify on Base
forge script script/DeployVEGA.s.sol:DeployVEGA \
    --rpc-url $BASE_RPC_URL \
    --broadcast \
    --verify \
    --etherscan-api-key $BASESCAN_API_KEY \
    -vvvv
```

### Deploy to BSC Mainnet
```bash
# Deploy and verify on BSC
forge script script/DeployVEGA.s.sol:DeployVEGA \
    --rpc-url $BSC_RPC_URL \
    --broadcast \
    --verify \
    --etherscan-api-key $BSCSCAN_API_KEY \
    -vvvv
```

### Test Deployment (Base Sepolia)
```bash
# Test on Base Sepolia first
forge script script/DeployVEGA.s.sol:DeployVEGA \
    --rpc-url $BASE_SEPOLIA_RPC_URL \
    --broadcast \
    --verify \
    --etherscan-api-key $BASESCAN_API_KEY \
    -vvvv
```

### Test Deployment (BSC Testnet)
```bash
# Test on BSC Testnet
forge script script/DeployVEGA.s.sol:DeployVEGA \
    --rpc-url $BSC_TESTNET_RPC_URL \
    --broadcast \
    --verify \
    --etherscan-api-key $BSCSCAN_API_KEY \
    -vvvv
```

## Post-Deployment Steps

### 1. Verify Contract on Block Explorers
If automatic verification fails, manually verify:

**Base (Basescan)**:
1. Go to https://basescan.org/verifyContract
2. Enter contract address
3. Select compiler: v0.8.20
4. License: MIT
5. Upload flattened source code

**BSC (BSCscan)**:
1. Go to https://bscscan.com/verifyContract
2. Follow same steps as Base

### 2. Launch Trading
After adding liquidity on DODO:
```solidity
// Call from owner address
token.launch();
```

### 3. Enable Selling (Optional)
To allow selling (disables buy-only mode):
```solidity
// Must be called through timelock (48 hour delay)
token.setSellAllowed(true);
```

### 4. Add Liquidity on DODO
1. Go to DODO dashboard
2. Connect wallet (owner address)
3. Create pool with VEGA/USDC (Base) or VEGA/USDT (BSC)
4. Add initial liquidity

## Contract Addresses (After Deployment)

Deployment addresses will be saved to:
- Base: `deployments/VEGA_base-mainnet_8453.json`
- BSC: `deployments/VEGA_bsc-mainnet_56.json`

## Important Notes

1. **Buy-Only Mode**: Token starts in buy-only mode. Selling is disabled except for owner.
2. **Fees**: 3% buy fee, 5% sell fee - all go to owner address
3. **Anti-Bot**: Enabled with 30 second cooldown between transactions
4. **Limits**: 15% max transaction (150M VEGA), 20% max wallet (200M VEGA)
5. **Timelock**: 48-hour delay for critical functions
6. **Owner Privileges**: Owner can sell tokens and receives all fees

## Troubleshooting

### Verification Failed
```bash
# Flatten contract
forge flatten src/token/BuyOnlyToken.sol > BuyOnlyToken_flat.sol

# Remove duplicate license identifiers
# Upload to explorer manually
```

### Deployment Failed
- Check wallet has enough gas
- Verify private key is correct
- Ensure RPC URL is working

### Transaction Reverted
- Check gas price settings
- Verify network is not congested
- Try increasing gas limit

## Security Considerations

1. **Private Key**: Never share or commit your private key
2. **Ownership**: Timelock controls critical functions
3. **Auditing**: Consider professional audit before mainnet
4. **Testing**: Always test on testnet first

## Support

- Website: www.vega-dev.com
- Email: brahim@vega-dev.com
- Contract Developer: Windsurf AI Assistant

---

**DISCLAIMER**: This token has buy-only mechanics that prevent selling initially. Full disclosure to users is required. The owner has special privileges including the ability to sell tokens and receive all fees.
