SHELL := /bin/bash

.PHONY: test test-lite demo-profile-default demo-profile-ci demo-fuzz demo-reentrancy mutate mutate-killed gifs clean

## Fast local suite. test/demo/* is excluded in foundry.toml so this stays green.
test:
	forge test

## Lighter profile for quick iterations (see foundry.toml).
test-lite:
	FOUNDRY_PROFILE=lite forge test

## Demo: default profile (256 runs) misses the narrow-bucket bug in tieredFee.
demo-profile-default:
	rm -rf cache/fuzz
	FOUNDRY_NO_MATCH_PATH= forge test --match-test testFuzz_tieredFeeAddsUp

## Demo: ci profile (10,000 runs) catches the narrow-bucket bug in tieredFee.
demo-profile-ci:
	rm -rf cache/fuzz
	FOUNDRY_PROFILE=ci FOUNDRY_NO_MATCH_PATH= forge test --match-test testFuzz_tieredFeeAddsUp

## Demo: fuzz test that fails on FeeMath.split overflow. Expected to fail.
demo-fuzz:
	FOUNDRY_NO_MATCH_PATH= forge test --match-test testFuzz_splitAddsUp

## Demo: the same invariant campaign with reentrant calls injected. Expected to fail.
demo-reentrancy:
	FOUNDRY_INVARIANT_CALL_OVERRIDE=true forge test --match-path test/Vault.invariant.t.sol

## Before: Mutation testing of Registry against the Vault invariant suite (21 mutants, 0 killed).
mutate:
	forge test --match-path test/Vault.invariant.t.sol --mutate src/Registry.sol

## After: Mutation testing of Registry against RegistryTest (21 mutants, 21 killed).
mutate-killed:
	forge test --match-path test/Registry.t.sol --mutate src/Registry.sol

## Re-record every GIF in assets/ from real runs.
gifs:
	python3 tools/termgif.py assets/01-invariant-pass.gif -- \
		forge test --match-path test/Vault.invariant.t.sol
	python3 tools/termgif.py assets/02-fuzz-counterexample.gif -- \
		env FOUNDRY_NO_MATCH_PATH= forge test --match-test testFuzz_splitAddsUp
	python3 tools/termgif.py --head 12 --tail 10 assets/03-invariant-fail-call-override.gif -- \
		env FOUNDRY_INVARIANT_CALL_OVERRIDE=true forge test --match-path test/Vault.invariant.t.sol
	python3 tools/termgif.py --cols 92 --head 36 --tail 12 assets/04-mutation-score.gif -- \
		bash tools/mutation-summary.sh
	rm -rf cache/fuzz
	python3 tools/termgif.py assets/05-profile-default-pass.gif -- \
		env FOUNDRY_NO_MATCH_PATH= forge test --match-test testFuzz_tieredFeeAddsUp
	rm -rf cache/fuzz
	python3 tools/termgif.py assets/06-profile-ci-fail.gif -- \
		env FOUNDRY_PROFILE=ci FOUNDRY_NO_MATCH_PATH= forge test --match-test testFuzz_tieredFeeAddsUp
	python3 tools/termgif.py --cols 92 --head 32 --tail 10 assets/07-mutation-killed.gif -- \
		bash tools/mutation-killed.sh

clean:
	rm -rf out cache broadcast
