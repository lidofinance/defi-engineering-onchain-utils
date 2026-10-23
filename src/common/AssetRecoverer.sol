// SPDX-FileCopyrightText: 2026 Lido <info@lido.fi>
// SPDX-License-Identifier: GPL-3.0
pragma solidity 0.8.37;

import {AccessControlEnumerable} from "@openzeppelin/contracts/access/extensions/AccessControlEnumerable.sol";
import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";
import {Address} from "@openzeppelin/contracts/utils/Address.sol";
import {ReentrancyGuardTransient} from "@openzeppelin/contracts/utils/ReentrancyGuardTransient.sol";

/**
 * @title AssetRecoverer
 * @notice Role-gated recovery of ERC20 tokens and ether to a treasury.
 * @dev Inherit to give a utility a recovery path. The treasury, the Lido DAO Agent on mainnet, is the only
 *      destination and the only role admin. Holders of `RECOVER_ASSETS_ROLE` trigger the recovery.
 */
abstract contract AssetRecoverer is AccessControlEnumerable, ReentrancyGuardTransient {
    using SafeERC20 for IERC20;
    using Address for address payable;

    /*//////////////////////////////////////////////////////////////
                               CONSTANTS
    //////////////////////////////////////////////////////////////*/

    /// @notice Role allowed to recover assets to `TREASURY`.
    bytes32 public constant RECOVER_ASSETS_ROLE = keccak256("RECOVER_ASSETS_ROLE");

    /*//////////////////////////////////////////////////////////////
                              IMMUTABLES
    //////////////////////////////////////////////////////////////*/

    /// @notice Destination of recovered assets. The Lido DAO Agent on mainnet.
    address public immutable TREASURY;

    /*//////////////////////////////////////////////////////////////
                                EVENTS
    //////////////////////////////////////////////////////////////*/

    /**
     * @notice Emitted when `amount` of `token` is sent to `TREASURY`.
     * @param token Token recovered.
     * @param amount Amount requested. A rebasing or fee-on-transfer token can deliver less.
     */
    event ERC20Recovered(address indexed token, uint256 amount);

    /// @notice Emitted when `amount` of ether is recovered to `TREASURY`.
    event EtherRecovered(uint256 amount);

    /*//////////////////////////////////////////////////////////////
                                ERRORS
    //////////////////////////////////////////////////////////////*/

    /// @notice Thrown when a required address is zero.
    error ZeroAddress();

    /// @notice Thrown when a recovery would move nothing.
    error NothingToRecover();

    /*//////////////////////////////////////////////////////////////
                              CONSTRUCTOR
    //////////////////////////////////////////////////////////////*/

    /**
     * @param treasury_ Destination of recovered assets. Receives `DEFAULT_ADMIN_ROLE` and `RECOVER_ASSETS_ROLE`.
     *        Non-zero.
     * @param recoverers_ Additional holders of `RECOVER_ASSETS_ROLE`. May be empty.
     */
    constructor(address treasury_, address[] memory recoverers_) {
        if (treasury_ == address(0)) revert ZeroAddress();

        TREASURY = treasury_;

        _grantRole(DEFAULT_ADMIN_ROLE, treasury_);
        _grantRole(RECOVER_ASSETS_ROLE, treasury_);

        for (uint256 i; i < recoverers_.length; ++i) {
            _grantRole(RECOVER_ASSETS_ROLE, recoverers_[i]);
        }
    }

    /*//////////////////////////////////////////////////////////////
                           EXTERNAL FUNCTIONS
    //////////////////////////////////////////////////////////////*/

    /**
     * @notice Transfers `amount_` of `token_` to `TREASURY`.
     * @dev An stETH amount maps to shares at execution time and can leave dust after a rebase. Utilities that hold
     *      stETH expose a share-based recovery for that reason.
     * @param token_ ERC20 token to recover.
     * @param amount_ Amount to transfer. Non-zero.
     */
    function recoverERC20(address token_, uint256 amount_) external nonReentrant onlyRole(RECOVER_ASSETS_ROLE) {
        if (amount_ == 0) revert NothingToRecover();

        emit ERC20Recovered(token_, amount_);

        IERC20(token_).safeTransfer(TREASURY, amount_);
    }

    /**
     * @notice Transfers the whole ether balance to `TREASURY`.
     * @dev Reverts when the balance is zero.
     */
    function recoverEther() external nonReentrant onlyRole(RECOVER_ASSETS_ROLE) {
        uint256 amount = address(this).balance;
        if (amount == 0) revert NothingToRecover();

        emit EtherRecovered(amount);

        payable(TREASURY).sendValue(amount);
    }
}
