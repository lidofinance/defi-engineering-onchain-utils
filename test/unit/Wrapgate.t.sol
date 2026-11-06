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

    // Share rate of 1.2 at setup. Tests keep the rate at or above one, as on mainnet, except those exercising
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
    // Odd stETH amount, paid through `transfer` as Finance does
    uint256 internal constant TOP_UP = 5_555_555_555_555_555_555;
    uint256 internal constant STRAY_WSTETH = 0.5 ether;
    uint256 internal constant TOKEN_AMOUNT = 123 ether;
    uint256 internal constant ETHER_AMOUNT = 4.5 ether;

    address internal recipient = makeAddr("recipient");
    address internal admin = makeAddr("admin");
    address internal trustedCaller = makeAddr("trustedCaller");
    address internal treasury = makeAddr("treasury");
    address internal stranger = makeAddr("stranger");

    StETHMock internal stETH;
    WstETHMock internal wstETH;
    Wrapgate internal wrapgate;

    function setUp() public {
        stETH = new StETHMock(TOTAL_POOLED_ETHER, TOTAL_SHARES);
        wstETH = new WstETHMock(stETH);
        wrapgate = new Wrapgate(address(stETH), address(wstETH), recipient, admin, trustedCaller, treasury);

        vm.label(address(stETH), "stETH");
        vm.label(address(wstETH), "wstETH");
        vm.label(address(wrapgate), "wrapgate");
    }

    function test_RevertWhen_StETHIsZero() external {
        vm.expectRevert(AssetRecoverer.ZeroAddress.selector);
        new Wrapgate(address(0), address(wstETH), recipient, admin, trustedCaller, treasury);
    }

    function test_RevertWhen_WstETHIsZero() external {
        vm.expectRevert(AssetRecoverer.ZeroAddress.selector);
        new Wrapgate(address(stETH), address(0), recipient, admin, trustedCaller, treasury);
    }

    function test_RevertWhen_RecipientIsZero() external {
        vm.expectRevert(AssetRecoverer.ZeroAddress.selector);
        new Wrapgate(address(stETH), address(wstETH), address(0), admin, trustedCaller, treasury);
    }

    function test_RevertWhen_AdminIsZero() external {
        vm.expectRevert(AssetRecoverer.ZeroAddress.selector);
        new Wrapgate(address(stETH), address(wstETH), recipient, address(0), trustedCaller, treasury);
    }

    function test_RevertWhen_TrustedCallerIsZero() external {
        vm.expectRevert(AssetRecoverer.ZeroAddress.selector);
        new Wrapgate(address(stETH), address(wstETH), recipient, admin, address(0), treasury);
    }

    function test_RevertWhen_TreasuryIsZero() external {
        vm.expectRevert(AssetRecoverer.ZeroAddress.selector);
        new Wrapgate(address(stETH), address(wstETH), recipient, admin, trustedCaller, address(0));
    }

    function test_ConstructorSetsImmutables() external view {
        assertEq(address(wrapgate.STETH()), address(stETH), "STETH");
        assertEq(address(wrapgate.WSTETH()), address(wstETH), "WSTETH");
        assertEq(wrapgate.RECIPIENT(), recipient, "RECIPIENT");
        assertEq(wrapgate.TREASURY(), treasury, "TREASURY");
    }

    function test_ConstructorSeedsRoles() external view {
        bytes32 adminRole = wrapgate.DEFAULT_ADMIN_ROLE();

        assertTrue(wrapgate.hasRole(adminRole, admin), "admin role");
        assertTrue(wrapgate.hasRole(RECOVER_ASSETS_ROLE, admin), "admin recoverer");
        assertFalse(wrapgate.hasRole(adminRole, trustedCaller), "trusted caller role");
        assertTrue(wrapgate.hasRole(RECOVER_ASSETS_ROLE, trustedCaller), "trusted caller recoverer");
        assertEq(wrapgate.getRoleMemberCount(adminRole), 1, "admin count");
        assertEq(wrapgate.getRoleMemberCount(RECOVER_ASSETS_ROLE), 2, "recoverer count");
    }

    function test_RevertWhen_NothingToWrap() external {
        vm.expectRevert(Wrapgate.NothingToWrap.selector);
        wrapgate.wrapAndForward();
    }

    function test_WrapAndForwardSendsAllSharesAsWstETH() external {
        stETH.mintShares(address(wrapgate), SHARES);

        wrapgate.wrapAndForward();

        _assertAllSharesForwarded(SHARES);
    }

    function test_WrapAndForwardEmitsEvent() external {
        stETH.mintShares(address(wrapgate), SHARES);

        uint256 stETHAmount = stETH.getPooledEthBySharesRoundUp(SHARES);

        vm.expectEmit(address(wrapgate));
        emit Wrapgate.WrappedAndForwarded(stETHAmount, SHARES);

        wrapgate.wrapAndForward();
    }

    function test_WrapAndForwardLeavesNoAllowance() external {
        stETH.mintShares(address(wrapgate), SHARES);

        wrapgate.wrapAndForward();

        assertEq(stETH.allowance(address(wrapgate), address(wstETH)), 0, "allowance");
    }

    function test_WrapAndForwardSendsOneShare() external {
        stETH.mintShares(address(wrapgate), ONE_SHARE);

        wrapgate.wrapAndForward();

        _assertAllSharesForwarded(ONE_SHARE);
    }

    function test_WrapAndForwardSendsSharesReceivedByTransfer() external {
        stETH.mintShares(treasury, SHARES);

        uint256 expectedShares = stETH.getSharesByPooledEth(TOP_UP);

        vm.prank(treasury);
        stETH.transfer(address(wrapgate), TOP_UP);

        wrapgate.wrapAndForward();

        _assertAllSharesForwarded(expectedShares);
        assertEq(stETH.sharesOf(treasury), SHARES - expectedShares, "treasury shares");
    }

    function test_WrapAndForwardSendsAllSharesAfterPositiveRebase() external {
        stETH.mintShares(address(wrapgate), SHARES);
        stETH.rebase(POOLED_ETHER_AFTER_POSITIVE_REBASE);

        wrapgate.wrapAndForward();

        _assertAllSharesForwarded(SHARES);
    }

    function test_WrapAndForwardSendsAllSharesAfterNegativeRebase() external {
        stETH.mintShares(address(wrapgate), SHARES);
        stETH.rebase(POOLED_ETHER_AFTER_NEGATIVE_REBASE);

        wrapgate.wrapAndForward();

        _assertAllSharesForwarded(SHARES);
    }

    function test_WrapAndForwardSendsAllSharesAtShareRateOne() external {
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

    function test_WrapAndForwardSendsAllSharesAtShareRateBelowOne() external {
        // Use mainnet-scale pool totals and a holding of roughly 9 wstETH. stETH amounts are wei;
        // 1e18 raw share units correspond to 1 wstETH. The share rate below one remains hypothetical.
        uint256 initialPooledEther = 10_000_000 ether;
        uint256 totalSharesAfterMint = 8_000_000 * 1e18;
        uint256 wrapgateShares = 9 * 1e18 - 1; // One raw share unit below 9 wstETH, so conversion must round.
        uint256 initialTotalShares = totalSharesAfterMint - wrapgateShares;
        uint256 pooledEtherAfterRebase = 7_200_000 ether; // Backing for the entire pool's 8 million shares.

        stETH = new StETHMock(initialPooledEther, initialTotalShares);
        wstETH = new WstETHMock(stETH);
        wrapgate = new Wrapgate(address(stETH), address(wstETH), recipient, admin, trustedCaller, treasury);

        // Minting brings total shares to exactly 8_000_000 * 1e18 at an initial rate of about 1.25.
        // A hypothetical loss then lowers the backing to 7.2 million ETH, giving an exact rate of 0.9.
        stETH.mintShares(address(wrapgate), wrapgateShares);
        stETH.rebase(pooledEtherAfterRebase);

        assertEq(stETH.totalShares(), totalSharesAfterMint, "total shares");
        assertEq(stETH.sharesOf(address(wrapgate)), wrapgateShares, "shares held");

        uint256 expectedBalance = 8.1 ether - 1 wei; // floor((9e18 - 1) * 0.9) = 8_099_999_999_999_999_999 wei.
        uint256 expectedRoundedUpAmount = 8.1 ether; // ceil((9e18 - 1) * 0.9) = 8_100_000_000_000_000_000 wei.
        uint256 expectedSharesToTransfer = 9 * 1e18; // floor(8.1e18 / 0.9): one raw share unit more than held.

        assertEq(stETH.balanceOf(address(wrapgate)), expectedBalance, "rounded-down balance");

        uint256 stETHAmount = stETH.getPooledEthBySharesRoundUp(wrapgateShares);
        assertEq(stETHAmount, expectedRoundedUpAmount, "rounded-up amount");
        assertEq(stETH.getSharesByPooledEth(stETHAmount), expectedSharesToTransfer, "shares requested by wrap");

        // Intentionally failing regression: wrap -> transferFrom needs 9e18 shares, but Wrapgate holds 9e18 - 1.
        wrapgate.wrapAndForward();

        _assertAllSharesForwarded(wrapgateShares);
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
        vm.expectRevert(_encodeUnauthorized(stranger, RECOVER_ASSETS_ROLE));
        wrapgate.recoverStETHShares();
    }

    function test_RevertWhen_RecoverStETHSharesNothingToRecover() external {
        vm.prank(admin);
        vm.expectRevert(AssetRecoverer.NothingToRecover.selector);
        wrapgate.recoverStETHShares();
    }

    function test_RecoverStETHSharesSendsAllSharesToTreasury() external {
        stETH.mintShares(address(wrapgate), SHARES);

        vm.prank(admin);
        wrapgate.recoverStETHShares();

        _assertAllSharesRecovered();
    }

    function test_RecoverStETHSharesEmitsEvent() external {
        stETH.mintShares(address(wrapgate), SHARES);

        vm.expectEmit(address(wrapgate));
        emit Wrapgate.StETHSharesRecovered(SHARES);

        vm.prank(admin);
        wrapgate.recoverStETHShares();
    }

    function test_RecoverStETHSharesSendsAllSharesAfterPositiveRebase() external {
        stETH.mintShares(address(wrapgate), SHARES);
        stETH.rebase(POOLED_ETHER_AFTER_POSITIVE_REBASE);

        vm.prank(admin);
        wrapgate.recoverStETHShares();

        _assertAllSharesRecovered();
    }

    function test_RecoverStETHSharesSendsAllSharesAtShareRateBelowOne() external {
        stETH.mintShares(address(wrapgate), SHARES);
        stETH.rebase(POOLED_ETHER_BELOW_RATE_ONE);

        vm.prank(admin);
        wrapgate.recoverStETHShares();

        _assertAllSharesRecovered();
    }

    function test_TrustedCallerRecoversStETHShares() external {
        stETH.mintShares(address(wrapgate), SHARES);

        vm.prank(trustedCaller);
        wrapgate.recoverStETHShares();

        _assertAllSharesRecovered();
    }

    function test_TrustedCallerRecoversERC20() external {
        wstETH.mint(address(wrapgate), STRAY_WSTETH);

        vm.prank(trustedCaller);
        wrapgate.recoverERC20(address(wstETH), STRAY_WSTETH);

        assertEq(wstETH.balanceOf(address(wrapgate)), 0, "wrapgate wstETH");
        assertEq(wstETH.balanceOf(treasury), STRAY_WSTETH, "treasury wstETH");
    }

    function test_TrustedCallerRecoversEther() external {
        vm.deal(address(wrapgate), ETHER_AMOUNT);

        vm.prank(trustedCaller);
        wrapgate.recoverEther();

        assertEq(address(wrapgate).balance, 0, "wrapgate balance");
        assertEq(treasury.balance, ETHER_AMOUNT, "treasury balance");
    }

    function test_RevertWhen_TrustedCallerGrantsRecoverer() external {
        bytes32 adminRole = wrapgate.DEFAULT_ADMIN_ROLE();

        vm.prank(trustedCaller);
        vm.expectRevert(_encodeUnauthorized(trustedCaller, adminRole));
        wrapgate.grantRole(RECOVER_ASSETS_ROLE, stranger);
    }

    function test_AdminRevokesTrustedCaller() external {
        vm.prank(admin);
        wrapgate.revokeRole(RECOVER_ASSETS_ROLE, trustedCaller);

        stETH.mintShares(address(wrapgate), SHARES);

        vm.prank(trustedCaller);
        vm.expectRevert(_encodeUnauthorized(trustedCaller, RECOVER_ASSETS_ROLE));
        wrapgate.recoverStETHShares();
    }

    function test_RevertWhen_RecoverERC20ReentersRecoverStETHShares() external {
        ReenteringERC20Mock reenteringToken = _deployReenteringToken();
        reenteringToken.setReentryCalldata(abi.encodeCall(Wrapgate.recoverStETHShares, ()));

        vm.prank(admin);
        vm.expectRevert(ReentrancyGuardTransient.ReentrancyGuardReentrantCall.selector);
        wrapgate.recoverERC20(address(reenteringToken), TOKEN_AMOUNT);
    }

    function test_RevertWhen_RecoverERC20ReentersWrapAndForward() external {
        ReenteringERC20Mock reenteringToken = _deployReenteringToken();
        reenteringToken.setReentryCalldata(abi.encodeCall(Wrapgate.wrapAndForward, ()));

        vm.prank(admin);
        vm.expectRevert(ReentrancyGuardTransient.ReentrancyGuardReentrantCall.selector);
        wrapgate.recoverERC20(address(reenteringToken), TOKEN_AMOUNT);
    }

    function test_RecoverERC20StETHRoundUpAmountRecoversAllShares() external {
        stETH.mintShares(address(wrapgate), SHARES);

        uint256 stETHAmount = stETH.getPooledEthBySharesRoundUp(SHARES);

        vm.prank(admin);
        wrapgate.recoverERC20(address(stETH), stETHAmount);

        _assertAllSharesRecovered();
    }

    function test_RecoverERC20StETHBalanceOfLeavesOneShare() external {
        stETH.mintShares(address(wrapgate), SHARES);

        uint256 stETHAmount = stETH.balanceOf(address(wrapgate));

        vm.prank(admin);
        wrapgate.recoverERC20(address(stETH), stETHAmount);

        assertEq(stETH.sharesOf(address(wrapgate)), ONE_SHARE, "wrapgate shares");
        assertEq(stETH.sharesOf(treasury), SHARES - ONE_SHARE, "treasury shares");
    }

    function test_RecoverERC20StETHStaleAmountAfterPositiveRebaseLeavesShares() external {
        stETH.mintShares(address(wrapgate), SHARES);

        uint256 staleAmount = stETH.getPooledEthBySharesRoundUp(SHARES);

        // A 10% rebase, so the stale amount buys 1/1.1 of the shares and leaves 1/11 behind
        stETH.rebase(stETH.totalPooledEther() * 11 / 10);

        vm.prank(admin);
        wrapgate.recoverERC20(address(stETH), staleAmount);

        uint256 sharesLeft = stETH.sharesOf(address(wrapgate));

        // 1 share rounding on the two conversions
        assertApproxEqAbs(sharesLeft, SHARES / 11, 1, "wrapgate shares");
        assertEq(stETH.sharesOf(treasury), SHARES - sharesLeft, "treasury shares");
    }

    function test_RecoverERC20StrayWstETHSendsToTreasury() external {
        wstETH.mint(address(wrapgate), STRAY_WSTETH);

        vm.prank(admin);
        wrapgate.recoverERC20(address(wstETH), STRAY_WSTETH);

        assertEq(wstETH.balanceOf(address(wrapgate)), 0, "wrapgate wstETH");
        assertEq(wstETH.balanceOf(treasury), STRAY_WSTETH, "treasury wstETH");
    }

    function _deployReenteringToken() private returns (ReenteringERC20Mock reenteringToken) {
        reenteringToken = new ReenteringERC20Mock();
        reenteringToken.mint(address(wrapgate), TOKEN_AMOUNT);

        vm.label(address(reenteringToken), "reenteringToken");
    }

    function _encodeUnauthorized(address account, bytes32 role) private pure returns (bytes memory) {
        bytes4 selector = IAccessControl.AccessControlUnauthorizedAccount.selector;
        return abi.encodeWithSelector(selector, account, role);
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
