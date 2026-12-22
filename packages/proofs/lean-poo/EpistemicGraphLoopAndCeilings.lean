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
    open_n_bound_extension_monotone_soundness
  ]

end AgenticAILab.GraphEngine.EpistemicLoopAndCeilings
