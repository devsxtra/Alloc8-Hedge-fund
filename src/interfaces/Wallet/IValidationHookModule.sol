// SPDX-License-Identifier: MIT
pragma solidity ^0.8.18;

import "./IModule.sol";
import "account-abstraction/interfaces/PackedUserOperation.sol";

/// @title IValidationHookModule
/// @notice Interface for modules that provide user operation and signature validation logic.
interface IValidationHookModule is IModule {
    /**
     * @notice Called during validation to check user operation rules.
     * @param account The address of the account.
     * @param userOp The full ERC-4337 UserOperation.
     * @param userOpHash Hash of the UserOperation.
     */
    function preUserOpValidationHook(
        address account,
        PackedUserOperation calldata userOp,
        bytes32 userOpHash
    ) external view returns (uint256);

    /**
     * @notice Called by accounts to verify a signature using module-specific logic.
     * @param account The smart account address.
     * @param hash The hashed data signed.
     * @param signature The signature bytes.
     */
    function isValidSignature(
        address account,
        bytes32 hash,
        bytes calldata signature
    ) external view returns (bool);

    /**
     * @notice Called during runtime validation (optional) when account executes directly.
     * @param account The address of the account.
     * @param target The contract called.
     * @param value ETH value sent.
     * @param data The calldata sent.
     * @param signature Additional context / offchain signature.
     */
    function preRuntimeValidationHook(
        address account,
        address target,
        uint256 value,
        bytes calldata data,
        bytes calldata signature
    ) external view;
}
