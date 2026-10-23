// SPDX-FileCopyrightText: 2026 Lido <info@lido.fi>
// SPDX-License-Identifier: GPL-3.0
pragma solidity 0.8.37;

import {IAccessControl} from "@openzeppelin/contracts/access/IAccessControl.sol";
import {ERC20Mock} from "@openzeppelin/contracts/mocks/token/ERC20Mock.sol";
import {ReentrancyGuardTransient} from "@openzeppelin/contracts/utils/ReentrancyGuardTransient.sol";
import {Test} from "forge-std/Test.sol";

import {AssetRecoverer} from "src/common/AssetRecoverer.sol";
import {AssetRecovererHarness} from "test/harnesses/AssetRecovererHarness.sol";
import {ReenteringERC20Mock} from "test/mocks/ReenteringERC20Mock.sol";

contract AssetRecovererTest is Test {
    bytes32 internal constant RECOVER_ASSETS_ROLE = keccak256("RECOVER_ASSETS_ROLE");
    uint256 internal constant TOKEN_AMOUNT = 123 ether;
    uint256 internal constant PARTIAL_TOKEN_AMOUNT = 23 ether;
    uint256 internal constant ETHER_AMOUNT = 4.5 ether;

    address internal treasury = makeAddr("treasury");
    address internal recoverer = makeAddr("recoverer");
    address internal secondRecoverer = makeAddr("secondRecoverer");
    address internal stranger = makeAddr("stranger");

    address[] internal recoverers;

    ERC20Mock internal token;
    AssetRecovererHarness internal assetRecoverer;

    function setUp() public {
        recoverers.push(recoverer);
        recoverers.push(secondRecoverer);

        token = new ERC20Mock();
        assetRecoverer = new AssetRecovererHarness(treasury, recoverers);

        vm.label(address(token), "token");
        vm.label(address(assetRecoverer), "assetRecoverer");
    }

    function test_RoleConstant() external view {
        assertEq(assetRecoverer.RECOVER_ASSETS_ROLE(), RECOVER_ASSETS_ROLE, "RECOVER_ASSETS_ROLE");
    }

    function test_RevertWhen_TreasuryIsZero() external {
        vm.expectRevert(AssetRecoverer.ZeroAddress.selector);
        new AssetRecovererHarness(address(0), recoverers);
    }

    function test_ConstructorSetsTreasury() external view {
        assertEq(assetRecoverer.TREASURY(), treasury, "TREASURY");
    }

    function test_ConstructorSeedsRoles() external view {
        bytes32 adminRole = assetRecoverer.DEFAULT_ADMIN_ROLE();

        assertTrue(assetRecoverer.hasRole(adminRole, treasury), "treasury admin");
        assertTrue(assetRecoverer.hasRole(RECOVER_ASSETS_ROLE, treasury), "treasury recoverer");
        assertTrue(assetRecoverer.hasRole(RECOVER_ASSETS_ROLE, recoverer), "recoverer");
        assertTrue(assetRecoverer.hasRole(RECOVER_ASSETS_ROLE, secondRecoverer), "second recoverer");
        assertEq(assetRecoverer.getRoleMemberCount(adminRole), 1, "admin count");
        assertEq(assetRecoverer.getRoleMemberCount(RECOVER_ASSETS_ROLE), 3, "recoverer count");
    }

    function test_ConstructorAcceptsEmptyRecoverers() external {
        address[] memory noRecoverers;

        AssetRecovererHarness bare = new AssetRecovererHarness(treasury, noRecoverers);

        assertTrue(bare.hasRole(RECOVER_ASSETS_ROLE, treasury), "treasury recoverer");
        assertEq(bare.getRoleMemberCount(RECOVER_ASSETS_ROLE), 1, "recoverer count");
    }

    function test_RevertWhen_RecoverERC20CallerLacksRole() external {
        vm.prank(stranger);
        vm.expectRevert(_encodeUnauthorized(stranger));
        assetRecoverer.recoverERC20(address(token), TOKEN_AMOUNT);
    }

    function test_RevertWhen_RecoverERC20Reenters() external {
        ReenteringERC20Mock reenteringToken = _deployReenteringToken();
        reenteringToken.setReentryCalldata(
            abi.encodeCall(AssetRecoverer.recoverERC20, (address(reenteringToken), TOKEN_AMOUNT))
        );

        vm.prank(recoverer);
        vm.expectRevert(ReentrancyGuardTransient.ReentrancyGuardReentrantCall.selector);
        assetRecoverer.recoverERC20(address(reenteringToken), TOKEN_AMOUNT);
    }

    function test_RevertWhen_RecoverERC20ReentersRecoverEther() external {
        ReenteringERC20Mock reenteringToken = _deployReenteringToken();
        reenteringToken.setReentryCalldata(abi.encodeCall(AssetRecoverer.recoverEther, ()));

        vm.prank(recoverer);
        vm.expectRevert(ReentrancyGuardTransient.ReentrancyGuardReentrantCall.selector);
        assetRecoverer.recoverERC20(address(reenteringToken), TOKEN_AMOUNT);
    }

    function test_RevertWhen_RecoverERC20AmountIsZero() external {
        vm.prank(recoverer);
        vm.expectRevert(AssetRecoverer.NothingToRecover.selector);
        assetRecoverer.recoverERC20(address(token), 0);
    }

    function test_RecoverERC20SendsToTreasury() external {
        token.mint(address(assetRecoverer), TOKEN_AMOUNT);

        vm.expectEmit(address(assetRecoverer));
        emit AssetRecoverer.ERC20Recovered(address(token), TOKEN_AMOUNT);

        vm.prank(recoverer);
        assetRecoverer.recoverERC20(address(token), TOKEN_AMOUNT);

        assertEq(token.balanceOf(treasury), TOKEN_AMOUNT, "treasury balance");
        assertEq(token.balanceOf(address(assetRecoverer)), 0, "assetRecoverer balance");
    }

    function test_RecoverERC20PartialAmountByTreasury() external {
        token.mint(address(assetRecoverer), TOKEN_AMOUNT);

        vm.prank(treasury);
        assetRecoverer.recoverERC20(address(token), PARTIAL_TOKEN_AMOUNT);

        assertEq(token.balanceOf(treasury), PARTIAL_TOKEN_AMOUNT, "treasury balance");
        assertEq(
            token.balanceOf(address(assetRecoverer)), TOKEN_AMOUNT - PARTIAL_TOKEN_AMOUNT, "assetRecoverer balance"
        );
    }

    function test_RevertWhen_RecoverEtherCallerLacksRole() external {
        vm.prank(stranger);
        vm.expectRevert(_encodeUnauthorized(stranger));
        assetRecoverer.recoverEther();
    }

    function test_RevertWhen_RecoverEtherNothingToRecover() external {
        vm.prank(recoverer);
        vm.expectRevert(AssetRecoverer.NothingToRecover.selector);
        assetRecoverer.recoverEther();
    }

    function test_RecoverEtherSendsWholeBalance() external {
        vm.deal(address(assetRecoverer), ETHER_AMOUNT);

        vm.expectEmit(address(assetRecoverer));
        emit AssetRecoverer.EtherRecovered(ETHER_AMOUNT);

        vm.prank(recoverer);
        assetRecoverer.recoverEther();

        assertEq(treasury.balance, ETHER_AMOUNT, "treasury balance");
        assertEq(address(assetRecoverer).balance, 0, "assetRecoverer balance");
    }

    function test_TreasuryRevokesRecoverer() external {
        vm.prank(treasury);
        assetRecoverer.revokeRole(RECOVER_ASSETS_ROLE, recoverer);

        vm.deal(address(assetRecoverer), ETHER_AMOUNT);

        vm.prank(recoverer);
        vm.expectRevert(_encodeUnauthorized(recoverer));
        assetRecoverer.recoverEther();
    }

    function _deployReenteringToken() private returns (ReenteringERC20Mock reenteringToken) {
        reenteringToken = new ReenteringERC20Mock();
        reenteringToken.mint(address(assetRecoverer), TOKEN_AMOUNT);

        vm.label(address(reenteringToken), "reenteringToken");
    }

    function _encodeUnauthorized(address account) private pure returns (bytes memory) {
        bytes4 selector = IAccessControl.AccessControlUnauthorizedAccount.selector;
        return abi.encodeWithSelector(selector, account, RECOVER_ASSETS_ROLE);
    }
}
