// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "forge-std/Script.sol";
import "../src/token/VEGAToken.sol";
import "../src/governance/TimelockController.sol";
import "../src/utils/TokenVesting.sol";
import "../src/utils/TokenPresale.sol";
import "../src/integrations/UniswapV3Adapter.sol";

/**
 * @title Deploy VEGA Protocole Token
 * @notice Custom deployment script for VEGA token on Base and BSC
 * @dev No liquidity will be added - owner will use DODO dashboard
 */
contract DeployVEGA is Script {
    // Token configuration
    string constant TOKEN_NAME = "VEGA Protocole Token";
    string constant TOKEN_SYMBOL = "VEGA";
    uint256 constant TOTAL_SUPPLY = 1_000_000_000 * 10**18; // 1 billion tokens
    
    // Owner address (receives all fees and controls everything)
    address constant OWNER = 0x232a3f981F3347a9DCCd446c81CEc1d6B120AAF6;
    
    // Contracts
    VEGAToken public token;
    CustomTimelockController public timelock;
    TokenVesting public vesting;
    TokenPresale public presale;
    
    function run() external {
        // Get deployer private key
        uint256 deployerPrivateKey = vm.envUint("PRIVATE_KEY");
        address deployer = vm.addr(deployerPrivateKey);
        
        console2.log("==================================");
        console2.log("VEGA Protocole Token Deployment");
        console2.log("==================================");
        console2.log("Deployer:", deployer);
        console2.log("Owner:", OWNER);
        console2.log("Chain ID:", block.chainid);
        
        // Validate chain
        require(
            block.chainid == 8453 || // Base Mainnet
            block.chainid == 56 ||   // BSC Mainnet
            block.chainid == 84532 || // Base Sepolia (testnet)
            block.chainid == 97,     // BSC Testnet
            "Unsupported chain"
        );
        
        vm.startBroadcast(deployerPrivateKey);
        
        // 1. Deploy VEGA Token
        console2.log("\n1. Deploying VEGA Token...");
        token = new VEGAToken(
            TOKEN_NAME,
            TOKEN_SYMBOL,
            TOTAL_SUPPLY,
            OWNER,        // Owner address
            OWNER,        // Treasury (owner receives treasury fees)
            OWNER         // Buyback (owner receives buyback fees)
        );
        console2.log("   Token deployed at:", address(token));
        
        // 2. Deploy Timelock (with 48 hour delay for safety)
        console2.log("\n2. Deploying Timelock Controller...");
        address[] memory proposers = new address[](1);
        proposers[0] = OWNER;
        
        address[] memory executors = new address[](1);
        executors[0] = OWNER;
        
        timelock = new CustomTimelockController(
            2 days,      // Min delay
            proposers,   // Proposers
            executors,   // Executors
            OWNER        // Admin
        );
        console2.log("   Timelock deployed at:", address(timelock));
        
        // 3. Deploy Vesting (optional - for team/advisors)
        console2.log("\n3. Deploying Vesting Contract...");
        vesting = new TokenVesting(address(token));
        console2.log("   Vesting deployed at:", address(vesting));
        
        // 4. Deploy Presale (optional)
        console2.log("\n4. Deploying Presale Contract...");
        address paymentToken = getPaymentToken();
        presale = new TokenPresale(
            address(token),
            paymentToken,
            100 ether,     // Hard cap
            50 ether,      // Soft cap
            0.1 ether,     // Min contribution
            5 ether,       // Max contribution
            0.001 ether,   // Token price
            block.timestamp + 1 days,  // Start time
            block.timestamp + 8 days,  // End time
            TOTAL_SUPPLY * 20 / 100    // 20% for presale
        );
        console2.log("   Presale deployed at:", address(presale));
        
        // 5. Configure contracts
        console2.log("\n5. Configuring contracts...");
        
        // Set vesting and presale contracts
        token.setVestingContract(address(vesting));
        token.setPresaleContract(address(presale));
        
        // Exempt contracts from fees and limits
        token.setExemptions(address(presale), true, true);
        token.setExemptions(address(vesting), true, true);
        token.setExemptions(OWNER, true, true); // Owner is exempt
        
        // Configure anti-bot (production settings)
        token.setAntiBotSettings(
            200 gwei,     // Max gas price
            30 seconds,   // Cooldown time
            1             // Max tx per block
        );
        
        // Set limits (15% max tx, 20% max wallet)
        token.setLimits(
            TOTAL_SUPPLY * 15 / 100,  // 15% max transaction
            TOTAL_SUPPLY * 20 / 100   // 20% max wallet
        );
        
        // Transfer tokens for presale (20%)
        if (address(presale) != address(0)) {
            token.transfer(address(presale), TOTAL_SUPPLY * 20 / 100);
        }
        
        // Transfer tokens for vesting (30%)
        if (address(vesting) != address(0)) {
            token.transfer(address(vesting), TOTAL_SUPPLY * 30 / 100);
        }
        
        // 6. Transfer ownership to timelock (for safety)
        console2.log("\n6. Setting up governance...");
        
        // Grant admin role to timelock
        token.grantRole(token.ADMIN_ROLE(), address(timelock));
        
        // Transfer vesting ownership
        vesting.transferOwnership(address(timelock));
        
        // Transfer presale ownership
        presale.transferOwnership(address(timelock));
        
        // Keep operator role for owner (for emergency)
        token.grantRole(token.OPERATOR_ROLE(), OWNER);
        
        // 7. Final configuration
        console2.log("\n7. Final setup...");
        
        // Enable sell for owner (owner can always sell)
        token.setWhitelisted(OWNER, true);
        
        // Note: Not launching trading yet - owner will do this manually
        // Note: Not adding liquidity - owner will use DODO
        
        vm.stopBroadcast();
        
        // Log deployment summary
        logDeploymentSummary();
        
        // Save deployment addresses
        saveDeploymentAddresses();
    }
    
    function getPaymentToken() internal view returns (address) {
        if (block.chainid == 8453 || block.chainid == 84532) {
            // Base - USDC
            return 0x833589fCD6eDb6E08f4c7C32D4f71b54bdA02913;
        } else if (block.chainid == 56 || block.chainid == 97) {
            // BSC - USDT
            return 0x55d398326f99059fF775485246999027B3197955;
        }
        return address(0); // ETH for testing
    }
    
    function logDeploymentSummary() internal view {
        console2.log("\n==================================");
        console2.log("DEPLOYMENT SUMMARY");
        console2.log("==================================");
        console2.log("Token Name:", TOKEN_NAME);
        console2.log("Token Symbol:", TOKEN_SYMBOL);
        console2.log("Total Supply:", TOTAL_SUPPLY / 10**18, "VEGA");
        console2.log("Owner:", OWNER);
        console2.log("");
        console2.log("Contract Addresses:");
        console2.log("  Token:", address(token));
        console2.log("  Timelock:", address(timelock));
        console2.log("  Vesting:", address(vesting));
        console2.log("  Presale:", address(presale));
        console2.log("");
        console2.log("Token Distribution:");
        console2.log("  Owner: 50%");
        console2.log("  Presale: 20%");
        console2.log("  Vesting: 30%");
        console2.log("");
        console2.log("Fee Configuration:");
        console2.log("  Buy Fee: 3%");
        console2.log("  Sell Fee: 5%");
        console2.log("  All fees go to:", OWNER);
        console2.log("");
        console2.log("Limits:");
        console2.log("  Max Transaction: 15% (150,000,000 VEGA)");
        console2.log("  Max Wallet: 20% (200,000,000 VEGA)");
        console2.log("");
        console2.log("IMPORTANT NOTES:");
        console2.log("  1. Trading is NOT launched yet - call launch() when ready");
        console2.log("  2. Selling is disabled by default (buy-only mode)");
        console2.log("  3. Owner can sell tokens (whitelisted)");
        console2.log("  4. No liquidity added - use DODO dashboard");
        console2.log("  5. Timelock has 48-hour delay for safety");
        console2.log("==================================");
    }
    
    function saveDeploymentAddresses() internal {
        console2.log("\n==================================");
        console2.log("SAVE THESE ADDRESSES:");
        console2.log("==================================");
        console2.log("");
        console2.log("Network:", getNetworkName());
        console2.log("Chain ID:", block.chainid);
        console2.log("");
        console2.log("VEGA Token:", address(token));
        console2.log("Timelock:", address(timelock));
        console2.log("Vesting:", address(vesting));
        console2.log("Presale:", address(presale));
        console2.log("");
        console2.log("Deployed by:", msg.sender);
        console2.log("Deployed at:", block.timestamp);
        console2.log("==================================");
        
        // Note: File writing is restricted in Forge for security
        // Copy the addresses above and save them manually
    }
    
    function getNetworkName() internal view returns (string memory) {
        if (block.chainid == 8453) return "base-mainnet";
        if (block.chainid == 84532) return "base-sepolia";
        if (block.chainid == 56) return "bsc-mainnet";
        if (block.chainid == 97) return "bsc-testnet";
        return "unknown";
    }
}
