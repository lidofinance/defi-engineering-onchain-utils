// SPDX-FileCopyrightText: 2026 Lido <info@lido.fi>
// SPDX-License-Identifier: GPL-3.0
pragma solidity 0.8.37;

import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";

/**
 * @title IWstETH
 * @notice The ERC20 interface of wstETH plus the wrap function used by the utilities in this repo.
 */
interface IWstETH is IERC20 {
    /**
     * @notice Wraps `stETHAmount_` of the caller's stETH into wstETH.
     * @return The wstETH amount minted to the caller.
     */
    function wrap(uint256 stETHAmount_) external returns (uint256);
}
