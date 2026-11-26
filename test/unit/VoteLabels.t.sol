// SPDX-FileCopyrightText: 2026 Lido <info@lido.fi>
// SPDX-License-Identifier: GPL-3.0
pragma solidity 0.8.37;

import {Test} from "forge-std/Test.sol";
import {IVoting, VoteLabels} from "src/vote-labels/VoteLabels.sol";

contract VotingMock is IVoting {
    uint256 public votesLength;

    constructor(uint256 votesLength_) {
        votesLength = votesLength_;
    }

    function newVote() external returns (uint256 voteId) {
        voteId = votesLength++;
    }
}

contract VoteLabelsTest is Test {
    uint256 internal constant VOTES_BEFORE_DEPLOY = 10;

    VotingMock internal voting;
    VoteLabels internal labels;
    address internal admin = makeAddr("admin");
    address internal stranger = makeAddr("stranger");

    event VoteLabelSet(uint256 indexed voteId, VoteLabels.Label label);

    function setUp() public {
        voting = new VotingMock(VOTES_BEFORE_DEPLOY);
        labels = new VoteLabels(address(voting), admin);
    }

    function test_constructor_setsImmutables() public view {
        assertEq(address(labels.VOTING()), address(voting));
        assertEq(labels.ADMIN(), admin);
        assertEq(labels.FIRST_FILTERED_VOTE_ID(), VOTES_BEFORE_DEPLOY);
    }

    function test_constructor_revertsOnZeroVoting() public {
        vm.expectRevert(VoteLabels.ZeroAddress.selector);
        new VoteLabels(address(0), admin);
    }

    function test_constructor_revertsOnZeroAdmin() public {
        vm.expectRevert(VoteLabels.ZeroAddress.selector);
        new VoteLabels(address(voting), address(0));
    }

    function test_getVoteLabel_defaults() public {
        uint256 newVoteId = voting.newVote();

        assertEq(uint8(labels.getVoteLabel(0)), uint8(VoteLabels.Label.Verified));
        assertEq(uint8(labels.getVoteLabel(VOTES_BEFORE_DEPLOY - 1)), uint8(VoteLabels.Label.Verified));
        assertEq(uint8(labels.getVoteLabel(newVoteId)), uint8(VoteLabels.Label.None));
        assertEq(uint8(labels.getVoteLabel(newVoteId + 1)), uint8(VoteLabels.Label.None));
        assertEq(uint8(labels.getVoteLabel(type(uint256).max)), uint8(VoteLabels.Label.None));
    }

    function test_setVoteLabel_labelsNewVoteAndEmits() public {
        uint256 voteId = voting.newVote();

        vm.expectEmit(address(labels));
        emit VoteLabelSet(voteId, VoteLabels.Label.Verified);
        vm.prank(admin);
        labels.setVoteLabel(voteId, VoteLabels.Label.Verified);

        assertEq(uint8(labels.getVoteLabel(voteId)), uint8(VoteLabels.Label.Verified));
    }

    function test_setVoteLabel_noneRevokesLabel() public {
        uint256 voteId = voting.newVote();
        vm.startPrank(admin);

        labels.setVoteLabel(voteId, VoteLabels.Label.Flagged);
        assertEq(uint8(labels.getVoteLabel(voteId)), uint8(VoteLabels.Label.Flagged));

        labels.setVoteLabel(voteId, VoteLabels.Label.None);
        assertEq(uint8(labels.getVoteLabel(voteId)), uint8(VoteLabels.Label.None));
        vm.stopPrank();
    }

    function test_setVoteLabel_overridesAndRestoresPreDeployDefault() public {
        uint256 voteId = VOTES_BEFORE_DEPLOY - 1;
        vm.startPrank(admin);

        labels.setVoteLabel(voteId, VoteLabels.Label.Flagged);
        assertEq(uint8(labels.getVoteLabel(voteId)), uint8(VoteLabels.Label.Flagged));

        labels.setVoteLabel(voteId, VoteLabels.Label.None);
        assertEq(uint8(labels.getVoteLabel(voteId)), uint8(VoteLabels.Label.Verified));
        vm.stopPrank();
    }

    function test_setVoteLabel_repeatingLabelSucceeds() public {
        uint256 voteId = voting.newVote();
        vm.startPrank(admin);
        labels.setVoteLabel(voteId, VoteLabels.Label.Verified);

        vm.expectEmit(address(labels));
        emit VoteLabelSet(voteId, VoteLabels.Label.Verified);
        labels.setVoteLabel(voteId, VoteLabels.Label.Verified);
        vm.stopPrank();
    }

    function test_setVoteLabel_revertsForNonAdmin() public {
        uint256 voteId = voting.newVote();
        vm.expectRevert(VoteLabels.NotAdmin.selector);
        vm.prank(stranger);
        labels.setVoteLabel(voteId, VoteLabels.Label.Verified);
    }

    function test_setVoteLabel_futureIdBecomesLabellableOnceCreated() public {
        uint256 voteId = voting.votesLength();
        vm.prank(admin);
        vm.expectRevert(abi.encodeWithSelector(VoteLabels.VoteNotFound.selector, voteId));
        labels.setVoteLabel(voteId, VoteLabels.Label.Verified);

        voting.newVote();
        vm.prank(admin);
        labels.setVoteLabel(voteId, VoteLabels.Label.Verified);
        assertEq(uint8(labels.getVoteLabel(voteId)), uint8(VoteLabels.Label.Verified));
    }

    function test_setVoteLabels_labelsEachVoteAndEmits() public {
        uint256[] memory ids = new uint256[](3);
        ids[0] = voting.newVote();
        ids[1] = 0;
        ids[2] = voting.newVote();

        vm.prank(admin);
        for (uint256 i = 0; i < ids.length; ++i) {
            vm.expectEmit(address(labels));
            emit VoteLabelSet(ids[i], VoteLabels.Label.Flagged);
        }
        labels.setVoteLabels(ids, VoteLabels.Label.Flagged);

        for (uint256 i = 0; i < ids.length; ++i) {
            assertEq(uint8(labels.getVoteLabel(ids[i])), uint8(VoteLabels.Label.Flagged));
        }
    }

    function test_setVoteLabels_revertsForNonAdmin() public {
        uint256[] memory ids = new uint256[](1);
        ids[0] = voting.newVote();
        vm.expectRevert(VoteLabels.NotAdmin.selector);
        vm.prank(stranger);
        labels.setVoteLabels(ids, VoteLabels.Label.Flagged);
    }

    function test_setVoteLabels_futureIdRevertsWholeBatch() public {
        uint256[] memory ids = new uint256[](2);
        ids[0] = voting.newVote();
        ids[1] = voting.votesLength();

        vm.expectRevert(abi.encodeWithSelector(VoteLabels.VoteNotFound.selector, ids[1]));
        vm.prank(admin);
        labels.setVoteLabels(ids, VoteLabels.Label.Flagged);

        assertEq(uint8(labels.getVoteLabel(ids[0])), uint8(VoteLabels.Label.None));
    }

    function test_getVoteLabels_mixedIds() public {
        uint256 verifiedId = voting.newVote();
        uint256 flaggedId = voting.newVote();
        uint256 unlabelledId = voting.newVote();
        vm.startPrank(admin);
        labels.setVoteLabel(verifiedId, VoteLabels.Label.Verified);
        labels.setVoteLabel(flaggedId, VoteLabels.Label.Flagged);
        vm.stopPrank();

        uint256[] memory ids = new uint256[](5);
        ids[0] = flaggedId;
        ids[1] = 0;
        ids[2] = unlabelledId;
        ids[3] = verifiedId;
        ids[4] = type(uint256).max;

        VoteLabels.Label[] memory result = labels.getVoteLabels(ids);

        assertEq(result.length, 5);
        assertEq(uint8(result[0]), uint8(VoteLabels.Label.Flagged));
        assertEq(uint8(result[1]), uint8(VoteLabels.Label.Verified));
        assertEq(uint8(result[2]), uint8(VoteLabels.Label.None));
        assertEq(uint8(result[3]), uint8(VoteLabels.Label.Verified));
        assertEq(uint8(result[4]), uint8(VoteLabels.Label.None));
    }
}
