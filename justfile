set dotenv-load

# Chain id `just make-fork` uses when none is given: 1 for mainnet, 560048 for Hoodi.
default_chain_id := env_var_or_default("CHAIN_ID", "560048")
anvil_rpc_url := "http://127.0.0.1:8545"

# Build with contract sizes, then run the unit tests.
default: build test-unit

# Compile and print contract sizes.
build:
    forge build --sizes

# Every suite. The fork and integration suites run when their RPC URL is set and skip otherwise.
test *args:
    forge test {{args}}

# Unit tests. No network needed.
test-unit *args:
    FOUNDRY_PROFILE=unit forge test {{args}}

# Fork tests. A chain runs when RPC_URL_<chain id> is set and skips otherwise.
test-fork *args:
    FOUNDRY_PROFILE=fork forge test -vvv {{args}}

# Integration tests through the deployed Easy Track on a mainnet fork. Run when RPC_URL_1 is set, skip otherwise.
test-integration *args:
    FOUNDRY_PROFILE=integration forge test -vvv {{args}}

# Every suite that needs an RPC URL: the fork suites, then the integration suite.
test-rpc *args: (test-fork args) (test-integration args)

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

# Deploy a Wrapgate on chain_id and print the add-recipient calldata. Reads WRAPGATE_FACTORY, RECIPIENT and TITLE.
deploy-wrapgate chain_id *args:
    forge script script/wrapgate/DeployWrapgate.s.sol --rpc-url {{chain_id}} --broadcast {{args}}

# Verify a Wrapgate on Etherscan, for example one deployed from the Etherscan UI. Constructor arguments are read from the Wrapgate, the admin and the trusted caller as the first and second holders of RECOVER_ASSETS_ROLE.
verify-wrapgate chain_id wrapgate *args:
    #!/usr/bin/env bash
    set -euo pipefail
    read_wrapgate() { cast call {{wrapgate}} "$@" --rpc-url {{chain_id}}; }
    role=$(cast keccak RECOVER_ASSETS_ROLE)
    wsteth=$(read_wrapgate 'WSTETH()(address)')
    recipient=$(read_wrapgate 'RECIPIENT()(address)')
    admin=$(read_wrapgate 'getRoleMember(bytes32,uint256)(address)' "$role" 0)
    trusted_caller=$(read_wrapgate 'getRoleMember(bytes32,uint256)(address)' "$role" 1)
    treasury=$(read_wrapgate 'TREASURY()(address)')
    forge verify-contract {{wrapgate}} src/wrapgate/Wrapgate.sol:Wrapgate --chain {{chain_id}} --verifier etherscan --watch --retries 10 --delay 30 \
        --constructor-args "$(cast abi-encode 'f(address,address,address,address,address)' "$wsteth" "$recipient" "$admin" "$trusted_caller" "$treasury")" {{args}}
    
# Deploy VoteLabels on chain_id for VOTING, the chain's main Voting when unset. args carry the signer and verification flags, for example --account <name> --verify.
deploy-vote-labels chain_id *args:
    forge script script/vote-labels/DeployVoteLabels.s.sol --rpc-url {{chain_id}} --broadcast {{args}}

# Print the admin Safe transaction that sets label on vote_ids of VOTE_LABELS, for example '[431,432]' 2.
set-label-tx chain_id vote_ids label:
    forge script script/vote-labels/SafeSetVoteLabels.s.sol --rpc-url {{chain_id}} --sig 'run(uint256[],uint8)' '{{vote_ids}}' {{label}}
