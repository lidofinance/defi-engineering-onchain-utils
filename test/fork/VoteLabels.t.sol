// SPDX-FileCopyrightText: 2026 Lido <info@lido.fi>
// SPDX-License-Identifier: GPL-3.0
pragma solidity 0.8.37;

import {Test} from "forge-std/Test.sol";

import {HOODI_CHAIN_ID, MAINNET_CHAIN_ID} from "script/LidoAddresses.sol";
import {VoteLabelsAddresses, voteLabelsAddresses} from "script/vote-labels/VoteLabelsAddresses.sol";
import {IVoting, VoteLabels} from "src/vote-labels/VoteLabels.sol";

interface ISafe {
    function getOwners() external view returns (address[] memory);
    function getThreshold() external view returns (uint256);
}

/**
 * @notice Shared body of the fork tests. One concrete contract per chain names its chain id. The tests run against the
 *         latest block behind `RPC_URL_<chain id>` when that variable is set and skip otherwise.
 */
abstract contract VoteLabelsForkTest is Test {
    VoteLabelsAddresses internal addresses;
    VoteLabels internal voteLabels;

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

        addresses = voteLabelsAddresses(block.chainid);
        voteLabels = new VoteLabels(addresses.voting, addresses.admin);

        vm.label(addresses.voting, "voting");
        vm.label(addresses.admin, "admin");
        vm.label(address(voteLabels), "voteLabels");
    }

    function testFork_ConstructorStartsFilteringAtVotesLength() external view {
        assertEq(address(voteLabels.VOTING()), addresses.voting, "VOTING");
        assertEq(voteLabels.ADMIN(), addresses.admin, "ADMIN");
        assertEq(voteLabels.FIRST_FILTERED_VOTE_ID(), IVoting(addresses.voting).votesLength(), "FIRST_FILTERED_VOTE_ID");
    }

    function testFork_TestVotingGetsItsOwnInstance() external {
        if (addresses.testVoting == address(0)) {
            vm.skip(true, "no test Voting on this chain");
            return;
        }

        VoteLabels testVoteLabels = new VoteLabels(addresses.testVoting, addresses.admin);

        assertEq(
            testVoteLabels.FIRST_FILTERED_VOTE_ID(),
            IVoting(addresses.testVoting).votesLength(),
            "FIRST_FILTERED_VOTE_ID"
        );
    }

    function testFork_AdminIsSafe() external view {
        ISafe safe = ISafe(addresses.admin);

        assertGt(addresses.admin.code.length, 0, "admin code");
        assertGt(safe.getThreshold(), 0, "threshold");
        assertGt(safe.getOwners().length, 0, "owners");
    }

    // VoteLabels rejects ids at or above `votesLength`, which holds only if the Voting numbers votes from zero
    function testFork_VoteIdsRunBelowVotesLength() external view {
        uint256 votesLength = IVoting(addresses.voting).votesLength();

        (bool lastExists,) = addresses.voting.staticcall(abi.encodeWithSignature("getVote(uint256)", votesLength - 1));
        (bool nextExists,) = addresses.voting.staticcall(abi.encodeWithSignature("getVote(uint256)", votesLength));

        assertTrue(lastExists, "last vote id");
        assertFalse(nextExists, "next vote id");
    }

    function _chainId() internal pure virtual returns (uint256);
}

/// @notice Mainnet fork, `RPC_URL_1`.
contract VoteLabelsMainnetForkTest is VoteLabelsForkTest {
    function _chainId() internal pure override returns (uint256) {
        return MAINNET_CHAIN_ID;
    }
}

/// @notice Hoodi fork, `RPC_URL_560048`.
contract VoteLabelsHoodiForkTest is VoteLabelsForkTest {
    function _chainId() internal pure override returns (uint256) {
        return HOODI_CHAIN_ID;
    }
}
