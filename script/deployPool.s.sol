// SPDX-License-Identifier: MIT
pragma solidity ^0.8.18;

import "forge-std/Script.sol";
import "../src/PositionManager/CamelotPositionManager.sol";
import "../src/PoolProxy/BeaconProxy.sol";
import "../src/PoolProxy/PoolFactory.sol";
import "../src/interfaces/Externals/ICamelotNonfungiblePositionManager.sol";
import "../src/PositionManager/UniswapPositionManager.sol";

contract DeployScript is Script {
    function setUp() public {}

    function run() public {
        // 1. Load deployer private key from ENV
        uint256 deployerPrivateKey = vm.envUint("PRIVATE_KEY_MAIN_DEPLOYER");
        address deployer = vm.addr(deployerPrivateKey);
        address safe = 0x9a8F76CFaa5189e96C3C1A0A775C56E700F86e82;

        vm.startBroadcast(deployerPrivateKey);

        // 2. Deploy the implementation
        // CamelotPositionManager implementation = new CamelotPositionManager();
        // console2.log("UniswapPositionManager Impl:", address(implementation));

        // 3. Deploy the Beacon
        // UniswapLiquidityBeacon beacon = new UniswapLiquidityBeacon(
        //     address(0x709Cb94C0f9c99a53Bac52c3debAFfc4Ba7bD4d0),
        //     safe
        // );
        // console2.log("UniswapLiquidityBeacon:", address(beacon));

        // 4. Deploy the Factory
        // LiquidityFactory factory = new LiquidityFactory(address(0x4A9CB99854967ec313dC53Bff286Ba9A2e1A05E4));
        // console2.log("LiquidityFactory:", address(factory));

        LiquidityFactory factory = LiquidityFactory(
            0x162098840ce1443fF378F7Ce445476bdC7C16568
        );

        // 5. Optional: Deploy a new pool
        address positionManagaer = 0xC36442b4a4522E871399CD717aBDD847Ab11FE88;
        address token0 = 0x82aF49447D8a07e3bd95BD0d56f35241523fBab1;
        address token1 = 0xFd086bC7CD5C481DCC9C85ebE478A1C0b69FCbb9;
        address pool = 0x641C00A822e8b671738d32a431a4Fb6074E5c79d;

        uint128 minAmount0 = 0;
        uint128 minAmount1 = 0;
        uint128 maxAmount0 = 2 ether;
        uint128 maxAmount1 = 4500000000;
        uint256 treasuryFee = 300; // 3%
        int56 maxTickDeviation = 80;
        uint32 twapInterval = 120;
        int24 tickSpacing = 10;
        uint24 poolFee = 500;

        address proxy = factory.deployNewPool(
            positionManagaer,
            safe,
            treasuryFee,
            token0,
            token1,
            minAmount0,
            minAmount1,
            maxAmount0,
            maxAmount1,
            pool,
            maxTickDeviation,
            twapInterval,
            safe,
            tickSpacing,
            poolFee
        );

        console2.log("Deployed Liquidity Pool Proxy:", proxy);

        vm.stopBroadcast();
    }
}
