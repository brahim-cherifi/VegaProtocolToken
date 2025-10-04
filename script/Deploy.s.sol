// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "forge-std/Script.sol";
import "../src/token/BuyOnlyToken.sol";
import "../src/governance/TimelockController.sol";
import "../src/utils/TokenVesting.sol";
import "../src/utils/TokenPresale.sol";
import "../src/integrations/UniswapV3Adapter.sol";

contract Deploy is Script {
    // Deployment addresses
    BuyOnlyToken public token;
    CustomTimelockController public timelock;
    TokenVesting public vesting;
    TokenPresale public presale;
    UniswapV3Adapter public uniswapAdapter;
    
    // Configuration
    struct DeploymentConfig {
        string tokenName;
        string tokenSymbol;
        uint256 totalSupply;
        address owner;
        address treasury;
        address buyback;
        uint256 minDelay;
        address[] proposers;
        address[] executors;
        uint256 presaleHardCap;
        uint256 presaleSoftCap;
        uint256 presaleMinContribution;
        uint256 presaleMaxContribution;
        uint256 presaleTokenPrice;
        uint256 presaleStartTime;
        uint256 presaleEndTime;
        uint256 presaleTokensForSale;
        address paymentToken;
        address positionManager;
        address swapRouter;
    }
    
    function run() external {
        uint256 deployerPrivateKey = vm.envUint("PRIVATE_KEY");
        address deployer = vm.addr(deployerPrivateKey);
        
        console2.log("Deploying contracts with deployer:", deployer);
        console2.log("Deployer balance:", deployer.balance);
        
        // Get chain-specific configuration
        DeploymentConfig memory config = getChainConfig();
        
        vm.startBroadcast(deployerPrivateKey);
        
        // 1. Deploy Token
        deployToken(config);
        
        // 2. Deploy Timelock
        deployTimelock(config);
        
        // 3. Deploy Vesting
        deployVesting();
        
        // 4. Deploy Presale
        deployPresale(config);
        
        // 5. Deploy Uniswap Adapter
        deployUniswapAdapter(config);
        
        // 6. Configure contracts
        configureContracts(config);
        
        // 7. Transfer ownership to timelock
        transferOwnership();
        
        vm.stopBroadcast();
        
        // Log deployment addresses
        logDeploymentAddresses();
        
        // Save deployment data
        saveDeploymentData();
    }
    
    function getChainConfig() internal view returns (DeploymentConfig memory) {
        DeploymentConfig memory config;
        
        // Common configuration
        config.tokenName = vm.envString("TOKEN_NAME");
        config.tokenSymbol = vm.envString("TOKEN_SYMBOL");
        config.totalSupply = vm.envUint("TOTAL_SUPPLY") * 10**18;
        config.owner = vm.envAddress("OWNER_MULTISIG");
        config.treasury = vm.envAddress("TREASURY_ADDRESS");
        config.buyback = vm.envAddress("BUYBACK_ADDRESS");
        config.minDelay = 2 days;
        
        // Proposers and executors for timelock
        config.proposers = new address[](1);
        config.proposers[0] = config.owner;
        config.executors = new address[](1);
        config.executors[0] = config.owner;
        
        // Presale configuration
        config.presaleHardCap = vm.envUint("PRESALE_HARD_CAP") * 10**18;
        config.presaleSoftCap = vm.envUint("PRESALE_SOFT_CAP") * 10**18;
        config.presaleMinContribution = vm.envUint("PRESALE_MIN_CONTRIBUTION") * 10**18;
        config.presaleMaxContribution = vm.envUint("PRESALE_MAX_CONTRIBUTION") * 10**18;
        config.presaleTokenPrice = vm.envUint("INITIAL_PRICE_USD") * 10**15; // Price in USD with 18 decimals
        config.presaleStartTime = block.timestamp + 1 days;
        config.presaleEndTime = block.timestamp + 8 days;
        config.presaleTokensForSale = (config.totalSupply * 20) / 100; // 20% for presale
        
        // Chain-specific configuration
        uint256 chainId = block.chainid;
        
        if (chainId == 8453 || chainId == 84531) { // Base Mainnet or Base Goerli
            console2.log("Configuring for Base");
            config.paymentToken = 0x833589fCD6eDb6E08f4c7C32D4f71b54bdA02913; // USDC on Base
            config.positionManager = 0x03a520b32C04BF3bEEf7BEb72E919cf822Ed34f1;
            config.swapRouter = 0x2626664c2603336E57B271c5C0b26F421741e481;
        } else if (chainId == 56 || chainId == 97) { // BSC Mainnet or Testnet
            console2.log("Configuring for BSC");
            config.paymentToken = 0x55d398326f99059fF775485246999027B3197955; // USDT on BSC
            config.positionManager = 0x7b8A01B39D58278b5DE7e48c8449c9f4F5170613;
            config.swapRouter = 0xB971eF87ede563556b2ED4b1C0b0019111Dd85d2;
        } else {
            // Local/test configuration
            console2.log("Configuring for local/test");
            config.paymentToken = address(0); // ETH for local testing
            config.positionManager = address(1);
            config.swapRouter = address(2);
        }
        
        return config;
    }
    
    function deployToken(DeploymentConfig memory config) internal {
        console2.log("Deploying BuyOnlyToken...");
        
        token = new BuyOnlyToken(
            config.tokenName,
            config.tokenSymbol,
            config.totalSupply,
            msg.sender, // Initial owner (will transfer to timelock)
            config.treasury,
            config.buyback
        );
        
        console2.log("Token deployed at:", address(token));
    }
    
    function deployTimelock(DeploymentConfig memory config) internal {
        console2.log("Deploying TimelockController...");
        
        timelock = new CustomTimelockController(
            config.minDelay,
            config.proposers,
            config.executors,
            config.owner
        );
        
        console2.log("Timelock deployed at:", address(timelock));
    }
    
    function deployVesting() internal {
        console2.log("Deploying TokenVesting...");
        
        vesting = new TokenVesting(address(token));
        
        console2.log("Vesting deployed at:", address(vesting));
    }
    
    function deployPresale(DeploymentConfig memory config) internal {
        console2.log("Deploying TokenPresale...");
        
        presale = new TokenPresale(
            address(token),
            config.paymentToken,
            config.presaleHardCap,
            config.presaleSoftCap,
            config.presaleMinContribution,
            config.presaleMaxContribution,
            config.presaleTokenPrice,
            config.presaleStartTime,
            config.presaleEndTime,
            config.presaleTokensForSale
        );
        
        console2.log("Presale deployed at:", address(presale));
    }
    
    function deployUniswapAdapter(DeploymentConfig memory config) internal {
        console2.log("Deploying UniswapV3Adapter...");
        
        // Skip if addresses are not real (local testing)
        if (config.positionManager == address(1)) {
            console2.log("Skipping UniswapV3Adapter deployment for local testing");
            return;
        }
        
        uniswapAdapter = new UniswapV3Adapter(
            config.positionManager,
            config.swapRouter
        );
        
        console2.log("UniswapV3Adapter deployed at:", address(uniswapAdapter));
    }
    
    function configureContracts(DeploymentConfig memory config) internal {
        console2.log("Configuring contracts...");
        
        // Configure token
        token.setVestingContract(address(vesting));
        token.setPresaleContract(address(presale));
        
        // Set exemptions for presale and vesting
        token.setExemptions(address(presale), true, true);
        token.setExemptions(address(vesting), true, true);
        
        // Transfer tokens to presale
        token.transfer(address(presale), config.presaleTokensForSale);
        
        // Transfer tokens to vesting (30% for team/advisors)
        uint256 vestingAllocation = (config.totalSupply * 30) / 100;
        token.transfer(address(vesting), vestingAllocation);
        
        console2.log("Contracts configured");
    }
    
    function transferOwnership() internal {
        console2.log("Transferring ownership to timelock...");
        
        // Grant roles to timelock
        token.grantRole(token.DEFAULT_ADMIN_ROLE(), address(timelock));
        token.grantRole(token.ADMIN_ROLE(), address(timelock));
        
        // Renounce deployer roles (keep one admin for emergency)
        // In production, should renounce all after verification
        
        // Transfer vesting ownership
        vesting.transferOwnership(address(timelock));
        
        // Transfer presale ownership  
        presale.transferOwnership(address(timelock));
        
        console2.log("Ownership transferred to timelock");
    }
    
    function logDeploymentAddresses() internal view {
        console2.log("==== Deployment Addresses ====");
        console2.log("Token:", address(token));
        console2.log("Timelock:", address(timelock));
        console2.log("Vesting:", address(vesting));
        console2.log("Presale:", address(presale));
        if (address(uniswapAdapter) != address(0)) {
            console2.log("UniswapV3Adapter:", address(uniswapAdapter));
        }
        console2.log("==============================");
    }
    
    function saveDeploymentData() internal {
        string memory deploymentData = string(abi.encodePacked(
            "{\n",
            '  "token": "', vm.toString(address(token)), '",\n',
            '  "timelock": "', vm.toString(address(timelock)), '",\n',
            '  "vesting": "', vm.toString(address(vesting)), '",\n',
            '  "presale": "', vm.toString(address(presale)), '",\n',
            '  "uniswapAdapter": "', vm.toString(address(uniswapAdapter)), '",\n',
            '  "chainId": ', vm.toString(block.chainid), ',\n',
            '  "blockNumber": ', vm.toString(block.number), '\n',
            "}"
        ));
        
        string memory filename = string(abi.encodePacked(
            "deployments/",
            vm.toString(block.chainid),
            "_deployment.json"
        ));
        
        vm.writeFile(filename, deploymentData);
        console2.log("Deployment data saved to:", filename);
    }
}
