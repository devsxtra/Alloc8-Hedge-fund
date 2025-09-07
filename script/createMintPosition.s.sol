// SPDX-License-Identifier: MIT
pragma solidity ^0.8.18;

import "forge-std/Script.sol";
import "../src/PositionManager/CamelotPositionManager.sol";
import "../src/PoolProxy/BeaconProxy.sol";
import "../src/PoolProxy/PoolFactory.sol";
import "../src/interfaces/Externals/ICamelotNonfungiblePositionManager.sol";
import "../src/SmartAccount/Modular4337Account.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";

contract DeployScript is Script {
    uint256 deployerPrivateKey = vm.envUint("PRIVATE_KEY_AMIR");
    address deployer = vm.addr(deployerPrivateKey);
    address payable wallet = payable(0xf4807b3B91F8a62b2dffF04bE53f3E5aDFD74C84);
    address public constant MANAGER = 0x4E4836dA651B342E445d7b166BaB655cab930D0D;
    address public constant WETH = 0x82aF49447D8a07e3bd95BD0d56f35241523fBab1;
    address public constant USDC = 0xaf88d065e77c8cC2239327C5EDb3A432268e5831;
    CamelotPositionManager manager;
    Modular4337Account account;

    function setUp() public {
        manager = CamelotPositionManager(MANAGER);
        account = Modular4337Account(wallet);
    }

    function run() public {
        // 1. Load deployer private key from ENV


        vm.startBroadcast(deployerPrivateKey);

        // bytes memory approveCall = abi.encodeWithSelector(
        //     IERC20(WETH).approve.selector,
        //     address(manager),
        //     1 ether
        // );
        // account.execute(WETH, 0, approveCall);

        // bytes memory approveCall = abi.encodeWithSelector(
        //     IERC20(USDC).approve.selector,
        //     address(manager),
        //     10000000
        // );
        // account.execute(USDC, 0, approveCall);

        bytes memory mintCall = abi.encodeWithSelector(
            manager.mintLiquidity.selector,
            0.004 ether,
            8000000,
            -202260,
            -200850,
            0.003 ether,
            6200000
        );

        account.execute(address(manager), 0, mintCall);

        vm.stopBroadcast();
    }
}