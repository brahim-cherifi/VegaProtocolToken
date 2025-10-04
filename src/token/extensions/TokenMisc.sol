// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "@openzeppelin/contracts/access/AccessControl.sol";
import "@openzeppelin/contracts/token/ERC20/IERC20.sol";

/**
 * @title TokenMisc
 * @notice Additional features for the token including buyback, rewards, and utilities
 */
abstract contract TokenMisc is AccessControl {
    // ============ State Variables ============
    mapping(address => uint256) public lastTransferTimestamp;
    mapping(address => uint256) public pendingRewards;
    
    uint256 public totalRewardsDistributed;
    uint256 public minHoldingPeriod = 1 days;
    uint256 public rewardRate = 100; // 1% per period
    
    address public buybackContract;
    address public vestingContract;
    address public presaleContract;
    address public liquidityLocker;
    
    bool public rewardsEnabled;
    bool public buybackEnabled;
    
    // ============ Events ============
    event RewardsClaimed(address indexed user, uint256 amount);
    event BuybackExecuted(uint256 amount, uint256 burned);
    event ContractUpdated(string contractType, address newAddress);
    event RewardsSettingsUpdated(bool enabled, uint256 rate, uint256 period);
    
    // ============ Modifiers ============
    modifier onlyAdminOrOperator() {
        require(
            hasRole(DEFAULT_ADMIN_ROLE, msg.sender) || 
            hasRole(keccak256("OPERATOR_ROLE"), msg.sender),
            "Unauthorized"
        );
        _;
    }
    
    // ============ Contract Management ============
    
    /**
     * @notice Set the buyback contract address
     * @param _buyback Buyback contract address
     */
    function setBuybackContract(address _buyback) external onlyAdminOrOperator {
        buybackContract = _buyback;
        emit ContractUpdated("buyback", _buyback);
    }
    
    /**
     * @notice Set the vesting contract address
     * @param _vesting Vesting contract address
     */
    function setVestingContract(address _vesting) external onlyAdminOrOperator {
        vestingContract = _vesting;
        emit ContractUpdated("vesting", _vesting);
    }
    
    /**
     * @notice Set the presale contract address
     * @param _presale Presale contract address
     */
    function setPresaleContract(address _presale) external onlyAdminOrOperator {
        presaleContract = _presale;
        emit ContractUpdated("presale", _presale);
    }
    
    /**
     * @notice Set the liquidity locker contract address
     * @param _locker Liquidity locker contract address
     */
    function setLiquidityLocker(address _locker) external onlyAdminOrOperator {
        liquidityLocker = _locker;
        emit ContractUpdated("locker", _locker);
    }
    
    // ============ Rewards System ============
    
    /**
     * @notice Update rewards settings
     * @param _enabled Enable/disable rewards
     * @param _rate Reward rate in basis points
     * @param _period Minimum holding period
     */
    function setRewardsSettings(
        bool _enabled,
        uint256 _rate,
        uint256 _period
    ) external onlyAdminOrOperator {
        rewardsEnabled = _enabled;
        rewardRate = _rate;
        minHoldingPeriod = _period;
        emit RewardsSettingsUpdated(_enabled, _rate, _period);
    }
    
    /**
     * @notice Calculate pending rewards for a holder
     * @param _holder Address to check
     */
    function calculateRewards(address _holder) public view returns (uint256) {
        if (!rewardsEnabled) return 0;
        
        uint256 holdingPeriod = block.timestamp - lastTransferTimestamp[_holder];
        if (holdingPeriod < minHoldingPeriod) return 0;
        
        uint256 balance = IERC20(address(this)).balanceOf(_holder);
        uint256 periods = holdingPeriod / minHoldingPeriod;
        
        return (balance * rewardRate * periods) / 10000;
    }
    
    /**
     * @notice Claim accumulated rewards
     */
    function claimRewards() external {
        uint256 rewards = calculateRewards(msg.sender);
        require(rewards > 0, "No rewards");
        
        pendingRewards[msg.sender] = 0;
        lastTransferTimestamp[msg.sender] = block.timestamp;
        totalRewardsDistributed += rewards;
        
        // Transfer rewards (requires token minting capability or reward pool)
        // This is a simplified version - actual implementation would need reward pool
        emit RewardsClaimed(msg.sender, rewards);
    }
    
    // ============ Buyback Mechanism ============
    
    /**
     * @notice Enable or disable buyback
     * @param _enabled Whether buyback is enabled
     */
    function setBuybackEnabled(bool _enabled) external onlyAdminOrOperator {
        buybackEnabled = _enabled;
    }
    
    /**
     * @notice Execute buyback and burn
     * @param _amount Amount to buyback
     * @param _minReceived Minimum tokens to receive
     */
    function executeBuyback(
        uint256 _amount,
        uint256 _minReceived
    ) external onlyAdminOrOperator returns (uint256) {
        require(buybackEnabled, "Buyback disabled");
        require(buybackContract != address(0), "No buyback contract");
        
        // This would interact with DEX to buy tokens
        // Simplified version - actual implementation would use DEX router
        
        emit BuybackExecuted(_amount, _minReceived);
        return _minReceived;
    }
    
    // ============ Emergency Functions ============
    
    /**
     * @notice Emergency token recovery
     * @param _token Token to recover
     * @param _amount Amount to recover
     */
    function emergencyTokenRecovery(
        address _token,
        uint256 _amount
    ) external onlyRole(DEFAULT_ADMIN_ROLE) {
        require(_token != address(this), "Cannot recover native token");
        IERC20(_token).transfer(msg.sender, _amount);
    }
    
    /**
     * @notice Emergency ETH recovery
     */
    function emergencyETHRecovery() external onlyRole(DEFAULT_ADMIN_ROLE) {
        uint256 balance = address(this).balance;
        require(balance > 0, "No ETH to recover");
        payable(msg.sender).transfer(balance);
    }
    
    // ============ Utility Functions ============
    
    /**
     * @notice Check if an address is a contract
     * @param _addr Address to check
     */
    function isContract(address _addr) public view returns (bool) {
        uint32 size;
        assembly {
            size := extcodesize(_addr)
        }
        return (size > 0);
    }
    
    /**
     * @notice Update last transfer timestamp for rewards tracking
     * @param _holder Address to update
     */
    function _updateTransferTimestamp(address _holder) internal {
        if (rewardsEnabled) {
            lastTransferTimestamp[_holder] = block.timestamp;
        }
    }
}
