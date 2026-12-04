# How to whitelist a vote

To whitelist a vote, the admin Safe sets its label in VoteLabels to `Verified`.

| | Mainnet |
| --- | --- |
| VoteLabels | `0x8dB97fbb4d7468c264DA42F0544c53bACCBD0a42` |
| Admin Safe | `0x0B18dC85216A5e531b6e25B342F66DdF84fA5Fcd` |
| Voting | `0x2e59A20f205bB85a89C53f1936454680651E618e` |

Labels: `0` None, `1` Verified, `2` Flagged.

## 1. Wait for the vote

You can label a vote only after someone creates it on Voting. A label on a future id reverts with `VoteNotFound`. Take the vote id once the vote is onchain.

## 2. Build the transaction

Run in this repo:

```shell
VOTE_LABELS=0x8dB97fbb4d7468c264DA42F0544c53bACCBD0a42 just set-label-tx 1 '[<voteId>]' 1
```

The script checks the VoteLabels address and runs the call as the Safe. It prints `Safe`, `To` and `Data`, or reverts if the vote does not exist yet.

Create a transaction in the admin Safe with `To` and `Data` from the output and value `0`.

## 3. Check before signing

- Safe is `0x0B18dC85216A5e531b6e25B342F66DdF84fA5Fcd`
- `To` is `0x8dB97fbb4d7468c264DA42F0544c53bACCBD0a42`
- Value is `0`
- `Data` decodes to the vote id and label `1`:

```shell
cast calldata-decode 'setVoteLabels(uint256[],uint8)' <data>
```

You get the list of vote ids, then the label.

## 4. Check after execution

```shell
cast call 0x8dB97fbb4d7468c264DA42F0544c53bACCBD0a42 'getVoteLabel(uint256)(uint8)' <voteId> --rpc-url 1
```

You should get `1`.
