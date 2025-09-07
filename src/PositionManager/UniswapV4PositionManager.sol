// SPDX-License-Identifier: BUSL-1.1
pragma solidity ^0.8.20;

import "@openzeppelin/contracts/proxy/utils/Initializable.sol";
import {BasePositionManager} from "./BasePositionManager.sol";
import "../utils/Constants.sol";
import "../utils/Errors.sol";
import "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import "@openzeppelin/contracts/token/ERC721/IERC721.sol";
import "../interfaces/Externals/IUniswapV4NonfungiblePositionManager.sol";

// Add these imports for proper V4 integration
import {IHooks} from "v4-core/src/interfaces/IHooks.sol";

import {LiquidityAmounts} from "v4-core/test/utils/LiquidityAmounts.sol";
import {TickMath} from "v4-core/src/libraries/TickMath.sol";
import {Actions} from "v4-periphery/src/libraries/Actions.sol";
import {PoolKey} from "v4-core/src/types/PoolKey.sol";
import {Currency} from "v4-core/src/types/Currency.sol";
import {IAllowanceTransfer} from "permit2/src/interfaces/IAllowanceTransfer.sol";

contract UniswapV4PositionManager is
    Initializable,
    BasePositionManager
{
    using SafeERC20 for IERC20;

    // Uniswap V4 contracts
    IPositionManager public positionManager;
    IStateView public stateView;
    IAllowanceTransfer public permit2;

    // Store position info for operations
    struct StoredPositionInfo {
        int24 tickLower;
        int24 tickUpper;
        PoolKey poolKey;
    }
    mapping(uint256 => StoredPositionInfo) public positionInfo;
    
    /**
     * @notice Initializes the V4 position manager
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
        address _admin,
        int24 _tickSpacing,
        uint24 _poolFee,
        address _stateView
    ) external initializer {
        require(_positionManager != address(0), "Invalid position manager");
        require(_stateView != address(0), "Invalid state view");
        require(_treasury != address(0), "Invalid treasury");
        require(_treasuryFeePercent <= MAX_TREASURY_FEE_PERCENT, "Invalid fee %");
        require(_token0 != address(0) && _token1 != address(0), "Zero token");
        require(_token0 != _token1, "Tokens must differ");
        require(_token0 < _token1, "Tokens not sorted"); // V4 requires sorted tokens
        require(_maxAmount0 > _minAmount0, "Invalid amount0 range");
        require(_maxAmount1 > _minAmount1, "Invalid amount1 range");

        positionManager = IPositionManager(_positionManager);
        stateView = IStateView(_stateView);
        
        // Set Permit2 address - this is the canonical Permit2 address
        permit2 = IAllowanceTransfer(0x000000000022D473030F116dDEE9F6B43aC78BA3);
        
        treasury = _treasury;
        treasuryFeePercent = _treasuryFeePercent;
        
        token0 = IERC20(_token0);
        token1 = IERC20(_token1);
        
        tokenAmountLimits.minAmount0 = _minAmount0;
        tokenAmountLimits.minAmount1 = _minAmount1;
        tokenAmountLimits.maxAmount0 = _maxAmount0;
        tokenAmountLimits.maxAmount1 = _maxAmount1;
        
        poolFee = _poolFee;
        tickSpacing = _tickSpacing;

        _grantRole(DEFAULT_ADMIN_ROLE, _admin);
        _grantRole(ADMIN_ROLE, _admin);
        _setRoleAdmin(ADMIN_ROLE, DEFAULT_ADMIN_ROLE);
    }
    
    /**
     * @notice Gets the current tick of the pool
     * @return tick Current tick from the pool
     */
    function currentTick() public view override returns (int24 tick) {
        bytes32 poolId = getPoolId();
        (,tick,,) = stateView.getSlot0(poolId);
    }

    /**
     * @notice Gets the current price and tick of the pool
     * @return sqrtPriceX96 Current sqrt price
     * @return tick Current tick
     */
    function currentState() public view override returns (uint160 sqrtPriceX96, int24 tick) {
        bytes32 poolId = getPoolId();
        (sqrtPriceX96, tick,,) = stateView.getSlot0(poolId);
    }

    /**
     * @notice Calculate pool ID from pool parameters
     */
    function getPoolId() public view returns (bytes32) {
        PoolKey memory poolKey;
        poolKey.currency0 = Currency.wrap(address(token0));
        poolKey.currency1 = Currency.wrap(address(token1));
        poolKey.fee = poolFee;
        poolKey.tickSpacing = tickSpacing;
        poolKey.hooks = IHooks(address(0));
        
        return keccak256(abi.encode(poolKey));
    }

    /**
     * @notice Simplified TWAP implementation - just returns current tick
     * @return twapTick Current tick (no actual TWAP calculation)
     */
    function _twap() internal view override returns (int56 twapTick) {
        return int56(currentTick());
    }
    
    /**
     * @notice NEW FLOW: Mints a new LP position NFT with built-in slippage protection
     * Flow: User sends money → vault receives money → approve and mint NFT → caller gets NFT
     * @param amount0Desired Maximum amount of token0 willing to provide
     * @param amount1Desired Maximum amount of token1 willing to provide  
     * @param lowerTick Lower tick of position range
     * @param upperTick Upper tick of position range
     * @param amount0Max Maximum amount of token0 to use (slippage protection)
     * @param amount1Max Maximum amount of token1 to use (slippage protection)
     */
    function mintLiquidity(
        uint256 amount0Desired,
        uint256 amount1Desired,
        int24 lowerTick,
        int24 upperTick,
        uint256 amount0Max,
        uint256 amount1Max
    )
        public
        nonReentrant
        whenNotPaused
        returns (
            uint256 tokenId,
            uint128 liquidity,
            uint256 amount0,
            uint256 amount1
        )
    {
        // Validate amounts using inherited function
        _validateAmounts(amount0Desired, amount1Desired);

        // Ensure slippage parameters are reasonable
        require(amount0Max >= amount0Desired, "amount0Max too low");
        require(amount1Max >= amount1Desired, "amount1Max too low");

        // NEW FLOW: Transfer tokens from user to this contract (vault receives money)
        token0.safeTransferFrom(msg.sender, address(this), amount0Max);
        token1.safeTransferFrom(msg.sender, address(this), amount1Max);

        // Setup Permit2 approvals for this contract to position manager
        _setupPermit2Approvals(amount0Max, amount1Max);

        // Store balances before operation
        uint256 balanceBefore0 = token0.balanceOf(address(this));
        uint256 balanceBefore1 = token1.balanceOf(address(this));
        
        // Get next token ID
        tokenId = positionManager.nextTokenId();
        
        // Create PoolKey
        PoolKey memory poolKey;
        poolKey.currency0 = Currency.wrap(address(token0));
        poolKey.currency1 = Currency.wrap(address(token1));
        poolKey.fee = poolFee;
        poolKey.tickSpacing = tickSpacing;
        poolKey.hooks = IHooks(address(0));
        
        // Get current price for liquidity calculation
        (uint160 sqrtPriceX96,) = currentState();
        
        // Calculate liquidity using proper V4 method
        liquidity = LiquidityAmounts.getLiquidityForAmounts(
            sqrtPriceX96,
            TickMath.getSqrtPriceAtTick(lowerTick),
            TickMath.getSqrtPriceAtTick(upperTick),
            amount0Desired,
            amount1Desired
        );
        
        // Create actions and parameters with built-in slippage protection
        (bytes memory actions, bytes[] memory params) = _createMintParams(
            poolKey,
            lowerTick,
            upperTick,
            liquidity,
            amount0Max, // Built-in slippage protection
            amount1Max, // Built-in slippage protection
            msg.sender, // NEW FLOW: recipient is caller (caller gets NFT)
            ""  // hookData
        );
        
        // Create unlock data
        bytes memory unlockData = abi.encode(actions, params);
        
        // Execute minting through position manager
        uint256 deadline = block.timestamp + DEADLINE_BUFFER;
        positionManager.modifyLiquidities(unlockData, deadline);
        
        // Calculate amounts used
        uint256 balanceAfter0 = token0.balanceOf(address(this));
        uint256 balanceAfter1 = token1.balanceOf(address(this));
        
        amount0 = balanceBefore0 - balanceAfter0;
        amount1 = balanceBefore1 - balanceAfter1;
        
        // Store position info for later use (no ownership tracking needed)
        positionInfo[tokenId] = StoredPositionInfo({
            tickLower: lowerTick,
            tickUpper: upperTick,
            poolKey: poolKey
        });
        
        // Refund excess tokens to user
        _refundIfExcess(token0, msg.sender, amount0Max, amount0);
        _refundIfExcess(token1, msg.sender, amount1Max, amount1);
        
        emit Minted(tokenId, liquidity);
        return (tokenId, liquidity, amount0, amount1);
    }
    
    /**
     * @notice NEW FLOW: Increases liquidity in an existing LP position with built-in slippage protection
     * Flow: Transfer NFT to vault → increase liquidity → return NFT to caller
     * @param tokenId Position token ID
     * @param amount0Desired Desired amount of token0 to add
     * @param amount1Desired Desired amount of token1 to add
     * @param amount0Max Maximum amount of token0 to use (slippage protection)
     * @param amount1Max Maximum amount of token1 to use (slippage protection)
     */
    function increaseLiquidity(
        uint256 tokenId,
        uint256 amount0Desired,
        uint256 amount1Desired,
        uint256 amount0Max,
        uint256 amount1Max
    )
        external
        nonReentrant
        whenNotPaused
        returns (uint128 liquidityAdded, uint256 amount0, uint256 amount1)
    {
        // Validate amounts
        _validateAmounts(amount0Desired, amount1Desired);
        
        // Ensure slippage parameters are reasonable
        require(amount0Max >= amount0Desired, "amount0Max too low");
        require(amount1Max >= amount1Desired, "amount1Max too low");
        
        // NEW FLOW: Transfer NFT from caller to vault
        IERC721(address(positionManager)).transferFrom(msg.sender, address(this), tokenId);
        
        // Transfer tokens from user
        token0.safeTransferFrom(msg.sender, address(this), amount0Max);
        token1.safeTransferFrom(msg.sender, address(this), amount1Max);
        
        // Setup Permit2 approvals
        _setupPermit2Approvals(amount0Max, amount1Max);
        
        // Store state before operation
        uint256 balanceBefore0 = token0.balanceOf(address(this));
        uint256 balanceBefore1 = token1.balanceOf(address(this));
        uint128 liquidityBefore = positionManager.getPositionLiquidity(tokenId);
        
        // Get position info from storage
        StoredPositionInfo memory storedInfo = positionInfo[tokenId];
        PoolKey memory poolKey = storedInfo.poolKey;
        
        // Get current price for liquidity calculation
        (uint160 sqrtPriceX96,) = currentState();
        
        // Calculate liquidity to add
        uint128 liquidityToAdd = LiquidityAmounts.getLiquidityForAmounts(
            sqrtPriceX96,
            TickMath.getSqrtPriceAtTick(storedInfo.tickLower),
            TickMath.getSqrtPriceAtTick(storedInfo.tickUpper),
            amount0Desired,
            amount1Desired
        );
        
        // Create actions and parameters for increase with built-in slippage protection
        bytes memory actions = abi.encodePacked(
            uint8(Actions.INCREASE_LIQUIDITY),
            uint8(Actions.SETTLE_PAIR)
        );
        
        bytes[] memory params = new bytes[](2);
        // Use amount0Max and amount1Max for built-in slippage protection
        params[0] = abi.encode(tokenId, liquidityToAdd, amount0Max, amount1Max, "");
        params[1] = abi.encode(poolKey.currency0, poolKey.currency1);
        
        // Execute through position manager
        bytes memory unlockData = abi.encode(actions, params);
        uint256 deadline = block.timestamp + DEADLINE_BUFFER;
        positionManager.modifyLiquidities(unlockData, deadline);
        
        // Calculate results
        uint128 liquidityAfter = positionManager.getPositionLiquidity(tokenId);
        liquidityAdded = liquidityAfter - liquidityBefore;
        
        uint256 balanceAfter0 = token0.balanceOf(address(this));
        uint256 balanceAfter1 = token1.balanceOf(address(this));
        
        amount0 = balanceBefore0 - balanceAfter0;
        amount1 = balanceBefore1 - balanceAfter1;
        
        // Refund excess to user
        _refundIfExcess(token0, msg.sender, amount0Max, amount0);
        _refundIfExcess(token1, msg.sender, amount1Max, amount1);
        
        // NEW FLOW: Return NFT to caller
        IERC721(address(positionManager)).transferFrom(address(this), msg.sender, tokenId);
        
        emit LiquidityIncreased(tokenId, liquidityAdded, amount0, amount1);
        return (liquidityAdded, amount0, amount1);
    }
    
    /**
     * @notice NEW FLOW: Decreases liquidity in an existing LP position with built-in slippage protection
     * Flow: Take NFT → collect fees (receiver: vault) → take portion for user → decrease liquidity (all to receiver/caller) → return NFT
     * @param tokenId Position token ID
     * @param liquidity Amount of liquidity to decrease
     * @param amount0Min Minimum amount of token0 to receive (slippage protection)
     * @param amount1Min Minimum amount of token1 to receive (slippage protection)
     */
    function decreaseLiquidity(
        uint256 tokenId,
        uint128 liquidity,
        uint256 amount0Min,
        uint256 amount1Min
    )
        public
        nonReentrant
        whenNotPaused
        returns (uint256 amount0, uint256 amount1)
    {
        // NEW FLOW: Take NFT from caller
        IERC721(address(positionManager)).transferFrom(msg.sender, address(this), tokenId);
        
        // STEP 1: Collect fees (receiver: vault)
        (
            uint256 userFeeAmount0,
            uint256 userFeeAmount1,
            uint256 treasuryFeeAmount0,
            uint256 treasuryFeeAmount1
        ) = _collectFeeLogic(tokenId);
        
        // STEP 2: Decrease actual liquidity
        uint256 balanceBeforeLiquidity0 = token0.balanceOf(address(this));
        uint256 balanceBeforeLiquidity1 = token1.balanceOf(address(this));
        
        // Get pool key from stored position info
        StoredPositionInfo memory storedInfo = positionInfo[tokenId];
        PoolKey memory poolKey = storedInfo.poolKey;
        
        // Create actions and parameters for liquidity decrease with built-in slippage protection
        bytes memory actions = abi.encodePacked(
            uint8(Actions.DECREASE_LIQUIDITY),
            uint8(Actions.TAKE_PAIR)
        );
        
        bytes[] memory params = new bytes[](2);
        // Use amount0Min and amount1Min for built-in slippage protection
        params[0] = abi.encode(tokenId, liquidity, amount0Min, amount1Min, "");
        params[1] = abi.encode(poolKey.currency0, poolKey.currency1, address(this));
        
        // Execute liquidity decrease
        bytes memory unlockData = abi.encode(actions, params);
        uint256 deadline = block.timestamp + DEADLINE_BUFFER;
        positionManager.modifyLiquidities(unlockData, deadline);
        
        // Calculate liquidity amounts received
        uint256 balanceAfterLiquidity0 = token0.balanceOf(address(this));
        uint256 balanceAfterLiquidity1 = token1.balanceOf(address(this));
        
        uint256 liquidityAmount0 = balanceAfterLiquidity0 - balanceBeforeLiquidity0;
        uint256 liquidityAmount1 = balanceAfterLiquidity1 - balanceBeforeLiquidity1;
        
        // NEW FLOW: Total amounts to return to caller (user fees + full liquidity - all to receiver/caller)
        amount0 = userFeeAmount0 + liquidityAmount0;
        amount1 = userFeeAmount1 + liquidityAmount1;
        
        // Transfer total amounts to caller
        if (amount0 > 0) {
            token0.safeTransfer(msg.sender, amount0);
        }
        if (amount1 > 0) {
            token1.safeTransfer(msg.sender, amount1);
        }
        
        // NEW FLOW: Return NFT to caller
        IERC721(address(positionManager)).transferFrom(address(this), msg.sender, tokenId);
        
        emit LiquidityDecreased(tokenId, liquidity, liquidityAmount0, liquidityAmount1);
        emit CollectFee(tokenId, treasuryFeeAmount0, treasuryFeeAmount1);
        
        return (amount0, amount1);
    }
    
    /**
     * @notice NEW FLOW: Collects fees from a position
     * Flow: Take NFT → collect fees (receiver: vault) → give user portion → return NFT
     */
    function collectFees(
        uint256 tokenId
    )
        external
        nonReentrant
        whenNotPaused
        returns (uint256 amount0, uint256 amount1)
    {
        // NEW FLOW: Take NFT from caller
        IERC721(address(positionManager)).transferFrom(msg.sender, address(this), tokenId);
        
        // Use internal fee collection logic
        (
            uint256 userFeeAmount0,
            uint256 userFeeAmount1,
            uint256 treasuryFeeAmount0,
            uint256 treasuryFeeAmount1
        ) = _collectFeeLogic(tokenId);
        
        // Transfer user portion to caller
        if (userFeeAmount0 > 0) {
            token0.safeTransfer(msg.sender, userFeeAmount0);
        }
        if (userFeeAmount1 > 0) {
            token1.safeTransfer(msg.sender, userFeeAmount1);
        }
        
        // NEW FLOW: Return NFT to caller
        IERC721(address(positionManager)).transferFrom(address(this), msg.sender, tokenId);
        
        emit CollectFee(tokenId, treasuryFeeAmount0, treasuryFeeAmount1);
        
        return (userFeeAmount0, userFeeAmount1);
    }
    
    /**
     * @notice NEW FLOW: Burns a liquidity position with built-in slippage protection
     * Flow: Take NFT → collect fees → give funds to user (NFT gets burned)
     * @param tokenId Position token ID
     * @param amount0Min Minimum amount of token0 to receive (slippage protection)
     * @param amount1Min Minimum amount of token1 to receive (slippage protection)
     */
    function burnLiquidity(
        uint256 tokenId,
        uint256 amount0Min,
        uint256 amount1Min
    )
        external
        nonReentrant
        whenNotPaused
        returns (uint256 amount0, uint256 amount1)
    {
        // NEW FLOW: Take NFT from caller
        IERC721(address(positionManager)).transferFrom(msg.sender, address(this), tokenId);
        
        // STEP 1: Collect fees
        (
            uint256 userFeeAmount0,
            uint256 userFeeAmount1,
            uint256 treasuryFeeAmount0,
            uint256 treasuryFeeAmount1
        ) = _collectFeeLogic(tokenId);
        
        // STEP 2: Burn position and collect liquidity
        uint256 balanceBeforeBurn0 = token0.balanceOf(address(this));
        uint256 balanceBeforeBurn1 = token1.balanceOf(address(this));
        
        // Get pool key from stored position info
        StoredPositionInfo memory storedInfo = positionInfo[tokenId];
        PoolKey memory poolKey = storedInfo.poolKey;
        
        // Create actions and parameters for burn with built-in slippage protection
        bytes memory actions = abi.encodePacked(
            uint8(Actions.BURN_POSITION),
            uint8(Actions.TAKE_PAIR)
        );
        
        bytes[] memory params = new bytes[](2);
        // Use amount0Min and amount1Min for built-in slippage protection
        params[0] = abi.encode(tokenId, amount0Min, amount1Min, "");
        params[1] = abi.encode(poolKey.currency0, poolKey.currency1, address(this));
        
        // Execute burn through position manager
        bytes memory unlockData = abi.encode(actions, params);
        uint256 deadline = block.timestamp + DEADLINE_BUFFER;
        positionManager.modifyLiquidities(unlockData, deadline);
        
        // Calculate amounts received from burn
        uint256 balanceAfterBurn0 = token0.balanceOf(address(this));
        uint256 balanceAfterBurn1 = token1.balanceOf(address(this));
        
        uint256 burnAmount0 = balanceAfterBurn0 - balanceBeforeBurn0;
        uint256 burnAmount1 = balanceAfterBurn1 - balanceBeforeBurn1;
        
        // NEW FLOW: Total amounts to give to user (user fees + full burn amount)
        amount0 = userFeeAmount0 + burnAmount0;
        amount1 = userFeeAmount1 + burnAmount1;
        
        // Give funds to user
        if (amount0 > 0) {
            token0.safeTransfer(msg.sender, amount0);
        }
        if (amount1 > 0) {
            token1.safeTransfer(msg.sender, amount1);
        }
        
        // Clean up position data (NFT is burned, no need to return)
        delete positionInfo[tokenId];
        
        emit Burned(tokenId, burnAmount0, burnAmount1);
        emit CollectFee(tokenId, treasuryFeeAmount0, treasuryFeeAmount1);
        
        return (amount0, amount1);
    }

    /**
     * @notice Setup Permit2 approvals for token transfers
     */
    function _setupPermit2Approvals(uint256 amount0, uint256 amount1) internal {
        // First approve Permit2 to spend our tokens
        token0.approve(address(permit2), amount0);
        token1.approve(address(permit2), amount1);
        
        // Then approve position manager through Permit2 with a reasonable expiration
        uint48 expiration = uint48(block.timestamp + 3600); // 1 hour expiration
        
        permit2.approve(
            address(token0),
            address(positionManager),
            uint160(amount0),
            expiration
        );
        permit2.approve(
            address(token1),
            address(positionManager),
            uint160(amount1),
            expiration
        );
    }
    
    /**
     * @notice Helper function to create mint parameters (following script pattern)
     */
    function _createMintParams(
        PoolKey memory poolKey,
        int24 tickLower,
        int24 tickUpper,
        uint256 liquidity,
        uint256 amount0Max,
        uint256 amount1Max,
        address recipient,
        bytes memory hookData
    ) internal pure returns (bytes memory, bytes[] memory) {
        // Create actions sequence: MINT_POSITION + SETTLE_PAIR
        bytes memory actions = abi.encodePacked(
            uint8(Actions.MINT_POSITION), 
            uint8(Actions.SETTLE_PAIR)
        );

        // Create parameters array
        bytes[] memory params = new bytes[](2);
        
        // Parameters for MINT_POSITION with proper slippage protection
        params[0] = abi.encode(
            poolKey, 
            tickLower, 
            tickUpper, 
            liquidity, 
            amount0Max,  // Built-in slippage protection
            amount1Max,  // Built-in slippage protection
            recipient, 
            hookData
        );
        
        // Parameters for SETTLE_PAIR
        params[1] = abi.encode(poolKey.currency0, poolKey.currency1);
        
        return (actions, params);
    }

    /**
     * @notice Internal function to collect fees from a position
     * @param tokenId The position token ID
     * @return userFeeAmount0 Amount of token0 fees for user (after treasury fee)
     * @return userFeeAmount1 Amount of token1 fees for user (after treasury fee)
     * @return treasuryFeeAmount0 Amount of token0 fees for treasury
     * @return treasuryFeeAmount1 Amount of token1 fees for treasury
     */
    function _collectFeeLogic(uint256 tokenId) 
        internal 
        returns (
            uint256 userFeeAmount0,
            uint256 userFeeAmount1,
            uint256 treasuryFeeAmount0,
            uint256 treasuryFeeAmount1
        ) 
    {
        // Store balances before fee collection
        uint256 balanceBefore0 = token0.balanceOf(address(this));
        uint256 balanceBefore1 = token1.balanceOf(address(this));
        
        // Get pool key from stored position info
        StoredPositionInfo memory storedInfo = positionInfo[tokenId];
        PoolKey memory poolKey = storedInfo.poolKey;
        
        // Create actions and parameters for fee collection (decrease with 0 liquidity)
        bytes memory actions = abi.encodePacked(
            uint8(Actions.DECREASE_LIQUIDITY),
            uint8(Actions.TAKE_PAIR)
        );
        
        bytes[] memory params = new bytes[](2);
        params[0] = abi.encode(tokenId, uint128(0), uint128(0), uint128(0), ""); // 0 liquidity = collect fees only
        params[1] = abi.encode(poolKey.currency0, poolKey.currency1, address(this));
        
        // Execute fee collection through position manager
        bytes memory unlockData = abi.encode(actions, params);
        uint256 deadline = block.timestamp + DEADLINE_BUFFER;
        positionManager.modifyLiquidities(unlockData, deadline);
        
        // Calculate total fee amounts collected
        uint256 balanceAfter0 = token0.balanceOf(address(this));
        uint256 balanceAfter1 = token1.balanceOf(address(this));
        
        uint256 totalFeeAmount0 = balanceAfter0 - balanceBefore0;
        uint256 totalFeeAmount1 = balanceAfter1 - balanceBefore1;
        
        // Calculate treasury fee portions
        treasuryFeeAmount0 = (totalFeeAmount0 * treasuryFeePercent) / PERCENTAGE_FACTOR;
        treasuryFeeAmount1 = (totalFeeAmount1 * treasuryFeePercent) / PERCENTAGE_FACTOR;
        
        // Calculate user fee portions
        userFeeAmount0 = totalFeeAmount0 - treasuryFeeAmount0;
        userFeeAmount1 = totalFeeAmount1 - treasuryFeeAmount1;
        
        // Send treasury portion
        if (treasuryFeeAmount0 > 0) {
            token0.safeTransfer(treasury, treasuryFeeAmount0);
        }
        if (treasuryFeeAmount1 > 0) {
            token1.safeTransfer(treasury, treasuryFeeAmount1);
        }
        
        return (userFeeAmount0, userFeeAmount1, treasuryFeeAmount0, treasuryFeeAmount1);
    }
}