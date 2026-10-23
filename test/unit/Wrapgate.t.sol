// SPDX-FileCopyrightText: 2026 Lido <info@lido.fi>
// SPDX-License-Identifier: GPL-3.0
pragma solidity 0.8.37;

import {IAccessControl} from "@openzeppelin/contracts/access/IAccessControl.sol";
import {ReentrancyGuardTransient} from "@openzeppelin/contracts/utils/ReentrancyGuardTransient.sol";
import {Test} from "forge-std/Test.sol";

import {AssetRecoverer} from "src/common/AssetRecoverer.sol";
import {Wrapgate} from "src/wrapgate/Wrapgate.sol";
import {ReenteringERC20Mock} from "test/mocks/ReenteringERC20Mock.sol";
import {StETHMock} from "test/mocks/StETHMock.sol";
import {WstETHMock} from "test/mocks/WstETHMock.sol";

contract WrapgateTest is Test {
    bytes32 internal constant RECOVER_ASSETS_ROLE = keccak256("RECOVER_ASSETS_ROLE");

    // Share rate of 1.2 at setup. Every test keeps the rate at or above one, as on mainnet, except the two that pin
    // the behavior below one.
    uint256 internal constant TOTAL_POOLED_ETHER = 1_200_000 ether;
    uint256 internal constant TOTAL_SHARES = 1_000_000 ether;
    uint256 internal constant POOLED_ETHER_AFTER_POSITIVE_REBASE = 1_320_000 ether;
    uint256 internal constant POOLED_ETHER_AFTER_NEGATIVE_REBASE = 1_080_000 ether;
    // Rate of about 0.9 after `SHARES` were minted, chosen so the round-up amount of `SHARES` maps to one share more
    // than held
    uint256 internal constant POOLED_ETHER_BELOW_RATE_ONE = 857072380352380952380944;
    uint256 internal constant MAX_FUZZ_POOLED_ETHER = 10 * TOTAL_SHARES;
    uint256 internal constant MAX_FUZZ_SHARES = 1_000_000 ether;
    // Odd share count, so the round-up conversion matters
    uint256 internal constant SHARES = 7_777_777_777_777_777_777;
    uint256 internal constant ONE_SHARE = 1;
    // Odd stETH amount for the transfer receipt path Finance uses
    uint256 internal constant TOP_UP = 5_555_555_555_555_555_555;
    uint256 internal constant STRAY_WSTETH = 0.5 ether;
    uint256 internal constant TOKEN_AMOUNT = 123 ether;

    address internal recipient = makeAddr("recipient");
    address internal treasury = makeAddr("treasury");
    address internal committee = makeAddr("committee");
    address internal stranger = makeAddr("stranger");

    address[] internal recoverers;

    StETHMock internal stETH;
    WstETHMock internal wstETH;
    Wrapgate internal wrapgate;

    function setUp() public {
        recoverers.push(committee);

        stETH = new StETHMock(TOTAL_POOLED_ETHER, TOTAL_SHARES);
        wstETH = new WstETHMock(stETH);
        wrapgate = new Wrapgate(address(stETH), address(wstETH), recipient, treasury, recoverers);

        vm.label(address(stETH), "stETH");
        vm.label(address(wstETH), "wstETH");
        vm.label(address(wrapgate), "wrapgate");
    }

    function test_RevertWhen_StETHIsZero() external {
        vm.expectRevert(AssetRecoverer.ZeroAddress.selector);
        new Wrapgate(address(0), address(wstETH), recipient, treasury, recoverers);
    }

    function test_RevertWhen_WstETHIsZero() external {
        vm.expectRevert(AssetRecoverer.ZeroAddress.selector);
        new Wrapgate(address(stETH), address(0), recipient, treasury, recoverers);
    }

    function test_RevertWhen_RecipientIsZero() external {
        vm.expectRevert(AssetRecoverer.ZeroAddress.selector);
        new Wrapgate(address(stETH), address(wstETH), address(0), treasury, recoverers);
    }

    function test_ConstructorSetsImmutables() external view {
        assertEq(address(wrapgate.STETH()), address(stETH), "STETH");
        assertEq(address(wrapgate.WSTETH()), address(wstETH), "WSTETH");
        assertEq(wrapgate.RECIPIENT(), recipient, "RECIPIENT");
        assertEq(wrapgate.TREASURY(), treasury, "TREASURY");
    }

    function test_ConstructorSeedsRoles() external view {
        assertTrue(wrapgate.hasRole(wrapgate.DEFAULT_ADMIN_ROLE(), treasury), "treasury admin");
        assertTrue(wrapgate.hasRole(RECOVER_ASSETS_ROLE, treasury), "treasury recoverer");
        assertTrue(wrapgate.hasRole(RECOVER_ASSETS_ROLE, committee), "committee recoverer");
        assertEq(wrapgate.getRoleMemberCount(RECOVER_ASSETS_ROLE), 2, "recoverer count");
    }

    function test_RevertWhen_NothingToWrap() external {
        vm.expectRevert(Wrapgate.NothingToWrap.selector);
        wrapgate.wrapAndForward();
    }

    function test_WrapAndForwardSendsAllSharesAsWstETH() external {
        stETH.mintShares(address(wrapgate), SHARES);

        uint256 stETHAmount = stETH.getPooledEthBySharesRoundUp(SHARES);

        vm.expectEmit(address(wrapgate));
        emit Wrapgate.WrappedAndForwarded(stETHAmount, SHARES);

        wrapgate.wrapAndForward();

        _assertAllSharesForwarded(SHARES);
        assertEq(stETH.allowance(address(wrapgate), address(wstETH)), 0, "allowance");
    }

    function test_WrapAndForwardOneShare() external {
        stETH.mintShares(address(wrapgate), ONE_SHARE);

        wrapgate.wrapAndForward();

        _assertAllSharesForwarded(ONE_SHARE);
    }

    function test_WrapAndForwardAfterTransferReceipt() external {
        stETH.mintShares(treasury, SHARES);

        uint256 expectedShares = stETH.getSharesByPooledEth(TOP_UP);

        vm.prank(treasury);
        stETH.transfer(address(wrapgate), TOP_UP);

        wrapgate.wrapAndForward();

        _assertAllSharesForwarded(expectedShares);
        assertEq(stETH.sharesOf(treasury), SHARES - expectedShares, "treasury shares");
    }

    function test_WrapAndForwardAfterPositiveRebase() external {
        stETH.mintShares(address(wrapgate), SHARES);
        stETH.rebase(POOLED_ETHER_AFTER_POSITIVE_REBASE);

        wrapgate.wrapAndForward();

        _assertAllSharesForwarded(SHARES);
    }

    function test_WrapAndForwardAfterNegativeRebase() external {
        stETH.mintShares(address(wrapgate), SHARES);
        stETH.rebase(POOLED_ETHER_AFTER_NEGATIVE_REBASE);

        wrapgate.wrapAndForward();

        _assertAllSharesForwarded(SHARES);
    }

    function test_WrapAndForwardAtShareRateOne() external {
        stETH.mintShares(address(wrapgate), SHARES);
        stETH.rebase(stETH.totalShares());

        wrapgate.wrapAndForward();

        _assertAllSharesForwarded(SHARES);
    }

    function test_RevertWhen_WrapAndForwardAtShareRateBelowOne() external {
        stETH.mintShares(address(wrapgate), SHARES);
        stETH.rebase(POOLED_ETHER_BELOW_RATE_ONE);

        vm.expectRevert("BALANCE_EXCEEDED");
        wrapgate.wrapAndForward();
    }

    function test_WrapAndForwardTwiceSendsEachTopUp() external {
        stETH.mintShares(address(wrapgate), SHARES);
        wrapgate.wrapAndForward();

        stETH.mintShares(address(wrapgate), SHARES);
        wrapgate.wrapAndForward();

        _assertAllSharesForwarded(2 * SHARES);
    }

    function test_WrapAndForwardIsPermissionless() external {
        stETH.mintShares(address(wrapgate), SHARES);

        vm.prank(stranger);
        wrapgate.wrapAndForward();

        _assertAllSharesForwarded(SHARES);
    }

    function test_WrapAndForwardLeavesStrayWstETH() external {
        stETH.mintShares(address(wrapgate), SHARES);
        wstETH.mint(address(wrapgate), STRAY_WSTETH);

        uint256 stETHAmount = stETH.getPooledEthBySharesRoundUp(SHARES);

        vm.expectEmit(address(wrapgate));
        emit Wrapgate.WrappedAndForwarded(stETHAmount, SHARES);

        wrapgate.wrapAndForward();

        assertEq(stETH.sharesOf(address(wrapgate)), 0, "wrapgate shares");
        assertEq(wstETH.balanceOf(address(wrapgate)), STRAY_WSTETH, "wrapgate wstETH");
        assertEq(wstETH.balanceOf(recipient), SHARES, "recipient wstETH");
    }

    function testFuzz_WrapAndForwardLeavesNoShares(uint256 shares, uint256 totalPooledEther) external {
        shares = bound(shares, 1, MAX_FUZZ_SHARES);
        totalPooledEther = bound(totalPooledEther, TOTAL_SHARES, MAX_FUZZ_POOLED_ETHER);

        stETH.rebase(totalPooledEther);
        stETH.mintShares(address(wrapgate), shares);

        wrapgate.wrapAndForward();

        _assertAllSharesForwarded(shares);
    }

    function test_RevertWhen_RecoverStETHSharesCallerLacksRole() external {
        stETH.mintShares(address(wrapgate), SHARES);

        vm.prank(stranger);
        vm.expectRevert(_encodeUnauthorized(stranger));
        wrapgate.recoverStETHShares();
    }

    function test_RevertWhen_RecoverStETHSharesNothingToRecover() external {
        vm.prank(committee);
        vm.expectRevert(AssetRecoverer.NothingToRecover.selector);
        wrapgate.recoverStETHShares();
    }

    function test_RecoverStETHSharesSendsAllSharesToTreasury() external {
        stETH.mintShares(address(wrapgate), SHARES);

        vm.expectEmit(address(wrapgate));
        emit Wrapgate.StETHSharesRecovered(SHARES);

        vm.prank(committee);
        wrapgate.recoverStETHShares();

        _assertAllSharesRecovered();
    }

    function test_RecoverStETHSharesAfterPositiveRebase() external {
        stETH.mintShares(address(wrapgate), SHARES);
        stETH.rebase(POOLED_ETHER_AFTER_POSITIVE_REBASE);

        vm.prank(committee);
        wrapgate.recoverStETHShares();

        _assertAllSharesRecovered();
    }

    function test_RecoverStETHSharesAtShareRateBelowOne() external {
        stETH.mintShares(address(wrapgate), SHARES);
        stETH.rebase(POOLED_ETHER_BELOW_RATE_ONE);

        vm.prank(committee);
        wrapgate.recoverStETHShares();

        _assertAllSharesRecovered();
    }

    function test_RecoverStETHSharesByTreasury() external {
        stETH.mintShares(address(wrapgate), SHARES);

        vm.prank(treasury);
        wrapgate.recoverStETHShares();

        _assertAllSharesRecovered();
    }

    function test_RevertWhen_RecoverERC20ReentersRecoverStETHShares() external {
        ReenteringERC20Mock reenteringToken = _deployReenteringToken();
        reenteringToken.setReentryCalldata(abi.encodeCall(Wrapgate.recoverStETHShares, ()));

        vm.prank(committee);
        vm.expectRevert(ReentrancyGuardTransient.ReentrancyGuardReentrantCall.selector);
        wrapgate.recoverERC20(address(reenteringToken), TOKEN_AMOUNT);
    }

    function test_RevertWhen_RecoverERC20ReentersWrapAndForward() external {
        ReenteringERC20Mock reenteringToken = _deployReenteringToken();
        reenteringToken.setReentryCalldata(abi.encodeCall(Wrapgate.wrapAndForward, ()));

        vm.prank(committee);
        vm.expectRevert(ReentrancyGuardTransient.ReentrancyGuardReentrantCall.selector);
        wrapgate.recoverERC20(address(reenteringToken), TOKEN_AMOUNT);
    }

    function test_RecoverERC20StETHByCommittee() external {
        stETH.mintShares(address(wrapgate), SHARES);

        uint256 stETHAmount = stETH.getPooledEthBySharesRoundUp(SHARES);

        vm.prank(committee);
        wrapgate.recoverERC20(address(stETH), stETHAmount);

        _assertAllSharesRecovered();
    }

    function test_RecoverERC20StETHBalanceOfLeavesOneShare() external {
        stETH.mintShares(address(wrapgate), SHARES);

        uint256 stETHAmount = stETH.balanceOf(address(wrapgate));

        vm.prank(committee);
        wrapgate.recoverERC20(address(stETH), stETHAmount);

        assertEq(stETH.sharesOf(address(wrapgate)), ONE_SHARE, "wrapgate shares");
        assertEq(stETH.sharesOf(treasury), SHARES - ONE_SHARE, "treasury shares");
    }

    function test_RecoverERC20StETHStaleAmountAfterPositiveRebaseLeavesShares() external {
        stETH.mintShares(address(wrapgate), SHARES);

        uint256 staleAmount = stETH.getPooledEthBySharesRoundUp(SHARES);

        stETH.rebase(POOLED_ETHER_AFTER_POSITIVE_REBASE);

        uint256 sharesLeft = SHARES - stETH.getSharesByPooledEth(staleAmount);

        vm.prank(committee);
        wrapgate.recoverERC20(address(stETH), staleAmount);

        assertGt(sharesLeft, 0, "stale amount under-recovers");
        assertEq(stETH.sharesOf(address(wrapgate)), sharesLeft, "wrapgate shares");
        assertEq(stETH.sharesOf(treasury), SHARES - sharesLeft, "treasury shares");
    }

    function test_RecoverERC20StrayWstETHSendsToTreasury() external {
        wstETH.mint(address(wrapgate), STRAY_WSTETH);

        vm.prank(committee);
        wrapgate.recoverERC20(address(wstETH), STRAY_WSTETH);

        assertEq(wstETH.balanceOf(address(wrapgate)), 0, "wrapgate wstETH");
        assertEq(wstETH.balanceOf(treasury), STRAY_WSTETH, "treasury wstETH");
    }

    function _deployReenteringToken() private returns (ReenteringERC20Mock reenteringToken) {
        reenteringToken = new ReenteringERC20Mock();
        reenteringToken.mint(address(wrapgate), TOKEN_AMOUNT);

        vm.label(address(reenteringToken), "reenteringToken");
    }

    function _encodeUnauthorized(address account) private pure returns (bytes memory) {
        bytes4 selector = IAccessControl.AccessControlUnauthorizedAccount.selector;
        return abi.encodeWithSelector(selector, account, RECOVER_ASSETS_ROLE);
    }

    function _assertAllSharesForwarded(uint256 wstETHAmount) private view {
        assertEq(stETH.sharesOf(address(wrapgate)), 0, "wrapgate shares");
        assertEq(wstETH.balanceOf(address(wrapgate)), 0, "wrapgate wstETH");
        assertEq(wstETH.balanceOf(recipient), wstETHAmount, "recipient wstETH");
    }

    function _assertAllSharesRecovered() private view {
        assertEq(stETH.sharesOf(address(wrapgate)), 0, "wrapgate shares");
        assertEq(stETH.sharesOf(treasury), SHARES, "treasury shares");
    }
}
