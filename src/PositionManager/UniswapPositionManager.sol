// SPDX-License-Identifier: BUSL-1.1
// Business Source License 1.1
// © 2025 Alloc8. Hayes Technologies Pte Ltd.
// Use of this software is governed by the Business Source License included in the LICENSE file.
// As of 2028-06-01, this software will be governed by the MIT License.
pragma solidity ^0.8.18;

import "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import "@openzeppelin/contracts/access/AccessControl.sol";
import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import {Pausable} from "@openzeppelin/contracts/utils/Pausable.sol";
import "@openzeppelin/contracts/proxy/utils/Initializable.sol";
import {IUniswapNonfungiblePositionManager, IUniswapPoolV3} from "../interfaces/Externals/IUniswapNonfungiblePositionManager.sol";
import {BasePositionManager} from "./BasePositionManager.sol";
import "../utils/Constants.sol";
import "../utils/Errors.sol";

/**
 * @title UniswapPositionManager
 * @notice Manages non-fungible liquidity positions on Uniswap V3 using Algebra pools.
 * @dev Optimized for gas efficiency with packed structs and reduced external calls
 */
contract UniswapPositionManager is
    Initializable,
    AccessControl,
    ReentrancyGuard,
    Pausable,
    BasePositionManager
{
    using SafeERC20 for IERC20;

    /// @notice The position manager responsible for handling NFT LP tokens
    IUniswapNonfungiblePositionManager public positionManager;

    // Pack variables to optimize storage
    struct CachedPoolState {
        uint160 sqrtPriceX96;
        int24 tick;
        uint32 lastUpdate;
    }

    CachedPoolState private _cachedState;
    uint32 private constant CACHE_DURATION = 60; // Cache for 60 seconds

    /**
     * @notice Initializes the liquidity manager with optimized parameter validation
     * @dev Sets up all contract parameters and grants admin roles
     * @param _positionManager Address of the Uniswap position manager contract
     * @param _treasury Address where protocol fees will be collected
     * @param _treasuryFeePercent Percentage fee for treasury (in basis points, max 10000)
     * @param _token0 Address of the first token in the pair
     * @param _token1 Address of the second token in the pair
     * @param _minAmount0 Minimum deposit amount for token0
     * @param _minAmount1 Minimum deposit amount for token1
     * @param _maxAmount0 Maximum deposit amount for token0
     * @param _maxAmount1 Maximum deposit amount for token1
     * @param _pool Address of the Uniswap pool contract
     * @param _maxTickDeviation Maximum allowed deviation from TWAP in ticks
     * @param _twapInterval Time interval for TWAP calculation in seconds
     * @param _admin Address to be granted admin roles
     * @param _tickSpacing Spacing between valid ticks for the pool
     * @param _poolFee Pool fee tier (e.g., 500 = 0.05%)
     */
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
        address _admin,
        int24 _tickSpacing,
        uint24 _poolFee
    ) external initializer {
        // Optimized validation with custom errors
        if (_positionManager == address(0)) revert ZeroToken();
        if (_treasury == address(0)) revert InvalidTreasury();
        if (_treasuryFeePercent > MAX_TREASURY_FEE_PERCENT)
            revert InvalidFeePercent();
        if (_token0 == address(0) || _token1 == address(0)) revert ZeroToken();
        if (_token0 == _token1) revert TokensMustDiffer();
        if (_maxAmount0 <= _minAmount0 || _maxAmount1 <= _minAmount1)
            revert InvalidRanges();

        // Pack storage writes
        positionManager = IUniswapNonfungiblePositionManager(_positionManager);
        treasury = _treasury;
        treasuryFeePercent = _treasuryFeePercent;
        token0 = IERC20(_token0);
        token1 = IERC20(_token1);

        // Single struct write instead of multiple storage writes
        tokenAmountLimits = TokenAmountLimits({
            minAmount0: _minAmount0,
            minAmount1: _minAmount1,
            maxAmount0: _maxAmount0,
            maxAmount1: _maxAmount1
        });

        pool = _pool;
        maxTickDeviation = _maxTickDeviation;
        twapInterval = _twapInterval;
        tickSpacing = _tickSpacing;
        poolFee = _poolFee;

        _grantRole(DEFAULT_ADMIN_ROLE, _admin);
        _grantRole(ADMIN_ROLE, _admin);
        _setRoleAdmin(ADMIN_ROLE, DEFAULT_ADMIN_ROLE);
    }

    // <<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<
    // <<<<<<<<<<<<<<<<<<<<<<<<<<<< USER INTERACTIONS >>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>
    // >>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>

    /**
     * @notice Creates a new liquidity position by minting an NFT
     * @dev Transfers tokens from user, creates position, and refunds unused tokens
     * @param amount0Desired The desired amount of token0 to add as liquidity
     * @param amount1Desired The desired amount of token1 to add as liquidity
     * @param lowerTick The lower tick of the position's tick range
     * @param upperTick The upper tick of the position's tick range
     * @param amount0Min The minimum amount of token0 that must be used for the position
     * @param amount1Min The minimum amount of token1 that must be used for the position
     * @return tokenId The ID of the newly created position NFT
     * @return liquidity The amount of liquidity added to the position
     * @return amount0 The actual amount of token0 used
     * @return amount1 The actual amount of token1 used
     */
    function mintLiquidity(
        uint256 amount0Desired,
        uint256 amount1Desired,
        int24 lowerTick,
        int24 upperTick,
        uint256 amount0Min,
        uint256 amount1Min
    )
        public
        nonReentrant
        whenNotPaused
        onlyCalmPeriods
        returns (
            uint256 tokenId,
            uint128 liquidity,
            uint256 amount0,
            uint256 amount1
        )
    {
        // Check minimum and maximum amounts
        _validateAmounts(amount0Desired, amount1Desired);

        // Batch token transfers
        _transferTokensFrom(msg.sender, amount0Desired, amount1Desired);


        _approveExact(amount0Desired,amount1Desired);


        // Create mint params with token0 as token0 and token1 as token1
        IUniswapNonfungiblePositionManager.MintParams
            memory params = IUniswapNonfungiblePositionManager.MintParams({
                token0: address(token0),
                token1: address(token1),
                fee: poolFee,
                tickLower: lowerTick,
                tickUpper: upperTick,
                amount0Desired: amount0Desired,
                amount1Desired: amount1Desired,
                amount0Min: amount0Min,
                amount1Min: amount1Min,
                recipient: msg.sender,
                deadline: block.timestamp + DEADLINE_BUFFER
            });

        // Call mint function
        (tokenId, liquidity, amount0, amount1) = positionManager.mint(params);

        // Batch refund unused tokens
        _batchRefund(
            msg.sender,
            amount0Desired,
            amount1Desired,
            amount0,
            amount1
        );

        // Record position
        userPositionIds[msg.sender].push(tokenId);
        emit Minted(tokenId, liquidity);

        return (tokenId, liquidity, amount0, amount1);
    }

    /**
     * @notice Increases the liquidity of an existing position
     * @dev Transfers additional tokens from user and adds them to the specified position
     * @param tokenId The ID of the position NFT to increase liquidity for
     * @param amount0Desired The desired amount of token0 to add
     * @param amount1Desired The desired amount of token1 to add
     * @param amount0Min The minimum amount of token0 that must be added
     * @param amount1Min The minimum amount of token1 that must be added
     * @return liquidityAdded The amount of liquidity that was added
     * @return amount0 The actual amount of token0 added
     * @return amount1 The actual amount of token1 added
     */
    function increaseLiquidity(
        uint256 tokenId,
        uint256 amount0Desired,
        uint256 amount1Desired,
        uint256 amount0Min,
        uint256 amount1Min
    )
        external
        nonReentrant
        whenNotPaused
        onlyCalmPeriods
        returns (uint128 liquidityAdded, uint256 amount0, uint256 amount1)
    {
        // Check minimum and maximum amounts
        _validateAmounts(amount0Desired, amount1Desired);
        if (positionManager.ownerOf(tokenId) != msg.sender)
            revert ERR_NotOwner();

        _transferTokensFrom(msg.sender, amount0Desired, amount1Desired);
        _approveExact(amount0Desired,amount1Desired);

        // Create increase liquidity params
        IUniswapNonfungiblePositionManager.IncreaseLiquidityParams
            memory params = IUniswapNonfungiblePositionManager
                .IncreaseLiquidityParams({
                    tokenId: tokenId,
                    amount0Desired: amount0Desired,
                    amount1Desired: amount1Desired,
                    amount0Min: amount0Min,
                    amount1Min: amount1Min,
                    deadline: block.timestamp + DEADLINE_BUFFER
                });

        // Call increaseLiquidity function
        (liquidityAdded, amount0, amount1) = positionManager.increaseLiquidity(
            params
        );

        _batchRefund(
            msg.sender,
            amount0Desired,
            amount1Desired,
            amount0,
            amount1
        );

        emit LiquidityIncreased(tokenId, liquidityAdded, amount0, amount1);
        return (liquidityAdded, amount0, amount1);
    }

    /**
     * @notice Decreases the liquidity of an existing position
     * @dev Removes liquidity from position and sends tokens to specified receiver
     * @param tokenId The ID of the position NFT to decrease liquidity for
     * @param liquidity The amount of liquidity to remove
     * @param receiver Address to receive the withdrawn tokens
     * @param amount0Min The minimum amount of token0 that must be withdrawn
     * @param amount1Min The minimum amount of token1 that must be withdrawn
     * @return amount0 The actual amount of token0 withdrawn
     * @return amount1 The actual amount of token1 withdrawn
     */
    function decreaseLiquidity(
        uint256 tokenId,
        uint128 liquidity,
        address receiver,
        uint256 amount0Min,
        uint256 amount1Min
    )
        external
        nonReentrant
        whenNotPaused
        returns (uint256 amount0, uint256 amount1)
    {
        // Ensure token owner has approved this contract
        if (positionManager.ownerOf(tokenId) != msg.sender)
            revert ERR_NotOwner();

        // Validate recipient address
        if (receiver == address(0)) revert ERR_ReceiverInvalid();

        positionManager.transferFrom(msg.sender, address(this), tokenId);
        _collectLogic(tokenId, receiver);

        // Now decrease liquidity
        IUniswapNonfungiblePositionManager.DecreaseLiquidityParams
            memory decreaseParams = IUniswapNonfungiblePositionManager
                .DecreaseLiquidityParams({
                    tokenId: tokenId,
                    liquidity: liquidity,
                    amount0Min: amount0Min,
                    amount1Min: amount1Min,
                    deadline: block.timestamp + DEADLINE_BUFFER
                });

        // Decrease liquidity
        (amount0, amount1) = positionManager.decreaseLiquidity(decreaseParams);

        // Create CollectParams to collect the withdrawn tokens
        IUniswapNonfungiblePositionManager.CollectParams
            memory collectParams = IUniswapNonfungiblePositionManager
                .CollectParams({
                    tokenId: tokenId,
                    recipient: receiver,
                    amount0Max: type(uint128).max,
                    amount1Max: type(uint128).max
                });

        // Collect tokens
        positionManager.collect(collectParams);

        // Return the NFT to the user
        positionManager.transferFrom(address(this), msg.sender, tokenId);

        emit LiquidityDecreased(tokenId, liquidity, amount0, amount1);
        return (amount0, amount1);
    }

    /**
     * @notice Collects accumulated fees from a position
     * @dev Transfers position to contract, collects fees with treasury cut, returns position
     * @param tokenId The ID of the position NFT to collect fees from
     * @param receiver Address to receive the collected fees (after treasury cut)
     * @return amount0 The amount of token0 fees collected for the user
     * @return amount1 The amount of token1 fees collected for the user
     */
    function collectFees(
        uint256 tokenId,
        address receiver
    )
        external
        nonReentrant
        whenNotPaused
        returns (uint256 amount0, uint256 amount1)
    {
        if (positionManager.ownerOf(tokenId) != msg.sender)
            revert ERR_NotOwner();
        if (receiver == address(0)) revert ERR_ReceiverInvalid();

        // Ensure token owner has approved this contract
        positionManager.transferFrom(msg.sender, address(this), tokenId);
        (amount0, amount1) = _collectLogic(tokenId, receiver);

        // Return the NFT to the user
        positionManager.transferFrom(address(this), msg.sender, tokenId);

        return (amount0, amount1);
    }

    /**
     * @notice Burns a liquidity position NFT and withdraws all tokens
     * @dev Decreases all liquidity, collects fees, burns NFT, and removes from user's position list
     * @param tokenId The ID of the position NFT to burn
     * @param receiver Address to receive all withdrawn tokens and fees
     * @param amount0MinExit The minimum amount of token0 that must be withdrawn
     * @param amount1MinExit The minimum amount of token1 that must be withdrawn
     * @return amount0 The total amount of token0 withdrawn (liquidity + fees)
     * @return amount1 The total amount of token1 withdrawn (liquidity + fees)
     */
    function burnLiquidity(
        uint256 tokenId,
        address receiver,
        uint256 amount0MinExit,
        uint256 amount1MinExit
    )
        external
        nonReentrant
        whenNotPaused
        returns (uint256 amount0, uint256 amount1)
    {
        if (positionManager.ownerOf(tokenId) != msg.sender)
            revert ERR_NotOwner();
        if (userPositionIds[msg.sender].length == 0)
            revert ERR_PositionNotFound();

        // Validate receiver address
        if (receiver == address(0)) revert ERR_ReceiverInvalid();

        positionManager.transferFrom(msg.sender, address(this), tokenId);

        // Collect tokens to this contract
        _collectLogic(tokenId, receiver);

        // Get position info and extract liquidity
        IUniswapNonfungiblePositionManager.Position
            memory position = positionManager.positions(tokenId);
        uint128 liquidity = position.liquidity;

        if (liquidity == 0) revert ERR_LiquidityNotEnough();

        // Create DecreaseLiquidityParams internally
        IUniswapNonfungiblePositionManager.DecreaseLiquidityParams
            memory decreaseParams = IUniswapNonfungiblePositionManager
                .DecreaseLiquidityParams({
                    tokenId: tokenId,
                    liquidity: liquidity,
                    amount0Min: amount0MinExit,
                    amount1Min: amount1MinExit,
                    deadline: block.timestamp
                });

        // Decrease liquidity
        (amount0, amount1) = positionManager.decreaseLiquidity(decreaseParams);

        // Create CollectParams internally
        IUniswapNonfungiblePositionManager.CollectParams
            memory collectParams = IUniswapNonfungiblePositionManager
                .CollectParams({
                    tokenId: tokenId,
                    recipient: receiver,
                    amount0Max: type(uint128).max,
                    amount1Max: type(uint128).max
                });

        // Collect tokens
        positionManager.collect(collectParams);

        // Burn the NFT
        positionManager.burn(tokenId);

        _removePosition(msg.sender, tokenId);
        emit Burned(tokenId, amount0, amount1);

        return (amount0, amount1);
    }

    /**
     * @notice Gets the current tick from the Uniswap pool
     * @dev Overrides the abstract function from BasePositionManager
     * @return tick The current tick value from the pool's slot0
     */
    function currentTick() public view override returns (int24 tick) {
        (, tick, , , , , ) = IUniswapPoolV3(pool).slot0();
    }

    /**
     * @notice Gets the current price and tick from the pool with caching optimization
     * @dev Returns cached values if they're recent enough, otherwise fetches from pool
     * @return sqrtPriceX96 The current sqrt price in X96 format
     * @return tick The current tick value
     */
    function currentState()
        public
        view
        override
        returns (uint160 sqrtPriceX96, int24 tick)
    {
        // Use cached state if recent enough
        CachedPoolState memory cached = _cachedState;
        unchecked {
            if (block.timestamp - cached.lastUpdate < CACHE_DURATION) {
                return (cached.sqrtPriceX96, cached.tick);
            }
        }

        (sqrtPriceX96, tick, , , , , ) = IUniswapPoolV3(pool).slot0();
    }

    // <<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<
    // <<<<<<<<<<<<<<<<<<<<<<<<<<<< INTERNAL FUNCTIONS >>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>
    // >>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>

    /**
     * @notice Transfers tokens from user to contract in a batch operation
     * @dev Internal function to optimize gas by batching token transfers
     * @param from Address to transfer tokens from
     * @param amount0 Amount of token0 to transfer
     * @param amount1 Amount of token1 to transfer
     */
    function _transferTokensFrom(
        address from,
        uint256 amount0,
        uint256 amount1
    ) private {
        // Batch token transfers to reduce external calls
        if (amount0 > 0) token0.safeTransferFrom(from, address(this), amount0);
        if (amount1 > 0) token1.safeTransferFrom(from, address(this), amount1);
    }



     /**
     * @notice Approves exact amounts for both tokens to the position manager
     * @dev Internal function for precise approval amounts when needed
     * @param amount0 Amount of token0 to approve
     * @param amount1 Amount of token1 to approve
     */
    function _approveExact(uint256 amount0, uint256 amount1) private {
        address pm = address(positionManager);
        if (amount0 > 0) token0.approve(pm, amount0);
        if (amount1 > 0) token1.approve(pm, amount1);
    }

    /**
     * @notice Refunds unused tokens to recipient in a batch operation
     * @dev Internal function to efficiently handle token refunds after liquidity operations
     * @param recipient Address to receive refunded tokens
     * @param desired0 Originally desired amount of token0
     * @param desired1 Originally desired amount of token1
     * @param used0 Actually used amount of token0
     * @param used1 Actually used amount of token1
     */
    function _batchRefund(
        address recipient,
        uint256 desired0,
        uint256 desired1,
        uint256 used0,
        uint256 used1
    ) private {
        unchecked {
            if (used0 < desired0) {
                token0.safeTransfer(recipient, desired0 - used0);
            }
            if (used1 < desired1) {
                token1.safeTransfer(recipient, desired1 - used1);
            }
        }
    }

    /**
     * @notice Internal logic for collecting fees with treasury fee distribution
     * @dev Collects all fees, calculates treasury cut, and distributes accordingly
     * @param tokenId The position NFT ID to collect fees from
     * @param receiver Address to receive user's portion of fees
     * @return amount0 Amount of token0 fees sent to receiver (after treasury cut)
     * @return amount1 Amount of token1 fees sent to receiver (after treasury cut)
     */
    function _collectLogic(
        uint256 tokenId,
        address receiver
    ) internal returns (uint256 amount0, uint256 amount1) {
        // Collect fees first to this contract
        IUniswapNonfungiblePositionManager.CollectParams
            memory contractCollectParams = IUniswapNonfungiblePositionManager
                .CollectParams({
                    tokenId: tokenId,
                    recipient: address(this),
                    amount0Max: type(uint128).max,
                    amount1Max: type(uint128).max
                });

        // Collect tokens to this contract
        (uint256 feeAmount0, uint256 feeAmount1) = positionManager.collect(
            contractCollectParams
        );

        uint256 treasuryFee = treasuryFeePercent;
        address treasuryAddr = treasury;

        // Calculate fees with unchecked math for efficiency
        uint256 treasuryAmount0;
        uint256 treasuryAmount1;
        unchecked {
            treasuryAmount0 = (feeAmount0 * treasuryFee) / PERCENTAGE_FACTOR;
            treasuryAmount1 = (feeAmount1 * treasuryFee) / PERCENTAGE_FACTOR;
            amount0 = feeAmount0 - treasuryAmount0;
            amount1 = feeAmount1 - treasuryAmount1;
        }

        // Send treasury portion
        if (treasuryAmount0 > 0) {
            token0.safeTransfer(treasuryAddr, treasuryAmount0);
        }
        if (treasuryAmount1 > 0) {
            token1.safeTransfer(treasuryAddr, treasuryAmount1);
        }

        // Send remaining fees to user
        if (amount0 > 0) {
            token0.safeTransfer(receiver, amount0);
        }
        if (amount1 > 0) {
            token1.safeTransfer(receiver, amount1);
        }

        emit CollectFee(tokenId, treasuryAmount0, treasuryAmount1);
        return (amount0, amount1);
    }

    /**
     * @notice Calculates the time-weighted average price (TWAP) tick
     * @dev Internal function that queries historical tick data from the pool
     * @return twapTick The calculated TWAP tick over the specified interval
     */
    function _twap() internal view override returns (int56 twapTick) {
        uint32[] memory secondsAgos = new uint32[](2);
        secondsAgos[0] = twapInterval;
        secondsAgos[1] = 0;

        (int56[] memory tickCumulatives, ) = IUniswapPoolV3(pool).observe(
            secondsAgos
        );

        unchecked {
            twapTick = int56(
                (tickCumulatives[1] - tickCumulatives[0]) /
                    int56(uint56(twapInterval))
            );
        }
    }

    /**
     * @notice Updates the cached pool state with current values from the pool
     * @dev External function to manually refresh the cached pool state for gas optimization
     */
    function updatePoolStateCache() external {
        (uint160 sqrtPriceX96, int24 tick, , , , , ) = IUniswapPoolV3(pool)
            .slot0();
        _cachedState = CachedPoolState({
            sqrtPriceX96: sqrtPriceX96,
            tick: tick,
            lastUpdate: uint32(block.timestamp)
        });
    }
}