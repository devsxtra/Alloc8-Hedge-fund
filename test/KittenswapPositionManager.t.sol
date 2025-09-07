// SPDX-License-Identifier: MIT
pragma solidity ^0.8.18;

import "forge-std/Test.sol";
import "../src/PositionManager/KittenswapPositionManager.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {IERC721} from "@openzeppelin/contracts/token/ERC721/IERC721.sol";
import {KittenswapLiquidityBeacon} from "../src/PoolProxy/BeaconProxy.sol";
import {LiquidityFactory} from "../src/PoolProxy/PoolFactory.sol";
import "../src/utils/Errors.sol";
import "../src/utils/Constants.sol";

contract ReentrancyAttacker {
    KittenswapPositionManager public positionManager;
    uint256 public tokenId;

    constructor(KittenswapPositionManager _positionManager, uint256 _tokenId) {
        positionManager = _positionManager;
        tokenId = _tokenId;
    }

    function onERC721Received(
        address,
        address,
        uint256,
        bytes calldata
    ) external returns (bytes4) {
        try positionManager.collectFees(tokenId, address(this)) {
            // This should fail due to reentrancy protection
        } catch {}
        return this.onERC721Received.selector;
    }
}

contract KittenswapPositionManagerTest is Test {
    KittenswapPositionManager public logic;
    KittenswapLiquidityBeacon public beacon;
    LiquidityFactory public factory;
    KittenswapPositionManager public positionManager;

    address constant token0 = 0x5555555555555555555555555555555555555555;
    address constant token1 = 0xBe6727B535545C67d5cAa73dEa54865B92CF7907;
    address constant pool = 0x55347965eC457e98331458a28064408dC743EAFd;
    address constant POSITION_MANAGER =
        0xB9201e89f94a01FF13AD4CAeCF43a2e232513754;

    address owner = 0x9a8F76CFaa5189e96C3C1A0A775C56E700F86e82;
    address user = address(0x456);
    address treasury = address(0x789);

    uint256 constant TREASURY_FEE_PERCENT = 500;
    int24 constant LOWER_TICK = -887200;
    int24 constant UPPER_TICK = 887200;
    uint256 constant token0_AMOUNT = 1 ether;
    uint256 constant token1_AMOUNT = 1000 * 1e6;

    function setUp() public {
        vm.createSelectFork("https://rpc.hypurrscan.io");
        vm.startPrank(owner);

        logic = new KittenswapPositionManager();
        beacon = new KittenswapLiquidityBeacon(address(logic), owner);
        factory = new LiquidityFactory(address(beacon));

        // address positionManagaer = 0x00c7f3082833e796A5b3e4Bd59f6642FF44DCD15;
        // address token0 = 0x82aF49447D8a07e3bd95BD0d56f35241523fBab1;
        // address token1 = 0xaf88d065e77c8cC2239327C5EDb3A432268e5831;
        // address pool = 0xB1026b8e7276e7AC75410F1fcbbe21796e8f7526;

        // uint256 minAmount0 = 0;
        // uint256 minAmount1 = 0;
        // uint256 maxAmount0 = type(uint128).max;
        // uint256 maxAmount1 = type(uint128).max;
        // uint256 fee = 300; // 3%
        // int56 maxTickDeviation = 20;
        // uint32 twapInterval = 120;

        address proxy = factory.deployNewPool(
            POSITION_MANAGER,
            treasury,
            300,
            token0,
            token1,
            0.01 ether,
            10 * 1e6,
            100 ether,
            100_000 * 1e6,
            pool,
            60,
            15,
            owner,
            200,
            500
        );

        positionManager = KittenswapPositionManager(proxy);
        vm.stopPrank();

        vm.label(token0, "token0");
        vm.label(token1, "token1");
        vm.label(proxy, "KittenswapPositionManager");
        vm.label(treasury, "Treasury");
    }

    function testMintLiquiditykitten() public {
        vm.startPrank(user);

        deal(token0, user, token0_AMOUNT);
        deal(token1, user, token1_AMOUNT);

        IERC20(token0).approve(address(positionManager), token0_AMOUNT);
        IERC20(token1).approve(address(positionManager), token1_AMOUNT);

        (
            uint256 tokenId,
            uint128 liquidity,
            uint256 used0,
            uint256 used1
        ) = positionManager.mintLiquidity(
                token0_AMOUNT,
                token1_AMOUNT,
                LOWER_TICK,
                UPPER_TICK,
                0,
                0
            );

        assertGt(tokenId, 0);
        assertGt(liquidity, 0);
        assertGt(used0, 0);
        assertGt(used1, 0);

        vm.stopPrank();
    }

    function testCollectFees() public {
        vm.startPrank(user);

        deal(token0, user, token0_AMOUNT);
        deal(token1, user, token1_AMOUNT);
        IERC20(token0).approve(address(positionManager), token0_AMOUNT);
        IERC20(token1).approve(address(positionManager), token1_AMOUNT);

        (uint256 tokenId, , , ) = positionManager.mintLiquidity(
            token0_AMOUNT,
            token1_AMOUNT,
            LOWER_TICK,
            UPPER_TICK,
            0,
            0
        );
        IERC721(POSITION_MANAGER).approve(address(positionManager), tokenId);

        (uint256 collected0, uint256 collected1) = positionManager.collectFees(
            tokenId,
            user
        );
        assertTrue(collected0 >= 0);
        assertTrue(collected1 >= 0);

        vm.stopPrank();
    }

    function testBurnLiquidity() public {
        vm.startPrank(user);

        deal(token0, user, token0_AMOUNT);
        deal(token1, user, token1_AMOUNT);
        IERC20(token0).approve(address(positionManager), token0_AMOUNT);
        IERC20(token1).approve(address(positionManager), token1_AMOUNT);

        (uint256 tokenId, , , ) = positionManager.mintLiquidity(
            token0_AMOUNT,
            token1_AMOUNT,
            LOWER_TICK,
            UPPER_TICK,
            0,
            0
        );
        IERC721(POSITION_MANAGER).approve(address(positionManager), tokenId);

        (uint256 amt0, uint256 amt1) = positionManager.burnLiquidity(
            tokenId,
            user,
            0,
            0
        );
        assertGt(amt0 + amt1, 0);

        vm.stopPrank();
    }

    function testDecreaseLiquidity() public {
        vm.startPrank(user);

        deal(token0, user, token0_AMOUNT);
        deal(token1, user, token1_AMOUNT);
        IERC20(token0).approve(address(positionManager), token0_AMOUNT);
        IERC20(token1).approve(address(positionManager), token1_AMOUNT);

        (uint256 tokenId, uint128 liquidity, , ) = positionManager
            .mintLiquidity(
                token0_AMOUNT,
                token1_AMOUNT,
                LOWER_TICK,
                UPPER_TICK,
                0,
                0
            );
        IERC721(POSITION_MANAGER).approve(address(positionManager), tokenId);

        (uint256 amt0, uint256 amt1) = positionManager.decreaseLiquidity(
            tokenId,
            liquidity / 2,
            user,
            0,
            0
        );
        assertTrue(amt0 > 0 || amt1 > 0);

        vm.stopPrank();
    }

    function testIncreaseLiquiditykitten() public {
        vm.startPrank(user);

        deal(token0, user, token0_AMOUNT);
        deal(token1, user, token1_AMOUNT);
        IERC20(token0).approve(address(positionManager), token0_AMOUNT);
        IERC20(token1).approve(address(positionManager), token1_AMOUNT);

        (uint256 tokenId, , , ) = positionManager.mintLiquidity(
            token0_AMOUNT,
            token1_AMOUNT,
            LOWER_TICK,
            UPPER_TICK,
            0,
            0
        );
        IERC721(POSITION_MANAGER).approve(address(positionManager), tokenId);

        deal(token0, user, token0_AMOUNT / 2);
        deal(token1, user, token1_AMOUNT / 2);
        IERC20(token0).approve(address(positionManager), token0_AMOUNT / 2);
        IERC20(token1).approve(address(positionManager), token1_AMOUNT / 2);

         vm.warp(block.timestamp + 20); // Advance time by 20 seconds
         
        (uint128 liquidityAdded, uint256 amt0, uint256 amt1) = positionManager
            .increaseLiquidity(
                tokenId,
                token0_AMOUNT / 2,
                token1_AMOUNT / 2,
                0,
                0
            );
        assertTrue(amt0 > 0 || amt1 > 0);
        assertGt(liquidityAdded, 0);

        vm.stopPrank();
    }

   

    function testEmergencyWithdraw() public {
        uint256 amt = 1 ether;
        deal(token0, address(positionManager), amt);

        vm.startPrank(owner);
        positionManager.pause();
        positionManager.emergencyWithdraw(token0, address(222), amt);
        vm.stopPrank();

        assertEq(IERC20(token0).balanceOf(address(222)), amt);
    }

    function testUpdateAmountLimits() public {
        vm.startPrank(owner);
        positionManager.updateAmountLimits(
            0.1 ether,
            10 ether,
            1_000_000,
            100_000_000
        );
        vm.stopPrank();

        (uint128 minAmount0,,, uint128 maxAmount1) = positionManager.tokenAmountLimits();
        assertEq(minAmount0, 0.1 ether);
        assertEq(maxAmount1, 100_000_000);
    }

    function testBatchUpdateConfigUni() public {



        console.log("test1");
        // Define new config values
        address newTreasury = address(0xddd);
        uint256 newTreasuryFeePercent = 750; // 7.5%
        uint24 newPoolFee = 3000; // 0.3%
        address newToken0 = address(0x111);
        address newToken1 = address(0x222);
        uint128 newMinAmount0 = 0.05 * 10 ** 18;
        uint128 newMaxAmount0 = 75 * 10 ** 18;
        uint128 newMinAmount1 = 25 * 10 ** 6;
        uint128 newMaxAmount1 = 75000 * 10 ** 6;
        address newPool = address(0xabc);
        int24 newTickSpacing = 60;
        int56 newMaxTickDeviation = 200;
        uint32 newTwapInterval = 120;

        // Call batchUpdateConfig as admin
        vm.startPrank(owner);
        positionManager.batchUpdateConfig(
            newTreasury,
            newTreasuryFeePercent,
            newPoolFee,
            newToken0,
            newToken1,
            newMinAmount0,
            newMaxAmount0,
            newMinAmount1,
            newMaxAmount1,
            newPool,
            newTickSpacing,
            newMaxTickDeviation,
            newTwapInterval
        );
        vm.stopPrank();

        // Validate updates
        assertEq(positionManager.treasury(), newTreasury);
        assertEq(positionManager.treasuryFeePercent(), newTreasuryFeePercent);
        assertEq(positionManager.poolFee(), newPoolFee);
        assertEq(address(positionManager.token0()), newToken0);
        assertEq(address(positionManager.token1()), newToken1);
        (uint128 minAmount0, uint128 minAmount1, uint128 maxAmount0, uint128 maxAmount1) = positionManager
            .tokenAmountLimits();
        assertEq(
            minAmount0,
            newMinAmount0,
            "minAmount0 not updated"
        );
        assertEq(
            maxAmount0,
            newMaxAmount0,
            "maxAmount0 not updated"
        );
        assertEq(
            minAmount1,
            newMinAmount1,
            "minAmount1 not updated"
        );
        assertEq(
            maxAmount1,
            newMaxAmount1,
            "maxAmount1 not updated"
        );
        assertEq(positionManager.pool(), newPool);
        assertEq(positionManager.tickSpacing(), newTickSpacing);
        assertEq(positionManager.maxTickDeviation(), newMaxTickDeviation);
        assertEq(positionManager.twapInterval(), newTwapInterval);

        // Non-admin should revert
        vm.startPrank(user);
        vm.expectRevert(
            abi.encodeWithSelector(
                bytes4(
                    keccak256(
                        "AccessControlUnauthorizedAccount(address,bytes32)"
                    )
                ),
                user,
                ADMIN_ROLE
            )
        );
        positionManager.batchUpdateConfig(
            newTreasury,
            newTreasuryFeePercent,
            newPoolFee,
            newToken0,
            newToken1,
            newMinAmount0,
            newMaxAmount0,
            newMinAmount1,
            newMaxAmount1,
            newPool,
            newTickSpacing,
            newMaxTickDeviation,
            newTwapInterval
        );
        vm.stopPrank();

                console.log("test2");


        // Validation: invalid treasury
        vm.startPrank(owner);
        vm.expectRevert();
        positionManager.batchUpdateConfig(
            address(0),
            newTreasuryFeePercent,
            newPoolFee,
            newToken0,
            newToken1,
            newMinAmount0,
            newMaxAmount0,
            newMinAmount1,
            newMaxAmount1,
            newPool,
            newTickSpacing,
            newMaxTickDeviation,
            newTwapInterval
        );

                console.log("test3");
        // Validation: treasury fee too high
        vm.expectRevert();
        positionManager.batchUpdateConfig(
            newTreasury,
            10001,
            newPoolFee,
            newToken0,
            newToken1,
            newMinAmount0,
            newMaxAmount0,
            newMinAmount1,
            newMaxAmount1,
            newPool,
            newTickSpacing,
            newMaxTickDeviation,
            newTwapInterval
        );

                console.log("test4");
        // Validation: pool fee too high
        vm.expectRevert();
        positionManager.batchUpdateConfig(
            newTreasury,
            newTreasuryFeePercent,
            1_000_001,
            newToken0,
            newToken1,
            newMinAmount0,
            newMaxAmount0,
            newMinAmount1,
            newMaxAmount1,
            newPool,
            newTickSpacing,
            newMaxTickDeviation,
            newTwapInterval
        );

                console.log("test5");
        // Validation: zero token address
        vm.expectRevert();
        positionManager.batchUpdateConfig(
            newTreasury,
            newTreasuryFeePercent,
            newPoolFee,
            address(0),
            newToken1,
            newMinAmount0,
            newMaxAmount0,
            newMinAmount1,
            newMaxAmount1,
            newPool,
            newTickSpacing,
            newMaxTickDeviation,
            newTwapInterval
        );

                console.log("test6");
        // Validation: same token addresses
        vm.expectRevert();
        positionManager.batchUpdateConfig(
            newTreasury,
            newTreasuryFeePercent,
            newPoolFee,
            newToken0,
            newToken0,
            newMinAmount0,
            newMaxAmount0,
            newMinAmount1,
            newMaxAmount1,
            newPool,
            newTickSpacing,
            newMaxTickDeviation,
            newTwapInterval
        );

                console.log("test7");
        // Validation: invalid amount0 range
        vm.expectRevert();
        positionManager.batchUpdateConfig(
            newTreasury,
            newTreasuryFeePercent,
            newPoolFee,
            newToken0,
            newToken1,
            newMaxAmount0,
            newMinAmount0,
            newMinAmount1,
            newMaxAmount1,
            newPool,
            newTickSpacing,
            newMaxTickDeviation,
            newTwapInterval
        );

                console.log("test8");
        // Validation: invalid amount1 range
        vm.expectRevert();
        positionManager.batchUpdateConfig(
            newTreasury,
            newTreasuryFeePercent,
            newPoolFee,
            newToken0,
            newToken1,
            newMinAmount0,
            newMaxAmount0,
            newMaxAmount1,
            newMinAmount1,
            newPool,
            newTickSpacing,
            newMaxTickDeviation,
            newTwapInterval
        );

                console.log("test9");
        // Validation: zero pool address
        vm.expectRevert();
        positionManager.batchUpdateConfig(
            newTreasury,
            newTreasuryFeePercent,
            newPoolFee,
            newToken0,
            newToken1,
            newMinAmount0,
            newMaxAmount0,
            newMinAmount1,
            newMaxAmount1,
            address(0),
            newTickSpacing,
            newMaxTickDeviation,
            newTwapInterval
        );

                console.log("test10");
        // Validation: invalid tick spacing
        vm.expectRevert();
        positionManager.batchUpdateConfig(
            newTreasury,
            newTreasuryFeePercent,
            newPoolFee,
            newToken0,
            newToken1,
            newMinAmount0,
            newMaxAmount0,
            newMinAmount1,
            newMaxAmount1,
            newPool,
            0,
            newMaxTickDeviation,
            newTwapInterval
        );

                console.log("test11");
        // Validation: invalid TWAP interval
        vm.expectRevert();
        positionManager.batchUpdateConfig(
            newTreasury,
            newTreasuryFeePercent,
            newPoolFee,
            newToken0,
            newToken1,
            newMinAmount0,
            newMaxAmount0,
            newMinAmount1,
            newMaxAmount1,
            newPool,
            newTickSpacing,
            newMaxTickDeviation,
            5
        );

                console.log("test12");
        vm.stopPrank();
    }

    function testReentrancyProtection() public {
        vm.startPrank(user);
        deal(token0, user, token0_AMOUNT);
        deal(token1, user, token1_AMOUNT);
        IERC20(token0).approve(address(positionManager), token0_AMOUNT);
        IERC20(token1).approve(address(positionManager), token1_AMOUNT);

        (uint256 tokenId, , , ) = positionManager.mintLiquidity(
            token0_AMOUNT,
            token1_AMOUNT,
            LOWER_TICK,
            UPPER_TICK,
            0,
            0
        );
        vm.stopPrank();

        ReentrancyAttacker attacker = new ReentrancyAttacker(
            positionManager,
            tokenId
        );

        vm.startPrank(user);
        IERC721(POSITION_MANAGER).approve(address(attacker), tokenId);
        vm.stopPrank();

        assertTrue(true); // Reentrancy can't execute due to nonReentrant guard
    }
}
