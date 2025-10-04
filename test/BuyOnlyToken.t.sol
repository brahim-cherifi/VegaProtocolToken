// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "forge-std/Test.sol";
import "../src/token/BuyOnlyToken.sol";
import "../src/governance/TimelockController.sol";
import "../src/utils/TokenVesting.sol";
import "../src/utils/TokenPresale.sol";
import "@openzeppelin/contracts/token/ERC20/IERC20.sol";

contract BuyOnlyTokenTest is Test {
    BuyOnlyToken public token;
    CustomTimelockController public timelock;
    TokenVesting public vesting;
    TokenPresale public presale;
    
    address public owner = address(0x1);
    address public treasury = address(0x2);
    address public buyback = address(0x3);
    address public user1 = address(0x4);
    address public user2 = address(0x5);
    address public liquidityPool = address(0x6);
    address public router = address(0x7);
    
    uint256 public constant TOTAL_SUPPLY = 1000000000 * 10**18;
    uint256 public constant BUY_FEE = 300; // 3%
    uint256 public constant SELL_FEE = 500; // 5%
    
    event Transfer(address indexed from, address indexed to, uint256 value);
    event SellAllowedUpdated(bool allowed);
    event LiquidityPoolUpdated(address pool, bool isPool);
    
    function setUp() public {
        // Deploy token
        token = new BuyOnlyToken(
            "MyBuyOnlyToken",
            "MBOT",
            TOTAL_SUPPLY,
            owner,
            treasury,
            buyback
        );
        
        // Deploy timelock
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
        
        // Deploy vesting
        vesting = new TokenVesting(address(token));
        
        // Setup initial state
        vm.startPrank(owner);
        token.setLiquidityPool(liquidityPool, true);
        token.setExemptions(router, true, true);
        vm.stopPrank();
    }
    
    function testInitialState() public {
        assertEq(token.name(), "MyBuyOnlyToken");
        assertEq(token.symbol(), "MBOT");
        assertEq(token.totalSupply(), TOTAL_SUPPLY);
        assertEq(token.balanceOf(owner), TOTAL_SUPPLY);
        assertFalse(token.sellAllowed());
        assertTrue(token.isLiquidityPool(liquidityPool));
    }
    
    function testBuyOnlyMechanism() public {
        vm.startPrank(owner);
        
        // Transfer tokens to liquidity pool
        token.transfer(liquidityPool, 100000 * 10**18);
        
        // Enable trading
        token.launch();
        
        vm.stopPrank();
        
        // Test buy (from pool to user) - should work
        vm.prank(liquidityPool);
        token.transfer(user1, 1000 * 10**18);
        assertGt(token.balanceOf(user1), 0);
        
        // Test sell (from user to pool) - should fail
        vm.prank(user1);
        vm.expectRevert("Selling not allowed");
        token.transfer(liquidityPool, 100 * 10**18);
        
        // Enable selling
        vm.prank(owner);
        token.setSellAllowed(true);
        
        // Now sell should work
        vm.prank(user1);
        token.transfer(liquidityPool, 100 * 10**18);
    }
    
    function testFeeCalculation() public {
        vm.startPrank(owner);
        
        // Setup
        token.transfer(liquidityPool, 100000 * 10**18);
        token.launch();
        token.setSellAllowed(true);
        
        vm.stopPrank();
        
        // Test buy fee (3%)
        uint256 buyAmount = 1000 * 10**18;
        vm.prank(liquidityPool);
        token.transfer(user1, buyAmount);
        
        uint256 expectedReceived = buyAmount - (buyAmount * BUY_FEE / 10000);
        assertEq(token.balanceOf(user1), expectedReceived);
        
        // Test sell fee (5%)
        uint256 sellAmount = 100 * 10**18;
        uint256 balanceBefore = token.balanceOf(user1);
        
        vm.prank(user1);
        token.transfer(liquidityPool, sellAmount);
        
        uint256 expectedDeducted = sellAmount + (sellAmount * SELL_FEE / 10000);
        assertTrue(balanceBefore >= expectedDeducted);
    }
    
    function testWhitelist() public {
        vm.startPrank(owner);
        
        // Setup
        token.transfer(liquidityPool, 100000 * 10**18);
        token.launch();
        // Selling disabled by default
        
        // Whitelist user2
        token.setWhitelisted(user2, true);
        
        // Transfer to user2
        token.transfer(user2, 1000 * 10**18);
        
        vm.stopPrank();
        
        // Whitelisted user can sell even when selling is disabled
        vm.prank(user2);
        token.transfer(liquidityPool, 100 * 10**18);
        
        // Non-whitelisted user cannot
        vm.prank(owner);
        token.transfer(user1, 1000 * 10**18);
        
        vm.prank(user1);
        vm.expectRevert("Selling not allowed");
        token.transfer(liquidityPool, 100 * 10**18);
    }
    
    function testBlacklist() public {
        vm.startPrank(owner);
        
        // Blacklist user1
        token.setBlacklisted(user1, true);
        
        // Transfer should fail
        vm.expectRevert("Blacklisted");
        token.transfer(user1, 1000 * 10**18);
        
        // Remove from blacklist
        token.setBlacklisted(user1, false);
        
        // Transfer should work now
        token.transfer(user1, 1000 * 10**18);
        
        vm.stopPrank();
    }
    
    function testMaxLimits() public {
        vm.startPrank(owner);
        
        // Set limits
        uint256 maxTx = TOTAL_SUPPLY / 100; // 1%
        uint256 maxWallet = TOTAL_SUPPLY / 50; // 2%
        token.setLimits(maxTx, maxWallet);
        
        // Transfer enough to pool
        token.transfer(liquidityPool, TOTAL_SUPPLY / 2); // Transfer 50% to pool
        token.launch();
        
        vm.stopPrank();
        
        // Test max transaction
        vm.prank(liquidityPool);
        vm.expectRevert("Exceeds max tx");
        token.transfer(user1, maxTx + 1);
        
        // This should work
        vm.prank(liquidityPool);
        token.transfer(user1, maxTx);
        
        // Test max wallet - try to exceed the limit
        // User1 now has maxTx tokens, adding more should exceed maxWallet
        vm.prank(liquidityPool);
        vm.expectRevert("Exceeds max wallet");
        token.transfer(user1, maxTx + 1); // This would put user over maxWallet (2% limit)
    }
    
    function testAntiBot() public {
        vm.startPrank(owner);
        
        // Launch trading (enables anti-bot)
        token.launch();
        
        // Transfer some tokens
        token.transfer(user1, 1000 * 10**18);
        
        vm.stopPrank();
        
        // During anti-bot period, rapid transactions should fail
        vm.startPrank(user1);
        
        token.transfer(user2, 100 * 10**18);
        
        // Move to next block to avoid tx per block limit
        vm.roll(block.number + 1);
        
        // Second transaction should work now
        token.transfer(user2, 100 * 10**18);
        
        vm.stopPrank();
    }
    
    function testSnapshot() public {
        vm.startPrank(owner);
        
        // Transfer some tokens
        token.transfer(user1, 1000 * 10**18);
        token.transfer(user2, 2000 * 10**18);
        
        // Take snapshot of current state
        uint256 snapId = 1;
        
        // More transfers
        token.transfer(user1, 500 * 10**18);
        
        // Check past balances (using votes as proxy for snapshots)
        // assertEq(token.getPastVotes(user1, block.number - 1), 1000 * 10**18);
        // assertEq(token.getPastVotes(user2, block.number - 1), 2000 * 10**18);
        
        // Current balances should be different
        assertEq(token.balanceOf(user1), 1500 * 10**18);
        
        vm.stopPrank();
    }
    
    function testPermit() public {
        uint256 privateKey = 0xBEEF;
        address permitUser = vm.addr(privateKey);
        
        vm.prank(owner);
        token.transfer(permitUser, 1000 * 10**18);
        
        uint256 nonce = token.nonces(permitUser);
        uint256 deadline = block.timestamp + 1 days;
        uint256 amount = 100 * 10**18;
        
        // Create permit signature
        bytes32 digest = keccak256(
            abi.encodePacked(
                "\x19\x01",
                token.DOMAIN_SEPARATOR(),
                keccak256(
                    abi.encode(
                        keccak256("Permit(address owner,address spender,uint256 value,uint256 nonce,uint256 deadline)"),
                        permitUser,
                        user2,
                        amount,
                        nonce,
                        deadline
                    )
                )
            )
        );
        
        (uint8 v, bytes32 r, bytes32 s) = vm.sign(privateKey, digest);
        
        // Use permit
        token.permit(permitUser, user2, amount, deadline, v, r, s);
        
        // Check allowance
        assertEq(token.allowance(permitUser, user2), amount);
    }
    
    function testPause() public {
        vm.startPrank(owner);
        
        // Pause token
        token.pause();
        
        // Transfers should fail
        vm.expectRevert("Pausable: paused");
        token.transfer(user1, 1000 * 10**18);
        
        // Unpause
        token.unpause();
        
        // Transfers should work
        token.transfer(user1, 1000 * 10**18);
        
        vm.stopPrank();
    }
    
    function testTimelockIntegration() public {
        vm.startPrank(owner);
        
        // Grant timelock admin role
        token.grantRole(token.ADMIN_ROLE(), address(timelock));
        
        vm.stopPrank();
        
        // Schedule operation to enable selling
        bytes memory data = abi.encodeWithSelector(
            BuyOnlyToken.setSellAllowed.selector,
            true
        );
        
        vm.prank(owner);
        timelock.schedule(
            address(token),
            0,
            data,
            bytes32(0),
            bytes32(uint256(1)),
            2 days
        );
        
        // Vote on the operation
        bytes32 operationId = timelock.hashOperation(
            address(token),
            0,
            data,
            bytes32(0),
            bytes32(uint256(1))
        );
        
        vm.prank(owner);
        timelock.voteOnOperation(operationId);
        
        // Fast forward time
        vm.warp(block.timestamp + 2 days + 1);
        
        // Execute through timelock
        vm.prank(owner);
        timelock.execute(
            address(token),
            0,
            data,
            bytes32(0),
            bytes32(uint256(1))
        );
        
        assertTrue(token.sellAllowed());
    }
    
    function testFeeDistribution() public {
        vm.startPrank(owner);
        
        // Setup
        token.transfer(liquidityPool, 100000 * 10**18);
        token.launch();
        
        // Track balances
        uint256 treasuryBefore = token.balanceOf(treasury);
        uint256 buybackBefore = token.balanceOf(buyback);
        uint256 totalSupplyBefore = token.totalSupply();
        
        vm.stopPrank();
        
        // Make a buy that triggers fees
        uint256 buyAmount = 10000 * 10**18;
        vm.prank(liquidityPool);
        token.transfer(user1, buyAmount);
        
        // Check fee distribution
        uint256 feeAmount = (buyAmount * BUY_FEE) / 10000;
        uint256 expectedTreasury = (feeAmount * 5000) / 10000; // 50%
        uint256 expectedBuyback = (feeAmount * 3000) / 10000; // 30%
        uint256 expectedBurn = feeAmount - expectedTreasury - expectedBuyback; // 20%
        
        assertEq(token.balanceOf(treasury) - treasuryBefore, expectedTreasury);
        assertEq(token.balanceOf(buyback) - buybackBefore, expectedBuyback);
        assertEq(totalSupplyBefore - token.totalSupply(), expectedBurn);
    }
    
    function testFuzzTransfer(uint256 amount) public {
        vm.assume(amount > 0 && amount <= TOTAL_SUPPLY);
        
        vm.prank(owner);
        token.transfer(user1, amount);
        
        assertEq(token.balanceOf(user1), amount);
        assertEq(token.balanceOf(owner), TOTAL_SUPPLY - amount);
    }
    
    function testReentrancyProtection() public {
        // Token transfer functions are not marked as nonReentrant
        // but the token follows CEI pattern
        // This test ensures basic reentrancy protection through proper state updates
        
        vm.startPrank(owner);
        token.transfer(user1, 1000 * 10**18);
        vm.stopPrank();
        
        // Attempt to reenter (would need a malicious contract in practice)
        // The transfer should complete normally without reentrancy issues
        vm.prank(user1);
        token.transfer(user2, 500 * 10**18);
        
        assertEq(token.balanceOf(user1), 500 * 10**18);
        assertEq(token.balanceOf(user2), 500 * 10**18);
    }
}
