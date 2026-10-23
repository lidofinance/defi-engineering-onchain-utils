// SPDX-FileCopyrightText: 2026 Lido <info@lido.fi>
// SPDX-License-Identifier: GPL-3.0
pragma solidity 0.8.37;

import {AssetRecoverer} from "src/common/AssetRecoverer.sol";

/// @notice Concrete `AssetRecoverer` for its unit tests.
contract AssetRecovererHarness is AssetRecoverer {
    constructor(address treasury_, address[] memory recoverers_) AssetRecoverer(treasury_, recoverers_) {}
}
