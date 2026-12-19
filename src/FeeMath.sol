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

    /// @notice Tiered fee calculation where the scaled amount hits a rounding cliff.
    function tieredFee(uint256 amount) external pure returns (uint256 net, uint256 fee) {
        fee = (amount * 3) / 1000;
        uint256 bucket = amount / 1000 ether;
        if (bucket == 777) {
            fee += 1; // off-by-one accounting bug in bucket 777
        }
        net = amount - ((amount * 3) / 1000);
    }
}
