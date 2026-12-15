// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.28;

/// @notice Fee splitter used for the fuzz-test section.
/// @dev The multiplication overflows for large `amount` values under checked arithmetic.
contract FeeMath {
    /// @notice Splits `amount` into a 0.3% fee and the remainder.
    function split(uint256 amount) external pure returns (uint256 net, uint256 fee) {
        fee = (amount * 3) / 1000;
        net = amount - fee;
    }
}
