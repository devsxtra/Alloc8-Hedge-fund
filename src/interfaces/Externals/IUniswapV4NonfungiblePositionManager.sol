
/**
 * @title IPositionManager Interface
 * @notice Interface for Uniswap V4 Position Manager
 */
interface IPositionManager {
    function modifyLiquidities(bytes calldata unlockData, uint256 deadline) external payable;
    function modifyLiquiditiesWithoutUnlock(bytes calldata actions, bytes[] calldata params) external payable;
    function nextTokenId() external view returns (uint256);
    function getPositionLiquidity(uint256 tokenId) external view returns (uint128);
}

/**
 * @title IStateView Interface
 * @notice Interface for Uniswap V4 StateView contract
 */
interface IStateView {
    function getSlot0(bytes32 poolId) external view returns (uint160 sqrtPriceX96, int24 tick, uint24 protocolFee, uint24 lpFee);
}

// /**
//  * @title Structs for V4 operations
//  */
// struct PoolKey {
//     address currency0;
//     address currency1;
//     uint24 fee;
//     int24 tickSpacing;
//     address hooks;
// }

/**
 * @title UniswapV4PositionManager
 * @notice Manages liquidity positions on Uniswap V4 with fee sharing
 * @dev Routes all operations through Uniswap's PositionManager using action encoding
 */
