# Wrapgate. Specification

## Problem Statement

Rewards Share payouts go out through Easy Track as stETH top-up motions. Some recipients cannot account for a rebasing balance and need their rewards as wstETH. Any institutional recipient can have this limitation, so wstETH payouts have to be a general capability.

Without a wstETH path through Easy Track the payout runs through a multisig that wraps the stETH and sends the wstETH to the recipient. A multisig transfer bypasses Easy Track, so token holders cannot object to it, and every recipient costs one manual operation per payout.

Paying wstETH through Easy Track directly needs a wstETH registry and limit, a top-up factory for them, a Finance permission for wstETH and a DAO vote. The treasury's wstETH balance then has to be refilled by further votes.

Wrapgate moves the conversion out of Easy Track. The deployed Easy Track contracts, the recipients registry, its limit and the Finance permission stay as they are.

### General requirements

1. A wstETH payout is an ordinary stETH top-up motion to an allowed recipient. Easy Track, the registry, the limit and the Finance permission are unchanged.
2. The recipient receives wstETH for every stETH share paid out. No dust stays behind.
3. Each recipient has one Wrapgate. Its address derives from the recipient address, is computable before deployment and is verifiable with one view call.
4. Wrapping is permissionless.
5. Every asset held by a Wrapgate is recoverable to the DAO treasury, and only the DAO and the trusted caller of the program's factories can trigger the recovery.
6. A Wrapgate has no owner, no setters and no upgrade path.

## Proposed solution

`Wrapgate` wraps stETH into wstETH for one recipient. The trusted caller adds it to the recipients registry with an add-recipient motion. Top-up motions pay stETH to the Wrapgate like any other recipient. After enactment anyone calls `wrapAndForward()`. The Wrapgate wraps its whole stETH balance into wstETH and transfers the wstETH to the recipient address fixed at deployment.

`WrapgateFactory` deploys Wrapgates with CREATE2. The constructor arguments are part of the init code, so the address of a recipient's Wrapgate is known before deployment, and one call to `computeAddress` confirms that the address in a motion is the Wrapgate of that recipient.

Both contracts inherit `AssetRecoverer`, a role-gated path that returns any asset held by the contract to the treasury. The DAO Voting contract and the trusted caller hold the role on every Wrapgate, so the trusted caller can return a top-up to the treasury before it is wrapped. On the factory the Voting contract holds it alone.

### New contracts

- `Wrapgate` is deployed once per recipient and holds stETH between enactment and wrap. `wrapAndForward()` wraps every share held and forwards the wstETH to `RECIPIENT`. `recoverStETHShares()` returns every share to `TREASURY`. It inherits `AssetRecoverer`.
- `WrapgateFactory` is a single deployment. `deploy(recipient)` creates the Wrapgate at the address `computeAddress(recipient)` returns. It inherits `AssetRecoverer`, so tokens sent to the factory by mistake reach the treasury like those sent to a Wrapgate.
- `AssetRecoverer` is the abstract base in `src/common`. It defines `RECOVER_ASSETS_ROLE`, the immutable `TREASURY`, `recoverERC20` and `recoverEther`.
- `IStETH` and `IWstETH` extend `IERC20` with the stETH share functions, the wstETH `wrap` and the wstETH `stETH` getter that `Wrapgate` calls.

### Existing infrastructure

- Easy Track provides the `AllowedRecipientsRegistry`, `AddAllowedRecipient` and `TopUpAllowedRecipients` of the Rewards Share stETH program. The registry keys recipients by address and accepts a contract.
- Aragon Finance pays the stETH of each top-up through `newImmediatePayment`.
- Aragon Voting executes DAO votes. It is the admin and a holder of `RECOVER_ASSETS_ROLE` on every Wrapgate and on the factory.
- Aragon Agent is the DAO treasury, the `TREASURY` of every Wrapgate and of the factory and the destination of every recovery.
- The trusted caller of the program's factories, the Rewards Share committee multisig on mainnet, is the one account each factory accepts motions from, set once in the factory. It creates the add-recipient and top-up motions and holds `RECOVER_ASSETS_ROLE` on every Wrapgate.
- stETH is the token Finance pays and wstETH the token the recipient receives.

## In-depth design

### Payout flow

1. The Wrapgate for the recipient is deployed through the factory. Anyone may deploy it. `WrapgateDeployed` records the Wrapgate and the recipient on chain.
2. The trusted caller creates an add-recipient motion for the Wrapgate address. The calldata is `abi.encode(address recipient, string title)` and the title names the recipient and says wstETH. After the objection period the motion is enacted and the registry lists the Wrapgate.
3. Top-up motions list the Wrapgate with a stETH amount. Enactment books the total against the registry limit and Finance transfers the stETH.
4. Anyone calls `wrapAndForward()`. The Wrapgate wraps every stETH share it holds and transfers the minted wstETH to the recipient.

The top-up and the wrap repeat for every payout.

```mermaid
flowchart LR
    TrustedCaller[Trusted caller] -->|top-up motion| EasyTrack[Easy Track]
    EasyTrack -->|enactment after the objection period| Finance[Aragon Finance]
    Finance -->|stETH| Wrapgate
    Anyone -->|"wrapAndForward()"| Wrapgate
    Wrapgate -->|wstETH| Recipient
```

A Finance payment is a stETH transfer of an amount. stETH converts the amount to shares, rounding down, and moves those shares. From then on every step is share based and the amount of the motion plays no further role.

### Share arithmetic

Let `E` be the total pooled ether and `S` the total shares of stETH. `wrapAndForward()` reads `shares`, the share balance of the Wrapgate, and computes

```
amount = getPooledEthBySharesRoundUp(shares) = ceil(shares × E / S)
```

It approves `amount` to wstETH and calls `wrap(amount)`. wstETH mints `getSharesByPooledEth(amount) = floor(amount × S / E)` wstETH to the Wrapgate and pulls `amount` stETH with `transferFrom`, which stETH converts to the same `floor(amount × S / E)` shares.

The amount is at least `shares × E / S`, so the minted count is at least `shares` at any share rate. A count above `shares` exceeds the share balance and the pull reverts inside stETH with `BALANCE_EXCEEDED`, so a call that succeeds wraps exactly `shares` and mints exactly `shares` wstETH. With `E ≥ S` the round-up adds less than one share to the count, so it is exactly `shares` and the call succeeds for any share count from one up. The Wrapgate holds zero shares after the call and the recipient holds `shares` more wstETH.

`WrappedAndForwarded(amount, shares)` is emitted before the approve, the wrap and the transfer, with `shares` as the wstETH amount. The identity above makes the value known in advance.

### Deterministic addresses

The factory deploys with CREATE2 and a zero salt. The constructor arguments are part of the init code, so the init code hash pins wstETH, the recipient, the admin, the trusted caller and the treasury.

```
initCodeHash = keccak256(type(Wrapgate).creationCode ++ abi.encode(WSTETH, recipient, ADMIN, TRUSTED_CALLER, TREASURY))
address      = keccak256(0xff ++ factory ++ bytes32(0) ++ initCodeHash)[12:]
```

Every recipient has exactly one address. `computeAddress` rejects a zero recipient as `deploy` does, so every address it returns is deployable. A second `deploy` with the same arguments reverts with `AlreadyDeployed`. The factory keeps no record of its deployments. The `WrapgateDeployed` log and `computeAddress` are the record.

The salt is zero because the init code hash already carries everything that distinguishes one Wrapgate from another. A salt derived from the recipient encodes the same value a second time and distinguishes nothing more.

Whoever reviews a motion confirms its address with one call to `computeAddress(recipient)` on the factory recorded in the README. The factory address itself comes from that record. A lookalike factory with another admin, trusted caller or treasury deploys Wrapgates that pass every other check while their roles or their recoveries belong to a stranger. The deployment script refuses a factory whose wstETH, admin, trusted caller or treasury differ from the Lido addresses.

### Asset recovery

The recovery functions are the only privileged functions of the two contracts. The `AssetRecoverer` constructor grants `DEFAULT_ADMIN_ROLE` and `RECOVER_ASSETS_ROLE` to the admin, the DAO Voting contract on mainnet, and the `Wrapgate` constructor grants `RECOVER_ASSETS_ROLE` to the trusted caller. The admin and the trusted caller hold the role on every Wrapgate, and the admin alone holds it on the factory. On mainnet the Rewards Share committee multisig can therefore recover from a Wrapgate without a DAO vote. The admin can grant `RECOVER_ASSETS_ROLE` to further accounts through `grantRole`. Every recovery sends to `TREASURY`, the Agent on mainnet.

- `recoverERC20(token, amount)` transfers `amount` of any ERC20 token.
- `recoverEther()` transfers the whole ether balance. The contracts have no `receive` and no `fallback`, so ether reaches them only by a transfer to the address before deployment or by a path that skips the call, such as `selfdestruct` from another contract.
- `recoverStETHShares()` on a Wrapgate transfers every stETH share. It takes no amount, so it stays exact across rebases and at any share rate.

Every function that moves assets is `nonReentrant` through `ReentrancyGuardTransient`, and every event is emitted before the external calls of its function.

## Configuration

Every parameter is an immutable set at deployment. A Wrapgate reads `STETH` from wstETH and takes every other parameter from its constructor.

| Contract          | Immutable        | Value                                                               |
| ----------------- | ---------------- | ------------------------------------------------------------------- |
| `Wrapgate`        | `STETH`          | stETH token, read from wstETH                                       |
| `Wrapgate`        | `WSTETH`         | wstETH token                                                        |
| `Wrapgate`        | `RECIPIENT`      | Address that receives the wstETH                                    |
| `Wrapgate`        | `TREASURY`       | Aragon Agent, destination of recoveries                             |
| `WrapgateFactory` | `WSTETH`         | wstETH token, passed to every Wrapgate                              |
| `WrapgateFactory` | `ADMIN`          | Aragon Voting, passed to every Wrapgate                             |
| `WrapgateFactory` | `TRUSTED_CALLER` | Trusted caller of the program's factories, passed to every Wrapgate |
| `WrapgateFactory` | `TREASURY`       | Aragon Agent, passed to every Wrapgate                              |

The role id is the constant `RECOVER_ASSETS_ROLE = keccak256("RECOVER_ASSETS_ROLE")` on both contracts. A Wrapgate holds the admin and the trusted caller as roles, readable through `getRoleMembers(DEFAULT_ADMIN_ROLE)` and `getRoleMembers(RECOVER_ASSETS_ROLE)`.

Lido addresses on mainnet and Hoodi, as recorded in `script/LidoAddresses.sol`. The trusted caller column holds the trusted caller of the Easy Track factories that pay the Wrapgates, the Rewards Share stETH factories on mainnet and the Sandbox stETH factories on Hoodi.

| Chain   | stETH                                        | wstETH                                       | Voting                                       | Agent                                        | Trusted caller                               |
| ------- | -------------------------------------------- | -------------------------------------------- | -------------------------------------------- | -------------------------------------------- | -------------------------------------------- |
| Mainnet | `0xae7ab96520DE3A18E5e111B5EaAb095312D7fE84` | `0x7f39C581F595B53c5cb19bD0b3f8dA6c935E2Ca0` | `0x2e59A20f205bB85a89C53f1936454680651E618e` | `0x3e40D73EB977Dc6a537aF587D48316feE66E9C8c` | `0xe2A682A9722354D825d1BbDF372cC86B2ea82c8C` |
| Hoodi   | `0x3508A952176b3c15387C97BE809eaffB1982176a` | `0x7E99eE3C66636DE415D2d7C880938F2f40f94De4` | `0x49B3512c44891bef83F8967d075121Bd1b07a01B` | `0x0534aA41907c9631fae990960bCC72d75fA7cfeD` | `0x418B816A7c3ecA151A31d98e30aa7DAa33aBf83A` |

The Rewards Share stETH program on mainnet is deployed at these addresses.

| Contract                                                | Address                                      |
| ------------------------------------------------------- | -------------------------------------------- |
| Trusted caller of the factories, the committee multisig | `0xe2A682A9722354D825d1BbDF372cC86B2ea82c8C` |
| `AllowedRecipientsRegistry`                             | `0xdc7300622948a7AdaF339783F6991F9cdDD79776` |
| `AddAllowedRecipient`                                   | `0x1F809D2cb72a5Ab13778811742050eDa876129b6` |
| `RemoveAllowedRecipient`                                | `0xd30Dc38EdEfc21875257e8A3123503075226E14B` |
| `TopUpAllowedRecipients`                                | `0xbD08f9D6BF1D25Cc7407E4855dF1d46C2043B3Ea` |

### Roles and authority

| Party                                  | Roles held                                                                          | Powers                                                                                                                       |
| -------------------------------------- | ----------------------------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------- |
| Aragon Voting                          | `DEFAULT_ADMIN_ROLE` and `RECOVER_ASSETS_ROLE` on every Wrapgate and on the factory | Returns any asset of a Wrapgate or the factory to the treasury. Grants and revokes `RECOVER_ASSETS_ROLE`. Both by DAO vote.  |
| Aragon Agent, `TREASURY`               | none                                                                                | Receives every recovery.                                                                                                     |
| Trusted caller, the committee multisig | `RECOVER_ASSETS_ROLE` on every Wrapgate                                             | Creates the add-recipient and top-up motions through the program factories. Returns any asset of a Wrapgate to the treasury. |
| Recipient                              | none                                                                                | Receives wstETH at `RECIPIENT`.                                                                                              |
| Anyone                                 | none                                                                                | Calls `wrapAndForward()` on a Wrapgate, `deploy` and `computeAddress` on the factory.                                        |

The Voting contract is the only role admin, so granting or revoking `RECOVER_ASSETS_ROLE` takes a DAO vote. The trusted caller holds no role on the factory.

The DAO vote, the Agent, the trusted caller and the Lido core contracts are trusted.

### Controls

- Objection period. The payout is a top-up motion. During its objection period the trusted caller, as the motion creator, can cancel it with `cancelMotion`, and LDO holders can object with `objectToMotion`. This is the control that stops a payout, see Enactment is final.
- Asset recovery. The trusted caller or a DAO vote returns stETH that has not been wrapped yet through `recoverStETHShares()`, and every other asset through `recoverERC20` and `recoverEther`.

### Deployment

1. Deploy `WrapgateFactory` with `DeployWrapgateFactory.s.sol`, which takes wstETH, the Voting contract, the trusted caller and the Agent from `script/LidoAddresses.sol`. See Scripts for what it checks. Record the address in the deployments table of the README.
2. Deploy a Wrapgate per recipient with `DeployWrapgate.s.sol`, which prints the add-recipient calldata. Run on a deployed Wrapgate, it skips the broadcast and prints the calldata again. See Scripts for what it checks.
3. Create the add-recipient motion with that calldata.
4. Top-up motions and `wrapAndForward()` follow.

Deploy before the add-recipient motion, so the checklist below reads the deployed contract.

#### Trusted caller checklist for an add-recipient motion

Take the factory address from the README and run every check against it. A factory address supplied by the recipient or read from an event proves nothing, see Deterministic addresses.

- The address in the motion equals `computeAddress(recipient)` on the recorded factory.
- The Wrapgate is deployed. The address holds code, `RECIPIENT()` returns the recipient and `getRoleMembers(RECOVER_ASSETS_ROLE)` lists the Voting contract and the trusted caller only.
- The recipient is not the factory address.
- The recipient address was confirmed directly with the recipient.
- The motion title names the recipient and says wstETH.

## Important considerations

### Enactment is final

Once a top-up motion is enacted the stETH sits on the Wrapgate and `wrapAndForward()` is open to anyone, the recipient included. The trusted caller can return the stETH to the treasury with `recoverStETHShares()` while it sits there, but a call to `wrapAndForward()` in the meantime completes the payout, so an enacted payout is final in practice. The place to stop a payout is the objection period of the top-up motion, see Controls. `enactMotion` and `wrapAndForward()` are both permissionless, so the enactor can bundle the two calls in one transaction and leave no stETH waiting on the Wrapgate.

### Share rate below one

The identity in Share arithmetic needs `E ≥ S`. At a share rate below one, never seen on mainnet, the round-up amount can map to more shares than held for some share counts, and `wrapAndForward()` reverts inside stETH with `BALANCE_EXCEEDED`. The shares stay in the Wrapgate and `recoverStETHShares()` returns them at any rate.

### Amount-based stETH recovery

`recoverERC20(stETH, amount)` converts the amount to shares at execution time. Passing the `balanceOf` of the Wrapgate can leave one share behind, because `balanceOf` rounds down. An amount computed before a positive rebase leaves shares in proportion to the rebase, and after a negative rebase it reverts with `BALANCE_EXCEEDED`. `recoverStETHShares()` is the stETH recovery path for these reasons. The `ERC20Recovered` event reports the requested amount, which for stETH can differ from the amount delivered.

### Pre-funded addresses

A CREATE2 deployment to an address that holds stETH or ether and no code succeeds. stETH that reaches a computed address before deployment waits there, and once the Wrapgate for that recipient is deployed `wrapAndForward()` forwards it like any other balance. Deploy before the add-recipient motion anyway, so the checklist can read the contract.

### Stray wstETH

`wrapAndForward()` forwards the wstETH it mints in the call. wstETH that reaches the Wrapgate by other means stays in the contract and goes to the treasury through `recoverERC20`, like every asset other than stETH.

## Technical specification

### Cross-contract interfaces

**`IStETH`** extends `IERC20` and is consumed by `Wrapgate`.

- `sharesOf(address) → uint256`.
- `getPooledEthBySharesRoundUp(uint256 shares) → uint256` returns `ceilDiv(shares × E, S)`.
- `transferShares(address recipient, uint256 shares)` is declared without the return value stETH provides, since no utility reads it.

**`IWstETH`** extends `IERC20` and is consumed by `Wrapgate`.

- `wrap(uint256 stETHAmount) → uint256` mints the share value of the amount to the caller and pulls the amount of stETH. It reverts on a zero amount or an insufficient allowance.
- `stETH() → IStETH` returns the stETH token that wstETH wraps. A Wrapgate reads it once at deployment.

**Easy Track** is reached through the trusted caller's motions:

- `AddAllowedRecipient.createEVMScript` decodes `abi.encode(address recipient, string title)`, and the registry's `addRecipient(address, string)` keys the recipient by address.
- `TopUpAllowedRecipients` pays each recipient through `Finance.newImmediatePayment(token, recipient, amount, reference)`, a stETH transfer of an amount.

### Toolchain

| Component              | Version | Role                                                                                       |
| ---------------------- | ------- | ------------------------------------------------------------------------------------------ |
| solc                   | 0.8.37  | `via_ir`, optimizer at 20 000 runs                                                         |
| EVM version            | `osaka` | Pinned so the Wrapgate init code embedded in the factory stays fixed across forge releases |
| Foundry                | 1.8.3   | Build and deployment scripts                                                               |
| OpenZeppelin Contracts | 5.6.1   | `AccessControlEnumerable`, `ReentrancyGuardTransient`, `SafeERC20`, `Address`              |
| forge-std              | 1.17.0  | Deployment scripts                                                                         |

### Abstract contract `AssetRecoverer`

Inherits `AccessControlEnumerable` and `ReentrancyGuardTransient`. Role-gated recovery of ERC20 tokens and ether to a treasury. The admin is the only role admin and the treasury the only destination.

#### Constants

```solidity
bytes32 public constant RECOVER_ASSETS_ROLE = keccak256("RECOVER_ASSETS_ROLE");
```

`DEFAULT_ADMIN_ROLE` is `bytes32(0)` from `AccessControl` and administers `RECOVER_ASSETS_ROLE`.

#### Immutables

- `TREASURY` is the destination of recovered assets, the Lido DAO Agent on mainnet.

#### `constructor`

```solidity
constructor(address admin_, address treasury_)
```

- Reverts `ZeroAddress` when `admin_` or `treasury_` is zero.
- Stores `TREASURY` and grants `DEFAULT_ADMIN_ROLE` and `RECOVER_ASSETS_ROLE` to `admin_`, the Lido DAO Voting contract on mainnet.

#### `recoverERC20`

```solidity
function recoverERC20(address token_, uint256 amount_) external nonReentrant onlyRole(RECOVER_ASSETS_ROLE)
```

Reverts `ZeroAmount` when `amount_` is zero. Emits `ERC20Recovered(token_, amount_)`, then transfers `amount_` to `TREASURY` with `safeTransfer`. For stETH the amount maps to shares at execution time, see Amount-based stETH recovery.

#### `recoverEther`

```solidity
function recoverEther() external nonReentrant onlyRole(RECOVER_ASSETS_ROLE)
```

Reads the ether balance and reverts `NothingToRecover` when it is zero. Emits `EtherRecovered(amount)`, then sends it to `TREASURY` with `sendValue`.

#### Events

```solidity
event ERC20Recovered(address indexed token, uint256 amount);
event EtherRecovered(uint256 amount);
```

`amount` of `ERC20Recovered` is the amount requested. A rebasing or fee-on-transfer token can deliver less.

#### Errors

```solidity
error ZeroAddress();
error ZeroAmount();
error NothingToRecover();
```

Unauthorized calls revert with `AccessControlUnauthorizedAccount(account, role)` from `AccessControl`. Reentrant calls revert with `ReentrancyGuardReentrantCall`.

### Contract `Wrapgate`

Inherits `AssetRecoverer`. Per-recipient contract that wraps its whole stETH balance into wstETH and forwards the wstETH to `RECIPIENT`.

#### Immutables

- `STETH` is stETH as `IStETH`, read from `WSTETH.stETH()` at deployment.
- `WSTETH` is wstETH as `IWstETH`.
- `RECIPIENT` is the receiver of the wstETH.
- `TREASURY` comes from `AssetRecoverer`.

#### `constructor`

```solidity
constructor(
    address wstETH_,
    address recipient_,
    address admin_,
    address trustedCaller_,
    address treasury_
) AssetRecoverer(admin_, treasury_)
```

- Reverts `ZeroAddress` when `wstETH_`, `recipient_` or `trustedCaller_` is zero. The base checks `admin_` and `treasury_`.
- Stores `WSTETH` and reads `STETH` from `WSTETH.stETH()`.
- Grants `RECOVER_ASSETS_ROLE` to `trustedCaller_`. The base grants `DEFAULT_ADMIN_ROLE` and `RECOVER_ASSETS_ROLE` to `admin_`.

#### `wrapAndForward`

```solidity
function wrapAndForward() external nonReentrant
```

Anyone may call it. The steps run in this order.

1. `shares = STETH.sharesOf(address(this))`. Reverts `NothingToWrap` when zero.
2. `stETHAmount = STETH.getPooledEthBySharesRoundUp(shares)`.
3. Emits `WrappedAndForwarded(stETHAmount, shares)`.
4. `STETH.approve(WSTETH, stETHAmount)`.
5. `wstETHAmount = WSTETH.wrap(stETHAmount)`.
6. `WSTETH.transfer(RECIPIENT, wstETHAmount)`.

After a successful call the Wrapgate holds zero stETH shares and its allowance to wstETH is zero. `wstETHAmount` equals `shares`, see Share arithmetic. wstETH held before the call stays in the contract. The approve and the transfer are plain ERC20 calls. stETH and wstETH are Lido's own contracts and revert on failure.

#### `recoverStETHShares`

```solidity
function recoverStETHShares() external nonReentrant onlyRole(RECOVER_ASSETS_ROLE)
```

Reads `shares = STETH.sharesOf(address(this))` and reverts `NothingToRecover` when zero. Emits `StETHSharesRecovered(shares)`, then `STETH.transferShares(TREASURY, shares)`.

#### Events

```solidity
event WrappedAndForwarded(uint256 stETHAmount, uint256 wstETHAmount);
event StETHSharesRecovered(uint256 shares);
```

`stETHAmount` is the round-up value of the shares held. `wstETHAmount` equals the shares wrapped.

#### Errors

```solidity
error NothingToWrap();
```

`ZeroAddress` and `NothingToRecover` come from `AssetRecoverer`. `BALANCE_EXCEEDED` is a stETH reason string, which `wrapAndForward()` can hit at a share rate below one.

### Contract `WrapgateFactory`

Inherits `AssetRecoverer`. Deploys Wrapgates at addresses derived from their recipient. Keeps no record of its deployments.

#### Constants

```solidity
bytes32 private constant SALT = 0;
```

Every argument that distinguishes a Wrapgate is in its init code, so the salt carries nothing.

#### Immutables

- `WSTETH` is the wstETH address passed to every Wrapgate.
- `ADMIN` is the role admin and a holder of `RECOVER_ASSETS_ROLE`, passed to every Wrapgate.
- `TRUSTED_CALLER` is a holder of `RECOVER_ASSETS_ROLE`, passed to every Wrapgate.
- `TREASURY` comes from `AssetRecoverer` and is passed to every Wrapgate.

#### `constructor`

```solidity
constructor(address wstETH_, address admin_, address trustedCaller_, address treasury_)
    AssetRecoverer(admin_, treasury_)
```

- Reverts `ZeroAddress` when `wstETH_` or `trustedCaller_` is zero. The base checks `admin_` and `treasury_`.
- The admin is the only holder of the factory's roles.

#### `deploy`

```solidity
function deploy(address recipient_) external returns (address wrapgate)
```

Anyone may call it. Computes the address as `computeAddress` does, zero check included. Reverts `AlreadyDeployed(wrapgate)` when the address holds code. Emits `WrapgateDeployed(wrapgate, recipient_)`, then runs `new Wrapgate{salt: SALT}(WSTETH, recipient_, ADMIN, TRUSTED_CALLER, TREASURY)` and returns the address.

#### `computeAddress`

```solidity
function computeAddress(address recipient_) external view returns (address)
```

- Reverts `ZeroAddress` when `recipient_` is zero.
- Returns the CREATE2 address per EIP-1014 from `address(this)`, `SALT` and the hash of `type(Wrapgate).creationCode` followed by `abi.encode(WSTETH, recipient_, ADMIN, TRUSTED_CALLER, TREASURY)`.

#### Events

```solidity
event WrapgateDeployed(address indexed wrapgate, address indexed recipient);
```

#### Errors

```solidity
error AlreadyDeployed(address wrapgate);
```

`ZeroAddress` comes from `AssetRecoverer`.

### Scripts

- `script/LidoAddresses.sol` holds `lidoAddresses(chainId)`, which returns stETH, wstETH, Voting, Agent and the trusted caller for mainnet and Hoodi and reverts `UnsupportedChain` otherwise.
- `script/wrapgate/DeployWrapgateFactory.s.sol` deploys `WrapgateFactory` with the Lido addresses, mainnet or Hoodi. Before the broadcast it reverts `UnexpectedStETH` when `stETH()` of the recorded wstETH differs from the recorded stETH. The signer comes from the forge flags.
- `script/wrapgate/DeployWrapgate.s.sol` reads `WRAPGATE_FACTORY`, `RECIPIENT` and `TITLE` from the environment. It reverts `UnexpectedFactory` when the factory's `WSTETH`, `ADMIN`, `TRUSTED_CALLER` or `TREASURY` differ from the Lido addresses. It asks the factory for `computeAddress`, deploys when the address holds no code, and prints `abi.encode(wrapgate, title)` as the add-recipient calldata.
