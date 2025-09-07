// SPDX-License-Identifier: BUSL-1.1
// Business Source License 1.1
// © 2025 Alloc8. Hayes Technologies Pte Ltd.
// Use of this software is governed by the Business Source License included in the LICENSE file.
// As of 2028-06-01, this software will be governed by the MIT License.
pragma solidity ^0.8.18;

/**
 * @title Proxy
 * @notice Minimal, immutable delegate proxy for Modular4337Account.
 * @dev Stores the implementation address at deployment and delegates all calls to it.
 *      Initialization via delegatecall is supported in the constructor.
 */
contract Proxy {
    /// @notice The implementation logic contract to which all calls are delegated.
    /// @dev Set immutably in the constructor.
    address public immutable implementation;

    /**
     * @notice Constructor to deploy the proxy and initialize the implementation.
     * @param _implementation The logic contract address to delegate calls to.
     * @param _initCall Optional ABI-encoded call to the logic contract's `initialize()` method.
     * @dev Performs a delegatecall to the implementation for setup.
     *      Will revert and bubble up any error if initialization fails.
     */
    constructor(address _implementation, bytes memory _initCall) payable {
        require(_implementation.code.length > 0, "Invalid implementation");
        implementation = _implementation;

        if (_initCall.length > 0) {
            (bool success, bytes memory result) = _implementation.delegatecall(_initCall);
            if (!success) {
                assembly {
                    revert(add(result, 32), mload(result))
                }
            }
        }
    }

    /**
     * @notice Fallback function that delegates any unknown call to the implementation contract.
     * @dev Forwards all calldata and returns or reverts based on the delegatecall result.
     */
    fallback() external payable {
        _delegate();
    }

    /**
     * @notice Receive function that allows receiving ETH.
     * @dev Delegates to the implementation contract for handling payable functions.
     */
    receive() external payable {
        _delegate();
    }

    /**
     * @dev Internal delegate function using inline assembly for minimal gas overhead.
     *      Copies calldata, performs delegatecall, and propagates returndata or reverts.
     */
    function _delegate() internal {
        address impl = implementation;
        assembly {
            // Copy call data to memory starting at position 0
            calldatacopy(0, 0, calldatasize())

            // Delegate call to the implementation contract
            let result := delegatecall(gas(), impl, 0, calldatasize(), 0, 0)

            // Copy the returndata from the delegate call
            returndatacopy(0, 0, returndatasize())

            // Return or revert based on the result
            switch result
            case 0 {
                revert(0, returndatasize())
            }
            default {
                return(0, returndatasize())
            }
        }
    }
}
