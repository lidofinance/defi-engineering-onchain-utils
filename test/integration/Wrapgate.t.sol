// SPDX-FileCopyrightText: 2026 Lido <info@lido.fi>
// SPDX-License-Identifier: GPL-3.0
pragma solidity 0.8.37;

import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {Test} from "forge-std/Test.sol";

import {LidoAddresses, MAINNET_CHAIN_ID, lidoAddresses} from "script/LidoAddresses.sol";
import {Wrapgate} from "src/wrapgate/Wrapgate.sol";
import {WrapgateFactory} from "src/wrapgate/WrapgateFactory.sol";
import {IStETHFork} from "test/interfaces/IStETHFork.sol";

/// @notice The Easy Track functions the test calls.
interface IEasyTrack {
    struct Motion {
        uint256 id;
        address evmScriptFactory;
        address creator;
        uint256 duration;
        uint256 startDate;
        uint256 snapshotBlock;
        uint256 objectionsThreshold;
        uint256 objectionsAmount;
        bytes32 evmScriptHash;
    }

    event MotionEnacted(uint256 indexed _motionId);

    function createMotion(address _evmScriptFactory, bytes memory _evmScriptCallData) external returns (uint256);
    function enactMotion(uint256 _motionId, bytes memory _evmScriptCallData) external;
    function motionDuration() external view returns (uint256);
    function getMotions() external view returns (Motion[] memory);
}

/// @notice The allowed recipients registry functions the test reads.
interface IAllowedRecipientsRegistry {
    function isRecipientAllowed(address _recipient) external view returns (bool);
    function isUnderSpendableBalance(uint256 _payoutAmount, uint256 _motionDuration) external view returns (bool);
}

/// @notice The trusted caller getter of the program factories, from Easy Track's `TrustedCaller`.
interface ITrustedCaller {
    function trustedCaller() external view returns (address);
}

/**
 * @notice Payout of the Rewards Share stETH program to a Wrapgate through the deployed Easy Track on mainnet. Covers
 *         the add-recipient motion, the top-up motion, enactment after the motion duration, the wrap and the trusted
 *         caller's recovery of an enacted top-up. Runs against the latest block behind `RPC_URL_1` when that variable
 *         is set and skips otherwise.
 */
contract WrapgateIntegrationTest is Test {
    // Easy Track and the Rewards Share stETH program on mainnet
    address internal constant EASY_TRACK = 0xF0211b7660680B49De1A7E9f25C65660F0a13Fea;
    address internal constant REGISTRY = 0xdc7300622948a7AdaF339783F6991F9cdDD79776;
    address internal constant ADD_ALLOWED_RECIPIENT = 0x1F809D2cb72a5Ab13778811742050eDa876129b6;
    address internal constant TOP_UP_ALLOWED_RECIPIENTS = 0xbD08f9D6BF1D25Cc7407E4855dF1d46C2043B3Ea;

    // Odd stETH amount, so the share conversion rounds, and small against the program budget
    uint256 internal constant TOP_UP = 1_111_111_111_111_111_111;
    string internal constant TITLE = "Wrapgate integration test recipient";

    address internal recipient = makeAddr("recipient");
    address internal stranger = makeAddr("stranger");

    LidoAddresses internal lido;
    IStETHFork internal stETH;
    IERC20 internal wstETH;
    IEasyTrack internal easyTrack = IEasyTrack(EASY_TRACK);
    IAllowedRecipientsRegistry internal registry = IAllowedRecipientsRegistry(REGISTRY);
    WrapgateFactory internal wrapgateFactory;
    Wrapgate internal wrapgate;

    function setUp() public {
        string memory rpcUrl = vm.envOr("RPC_URL_1", string(""));
        if (bytes(rpcUrl).length == 0) {
            vm.skip(true, "RPC_URL_1 is not set");
            return;
        }

        vm.createSelectFork(rpcUrl);
        // A URL that points at another chain would otherwise pass with that chain's addresses
        assertEq(block.chainid, MAINNET_CHAIN_ID, "chain id behind the RPC URL");

        lido = lidoAddresses(block.chainid);
        stETH = IStETHFork(lido.stETH);
        wstETH = IERC20(lido.wstETH);

        wrapgateFactory = new WrapgateFactory(lido.stETH, lido.wstETH, lido.voting, lido.trustedCaller, lido.agent);
        wrapgate = Wrapgate(wrapgateFactory.deploy(recipient));

        vm.label(lido.stETH, "stETH");
        vm.label(lido.wstETH, "wstETH");
        vm.label(lido.agent, "agent");
        vm.label(EASY_TRACK, "easyTrack");
        vm.label(lido.trustedCaller, "trustedCaller");
        vm.label(REGISTRY, "registry");
        vm.label(ADD_ALLOWED_RECIPIENT, "addAllowedRecipient");
        vm.label(TOP_UP_ALLOWED_RECIPIENTS, "topUpAllowedRecipients");
        vm.label(address(wrapgateFactory), "wrapgateFactory");
        vm.label(address(wrapgate), "wrapgate");
    }

    function testFork_RecordedTrustedCallerManagesProgramFactories() external view {
        assertEq(ITrustedCaller(ADD_ALLOWED_RECIPIENT).trustedCaller(), lido.trustedCaller, "add-recipient factory");
        assertEq(ITrustedCaller(TOP_UP_ALLOWED_RECIPIENTS).trustedCaller(), lido.trustedCaller, "top-up factory");
    }

    function testFork_RevertWhen_TopUpMotionNamesUnlistedWrapgate() external {
        bytes memory callData = _encodeTopUp(TOP_UP);

        vm.prank(lido.trustedCaller);
        vm.expectRevert("RECIPIENT_NOT_ALLOWED");
        easyTrack.createMotion(TOP_UP_ALLOWED_RECIPIENTS, callData);
    }

    function testFork_AddRecipientMotionListsWrapgate() external {
        _allowWrapgate();

        assertTrue(registry.isRecipientAllowed(address(wrapgate)), "isRecipientAllowed");
    }

    function testFork_TopUpMotionEnactsAndWrapForwardsWstETH() external {
        _skipWhenBudgetCannotCover(TOP_UP);

        _allowWrapgate();

        bytes memory callData = _encodeTopUp(TOP_UP);
        uint256 motionsBefore = easyTrack.getMotions().length;

        uint256 motionId = _createMotion(TOP_UP_ALLOWED_RECIPIENTS, callData);

        _passMotionDuration();

        uint256 expectedShares = stETH.getSharesByPooledEth(TOP_UP);

        vm.expectEmit(EASY_TRACK);
        emit IEasyTrack.MotionEnacted(motionId);

        easyTrack.enactMotion(motionId, callData);

        assertEq(stETH.sharesOf(address(wrapgate)), expectedShares, "wrapgate shares");
        assertEq(easyTrack.getMotions().length, motionsBefore, "motions count");

        vm.expectEmit(address(wrapgate));
        emit Wrapgate.WrappedAndForwarded(stETH.getPooledEthBySharesRoundUp(expectedShares), expectedShares);

        vm.prank(stranger);
        wrapgate.wrapAndForward();

        assertEq(stETH.sharesOf(address(wrapgate)), 0, "wrapgate shares after wrap");
        assertEq(wstETH.balanceOf(address(wrapgate)), 0, "wrapgate wstETH");
        assertEq(wstETH.balanceOf(recipient), expectedShares, "recipient wstETH");
    }

    function testFork_TrustedCallerRecoversEnactedTopUpBeforeWrap() external {
        _skipWhenBudgetCannotCover(TOP_UP);

        _allowWrapgate();

        bytes memory callData = _encodeTopUp(TOP_UP);

        uint256 motionId = _createMotion(TOP_UP_ALLOWED_RECIPIENTS, callData);

        _passMotionDuration();

        uint256 expectedShares = stETH.getSharesByPooledEth(TOP_UP);

        easyTrack.enactMotion(motionId, callData);

        uint256 agentSharesBefore = stETH.sharesOf(lido.agent);

        vm.expectEmit(address(wrapgate));
        emit Wrapgate.StETHSharesRecovered(expectedShares);

        vm.prank(lido.trustedCaller);
        wrapgate.recoverStETHShares();

        assertEq(stETH.sharesOf(address(wrapgate)), 0, "wrapgate shares");
        assertEq(stETH.sharesOf(lido.agent) - agentSharesBefore, expectedShares, "agent shares");
        assertEq(wstETH.balanceOf(recipient), 0, "recipient wstETH");
    }

    /// @dev The same check the top-up factory runs, so an exhausted program budget skips the test with a reason.
    function _skipWhenBudgetCannotCover(uint256 amount) private {
        vm.skip(
            !registry.isUnderSpendableBalance(amount, easyTrack.motionDuration()),
            "Rewards Share budget cannot cover the top-up at this block"
        );
    }

    function _allowWrapgate() private {
        bytes memory callData = abi.encode(address(wrapgate), TITLE);

        uint256 motionId = _createMotion(ADD_ALLOWED_RECIPIENT, callData);

        _passMotionDuration();

        easyTrack.enactMotion(motionId, callData);
    }

    function _createMotion(address factory, bytes memory callData) private returns (uint256 motionId) {
        vm.prank(lido.trustedCaller);
        motionId = easyTrack.createMotion(factory, callData);
    }

    function _passMotionDuration() private {
        vm.warp(vm.getBlockTimestamp() + easyTrack.motionDuration());
    }

    function _encodeTopUp(uint256 amount) private view returns (bytes memory) {
        address[] memory recipients = new address[](1);
        uint256[] memory amounts = new uint256[](1);
        recipients[0] = address(wrapgate);
        amounts[0] = amount;

        return abi.encode(recipients, amounts);
    }
}
