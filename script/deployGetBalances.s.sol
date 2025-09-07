// // SPDX-License-Identifier: MIT
// pragma solidity ^0.8.20;

// import "forge-std/Script.sol";
// // import "../src/Extras/GetBalances.sol";

// contract DeployGetBalances is Script {

//         // Major token addresses on Arbitrum One mainnet
//     address public constant WETH = 0x82aF49447D8a07e3bd95BD0d56f35241523fBab1;
//     address public constant USDC = 0xaf88d065e77c8cC2239327C5EDb3A432268e5831; // Native USDC
//     address public constant USDC_E = 0xFF970A61A04b1cA14834A43f5dE4533eBDDB5CC8; // Bridged USDC
//     address public constant USDT = 0xFd086bC7CD5C481DCC9C85ebE478A1C0b69FCbb9;
//     address public constant WBTC = 0x2f2a2543B76A4166549F7aaB2e75Bef0aefC5B0f;
//     address public constant DAI = 0xDA10009cBd5D07dd0CeCc66161FC93D7c9000da1;
//     address public constant LINK = 0xf97f4df75117a78c1A5a0DBb814Af92458539FB4;
//     address public constant ARB = 0x912CE59144191C1204E64559FE8253a0e49E6548;
//     address public constant GMX = 0xfc5A1A6EB076a2C7aD06eD22C90d7E710E35ad0a;
//     address public constant UNI = 0xFa7F8980b0f1E64A2062791cc3b0871572f1F7f0;
//     address public constant SOL = 0x9B8Df6E244526ab5F6e6400d331DB28C8fdDdb55;

//     function run() external {
//         // Get the deployer's private key from environment
//         uint256 deployerPrivateKey = vm.envUint("PRIVATE_KEY_MAIN_DEPLOYER");

//         // Start broadcasting transactions
//         vm.startBroadcast(deployerPrivateKey);

//         // Create initial token list with major Arbitrum tokens
//         address[] memory initialTokens = new address[](11);
//         initialTokens[0] = WETH;
//         initialTokens[1] = USDC;
//         initialTokens[2] = USDC_E;
//         initialTokens[3] = USDT;
//         initialTokens[4] = WBTC;
//         initialTokens[5] = DAI;
//         initialTokens[6] = LINK;
//         initialTokens[7] = ARB;
//         initialTokens[8] = GMX;
//         initialTokens[9] = UNI;
//         initialTokens[9] = SOL;

//         // Deploy the GetBalances contract
//         GetBalances getBalances = new GetBalances(initialTokens);

//         // Stop broadcasting
//         vm.stopBroadcast();

//         // Log deployment information
//         console.log("=== GetBalances Contract Deployed ===");
//         console.log("Contract Address:", address(getBalances));
//         console.log("Owner:", getBalances.owner());
//         console.log("Initial Tokens Tracked:", getBalances.getTrackedTokens().length);
        
//         console.log("\n=== Tracked Tokens ===");
//         address[] memory trackedTokens = getBalances.getTrackedTokens();
//         string[] memory symbols = new string[](11);
//         symbols[0] = "WETH";
//         symbols[1] = "USDC";
//         symbols[2] = "USDC.e";
//         symbols[3] = "USDT";
//         symbols[4] = "WBTC";
//         symbols[5] = "DAI";
//         symbols[6] = "LINK";
//         symbols[7] = "ARB";
//         symbols[8] = "GMX";
//         symbols[9] = "UNI";
//         symbols[10] = "SOL";
        
//         for (uint i = 0; i < trackedTokens.length; i++) {
//             console.log("%s: %s", symbols[i], trackedTokens[i]);
//         }

//         // Verify deployment by calling a view function
//         console.log("\n=== Deployment Verification ===");
//         console.log("Contract successfully deployed and initialized!");
//         console.log("You can now call getBalances(address) to get token balances");
    
//     }
// }
