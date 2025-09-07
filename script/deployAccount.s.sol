// SPDX-License-Identifier: MIT
pragma solidity ^0.8.18;

import "forge-std/Script.sol";
import "../src/SmartAccount/Modular4337Factory.sol";
import "../src/SmartAccount/Proxy.sol";
import "../src/SmartAccount/Modular4337Account.sol";

contract DeployAccountScript is Script {
    function setUp() public {}

    function run() public {
        uint256 deployerPrivateKey = vm.envUint("PRIVATE_KEY_TESTER");
        address owner = vm.addr(deployerPrivateKey); // replace with actual address

        vm.startBroadcast(deployerPrivateKey);

        // 4. Deploy Account
        Modular4337Factory factory = Modular4337Factory(0x0136960B94667C52ae17c45e50Fd2722c73EC813);
        bytes32 salt = keccak256("saltdasgjhg1");

        factory.deployAccount(owner, salt);

        vm.stopBroadcast();
    }
}
