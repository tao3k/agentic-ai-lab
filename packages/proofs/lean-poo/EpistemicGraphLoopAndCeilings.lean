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

open LeanPoo.Object.CodeContractSyntax in
open AgenticAILab.LiveRefutationReceipts in
bind_code_contract epistemicLoopCodeContract
  entry: epistemicGraphLoopAndCeilingsEntry
  proves: [
    inadmissible_bound_vetoes_ceiling_halt,
    composable_bounds_forbid_premature_ceiling_halt,
    bitemporal_contract_tightening_invalidates_ceiling_sound,
    n_bound_circuit_breaker_trips_iff_inadmissible
  ]

end AgenticAILab.GraphEngine.EpistemicLoopAndCeilings
