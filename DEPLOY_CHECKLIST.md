# Deployment Checklist

## Pre-Deployment Phase

### 1. Environment Setup ✓
- [ ] Install Foundry and verify version
  ```bash
  forge --version  # Should be 0.2.0 or higher
  ```
- [ ] Install Node.js dependencies
  ```bash
  npm install
  ```
- [ ] Configure `.env` file with all required variables
- [ ] Verify RPC endpoints are working
  ```bash
  cast chain-id --rpc-url $BASE_RPC_URL
  cast chain-id --rpc-url $BSC_RPC_URL
  ```

### 2. Wallet Preparation ✓
- [ ] Fund deployer wallet with native tokens (ETH for Base, BNB for BSC)
  - Base: Minimum 0.1 ETH recommended
  - BSC: Minimum 0.5 BNB recommended
- [ ] Verify deployer wallet balance
  ```bash
  cast balance $DEPLOYER_ADDRESS --rpc-url <network>
  ```
- [ ] Setup multisig wallet (Gnosis Safe recommended)
- [ ] Configure hardware wallet if using

### 3. Contract Configuration ✓
- [ ] Set token parameters in `.env`:
  - TOKEN_NAME
  - TOKEN_SYMBOL
  - TOTAL_SUPPLY
  - DECIMALS (should be 18)
- [ ] Configure addresses:
  - OWNER_MULTISIG
  - TREASURY_ADDRESS
  - BUYBACK_ADDRESS
- [ ] Set fee parameters:
  - BUY_FEE (300 = 3%)
  - SELL_FEE (500 = 5%)
- [ ] Configure anti-bot settings:
  - LAUNCH_BLOCKS
  - MAX_TX_PERCENT
  - MAX_WALLET_PERCENT

### 4. Testing ✓
- [ ] Run all tests locally
  ```bash
  forge test
  ```
- [ ] Run gas reports
  ```bash
  forge test --gas-report
  ```
- [ ] Run coverage
  ```bash
  forge coverage
  ```
- [ ] Verify all tests pass with > 95% coverage

### 5. Security Review ✓
- [ ] Run Slither analysis
  ```bash
  slither src/
  ```
- [ ] Review audit checklist
- [ ] Get team review of configuration
- [ ] Document any known issues

## Testnet Deployment

### 6. Deploy to Testnet ✓
- [ ] Deploy to Base Sepolia
  ```bash
  forge script script/Deploy.s.sol:Deploy --rpc-url base-sepolia --broadcast --verify
  ```
- [ ] Deploy to BSC Testnet
  ```bash
  forge script script/Deploy.s.sol:Deploy --rpc-url bsc-testnet --broadcast --verify
  ```
- [ ] Save deployment addresses
- [ ] Verify contracts on block explorer

### 7. Testnet Configuration ✓
- [ ] Add initial liquidity
  ```bash
  forge script script/AddLiquidity.s.sol:AddLiquidity --rpc-url <testnet> --broadcast
  ```
- [ ] Configure liquidity pools
- [ ] Test buy transactions
- [ ] Test sell blocking
- [ ] Enable sells through timelock
- [ ] Test complete flow

### 8. Testnet Validation ✓
- [ ] Verify token metadata correct
- [ ] Check initial supply distribution
- [ ] Test presale flow
- [ ] Test vesting schedules
- [ ] Verify fee collection
- [ ] Test emergency functions
- [ ] Monitor for 24-48 hours

## Mainnet Deployment

### 9. Final Preparation ⚠️
- [ ] Get final approval from all stakeholders
- [ ] Review mainnet configuration one more time
- [ ] Ensure deployer wallet funded (2x estimated gas)
- [ ] Prepare announcement materials
- [ ] Alert team and community of deployment time
- [ ] Have monitoring tools ready

### 10. Deploy Contracts 🚀

#### Base Mainnet
```bash
# Step 1: Deploy contracts
forge script script/Deploy.s.sol:Deploy \
  --rpc-url base \
  --broadcast \
  --verify \
  --slow \
  -vvvv

# Step 2: Verify deployment
cast code <TOKEN_ADDRESS> --rpc-url base

# Step 3: Save addresses
echo "BASE_TOKEN_ADDRESS=<address>" >> deployments/.env.base
```

#### BSC Mainnet
```bash
# Step 1: Deploy contracts
forge script script/Deploy.s.sol:Deploy \
  --rpc-url bsc \
  --broadcast \
  --verify \
  --slow \
  -vvvv

# Step 2: Verify deployment
cast code <TOKEN_ADDRESS> --rpc-url bsc

# Step 3: Save addresses
echo "BSC_TOKEN_ADDRESS=<address>" >> deployments/.env.bsc
```

### 11. Post-Deployment Configuration 🔧

- [ ] **Verify all contracts on block explorers**
  ```bash
  # Base
  forge verify-contract <address> BuyOnlyToken --chain base --watch
  
  # BSC
  forge verify-contract <address> BuyOnlyToken --chain bsc --watch
  ```

- [ ] **Transfer ownership to timelock**
  - Contracts should auto-transfer in deployment script
  - Verify: `cast call <TOKEN> "owner()(address)"`

- [ ] **Configure presale whitelist**
  ```bash
  cast send <PRESALE> "updateWhitelist(address[],bool)" "[addr1,addr2]" true
  ```

- [ ] **Setup vesting schedules**
  ```bash
  # Team vesting
  cast send <VESTING> "createVesting(address,uint256,uint256,uint256,uint256,bool)" \
    <beneficiary> <amount> <start> <cliff> <duration> true
  ```

### 12. Liquidity Addition 💧

- [ ] **Prepare liquidity amounts**
  - Calculate token amount based on initial price
  - Prepare ETH/BNB for pairing
  - Have extra for gas fees

- [ ] **Add Uniswap V3 liquidity**
  ```bash
  forge script script/AddLiquidity.s.sol:AddLiquidity \
    --rpc-url <network> \
    --broadcast \
    -vvvv
  ```

- [ ] **Verify pool creation**
  - Check pool address on Uniswap
  - Verify initial price is correct
  - Confirm liquidity range

- [ ] **Mark pool in token contract**
  ```bash
  cast send <TOKEN> "setLiquidityPool(address,bool)" <POOL_ADDRESS> true
  ```

### 13. Launch Trading 🎯

- [ ] **Enable anti-bot protection**
  ```bash
  cast send <TOKEN> "launch()" --rpc-url <network>
  ```

- [ ] **Monitor initial transactions**
  - Watch for bot activity
  - Check anti-bot is working
  - Monitor gas prices

- [ ] **Announce launch**
  - Post on social media
  - Update website
  - Notify community

### 14. Enable Selling (Timelock) ⏰

After stabilization period (recommended 24-48 hours):

- [ ] **Schedule sell enabling**
  ```bash
  # Calculate operation ID
  OPERATION_ID=$(cast call <TIMELOCK> "hashOperation(address,uint256,bytes,bytes32,bytes32)" \
    <TOKEN> 0 <setSellAllowed_data> 0x0 <salt>)
  
  # Schedule operation (2-day delay)
  cast send <TIMELOCK> "schedule(address,uint256,bytes,bytes32,bytes32,uint256)" \
    <TOKEN> 0 <setSellAllowed_data> 0x0 <salt> <delay>
  ```

- [ ] **Vote on operation (if multisig)**
  ```bash
  cast send <TIMELOCK> "voteOnOperation(bytes32)" <OPERATION_ID>
  ```

- [ ] **Wait for timelock delay**
  - Monitor: `cast call <TIMELOCK> "isOperationReady(bytes32)" <OPERATION_ID>`

- [ ] **Execute operation**
  ```bash
  cast send <TIMELOCK> "execute(address,uint256,bytes,bytes32,bytes32)" \
    <TOKEN> 0 <setSellAllowed_data> 0x0 <salt>
  ```

- [ ] **Verify sells enabled**
  ```bash
  cast call <TOKEN> "sellAllowed()(bool)" --rpc-url <network>
  ```

### 15. Post-Launch Monitoring 📊

- [ ] **Monitor token metrics**
  - Total holders
  - Trading volume
  - Price stability
  - Fee collection

- [ ] **Check contract health**
  - Gas usage patterns
  - Failed transactions
  - Event logs
  - Error rates

- [ ] **Community management**
  - Respond to questions
  - Address concerns
  - Update documentation

### 16. Security Monitoring 🔐

- [ ] **Setup monitoring alerts**
  - Large transfers
  - Ownership changes
  - Unusual patterns
  - Contract pauses

- [ ] **Regular audits**
  - Weekly security review
  - Monthly metrics review
  - Quarterly audit update

## Emergency Procedures 🚨

### If Issues Detected:

1. **Pause trading immediately**
   ```bash
   cast send <TOKEN> "pause()" --priority-fee 10gwei
   ```

2. **Communicate with community**
   - Post on all channels
   - Explain situation
   - Provide timeline

3. **Investigate and fix**
   - Identify root cause
   - Develop fix
   - Test thoroughly

4. **Resume with caution**
   - Unpause contract
   - Monitor closely
   - Document incident

## Important Reminders ⚠️

- **DO NOT** renounce ownership until fully tested and stable
- **DO NOT** enable sells without community notice
- **DO NOT** skip any security checks
- **ALWAYS** have team members ready during launch
- **ALWAYS** keep private keys secure
- **ALWAYS** double-check addresses before transactions

## Sign-off Requirements

Before mainnet deployment, confirm:

- [ ] All testnet tests passed
- [ ] Security audit completed (if applicable)
- [ ] Legal review completed
- [ ] Community informed
- [ ] Team briefed on procedures
- [ ] Emergency plan ready
- [ ] Monitoring tools active

**Deployment Lead:** _____________________

**Technical Lead:** _____________________

**Security Lead:** _____________________

**Date:** _____________________

---

## Post-Deployment Verification Commands

```bash
# Check token deployment
cast call <TOKEN> "name()(string)"
cast call <TOKEN> "symbol()(string)"
cast call <TOKEN> "totalSupply()(uint256)"
cast call <TOKEN> "owner()(address)"

# Check presale
cast call <PRESALE> "hardCap()(uint256)"
cast call <PRESALE> "totalRaised()(uint256)"

# Check vesting
cast call <VESTING> "totalAllocated()(uint256)"

# Check timelock
cast call <TIMELOCK> "getMinDelay()(uint256)"

# Check liquidity
cast call <TOKEN> "isLiquidityPool(address)(bool)" <POOL>

# Check sell status
cast call <TOKEN> "sellAllowed()(bool)"
```
