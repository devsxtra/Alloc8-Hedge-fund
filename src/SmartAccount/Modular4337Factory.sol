// SPDX-License-Identifier: BUSL-1.1
// Business Source License 1.1
// © 2025 Alloc8. Hayes Technologies Pte Ltd.
// Use of this software is governed by the Business Source License included in the LICENSE file.
// As of 2028-06-01, this software will be governed by the MIT License.
pragma solidity ^0.8.18;

import "./Proxy.sol";
import "./Modular4337Account.sol";
import "account-abstraction/interfaces/IEntryPoint.sol";
import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";
import "../utils/Constants.sol";

/**
 * @title Modular4337Factory
 * @notice Factory contract for deploying Modular4337Account proxies via CREATE2.
 * @dev Supports per-user wallet caps, deterministic address computation,
 *      and registry for vault contracts and ownership mappings.
 */
contract Modular4337Factory is Ownable, ReentrancyGuard {
    /// @notice Address of the Modular4337Account logic contract.
    address public immutable accountImplementation;

    /// @notice The EntryPoint contract used by all Modular4337Account instances.
    IEntryPoint public immutable entryPoint;

    /// @notice Whitelisted vault contract registry.
    mapping(address => bool) public vaults;

    /// @notice Maps each user to all wallets deployed by them.
    mapping(address => address[]) public userWalletLists;

    /// @notice Reverse mapping from deployed wallet to EOA creator.
    mapping(address => address) public userWalletOwner;

    /// @notice Per-user deployment nonce to prevent CREATE2 collision and enable deterministic address prediction.
    mapping(address => uint256) public userNonce;

    /// @notice Maximum number of accounts a user can deploy. Owner can change this cap.
    uint256 public maxWalletsPerUser = 5;

    /// @notice Emitted after a successful account deployment.
    event AccountDeployed(address indexed owner, address account, uint256 nonce, bytes32 finalSalt);

    /// @notice Emitted when a new vault is registered.
    event VaultAdded(address indexed vault);

    /// @notice Emitted when a vault is removed from the registry.
    event VaultRemoved(address indexed vault);

    /// @notice Emitted when the max wallet cap per user is updated.
    event MaxWalletsPerUserUpdated(uint256 newCap);

    /**
     * @notice Initializes the factory with a shared Modular4337Account implementation and entry point.
     * @param _entryPoint The ERC-4337 entry point address.
     */
    constructor(address _entryPoint) Ownable(msg.sender) {
        require(_entryPoint != address(0), "Zero EntryPoint");
        entryPoint = IEntryPoint(_entryPoint);
        accountImplementation = address(new Modular4337Account());
    }

    /**
     * @notice Deploys a new proxy smart account deterministically via CREATE2.
     * @param owner The EOA that will own the smart account.
     * @param userSalt Arbitrary user-supplied salt to differentiate CREATE2 address.
     * @return account The address of the newly deployed Modular4337Account proxy.
     */
    function deployAccount(address owner, bytes32 userSalt) external nonReentrant returns (address account) {
        require(userWalletLists[owner].length < maxWalletsPerUser, "Max wallets reached");

        uint256 nonce = userNonce[owner];

        bytes memory initData = abi.encodeWithSelector(
            Modular4337Account.initialize.selector,
            owner,
            address(entryPoint)
        );

        bytes memory bytecode = abi.encodePacked(
            type(Proxy).creationCode,
            abi.encode(accountImplementation, initData)
        );

        bytes32 finalSalt = keccak256(abi.encodePacked(owner, nonce, userSalt));

        assembly {
            account := create2(0, add(bytecode, 0x20), mload(bytecode), finalSalt)
            if iszero(account) {
                revert(0, 0)
            }
        }

        userWalletLists[owner].push(account);
        userWalletOwner[account] = owner;
        userNonce[owner] = nonce + 1;

        emit AccountDeployed(owner, account, nonce, finalSalt);
    }

    /**
     * @notice Computes the deterministic address of the next wallet for a user.
     * @dev Uses CREATE2 formula with factory address, salt, and bytecode hash.
     * @param owner The wallet creator address (EOA).
     * @param userSalt Arbitrary salt to customize the address.
     * @return predicted The address where the wallet would be deployed.
     */
    function computeAccountAddress(address owner, bytes32 userSalt) public view returns (address predicted) {
        uint256 nonce = userNonce[owner];

        bytes memory initData = abi.encodeWithSelector(
            Modular4337Account.initialize.selector,
            owner,
            address(entryPoint)
        );

        bytes memory bytecode = abi.encodePacked(
            type(Proxy).creationCode,
            abi.encode(accountImplementation, initData)
        );

        bytes32 finalSalt = keccak256(abi.encodePacked(owner, nonce, userSalt));
        bytes32 bytecodeHash = keccak256(bytecode);

        predicted = address(uint160(uint256(keccak256(abi.encodePacked(
            hex"ff",
            address(this),
            finalSalt,
            bytecodeHash
        )))));
    }

    /**
     * @notice Owner-only: sets a new cap on the number of wallets a user may deploy.
     * @param newCap The new maximum wallet limit per user.
     */
    function setMaxWalletsPerUser(uint256 newCap) external onlyOwner {
        require(newCap > 0, "Cap must be positive");
        maxWalletsPerUser = newCap;
        emit MaxWalletsPerUserUpdated(newCap);
    }

    /**
     * @notice Owner-only: adds a new vault to the whitelisted registry.
     * @param vault The vault contract address to allow.
     */
    function addVault(address vault) external onlyOwner nonReentrant {
        require(!vaults[vault], "Vault already registered");
        vaults[vault] = true;
        emit VaultAdded(vault);
    }

    function bulkAddVaults(address[] calldata vaultsToAdd) external onlyOwner nonReentrant {
        for (uint256 i = 0; i < vaultsToAdd.length; i++) {
            require(!vaults[vaultsToAdd[i]], "Vault already registered");
            vaults[vaultsToAdd[i]] = true;
            emit VaultAdded(vaultsToAdd[i]);
        }
    }

    /**
     * @notice Owner-only: removes an address from the vault registry.
     * @param vault The vault contract address to remove.
     */
    function removeVault(address vault) external onlyOwner nonReentrant {
        require(vaults[vault], "Vault not registered");
        vaults[vault] = false;
        emit VaultRemoved(vault);
    }

    /**
     * @notice Returns the list of all wallets deployed by a user.
     * @param user The address of the wallet creator.
     */
    function getUserWallets(address user) external view returns (address[] memory) {
        return userWalletLists[user];
    }

    /**
     * @notice Returns the current nonce for a given user.
     * @dev This nonce is used in the CREATE2 salt computation.
     * @param user The user address whose nonce is queried.
     */
    function getUserNonce(address user) external view returns (uint256) {
        return userNonce[user];
    }

    /**
     * @notice Returns the last wallet deployed by a user.
     * @param user The EOA that deployed the wallets.
     */
    function getLatestWallet(address user) external view returns (address) {
        uint256 count = userWalletLists[user].length;
        return count == 0 ? address(0) : userWalletLists[user][count - 1];
    }

    function AddStakeToEntryPoint(address entryPoint) external payable onlyOwner {
        // This function is a placeholder to allow the module to add stake to the EntryPoint.
        // It can be implemented as needed, or left empty if not required.
        // The module itself does not require any stake, but it can interact with the EntryPoint.
        IEntryPoint(entryPoint).addStake{ value: msg.value }(UNSTAKE_DELAY);
    }

    function UnlockStakeToEntryPoint(address entryPoint) external onlyOwner {
        IEntryPoint(entryPoint).unlockStake();
    }

    function WithdrawStakeFromEntryPoint(address entryPoint, address payable receiver) external onlyOwner {
        IEntryPoint(entryPoint).withdrawStake(receiver);
    }
}
