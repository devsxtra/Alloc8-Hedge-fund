// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

/// @notice Thrown when the amount is either too low or too high
/// @dev This error is used to indicate that the amount provided is outside the acceptable range.
/// @dev The acceptable range is defined by the minAmount and maxAmount parameters.
error ERR_InvalidAmountRange();

/// @notice Market is not in calm period, TWAP deviation too large
error ERR_NotCalmPeriod();

/// @notice Caller is not the owner of the position
error ERR_NotOwner();

/// @notice Receiver address is invalid (zero address)
error ERR_ReceiverInvalid();

/// @notice Thrown when the userPositions are not found
error ERR_PositionNotFound();

/// @notice Thrown when liqiudity is not enough for a position
error ERR_LiquidityNotEnough();

// Custom errors for gas efficiency
error InvalidTreasury();

error InvalidFeePercent();

error InvalidTokens();

error TokensMustDiffer();

error InvalidAmountRange();

error InvalidPoolAddress();

error InvalidTickSpacing();

error InvalidTwapInterval();

error NoPositionsToRemove();

error PositionNotFound();

error ZeroToken();

error InvalidRanges();

error NotAccount(address caller);

error UnauthorizedAgent(address wallet, address signer);

error SelectorNotAllowed(bytes4 selector, address target);

error SpenderNotAllowed(address spender);

error InvalidSignatureLength();

error PostExecutionHookNotImplemented();

error InvalidParams();