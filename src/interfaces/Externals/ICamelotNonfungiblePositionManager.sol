pragma solidity ^0.8.18;


interface ICamelotNonfungiblePositionManager {
    struct MintParams {
        address token0;
        address token1;
        int24 tickLower;
        int24 tickUpper;
        uint256 amount0Desired;
        uint256 amount1Desired;
        uint256 amount0Min;
        uint256 amount1Min;
        address recipient;
        uint256 deadline;
    }

    struct IncreaseLiquidityParams {
        uint256 tokenId;
        uint256 amount0Desired;
        uint256 amount1Desired;
        uint256 amount0Min;
        uint256 amount1Min;
        uint256 deadline;
    }

    struct DecreaseLiquidityParams {
        uint256 tokenId;
        uint128 liquidity;
        uint256 amount0Min;
        uint256 amount1Min;
        uint256 deadline;
    }

    struct CollectParams {
        uint256 tokenId;
        address recipient;
        uint128 amount0Max;
        uint128 amount1Max;
    }

    // details about the Algebra position
    struct Position {
        uint96 nonce;
        address operator;
        address token0;
        address token1;
        int24 tickLower;
        int24 tickUpper;
        uint128 liquidity;
        uint256 feeGrowthInside0LastX128;
        uint256 feeGrowthInside1LastX128;
        uint128 tokensOwed0;
        uint128 tokensOwed1;
    }
    

    function mint(
        MintParams calldata params
    )
        external
        returns (
            uint256 tokenId,
            uint128 liquidity,
            uint256 amount0,
            uint256 amount1
        );
    function increaseLiquidity(
        IncreaseLiquidityParams calldata params
    ) external returns (uint128 liquidity, uint256 amount0, uint256 amount1);
    function decreaseLiquidity(
        DecreaseLiquidityParams calldata params
    ) external returns (uint256 amount0, uint256 amount1);
    function collect(
        CollectParams calldata params
    ) external returns (uint256 amount0, uint256 amount1);
    function burn(uint256 tokenId) external;
    function transferFrom(address from, address to, uint256 tokenId) external;
    function approve(address to, uint256 tokenId) external;
    function positions(uint256 tokenId) external view returns (Position memory);
    function ownerOf(uint256 tokenId) external view returns(address);

}


interface IAlgebraPoolV3 {
    /// @notice The globalState structure in the pool
    /// @return sqrtPriceX96 The current price of the pool as a sqrt(token1/token0) Q64.96 value
    /// @return tick The current tick of the pool, i.e. according to the last tick transition that was run
    /// @return fee0 The current fee in hundredths of a bip for token0
    /// @return fee1 The current fee in hundredths of a bip for token1
    /// @return timepointIndex The index of the last written timepoint
    /// @return communityFeeToken0 The current community fee percentage for token0 in thousandths of a bip (1/100000)
    /// @return communityFeeToken1 The current community fee percentage for token1 in thousandths of a bip (1/100000)
    /// @return unlocked Whether the pool is currently unlocked to update the price
    function globalState() external view returns (
        uint160 sqrtPriceX96,
        int24 tick,
        uint16 fee0,
        uint16 fee1,
        uint16 timepointIndex,
        uint8 communityFeeToken0,
        uint8 communityFeeToken1,
        bool unlocked
    );

    /// @notice Returns data from a specific timepoint with a given index
    /// @param secondsAgos From how many seconds ago each of the timepoints returned should be
    /// @return tickCumulatives Cumulative tick values as of each secondsAgo
    /// @return secondsPerLiquidityCumulatives Cumulative seconds per liquidity values as of each secondsAgo
    /// @return volatilityCumulatives Cumulative volatility values as of each secondsAgo
    /// @return volumePerAvgLiquiditys Average liquidity values as of each secondsAgo
    function getTimepoints(uint32[] calldata secondsAgos) external view returns (
        int56[] memory tickCumulatives,
        uint160[] memory secondsPerLiquidityCumulatives,
        uint112[] memory volatilityCumulatives,
        uint256[] memory volumePerAvgLiquiditys
    );


}