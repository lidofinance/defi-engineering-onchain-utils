set dotenv-load

# Chain id `just make-fork` uses when none is given: 1 for mainnet, 560048 for Hoodi.
default_chain_id := env_var_or_default("CHAIN_ID", "560048")
anvil_rpc_url := "http://127.0.0.1:8545"

# Build with contract sizes, then run the unit tests.
default: build test

# Compile and print contract sizes.
build:
    forge build --sizes

# Unit tests. No network needed.
test *args:
    forge test --match-path 'test/unit/*' {{args}}

# Fork tests. A chain runs when RPC_URL_<chain id> is set and skips otherwise.
test-fork *args:
    forge test --match-path 'test/fork/*' -vvv {{args}}

# Format the sources.
fmt:
    forge fmt

# Formatting and lint checks.
check:
    forge fmt --check
    forge lint

# Local anvil fork of the chain behind RPC_URL_<chain id>, every account impersonated. Leaves a running anvil alone.
make-fork chain_id=default_chain_id *args:
    #!/usr/bin/env bash
    set -euo pipefail
    if nc -z -w 1 127.0.0.1 8545 > /dev/null 2>&1
    then
        echo "anvil already listens at {{anvil_rpc_url}}. Make sure it forks chain {{chain_id}} and is in the state you expect."
        exit 0
    fi
    if [ -z "${RPC_URL_{{chain_id}}:-}" ]
    then
        echo "RPC_URL_{{chain_id}} is not set" >&2
        exit 1
    fi
    exec anvil --fork-url "${RPC_URL_{{chain_id}}}" --port 8545 --auto-impersonate {{args}}

# Deploy the factory on chain_id. args carry the signer and verification flags, for example --account <name> --verify, or --unlocked --sender <address> on a local fork.
deploy-factory chain_id *args:
    forge script script/wrapgate/DeployWrapgateFactory.s.sol --rpc-url {{chain_id}} --broadcast {{args}}

# Deploy a Wrapgate on chain_id and print the add-recipient calldata. Reads WRAPGATE_FACTORY, RECIPIENT, RECOVERERS and TITLE.
deploy-wrapgate chain_id *args:
    forge script script/wrapgate/DeployWrapgate.s.sol --rpc-url {{chain_id}} --broadcast {{args}}
