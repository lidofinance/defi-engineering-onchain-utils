// SPDX-FileCopyrightText: 2026 Lido <info@lido.fi>
// SPDX-License-Identifier: GPL-3.0
pragma solidity 0.8.37;

import {Script, console} from "forge-std/Script.sol";

import {LidoAddresses, lidoAddresses} from "script/LidoAddresses.sol";
import {WrapgateFactory} from "src/wrapgate/WrapgateFactory.sol";

/**
 * @title DeployWrapgateFactory
 * @notice Deploys `WrapgateFactory` with the Lido addresses of the current chain, mainnet or Hoodi. The signer comes
 *         from the forge CLI flags.
 */
contract DeployWrapgateFactory is Script {
    function run() external {
        LidoAddresses memory lido = lidoAddresses(block.chainid);

        vm.startBroadcast();
        WrapgateFactory wrapgateFactory =
            new WrapgateFactory(lido.stETH, lido.wstETH, lido.voting, lido.trustedCaller, lido.agent);
        vm.stopBroadcast();

        console.log("WrapgateFactory:", address(wrapgateFactory));
    }
}
