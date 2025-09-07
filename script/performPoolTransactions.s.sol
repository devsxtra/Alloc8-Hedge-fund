// SPDX-License-Identifier: MIT
pragma solidity ^0.8.24;

import "forge-std/Script.sol";

// Minimal interface for account abstraction smart account
interface IModularAccount {
    function execute(address dest, uint256 value, bytes calldata func) external;
}

// Interface for the SessionPolicyModule function
interface ISessionPolicyModule {
    function createSessionPolicy(
        address agent,
        address target,
        bytes4 functionSig,
        uint256 maxValue
    ) external;
}

/**
 * @title CreateSessionPolicy
 * @notice Foundry script to create a session key using SessionPolicyModule via execute() from Modular4337Account
 */
contract CreateSessionPolicy is Script {
    address constant MODULAR_ACCOUNT = 0xbca20C5FAd6A7180EeFEB8c7C8208f141A50b16E;
    address constant SESSION_POLICY_MODULE = 0xB4774196dE528820D5bB5dF62797775bf4cc9BC0;


    function run() external {
        uint256 pk = vm.envUint("PRIVATE_KEY_MAIN_DEPLOYER"); // Owner of Modular4337Account
        vm.startBroadcast(pk);

        // 📜 Policy Parameters
        address target = 0x82aF49447D8a07e3bd95BD0d56f35241523fBab1; // No restriction
        bytes4 functionSig = 0x095ea7b3; // No restriction
        uint256 maxValue = 0; // No ETH limit
        address agent = 0x4bF39E2407d347A234a11Ea6e7f603182ac1DeB2;

        // 🎯 Encode call to SessionPolicyModule
        bytes memory encodedCall = abi.encodeWithSelector(
            ISessionPolicyModule.createSessionPolicy.selector,
            agent,
            target,
            functionSig,
            maxValue
        );

        // 🧾 Execute via Modular4337Account
        IModularAccount(MODULAR_ACCOUNT).execute(
            SESSION_POLICY_MODULE,
            0,
            encodedCall
        );

        vm.stopBroadcast();
    }
}
