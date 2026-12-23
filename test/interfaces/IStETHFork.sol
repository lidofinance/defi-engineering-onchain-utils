// SPDX-FileCopyrightText: 2026 Lido <info@lido.fi>
// SPDX-License-Identifier: GPL-3.0
pragma solidity 0.8.37;

import {IStETH} from "src/interfaces/IStETH.sol";

/// @notice The stETH functions the fork and integration tests call beyond `IStETH`.
interface IStETHFork is IStETH {
    function submit(address referral_) external payable returns (uint256);
    function getSharesByPooledEth(uint256 ethAmount_) external view returns (uint256);
}
