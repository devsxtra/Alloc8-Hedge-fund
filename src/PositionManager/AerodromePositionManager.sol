// // SPDX-License-Identifier: BUSL-1.1
// // Business Source License 1.1
// // © 2025 Alloc8. Hayes Technologies Pte Ltd.
// // Use of this software is governed by the Business Source License included in the LICENSE file.
// // As of 2028-06-01, this software will be governed by the MIT License.
// pragma solidity ^0.8.18;

// import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
// import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
// import {AccessControl} from "@openzeppelin/contracts/access/AccessControl.sol";
// import {ReentrancyGuard} from "@openzeppelin/contracts/utils/ReentrancyGuard.sol";
// import {Pausable} from "@openzeppelin/contracts/utils/Pausable.sol";
// import "@openzeppelin/contracts/proxy/utils/Initializable.sol";

// import {IAerodromeNonfungiblePositionManager, IAerodromV3Pool} from "./interfaces/Externals/IAerodromeNonfungiblePositionManager.sol";
// import {BasePositionManager} from "./BasePositionManager.sol";
// import "../utils/Constants.sol";
// import "../utils/Errors.sol";

// /**
//  * @title AerodromePositionManager
//  * @notice Contract for managing liquidity positions in Aerodrome DEX.
//  * @dev Handles adding, removing, collecting fees, and rebalancing liquidity positions.
//  */
// contract AerodromePositionManager is
//     Initializable,
//     AccessControl,
//     ReentrancyGuard,
//     Pausable,
//     BasePositionManager
// {
//     using SafeERC20 for IERC20;

//     // The Aerodrome NonFungiblePositionManager contract
//     IAerodromeNonfungiblePositionManager public positionManager;

//     /**
//      * @notice Initialize the AerodromePositionManager with required parameters
//      * @param _positionManager The address of the Aerodrome NonFungiblePositionManager
//      * @param _treasury The address where fees will be sent
//      * @param _treasuryFeePercent The percentage of fees to send to treasury (in basis points, e.g. 500 = 5%)
//      * @param _token0 The address of token0
//      * @param _token1 The address of token1
//      * @param _minAmount0 The minimum amount of token0 that can be added to a position
//      * @param _minAmount1 The minimum amount of token1 that can be added to a position
//      * @param _maxAmount0 The maximum amount of token0 that can be added to a position
//      * @param _maxAmount1 The maximum amount of token1 that can be added to a position
//      * @param _pool The address of the Aerodrome V3 pool
//      * @param _maxTickDeviation The maximum allowed tick deviation from TWAP
//      * @param _twapInterval The interval in seconds for TWAP calculation
//      * @param _admin The address that will have admin privileges
//      * @param _tickSpacing The tick spacing of the pool
//      */
//     function initialize(
//         address _positionManager,
//         address _treasury,
//         uint256 _treasuryFeePercent,
//         address _token0,
//         address _token1,
//         uint128 _minAmount0,
//         uint128 _minAmount1,
//         uint128 _maxAmount0,
//         uint128 _maxAmount1,
//         address _pool,
//         int56 _maxTickDeviation,
//         uint32 _twapInterval,
//         address _admin,
//         int24 _tickSpacing
//     ) external initializer {
//         require(_positionManager != address(0), "Invalid position manager");
//         require(_treasury != address(0), "Invalid treasury");
//         require(_treasuryFeePercent <= MAX_TREASURY_FEE_PERCENT, "Invalid fee %");
//         require(_token0 != address(0) && _token1 != address(0), "Zero token");
//         require(_token0 != _token1, "Tokens must differ");
//         require(_maxAmount0 > _minAmount0, "Invalid amount0 range");
//         require(_maxAmount1 > _minAmount1, "Invalid amount1 range");

//         // Initialize contract state
//         positionManager = IAerodromeNonfungiblePositionManager(
//             _positionManager
//         );
//         treasury = _treasury;
//         treasuryFeePercent = _treasuryFeePercent;
//         token0 = IERC20(_token0);
//         token1 = IERC20(_token1);
//         tokenAmountLimits.minAmount0 = _minAmount0;
//         tokenAmountLimits.minAmount1 = _minAmount1;
//         tokenAmountLimits.maxAmount0 = _maxAmount0;
//         tokenAmountLimits.maxAmount1 = _maxAmount1;

//         pool = _pool;
//         maxTickDeviation = _maxTickDeviation;
//         twapInterval = _twapInterval;
//         tickSpacing = _tickSpacing;

//         _grantRole(DEFAULT_ADMIN_ROLE, _admin);
//         _grantRole(ADMIN_ROLE, _admin);
//         _setRoleAdmin(ADMIN_ROLE, DEFAULT_ADMIN_ROLE);
//     }

//     // <<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<
//     // <<<<<<<<<<<<<<<<<<<<<<<<<<<< USER INTERACTIONS >>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>
//     // >>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>

//     /**
//      * @notice Mints a new LP position NFT for the caller.
//      * @param amount0Desired Amount of token0 desired to supply.
//      * @param amount1Desired Amount of token1 desired to supply.
//      * @param lowerTick Lower tick of the position.
//      * @param upperTick Upper tick of the position.
//      * @param amount0Min Slippage minimum for token0.
//      * @param amount1Min Slippage minimum for token1.
//      * @return tokenId NFT token ID of the new position.
//      * @return liquidity Actual liquidity minted.
//      * @return amount0 Actual token0 used.
//      * @return amount1 Actual token1 used.
//      */
//     function mintLiquidity(
//         uint256 amount0Desired,
//         uint256 amount1Desired,
//         int24 lowerTick,
//         int24 upperTick,
//         uint256 amount0Min,
//         uint256 amount1Min
//     )
//         public
//         nonReentrant
//         whenNotPaused
//         onlyCalmPeriods
//         returns (
//             uint256 tokenId,
//             uint128 liquidity,
//             uint256 amount0,
//             uint256 amount1
//         )
//     {
//         // Check minimum and maximum amounts
//         require(amount0Desired >= tokenAmountLimits.minAmount0, "Amount0 below minimum");
//         require(amount1Desired >= tokenAmountLimits.minAmount1, "Amount1 below minimum");
//         require(amount0Desired <= tokenAmountLimits.maxAmount0, "Amount0 above maximum");
//         require(amount1Desired <= tokenAmountLimits.maxAmount1, "Amount1 above maximum");

//         require(
//             positionManager.ownerOf(tokenId) == msg.sender,
//             "Not token owner"
//         );

//         IERC20(token0).safeTransferFrom(
//             msg.sender,
//             address(this),
//             amount0Desired
//         );
//         IERC20(token1).safeTransferFrom(
//             msg.sender,
//             address(this),
//             amount1Desired
//         );

//         // Approve spending
//         IERC20(token0).approve(address(positionManager), 0);
//         IERC20(token1).approve(address(positionManager), 0);
//         IERC20(token0).approve(address(positionManager), amount0Desired);
//         IERC20(token1).approve(address(positionManager), amount1Desired);

//         // Create mint params with token0 as token0 and token1 as token1
//         IAerodromeNonfungiblePositionManager.MintParams
//             memory params = IAerodromeNonfungiblePositionManager.MintParams({
//                 token0: address(token0),
//                 token1: address(token1),
//                 tickSpacing: tickSpacing,
//                 tickLower: lowerTick,
//                 tickUpper: upperTick,
//                 amount0Desired: amount0Desired,
//                 amount1Desired: amount1Desired,
//                 amount0Min: amount0Min,
//                 amount1Min: amount1Min,
//                 recipient: address(msg.sender),
//                 deadline: block.timestamp + DEADLINE_BUFFER, // 1 hour deadline,
//                 sqrtPriceX96: 0 // passing 0 so that it will not create new pool
//             });

//         // Call mint function
//         (tokenId, liquidity, amount0, amount1) = positionManager.mint(params);

//         // Return any unused tokens to the user
//         if (amount0 < amount0Desired) {
//             IERC20(token0).safeTransfer(msg.sender, amount0Desired - amount0);
//         }

//         if (amount1 < amount1Desired) {
//             IERC20(token1).safeTransfer(msg.sender, amount1Desired - amount1);
//         }

//         // Record position
//         userPositionIds[msg.sender].push(tokenId);
//         emit Minted(tokenId, liquidity);

//         return (tokenId, liquidity, amount0, amount1);
//     }

//     /**
//      * @notice Increases liquidity for an existing position
//      * @dev User must be owner of the position
//      * @param tokenId The ID of the position
//      * @param amount0Desired The desired amount of token0 to add
//      * @param amount1Desired The desired amount of token1 to add
//      * @param amount0Min The minimum amount of token0 to add (slippage protection)
//      * @param amount1Min The minimum amount of token1 to add (slippage protection)
//      * @return liquidityAdded The amount of liquidity added
//      * @return amount0 The amount of token0 actually used
//      * @return amount1 The amount of token1 actually used
//      */
//     function increaseLiquidity(
//         uint256 tokenId,
//         uint256 amount0Desired,
//         uint256 amount1Desired,
//         uint256 amount0Min,
//         uint256 amount1Min
//     )
//         external
//         nonReentrant
//         whenNotPaused
//         onlyCalmPeriods
//         returns (uint128 liquidityAdded, uint256 amount0, uint256 amount1)
//     {
//         require(
//             positionManager.ownerOf(tokenId) == msg.sender,
//             "Not token owner"
//         );

//         // Check minimum and maximum amounts
//         require(amount0Desired >= tokenAmountLimits.minAmount0, "Amount0 below minimum");
//         require(amount1Desired >= tokenAmountLimits.minAmount1, "Amount1 below minimum");
//         require(amount0Desired <= tokenAmountLimits.maxAmount0, "Amount0 above maximum");
//         require(amount1Desired <= tokenAmountLimits.maxAmount1, "Amount1 above maximum");

//         // Transfer tokens from user
//         IERC20(token0).safeTransferFrom(
//             msg.sender,
//             address(this),
//             amount0Desired
//         );
//         IERC20(token1).safeTransferFrom(
//             msg.sender,
//             address(this),
//             amount1Desired
//         );

//         // Approve spending
//         IERC20(token0).approve(address(positionManager), 0);
//         IERC20(token1).approve(address(positionManager), 0);
//         IERC20(token0).approve(address(positionManager), amount0Desired);
//         IERC20(token1).approve(address(positionManager), amount1Desired);

//         // Create increase liquidity params
//         IAerodromeNonfungiblePositionManager.IncreaseLiquidityParams
//             memory params = IAerodromeNonfungiblePositionManager
//                 .IncreaseLiquidityParams({
//                     tokenId: tokenId,
//                     amount0Desired: amount0Desired,
//                     amount1Desired: amount1Desired,
//                     amount0Min: amount0Min,
//                     amount1Min: amount1Min,
//                     deadline: block.timestamp + DEADLINE_BUFFER // 1 hour deadline
//                 });

//         // Call increaseLiquidity function
//         (liquidityAdded, amount0, amount1) = positionManager.increaseLiquidity(
//             params
//         );

//         // If there are any unused tokens, return them to the user
//         if (amount0 < amount0Desired) {
//             IERC20(token0).safeTransfer(msg.sender, amount0Desired - amount0);
//         }

//         if (amount1 < amount1Desired) {
//             IERC20(token1).safeTransfer(msg.sender, amount1Desired - amount1);
//         }

//         emit LiquidityIncreased(tokenId, liquidityAdded, amount0, amount1);

//         return (liquidityAdded, amount0, amount1);
//     }

//     /**
//      * @notice Decreases liquidity for an existing position
//      * @dev Transfers the NFT to this contract temporarily
//      * @param tokenId The ID of the position
//      * @param liquidity The amount of liquidity to remove
//      * @param receiver The address that will receive the tokens
//      * @param amount0Min The minimum amount of token0 to add (slippage protection)
//      * @param amount1Min The minimum amount of token1 to add (slippage protection)
//      * @return amount0 The amount of token0 received
//      * @return amount1 The amount of token1 received
//      */
//     function decreaseLiquidity(
//         uint256 tokenId,
//         uint128 liquidity,
//         address receiver,
//         uint256 amount0Min,
//         uint256 amount1Min
//     )
//         external
//         nonReentrant
//         whenNotPaused
//         returns (uint256 amount0, uint256 amount1)
//     {
//         // Ensure token owner has approved this contract

//         require(
//             positionManager.ownerOf(tokenId) == msg.sender,
//             "Not token owner"
//         );

//         // Validate receiver address
//         require(receiver != address(0), "Invalid receiver address");

//         // Ensure token owner has approved this contract
//         positionManager.transferFrom(msg.sender, address(this), tokenId);

//         // Collect any accumulated fees first
//         _collectLogic(tokenId, receiver);

//         // Now decrease liquidity
//         IAerodromeNonfungiblePositionManager.DecreaseLiquidityParams
//             memory decreaseParams = IAerodromeNonfungiblePositionManager
//                 .DecreaseLiquidityParams({
//                     tokenId: tokenId,
//                     liquidity: liquidity,
//                     amount0Min: amount0Min,
//                     amount1Min: amount1Min,
//                     deadline: block.timestamp + DEADLINE_BUFFER // 1 hour deadline
//                 });

//         // Decrease liquidity
//         (amount0, amount1) = positionManager.decreaseLiquidity(decreaseParams);

//         // Create CollectParams to collect the withdrawn tokens
//         IAerodromeNonfungiblePositionManager.CollectParams
//             memory collectParams = IAerodromeNonfungiblePositionManager
//                 .CollectParams({
//                     tokenId: tokenId,
//                     recipient: receiver,
//                     amount0Max: type(uint128).max,
//                     amount1Max: type(uint128).max
//                 });

//         // Collect tokens
//         positionManager.collect(collectParams);

//         // Return the NFT to the user
//         positionManager.transferFrom(address(this), msg.sender, tokenId);

//         emit LiquidityDecreased(tokenId, liquidity, amount0, amount1);

//         return (amount0, amount1);
//     }

//     /**
//      * @notice Collects accumulated fees from a position
//      * @param tokenId The ID of the position
//      * @param receiver The address that will receive the fees
//      * @return amount0 The amount of token0 fees received
//      * @return amount1 The amount of token1 fees received
//      */
//     function collectFees(
//         uint256 tokenId,
//         address receiver
//     )
//         external
//         nonReentrant
//         whenNotPaused
//         returns (uint256 amount0, uint256 amount1)
//     {
//         require(
//             positionManager.ownerOf(tokenId) == msg.sender,
//             "Not token owner"
//         );

//         // Ensure token owner has approved this contract
//         positionManager.transferFrom(msg.sender, address(this), tokenId);

//         // Validate receiver address
//         require(receiver != address(0), "Invalid receiver address");

//         (amount0, amount1) = _collectLogic(tokenId, receiver);

//         // Return the NFT to the user
//         positionManager.transferFrom(address(this), msg.sender, tokenId);

//         return (amount0, amount1);
//     }

//     /**
//      * @notice Rebalances liquidity by moving it to a new position with different tick ranges
//      * @dev Burns existing position and creates a new one with same tokens but different ticks
//      * @param tokenId The ID of the position to rebalance
//      * @param lowerTick The lower tick of the new position
//      * @param upperTick The upper tick of the new position
//      * @param amount0MinExit The minimum amount of token0 to add (slippage protection)
//      * @param amount1MinExit The minimum amount of token1 to add (slippage protection)
//      * @return newTokenId The ID of the new position
//      * @return newLiquidity The amount of liquidity in the new position
//      */
//     function rebalanceLiquidity(
//         uint256 tokenId,
//         int24 lowerTick,
//         int24 upperTick,
//         uint256 amount0MinExit,
//         uint256 amount1MinExit
//     )
//         external
//         nonReentrant
//         whenNotPaused
//         onlyCalmPeriods
//         returns (uint256 newTokenId, uint128 newLiquidity)
//     {
//         require(userPositionIds[msg.sender].length > 0, "No active position");

//         // Transfer the position to this contract
//         positionManager.transferFrom(msg.sender, address(this), tokenId);

//         // Collect tokens to this contract
//         _collectLogic(tokenId, msg.sender);

//         // Get position info and extract liquidity
//         IAerodromeNonfungiblePositionManager.Position
//             memory position = positionManager.positions(tokenId);
//         uint128 liquidity = position.liquidity;

//         if(!(position.liquidity > 0)) revert ERR_LiquidityNotEnough();

//         // Remove liquidity from the position
//         IAerodromeNonfungiblePositionManager.DecreaseLiquidityParams
//             memory decreaseParams = IAerodromeNonfungiblePositionManager
//                 .DecreaseLiquidityParams({
//                     tokenId: tokenId,
//                     liquidity: liquidity,
//                     amount0Min: amount0MinExit,
//                     amount1Min: amount1MinExit,
//                     deadline: block.timestamp
//                 });

//         (uint256 amount0, uint256 amount1) = positionManager.decreaseLiquidity(
//             decreaseParams
//         );

//         // Collect all tokens
//         IAerodromeNonfungiblePositionManager.CollectParams
//             memory collectParams = IAerodromeNonfungiblePositionManager
//                 .CollectParams({
//                     tokenId: tokenId,
//                     recipient: address(this),
//                     amount0Max: type(uint128).max,
//                     amount1Max: type(uint128).max
//                 });

//         positionManager.collect(collectParams);

//         // Burn the position
//         positionManager.burn(tokenId);
//         _removePosition(msg.sender, tokenId);

//         // Check amount limits for the new position
//         require(amount0 >= tokenAmountLimits.minAmount0, "New amount0 below minimum");
//         require(amount1 >= tokenAmountLimits.minAmount1, "New amount1 below minimum");
//         require(amount0 <= tokenAmountLimits.maxAmount0, "New amount0 above maximum");
//         require(amount1 <= tokenAmountLimits.maxAmount1, "New amount1 above maximum");

//         // Approve tokens for the new position
//         IERC20(token0).approve(address(positionManager), 0);
//         IERC20(token1).approve(address(positionManager), 0);
//         IERC20(token0).approve(address(positionManager), amount0);
//         IERC20(token1).approve(address(positionManager), amount1);

//         // Create mint params with token0 as token0 and token1 as token1
//         IAerodromeNonfungiblePositionManager.MintParams
//             memory mintParams = IAerodromeNonfungiblePositionManager
//                 .MintParams({
//                     token0: address(token0),
//                     token1: address(token1),
//                     tickSpacing: tickSpacing,
//                     tickLower: lowerTick,
//                     tickUpper: upperTick,
//                     amount0Desired: amount0,
//                     amount1Desired: amount1,
//                     amount0Min: 0, // No slippage check as rebalancing happens in one transaction
//                     amount1Min: 0,
//                     recipient: address(msg.sender),
//                     deadline: block.timestamp + DEADLINE_BUFFER, // 1 hour deadline
//                     sqrtPriceX96: 0 // passing 0 so that it will not create new pool
//                 });

//         // Call mint function
//         uint256 newAmount0;
//         uint256 newAmount1;
//         (newTokenId, newLiquidity, newAmount0, newAmount1) = positionManager
//             .mint(mintParams);

//         // Return any unused tokens to the user
//         if (newAmount0 < amount0) {
//             IERC20(token0).safeTransfer(msg.sender, amount0 - newAmount0);
//         }

//         if (newAmount1 < amount1) {
//             IERC20(token1).safeTransfer(msg.sender, amount1 - newAmount1);
//         }

//         // Record position
//         userPositionIds[msg.sender].push(newTokenId);

//         emit Rebalanced(tokenId, newTokenId, newLiquidity);
//         return (newTokenId, newLiquidity);
//     }

//     /**
//      * @notice Burns a liquidity position and withdraws all tokens
//      * @dev Collects fees, removes all liquidity, and burns the NFT
//      * @param tokenId The ID of the position to burn
//      * @param receiver The address that will receive the tokens
//      * @param amount0MinExit The minimum amount of token0 to add (slippage protection)
//      * @param amount1MinExit The minimum amount of token1 to add (slippage protection)
//      * @return amount0 The amount of token0 received
//      * @return amount1 The amount of token1 received
//      */
//     function burnLiquidity(
//         uint256 tokenId,
//         address receiver,
//         uint256 amount0MinExit,
//         uint256 amount1MinExit
//     )
//         external
//         nonReentrant
//         whenNotPaused
//         returns (uint256 amount0, uint256 amount1)
//     {
//         require(
//             positionManager.ownerOf(tokenId) == msg.sender,
//             "Not token owner"
//         );
//         require(userPositionIds[msg.sender].length > 0, "No position exists");

//         // Validate receiver address
//         require(receiver != address(0), "Invalid receiver address");

//         positionManager.transferFrom(msg.sender, address(this), tokenId);

//         // Collect tokens to this contract
//         _collectLogic(tokenId, receiver);

//         // Get position info and extract liquidity
//         IAerodromeNonfungiblePositionManager.Position
//             memory position = positionManager.positions(tokenId);
//         uint128 liquidity = position.liquidity;

//         if(!(position.liquidity > 0)) revert ERR_LiquidityNotEnough();

//         // Create DecreaseLiquidityParams internally
//         IAerodromeNonfungiblePositionManager.DecreaseLiquidityParams
//             memory decreaseParams = IAerodromeNonfungiblePositionManager
//                 .DecreaseLiquidityParams({
//                     tokenId: tokenId,
//                     liquidity: liquidity,
//                     amount0Min: amount0MinExit,
//                     amount1Min: amount1MinExit,
//                     deadline: block.timestamp
//                 });

//         // Decrease liquidity
//         (amount0, amount1) = positionManager.decreaseLiquidity(decreaseParams);

//         // Create CollectParams internally
//         IAerodromeNonfungiblePositionManager.CollectParams
//             memory collectParams = IAerodromeNonfungiblePositionManager
//                 .CollectParams({
//                     tokenId: tokenId,
//                     recipient: receiver,
//                     amount0Max: type(uint128).max,
//                     amount1Max: type(uint128).max
//                 });

//         // Collect tokens
//         positionManager.collect(collectParams);

//         // Burn the NFT
//         positionManager.burn(tokenId);

//         _removePosition(msg.sender, tokenId);
//         emit Burned(tokenId, amount0, amount1);

//         return (amount0, amount1);
//     }

//     /**
//      * @notice Gets the current tick of the pool
//      * @dev Reads directly from pool's slot0 storage
//      * @return tick Current tick from the pool
//      */
//     function currentTick() public view override returns (int24 tick) {
//         (, tick, , , , ) = IAerodromV3Pool(pool).slot0();
//     }

//     // <<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<<
//     // <<<<<<<<<<<<<<<<<<<<<<<<<<<< INTERNAL FUNCTIONS >>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>
//     // >>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>>

//     /**
//      * @notice Internal function to collect fees from a position
//      * @dev Takes treasury cut and distributes remaining fees to receiver
//      * @param tokenId The ID of the position
//      * @param receiver The address that will receive the fees
//      * @return amount0 The amount of token0 fees sent to receiver
//      * @return amount1 The amount of token1 fees sent to receiver
//      */
//     function _collectLogic(
//         uint256 tokenId,
//         address receiver
//     ) internal returns (uint256 amount0, uint256 amount1) {
//         require(
//             positionManager.ownerOf(tokenId) == msg.sender,
//             "Not token owner"
//         );

//         // Collect fees first to this contract
//         IAerodromeNonfungiblePositionManager.CollectParams
//             memory contractCollectParams = IAerodromeNonfungiblePositionManager
//                 .CollectParams({
//                     tokenId: tokenId,
//                     recipient: address(this),
//                     amount0Max: type(uint128).max,
//                     amount1Max: type(uint128).max
//                 });

//         // Collect tokens to this contract
//         (uint256 feeAmount0, uint256 feeAmount1) = positionManager.collect(
//             contractCollectParams
//         );

//         // Calculate treasury portion
//         uint256 treasuryAmount0 = (feeAmount0 * treasuryFeePercent) / PERCENTAGE_FACTOR;
//         uint256 treasuryAmount1 = (feeAmount1 * treasuryFeePercent) / PERCENTAGE_FACTOR;

//         // Send treasury portion
//         if (treasuryAmount0 > 0) {
//             IERC20(token0).safeTransfer(treasury, treasuryAmount0);
//         }
//         if (treasuryAmount1 > 0) {
//             IERC20(token1).safeTransfer(treasury, treasuryAmount1);
//         }

//         // Calculate user portion
//         amount0 = feeAmount0 - treasuryAmount0;
//         amount1 = feeAmount1 - treasuryAmount1;

//         // Send remaining fees to designated receiver (not necessarily msg.sender)
//         if (amount0 > 0) {
//             IERC20(token0).safeTransfer(receiver, amount0);
//         }
//         if (amount1 > 0) {
//             IERC20(token1).safeTransfer(receiver, amount1);
//         }

//         emit CollectFee(tokenId, treasuryAmount0, treasuryAmount1);

//         return (amount0, amount1);
//     }

//     /**
//      * @notice Calculates the Time-Weighted Average Price (TWAP) in tick form
//      * @return twapTick The time-weighted average tick over the defined interval
//      */
//     function _twap() internal view override returns (int56 twapTick) {
//         uint32[] memory secondsAgos = new uint32[](2);
//         secondsAgos[0] = twapInterval;
//         secondsAgos[1] = 0;

//         (int56[] memory tickCumulatives, ) = IAerodromV3Pool(pool).observe(
//             secondsAgos
//         );

//         twapTick = int56(
//             (tickCumulatives[1] - tickCumulatives[0]) /
//                 int56(uint56(twapInterval))
//         );
//     }


//     function currentState() public view override returns(uint160 sqrtPriceX96,int24 tick){
//         (sqrtPriceX96,tick, , , ,  ) = IAerodromV3Pool(pool).slot0();
//     }
// }
