/// @dev Hash constant representing the ADMIN role
bytes32 constant ADMIN_ROLE = keccak256("ADMIN_ROLE");

/// @dev Minimum allowed tick value in the pool
int56 constant MIN_TICK = -887272;

/// @dev Maximum allowed tick value in the pool
int56 constant MAX_TICK = 887272;

/// @dev Maximum allowed treasury fee percentage
uint256 constant MAX_TREASURY_FEE_PERCENT = 3000; // 20%

/// @dev percentage with two decimals
uint256 constant PERCENTAGE_FACTOR = 10000;

/// @dev deadline buffer for transactions
uint256 constant DEADLINE_BUFFER = 5 minutes;

uint32 constant UNSTAKE_DELAY = 86400; // 10%
