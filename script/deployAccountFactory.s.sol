// SPDX-License-Identifier: MIT
pragma solidity ^0.8.18;

import "forge-std/Script.sol";
import "../src/SmartAccount/Modular4337Factory.sol";
import "../src/SmartAccount/Proxy.sol";
import "../src/SmartAccount/Modular4337Account.sol";
import "../src/ValidationModule/GlobalSessionPolicyModule.sol";

contract DeployScript is Script {
    function setUp() public {}

    function run() public {
        uint256 deployerPrivateKey = vm.envUint("PRIVATE_KEY_MAIN_DEPLOYER");
        address entryPoint = address(0x0000000071727De22E5E9d8BAf0edAc6f37da032);
        address owner = vm.addr(deployerPrivateKey); // replace with actual address

        vm.startBroadcast(deployerPrivateKey);

        // 1. Deploy factory
        // Modular4337Factory factory = new Modular4337Factory(entryPoint);

        // GlobalSessionPolicyModule globalSessionPolicyModule = new GlobalSessionPolicyModule();
        // console2.log("Global session module deployed:", address(globalSessionPolicyModule));
        // vm.stopBroadcast();

        GlobalSessionPolicyModule policyModule = GlobalSessionPolicyModule(
            payable(0xA4bEc9E644125F0cad2F862CfF188F2C42015CE8)
        );

        address [] memory spenders = new address[](11);
        address [] memory targets = new address[](55);
        bytes4[] memory selectors = new bytes4[](55);
        bytes4 selector0 = 0xc3aabfad;
        bytes4 selector1 = 0xc691b0a1;
        bytes4 selector2 = 0xc8176f6a;
        bytes4 selector3 = 0x51f3b4bd;
        bytes4 selector4 = 0xeca04d08;
        address agent = 0x20f33CE90A13a4b5E7697E3544c3083B8F8A51D4;
        spenders[0] = 0x17eeE2E171bFB385097A4C73dFa1014a7D43c758;
        spenders[1] = 0x4F98e70b808016AFDA97396368D834c832561055;
        spenders[2] = 0x31A08c845fb0C80DE0e41FEdf367c08297182bb7;
        spenders[3] = 0x8065454D9b3127e2702c26943edc6e691aD0083E;
        spenders[4] = 0xA5a475C625496B656d831c64c1938D1EFd09979e;
        spenders[5] = 0xae360FDE910Ac4d7A8c7E0A270E26461CBAa6A6D;
        spenders[6] = 0xB7C35dd3a5D19a50eCE005Ee2D19437399FE90d4;
        spenders[7] = 0xB90eEa2EcE2BD31a33177e9680904791C5A1D8A3;
        spenders[8] = 0xCBCbAc68D8Df298D4518D5C192115C77a772E093;
        spenders[9] = 0xDf37A13F5845D1885f8cA79f5d113659f1633185;
        spenders[10] = 0xF7aF7469B8a0c7cF5d631d4b3F1D4B223FB34Cbd;
        targets[0] = 0x17eeE2E171bFB385097A4C73dFa1014a7D43c758;
        targets[1] = 0x4F98e70b808016AFDA97396368D834c832561055;
        targets[2] = 0x31A08c845fb0C80DE0e41FEdf367c08297182bb7;
        targets[3] = 0x8065454D9b3127e2702c26943edc6e691aD0083E;
        targets[4] = 0xA5a475C625496B656d831c64c1938D1EFd09979e;
        targets[5] = 0xae360FDE910Ac4d7A8c7E0A270E26461CBAa6A6D;
        targets[6] = 0xB7C35dd3a5D19a50eCE005Ee2D19437399FE90d4;
        targets[7] = 0xB90eEa2EcE2BD31a33177e9680904791C5A1D8A3;
        targets[8] = 0xCBCbAc68D8Df298D4518D5C192115C77a772E093;
        targets[9] = 0xDf37A13F5845D1885f8cA79f5d113659f1633185;
        targets[10] = 0xF7aF7469B8a0c7cF5d631d4b3F1D4B223FB34Cbd;
        targets[11] = 0x17eeE2E171bFB385097A4C73dFa1014a7D43c758;
        targets[12] = 0x4F98e70b808016AFDA97396368D834c832561055;
        targets[13] = 0x31A08c845fb0C80DE0e41FEdf367c08297182bb7;
        targets[14] = 0x8065454D9b3127e2702c26943edc6e691aD0083E;
        targets[15] = 0xA5a475C625496B656d831c64c1938D1EFd09979e;
        targets[16] = 0xae360FDE910Ac4d7A8c7E0A270E26461CBAa6A6D;
        targets[17] = 0xB7C35dd3a5D19a50eCE005Ee2D19437399FE90d4;
        targets[18] = 0xB90eEa2EcE2BD31a33177e9680904791C5A1D8A3;
        targets[19] = 0xCBCbAc68D8Df298D4518D5C192115C77a772E093;
        targets[20] = 0xDf37A13F5845D1885f8cA79f5d113659f1633185;
        targets[21] = 0xF7aF7469B8a0c7cF5d631d4b3F1D4B223FB34Cbd;
        targets[22] = 0x17eeE2E171bFB385097A4C73dFa1014a7D43c758;
        targets[23] = 0x4F98e70b808016AFDA97396368D834c832561055;
        targets[24] = 0x31A08c845fb0C80DE0e41FEdf367c08297182bb7;
        targets[25] = 0x8065454D9b3127e2702c26943edc6e691aD0083E;
        targets[26] = 0xA5a475C625496B656d831c64c1938D1EFd09979e;
        targets[27] = 0xae360FDE910Ac4d7A8c7E0A270E26461CBAa6A6D;
        targets[28] = 0xB7C35dd3a5D19a50eCE005Ee2D19437399FE90d4;
        targets[29] = 0xB90eEa2EcE2BD31a33177e9680904791C5A1D8A3;
        targets[30] = 0xCBCbAc68D8Df298D4518D5C192115C77a772E093;
        targets[31] = 0xDf37A13F5845D1885f8cA79f5d113659f1633185;
        targets[32] = 0xF7aF7469B8a0c7cF5d631d4b3F1D4B223FB34Cbd;
        targets[33] = 0x17eeE2E171bFB385097A4C73dFa1014a7D43c758;
        targets[34] = 0x4F98e70b808016AFDA97396368D834c832561055;
        targets[35] = 0x31A08c845fb0C80DE0e41FEdf367c08297182bb7;
        targets[36] = 0x8065454D9b3127e2702c26943edc6e691aD0083E;
        targets[37] = 0xA5a475C625496B656d831c64c1938D1EFd09979e;
        targets[38] = 0xae360FDE910Ac4d7A8c7E0A270E26461CBAa6A6D;
        targets[39] = 0xB7C35dd3a5D19a50eCE005Ee2D19437399FE90d4;
        targets[40] = 0xB90eEa2EcE2BD31a33177e9680904791C5A1D8A3;
        targets[41] = 0xCBCbAc68D8Df298D4518D5C192115C77a772E093;
        targets[42] = 0xDf37A13F5845D1885f8cA79f5d113659f1633185;
        targets[43] = 0xF7aF7469B8a0c7cF5d631d4b3F1D4B223FB34Cbd;
        targets[44] = 0x17eeE2E171bFB385097A4C73dFa1014a7D43c758;
        targets[45] = 0x4F98e70b808016AFDA97396368D834c832561055;
        targets[46] = 0x31A08c845fb0C80DE0e41FEdf367c08297182bb7;
        targets[47] = 0x8065454D9b3127e2702c26943edc6e691aD0083E;
        targets[48] = 0xA5a475C625496B656d831c64c1938D1EFd09979e;
        targets[49] = 0xae360FDE910Ac4d7A8c7E0A270E26461CBAa6A6D;
        targets[50] = 0xB7C35dd3a5D19a50eCE005Ee2D19437399FE90d4;
        targets[51] = 0xB90eEa2EcE2BD31a33177e9680904791C5A1D8A3;
        targets[52] = 0xCBCbAc68D8Df298D4518D5C192115C77a772E093;
        targets[53] = 0xDf37A13F5845D1885f8cA79f5d113659f1633185;
        targets[54] = 0xF7aF7469B8a0c7cF5d631d4b3F1D4B223FB34Cbd;
        selectors[0] = selector0;
        selectors[1] = selector0;
        selectors[2] = selector0;
        selectors[3] = selector0;
        selectors[4] = selector0;
        selectors[5] = selector0;
        selectors[6] = selector0;
        selectors[7] = selector0;
        selectors[8] = selector0;
        selectors[9] = selector0;
        selectors[10] = selector0;
        selectors[11] = selector1;
        selectors[12] = selector1;
        selectors[13] = selector1;
        selectors[14] = selector1;
        selectors[15] = selector1;
        selectors[16] = selector1;
        selectors[17] = selector1;
        selectors[18] = selector1;
        selectors[19] = selector1;
        selectors[20] = selector1;
        selectors[21] = selector1;
        selectors[22] = selector2;
        selectors[23] = selector2;
        selectors[24] = selector2;
        selectors[25] = selector2;
        selectors[26] = selector2;
        selectors[27] = selector2;
        selectors[28] = selector2;
        selectors[29] = selector2;
        selectors[30] = selector2;
        selectors[31] = selector2;
        selectors[32] = selector2;
        selectors[33] = selector3;
        selectors[34] = selector3;
        selectors[35] = selector3;
        selectors[36] = selector3;
        selectors[37] = selector3;
        selectors[38] = selector3;
        selectors[39] = selector3;
        selectors[40] = selector3;
        selectors[41] = selector3;
        selectors[42] = selector3;
        selectors[43] = selector3;
        selectors[44] = selector4;
        selectors[45] = selector4;
        selectors[46] = selector4;
        selectors[47] = selector4;
        selectors[48] = selector4;
        selectors[49] = selector4;
        selectors[50] = selector4;
        selectors[51] = selector4;
        selectors[52] = selector4;
        selectors[53] = selector4;
        selectors[54] = selector4;
        policyModule.bulkUpdatePolices(agent, spenders, targets, selectors, true);

        // console.log("Logic      :", address(logic));
        // console.log("Proxy      :", address(proxy));
        // console.log("Factory    :", address(factory));
    }
}
