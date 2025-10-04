// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import "@openzeppelin/contracts/access/Ownable.sol";
import "@openzeppelin/contracts/utils/ReentrancyGuard.sol";

/**
 * @title TokenVesting
 * @notice Vesting contract with linear and cliff vesting schedules
 */
contract TokenVesting is Ownable, ReentrancyGuard {
    using SafeERC20 for IERC20;
    
    struct VestingSchedule {
        uint256 totalAmount;
        uint256 releasedAmount;
        uint256 startTime;
        uint256 cliffDuration;
        uint256 vestingDuration;
        bool revocable;
        bool revoked;
    }
    
    IERC20 public immutable token;
    
    mapping(address => VestingSchedule[]) public vestingSchedules;
    mapping(address => uint256) public totalVested;
    mapping(address => uint256) public totalReleased;
    
    uint256 public totalAllocated;
    uint256 public totalWithdrawn;
    
    event VestingCreated(
        address indexed beneficiary,
        uint256 amount,
        uint256 startTime,
        uint256 cliffDuration,
        uint256 vestingDuration
    );
    event TokensReleased(address indexed beneficiary, uint256 amount);
    event VestingRevoked(address indexed beneficiary, uint256 scheduleIndex);
    
    constructor(address _token) Ownable(msg.sender) {
        require(_token != address(0), "Invalid token");
        token = IERC20(_token);
    }
    
    /**
     * @notice Create a vesting schedule
     * @param beneficiary Address that will receive tokens
     * @param amount Total tokens to vest
     * @param startTime Start timestamp
     * @param cliffDuration Cliff period in seconds
     * @param vestingDuration Total vesting period in seconds
     * @param revocable Whether the vesting can be revoked
     */
    function createVesting(
        address beneficiary,
        uint256 amount,
        uint256 startTime,
        uint256 cliffDuration,
        uint256 vestingDuration,
        bool revocable
    ) public onlyOwner {
        require(beneficiary != address(0), "Invalid beneficiary");
        require(amount > 0, "Invalid amount");
        require(vestingDuration > 0, "Invalid duration");
        require(vestingDuration >= cliffDuration, "Invalid cliff");
        
        vestingSchedules[beneficiary].push(VestingSchedule({
            totalAmount: amount,
            releasedAmount: 0,
            startTime: startTime == 0 ? block.timestamp : startTime,
            cliffDuration: cliffDuration,
            vestingDuration: vestingDuration,
            revocable: revocable,
            revoked: false
        }));
        
        totalVested[beneficiary] += amount;
        totalAllocated += amount;
        
        emit VestingCreated(
            beneficiary,
            amount,
            startTime,
            cliffDuration,
            vestingDuration
        );
    }
    
    /**
     * @notice Create multiple vesting schedules in batch
     */
    function createVestingBatch(
        address[] calldata beneficiaries,
        uint256[] calldata amounts,
        uint256 startTime,
        uint256 cliffDuration,
        uint256 vestingDuration,
        bool revocable
    ) external onlyOwner {
        require(beneficiaries.length == amounts.length, "Length mismatch");
        
        for (uint256 i = 0; i < beneficiaries.length; i++) {
            createVesting(
                beneficiaries[i],
                amounts[i],
                startTime,
                cliffDuration,
                vestingDuration,
                revocable
            );
        }
    }
    
    /**
     * @notice Release vested tokens
     * @param scheduleIndex Index of the vesting schedule
     */
    function release(uint256 scheduleIndex) external nonReentrant {
        VestingSchedule storage schedule = vestingSchedules[msg.sender][scheduleIndex];
        require(schedule.totalAmount > 0, "No vesting");
        require(!schedule.revoked, "Vesting revoked");
        
        uint256 releasable = _releasableAmount(msg.sender, scheduleIndex);
        require(releasable > 0, "Nothing to release");
        
        schedule.releasedAmount += releasable;
        totalReleased[msg.sender] += releasable;
        totalWithdrawn += releasable;
        
        token.safeTransfer(msg.sender, releasable);
        
        emit TokensReleased(msg.sender, releasable);
    }
    
    /**
     * @notice Release all vested tokens from all schedules
     */
    function releaseAll() external nonReentrant {
        uint256 totalReleasable = 0;
        VestingSchedule[] storage schedules = vestingSchedules[msg.sender];
        
        for (uint256 i = 0; i < schedules.length; i++) {
            if (!schedules[i].revoked) {
                uint256 releasable = _releasableAmount(msg.sender, i);
                if (releasable > 0) {
                    schedules[i].releasedAmount += releasable;
                    totalReleasable += releasable;
                }
            }
        }
        
        require(totalReleasable > 0, "Nothing to release");
        
        totalReleased[msg.sender] += totalReleasable;
        totalWithdrawn += totalReleasable;
        
        token.safeTransfer(msg.sender, totalReleasable);
        
        emit TokensReleased(msg.sender, totalReleasable);
    }
    
    /**
     * @notice Revoke a vesting schedule
     * @param beneficiary Address with vesting
     * @param scheduleIndex Index of the vesting schedule
     */
    function revoke(address beneficiary, uint256 scheduleIndex) external onlyOwner {
        VestingSchedule storage schedule = vestingSchedules[beneficiary][scheduleIndex];
        require(schedule.revocable, "Not revocable");
        require(!schedule.revoked, "Already revoked");
        
        uint256 releasable = _releasableAmount(beneficiary, scheduleIndex);
        if (releasable > 0) {
            schedule.releasedAmount += releasable;
            totalReleased[beneficiary] += releasable;
            totalWithdrawn += releasable;
            token.safeTransfer(beneficiary, releasable);
        }
        
        uint256 refund = schedule.totalAmount - schedule.releasedAmount;
        if (refund > 0) {
            totalAllocated -= refund;
            totalVested[beneficiary] -= refund;
        }
        
        schedule.revoked = true;
        
        emit VestingRevoked(beneficiary, scheduleIndex);
    }
    
    /**
     * @notice Calculate releasable amount
     */
    function _releasableAmount(
        address beneficiary,
        uint256 scheduleIndex
    ) private view returns (uint256) {
        VestingSchedule memory schedule = vestingSchedules[beneficiary][scheduleIndex];
        
        if (schedule.revoked) {
            return 0;
        }
        
        if (block.timestamp < schedule.startTime + schedule.cliffDuration) {
            return 0;
        }
        
        uint256 elapsedTime = block.timestamp - schedule.startTime;
        
        if (elapsedTime >= schedule.vestingDuration) {
            return schedule.totalAmount - schedule.releasedAmount;
        }
        
        uint256 vestedAmount = (schedule.totalAmount * elapsedTime) / schedule.vestingDuration;
        return vestedAmount - schedule.releasedAmount;
    }
    
    /**
     * @notice Get releasable amount for a schedule
     */
    function getReleasableAmount(
        address beneficiary,
        uint256 scheduleIndex
    ) external view returns (uint256) {
        return _releasableAmount(beneficiary, scheduleIndex);
    }
    
    /**
     * @notice Get total releasable amount for all schedules
     */
    function getTotalReleasableAmount(address beneficiary) external view returns (uint256) {
        uint256 total = 0;
        VestingSchedule[] memory schedules = vestingSchedules[beneficiary];
        
        for (uint256 i = 0; i < schedules.length; i++) {
            total += _releasableAmount(beneficiary, i);
        }
        
        return total;
    }
    
    /**
     * @notice Get vesting schedule count for beneficiary
     */
    function getVestingScheduleCount(address beneficiary) external view returns (uint256) {
        return vestingSchedules[beneficiary].length;
    }
    
    /**
     * @notice Emergency token recovery
     */
    function emergencyWithdraw(address tokenAddress) external onlyOwner {
        require(tokenAddress != address(token), "Cannot withdraw vesting token");
        IERC20(tokenAddress).safeTransfer(owner(), IERC20(tokenAddress).balanceOf(address(this)));
    }
}
