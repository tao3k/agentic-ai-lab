/-
  SPDX-FileCopyrightText: 2026 tao3k team and Contributors
  SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later
-/
import LeanPoo.Verification.AlgorithmicRefutation
import EpistemicLoop.CeilingBounds

namespace AgenticAILab.GraphEngine.EpistemicLoopAndCeilings

-- =========================================================================
-- Attack 3 & Theorem 7: Bounded Deterministic-First with Oracle Handoff
-- (Refutes unbounded greedy deterministic starvation on non-separable saddles!)
-- =========================================================================

inductive DispatchStep where
  | theoreticalCeilingVerified
  | continueDeterministic
  | continueSynthesis
  | quiescent
  deriving DecidableEq, Repr

structure DetDispatchState where
  ceilingVerified : Bool
  detReady        : Bool
  holeReady       : Bool
  detFailStreak   : Nat
  maxDetFail      : Nat
  deriving DecidableEq, Repr

/-- Naive unbounded deterministic-first dispatch (old `epistemic-graph-loop.ss`
    line 293): ALWAYS dispatches deterministic tasks before ceiling checks or
    synthesis handoff, starving the oracle on non-separable saddles! -/
def naiveUnboundedDetDispatch (st : DetDispatchState) : DispatchStep :=
  if st.detReady then .continueDeterministic
  else if st.ceilingVerified then .theoreticalCeilingVerified
  else if st.holeReady then .continueSynthesis
  else .quiescent

/-- Bounded Deterministic-First with Immediate Non-Improvement Oracle Handoff:
    ceiling/plateau halt strictly dominates; deterministic moves run with 0 LLM
    calls ONLY while `detFailStreak < maxDetFail` (or no synthesis hole exists),
    and immediately yield to the synthesis oracle upon non-improvement! -/
def boundedDetFirstDispatch (st : DetDispatchState) : DispatchStep :=
  if st.ceilingVerified then .theoreticalCeilingVerified
  else if st.detReady && (decide (st.detFailStreak < st.maxDetFail) || !st.holeReady) then
    .continueDeterministic
  else if st.holeReady then .continueSynthesis
  else .quiescent

def nonSeparableStarvationWitness : DetDispatchState :=
  { ceilingVerified := false
    detReady        := true
    holeReady       := true
    detFailStreak   := 1
    maxDetFail      := 1 }

/-- Attack 3 (Constructive Kernel Refutation via `refuteOptimization_disproves`):
    Disproves naive unbounded deterministic-first dispatch by exhibiting a
    non-separable saddle state (`detReady=true, holeReady=true, detFailStreak=1,
    maxDetFail=1`) where naive dispatch starves the synthesis oracle while
    bounded deterministic-first hands off immediately to `.continueSynthesis`. -/
theorem naive_unbounded_det_first_starves_oracle_refuted :
    ¬ (∀ st : DetDispatchState,
      (boundedDetFirstDispatch st == naiveUnboundedDetDispatch st) = true) :=
  LeanPoo.Verification.refuteOptimization_disproves
    [nonSeparableStarvationWitness]
    boundedDetFirstDispatch
    naiveUnboundedDetDispatch
    (fun _ a b => a == b)
    nonSeparableStarvationWitness rfl

/-- Theorem 7: Bounded Deterministic-First with Oracle Handoff simultaneously
    guarantees:
      (a) Ceiling precedence (never overridden by deterministic tasks),
      (b) Zero-LLM fast path when `detReady = true` and `detFailStreak < maxDetFail`,
      (c) Starvation-free oracle handoff as soon as `detFailStreak ≥ maxDetFail`
          and `holeReady = true`! -/
theorem bounded_det_first_handoff_starvation_free_and_zero_oracle_when_improving
    (st : DetDispatchState) :
    (st.ceilingVerified = true →
      boundedDetFirstDispatch st = .theoreticalCeilingVerified) ∧
    (st.ceilingVerified = false → st.detReady = true → st.detFailStreak < st.maxDetFail →
      boundedDetFirstDispatch st = .continueDeterministic) ∧
    (st.ceilingVerified = false → st.holeReady = true → st.detFailStreak ≥ st.maxDetFail →
      boundedDetFirstDispatch st = .continueSynthesis) := by
  refine ⟨?_, ?_, ?_⟩
  · intro hCeil
    unfold boundedDetFirstDispatch
    simp [hCeil]
  · intro hNoCeil hDet hLt
    unfold boundedDetFirstDispatch
    have hDec : decide (st.detFailStreak < st.maxDetFail) = true := decide_eq_true hLt
    simp [hNoCeil, hDet, hDec]
  · intro hNoCeil hHole hGe
    unfold boundedDetFirstDispatch
    have hNotLt : ¬ (st.detFailStreak < st.maxDetFail) := by omega
    have hDec : decide (st.detFailStreak < st.maxDetFail) = false := decide_eq_false hNotLt
    simp [hNoCeil, hHole, hDec]


-- =========================================================================
-- Attack 5 & Theorem 9: Bounded Stutter Tolerance & Strict Non-Trivial Cycle
-- Soundness (Refutes BOTH false-cycle brittleness on single transient oracle
-- faults AND infinite stutter livelock when self-loops are blindly ignored!)
-- =========================================================================

inductive CycleCheckOutcome where
  | continueSearch
  | haltNonTrivialCycle
  | haltRepeatedStutter
  deriving DecidableEq, Repr

structure CycleGuardState where
  inPriorVisited : Bool
  sameAsLast     : Bool
  stutterStreak  : Nat
  maxStutter     : Nat
  deriving DecidableEq, Repr

/-- Naive immediate-member cycle check (`(member sd visited)`): conflates a
    single transient stutter (`A -> A`, `stutterStreak = 0 < maxStutter`) with
    a genuine oscillation cycle (`A -> B -> A`), aborting on 1 oracle glitch! -/
def naiveImmediateCycleCheck (st : CycleGuardState) : CycleCheckOutcome :=
  if st.inPriorVisited || st.sameAsLast then .haltNonTrivialCycle
  else .continueSearch

/-- Naive ignore-stutter check (`(member sd (cdr visited))`): survives single
    glitches, but admits infinite stutter livelock (`A -> A -> A -> ...`)! -/
def naiveIgnoreStutterCheck (st : CycleGuardState) : CycleCheckOutcome :=
  if st.inPriorVisited then .haltNonTrivialCycle
  else .continueSearch

/-- Bounded Stutter Tolerance + Strict Non-Trivial Cycle Guard (`epistemic-graph-loop.ss`):
    - Any return to a strictly earlier distinct state (`inPriorVisited = true`)
      halts IMMEDIATELY as `.haltNonTrivialCycle`,
    - A transient self-loop (`sameAsLast = true`, `stutterStreak < maxStutter`)
      continues cleanly to recover from single oracle/transport faults,
    - Exhausted consecutive stutter (`sameAsLast = true`, `stutterStreak >= maxStutter`)
      halts cleanly as `.haltRepeatedStutter` (zero livelock!). -/
def boundedStutterCycleCheck (st : CycleGuardState) : CycleCheckOutcome :=
  if st.inPriorVisited then .haltNonTrivialCycle
  else if st.sameAsLast && decide (st.stutterStreak ≥ st.maxStutter) then .haltRepeatedStutter
  else .continueSearch

def transientStutterWitness : CycleGuardState :=
  { inPriorVisited := false, sameAsLast := true, stutterStreak := 0, maxStutter := 2 }

def stutterLivelockWitness : CycleGuardState :=
  { inPriorVisited := false, sameAsLast := true, stutterStreak := 2, maxStutter := 2 }

/-- Attack 5a (Constructive Kernel Refutation via `refuteOptimization_disproves`):
    Disproves naive `(member sd visited)` cycle checks by exhibiting the exact
    live S4 single transient stutter witness (`stutterStreak=0 < maxStutter=2`). -/
theorem naive_stutter_as_cycle_aborts_on_single_transient_fault_refuted :
    ¬ (∀ st : CycleGuardState,
      (boundedStutterCycleCheck st == naiveImmediateCycleCheck st) = true) :=
  LeanPoo.Verification.refuteOptimization_disproves
    [transientStutterWitness]
    boundedStutterCycleCheck
    naiveImmediateCycleCheck
    (fun _ a b => a == b)
    transientStutterWitness rfl

/-- Attack 5b (Constructive Kernel Refutation via `refuteOptimization_disproves`):
    Disproves naive ignore-stutter checks by exhibiting an exhausted stutter
    livelock witness (`stutterStreak=2 >= maxStutter=2`) where ignoring self-loops
    never halts while bounded stutter halts cleanly with `.haltRepeatedStutter`. -/
theorem naive_ignore_stutter_admits_livelock_refuted :
    ¬ (∀ st : CycleGuardState,
      (boundedStutterCycleCheck st == naiveIgnoreStutterCheck st) = true) :=
  LeanPoo.Verification.refuteOptimization_disproves
    [stutterLivelockWitness]
    boundedStutterCycleCheck
    naiveIgnoreStutterCheck
    (fun _ a b => a == b)
    stutterLivelockWitness rfl

/-- Theorem 9: Bounded Stutter Tolerance & Strict Non-Trivial Cycle Soundness.
    Simultaneously guarantees:
      (a) Every true non-trivial cycle (`A -> B -> A`, `inPriorVisited = true`)
          halts immediately as `.haltNonTrivialCycle`,
      (b) Every bounded transient stutter (`stutterStreak < maxStutter`, not prior)
          continues cleanly (survives single transient oracle faults!),
      (c) Every exhausted stutter streak (`stutterStreak >= maxStutter`, `sameAsLast`)
          halts cleanly as `.haltRepeatedStutter` (zero stutter livelock!). -/
theorem bounded_stutter_and_strict_cycle_soundness
    (st : CycleGuardState) :
    (st.inPriorVisited = true →
      boundedStutterCycleCheck st = .haltNonTrivialCycle) ∧
    (st.inPriorVisited = false → st.sameAsLast = true → st.stutterStreak < st.maxStutter →
      boundedStutterCycleCheck st = .continueSearch) ∧
    (st.inPriorVisited = false → st.sameAsLast = true → st.stutterStreak ≥ st.maxStutter →
      boundedStutterCycleCheck st = .haltRepeatedStutter) := by
  refine ⟨?_, ?_, ?_⟩
  · intro hPrior
    unfold boundedStutterCycleCheck
    simp [hPrior]
  · intro hNoPrior hSame hLt
    unfold boundedStutterCycleCheck
    have hDec : decide (st.stutterStreak ≥ st.maxStutter) = false := decide_eq_false (by omega)
    simp [hNoPrior, hSame, hDec]
  · intro hNoPrior hSame hGe
    unfold boundedStutterCycleCheck
    have hDec : decide (st.stutterStreak ≥ st.maxStutter) = true := decide_eq_true hGe
    simp [hNoPrior, hSame, hDec]

-- =========================================================================
-- Attack 6 & Theorem 10: Epoch-Scoped Safety Fuse & Basin Exploration on
-- Bitemporal / Circuit-Breaker Reopen (Refutes Live S7 DOA `safety-fuse-tripped`!)
-- =========================================================================

structure ReopenBudgetState where
  cumulativeSteps : Nat
  epochSteps      : Nat
  safetyFuseCap   : Nat
  deriving DecidableEq, Repr

/-- Naive cumulative safety-fuse guard (old `epistemic-graph-loop.ss`): compares
    lifetime `cumulativeSteps` against `safetyFuseCap`, killing a reopened epoch
    at `epochSteps = 0` (`safety-fuse-tripped` DOA) whenever prior epochs used `>= fuse`! -/
def naiveCumulativeFuseTrips (st : ReopenBudgetState) : Bool :=
  decide (st.cumulativeSteps ≥ st.safetyFuseCap)

/-- Epoch-scoped safety-fuse guard: compares `epochSteps` (reset to `0` by
    `reopen-epistemic-graph-loop`) against `safetyFuseCap`. -/
def epochScopedFuseTrips (st : ReopenBudgetState) : Bool :=
  decide (st.epochSteps ≥ st.safetyFuseCap)

/-- Exact live S7 witness: Epoch 0 (S1) completed in 10 steps (`cumulativeSteps=10`),
    S7 reopened Epoch 1 (`epochSteps=0`) with `safetyFuseCap=8`! -/
def s7ReopenDoaWitness : ReopenBudgetState :=
  { cumulativeSteps := 10, epochSteps := 0, safetyFuseCap := 8 }

/-- Attack 6 (Constructive Kernel Refutation via `refuteOptimization_disproves`):
    Disproves naive cumulative safety-fuse checks using the exact live S7 reopen witness. -/
theorem naive_cumulative_step_fuse_kills_reopened_epoch_refuted :
    ¬ (∀ st : ReopenBudgetState,
      (epochScopedFuseTrips st == naiveCumulativeFuseTrips st) = true) :=
  LeanPoo.Verification.refuteOptimization_disproves
    [s7ReopenDoaWitness]
    epochScopedFuseTrips
    naiveCumulativeFuseTrips
    (fun _ a b => a == b)
    s7ReopenDoaWitness rfl

/-- Theorem 10: Epoch-Scoped Safety Fuse Reopen Soundness.
    For any positive `safetyFuseCap > 0`:
      (a) A freshly reopened epoch (`epochSteps = 0`) NEVER trips the safety fuse
          regardless of how many lifetime `cumulativeSteps` prior epochs executed,
      (b) Any runaway reopened epoch (`epochSteps ≥ safetyFuseCap`) STILL trips the
          safety fuse fail-closed! -/
theorem epoch_scoped_fuse_and_basin_reopen_soundness
    (st : ReopenBudgetState) :
    (st.epochSteps = 0 → st.safetyFuseCap > 0 → epochScopedFuseTrips st = false) ∧
    (st.epochSteps ≥ st.safetyFuseCap → epochScopedFuseTrips st = true) := by
  refine ⟨?_, ?_⟩
  · intro hZero hPos
    unfold epochScopedFuseTrips
    exact decide_eq_false (by omega)
  · intro hGe
    unfold epochScopedFuseTrips
    exact decide_eq_true hGe

-- =========================================================================
-- Attack 7 & Theorem 11: Headroom-Stratified Plateau Halting Soundness
-- (Refutes Live Wave 3b S1 Premature `zero-headroom-lyapunov-plateau` on
-- Open Theoretical Ceiling Headroom `effH = 0.286 > hEps = 0.02`!)
-- =========================================================================

inductive PlateauHaltOutcome where
  | continueExploring
  | haltZeroHeadroomPlateau
  | haltOpenHeadroomBasin
  | haltInadmissibleBlocked
  deriving DecidableEq, Repr

structure PlateauEvalState where
  allAdm          : Bool
  effHeadroomMilli : Nat
  headroomEpsMilli : Nat
  plateauStreak   : Nat
  plateauWindow   : Nat
  openPlateauWin  : Nat
  deriving DecidableEq, Repr

/-- Naive headroom-blind `2 * pWin` plateau guard (old `epistemic-graph-loop.ss`):
    conflates open-headroom basin stalls (`effH > hEps`) with
    `.haltZeroHeadroomPlateau` and hardcodes `2 * pWin` regardless of `openPlateauWin`! -/
def naiveHeadroomBlindPlateau (st : PlateauEvalState) : PlateauHaltOutcome :=
  if st.allAdm &&
     ((decide (st.plateauStreak ≥ st.plateauWindow) && decide (st.effHeadroomMilli ≤ st.headroomEpsMilli)) ||
      decide (st.plateauStreak ≥ 2 * st.plateauWindow)) then
    .haltZeroHeadroomPlateau
  else if !st.allAdm && decide (st.plateauStreak ≥ 2 * st.plateauWindow) then
    .haltInadmissibleBlocked
  else
    .continueExploring

/-- Headroom-Stratified Plateau Guard (`epistemic-graph-loop.ss`):
    - `.haltZeroHeadroomPlateau` ONLY when `allAdm ∧ effH ≤ hEps ∧ pStreak ≥ pWin`,
    - `.haltOpenHeadroomBasin` ONLY when `allAdm ∧ effH > hEps ∧ pStreak ≥ openPlateauWin`,
    - `.haltInadmissibleBlocked` when `¬allAdm ∧ pStreak ≥ openPlateauWin`,
    - `.continueExploring` otherwise (never falsely certifying zero headroom!). -/
def headroomStratifiedPlateau (st : PlateauEvalState) : PlateauHaltOutcome :=
  if st.allAdm && decide (st.effHeadroomMilli ≤ st.headroomEpsMilli) &&
     decide (st.plateauStreak ≥ st.plateauWindow) then
    .haltZeroHeadroomPlateau
  else if st.allAdm && decide (st.effHeadroomMilli > st.headroomEpsMilli) &&
          decide (st.plateauStreak ≥ st.openPlateauWin) then
    .haltOpenHeadroomBasin
  else if !st.allAdm && decide (st.plateauStreak ≥ st.openPlateauWin) then
    .haltInadmissibleBlocked
  else
    .continueExploring

/-- Exact live Wave 3b S1 witness: `hier_roof = 71.36%` (`effH = 286m > hEps = 20m`),
    `plateauStreak = 4`, `plateauWindow = 2`, `openPlateauWin = 6`! -/
def liveS1OpenHeadroomPrematurePlateauWitness : PlateauEvalState :=
  { allAdm := true, effHeadroomMilli := 286, headroomEpsMilli := 20,
    plateauStreak := 4, plateauWindow := 2, openPlateauWin := 6 }

/-- Attack 7 (Constructive Kernel Refutation via `refuteOptimization_disproves`):
    Disproves naive headroom-blind `2 * pWin` plateau halting using the exact
    live Wave 3b S1 counterexample where open headroom (`286m > 20m`) was falsely
    certified as `.haltZeroHeadroomPlateau`! -/
theorem naive_headroom_blind_plateau_falsely_certifies_zero_headroom_refuted :
    ¬ (∀ st : PlateauEvalState,
      (headroomStratifiedPlateau st == naiveHeadroomBlindPlateau st) = true) :=
  LeanPoo.Verification.refuteOptimization_disproves
    [liveS1OpenHeadroomPrematurePlateauWitness]
    headroomStratifiedPlateau
    naiveHeadroomBlindPlateau
    (fun _ a b => a == b)
    liveS1OpenHeadroomPrematurePlateauWitness rfl

/-- Theorem 11: Headroom-Stratified Plateau Soundness.
    Simultaneously guarantees:
      (a) `.haltZeroHeadroomPlateau` is certified ONLY when `allAdm = true`,
          `effHeadroomMilli ≤ headroomEpsMilli`, AND `plateauStreak ≥ plateauWindow`
          (ZERO false zero-headroom certifications under open headroom!),
      (b) Under open headroom (`effH > hEps`) with `plateauStreak < openPlateauWin`,
          search strictly continues (`.continueExploring`),
      (c) Under open headroom (`allAdm = true`, `effH > hEps`, `plateauStreak ≥ openPlateauWin`),
          search halts cleanly with `.haltOpenHeadroomBasin` (zero runaway!),
      (d) Whenever `allAdm = false`, NEVER certifies either plateau! -/
theorem headroom_stratified_plateau_soundness
    (st : PlateauEvalState) :
    (headroomStratifiedPlateau st = .haltZeroHeadroomPlateau →
      st.allAdm = true ∧ st.effHeadroomMilli ≤ st.headroomEpsMilli ∧
      st.plateauStreak ≥ st.plateauWindow) ∧
    (st.effHeadroomMilli > st.headroomEpsMilli → st.plateauStreak < st.openPlateauWin →
      headroomStratifiedPlateau st = .continueExploring) ∧
    (st.allAdm = true → st.effHeadroomMilli > st.headroomEpsMilli →
      st.plateauStreak ≥ st.openPlateauWin →
      headroomStratifiedPlateau st = .haltOpenHeadroomBasin) ∧
    (st.allAdm = false →
      headroomStratifiedPlateau st ≠ .haltZeroHeadroomPlateau ∧
      headroomStratifiedPlateau st ≠ .haltOpenHeadroomBasin) := by
  refine ⟨?_, ?_, ?_, ?_⟩
  · intro hZ
    unfold headroomStratifiedPlateau at hZ
    split at hZ
    · rename_i hCond
      simp only [Bool.and_eq_true, decide_eq_true_eq] at hCond
      exact ⟨hCond.1.1, hCond.1.2, hCond.2⟩
    · split at hZ
      · cases hZ
      · split at hZ <;> cases hZ
  · intro hGt hLt
    unfold headroomStratifiedPlateau
    have hLeF : decide (st.effHeadroomMilli ≤ st.headroomEpsMilli) = false := decide_eq_false (by omega)
    have hOpF : decide (st.plateauStreak ≥ st.openPlateauWin) = false := decide_eq_false (by omega)
    simp [hLeF, hOpF]
  · intro hAdm hGt hGe
    unfold headroomStratifiedPlateau
    have hLeF : decide (st.effHeadroomMilli ≤ st.headroomEpsMilli) = false := decide_eq_false (by omega)
    have hGtT : decide (st.effHeadroomMilli > st.headroomEpsMilli) = true := decide_eq_true hGt
    have hOpT : decide (st.plateauStreak ≥ st.openPlateauWin) = true := decide_eq_true hGe
    simp [hAdm, hLeF, hGtT, hOpT]
  · intro hBad
    unfold headroomStratifiedPlateau
    cases decide (st.plateauStreak ≥ st.openPlateauWin) <;> simp [hBad]


-- =========================================================================
-- Wave 7 — Attack 9 & Theorem 13:
-- Ambiguity-Band Two-Window Tail-Jitter Discharge Soundness
-- (Refutes live Wave 6 S7 single-window borderline discharge where Window 1
-- landed at `1.42x <= 1.50x` inside `(1.325x, 1.50x]` while Window 2 measured
-- `1.53x > 1.50x`!)
-- =========================================================================

structure TwoWindowTailJitterProbe where
  w1P50          : Nat  -- Window 1 median3 latency (us)
  w1P99          : Nat  -- Window 1 nearest-rank max3 tail latency (us)
  w2P50          : Nat  -- Window 2 median3 latency (us)
  w2P99          : Nat  -- Window 2 nearest-rank max3 tail latency (us)
  maxJitterMilli : Nat  -- Allowed p99/p50 ratio * 1000 (e.g. 1500 = 1.50x)
  deriving DecidableEq, Repr

/-- Tail-jitter admissibility (`1000 * p99 <= maxJitterMilli * p50` with `p50 > 0`). -/
def tailJitterWindowAdmissible (p50 p99 maxJitterMilli : Nat) : Bool :=
  decide (p50 > 0) && decide (1000 * p99 ≤ maxJitterMilli * p50)

/-- Ambiguity-band floor in milli-units:
    `1000 + floor(65 * (maxJitterMilli - 1000) / 100)`.
    For `maxJitterMilli = 1500` (`1.50x`), this yields `1325` (`1.325x`):
    clean schedules (`<= 1.325x`) pay ZERO second-window overhead, while
    borderline schedules in `(1.325x, 1.50x]` MUST survive Window 2! -/
def tailJitterAmbiguityBandFloorMilli (maxJitterMilli : Nat) : Nat :=
  1000 + (65 * (maxJitterMilli - 1000)) / 100

def tailJitterInAmbiguityBand (p50 p99 maxJitterMilli : Nat) : Bool :=
  tailJitterWindowAdmissible p50 p99 maxJitterMilli &&
  decide (1000 * p99 > tailJitterAmbiguityBandFloorMilli maxJitterMilli * p50)

/-- Naive single-window discharge (Wave 6): accepts any Window 1 `<= maxJitterMilli`
    with zero margin, letting a borderline `1.42x` window certify a `1.53x` schedule! -/
def naiveSingleWindowTailDischarge (p : TwoWindowTailJitterProbe) : Bool :=
  tailJitterWindowAdmissible p.w1P50 p.w1P99 p.maxJitterMilli

/-- Ambiguity-band two-window discharge (Wave 7):
    - Window 1 fails `maxJitterMilli` => reject immediately (`false`).
    - Window 1 is clearly calm (`<= ambiguityBandFloor`) => fast-path accept (`true`, 0 extra samples!).
    - Window 1 lands in `(ambiguityBandFloor, maxJitterMilli]` => require Window 2 `<= maxJitterMilli`! -/
def twoWindowAmbiguityBandTailDischarge (p : TwoWindowTailJitterProbe) : Bool :=
  if !tailJitterWindowAdmissible p.w1P50 p.w1P99 p.maxJitterMilli then
    false
  else if tailJitterInAmbiguityBand p.w1P50 p.w1P99 p.maxJitterMilli then
    tailJitterWindowAdmissible p.w2P50 p.w2P99 p.maxJitterMilli
  else
    true

/-- Exact live Wave 6 S7 counterexample: Window 1 `104/148 (1.42x)` lands in
    `(1.325x, 1.50x]`, while Window 2 measures `104/159 (1.53x > 1.50x)`! -/
def liveS7BorderlineTailJitterWitness : TwoWindowTailJitterProbe :=
  { w1P50 := 104, w1P99 := 148,
    w2P50 := 104, w2P99 := 159,
    maxJitterMilli := 1500 }

/-- Attack 9 (Constructive Kernel Refutation via `refuteOptimization_disproves`):
    Disproves single-window tail-jitter discharge using the exact live Wave 6 S7
    borderline witness (`1.42x -> 1.53x > 1.50x`). -/
theorem naive_single_window_tail_discharge_slips_borderline_jitter_refuted :
    ¬ (∀ p : TwoWindowTailJitterProbe,
      (twoWindowAmbiguityBandTailDischarge p == naiveSingleWindowTailDischarge p) = true) :=
  LeanPoo.Verification.refuteOptimization_disproves
    [liveS7BorderlineTailJitterWitness]
    twoWindowAmbiguityBandTailDischarge
    naiveSingleWindowTailDischarge
    (fun _ a b => a == b)
    liveS7BorderlineTailJitterWitness rfl

/-- Theorem 13: Ambiguity-Band Two-Window Tail-Jitter Discharge Soundness.
    Simultaneously guarantees:
      (a) Fast-Path Zero Overhead: any calm schedule (`w1P50 > 0` and
          `1000 * w1P99 <= ambigFloor * w1P50 <= maxJr * w1P50`) discharges on
          Window 1 alone without inspecting Window 2,
      (b) Borderline Veto: any schedule whose Window 1 lands in the ambiguity
          band `(ambigFloor, maxJr]` and whose Window 2 breaches `maxJr` is
          strictly rejected (`= false`),
      (c) Two-Window Certification Invariant: whenever an ambiguity-band
          schedule discharges (`= true`), BOTH Window 1 AND Window 2 satisfy
          `1000 * p99 <= maxJr * p50`! -/
theorem ambiguity_band_two_window_tail_discharge_soundness
    (p : TwoWindowTailJitterProbe) :
    (p.maxJitterMilli ≥ 1000 → p.w1P50 > 0 →
      1000 * p.w1P99 ≤ tailJitterAmbiguityBandFloorMilli p.maxJitterMilli * p.w1P50 →
      twoWindowAmbiguityBandTailDischarge p = true) ∧
    (tailJitterInAmbiguityBand p.w1P50 p.w1P99 p.maxJitterMilli = true →
      1000 * p.w2P99 > p.maxJitterMilli * p.w2P50 →
      twoWindowAmbiguityBandTailDischarge p = false) ∧
    (tailJitterInAmbiguityBand p.w1P50 p.w1P99 p.maxJitterMilli = true →
      twoWindowAmbiguityBandTailDischarge p = true →
      1000 * p.w1P99 ≤ p.maxJitterMilli * p.w1P50 ∧
      1000 * p.w2P99 ≤ p.maxJitterMilli * p.w2P50) := by
  refine ⟨?_, ?_, ?_⟩
  · intro hMaxGe hP50Pos hCalm
    have hFloorLe : tailJitterAmbiguityBandFloorMilli p.maxJitterMilli ≤ p.maxJitterMilli := by
      unfold tailJitterAmbiguityBandFloorMilli; omega
    have hW1Le : 1000 * p.w1P99 ≤ p.maxJitterMilli * p.w1P50 :=
      Nat.le_trans hCalm (Nat.mul_le_mul_right p.w1P50 hFloorLe)
    have hAdm : tailJitterWindowAdmissible p.w1P50 p.w1P99 p.maxJitterMilli = true := by
      unfold tailJitterWindowAdmissible
      simp [decide_eq_true hP50Pos, decide_eq_true hW1Le]
    have hNotAmb : tailJitterInAmbiguityBand p.w1P50 p.w1P99 p.maxJitterMilli = false := by
      unfold tailJitterInAmbiguityBand
      have hNotGt : decide (1000 * p.w1P99 > tailJitterAmbiguityBandFloorMilli p.maxJitterMilli * p.w1P50) = false :=
        decide_eq_false (by omega)
      simp [hAdm, hNotGt]
    unfold twoWindowAmbiguityBandTailDischarge
    simp [hAdm, hNotAmb]
  · intro hAmb hW2Bad
    have hW1Adm : tailJitterWindowAdmissible p.w1P50 p.w1P99 p.maxJitterMilli = true := by
      unfold tailJitterInAmbiguityBand at hAmb
      simp only [Bool.and_eq_true] at hAmb
      exact hAmb.1
    have hW2F : tailJitterWindowAdmissible p.w2P50 p.w2P99 p.maxJitterMilli = false := by
      unfold tailJitterWindowAdmissible
      have hNotLe : decide (1000 * p.w2P99 ≤ p.maxJitterMilli * p.w2P50) = false :=
        decide_eq_false (by omega)
      simp [hNotLe]
    unfold twoWindowAmbiguityBandTailDischarge
    simp [hW1Adm, hAmb, hW2F]
  · intro hAmb hOk
    have hW1Adm : tailJitterWindowAdmissible p.w1P50 p.w1P99 p.maxJitterMilli = true := by
      unfold tailJitterInAmbiguityBand at hAmb
      simp only [Bool.and_eq_true] at hAmb
      exact hAmb.1
    unfold twoWindowAmbiguityBandTailDischarge at hOk
    simp [hW1Adm, hAmb] at hOk
    unfold tailJitterWindowAdmissible at hW1Adm hOk
    simp only [Bool.and_eq_true, decide_eq_true_eq] at hW1Adm hOk
    exact ⟨hW1Adm.2, hOk.2⟩


end AgenticAILab.GraphEngine.EpistemicLoopAndCeilings
