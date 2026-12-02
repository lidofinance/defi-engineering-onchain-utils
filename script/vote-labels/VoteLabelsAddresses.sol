// SPDX-FileCopyrightText: 2026 Lido <info@lido.fi>
// SPDX-License-Identifier: GPL-3.0
pragma solidity 0.8.37;

import {HOODI_CHAIN_ID, MAINNET_CHAIN_ID, lidoAddresses} from "script/LidoAddresses.sol";

/**
 * @notice VoteLabels addresses of one network, shared by the scripts. Each Aragon Voting gets its own VoteLabels:
 *         mainnet has the DAO Voting, Hoodi also has `testVoting`.
 */
struct VoteLabelsAddresses {
    address voting;
    address testVoting;
    address admin;
}

/// @notice Returns the VoteLabels addresses for `chainId_`. `voting` comes from `lidoAddresses`, which reverts for a
///         chain other than mainnet and Hoodi.
function voteLabelsAddresses(uint256 chainId_) pure returns (VoteLabelsAddresses memory addresses) {
    addresses.voting = lidoAddresses(chainId_).voting;
    if (chainId_ == MAINNET_CHAIN_ID) {
        addresses.admin = 0x0B18dC85216A5e531b6e25B342F66DdF84fA5Fcd;
    } else if (chainId_ == HOODI_CHAIN_ID) {
        addresses.testVoting = 0x15379d72Ec5Ff5635F5148d6e0F4a4Dcf8756636;
        addresses.admin = 0x418B816A7c3ecA151A31d98e30aa7DAa33aBf83A;
    }
}

/// @notice Whether `voting` is a Voting of `addresses` that gets a VoteLabels.
function isKnownVoting(VoteLabelsAddresses memory addresses, address voting) pure returns (bool) {
    return voting != address(0) && (voting == addresses.voting || voting == addresses.testVoting);
}
