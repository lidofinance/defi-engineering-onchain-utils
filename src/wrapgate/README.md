# Wrapgate

Receives Easy Track stETH top-ups and forwards them as wstETH to a fixed recipient.

Easy Track top-up motions pay allowed recipients in stETH. The registry limit counts raw token units, so a wstETH payout cannot share a stETH budget, and paying wstETH directly needs new Easy Track factories, a DAO vote and a Finance permission change. Wrapgate leaves the deployed Easy Track contracts as they are. The trusted caller adds a Wrapgate to the registry like any other allowed recipient. The Wrapgate wraps what it receives and forwards the wstETH to its recipient.

## Contracts

- `Wrapgate` is deployed once per recipient. wstETH, recipient and treasury are immutables, and stETH is read from wstETH at deployment. `wrapAndForward()` wraps the whole stETH balance and transfers the wstETH minted to the recipient. `recoverStETHShares()` moves every stETH share to the treasury. It inherits `AssetRecoverer`.
- `WrapgateFactory` deploys Wrapgates with CREATE2 and a zero salt. The constructor arguments are part of the init code, so `computeAddress(recipient)` returns the address before deployment, and it reverts for a zero recipient as `deploy` does. Every recipient has one Wrapgate address. It inherits `AssetRecoverer`, so tokens sent to the factory by mistake reach the treasury like those sent to a Wrapgate.
- `AssetRecoverer` in `src/common` is the base of both. Its `recoverERC20(token, amount)` and `recoverEther()` send to `TREASURY` and need `RECOVER_ASSETS_ROLE`. The admin holds `DEFAULT_ADMIN_ROLE` and `RECOVER_ASSETS_ROLE` and is the only account that can grant the role.

## Flow

1. Deploy the Wrapgate for the recipient through the factory. Deploy before the add-recipient motion, so the `WrapgateDeployed` event records the recipient on chain and the checklist below can read the deployed contract.
2. The trusted caller adds the Wrapgate address to the allowed recipients registry with an add-recipient motion.
3. Top-up motions pay stETH to the Wrapgate like any other recipient.
4. Anyone calls `wrapAndForward()`. The recipient receives wstETH.

`wrapAndForward()` reverts when the Wrapgate holds no stETH shares. The stETH amount passed to wstETH is `getPooledEthBySharesRoundUp(shares)`. wstETH mints the share value of that amount and stETH moves the same number of shares, so a successful call forwards exactly the shares held as wstETH. At a share rate below one, never seen on mainnet, the call can revert with `BALANCE_EXCEEDED` for some share counts. The shares stay recoverable through `recoverStETHShares()`.

## Trust and roles

- `TREASURY`, the Lido DAO Agent on mainnet, is the only destination for recovered assets. The DAO Voting contract holds `DEFAULT_ADMIN_ROLE` and `RECOVER_ASSETS_ROLE` and is the only role admin.
- The Voting contract and the trusted caller hold `RECOVER_ASSETS_ROLE` on every Wrapgate from deployment, so each of them can return any asset held by a Wrapgate to the treasury, stETH that has not been wrapped yet included. On the factory the Voting contract holds the role alone, and it is the only account that grants or revokes the role anywhere.
- `wrapAndForward()` is permissionless. Once a top-up is enacted anyone can wrap in the next block, ahead of any recovery, so treat enactment as final. The control that works is cancelling the top-up motion during its objection period.
- `wrapAndForward()` forwards only the wstETH it mints. Stray wstETH goes to the treasury through `recoverERC20`, like every asset other than stETH.
- No upgrades, no setters, no owner.

## Deployments

| Contract          | Network | Address                                      |
| ----------------- | ------- | -------------------------------------------- |
| `WrapgateFactory` | mainnet | `0xDDBA0243f1e46283A67EAAa50f08672e739D363B` |
| `WrapgateFactory` | Hoodi   | `0x8F85aE8708d82603E3876e52A5bCdf8A2e4257eA` |

The Rewards Share stETH program on mainnet has the registry `0xdc7300622948a7AdaF339783F6991F9cdDD79776` and the trusted caller `0xe2A682A9722354D825d1BbDF372cC86B2ea82c8C`. The Sandbox stETH program on Hoodi has the registry `0x7E33f2192c2cEC339493B9193110BC0510d6CBD2` and the trusted caller `0x418B816A7c3ecA151A31d98e30aa7DAa33aBf83A`. The factory on each chain carries that chain's trusted caller.

## Trusted caller checklist for an add-recipient motion

Take the factory address from the table above and run every check against it. A factory address supplied by the recipient or read from a `WrapgateDeployed` event proves nothing.

- The address in the motion equals `computeAddress(recipient)` on the recorded factory.
- The Wrapgate is deployed. The address holds code, `RECIPIENT()` returns the recipient and `getRoleMembers(RECOVER_ASSETS_ROLE)` lists the Voting contract and the trusted caller only.
- The recipient is not the factory address.
- The recipient address was confirmed directly with the recipient.
- The motion title names the recipient and says wstETH.

## Operations

- Call `wrapAndForward()` after each top-up enactment. Anyone may call it, recipients included. `enactMotion` and `wrapAndForward()` are both permissionless, so the enactor can bundle the two calls in one transaction and leave no stETH waiting on the Wrapgate.
- To return stETH to the treasury, call `recoverStETHShares()` as the trusted caller or through a DAO vote. It moves every share and takes no amount, so a rebase between signing and execution changes nothing. `recoverERC20(stETH, amount)` converts the amount to shares at execution time, so after a positive rebase it leaves shares behind and after a negative one it reverts.
- stETH that lands on the computed address before deployment is reachable once the Wrapgate is deployed for that recipient. Deploy first anyway, see the flow.

## Scripts

`chain_id` is `1` for mainnet or `560048` for Hoodi. It is the `--rpc-url` alias, resolved from `RPC_URL_<chain id>`, and `script/LidoAddresses.sol` selects the Lido addresses by the same id. Verification uses `ETHERSCAN_API_KEY` and is requested with `--verify`. The signer comes from the forge flags after the chain id, for example `--account <name>` or `--ledger`. Each command is shown as the just recipe and as the forge command it runs.

Deploy the factory with the Lido addresses, mainnet or Hoodi. The script checks that the recorded wstETH reports the recorded stETH.

```shell
just deploy-factory 560048 --account <name> --verify

forge script script/wrapgate/DeployWrapgateFactory.s.sol --rpc-url 560048 --broadcast --account <name> --verify
```

Deploy a Wrapgate and print the add-recipient motion calldata. The script checks that the factory carries the Lido addresses. For a Wrapgate that already exists the same command skips the broadcast and prints the calldata again.

```shell
WRAPGATE_FACTORY=<factory> RECIPIENT=<recipient> TITLE="<title>" \
  just deploy-wrapgate 560048 --account <name> --verify

WRAPGATE_FACTORY=<factory> RECIPIENT=<recipient> TITLE="<title>" \
  forge script script/wrapgate/DeployWrapgate.s.sol --rpc-url 560048 --broadcast --account <name> --verify
```

Verify a Wrapgate on Etherscan, for example one deployed from the Etherscan UI. The recipe reads the constructor arguments from the Wrapgate and takes the admin and the trusted caller from the holders of `RECOVER_ASSETS_ROLE`, so run it before any role change.

```shell
just verify-wrapgate 560048 <wrapgate>

forge verify-contract <wrapgate> src/wrapgate/Wrapgate.sol:Wrapgate --chain 560048 --verifier etherscan --watch --retries 10 --delay 30 \
  --constructor-args $(cast abi-encode 'f(address,address,address,address,address)' <wstETH> <recipient> <admin> <trustedCaller> <treasury>)
```

### Local fork

`just make-fork` starts anvil on port 8545 with a fork of `CHAIN_ID` from `.env`, Hoodi unless set, with every account impersonated. `just make-fork 1` forks mainnet. When an anvil already listens on the port the recipe leaves it alone. The fork is the same network behind another URL, so in a second shell point its `RPC_URL_<chain id>` at it for the commands that follow. Deploy the factory and a Wrapgate from anvil's first account, then rehearse a top-up as the Agent and wrap. The deploy steps are the just recipes, their forge forms are listed above.

```shell
just make-fork
```

```shell
export RPC_URL_560048=http://127.0.0.1:8545

just deploy-factory 560048 --unlocked --sender 0xf39Fd6e51aad88F6F4ce6aB8827279cffFb92266

WRAPGATE_FACTORY=<factory> RECIPIENT=<recipient> TITLE="<title>" \
  just deploy-wrapgate 560048 --unlocked --sender 0xf39Fd6e51aad88F6F4ce6aB8827279cffFb92266

cast send <stETH> "transfer(address,uint256)" <wrapgate> <amount> --rpc-url 560048 --unlocked --from <agent>
cast send <wrapgate> "wrapAndForward()" --rpc-url 560048 --unlocked --from 0xf39Fd6e51aad88F6F4ce6aB8827279cffFb92266
```

With the variable pointed at the fork, `just test-fork` runs that chain's suite against the fork.

## Fork tests

`test/fork/Wrapgate.t.sol` runs against the latest block of mainnet and Hoodi, each when its `RPC_URL_<chain id>` is set, and skips the one that is not. Each suite checks that the chain id behind its URL is the one it expects.

```shell
RPC_URL_1=<url> RPC_URL_560048=<url> just test-fork

RPC_URL_1=<url> RPC_URL_560048=<url> FOUNDRY_PROFILE=fork forge test -vvv
```

## Integration tests

`test/integration/Wrapgate.t.sol` runs the payout through the deployed Easy Track on a mainnet fork, behind `RPC_URL_1`. It deploys a Wrapgate, adds it to the Rewards Share registry with the real add-recipient motion, tops it up with the real top-up motion, warps past the motion duration, enacts and wraps. The payout test skips when the program budget at the forked block cannot cover the test amount.

```shell
RPC_URL_1=<url> just test-integration

RPC_URL_1=<url> FOUNDRY_PROFILE=integration forge test -vvv
```
