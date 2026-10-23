// SPDX-FileCopyrightText: 2026 Lido <info@lido.fi>
// SPDX-License-Identifier: GPL-3.0
pragma solidity 0.8.37;

import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {Test} from "forge-std/Test.sol";

import {HOODI_CHAIN_ID, LidoAddresses, MAINNET_CHAIN_ID, lidoAddresses} from "script/LidoAddresses.sol";
import {IStETH} from "src/interfaces/IStETH.sol";
import {Wrapgate} from "src/wrapgate/Wrapgate.sol";
import {WrapgateFactory} from "src/wrapgate/WrapgateFactory.sol";

/// @notice The stETH functions the fork tests call beyond `IStETH`.
interface IStETHFork is IStETH {
    function submit(address referral_) external payable returns (uint256);
    function getSharesByPooledEth(uint256 ethAmount_) external view returns (uint256);
}

/**
 * @notice Shared body of the fork tests. One concrete contract per chain names its chain id. The tests run against the
 *         latest block behind `RPC_URL_<chain id>` when that variable is set and skip otherwise.
 */
abstract contract WrapgateForkTest is Test {
    uint256 internal constant STAKE = 16 ether;
    // Odd share count, so the round-up conversion matters
    uint256 internal constant SHARES = 7_777_777_777_777_777_777;
    // Odd stETH amount for the transfer receipt path Finance uses
    uint256 internal constant TOP_UP = 5_555_555_555_555_555_555;

    address internal recipient = makeAddr("recipient");
    address internal committee = makeAddr("committee");

    address[] internal recoverers;

    LidoAddresses internal lido;
    IStETHFork internal stETH;
    IERC20 internal wstETH;
    WrapgateFactory internal wrapgateFactory;
    Wrapgate internal wrapgate;

    function setUp() public {
        string memory rpcUrlEnvVar = string.concat("RPC_URL_", vm.toString(_chainId()));
        string memory rpcUrl = vm.envOr(rpcUrlEnvVar, string(""));
        if (bytes(rpcUrl).length == 0) {
            vm.skip(true, string.concat(rpcUrlEnvVar, " is not set"));
            return;
        }

        vm.createSelectFork(rpcUrl);
        // A URL that points at another chain would otherwise pass with that chain's addresses
        assertEq(block.chainid, _chainId(), "chain id behind the RPC URL");

        lido = lidoAddresses(block.chainid);
        stETH = IStETHFork(lido.stETH);
        wstETH = IERC20(lido.wstETH);
        recoverers.push(committee);

        wrapgateFactory = new WrapgateFactory(lido.stETH, lido.wstETH, lido.agent);
        wrapgate = Wrapgate(wrapgateFactory.deploy(recipient, recoverers));

        vm.label(lido.stETH, "stETH");
        vm.label(lido.wstETH, "wstETH");
        vm.label(lido.agent, "agent");
        vm.label(address(wrapgateFactory), "wrapgateFactory");
        vm.label(address(wrapgate), "wrapgate");
    }

    function testFork_DeployMatchesComputeAddress() external view {
        assertEq(wrapgateFactory.computeAddress(recipient, recoverers), address(wrapgate), "computeAddress");
    }

    function testFork_WrapAndForwardSendsAllSharesAsWstETH() external {
        _fundWrapgateWithShares();

        wrapgate.wrapAndForward();

        assertEq(stETH.sharesOf(address(wrapgate)), 0, "wrapgate shares");
        assertEq(wstETH.balanceOf(address(wrapgate)), 0, "wrapgate wstETH");
        assertEq(wstETH.balanceOf(recipient), SHARES, "recipient wstETH");
    }

    function testFork_WrapAndForwardAfterTransferReceipt() external {
        _stake();

        uint256 expectedShares = stETH.getSharesByPooledEth(TOP_UP);

        stETH.transfer(address(wrapgate), TOP_UP);

        wrapgate.wrapAndForward();

        assertEq(stETH.sharesOf(address(wrapgate)), 0, "wrapgate shares");
        assertEq(wstETH.balanceOf(recipient), expectedShares, "recipient wstETH");
    }

    function testFork_RecoverStETHSharesSendsAllSharesToTreasury() external {
        _fundWrapgateWithShares();

        uint256 agentSharesBefore = stETH.sharesOf(lido.agent);

        vm.prank(committee);
        wrapgate.recoverStETHShares();

        assertEq(stETH.sharesOf(address(wrapgate)), 0, "wrapgate shares");
        assertEq(stETH.sharesOf(lido.agent) - agentSharesBefore, SHARES, "agent shares");
    }

    function _fundWrapgateWithShares() private {
        _stake();

        stETH.transferShares(address(wrapgate), SHARES);
    }

    function _stake() private {
        vm.deal(address(this), STAKE);

        stETH.submit{value: STAKE}(address(0));
    }

    function _chainId() internal pure virtual returns (uint256);
}

/// @notice Mainnet fork, `RPC_URL_1`.
contract WrapgateMainnetForkTest is WrapgateForkTest {
    function _chainId() internal pure override returns (uint256) {
        return MAINNET_CHAIN_ID;
    }
}

/// @notice Hoodi fork, `RPC_URL_560048`.
contract WrapgateHoodiForkTest is WrapgateForkTest {
    function _chainId() internal pure override returns (uint256) {
        return HOODI_CHAIN_ID;
    }
}
