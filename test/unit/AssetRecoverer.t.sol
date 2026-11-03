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

    address internal admin = makeAddr("admin");
    address internal treasury = makeAddr("treasury");
    address internal recoverer = makeAddr("recoverer");
    address internal stranger = makeAddr("stranger");

    ERC20Mock internal token;
    AssetRecovererHarness internal assetRecoverer;

    function setUp() public {
        token = new ERC20Mock();
        assetRecoverer = new AssetRecovererHarness(admin, treasury);

        vm.prank(admin);
        assetRecoverer.grantRole(RECOVER_ASSETS_ROLE, recoverer);

        vm.label(address(token), "token");
        vm.label(address(assetRecoverer), "assetRecoverer");
    }

    function test_ExposesRoleConstant() external view {
        assertEq(assetRecoverer.RECOVER_ASSETS_ROLE(), RECOVER_ASSETS_ROLE, "RECOVER_ASSETS_ROLE");
    }

    function test_RevertWhen_AdminIsZero() external {
        vm.expectRevert(AssetRecoverer.ZeroAddress.selector);
        new AssetRecovererHarness(address(0), treasury);
    }

    function test_RevertWhen_TreasuryIsZero() external {
        vm.expectRevert(AssetRecoverer.ZeroAddress.selector);
        new AssetRecovererHarness(admin, address(0));
    }

    function test_ConstructorSetsTreasury() external view {
        assertEq(assetRecoverer.TREASURY(), treasury, "TREASURY");
    }

    function test_ConstructorSeedsAdminRoles() external {
        AssetRecovererHarness bare = new AssetRecovererHarness(admin, treasury);

        bytes32 adminRole = bare.DEFAULT_ADMIN_ROLE();

        assertTrue(bare.hasRole(adminRole, admin), "admin role");
        assertTrue(bare.hasRole(RECOVER_ASSETS_ROLE, admin), "admin recoverer");
        assertFalse(bare.hasRole(RECOVER_ASSETS_ROLE, treasury), "treasury recoverer");
        assertEq(bare.getRoleMemberCount(adminRole), 1, "admin count");
        assertEq(bare.getRoleMemberCount(RECOVER_ASSETS_ROLE), 1, "recoverer count");
    }

    function test_AdminGrantsRecoverer() external {
        AssetRecovererHarness bare = new AssetRecovererHarness(admin, treasury);

        vm.prank(admin);
        bare.grantRole(RECOVER_ASSETS_ROLE, recoverer);

        assertTrue(bare.hasRole(RECOVER_ASSETS_ROLE, recoverer), "recoverer");
        assertEq(bare.getRoleMemberCount(RECOVER_ASSETS_ROLE), 2, "recoverer count");
    }

    function test_RevertWhen_StrangerGrantsRecoverer() external {
        bytes32 adminRole = assetRecoverer.DEFAULT_ADMIN_ROLE();

        vm.prank(stranger);
        vm.expectRevert(_encodeUnauthorized(stranger, adminRole));
        assetRecoverer.grantRole(RECOVER_ASSETS_ROLE, stranger);
    }

    function test_RevertWhen_RecoverERC20CallerLacksRole() external {
        vm.prank(stranger);
        vm.expectRevert(_encodeUnauthorized(stranger, RECOVER_ASSETS_ROLE));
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
        vm.expectRevert(AssetRecoverer.ZeroAmount.selector);
        assetRecoverer.recoverERC20(address(token), 0);
    }

    function test_RecoverERC20SendsToTreasury() external {
        token.mint(address(assetRecoverer), TOKEN_AMOUNT);

        vm.prank(recoverer);
        assetRecoverer.recoverERC20(address(token), TOKEN_AMOUNT);

        assertEq(token.balanceOf(treasury), TOKEN_AMOUNT, "treasury balance");
        assertEq(token.balanceOf(address(assetRecoverer)), 0, "assetRecoverer balance");
    }

    function test_RecoverERC20EmitsEvent() external {
        token.mint(address(assetRecoverer), TOKEN_AMOUNT);

        vm.expectEmit(address(assetRecoverer));
        emit AssetRecoverer.ERC20Recovered(address(token), TOKEN_AMOUNT);

        vm.prank(recoverer);
        assetRecoverer.recoverERC20(address(token), TOKEN_AMOUNT);
    }

    function test_AdminRecoversERC20PartialAmount() external {
        token.mint(address(assetRecoverer), TOKEN_AMOUNT);

        vm.prank(admin);
        assetRecoverer.recoverERC20(address(token), PARTIAL_TOKEN_AMOUNT);

        assertEq(token.balanceOf(treasury), PARTIAL_TOKEN_AMOUNT, "treasury balance");
        assertEq(
            token.balanceOf(address(assetRecoverer)), TOKEN_AMOUNT - PARTIAL_TOKEN_AMOUNT, "assetRecoverer balance"
        );
    }

    function test_RevertWhen_RecoverEtherCallerLacksRole() external {
        vm.prank(stranger);
        vm.expectRevert(_encodeUnauthorized(stranger, RECOVER_ASSETS_ROLE));
        assetRecoverer.recoverEther();
    }

    function test_RevertWhen_RecoverEtherNothingToRecover() external {
        vm.prank(recoverer);
        vm.expectRevert(AssetRecoverer.NothingToRecover.selector);
        assetRecoverer.recoverEther();
    }

    function test_RecoverEtherSendsWholeBalance() external {
        vm.deal(address(assetRecoverer), ETHER_AMOUNT);

        vm.prank(recoverer);
        assetRecoverer.recoverEther();

        assertEq(treasury.balance, ETHER_AMOUNT, "treasury balance");
        assertEq(address(assetRecoverer).balance, 0, "assetRecoverer balance");
    }

    function test_RecoverEtherEmitsEvent() external {
        vm.deal(address(assetRecoverer), ETHER_AMOUNT);

        vm.expectEmit(address(assetRecoverer));
        emit AssetRecoverer.EtherRecovered(ETHER_AMOUNT);

        vm.prank(recoverer);
        assetRecoverer.recoverEther();
    }

    function test_AdminRevokesRecoverer() external {
        vm.prank(admin);
        assetRecoverer.revokeRole(RECOVER_ASSETS_ROLE, recoverer);

        vm.deal(address(assetRecoverer), ETHER_AMOUNT);

        vm.prank(recoverer);
        vm.expectRevert(_encodeUnauthorized(recoverer, RECOVER_ASSETS_ROLE));
        assetRecoverer.recoverEther();
    }

    function _deployReenteringToken() private returns (ReenteringERC20Mock reenteringToken) {
        reenteringToken = new ReenteringERC20Mock();
        reenteringToken.mint(address(assetRecoverer), TOKEN_AMOUNT);

        vm.label(address(reenteringToken), "reenteringToken");
    }

    function _encodeUnauthorized(address account, bytes32 role) private pure returns (bytes memory) {
        bytes4 selector = IAccessControl.AccessControlUnauthorizedAccount.selector;
        return abi.encodeWithSelector(selector, account, role);
    }
}
