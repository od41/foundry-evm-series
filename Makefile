SHELL := /bin/bash

.PHONY: test test-lite demo-fuzz demo-reentrancy mutate gifs clean

## Fast local suite. test/demo/* is excluded in foundry.toml so this stays green.
test:
	forge test

## Lighter profile for quick iterations (see foundry.toml).
test-lite:
	FOUNDRY_PROFILE=lite forge test

## Demo: fuzz test that fails on FeeMath.split overflow. Expected to fail.
demo-fuzz:
	FOUNDRY_NO_MATCH_PATH= forge test --match-path test/demo/FeeMath.t.sol

## Demo: the same invariant campaign with reentrant calls injected. Expected to fail.
demo-reentrancy:
	FOUNDRY_INVARIANT_CALL_OVERRIDE=true forge test --match-path test/Vault.invariant.t.sol

## Mutation testing of Registry against the Vault invariant suite (21 mutants, 0 killed).
mutate:
	forge test --match-path test/Vault.invariant.t.sol --mutate src/Registry.sol

## Re-record every GIF in assets/ from real runs.
gifs:
	python3 tools/termgif.py assets/01-invariant-pass.gif -- \
		forge test --match-path test/Vault.invariant.t.sol
	python3 tools/termgif.py assets/02-fuzz-counterexample.gif -- \
		env FOUNDRY_NO_MATCH_PATH= forge test --match-path test/demo/FeeMath.t.sol
	python3 tools/termgif.py --head 12 --tail 10 assets/03-invariant-fail-call-override.gif -- \
		env FOUNDRY_INVARIANT_CALL_OVERRIDE=true forge test --match-path test/Vault.invariant.t.sol
	python3 tools/termgif.py --cols 92 --head 36 --tail 12 assets/04-mutation-score.gif -- \
		bash -c "forge test --match-path test/Vault.invariant.t.sol --mutate src/Registry.sol 2>&1 | awk '/MUTATION TESTING RESULTS/,0' | head -44"

clean:
	rm -rf out cache broadcast
