// SPDX-FileCopyrightText: 2026 Lido <info@lido.fi>
// SPDX-License-Identifier: GPL-3.0
pragma solidity 0.8.37;

import {ERC20} from "@openzeppelin/contracts/token/ERC20/ERC20.sol";

import {StETHMock} from "test/mocks/StETHMock.sol";

/**
 * @title WstETHMock
 * @notice wstETH for tests. The `stETH` getter and `wrap` mirror `WstETH.sol`. `mint` is test-only.
 */
contract WstETHMock is ERC20 {
    /// @dev Named and stored as in `WstETH.sol`, so the getter is `stETH()`.
    StETHMock public stETH;

    constructor(StETHMock stETH_) ERC20("Wrapped liquid staked Ether 2.0", "wstETH") {
        stETH = stETH_;
    }

    function wrap(uint256 stETHAmount_) external returns (uint256 wstETHAmount) {
        require(stETHAmount_ > 0, "wstETH: can't wrap zero stETH");
        wstETHAmount = stETH.getSharesByPooledEth(stETHAmount_);
        _mint(msg.sender, wstETHAmount);
        stETH.transferFrom(msg.sender, address(this), stETHAmount_);
    }

    /// @dev Test-only.
    function mint(address to_, uint256 amount_) external {
        _mint(to_, amount_);
    }
}
