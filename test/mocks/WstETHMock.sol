// SPDX-FileCopyrightText: 2026 Lido <info@lido.fi>
// SPDX-License-Identifier: GPL-3.0
pragma solidity 0.8.37;

import {ERC20} from "@openzeppelin/contracts/token/ERC20/ERC20.sol";

import {StETHMock} from "test/mocks/StETHMock.sol";

/**
 * @title WstETHMock
 * @notice wstETH for tests. `wrap` mirrors `WstETH.sol`. `mint` is test-only.
 */
contract WstETHMock is ERC20 {
    StETHMock public immutable STETH;

    constructor(StETHMock stETH_) ERC20("Wrapped liquid staked Ether 2.0", "wstETH") {
        STETH = stETH_;
    }

    function wrap(uint256 stETHAmount_) external returns (uint256 wstETHAmount) {
        require(stETHAmount_ > 0, "wstETH: can't wrap zero stETH");
        wstETHAmount = STETH.getSharesByPooledEth(stETHAmount_);
        _mint(msg.sender, wstETHAmount);
        STETH.transferFrom(msg.sender, address(this), stETHAmount_);
    }

    /// @dev Test-only.
    function mint(address to_, uint256 amount_) external {
        _mint(to_, amount_);
    }
}
