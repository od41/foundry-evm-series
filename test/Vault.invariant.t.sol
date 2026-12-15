// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.28;

import {Test} from "forge-std/Test.sol";
import {Vault} from "../src/Vault.sol";

/// Handler: the only door the fuzzer gets into the protocol.
/// Fuzzed values are bounded, actors are real addresses, ghosts track truth.
contract VaultHandler is Test {
    Vault public vault;

    uint256 public ghost_depositSum;
    uint256 public ghost_withdrawSum;

    address[] public actors;
    address internal currentActor;

    constructor(Vault _vault) {
        vault = _vault;
        for (uint256 i; i < 5; i++) {
            address a = makeAddr(string(abi.encodePacked("actor", i)));
            actors.push(a);
            vm.deal(a, 100 ether);
        }
    }

    function deposit(uint256 amount, uint256 seed) external {
        currentActor = actors[bound(seed, 0, actors.length - 1)];
        amount = bound(amount, 1, 10 ether);

        vm.prank(currentActor);
        vault.deposit{value: amount}();
        ghost_depositSum += amount;
    }

    function withdraw(uint256 amount, uint256 seed) external {
        currentActor = actors[bound(seed, 0, actors.length - 1)];
        uint256 bal = vault.shares(currentActor);
        if (bal == 0) return;
        amount = bound(amount, 1, bal);

        vm.prank(currentActor);
        vault.withdraw(amount);
        ghost_withdrawSum += amount;
    }
}

contract VaultInvariantTest is Test {
    Vault internal vault;
    VaultHandler internal handler;

    function setUp() public {
        vault = new Vault();
        handler = new VaultHandler(vault);
        targetContract(address(handler));
    }

    /// System invariant, straight from the spec: assets cover the ledger.
    function invariant_solvent() public view {
        assertGe(address(vault).balance, vault.totalDeposits(), "vault is insolvent");
    }

    /// Aggregate check on the final state of each run.
    function afterInvariant() public view {
        assertEq(
            address(vault).balance,
            handler.ghost_depositSum() - handler.ghost_withdrawSum(),
            "ghost accounting drifted"
        );
    }
}
