/-
  SPDX-FileCopyrightText: 2026 tao3k team and Contributors
  SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

  Formal Proofs for Causal Factor-Cone Refutation and Deterministic Sub-Basin Yield
  (`packages/proofs/lean-poo/EpistemicLoop/FactorConeAndBudget.lean`):
    - Attack 14 & Theorem 18: Bounded Consecutive Deterministic Sub-Basin Yield
      (prevents deterministic micro-polishing inside an unsaturated sub-basin from
      starving the synthesis oracle while preserving zero-oracle deterministic wins).
    - Attacks 15a & Theorem 19: Dynamic Shannon-Guarded Causal Factor-Cone
      Upper-Bound Refutation (`U_causal`, tightening unreachable speedup bounds
      without falsely pruning synergistic Shannon compression leaps).
    - Attack 16 & Theorem 20: Informative Epistemic Boundary-Cut Exemption &
      Anti-Starvation (preventing a constraint-discovery Rate-Distortion cut
      from triggering a premature LLM handoff while preserving strict
      consecutive-step starvation-freedom).
-/
import LeanPoo.Verification.AlgorithmicRefutation
import EpistemicLoop.CeilingBounds
import EpistemicLoop.HaltDecisionCalculus

namespace AgenticAILab.GraphEngine.EpistemicLoopAndCeilings

-- =========================================================================
-- Attack 14 & Theorem 18:
-- Bounded Consecutive Deterministic Sub-Basin Yield (Oracle Starvation-Freedom)
-- =========================================================================

structure DetSubBasinState where
  detReady           : Bool
  hasHoles           : Bool
  epSteps            : Nat
  safetyFuseCap      : Nat
  detFailStreak      : Nat
  maxDetNonImproving : Nat
  detConsecutive     : Nat
  maxDetConsecutive  : Nat
  shannonHrMilli     : Nat  -- Remaining Shannon channel headroom * 1000
  detTouchesBinding  : Bool -- Whether deterministic move changes a binding Shannon/fusion axis
  deriving DecidableEq, Repr

/-- Unbounded-consecutive deterministic dispatch gate (lacks consecutive sub-basin yield cap):
    when micro-polishing inside an unsaturated sub-basin (`fp16-packed`) yields
    tiny >1% jitter improvements, `detFailStreak` resets to 0 repeatedly and
    monopolizes `safetyFuseCap` before the synthesis oracle can activate `int8-affine`. -/
def unboundedConsecutiveDetAllowed (s : DetSubBasinState) : Bool :=
  s.detReady && decide (s.epSteps < s.safetyFuseCap) &&
  (decide (s.detFailStreak < s.maxDetNonImproving) || !s.hasHoles)

/-- Bounded consecutive deterministic sub-basin yield gate:
    1. If `hasHoles = false`, deterministic fast-path remains unrestricted up to fuse.
    2. If `hasHoles = true`, deterministic moves MUST ALSO respect
       `detConsecutive < maxDetConsecutive` (unless `maxDetConsecutive == 0`),
       so micro-polishing inside an unsaturated sub-basin yields cleanly to the
       synthesis oracle before exhausting `safetyFuseCap`. -/
def boundedConsecutiveDetAllowed (s : DetSubBasinState) : Bool :=
  s.detReady && decide (s.epSteps < s.safetyFuseCap) &&
  (!s.hasHoles ||
    (decide (s.detFailStreak < s.maxDetNonImproving) &&
     (decide (s.maxDetConsecutive == 0) || decide (s.detConsecutive < s.maxDetConsecutive))))

/-- Empirical Metal 3 Shannon-arena witness: `detConsecutive = 3` micro-polish steps inside
    `fp16-packed` (`shannonHrMilli = 500`, `detTouchesBinding = false`,
    `detFailStreak = 0` after micro-gain), `hasHoles = true`, `epSteps = 6 < 12`.
    Unbounded consecutive dispatch keeps running `det` (`true`), starving the oracle. -/
def liveS1DetSubBasinStarvationWitness : DetSubBasinState :=
  { detReady := true, hasHoles := true, epSteps := 6, safetyFuseCap := 12,
    detFailStreak := 0, maxDetNonImproving := 1,
    detConsecutive := 3, maxDetConsecutive := 3,
    shannonHrMilli := 500, detTouchesBinding := false }

/-- Empirical zero-oracle deterministic witness: `detConsecutive = 2 < 3`,
    `detFailStreak = 0 < 1` -> bounded gate still executes zero-cost deterministic win. -/
def liveS3ZeroLlmDetWitness : DetSubBasinState :=
  { detReady := true, hasHoles := true, epSteps := 2, safetyFuseCap := 12,
    detFailStreak := 0, maxDetNonImproving := 1,
    detConsecutive := 2, maxDetConsecutive := 3,
    shannonHrMilli := 875, detTouchesBinding := true }

/-- Attack 14 (Constructive Kernel Refutation via `refuteBeq`):
    A `detFailStreak`-only gate dispatches a 4th consecutive non-binding deterministic
    micro-polish step while an open synthesis hole waits, starving the synthesis oracle
    under the shared epoch fuse. -/
theorem unbounded_consecutive_det_starves_oracle_refuted :
    ¬ (∀ s : DetSubBasinState,
        s.hasHoles = true → s.maxDetConsecutive > 0 → s.detConsecutive ≥ s.maxDetConsecutive →
        unboundedConsecutiveDetAllowed s = false) := by
  intro hAll
  have hRef := refuteBeq liveS1DetSubBasinStarvationWitness
    (fun s => if s.hasHoles && decide (s.maxDetConsecutive > 0) && decide (s.detConsecutive ≥ s.maxDetConsecutive)
              then false else unboundedConsecutiveDetAllowed s)
    unboundedConsecutiveDetAllowed (by decide)
  apply hRef; intro s
  by_cases h1 : s.hasHoles = true
  · by_cases h2 : s.maxDetConsecutive > 0
    · by_cases h3 : s.detConsecutive ≥ s.maxDetConsecutive
      · have hEq := hAll s h1 h2 h3
        simp [h1, h2, h3, hEq]
      · simp [h1, h2, h3]
    · simp [h1, h2]
  · simp [h1]

/-- Theorem 18 (Bounded Consecutive Det Sub-Basin Yield & Zero-LLM Preservation):
    (a) Whenever an open synthesis hole exists and `detConsecutive >= maxDetConsecutive > 0`,
        `boundedConsecutiveDetAllowed` strictly returns `false`, yielding cleanly to the oracle;
    (b) Whenever `detConsecutive < maxDetConsecutive`, `detFailStreak < maxDetNonImproving`,
        `detReady`, and `epSteps < safetyFuseCap`, zero-cost deterministic wins are preserved;
    (c) On the S1 starvation witness the bounded gate yields (`false`), while on the S3
        zero-oracle witness it dispatches deterministically (`true`). -/
theorem bounded_det_consecutive_yield_starvation_free_and_zero_llm_preserved :
    (∀ s : DetSubBasinState,
      s.hasHoles = true → s.maxDetConsecutive > 0 → s.detConsecutive ≥ s.maxDetConsecutive →
      boundedConsecutiveDetAllowed s = false) ∧
    (∀ s : DetSubBasinState,
      s.detReady = true → s.epSteps < s.safetyFuseCap →
      s.detFailStreak < s.maxDetNonImproving →
      s.detConsecutive < s.maxDetConsecutive →
      boundedConsecutiveDetAllowed s = true) ∧
    boundedConsecutiveDetAllowed liveS1DetSubBasinStarvationWitness = false ∧
    boundedConsecutiveDetAllowed liveS3ZeroLlmDetWitness = true := by
  refine ⟨?_, ?_, by decide, by decide⟩
  · intro s hH hM hC
    unfold boundedConsecutiveDetAllowed
    have hNotEq : (s.maxDetConsecutive == 0) = false := by
      cases h : s.maxDetConsecutive with
      | zero => omega
      | succ _ => rfl
    have hNotLt : decide (s.detConsecutive < s.maxDetConsecutive) = false := by
      rw [decide_eq_false_iff_not]; omega
    simp [hH, hNotEq, hNotLt]
  · intro s hR hEp hF hC
    unfold boundedConsecutiveDetAllowed
    have hEpB : decide (s.epSteps < s.safetyFuseCap) = true := decide_eq_true hEp
    have hFB : decide (s.detFailStreak < s.maxDetNonImproving) = true := decide_eq_true hF
    have hCB : decide (s.detConsecutive < s.maxDetConsecutive) = true := decide_eq_true hC
    cases hH : s.hasHoles <;> simp [hR, hEpB, hFB, hCB]

-- =========================================================================
-- Attack 15a & Theorem 19:
-- Dynamic Shannon-Guarded Causal Factor-Cone Upper-Bound Refutation (`U_causal`)
-- =========================================================================

structure CausalFactorConeProbe where
  spIncMilli          : Nat  -- Current verified incumbent speedup * 1000 (e.g. 3460 = 3.46x)
  etaShanMilli        : Nat  -- Current Shannon channel efficiency * 1000 in [1, 1000] (e.g. 500 = 50%, 1000 = 100%)
  remNonShanMultMilli : Nat  -- Conservative product of remaining open non-Shannon axis multipliers * 1000 (e.g. 1820 = 1.82x)
  boostPct            : Nat  -- Conservative boost factor in % (>= 100, e.g. 108 = 1.08x)
  targetSpMilli       : Nat  -- Target speedup * 1000 (e.g. 7000 = 7.0x, 10000 = 10.0x)
  rooflineAltOk       : Bool -- Disjunctive OR-SLA achievable via target-roofline-pct <= 100
  deriving DecidableEq, Repr

/-- Naive synergy-blind factor-cone infeasibility check: omits the remaining
    Shannon compression multiplier `1000 / etaShanMilli`, falsely refuting
    `fp16-packed` (`4.64x, eta=50%`) before `int8-affine` (`10.32x`).
    Inequality: `spIncMilli * remNonShanMultMilli * boostPct < targetSpMilli * 1000 * 100`. -/
def naiveSynergyBlindFactorConeInfeasible (p : CausalFactorConeProbe) : Bool :=
  !p.rooflineAltOk && decide (p.targetSpMilli > 0) && decide (p.spIncMilli > 0) &&
  decide (p.remNonShanMultMilli ≥ 1000) && decide (p.boostPct ≥ 100) &&
  decide (p.spIncMilli * p.remNonShanMultMilli * p.boostPct < p.targetSpMilli * 100000)

/-- Sound Shannon-Guarded Dynamic Causal Factor-Cone Infeasibility Certificate (`U_causal`):
    Full upper bound is:
      `U_causal = (spIncMilli / 1000) * (1000 / etaShanMilli) * (remNonShanMultMilli / 1000) * (boostPct / 100)`
    Exact zero-rounding-loss integer inequality `U_causal < targetSpMilli / 1000`:
      `spIncMilli * remNonShanMultMilli * boostPct < targetSpMilli * etaShanMilli * 100`.
    When `etaShanMilli = 1000` (100% Shannon saturated, as in Softmax), `M_shannon = 1.0`;
    when `etaShanMilli = 500` (`fp16-packed`), `M_shannon = 2.0`. -/
def causalFactorConeInfeasible (p : CausalFactorConeProbe) : Bool :=
  !p.rooflineAltOk && decide (p.targetSpMilli > 0) && decide (p.spIncMilli > 0) &&
  decide (p.etaShanMilli > 0) && decide (p.etaShanMilli ≤ 1000) &&
  decide (p.remNonShanMultMilli ≥ 1000) && decide (p.boostPct ≥ 100) &&
  decide (p.spIncMilli * p.remNonShanMultMilli * p.boostPct < p.targetSpMilli * p.etaShanMilli * 100)

/-- Empirical S1 witness at `fp16-packed`: `spInc = 4.64x`, `etaShan = 50%`,
    remaining non-Shannon multiplier `1.35x`, `boost = 1.08x`, `target = 7.0x`.
    - Naive synergy-blind: `4.64 * 1.35 * 1.08 = 6.765x < 7.0x` (false refutation).
    - Shannon-guarded `U_causal`: `4.64 * 2.0 * 1.35 * 1.08 = 13.53x > 7.0x` (feasible). -/
def liveS1Fp16ShannonLeapWitness : CausalFactorConeProbe :=
  { spIncMilli := 4640, etaShanMilli := 500, remNonShanMultMilli := 1350,
    boostPct := 108, targetSpMilli := 7000, rooflineAltOk := false }

/-- Empirical S2 Softmax witness after activating `exp2-clamped` + `unroll=2`:
    `spInc = 3.46x`, `etaShan = 100%` (`1000m`), remaining open axes (`1.82x`),
    `boost = 1.08x`, `target = 10.0x`.
    `U_causal = 3.46 * 1.0 * 1.82 * 1.08 = 6.80x << 10.0x` -> certified infeasible
    even when baseline thermal jitter inflated static `U_phys` above `10.0x`. -/
def liveS2SoftmaxFactorConeWitness : CausalFactorConeProbe :=
  { spIncMilli := 3460, etaShanMilli := 1000, remNonShanMultMilli := 1820,
    boostPct := 108, targetSpMilli := 10000, rooflineAltOk := false }

/-- Attack 15a (Constructive Kernel Refutation via `refuteBeq`):
    Synergy-blind factor-cone refutation (dropping `M_shannon = 1 / eta_shan`)
    falsely declares `fp16-packed` (`4.64x`, `eta=50%`) incapable of reaching `7.0x`,
    even though `int8-affine` achieves `10.32x` on Metal 3. -/
theorem naive_synergy_blind_factor_cone_falsely_refutes_shannon_leap_refuted :
    ¬ (∀ p : CausalFactorConeProbe,
        p.etaShanMilli = 500 → p.spIncMilli * 2 ≥ p.targetSpMilli →
        naiveSynergyBlindFactorConeInfeasible p = false) := by
  intro hAll
  have hRef := refuteBeq liveS1Fp16ShannonLeapWitness
    (fun p => if decide (p.etaShanMilli = 500) && decide (p.spIncMilli * 2 ≥ p.targetSpMilli)
              then false else naiveSynergyBlindFactorConeInfeasible p)
    naiveSynergyBlindFactorConeInfeasible (by decide)
  apply hRef; intro p
  by_cases h1 : p.etaShanMilli = 500
  · by_cases h2 : p.spIncMilli * 2 ≥ p.targetSpMilli
    · have hEq := hAll p h1 h2
      simp [h1, h2, hEq]
    · simp [h1, h2]
  · simp [h1]

/-- Theorem 19 (Universal Soundness of Dynamic Shannon-Guarded Causal Factor-Cone Refutation):
    (a) For ANY valid candidate speedup `candSpMilli` in the remaining causal factor cone
        (bounded by `candSpMilli * etaShanMilli ≤ spIncMilli * remNonShanMultMilli`),
        whenever `causalFactorConeInfeasible p = true`, `candSpMilli < p.targetSpMilli`
        strictly (zero false refutations);
    (b) On `fp16-packed` (`4.64x, eta=50%`), `causalFactorConeInfeasible = false`
        (preserves the Shannon leap to `int8-affine`);
    (c) On Softmax (`3.46x, eta=100%, rem=1.82x`), `causalFactorConeInfeasible = true`;
    (d) Disjunctive OR-SLA (`rooflineAltOk = true`) never falsely refutes. -/
theorem causal_factor_cone_infeasibility_universally_sound :
    (∀ (p : CausalFactorConeProbe) (candSpMilli : Nat),
      causalFactorConeInfeasible p = true →
      candSpMilli * p.etaShanMilli ≤ p.spIncMilli * p.remNonShanMultMilli →
      candSpMilli < p.targetSpMilli) ∧
    causalFactorConeInfeasible liveS1Fp16ShannonLeapWitness = false ∧
    causalFactorConeInfeasible liveS2SoftmaxFactorConeWitness = true ∧
    (∀ p : CausalFactorConeProbe,
      p.rooflineAltOk = true → causalFactorConeInfeasible p = false) := by
  refine ⟨?_, by decide, by decide, ?_⟩
  · intro p candSpMilli hInf hCone
    unfold causalFactorConeInfeasible at hInf
    simp only [Bool.and_eq_true, Bool.not_eq_true', decide_eq_true_eq] at hInf
    rcases hInf with ⟨⟨⟨⟨⟨⟨⟨_, _⟩, _⟩, _⟩, _⟩, _⟩, hBoost⟩, hStrict⟩
    have h1 : candSpMilli * p.etaShanMilli * 100 ≤ p.spIncMilli * p.remNonShanMultMilli * 100 :=
      Nat.mul_le_mul_right 100 hCone
    have h2 : p.spIncMilli * p.remNonShanMultMilli * 100 ≤
              p.spIncMilli * p.remNonShanMultMilli * p.boostPct :=
      Nat.mul_le_mul_left (p.spIncMilli * p.remNonShanMultMilli) hBoost
    have h3 : candSpMilli * p.etaShanMilli * 100 < p.targetSpMilli * p.etaShanMilli * 100 :=
      Nat.lt_of_le_of_lt (Nat.le_trans h1 h2) hStrict
    have h4 : candSpMilli * (p.etaShanMilli * 100) < p.targetSpMilli * (p.etaShanMilli * 100) := by
      simpa [Nat.mul_assoc] using h3
    exact Nat.lt_of_mul_lt_mul_right h4
  · intro p hAlt
    unfold causalFactorConeInfeasible
    simp [hAlt]

/-- Causal-cone infeasibility halt gate:
    triggers `targetInfeasible` immediately after basin entry on the first
    non-improving step (`plateauStreak >= 1`) so ascent continues to the true
    silicon optimum while halting promptly once the remaining cone is refuted. -/
def decideHaltCausalCone
    (allAdmissible basinOk basinEntered causalConeInf : Bool)
    (plateauStreak : Nat) : HaltLatticeVerdict :=
  if allAdmissible && basinOk && basinEntered && causalConeInf && decide (plateauStreak ≥ 1) then
    .targetInfeasible
  else
    .continueSynthesis

theorem causal_cone_halts_on_first_plateau_never_mid_ascent :
    (∀ allAdm basinOk basinEnt coneInf,
      decideHaltCausalCone allAdm basinOk basinEnt coneInf 0 = .continueSynthesis) ∧
    (∀ pStreak, pStreak ≥ 1 →
      decideHaltCausalCone true true true true pStreak = .targetInfeasible) ∧
    (∀ basinOk basinEnt coneInf pStreak,
      decideHaltCausalCone false basinOk basinEnt coneInf pStreak = .continueSynthesis) := by
  refine ⟨?_, ?_, ?_⟩
  · intro a b c d; unfold decideHaltCausalCone; simp
  · intro p hP; unfold decideHaltCausalCone
    have hB : decide (p ≥ 1) = true := decide_eq_true hP
    simp [hB]
  · intro b c d p; unfold decideHaltCausalCone; simp

-- =========================================================================
-- Attack 16 & Theorem 20:
-- Informative Epistemic Boundary-Cut Exemption & Anti-Starvation
-- (`run-epistemic-graph-loop!` in `epistemic-graph-loop.ss`)
-- =========================================================================

structure BoundaryCutDetStep where
  isDet              : Bool
  improved           : Bool
  epistemicBoundCut  : Bool -- Brand-new constraint-scoped taboo (e.g. RD violation) shrunk domain
  detFailStreak      : Nat
  maxDetNonImproving : Nat
  detConsecutive     : Nat
  maxDetConsecutive  : Nat
  hasHoles           : Bool
  detReadyNext       : Bool
  epStepsNext        : Nat
  safetyFuseCap      : Nat
  deriving DecidableEq, Repr

/-- Stall-blind deterministic failure-streak update: treats an informative
    Rate-Distortion boundary cut (`q4-block32` rejected -> permanently removes
    an inadmissible rung) identically to a sterile performance plateau,
    incrementing `detFailStreak` and prematurely triggering an LLM handoff
    before the deterministic backoff (`int8-affine`) can execute. -/
def naiveStallBlindNextDetFail (s : BoundaryCutDetStep) : Nat :=
  if s.improved || !s.isDet then 0 else s.detFailStreak + 1

/-- Boundary-cut-aware deterministic failure-streak update:
    holds/resets `detFailStreak` to `0` when an informative constraint-scoped
    boundary cut shrinks the feasible domain, while ALWAYS incrementing
    `detConsecutive` so `maxDetConsecutive` strictly bounds consecutive
    deterministic steps (preserving oracle starvation-freedom). -/
def boundaryCutAwareNextDetFail (s : BoundaryCutDetStep) : Nat :=
  if s.improved || !s.isDet || (s.isDet && s.epistemicBoundCut) then 0 else s.detFailStreak + 1

def nextDetConsecutive (s : BoundaryCutDetStep) : Nat :=
  if s.isDet then s.detConsecutive + 1 else 0

def nextDetDispatchesAfter (failFn : BoundaryCutDetStep → Nat) (s : BoundaryCutDetStep) : Bool :=
  boundedConsecutiveDetAllowed
    { detReady := s.detReadyNext, hasHoles := s.hasHoles,
      epSteps := s.epStepsNext, safetyFuseCap := s.safetyFuseCap,
      detFailStreak := failFn s, maxDetNonImproving := s.maxDetNonImproving,
      detConsecutive := nextDetConsecutive s, maxDetConsecutive := s.maxDetConsecutive,
      shannonHrMilli := 750, detTouchesBinding := true }

/-- Empirical Metal 3 Shannon-arena step-1 RD cut witness:
    Step 1 tries `q4-block32`, discovers `D(q4) = 0.54 > 0.08` (`epistemicBoundCut = true`),
    `detConsecutive = 0 -> 1 < 3`, `maxDetNonImproving = 1`.
    - Stall-blind: `detFailStreak = 1 >= 1` -> blocks deterministic backoff to `int8-affine`.
    - Boundary-cut-aware: `detFailStreak = 0 < 1` & `detConsecutive = 1 < 3` -> dispatches
      `int8-affine` deterministically with 0 LLM calls. -/
def liveS1RdBoundaryCutWitness : BoundaryCutDetStep :=
  { isDet := true, improved := false, epistemicBoundCut := true,
    detFailStreak := 0, maxDetNonImproving := 1,
    detConsecutive := 0, maxDetConsecutive := 3,
    hasHoles := true, detReadyNext := true,
    epStepsNext := 1, safetyFuseCap := 12 }

/-- Anti-starvation boundary-cut witness: even if 3 consecutive steps each cut a
    constraint boundary (`detConsecutive = 2 -> 3 == maxDetConsecutive`),
    `boundedConsecutiveDetAllowed` strictly yields to the synthesis oracle. -/
def saturatedBoundaryCutYieldWitness : BoundaryCutDetStep :=
  { isDet := true, improved := false, epistemicBoundCut := true,
    detFailStreak := 0, maxDetNonImproving := 1,
    detConsecutive := 2, maxDetConsecutive := 3,
    hasHoles := true, detReadyNext := true,
    epStepsNext := 3, safetyFuseCap := 12 }

/-- Attack 16 (Constructive Kernel Refutation via `refuteBeq`):
    A stall-blind `detFailStreak` update blocks zero-LLM deterministic Rate-Distortion
    backoff after an informative boundary cut (`q4-block32 -> int8-affine`). -/
theorem stall_blind_rd_cut_blocks_det_backoff_refuted :
    ¬ (∀ s : BoundaryCutDetStep,
        s.isDet = true → s.epistemicBoundCut = true → s.detReadyNext = true →
        s.epStepsNext < s.safetyFuseCap → s.maxDetNonImproving > 0 →
        s.detConsecutive + 1 < s.maxDetConsecutive →
        nextDetDispatchesAfter naiveStallBlindNextDetFail s = true) := by
  intro hAll
  have hRef := refuteBeq liveS1RdBoundaryCutWitness
    (fun s => if s.isDet && s.epistemicBoundCut && s.detReadyNext &&
                 decide (s.epStepsNext < s.safetyFuseCap) &&
                 decide (s.maxDetNonImproving > 0) &&
                 decide (s.detConsecutive + 1 < s.maxDetConsecutive)
              then true else nextDetDispatchesAfter naiveStallBlindNextDetFail s)
    (nextDetDispatchesAfter naiveStallBlindNextDetFail) (by decide)
  apply hRef; intro s
  by_cases h1 : s.isDet = true
  · by_cases h2 : s.epistemicBoundCut = true
    · by_cases h3 : s.detReadyNext = true
      · by_cases h4 : s.epStepsNext < s.safetyFuseCap
        · by_cases h5 : s.maxDetNonImproving > 0
          · by_cases h6 : s.detConsecutive + 1 < s.maxDetConsecutive
            · have hEq := hAll s h1 h2 h3 h4 h5 h6
              simp [h1, h2, h3, h4, h5, h6, hEq]
            · simp [h1, h2, h3, h4, h5, h6]
          · simp [h1, h2, h3, h4, h5]
        · simp [h1, h2, h3, h4]
      · simp [h1, h2, h3]
    · simp [h1, h2]
  · simp [h1]

/-- Theorem 20 (Informative Boundary-Cut Zero-LLM Backoff & Strict Anti-Starvation):
    (a) Whenever an informative constraint boundary cut occurs with remaining
        consecutive budget (`detConsecutive + 1 < maxDetConsecutive`), deterministic
        backoff executes immediately with 0 LLM calls;
    (b) Whenever `detConsecutive + 1 >= maxDetConsecutive > 0` and an open synthesis
        hole waits, `nextDetDispatchesAfter boundaryCutAwareNextDetFail` strictly
        yields (`false`) EVEN ON repeated boundary cuts (zero oracle starvation);
    (c) Confirmed on both the live S1 RD cut witness (`true`) and the saturated yield witness (`false`). -/
theorem boundary_cut_aware_det_backoff_sound_and_starvation_free :
    (∀ s : BoundaryCutDetStep,
      s.isDet = true → s.epistemicBoundCut = true → s.detReadyNext = true →
      s.epStepsNext < s.safetyFuseCap → s.maxDetNonImproving > 0 →
      s.detConsecutive + 1 < s.maxDetConsecutive →
      nextDetDispatchesAfter boundaryCutAwareNextDetFail s = true) ∧
    (∀ s : BoundaryCutDetStep,
      s.isDet = true → s.hasHoles = true → s.maxDetConsecutive > 0 →
      s.detConsecutive + 1 ≥ s.maxDetConsecutive →
      nextDetDispatchesAfter boundaryCutAwareNextDetFail s = false) ∧
    nextDetDispatchesAfter boundaryCutAwareNextDetFail liveS1RdBoundaryCutWitness = true ∧
    nextDetDispatchesAfter boundaryCutAwareNextDetFail saturatedBoundaryCutYieldWitness = false := by
  refine ⟨?_, ?_, by decide, by decide⟩
  · intro s hDet hCut hRdy hEp hMaxF hCon
    unfold nextDetDispatchesAfter boundedConsecutiveDetAllowed boundaryCutAwareNextDetFail nextDetConsecutive
    have hEpB : decide (s.epStepsNext < s.safetyFuseCap) = true := decide_eq_true hEp
    have hFB : decide (0 < s.maxDetNonImproving) = true := decide_eq_true hMaxF
    have hCB : decide (s.detConsecutive + 1 < s.maxDetConsecutive) = true := decide_eq_true hCon
    cases hH : s.hasHoles <;> simp [hDet, hCut, hRdy, hEpB, hFB, hCB]
  · intro s hDet hH hMaxC hGe
    unfold nextDetDispatchesAfter boundedConsecutiveDetAllowed nextDetConsecutive
    have hNotEq : (s.maxDetConsecutive == 0) = false := by
      cases h : s.maxDetConsecutive with
      | zero => omega
      | succ _ => rfl
    have hNotLt : decide (s.detConsecutive + 1 < s.maxDetConsecutive) = false := by
      rw [decide_eq_false_iff_not]; omega
    simp [hDet, hH, hNotEq, hNotLt]

-- =========================================================================
-- Attack 17 & Theorem 21:
-- Informative Boundary-Cut Plateau Preservation & Bounded Termination
-- =========================================================================

structure BoundaryCutPlateauStep where
  isDet              : Bool -- Current transition executed a deterministic move
  improved           : Bool -- Lyapunov strictly improved by >= gainEpsilon
  epistemicBoundCut  : Bool -- Step discovered a new RD/constraint boundary taboo
  plateauStreak      : Nat  -- Consecutive non-improving steps prior to this step
  plateauWindow      : Nat  -- Window triggering `lyapunov-plateau-verified`
  detConsecutive     : Nat  -- Consecutive deterministic steps prior to this step
  maxDetConsecutive  : Nat  -- Bounded anti-starvation cap
  epSteps            : Nat  -- Epoch step counter prior to this step
  safetyFuseCap      : Nat  -- Epoch safety fuse upper bound
  deriving DecidableEq, Repr

/-- Naive plateau update: increments `plateauStreak` even when `isDet ∧ epistemicBoundCut`
    shrinks the feasible RD lattice, causing premature `lyapunov-plateau-verified`
    halts mid-backoff across a multi-rung Shannon ladder (`q4 -> int8 -> fp16`). -/
def naivePlateauStreakNext (s : BoundaryCutPlateauStep) : Nat :=
  if s.improved then 0 else s.plateauStreak + 1

/-- Boundary-cut-preserving plateau update: holds `plateauStreak` unchanged (and does
    not pollute `lyapunov-history`) on an informative deterministic boundary cut
    (`isDet ∧ epistemicBoundCut`), while non-cut stalls still strictly advance
    `plateauStreak + 1` and `detConsecutive` / `epSteps` always strictly advance. -/
def boundaryCutAwarePlateauStreakNext (s : BoundaryCutPlateauStep) : Nat :=
  if s.improved then 0
  else if s.isDet && s.epistemicBoundCut then s.plateauStreak
  else s.plateauStreak + 1

def boundaryCutPlateauTriggered (fn : BoundaryCutPlateauStep → Nat) (s : BoundaryCutPlateauStep) : Bool :=
  decide (fn s ≥ s.plateauWindow)

/-- Multi-rung Strict-RD backoff witness: `plateauWindow = 2`, step 1 cut `q4-block32`
    and step 2 cuts `int8-affine` (`plateauStreak = 1`, `improved = false`, `isDet = true`,
    `epistemicBoundCut = true`) before step 3 reaches admissible `fp16-packed`. -/
def multiRungRdBackoffWitness : BoundaryCutPlateauStep :=
  { isDet := true, improved := false, epistemicBoundCut := true,
    plateauStreak := 1, plateauWindow := 2,
    detConsecutive := 1, maxDetConsecutive := 3,
    epSteps := 1, safetyFuseCap := 12 }

/-- Attack 17 (Constructive Kernel Refutation via `refuteBeq`):
    Incrementing `plateauStreak` on informative RD boundary cuts prematurely triggers
    `lyapunov-plateau-verified` mid-backoff before reaching an admissible Shannon rung. -/
theorem boundary_cut_poisons_lyapunov_plateau_refuted :
    ¬ (∀ s : BoundaryCutPlateauStep,
        s.isDet = true → s.epistemicBoundCut = true → s.plateauStreak < s.plateauWindow →
        boundaryCutPlateauTriggered naivePlateauStreakNext s = false) := by
  intro hAll
  have hRef := refuteBeq multiRungRdBackoffWitness
    (fun s => if s.isDet && s.epistemicBoundCut && decide (s.plateauStreak < s.plateauWindow)
              then false else boundaryCutPlateauTriggered naivePlateauStreakNext s)
    (boundaryCutPlateauTriggered naivePlateauStreakNext) (by decide)
  apply hRef; intro s
  by_cases h1 : s.isDet = true
  · by_cases h2 : s.epistemicBoundCut = true
    · by_cases h3 : s.plateauStreak < s.plateauWindow
      · have hEq := hAll s h1 h2 h3
        simp [h1, h2, h3, hEq]
      · simp [h1, h2, h3]
    · simp [h1, h2]
  · simp [h1]

/-- Theorem 21 (Informative Boundary-Cut Plateau Preservation & Bounded Termination):
    (a) An informative deterministic boundary cut never triggers a false plateau halt
        when `plateauStreak < plateauWindow`;
    (b) Non-cut non-improving stalls strictly advance `plateauStreak` by `+1`;
    (c) Termination and anti-starvation are unconditionally preserved because both
        `detConsecutive + 1` (on det steps) and `epSteps + 1` strictly increase
        regardless of `epistemicBoundCut`;
    (d) Confirmed on `multiRungRdBackoffWitness` (`false`). -/
theorem boundary_cut_plateau_preserving_update_sound_and_terminating :
    (∀ s : BoundaryCutPlateauStep,
      s.isDet = true → s.epistemicBoundCut = true → s.plateauStreak < s.plateauWindow →
      boundaryCutPlateauTriggered boundaryCutAwarePlateauStreakNext s = false) ∧
    (∀ s : BoundaryCutPlateauStep,
      s.improved = false → s.epistemicBoundCut = false →
      boundaryCutAwarePlateauStreakNext s = s.plateauStreak + 1) ∧
    (∀ s : BoundaryCutPlateauStep,
      s.epSteps < s.epSteps + 1 ∧ (s.isDet = true → s.detConsecutive < s.detConsecutive + 1)) ∧
    boundaryCutPlateauTriggered boundaryCutAwarePlateauStreakNext multiRungRdBackoffWitness = false := by
  refine ⟨?_, ?_, ?_, by decide⟩
  · intro s hDet hCut hLt
    unfold boundaryCutPlateauTriggered boundaryCutAwarePlateauStreakNext
    cases hImp : s.improved <;> simp [hDet, hCut] <;> omega
  · intro s hImp hCut
    unfold boundaryCutAwarePlateauStreakNext
    simp [hImp, hCut]
  · intro s
    exact ⟨Nat.lt_succ_self s.epSteps, fun _ => Nat.lt_succ_self s.detConsecutive⟩

/-!
## 18. Unified Multi-Metric Ambiguity-Band Two-Window SLA Discharge
    (Attack 18 & Theorem 22)

Tail-jitter-only two-window confirmation skips Window 2 whenever `jr1 <= ambigFloor`
even if `speedup1`, `sigma1`, or `hierRoof1` barely cleared its target within a
transient GPU lull (`[target, target * (1 + delta))`), admitting false apex discharge
when steady-state Window 2 violates the throughput or super-roofline SLA. Extending
ambiguity-band confirmation across all active apex SLAs eliminates borderline false
discharges while preserving zero second-window overhead on clear-margin schedules.
-/

structure MultiMetricConfirmSample where
  w1JitterMilli      : Nat -- Window 1 p99/p50 jitter in milli-ratio (e.g. 1200 = 1.20x)
  w2JitterMilli      : Nat -- Window 2 p99/p50 jitter in milli-ratio
  maxJitterMilli     : Nat -- Upper SLA limit (0 = disabled, e.g. 1500 = 1.50x)
  w1SpeedupMilli     : Nat -- Window 1 speedup in milli-x (e.g. 7050 = 7.05x)
  w2SpeedupMilli     : Nat -- Window 2 speedup in milli-x
  targetSpeedupMilli : Nat -- Lower SLA target (0 = disabled, e.g. 7000 = 7.00x)
  w1SigmaMilli       : Nat -- Window 1 super-roofline mult in milli-x
  w2SigmaMilli       : Nat -- Window 2 super-roofline mult in milli-x
  targetSigmaMilli   : Nat -- Lower SLA target (0 = disabled, e.g. 5500 = 5.50x)
  w1RoofMilli        : Nat -- Window 1 hierarchical roofline pct in milli-pct (e.g. 85000 = 85%)
  w2RoofMilli        : Nat -- Window 2 hierarchical roofline pct in milli-pct
  targetRoofMilli    : Nat -- Lower SLA target (0 = disabled)
  slaMarginMilli     : Nat -- Relative ambiguity band width (e.g. 80 = +8%)
  deriving DecidableEq, Repr

def tailJitterAmbiguityFloorMilli (maxJr : Nat) : Nat :=
  if maxJr ≤ 1000 then 1000 else 1000 + (650 * (maxJr - 1000)) / 1000

def tailJitterInAmbiguityMilli (jr maxJr : Nat) : Bool :=
  decide (maxJr > 0) && decide (jr ≤ maxJr) && decide (jr > tailJitterAmbiguityFloorMilli maxJr)

def slaLowerBoundInAmbiguityMilli (val tgt marginMilli : Nat) : Bool :=
  decide (tgt > 0) && decide (val ≥ tgt) && decide (val * 1000 < tgt * (1000 + marginMilli))

def window1AllSlasMet (s : MultiMetricConfirmSample) : Bool :=
  (decide (s.maxJitterMilli = 0) || decide (s.w1JitterMilli ≤ s.maxJitterMilli)) &&
  (decide (s.targetSpeedupMilli = 0) || decide (s.w1SpeedupMilli ≥ s.targetSpeedupMilli)) &&
  (decide (s.targetSigmaMilli = 0) || decide (s.w1SigmaMilli ≥ s.targetSigmaMilli)) &&
  (decide (s.targetRoofMilli = 0) || decide (s.w1RoofMilli ≥ s.targetRoofMilli))

def window2AllSlasMet (s : MultiMetricConfirmSample) : Bool :=
  (decide (s.maxJitterMilli = 0) || decide (s.w2JitterMilli ≤ s.maxJitterMilli)) &&
  (decide (s.targetSpeedupMilli = 0) || decide (s.w2SpeedupMilli ≥ s.targetSpeedupMilli)) &&
  (decide (s.targetSigmaMilli = 0) || decide (s.w2SigmaMilli ≥ s.targetSigmaMilli)) &&
  (decide (s.targetRoofMilli = 0) || decide (s.w2RoofMilli ≥ s.targetRoofMilli))

def multiMetricAmbiguityTriggered (s : MultiMetricConfirmSample) : Bool :=
  tailJitterInAmbiguityMilli s.w1JitterMilli s.maxJitterMilli ||
  slaLowerBoundInAmbiguityMilli s.w1SpeedupMilli s.targetSpeedupMilli s.slaMarginMilli ||
  slaLowerBoundInAmbiguityMilli s.w1SigmaMilli s.targetSigmaMilli s.slaMarginMilli ||
  slaLowerBoundInAmbiguityMilli s.w1RoofMilli s.targetRoofMilli s.slaMarginMilli

/-- Naive jitter-only confirmation: skips Window 2 whenever `jr1 <= ambigFloor`,
    even when Window 1 speedup/sigma barely cleared its SLA target. -/
def jitterOnlyTwoWindowAdmissible (s : MultiMetricConfirmSample) : Bool :=
  window1AllSlasMet s &&
  (!tailJitterInAmbiguityMilli s.w1JitterMilli s.maxJitterMilli || window2AllSlasMet s)

/-- Unified multi-metric two-window confirmation: requires Window 2 whenever ANY
    active apex SLA (`jitter`, `speedup`, `sigma`, `roofline`) falls inside its
    ambiguity band, while remaining zero-overhead when all active SLAs clear with margin. -/
def unifiedTwoWindowAdmissible (s : MultiMetricConfirmSample) : Bool :=
  window1AllSlasMet s &&
  (!multiMetricAmbiguityTriggered s || window2AllSlasMet s)

/-- Borderline Metal 3 witness: calm jitter (`1.20x <= 1.325x`), Window 1 speedup
    `7.05x` barely clears `7.00x` (`+0.7% < +8%`), Window 2 drops to `6.52x < 7.00x`. -/
def borderlineSpeedupCalmJitterWitness : MultiMetricConfirmSample :=
  { w1JitterMilli := 1200, w2JitterMilli := 1220, maxJitterMilli := 1500,
    w1SpeedupMilli := 7050, w2SpeedupMilli := 6520, targetSpeedupMilli := 7000,
    w1SigmaMilli := 5530, w2SigmaMilli := 5110, targetSigmaMilli := 5500,
    w1RoofMilli := 73000, w2RoofMilli := 73000, targetRoofMilli := 0,
    slaMarginMilli := 80 }

/-- Attack 18 (Constructive Kernel Refutation via `refuteBeq`):
    Jitter-only two-window confirmation admits false apex discharge on borderline
    throughput/super-roofline schedules whose jitter is calm on Window 1. -/
theorem jitter_only_two_window_slips_borderline_throughput_sla_refuted :
    ¬ (∀ s : MultiMetricConfirmSample,
        multiMetricAmbiguityTriggered s = true → window2AllSlasMet s = false →
        jitterOnlyTwoWindowAdmissible s = false) := by
  intro hAll
  have hRef := refuteBeq borderlineSpeedupCalmJitterWitness
    (fun s => if multiMetricAmbiguityTriggered s && !window2AllSlasMet s
              then false else jitterOnlyTwoWindowAdmissible s)
    jitterOnlyTwoWindowAdmissible (by decide)
  apply hRef; intro s
  by_cases h1 : multiMetricAmbiguityTriggered s = true
  · by_cases h2 : window2AllSlasMet s = false
    · have hEq := hAll s h1 h2
      simp [h1, h2, hEq]
    · cases hW2 : window2AllSlasMet s <;> simp [h1, hW2] at h2 ⊢
  · simp [h1]

/-- Theorem 22 (Unified Multi-Metric Ambiguity-Band Two-Window Discharge Soundness):
    (a) Whenever ANY active apex SLA lies in its ambiguity band and Window 2 fails
        any active SLA, `unifiedTwoWindowAdmissible` strictly returns `false`;
    (b) Whenever Window 1 clears every active SLA with full margin outside its
        ambiguity band, `multiMetricAmbiguityTriggered = false` (zero Window 2 cost);
    (c) Confirmed on `borderlineSpeedupCalmJitterWitness` (`false`). -/
theorem unified_multi_metric_two_window_discharge_sound :
    (∀ s : MultiMetricConfirmSample,
      multiMetricAmbiguityTriggered s = true → window2AllSlasMet s = false →
      unifiedTwoWindowAdmissible s = false) ∧
    (∀ s : MultiMetricConfirmSample,
      tailJitterInAmbiguityMilli s.w1JitterMilli s.maxJitterMilli = false →
      slaLowerBoundInAmbiguityMilli s.w1SpeedupMilli s.targetSpeedupMilli s.slaMarginMilli = false →
      slaLowerBoundInAmbiguityMilli s.w1SigmaMilli s.targetSigmaMilli s.slaMarginMilli = false →
      slaLowerBoundInAmbiguityMilli s.w1RoofMilli s.targetRoofMilli s.slaMarginMilli = false →
      multiMetricAmbiguityTriggered s = false) ∧
    unifiedTwoWindowAdmissible borderlineSpeedupCalmJitterWitness = false := by
  refine ⟨?_, ?_, by decide⟩
  · intro s hTrig hFail
    unfold unifiedTwoWindowAdmissible
    simp [hTrig, hFail]
  · intro s hJ hSp hSg hRf
    unfold multiMetricAmbiguityTriggered
    simp [hJ, hSp, hSg, hRf]

/-!
## 19. Stutter-Invariant Informative Boundary Cut (Attack 19 & Theorem 23)

When a deterministic move executes an informative boundary cut (`isBoundaryCut = true`,
e.g., an RD-violating Shannon rung pruned into `opt_taboo`), the constraint lattice
strictly shrinks even if a generic obligation-graph state digest (`cut`, evidence IDs,
capped frontier count) remains unchanged (`digestRepeated = true`). Incrementing
`stutterStreak` on informative boundary cuts misclassifies a monotonic multi-rung RD
backoff (`q4 -> int8 -> fp16`) as `'cycle-oscillation-detected` when `maxStutter = 2`.
Resetting `stutterStreak := 0` on informative boundary cuts eliminates false stutter
aborts while keeping `epochSteps` and `detConsecutive` strictly increasing for bounded
termination and oracle anti-starvation.
-/

structure BoundaryCutStutterState where
  stutterStreak  : Nat
  maxStutter     : Nat
  detConsecutive : Nat
  epochSteps     : Nat
  digestRepeated : Bool
  isBoundaryCut  : Bool
  deriving DecidableEq, Repr

/-- Naive stutter update: ignores `isBoundaryCut`, incrementing `stutterStreak`
    whenever `digestRepeated = true`. -/
def naiveStutterNextStreak (s : BoundaryCutStutterState) : Nat :=
  if s.digestRepeated then s.stutterStreak + 1 else 0

/-- Sound boundary-cut-aware stutter update: informative boundary cuts strictly shrink
    the feasible constraint lattice and therefore reset `stutterStreak := 0`, while
    still strictly incrementing `epochSteps` and `detConsecutive`. -/
def soundStutterNextStreak (s : BoundaryCutStutterState) : Nat :=
  if s.isBoundaryCut then 0
  else if s.digestRepeated then s.stutterStreak + 1
  else 0

def soundBoundaryCutNextEpochSteps (s : BoundaryCutStutterState) : Nat :=
  s.epochSteps + 1

def soundBoundaryCutNextDetConsec (s : BoundaryCutStutterState) : Nat :=
  s.detConsecutive + 1

def naiveStutterHaltsOnCut (s : BoundaryCutStutterState) : Bool :=
  s.digestRepeated && decide (naiveStutterNextStreak s ≥ s.maxStutter)

def soundStutterHaltsOnCut (s : BoundaryCutStutterState) : Bool :=
  s.digestRepeated && !s.isBoundaryCut && decide (soundStutterNextStreak s ≥ s.maxStutter)

def rdBackoffStutterWitness : BoundaryCutStutterState :=
  { stutterStreak := 1, maxStutter := 2, detConsecutive := 1, epochSteps := 1,
    digestRepeated := true, isBoundaryCut := true }

/-- Attack 19 (Constructive Kernel Refutation via `refuteBeq`):
    A boundary-cut-blind stutter counter falsely triggers `'cycle-oscillation-detected`
    on the second consecutive informative RD boundary cut when `maxStutter = 2`. -/
theorem naive_stutter_counter_misclassifies_informative_boundary_cuts_refuted :
    ¬ (∀ s : BoundaryCutStutterState,
        s.isBoundaryCut = true → s.maxStutter ≥ 1 →
        naiveStutterHaltsOnCut s = false) := by
  intro hAll
  have hRef := refuteBeq rdBackoffStutterWitness
    (fun s => if s.isBoundaryCut && decide (s.maxStutter ≥ 1)
              then false else naiveStutterHaltsOnCut s)
    naiveStutterHaltsOnCut (by decide)
  apply hRef; intro s
  by_cases h1 : s.isBoundaryCut = true
  · by_cases h2 : s.maxStutter ≥ 1
    · have hEq := hAll s h1 h2
      simp [h1, h2, hEq]
    · simp [h1, h2]
  · simp [h1]

/-- Theorem 23 (Boundary-Cut Stutter Immunity & Bounded Termination Soundness):
    (a) For every informative boundary cut (`isBoundaryCut = true`), `soundStutterNextStreak = 0`
        and `soundStutterHaltsOnCut = false` (zero false cycle/stutter aborts);
    (b) On non-boundary-cut repeated digests (`isBoundaryCut = false, digestRepeated = true`),
        `soundStutterNextStreak = stutterStreak + 1` (true zero-progress livelocks still halt);
    (c) Both `epochSteps` and `detConsecutive` strictly advance (`+ 1`), preserving bounded
        termination and oracle anti-starvation;
    (d) Confirmed on `rdBackoffStutterWitness` (`false`). -/
theorem boundary_cut_stutter_immunity_and_termination_sound :
    (∀ s : BoundaryCutStutterState,
      s.isBoundaryCut = true →
      soundStutterNextStreak s = 0 ∧ soundStutterHaltsOnCut s = false) ∧
    (∀ s : BoundaryCutStutterState,
      s.isBoundaryCut = false → s.digestRepeated = true →
      soundStutterNextStreak s = s.stutterStreak + 1) ∧
    (∀ s : BoundaryCutStutterState,
      soundBoundaryCutNextEpochSteps s > s.epochSteps ∧
      soundBoundaryCutNextDetConsec s > s.detConsecutive) ∧
    soundStutterHaltsOnCut rdBackoffStutterWitness = false := by
  refine ⟨?_, ?_, ?_, by decide⟩
  · intro s hCut
    unfold soundStutterNextStreak soundStutterHaltsOnCut
    simp [hCut]
  · intro s hNoCut hRep
    unfold soundStutterNextStreak
    simp [hNoCut, hRep]
  · intro s
    unfold soundBoundaryCutNextEpochSteps soundBoundaryCutNextDetConsec
    omega

end AgenticAILab.GraphEngine.EpistemicLoopAndCeilings
