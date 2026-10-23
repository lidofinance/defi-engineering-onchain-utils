# Wrapgate

A stETH recipient for Easy Track payouts that hands the partner wstETH.

Easy Track top-up motions pay allowed recipients in stETH. The registry limit counts raw token units, so a wstETH payout cannot share a stETH budget, and paying wstETH directly would need new Easy Track factories, a DAO vote and a Finance permission change. Wrapgate leaves the deployed Easy Track contracts as they are. The committee adds a Wrapgate to the registry as an ordinary stETH recipient. The Wrapgate wraps what it receives and forwards the wstETH to the partner.

## Contracts

- `Wrapgate`: one per partner. stETH, wstETH, recipient and treasury are immutables. `wrapAndForward()` wraps the whole stETH balance and transfers the wstETH minted to the recipient. `recoverStETHShares()` moves every stETH share to the treasury. Inherits `AssetRecoverer`.
- `WrapgateFactory`: deploys Wrapgates with CREATE2 and a zero salt. The constructor arguments are part of the init code, so `computeAddress(recipient, recoverers)` returns the address before deployment, and it reverts for arguments `deploy` would reject. Recoverers are strictly ascending, so every set of recoverers has one address. Inherits `AssetRecoverer`, so tokens sent to the factory by mistake reach the treasury as well.
- `AssetRecoverer` in `src/common`: `recoverERC20(token, amount)` and `recoverEther()` send to `TREASURY` and need `RECOVER_ASSETS_ROLE`. The treasury holds `DEFAULT_ADMIN_ROLE` and `RECOVER_ASSETS_ROLE`. The recoverers passed at deployment hold `RECOVER_ASSETS_ROLE`.

## Flow

1. Deploy the Wrapgate for the partner through the factory. Deploy before the add-recipient motion, so the `WrapgateDeployed` event records the recipient and the recoverers on chain and the checklist below can read the deployed contract.
2. The committee adds the Wrapgate address to the allowed recipients registry with the usual add-recipient motion.
3. Top-up motions pay stETH to the Wrapgate like any other recipient.
4. Anyone calls `wrapAndForward()`. The partner receives wstETH.

`wrapAndForward()` reverts when the Wrapgate holds no stETH shares. The stETH amount passed to wstETH is `getPooledEthBySharesRoundUp(shares)`. wstETH mints the share value of that amount and stETH moves the same number of shares, so a successful call forwards exactly the shares held as wstETH. At a share rate below one, never seen on mainnet, the call can revert with `BALANCE_EXCEEDED` for some share counts. The shares stay recoverable through `recoverStETHShares()`.

## Trust and roles

- `TREASURY`, the Lido DAO Agent on mainnet, is the only destination for recovered assets and the only role admin.
- The recoverers, the committee multisig for the Rewards Share program, can send any asset held by a Wrapgate to the treasury, including stETH that has not been wrapped yet.
- `wrapAndForward()` is permissionless. A partner who wraps right after each enactment leaves no window to recover the stETH, so treat enactment as final. The control that works is cancelling the top-up motion during its objection period. Recovery after enactment is best effort, and a pending Safe transaction is public long before it is broadcast.
- `wrapAndForward()` forwards only the wstETH it mints. Stray wstETH goes to the treasury through `recoverERC20`, like every asset other than stETH.
- No upgrades, no setters, no owner.

## Deployments

| Contract | Network | Address |
|---|---|---|
| `WrapgateFactory` | mainnet | not deployed yet |
| `WrapgateFactory` | Hoodi | not deployed yet |

Rewards Share stETH program: registry `0xdc7300622948a7AdaF339783F6991F9cdDD79776`, trusted caller `0xe2A682A9722354D825d1BbDF372cC86B2ea82c8C`.

## Committee checklist for an add-recipient motion

Run every check against the factory address recorded above, taken from this repository, never from the partner or from a `WrapgateDeployed` event.

- The recipient address in the motion equals `computeAddress(partner, [committee])` on the recorded factory.
- The Wrapgate is deployed: the address holds code, `RECIPIENT()` is the partner and `getRoleMembers(RECOVER_ASSETS_ROLE)` is the treasury and the committee.
- The recipient is not the factory address.
- The partner address was confirmed through the usual channel.
- The motion title names the partner and says wstETH.

## Operations

- Call `wrapAndForward()` after each top-up enactment. Anyone may call it, partners included.
- To return stETH to the treasury, call `recoverStETHShares()`. It moves every share and takes no amount, so a rebase between signing and execution changes nothing. `recoverERC20(stETH, amount)` converts the amount to shares at execution time instead: after a positive rebase it leaves shares behind, after a negative one it reverts.
- stETH that lands on the computed address before deployment is reachable once the Wrapgate is deployed with the same recipient and recoverers. Deploy first anyway, see the flow.

## Scripts

`chain_id` is `1` for mainnet or `560048` for Hoodi. It is the `--rpc-url` alias, resolved from `RPC_URL_<chain id>`, and `script/LidoAddresses.sol` selects the Lido addresses by the same id. Verification uses `ETHERSCAN_API_KEY` and is requested with `--verify`. The signer comes from the forge flags after the chain id, for example `--account <name>` or `--ledger`. Each command is shown as the just recipe and as the forge command it runs.

Deploy the factory with the Lido addresses of the chain:

```shell
just deploy-factory 560048 --account <name> --verify

forge script script/wrapgate/DeployWrapgateFactory.s.sol --rpc-url 560048 --broadcast --account <name> --verify
```

Deploy a Wrapgate and print the add-recipient motion calldata. `RECOVERERS` is comma separated, strictly ascending and never empty. The script checks that the factory carries the Lido addresses of the chain. For a Wrapgate that already exists the same command skips the broadcast and prints the calldata again.

```shell
WRAPGATE_FACTORY=<factory> RECIPIENT=<partner> RECOVERERS=<committee> TITLE="<title>" \
  just deploy-wrapgate 560048 --account <name> --verify

WRAPGATE_FACTORY=<factory> RECIPIENT=<partner> RECOVERERS=<committee> TITLE="<title>" \
  forge script script/wrapgate/DeployWrapgate.s.sol --rpc-url 560048 --broadcast --account <name> --verify
```

### Local fork

`just make-fork` starts anvil on port 8545 with a fork of `CHAIN_ID` from `.env`, Hoodi unless set, with every account impersonated. `just make-fork 1` forks mainnet. When an anvil already listens on the port the recipe leaves it alone. The fork is the same chain behind another URL, so in a second shell point the chain's variable at it for the commands that follow. Deploy from anvil's first account, then rehearse a top-up as the Agent and wrap:

```shell
just make-fork
anvil --fork-url $RPC_URL_560048 --port 8545 --auto-impersonate

export RPC_URL_560048=http://127.0.0.1:8545
just deploy-factory 560048 --unlocked --sender 0xf39Fd6e51aad88F6F4ce6aB8827279cffFb92266
forge script script/wrapgate/DeployWrapgateFactory.s.sol --rpc-url 560048 --broadcast --unlocked --sender 0xf39Fd6e51aad88F6F4ce6aB8827279cffFb92266

cast send <stETH> "transfer(address,uint256)" <wrapgate> <amount> --rpc-url 560048 --unlocked --from <agent>
cast send <wrapgate> "wrapAndForward()" --rpc-url 560048 --unlocked --from 0xf39Fd6e51aad88F6F4ce6aB8827279cffFb92266
```

With the variable pointed at the fork, `just test-fork` runs that chain's suite against it as well.

## Fork tests

`test/fork/Wrapgate.t.sol` runs against the latest block of every chain whose `RPC_URL_<chain id>` is set and skips the others. Each suite checks that the chain id behind its URL is the one it expects.

```shell
RPC_URL_1=<url> RPC_URL_560048=<url> just test-fork

RPC_URL_1=<url> RPC_URL_560048=<url> forge test --match-path 'test/fork/*' -vvv
```
