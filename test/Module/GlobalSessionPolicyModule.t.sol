// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import "forge-std/Test.sol";
import {Modular4337Account} from "../../src/SmartAccount/Modular4337Account.sol";
import {GlobalSessionPolicyModule} from "../../src/ValidationModule/GlobalSessionPolicyModule.sol";
import "../../src/SmartAccount/Modular4337Factory.sol";
import {PackedUserOperation} from "account-abstraction/interfaces/PackedUserOperation.sol";
import {IEntryPoint} from "account-abstraction/interfaces/IEntryPoint.sol";
import {IERC165} from "@openzeppelin/contracts/utils/introspection/IERC165.sol";
import {IERC1271} from "@openzeppelin/contracts/interfaces/IERC1271.sol";
import {IERC721Receiver} from "@openzeppelin/contracts/token/ERC721/IERC721Receiver.sol";
import {IERC1155Receiver} from "@openzeppelin/contracts/token/ERC1155/IERC1155Receiver.sol";
import "../../src/utils/Errors.sol";

contract GlobalSessionPolicyModuleTest is Test {
    Modular4337Account public account;
    GlobalSessionPolicyModule public module;
    IEntryPoint public entryPoint;

    uint256 ownerPK = 0xA11CE;
    address owner = vm.addr(ownerPK);

    uint256 agentPK = 0xB0B;
    address agent = vm.addr(agentPK);

    uint256 moduleOwnerPK = 0xC0DD;
    address moduleOwner = vm.addr(moduleOwnerPK);

    address target = 0x31A08c845fb0C80DE0e41FEdf367c08297182bb7;
    bytes4 selector = 0x095ea7b3; // approve
    address spender = 0x17eeE2E171bFB385097A4C73dFa1014a7D43c758;
    address factory = 0x272db07c4bF2d527a2F0E65E27649449bFDe36b4;
    string public mainnet_url = vm.rpcUrl("arbitrum");

    function setUp() public {
        vm.createSelectFork(mainnet_url);
        entryPoint = IEntryPoint(address(0x0000000071727De22E5E9d8BAf0edAc6f37da032));
        account = new Modular4337Account();
        account.initialize(owner, address(entryPoint));

        vm.startPrank(moduleOwner);
        module = new GlobalSessionPolicyModule();

        address [] memory agents = new address[](2);
        address [] memory spenders = new address[](55);
        address [] memory targets = new address[](55);
        bytes4[] memory selectors = new bytes4[](55);
        bytes4 selector0 = 0xc3aabfad;
        bytes4 selector1 = 0xc691b0a1;
        bytes4 selector2 = 0xc8176f6a;
        bytes4 selector3 = 0x51f3b4bd;
        bytes4 selector4 = 0xeca04d08;
        agents[0] = agent;
        agents[1] = owner; // For easy enumeration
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
        module.bulkUpdatePolices(agent, spenders, targets, selectors, true);
        vm.stopPrank();
    }

    function testOnInstallModuel() public {
        vm.prank(owner);
        account.installModule(address(module));
        // assertEq((module.agentPolicyCount(address(account))), 2);
        // assertEq((module.spenderPolicyCount(address(account))), 11);
        // assertEq((module.selectorPolicyCount(address(account))), 11);
        assertEq(module.agentPolicies(address(account)), agent);
    }

    function testOnUninstallClearsPolicies() public {
        vm.prank(owner);
        account.installModule(address(module));

        vm.prank(address(owner));
        account.removeModule(address(module));

        assertEq(module.agentPolicies(address(account)), address(0));
    }

    function testEmitTestViaSmartAccountAndModule() public {
        address[] memory agents = new address[](0);
        address[] memory spenders = new address[](0);
        address[] memory targets = new address[](1);
        bytes4[] memory selectors = new bytes4[](1);
        targets[0] = address(this);
        selectors[0] = this.emitTest.selector;
        vm.prank(moduleOwner);
        module.bulkUpdatePolices(agent, spenders, targets, selectors, true);

        // Build calldata for emitTest()
        bytes memory callData = abi.encodeWithSelector(this.emitTest.selector);

        // Fund smart account
        vm.deal(address(account), 1 ether);

        // Construct userOp
        PackedUserOperation memory op;
        op.sender = address(account);
        op.nonce = 0;
        op.initCode = "";
        op.callData = abi.encodeWithSelector(
            Modular4337Account.execute.selector,
            address(this),
            0,
            callData
        );
        op.accountGasLimits = packAccountGasLimits(150_000, 150_000);
        op.preVerificationGas = 50_000;
        op.gasFees = packGasFees(1 gwei, 1 gwei);
        op.paymasterAndData = "";

        // Sign op.callData using the owner key
        bytes32 userOpHash = entryPoint.getUserOpHash(op);
        (uint8 v, bytes32 r, bytes32 s) = vm.sign(agentPK, userOpHash);
        op.signature = abi.encodePacked(r, s, v);

        // Execute via EntryPoint
        PackedUserOperation[] memory ops = new PackedUserOperation[](1);
        ops[0] = op;
        address payable beneficiary = payable(address(0xBEEF));

        vm.prank(address(owner));
        account.installModule(address(module));
        entryPoint.handleOps(ops, beneficiary);
        assertTrue(checkNo > 0, "emitTest was not called");
    }

    function testBulkUpdateAgentPolicies() public {
        // Prepare test data
        Modular4337Factory modularFactory = Modular4337Factory(factory);
        address[] memory accounts = new address[](3);
        accounts[0] = modularFactory.deployAccount(owner, keccak256("salt1"));
        accounts[1] = modularFactory.deployAccount(owner, keccak256("salt2"));
        accounts[2] = modularFactory.deployAccount(owner, keccak256("salt3"));

        address newAgent = address(0xBEEF);

        // Set allowed agent
        vm.prank(moduleOwner);
        module.bulkUpdatePolices(address(0xBEFF), new address[](0) , new address[](0) , new bytes4[](0) , true);

        for (uint256 i = 0; i < accounts.length; i++) {
            // Initialize agent policy for each account
            vm.prank(owner);
            Modular4337Account(payable(accounts[i])).installModule(address(module)); // Reset to default
        }

        // Set allowed agent
        vm.prank(moduleOwner);
        module.bulkUpdatePolices(newAgent, new address[](0) , new address[](0) , new bytes4[](0) , true);

        // Call the function to test
        vm.prank(moduleOwner);
        module.bulkUpdateAgentPolicies(accounts);

        // Verify each account was updated
        for (uint256 i = 0; i < accounts.length; i++) {
            assertEq(module.agentPolicies(accounts[i]), newAgent);
        }
    }

    function testselectorNotAllowedViaSmartAccountAndModule() public {
        // Build calldata for emitTest()
        bytes memory callData = abi.encodeWithSelector(this.emitTest.selector);

        // Fund smart account
        vm.deal(address(account), 1 ether);

        // Construct userOp
        PackedUserOperation memory op;
        op.sender = address(account);
        op.nonce = 0;
        op.initCode = "";
        op.callData = abi.encodeWithSelector(
            Modular4337Account.execute.selector,
            address(this),
            0,
            callData
        );
        op.accountGasLimits = packAccountGasLimits(150_000, 150_000);
        op.preVerificationGas = 50_000;
        op.gasFees = packGasFees(1 gwei, 1 gwei);
        op.paymasterAndData = "";

        // Sign op.callData using the owner key
        bytes32 userOpHash = entryPoint.getUserOpHash(op);
        (uint8 v, bytes32 r, bytes32 s) = vm.sign(agentPK, userOpHash);
        op.signature = abi.encodePacked(r, s, v);

        // Execute via EntryPoint
        PackedUserOperation[] memory ops = new PackedUserOperation[](1);
        ops[0] = op;
        address payable beneficiary = payable(address(0xBEEF));

        vm.prank(address(owner));
        account.installModule(address(module));

        // Expect revert due to selector not allowed
        vm.expectEmit(true, true, true, true);
        emit IEntryPoint.UserOperationRevertReason(
            userOpHash,
            address(account),
            0,
            abi.encodeWithSelector(
                SelectorNotAllowed.selector,
                this.emitTest.selector,
                address(this)
            )
        );
        entryPoint.handleOps(ops, beneficiary);
    }

    function packAccountGasLimits(uint256 callGasLimit, uint256 verificationGasLimit) internal pure returns (bytes32) {
        return bytes32((uint256(verificationGasLimit) << 128) | uint256(callGasLimit));
    }

    function packGasFees(uint256 maxFeePerGas, uint256 maxPriorityFeePerGas) internal pure returns (bytes32) {
        return bytes32((uint256(maxFeePerGas) << 128) | uint256(maxPriorityFeePerGas));
    }

    uint256 checkNo;
    function emitTest() public {
        checkNo++;
    }
}
