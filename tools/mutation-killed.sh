#!/usr/bin/env bash
# Mutation-test Registry.sol against RegistryTest and print the results block.
set -o pipefail
cd "$(dirname "$0")/.." || exit 1
forge test --match-path test/Registry.t.sol --mutate src/Registry.sol 2>&1 \
  | awk '/MUTATION TESTING RESULTS/,0' \
  | head -35
