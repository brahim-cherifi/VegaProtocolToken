// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "@openzeppelin/contracts/access/Ownable.sol";

/**
 * @title AntiBot
 * @notice Anti-bot and anti-sniper protection mechanisms
 */
abstract contract AntiBot is Ownable {
    // ============ State Variables ============
    bool private antiBotEnabled;
    uint256 private antiBotDuration = 3; // blocks
    uint256 private antiBotEndBlock;
    
    uint256 public maxGasPrice = 200 gwei;
    uint256 public cooldownTime = 30 seconds; // Production setting: 30 seconds
    uint256 public maxTxPerBlock = 1; // Production setting: 1 transaction per block
    
    mapping(address => uint256) public lastTxBlock;
    mapping(address => uint256) public lastTxTimestamp;
    mapping(address => uint256) public txCount;
    mapping(uint256 => mapping(address => uint256)) public txPerBlock;
    
    // ============ Events ============
    event AntiBotEnabled(uint256 duration);
    event AntiBotDisabled();
    event AntiBotSettingsUpdated(uint256 maxGas, uint256 cooldown, uint256 maxTxBlock);
    event BotDetected(address bot, string reason);
    
    // ============ Modifiers ============
    modifier antiBotCheck(address from, address to) {
        if (antiBotEnabled && block.number < antiBotEndBlock) {
            _performAntiBotCheck(from, to);
        }
        _;
    }
    
    // ============ Admin Functions ============
    
    /**
     * @notice Enable anti-bot protection
     */
    function _enableAntiBot() internal {
        antiBotEnabled = true;
        antiBotEndBlock = block.number + antiBotDuration;
        emit AntiBotEnabled(antiBotDuration);
    }
    
    /**
     * @notice Disable anti-bot protection
     */
    function disableAntiBot() external onlyOwner {
        antiBotEnabled = false;
        antiBotEndBlock = 0;
        emit AntiBotDisabled();
    }
    
    /**
     * @notice Update anti-bot settings
     * @param _maxGas Maximum gas price allowed
     * @param _cooldown Cooldown between transactions
     * @param _maxTxBlock Max transactions per block
     */
    function setAntiBotSettings(
        uint256 _maxGas,
        uint256 _cooldown,
        uint256 _maxTxBlock
    ) external onlyOwner {
        maxGasPrice = _maxGas;
        cooldownTime = _cooldown;
        maxTxPerBlock = _maxTxBlock;
        emit AntiBotSettingsUpdated(_maxGas, _cooldown, _maxTxBlock);
    }
    
    /**
     * @notice Set anti-bot duration in blocks
     * @param _duration Duration in blocks
     */
    function setAntiBotDuration(uint256 _duration) external onlyOwner {
        require(_duration <= 100, "Duration too long");
        antiBotDuration = _duration;
    }
    
    // ============ Internal Functions ============
    
    /**
     * @notice Perform anti-bot checks
     * @param from Sender address
     * @param to Recipient address
     */
    function _performAntiBotCheck(address from, address to) private {
        // Gas price check
        if (tx.gasprice > maxGasPrice) {
            emit BotDetected(from, "High gas price");
            revert("Gas price too high");
        }
        
        // Cooldown check
        if (lastTxTimestamp[from] > 0) {
            require(
                block.timestamp >= lastTxTimestamp[from] + cooldownTime,
                "Cooldown active"
            );
        }
        
        // Max tx per block check
        if (txPerBlock[block.number][from] >= maxTxPerBlock) {
            emit BotDetected(from, "Too many tx in block");
            revert("Too many transactions");
        }
        
        // Update tracking
        lastTxBlock[from] = block.number;
        lastTxTimestamp[from] = block.timestamp;
        txCount[from]++;
        txPerBlock[block.number][from]++;
        
        // Same for recipient if not a contract
        if (!_isContract(to)) {
            lastTxBlock[to] = block.number;
            lastTxTimestamp[to] = block.timestamp;
            txPerBlock[block.number][to]++;
        }
    }
    
    /**
     * @notice Check if address is a contract
     * @param addr Address to check
     */
    function _isContract(address addr) private view returns (bool) {
        uint32 size;
        assembly {
            size := extcodesize(addr)
        }
        return (size > 0);
    }
    
    /**
     * @notice Internal check for anti-bot status
     */
    function _isAntiBotEnabled() internal view returns (bool) {
        return antiBotEnabled && block.number < antiBotEndBlock;
    }
    
    /**
     * @notice Anti-bot check hook for transfers
     * @param from Sender address
     * @param to Recipient address
     * @param amount Transfer amount
     */
    function _antiBotCheck(
        address from,
        address to,
        uint256 amount
    ) internal {
        if (antiBotEnabled && block.number < antiBotEndBlock) {
            _performAntiBotCheck(from, to);
        }
    }
    
    // ============ View Functions ============
    
    /**
     * @notice Check if anti-bot is currently active
     */
    function isAntiBotActive() external view returns (bool) {
        return antiBotEnabled && block.number < antiBotEndBlock;
    }
    
    /**
     * @notice Get remaining anti-bot blocks
     */
    function antiBotBlocksRemaining() external view returns (uint256) {
        if (!antiBotEnabled || block.number >= antiBotEndBlock) {
            return 0;
        }
        return antiBotEndBlock - block.number;
    }
    
    /**
     * @notice Check if an address is likely a bot
     * @param addr Address to check
     */
    function isProbableBot(address addr) external view returns (bool) {
        return txCount[addr] > 10 && 
               txPerBlock[lastTxBlock[addr]][addr] > 1;
    }
}
