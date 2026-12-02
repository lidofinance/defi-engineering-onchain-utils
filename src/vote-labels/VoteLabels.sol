// SPDX-FileCopyrightText: 2026 Lido <info@lido.fi>
// SPDX-License-Identifier: GPL-3.0

pragma solidity 0.8.37;

interface IVoting {
    function votesLength() external view returns (uint256);
}

/**
 * @title VoteLabels
 * @notice Public list of labels for Lido DAO onchain votes.
 * @dev Only `ADMIN` sets labels. Votes created before deployment read as `Verified`
 * unless labelled. The contract only reads `votesLength` from Voting and cannot affect any vote.
 * Labels do not represent a position of the Lido DAO or Lido contributors on any vote.
 */
contract VoteLabels {
    /// @notice Thrown when a constructor argument is the zero address.
    error ZeroAddress();

    /// @notice Thrown when the caller is not `ADMIN`.
    error NotAdmin();

    /**
     * @notice Thrown when the vote id does not exist on `VOTING` yet.
     * @param voteId The requested vote id.
     */
    error VoteNotFound(uint256 voteId);

    /**
     * @notice Emitted on every label write, including writes that repeat the current label.
     * @param voteId Labelled vote id.
     * @param label Stored label. `None` on a vote below `FIRST_FILTERED_VOTE_ID` restores its `Verified` default.
     */
    event VoteLabelSet(uint256 indexed voteId, Label label);

    /// @notice Label of a vote.
    enum Label {
        None, // no label; setting it revokes a label
        Verified,
        Flagged
    }

    /// @notice Aragon Voting whose votes this contract labels.
    IVoting public immutable VOTING;

    /// @notice First vote id created after deployment. Lower ids read as `Verified` unless labelled.
    uint256 public immutable FIRST_FILTERED_VOTE_ID;

    /// @notice The only account allowed to set labels.
    address public immutable ADMIN;

    /// @notice Stored label of each vote. Read through `getVoteLabel`, which applies the `Verified` default.
    mapping(uint256 voteId => Label) private _voteLabels;

    /**
     * @param voting Aragon Voting address.
     * @param admin Account allowed to set labels.
     */
    constructor(address voting, address admin) {
        if (voting == address(0) || admin == address(0)) revert ZeroAddress();
        VOTING = IVoting(voting);
        FIRST_FILTERED_VOTE_ID = IVoting(voting).votesLength();
        ADMIN = admin;
    }

    /**
     * @notice Sets the label of an existing vote. Only `ADMIN` can call it.
     * @param voteId Vote id, below `VOTING.votesLength()`.
     * @param label New label.
     */
    function setVoteLabel(uint256 voteId, Label label) external {
        if (msg.sender != ADMIN) revert NotAdmin();
        _setVoteLabel(voteId, label, VOTING.votesLength());
    }

    /**
     * @notice Sets the same label on several existing votes. Only `ADMIN` can call it.
     * @param voteIds Vote ids in any order, each below `VOTING.votesLength()`.
     * @param label New label for every vote in `voteIds`.
     */
    function setVoteLabels(uint256[] calldata voteIds, Label label) external {
        if (msg.sender != ADMIN) revert NotAdmin();
        uint256 votesLength = VOTING.votesLength();
        for (uint256 i; i < voteIds.length; ++i) {
            _setVoteLabel(voteIds[i], label, votesLength);
        }
    }

    /**
     * @notice Returns the effective label of a vote.
     * @param voteId Vote id. An id that does not exist returns `None`.
     * @return label The stored label, or `Verified` for an unlabelled vote below `FIRST_FILTERED_VOTE_ID`.
     */
    function getVoteLabel(uint256 voteId) public view returns (Label label) {
        label = _voteLabels[voteId];
        if (label == Label.None && voteId < FIRST_FILTERED_VOTE_ID) label = Label.Verified;
    }

    /**
     * @notice Returns the effective labels of several votes in one call.
     * @param voteIds Vote ids, in any order.
     * @return labels `getVoteLabel` for each id, in the same order.
     */
    function getVoteLabels(uint256[] calldata voteIds) external view returns (Label[] memory labels) {
        labels = new Label[](voteIds.length);
        for (uint256 i; i < voteIds.length; ++i) {
            labels[i] = getVoteLabel(voteIds[i]);
        }
    }

    function _setVoteLabel(uint256 voteId, Label label, uint256 votesLength) internal {
        // Vote ids are sequential: a label on a future id would pass to whoever creates that vote.
        if (voteId >= votesLength) revert VoteNotFound(voteId);

        _voteLabels[voteId] = label;
        emit VoteLabelSet(voteId, label);
    }
}
