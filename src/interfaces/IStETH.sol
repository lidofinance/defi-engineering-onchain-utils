// SPDX-FileCopyrightText: 2026 Lido <info@lido.fi>
// SPDX-License-Identifier: GPL-3.0
pragma solidity ^0.8.0;

import {IERC20} from "@openzeppelin/contracts/token/ERC20/IERC20.sol";

/**
 * @title IStETH
 * @notice The ERC20 interface of stETH plus the share functions used by the utilities in this repo.
 */
interface IStETH is IERC20 {
    /**
     * @notice Moves `sharesAmount_` shares from the caller to `recipient_`.
     * @dev stETH returns the stETH amount moved. The return value is left out because no utility reads it.
     */
    function transferShares(address recipient_, uint256 sharesAmount_) external;

    /**
     * @notice Returns the number of shares owned by `account_`.
     */
    function sharesOf(address account_) external view returns (uint256);

    /**
     * @notice Returns the stETH amount that corresponds to `sharesAmount_` shares, rounded up.
     */
    function getPooledEthBySharesRoundUp(uint256 sharesAmount_) external view returns (uint256);
}
