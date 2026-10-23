// SPDX-FileCopyrightText: 2026 Lido <info@lido.fi>
// SPDX-License-Identifier: GPL-3.0
pragma solidity 0.8.37;

import {Script, console} from "forge-std/Script.sol";

import {LidoAddresses, lidoAddresses} from "script/LidoAddresses.sol";
import {WrapgateFactory} from "src/wrapgate/WrapgateFactory.sol";

/**
 * @title DeployWrapgate
 * @notice Deploys a Wrapgate through a deployed `WrapgateFactory` and prints the add-recipient motion calldata.
 * @dev Env: `WRAPGATE_FACTORY`, `RECIPIENT`, `RECOVERERS` as a comma separated list, and `TITLE`. The factory must
 *      carry the Lido addresses of the current chain. The Wrapgate address comes from the deployed factory, never
 *      from a local computation. When the Wrapgate already exists the broadcast is skipped and the calldata is
 *      printed again, so the script can be rerun to get it.
 */
contract DeployWrapgate is Script {
    error UnexpectedFactory(address wrapgateFactory);
    error NoRecoverers();

    function run() external {
        WrapgateFactory wrapgateFactory = WrapgateFactory(vm.envAddress("WRAPGATE_FACTORY"));
        _checkFactory(wrapgateFactory);

        address recipient = vm.envAddress("RECIPIENT");
        address[] memory recoverers = vm.envAddress("RECOVERERS", ",");
        // An empty value parses as an empty list, which would leave recovery to the treasury alone.
        if (recoverers.length == 0) revert NoRecoverers();

        string memory title = vm.envString("TITLE");

        console.log("Recipient:", recipient);
        console.log("Recoverers:");
        for (uint256 i; i < recoverers.length; ++i) {
            console.log("  ", recoverers[i]);
        }

        address wrapgate = wrapgateFactory.computeAddress(recipient, recoverers);
        if (wrapgate.code.length != 0) {
            console.log("Wrapgate already deployed:", wrapgate);
        } else {
            vm.startBroadcast();
            wrapgateFactory.deploy(recipient, recoverers);
            vm.stopBroadcast();

            console.log("Wrapgate deployed:", wrapgate);
        }

        console.log("AddAllowedRecipient motion calldata, abi.encode(address recipient, string title):");
        console.logBytes(abi.encode(wrapgate, title));
    }

    /// @dev A lookalike factory with another treasury would hand the recovery role to a stranger.
    function _checkFactory(WrapgateFactory wrapgateFactory_) private view {
        LidoAddresses memory lido = lidoAddresses(block.chainid);
        bool expected = wrapgateFactory_.STETH() == lido.stETH && wrapgateFactory_.WSTETH() == lido.wstETH
            && wrapgateFactory_.TREASURY() == lido.agent;
        if (!expected) revert UnexpectedFactory(address(wrapgateFactory_));
    }
}
