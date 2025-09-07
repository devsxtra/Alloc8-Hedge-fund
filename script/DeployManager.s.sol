// SPDX-License-Identifier: MIT
pragma solidity 0.8.20;

import "forge-std/Script.sol";
import "../src/PositionManager/CamelotPositionManager.sol";

import "../src/interfaces/Externals/ICamelotNonfungiblePositionManager.sol";
import "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import "@openzeppelin/contracts/token/ERC20/extensions/ERC20Burnable.sol";

interface ICamelotV3Pool {
    function initialize(uint160 sqrtPriceX96) external;
}

interface ICamelotV3Factory {
    function createPool(
        address tokenA,
        address tokenB
    ) external returns (address pool);
}

// Mock ETH token with 18 decimals
contract MockETH is ERC20, ERC20Burnable {
    constructor() ERC20("ETH", "mETH") {
        _mint(msg.sender, 1000000 * 10 ** 18); // Mint 1,000,000 ETH
    }
}

// Mock USDC token with 6 decimals
contract MockUSDC is ERC20, ERC20Burnable {
    constructor() ERC20("USDC", "mUSDC") {
        _mint(msg.sender, 1000000000 * 10 ** 6); // Mint 1,000,000,000 USDC
    }

    // Override decimals to use 6 instead of default 18
    function decimals() public pure override returns (uint8) {
        return 6;
    }
}

contract DeployManager is Script {
    // Camelot Factory address on Arbitrum Sepolia (replace with actual address)

    //Deploy Mock Tokens
    address eth = 0x5cF4c08e956CB0315Bb377715cc8a5d698615679;
    address usdc = 0x2E7B1368B066FD185537e7a9c46759B7bcD7A586;
    address pool = 0x446ccbc41629f1D6Ba3b73957CA566bD7040725f;
    address positionmanager = 0x79EA6cB3889fe1FC7490A1C69C7861761d882D4A;
    address vault = 0xaA8E924A1d63D4E8af25f71d493Fa3533201F707;
    address treasury = address(777);
    address camelotFactory = 0xaA37Bea711D585478E1c04b04707cCb0f10D762a; 

    function run() external {
        uint256 deployerPrivateKey = vm.envUint("PRIVATE_KEY");
        vm.startBroadcast(deployerPrivateKey);

        // 1. Deploy mock tokens
        MockETH mockEth =  MockETH(0x5cF4c08e956CB0315Bb377715cc8a5d698615679);
         MockUSDC mockUsdc =  MockUSDC(0x2E7B1368B066FD185537e7a9c46759B7bcD7A586);

        // console.log("Mock ETH deployed at: ", address(mockEth));
        // console.log("Mock USDC deployed at: ", address(mockUsdc));

        // 2. Create pool using Camelot factory
        // Use fee tier 3000 (0.3%) - adjust if Camelot uses different fee tiers
        // address pool = ICamelotV3Factory(camelotFactory).createPool(
        //     address(0x5cF4c08e956CB0315Bb377715cc8a5d698615679), // token0 (sorted by address)
        //     address(0x2E7B1368B066FD185537e7a9c46759B7bcD7A586)// token1
        // );

        // console.log("Pool created at: ", pool);

        // // 3. Initialize the pool with a price of 1 ETH = 2000 USDC
        // // Calculate sqrtPriceX96 for 1 ETH = 2000 USDC
        // // Note: Formula is sqrt(price) * 2^96 where price is token1/token0
        // // For 2000 USDC per ETH, and considering decimal differences (6 vs 18):
        // // price = 2000 * 10^18 / 10^6 = 2000 * 10^12
        // // This value represents sqrtPriceX96 ≈ sqrt(2000 * 10^12) * 2^96
        //   uint160 sqrtPriceX96 = 3045184821165855484320904; // Calculated value for 1 ETH = 2000 USDC

        // ICamelotV3Pool(pool).initialize(sqrtPriceX96);
        // console.log("Pool initialized with sqrtPriceX96: ", sqrtPriceX96);

        // // 4. Deploy the Position Manager (if not already deployed)
        // address positionManager; // replace with actual position manager if already deployed


    

        // // 5. Approve tokens to Position Manager for liquidity minting
        // mockEth.approve(positionmanager, type(uint256).max);
        // mockUsdc.approve(positionmanager, type(uint256).max);
      
        // console.log("Tokens approved to vault");

        // 6. Mint a position
       // Using full range for simplicity, can be adjusted based on Camelot's specifics
        // ICamelotNonfungiblePositionManager.MintParams
        //     memory params = ICamelotNonfungiblePositionManager.MintParams({
        //         token0: address(mockUsdc),
        //         token1: address(mockEth),
        //         tickLower: -887220, // Approximate min tick for full range
        //         tickUpper: 887220, // Approximate max tick for full range
        //         amount0Desired:2000 * 10 ** 6, // 1 ETH
        //         amount1Desired:  1 ether,// 2000 USDC
        //         amount0Min: 0,
        //         amount1Min: 0,
        //         recipient: msg.sender,
        //         deadline: block.timestamp + 3600
        //     });

                // token0: token0,
                // token1: token1,
                // tickLower: lowerTick,
                // tickUpper: upperTick,
                // amount0Desired: amount0Desired,
                // amount1Desired: amount1Desired,
                // amount0Min: 0,
                // amount1Min: 0,
                // recipient: address(msg.sender),
                // deadline: block.timestamp + 3600 // 1 hour deadline

        
        
        //  ICamelotNonfungiblePositionManager(positionmanager).mint(params);

        // console.log("Position Minted - TokenID: ", tokenId);
        // console.log("Liquidity: ", liquidity);
        // console.log("USDC used: ", amount0);
        // console.log("ETH used: ", amount1);

        // // 7. Deploy CamelotPositionManager (vault) if needed
        // address treasury = address(777); // Example treasury address

        // CamelotPositionManager vault = new CamelotPositionManager(
        //     positionmanager,
        //     treasury,
        //     1000, // 10% treasury fee
        //     address(mockUsdc),
        //     address(mockEth),
        //     0, // minAmount0
        //     0, // minAmount1
        //     type(uint256).max, // maxAmount0
        //     type(uint256).max // maxAmount1
        // );


         // // 5. Approve tokens to Position Manager for liquidity minting
        mockEth.approve(vault, type(uint256).max);
        mockUsdc.approve(vault, type(uint256).max);

        // console.log("CamelotPositionManager deployed at: ", address(vault));

        // // 8. Approve tokens to vault and mint liquidity through vault
        // mockEth.approve(address(vault), type(uint256).max);
        // mockUsdc.approve(address(vault), type(uint256).max);

        // vault.mintLiquidity(2000 * 10 ** 6, 1 ether, -887220, 887220);
        // console.log("Liquidity minted through vault");

        vm.stopBroadcast();
    }
}
