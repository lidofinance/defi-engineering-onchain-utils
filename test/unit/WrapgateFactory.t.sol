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
    address internal treasury = makeAddr("treasury");
    address internal recipient = makeAddr("recipient");
    address internal otherRecipient = makeAddr("otherRecipient");
    address internal committee = makeAddr("committee");
    address internal secondCommittee = makeAddr("secondCommittee");
    address internal stranger = makeAddr("stranger");

    address[] internal recoverers;

    WrapgateFactory internal wrapgateFactory;

    function setUp() public {
        recoverers.push(committee);

        wrapgateFactory = new WrapgateFactory(stETH, wstETH, treasury);

        vm.label(address(wrapgateFactory), "wrapgateFactory");
    }

    function test_RevertWhen_StETHIsZero() external {
        vm.expectRevert(AssetRecoverer.ZeroAddress.selector);
        new WrapgateFactory(address(0), wstETH, treasury);
    }

    function test_RevertWhen_WstETHIsZero() external {
        vm.expectRevert(AssetRecoverer.ZeroAddress.selector);
        new WrapgateFactory(stETH, address(0), treasury);
    }

    function test_RevertWhen_TreasuryIsZero() external {
        vm.expectRevert(AssetRecoverer.ZeroAddress.selector);
        new WrapgateFactory(stETH, wstETH, address(0));
    }

    function test_ConstructorSetsImmutables() external view {
        assertEq(wrapgateFactory.STETH(), stETH, "STETH");
        assertEq(wrapgateFactory.WSTETH(), wstETH, "WSTETH");
        assertEq(wrapgateFactory.TREASURY(), treasury, "TREASURY");
    }

    function test_ConstructorSeedsRoles() external view {
        assertTrue(wrapgateFactory.hasRole(wrapgateFactory.DEFAULT_ADMIN_ROLE(), treasury), "treasury admin");
        assertTrue(wrapgateFactory.hasRole(RECOVER_ASSETS_ROLE, treasury), "treasury recoverer");
        assertEq(wrapgateFactory.getRoleMemberCount(RECOVER_ASSETS_ROLE), 1, "recoverer count");
    }

    function test_RevertWhen_DeployRecipientIsZero() external {
        vm.expectRevert(AssetRecoverer.ZeroAddress.selector);
        wrapgateFactory.deploy(address(0), recoverers);
    }

    function test_RevertWhen_DeployRecoverersNotAscending() external {
        address[] memory descending = _sortAscending(committee, secondCommittee);
        (descending[0], descending[1]) = (descending[1], descending[0]);

        vm.expectRevert(WrapgateFactory.RecoverersNotAscending.selector);
        wrapgateFactory.deploy(recipient, descending);
    }

    function test_RevertWhen_AlreadyDeployed() external {
        address wrapgate = wrapgateFactory.deploy(recipient, recoverers);

        vm.expectRevert(abi.encodeWithSelector(WrapgateFactory.AlreadyDeployed.selector, wrapgate));
        wrapgateFactory.deploy(recipient, recoverers);
    }

    function test_DeployMatchesComputeAddress() external {
        address computed = wrapgateFactory.computeAddress(recipient, recoverers);

        // The same CREATE2 inputs through the forge cheatcode, independent of the factory's own formula
        bytes32 zeroSalt;
        bytes32 initCodeHash = keccak256(
            bytes.concat(type(Wrapgate).creationCode, abi.encode(stETH, wstETH, recipient, treasury, recoverers))
        );
        address expected = vm.computeCreate2Address(zeroSalt, initCodeHash, address(wrapgateFactory));

        address wrapgate = wrapgateFactory.deploy(recipient, recoverers);

        assertEq(wrapgate, computed, "computeAddress");
        assertEq(wrapgate, expected, "create2 address");
        assertGt(wrapgate.code.length, 0, "code size");
    }

    function test_DeployedWrapgateIsConfigured() external {
        Wrapgate wrapgate = Wrapgate(wrapgateFactory.deploy(recipient, recoverers));

        assertEq(address(wrapgate.STETH()), stETH, "STETH");
        assertEq(address(wrapgate.WSTETH()), wstETH, "WSTETH");
        assertEq(wrapgate.RECIPIENT(), recipient, "RECIPIENT");
        assertEq(wrapgate.TREASURY(), treasury, "TREASURY");
        assertTrue(wrapgate.hasRole(wrapgate.DEFAULT_ADMIN_ROLE(), treasury), "treasury admin");
        assertTrue(wrapgate.hasRole(RECOVER_ASSETS_ROLE, treasury), "treasury recoverer");
        assertTrue(wrapgate.hasRole(RECOVER_ASSETS_ROLE, committee), "committee recoverer");
        assertEq(wrapgate.getRoleMemberCount(RECOVER_ASSETS_ROLE), 2, "recoverer count");
    }

    function test_DeployWithEmptyRecoverers() external {
        address[] memory noRecoverers;

        address computed = wrapgateFactory.computeAddress(recipient, noRecoverers);

        Wrapgate wrapgate = Wrapgate(wrapgateFactory.deploy(recipient, noRecoverers));

        assertEq(address(wrapgate), computed, "computeAddress");
        assertTrue(wrapgate.hasRole(RECOVER_ASSETS_ROLE, treasury), "treasury recoverer");
        assertEq(wrapgate.getRoleMemberCount(RECOVER_ASSETS_ROLE), 1, "recoverer count");
    }

    function test_DeployWithTwoRecoverers() external {
        address[] memory twoRecoverers = _sortAscending(committee, secondCommittee);

        address computed = wrapgateFactory.computeAddress(recipient, twoRecoverers);

        Wrapgate wrapgate = Wrapgate(wrapgateFactory.deploy(recipient, twoRecoverers));

        assertEq(address(wrapgate), computed, "computeAddress");
        assertTrue(wrapgate.hasRole(RECOVER_ASSETS_ROLE, committee), "committee recoverer");
        assertTrue(wrapgate.hasRole(RECOVER_ASSETS_ROLE, secondCommittee), "second committee recoverer");
        assertEq(wrapgate.getRoleMemberCount(RECOVER_ASSETS_ROLE), 3, "recoverer count");
    }

    function test_DeployIsPermissionless() external {
        address computed = wrapgateFactory.computeAddress(recipient, recoverers);

        vm.prank(stranger);
        address wrapgate = wrapgateFactory.deploy(recipient, recoverers);

        assertEq(wrapgate, computed, "computeAddress");
    }

    function test_DeployEmitsEvent() external {
        address computed = wrapgateFactory.computeAddress(recipient, recoverers);

        vm.expectEmit(address(wrapgateFactory));
        emit WrapgateFactory.WrapgateDeployed(computed, recipient, recoverers);

        wrapgateFactory.deploy(recipient, recoverers);
    }

    function test_RevertWhen_ComputeAddressRecipientIsZero() external {
        vm.expectRevert(AssetRecoverer.ZeroAddress.selector);
        wrapgateFactory.computeAddress(address(0), recoverers);
    }

    function test_RevertWhen_ComputeAddressRecovererIsZero() external {
        address[] memory zeroRecoverer = new address[](1);

        vm.expectRevert(WrapgateFactory.RecoverersNotAscending.selector);
        wrapgateFactory.computeAddress(recipient, zeroRecoverer);
    }

    function test_RevertWhen_ComputeAddressRecoverersDescending() external {
        address[] memory descending = _sortAscending(committee, secondCommittee);
        (descending[0], descending[1]) = (descending[1], descending[0]);

        vm.expectRevert(WrapgateFactory.RecoverersNotAscending.selector);
        wrapgateFactory.computeAddress(recipient, descending);
    }

    function test_RevertWhen_ComputeAddressRecoverersDuplicate() external {
        address[] memory duplicate = new address[](2);
        duplicate[0] = committee;
        duplicate[1] = committee;

        vm.expectRevert(WrapgateFactory.RecoverersNotAscending.selector);
        wrapgateFactory.computeAddress(recipient, duplicate);
    }

    function test_ComputeAddressDependsOnEveryArgument() external view {
        address base = wrapgateFactory.computeAddress(recipient, recoverers);

        address[] memory twoRecoverers = _sortAscending(committee, secondCommittee);

        assertNotEq(wrapgateFactory.computeAddress(otherRecipient, recoverers), base, "recipient");
        assertNotEq(wrapgateFactory.computeAddress(recipient, twoRecoverers), base, "recoverers");
    }

    function test_RecoverERC20FromFactorySendsToTreasury() external {
        ERC20Mock token = new ERC20Mock();
        token.mint(address(wrapgateFactory), TOKEN_AMOUNT);

        vm.prank(treasury);
        wrapgateFactory.recoverERC20(address(token), TOKEN_AMOUNT);

        assertEq(token.balanceOf(treasury), TOKEN_AMOUNT, "treasury balance");
        assertEq(token.balanceOf(address(wrapgateFactory)), 0, "factory balance");
    }

    function _sortAscending(address first, address second) private pure returns (address[] memory sorted) {
        sorted = new address[](2);
        (sorted[0], sorted[1]) = first < second ? (first, second) : (second, first);
    }
}
