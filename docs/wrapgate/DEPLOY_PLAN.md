# WrapgateFactory mainnet deploy plan: Rewards Share Program

This plan covers the Rewards Share Program factory only. A `WrapgateFactory` is tied to one committee through its immutable `trustedCaller`, so another committee needs its own factory and its own plan.

- Commit: `3f1d05d7928f23751153fed01f9b25ce58245d7a`
- Deployed on 2026-12-22, `WrapgateFactory`: [`0xDDBA0243f1e46283A67EAAa50f08672e739D363B`](https://etherscan.io/address/0xDDBA0243f1e46283A67EAAa50f08672e739D363B)
- Deployed on 2026-12-22, `Wrapgate` for recipient `0xCE32D238876f1Dfb9f196e4D47Cfa9fF3a29F337`: [`0x8Afc7b4611a1b50055c7FBaAEd6336655618DDe9`](https://etherscan.io/address/0x8Afc7b4611a1b50055c7FBaAEd6336655618DDe9)

# Parameters

| Param                                        | Mainnet                                      |
| -------------------------------------------- | -------------------------------------------- |
| `wstETH`                                     | `0x7f39C581F595B53c5cb19bD0b3f8dA6c935E2Ca0` |
| `admin` (Voting)                             | `0x2e59A20f205bB85a89C53f1936454680651E618e` |
| `trustedCaller` (Rewards Share committee ms) | `0xe2A682A9722354D825d1BbDF372cC86B2ea82c8C` |
| `treasury` (Agent)                           | `0x3e40D73EB977Dc6a537aF587D48316feE66E9C8c` |

# Pre-checks

```shell
git diff 3f1d05d7928f23751153fed01f9b25ce58245d7a 28c81fe -- src lib script foundry.toml foundry.lock remappings.txt justfile
```

- [x] Deployer EOA `0x738FADb2bCCd248aA2E71D6189b365aCcf1e08b3` funded
- [x] The `git diff` between the pinned commit and `28c81fe`, the commit deployed from, prints nothing
- [x] `.env` has `RPC_URL_1` and `ETHERSCAN_API_KEY`, `GITHUB_API_TOKEN` is at hand
- [x] `diffyscan` installed, [lidofinance/diffyscan](https://github.com/lidofinance/diffyscan) at `c39893db016e744cba9faa792566337a2dfc4ebe`
- [x] `state-mate` checkout available, [lidofinance/state-mate](https://github.com/lidofinance/state-mate) at `7ba30665894ac3a9e317f91109a67ff9b200c3f5`

# Deploy on mainnet fork

```shell
just make-fork 1
```

```shell
export RPC_URL_1=http://127.0.0.1:8545

just deploy-factory 1 --unlocked --sender 0x738FADb2bCCd248aA2E71D6189b365aCcf1e08b3

cast call <factory> 'WSTETH()(address)' --rpc-url 1
cast call <factory> 'ADMIN()(address)' --rpc-url 1
cast call <factory> 'TRUSTED_CALLER()(address)' --rpc-url 1
cast call <factory> 'TREASURY()(address)' --rpc-url 1

# DEFAULT_ADMIN_ROLE
cast call <factory> 'getRoleMembers(bytes32)(address[])' 0x0000000000000000000000000000000000000000000000000000000000000000 --rpc-url 1
# RECOVER_ASSETS_ROLE
cast call <factory> 'getRoleMembers(bytes32)(address[])' 0xd4cb61a4abf3863039a5ac7249ae631a208955810a7363aa807745d38321ce81 --rpc-url 1
```

- [x] Script runs without errors and prints `WrapgateFactory: <factory>`
- [x] `WSTETH`, `ADMIN`, `TRUSTED_CALLER` and `TREASURY` match the parameters
- [x] `getRoleMembers` returns `[0x2e59A20f205bB85a89C53f1936454680651E618e]` for both roles
- [x] Stop anvil, remove `broadcast/DeployWrapgateFactory.s.sol/1/`, `git status` is clean

# Deploy on mainnet

```shell
just deploy-factory 1 --account <name> --verify
```

- [x] Script runs without errors, Etherscan verification timed out in the queue and passed later
- [x] `0xDDBA0243f1e46283A67EAAa50f08672e739D363B` shows as verified on Etherscan

# Post-deployment

```shell
forge verify-bytecode 0xDDBA0243f1e46283A67EAAa50f08672e739D363B WrapgateFactory --rpc-url 1 \
  --constructor-args 0x7f39C581F595B53c5cb19bD0b3f8dA6c935E2Ca0 0x2e59A20f205bB85a89C53f1936454680651E618e 0xe2A682A9722354D825d1BbDF372cC86B2ea82c8C 0x3e40D73EB977Dc6a537aF587D48316feE66E9C8c
```

- [x] Creation and runtime code match with status full
- [x] `0xDDBA0243f1e46283A67EAAa50f08672e739D363B` set in `configs/wrapgate/mainnet/config.yaml` of [lidofinance/diffyscan](https://github.com/lidofinance/diffyscan) and `configs/lido/mainnet/lido-et.yaml` of [lidofinance/state-mate](https://github.com/lidofinance/state-mate)

From the diffyscan checkout, with `REMOTE_RPC_URL`, `ETHERSCAN_EXPLORER_TOKEN` and `GITHUB_API_TOKEN` set:

```shell
uv run diffyscan configs/wrapgate/mainnet/config.yaml
```

- [x] Every source file is identical to the pinned commit, OpenZeppelin files to v5.6.1
- [x] Bytecode matches with no diffs

From the state-mate checkout, with `ETH_RPC_URL` and `ETHERSCAN_TOKEN` set:

```shell
yarn start configs/lido/mainnet/lido-et.yaml -o l1/WrapgateFactoryRewardsShare
```

- [x] All checks passed, none failed
- [x] Deployments table in [`src/wrapgate/README.md`](../../src/wrapgate/README.md) updated
- [x] `broadcast/DeployWrapgateFactory.s.sol/1/run-latest.json` committed
- [x] PRs with the configs opened in [lidofinance/diffyscan](https://github.com/lidofinance/diffyscan) and [lidofinance/state-mate](https://github.com/lidofinance/state-mate)
