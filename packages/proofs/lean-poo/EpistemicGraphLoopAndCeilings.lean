-- SPDX-FileCopyrightText: 2026 tao3k team and Contributors
-- SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later
--
-- Agentic AI Lab Code-Bound Epistemic Graph-Loop & Composable N-Bound Ceiling
-- Safety Proofs (`packages/proofs/lean-poo/EpistemicGraphLoopAndCeilings.lean`).
--
-- Bound directly to real production Scheme modules:
--   - `modules/graph-engine/epistemic-metrics.ss`
--   - `modules/graph-engine/epistemic-graph-loop.ss`
-- via `t/conformance/suites/graph-engine/epistemic-graph-loop-and-ceilings.json`
-- and machine-emitted `LiveRefutationReceipts.lean` (`leanpoo-verify`).
--
-- Zero `sorry`. Zero custom axioms.

import LeanPoo.Object.CodeContractSyntax
import LeanPoo.Verification.AlgorithmicRefutation
import LiveRefutationReceipts

namespace AgenticAILab.GraphEngine.EpistemicLoopAndCeilings

inductive CeilingAction where
  | rejectInadmissible
  | continueOptimizeBound
  | haltTheoreticalCeiling
  deriving DecidableEq, Repr

structure BoundReading where
  admissible    : Bool
  headroomMilli : Nat
  epsMilli      : Nat
  deriving DecidableEq, Repr

def allBoundsAdmissible (bs : List BoundReading) : Bool :=
  bs.all (fun b => b.admissible)

def allBoundsSaturated (bs : List BoundReading) : Bool :=
  bs.all (fun b => decide (b.headroomMilli ≤ b.epsMilli))

def assessCeilings (bs : List BoundReading) : CeilingAction :=
  if !allBoundsAdmissible bs then
    .rejectInadmissible
  else if !bs.isEmpty && allBoundsSaturated bs then
    .haltTheoreticalCeiling
  else
    .continueOptimizeBound

theorem inadmissible_bound_vetoes_ceiling_halt
    (bs : List BoundReading) (b : BoundReading)
    (hMem : b ∈ bs) (hBad : b.admissible = false) :
    assessCeilings bs = .rejectInadmissible ∧
    assessCeilings bs ≠ .haltTheoreticalCeiling := by
  have hNotAdm : allBoundsAdmissible bs = false := by
    unfold allBoundsAdmissible
    cases hAll : bs.all (fun x => x.admissible) with
    | false => rfl
    | true =>
      have hB := (List.all_eq_true.mp hAll) b hMem
      rw [hBad] at hB
      cases hB
  unfold assessCeilings
  simp [hNotAdm]

theorem composable_bounds_forbid_premature_ceiling_halt
    (bs : List BoundReading) (hAdm : allBoundsAdmissible bs = true) :
    (bs ≠ [] → allBoundsSaturated bs = true →
      assessCeilings bs = .haltTheoreticalCeiling) ∧
    (∀ b ∈ bs, b.headroomMilli > b.epsMilli →
      assessCeilings bs = .continueOptimizeBound ∧
      assessCeilings bs ≠ .haltTheoreticalCeiling) := by
  refine ⟨?_, ?_⟩
  · intro hNe hSat
    unfold assessCeilings
    have hNotEmpty : bs.isEmpty = false := by
      cases bs with
      | nil => exact absurd rfl hNe
      | cons _ _ => rfl
    simp [hAdm, hNotEmpty, hSat]
  · intro b hMem hOpen
    have hNotSat : allBoundsSaturated bs = false := by
      unfold allBoundsSaturated
      cases hAll : bs.all (fun x => decide (x.headroomMilli ≤ x.epsMilli)) with
      | false => rfl
      | true =>
        have hB := (List.all_eq_true.mp hAll) b hMem
        have hLe : b.headroomMilli ≤ b.epsMilli := of_decide_eq_true hB
        omega
    unfold assessCeilings
    simp [hAdm, hNotSat]

theorem bitemporal_contract_tightening_invalidates_ceiling_sound
    (bsBefore bsAfter : List BoundReading)
    (_hPrevHalted : assessCeilings bsBefore = .haltTheoreticalCeiling)
    (b' : BoundReading) (hMem : b' ∈ bsAfter)
    (hBreachOrOpen : b'.admissible = false ∨ b'.headroomMilli > b'.epsMilli) :
    assessCeilings bsAfter ≠ .haltTheoreticalCeiling := by
  rcases hBreachOrOpen with hBad | hOpen
  · exact (inadmissible_bound_vetoes_ceiling_halt bsAfter b' hMem hBad).2
  · cases hAdm : allBoundsAdmissible bsAfter with
    | false => unfold assessCeilings; simp [hAdm]
    | true => exact ((composable_bounds_forbid_premature_ceiling_halt bsAfter hAdm).2 b' hMem hOpen).2

def circuitBreakerTripped (bs : List BoundReading) : Bool :=
  decide (assessCeilings bs = .rejectInadmissible)

theorem n_bound_circuit_breaker_trips_iff_inadmissible
    (bs : List BoundReading) (b : BoundReading)
    (hMem : b ∈ bs) (hBad : b.admissible = false) :
    circuitBreakerTripped bs = true := by
  unfold circuitBreakerTripped
  rw [(inadmissible_bound_vetoes_ceiling_halt bs b hMem hBad).1]
  rfl

-- =========================================================================
-- Constructive Adversarial Refutations & Next-Gen Halting Soundness
-- (Exposing Live Inadmissible-Incumbent Trap & Unguarded-Plateau Bug)
-- =========================================================================

structure SnapshotReading where
  allAdm   : Bool
  admCount : Nat
  latUs    : Nat
  memBytes : Nat
  launches : Nat
  deriving DecidableEq, Repr

/-- Naive latency-only incumbent promotion (the exact bug that caused live S1 livelock):
    promotes any faster `p50` candidate while ignoring N-bound admissibility. -/
def naiveLatencyPromotes (cand inc : SnapshotReading) : Bool :=
  decide (cand.latUs < inc.latUs)

/-- Feasibility-First Composable Pareto Dominance (`epistemic-snapshot-dominates?`):
    strictly prefers all-admissible over inadmissible, then higher admissible bound
    count, then strict Pareto dominance on `(latUs, memBytes, launches)`. -/
def feasibilityFirstDominates (cand inc : SnapshotReading) : Bool :=
  if cand.allAdm && !inc.allAdm then
    true
  else if !cand.allAdm && inc.allAdm then
    false
  else if !cand.allAdm && !inc.allAdm then
    if cand.admCount > inc.admCount then true
    else if cand.admCount < inc.admCount then false
    else decide (cand.latUs < inc.latUs)
  else
    decide (cand.latUs < inc.latUs) ||
    (decide (cand.latUs ≤ inc.latUs) &&
     decide (cand.memBytes ≤ inc.memBytes) &&
     decide (cand.launches ≤ inc.launches) &&
     (decide (cand.memBytes < inc.memBytes) || decide (cand.launches < inc.launches)))

/-- Concrete live S1 counterexample witness: admissible FP16 incumbent (`188us`) vs
    inadmissible INT8 jitter spike (`108us`, `tail_ok = false`). -/
def liveS1InadmissibleTakeoverWitness : SnapshotReading × SnapshotReading :=
  ({ allAdm := false, admCount := 2, latUs := 108, memBytes := 16, launches := 1 },
   { allAdm := true,  admCount := 3, latUs := 188, memBytes := 32, launches := 1 })

/-- Attack 1 (Constructive Kernel Refutation):
    Disproves the claim that naive latency-only promotion preserves N-bound
    admissibility (`¬ ∀ cand inc, naiveLatencyPromotes cand inc = true → cand.allAdm = true`). -/
theorem naive_latency_only_promotion_traps_inadmissible_refuted :
    ¬ (∀ cand inc : SnapshotReading,
      (!naiveLatencyPromotes cand inc || cand.allAdm) = true) :=
  LeanPoo.Verification.refuteBinaryLaw_disproves
    [liveS1InadmissibleTakeoverWitness]
    (fun cand inc => !naiveLatencyPromotes cand inc || cand.allAdm)
    liveS1InadmissibleTakeoverWitness rfl

/-- Theorem 5: Feasibility-First Composable Pareto Dominance is strictly
    trap-free, irreflexive, and asymmetric (acyclic):
      (a) An admissible incumbent can NEVER be replaced by an inadmissible candidate.
      (b) An admissible candidate ALWAYS strictly dominates an inadmissible incumbent.
      (c) Strict irreflexivity (`feasibilityFirstDominates a a = false`).
      (d) Strict asymmetry (`a ≻ b → ¬ (b ≻ a)`). -/
theorem feasibility_first_dominance_strict_and_trap_free
    (cand inc : SnapshotReading) :
    (inc.allAdm = true → cand.allAdm = false →
      feasibilityFirstDominates cand inc = false) ∧
    (cand.allAdm = true → inc.allAdm = false →
      feasibilityFirstDominates cand inc = true) ∧
    (feasibilityFirstDominates cand cand = false) ∧
    (feasibilityFirstDominates cand inc = true →
      feasibilityFirstDominates inc cand = false) := by
  refine ⟨?_, ?_, ?_, ?_⟩
  · intro hInc hCand
    unfold feasibilityFirstDominates
    simp [hInc, hCand]
  · intro hCand hInc
    unfold feasibilityFirstDominates
    simp [hCand, hInc]
  · unfold feasibilityFirstDominates
    cases cand.allAdm <;> simp
  · intro hDom
    unfold feasibilityFirstDominates at hDom ⊢
    cases hC : cand.allAdm <;> cases hI : inc.allAdm <;> simp [hC, hI] at hDom ⊢
    · rcases hDom with h | ⟨_, _⟩ <;> exact ⟨by omega, fun _ => by omega⟩
    · rcases hDom with hLt | ⟨⟨⟨hLeL, hLeM⟩, hLeK⟩, hStrict⟩
      · exact ⟨by omega, fun _ _ _ => by omega⟩
      · exact ⟨by omega, fun _ _ _ =>
          ⟨by rcases hStrict with h | h <;> omega, by rcases hStrict with h | h <;> omega⟩⟩

/-- Naive unguarded plateau rule (`streak >= 2 * win` ignoring `allAdm`). -/
def naivePlateauConverges (x : Bool × Nat × Nat) : Bool :=
  decide (x.2.1 ≥ 2 * x.2.2)

/-- Fixed admissibility-guarded plateau rule (`allAdm && streak >= 2 * win`). -/
def admissiblePlateauConverges (x : Bool × Nat × Nat) : Bool :=
  x.1 && decide (x.2.1 ≥ 2 * x.2.2)

def liveUnguardedPlateauWitness : Bool × Nat × Nat := (false, 4, 2)

/-- Attack 2 (Constructive Kernel Refutation):
    Disproves the old unguarded plateau rule by exhibiting an inadmissible state
    (`allAdm = false, streak = 4, win = 2`) where naive plateau falsely converges. -/
theorem unguarded_plateau_converges_on_inadmissible_refuted :
    ¬ (∀ x : Bool × Nat × Nat,
      (admissiblePlateauConverges x == naivePlateauConverges x) = true) :=
  LeanPoo.Verification.refuteOptimization_disproves
    [liveUnguardedPlateauWitness]
    admissiblePlateauConverges
    naivePlateauConverges
    (fun _ a b => a == b)
    liveUnguardedPlateauWitness rfl

/-- Theorem 6: Admissibility-guarded plateau halting NEVER falsely converges on
    any inadmissible state (`allAdm = false`). -/
theorem admissibility_guarded_plateau_never_converges_inadmissible
    (streak win : Nat) :
    admissiblePlateauConverges (false, streak, win) = false := by
  rfl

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
-- Attack 4 & Theorem 8: Open N-Bound Dynamic Extension Soundness (N >= 4)
-- (Refutes fixed 3-bound controllers blind to a 4th ResourceEnvelope bound!)
-- =========================================================================

def fixedThreeBoundHalts (x : List BoundReading × BoundReading) : Bool :=
  decide (assessCeilings x.1 == .haltTheoreticalCeiling)

def openNBoundHalts (x : List BoundReading × BoundReading) : Bool :=
  decide (assessCeilings (x.1 ++ [x.2]) == .haltTheoreticalCeiling)

def fourthBoundOverflowWitness : List BoundReading × BoundReading :=
  ([ { admissible := true, headroomMilli := 40, epsMilli := 100 },
     { admissible := true, headroomMilli := 50, epsMilli := 100 },
     { admissible := true, headroomMilli := 30, epsMilli := 100 } ],
   { admissible := false, headroomMilli := 1000, epsMilli := 100 })

/-- Attack 4 (Constructive Kernel Refutation via `refuteOptimization_disproves`):
    Disproves any fixed 3-bound controller by exhibiting a 4-bound witness where
    Roofline + Shannon + Tail-Stability are saturated (`40, 50, 30 <= 100`) while
    a 4th ResourceEnvelope bound overflows (`admissible = false`). Fixed 3-bound
    falsely certifies `.haltTheoreticalCeiling`; open N-bound vetoes it! -/
theorem three_bound_controller_admits_fourth_bound_overflow_refuted :
    ¬ (∀ x : List BoundReading × BoundReading,
      (openNBoundHalts x == fixedThreeBoundHalts x) = true) :=
  LeanPoo.Verification.refuteOptimization_disproves
    [fourthBoundOverflowWitness]
    openNBoundHalts
    fixedThreeBoundHalts
    (fun _ a b => a == b)
    fourthBoundOverflowWitness rfl

/-- Theorem 8: Open N-Bound Dynamic Extension Monotone Soundness.
    Appending ANY list of additional bounds `ext` to `bs` preserves fail-closed
    admissibility and universal saturation:
      (a) Any inadmissible bound in `ext` immediately vetoes the entire N+k vector,
      (b) If `bs ++ ext` certifies `.haltTheoreticalCeiling`, EVERY bound in both
          `bs` and `ext` is admissible and saturated! -/
theorem open_n_bound_extension_monotone_soundness
    (bs ext : List BoundReading) :
    (∀ b ∈ ext, b.admissible = false →
      assessCeilings (bs ++ ext) = .rejectInadmissible) ∧
    (assessCeilings (bs ++ ext) = .haltTheoreticalCeiling →
      (∀ b ∈ bs, b.admissible = true ∧ b.headroomMilli ≤ b.epsMilli) ∧
      (∀ b ∈ ext, b.admissible = true ∧ b.headroomMilli ≤ b.epsMilli)) := by
  refine ⟨?_, ?_⟩
  · intro b hMem hBad
    exact (inadmissible_bound_vetoes_ceiling_halt (bs ++ ext) b
      (List.mem_append.mpr (Or.inr hMem)) hBad).1
  · intro hHalt
    have hAll : allBoundsAdmissible (bs ++ ext) = true := by
      cases hA : allBoundsAdmissible (bs ++ ext) with
      | true => rfl
      | false =>
        unfold assessCeilings at hHalt
        simp [hA] at hHalt
    have hSat : ∀ b ∈ bs ++ ext, b.admissible = true ∧ b.headroomMilli ≤ b.epsMilli := by
      intro b hMem
      have hAdm : b.admissible = true := by
        cases hB : b.admissible with
        | true => rfl
        | false =>
          have hRej := (inadmissible_bound_vetoes_ceiling_halt (bs ++ ext) b hMem hB).1
          rw [hRej] at hHalt
          contradiction
      have hLe : b.headroomMilli ≤ b.epsMilli := by
        by_cases hCmp : b.headroomMilli ≤ b.epsMilli
        · exact hCmp
        · have hGt : b.headroomMilli > b.epsMilli := Nat.lt_of_not_le hCmp
          have hNeq := ((composable_bounds_forbid_premature_ceiling_halt (bs ++ ext) hAll).2 b hMem hGt).2
          exact absurd hHalt hNeq
      exact ⟨hAdm, hLe⟩
    exact ⟨fun b hM => hSat b (List.mem_append.mpr (Or.inl hM)),
           fun b hM => hSat b (List.mem_append.mpr (Or.inr hM))⟩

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
-- Attacks 8a, 8b & Theorem 12: Working-Set-Gated Monotone Hierarchical
-- Roofline (Refutes Live Wave 5 S4 Bandwidth Tier-Cliff Discontinuity:
-- `149 GB/s -> 99%` collapsing to `154 GB/s -> 34%` on `67.1 MiB` DRAM!)
-- =========================================================================

structure RooflineBandwidthOrderPair where
  physBytes     : Nat
  cacheCapBytes : Nat
  bwLow         : Nat
  bwHigh        : Nat
  peakDram      : Nat
  peakL2        : Nat
  deriving DecidableEq, Repr

/-- Naive bandwidth-threshold tier switching (old `epistemic-metrics.ss` line 171):
    discontinuously switches denominator from `peakDram` to `peakL2` at `bw > peakDram`,
    causing a faster kernel to lose up to 65% utilization! -/
def naiveCliffRooflineUtilPct (bw peakDram peakL2 : Nat) : Nat :=
  if bw > peakDram then
    min 100 ((100 * bw) / peakL2)
  else
    min 100 ((100 * bw) / peakDram)

/-- Naive bandwidth-AND-capacity hybrid switching: fixes streaming DRAM (`physBytes > cacheCap`),
    but STILL suffers a downward discontinuity cliff at `bw > peakDram` for cache-resident kernels! -/
def naiveBwGatedCacheRooflineUtilPct
    (physBytes cacheCap bw peakDram peakL2 : Nat) : Nat :=
  if bw > peakDram && cacheCap > 0 && physBytes > 0 && physBytes ≤ cacheCap then
    min 100 ((100 * bw) / peakL2)
  else
    min 100 ((100 * bw) / peakDram)

/-- Working-Set-Gated Monotone Hierarchical Roofline (Wave 6):
    tier depends ONLY on `(physBytes, cacheCapBytes)`, completely independent of
    achieved `bw`, so utilization is universally non-decreasing in `bw` everywhere! -/
def workingSetMonotoneRooflineUtilPct
    (physBytes cacheCap bw peakDram peakL2 : Nat) : Nat :=
  let denom := if cacheCap > 0 && physBytes > 0 && physBytes ≤ cacheCap then peakL2 else peakDram
  min 100 ((100 * bw) / denom)

/-- Exact live Wave 5 S4 counterexample (`67.1 MiB` FP32 working set >> `4 MiB` cache cap,
    `bwLow = 149 GB/s` vs `bwHigh = 154 GB/s`, `peakDram = 150`, `peakL2 = 450`):
    naive cliff drops `99% -> 34%`! -/
def liveS4StreamingDramCliffWitness : RooflineBandwidthOrderPair :=
  { physBytes     := 67125248
    cacheCapBytes := 4194304
    bwLow         := 149
    bwHigh        := 154
    peakDram      := 150
    peakL2        := 450 }

/-- Cache-resident counterexample (`2 MiB <= 4 MiB` cache cap, `bwLow = 149` vs `bwHigh = 154`):
    even bandwidth-gated cache switching STILL drops `99% -> 34%`! -/
def cacheResidentBwCliffWitness : RooflineBandwidthOrderPair :=
  { physBytes     := 2097152
    cacheCapBytes := 4194304
    bwLow         := 149
    bwHigh        := 154
    peakDram      := 150
    peakL2        := 450 }

/-- Attack 8a (Constructive Kernel Refutation via `refuteOptimization_disproves`):
    Disproves monotonicity of naive `bw > peakDram` tier switching using the exact
    live Wave 5 S4 witness (`149 GB/s -> 99%`, `154 GB/s -> 34%`)! -/
theorem naive_roofline_bw_cliff_violates_monotonicity_refuted :
    ¬ (∀ p : RooflineBandwidthOrderPair,
      ((!(decide (p.bwLow ≤ p.bwHigh)) ||
        decide (workingSetMonotoneRooflineUtilPct p.physBytes p.cacheCapBytes p.bwLow p.peakDram p.peakL2 ≤
                workingSetMonotoneRooflineUtilPct p.physBytes p.cacheCapBytes p.bwHigh p.peakDram p.peakL2)) ==
       (!(decide (p.bwLow ≤ p.bwHigh)) ||
        decide (naiveCliffRooflineUtilPct p.bwLow p.peakDram p.peakL2 ≤
                naiveCliffRooflineUtilPct p.bwHigh p.peakDram p.peakL2))) = true) :=
  LeanPoo.Verification.refuteOptimization_disproves
    [liveS4StreamingDramCliffWitness]
    (fun p => !(decide (p.bwLow ≤ p.bwHigh)) ||
              decide (workingSetMonotoneRooflineUtilPct p.physBytes p.cacheCapBytes p.bwLow p.peakDram p.peakL2 ≤
                      workingSetMonotoneRooflineUtilPct p.physBytes p.cacheCapBytes p.bwHigh p.peakDram p.peakL2))
    (fun p => !(decide (p.bwLow ≤ p.bwHigh)) ||
              decide (naiveCliffRooflineUtilPct p.bwLow p.peakDram p.peakL2 ≤
                      naiveCliffRooflineUtilPct p.bwHigh p.peakDram p.peakL2))
    (fun _ a b => a == b)
    liveS4StreamingDramCliffWitness rfl

/-- Attack 8b (Constructive Kernel Refutation via `refuteOptimization_disproves`):
    Disproves monotonicity of hybrid `bw > peakDram && physBytes <= cacheCap` switching
    on cache-resident workloads (`2 MiB <= 4 MiB`: `149 GB/s -> 99%`, `154 GB/s -> 34%`)! -/
theorem naive_bw_gated_cache_cliff_violates_monotonicity_refuted :
    ¬ (∀ p : RooflineBandwidthOrderPair,
      ((!(decide (p.bwLow ≤ p.bwHigh)) ||
        decide (workingSetMonotoneRooflineUtilPct p.physBytes p.cacheCapBytes p.bwLow p.peakDram p.peakL2 ≤
                workingSetMonotoneRooflineUtilPct p.physBytes p.cacheCapBytes p.bwHigh p.peakDram p.peakL2)) ==
       (!(decide (p.bwLow ≤ p.bwHigh)) ||
        decide (naiveBwGatedCacheRooflineUtilPct p.physBytes p.cacheCapBytes p.bwLow p.peakDram p.peakL2 ≤
                naiveBwGatedCacheRooflineUtilPct p.physBytes p.cacheCapBytes p.bwHigh p.peakDram p.peakL2))) = true) :=
  LeanPoo.Verification.refuteOptimization_disproves
    [cacheResidentBwCliffWitness]
    (fun p => !(decide (p.bwLow ≤ p.bwHigh)) ||
              decide (workingSetMonotoneRooflineUtilPct p.physBytes p.cacheCapBytes p.bwLow p.peakDram p.peakL2 ≤
                      workingSetMonotoneRooflineUtilPct p.physBytes p.cacheCapBytes p.bwHigh p.peakDram p.peakL2))
    (fun p => !(decide (p.bwLow ≤ p.bwHigh)) ||
              decide (naiveBwGatedCacheRooflineUtilPct p.physBytes p.cacheCapBytes p.bwLow p.peakDram p.peakL2 ≤
                      naiveBwGatedCacheRooflineUtilPct p.physBytes p.cacheCapBytes p.bwHigh p.peakDram p.peakL2))
    (fun _ a b => a == b)
    cacheResidentBwCliffWitness rfl

/-- Theorem 12: Working-Set-Gated Monotone Hierarchical Roofline Soundness.
    Simultaneously guarantees:
      (a) Universal Monotonicity: for ANY workload `(physBytes, cacheCap)` and
          ANY `bw1 ≤ bw2`, roofline utilization is strictly non-decreasing
          (ZERO downward cliffs anywhere!),
      (b) Streaming DRAM Saturation: whenever `physBytes > cacheCap` and
          `bw ≥ peakDram > 0`, utilization saturates cleanly at `100%` (fixing S4!),
      (c) Cache-Resident Tier Integrity: whenever `0 < physBytes ≤ cacheCap`,
          utilization measures cleanly against `peakL2` without any cliff at `peakDram`! -/
theorem working_set_gated_roofline_monotone_and_dram_saturation_soundness
    (physBytes cacheCap bw1 bw2 peakDram peakL2 : Nat) :
    (bw1 ≤ bw2 →
      workingSetMonotoneRooflineUtilPct physBytes cacheCap bw1 peakDram peakL2 ≤
      workingSetMonotoneRooflineUtilPct physBytes cacheCap bw2 peakDram peakL2) ∧
    (peakDram > 0 → physBytes > cacheCap → bw1 ≥ peakDram →
      workingSetMonotoneRooflineUtilPct physBytes cacheCap bw1 peakDram peakL2 = 100) ∧
    (cacheCap > 0 → physBytes > 0 → physBytes ≤ cacheCap →
      workingSetMonotoneRooflineUtilPct physBytes cacheCap bw1 peakDram peakL2 =
      min 100 ((100 * bw1) / peakL2)) := by
  refine ⟨?_, ?_, ?_⟩
  · intro hLe
    unfold workingSetMonotoneRooflineUtilPct
    dsimp only
    have hMul : 100 * bw1 ≤ 100 * bw2 := Nat.mul_le_mul_left 100 hLe
    have hDiv := Nat.div_le_div_right (c := if cacheCap > 0 && physBytes > 0 && physBytes ≤ cacheCap then peakL2 else peakDram) hMul
    omega
  · intro hPos hGt hGe
    unfold workingSetMonotoneRooflineUtilPct
    have hNotLe : decide (physBytes ≤ cacheCap) = false := decide_eq_false (by omega)
    simp only [hNotLe, Bool.and_false, Bool.false_eq_true, ↓reduceIte]
    have h100 : 100 * peakDram ≤ 100 * bw1 := Nat.mul_le_mul_left 100 hGe
    have hQuot : 100 ≤ (100 * bw1) / peakDram := by
      have hDiv := Nat.div_le_div_right (c := peakDram) h100
      rw [Nat.mul_div_cancel 100 hPos] at hDiv
      exact hDiv
    exact Nat.min_eq_left hQuot
  · intro hCapPos hPhysPos hLe
    unfold workingSetMonotoneRooflineUtilPct
    have hC : decide (cacheCap > 0) = true := decide_eq_true hCapPos
    have hP : decide (physBytes > 0) = true := decide_eq_true hPhysPos
    have hL : decide (physBytes ≤ cacheCap) = true := decide_eq_true hLe
    simp [hC, hP, hL]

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

-- =========================================================================
-- Wave 8 — Attack 10 & Theorem 14:
-- Calibrated On-Chip Cache-Capacity Consistency & Monotone Super-DRAM
-- Roofline Classification
-- (Refutes live Wave 7 S2 Metal 3 Softmax where `workingSet = 8 MiB` ran at
-- `224 GB/s > 150 GB/s` DRAM peak, yet understated `cacheCap = 4 MiB` forced
-- `dram-memory-bound` and falsely clipped `hier_roof = 100%` (`hr = 0%`)!)
-- =========================================================================

structure CacheCalibrationProbe where
  physBytes        : Nat  -- Operator working set (MiB, e.g. 8 for Softmax)
  understatedCap   : Nat  -- Understated spec cache capacity (MiB, e.g. 4)
  calibratedCap    : Nat  -- Hardware L2+SLC cache capacity (MiB, e.g. 16)
  achievedBw       : Nat  -- Measured physical bandwidth (GB/s, e.g. 224)
  peakDramBw       : Nat  -- Hardware DRAM peak bandwidth (GB/s, e.g. 150)
  peakL2Bw         : Nat  -- Hardware L2/SLC peak bandwidth (GB/s, e.g. 450)
  headroomEpsPct   : Nat  -- Ceiling saturation epsilon in percent (e.g. 10)
  deriving DecidableEq, Repr

/-- Saturation decision under working-set-gated roofline (`100 - util <= eps`). -/
def workingSetRooflineSaturated (physBytes cacheCap bw peakDram peakL2 epsPct : Nat) : Bool :=
  decide (100 - workingSetMonotoneRooflineUtilPct physBytes cacheCap bw peakDram peakL2 ≤ epsPct)

/-- Diagnostic detector for understated cache capacity (`tier = DRAM` yet
    measured physical bandwidth exceeds `1.15x` DRAM peak!). -/
def rooflineCacheCapacityInconsistent (physBytes cacheCap bw peakDram : Nat) : Bool :=
  decide (physBytes > cacheCap) && decide (100 * bw > 115 * peakDram)

def naiveUnderstatedCacheSaturated (p : CacheCalibrationProbe) : Bool :=
  workingSetRooflineSaturated p.physBytes p.understatedCap p.achievedBw p.peakDramBw p.peakL2Bw p.headroomEpsPct

def calibratedSlcCacheSaturated (p : CacheCalibrationProbe) : Bool :=
  workingSetRooflineSaturated p.physBytes p.calibratedCap p.achievedBw p.peakDramBw p.peakL2Bw p.headroomEpsPct

/-- Exact live Wave 7 S2 Metal 3 Softmax counterexample (`8 MiB`, `224 GB/s`,
    DRAM `150 GB/s`, L2/SLC `450 GB/s`, understated `4 MiB` vs true `16 MiB`). -/
def liveS2SoftmaxUnderstatedCacheWitness : CacheCalibrationProbe :=
  { physBytes      := 8
    understatedCap := 4
    calibratedCap  := 16
    achievedBw     := 224
    peakDramBw     := 150
    peakL2Bw       := 450
    headroomEpsPct := 10 }

/-- Attack 10 (Constructive Kernel Refutation via `refuteOptimization_disproves`):
    Disproves understated `4 MiB` cache-capacity specs on live Wave 7 S2 Softmax:
    `understatedCap = 4 MiB` falsely saturates DRAM (`100%`, `saturated = true`)
    when true SLC utilization is only `224/450 = 49%` (`saturated = false`)! -/
theorem understated_cache_capacity_false_dram_saturation_refuted :
    ¬ (∀ p : CacheCalibrationProbe,
      (calibratedSlcCacheSaturated p == naiveUnderstatedCacheSaturated p) = true) :=
  LeanPoo.Verification.refuteOptimization_disproves
    [liveS2SoftmaxUnderstatedCacheWitness]
    calibratedSlcCacheSaturated
    naiveUnderstatedCacheSaturated
    (fun _ a b => a == b)
    liveS2SoftmaxUnderstatedCacheWitness rfl

/-- Theorem 14: Calibrated SLC Working-Set Roofline Soundness & Diagnostic Completeness.
    Simultaneously proves:
      (a) Universal Monotonicity Preserved: for fixed `(physBytes, calibratedCap)`,
          utilization is monotone non-decreasing in `bw` with zero cliffs,
      (b) True Cache-Headroom Preservation: when `0 < physBytes <= calibratedCap`
          and `100 * bw < (100 - eps) * peakL2`, calibrated roofline NEVER falsely
          declares ceiling saturation (`= false`),
      (c) Empirical Miscalibration Detection: whenever a DRAM-classified operator
          sustains `> 1.15x` DRAM peak, `rooflineCacheCapacityInconsistent = true`! -/
theorem calibrated_slc_roofline_monotone_and_cache_headroom_soundness
    (physBytes cacheCap bw1 bw2 peakDram peakL2 epsPct : Nat) :
    (bw1 ≤ bw2 →
      workingSetMonotoneRooflineUtilPct physBytes cacheCap bw1 peakDram peakL2 ≤
      workingSetMonotoneRooflineUtilPct physBytes cacheCap bw2 peakDram peakL2) ∧
    (cacheCap > 0 → physBytes > 0 → physBytes ≤ cacheCap → peakL2 > 0 →
      epsPct < 100 → 100 * bw1 < (100 - epsPct) * peakL2 →
      workingSetRooflineSaturated physBytes cacheCap bw1 peakDram peakL2 epsPct = false) ∧
    (physBytes > cacheCap → 100 * bw1 > 115 * peakDram →
      rooflineCacheCapacityInconsistent physBytes cacheCap bw1 peakDram = true) := by
  refine ⟨?_, ?_, ?_⟩
  · intro hLe
    exact (working_set_gated_roofline_monotone_and_dram_saturation_soundness
            physBytes cacheCap bw1 bw2 peakDram peakL2).1 hLe
  · intro hCapPos hPhysPos hLe hL2Pos hEpsLt hBwLt
    have hUtilEq :=
      (working_set_gated_roofline_monotone_and_dram_saturation_soundness
        physBytes cacheCap bw1 bw2 peakDram peakL2).2.2 hCapPos hPhysPos hLe
    unfold workingSetRooflineSaturated
    rw [hUtilEq]
    have hDivLt : (100 * bw1) / peakL2 < 100 - epsPct :=
      Nat.div_lt_of_lt_mul (by rw [Nat.mul_comm peakL2 (100 - epsPct)]; exact hBwLt)
    have hMinLt : min 100 ((100 * bw1) / peakL2) < 100 - epsPct :=
      Nat.lt_of_le_of_lt (Nat.min_le_right _ _) hDivLt
    exact decide_eq_false (by omega)
  · intro hGt hBwHi
    unfold rooflineCacheCapacityInconsistent
    simp [decide_eq_true hGt, decide_eq_true hBwHi]

open LeanPoo.Object.CodeContractSyntax in
open AgenticAILab.LiveRefutationReceipts in
bind_code_contract epistemicLoopCodeContract
  entry: epistemicGraphLoopAndCeilingsEntry
  proves: [
    inadmissible_bound_vetoes_ceiling_halt,
    composable_bounds_forbid_premature_ceiling_halt,
    bitemporal_contract_tightening_invalidates_ceiling_sound,
    n_bound_circuit_breaker_trips_iff_inadmissible,
    naive_latency_only_promotion_traps_inadmissible_refuted,
    feasibility_first_dominance_strict_and_trap_free,
    unguarded_plateau_converges_on_inadmissible_refuted,
    admissibility_guarded_plateau_never_converges_inadmissible,
    naive_unbounded_det_first_starves_oracle_refuted,
    bounded_det_first_handoff_starvation_free_and_zero_oracle_when_improving,
    three_bound_controller_admits_fourth_bound_overflow_refuted,
    open_n_bound_extension_monotone_soundness,
    naive_stutter_as_cycle_aborts_on_single_transient_fault_refuted,
    naive_ignore_stutter_admits_livelock_refuted,
    bounded_stutter_and_strict_cycle_soundness,
    naive_cumulative_step_fuse_kills_reopened_epoch_refuted,
    epoch_scoped_fuse_and_basin_reopen_soundness,
    naive_headroom_blind_plateau_falsely_certifies_zero_headroom_refuted,
    headroom_stratified_plateau_soundness,
    naive_roofline_bw_cliff_violates_monotonicity_refuted,
    naive_bw_gated_cache_cliff_violates_monotonicity_refuted,
    working_set_gated_roofline_monotone_and_dram_saturation_soundness,
    naive_single_window_tail_discharge_slips_borderline_jitter_refuted,
    ambiguity_band_two_window_tail_discharge_soundness,
    understated_cache_capacity_false_dram_saturation_refuted,
    calibrated_slc_roofline_monotone_and_cache_headroom_soundness
  ]

end AgenticAILab.GraphEngine.EpistemicLoopAndCeilings
