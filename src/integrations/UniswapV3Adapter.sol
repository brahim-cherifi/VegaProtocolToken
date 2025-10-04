// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

// Import interfaces (simplified for compilation)
interface IUniswapV3Pool {
    function token0() external view returns (address);
    function token1() external view returns (address);
    function fee() external view returns (uint24);
}

interface INonfungiblePositionManager {
    struct MintParams {
        address token0;
        address token1;
        uint24 fee;
        int24 tickLower;
        int24 tickUpper;
        uint256 amount0Desired;
        uint256 amount1Desired;
        uint256 amount0Min;
        uint256 amount1Min;
        address recipient;
        uint256 deadline;
    }
    
    function mint(MintParams calldata params) external payable returns (
        uint256 tokenId,
        uint128 liquidity,
        uint256 amount0,
        uint256 amount1
    );
    
    struct IncreaseLiquidityParams {
        uint256 tokenId;
        uint256 amount0Desired;
        uint256 amount1Desired;
        uint256 amount0Min;
        uint256 amount1Min;
        uint256 deadline;
    }
    
    function increaseLiquidity(IncreaseLiquidityParams calldata params) external payable returns (
        uint128 liquidity,
        uint256 amount0,
        uint256 amount1
    );
    
    struct DecreaseLiquidityParams {
        uint256 tokenId;
        uint128 liquidity;
        uint256 amount0Min;
        uint256 amount1Min;
        uint256 deadline;
    }
    
    function decreaseLiquidity(DecreaseLiquidityParams calldata params) external payable returns (
        uint256 amount0,
        uint256 amount1
    );
    
    struct CollectParams {
        uint256 tokenId;
        address recipient;
        uint128 amount0Max;
        uint128 amount1Max;
    }
    
    function collect(CollectParams calldata params) external payable returns (
        uint256 amount0,
        uint256 amount1
    );
    
    function positions(uint256 tokenId) external view returns (
        uint96 nonce,
        address operator,
        address token0,
        address token1,
        uint24 fee,
        int24 tickLower,
        int24 tickUpper,
        uint128 liquidity,
        uint256 feeGrowthInside0LastX128,
        uint256 feeGrowthInside1LastX128,
        uint128 tokensOwed0,
        uint128 tokensOwed1
    );
    
    function transferFrom(address from, address to, uint256 tokenId) external;
    function safeTransferFrom(address from, address to, uint256 tokenId) external;
}

interface ISwapRouter {
    struct ExactInputSingleParams {
        address tokenIn;
        address tokenOut;
        uint24 fee;
        address recipient;
        uint256 deadline;
        uint256 amountIn;
        uint256 amountOutMinimum;
        uint160 sqrtPriceLimitX96;
    }
    
    function exactInputSingle(ExactInputSingleParams calldata params) external payable returns (uint256 amountOut);
}

import "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import "@openzeppelin/contracts/access/Ownable.sol";

/**
 * @title UniswapV3Adapter
 * @notice Helper contract for Uniswap V3 concentrated liquidity management
 */
contract UniswapV3Adapter is Ownable(msg.sender) {
    INonfungiblePositionManager public immutable positionManager;
    ISwapRouter public immutable swapRouter;
    
    // Base chain addresses
    address public constant POSITION_MANAGER_BASE = 0x03a520b32C04BF3bEEf7BEb72E919cf822Ed34f1;
    address public constant SWAP_ROUTER_BASE = 0x2626664c2603336E57B271c5C0b26F421741e481;
    
    // BSC addresses  
    address public constant POSITION_MANAGER_BSC = 0x7b8A01B39D58278b5DE7e48c8449c9f4F5170613;
    address public constant SWAP_ROUTER_BSC = 0xB971eF87ede563556b2ED4b1C0b0019111Dd85d2;
    
    uint24 public constant DEFAULT_FEE = 3000; // 0.3%
    int24 public constant TICK_SPACING = 60;
    
    struct PositionParams {
        address token0;
        address token1;
        uint24 fee;
        int24 tickLower;
        int24 tickUpper;
        uint256 amount0Desired;
        uint256 amount1Desired;
        uint256 amount0Min;
        uint256 amount1Min;
        uint256 deadline;
    }
    
    struct PositionInfo {
        uint256 tokenId;
        address token0;
        address token1;
        uint24 fee;
        int24 tickLower;
        int24 tickUpper;
        uint128 liquidity;
    }
    
    mapping(uint256 => PositionInfo) public positions;
    uint256[] public positionIds;
    
    event PositionCreated(
        uint256 indexed tokenId,
        address token0,
        address token1,
        uint128 liquidity,
        int24 tickLower,
        int24 tickUpper
    );
    
    event LiquidityAdded(uint256 indexed tokenId, uint128 liquidity);
    event LiquidityRemoved(uint256 indexed tokenId, uint128 liquidity);
    event FeesCollected(uint256 indexed tokenId, uint256 amount0, uint256 amount1);
    
    constructor(address _positionManager, address _swapRouter) {
        require(_positionManager != address(0), "Invalid position manager");
        require(_swapRouter != address(0), "Invalid swap router");
        
        positionManager = INonfungiblePositionManager(_positionManager);
        swapRouter = ISwapRouter(_swapRouter);
    }
    
    /**
     * @notice Create a concentrated liquidity position
     * @param params Position parameters
     * @return tokenId The ID of the created position NFT
     */
    function createPosition(
        PositionParams memory params
    ) external onlyOwner returns (uint256 tokenId) {
        // Approve tokens
        IERC20(params.token0).approve(address(positionManager), params.amount0Desired);
        IERC20(params.token1).approve(address(positionManager), params.amount1Desired);
        
        // Create position
        INonfungiblePositionManager.MintParams memory mintParams = 
            INonfungiblePositionManager.MintParams({
                token0: params.token0,
                token1: params.token1,
                fee: params.fee,
                tickLower: params.tickLower,
                tickUpper: params.tickUpper,
                amount0Desired: params.amount0Desired,
                amount1Desired: params.amount1Desired,
                amount0Min: params.amount0Min,
                amount1Min: params.amount1Min,
                recipient: address(this),
                deadline: params.deadline
            });
        
        uint128 liquidity;
        uint256 amount0;
        uint256 amount1;
        (tokenId, liquidity, amount0, amount1) = positionManager.mint(mintParams);
        
        // Store position info
        address token0;
        address token1;
        uint24 fee;
        int24 tickLower;
        int24 tickUpper;
        (, , token0, token1, fee, tickLower, tickUpper, liquidity, , , , ) = 
            positionManager.positions(tokenId);
            
        positions[tokenId] = PositionInfo({
            tokenId: tokenId,
            token0: token0,
            token1: token1,
            fee: fee,
            tickLower: tickLower,
            tickUpper: tickUpper,
            liquidity: liquidity
        });
        
        positionIds.push(tokenId);
        
        emit PositionCreated(tokenId, token0, token1, liquidity, tickLower, tickUpper);
        
        // Refund unused tokens
        if (amount0 < params.amount0Desired) {
            IERC20(params.token0).transfer(msg.sender, params.amount0Desired - amount0);
        }
        if (amount1 < params.amount1Desired) {
            IERC20(params.token1).transfer(msg.sender, params.amount1Desired - amount1);
        }
    }
    
    /**
     * @notice Add liquidity to existing position
     * @param tokenId Position token ID
     * @param amount0Desired Amount of token0 to add
     * @param amount1Desired Amount of token1 to add
     */
    function addLiquidity(
        uint256 tokenId,
        uint256 amount0Desired,
        uint256 amount1Desired,
        uint256 amount0Min,
        uint256 amount1Min
    ) external onlyOwner {
        PositionInfo memory pos = positions[tokenId];
        require(pos.tokenId != 0, "Position not found");
        
        IERC20(pos.token0).approve(address(positionManager), amount0Desired);
        IERC20(pos.token1).approve(address(positionManager), amount1Desired);
        
        INonfungiblePositionManager.IncreaseLiquidityParams memory params =
            INonfungiblePositionManager.IncreaseLiquidityParams({
                tokenId: tokenId,
                amount0Desired: amount0Desired,
                amount1Desired: amount1Desired,
                amount0Min: amount0Min,
                amount1Min: amount1Min,
                deadline: block.timestamp + 3600
            });
        
        (uint128 liquidity, uint256 amount0, uint256 amount1) = 
            positionManager.increaseLiquidity(params);
        
        positions[tokenId].liquidity += liquidity;
        
        emit LiquidityAdded(tokenId, liquidity);
        
        // Refund unused tokens
        if (amount0 < amount0Desired) {
            IERC20(pos.token0).transfer(msg.sender, amount0Desired - amount0);
        }
        if (amount1 < amount1Desired) {
            IERC20(pos.token1).transfer(msg.sender, amount1Desired - amount1);
        }
    }
    
    /**
     * @notice Remove liquidity from position
     * @param tokenId Position token ID
     * @param liquidity Amount of liquidity to remove
     */
    function removeLiquidity(
        uint256 tokenId,
        uint128 liquidity,
        uint256 amount0Min,
        uint256 amount1Min
    ) external onlyOwner {
        PositionInfo memory pos = positions[tokenId];
        require(pos.tokenId != 0, "Position not found");
        require(pos.liquidity >= liquidity, "Insufficient liquidity");
        
        INonfungiblePositionManager.DecreaseLiquidityParams memory params =
            INonfungiblePositionManager.DecreaseLiquidityParams({
                tokenId: tokenId,
                liquidity: liquidity,
                amount0Min: amount0Min,
                amount1Min: amount1Min,
                deadline: block.timestamp + 3600
            });
        
        positionManager.decreaseLiquidity(params);
        positions[tokenId].liquidity -= liquidity;
        
        emit LiquidityRemoved(tokenId, liquidity);
    }
    
    /**
     * @notice Collect accumulated fees
     * @param tokenId Position token ID
     */
    function collectFees(uint256 tokenId) external onlyOwner {
        PositionInfo memory pos = positions[tokenId];
        require(pos.tokenId != 0, "Position not found");
        
        INonfungiblePositionManager.CollectParams memory params =
            INonfungiblePositionManager.CollectParams({
                tokenId: tokenId,
                recipient: msg.sender,
                amount0Max: type(uint128).max,
                amount1Max: type(uint128).max
            });
        
        (uint256 amount0, uint256 amount1) = positionManager.collect(params);
        
        emit FeesCollected(tokenId, amount0, amount1);
    }
    
    /**
     * @notice Calculate optimal tick range for concentrated liquidity
     * @param currentPrice Current price of the pool
     * @param rangePercent Percentage range around current price (e.g., 10 = ±10%)
     */
    function calculateTickRange(
        uint256 currentPrice,
        uint256 rangePercent
    ) external pure returns (int24 tickLower, int24 tickUpper) {
        require(rangePercent > 0 && rangePercent < 100, "Invalid range");
        
        // Calculate price range
        uint256 lowerPrice = (currentPrice * (100 - rangePercent)) / 100;
        uint256 upperPrice = (currentPrice * (100 + rangePercent)) / 100;
        
        // Convert prices to ticks (simplified - actual implementation needs sqrt price)
        tickLower = _priceToTick(lowerPrice);
        tickUpper = _priceToTick(upperPrice);
        
        // Round to tick spacing
        tickLower = (tickLower / TICK_SPACING) * TICK_SPACING;
        tickUpper = ((tickUpper / TICK_SPACING) + 1) * TICK_SPACING;
    }
    
    /**
     * @notice Convert price to tick (simplified)
     */
    function _priceToTick(uint256 price) private pure returns (int24) {
        // Simplified conversion - actual implementation requires complex math
        // This is a placeholder that would need proper implementation
        return int24(int256(price / 1e12));
    }
    
    /**
     * @notice Get all position IDs owned by this contract
     */
    function getPositionIds() external view returns (uint256[] memory) {
        return positionIds;
    }
    
    /**
     * @notice Emergency withdraw NFT position
     * @param tokenId Position token ID
     * @param recipient Address to send the NFT
     */
    function emergencyWithdraw(uint256 tokenId, address recipient) external onlyOwner {
        positionManager.safeTransferFrom(address(this), recipient, tokenId);
    }
    
    // Required for NFT receipt
    function onERC721Received(
        address,
        address,
        uint256,
        bytes calldata
    ) external pure returns (bytes4) {
        return this.onERC721Received.selector;
    }
}
