// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.28;

import {Script, console} from "forge-std/Script.sol";
import {Registry} from "../src/Registry.sol";

contract Deploy is Script {
    function run() external returns (Registry registry) {
        uint256 pk = vm.envUint("PRIVATE_KEY");
        address deployer = vm.addr(pk);

        vm.startBroadcast(pk);
        registry = new Registry();
        registry.score_(deployer, 42);
        vm.stopBroadcast();

        console.log("Registry deployed at", address(registry));
    }
}
