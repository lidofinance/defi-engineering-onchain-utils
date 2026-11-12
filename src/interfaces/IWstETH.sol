// SPDX-FileCopyrightText: 2026 Lido <info@lido.fi>
// SPDX-License-Identifier: GPL-3.0
pragma solidity ^0.8.0;

import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";

import {IStETH} from "src/interfaces/IStETH.sol";

/**
 * @title IWstETH
 * @notice The ERC20 interface of wstETH plus the wrap function and the stETH getter used by the utilities in this
 *         repo.
 */
interface IWstETH is IERC20 {
    /**
     * @notice Wraps `stETHAmount_` of the caller's stETH into wstETH.
     * @return The wstETH amount minted to the caller.
     */
    function wrap(uint256 stETHAmount_) external returns (uint256);

    /**
     * @notice Returns the stETH token that wstETH wraps.
     */
    function stETH() external view returns (IStETH);
}
