// SPDX-FileCopyrightText: 2026 Lido <info@lido.fi>
// SPDX-License-Identifier: GPL-3.0
pragma solidity 0.8.37;

import {AssetRecoverer} from "src/common/AssetRecoverer.sol";
import {Wrapgate} from "src/wrapgate/Wrapgate.sol";

/**
 * @title WrapgateFactory
 * @notice Deploys `Wrapgate` contracts at addresses derived from their recipient.
 * @dev Deploys with CREATE2 and a zero salt. The constructor arguments are part of the init code, so the init code
 *      hash alone identifies a Wrapgate and its address can be computed before deployment. Every recipient has
 *      exactly one address. The factory keeps no registry. Assets sent to the factory by mistake are recovered to the
 *      treasury, see `AssetRecoverer`.
 */
contract WrapgateFactory is AssetRecoverer {
    /*//////////////////////////////////////////////////////////////
                               CONSTANTS
    //////////////////////////////////////////////////////////////*/

    /// @dev Every argument that distinguishes a Wrapgate is in its init code, so the salt carries nothing.
    bytes32 private constant SALT = 0;

    /*//////////////////////////////////////////////////////////////
                              IMMUTABLES
    //////////////////////////////////////////////////////////////*/

    /// @notice stETH token passed to every Wrapgate.
    address public immutable STETH;

    /// @notice wstETH token passed to every Wrapgate.
    address public immutable WSTETH;

    /// @notice Role admin and holder of `RECOVER_ASSETS_ROLE` passed to every Wrapgate.
    address public immutable ADMIN;

    /// @notice Trusted caller of the Easy Track factories, holder of `RECOVER_ASSETS_ROLE` on every Wrapgate.
    address public immutable TRUSTED_CALLER;

    /*//////////////////////////////////////////////////////////////
                                EVENTS
    //////////////////////////////////////////////////////////////*/

    /**
     * @notice Emitted when a Wrapgate is deployed.
     * @param wrapgate Deployed Wrapgate.
     * @param recipient Receiver of the wstETH.
     */
    event WrapgateDeployed(address indexed wrapgate, address indexed recipient);

    /*//////////////////////////////////////////////////////////////
                                ERRORS
    //////////////////////////////////////////////////////////////*/

    /// @notice Thrown when the Wrapgate for the given recipient already exists.
    error AlreadyDeployed(address wrapgate);

    /*//////////////////////////////////////////////////////////////
                              CONSTRUCTOR
    //////////////////////////////////////////////////////////////*/

    /**
     * @param stETH_ Address of stETH.
     * @param wstETH_ Address of wstETH.
     * @param admin_ Role admin and holder of `RECOVER_ASSETS_ROLE` for the factory and every Wrapgate.
     * @param trustedCaller_ Holder of `RECOVER_ASSETS_ROLE` on every Wrapgate, see `TRUSTED_CALLER`.
     * @param treasury_ Destination of recovered assets for the factory and every Wrapgate.
     */
    constructor(
        address stETH_,
        address wstETH_,
        address admin_,
        address trustedCaller_,
        address treasury_
    ) AssetRecoverer(admin_, treasury_) {
        if (stETH_ == address(0) || wstETH_ == address(0) || admin_ == address(0) || trustedCaller_ == address(0)) {
            revert ZeroAddress();
        }

        STETH = stETH_;
        WSTETH = wstETH_;
        ADMIN = admin_;
        TRUSTED_CALLER = trustedCaller_;
    }

    /*//////////////////////////////////////////////////////////////
                           EXTERNAL FUNCTIONS
    //////////////////////////////////////////////////////////////*/

    /**
     * @notice Deploys the Wrapgate for `recipient_`.
     * @dev Anyone may call it. Reverts with `AlreadyDeployed` when the computed address already holds code.
     * @param recipient_ Receiver of the wstETH.
     * @return wrapgate Deployed Wrapgate, equal to `computeAddress(recipient_)`.
     */
    function deploy(address recipient_) external returns (address wrapgate) {
        wrapgate = _computeAddress(recipient_);
        if (wrapgate.code.length != 0) revert AlreadyDeployed(wrapgate);

        emit WrapgateDeployed(wrapgate, recipient_);

        new Wrapgate{salt: SALT}(STETH, WSTETH, recipient_, ADMIN, TRUSTED_CALLER, TREASURY);
    }

    /*//////////////////////////////////////////////////////////////
                        EXTERNAL VIEW FUNCTIONS
    //////////////////////////////////////////////////////////////*/

    /**
     * @notice Returns the address of the Wrapgate for `recipient_`, deployed or not.
     * @dev Reverts for a zero recipient, as `deploy` does, so every address returned is deployable.
     * @param recipient_ Receiver of the wstETH.
     */
    function computeAddress(address recipient_) external view returns (address) {
        return _computeAddress(recipient_);
    }

    /*//////////////////////////////////////////////////////////////
                        PRIVATE VIEW FUNCTIONS
    //////////////////////////////////////////////////////////////*/

    /// @dev Validates the recipient, then derives the CREATE2 address from the init code hash.
    function _computeAddress(address recipient_) private view returns (address) {
        if (recipient_ == address(0)) revert ZeroAddress();

        bytes memory constructorArgs = abi.encode(STETH, WSTETH, recipient_, ADMIN, TRUSTED_CALLER, TREASURY);
        bytes32 initCodeHash = keccak256(bytes.concat(type(Wrapgate).creationCode, constructorArgs));
        // CREATE2 address per EIP-1014
        return address(uint160(uint256(keccak256(abi.encodePacked(bytes1(0xff), address(this), SALT, initCodeHash)))));
    }
}
