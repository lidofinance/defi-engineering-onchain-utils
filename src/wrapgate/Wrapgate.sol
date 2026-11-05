// SPDX-FileCopyrightText: 2026 Lido <info@lido.fi>
// SPDX-License-Identifier: GPL-3.0
pragma solidity 0.8.37;

import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";

import {AssetRecoverer} from "src/common/AssetRecoverer.sol";
import {IStETH} from "src/interfaces/IStETH.sol";
import {IWstETH} from "src/interfaces/IWstETH.sol";

/**
 * @title Wrapgate
 * @notice Per-recipient contract that wraps its whole stETH balance into wstETH and forwards the wstETH to
 *         `RECIPIENT`.
 * @dev Deployed through `WrapgateFactory` and listed in an Easy Track allowed recipients registry, so top-up
 *      motions pay it stETH. Anyone may call `wrapAndForward` after a top-up. stETH is recovered by shares with
 *      `recoverStETHShares`, every other asset through `AssetRecoverer`. The admin and the trusted caller of the
 *      Easy Track factories that pay the Wrapgate hold `RECOVER_ASSETS_ROLE` from deployment.
 */
contract Wrapgate is AssetRecoverer {
    using SafeERC20 for IStETH;
    using SafeERC20 for IWstETH;

    /*//////////////////////////////////////////////////////////////
                              IMMUTABLES
    //////////////////////////////////////////////////////////////*/

    /// @notice stETH token.
    IStETH public immutable STETH;

    /// @notice wstETH token.
    IWstETH public immutable WSTETH;

    /// @notice Receiver of the wstETH.
    address public immutable RECIPIENT;

    /*//////////////////////////////////////////////////////////////
                                EVENTS
    //////////////////////////////////////////////////////////////*/

    /**
     * @notice Emitted when the stETH balance is wrapped and the wstETH forwarded.
     * @param stETHAmount stETH amount wrapped, the round-up value of the shares held.
     * @param wstETHAmount wstETH amount forwarded to `RECIPIENT`, equal to the stETH shares wrapped.
     */
    event WrappedAndForwarded(uint256 stETHAmount, uint256 wstETHAmount);

    /**
     * @notice Emitted when the stETH shares held are recovered to `TREASURY`.
     * @param shares stETH shares transferred.
     */
    event StETHSharesRecovered(uint256 shares);

    /*//////////////////////////////////////////////////////////////
                                ERRORS
    //////////////////////////////////////////////////////////////*/

    /// @notice Thrown when the contract holds no stETH shares.
    error NothingToWrap();

    /*//////////////////////////////////////////////////////////////
                              CONSTRUCTOR
    //////////////////////////////////////////////////////////////*/

    /**
     * @param stETH_ Address of stETH.
     * @param wstETH_ Address of wstETH.
     * @param recipient_ Receiver of the wstETH.
     * @param admin_ Role admin and holder of `RECOVER_ASSETS_ROLE`, see `AssetRecoverer`.
     * @param trustedCaller_ Holder of `RECOVER_ASSETS_ROLE`, the trusted caller of the Easy Track factories.
     * @param treasury_ Destination of recovered assets, see `AssetRecoverer`.
     */
    constructor(
        address stETH_,
        address wstETH_,
        address recipient_,
        address admin_,
        address trustedCaller_,
        address treasury_
    ) AssetRecoverer(admin_, treasury_) {
        if (stETH_ == address(0) || wstETH_ == address(0) || recipient_ == address(0) || trustedCaller_ == address(0)) {
            revert ZeroAddress();
        }

        STETH = IStETH(stETH_);
        WSTETH = IWstETH(wstETH_);
        RECIPIENT = recipient_;

        _grantRole(RECOVER_ASSETS_ROLE, trustedCaller_);
    }

    /*//////////////////////////////////////////////////////////////
                           EXTERNAL FUNCTIONS
    //////////////////////////////////////////////////////////////*/

    /**
     * @notice Wraps the whole stETH balance into wstETH and transfers the wstETH minted to `RECIPIENT`.
     * @dev Anyone may call it. The stETH amount is the round-up value of the shares held. wstETH mints the share value
     *      of that amount and stETH moves the same number of shares, so a successful call wraps every share held and
     *      forwards exactly that many wstETH. At a share rate below one, never seen on mainnet, the round-up amount
     *      can map to one share more than held and the call reverts inside stETH with `BALANCE_EXCEEDED`. wstETH
     *      held before the call is not forwarded and stays recoverable through `recoverERC20`.
     */
    function wrapAndForward() external nonReentrant {
        uint256 shares = STETH.sharesOf(address(this));
        if (shares == 0) revert NothingToWrap();

        uint256 stETHAmount = STETH.getPooledEthBySharesRoundUp(shares);

        emit WrappedAndForwarded(stETHAmount, shares);

        STETH.forceApprove(address(WSTETH), stETHAmount);
        uint256 wstETHAmount = WSTETH.wrap(stETHAmount);
        WSTETH.safeTransfer(RECIPIENT, wstETHAmount);
    }

    /**
     * @notice Transfers every stETH share held to `TREASURY`.
     * @dev Moves shares rather than an amount, so nothing is pre-computed and the transfer stays exact across rebases
     *      and at any share rate. `recoverERC20` maps an amount to shares at execution time instead.
     */
    function recoverStETHShares() external nonReentrant onlyRole(RECOVER_ASSETS_ROLE) {
        uint256 shares = STETH.sharesOf(address(this));
        if (shares == 0) revert NothingToRecover();

        emit StETHSharesRecovered(shares);

        STETH.transferShares(TREASURY, shares);
    }
}
