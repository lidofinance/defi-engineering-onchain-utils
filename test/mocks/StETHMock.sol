// SPDX-FileCopyrightText: 2026 Lido <info@lido.fi>
// SPDX-License-Identifier: GPL-3.0
pragma solidity 0.8.37;

import {Math} from "@openzeppelin/contracts/utils/math/Math.sol";

/**
 * @title StETHMock
 * @notice stETH share accounting for tests. The conversion getters and the share-based transfers mirror `StETH.sol`,
 *         including the `BALANCE_EXCEEDED` revert. `mintShares` and `rebase` are test-only.
 */
contract StETHMock {
    uint256 public totalPooledEther;
    uint256 public totalShares;

    mapping(address => uint256) private _shares;
    mapping(address => mapping(address => uint256)) private _allowances;

    constructor(uint256 totalPooledEther_, uint256 totalShares_) {
        totalPooledEther = totalPooledEther_;
        totalShares = totalShares_;
    }

    function approve(address spender_, uint256 amount_) external returns (bool) {
        _allowances[msg.sender][spender_] = amount_;
        return true;
    }

    function transfer(address to_, uint256 amount_) external returns (bool) {
        _transferShares(msg.sender, to_, getSharesByPooledEth(amount_));
        return true;
    }

    function transferFrom(address from_, address to_, uint256 amount_) external returns (bool) {
        _allowances[from_][msg.sender] -= amount_;
        _transferShares(from_, to_, getSharesByPooledEth(amount_));
        return true;
    }

    function transferShares(address to_, uint256 shares_) external returns (uint256) {
        _transferShares(msg.sender, to_, shares_);
        return getPooledEthByShares(shares_);
    }

    /// @dev Test-only. Adds the round-up ether value first, so minting never lowers the share rate.
    function mintShares(address to_, uint256 shares_) external {
        totalPooledEther += getPooledEthBySharesRoundUp(shares_);
        totalShares += shares_;
        _shares[to_] += shares_;
    }

    /// @dev Test-only.
    function rebase(uint256 newTotalPooledEther_) external {
        totalPooledEther = newTotalPooledEther_;
    }

    function sharesOf(address account_) external view returns (uint256) {
        return _shares[account_];
    }

    function balanceOf(address account_) external view returns (uint256) {
        return getPooledEthByShares(_shares[account_]);
    }

    function allowance(address owner_, address spender_) external view returns (uint256) {
        return _allowances[owner_][spender_];
    }

    function getSharesByPooledEth(uint256 ethAmount_) public view returns (uint256) {
        return ethAmount_ * totalShares / totalPooledEther;
    }

    function getPooledEthByShares(uint256 sharesAmount_) public view returns (uint256) {
        return sharesAmount_ * totalPooledEther / totalShares;
    }

    function getPooledEthBySharesRoundUp(uint256 sharesAmount_) public view returns (uint256) {
        return Math.ceilDiv(sharesAmount_ * totalPooledEther, totalShares);
    }

    function _transferShares(address from_, address to_, uint256 shares_) private {
        require(shares_ <= _shares[from_], "BALANCE_EXCEEDED");
        _shares[from_] -= shares_;
        _shares[to_] += shares_;
    }
}
