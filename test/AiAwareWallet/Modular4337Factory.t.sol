// SPDX-License-Identifier: MIT
pragma solidity ^0.8.18;

import "forge-std/Test.sol";
import "../../src/SmartAccount/Modular4337Factory.sol";
import {Ownable} from "@openzeppelin/contracts/access/Ownable.sol";

contract Modular4337FactoryTest is Test {
    address owner = address(0xBEEF);
    address nonOwner = address(0xDEAD);
    address vault = address(0xC0FFEE);

    Modular4337Factory public factory;
    IEntryPoint public entryPoint;

    function setUp() public {
        entryPoint = IEntryPoint(makeAddr("EntryPoint"));
        vm.prank(owner);
        factory = new Modular4337Factory(address(entryPoint));
    }

    function testDeployAndPredictMatch() public {
        bytes32 salt = keccak256("salt1");
        address predicted = factory.computeAccountAddress(owner, salt);

        vm.prank(owner);
        address deployed = factory.deployAccount(owner, salt);
        assertEq(predicted, deployed);
    }

    function testUserNonceIncrements() public {
        assertEq(factory.userNonce(owner), 0);

        vm.prank(owner);
        factory.deployAccount(owner, keccak256("one"));
        assertEq(factory.userNonce(owner), 1);

        vm.prank(owner);
        factory.deployAccount(owner, keccak256("two"));
        assertEq(factory.userNonce(owner), 2);
    }

    function testMaxWalletsPerUserLimit() public {
        vm.prank(owner);
        factory.setMaxWalletsPerUser(2);

        vm.prank(owner);
        factory.deployAccount(owner, keccak256("1"));
        vm.prank(owner);
        factory.deployAccount(owner, keccak256("2"));

        vm.expectRevert("Max wallets reached");
        vm.prank(owner);
        factory.deployAccount(owner, keccak256("3"));
    }

    function testSetMaxWalletsOnlyOwner() public {
        bytes memory expected = abi.encodeWithSelector(
            Ownable.OwnableUnauthorizedAccount.selector,
            nonOwner
        );

        vm.startPrank(nonOwner);
        vm.expectRevert(expected);
        factory.setMaxWalletsPerUser(10);
    }

    function testAddAndRemoveVault() public {
        vm.prank(owner);
        factory.addVault(vault);
        assertTrue(factory.vaults(vault));

        vm.prank(owner);
        factory.removeVault(vault);
        assertFalse(factory.vaults(vault));
    }

    function testVaultAccessOnlyOwner() public {
        bytes memory expected = abi.encodeWithSelector(
            Ownable.OwnableUnauthorizedAccount.selector,
            nonOwner
        );

        vm.startPrank(nonOwner);
        vm.expectRevert(expected);
        factory.addVault(vault);
    }

    function testLatestWallet() public {
        vm.prank(owner);
        factory.deployAccount(owner, keccak256("A"));
        vm.prank(owner);
        address second = factory.deployAccount(owner, keccak256("B"));
        assertEq(factory.getLatestWallet(owner), second);
    }

    function testEmptyWalletsView() public {
        assertEq(factory.getUserWallets(nonOwner).length, 0);
        assertEq(factory.getLatestWallet(nonOwner), address(0));
    }
}
