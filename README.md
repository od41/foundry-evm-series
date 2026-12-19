# foundry-evm-series

Example repository for a two-part article series on Foundry: testing in Part 1, deployment and `cast` in Part 2.

Everything here is deliberately small and deliberately broken. Each test exists to produce one output that the
article can point at, and every recording in `assets/` is generated from a real run of the commands below.

Recorded with forge / cast / anvil 1.10.1, forge-std 1.18.0, solc 0.8.28, `evm_version = cancun`.

## Layout

```
src/
  Vault.sol              deposit/withdraw vault; withdraw pays out before updating shares (CEI violation)
  Registry.sol           mapping + event; deployment target in Part 2, mutation target in Part 1
  FeeMath.sol            fee splitter that overflows on large `amount` under checked arithmetic
test/
  Vault.invariant.t.sol  handler, ghost counters, invariant_solvent(), afterInvariant()
  demo/FeeMath.t.sol     fuzz test that fails on purpose (excluded from the default run)
script/
  Deploy.s.sol           forge script example: deployer resolved with vm.addr(pk), not msg.sender
tools/
  termgif.py             runs a command in a pty and renders its output to a GIF
assets/                  the four recordings used in the article
```

## Commands

```bash
# 1. Default suite: green.
forge test
#   [PASS] invariant_solvent() (runs: 256, calls: 128000, reverts: 24)
#   call table: deposit 64267 calls / 24 reverts, withdraw 63733 calls / 0 reverts

# 2. The same invariant campaign with reentrant calls injected.
make demo-reentrancy
#   FOUNDRY_INVARIANT_CALL_OVERRIDE=true forge test --match-path test/Vault.invariant.t.sol
#   [FAIL: ghost accounting drifted: 43873581462789097025 != 129262351297347506582]
#   [Sequence] (original: 174, shrunk: 174)
#   invariant_solvent() (runs: 1, calls: 500, reverts: 326)
#   note: invariant_solvent() itself still passes in this run; afterInvariant() is what fails

# 3. Fuzz test that finds an overflow.
make demo-fuzz
#   FOUNDRY_NO_MATCH_PATH= forge test --match-path test/demo/FeeMath.t.sol
#   [FAIL: panic: arithmetic underflow or overflow (0x11); counterexample: args=[38597363079105398474523661669562635951089994888546854679819194669304376546646]]
#   that input is floor((2**256 - 1) / 3) + 1, the first amount where `amount * 3` overflows

# 4. Mutation testing: does the invariant suite touch Registry.sol?
make mutate
#   forge test --match-path test/Vault.invariant.t.sol --mutate src/Registry.sol
#   Generated 21 mutants; Survived 21 (100.0%); Killed 0 (0.0%)
#   Mutation Score: 0.0% (0/21 mutants killed); finished in 1m 24.22s

# 5. Re-record the GIFs.
make gifs
```

`test/demo/*` is excluded by `no_match_path` in `foundry.toml` so `forge test` stays green; the demo commands
clear that exclusion with `FOUNDRY_NO_MATCH_PATH=`. The suite is also available under lighter and heavier
profiles: `FOUNDRY_PROFILE=lite forge test`, `FOUNDRY_PROFILE=ci forge test`.

## Recordings

| File | Command |
|---|---|
| `assets/01-invariant-pass.gif` | `forge test --match-path test/Vault.invariant.t.sol` |
| `assets/02-fuzz-counterexample.gif` | `FOUNDRY_NO_MATCH_PATH= forge test --match-test testFuzz_splitAddsUp` |
| `assets/03-invariant-fail-call-override.gif` | `FOUNDRY_INVARIANT_CALL_OVERRIDE=true forge test --match-path test/Vault.invariant.t.sol` |
| `assets/04-mutation-score.gif` | `forge test --match-path test/Vault.invariant.t.sol --mutate src/Registry.sol` (results block) |
| `assets/05-profile-default-pass.gif` | `FOUNDRY_NO_MATCH_PATH= forge test --match-test testFuzz_tieredFeeAddsUp` (256 runs, misses bug) |
| `assets/06-profile-ci-fail.gif` | `FOUNDRY_PROFILE=ci FOUNDRY_NO_MATCH_PATH= forge test --match-test testFuzz_tieredFeeAddsUp` (10,000 runs, catches bug at run 2,302) |
| `assets/07-mutation-killed.gif` | `forge test --match-path test/Registry.t.sol --mutate src/Registry.sol` (21/21 mutants killed) |

**0a. Default profile (256 runs) — misses the narrow bucket bug**

![Default profile misses bug](assets/05-profile-default-pass.gif)

**0b. CI profile (10,000 runs) — catches the bug on run 2,302**

![CI profile catches bug](assets/06-profile-ci-fail.gif)

**1. Default invariant campaign — passes**

![Default invariant campaign passing](assets/01-invariant-pass.gif)

**2. Fuzz test finds the overflow**

![Fuzz counterexample](assets/02-fuzz-counterexample.gif)

**3. Same campaign with reentrant calls injected — ghost ledger fails**

![Invariant failure with call_override](assets/03-invariant-fail-call-override.gif)

**4. Mutation testing: 21 mutants, 0 killed**

![Mutation testing results](assets/04-mutation-score.gif)

`tools/termgif.py` executes the command in a pseudo-terminal, parses the colours it emits, and draws the frames
with Pillow; the text in each GIF is the command's stdout. Long failure traces are truncated with an explicit
"… N lines omitted …" row. Re-run `make gifs` after changing code and the images change with it.

Values that vary between runs (revert counts, ghost totals, sequence length, fuzz seed) are quoted in the
article from the exact recording that is committed here.

## Status

Part 1 targets: `test`, `test-lite`, `demo-fuzz`, `demo-reentrancy`, `mutate`, `gifs`.
Part 2 targets (script, anvil rehearsal, cast walkthrough) are not in this commit.

## License

MIT
