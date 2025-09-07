// SPDX-License-Identifier: BUSL-1.1
pragma solidity ^0.8.26;

import "@openzeppelin/contracts/interfaces/IERC1271.sol";
import "@openzeppelin/contracts/token/ERC721/IERC721Receiver.sol";
import "@openzeppelin/contracts/token/ERC1155/IERC1155Receiver.sol";
import "@openzeppelin/contracts/utils/introspection/IERC165.sol";

import "account-abstraction/core/BaseAccount.sol";
import "account-abstraction/interfaces/IEntryPoint.sol";

import "../interfaces/Wallet/IModule.sol";
import "../interfaces/Wallet/IValidationHookModule.sol";
import "../interfaces/Wallet/IExecutionHookModule.sol";
import "account-abstraction/interfaces/PackedUserOperation.sol";

/**
 * @title Modular4337Account
 * @notice A highly modular ERC-4337 smart account supporting ERC-6900 validation and execution hook modules.
 * @dev This contract can have modules installed that enforce session policies, allowlists, ERC20 spend limits,
 *      or other logic via hooks. It also supports fallback ECDSA signatures from the owner for compatibility.
 *      Modules implementing `isModuleType(1)` are treated as validation hooks; those with `isModuleType(2)` as execution hooks.
 */
contract Modular4337Account is BaseAccount, IERC721Receiver, IERC1155Receiver, IERC1271 {
    /// @notice Immutable EntryPoint address used for ERC-4337 flow
    IEntryPoint private entryPointAddress;

    /// @notice Externally owned address controlling this account
    address public owner;

    /// @notice Nonce for replay protection per ERC-4337
    uint256 public nonce;

    /// @dev Internal initialization flag to ensure one-time setup
    bool private _initialized;

    /// @notice Mapping of installed module addresses
    mapping(address => bool) public modules;

    /// @notice Ordered list of installed module addresses
    address[] public moduleList;

    uint256 private constant SIG_VALIDATION_FAILED = 1;

    /// Events emitted on key state changes
    event OwnerChanged(address indexed newOwner);
    event ModuleInstalled(address indexed module);
    event ModuleRemoved(address indexed module);

    /// @dev Restricts function to the account owner
    modifier onlyOwner() {
        require(msg.sender == owner, "Not owner");
        _;
    }

    /**
     * @notice Initializes the account, setting its owner. Callable only once.
     * @param _owner The EOA which controls this account
     */
    function initialize(address _owner, address _entryPoint) external {
        require(!_initialized, "Already initialized");
        require(_owner != address(0), "Zero owner");
        _initialized = true;
        owner = _owner;
        entryPointAddress = IEntryPoint(_entryPoint);
        emit OwnerChanged(_owner);
    }

    /**
     * @notice Installs a module, calling its `onInstall` hook.
     * @dev The module must implement `IModule` and have deployed code.
     * @param module Address of the module contract
     */
    function installModule(address module) external onlyOwner {
        require(!modules[module], "Already installed");
        require(module.code.length > 0, "Invalid module");
        modules[module] = true;
        moduleList.push(module);
        IModule(module).onInstall(address(this));
        emit ModuleInstalled(module);
    }

    /**
     * @notice Removes a previously installed module, calling its `onUninstall` hook.
     * @param module Address of the module contract
     */
    function removeModule(address module) external onlyOwner {
        require(modules[module], "Not installed");
        IModule(module).onUninstall(address(this));
        delete modules[module];
        emit ModuleRemoved(module);

        address[] storage mods = moduleList;
        uint256 len = mods.length;
        for (uint256 i = 0; i < len; ) {
            if (mods[i] == module) {
                mods[i] = mods[len - 1];
                mods.pop();
                break;
            }
            unchecked { ++i; }
        }
    }

    /**
     * @inheritdoc BaseAccount
     * @notice Validates a UserOperation, running validation hook modules and incrementing nonce.
     * @param userOp The packed ERC-4337 UserOperation
     * @param userOpHash The hash of the UserOperation
     * @param missingFunds Prefund value suggested by EntryPoint
     * @return validationData ERC-4337 validation data encoding signature validity & time ranges
     */
    function validateUserOp(
        PackedUserOperation calldata userOp,
        bytes32 userOpHash,
        uint256 missingFunds
    ) external override returns (uint256 validationData) {
        bool isSimulated = msg.sender != address(entryPointAddress);
        if (!isSimulated) {
            _requireFromEntryPoint();
        }

        validationData = _validateSignature(userOp, userOpHash);
        _validateNonce(userOp.nonce);

        if (!isSimulated) {
            address[] memory mods = moduleList;
            uint256 len = mods.length;
            for (uint256 i = 0; i < len; ) {
                address module = mods[i];
                if (modules[module] && IModule(module).isModuleType(1)) {
                    IValidationHookModule(module).preUserOpValidationHook(address(this), userOp, userOpHash);
                }
                unchecked { ++i; }
            }

            nonce++;
            _payPrefund(missingFunds);
        }
    }

    /**
     * @notice Executes a call from the account, after running execution hooks.
     * @param to The target contract to call
     * @param value ETH value to send
     * @param data Calldata for the call
     */
    function execute(address to, uint256 value, bytes calldata data) external payable {
        _requireFromEntryPointOrOwner();
        _runExecutionHooks(to, value, data);
        _call(to, value, data);
    }

    /**
     * @notice Executes multiple calls in a single batch, after running execution hooks for each.
     * @param dest Array of target contracts
     * @param data Array of calldata payloads for each call
     */
    function executeBatch(address[] calldata dest, bytes[] calldata data) external payable {
        _requireFromEntryPointOrOwner();
        require(dest.length == data.length, "Mismatched lengths");

        for (uint256 i = 0; i < dest.length; ) {
            _runExecutionHooks(dest[i], 0, data[i]);
            _call(dest[i], 0, data[i]);
            unchecked { ++i; }
        }
    }

    /**
     * @notice ERC-1271 signature validation used by external contracts
     * @param hash The hashed data signed
     * @param sig The signature bytes
     * @return ERC-1271 magic value if valid, else `0xffffffff`
     */
    function isValidSignature(bytes32 hash, bytes memory sig) external view override returns (bytes4) {
        address[] memory mods = moduleList;
        uint256 len = mods.length;
        for (uint256 i = 0; i < len; ) {
            address module = mods[i];
            if (modules[module] && IModule(module).isModuleType(1)) {
                if (IValidationHookModule(module).isValidSignature(address(this), hash, sig)) {
                    return bytes4(0x1626ba7e);
                }
            }
            unchecked { ++i; }
        }
        return _verifyOwnerSig(hash, sig) ? bytes4(0x1626ba7e) : bytes4(0xffffffff);
    }

    /**
     * @notice Deposits ETH into the EntryPoint to pay for future PackedUserOperations.
     */
    function depositToEntryPoint() external payable onlyOwner {
        require(msg.value > 0, "Zero value");
        entryPointAddress.depositTo{value: msg.value}(address(this));
    }

    /**
     * @notice Returns current ETH balance deposited to EntryPoint.
     * @return The deposit balance in wei.
     */
    function getEntryPointDeposit() external view returns (uint256) {
        return entryPointAddress.balanceOf(address(this));
    }

    function entryPoint() public view override returns (IEntryPoint) {
        return entryPointAddress;
    }

    /**
     * @dev Internal helper to call preExecutionHook on all execution modules
     */
    function _runExecutionHooks(address to, uint256 value, bytes calldata data) internal {
        address[] memory mods = moduleList;
        uint256 len = mods.length;
        for (uint256 i = 0; i < len; ) {
            address module = mods[i];
            if (modules[module] && IModule(module).isModuleType(2)) {
                IExecutionHookModule(module).preExecutionHook(address(this), to, value, data);
            }

            if (modules[module] && IModule(module).isModuleType(1)) {
                IValidationHookModule(module).preRuntimeValidationHook(address(this), to, value, data, "");
            }

            unchecked { ++i; }
        }
    }

    /**
     * @dev Validates signature using owner fallback or installed validation modules
     * @return 0 if valid, else SIG_VALIDATION_FAILED (1)
     */
    function _validateSignature(PackedUserOperation calldata userOp, bytes32 hash) internal view override returns (uint256) {
        require(userOp.signature.length == 65, "Invalid sig");
        if (_isDummySignature(userOp.signature)) return SIG_VALIDATION_FAILED;
        if (_verifyOwnerSig(hash, userOp.signature)) return 0;

        address[] memory mods = moduleList;
        uint256 len = mods.length;
        for (uint256 i = 0; i < len; ) {
            address module = mods[i];
            if (modules[module] && IModule(module).isModuleType(1)) {
                if (IValidationHookModule(module).isValidSignature(address(this), hash, userOp.signature)) {
                    return 0;
                }
            }
            unchecked { ++i; }
        }
        return SIG_VALIDATION_FAILED;
    }

    /**
     * @dev Executes a low-level call bubbling revert reasons
     */
    function _call(address target, uint256 value, bytes memory data) internal {
        (bool success, bytes memory result) = target.call{value: value}(data);
        if (!success) {
            assembly {
                revert(add(result, 32), mload(result))
            }
        }
    }

    /**
     * @dev Verifies owner ECDSA signature
     */
    function _verifyOwnerSig(bytes32 hash, bytes memory sig) internal view returns (bool) {
        (bytes32 r, bytes32 s, uint8 v) = _split(sig);
        return ecrecover(hash, v, r, s) == owner;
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

    /**
     * @dev Extracts ECDSA r,s,v from 65-byte signature
     */
    function _split(bytes memory sig) internal pure returns (bytes32 r, bytes32 s, uint8 v) {
        assembly {
            r := mload(add(sig, 32))
            s := mload(add(sig, 64))
            v := byte(0, mload(add(sig, 96)))
        }
    }

    /**
     * @notice Returns a dummy signature used for simulation.
     * @dev Structurally valid ECDSA signature: r = 0, s = 0, v = 27.
     * @return 65-byte dummy signature.
     */
    function getDummySignature() external pure returns (bytes memory) {
        return hex"000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000001b";
    }

    /**
     * @inheritdoc BaseAccount
     * @dev Requires strict nonce equality to prevent replay
     */
    function _validateNonce(uint256 userOpNonce) internal view override {
        require(userOpNonce == nonce, "Invalid nonce");
    }

    /**
     * @dev Restricts access to owner or EntryPoint
     */
    function _requireFromEntryPointOrOwner() internal view {
        require(msg.sender == address(entryPointAddress) || msg.sender == owner, "Unauthorized");
    }

    receive() external payable {}
    fallback() external payable {}

    function onERC721Received(address, address, uint256, bytes calldata) external pure override returns (bytes4) {
        return IERC721Receiver.onERC721Received.selector;
    }
    function onERC1155Received(address, address, uint256, uint256, bytes calldata) external pure override returns (bytes4) {
        return IERC1155Receiver.onERC1155Received.selector;
    }
    function onERC1155BatchReceived(address, address, uint256[] calldata, uint256[] calldata, bytes calldata) external pure override returns (bytes4) {
        return IERC1155Receiver.onERC1155BatchReceived.selector;
    }

    /**
     * @inheritdoc IERC165
     * @dev Supports ERC721, ERC1155, ERC1271, and ERC165 interfaces
     */
    function supportsInterface(bytes4 interfaceId) external pure override returns (bool) {
        return
            interfaceId == type(IERC721Receiver).interfaceId ||
            interfaceId == type(IERC1155Receiver).interfaceId ||
            interfaceId == type(IERC165).interfaceId ||
            interfaceId == type(IERC1271).interfaceId;
    }
}
