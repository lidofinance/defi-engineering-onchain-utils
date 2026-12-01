# VoteLabels mainnet deploy plan

- Commit: `81d7bc2b57d70a0ef72be46766cfae2670ff77a9`

# Parameters

| Param                      | Mainnet                                      |
| -------------------------- | -------------------------------------------- |
| `Voting`                   | `0x2e59A20f205bB85a89C53f1936454680651E618e` |
| `admin` (DeFi Tech dev ms) | `0x0B18dC85216A5e531b6e25B342F66DdF84fA5Fcd` |
| VoteLabels                 | `0x8dB97fbb4d7468c264DA42F0544c53bACCBD0a42` |

# Pre-checks

- [x] Deployer EOA `0x738FADb2bCCd248aA2E71D6189b365aCcf1e08b3` funded
- [x] Repo is at the pinned commit
- [x] Internal review passed, 2026-11-26, swissarmytowel

# Deploy on mainnet fork

```shell
just make-fork 1
```

```shell
export RPC_URL_1=http://127.0.0.1:8545

just deploy-vote-labels 1 --unlocked --sender <DEPLOYER>

cast call <voteLabels> 'VOTING()(address)' --rpc-url 1
cast call <voteLabels> 'ADMIN()(address)' --rpc-url 1
cast call <voteLabels> 'FIRST_FILTERED_VOTE_ID()(uint256)' --rpc-url 1
```

- [x] Script runs without errors, `VOTING` and `ADMIN` match the parameters
- [x] Stop anvil, remove `broadcast/DeployVoteLabels.s.sol/1/`, `git status` is clean

# Deploy on mainnet

```shell
just deploy-vote-labels 1 --account <name> --verify

cast call <voteLabels> 'FIRST_FILTERED_VOTE_ID()(uint256)' --rpc-url 1
```

- [x] Script runs without errors
- [x] Onchain `FIRST_FILTERED_VOTE_ID` equals the printed one. If higher, every id from the printed value up to the onchain value reads as `Verified`.

# Post-deployment

```shell
forge verify-bytecode 0x8dB97fbb4d7468c264DA42F0544c53bACCBD0a42 VoteLabels --rpc-url 1 \
  --constructor-args 0x2e59A20f205bB85a89C53f1936454680651E618e 0x0B18dC85216A5e531b6e25B342F66DdF84fA5Fcd
```

- [x] Creation and runtime code match with status full
- [x] Deployments table in [`src/vote-labels/README.md`](../../src/vote-labels/README.md) updated
- [x] `broadcast/DeployVoteLabels.s.sol/1/run-latest.json` committed
