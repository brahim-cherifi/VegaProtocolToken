// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "@openzeppelin/contracts/governance/TimelockController.sol";

/**
 * @title CustomTimelockController
 * @notice Extended timelock controller with additional safety features
 */
contract CustomTimelockController is TimelockController {
    // Additional state for enhanced security
    mapping(bytes32 => uint256) private proposalVotes;
    mapping(bytes32 => mapping(address => bool)) private hasVoted;
    
    uint256 public constant MIN_DELAY = 2 days;
    uint256 public constant MAX_DELAY = 30 days;
    uint256 public requiredVotes = 1; // Set to 1 for single owner, increase for multisig
    
    event VoteCast(bytes32 indexed id, address indexed voter);
    event RequiredVotesUpdated(uint256 newRequired);
    
    constructor(
        uint256 minDelay,
        address[] memory proposers,
        address[] memory executors,
        address admin
    ) TimelockController(minDelay, proposers, executors, admin) {
        require(minDelay >= MIN_DELAY && minDelay <= MAX_DELAY, "Invalid delay");
    }
    
    /**
     * @notice Vote on a pending operation
     * @param id Operation ID
     */
    function voteOnOperation(bytes32 id) external onlyRole(PROPOSER_ROLE) {
        require(isOperationPending(id), "Operation not pending");
        require(!hasVoted[id][msg.sender], "Already voted");
        
        hasVoted[id][msg.sender] = true;
        proposalVotes[id]++;
        
        emit VoteCast(id, msg.sender);
    }
    
    /**
     * @notice Check if operation has enough votes
     * @param id Operation ID
     */
    function hasEnoughVotes(bytes32 id) public view returns (bool) {
        return proposalVotes[id] >= requiredVotes;
    }
    
    /**
     * @notice Update required votes for execution
     * @param newRequired New required vote count
     */
    function updateRequiredVotes(uint256 newRequired) external onlyRole(DEFAULT_ADMIN_ROLE) {
        require(newRequired > 0, "Invalid requirement");
        requiredVotes = newRequired;
        emit RequiredVotesUpdated(newRequired);
    }
    
    /**
     * @notice Override execute to check votes
     */
    function execute(
        address target,
        uint256 value,
        bytes calldata data,
        bytes32 predecessor,
        bytes32 salt
    ) public payable override onlyRoleOrOpenRole(EXECUTOR_ROLE) {
        bytes32 id = hashOperation(target, value, data, predecessor, salt);
        require(hasEnoughVotes(id), "Not enough votes");
        super.execute(target, value, data, predecessor, salt);
    }
    
    /**
     * @notice Execute batch with vote check
     */
    function executeBatch(
        address[] calldata targets,
        uint256[] calldata values,
        bytes[] calldata payloads,
        bytes32 predecessor,
        bytes32 salt
    ) public payable override onlyRoleOrOpenRole(EXECUTOR_ROLE) {
        bytes32 id = hashOperationBatch(targets, values, payloads, predecessor, salt);
        require(hasEnoughVotes(id), "Not enough votes");
        super.executeBatch(targets, values, payloads, predecessor, salt);
    }
}
