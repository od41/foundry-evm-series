#!/usr/bin/env bash
# Mutation-test Registry.sol against the Vault invariant suite and print only the
# results block (table, score, first survivors). Takes about 80 seconds.
set -o pipefail
cd "$(dirname "$0")/.." || exit 1
forge test --match-path test/Vault.invariant.t.sol --mutate src/Registry.sol 2>&1 \
  | awk '/MUTATION TESTING RESULTS/,0' \
  | head -44
