// SPDX-FileCopyrightText: 2026 Lido <info@lido.fi>
// SPDX-License-Identifier: GPL-3.0
pragma solidity 0.8.37;

import {Script, console} from "forge-std/Script.sol";

import {LidoAddresses, lidoAddresses} from "script/LidoAddresses.sol";
import {IWstETH} from "src/interfaces/IWstETH.sol";
import {WrapgateFactory} from "src/wrapgate/WrapgateFactory.sol";

/**
 * @title DeployWrapgateFactory
 * @notice Deploys `WrapgateFactory` with the Lido addresses of the current chain, mainnet or Hoodi. The signer comes
 *         from the forge CLI flags.
 * @dev Every Wrapgate reads its stETH from the wstETH the factory carries, so the script checks that the wstETH
 *      address reports the expected stETH before broadcasting.
 */
contract DeployWrapgateFactory is Script {
    error UnexpectedStETH(address stETH);

    function run() external {
        LidoAddresses memory lido = lidoAddresses(block.chainid);

        address stETH = address(IWstETH(lido.wstETH).stETH());
        if (stETH != lido.stETH) revert UnexpectedStETH(stETH);

        vm.startBroadcast();
        WrapgateFactory wrapgateFactory = new WrapgateFactory(lido.wstETH, lido.voting, lido.trustedCaller, lido.agent);
        vm.stopBroadcast();

        console.log("WrapgateFactory:", address(wrapgateFactory));
    }
}
