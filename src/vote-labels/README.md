# VoteLabels

Public list of labels for Lido DAO onchain votes. Each Aragon Voting gets its own `VoteLabels`, and its admin sets one of three labels on a vote: `None`, `Verified` or `Flagged`.

## Contract

`VOTING`, `ADMIN` and `FIRST_FILTERED_VOTE_ID` are immutables. The constructor sets `FIRST_FILTERED_VOTE_ID` to `VOTING.votesLength()`, so it splits the votes in two:

- A vote below `FIRST_FILTERED_VOTE_ID` was created before deployment. It reads as `Verified` until `ADMIN` labels it, and setting `None` on it restores `Verified`.
- A vote from `FIRST_FILTERED_VOTE_ID` onward reads as `None` until `ADMIN` labels it.

`ADMIN` labels one vote with `setVoteLabel` or several with `setVoteLabels`, and only votes that already exist on `VOTING`. Vote ids are sequential, so a label on a future id would pass to whoever creates that vote. A batch with one future id reverts as a whole. `getVoteLabel` and `getVoteLabels` return the effective labels.

The contract reads nothing from Voting except `votesLength` and cannot affect any vote. Labels do not represent a position of the Lido DAO or Lido contributors on any vote.

## Deployments

| Voting                                                    | Network | Admin                                        | VoteLabels                                   |
| --------------------------------------------------------- | ------- | -------------------------------------------- | -------------------------------------------- |
| `0x2e59A20f205bB85a89C53f1936454680651E618e`              | mainnet | `0x0B18dC85216A5e531b6e25B342F66DdF84fA5Fcd` | not deployed yet                             |
| `0x49B3512c44891bef83F8967d075121Bd1b07a01B`              | Hoodi   | `0x418B816A7c3ecA151A31d98e30aa7DAa33aBf83A` | `0x6CEece915Ca2745c172Dcf446ff36D8e7fD46c7c` |
| `0x15379d72Ec5Ff5635F5148d6e0F4a4Dcf8756636`, test Voting | Hoodi   | `0x418B816A7c3ecA151A31d98e30aa7DAa33aBf83A` | `0x264aEc065Ce1598642bd93479E384D7Ce277Bb8c` |

[`script/LidoAddresses.sol`](../../script/LidoAddresses.sol) holds the Voting addresses. [`script/vote-labels/VoteLabelsAddresses.sol`](../../script/vote-labels/VoteLabelsAddresses.sol) holds the test Voting and the admins.

## Scripts

Deploy VoteLabels for the chain's Voting, mainnet or Hoodi. For Hoodi's test Voting, set `VOTING` to its address. Any other `VOTING` makes the script revert with `UnexpectedVoting`.

```shell
just deploy-vote-labels 560048 --account <name> --verify

forge script script/vote-labels/DeployVoteLabels.s.sol --rpc-url 560048 --broadcast --account <name> --verify
```

The script prints `FIRST_FILTERED_VOTE_ID` from its simulation. If someone creates a vote between the simulation and the deploy transaction, the onchain value ends up higher, and that vote reads as `Verified`. `None` cannot undo this, so `Flagged` is the only label that changes it. After the deploy, read the onchain value. Every id from the printed value up to, but not including, the onchain value is such a vote:

```shell
cast call <voteLabels> 'FIRST_FILTERED_VOTE_ID()(uint256)' --rpc-url 560048
```

To label votes, print the transaction the admin Safe sends. `<label>` is `0` (None), `1` (Verified) or `2` (Flagged). The script reverts unless `VOTE_LABELS` reports the chain's Voting and admin. It then runs the call as the admin, so a vote id that does not exist yet fails here and not in the Safe. The output lists the Safe address, then `To` and `Data` for the transaction.

```shell
VOTE_LABELS=<voteLabels> just set-label-tx 560048 '[<voteId>,...]' <label>

VOTE_LABELS=<voteLabels> \
  forge script script/vote-labels/SafeSetVoteLabels.s.sol --rpc-url 560048 --sig 'run(uint256[],uint8)' '[<voteId>,...]' <label>
```
