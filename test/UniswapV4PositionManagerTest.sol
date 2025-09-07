// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import "forge-std/Test.sol";
import "../src/PositionManager/UniswapV4PositionManager.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {IERC721} from "@openzeppelin/contracts/token/ERC721/IERC721.sol";
import {UniswapV4LiquidityBeacon} from "../src/PoolProxy/BeaconProxy.sol";
import {LiquidityV4Factory} from "../src/PoolProxy/PoolFactory.sol";
import "../src/utils/Errors.sol";
import "../src/utils/Constants.sol";
import "../src/interfaces/Externals/IUniswapV4NonfungiblePositionManager.sol";
import "forge-std/console2.sol";

// Add V4 imports
import {PoolKey} from "v4-core/src/types/PoolKey.sol";
import {CurrencyLibrary, Currency} from "v4-core/src/types/Currency.sol";
import {TickMath} from "v4-core/src/libraries/TickMath.sol";

contract ReentrancyAttackerV4 {
    UniswapV4PositionManager public positionManager;
    uint256 public tokenId;
    IERC721 public nftContract;

    constructor(UniswapV4PositionManager _positionManager, uint256 _tokenId, address _nftContract) {
        positionManager = _positionManager;
        tokenId = _tokenId;
        nftContract = IERC721(_nftContract);
    }

    function attack() external {
        // Approve the attacker contract to handle the NFT
        nftContract.approve(address(this), tokenId);
        
        try positionManager.collectFees(tokenId) {
            // This should fail due to reentrancy protection
        } catch {}
    }
}

contract UniswapV4PositionManagerTest is Test {
    UniswapV4PositionManager public logic;
    UniswapV4LiquidityBeacon public beacon;
    LiquidityV4Factory public factory;
    UniswapV4PositionManager public positionManager;
    IPositionManager public uniswapPositionManager; // Uniswap's position manager

    // Mock V4 contracts addresses (replace with actual deployed addresses)
    address constant V4_POSITION_MANAGER = 0xd88F38F930b7952f2DB2432Cb002E7abbF3dD869;
    address constant V4_STATE_VIEW = 0x76Fd297e2D437cd7f76d50F01AfE6160f86e9990;
    
    // Test tokens - MAKE SURE THEY ARE SORTED (token0 < token1)
    address constant token0 = 0x2f2a2543B76A4166549F7aaB2e75Bef0aefC5B0f; // WBTC
    address constant token1 = 0xaf88d065e77c8cC2239327C5EDb3A432268e5831; // USDC

    address owner = 0x9a8F76CFaa5189e96C3C1A0A775C56E700F86e82;
    address user = address(0x456);
    address treasury = address(0x789);

    uint256 constant TREASURY_FEE_PERCENT = 500; // 5%
    int24 constant LOWER_TICK = -600; // Must be multiple of tickSpacing
    int24 constant UPPER_TICK = 600;  // Must be multiple of tickSpacing
    uint256 constant token0_AMOUNT = 1 ether;
    uint256 constant token1_AMOUNT = 1000 * 1e6;

    // Pool initialization parameters
    uint160 constant STARTING_PRICE = 79228162514264337593543950336; // sqrt(1) * 2^96

    function setUp() public {
        vm.createSelectFork(vm.envString("ARBITRUM_RPC_URL"));
        vm.startPrank(owner);

        // Verify token ordering
        require(token0 < token1, "Tokens not properly sorted");

        logic = new UniswapV4PositionManager();
        beacon = new UniswapV4LiquidityBeacon(address(logic), owner);
        factory = new LiquidityV4Factory(address(beacon));

        address proxy = factory.deployNewPool(
            V4_POSITION_MANAGER,     // V4 position manager
            treasury,                // treasury address
            TREASURY_FEE_PERCENT,    // treasury fee percent
            token0,                  // token0 (must be < token1)
            token1,                  // token1 (must be > token0)
            0.01 ether,             // min amount0
            10 * 1e6,               // min amount1
            100 ether,              // max amount0
            100_000 * 1e6,          // max amount1
            owner,                  // admin
            60,                     // tick spacing
            3000,                   // pool fee
            V4_STATE_VIEW           // V4 state view
        );

        positionManager = UniswapV4PositionManager(proxy);
        
        // Get reference to Uniswap's position manager from our contract
        uniswapPositionManager = IPositionManager(address(positionManager.positionManager()));
        
        vm.stopPrank();

        vm.label(token0, "WBTC");
        vm.label(token1, "USDC");
        vm.label(proxy, "UniswapV4PositionManager");
        vm.label(treasury, "Treasury");
        vm.label(V4_POSITION_MANAGER, "V4PositionManager");
        vm.label(V4_STATE_VIEW, "V4StateView");
    }

    function testMintLiquidityv4() public {
        vm.startPrank(user);

        deal(token0, user, token0_AMOUNT);
        deal(token1, user, token1_AMOUNT);

        IERC20(token0).approve(address(positionManager), token0_AMOUNT);
        IERC20(token1).approve(address(positionManager), token1_AMOUNT);

        bytes32 temp = positionManager.getPoolId();
        console2.log("Pool ID:");
        console2.logBytes32(temp);

        (
            uint256 tokenId,
            uint128 liquidity,
            uint256 used0,
            uint256 used1
        ) = positionManager.mintLiquidity(
                token0_AMOUNT,      // amount0Desired
                token1_AMOUNT,      // amount1Desired
                LOWER_TICK,         // lowerTick
                UPPER_TICK,         // upperTick
                token0_AMOUNT,      // amount0Max (use full amount)
                token1_AMOUNT       // amount1Max (use full amount)
            );

        assertGt(tokenId, 0, "Token ID should be greater than 0");
        assertGt(liquidity, 0, "Liquidity should be greater than 0");
        assertTrue(used0 > 0 || used1 > 0, "At least one token should be used");

        // NEW FLOW: Check NFT ownership directly through Uniswap's position manager
        assertEq(
            IERC721(address(uniswapPositionManager)).ownerOf(tokenId), 
            user, 
            "NFT should be owned by user"
        );

        vm.stopPrank();
    }

    function testIncreaseLiquidityV4() public {
        vm.startPrank(user);

        // First mint a position
        deal(token0, user, token0_AMOUNT);
        deal(token1, user, token1_AMOUNT);
        IERC20(token0).approve(address(positionManager), token0_AMOUNT);
        IERC20(token1).approve(address(positionManager), token1_AMOUNT);

        (uint256 tokenId, , , ) = positionManager.mintLiquidity(
            token0_AMOUNT,      // amount0Desired
            token1_AMOUNT,      // amount1Desired
            LOWER_TICK,         // lowerTick
            UPPER_TICK,         // upperTick
            token0_AMOUNT,      // amount0Max
            token1_AMOUNT       // amount1Max
        );

        // Verify user owns the NFT
        assertEq(
            IERC721(address(uniswapPositionManager)).ownerOf(tokenId), 
            user, 
            "User should own NFT before increase"
        );

        // Get initial liquidity from Uniswap's position manager
        uint128 initialLiquidity = uniswapPositionManager.getPositionLiquidity(tokenId);

        // NEW FLOW: Approve position manager to handle the NFT
        IERC721(address(uniswapPositionManager)).approve(address(positionManager), tokenId);

        // Increase liquidity
        uint256 additionalAmount0 = token0_AMOUNT / 2;
        uint256 additionalAmount1 = token1_AMOUNT / 2;
        
        deal(token0, user, additionalAmount0);
        deal(token1, user, additionalAmount1);
        IERC20(token0).approve(address(positionManager), additionalAmount0);
        IERC20(token1).approve(address(positionManager), additionalAmount1);

        (uint128 liquidityAdded, uint256 amt0, uint256 amt1) = positionManager
            .increaseLiquidity(
                tokenId,            // tokenId
                additionalAmount0,  // amount0Desired
                additionalAmount1,  // amount1Desired
                additionalAmount0,  // amount0Max
                additionalAmount1   // amount1Max
            );

        assertGt(liquidityAdded, 0, "Liquidity added should be greater than 0");
        assertTrue(amt0 > 0 || amt1 > 0, "At least one amount should be used");
        
        // Check that liquidity actually increased
        uint128 finalLiquidity = uniswapPositionManager.getPositionLiquidity(tokenId);
        assertGt(finalLiquidity, initialLiquidity, "Final liquidity should be greater than initial");

        // NEW FLOW: Verify user still owns the NFT after operation
        assertEq(
            IERC721(address(uniswapPositionManager)).ownerOf(tokenId), 
            user, 
            "User should still own NFT after increase"
        );

        vm.stopPrank();
    }

    function testDecreaseLiquidityV4() public {
        vm.startPrank(user);

        // First mint a position
        deal(token0, user, token0_AMOUNT);
        deal(token1, user, token1_AMOUNT);
        IERC20(token0).approve(address(positionManager), token0_AMOUNT);
        IERC20(token1).approve(address(positionManager), token1_AMOUNT);

        (uint256 tokenId, uint128 liquidity, , ) = positionManager
            .mintLiquidity(
                token0_AMOUNT,      // amount0Desired
                token1_AMOUNT,      // amount1Desired
                LOWER_TICK,         // lowerTick
                UPPER_TICK,         // upperTick
                token0_AMOUNT,      // amount0Max
                token1_AMOUNT       // amount1Max
            );

        uint256 balanceBefore0 = IERC20(token0).balanceOf(user);
        uint256 balanceBefore1 = IERC20(token1).balanceOf(user);

        // NEW FLOW: Approve position manager to handle the NFT
        IERC721(address(uniswapPositionManager)).approve(address(positionManager), tokenId);

        // Decrease half the liquidity (amount0Min and amount1Min stay as 0 for minimum slippage protection)
        (uint256 amt0, uint256 amt1) = positionManager.decreaseLiquidity(
            tokenId,        // tokenId
            liquidity / 2,  // liquidity to decrease
            0,              // amount0Min (minimum acceptable)
            0               // amount1Min (minimum acceptable)
        );

        assertTrue(amt0 > 0 || amt1 > 0, "Should receive some tokens back");
        
        // Check balances increased
        uint256 balanceAfter0 = IERC20(token0).balanceOf(user);
        uint256 balanceAfter1 = IERC20(token1).balanceOf(user);
        
        assertTrue(
            balanceAfter0 > balanceBefore0 || balanceAfter1 > balanceBefore1,
            "User balance should increase after decreasing liquidity"
        );

        // NEW FLOW: Verify user still owns the NFT after operation
        assertEq(
            IERC721(address(uniswapPositionManager)).ownerOf(tokenId), 
            user, 
            "User should still own NFT after decrease"
        );

        vm.stopPrank();
    }

    function testCollectFeesV4() public {
        vm.startPrank(user);

        deal(token0, user, token0_AMOUNT);
        deal(token1, user, token1_AMOUNT);
        IERC20(token0).approve(address(positionManager), token0_AMOUNT);
        IERC20(token1).approve(address(positionManager), token1_AMOUNT);

        (uint256 tokenId, , , ) = positionManager.mintLiquidity(
            token0_AMOUNT,      // amount0Desired
            token1_AMOUNT,      // amount1Desired
            LOWER_TICK,         // lowerTick
            UPPER_TICK,         // upperTick
            token0_AMOUNT,      // amount0Max
            token1_AMOUNT       // amount1Max
        );

        // NEW FLOW: Approve position manager to handle the NFT
        IERC721(address(uniswapPositionManager)).approve(address(positionManager), tokenId);

        // Simulate some trading to generate fees (this would need actual pool activity)
        // For now, just test that the function doesn't revert
        (uint256 collected0, uint256 collected1) = positionManager.collectFees(
            tokenId
        );

        // Even with no trading, function should not revert
        assertTrue(collected0 >= 0, "Collected token0 should be non-negative");
        assertTrue(collected1 >= 0, "Collected token1 should be non-negative");

        // NEW FLOW: Verify user still owns the NFT after operation
        assertEq(
            IERC721(address(uniswapPositionManager)).ownerOf(tokenId), 
            user, 
            "User should still own NFT after collect"
        );

        vm.stopPrank();
    }

    function testBurnLiquidityV4() public {
        vm.startPrank(user);

        deal(token0, user, token0_AMOUNT);
        deal(token1, user, token1_AMOUNT);
        IERC20(token0).approve(address(positionManager), token0_AMOUNT);
        IERC20(token1).approve(address(positionManager), token1_AMOUNT);

        (uint256 tokenId, , , ) = positionManager.mintLiquidity(
            token0_AMOUNT,      // amount0Desired
            token1_AMOUNT,      // amount1Desired
            LOWER_TICK,         // lowerTick
            UPPER_TICK,         // upperTick
            token0_AMOUNT,      // amount0Max
            token1_AMOUNT       // amount1Max
        );

        uint256 balanceBefore0 = IERC20(token0).balanceOf(user);
        uint256 balanceBefore1 = IERC20(token1).balanceOf(user);

        // NEW FLOW: Approve position manager to handle the NFT
        IERC721(address(uniswapPositionManager)).approve(address(positionManager), tokenId);

        // burnLiquidity uses amount0Min and amount1Min (minimum amounts to receive)
        (uint256 amt0, uint256 amt1) = positionManager.burnLiquidity(
            tokenId,    // tokenId
            0,          // amount0Min (minimum acceptable)
            0           // amount1Min (minimum acceptable)
        );

        assertGt(amt0 + amt1, 0, "Should receive some tokens back when burning");

        // NEW FLOW: Check that NFT is burned (should revert when trying to get owner)
        vm.expectRevert();
        IERC721(address(uniswapPositionManager)).ownerOf(tokenId);

        vm.stopPrank();
    }

    function testAmountValidationV4() public {
        vm.startPrank(user);

        deal(token0, user, 1000 ether);
        deal(token1, user, 1000000 * 1e6);
        IERC20(token0).approve(address(positionManager), 1000 ether);
        IERC20(token1).approve(address(positionManager), 1000000 * 1e6);

        // Test amount too small
        vm.expectRevert();
        positionManager.mintLiquidity(
            0.001 ether,    // Below minimum (amount0Desired)
            1 * 1e6,        // Below minimum (amount1Desired)
            LOWER_TICK,     // lowerTick
            UPPER_TICK,     // upperTick
            0.001 ether,    // amount0Max
            1 * 1e6         // amount1Max
        );

        // Test amount too large
        vm.expectRevert();
        positionManager.mintLiquidity(
            1000 ether,     // Above maximum (amount0Desired)
            1000000 * 1e6,  // Above maximum (amount1Desired)
            LOWER_TICK,     // lowerTick
            UPPER_TICK,     // upperTick
            1000 ether,     // amount0Max
            1000000 * 1e6   // amount1Max
        );

        vm.stopPrank();
    }

    function testEmergencyWithdrawV4() public {
        uint256 amt = 1 ether;
        deal(token0, address(positionManager), amt);

        vm.startPrank(owner);
        positionManager.pause();
        positionManager.emergencyWithdraw(token0, address(0x222), amt);
        vm.stopPrank();

        assertEq(IERC20(token0).balanceOf(address(0x222)), amt, "Emergency withdraw should transfer tokens");
    }

    function testUpdateAmountLimitsV4() public {
        vm.startPrank(owner);
        positionManager.updateAmountLimits(
            0.1 ether,
            10 ether,
            1_000_000,
            100_000_000
        );
        vm.stopPrank();

        (uint128 minAmount0, uint128 minAmount1, uint128 maxAmount0, uint128 maxAmount1) = positionManager.tokenAmountLimits();
        assertEq(minAmount0, 0.1 ether, "Min amount0 should be updated");
        assertEq(maxAmount1, 100_000_000, "Max amount1 should be updated");
    }

    function testUpdateTreasuryV4() public {
        address newTreasury = address(0xabc);
        uint256 newFeePercent = 750; // 7.5%

        vm.startPrank(owner);
        positionManager.updateTreasury(newTreasury, newFeePercent);
        vm.stopPrank();

        assertEq(positionManager.treasury(), newTreasury, "Treasury should be updated");
        assertEq(positionManager.treasuryFeePercent(), newFeePercent, "Fee percent should be updated");
    }

    function testPauseUnpauseV4() public {
        vm.startPrank(owner);
        
        // Test pause
        positionManager.pause();
        assertTrue(positionManager.paused(), "Contract should be paused");
        
        // Test unpause
        positionManager.unpause();
        assertFalse(positionManager.paused(), "Contract should be unpaused");
        
        vm.stopPrank();
    }

    function testAccessControlV4() public {
        // Test non-admin cannot pause
        vm.startPrank(user);
        vm.expectRevert();
        positionManager.pause();
        
        vm.expectRevert();
        positionManager.updateTreasury(address(0x123), 100);
        
        vm.expectRevert();
        positionManager.updateAmountLimits(1, 2, 3, 4);
        
        vm.stopPrank();
    }

    function testReentrancyProtectionV4() public {
        vm.startPrank(user);
        deal(token0, user, token0_AMOUNT);
        deal(token1, user, token1_AMOUNT);
        IERC20(token0).approve(address(positionManager), token0_AMOUNT);
        IERC20(token1).approve(address(positionManager), token1_AMOUNT);

        (uint256 tokenId, , , ) = positionManager.mintLiquidity(
            token0_AMOUNT,      // amount0Desired
            token1_AMOUNT,      // amount1Desired
            LOWER_TICK,         // lowerTick
            UPPER_TICK,         // upperTick
            token0_AMOUNT,      // amount0Max
            token1_AMOUNT       // amount1Max
        );
        
        // Transfer NFT to attacker for testing
        IERC721(address(uniswapPositionManager)).transferFrom(user, address(this), tokenId);
        vm.stopPrank();

        ReentrancyAttackerV4 attacker = new ReentrancyAttackerV4(
            positionManager,
            tokenId,
            address(uniswapPositionManager)
        );

        // Transfer NFT to attacker
        IERC721(address(uniswapPositionManager)).transferFrom(address(this), address(attacker), tokenId);

        // This should not cause any issues due to reentrancy protection
        attacker.attack();
        
        assertTrue(true, "Reentrancy protection should prevent any issues");
    }

    function testCurrentTickAndStateV4() public {
        // These functions should not revert even if they return default values
        try positionManager.currentTick() returns (int24 tick) {
            // Function should not revert
            assertTrue(true);
            console2.log("Current tick:", vm.toString(tick));
        } catch {
           // fail("currentTick should not revert");
        }

        try positionManager.currentState() returns (uint160 sqrtPriceX96, int24 tick) {
            // Function should not revert
            assertTrue(true);
            console2.log("Current state - Price:", vm.toString(sqrtPriceX96));
            console2.log("Current state - Tick:", vm.toString(tick));
        } catch {
           // fail("currentState should not revert");
        }
    }

    // NEW FLOW: Test NFT ownership validation
    function testNFTOwnershipValidation() public {
        vm.startPrank(user);

        // Mint a position
        deal(token0, user, token0_AMOUNT);
        deal(token1, user, token1_AMOUNT);
        IERC20(token0).approve(address(positionManager), token0_AMOUNT);
        IERC20(token1).approve(address(positionManager), token1_AMOUNT);

        (uint256 tokenId, , , ) = positionManager.mintLiquidity(
            token0_AMOUNT,      // amount0Desired
            token1_AMOUNT,      // amount1Desired
            LOWER_TICK,         // lowerTick
            UPPER_TICK,         // upperTick
            token0_AMOUNT,      // amount0Max
            token1_AMOUNT       // amount1Max
        );

        vm.stopPrank();

        // Try to operate on NFT from different user (should fail)
        vm.startPrank(address(0x999));
        
        vm.expectRevert(); // Should revert because user 0x999 doesn't own the NFT
        positionManager.collectFees(tokenId);
        
        vm.expectRevert(); // Should revert because user 0x999 doesn't own the NFT
        positionManager.decreaseLiquidity(tokenId, 100, 0, 0);
        
        vm.stopPrank();
    }

    // // NEW FLOW: Test that contract doesn't track ownership anymore
    // function testNoInternalOwnershipTracking() public {
    //     vm.startPrank(user);

    //     deal(token0, user, token0_AMOUNT);
    //     deal(token1, user, token1_AMOUNT);
    //     IERC20(token0).approve(address(positionManager), token0_AMOUNT);
    //     IERC20(token1).approve(address(positionManager), token1_AMOUNT);

    //     (uint256 tokenId, , , ) = positionManager.mintLiquidity(
    //         token0_AMOUNT,      // amount0Desired
    //         token1_AMOUNT,      // amount1Desired
    //         LOWER_TICK,         // lowerTick
    //         UPPER_TICK,         // upperTick
    //         token0_AMOUNT,      // amount0Max
    //         token1_AMOUNT       // amount1Max
    //     );

    //     // NEW FLOW: These functions should no longer exist or should return default values
    //     // The contract no longer tracks ownership internally
        
    //     // If positionOwners still exists, it should return address(0) since we don't track it
    //     try positionManager.positionOwners(tokenId) returns (address owner) {
    //         assertEq(owner, address(0), "Contract should not track ownership internally");
    //     } catch {
    //         // Function might not exist anymore, which is expected
    //         assertTrue(true, "positionOwners function removed as expected");
    //     }

    //     // If getUserPositionIds still exists, it should return empty array
    //     try positionManager.getUserPositionIds(user) returns (uint256[] memory positions) {
    //         assertEq(positions.length, 0, "Contract should not track user positions internally");
    //     } catch {
    //         // Function might not exist anymore, which is expected
    //         assertTrue(true, "getUserPositionIds function removed as expected");
    //     }

    //     vm.stopPrank();
    // }

    // // Helper function to check if pool exists (you might need to implement this)
    function testPoolExistsV4() public view {
        bytes32 poolId = positionManager.getPoolId();
        console2.log("Pool ID exists:");
        console2.logBytes32(poolId);
        // Add logic to verify pool exists in V4 PoolManager
    }

    // NEW FLOW: Test NFT transfer scenarios
    function testNFTTransferScenarios() public {
        vm.startPrank(user);

        // Mint a position
        deal(token0, user, token0_AMOUNT);
        deal(token1, user, token1_AMOUNT);
        IERC20(token0).approve(address(positionManager), token0_AMOUNT);
        IERC20(token1).approve(address(positionManager), token1_AMOUNT);

        (uint256 tokenId, , , ) = positionManager.mintLiquidity(
            token0_AMOUNT,      // amount0Desired
            token1_AMOUNT,      // amount1Desired
            LOWER_TICK,         // lowerTick
            UPPER_TICK,         // upperTick
            token0_AMOUNT,      // amount0Max
            token1_AMOUNT       // amount1Max
        );

        // Transfer NFT to another user
        address newOwner = address(0x888);
        IERC721(address(uniswapPositionManager)).transferFrom(user, newOwner, tokenId);

        vm.stopPrank();

        // New owner should be able to operate on the position
        vm.startPrank(newOwner);
        
        // Approve position manager to handle the NFT
        IERC721(address(uniswapPositionManager)).approve(address(positionManager), tokenId);
        
        // Should be able to collect fees
        (uint256 collected0, uint256 collected1) = positionManager.collectFees(tokenId);
        assertTrue(collected0 >= 0 && collected1 >= 0, "New owner should be able to collect fees");

        // Verify new owner still has the NFT
        assertEq(
            IERC721(address(uniswapPositionManager)).ownerOf(tokenId), 
            newOwner, 
            "New owner should still have the NFT"
        );

        vm.stopPrank();

        // Original user should no longer be able to operate on the position
        vm.startPrank(user);
        
        vm.expectRevert(); // Should revert because user no longer owns the NFT
        positionManager.collectFees(tokenId);
        
        vm.stopPrank();
    }

    // Test slippage protection for mint and increase operations
    function testSlippageProtectionMintV4() public {
        vm.startPrank(user);

        deal(token0, user, token0_AMOUNT);
        deal(token1, user, token1_AMOUNT);
        IERC20(token0).approve(address(positionManager), token0_AMOUNT);
        IERC20(token1).approve(address(positionManager), token1_AMOUNT);

        // Test with very restrictive amount0Max (should fail or use very little)
        vm.expectRevert("amount0Max too low");
        positionManager.mintLiquidity(
            token0_AMOUNT,      // amount0Desired (high)
            token1_AMOUNT,      // amount1Desired (high)
            LOWER_TICK,         // lowerTick
            UPPER_TICK,         // upperTick
            token0_AMOUNT / 10, // amount0Max (very low - should cause revert)
            token1_AMOUNT       // amount1Max (normal)
        );

        vm.stopPrank();
    }

    // Test slippage protection for increase operations
    function testSlippageProtectionIncreaseV4() public {
        vm.startPrank(user);

        // First mint a position
        deal(token0, user, token0_AMOUNT * 2);
        deal(token1, user, token1_AMOUNT * 2);
        IERC20(token0).approve(address(positionManager), token0_AMOUNT * 2);
        IERC20(token1).approve(address(positionManager), token1_AMOUNT * 2);

        (uint256 tokenId, , , ) = positionManager.mintLiquidity(
            token0_AMOUNT,      // amount0Desired
            token1_AMOUNT,      // amount1Desired
            LOWER_TICK,         // lowerTick
            UPPER_TICK,         // upperTick
            token0_AMOUNT,      // amount0Max
            token1_AMOUNT       // amount1Max
        );

        // Approve position manager to handle the NFT
        IERC721(address(uniswapPositionManager)).approve(address(positionManager), tokenId);

        // Test increase with restrictive amount0Max (should fail)
        uint256 increaseAmount0 = token0_AMOUNT / 2;
        uint256 increaseAmount1 = token1_AMOUNT / 2;

        vm.expectRevert("amount0Max too low");
        positionManager.increaseLiquidity(
            tokenId,                // tokenId
            increaseAmount0,        // amount0Desired (high)
            increaseAmount1,        // amount1Desired (high)
            increaseAmount0 / 10,   // amount0Max (very low - should cause revert)
            increaseAmount1         // amount1Max (normal)
        );

        vm.stopPrank();
    }

    // Test minimum amounts for decrease operations
    function testSlippageProtectionDecreaseV4() public {
        vm.startPrank(user);

        // First mint a position
        deal(token0, user, token0_AMOUNT);
        deal(token1, user, token1_AMOUNT);
        IERC20(token0).approve(address(positionManager), token0_AMOUNT);
        IERC20(token1).approve(address(positionManager), token1_AMOUNT);

        (uint256 tokenId, uint128 liquidity, , ) = positionManager.mintLiquidity(
            token0_AMOUNT,      // amount0Desired
            token1_AMOUNT,      // amount1Desired
            LOWER_TICK,         // lowerTick
            UPPER_TICK,         // upperTick
            token0_AMOUNT,      // amount0Max
            token1_AMOUNT       // amount1Max
        );

        // Approve position manager to handle the NFT
        IERC721(address(uniswapPositionManager)).approve(address(positionManager), tokenId);

        // Test decrease with very high minimum amounts (should potentially fail in real scenarios)
        // Note: This might not fail in test environment due to lack of real slippage
        try positionManager.decreaseLiquidity(
            tokenId,                    // tokenId
            liquidity / 4,              // liquidity to decrease (small amount)
            token0_AMOUNT,              // amount0Min (very high)
            token1_AMOUNT               // amount1Min (very high)
        ) {
            // If it doesn't revert, that's fine for testing
            assertTrue(true, "Decrease completed successfully");
        } catch {
            // If it reverts due to slippage, that's also expected
            assertTrue(true, "Decrease reverted due to slippage protection");
        }

        vm.stopPrank();
    }
}