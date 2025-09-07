// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
import {IValidationHookModule} from "../interfaces/Wallet/IValidationHookModule.sol";
import {IExecutionHookModule} from "../interfaces/Wallet/IExecutionHookModule.sol";
import "account-abstraction/interfaces/PackedUserOperation.sol";
import "../utils/Errors.sol";

/**
 * @title GlobalSessionPolicyModule
 * @notice ERC-6900 module enforcing:
 *         - allowed agents (signers)
 *         - allowed selectors per target
 *         - allowed spenders for ERC20 approvals
 */
contract GlobalSessionPolicyModule is IValidationHookModule, IExecutionHookModule, Ownable {
    // ─────────────────────────────────────────────
    // allowed Addresses
    // ─────────────────────────────────────────────

    address allowedAgent; // For easy enumeration
    mapping(address => bool) public isSpenderAllowed;
    mapping(address => mapping(bytes4 => bool)) public isActionAllowed;

    // ─────────────────────────────────────────────
    // agent storage
    // ─────────────────────────────────────────────
    mapping(address => address) public agentPolicies;
    uint256 private constant SIG_VALIDATION_FAILED = 1;

    bytes4 constant public APPROVE_SELECTOR = bytes4(keccak256("approve(address,uint256)"));

    // ─────────────────────────────────────────────
    // Events
    // ─────────────────────────────────────────────
    event AgentUpdated(address agent);
    event SpendersUpdated(address[] spenders, bool allowed);
    event SelectorsUpdated(bytes4[] selectors, address[] targets, bool allowed);
    event UpdatedAgentPolicy(address account, address agent);

    constructor() Ownable(msg.sender) {
    }

    modifier onlyAccount(address account) {
        if(msg.sender != account) revert NotAccount(msg.sender);
        _;
    }

    // ─────────────────────────────────────────────
    // ERC-6900 module interface
    // ─────────────────────────────────────────────

    function onInstall(address account) external override {
        agentPolicies[msg.sender] = allowedAgent;
        emit UpdatedAgentPolicy(account, allowedAgent);
    }

    function onUninstall(address account) external override {
        delete agentPolicies[msg.sender];
        emit UpdatedAgentPolicy(account, address(0));
    }

    function isModuleType(uint256 typeID) external pure override returns (bool) {
        return typeID == 1 || typeID == 2;
    }

    // ─────────────────────────────────────────────
    // Admin functions to manage account actions
    // ─────────────────────────────────────────────

    /// @notice bulk update allowed sspenders and selectors, also change the agent if needed
    /// @dev mark all true to allow all spenders and selectors else false
    function bulkUpdatePolices(address agent, address[] calldata spenders, address[] calldata targets, bytes4[] calldata selectors, bool allowed) external onlyOwner {
        if (targets.length != selectors.length) {
            revert InvalidParams();
        }

        allowedAgent = agent;
        emit AgentUpdated(agent);

        uint256 spendersLength = spenders.length;
        for (uint256 i = 0; i < spendersLength;) {
            isSpenderAllowed[spenders[i]] = allowed;
            unchecked {++i;}
        }

        if(spendersLength > 0) {
            emit SpendersUpdated(spenders, allowed);
        }

        uint256 targetsLength = targets.length;
        for (uint256 i = 0; i < targetsLength;) {
            isActionAllowed[targets[i]][selectors[i]] = allowed;
            unchecked {++i;}
        }

        if (targetsLength > 0) {
            emit SelectorsUpdated(selectors, targets, allowed);
        }
    }

    /// @notice Update allowed agent for a specific accounts
    /// @dev This will update the agent policy for the specified accounts, to be used in bulk operations
    function bulkUpdateAgentPolicies(address[] calldata accounts) external onlyOwner {
        address agent = allowedAgent;
        uint256 count = accounts.length;
        for (uint256 i = 0; i < count;) {
            agentPolicies[accounts[i]] = agent;
            emit UpdatedAgentPolicy(accounts[i], agent);

            unchecked {++i;}
        }
    }

    // ─────────────────────────────────────────────
    // Validation hook
    // ─────────────────────────────────────────────

    function preUserOpValidationHook(
        address account, // entityId unused, we now enforce per-account directly
        PackedUserOperation calldata userOp,
        bytes32 userOpHash
    ) external view override returns (uint256) {
        if (_isDummySignature(userOp.signature)) return SIG_VALIDATION_FAILED;
        address signer = _recover(userOpHash, userOp.signature);
        if(!_isAuthorizedAgent(account, signer)) revert UnauthorizedAgent(account, signer);
        return 0;
    }

    function isValidSignature(
        address account,
        bytes32 hash,
        bytes calldata sig
    ) external view override returns (bool) {
        address signer = _recover(hash, sig);
        return _isAuthorizedAgent(account, signer);
    }

    function preRuntimeValidationHook(
        address account,
        address target,
        uint256,
        bytes calldata data,
        bytes calldata
    ) external view override {
        _checkSelectorPolicies(account, data, target);
    }

    // ─────────────────────────────────────────────
    // Execution hook
    // ─────────────────────────────────────────────

    function preExecutionHook(
        address account,
        address target,
        uint256,
        bytes calldata data
    ) external override returns (bytes memory) {
        _checkSpenderPolicies(account, data);
        return "";
    }

    function postExecutionHook(address account, bytes calldata) external pure override {
        revert PostExecutionHookNotImplemented();
    }

    // ─────────────────────────────────────────────
    // Internal checks
    // ─────────────────────────────────────────────

    function _isAuthorizedAgent(address wallet, address signer) internal view returns (bool) {
        if (agentPolicies[wallet] == signer) {
            return true;
        }

        return false;
    }

    function _checkSelectorPolicies(address wallet, bytes calldata data, address target) internal view {
        bytes4 selector;
        assembly { selector := calldataload(add(data.offset, 0)) }

        if (target == address(0) || target == msg.sender || target == address(this)) {
            return; // Default to msg.sender if not specified
        }

        if (selector == APPROVE_SELECTOR) {
            return;
        }

        if (isActionAllowed[target][selector]) {
            return;
        }

        revert SelectorNotAllowed(selector, target);
    }

    function _checkSpenderPolicies(address wallet, bytes calldata data) internal view {
        bytes4 selector;
        address spender;
        assembly {
            selector := calldataload(data.offset)
            spender := shr(96, calldataload(add(data.offset, 16)))
        }

        if (selector == APPROVE_SELECTOR) {
            if (isSpenderAllowed[spender]) {
                return;
            }

            revert SpenderNotAllowed(spender);
        }
    }

    function _recover(bytes32 hash, bytes memory sig) internal pure returns (address) {
        if(sig.length != 65) revert InvalidSignatureLength();

        bytes32 r; bytes32 s; uint8 v;
        assembly {
            r := mload(add(sig, 32))
            s := mload(add(sig, 64))
            v := byte(0, mload(add(sig, 96)))
        }

        return ecrecover(hash, v, r, s);
    }

    /// @dev Detects if a signature is the known dummy format.
    function _isDummySignature(bytes memory sig) internal pure returns (bool) {
        if (sig.length != 65) return false;

        bytes32 r;
        bytes32 s;
        uint8 v;

        assembly {
            r := mload(add(sig, 32))
            s := mload(add(sig, 64))
            v := byte(0, mload(add(sig, 96)))
        }

        return r == bytes32(0) && s == bytes32(0) && v == 27;
    }

    receive() external payable {}
}