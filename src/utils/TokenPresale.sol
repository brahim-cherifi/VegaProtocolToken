// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import "@openzeppelin/contracts/access/Ownable.sol";
import "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import "@openzeppelin/contracts/utils/Pausable.sol";

/**
 * @title TokenPresale
 * @notice Presale contract with whitelist, contribution limits, and vesting integration
 */
contract TokenPresale is Ownable, ReentrancyGuard, Pausable {
    using SafeERC20 for IERC20;
    
    struct UserInfo {
        uint256 contribution;
        uint256 tokensClaimed;
        bool hasClaimd;
    }
    
    IERC20 public immutable token;
    IERC20 public immutable paymentToken; // USDT/BUSD for BSC, USDC for Base
    
    uint256 public constant PRECISION = 1e18;
    
    // Presale parameters
    uint256 public hardCap;
    uint256 public softCap;
    uint256 public minContribution;
    uint256 public maxContribution;
    uint256 public tokenPrice; // Price per token in payment token (with PRECISION)
    uint256 public totalRaised;
    uint256 public totalTokensSold;
    
    // Timing
    uint256 public startTime;
    uint256 public endTime;
    uint256 public claimStartTime;
    
    // Whitelist
    mapping(address => bool) public isWhitelisted;
    mapping(address => UserInfo) public userInfo;
    
    // Allocation
    uint256 public totalTokensForSale;
    uint256 public vestingPercentage = 0; // Percentage that goes to vesting (0-100)
    address public vestingContract;
    
    // Status
    bool public finalized;
    bool public cancelled;
    
    // Events
    event PresaleCreated(
        uint256 hardCap,
        uint256 softCap,
        uint256 startTime,
        uint256 endTime,
        uint256 tokenPrice
    );
    event Contributed(address indexed user, uint256 amount, uint256 tokens);
    event TokensClaimed(address indexed user, uint256 amount);
    event WhitelistUpdated(address indexed user, bool status);
    event PresaleFinalized(uint256 totalRaised, uint256 totalTokensSold);
    event PresaleCancelled();
    event FundsWithdrawn(uint256 amount);
    
    constructor(
        address _token,
        address _paymentToken,
        uint256 _hardCap,
        uint256 _softCap,
        uint256 _minContribution,
        uint256 _maxContribution,
        uint256 _tokenPrice,
        uint256 _startTime,
        uint256 _endTime,
        uint256 _totalTokensForSale
    ) Ownable(msg.sender) {
        require(_token != address(0), "Invalid token");
        require(_paymentToken != address(0), "Invalid payment token");
        require(_hardCap > _softCap, "Invalid caps");
        require(_softCap > 0, "Invalid soft cap");
        require(_maxContribution >= _minContribution, "Invalid contributions");
        require(_endTime > _startTime, "Invalid timing");
        require(_tokenPrice > 0, "Invalid price");
        require(_totalTokensForSale > 0, "Invalid supply");
        
        token = IERC20(_token);
        paymentToken = IERC20(_paymentToken);
        hardCap = _hardCap;
        softCap = _softCap;
        minContribution = _minContribution;
        maxContribution = _maxContribution;
        tokenPrice = _tokenPrice;
        startTime = _startTime;
        endTime = _endTime;
        totalTokensForSale = _totalTokensForSale;
        
        emit PresaleCreated(_hardCap, _softCap, _startTime, _endTime, _tokenPrice);
    }
    
    // ============ Modifiers ============
    
    modifier onlyDuringPresale() {
        require(block.timestamp >= startTime, "Not started");
        require(block.timestamp <= endTime, "Ended");
        require(!finalized && !cancelled, "Not active");
        _;
    }
    
    modifier onlyAfterPresale() {
        require(
            block.timestamp > endTime || finalized,
            "Still active"
        );
        _;
    }
    
    // ============ Whitelist Management ============
    
    /**
     * @notice Update whitelist status
     */
    function updateWhitelist(address[] calldata users, bool status) external onlyOwner {
        for (uint256 i = 0; i < users.length; i++) {
            isWhitelisted[users[i]] = status;
            emit WhitelistUpdated(users[i], status);
        }
    }
    
    // ============ Contribution Functions ============
    
    /**
     * @notice Contribute to presale with payment token
     */
    function contribute(uint256 amount) external nonReentrant onlyDuringPresale whenNotPaused {
        require(isWhitelisted[msg.sender], "Not whitelisted");
        require(amount >= minContribution, "Below minimum");
        
        UserInfo storage user = userInfo[msg.sender];
        require(
            user.contribution + amount <= maxContribution,
            "Exceeds maximum"
        );
        require(totalRaised + amount <= hardCap, "Exceeds hard cap");
        
        uint256 tokenAmount = (amount * PRECISION) / tokenPrice;
        require(totalTokensSold + tokenAmount <= totalTokensForSale, "Not enough tokens");
        
        // Transfer payment tokens
        paymentToken.safeTransferFrom(msg.sender, address(this), amount);
        
        // Update state
        user.contribution += amount;
        totalRaised += amount;
        totalTokensSold += tokenAmount;
        
        emit Contributed(msg.sender, amount, tokenAmount);
    }
    
    /**
     * @notice Contribute ETH/BNB (if payment token is native)
     */
    function contributeETH() external payable nonReentrant onlyDuringPresale whenNotPaused {
        require(address(paymentToken) == address(0), "Use contribute for tokens");
        require(isWhitelisted[msg.sender], "Not whitelisted");
        require(msg.value >= minContribution, "Below minimum");
        
        UserInfo storage user = userInfo[msg.sender];
        require(
            user.contribution + msg.value <= maxContribution,
            "Exceeds maximum"
        );
        require(totalRaised + msg.value <= hardCap, "Exceeds hard cap");
        
        uint256 tokenAmount = (msg.value * PRECISION) / tokenPrice;
        require(totalTokensSold + tokenAmount <= totalTokensForSale, "Not enough tokens");
        
        // Update state
        user.contribution += msg.value;
        totalRaised += msg.value;
        totalTokensSold += tokenAmount;
        
        emit Contributed(msg.sender, msg.value, tokenAmount);
    }
    
    // ============ Claim Functions ============
    
    /**
     * @notice Claim purchased tokens
     */
    function claimTokens() external nonReentrant {
        require(finalized, "Not finalized");
        require(block.timestamp >= claimStartTime, "Claiming not started");
        
        UserInfo storage user = userInfo[msg.sender];
        require(user.contribution > 0, "No contribution");
        require(!user.hasClaimd, "Already claimed");
        
        uint256 tokenAmount = (user.contribution * PRECISION) / tokenPrice;
        user.hasClaimd = true;
        user.tokensClaimed = tokenAmount;
        
        if (vestingPercentage > 0 && vestingContract != address(0)) {
            // Send portion to vesting
            uint256 vestedAmount = (tokenAmount * vestingPercentage) / 100;
            uint256 immediateAmount = tokenAmount - vestedAmount;
            
            if (immediateAmount > 0) {
                token.safeTransfer(msg.sender, immediateAmount);
            }
            
            if (vestedAmount > 0) {
                // This would interact with vesting contract
                // Simplified version - actual implementation would create vesting schedule
                token.safeTransfer(vestingContract, vestedAmount);
            }
        } else {
            token.safeTransfer(msg.sender, tokenAmount);
        }
        
        emit TokensClaimed(msg.sender, tokenAmount);
    }
    
    /**
     * @notice Get refund if presale is cancelled or soft cap not reached
     */
    function getRefund() external nonReentrant {
        require(
            cancelled || (block.timestamp > endTime && totalRaised < softCap),
            "Refund not available"
        );
        
        UserInfo storage user = userInfo[msg.sender];
        uint256 contribution = user.contribution;
        require(contribution > 0, "No contribution");
        
        user.contribution = 0;
        
        if (address(paymentToken) == address(0)) {
            payable(msg.sender).transfer(contribution);
        } else {
            paymentToken.safeTransfer(msg.sender, contribution);
        }
    }
    
    // ============ Admin Functions ============
    
    /**
     * @notice Finalize presale
     */
    function finalize() external onlyOwner onlyAfterPresale {
        require(!finalized && !cancelled, "Already finalized");
        require(totalRaised >= softCap, "Soft cap not reached");
        
        finalized = true;
        claimStartTime = block.timestamp + 1 hours; // 1 hour delay before claiming
        
        emit PresaleFinalized(totalRaised, totalTokensSold);
    }
    
    /**
     * @notice Cancel presale
     */
    function cancelPresale() external onlyOwner {
        require(!finalized, "Already finalized");
        cancelled = true;
        emit PresaleCancelled();
    }
    
    /**
     * @notice Withdraw raised funds
     */
    function withdrawFunds() external onlyOwner {
        require(finalized, "Not finalized");
        
        uint256 balance;
        if (address(paymentToken) == address(0)) {
            balance = address(this).balance;
            require(balance > 0, "No funds");
            payable(owner()).transfer(balance);
        } else {
            balance = paymentToken.balanceOf(address(this));
            require(balance > 0, "No funds");
            paymentToken.safeTransfer(owner(), balance);
        }
        
        emit FundsWithdrawn(balance);
    }
    
    /**
     * @notice Withdraw unsold tokens
     */
    function withdrawUnsoldTokens() external onlyOwner {
        require(finalized || cancelled, "Not ended");
        
        uint256 unsold = totalTokensForSale - totalTokensSold;
        if (unsold > 0) {
            token.safeTransfer(owner(), unsold);
        }
    }
    
    /**
     * @notice Set vesting parameters
     */
    function setVestingParams(
        address _vestingContract,
        uint256 _vestingPercentage
    ) external onlyOwner {
        require(_vestingPercentage <= 100, "Invalid percentage");
        vestingContract = _vestingContract;
        vestingPercentage = _vestingPercentage;
    }
    
    /**
     * @notice Update presale timings
     */
    function updateTimings(
        uint256 _startTime,
        uint256 _endTime
    ) external onlyOwner {
        require(!finalized && !cancelled, "Cannot update");
        require(block.timestamp < startTime, "Already started");
        require(_endTime > _startTime, "Invalid timing");
        
        startTime = _startTime;
        endTime = _endTime;
    }
    
    /**
     * @notice Pause/unpause contributions
     */
    function pause() external onlyOwner {
        _pause();
    }
    
    function unpause() external onlyOwner {
        _unpause();
    }
    
    // ============ View Functions ============
    
    /**
     * @notice Get user allocation
     */
    function getUserAllocation(address user) external view returns (uint256) {
        if (userInfo[user].contribution == 0) return 0;
        return (userInfo[user].contribution * PRECISION) / tokenPrice;
    }
    
    /**
     * @notice Check if presale is successful
     */
    function isPresaleSuccessful() external view returns (bool) {
        return totalRaised >= softCap;
    }
    
    /**
     * @notice Get remaining tokens for sale
     */
    function getRemainingTokens() external view returns (uint256) {
        return totalTokensForSale - totalTokensSold;
    }
    
    /**
     * @notice Get presale status
     */
    function getPresaleStatus() external view returns (string memory) {
        if (cancelled) return "Cancelled";
        if (finalized) return "Finalized";
        if (block.timestamp < startTime) return "Not Started";
        if (block.timestamp <= endTime) return "Active";
        if (totalRaised >= softCap) return "Successful";
        return "Failed";
    }
}
