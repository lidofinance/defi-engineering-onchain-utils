// SPDX-FileCopyrightText: 2026 Lido <info@lido.fi>
// SPDX-License-Identifier: GPL-3.0
pragma solidity 0.8.37;

import {AssetRecoverer} from "src/common/AssetRecoverer.sol";
import {Wrapgate} from "src/wrapgate/Wrapgate.sol";

/**
 * @title WrapgateFactory
 * @notice Deploys `Wrapgate` contracts at addresses derived from their recipient and recoverers.
 * @dev CREATE2 with a zero salt. The constructor arguments are part of the init code, so the init code hash alone
 *      identifies a Wrapgate and its address can be computed before deployment. Recoverers are strictly ascending, so
 *      every set of recoverers has exactly one address. The factory keeps no registry. Assets sent to the factory by
 *      mistake are recovered to the treasury, see `AssetRecoverer`.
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

    /*//////////////////////////////////////////////////////////////
                                EVENTS
    //////////////////////////////////////////////////////////////*/

    /**
     * @notice Emitted when a Wrapgate is deployed.
     * @param wrapgate Deployed Wrapgate.
     * @param recipient Receiver of the wrapped wstETH.
     * @param recoverers Additional holders of `RECOVER_ASSETS_ROLE`.
     */
    event WrapgateDeployed(address indexed wrapgate, address indexed recipient, address[] recoverers);

    /*//////////////////////////////////////////////////////////////
                                ERRORS
    //////////////////////////////////////////////////////////////*/

    /// @notice Thrown when the Wrapgate for the given arguments already exists.
    error AlreadyDeployed(address wrapgate);

    /// @notice Thrown when the recoverers are not strictly ascending, which also rejects duplicates and the zero
    /// address.
    error RecoverersNotAscending();

    /*//////////////////////////////////////////////////////////////
                              CONSTRUCTOR
    //////////////////////////////////////////////////////////////*/

    /**
     * @param stETH_ stETH token. Non-zero.
     * @param wstETH_ wstETH token. Non-zero.
     * @param treasury_ Destination of recovered assets and role admin for the factory and every Wrapgate. Non-zero.
     */
    constructor(address stETH_, address wstETH_, address treasury_) AssetRecoverer(treasury_, new address[](0)) {
        if (stETH_ == address(0) || wstETH_ == address(0)) revert ZeroAddress();

        STETH = stETH_;
        WSTETH = wstETH_;
    }

    /*//////////////////////////////////////////////////////////////
                           EXTERNAL FUNCTIONS
    //////////////////////////////////////////////////////////////*/

    /**
     * @notice Deploys the Wrapgate for `recipient_` and `recoverers_`.
     * @dev Permissionless. Reverts with `AlreadyDeployed` when the computed address already holds code.
     * @param recipient_ Receiver of the wrapped wstETH. Non-zero.
     * @param recoverers_ Additional holders of `RECOVER_ASSETS_ROLE`, strictly ascending.
     * @return wrapgate Deployed Wrapgate, equal to `computeAddress(recipient_, recoverers_)`.
     */
    function deploy(address recipient_, address[] calldata recoverers_) external returns (address wrapgate) {
        wrapgate = _computeAddress(recipient_, recoverers_);
        if (wrapgate.code.length != 0) revert AlreadyDeployed(wrapgate);

        emit WrapgateDeployed(wrapgate, recipient_, recoverers_);

        new Wrapgate{salt: SALT}(STETH, WSTETH, recipient_, TREASURY, recoverers_);
    }

    /*//////////////////////////////////////////////////////////////
                        EXTERNAL VIEW FUNCTIONS
    //////////////////////////////////////////////////////////////*/

    /**
     * @notice Returns the address of the Wrapgate for `recipient_` and `recoverers_`, deployed or not.
     * @dev Reverts for arguments `deploy` rejects, so every address returned is deployable.
     * @param recipient_ Receiver of the wrapped wstETH. Non-zero.
     * @param recoverers_ Additional holders of `RECOVER_ASSETS_ROLE`, strictly ascending.
     */
    function computeAddress(address recipient_, address[] calldata recoverers_) external view returns (address) {
        return _computeAddress(recipient_, recoverers_);
    }

    /*//////////////////////////////////////////////////////////////
                        PRIVATE VIEW FUNCTIONS
    //////////////////////////////////////////////////////////////*/

    /// @dev Validates the arguments, then derives the CREATE2 address from the init code hash.
    function _computeAddress(address recipient_, address[] calldata recoverers_) private view returns (address) {
        if (recipient_ == address(0)) revert ZeroAddress();
        if (!_isAscending(recoverers_)) revert RecoverersNotAscending();

        bytes memory constructorArgs = abi.encode(STETH, WSTETH, recipient_, TREASURY, recoverers_);
        bytes32 initCodeHash = keccak256(bytes.concat(type(Wrapgate).creationCode, constructorArgs));
        // CREATE2 address per EIP-1014
        return address(uint160(uint256(keccak256(abi.encodePacked(bytes1(0xff), address(this), SALT, initCodeHash)))));
    }

    /// @dev Strictly ascending, which also rules out duplicates and the zero address.
    function _isAscending(address[] calldata recoverers_) private pure returns (bool) {
        for (uint256 i; i < recoverers_.length; ++i) {
            if (recoverers_[i] == address(0) || (i != 0 && recoverers_[i] <= recoverers_[i - 1])) return false;
        }
        return true;
    }
}
