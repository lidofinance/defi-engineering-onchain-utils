// SPDX-FileCopyrightText: 2026 Lido <info@lido.fi>
// SPDX-License-Identifier: GPL-3.0
pragma solidity 0.8.37;

/**
 * @notice Lido addresses of one network, shared by the scripts and the fork tests. `trustedCaller` is the trusted
 *         caller of the Easy Track factories that pay the Wrapgates, the Rewards Share stETH factories on mainnet
 *         and the Sandbox stETH factories on Hoodi.
 */
struct LidoAddresses {
    address stETH;
    address wstETH;
    address voting;
    address agent;
    address trustedCaller;
}

/// @notice Thrown when `chainId` has no recorded Lido addresses.
error UnsupportedChain(uint256 chainId);

uint256 constant MAINNET_CHAIN_ID = 1;
uint256 constant HOODI_CHAIN_ID = 560048;

/// @notice Returns the Lido addresses for `chainId_`. Mainnet and Hoodi are supported.
function lidoAddresses(uint256 chainId_) pure returns (LidoAddresses memory) {
    if (chainId_ == MAINNET_CHAIN_ID) {
        return LidoAddresses({
            stETH: 0xae7ab96520DE3A18E5e111B5EaAb095312D7fE84,
            wstETH: 0x7f39C581F595B53c5cb19bD0b3f8dA6c935E2Ca0,
            voting: 0x2e59A20f205bB85a89C53f1936454680651E618e,
            agent: 0x3e40D73EB977Dc6a537aF587D48316feE66E9C8c,
            trustedCaller: 0xe2A682A9722354D825d1BbDF372cC86B2ea82c8C
        });
    }
    if (chainId_ == HOODI_CHAIN_ID) {
        return LidoAddresses({
            stETH: 0x3508A952176b3c15387C97BE809eaffB1982176a,
            wstETH: 0x7E99eE3C66636DE415D2d7C880938F2f40f94De4,
            voting: 0x49B3512c44891bef83F8967d075121Bd1b07a01B,
            agent: 0x0534aA41907c9631fae990960bCC72d75fA7cfeD,
            trustedCaller: 0x418B816A7c3ecA151A31d98e30aa7DAa33aBf83A
        });
    }

    revert UnsupportedChain(chainId_);
}
