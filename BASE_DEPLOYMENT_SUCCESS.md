# ✅ VEGA TOKEN SUCCESSFULLY DEPLOYED TO BASE MAINNET

## Deployment Date: October 4, 2024

## 🎯 Official Contract Addresses

### Main Contracts
- **VEGA Token**: `0x031Be022e82b95D9Ef9b34A2C70086E4C8Cc2777`
- **Timelock Controller**: `0xB6D08194A2c4a41ee353123ff56354fCE221BF79`
- **Vesting Contract**: `0x7bb98526cad48C142Adc9d7A29C2a4D394462C77`
- **Presale Contract**: `0x90c533D722b86bf7a1f46e0B6d4B43A1C75268b7`

## 📊 Token Configuration
- **Name**: VEGA Protocole Token
- **Symbol**: VEGA
- **Total Supply**: 1,000,000,000 VEGA
- **Decimals**: 18
- **Network**: Base Mainnet
- **Chain ID**: 8453

## 👤 Ownership
- **Owner**: `0x232a3f981F3347a9DCCd446c81CEc1d6B120AAF6`
- **Fee Recipient**: Owner address (receives all fees)

## 💰 Token Distribution
- **Owner**: 500,000,000 VEGA (50%)
- **Presale**: 200,000,000 VEGA (20%)
- **Vesting**: 300,000,000 VEGA (30%)

## ⚙️ Current Settings
- **Buy Fee**: 3%
- **Sell Fee**: 5%
- **Max Transaction**: 15% (150,000,000 VEGA)
- **Max Wallet**: 20% (200,000,000 VEGA)
- **Anti-Bot**: Active (30s cooldown, 1 tx per block)
- **Selling**: DISABLED (Buy-only mode active)
- **Owner Can Sell**: YES (Whitelisted)

## 🔗 View on Block Explorer
- **Token Contract**: https://basescan.org/address/0x031Be022e82b95D9Ef9b34A2C70086E4C8Cc2777
- **Timelock**: https://basescan.org/address/0xB6D08194A2c4a41ee353123ff56354fCE221BF79
- **Vesting**: https://basescan.org/address/0x7bb98526cad48C142Adc9d7A29C2a4D394462C77
- **Presale**: https://basescan.org/address/0x90c533D722b86bf7a1f46e0B6d4B43A1C75268b7

## ⚡ Next Steps

### 1. Verify Contracts on Basescan
```bash
forge verify-contract \
    --chain-id 8453 \
    --num-of-optimizations 200 \
    --constructor-args $(cast abi-encode "constructor(string,string,uint256,address,address,address)" "VEGA Protocole Token" "VEGA" 1000000000000000000000000000 0x232a3f981F3347a9DCCd446c81CEc1d6B120AAF6 0x232a3f981F3347a9DCCd446c81CEc1d6B120AAF6 0x232a3f981F3347a9DCCd446c81CEc1d6B120AAF6) \
    --etherscan-api-key $BASESCAN_API_KEY \
    0x031Be022e82b95D9Ef9b34A2C70086E4C8Cc2777 \
    src/token/BuyOnlyToken.sol:BuyOnlyToken
```

### 2. Add Liquidity on DODO
1. Go to DODO Dashboard
2. Connect your owner wallet
3. Create VEGA/USDC pool
4. Add initial liquidity

### 3. Launch Trading (After Liquidity)
From owner address, call:
```javascript
token.launch()
```

### 4. Enable Selling (Optional)
Through timelock (48hr delay):
```javascript
token.setSellAllowed(true)
```

## 📝 Important Notes

1. **Trading NOT Started**: You must call `launch()` after adding liquidity
2. **Buy-Only Mode**: Users can buy but cannot sell (except owner)
3. **No Liquidity Added**: Use DODO dashboard to add liquidity
4. **Timelock Delay**: 48 hours for critical changes
5. **Owner Privileges**: Can sell, receives all fees, exempt from limits

## 🔒 Security Features
- ✅ Anti-bot protection active
- ✅ 48-hour timelock for governance
- ✅ Owner multisig recommended
- ✅ Buy-only mechanism prevents dumps
- ✅ Whitelist/blacklist functionality

## 📞 Contact
- Website: www.vega-dev.com
- Email: brahim@vega-dev.com
- Token Address: `0x031Be022e82b95D9Ef9b34A2C70086E4C8Cc2777`

---

**DEPLOYMENT STATUS**: ✅ SUCCESS ON BASE MAINNET

Save this file for your records!
