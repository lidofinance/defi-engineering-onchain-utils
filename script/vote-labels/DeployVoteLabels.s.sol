// SPDX-FileCopyrightText: 2026 Lido <info@lido.fi>
// SPDX-License-Identifier: GPL-3.0
pragma solidity 0.8.37;

import {Script, console} from "forge-std/Script.sol";

import {VoteLabelsAddresses, isKnownVoting, voteLabelsAddresses} from "script/vote-labels/VoteLabelsAddresses.sol";
import {VoteLabels} from "src/vote-labels/VoteLabels.sol";

/**
 * @title DeployVoteLabels
 * @notice Deploys `VoteLabels` with the addresses of the current chain, mainnet or Hoodi. The signer comes from the
 *         forge CLI flags.
 * @dev Reads `VOTING` from the environment, the chain's main Voting when unset. Hoodi's test Voting gets its own
 *      instance with `VOTING` set to it.
 */
contract DeployVoteLabels is Script {
    error UnexpectedVoting(address voting);

    function run() external {
        VoteLabelsAddresses memory addresses = voteLabelsAddresses(block.chainid);

        address voting = vm.envOr("VOTING", addresses.voting);
        if (!isKnownVoting(addresses, voting)) revert UnexpectedVoting(voting);

        vm.startBroadcast();
        VoteLabels voteLabels = new VoteLabels(voting, addresses.admin);
        vm.stopBroadcast();

        console.log("Voting:", voting);
        console.log("VoteLabels:", address(voteLabels));
        console.log("FIRST_FILTERED_VOTE_ID:", voteLabels.FIRST_FILTERED_VOTE_ID());
    }
}
