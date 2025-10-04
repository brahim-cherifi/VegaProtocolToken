// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import "@openzeppelin/contracts/access/AccessControl.sol";
import "@openzeppelin/contracts/utils/ReentrancyGuard.sol";

// ISwapRouter interface (simplified for compilation)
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

/**
 * @title BuybackContract
 * @notice Executes token buybacks from accumulated fees and burns or redistributes them
 */
contract BuybackContract is AccessControl, ReentrancyGuard {
    using SafeERC20 for IERC20;
    
    // Roles
    bytes32 public constant OPERATOR_ROLE = keccak256("OPERATOR_ROLE");
    bytes32 public constant EXECUTOR_ROLE = keccak256("EXECUTOR_ROLE");
    
    // Configuration
    IERC20 public immutable token;
    ISwapRouter public swapRouter;
    address public constant WETH_BASE = 0x4200000000000000000000000000000000000006;
    address public constant WBNB_BSC = 0xbb4CdB9CBd36B01bD1cBaEBF2De08d9173bc095c;
    
    // Buyback settings
    uint256 public minBuybackAmount = 0.1 ether;
    uint256 public maxSlippage = 300; // 3%
    uint24 public poolFee = 3000; // 0.3%
    
    // Distribution settings
    uint256 public burnPercentage = 5000; // 50%
    uint256 public treasuryPercentage = 3000; // 30%
    uint256 public rewardsPercentage = 2000; // 20%
    address public treasuryAddress;
    address public rewardsPool;
    
    // Tracking
    uint256 public totalBoughtBack;
    uint256 public totalBurned;
    uint256 public totalToTreasury;
    uint256 public totalToRewards;
    uint256 public lastBuybackTime;
    uint256 public buybackCooldown = 1 hours;
    
    // Events
    event BuybackExecuted(
        uint256 amountIn,
        uint256 amountOut,
        uint256 burned,
        uint256 toTreasury,
        uint256 toRewards
    );
    
    event SettingsUpdated(
        uint256 minAmount,
        uint256 maxSlippage,
        uint24 poolFee
    );
    
    event DistributionUpdated(
        uint256 burnPercentage,
        uint256 treasuryPercentage,
        uint256 rewardsPercentage
    );
    
    event AddressesUpdated(
        address treasury,
        address rewards,
        address router
    );
    
    constructor(
        address _token,
        address _swapRouter,
        address _treasury,
        address _rewardsPool
    ) {
        require(_token != address(0), "Invalid token");
        require(_swapRouter != address(0), "Invalid router");
        require(_treasury != address(0), "Invalid treasury");
        
        token = IERC20(_token);
        swapRouter = ISwapRouter(_swapRouter);
        treasuryAddress = _treasury;
        rewardsPool = _rewardsPool;
        
        _grantRole(DEFAULT_ADMIN_ROLE, msg.sender);
        _grantRole(OPERATOR_ROLE, msg.sender);
        _grantRole(EXECUTOR_ROLE, msg.sender);
    }
    
    /**
     * @notice Execute buyback with ETH/BNB
     * @param amountOutMinimum Minimum tokens to receive
     * @param deadline Transaction deadline
     */
    function executeBuyback(
        uint256 amountOutMinimum,
        uint256 deadline
    ) external payable nonReentrant onlyRole(EXECUTOR_ROLE) returns (uint256 amountOut) {
        require(msg.value >= minBuybackAmount, "Amount too small");
        require(
            block.timestamp >= lastBuybackTime + buybackCooldown,
            "Cooldown active"
        );
        
        // Determine WETH/WBNB based on chain
        address weth = block.chainid == 56 || block.chainid == 97 
            ? WBNB_BSC 
            : WETH_BASE;
        
        // Swap ETH/BNB for tokens
        ISwapRouter.ExactInputSingleParams memory params = ISwapRouter
            .ExactInputSingleParams({
                tokenIn: weth,
                tokenOut: address(token),
                fee: poolFee,
                recipient: address(this),
                deadline: deadline,
                amountIn: msg.value,
                amountOutMinimum: amountOutMinimum,
                sqrtPriceLimitX96: 0
            });
        
        amountOut = swapRouter.exactInputSingle{value: msg.value}(params);
        
        // Distribute bought tokens
        uint256 toBurn = (amountOut * burnPercentage) / 10000;
        uint256 toTreasury = (amountOut * treasuryPercentage) / 10000;
        uint256 toRewards = amountOut - toBurn - toTreasury;
        
        // Burn tokens
        if (toBurn > 0) {
            token.safeTransfer(address(0xdead), toBurn);
            totalBurned += toBurn;
        }
        
        // Send to treasury
        if (toTreasury > 0 && treasuryAddress != address(0)) {
            token.safeTransfer(treasuryAddress, toTreasury);
            totalToTreasury += toTreasury;
        }
        
        // Send to rewards pool
        if (toRewards > 0 && rewardsPool != address(0)) {
            token.safeTransfer(rewardsPool, toRewards);
            totalToRewards += toRewards;
        }
        
        // Update tracking
        totalBoughtBack += amountOut;
        lastBuybackTime = block.timestamp;
        
        emit BuybackExecuted(
            msg.value,
            amountOut,
            toBurn,
            toTreasury,
            toRewards
        );
    }
    
    /**
     * @notice Execute buyback with ERC20 tokens (USDC/USDT)
     * @param tokenIn Input token address
     * @param amountIn Amount of input tokens
     * @param amountOutMinimum Minimum tokens to receive
     * @param deadline Transaction deadline
     */
    function executeBuybackWithToken(
        address tokenIn,
        uint256 amountIn,
        uint256 amountOutMinimum,
        uint256 deadline
    ) external nonReentrant onlyRole(EXECUTOR_ROLE) returns (uint256 amountOut) {
        require(tokenIn != address(token), "Cannot buyback with same token");
        require(amountIn > 0, "Invalid amount");
        require(
            block.timestamp >= lastBuybackTime + buybackCooldown,
            "Cooldown active"
        );
        
        // Transfer tokens from sender
        IERC20(tokenIn).safeTransferFrom(msg.sender, address(this), amountIn);
        
        // Approve router
        SafeERC20.forceApprove(IERC20(tokenIn), address(swapRouter), amountIn);
        
        // Swap tokens
        ISwapRouter.ExactInputSingleParams memory params = ISwapRouter
            .ExactInputSingleParams({
                tokenIn: tokenIn,
                tokenOut: address(token),
                fee: poolFee,
                recipient: address(this),
                deadline: deadline,
                amountIn: amountIn,
                amountOutMinimum: amountOutMinimum,
                sqrtPriceLimitX96: 0
            });
        
        amountOut = swapRouter.exactInputSingle(params);
        
        // Distribute (same as above)
        uint256 toBurn = (amountOut * burnPercentage) / 10000;
        uint256 toTreasury = (amountOut * treasuryPercentage) / 10000;
        uint256 toRewards = amountOut - toBurn - toTreasury;
        
        if (toBurn > 0) {
            token.safeTransfer(address(0xdead), toBurn);
            totalBurned += toBurn;
        }
        
        if (toTreasury > 0 && treasuryAddress != address(0)) {
            token.safeTransfer(treasuryAddress, toTreasury);
            totalToTreasury += toTreasury;
        }
        
        if (toRewards > 0 && rewardsPool != address(0)) {
            token.safeTransfer(rewardsPool, toRewards);
            totalToRewards += toRewards;
        }
        
        totalBoughtBack += amountOut;
        lastBuybackTime = block.timestamp;
        
        emit BuybackExecuted(amountIn, amountOut, toBurn, toTreasury, toRewards);
    }
    
    /**
     * @notice Update buyback settings
     */
    function updateSettings(
        uint256 _minBuybackAmount,
        uint256 _maxSlippage,
        uint24 _poolFee,
        uint256 _cooldown
    ) external onlyRole(OPERATOR_ROLE) {
        require(_maxSlippage <= 1000, "Slippage too high"); // Max 10%
        require(_poolFee == 500 || _poolFee == 3000 || _poolFee == 10000, "Invalid fee");
        require(_cooldown <= 24 hours, "Cooldown too long");
        
        minBuybackAmount = _minBuybackAmount;
        maxSlippage = _maxSlippage;
        poolFee = _poolFee;
        buybackCooldown = _cooldown;
        
        emit SettingsUpdated(_minBuybackAmount, _maxSlippage, _poolFee);
    }
    
    /**
     * @notice Update distribution percentages
     */
    function updateDistribution(
        uint256 _burnPercentage,
        uint256 _treasuryPercentage,
        uint256 _rewardsPercentage
    ) external onlyRole(OPERATOR_ROLE) {
        require(
            _burnPercentage + _treasuryPercentage + _rewardsPercentage == 10000,
            "Invalid percentages"
        );
        
        burnPercentage = _burnPercentage;
        treasuryPercentage = _treasuryPercentage;
        rewardsPercentage = _rewardsPercentage;
        
        emit DistributionUpdated(_burnPercentage, _treasuryPercentage, _rewardsPercentage);
    }
    
    /**
     * @notice Update addresses
     */
    function updateAddresses(
        address _treasury,
        address _rewardsPool,
        address _swapRouter
    ) external onlyRole(DEFAULT_ADMIN_ROLE) {
        if (_treasury != address(0)) {
            treasuryAddress = _treasury;
        }
        if (_rewardsPool != address(0)) {
            rewardsPool = _rewardsPool;
        }
        if (_swapRouter != address(0)) {
            swapRouter = ISwapRouter(_swapRouter);
        }
        
        emit AddressesUpdated(_treasury, _rewardsPool, _swapRouter);
    }
    
    /**
     * @notice Calculate minimum output with slippage
     */
    function calculateMinimumOutput(
        uint256 expectedOutput
    ) external view returns (uint256) {
        return expectedOutput - (expectedOutput * maxSlippage / 10000);
    }
    
    /**
     * @notice Check if buyback can be executed
     */
    function canExecuteBuyback() external view returns (bool) {
        return block.timestamp >= lastBuybackTime + buybackCooldown;
    }
    
    /**
     * @notice Get buyback statistics
     */
    function getBuybackStats() external view returns (
        uint256 totalBought,
        uint256 totalBurnedAmount,
        uint256 totalTreasuryAmount,
        uint256 totalRewardsAmount,
        uint256 lastBuyback,
        uint256 nextBuyback
    ) {
        return (
            totalBoughtBack,
            totalBurned,
            totalToTreasury,
            totalToRewards,
            lastBuybackTime,
            lastBuybackTime + buybackCooldown
        );
    }
    
    /**
     * @notice Emergency token recovery
     */
    function emergencyRecovery(
        address tokenAddress,
        uint256 amount
    ) external onlyRole(DEFAULT_ADMIN_ROLE) {
        require(tokenAddress != address(token), "Cannot recover buyback token");
        IERC20(tokenAddress).safeTransfer(msg.sender, amount);
    }
    
    /**
     * @notice Receive ETH
     */
    receive() external payable {}
}
