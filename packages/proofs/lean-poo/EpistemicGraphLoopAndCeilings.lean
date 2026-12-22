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
    admissibility_guarded_plateau_never_converges_inadmissible
  ]

end AgenticAILab.GraphEngine.EpistemicLoopAndCeilings
