<!--
SPDX-FileCopyrightText: 2026 tao3k team and Contributors
SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later
-->

# Agentic AI Lab Project Rules

## Core Invariants

- Public extension and module APIs must be 100% POO. Expose Gerbil POO objects, prototype composition, slot operators, and object extension helpers as the normal path.
- Prefer functional programming style in the Scheme semantic runtime. Flow composition should be expressed as pure values and functional combinators first; side effects belong behind explicit runtime or Marlin handoff boundaries.
- Funflow is here to anchor that functional route. The project core is POO + functional programming, and new features must preserve that direction.
- Do not make raw alist DSLs, record DSLs, ad hoc patch languages, or raw `(lambda (self super) ...)` compute hooks the ordinary user interface. Advanced escape hatches may exist only behind named POO or functional helpers.
- Follow the current project programming style in `core/module-system/design/44-current-project-programming-style.org`. Use Gerbil declarative macros, procedural macros, and bounded compile-time metaprogramming for repeated internal POO object families, contract projections, and manifest declarations when they expand to ordinary POO or functional code.
- Gerbil macro governance must be constrained by the POO core: functions and runtime `gerbil-poo` objects/prototypes are the default abstractions, while the small RFC-reviewed public macro surface may only project necessary hygienic syntax or phase semantics onto ordinary POO and functional code.
- Security inference APIs must preserve competing hypotheses, their evidence lineage, contradictions, and open questions. Do not reduce them to a hard-coded "next" step, a favored attack path, or a likelihood inferred from missing-claim counts. Accept bounded POO branches proposed by investigators or Agents and evaluate every branch against every hypothesis. Hypothetical model fit never authenticates evidence, establishes historical attribution, grants tool execution, or authorizes an effect.

## Development Tests

- Put Lab module suites in `t/yanxu/<Renamer-or-Loader-directory>/<module-name>/*-test.ss`. Use the module's Loader declaration to determine the owner. Keep test fixtures and generated inputs outside the Loader test tree. Run `just test-lab-layout` after adding or moving a suite.
- Put tests of ordinary Gerbil libraries without a Yuanxu declaration in `t/library/<library>/*-test.ss`. The default Harness runs these separately from Loader-owned and integration suites. Do not put suites directly under `t/`.
- Keep Lab suites on public Yuanxu interfaces. Yuanxu's own loader, compiler and publication fixtures belong in the Core repository. Lab owns downstream consumer assertions and their fixtures.
- Put suites spanning multiple packages or components in `t/integration/` and invoke them through their maintained Just recipes. Keep historical qualification evidence bound to its original source paths. The Lab runtime entry `just test-root` runs the layout contract before starting the test harness.

- Build input context is owned by Yuanxu's init/build projection. Do not fix cold/hot regressions by changing downstream `GERBIL_LOADPATH` ordering, warming scopes before projection, bypassing native compiler Context authentication, or increasing timeouts. Use the existing `call-with-build-input-path` boundary; preserve caller order on exit and refuse an epoch after input-context mutation.
- Normal `.get` acceptance must use the existing callback-free operation counters, including owner-qualified `scope-factory` counts. An open source observer is an adversarial effect boundary and changes replay behavior; keep those controls separate from normal EVAL timing. Do not remove the corresponding mutation/callback tests.
- Changes to module resolution or projection must pass Core `just test-build-input-context-mutations <artifact-dir>` (including order/admission suites before and after isolated faults), plus Lab `t/yanxu/modules/services/opentofu/deployment-test.ss`. A timeout or compiler failure does not count as rejecting a mutation. The Lab gate deliberately supplies output-first paths to every action, verifies stable compiler prerequisites, and requires runtime/tests to consume B products. Source projection must construct zero business scopes; the independent B runtime retains all first `.get` assertions. Keep the 120-second aggregate and 120/60-second action/idle budgets.

- Run Gerbil/Scheme tests through the Justfile heap-fenced entrypoints: `just test-file <path>` for one test and `just test` for the full suite. Do not launch raw `gxtest`, `gxi`, or `gerbil test` for project tests; those commands omit this project's pre-import heap limit.
- Run focused Gerbil tests serially unless the scheduler enforces an aggregate memory budget. Each process can use its own heap allowance.
- Add a Just recipe with `gerbil_test_runtime_options` and a timeout before importing Scheme modules if a test needs a different launcher.
- Inspect the focused test output before reporting success: require `MODULE-OK`, `HARNESS-OK`, a final `OK`, and no `ERROR CASE`, `ERROR CHECK`, `ERROR HARNESS`, `Heap overflow`, or `Stack overflow` marker. Gerbil can exit with code 0 after a harness failure.

## Execution artifacts

- Do not commit raw build/test/qualification logs or compressed logs. Keep them in local or CI artifacts; source control holds executable gates and structured summaries.

## Engineering Gate Checklist (Mandatory Architecture & Delivery Standard)

Every architectural change, module refactoring, or feature delivery must be self-audited and reported against all 11 engineering gates with exact measured numbers (never fabricate metrics or omit failures):

1. **Formal-Model-First / Contract-Model-First (Gate 1)**: For protocol, concurrency, state-machine, or higher-order contract changes, verify the Quint/Lean/contract model (positive cases plus adversarial/negative mutations) before implementation; record `N/A (pure structural refactor)` only when no state or protocol semantics changed.
2. **Gate 2 Static Invariants**: Run `just check-module-architecture` (RFC 169 source-role purity across `types`/`func`/`objects`/`config`/`interface`, E007 dependency direction, and zero Library-to-UI leaks) and require `enforced_violations=0`.
3. **Gate 3 Concurrency & Regression**: Run `just test-lab-layout` plus all affected heap-fenced `just test-file` suites serially, requiring `MODULE-OK`, `HARNESS-OK`, `OK`, and zero `ERROR`, `Heap overflow`, or `Stack overflow` markers.
4. **Quantitative Benchmark (Same-Baseline Comparison)**: Report before/after measurements on the same workload (e.g., audit latency, line/file reduction, violation counts) whenever performance or modularity changes.
5. **Documentation Sync & Org Contract**: Run `just org-context-audit-docs` (dual-repo Core + Lab `enforce` mode) and require `violating=0`, `passed=#t`.
6. **Rule 4a (Zero Hardware / Core / Memory / User-Path Hardcoding)**: Zero hardcoded CPU counts, memory magic numbers, or personal `/Users/...` or `/home/...` paths; scale adaptively with input size.
7. **Rule 4b (Native Semantics / Zero Extraneous Env Vars)**: Zero ad hoc toggle environment variables; features take effect natively via Yuanxu selection and L1 JSON composition.
8. **Rule 4c (Fail-Closed / Zero Defensive Exception Swallowing)**: Never silently swallow contract, parse, or boundary errors into `#f` or `'()`; emit structured fail-closed diagnostics or raise typed errors.
9. **Downstream Read-Only Isolation & Temp-Directory Hygiene**: Preserve unrelated submodules and staged entries (e.g., `packages/lambda-aitia`, `core/` on Lab-only changes) untouched and leave zero stray `/tmp` temporary directories.
10. **Rule 4d (Zero Reinvention / Zero Exemptions)**: Reuse canonical Core/Lab libraries (`json-proto`, `ai-agentic-context +document`, POO prototypes) and delete duplicates rather than maintaining compatibility stubs or exemptions.
11. **Rule 4e (Zero Engineering-Progress / Blueprint Namespace Pollution)**: Public APIs, exports, module names, and source identifiers must use domain-native naming with zero `M*`/`B*`/`P*`/`AC*`/`Wave*` progress or blueprint tags in new library code.
