// SPDX-FileCopyrightText: 2026 Lido <info@lido.fi>
// SPDX-License-Identifier: GPL-3.0
pragma solidity 0.8.37;

import {IAccessControl} from "@openzeppelin/contracts/access/IAccessControl.sol";
import {ERC20Mock} from "@openzeppelin/contracts/mocks/token/ERC20Mock.sol";
import {Test} from "forge-std/Test.sol";

import {AssetRecoverer} from "src/common/AssetRecoverer.sol";
import {Wrapgate} from "src/wrapgate/Wrapgate.sol";
import {WrapgateFactory} from "src/wrapgate/WrapgateFactory.sol";
import {StETHMock} from "test/mocks/StETHMock.sol";
import {WstETHMock} from "test/mocks/WstETHMock.sol";

contract WrapgateFactoryTest is Test {
    bytes32 internal constant RECOVER_ASSETS_ROLE = keccak256("RECOVER_ASSETS_ROLE");
    uint256 internal constant TOKEN_AMOUNT = 123 ether;
    // Share rate of 1.2, as in the Wrapgate suite. The rate plays no role in the factory tests.
    uint256 internal constant TOTAL_POOLED_ETHER = 1_200_000 ether;
    uint256 internal constant TOTAL_SHARES = 1_000_000 ether;

    address internal admin = makeAddr("admin");
    address internal trustedCaller = makeAddr("trustedCaller");
    address internal treasury = makeAddr("treasury");
    address internal recipient = makeAddr("recipient");
    address internal otherRecipient = makeAddr("otherRecipient");
    address internal stranger = makeAddr("stranger");

    StETHMock internal stETH;
    WstETHMock internal wstETH;
    WrapgateFactory internal wrapgateFactory;

    function setUp() public {
        stETH = new StETHMock(TOTAL_POOLED_ETHER, TOTAL_SHARES);
        wstETH = new WstETHMock(stETH);
        wrapgateFactory = new WrapgateFactory(address(wstETH), admin, trustedCaller, treasury);

        vm.label(address(stETH), "stETH");
        vm.label(address(wstETH), "wstETH");
        vm.label(address(wrapgateFactory), "wrapgateFactory");
    }

    function test_RevertWhen_WstETHIsZero() external {
        vm.expectRevert(AssetRecoverer.ZeroAddress.selector);
        new WrapgateFactory(address(0), admin, trustedCaller, treasury);
    }

    function test_RevertWhen_AdminIsZero() external {
        vm.expectRevert(AssetRecoverer.ZeroAddress.selector);
        new WrapgateFactory(address(wstETH), address(0), trustedCaller, treasury);
    }

    function test_RevertWhen_TrustedCallerIsZero() external {
        vm.expectRevert(AssetRecoverer.ZeroAddress.selector);
        new WrapgateFactory(address(wstETH), admin, address(0), treasury);
    }

    function test_RevertWhen_TreasuryIsZero() external {
        vm.expectRevert(AssetRecoverer.ZeroAddress.selector);
        new WrapgateFactory(address(wstETH), admin, trustedCaller, address(0));
    }

    function test_ConstructorSetsImmutables() external view {
        assertEq(wrapgateFactory.WSTETH(), address(wstETH), "WSTETH");
        assertEq(wrapgateFactory.ADMIN(), admin, "ADMIN");
        assertEq(wrapgateFactory.TRUSTED_CALLER(), trustedCaller, "TRUSTED_CALLER");
        assertEq(wrapgateFactory.TREASURY(), treasury, "TREASURY");
    }

    function test_ConstructorSeedsRoles() external view {
        assertTrue(wrapgateFactory.hasRole(wrapgateFactory.DEFAULT_ADMIN_ROLE(), admin), "admin role");
        assertTrue(wrapgateFactory.hasRole(RECOVER_ASSETS_ROLE, admin), "admin recoverer");
        assertFalse(wrapgateFactory.hasRole(RECOVER_ASSETS_ROLE, trustedCaller), "trusted caller recoverer");
        assertEq(wrapgateFactory.getRoleMemberCount(RECOVER_ASSETS_ROLE), 1, "recoverer count");
    }

    function test_RevertWhen_DeployRecipientIsZero() external {
        vm.expectRevert(AssetRecoverer.ZeroAddress.selector);
        wrapgateFactory.deploy(address(0));
    }

    function test_RevertWhen_AlreadyDeployed() external {
        address wrapgate = wrapgateFactory.deploy(recipient);

        vm.expectRevert(abi.encodeWithSelector(WrapgateFactory.AlreadyDeployed.selector, wrapgate));
        wrapgateFactory.deploy(recipient);
    }

    function test_ComputeAddressMatchesCreate2Formula() external view {
        assertEq(wrapgateFactory.computeAddress(recipient), _computeCreate2Address(recipient), "computeAddress");
    }

    function test_DeployReturnsComputedAddress() external {
        address computed = wrapgateFactory.computeAddress(recipient);

        address wrapgate = wrapgateFactory.deploy(recipient);

        assertEq(wrapgate, computed, "deployed address");
    }

    function test_DeployPutsWrapgateAtComputedAddress() external {
        address computed = wrapgateFactory.computeAddress(recipient);

        wrapgateFactory.deploy(recipient);

        _assertWrapgateCode(computed);
    }

    function test_DeployIsPermissionless() external {
        vm.prank(stranger);
        address wrapgate = wrapgateFactory.deploy(recipient);

        _assertWrapgateCode(wrapgate);
    }

    function test_DeploySetsWrapgateImmutables() external {
        Wrapgate wrapgate = Wrapgate(wrapgateFactory.deploy(recipient));

        assertEq(address(wrapgate.STETH()), address(stETH), "STETH");
        assertEq(address(wrapgate.WSTETH()), address(wstETH), "WSTETH");
        assertEq(wrapgate.RECIPIENT(), recipient, "RECIPIENT");
        assertEq(wrapgate.TREASURY(), treasury, "TREASURY");
    }

    function test_DeploySeedsWrapgateRoles() external {
        Wrapgate wrapgate = Wrapgate(wrapgateFactory.deploy(recipient));

        bytes32 adminRole = wrapgate.DEFAULT_ADMIN_ROLE();

        assertTrue(wrapgate.hasRole(adminRole, admin), "admin role");
        assertTrue(wrapgate.hasRole(RECOVER_ASSETS_ROLE, admin), "admin recoverer");
        assertFalse(wrapgate.hasRole(adminRole, trustedCaller), "trusted caller role");
        assertTrue(wrapgate.hasRole(RECOVER_ASSETS_ROLE, trustedCaller), "trusted caller recoverer");
        assertEq(wrapgate.getRoleMemberCount(adminRole), 1, "admin count");
        assertEq(wrapgate.getRoleMemberCount(RECOVER_ASSETS_ROLE), 2, "recoverer count");
    }

    function test_DeployEmitsEvent() external {
        address computed = wrapgateFactory.computeAddress(recipient);

        vm.expectEmit(address(wrapgateFactory));
        emit WrapgateFactory.WrapgateDeployed(computed, recipient);

        wrapgateFactory.deploy(recipient);
    }

    function test_RevertWhen_ComputeAddressRecipientIsZero() external {
        vm.expectRevert(AssetRecoverer.ZeroAddress.selector);
        wrapgateFactory.computeAddress(address(0));
    }

    function test_ComputeAddressDependsOnRecipient() external view {
        address base = wrapgateFactory.computeAddress(recipient);

        assertNotEq(wrapgateFactory.computeAddress(otherRecipient), base, "recipient");
    }

    function test_RecoverERC20FromFactorySendsToTreasury() external {
        ERC20Mock token = new ERC20Mock();
        token.mint(address(wrapgateFactory), TOKEN_AMOUNT);

        vm.prank(admin);
        wrapgateFactory.recoverERC20(address(token), TOKEN_AMOUNT);

        assertEq(token.balanceOf(treasury), TOKEN_AMOUNT, "treasury balance");
        assertEq(token.balanceOf(address(wrapgateFactory)), 0, "factory balance");
    }

    function test_RevertWhen_TrustedCallerRecoversERC20FromFactory() external {
        ERC20Mock token = new ERC20Mock();
        token.mint(address(wrapgateFactory), TOKEN_AMOUNT);

        vm.prank(trustedCaller);
        vm.expectRevert(_encodeUnauthorized(trustedCaller, RECOVER_ASSETS_ROLE));
        wrapgateFactory.recoverERC20(address(token), TOKEN_AMOUNT);
    }

    /// @dev The same arguments deployed directly give the runtime code the factory must leave behind, immutables
    ///      included.
    function _assertWrapgateCode(address wrapgate_) private {
        Wrapgate directWrapgate = new Wrapgate(address(wstETH), recipient, admin, trustedCaller, treasury);

        assertEq(wrapgate_.code, address(directWrapgate).code, "runtime code");
    }

    function _encodeUnauthorized(address account, bytes32 role) private pure returns (bytes memory) {
        bytes4 selector = IAccessControl.AccessControlUnauthorizedAccount.selector;
        return abi.encodeWithSelector(selector, account, role);
    }

    /// @dev The same CREATE2 inputs through the forge cheatcode, independent of the factory's own formula.
    function _computeCreate2Address(address recipient_) private view returns (address) {
        bytes32 zeroSalt;
        bytes32 initCodeHash = keccak256(
            bytes.concat(
                type(Wrapgate).creationCode, abi.encode(address(wstETH), recipient_, admin, trustedCaller, treasury)
            )
        );
        return vm.computeCreate2Address(zeroSalt, initCodeHash, address(wrapgateFactory));
    }
}
