// SPDX-FileCopyrightText: 2026 Lido <info@lido.fi>
// SPDX-License-Identifier: GPL-3.0
pragma solidity 0.8.37;

import {ERC20} from "@openzeppelin/contracts/token/ERC20/ERC20.sol";
import {Address} from "@openzeppelin/contracts/utils/Address.sol";

/**
 * @title ReenteringERC20Mock
 * @notice ERC20 whose `transfer` calls the caller back with `reentryCalldata` before moving the tokens, to exercise
 *         the reentrancy guard across functions. A revert of the callback is bubbled. `mint` is test-only.
 */
contract ReenteringERC20Mock is ERC20 {
    using Address for address;

    bytes public reentryCalldata;

    constructor() ERC20("Reentering", "REENTER") {}

    function setReentryCalldata(bytes calldata reentryCalldata_) external {
        reentryCalldata = reentryCalldata_;
    }

    function transfer(address to_, uint256 amount_) public override returns (bool) {
        msg.sender.functionCall(reentryCalldata);
        return super.transfer(to_, amount_);
    }

    /// @dev Test-only.
    function mint(address to_, uint256 amount_) external {
        _mint(to_, amount_);
    }
}
