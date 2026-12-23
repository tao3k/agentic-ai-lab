/-
  SPDX-FileCopyrightText: 2026 tao3k team and Contributors
  SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later
-/
import LeanPoo.Verification.AlgorithmicRefutation
import EpistemicLoop.CeilingBounds

namespace AgenticAILab.GraphEngine.EpistemicLoopAndCeilings

-- =========================================================================
-- Attacks 11a, 11b & Theorem 15:
-- Entropy-Floor Reachable-Tier Physical x Shannon Target-Infeasibility
-- Calculus (`modules/graph-engine/epistemic-halt-calculus.ss`)
-- Refutes naive current-bytes infeasibility (live S1 Phase-1 FP32 67 MiB)
-- and naive current-tier infeasibility (compression-unlocked L2 promotion),
-- and proves universal impossibility soundness + S2 Softmax 10x detection!
-- =========================================================================

structure TargetInfeasibilityProbe where
  baseUs            : Nat  -- Baseline latency (us)
  curBytes          : Nat  -- Current schedule physical traffic (bytes)
  entropyFloorBytes : Nat  -- Irreducible Shannon entropy floor H_min (bytes)
  cacheCapBytes     : Nat  -- Hardware L2+SLC residency envelope (bytes)
  peakDramBw        : Nat  -- Hardware DRAM peak bandwidth (GB/s)
  peakL2Bw          : Nat  -- Hardware L2/SLC peak bandwidth (GB/s, >= peakDramBw)
  boostPct          : Nat  -- Conservative silicon boost factor in % (e.g. 108 = 1.08x)
  targetSpMilli     : Nat  -- Target speedup * 1000 (e.g. 7000 = 7.0x, 10000 = 10.0x)
  deriving DecidableEq, Repr

/-- Reachable memory-tier peak bandwidth (GB/s) for a working set `bytes`. -/
def reachableTierBw (bytes cacheCap peakDram peakL2 : Nat) : Nat :=
  if cacheCap > 0 && bytes > 0 && bytes ≤ cacheCap then peakL2 else peakDram

/-- Exact integer physical-infeasibility inequality for a given `(bytes, tierBw)`:
    A schedule moving `bytes` at `<= (boostPct/100) * tierBw` GB/s has latency
      `T_us >= bytes / (tierBw * boostPct * 10)`
    so `speedup = baseUs / T_us < targetSpMilli / 1000` iff
      `1000 * baseUs * tierBw * boostPct * 10 < targetSpMilli * bytes`
      (i.e. `10000 * baseUs * tierBw * boostPct < targetSpMilli * bytes`)!
    Zero integer-division rounding loss! -/
def physicalTargetInfeasibleAt (baseUs bytes tierBw boostPct targetSpMilli : Nat) : Bool :=
  decide (bytes > 0) && decide (tierBw > 0) && decide (boostPct ≥ 100) &&
  decide (10000 * baseUs * tierBw * boostPct < targetSpMilli * bytes)

/-- Naive infeasibility check #1: uses CURRENT schedule `curBytes` instead of
    `entropyFloorBytes` — falsely declares S1 Phase-1 FP32 (`67 MiB`) infeasible! -/
def naiveCurBytesTargetInfeasible (p : TargetInfeasibilityProbe) : Bool :=
  physicalTargetInfeasibleAt p.baseUs p.curBytes
    (reachableTierBw p.curBytes p.cacheCapBytes p.peakDramBw p.peakL2Bw)
    p.boostPct p.targetSpMilli

/-- Naive infeasibility check #2: uses `entropyFloorBytes` for traffic, but
    evaluates tier bandwidth at `curBytes` instead of `entropyFloorBytes` —
    falsely declares compression-unlocked L2/SLC promotion infeasible! -/
def naiveCurTierTargetInfeasible (p : TargetInfeasibilityProbe) : Bool :=
  physicalTargetInfeasibleAt p.baseUs p.entropyFloorBytes
    (reachableTierBw p.curBytes p.cacheCapBytes p.peakDramBw p.peakL2Bw)
    p.boostPct p.targetSpMilli

/-- Sound Entropy-Floor Reachable-Tier Infeasibility Certificate: evaluates BOTH
    traffic AND reachable cache tier at `entropyFloorBytes` with boost margin `boostPct`. -/
def entropyFloorTargetInfeasible (p : TargetInfeasibilityProbe) : Bool :=
  physicalTargetInfeasibleAt p.baseUs p.entropyFloorBytes
    (reachableTierBw p.entropyFloorBytes p.cacheCapBytes p.peakDramBw p.peakL2Bw)
    p.boostPct p.targetSpMilli

/-- Exact live S1 Phase-1 FP32 counterexample (`67.1 MiB -> 16.8 MiB`, `7.0x` target). -/
def liveS1Phase1CurBytesWitness : TargetInfeasibilityProbe :=
  { baseUs            := 738
    curBytes          := 67125248
    entropyFloorBytes := 16793600
    cacheCapBytes     := 4194304
    peakDramBw        := 180
    peakL2Bw          := 450
    boostPct          := 108
    targetSpMilli     := 7000 }

/-- Compression-unlocked L2/SLC cache-promotion counterexample (`32 MiB -> 8 MiB <= 16 MiB`). -/
def cachePromotionCurTierWitness : TargetInfeasibilityProbe :=
  { baseUs            := 200
    curBytes          := 33554432
    entropyFloorBytes := 8388608
    cacheCapBytes     := 16777216
    peakDramBw        := 150
    peakL2Bw          := 450
    boostPct          := 108
    targetSpMilli     := 8000 }

/-- Exact live S2 Metal 3 Softmax unreachable-10x witness (`8 MiB <= 16 MiB`, `450 GB/s`, `166 us`). -/
def liveS2SoftmaxInfeasibleWitness : TargetInfeasibilityProbe :=
  { baseUs            := 166
    curBytes          := 8388608
    entropyFloorBytes := 8388608
    cacheCapBytes     := 16777216
    peakDramBw        := 150
    peakL2Bw          := 450
    boostPct          := 108
    targetSpMilli     := 10000 }

/-- Attack 11a (Constructive Kernel Refutation via `refuteOptimization_disproves`):
    Disproves naive current-bytes infeasibility on live S1 Phase-1 FP32! -/
theorem naive_current_bytes_infeasibility_falsely_refutes_shannon_target_refuted :
    ¬ (∀ p : TargetInfeasibilityProbe,
      (entropyFloorTargetInfeasible p == naiveCurBytesTargetInfeasible p) = true) :=
  LeanPoo.Verification.refuteOptimization_disproves
    [liveS1Phase1CurBytesWitness]
    entropyFloorTargetInfeasible
    naiveCurBytesTargetInfeasible
    (fun _ a b => a == b)
    liveS1Phase1CurBytesWitness rfl

/-- Attack 11b (Constructive Kernel Refutation via `refuteOptimization_disproves`):
    Disproves naive current-tier infeasibility on compression-unlocked cache promotion! -/
theorem naive_current_tier_infeasibility_misses_cache_promotion_refuted :
    ¬ (∀ p : TargetInfeasibilityProbe,
      (entropyFloorTargetInfeasible p == naiveCurTierTargetInfeasible p) = true) :=
  LeanPoo.Verification.refuteOptimization_disproves
    [cachePromotionCurTierWitness]
    entropyFloorTargetInfeasible
    naiveCurTierTargetInfeasible
    (fun _ a b => a == b)
    cachePromotionCurTierWitness rfl

/-- Theorem 15: Entropy-Floor Reachable-Tier Target-Infeasibility Universal Soundness.
    Simultaneously proves:
      (a) Monotone Reachable Tier: for any valid schedule `candBytes >= entropyFloorBytes`
          and `peakDram <= peakL2`, `reachableTierBw(candBytes) <= reachableTierBw(entropyFloorBytes)`,
      (b) Zero False Infeasibility (Universal Impossibility): whenever
          `entropyFloorTargetInfeasible p = true`, NO physically admissible schedule
          `(candBytes >= entropyFloorBytes, candLatUs)` respecting hardware bandwidth
          `candBytes <= candLatUs * reachableTierBw(candBytes) * boostPct * 10` can EVER
          meet `targetSpMilli * candLatUs <= 1000 * baseUs`,
      (c) Live S2 Softmax Detection: certifies S2's `10.0x` target physically infeasible
          while keeping S1 (`7.0x`) feasible! -/
theorem entropy_floor_target_infeasibility_universally_sound
    (p : TargetInfeasibilityProbe) (candBytes candLatUs : Nat) :
    (p.peakDramBw ≤ p.peakL2Bw → p.entropyFloorBytes > 0 → candBytes ≥ p.entropyFloorBytes →
      reachableTierBw candBytes p.cacheCapBytes p.peakDramBw p.peakL2Bw ≤
      reachableTierBw p.entropyFloorBytes p.cacheCapBytes p.peakDramBw p.peakL2Bw) ∧
    (p.peakDramBw ≤ p.peakL2Bw →
      entropyFloorTargetInfeasible p = true →
      candBytes ≥ p.entropyFloorBytes →
      candBytes ≤ candLatUs * reachableTierBw candBytes p.cacheCapBytes p.peakDramBw p.peakL2Bw * p.boostPct * 10 →
      1000 * p.baseUs < p.targetSpMilli * candLatUs) ∧
    (entropyFloorTargetInfeasible liveS2SoftmaxInfeasibleWitness = true ∧
     entropyFloorTargetInfeasible liveS1Phase1CurBytesWitness = false) := by
  have hTierMono :
      p.peakDramBw ≤ p.peakL2Bw → p.entropyFloorBytes > 0 → candBytes ≥ p.entropyFloorBytes →
      reachableTierBw candBytes p.cacheCapBytes p.peakDramBw p.peakL2Bw ≤
      reachableTierBw p.entropyFloorBytes p.cacheCapBytes p.peakDramBw p.peakL2Bw := by
    intro hDramLe hEntPos hGe
    unfold reachableTierBw
    by_cases hCandCache : p.cacheCapBytes > 0 ∧ candBytes > 0 ∧ candBytes ≤ p.cacheCapBytes
    · have hEntCache : p.cacheCapBytes > 0 ∧ p.entropyFloorBytes > 0 ∧ p.entropyFloorBytes ≤ p.cacheCapBytes :=
        ⟨hCandCache.1, hEntPos, Nat.le_trans hGe hCandCache.2.2⟩
      simp [decide_eq_true hCandCache.1, decide_eq_true hCandCache.2.1, decide_eq_true hCandCache.2.2,
            decide_eq_true hEntCache.2.1, decide_eq_true hEntCache.2.2]
    · have hCandF : (decide (p.cacheCapBytes > 0) && decide (candBytes > 0) && decide (candBytes ≤ p.cacheCapBytes)) = false := by
        cases h1 : decide (p.cacheCapBytes > 0) <;>
        cases h2 : decide (candBytes > 0) <;>
        cases h3 : decide (candBytes ≤ p.cacheCapBytes) <;> simp only [Bool.and_false, Bool.and_true]
        exfalso
        exact hCandCache ⟨of_decide_eq_true h1, of_decide_eq_true h2, of_decide_eq_true h3⟩
      simp only [hCandF, Bool.false_eq_true, ↓reduceIte]
      split
      · exact hDramLe
      · exact Nat.le_refl _
  refine ⟨hTierMono, ?_, ⟨rfl, rfl⟩⟩
  · intro hDramLe hInf hBytesGe hBwLaw
    unfold entropyFloorTargetInfeasible physicalTargetInfeasibleAt at hInf
    simp only [Bool.and_eq_true, decide_eq_true_eq] at hInf
    rcases hInf with ⟨⟨⟨hEntPos, hTierPos⟩, hBoostGe⟩, hStrict⟩
    have hTierLe := hTierMono hDramLe hEntPos hBytesGe
    let bwH := reachableTierBw p.entropyFloorBytes p.cacheCapBytes p.peakDramBw p.peakL2Bw
    let bwC := reachableTierBw candBytes p.cacheCapBytes p.peakDramBw p.peakL2Bw
    have hBytesBound : p.entropyFloorBytes ≤ candLatUs * bwH * p.boostPct * 10 := by
      have h1 : candLatUs * bwC ≤ candLatUs * bwH := Nat.mul_le_mul_left candLatUs hTierLe
      have h2 : candLatUs * bwC * p.boostPct ≤ candLatUs * bwH * p.boostPct := Nat.mul_le_mul_right p.boostPct h1
      have h3 : candLatUs * bwC * p.boostPct * 10 ≤ candLatUs * bwH * p.boostPct * 10 := Nat.mul_le_mul_right 10 h2
      exact Nat.le_trans hBytesGe (Nat.le_trans hBwLaw h3)
    have hScale : p.targetSpMilli * p.entropyFloorBytes ≤
                  (p.targetSpMilli * candLatUs) * (bwH * p.boostPct * 10) := by
      have hM := Nat.mul_le_mul_left p.targetSpMilli hBytesBound
      calc p.targetSpMilli * p.entropyFloorBytes
          ≤ p.targetSpMilli * (candLatUs * bwH * p.boostPct * 10) := hM
        _ = (p.targetSpMilli * candLatUs) * (bwH * p.boostPct * 10) := by
            simp only [Nat.mul_assoc]
    have hLhsEq : 10000 * p.baseUs * bwH * p.boostPct =
                  (1000 * p.baseUs) * (bwH * p.boostPct * 10) := by
      have hC1 : 10000 * p.baseUs = (1000 * p.baseUs) * 10 := by omega
      calc 10000 * p.baseUs * bwH * p.boostPct
          = (1000 * p.baseUs) * 10 * bwH * p.boostPct := by rw [hC1]
        _ = (1000 * p.baseUs) * (10 * (bwH * p.boostPct)) := by simp only [Nat.mul_assoc]
        _ = (1000 * p.baseUs) * (bwH * p.boostPct * 10) := by rw [Nat.mul_comm 10 (bwH * p.boostPct)]
    have hProdLt : (1000 * p.baseUs) * (bwH * p.boostPct * 10) <
                   (p.targetSpMilli * candLatUs) * (bwH * p.boostPct * 10) :=
      Nat.lt_of_lt_of_le (hLhsEq ▸ hStrict) hScale
    exact Nat.lt_of_mul_lt_mul_right hProdLt

-- =========================================================================
-- Attacks 12a, 12b & Theorem 16:
-- Telescoping Monotone-Envelope Lyapunov Window Stopping & Finite-Time
-- Contraction (`modules/graph-engine/epistemic-halt-calculus.ss`)
-- Refutes single-step streak reset livelock under bounded GPU noise AND
-- unreset telescoping history after feasibility recovery (`S6A -> S6B`)!
-- =========================================================================

structure TelescopingLyapunovProbe where
  windowLen        : Nat   -- Window length W (e.g. 4)
  historyLen       : Nat   -- Admissible monotone history length since epoch/repair
  windowStartLat   : Nat   -- Monotone best-so-far latency W steps ago (0.1us units)
  windowEndLat     : Nat   -- Current monotone best-so-far latency (0.1us units)
  plateauStreak    : Nat   -- Single-step non-improving streak (reset by 1% noise blip!)
  telescopingBps   : Nat   -- Min required cumulative relative gain over W in bps (e.g. 200 = 2%)
  feasibilityReset : Bool  -- Whether feasibility recovery just happened on this step
  deriving DecidableEq, Repr

/-- Naive single-step streak plateau: requires `plateauStreak >= windowLen`, so
    an isolated 1.08% thermal noise blip every W-1 steps resets streak to 0 forever! -/
def naiveSingleStepStreakPlateau (p : TelescopingLyapunovProbe) : Bool :=
  decide (p.plateauStreak ≥ p.windowLen)

/-- Exact Telescoping Monotone-Envelope Window Plateau:
    triggers when `historyLen > windowLen` (at least W admissible steps elapsed since
    epoch/feasibility reset) AND cumulative relative gain is strictly below `telescopingBps`:
      `(start - end) / start < bps / 10000`
      iff `10000 * end > (10000 - bps) * start`! -/
def telescopingWindowPlateau (p : TelescopingLyapunovProbe) : Bool :=
  let effHistLen := if p.feasibilityReset then 1 else p.historyLen
  decide (p.windowLen > 0) &&
  decide (effHistLen > p.windowLen) &&
  decide (p.windowStartLat > 0) &&
  decide (p.telescopingBps < 10000) &&
  decide (10000 * p.windowEndLat > (10000 - p.telescopingBps) * p.windowStartLat)

/-- Naive telescoping without feasibility-recovery history reset: fails to reset
    `historyLen` on `inadmissible (136us) -> admissible (177us)` recovery! -/
def naiveUnresetTelescopingPlateau (p : TelescopingLyapunovProbe) : Bool :=
  decide (p.windowLen > 0) &&
  decide (p.historyLen > p.windowLen) &&
  decide (p.windowStartLat > 0) &&
  decide (p.telescopingBps < 10000) &&
  decide (10000 * p.windowEndLat > (10000 - p.telescopingBps) * p.windowStartLat)

/-- Noisy converged basin witness: `185.0us -> 183.0us` (`1.08%` over `W=4`), where
    a single noisy blip at step 4 reset `plateauStreak` to `0` (`< 4`)! -/
def noisyBasinStreakResetWitness : TelescopingLyapunovProbe :=
  { windowLen        := 4
    historyLen       := 5
    windowStartLat   := 1850
    windowEndLat     := 1830
    plateauStreak    := 0
    telescopingBps   := 200
    feasibilityReset := false }

/-- Live S6A -> S6B feasibility-recovery witness: inadmissible `136.8us` repaired to
    admissible `177.6us` (`feasibilityReset = true`, `windowEndLat > windowStartLat`). -/
def feasibilityRecoveryUnresetWitness : TelescopingLyapunovProbe :=
  { windowLen        := 2
    historyLen       := 4
    windowStartLat   := 1368
    windowEndLat     := 1776
    plateauStreak    := 0
    telescopingBps   := 100
    feasibilityReset := true }

/-- Attack 12a (Constructive Kernel Refutation via `refuteOptimization_disproves`):
    Disproves single-step streak plateau under bounded noisy-basin micro-jitter! -/
theorem naive_single_step_streak_livelocks_under_bounded_noise_refuted :
    ¬ (∀ p : TelescopingLyapunovProbe,
      (telescopingWindowPlateau p == naiveSingleStepStreakPlateau p) = true) :=
  LeanPoo.Verification.refuteOptimization_disproves
    [noisyBasinStreakResetWitness]
    telescopingWindowPlateau
    naiveSingleStepStreakPlateau
    (fun _ a b => a == b)
    noisyBasinStreakResetWitness rfl

/-- Attack 12b (Constructive Kernel Refutation via `refuteOptimization_disproves`):
    Disproves unreset telescoping window immediately after feasibility recovery! -/
theorem naive_telescoping_without_feasibility_reset_falsely_halts_after_repair_refuted :
    ¬ (∀ p : TelescopingLyapunovProbe,
      (telescopingWindowPlateau p == naiveUnresetTelescopingPlateau p) = true) :=
  LeanPoo.Verification.refuteOptimization_disproves
    [feasibilityRecoveryUnresetWitness]
    telescopingWindowPlateau
    naiveUnresetTelescopingPlateau
    (fun _ a b => a == b)
    feasibilityRecoveryUnresetWitness rfl

/-- Theorem 16: Telescoping Monotone-Envelope Lyapunov Window Soundness.
    Simultaneously proves:
      (a) Strict Contraction on Continuation: whenever `telescopingWindowPlateau p = false`
          with a full admissible window (`historyLen > windowLen > 0`, `feasibilityReset = false`,
          `windowStartLat > 0`, `0 < telescopingBps < 10000`), latency MUST contract by at
          least `telescopingBps` bps (`10000 * end <= (10000 - bps) * start`), guaranteeing
          finite-time termination with ZERO infinite streak resets!
      (b) Compound-Climb Preservation: any genuine multi-step compound climb meeting
          `10000 * end <= (10000 - bps) * start` NEVER prematurely halts (`= false`),
      (c) Feasibility-Recovery Safety: on `feasibilityReset = true` with `windowLen >= 1`,
          telescoping plateau NEVER falsely fires (`= false`)! -/
theorem telescoping_lyapunov_window_stopping_and_compound_climb_soundness
    (p : TelescopingLyapunovProbe) :
    (p.feasibilityReset = false → p.windowLen > 0 → p.historyLen > p.windowLen →
      p.windowStartLat > 0 → p.telescopingBps < 10000 →
      telescopingWindowPlateau p = false →
      10000 * p.windowEndLat ≤ (10000 - p.telescopingBps) * p.windowStartLat) ∧
    (10000 * p.windowEndLat ≤ (10000 - p.telescopingBps) * p.windowStartLat →
      telescopingWindowPlateau p = false) ∧
    (p.feasibilityReset = true → p.windowLen ≥ 1 →
      telescopingWindowPlateau p = false) := by
  refine ⟨?_, ?_, ?_⟩
  · intro hNoReset hWPos hHLen hStartPos hBpsLt hCont
    unfold telescopingWindowPlateau at hCont
    simp [hNoReset, decide_eq_true hWPos, decide_eq_true hHLen,
          decide_eq_true hStartPos, decide_eq_true hBpsLt] at hCont
    omega
  · intro hClimb
    unfold telescopingWindowPlateau
    have hNotGt : decide (10000 * p.windowEndLat > (10000 - p.telescopingBps) * p.windowStartLat) = false :=
      decide_eq_false (by omega)
    simp [hNotGt]
  · intro hReset hWGe
    unfold telescopingWindowPlateau
    simp only [hReset, ↓reduceIte]
    have hNotGt : decide (1 > p.windowLen) = false := decide_eq_false (by omega)
    simp only [hNotGt, Bool.and_false, Bool.false_and]

-- =========================================================================
-- Attack 13 & Theorem 17:
-- Total Halt-Decision Priority Lattice & Cost-Aware VOI Dominance Soundness
-- (`modules/graph-engine/epistemic-halt-calculus.ss`)
-- =========================================================================

inductive HaltLatticeVerdict where
  | blockedOnGovernance
  | obligationDischarged
  | cycleOscillation
  | theoreticalCeiling
  | targetInfeasible
  | lyapunovPlateau
  | blockedOnHuman
  | continueDeterministic
  | voiFrontierDominated
  | frontierQuiescent
  | safetyFuseTripped
  | continueSynthesis
  deriving DecidableEq, Repr

structure HaltLatticeInput where
  govOk               : Bool
  goalsDischarged     : Bool
  strictCycle         : Bool
  stutterHalted       : Bool
  epSteps             : Nat
  minBasin            : Nat
  fuseCap             : Nat
  allAdm              : Bool
  allSat              : Bool
  targetInfeasible    : Bool
  infeasibleImmediate : Bool
  basinPlateau        : Bool  -- Tight window streak or telescoping plateau (<= plateau-window)
  openBasinPlateau    : Bool  -- Open-headroom streak or telescoping plateau (<= open-window)
  detReady            : Bool
  detFailStreak       : Nat
  maxDetFail          : Nat
  hasHoles            : Bool
  voiEnabled          : Bool
  maxFrontierVoiMilli : Nat
  voiThresholdMilli   : Nat
  frontierQuiescent   : Bool
  hasBlockedOnHuman   : Bool
  deriving DecidableEq, Repr

/-- Total, deterministic 14-branch Epistemic Halt-Decision Priority Lattice
    matching `decide-epistemic-halt-lattice` 1-to-1! -/
def decideEpistemicHaltLattice (s : HaltLatticeInput) : HaltLatticeVerdict :=
  let detAllowed := s.detReady && decide (s.epSteps < s.fuseCap) &&
                    (decide (s.detFailStreak < s.maxDetFail) || !s.hasHoles)
  let voiDom     := s.voiEnabled && decide (s.maxFrontierVoiMilli ≤ s.voiThresholdMilli)
  if !s.govOk then .blockedOnGovernance
  else if s.goalsDischarged then .obligationDischarged
  else if s.strictCycle || s.stutterHalted then .cycleOscillation
  else if decide (s.epSteps ≥ s.minBasin) && s.allAdm && s.allSat then .theoreticalCeiling
  else if s.allAdm && s.targetInfeasible &&
          (s.infeasibleImmediate ||
           (decide (s.epSteps ≥ s.minBasin) && (s.basinPlateau || voiDom))) then .targetInfeasible
  else if decide (s.epSteps ≥ s.minBasin) && s.allAdm && (s.basinPlateau || s.openBasinPlateau) then .lyapunovPlateau
  else if decide (s.epSteps ≥ s.minBasin) && !s.allAdm && s.openBasinPlateau then .blockedOnHuman
  else if detAllowed then .continueDeterministic
  else if decide (s.epSteps ≥ s.minBasin) && s.allAdm && voiDom then .voiFrontierDominated
  else if s.frontierQuiescent then
    (if s.hasBlockedOnHuman then .blockedOnHuman else .frontierQuiescent)
  else if decide (s.epSteps ≥ s.fuseCap) then .safetyFuseTripped
  else if s.hasHoles then .continueSynthesis
  else .frontierQuiescent

/-- Buggy lattice placing LLM-cost VOI pruning BEFORE zero-cost deterministic dispatch! -/
def naiveVoiBeforeDetLattice (s : HaltLatticeInput) : HaltLatticeVerdict :=
  let detAllowed := s.detReady && decide (s.epSteps < s.fuseCap) &&
                    (decide (s.detFailStreak < s.maxDetFail) || !s.hasHoles)
  let voiDom     := s.voiEnabled && decide (s.maxFrontierVoiMilli ≤ s.voiThresholdMilli)
  if !s.govOk then .blockedOnGovernance
  else if s.goalsDischarged then .obligationDischarged
  else if s.strictCycle || s.stutterHalted then .cycleOscillation
  else if decide (s.epSteps ≥ s.minBasin) && s.allAdm && s.allSat then .theoreticalCeiling
  else if decide (s.epSteps ≥ s.minBasin) && s.allAdm && voiDom then .voiFrontierDominated
  else if detAllowed then .continueDeterministic
  else if s.hasHoles then .continueSynthesis
  else .frontierQuiescent

def zeroCostDetVsVoiWitness : HaltLatticeInput :=
  { govOk := true, goalsDischarged := false, strictCycle := false, stutterHalted := false,
    epSteps := 2, minBasin := 1, fuseCap := 10, allAdm := true, allSat := false,
    targetInfeasible := false, infeasibleImmediate := false,
    basinPlateau := false, openBasinPlateau := false,
    detReady := true, detFailStreak := 0, maxDetFail := 1, hasHoles := true,
    voiEnabled := true, maxFrontierVoiMilli := 5, voiThresholdMilli := 20,
    frontierQuiescent := false, hasBlockedOnHuman := false }

/-- Attack 13 (Constructive Kernel Refutation via `refuteOptimization_disproves`):
    Disproves placing LLM-cost VOI dominance before zero-cost deterministic dispatch! -/
theorem naive_voi_before_det_blocks_zero_cost_deterministic_move_refuted :
    ¬ (∀ s : HaltLatticeInput,
      (decideEpistemicHaltLattice s == naiveVoiBeforeDetLattice s) = true) :=
  LeanPoo.Verification.refuteOptimization_disproves
    [zeroCostDetVsVoiWitness]
    decideEpistemicHaltLattice
    naiveVoiBeforeDetLattice
    (fun _ a b => a == b)
    zeroCostDetVsVoiWitness rfl

/-- Theorem 17: Total Halt-Decision Priority Lattice Soundness.
    Simultaneously proves ALL 6 universal safety & dominance invariants:
      (a) Governance Veto Dominance: `govOk = false -> blockedOnGovernance`,
      (b) Goal-Discharge Dominance: `govOk = true ∧ goalsDischarged = true -> obligationDischarged`,
      (c) Admissibility Preservation across ALL 4 Scientific Convergent Halts
          (`theoreticalCeiling`, `targetInfeasible`, `lyapunovPlateau`, `voiFrontierDominated`):
          if `allAdm = false`, NONE of these 4 convergent halts can EVER fire!
      (d) Ceiling Precedes Infeasibility: whenever all bounds saturate at `epSteps >= minBasin`,
          `theoreticalCeiling` ALWAYS beats `targetInfeasible` (preserving S4!),
      (e) Zero-Cost Deterministic Dominance over LLM-Cost VOI: an eligible deterministic move
          is NEVER starved by LLM-cost VOI pruning,
      (f) Safety-Fuse Strict Last Resort: `safetyFuseTripped` implies `epSteps >= fuseCap`! -/
theorem total_halt_decision_priority_lattice_soundness
    (s : HaltLatticeInput) :
    (s.govOk = false → decideEpistemicHaltLattice s = .blockedOnGovernance) ∧
    (s.govOk = true → s.goalsDischarged = true →
      decideEpistemicHaltLattice s = .obligationDischarged) ∧
    (s.allAdm = false →
      decideEpistemicHaltLattice s ≠ .theoreticalCeiling ∧
      decideEpistemicHaltLattice s ≠ .targetInfeasible ∧
      decideEpistemicHaltLattice s ≠ .lyapunovPlateau ∧
      decideEpistemicHaltLattice s ≠ .voiFrontierDominated) ∧
    (s.govOk = true → s.goalsDischarged = false → s.strictCycle = false → s.stutterHalted = false →
      s.epSteps ≥ s.minBasin → s.allAdm = true → s.allSat = true →
      decideEpistemicHaltLattice s = .theoreticalCeiling) ∧
    (s.govOk = true → s.goalsDischarged = false → s.strictCycle = false → s.stutterHalted = false →
      s.allSat = false → s.targetInfeasible = false → s.basinPlateau = false → s.openBasinPlateau = false →
      s.detReady = true → s.epSteps < s.fuseCap → s.detFailStreak < s.maxDetFail →
      decideEpistemicHaltLattice s = .continueDeterministic) ∧
    (decideEpistemicHaltLattice s = .safetyFuseTripped →
      s.govOk = true ∧ s.goalsDischarged = false ∧ s.epSteps ≥ s.fuseCap) := by
  refine ⟨?_, ?_, ?_, ?_, ?_, ?_⟩
  · intro hGov
    unfold decideEpistemicHaltLattice
    simp [hGov]
  · intro hGov hDisch
    unfold decideEpistemicHaltLattice
    simp [hGov, hDisch]
  · intro hBad
    unfold decideEpistemicHaltLattice
    simp only [hBad, Bool.and_false, Bool.false_and, Bool.not_false, Bool.false_eq_true, ↓reduceIte]
    split
    · simp
    · split
      · simp
      · split
        · simp
        · split
          · simp
          · split
            · simp
            · split
              · split <;> simp
              · split
                · simp
                · split <;> simp
  · intro hGov hNoDisch hNoCyc hNoStut hEpGe hAdm hSat
    unfold decideEpistemicHaltLattice
    simp [hGov, hNoDisch, hNoCyc, hNoStut, decide_eq_true hEpGe, hAdm, hSat]
  · intro hGov hNoDisch hNoCyc hNoStut hNoSat hNoInf hNoBP hNoOP hDet hEpLt hDetOk
    unfold decideEpistemicHaltLattice
    simp [hGov, hNoDisch, hNoCyc, hNoStut, hNoSat, hNoInf, hNoBP, hNoOP,
          hDet, decide_eq_true hEpLt, decide_eq_true hDetOk]
  · intro hFuse
    by_cases hGov : s.govOk = true
    · by_cases hDisch : s.goalsDischarged = true
      · unfold decideEpistemicHaltLattice at hFuse
        simp [hGov, hDisch] at hFuse
      · by_cases hGe : s.epSteps ≥ s.fuseCap
        · exact ⟨hGov, Bool.eq_false_iff.mpr hDisch, hGe⟩
        · exfalso
          unfold decideEpistemicHaltLattice at hFuse
          have hGeF : decide (s.epSteps ≥ s.fuseCap) = false := decide_eq_false hGe
          simp only [hGeF, Bool.false_eq_true, ↓reduceIte] at hFuse
          repeat (first | (split at hFuse; (try cases hFuse)) | cases hFuse)
    · have hGovF : s.govOk = false := Bool.eq_false_iff.mpr hGov
      unfold decideEpistemicHaltLattice at hFuse
      simp [hGovF] at hFuse

-- =========================================================================
-- Attack 20 & Theorem 24:
-- Ceiling-Toggle-Independent Admissibility Guard
-- (`evaluate-epistemic-loop-halt` in `epistemic-graph-loop.ss`)
-- =========================================================================

structure CeilingToggleAdmissibilityInput where
  enableCeilingHalt : Bool
  hasSnapshot       : Bool
  snapAllAdm        : Bool
  ceilAllAdm        : Bool
  ceilSat           : Bool
  epSteps           : Nat
  minBasin          : Nat
  openBasinPlateau  : Bool
  targetInfeasible  : Bool
  voiDominated      : Bool
  deriving DecidableEq, Repr

/-- Naive admissibility extraction coupled to `enableCeilingHalt`:
    when `enableCeilingHalt = false`, `ceilAssessment` is absent so `allAdm`
    defaults to `true`, silently disabling the admissibility guard across
    `targetInfeasible`, `lyapunovPlateau`, `voiFrontierDominated`, and
    `blockedOnHuman` (`inadmissible-incumbent-unrecoverable`). -/
def naiveCoupledAllAdm (c : CeilingToggleAdmissibilityInput) : Bool :=
  if c.enableCeilingHalt && c.hasSnapshot then c.ceilAllAdm else true

/-- Sound toggle-independent admissibility extraction:
    uses `ceilAllAdm` when ceiling assessment runs, otherwise reads
    `snapAllAdm` (`all-bounds-admissible?`) directly from the snapshot. -/
def soundToggleIndependentAllAdm (c : CeilingToggleAdmissibilityInput) : Bool :=
  if !c.hasSnapshot then true
  else if c.enableCeilingHalt then c.ceilAllAdm
  else c.snapAllAdm

def evalLatticeWithAdm (admFn : CeilingToggleAdmissibilityInput → Bool)
    (c : CeilingToggleAdmissibilityInput) : HaltLatticeVerdict :=
  decideEpistemicHaltLattice
    { govOk := true, goalsDischarged := false, strictCycle := false, stutterHalted := false,
      epSteps := c.epSteps, minBasin := c.minBasin, fuseCap := c.epSteps + 8,
      allAdm := admFn c,
      allSat := c.enableCeilingHalt && c.hasSnapshot && c.ceilSat,
      targetInfeasible := c.targetInfeasible,
      infeasibleImmediate := false,
      basinPlateau := false, openBasinPlateau := c.openBasinPlateau,
      detReady := false, detFailStreak := 0, maxDetFail := 1,
      hasHoles := true, voiEnabled := c.voiDominated,
      maxFrontierVoiMilli := 1, voiThresholdMilli := 50,
      frontierQuiescent := false, hasBlockedOnHuman := false }

/-- Concrete witness: `enableCeilingHalt = false`, `snapAllAdm = false` (RD + jitter
    breach), `openBasinPlateau = true`, `epSteps = 4 >= minBasin = 0`.
    - Naive: forces `allAdm = true` -> falsely halts `lyapunovPlateau` (`converged? = true`).
    - Sound: preserves `allAdm = false` -> escalates to `blockedOnHuman`. -/
def ceilingToggleDisabledInadmWitness : CeilingToggleAdmissibilityInput :=
  { enableCeilingHalt := false, hasSnapshot := true, snapAllAdm := false,
    ceilAllAdm := false, ceilSat := false, epSteps := 4, minBasin := 0,
    openBasinPlateau := true, targetInfeasible := false, voiDominated := false }

/-- Attack 20 (Constructive Kernel Refutation via `refuteOptimization_disproves`):
    Coupling `allAdm` to `enableCeilingHalt` falsely converges on an inadmissible
    snapshot whenever ceiling-saturation halting is disabled. -/
theorem naive_ceiling_toggle_drops_admissibility_guard_refuted :
    ¬ (∀ c : CeilingToggleAdmissibilityInput,
      (evalLatticeWithAdm soundToggleIndependentAllAdm c ==
       evalLatticeWithAdm naiveCoupledAllAdm c) = true) :=
  LeanPoo.Verification.refuteOptimization_disproves
    [ceilingToggleDisabledInadmWitness]
    (evalLatticeWithAdm soundToggleIndependentAllAdm)
    (evalLatticeWithAdm naiveCoupledAllAdm)
    (fun _ a b => a == b)
    ceilingToggleDisabledInadmWitness rfl

/-- Theorem 24 (Ceiling-Toggle-Independent Admissibility Guard Soundness):
    (a) Whenever a snapshot exists and `snapAllAdm = false` (and `ceilAllAdm = false`),
        NONE of the 4 scientific convergent halts (`theoreticalCeiling`, `targetInfeasible`,
        `lyapunovPlateau`, `voiFrontierDominated`) can EVER fire regardless of
        `enableCeilingHalt`;
    (b) On an unrecoverable open-headroom plateau (`epSteps >= minBasin`,
        `openBasinPlateau = true`) with `enableCeilingHalt = false` and `snapAllAdm = false`,
        the sound lattice strictly escalates to `blockedOnHuman`;
    (c) Confirmed on `ceilingToggleDisabledInadmWitness` (`sound = blockedOnHuman`,
        `naive = lyapunovPlateau`). -/
theorem ceiling_toggle_independent_admissibility_guard_sound :
    (∀ c : CeilingToggleAdmissibilityInput,
      c.hasSnapshot = true → c.snapAllAdm = false → c.ceilAllAdm = false →
      evalLatticeWithAdm soundToggleIndependentAllAdm c ≠ .theoreticalCeiling ∧
      evalLatticeWithAdm soundToggleIndependentAllAdm c ≠ .targetInfeasible ∧
      evalLatticeWithAdm soundToggleIndependentAllAdm c ≠ .lyapunovPlateau ∧
      evalLatticeWithAdm soundToggleIndependentAllAdm c ≠ .voiFrontierDominated) ∧
    (∀ c : CeilingToggleAdmissibilityInput,
      c.enableCeilingHalt = false → c.hasSnapshot = true → c.snapAllAdm = false →
      c.epSteps ≥ c.minBasin → c.openBasinPlateau = true →
      evalLatticeWithAdm soundToggleIndependentAllAdm c = .blockedOnHuman) ∧
    evalLatticeWithAdm soundToggleIndependentAllAdm ceilingToggleDisabledInadmWitness = .blockedOnHuman ∧
    evalLatticeWithAdm naiveCoupledAllAdm ceilingToggleDisabledInadmWitness = .lyapunovPlateau := by
  refine ⟨?_, ?_, by decide, by decide⟩
  · intro c hHas hSnap hCeil
    have hAdmFalse : soundToggleIndependentAllAdm c = false := by
      unfold soundToggleIndependentAllAdm
      cases c.enableCeilingHalt <;> simp [hHas, hSnap, hCeil]
    have hTot := (total_halt_decision_priority_lattice_soundness
      { govOk := true, goalsDischarged := false, strictCycle := false, stutterHalted := false,
        epSteps := c.epSteps, minBasin := c.minBasin, fuseCap := c.epSteps + 8,
        allAdm := soundToggleIndependentAllAdm c,
        allSat := c.enableCeilingHalt && c.hasSnapshot && c.ceilSat,
        targetInfeasible := c.targetInfeasible,
        infeasibleImmediate := false,
        basinPlateau := false, openBasinPlateau := c.openBasinPlateau,
        detReady := false, detFailStreak := 0, maxDetFail := 1,
        hasHoles := true, voiEnabled := c.voiDominated,
        maxFrontierVoiMilli := 1, voiThresholdMilli := 50,
        frontierQuiescent := false, hasBlockedOnHuman := false }).2.2.1 hAdmFalse
    exact hTot
  · intro c hDis hHas hSnap hEp hOpen
    unfold evalLatticeWithAdm decideEpistemicHaltLattice soundToggleIndependentAllAdm
    simp [hDis, hHas, hSnap, decide_eq_true hEp, hOpen]

-- =========================================================================
-- Attack 21 & Theorem 25:
-- Pareto-Monotone Multi-Objective Lyapunov Gain & Calibrated Physical x
-- Causal-Cone Upper-Bound VOI Soundness
-- (`lyapunov-relative-gain`, `assess-calibrated-frontier-voi`)
-- =========================================================================

structure ParetoLyapunovStep where
  pLat    : Nat
  pStruct : Nat
  nLat    : Nat
  nStruct : Nat
  deriving DecidableEq, Repr

/-- Naive lexicographic branch gain (in basis points 0..10000):
    when `nLat < pLat` (strictly faster!), takes ONLY the latency branch and
    silently discards massive structural/memory/launch reductions (`nStruct << pStruct`),
    creating a non-monotonic paradox where getting 0.2% faster drops gain from 5000 bps to 20 bps! -/
def naiveLexRelativeGainBps (s : ParetoLyapunovStep) : Nat :=
  if s.pLat > 0 && s.nLat < s.pLat then
    ((s.pLat - s.nLat) * 10000) / s.pLat
  else if s.nLat ≤ s.pLat && s.pStruct > 0 && s.nStruct < s.pStruct then
    ((s.pStruct - s.nStruct) * 10000) / s.pStruct
  else 0

/-- Sound Pareto-monotone relative Lyapunov gain (in basis points 0..10000):
    whenever primary latency is non-regressing (`nLat <= pLat`), takes the
    coordinate-wise maximum of primary latency gain and secondary structural gain! -/
def soundParetoRelativeGainBps (s : ParetoLyapunovStep) : Nat :=
  if s.nLat ≤ s.pLat then
    let gLat := if s.pLat > 0 && s.nLat < s.pLat then ((s.pLat - s.nLat) * 10000) / s.pLat else 0
    let gStr := if s.pStruct > 0 && s.nStruct < s.pStruct then ((s.pStruct - s.nStruct) * 10000) / s.pStruct else 0
    Nat.max gLat gStr
  else 0

/-- Calibrated upper-bound frontier VOI (in basis points 0..10000):
    - `10000` when inadmissible or non-latency SLAs remain open (never prunes recovery!),
    - `0` when frontier is empty and all admissibility/non-latency gates pass,
    - `min(physHeadroomBps, coneHeadroomBps)` bounded to `[0, 10000]` otherwise. -/
def calibratedFrontierVoiBps
    (allAdm nonLatSlasMet frontierEmpty : Bool)
    (physHeadroomBps coneHeadroomBps : Nat) : Nat :=
  if !allAdm || !nonLatSlasMet then 10000
  else if frontierEmpty then 0
  else Nat.min 10000 (Nat.min physHeadroomBps coneHeadroomBps)

/-- Exact live witness: `50.0us -> 49.9us` (`500 -> 499`) with 50% HBM collapse (`64 -> 32`):
    - Naive returns `20 bps` (`0.2% < 0.5% gain-epsilon` -> FALSE plateau!),
    - Sound returns `5000 bps` (`50.0% >= 0.5%` -> preserves Pareto structural progress!). -/
def paretoNonMonotonicityWitness : ParetoLyapunovStep :=
  { pLat := 500, pStruct := 64, nLat := 499, nStruct := 32 }

/-- Attack 21 (Constructive Kernel Refutation via `refuteOptimization_disproves`):
    Disproves naive branch-exclusive lexicographic gain on simultaneous
    latency + memory/launch improvement! -/
theorem naive_lex_relative_gain_non_monotonic_paradox_refuted :
    ¬ (∀ s : ParetoLyapunovStep,
      (soundParetoRelativeGainBps s == naiveLexRelativeGainBps s) = true) :=
  LeanPoo.Verification.refuteOptimization_disproves
    [paretoNonMonotonicityWitness]
    soundParetoRelativeGainBps
    naiveLexRelativeGainBps
    (fun _ a b => a == b)
    paretoNonMonotonicityWitness rfl

/-- Theorem 25 (Pareto-Monotone Lyapunov Gain & Calibrated Upper-Bound VOI Soundness):
    (a) Exact Monotonicity in Primary Latency: improving latency (`n1 <= n2 <= pLat`)
        can NEVER decrease `soundParetoRelativeGainBps` (eliminating the discontinuity!);
    (b) Exact Monotonicity in Secondary Structure: reducing memory/launches (`s1 <= s2 <= pStruct`)
        at non-regressing latency (`nLat <= pLat`) can NEVER decrease `soundParetoRelativeGainBps`;
    (c) Calibrated VOI Safety & Tightness:
        * inadmissible or open non-latency SLAs ALWAYS yield maximal VOI (`10000`),
        * admissible non-empty frontier VOI is bounded above by BOTH physical headroom
          AND causal factor-cone headroom (`<= phys` and `<= cone`);
    (d) Confirmed on `paretoNonMonotonicityWitness` (`sound = 5000 > naive = 20`). -/
theorem pareto_monotone_lyapunov_gain_and_calibrated_voi_sound :
    (∀ pLat pStruct n1 n2 nStruct : Nat,
      n1 ≤ n2 → n2 ≤ pLat →
      soundParetoRelativeGainBps { pLat := pLat, pStruct := pStruct, nLat := n1, nStruct := nStruct } ≥
      soundParetoRelativeGainBps { pLat := pLat, pStruct := pStruct, nLat := n2, nStruct := nStruct }) ∧
    (∀ pLat pStruct nLat s1 s2 : Nat,
      nLat ≤ pLat → s1 ≤ s2 → s2 ≤ pStruct →
      soundParetoRelativeGainBps { pLat := pLat, pStruct := pStruct, nLat := nLat, nStruct := s1 } ≥
      soundParetoRelativeGainBps { pLat := pLat, pStruct := pStruct, nLat := nLat, nStruct := s2 }) ∧
    (∀ physBps coneBps : Nat,
      calibratedFrontierVoiBps false true false physBps coneBps = 10000 ∧
      calibratedFrontierVoiBps true false false physBps coneBps = 10000) ∧
    (∀ physBps coneBps : Nat,
      calibratedFrontierVoiBps true true false physBps coneBps ≤ physBps ∧
      calibratedFrontierVoiBps true true false physBps coneBps ≤ coneBps) ∧
    soundParetoRelativeGainBps paretoNonMonotonicityWitness = 5000 ∧
    naiveLexRelativeGainBps paretoNonMonotonicityWitness = 20 := by
  refine ⟨?_, ?_, ?_, ?_, by decide, by decide⟩
  · intro pLat pStruct n1 n2 nStruct h12 h2p
    have h1p : n1 ≤ pLat := Nat.le_trans h12 h2p
    unfold soundParetoRelativeGainBps
    simp only [h1p, h2p, ↓reduceIte]
    have hLatMono :
        (if pLat > 0 && n2 < pLat then (pLat - n2) * 10000 / pLat else 0) ≤
        (if pLat > 0 && n1 < pLat then (pLat - n1) * 10000 / pLat else 0) := by
      by_cases hPos : pLat > 0
      · by_cases h2Lt : n2 < pLat
        · have h1Lt : n1 < pLat := Nat.lt_of_le_of_lt h12 h2Lt
          simp only [decide_eq_true hPos, decide_eq_true h1Lt, decide_eq_true h2Lt, Bool.and_self, ↓reduceIte]
          apply Nat.div_le_div_right
          apply Nat.mul_le_mul_right
          omega
        · simp only [decide_eq_true hPos, decide_eq_false h2Lt, Bool.and_false]
          exact Nat.zero_le _
      · simp only [decide_eq_false hPos, Bool.false_and]
        exact Nat.zero_le _
    exact Nat.max_le.mpr ⟨Nat.le_trans hLatMono (Nat.le_max_left _ _), Nat.le_max_right _ _⟩
  · intro pLat pStruct nLat s1 s2 hnp h12 h2p
    unfold soundParetoRelativeGainBps
    simp only [hnp, ↓reduceIte]
    have hStrMono :
        (if pStruct > 0 && s2 < pStruct then (pStruct - s2) * 10000 / pStruct else 0) ≤
        (if pStruct > 0 && s1 < pStruct then (pStruct - s1) * 10000 / pStruct else 0) := by
      by_cases hPos : pStruct > 0
      · by_cases h2Lt : s2 < pStruct
        · have h1Lt : s1 < pStruct := Nat.lt_of_le_of_lt h12 h2Lt
          simp only [decide_eq_true hPos, decide_eq_true h1Lt, decide_eq_true h2Lt, Bool.and_self, ↓reduceIte]
          apply Nat.div_le_div_right
          apply Nat.mul_le_mul_right
          omega
        · simp only [decide_eq_true hPos, decide_eq_false h2Lt, Bool.and_false]
          exact Nat.zero_le _
      · simp only [decide_eq_false hPos, Bool.false_and]
        exact Nat.zero_le _
    exact Nat.max_le.mpr ⟨Nat.le_max_left _ _, Nat.le_trans hStrMono (Nat.le_max_right _ _)⟩
  · intro physBps coneBps
    constructor <;> rfl
  · intro physBps coneBps
    unfold calibratedFrontierVoiBps
    simp only [Bool.not_true, Bool.or_self, Bool.false_eq_true, ↓reduceIte]
    constructor
    · exact Nat.le_trans (Nat.min_le_right _ _) (Nat.min_le_left _ _)
    · exact Nat.le_trans (Nat.min_le_right _ _) (Nat.min_le_right _ _)

end AgenticAILab.GraphEngine.EpistemicLoopAndCeilings
