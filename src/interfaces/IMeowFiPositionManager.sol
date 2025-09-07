// SPDX-License-Identifier: MIT
pragma solidity ^0.8.18;

interface IMeowFiPositionManager{
    // ─────────────────────────────────────────────────────
    // Initializer
    // ─────────────────────────────────────────────────────
    function initialize(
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
        address _admin,
        int24 _tickSpacing
    ) external;

    // ─────────────────────────────────────────────────────
    // Liquidity Position Management
    // ─────────────────────────────────────────────────────
    function mintLiquidity(
        uint256 amount0Desired,
        uint256 amount1Desired,
        int24 lowerTick,
        int24 upperTick,
        uint256 amount0Min,
        uint256 amount1Min
    ) external returns (
        uint256 tokenId,
        uint128 liquidity,
        uint256 amount0,
        uint256 amount1
    );

    function increaseLiquidity(
        uint256 tokenId,
        uint256 amount0Desired,
        uint256 amount1Desired,
        uint256 amount0Min,
        uint256 amount1Min
    ) external returns (
        uint128 liquidityAdded,
        uint256 amount0,
        uint256 amount1
    );

    function decreaseLiquidity(
        uint256 tokenId,
        uint128 liquidity,
        address receiver,
        uint256 amount0Min,
        uint256 amount1Min
    ) external returns (
        uint256 amount0,
        uint256 amount1
    );

    function collectFees(
        uint256 tokenId,
        address receiver
    ) external returns (
        uint256 amount0,
        uint256 amount1
    );

    function rebalanceLiquidity(
        uint256 tokenId,
        int24 lowerTick,
        int24 upperTick,
        uint256 amount0MinExit,
        uint256 amount1MinExit
    ) external returns (
        uint256 newTokenId,
        uint128 newLiquidity
    );

    function burnLiquidity(
        uint256 tokenId,
        address receiver,
        uint256 amount0MinExit,
        uint256 amount1MinExit
    ) external returns (
        uint256 amount0,
        uint256 amount1
    );

    // ─────────────────────────────────────────────────────
    // View Functions
    // ─────────────────────────────────────────────────────
    function currentTick() external view returns (int24 tick);

    function getUserPositionIds(address user) external view returns (uint256[] memory);

    function hasAdminRole(address account) external view returns (bool);

    // ─────────────────────────────────────────────────────
    // Admin & Config Functions
    // ─────────────────────────────────────────────────────
    function pause() external;

    function unpause() external;

    function addAdmin(address account) external;

    function removeAdmin(address account) external;

    function emergencyWithdraw(address token, address recipient, uint256 amount) external;

    function batchUpdateConfig(
        address _treasury,
        uint256 _treasuryFeePercent,
        address _token0,
        address _token1,
        uint256 _minAmount0,
        uint256 _maxAmount0,
        uint256 _minAmount1,
        uint256 _maxAmount1
    ) external;

    function updateTreasury(address _treasury, uint256 _treasuryFeePercent) external;

    function updateTokenPair(address _token0, address _token1) external;

    function updateAmountLimits(
        uint256 _minAmount0,
        uint256 _maxAmount0,
        uint256 _minAmount1,
        uint256 _maxAmount1
    ) external;

    function setDeviation(int56 _maxDeviation) external;

    function setTwapInterval(uint32 _interval) external;

    function isCalm() external returns (bool);
}
