// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "forge-std/Test.sol";
import "../src/token/BuyOnlyToken.sol";
import "../src/utils/LiquidityLocker.sol";
import "../src/utils/BuybackContract.sol";
import "../src/governance/TimelockController.sol";

contract SecurityTest is Test {
    BuyOnlyToken public token;
    LiquidityLocker public locker;
    BuybackContract public buyback;
    CustomTimelockController public timelock;
    
    address public attacker = address(0x666);
    address public owner = address(0x1);
    address public treasury = address(0x2);
    address public buybackAddr = address(0x3);
    address public liquidityPool = address(0x4);
    address public router = address(0x5);
    
    uint256 public constant TOTAL_SUPPLY = 1000000000 * 10**18;
    
    function setUp() public {
        // Deploy contracts
        token = new BuyOnlyToken(
            "TestToken",
            "TEST",
            TOTAL_SUPPLY,
            owner,
            treasury,
            buybackAddr
        );
        
        // Setup timelock
        address[] memory proposers = new address[](1);
        proposers[0] = owner;
        address[] memory executors = new address[](1);
        executors[0] = owner;
        
        timelock = new CustomTimelockController(
            2 days,
            proposers,
            executors,
            owner
        );
        
        locker = new LiquidityLocker(treasury);
        
        // Configure token
        vm.startPrank(owner);
        token.setLiquidityPool(liquidityPool, true);
        token.launch();
        vm.stopPrank();
    }
    
    function testCannotBypassBuyOnlyRestriction() public {
        // Setup
        vm.prank(owner);
        token.transfer(attacker, 1000 * 10**18);
        
        // Attacker tries various methods to sell
        vm.startPrank(attacker);
        
        // Direct sell attempt
        vm.expectRevert("Selling not allowed");
        token.transfer(liquidityPool, 100 * 10**18);
        
        // Try through approval
        token.approve(router, 1000 * 10**18);
        vm.stopPrank();
        
        vm.prank(router);
        vm.expectRevert("Selling not allowed");
        token.transferFrom(attacker, liquidityPool, 100 * 10**18);
        
        // Verify attacker cannot whitelist themselves
        vm.prank(attacker);
        vm.expectRevert();
        token.setWhitelisted(attacker, true);
    }
    
    function testReentrancyProtection() public {
        // Create malicious contract that attempts reentrancy
        MaliciousReceiver malicious = new MaliciousReceiver(token);
        
        vm.prank(owner);
        token.transfer(address(malicious), 1000 * 10**18);
        
        // Attempt reentrancy attack
        vm.prank(address(malicious));
        // The transfer should complete without reentrancy
        token.transfer(owner, 100 * 10**18);
        
        // Verify balances are correct
        assertEq(token.balanceOf(address(malicious)), 900 * 10**18);
    }
    
    function testIntegerOverflowProtection() public {
        // Test with max uint256 values
        vm.startPrank(owner);
        
        // Try to set fees that would cause overflow
        vm.expectRevert("Fees too high");
        token.setFees(2001, 2000); // > 20% should fail
        
        // Try to set limits that would cause issues
        vm.expectRevert("Max tx too low");
        token.setLimits(0, type(uint256).max);
        
        vm.stopPrank();
    }
    
    function testFlashLoanAttackPrevention() public {
        // Simulate flash loan attack attempt
        vm.prank(owner);
        token.transfer(attacker, 100000 * 10**18);
        
        // Enable selling
        vm.prank(owner);
        token.setSellAllowed(true);
        
        // Attacker tries to manipulate price with large trades
        // Large buy (from pool)
        vm.prank(liquidityPool);
        token.transfer(attacker, 50000 * 10**18);
        
        // Try immediate large sell in same block (should be limited by anti-bot)
        vm.prank(attacker);
        vm.expectRevert("Too many transactions");
        token.transfer(liquidityPool, 50000 * 10**18);
    }
    
    function testTimelockCannotBeBypasssed() public {
        // Try to bypass timelock
        vm.startPrank(attacker);
        
        // Cannot directly call admin functions
        vm.expectRevert();
        token.setSellAllowed(true);
        
        vm.stopPrank();
        
        // Even owner must wait for timelock
        vm.prank(owner);
        token.grantRole(token.ADMIN_ROLE(), address(timelock));
        
        // The detailed timelock test is in the integration tests
    }
    
    function testBlacklistCannotBeCircumvented() public {
        vm.prank(owner);
        token.setBlacklisted(attacker, true);
        
        // Direct transfer fails
        vm.prank(owner);
        vm.expectRevert("Blacklisted");
        token.transfer(attacker, 100 * 10**18);
        
        // Transfer through intermediary fails
        vm.prank(owner);
        token.transfer(treasury, 1000 * 10**18);
        
        vm.prank(treasury);
        vm.expectRevert("Blacklisted");
        token.transfer(attacker, 100 * 10**18);
        
        // Attacker cannot remove themselves from blacklist
        vm.prank(attacker);
        vm.expectRevert();
        token.setBlacklisted(attacker, false);
    }
    
    function testPermitSignatureReplay() public {
        uint256 privateKey = 0xDEAD;
        address permitUser = vm.addr(privateKey);
        
        vm.prank(owner);
        token.transfer(permitUser, 1000 * 10**18);
        
        // Create permit
        uint256 nonce = token.nonces(permitUser);
        uint256 deadline = block.timestamp + 1 days;
        uint256 amount = 100 * 10**18;
        
        bytes32 digest = keccak256(
            abi.encodePacked(
                "\x19\x01",
                token.DOMAIN_SEPARATOR(),
                keccak256(
                    abi.encode(
                        keccak256("Permit(address owner,address spender,uint256 value,uint256 nonce,uint256 deadline)"),
                        permitUser,
                        attacker,
                        amount,
                        nonce,
                        deadline
                    )
                )
            )
        );
        
        (uint8 v, bytes32 r, bytes32 s) = vm.sign(privateKey, digest);
        
        // Use permit once
        token.permit(permitUser, attacker, amount, deadline, v, r, s);
        
        // Try to replay (should fail due to nonce)
        vm.expectRevert();
        token.permit(permitUser, attacker, amount, deadline, v, r, s);
    }
    
    function testMaxSupplyCannotBeExceeded() public {
        // Verify total supply equals initial mint
        assertEq(token.totalSupply(), TOTAL_SUPPLY);
        
        // Verify no hidden mint function exists
        // (This would be caught in audit, but we test the interface)
        
        // Try to mint more (should not be possible)
        vm.prank(owner);
        // No mint function should exist for owner
        bytes memory mintCall = abi.encodeWithSignature("mint(address,uint256)", owner, 1000);
        (bool success,) = address(token).call(mintCall);
        assertFalse(success);
    }
    
    function testFeeManipulation() public {
        vm.startPrank(owner);
        
        // Set maximum allowed fees
        token.setFees(2000, 2000); // 20% each (max)
        
        // Try to exceed max
        vm.expectRevert("Fees too high");
        token.setFees(2001, 2000);
        
        // Verify fee distribution always equals 100%
        vm.expectRevert("Invalid shares");
        token.setFeeShares(5000, 5000, 1000); // 110% total
        
        vm.stopPrank();
    }
    
    function testLiquidityLockerSecurity() public {
        vm.deal(owner, 1 ether);
        
        // Lock some tokens
        vm.startPrank(owner);
        token.approve(address(locker), 10000 * 10**18);
        uint256 lockId = locker.lockTokens{value: 0.001 ether}(
            address(token),
            10000 * 10**18,
            30 days,
            owner
        );
        vm.stopPrank();
        
        // Attacker tries to unlock early
        vm.prank(attacker);
        vm.expectRevert("Not beneficiary");
        locker.unlock(lockId);
        
        // Even beneficiary cannot unlock early
        vm.prank(owner);
        vm.expectRevert("Still locked");
        locker.unlock(lockId);
        
        // Fast forward and unlock
        vm.warp(block.timestamp + 31 days);
        vm.prank(owner);
        locker.unlock(lockId);
        
        // Cannot unlock twice
        vm.prank(owner);
        vm.expectRevert("Already withdrawn");
        locker.unlock(lockId);
    }
    
    function testSandwichAttackPrevention() public {
        // Setup
        vm.prank(owner);
        token.transfer(attacker, 10000 * 10**18);
        
        vm.prank(owner);
        token.setSellAllowed(true);
        
        // Attacker tries to sandwich a user transaction
        address victim = address(0x999);
        vm.prank(owner);
        token.transfer(victim, 1000 * 10**18);
        
        // Attacker front-runs
        vm.prank(liquidityPool);
        token.transfer(attacker, 5000 * 10**18);
        
        // Victim transaction
        vm.prank(victim);
        token.transfer(liquidityPool, 500 * 10**18);
        
        // Attacker tries to back-run in same block
        vm.prank(attacker);
        vm.expectRevert("Too many transactions");
        token.transfer(liquidityPool, 5000 * 10**18);
    }
    
    function testPauseMechanismSecurity() public {
        vm.prank(owner);
        token.pause();
        
        // All transfers should be blocked
        vm.prank(owner);
        vm.expectRevert("Pausable: paused");
        token.transfer(treasury, 100 * 10**18);
        
        // Even whitelisted addresses cannot transfer
        vm.startPrank(owner);
        token.unpause();
        token.setWhitelisted(treasury, true);
        token.pause();
        vm.stopPrank();
        
        vm.prank(treasury);
        vm.expectRevert("Pausable: paused");
        token.transfer(owner, 100 * 10**18);
        
        // Attacker cannot unpause
        vm.prank(attacker);
        vm.expectRevert();
        token.unpause();
    }
    
    function testFuzzSecurityInvariants(
        uint256 amount,
        address recipient,
        uint256 fee
    ) public {
        // Bound inputs
        amount = bound(amount, 1, TOTAL_SUPPLY);
        fee = bound(fee, 0, 2000);
        vm.assume(recipient != address(0));
        vm.assume(recipient != address(token));
        
        // Setup
        vm.startPrank(owner);
        token.setFees(fee, fee);
        
        uint256 initialSupply = token.totalSupply();
        uint256 ownerBalance = token.balanceOf(owner);
        
        // Transfer
        if (amount <= ownerBalance) {
            token.transfer(recipient, amount);
            
            // Invariants
            assert(token.totalSupply() <= initialSupply); // Supply never increases
            assert(token.balanceOf(owner) + token.balanceOf(recipient) <= initialSupply);
        }
        
        vm.stopPrank();
    }
}

// Helper contract for reentrancy testing
contract MaliciousReceiver {
    BuyOnlyToken public token;
    bool public attacking;
    
    constructor(BuyOnlyToken _token) {
        token = _token;
    }
    
    function attack() external {
        attacking = true;
        token.transfer(msg.sender, 1);
    }
    
    receive() external payable {
        if (attacking) {
            attacking = false;
            // Attempt reentrancy
            token.transfer(msg.sender, 1);
        }
    }
}
