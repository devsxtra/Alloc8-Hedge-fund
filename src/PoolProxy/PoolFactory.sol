// SPDX-License-Identifier: BUSL-1.1
// Business Source License 1.1
// © 2025 Alloc8. Hayes Technologies Pte Ltd.
// Use of this software is governed by the Business Source License included in the LICENSE file.
// As of 2028-06-01, this software will be governed by the MIT License.
pragma solidity ^0.8.18;

import "@openzeppelin/contracts/proxy/beacon/BeaconProxy.sol";

interface IPositionManager {
    function initialize(
        address _positionManager,
        address _treasury,
        uint256 _treasuryFeePercent,
        address _token0,
        address _token1,
        uint128 _minAmount0,
        uint128 _minAmount1,
        uint128 _maxAmount0,
        uint128 _maxAmount1,
        address _pool,
        int56 _maxTickDeviation,
        uint32 _twapInterval,
        address admin,
        int24 _tickSpacing,
        uint24 _fee
    ) external;
}
interface IV4PositionManager {
    function initialize(
        address _positionManager,
        address _treasury,
        uint256 _treasuryFeePercent,
        address _token0,
        address _token1,
        uint128 _minAmount0,
        uint128 _minAmount1,
        uint128 _maxAmount0,
        uint128 _maxAmount1,
        address _admin,
        int24 _tickSpacing,
        uint24 _poolFee,
        address _stateView
    ) external;
}

contract LiquidityFactory {
    address public immutable beacon;

    event PoolDeployed(
        address indexed proxy,
        address indexed token0,
        address indexed token1
    );

    constructor(address _beacon) {
        beacon = _beacon;
    }

    function deployNewPool(
        address _positionManager,
        address _treasury,
        uint256 _treasuryFeePercent,
        address _token0,
        address _token1,
        uint256 _minAmount0,
        uint256 _minAmount1,
        uint256 _maxAmount0,
        uint256 _maxAmount1,
        address _pool,
        int56 _maxTickDeviation,
        uint32 _twapInterval,
        address admin,
        int24 _tickSpacing,
        uint24 _fee
    ) external returns (address proxy) {
        bytes memory initData = abi.encodeWithSelector(
            IPositionManager.initialize.selector,
            _positionManager,
            _treasury,
            _treasuryFeePercent,
            _token0,
            _token1,
            _minAmount0,
            _minAmount1,
            _maxAmount0,
            _maxAmount1,
            _pool,
            _maxTickDeviation,
            _twapInterval,
            admin,
            _tickSpacing,
            _fee
        );

        proxy = address(new BeaconProxy(beacon, initData));
        emit PoolDeployed(proxy, _token0, _token1);
    }
}
contract LiquidityV4Factory {
    address public immutable beacon;

    event PoolDeployed(
        address indexed proxy,
        address indexed token0,
        address indexed token1
    );

    constructor(address _beacon) {
        beacon = _beacon;
    }

    function deployNewPool(
        address _positionManager,
        address _treasury,
        uint256 _treasuryFeePercent,
        address _token0,
        address _token1,
        uint128 _minAmount0,
        uint128 _minAmount1,
        uint128 _maxAmount0,
        uint128 _maxAmount1,
        address _admin,
        int24 _tickSpacing,
        uint24 _poolFee,
        address _stateView
    ) external returns (address proxy) {
        bytes memory initData = abi.encodeWithSelector(
            IV4PositionManager.initialize.selector,
            _positionManager,
            _treasury,
            _treasuryFeePercent,
            _token0,
            _token1,
            _minAmount0,
            _minAmount1,
            _maxAmount0,
            _maxAmount1,
            _admin,
            _tickSpacing,
            _poolFee,
            _stateView
        );

        proxy = address(new BeaconProxy(beacon, initData));
        emit PoolDeployed(proxy, _token0, _token1);
    }
}