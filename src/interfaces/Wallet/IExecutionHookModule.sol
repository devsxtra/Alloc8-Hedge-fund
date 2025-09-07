// SPDX-License-Identifier: MIT
pragma solidity ^0.8.18;

import "./IModule.sol";

/// @title IExecutionHookModule
/// @notice Interface for modules that enforce rules during execution.
interface IExecutionHookModule is IModule {
    /**
     * @notice Called before each execution by the account.
     * @param account The address of the account.
     * @param target The contract called.
     * @param value ETH sent.
     * @param data Calldata.
     */
    function preExecutionHook(
        address account,
        address target,
        uint256 value,
        bytes calldata data
    ) external returns (bytes memory);

    /**
     * @notice Called after execution if implemented by the module.
     * @param account The address of the account.
     * @param data The data from execution result.
     */
    function postExecutionHook(
        address account,
        bytes calldata data
    ) external;
}
