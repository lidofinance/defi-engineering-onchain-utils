# Wrapgate. Audit scope

## Quick summary

- [Specification](https://github.com/lidofinance/defi-engineering-onchain-utils/blob/feat/add-wrapgate/docs/wrapgate/SPEC.md)
- [Project repo](https://github.com/lidofinance/defi-engineering-onchain-utils)
- Branch [`feat/add-wrapgate`](https://github.com/lidofinance/defi-engineering-onchain-utils/tree/feat/add-wrapgate)
- Written in [Solidity 0.8.37](https://github.com/ethereum/solidity/tree/v0.8.37), EVM version `osaka`, `via_ir`, optimizer at 20 000 runs
- Developed in [Foundry 1.8.3](https://github.com/foundry-rs/foundry/releases/tag/v1.8.3)
- Depends on [OpenZeppelin Contracts 5.6.1](https://github.com/OpenZeppelin/openzeppelin-contracts/tree/v5.6.1) for `AccessControlEnumerable`, `ReentrancyGuardTransient`, `SafeERC20` and `Address`

**Final commit**: [3f1d05d7928f23751153fed01f9b25ce58245d7a](https://github.com/lidofinance/defi-engineering-onchain-utils/pull/1/commits/3f1d05d7928f23751153fed01f9b25ce58245d7a)

## Context

The Lido DAO distributes the stETH allocated to its Rewards Share program through Easy Track. The Rewards Share committee multisig, the trusted caller of the program's factories, creates a top-up motion, LDO holders can object during its objection period, and on enactment Aragon Finance transfers the stETH from the DAO treasury to each recipient. Some recipients cannot account for a rebasing balance and need the payout in wstETH.

Wrapgate adds a wstETH payout without changing Easy Track. A Wrapgate is a small contract deployed for one recipient and added to the program's allowed recipients registry in that recipient's place. Top-up motions pay it stETH like any other recipient, and a permissionless call then wraps the stETH and passes the wstETH on to the recipient. The deployed Easy Track contracts, the registry, its limit and the Finance permission stay as they are.

### Core mechanics

**`Wrapgate`** is the contract that stands in for a recipient. Its configuration, the tokens, the recipient and the treasury, is immutable. The constructor takes wstETH and reads stETH from it. Access control is role based through `AssetRecoverer`. The admin and the trusted caller of the program's factories hold `RECOVER_ASSETS_ROLE` from deployment, and the admin alone administers it. Role membership is the only mutable state, and there is no owner, no setter and no upgrade path. Permissionless `wrapAndForward()` wraps the whole stETH balance into wstETH and transfers the wstETH to the recipient. `recoverStETHShares()` moves every stETH share the contract holds to the treasury and needs `RECOVER_ASSETS_ROLE`.

**`WrapgateFactory`** deploys Wrapgates with CREATE2 through the permissionless `deploy(recipient)`. The constructor arguments are part of the init code, so each recipient has exactly one Wrapgate address, and `computeAddress(recipient)` returns it before deployment. The factory holds the wstETH, admin, trusted caller and treasury addresses as immutables, passes them to every Wrapgate and keeps no record of its deployments.

**`AssetRecoverer`** is the abstract base of both contracts. Its constructor stores the treasury as an immutable and grants `DEFAULT_ADMIN_ROLE` and `RECOVER_ASSETS_ROLE` to the admin. `recoverERC20` and `recoverEther` send to the treasury and need the role. Every function that moves assets is `nonReentrant`.

On mainnet the admin is the Aragon Voting contract, the trusted caller is the Rewards Share committee multisig and the treasury is the Aragon Agent. The trusted caller creates the top-up motions and can recover assets from a Wrapgate without a vote. Granting or revoking the role, and recovering from the factory, takes a DAO vote.

## Scope

- [`Wrapgate`](https://github.com/lidofinance/defi-engineering-onchain-utils/blob/3f1d05d7928f23751153fed01f9b25ce58245d7a/src/wrapgate/Wrapgate.sol)
- [`WrapgateFactory`](https://github.com/lidofinance/defi-engineering-onchain-utils/blob/3f1d05d7928f23751153fed01f9b25ce58245d7a/src/wrapgate/WrapgateFactory.sol)
- [`AssetRecoverer`](https://github.com/lidofinance/defi-engineering-onchain-utils/blob/3f1d05d7928f23751153fed01f9b25ce58245d7a/src/common/AssetRecoverer.sol)

Total new LOC: **~115**, excluding comments and blank lines.
