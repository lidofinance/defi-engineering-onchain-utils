# Defi Engineering Onchain Utilities

A hub for small standalone onchain code: utilities, adapters and helpers around the protocol and DAO operations.

## Utilities

- [Wrapgate](src/wrapgate/README.md): per-partner stETH recipient for Easy Track payouts that forwards wstETH.

Code shared between utilities lives in `src/common`, the asset recovery base, and `src/interfaces`, the Lido token interfaces.

## Development

Requires [Foundry](https://getfoundry.sh). [just](https://github.com/casey/just) is optional, every recipe is one forge command and both forms are listed. Dependencies are git submodules, so clone with `--recurse-submodules` or run `git submodule update --init` after cloning.

Chains are identified by chain id everywhere: `1` for mainnet, `560048` for Hoodi. Copy `.env.example` to `.env` and fill `RPC_URL_<chain id>` for each chain you use, the Etherscan key and the default fork chain. forge and just load the file on their own, and each `RPC_URL_<chain id>` doubles as the `--rpc-url` alias of its chain.

| Task | just | forge |
|---|---|---|
| Build with contract sizes | `just build` | `forge build --sizes` |
| Unit tests | `just test` | `forge test --match-path 'test/unit/*'` |
| Fork tests, every chain whose RPC URL is set | `just test-fork` | `forge test --match-path 'test/fork/*' -vvv` |
| Format | `just fmt` | `forge fmt` |
| Format and lint check | `just check` | `forge fmt --check && forge lint` |
| Local anvil fork of `CHAIN_ID`, Hoodi by default | `just make-fork` | `anvil --fork-url $RPC_URL_560048 --port 8545 --auto-impersonate` |
| Local anvil fork of mainnet | `just make-fork 1` | `anvil --fork-url $RPC_URL_1 --port 8545 --auto-impersonate` |

`just` alone builds and runs the unit tests. Deployment commands are documented with each utility.
