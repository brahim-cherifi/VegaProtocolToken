// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "forge-std/Script.sol";
import "../src/token/BuyOnlyToken.sol";
import "../src/integrations/UniswapV3Adapter.sol";
import "@openzeppelin/contracts/token/ERC20/IERC20.sol";

contract AddLiquidity is Script {
    // Addresses from deployment
    BuyOnlyToken public token;
    UniswapV3Adapter public uniswapAdapter;
    
    // Chain-specific addresses
    address public weth;
    address public router;
    address public factory;
    
    function run() external {
        uint256 deployerPrivateKey = vm.envUint("PRIVATE_KEY");
        address deployer = vm.addr(deployerPrivateKey);
        
        // Load deployment addresses
        loadDeploymentAddresses();
        
        // Get chain-specific addresses
        setupChainAddresses();
        
        console2.log("Adding liquidity with deployer:", deployer);
        
        vm.startBroadcast(deployerPrivateKey);
        
        // 1. Create Uniswap V3 concentrated liquidity position
        if (address(uniswapAdapter) != address(0)) {
            addUniswapV3Liquidity();
        }
        
        // 2. Set liquidity pool in token contract
        configureLiquidityPools();
        
        // 3. Enable trading
        enableTrading();
        
        vm.stopBroadcast();
        
        console2.log("Liquidity added successfully");
    }
    
    function loadDeploymentAddresses() internal {
        // Load from deployment file
        string memory filename = string(abi.encodePacked(
            "deployments/",
            vm.toString(block.chainid),
            "_deployment.json"
        ));
        
        string memory json = vm.readFile(filename);
        
        token = BuyOnlyToken(vm.parseJsonAddress(json, ".token"));
        uniswapAdapter = UniswapV3Adapter(vm.parseJsonAddress(json, ".uniswapAdapter"));
        
        console2.log("Loaded token address:", address(token));
        console2.log("Loaded adapter address:", address(uniswapAdapter));
    }
    
    function setupChainAddresses() internal {
        uint256 chainId = block.chainid;
        
        if (chainId == 8453) { // Base Mainnet
            weth = 0x4200000000000000000000000000000000000006; // WETH on Base
            router = 0x2626664c2603336E57B271c5C0b26F421741e481;
            factory = 0x33128a8fC17869897dcE68Ed026d694621f6FDfD;
        } else if (chainId == 84531) { // Base Goerli
            weth = 0x4200000000000000000000000000000000000006;
            router = 0x2626664c2603336E57B271c5C0b26F421741e481;
            factory = 0x33128a8fC17869897dcE68Ed026d694621f6FDfD;
        } else if (chainId == 56) { // BSC Mainnet
            weth = 0xbb4CdB9CBd36B01bD1cBaEBF2De08d9173bc095c; // WBNB
            router = 0xB971eF87ede563556b2ED4b1C0b0019111Dd85d2;
            factory = 0xdB1d10011AD0Ff90774D0C6Bb92e5C5c8b4461F7;
        } else if (chainId == 97) { // BSC Testnet
            weth = 0xae13d989daC2f0dEbFf460aC112a837C89BAa7cd; // WBNB testnet
            router = 0xB971eF87ede563556b2ED4b1C0b0019111Dd85d2;
            factory = 0xdB1d10011AD0Ff90774D0C6Bb92e5C5c8b4461F7;
        }
    }
    
    function addUniswapV3Liquidity() internal {
        console2.log("Adding Uniswap V3 liquidity...");
        
        uint256 tokenAmount = vm.envUint("INITIAL_LIQUIDITY_TOKENS") * 10**18;
        uint256 ethAmount = vm.envUint("INITIAL_LIQUIDITY_ETH") * 10**18;
        
        // Approve tokens
        token.approve(address(uniswapAdapter), tokenAmount);
        
        // Calculate initial price and tick range
        uint256 initialPrice = vm.envUint("INITIAL_PRICE_USD");
        
        // Calculate ticks for ±5% range (tight range for concentrated liquidity)
        (int24 tickLower, int24 tickUpper) = calculateOptimalTicks(initialPrice, 5);
        
        // Create position
        UniswapV3Adapter.PositionParams memory params = UniswapV3Adapter.PositionParams({
            token0: address(token) < weth ? address(token) : weth,
            token1: address(token) < weth ? weth : address(token),
            fee: 3000, // 0.3% fee tier
            tickLower: tickLower,
            tickUpper: tickUpper,
            amount0Desired: address(token) < weth ? tokenAmount : ethAmount,
            amount1Desired: address(token) < weth ? ethAmount : tokenAmount,
            amount0Min: 0,
            amount1Min: 0,
            deadline: block.timestamp + 3600
        });
        
        uint256 tokenId = uniswapAdapter.createPosition(params);
        
        console2.log("Created Uniswap V3 position with ID:", tokenId);
        console2.log("Token amount:", tokenAmount);
        console2.log("ETH amount:", ethAmount);
    }
    
    function calculateOptimalTicks(
        uint256 price,
        uint256 rangePercent
    ) internal pure returns (int24 tickLower, int24 tickUpper) {
        // Simplified calculation - would need proper math in production
        // This creates a range around the target price
        
        // Calculate price bounds
        uint256 lowerPrice = (price * (100 - rangePercent)) / 100;
        uint256 upperPrice = (price * (100 + rangePercent)) / 100;
        
        // Convert to ticks (simplified - actual requires sqrt price math)
        // Tick spacing for 0.3% fee tier is 60
        int24 tickSpacing = 60;
        
        // These are placeholder values - actual implementation needs proper tick math
        tickLower = -887220; // Corresponds to very low price
        tickUpper = 887220;  // Corresponds to very high price
        
        // Round to tick spacing
        tickLower = (tickLower / tickSpacing) * tickSpacing;
        tickUpper = (tickUpper / tickSpacing) * tickSpacing;
        
        return (tickLower, tickUpper);
    }
    
    function configureLiquidityPools() internal {
        console2.log("Configuring liquidity pools...");
        
        // Get pool address (would need to calculate actual pool address)
        address poolAddress = computePoolAddress();
        
        // Set as liquidity pool in token contract
        token.setLiquidityPool(poolAddress, true);
        
        console2.log("Liquidity pool configured:", poolAddress);
    }
    
    function computePoolAddress() internal view returns (address) {
        // Compute Uniswap V3 pool address
        // This is a simplified version - actual implementation needs CREATE2 calculation
        
        bytes32 POOL_INIT_CODE_HASH = 0xe34f199b19b2b4f47f68442619d555527d244f78a3297ea89325f843f87b8b54;
        
        address token0 = address(token) < weth ? address(token) : weth;
        address token1 = address(token) < weth ? weth : address(token);
        uint24 fee = 3000;
        
        bytes32 salt = keccak256(abi.encode(token0, token1, fee));
        
        return address(uint160(uint256(keccak256(abi.encodePacked(
            bytes1(0xff),
            factory,
            salt,
            POOL_INIT_CODE_HASH
        )))));
    }
    
    function enableTrading() internal {
        console2.log("Enabling trading...");
        
        // Launch trading (enables anti-bot protection)
        token.launch();
        
        // Note: Selling is still disabled by default
        // To enable selling, need to call token.setSellAllowed(true) through timelock
        
        console2.log("Trading enabled (buy-only mode active)");
        console2.log("To enable selling, execute setSellAllowed(true) through timelock");
    }
}
