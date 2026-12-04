// SPDX-FileCopyrightText: 2026 Lido <info@lido.fi>
// SPDX-License-Identifier: GPL-3.0
pragma solidity 0.8.37;

import {Script, console} from "forge-std/Script.sol";

import {VoteLabelsAddresses, isKnownVoting, voteLabelsAddresses} from "script/vote-labels/VoteLabelsAddresses.sol";
import {VoteLabels} from "src/vote-labels/VoteLabels.sol";

/**
 * @title SafeSetVoteLabels
 * @notice Prints the transaction the admin Safe sends to set `label` on `voteIds`.
 * @dev Reads `VOTE_LABELS` from the environment and checks that it carries the addresses of the current chain. Runs
 *      the call as the admin first, so a vote id that does not exist yet fails here and not in the Safe.
 */
contract SafeSetVoteLabels is Script {
    error UnexpectedVoteLabels(address voteLabels);

    function run(uint256[] calldata voteIds, VoteLabels.Label label) external {
        VoteLabels voteLabels = VoteLabels(vm.envAddress("VOTE_LABELS"));
        _checkVoteLabels(voteLabels);

        bytes memory data = abi.encodeCall(VoteLabels.setVoteLabels, (voteIds, label));
        vm.prank(voteLabels.ADMIN());
        (bool success, bytes memory result) = address(voteLabels).call(data);
        if (!success) {
            assembly {
                revert(add(result, 32), mload(result))
            }
        }

        console.log("Safe:", voteLabels.ADMIN());
        console.log("To:", address(voteLabels));
        console.log("Data:");
        console.logBytes(data);
    }

    /// @dev A lookalike contract would take the Safe's signature for a call that labels nothing.
    function _checkVoteLabels(VoteLabels voteLabels_) private view {
        VoteLabelsAddresses memory addresses = voteLabelsAddresses(block.chainid);
        bool expected =
            isKnownVoting(addresses, address(voteLabels_.VOTING())) && voteLabels_.ADMIN() == addresses.admin;
        if (!expected) revert UnexpectedVoteLabels(address(voteLabels_));
    }
}
