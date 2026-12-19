// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.28;

import {Test} from "forge-std/Test.sol";
import {Registry} from "../src/Registry.sol";

contract RegistryTest is Test {
    Registry internal registry;

    function setUp() public {
        registry = new Registry();
    }

    function test_scoreUpdatesTotal() public {
        address alice = makeAddr("alice");
        registry.score_(alice, 10);
        assertEq(registry.score(alice), 10);
        assertEq(registry.total(), 10);

        // A second non-zero call kills the `^=` and `|=` bitwise mutants (10 + 10 == 20, whereas 10 ^ 10 == 0 and 10 | 10 == 10)
        registry.score_(alice, 10);
        assertEq(registry.score(alice), 20);
        assertEq(registry.total(), 20);
    }
}
