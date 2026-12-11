# Defi Engineering Onchain Utilities

A hub for small standalone onchain code: utilities, adapters and helpers around the protocol and DAO operations.

## Development

Requires [Foundry](https://getfoundry.sh). [just](https://github.com/casey/just) is optional, every recipe is one forge command and both forms are listed. Dependencies are git submodules, so clone with `--recurse-submodules` or run `git submodule update --init` after cloning.

Chains are identified by chain id everywhere, `1` for mainnet and `560048` for Hoodi. Copy `.env.example` to `.env` and fill `RPC_URL_<chain id>` for mainnet, Hoodi or both, the Etherscan key and the default fork chain. forge and just load the file on their own, and each `RPC_URL_<chain id>` doubles as the `--rpc-url` alias of its chain.

| Task                                                          | just                    | forge                                                             |
| ------------------------------------------------------------- | ----------------------- | ----------------------------------------------------------------- |
| Build with contract sizes                                     | `just build`            | `forge build --sizes`                                             |
| Every test suite                                              | `just test`             | `forge test`                                                      |
| Unit tests                                                    | `just test-unit`        | `FOUNDRY_PROFILE=unit forge test`                                 |
| Fork tests on mainnet and Hoodi, each when its RPC URL is set | `just test-fork`        | `FOUNDRY_PROFILE=fork forge test -vvv`                            |
| Integration tests on a mainnet fork                           | `just test-integration` | `FOUNDRY_PROFILE=integration forge test -vvv`                     |
| Fork tests, then integration tests                            | `just test-rpc`         | the two commands above                                            |
| Format                                                        | `just fmt`              | `forge fmt`                                                       |
| Format and lint check                                         | `just check`            | `forge fmt --check && forge lint`                                 |
| Local anvil fork of `CHAIN_ID`, Hoodi by default              | `just make-fork`        | `anvil --fork-url $RPC_URL_560048 --port 8545 --auto-impersonate` |
| Local anvil fork of mainnet                                   | `just make-fork 1`      | `anvil --fork-url $RPC_URL_1 --port 8545 --auto-impersonate`      |

`just` alone builds and runs the unit tests. Deployment commands are documented with each utility.

Each suite is a Foundry profile selected with `FOUNDRY_PROFILE`, a bare `forge test` runs all of them. The Tests workflow has two jobs. The unit job checks formatting, builds and runs the unit suite. The integration job runs the mainnet fork suite and the integration suite with the `RPC_URL_1` repository secret and fails when it is missing, so a skipped suite never passes unnoticed. The Hoodi fork suite is a local check before a Hoodi deploy, run with `RPC_URL_560048` set.
