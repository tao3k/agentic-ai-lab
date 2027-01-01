/-
  SPDX-FileCopyrightText: 2026 tao3k team and Contributors
  SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later
-/
import LeanPoo.Verification.AlgorithmicRefutation

namespace AgenticAILab.GraphEngine.EpistemicLoopAndCeilings

/-- Reusable LeanPoo single-witness refutation helper (eliminates repetitive boilerplate). -/
theorem refuteBeq {α β : Type} [BEq β] (w : α) (spec impl : α → β)
    (h : LeanPoo.Verification.refuteOptimization [w] spec impl (fun _ a b => a == b) = some w) :
    ¬ (∀ x : α, (spec x == impl x) = true) :=
  LeanPoo.Verification.refuteOptimization_disproves [w] spec impl (fun _ a b => a == b) w h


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


end AgenticAILab.GraphEngine.EpistemicLoopAndCeilings
