// SPDX-License-Identifier: MIT
pragma solidity ^0.8.18;

import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {AccessControl} from "@openzeppelin/contracts/access/AccessControl.sol";
import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
import {Pausable} from "@openzeppelin/contracts/utils/Pausable.sol";
import {SignedMath} from "@openzeppelin/contracts/utils/math/SignedMath.sol";
import "../utils/Errors.sol";
import "../utils/Constants.sol";

/**
 * @title BasePositionManager
 * @notice Abstract base contract that implements shared logic for managing tokenized liquidity positions.
 * @dev Provides administrative roles, TWAP-based volatility protection, treasury configuration,
 *      emergency controls, and utilities for managing user positions.
 */
abstract contract BasePositionManager is
    AccessControl,
    ReentrancyGuard,
    Pausable
{
    using SafeERC20 for IERC20;
    struct TokenAmountLimits {
        /// @notice Minimum deposit amount for token0
        uint128 minAmount0;
        /// @notice Minimum deposit amount for token1
        uint128 minAmount1;
        /// @notice Maximum deposit amount for token0
        uint128 maxAmount0;
        /// @notice Maximum deposit amount for token1
        uint128 maxAmount1;
    }

    /// @notice the amount of pool fee (e.g., 500 = 0.05%)
    uint24 public poolFee; // 3 bytes

    /// @notice Spacing between valid ticks
    int24 public tickSpacing; // 3 bytes

    /// @notice Maximum deviation allowed from TWAP during deposits or actions
    int56 public maxTickDeviation; // 7 bytes

    /// @notice Interval (in seconds) over which TWAP is calculated
    uint32 public twapInterval; // 4 bytes

    /// @notice Address of the treasury where protocol fees are collected
    address public treasury;

    /// @notice Fee percentage taken by the treasury (in basis points, e.g., 500 = 5%)
    uint256 public treasuryFeePercent;

    /// @notice ERC20 token0 address
    IERC20 public token0;

    /// @notice ERC20 token1 address
    IERC20 public token1;

    /// @notice Address of the underlying liquidity pool
    address public pool;

    /// @notice Minimum deposit amount for token0 and token1
    TokenAmountLimits public tokenAmountLimits;

    /// @notice Mapping of user addresses to their owned token IDs
    mapping(address => uint256[]) public userPositionIds;

    // ----------------------------------------
    // Events
    // ----------------------------------------

    event Minted(uint256 tokenId, uint128 liquidity);
    event Burned(uint256 tokenId, uint256 amount0, uint256 amount1);
    event LiquidityIncreased(
        uint256 tokenId,
        uint128 liquidityAdded,
        uint256 amount0,
        uint256 amount1
    );
    event LiquidityDecreased(
        uint256 tokenId,
        uint128 liquidityRemoved,
        uint256 amount0,
        uint256 amount1
    );

    event CollectFee(
        uint256 tokenId,
        uint256 treasuryAmount0,
        uint256 treasuryAmount1
    );
    event TreasuryUpdated(address treasury, uint256 treasuryFeePercent);
    event TokenPairUpdated(address token0, address token1);
    event AmountLimitsUpdated(
        uint256 minAmount0,
        uint256 maxAmount0,
        uint256 minAmount1,
        uint256 maxAmount1
    );
    event PoolParamsUpdated(
        address pool,
        uint24 poolFee,
        int24 tickSpacing,
        int56 maxTickDeviation,
        uint32 twapInterval
    );

    // ----------------------------------------
    // Internal Functions
    // ----------------------------------------
    /**
    * @notice Validates token0 and token1 amounts against min/max bounds.
    * @dev Reverts with a unified error if either amount is out of range.
    * @param amount0 Desired token0 amount
    * @param amount1 Desired token1 amount
    */
    function _validateAmounts(uint256 amount0, uint256 amount1) internal view {
        TokenAmountLimits memory limits = tokenAmountLimits;

        if (
            amount0 < limits.minAmount0 ||
            amount0 > limits.maxAmount0 ||
            amount1 < limits.minAmount1 ||
            amount1 > limits.maxAmount1
        ) {
            revert ERR_InvalidAmountRange();
        }
    }

    function _refundIfExcess(
        IERC20 token,
        address recipient,
        uint256 desired,
        uint256 actual
    ) internal {
        unchecked {
            if (actual < desired) {
                token.safeTransfer(recipient, desired - actual);
            }
        }
    }

    // ----------------------------------------
    // Admin and Role Management
    // ----------------------------------------

    /// @notice Pauses the contract (admin only)
    function pause() external onlyRole(ADMIN_ROLE) {
        _pause();
    }

    /// @notice Unpauses the contract (admin only)
    function unpause() external onlyRole(ADMIN_ROLE) {
        _unpause();
    }

    /**
     * @notice Checks if an address has the ADMIN_ROLE
     * @param account The address to check
     * @return true if the account has admin role
     */
    function hasAdminRole(address account) external view returns (bool) {
        return hasRole(ADMIN_ROLE, account);
    }

    /**
     * @notice Grants ADMIN_ROLE to a new account
     * @param account The address to grant
     */
    function addAdmin(address account) external onlyRole(DEFAULT_ADMIN_ROLE) {
        grantRole(ADMIN_ROLE, account);
    }

    /**
     * @notice Revokes ADMIN_ROLE from an account
     * @param account The address to revoke
     */
    function removeAdmin(
        address account
    ) external onlyRole(DEFAULT_ADMIN_ROLE) {
        revokeRole(ADMIN_ROLE, account);
    }

    /**
     * @notice Removes a position ID from a user's position array
     * @param user The owner of the position
     * @param positionId The position tokenId to remove
     */
    function _removePosition(address user, uint256 positionId) internal {
        uint256[] storage positions = userPositionIds[user];
        uint256 len = positions.length;
        if (len == 0) revert NoPositionsToRemove();

        for (uint256 i; i < len; ) {
            if (positions[i] == positionId) {
                positions[i] = positions[len - 1];
                positions.pop();
                return;
            }
            unchecked {
                ++i;
            }
        }
        revert PositionNotFound();
    }

    // ----------------------------------------
    // Emergency and Recovery Functions
    // ----------------------------------------

    /**
     * @notice Allows the admin to withdraw tokens from the contract
     * @dev Can be used even when the contract is paused
     * @param token The address of the ERC20 token
     * @param recipient The recipient address
     * @param amount The amount to transfer
     */
    function emergencyWithdraw(
        address token,
        address recipient,
        uint256 amount
    ) external onlyRole(ADMIN_ROLE) {
        IERC20(token).safeTransfer(recipient, amount);
    }

    // ----------------------------------------
    // Configuration
    // ----------------------------------------

    /**
     * @notice Updates configuration for treasury, fee percent, tokens, limits, and pool settings
     * @param _treasury New treasury address
     * @param _treasuryFeePercent New treasury fee in basis points (max 10000)
     * @param _poolFee Pool fee (e.g., 500 = 0.05%, max 1_000_000 = 100%)
     * @param _token0 Address of token0
     * @param _token1 Address of token1
     * @param _minAmount0 Minimum deposit for token0
     * @param _maxAmount0 Maximum deposit for token0
     * @param _minAmount1 Minimum deposit for token1
     * @param _maxAmount1 Maximum deposit for token1
     * @param _pool Address of the liquidity pool
     * @param _tickSpacing Spacing between valid ticks
     * @param _maxTickDeviation Maximum deviation from TWAP
     * @param _twapInterval TWAP interval in seconds (≥ 60)
     */
    function batchUpdateConfig(
        address _treasury,
        uint256 _treasuryFeePercent,
        uint24 _poolFee,
        address _token0,
        address _token1,
        uint128 _minAmount0,
        uint128 _maxAmount0,
        uint128 _minAmount1,
        uint128 _maxAmount1,
        address _pool,
        int24 _tickSpacing,
        int56 _maxTickDeviation,
        uint32 _twapInterval
    ) external onlyRole(ADMIN_ROLE) {
        // Optimized validation with custom errors
        if (_treasury == address(0)) revert InvalidTreasury();
        if (_treasuryFeePercent > 10_000) revert InvalidFeePercent();
        if (_poolFee > 1_000_000) revert InvalidFeePercent(); // Using same error for simplicity
        if (_token0 == address(0) || _token1 == address(0)) revert InvalidTokens();
        if (_token0 == _token1) revert TokensMustDiffer();
        if (_maxAmount0 <= _minAmount0 || _maxAmount1 <= _minAmount1) revert InvalidAmountRange();
        if (_pool == address(0)) revert InvalidPoolAddress();
        if (_tickSpacing <= 0) revert InvalidTickSpacing();
        if (_twapInterval < 10) revert InvalidTwapInterval();

        treasury = _treasury;
        treasuryFeePercent = _treasuryFeePercent;
        poolFee = _poolFee;
        token0 = IERC20(_token0);
        token1 = IERC20(_token1);

        // Batch update struct
        tokenAmountLimits = TokenAmountLimits({
            minAmount0: _minAmount0,
            maxAmount0: _maxAmount0,
            minAmount1: _minAmount1,
            maxAmount1: _maxAmount1
        });

        pool = _pool;
        tickSpacing = _tickSpacing;
        maxTickDeviation = _maxTickDeviation;
        twapInterval = _twapInterval;

        emit TreasuryUpdated(_treasury, _treasuryFeePercent);
        emit TokenPairUpdated(_token0, _token1);
        emit AmountLimitsUpdated(
            _minAmount0,
            _maxAmount0,
            _minAmount1,
            _maxAmount1
        );
        emit PoolParamsUpdated(
            _pool,
            _poolFee,
            _tickSpacing,
            _maxTickDeviation,
            _twapInterval
        );
    }

    // ----------------------------------------
    // TWAP & Volatility Guard
    // ----------------------------------------

    /**
     * @notice Modifier to ensure that current market conditions are stable
     */
    modifier onlyCalmPeriods() {
        _onlyCalmPeriods();
        _;
    }

    /// @dev Internal helper to revert if the current tick deviates from TWAP
    function _onlyCalmPeriods() private {
        if (!_isCalm()) revert ERR_NotCalmPeriod();
    }

    /**
     * @notice Returns whether current tick is within the acceptable deviation range
     * @return isCalm True if within acceptable deviation
     */
    function _isCalm() internal view returns (bool) {
        int24 tick = currentTick();
        int56 twapTick = _twap();
        int56 deviation = maxTickDeviation;

        // Optimized with unchecked math
        unchecked {
            int56 minCalmTick = int56(
                SignedMath.max(twapTick - deviation, MIN_TICK)
            );
            int56 maxCalmTick = int56(
                SignedMath.min(twapTick + deviation, MAX_TICK)
            );

            return tick >= minCalmTick && tick <= maxCalmTick;
        }
    }

    function isCalm() external view returns (bool) {
        return _isCalm();
    }

    /**
     * @notice Sets the max deviation allowed from the TWAP
     * @param _maxDeviation The max allowed deviation in ticks
     */
    function setDeviation(int56 _maxDeviation) external onlyRole(ADMIN_ROLE) {
        maxTickDeviation = _maxDeviation;
    }

    /**
     * @notice Sets the TWAP interval for deviation checks
     * @param _interval The interval in seconds (must be ≥ 60)
     */
    function setTwapInterval(uint32 _interval) external onlyRole(ADMIN_ROLE) {
        if (_interval < 60) revert InvalidTwapInterval();
        twapInterval = _interval;
    }

    /**
     * @notice Abstract function to return the current tick
     * @dev Implemented by the inheriting contract
     * @return tick The current tick value from the pool
     */
    function currentTick() public view virtual returns (int24 tick);

    /**
     * @notice Internal abstract function for calculating TWAP
     * @return twapTick Time-weighted average tick
     */
    function _twap() internal view virtual returns (int56 twapTick);

    /**
     * @notice fetch pool details
     * @return sqrtPriceX96 current sqrtPriceX96 of pool
     * @return tick current tick of pool
     */
    function currentState()
        public
        view
        virtual
        returns (uint160 sqrtPriceX96, int24 tick);

    // ----------------------------------------
    // Getters
    // ----------------------------------------

    /**
     * @notice Returns the array of position IDs owned by a user
     * @param user The address of the user
     * @return Array of token IDs owned by user
     */
    function getUserPositionIds(
        address user
    ) external view returns (uint256[] memory) {
        return userPositionIds[user];
    }

    // <<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<
    // <<<<<<<<<<<<<<<<<<<<<<<<<<<< ADMIN FUNCTIONS >>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>
    // >>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>

    /**
     * @notice Updates minimum and maximum deposit limits for both tokens.
     * @dev Admin-only function.
     * @param _minAmount0 New minimum token0 deposit.
     * @param _maxAmount0 New maximum token0 deposit.
     * @param _minAmount1 New minimum token1 deposit.
     * @param _maxAmount1 New maximum token1 deposit.
     */
    function updateAmountLimits(
        uint128 _minAmount0,
        uint128 _maxAmount0,
        uint128 _minAmount1,
        uint128 _maxAmount1
    ) external onlyRole(ADMIN_ROLE) {
        if (_maxAmount0 <= _minAmount0 || _maxAmount1 <= _minAmount1) revert InvalidAmountRange();

        // Batch update struct
        tokenAmountLimits = TokenAmountLimits({
            minAmount0: _minAmount0,
            maxAmount0: _maxAmount0,
            minAmount1: _minAmount1,
            maxAmount1: _maxAmount1
        });

        emit AmountLimitsUpdated(
            _minAmount0,
            _maxAmount0,
            _minAmount1,
            _maxAmount1
        );
    }

    /**
     * @notice Updates the treasury address and fee.
     * @dev Admin-only function.
     * @param _treasury New treasury address.
     * @param _treasuryFeePercent New fee in basis points (max 10000).
     */
    function updateTreasury(
        address _treasury,
        uint256 _treasuryFeePercent
    ) external onlyRole(ADMIN_ROLE) {
        if (_treasury == address(0)) revert InvalidTreasury();
        if (_treasuryFeePercent > MAX_TREASURY_FEE_PERCENT) revert InvalidFeePercent();

        treasury = _treasury;
        treasuryFeePercent = _treasuryFeePercent;

        emit TreasuryUpdated(_treasury, _treasuryFeePercent);
    }

    /**
     * @notice Updates the tokens used for liquidity provisioning.
     * @dev Admin-only function. Cannot be called while paused.
     * @param _token0 New token0 address.
     * @param _token1 New token1 address.
     */
    function updateTokenPair(
        address _token0,
        address _token1
    ) external onlyRole(ADMIN_ROLE) whenNotPaused {
        if (_token0 == address(0) || _token1 == address(0)) revert InvalidTokens();
        if (_token0 == _token1) revert TokensMustDiffer();

        token0 = IERC20(_token0);
        token1 = IERC20(_token1);

        emit TokenPairUpdated(_token0, _token1);
    }
}