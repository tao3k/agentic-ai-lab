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

end AgenticAILab.GraphEngine.EpistemicLoopAndCeilings
