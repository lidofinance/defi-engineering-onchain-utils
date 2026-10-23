// SPDX-FileCopyrightText: 2026 Lido <info@lido.fi>
// SPDX-License-Identifier: GPL-3.0
pragma solidity 0.8.37;

import {ERC20Mock} from "@openzeppelin/contracts/mocks/token/ERC20Mock.sol";
import {Test} from "forge-std/Test.sol";

import {AssetRecoverer} from "src/common/AssetRecoverer.sol";
import {Wrapgate} from "src/wrapgate/Wrapgate.sol";
import {WrapgateFactory} from "src/wrapgate/WrapgateFactory.sol";

contract WrapgateFactoryTest is Test {
    bytes32 internal constant RECOVER_ASSETS_ROLE = keccak256("RECOVER_ASSETS_ROLE");
    uint256 internal constant TOKEN_AMOUNT = 123 ether;

    address internal stETH = makeAddr("stETH");
    address internal wstETH = makeAddr("wstETH");
    address internal admin = makeAddr("admin");
    address internal treasury = makeAddr("treasury");
    address internal recipient = makeAddr("recipient");
    address internal otherRecipient = makeAddr("otherRecipient");
    address internal stranger = makeAddr("stranger");

    WrapgateFactory internal wrapgateFactory;

    function setUp() public {
        wrapgateFactory = new WrapgateFactory(stETH, wstETH, admin, treasury);

        vm.label(address(wrapgateFactory), "wrapgateFactory");
    }

    function test_RevertWhen_StETHIsZero() external {
        vm.expectRevert(AssetRecoverer.ZeroAddress.selector);
        new WrapgateFactory(address(0), wstETH, admin, treasury);
    }

    function test_RevertWhen_WstETHIsZero() external {
        vm.expectRevert(AssetRecoverer.ZeroAddress.selector);
        new WrapgateFactory(stETH, address(0), admin, treasury);
    }

    function test_RevertWhen_AdminIsZero() external {
        vm.expectRevert(AssetRecoverer.ZeroAddress.selector);
        new WrapgateFactory(stETH, wstETH, address(0), treasury);
    }

    function test_RevertWhen_TreasuryIsZero() external {
        vm.expectRevert(AssetRecoverer.ZeroAddress.selector);
        new WrapgateFactory(stETH, wstETH, admin, address(0));
    }

    function test_ConstructorSetsImmutables() external view {
        assertEq(wrapgateFactory.STETH(), stETH, "STETH");
        assertEq(wrapgateFactory.WSTETH(), wstETH, "WSTETH");
        assertEq(wrapgateFactory.ADMIN(), admin, "ADMIN");
        assertEq(wrapgateFactory.TREASURY(), treasury, "TREASURY");
    }

    function test_ConstructorSeedsRoles() external view {
        assertTrue(wrapgateFactory.hasRole(wrapgateFactory.DEFAULT_ADMIN_ROLE(), admin), "admin role");
        assertTrue(wrapgateFactory.hasRole(RECOVER_ASSETS_ROLE, admin), "admin recoverer");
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

    function test_DeployMatchesComputeAddress() external {
        address computed = wrapgateFactory.computeAddress(recipient);

        // The same CREATE2 inputs through the forge cheatcode, independent of the factory's own formula
        bytes32 zeroSalt;
        bytes32 initCodeHash =
            keccak256(bytes.concat(type(Wrapgate).creationCode, abi.encode(stETH, wstETH, recipient, admin, treasury)));
        address expected = vm.computeCreate2Address(zeroSalt, initCodeHash, address(wrapgateFactory));

        address wrapgate = wrapgateFactory.deploy(recipient);

        assertEq(wrapgate, computed, "computeAddress");
        assertEq(wrapgate, expected, "create2 address");
        assertGt(wrapgate.code.length, 0, "code size");
    }

    function test_DeployedWrapgateIsConfigured() external {
        Wrapgate wrapgate = Wrapgate(wrapgateFactory.deploy(recipient));

        assertEq(address(wrapgate.STETH()), stETH, "STETH");
        assertEq(address(wrapgate.WSTETH()), wstETH, "WSTETH");
        assertEq(wrapgate.RECIPIENT(), recipient, "RECIPIENT");
        assertEq(wrapgate.TREASURY(), treasury, "TREASURY");
        assertTrue(wrapgate.hasRole(wrapgate.DEFAULT_ADMIN_ROLE(), admin), "admin role");
        assertTrue(wrapgate.hasRole(RECOVER_ASSETS_ROLE, admin), "admin recoverer");
        assertEq(wrapgate.getRoleMemberCount(RECOVER_ASSETS_ROLE), 1, "recoverer count");
    }

    function test_DeployIsPermissionless() external {
        address computed = wrapgateFactory.computeAddress(recipient);

        vm.prank(stranger);
        address wrapgate = wrapgateFactory.deploy(recipient);

        assertEq(wrapgate, computed, "computeAddress");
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
}
