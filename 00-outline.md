# Foundry for EVM development — outlines for a two-part article series

Toolchain used for verification: forge, cast, anvil, chisel 1.10.1; forge-std v1.18.0; solc 0.8.39;
default `evm_version = osaka`. Commands and outputs quoted below were run locally.

---

## What the series is about

**Part 1** covers local development and testing: `forge` (profiles, fuzz tests, invariant tests, fork tests,
mutation testing), `anvil` as a local chain, and one short section on `chisel`. It is written for someone who
has already run `forge test` and deployed a contract once; setup steps, test naming, assertion basics and
ERC-20 walkthroughs are left out on purpose.

**Part 2** covers deployment and what happens after it: how `forge script` builds transactions, how to rehearse
a deployment on an anvil fork, how contract addresses are determined, how signing works (private key, keystore,
hardware, browser wallet, Safe), and how to use `cast` to inspect and interact with deployed contracts.

**Method.** Both articles are built around one small example project (described below). Each technique is run
against that project first, and the output printed in the article is the output from that run. Where a tool
behaves differently from what a reader would expect, the article shows the behaviour and the alternative.

**Writing rules for the final drafts**
- Section titles state the subject. No rhetorical headlines, no jokes, no metaphors.
- Order inside a section: what the thing does, the command, what it printed, what to change.
- If a paragraph has no command, output or mechanism behind it, cut it.
- Mark version-dependent features explicitly (`--mutate`, `--browser`, `call_override` are current-version
  behaviour and were verified on 1.10.1).

---

## The example project

One repository, used by both parts:

- `src/Vault.sol` — a deposit/withdraw vault with a checks-effects-interactions violation: it sends ETH before
  decrementing the caller's share balance. This is the bug Part 1 has to catch.
- `src/Registry.sol` — a contract with a mapping and an event. It is the deployment target in Part 2 and the
  file mutation testing runs against in Part 1.
- `test/invariant/` — a handler contract that bounds all fuzzed inputs and tracks ghost sums, one `invariant_*`
  function and one `afterInvariant()`.
- `script/Deploy.s.sol` — deploys `Registry` and makes one call, which is enough to demonstrate the difference
  between the script caller and the transaction sender.
- Later branches add fuzz tests, a fork test and CI workflows.

---

## Part 1 — Local development and testing (target 2,000–2,400 words, 6 sections)

### 1. Test defaults, and structuring local vs CI runs with profiles
**About:** what `forge test` does out of the box in this version, and how profiles change it.

**Covers:**
- Defaults read from `forge config --json`: fuzz `runs = 256`, `dictionary_weight = 40`, `include_storage = true`;
  invariant `runs = 256`, `depth = 500`, `dictionary_weight = 80`, `shrink_run_limit = 5000`,
  `fail_on_revert = false`; `isolate = true`; `evm_version = osaka`.
- Profile setup, using two existing projects as references: `pcaversaccio/createx` (`[profile.ci]` sets fuzz to
  10,000 runs and invariant to 500 runs × 500 depth; default stays at 256 / 256 × 15) and
  `sablier-labs/evm-monorepo` (`[profile.lite]` lowers fuzz to 50 runs for fast local runs).
- What the two changed defaults mean in practice: with `isolate = true` each top-level call is its own
  transaction, so gas figures quoted in older write-ups do not apply; `evm_version` defaults to the newest fork,
  so bytecode has to be pinned to the chain being targeted.
- `--via-ir` and `--ir-minimum`: the first resolves stack-too-deep; the second restores source maps so
  `forge coverage` reports numbers instead of zeros.

**What the reader does:** runs `forge config --json`, adds a `[profile.ci]` block, pins `evm_version`.

### 2. Chisel: four commands (short section, about 250 words)
**About:** the Solidity REPL, limited to the cases where it is faster than a test file.

**Covers:** `chisel eval "1e18 * 3 / 1000"` → `3000000000000000` (checking arithmetic before it is written into
a `require`); `!fork` against a live chain while drafting an assertion; `!source` and `--prelude` to load a local
contract or ABI; then the rule that anything that has to keep passing belongs in a `.t.sol` file. No REPL tour
and no session management.

### 3. Fuzz tests: which settings determine what gets found
**About:** what to change beyond adding `runs` to a `testFuzz_` function.

**Covers:**
- The dictionary: 40% of fuzz inputs come from values seen during the run (storage, literals, push bytes), which
  is how a test is handed a balance it never set. Effect of `dictionary_weight` and `include_storage`.
- Corpus handling: `--fuzz-corpus-dir`, then `forge fuzz show <path>`, `cmin` (keep only entries that add
  coverage), `tmin` (shrink one failing entry), `replay`. Whether to commit the corpus.
- `bound()` vs `vm.assume()`: rejections are capped (`max_test_rejects = 65536`), so a high reject rate means the
  input range is wrong, not that the test is thorough.
- Reproducing failures: the failure line prints a seed (`--fuzz-seed`); `--fuzz-run N` replays one case.
- **Demo:** a fee-split function where `net + fee == amount` holds for all inputs but
  `fee <= amount * 3 / 1000 + 1` fails at a boundary. Show the counterexample before and after shrinking.

### 4. Invariant tests: handlers, a ghost ledger, and `afterInvariant()`
**About:** a stateful campaign against the vault, and why a passing campaign has to be checked before it is
trusted.

**Covers:**
- Structure: `handlers/` as the only entry point, `stores/` for aggregate state, one `Invariant.t.sol`.
  Reference: `sablier-labs/evm-monorepo` `airdrops/tests/invariant/`, including that repo's own guidance file
  `.agents/skills/foundry-testing/references/invariant-patterns.md` (bound all inputs, return early instead of
  reverting, count calls per handler function).
- Reading the call-distribution table Forge prints (calls and reverts per selector) as a record of what the
  campaign exercised.
- Ghost variables and `afterInvariant()`: checking an aggregate once per run instead of after every call.
- **Demo, run twice against `Vault`:**
  - Default run: `[PASS] invariant_solvent() (runs: 256, calls: 128000, reverts: 80)` in 11.17 s. The handler
    only uses EOAs, so the reentrancy path is never taken.
  - With `FOUNDRY_INVARIANT_CALL_OVERRIDE=true`: `[FAIL: ghost accounting drifted: …]` within 500 calls.
  - The point, stated directly: in the second run `invariant_solvent` (`balance >= totalDeposits`) still passed.
    Paying a caller twice lowers assets and the ledger together, so that invariant cannot observe the failure.
    Only the ghost equality in `afterInvariant()` failed. What goes in the article is the limit of each
    invariant, not just the failure.
- The debug loop: counterexamples are saved under `cache/invariant/failures/<Contract>/invariants/<name>` and
  replayed first on the next run; `forge test --rerun` reproduced the failure in 82 ms instead of 11 s.
- `fail_on_revert = false` as the reason handlers must return early; `targetContract`, `targetSelector`,
  `excludeSender`, `--invariant-workers` for narrowing a campaign.

### 5. Fork tests: setup, cost, and where they belong in CI
**About:** running tests against real chain state without making the PR pipeline depend on an RPC provider.

**Covers:** `[rpc_endpoints]` aliases and a pinned `fork_block_number`; `vm.createSelectFork` per test;
`--fork-state-by-number` for providers that cannot serve state by hash and what it costs (no disk cache, reorg
risk); `--fork-prefetch`, storage caching and `--compute-units-per-second`; running fork tests in a scheduled
workflow instead of per-PR — reference `sablier-labs/evm-monorepo` `.github/workflows/ci-fork.yml` (monthly
cron, pinned Foundry version, `fuzz-seed: true`, `retry-attempts: 2`). One paragraph on the limit: fork tests
check integration with existing contracts, not the protocol's own invariants.

### 6. What the tests still miss: mutation testing, equivalence, other engines
**About:** measuring whether the suite touches the code at all, and tools for bugs fuzzing cannot reach.

**Covers:**
- `forge test --mutate src/Registry.sol` → `Generated 21 mutants; testing 21` …
  `Mutation Score: 0.0% (0/21 mutants killed); finished in 1m 23.10s`, then a `Survived mutants` list with a diff
  per survivor. The passing 128,000-call suite above killed none, because it never called `Registry`. Mutation
  testing refuses to run while `ffi` is enabled.
- `forge equivalence --code-a … --code-b … --sig "transfer(address,uint256)"`: symbolic comparison of two runtime
  bytecodes; use case is confirming that a refactor or optimizer setting changed no behaviour.
- Medusa (`crytic/medusa`) running the same handler contracts, and its docs on function-level vs system-level
  invariants; Halmos (`a16z/halmos` `examples/invariants/`) for symbolic path solving over Foundry tests.
- One paragraph on `forge coverage` and why line coverage of an invariant suite says little.

**Ending:** what the example repo contains at this point, with links to the branch for each section.

---

## Part 2 — Deployment and post-deployment interaction (target 1,800–2,200 words, 6 sections)

### 1. How `forge script` turns a script into transactions
**About:** the stages between `forge script` and a transaction on chain, and who signs what.

**Covers:**
- Stages: compile and link → execute the script locally → simulate the collected transactions against RPC state
  → sign and broadcast → verify. The script contract is never deployed.
- Script caller, transaction sender, signer — with the error current Forge raises when they are confused
  (reproduced locally): `Usage of msg.sender inside a broadcast in script contract detected. msg.sender is
  0x1804c8ab…f38, not the broadcast sender 0xf39f…2266.` Fix: `address deployer = vm.addr(pk);` passed as an
  argument.
- `--sender-nonce` (CREATE addresses depend on nonce), `--skip-simulation` (skips the simulate stage only),
  `--slow`, and `--resume` with the `.recovery.lock` file.
- `broadcast/<Script>.s.sol/<chainId>/run-latest.json` as the file CI should read instead of parsing stdout.

### 2. Rehearsing a deployment on an anvil fork
**About:** running the deployment script against a forked chain before running it for real.

**Covers:** `anvil --fork-url $RPC --fork-block-number N`; `forge script … --rpc-url http://127.0.0.1:8545`
without `--broadcast` to get the transaction plan and traces; `anvil --state state.json`, `--dump-state`,
`--load-state` to stop, inspect and resume (noting that `anvil_dumpState` over RPC returns gzip hex, so use the
flags when a readable file is needed); `cast rpc anvil_impersonateAccount`, `anvil_setBalance`, `anvil_setCode`,
`anvil_setStorageAt` to recreate an unusual on-chain state. Ends with a five-item pre-broadcast checklist:
addresses match `cast compute-address`, gas per call fits, sender identity is what you expect, balances and
approvals are present, the post-deploy configuration call succeeds.

### 3. Addresses and verification
**About:** where a contract's address comes from and how deployed code is checked afterwards.

**Covers:** nonce-derived addresses vs CREATE2; `cast compute-address <deployer> --nonce 1`; the CREATE2 path
(`--create2-deployer`, `cast create2`) and CreateX (`pcaversaccio/createx`) as an existing factory, including its
`test/invariants/CreateX_Invariants.t.sol` as a link back to Part 1; `forge verify-bytecode <address>
<path:Contract>` to compare deployed bytecode against the local build; `verify-contract` and `verify-check`.

### 4. Signing: the options in order
**About:** how Forge gets a signature, from least to most appropriate for a mainnet deployment.

**Covers:** `--private-key` (testnets), `--account` / `--keystore`, `--ledger` / `--trezor`, `--browser`
(connects to an injected wallet; also available on `cast send`, `cast wallet sign`, `cast estimate`,
`cast access-list`), `--interactives N`; multisig deployment via `cast safe create / propose / sign / simulate /
execute`, noting that `simulate` runs a proposed transaction without owner signatures.

### 5. `cast` after deployment
**About:** the commands that answer questions about a live contract before the source is read.

**Covers (each with the command and, where run, the output):**
- Replay: `cast run <tx>` (local re-execution plus trace), `--debug`, `--quick`, `--debug-trace-transaction`,
  `--prestate-tracer`; checked on the deployment transaction.
- Decode: `cast 4byte-calldata` resolves only published selectors — the project-local `score_(address,uint256)`
  returned `No signatures found`; fall back to `cast decode-calldata --abi`, `cast decode-error`,
  `cast pretty-calldata`.
- Storage: `cast index address <holder> 0` → `0x7230…722`; `cast storage <address> <slot>` → `0x…2a` (42, the
  value the script wrote); `cast index-erc7201`, `cast storage-root`, `cast proof`.
- Logs: `cast logs --address <a> "Scored(address indexed,uint256,uint256)"`; leaving out `indexed` produces
  `Warning: failed to decode 2 of 2 logs with the provided event signature`.
- ABI and source: `cast interface <address> --etherscan-api-key …` (proxy-aware; takes an explorer key, rejects
  `--rpc-url`; local artifacts work as `cast interface out/X.sol/X.json`), `cast source`, `cast artifact`,
  `cast creation-code`.
- Proxies: `cast implementation`, `cast admin` (EIP-1967).
- Convenience commands: `cast erc20-token`, `cast erc4626`, `cast estimate`, `cast access-list`, `cast codehash`.

### 6. Post-deployment checklist
**About:** an ordered list to run after a deployment. Code hash against the build → proxy slots → one
state-changing call from a normal account → `verify-contract` / `verify-check` → `verify-bytecode` → record the
addresses, block number and the `cast run` trace link.

---

## Reference projects (paths checked at HEAD, December 2026)

| Repo | Files | What they show |
|---|---|---|
| `sablier-labs/evm-monorepo` | `airdrops/tests/invariant/Invariant.t.sol`, `handlers/BaseHandler.sol`, `README.md`; `.agents/skills/foundry-testing/references/invariant-patterns.md`; `airdrops/foundry.toml`; `.github/workflows/ci-fork.yml` | Handler and store layout, invariants written out as formulas, per-module profiles, fork tests on a schedule |
| `pcaversaccio/createx` | `test/invariants/CreateX_Invariants.t.sol`, `foundry.toml`, `.github/workflows/deploy.yml` | Invariants over a CREATE/CREATE2 factory; default and CI profile values |
| `PaulRBerg/prb-math` | `test/fuzz/**` | Fuzz suite organised by concern; fixed-point edge cases as properties |
| `crytic/medusa` | `docs/src/testing/writing-system-level-invariants.md`, `invariants.md` | Invariant concepts; running the same handlers in another fuzzer |
| `a16z/halmos` | `examples/invariants/` | Symbolic execution over Foundry tests |
| `foundry-rs/forge-std` | `src/StdInvariant.sol`, `src/StdStorage.sol`, `src/StdCheats.sol` | Definitions of `targetContract`, `stdstore`, `bound` |
| `Uniswap/v4-core` | `src/test/Fuzzers.sol` | Test harnesses kept in `src` so integrators can reuse them |
| `sablier-labs/gha-utils` | `.github/workflows/forge-test.yml` | Reusable Forge CI workflow: fuzz seed, retries, pinned Foundry version |

## Companion repo

At `/home/me2/projects/foundry-article-series` (demo code already present and compiling):

```
foundry.toml          # default / lite / ci profiles
src/Vault.sol         # CEI violation used in Part 1 §4
src/Registry.sol      # deployment target, Part 2 and mutation demo
test/unit/            # minimal
test/fuzz/            # fee-split properties
test/invariant/       # Invariant.t.sol + handlers/ + stores/
test/fork/            # one pinned fork test
script/Deploy.s.sol   # script caller / sender demo
.github/workflows/    # test.yml, fork.yml, mutation.yml
```

One branch per section (`01-profiles`, `02-chisel`, `03-fuzz`, `04-invariant`, `05-fork`, `06-mutation`,
`07-script`, …), with `main` holding the finished state; each article section links to the commit that
introduces it. `lib/` is left out of the seed.

## Verification log

- `forge config --json` → fuzz `{runs: 256, dictionary_weight: 40, include_storage: true}`; invariant
  `{runs: 256, depth: 500, dictionary_weight: 80, shrink_run_limit: 5000, fail_on_revert: false}`;
  `isolate: true`; `evm_version: "osaka"`.
- Invariant campaign, default run: `[PASS] invariant_solvent() (runs: 256, calls: 128000, reverts: 80)` 11.17 s.
- Same campaign with `FOUNDRY_INVARIANT_CALL_OVERRIDE=true`: `[FAIL: ghost accounting drifted]` at
  `runs: 1, calls: 500`; counterexample written to
  `cache/invariant/failures/VaultInvariantTest/invariants/invariant_solvent`; `--rerun` failed again in 82 ms.
- `forge test --mutate src/Registry.sol` → 21 mutants generated, `Mutation Score: 0.0% (0/21 mutants killed)`,
  1 m 23 s, followed by the survived-mutant list.
- `forge script script/Deploy.s.sol` simulate then `--broadcast` against anvil: `ONCHAIN EXECUTION COMPLETE &
  SUCCESSFUL`; `run-latest.json` and `run-latest.recovery.lock` created; the `msg.sender` error reproduced before
  fixing the script with `vm.addr(pk)`.
- `cast index address 0xf39F…2266 0` → `0x7230…722`; `cast storage` → `0x…2a`; `cast run <deploy tx>` printed the
  replay trace; `cast logs "Scored(address,uint256,uint256)"` warned about 2 of 2 undecoded logs;
  `cast 4byte-calldata` on the custom selector → `No signatures found`; `cast rpc anvil_setBalance` funded an
  impersonated account; `anvil_dumpState` returned gzip hex; `chisel eval "1e18 * 3 / 1000"` → `3000000000000000`.

## Sources

Foundry docs (`getfoundry.sh`): invariant testing, fuzz testing, testing configuration reference, fork testing,
scripting, scripting internals, browser wallet signing, `cast run` reference, `anvil` reference. QuillAudits Shield
glossary: Foundry, fuzzing, invariant testing. Trail of Bits, "The call for invariant-driven development"
(February 2025). Repository file paths checked with the GitHub API at HEAD.
