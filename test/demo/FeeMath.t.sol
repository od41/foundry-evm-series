// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.28;

import {Test} from "forge-std/Test.sol";
import {FeeMath} from "../../src/FeeMath.sol";

/// Demo test: expected to fail. Run explicitly:
///   forge test --match-path test/demo/FeeMath.t.sol
contract FeeMathTest is Test {
    FeeMath internal math;

    function setUp() public {
        math = new FeeMath();
    }

    function testFuzz_splitAddsUp(uint256 amount) public view {
        (uint256 net, uint256 fee) = math.split(amount);
        assertEq(net + fee, amount);
    }

    function testFuzz_tieredFeeAddsUp(uint256 amount) public view {
        amount = bound(amount, 1 ether, 2_000_000 ether);
        (uint256 net, uint256 fee) = math.tieredFee(amount);
        assertEq(net + fee, amount, "tiered fee mismatch");
    }
}
