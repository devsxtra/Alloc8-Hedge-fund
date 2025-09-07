// SPDX-License-Identifier: MIT
pragma solidity ^0.8.18;

/// @title IModule
/// @notice Minimal interface for modular extensions of a smart account (ERC-6900).
interface IModuleSessionPolicy {
    /**
     * @notice Called by the account when this module is installed.
     * @param account The account installing this module.
     */
    function onInstall(address account) external;

    /**
     * @notice Called by the account when this module is uninstalled.
     * @param account The account uninstalling this module.
     */
    function onUninstall(address account) external;

    /**
     * @notice Checks if this module matches a given type ID (per ERC-6900).
     * @param typeID The type identifier (1 = validation hook, 2 = execution hook).
     * @return True if supported.
     */
    function isModuleType(uint256 typeID) external view returns (bool);

    /**
     * @notice Validates a user operation hash and signature.
     * @param account The account validating the operation.
     * @param userOpHash The hash of the user operation.
     * @param signature The signature to validate.
     * @return True if valid, false otherwise.
     */
    function validateUserOp(
        address account,
        bytes32 userOpHash,
        bytes calldata signature
    ) external view returns (bool);

    function isValidSignature(
        address account,
        bytes32 hash,
        bytes calldata signature
    ) external view returns (bool);
}