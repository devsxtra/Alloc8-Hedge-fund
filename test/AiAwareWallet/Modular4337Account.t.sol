// SPDX-License-Identifier: MIT
pragma solidity ^0.8.18;

import "forge-std/Test.sol";
import "../../src/SmartAccount/Modular4337Account.sol";
import {PackedUserOperation} from "account-abstraction/interfaces/PackedUserOperation.sol";
import {IEntryPoint} from "account-abstraction/interfaces/IEntryPoint.sol";
import {GlobalSessionPolicyModule} from "../../src/ValidationModule/GlobalSessionPolicyModule.sol";
import "forge-std/console2.sol";

contract Modular4337AccountTest is Test {
    Modular4337Account public account;
    IEntryPoint public entryPoint;

    address public constant ENTRY_POINT_ADDR = 0x0000000071727De22E5E9d8BAf0edAc6f37da032;
    uint256 ownerPrivateKey = 0xA11CE; // just an example
    address owner = vm.addr(ownerPrivateKey);
    address public target = address(0xC0DE);
    string public mainnet_url = vm.rpcUrl("arbitrum");

    function setUp() public {
        // fork Arbitrum
        vm.createSelectFork(mainnet_url);
        entryPoint = IEntryPoint(ENTRY_POINT_ADDR);

        // deploy and initialize wallet
        account = new Modular4337Account();
        account.initialize(owner, address(entryPoint));
    }

    function testCannotReinitialize() public {
        vm.expectRevert("Already initialized");
        account.initialize(owner, address(entryPoint));
    }

    function testExecuteByOwner() public {
        vm.prank(owner);
        account.execute(address(this), 0, abi.encodeWithSelector(this.emitTest.selector));
    }

    function testExecuteBatchByOwner() public {
        address[] memory targets = new address[](2);
        bytes[] memory calls = new bytes[](2);

        targets[0] = address(this);
        targets[1] = address(this);
        calls[0] = abi.encodeWithSelector(this.emitTest.selector);
        calls[1] = abi.encodeWithSelector(this.emitTest.selector);

        vm.prank(owner);
        account.executeBatch(targets, calls);
    }

    function testExecuteRevertsForUnauthorized() public {
        vm.expectRevert("Unauthorized");
        account.execute(address(this), 0, abi.encodeWithSelector(this.emitTest.selector));
    }

    function testInstallAndRemoveModule() public {
        GlobalSessionPolicyModule module = new GlobalSessionPolicyModule();
        vm.prank(owner);
        account.installModule(address(module));
        assertTrue(account.modules(address(module)));

        vm.prank(owner);
        account.removeModule(address(module));
        assertFalse(account.modules(address(module)));
    }

    function testDepositToEntryPoint() public {
        vm.deal(owner, 1 ether);
        vm.prank(owner);
        account.depositToEntryPoint{value: 0.5 ether}();

        uint256 balance = entryPoint.balanceOf(address(account));
        assertEq(balance, 0.5 ether, "Deposit not reflected");
    }

    function testGetEntryPointDepositFromFork() public {
        vm.deal(owner, 1 ether);
        vm.prank(owner);
        account.depositToEntryPoint{value: 0.25 ether}();

        uint256 deposit = account.getEntryPointDeposit();
        assertEq(deposit, 0.25 ether);
    }

    function testValidateUserOpPacked() public {
        vm.deal(owner, 1 ether);
        vm.prank(owner);
        account.depositToEntryPoint{value: 0.5 ether}();

        PackedUserOperation memory op;

        op.sender = address(account);
        op.nonce = 0;
        op.initCode = "";
        op.callData = "";
        op.accountGasLimits = packAccountGasLimits(100_000, 100_000);
        op.preVerificationGas = 21_000;
        op.gasFees = packGasFees(1 gwei, 1 gwei);
        op.paymasterAndData = "";

        bytes32 userOpHash = getPackedUserOpHash(op);

        (uint8 v, bytes32 r, bytes32 s) = vm.sign(ownerPrivateKey, userOpHash);
        op.signature = abi.encodePacked(r, s, v);

        vm.prank(address(entryPoint));
        uint256 result = account.validateUserOp(op, userOpHash, 0);

        assertEq(result, 0, "PackedUserOperation should validate");
    }

    function packAccountGasLimits(uint256 callGasLimit, uint256 verificationGasLimit) internal pure returns (bytes32) {
        return bytes32((uint256(verificationGasLimit) << 128) | uint256(callGasLimit));
    }

    function packGasFees(uint256 maxFeePerGas, uint256 maxPriorityFeePerGas) internal pure returns (bytes32) {
        return bytes32((uint256(maxFeePerGas) << 128) | uint256(maxPriorityFeePerGas));
    }

    function getPackedUserOpHash(PackedUserOperation memory op) internal view returns (bytes32) {
        (uint256 callGasLimit, uint256 verificationGasLimit) = unpackAccountGasLimits(op.accountGasLimits);
        (uint256 maxFeePerGas, uint256 maxPriorityFeePerGas) = unpackGasFees(op.gasFees);

        bytes32 userOpHash = keccak256(abi.encode(
            keccak256(abi.encode(
                op.sender,
                op.nonce,
                keccak256(op.initCode),
                keccak256(op.callData),
                callGasLimit,
                verificationGasLimit,
                op.preVerificationGas,
                maxFeePerGas,
                maxPriorityFeePerGas,
                keccak256(op.paymasterAndData)
            )),
            address(entryPoint),
            block.chainid
        ));

        return userOpHash;
    }

    function unpackAccountGasLimits(bytes32 packed) internal pure returns (uint256 callGasLimit, uint256 verificationGasLimit) {
        callGasLimit = uint256(uint128(uint256(packed)));
        verificationGasLimit = uint256(uint128(uint256(packed >> 128)));
    }

    function unpackGasFees(bytes32 packed) internal pure returns (uint256 maxFeePerGas, uint256 maxPriorityFeePerGas) {
        maxPriorityFeePerGas = uint256(uint128(uint256(packed)));
        maxFeePerGas = uint256(uint128(uint256(packed >> 128)));
    }

    function testIncrementNonce() public {
        assertEq(account.nonce(), 0);

        vm.deal(owner, 1 ether);
        vm.prank(owner);
        account.depositToEntryPoint{value: 1 ether}();

        PackedUserOperation memory op;
        op.sender = address(account);
        op.nonce = 0;
        op.initCode = "";
        op.callData = "";
        op.accountGasLimits = packAccountGasLimits(100_000, 100_000);
        op.preVerificationGas = 21_000;
        op.gasFees = packGasFees(1 gwei, 1 gwei);
        op.paymasterAndData = "";

        bytes32 userOpHash = getPackedUserOpHash(op);
        (uint8 v, bytes32 r, bytes32 s) = vm.sign(ownerPrivateKey, userOpHash);
        op.signature = abi.encodePacked(r, s, v);

        vm.prank(address(entryPoint));
        account.validateUserOp(op, userOpHash, 0);

        assertEq(account.nonce(), 1);
    }

    function testRejectWrongNonce() public {
        PackedUserOperation memory op;

        op.sender = address(account);
        op.nonce = 999; // incorrect nonce
        op.initCode = "";
        op.callData = "";
        op.accountGasLimits = packAccountGasLimits(100_000, 100_000);
        op.preVerificationGas = 21_000;
        op.gasFees = packGasFees(1 gwei, 1 gwei);
        op.paymasterAndData = "";

        bytes32 userOpHash = getPackedUserOpHash(op);
        (uint8 v, bytes32 r, bytes32 s) = vm.sign(ownerPrivateKey, userOpHash);
        op.signature = abi.encodePacked(r, s, v);

        vm.expectRevert("Invalid nonce");
        vm.prank(address(entryPoint));
        account.validateUserOp(op, userOpHash, 0);
    }

    function testRejectsDummySignatureGracefully() public {
        PackedUserOperation memory op;

        op.sender = address(account);
        op.nonce = 0;
        op.initCode = "";
        op.callData = "";
        op.accountGasLimits = packAccountGasLimits(100_000, 100_000);
        op.preVerificationGas = 21_000;
        op.gasFees = packGasFees(1 gwei, 1 gwei);
        op.paymasterAndData = "";

        // dummy sig: r=0, s=0, v=27
        op.signature = hex"000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000000001b";

        bytes32 userOpHash = getPackedUserOpHash(op);

        vm.prank(address(entryPoint));
        uint256 result = account.validateUserOp(op, userOpHash, 0);

        assertEq(result, 1, "Dummy signature should fail with SIG_VALIDATION_FAILED");
    }

    function testMalformedSignatureReverts() public {
        PackedUserOperation memory op;

        op.sender = address(account);
        op.nonce = 0;
        op.initCode = "";
        op.callData = "";
        op.accountGasLimits = packAccountGasLimits(100_000, 100_000);
        op.preVerificationGas = 21_000;
        op.gasFees = packGasFees(1 gwei, 1 gwei);
        op.paymasterAndData = "";

        op.signature = hex"deadbeef"; // too short

        bytes32 userOpHash = getPackedUserOpHash(op);

        vm.expectRevert("Invalid sig");
        vm.prank(address(entryPoint));
        account.validateUserOp(op, userOpHash, 0);
    }

    function testWithUnrelatedSignatureSHouldFail() public {
        uint256 ownerPrivateKey2 = 0xBEEFBEEF;

        PackedUserOperation memory op;
        op.sender = address(account);
        op.nonce = 0;
        op.initCode = "";
        op.callData = "";
        op.accountGasLimits = packAccountGasLimits(100_000, 100_000);
        op.preVerificationGas = 21_000;
        op.gasFees = packGasFees(1 gwei, 1 gwei);
        op.paymasterAndData = "";

        bytes32 userOpHash = getPackedUserOpHash(op);
        (uint8 v, bytes32 r, bytes32 s) = vm.sign(ownerPrivateKey2, userOpHash);
        op.signature = abi.encodePacked(r, s, v);

        vm.prank(address(entryPoint));
        uint256 result = account.validateUserOp(op, userOpHash, 0);

        assertEq(result, 1, "Signature from unrelated signer must fail");
    }

    function testRejectsUserOpFromZeroAddress() public {
        PackedUserOperation memory op;
        op.sender = address(0); // invalid sender
        op.nonce = 0;
        op.initCode = "";
        op.callData = "";
        op.accountGasLimits = packAccountGasLimits(100_000, 100_000);
        op.preVerificationGas = 21_000;
        op.gasFees = packGasFees(1 gwei, 1 gwei);
        op.paymasterAndData = "";
        op.signature = hex"deadbeef";

        bytes32 userOpHash = getPackedUserOpHash(op);

        // The EntryPoint should catch this earlier, but if it reaches us:
        vm.expectRevert(); // no specific reason, depends on contract behavior
        vm.prank(address(entryPoint));
        account.validateUserOp(op, userOpHash, 0);
    }

    function testSimulateValidationWithDummySignature() public {
        // Prepare a dummy op
        PackedUserOperation memory op;
        op.sender = address(account);
        op.nonce = 0;
        op.signature = account.getDummySignature();

        // Direct validation: no EntryPoint needed
        uint256 result = account.validateUserOp(op, keccak256("dummy"), 0);

        assertEq(result, 1, "Dummy signature should return SIG_VALIDATION_FAILED");
    }

    function testEmitTestViaSmartAccount() public {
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
        op.accountGasLimits = packAccountGasLimits(100_000, 100_000);
        op.preVerificationGas = 21_000;
        op.gasFees = packGasFees(1 gwei, 1 gwei);
        op.paymasterAndData = "";

        // Sign op.callData using the owner key
        bytes32 userOpHash = entryPoint.getUserOpHash(op);
        (uint8 v, bytes32 r, bytes32 s) = vm.sign(ownerPrivateKey, userOpHash);
        op.signature = abi.encodePacked(r, s, v);

        // Execute via EntryPoint
        PackedUserOperation[] memory ops = new PackedUserOperation[](1);
        ops[0] = op;
        address payable beneficiary = payable(address(0xBEEF));

        vm.expectEmit(true, false, false, true);
        emit TestEmitted();

        entryPoint.handleOps(ops, beneficiary);
    }

    event TestEmitted();
    function emitTest() public {
        emit TestEmitted();
    }
}
