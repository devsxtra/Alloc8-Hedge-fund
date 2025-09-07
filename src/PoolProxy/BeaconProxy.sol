// SPDX-License-Identifier: BUSL-1.1
// Business Source License 1.1
// © 2025 Alloc8. Hayes Technologies Pte Ltd.
// Use of this software is governed by the Business Source License included in the LICENSE file.
// As of 2028-06-01, this software will be governed by the MIT License.
pragma solidity ^0.8.18;

import "@openzeppelin/contracts/proxy/beacon/UpgradeableBeacon.sol";

/**
 * @title CamelotLiquidityBeacon
 * @notice Beacon contract for managing upgradable CamelotPositionManager logic.
 * @dev Inherits Ownable from UpgradeableBeacon, no need to inherit explicitly again.
 */
contract CamelotLiquidityBeacon is UpgradeableBeacon {
    constructor(address implementation, address owner) UpgradeableBeacon(implementation, owner) {}
}
/**
 * @title UniswapLiquidityBeacon
 * @notice Beacon contract for managing upgradable CamelotPositionManager logic.
 * @dev Inherits Ownable from UpgradeableBeacon, no need to inherit explicitly again.
 */
contract UniswapLiquidityBeacon is UpgradeableBeacon {
    constructor(address implementation, address owner) UpgradeableBeacon(implementation, owner) {}
}
/**
 * @title pancakeswapLiquidityBeacon
 * @notice Beacon contract for managing upgradable PancakeswapPositionManager logic.
 * @dev Inherits Ownable from UpgradeableBeacon, no need to inherit explicitly again.
 */
contract PancakeswapLiquidityBeacon is UpgradeableBeacon {
    constructor(address implementation, address owner) UpgradeableBeacon(implementation, owner) {}
}
/**
 * @title KittenswapLiquidityBeacon
 * @notice Beacon contract for managing upgradable KittenswapPositionManager logic.
 * @dev Inherits Ownable from UpgradeableBeacon, no need to inherit explicitly again.
 */
contract KittenswapLiquidityBeacon is UpgradeableBeacon {
    constructor(address implementation, address owner) UpgradeableBeacon(implementation, owner) {}
}
/**
 * @title UniswapLiquidityBeacon
 * @notice Beacon contract for managing upgradable CamelotPositionManager logic.
 * @dev Inherits Ownable from UpgradeableBeacon, no need to inherit explicitly again.
 */
contract UniswapV4LiquidityBeacon is UpgradeableBeacon {
    constructor(address implementation, address owner) UpgradeableBeacon(implementation, owner) {}
}
