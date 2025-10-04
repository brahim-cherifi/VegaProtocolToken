// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import "@openzeppelin/contracts/token/ERC721/IERC721.sol";
import "@openzeppelin/contracts/access/Ownable.sol";
import "@openzeppelin/contracts/utils/ReentrancyGuard.sol";

/**
 * @title LiquidityLocker
 * @notice Locks liquidity tokens (LP tokens or NFT positions) for a specified duration
 */
contract LiquidityLocker is Ownable, ReentrancyGuard {
    using SafeERC20 for IERC20;
    
    struct LockInfo {
        address token;
        uint256 amount;
        uint256 unlockTime;
        address beneficiary;
        bool isNFT;
        uint256 nftTokenId;
        bool withdrawn;
    }
    
    uint256 public lockIdCounter;
    mapping(uint256 => LockInfo) public locks;
    mapping(address => uint256[]) public userLocks;
    mapping(address => uint256) public totalLockedByToken;
    
    uint256 public constant MIN_LOCK_DURATION = 30 days;
    uint256 public constant MAX_LOCK_DURATION = 1095 days; // 3 years
    uint256 public lockFee = 0.001 ether; // Fee for locking service
    address public feeRecipient;
    
    event TokensLocked(
        uint256 indexed lockId,
        address indexed token,
        address indexed beneficiary,
        uint256 amount,
        uint256 unlockTime
    );
    
    event NFTLocked(
        uint256 indexed lockId,
        address indexed nftContract,
        uint256 indexed tokenId,
        address beneficiary,
        uint256 unlockTime
    );
    
    event TokensUnlocked(
        uint256 indexed lockId,
        address indexed beneficiary,
        uint256 amount
    );
    
    event LockExtended(
        uint256 indexed lockId,
        uint256 newUnlockTime
    );
    
    event FeeUpdated(uint256 newFee);
    event FeeRecipientUpdated(address newRecipient);
    
    constructor(address _feeRecipient) Ownable(msg.sender) {
        require(_feeRecipient != address(0), "Invalid fee recipient");
        feeRecipient = _feeRecipient;
    }
    
    /**
     * @notice Lock ERC20 tokens
     * @param token Token to lock
     * @param amount Amount to lock
     * @param duration Lock duration in seconds
     * @param beneficiary Address that can withdraw after unlock
     */
    function lockTokens(
        address token,
        uint256 amount,
        uint256 duration,
        address beneficiary
    ) external payable nonReentrant returns (uint256 lockId) {
        require(token != address(0), "Invalid token");
        require(amount > 0, "Invalid amount");
        require(duration >= MIN_LOCK_DURATION, "Duration too short");
        require(duration <= MAX_LOCK_DURATION, "Duration too long");
        require(beneficiary != address(0), "Invalid beneficiary");
        require(msg.value >= lockFee, "Insufficient fee");
        
        // Transfer tokens to this contract
        IERC20(token).safeTransferFrom(msg.sender, address(this), amount);
        
        // Create lock
        lockId = ++lockIdCounter;
        locks[lockId] = LockInfo({
            token: token,
            amount: amount,
            unlockTime: block.timestamp + duration,
            beneficiary: beneficiary,
            isNFT: false,
            nftTokenId: 0,
            withdrawn: false
        });
        
        userLocks[beneficiary].push(lockId);
        totalLockedByToken[token] += amount;
        
        // Transfer fee
        if (lockFee > 0 && feeRecipient != address(0)) {
            payable(feeRecipient).transfer(lockFee);
        }
        
        // Refund excess ETH
        if (msg.value > lockFee) {
            payable(msg.sender).transfer(msg.value - lockFee);
        }
        
        emit TokensLocked(lockId, token, beneficiary, amount, locks[lockId].unlockTime);
    }
    
    /**
     * @notice Lock Uniswap V3 NFT position
     * @param nftContract NFT contract address
     * @param tokenId NFT token ID
     * @param duration Lock duration
     * @param beneficiary Beneficiary address
     */
    function lockNFT(
        address nftContract,
        uint256 tokenId,
        uint256 duration,
        address beneficiary
    ) external payable nonReentrant returns (uint256 lockId) {
        require(nftContract != address(0), "Invalid NFT contract");
        require(duration >= MIN_LOCK_DURATION, "Duration too short");
        require(duration <= MAX_LOCK_DURATION, "Duration too long");
        require(beneficiary != address(0), "Invalid beneficiary");
        require(msg.value >= lockFee, "Insufficient fee");
        
        // Transfer NFT to this contract
        IERC721(nftContract).transferFrom(msg.sender, address(this), tokenId);
        
        // Create lock
        lockId = ++lockIdCounter;
        locks[lockId] = LockInfo({
            token: nftContract,
            amount: 1,
            unlockTime: block.timestamp + duration,
            beneficiary: beneficiary,
            isNFT: true,
            nftTokenId: tokenId,
            withdrawn: false
        });
        
        userLocks[beneficiary].push(lockId);
        
        // Transfer fee
        if (lockFee > 0 && feeRecipient != address(0)) {
            payable(feeRecipient).transfer(lockFee);
        }
        
        // Refund excess ETH
        if (msg.value > lockFee) {
            payable(msg.sender).transfer(msg.value - lockFee);
        }
        
        emit NFTLocked(lockId, nftContract, tokenId, beneficiary, locks[lockId].unlockTime);
    }
    
    /**
     * @notice Unlock tokens after lock period
     * @param lockId Lock ID to unlock
     */
    function unlock(uint256 lockId) external nonReentrant {
        LockInfo storage lock = locks[lockId];
        
        require(lock.amount > 0, "Lock does not exist");
        require(!lock.withdrawn, "Already withdrawn");
        require(lock.beneficiary == msg.sender, "Not beneficiary");
        require(block.timestamp >= lock.unlockTime, "Still locked");
        
        lock.withdrawn = true;
        
        if (lock.isNFT) {
            // Transfer NFT back
            IERC721(lock.token).transferFrom(address(this), msg.sender, lock.nftTokenId);
        } else {
            // Transfer tokens back
            totalLockedByToken[lock.token] -= lock.amount;
            IERC20(lock.token).safeTransfer(msg.sender, lock.amount);
        }
        
        emit TokensUnlocked(lockId, msg.sender, lock.amount);
    }
    
    /**
     * @notice Extend lock duration
     * @param lockId Lock ID to extend
     * @param additionalDuration Additional duration to add
     */
    function extendLock(uint256 lockId, uint256 additionalDuration) external {
        LockInfo storage lock = locks[lockId];
        
        require(lock.amount > 0, "Lock does not exist");
        require(!lock.withdrawn, "Already withdrawn");
        require(lock.beneficiary == msg.sender, "Not beneficiary");
        require(additionalDuration > 0, "Invalid duration");
        
        uint256 newUnlockTime = lock.unlockTime + additionalDuration;
        require(
            newUnlockTime <= block.timestamp + MAX_LOCK_DURATION,
            "Exceeds max duration"
        );
        
        lock.unlockTime = newUnlockTime;
        
        emit LockExtended(lockId, newUnlockTime);
    }
    
    /**
     * @notice Transfer lock beneficiary
     * @param lockId Lock ID
     * @param newBeneficiary New beneficiary address
     */
    function transferLock(uint256 lockId, address newBeneficiary) external {
        LockInfo storage lock = locks[lockId];
        
        require(lock.amount > 0, "Lock does not exist");
        require(!lock.withdrawn, "Already withdrawn");
        require(lock.beneficiary == msg.sender, "Not beneficiary");
        require(newBeneficiary != address(0), "Invalid beneficiary");
        
        // Remove from old beneficiary's list
        uint256[] storage oldLocks = userLocks[msg.sender];
        for (uint256 i = 0; i < oldLocks.length; i++) {
            if (oldLocks[i] == lockId) {
                oldLocks[i] = oldLocks[oldLocks.length - 1];
                oldLocks.pop();
                break;
            }
        }
        
        // Add to new beneficiary's list
        userLocks[newBeneficiary].push(lockId);
        lock.beneficiary = newBeneficiary;
    }
    
    /**
     * @notice Get user's lock IDs
     * @param user User address
     */
    function getUserLocks(address user) external view returns (uint256[] memory) {
        return userLocks[user];
    }
    
    /**
     * @notice Get lock details
     * @param lockId Lock ID
     */
    function getLockInfo(uint256 lockId) external view returns (
        address token,
        uint256 amount,
        uint256 unlockTime,
        address beneficiary,
        bool isNFT,
        uint256 nftTokenId,
        bool withdrawn
    ) {
        LockInfo memory lock = locks[lockId];
        return (
            lock.token,
            lock.amount,
            lock.unlockTime,
            lock.beneficiary,
            lock.isNFT,
            lock.nftTokenId,
            lock.withdrawn
        );
    }
    
    /**
     * @notice Check if lock can be unlocked
     * @param lockId Lock ID
     */
    function canUnlock(uint256 lockId) external view returns (bool) {
        LockInfo memory lock = locks[lockId];
        return lock.amount > 0 && 
               !lock.withdrawn && 
               block.timestamp >= lock.unlockTime;
    }
    
    /**
     * @notice Update lock fee
     * @param newFee New fee amount
     */
    function updateLockFee(uint256 newFee) external onlyOwner {
        require(newFee <= 0.01 ether, "Fee too high");
        lockFee = newFee;
        emit FeeUpdated(newFee);
    }
    
    /**
     * @notice Update fee recipient
     * @param newRecipient New recipient address
     */
    function updateFeeRecipient(address newRecipient) external onlyOwner {
        require(newRecipient != address(0), "Invalid recipient");
        feeRecipient = newRecipient;
        emit FeeRecipientUpdated(newRecipient);
    }
    
    /**
     * @notice Emergency unlock by owner (only for emergencies)
     * @param lockId Lock ID to emergency unlock
     */
    function emergencyUnlock(uint256 lockId) external onlyOwner {
        LockInfo storage lock = locks[lockId];
        
        require(lock.amount > 0, "Lock does not exist");
        require(!lock.withdrawn, "Already withdrawn");
        
        address beneficiary = lock.beneficiary;
        lock.withdrawn = true;
        
        if (lock.isNFT) {
            IERC721(lock.token).transferFrom(address(this), beneficiary, lock.nftTokenId);
        } else {
            totalLockedByToken[lock.token] -= lock.amount;
            IERC20(lock.token).safeTransfer(beneficiary, lock.amount);
        }
        
        emit TokensUnlocked(lockId, beneficiary, lock.amount);
    }
    
    /**
     * @notice Required for receiving NFTs
     */
    function onERC721Received(
        address,
        address,
        uint256,
        bytes calldata
    ) external pure returns (bytes4) {
        return this.onERC721Received.selector;
    }
}
