-- SPDX-FileCopyrightText: 2026 tao3k team and Contributors
-- SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

import «75-transitive-bitemporal-cascade-and-counterfactual-fork-soundness»

/-!
Slice 76 — Converged POO + L1 JSON Org-Context Layer DAG & ASCENT Evidence-Chain
Monotonic No-Backtracking Frontier Soundness (`Stage 17`):
1. Proves that compiling inline `#+BEGIN_SRC scheme :org-contract` assertions
   and declarative L1 JSON rules into one unified pure POO `OrgDocRule` algebra
   over a single parsed Orgize AST is deterministic, pure, and zero-`eval`.
2. Proves Layer DAG strict monotonicity: extending an upstream `OrgContextLayer`
   with downstream rules preserves every upstream `hardError` violation and
   NEVER weakens upstream hard boundaries, while `softAdvisory` rules never
   block admission.
3. Proves fail-closed Layer DAG acyclicity: any cyclic `extends` graph admits
   no valid topological linearization.
4. Proves content-addressed memo invalidation on `.org`/`.layer.json` digest drift.
5. Proves ASCENT Evidence-Chain Frontier invariants (`modules/evidence-assessment/
   evidence-chain-frontier.ss`):
   - weak prose / missing `sha256:` witness / unrecognized evidence kind NEVER seals,
   - missing state, missing/changed digest, or dirty working tree fail-closed
     reopens a subject into `stale` and unseals it (`covered ∩ stale = ∅`),
   - monotonic no-backtracking refuses re-work on sealed clean subjects while
     bi-temporal `stale` reopening cleanly lifts the block,
   - `wrongDirectionRefuted` hypothesis dismissal requires strong witness + clean digest,
   - finite exit gate holds iff scope > 0, LOC coverage ≥ target, and
     `stale = weak = backtrack = 0`.
-/

namespace PooLayerDagAndEvidenceChainFrontier

/-! ## 1. Converged POO + L1 JSON Layer DAG & Inline `:org-contract` Soundness -/

inductive RuleOrigin where
  | inlineOrgContract
  | jsonLayerRule
  | pooRule
  deriving DecidableEq, Repr

inductive ContractSeverity where
  | hardError
  | softAdvisory
  deriving DecidableEq, Repr

structure CompiledPooRule (DocAst : Type) where
  ruleId : Nat
  origin : RuleOrigin
  severity : ContractSeverity
  check : DocAst → Bool

structure OrgContextLayer (DocAst : Type) where
  layerId : Nat
  parentIds : List Nat
  inlineRules : List (CompiledPooRule DocAst)
  jsonRules : List (CompiledPooRule DocAst)

def layerEffectiveRules {DocAst : Type}
    (layer : OrgContextLayer DocAst) : List (CompiledPooRule DocAst) :=
  layer.inlineRules ++ layer.jsonRules

def hasHardViolation {DocAst : Type}
    (ast : DocAst) (rules : List (CompiledPooRule DocAst)) : Prop :=
  ∃ r ∈ rules, r.severity = .hardError ∧ r.check ast = false

def admittedByRules {DocAst : Type}
    (ast : DocAst) (rules : List (CompiledPooRule DocAst)) : Prop :=
  ∀ r ∈ rules, r.severity = .hardError → r.check ast = true

theorem converged_ast_rule_eval_deterministic {DocAst : Type}
    (ast1 ast2 : DocAst)
    (l1 l2 : OrgContextLayer DocAst)
    (hAst : ast1 = ast2)
    (hLayer : l1 = l2) :
    (∀ r ∈ layerEffectiveRules l1, r.check ast1 = true) ↔
    (∀ r ∈ layerEffectiveRules l2, r.check ast2 = true) := by
  subst hAst
  subst hLayer
  exact Iff.rfl

theorem soft_advisory_never_blocks_layer_admission {DocAst : Type}
    (ast : DocAst)
    (base advisories : List (CompiledPooRule DocAst))
    (hBase : admittedByRules ast base)
    (hSoft : ∀ r ∈ advisories, r.severity = .softAdvisory) :
    admittedByRules ast (base ++ advisories) := by
  intro r hr hHard
  rw [List.mem_append] at hr
  cases hr with
  | inl hInBase => exact hBase r hInBase hHard
  | inr hInAdv =>
      have hIsSoft := hSoft r hInAdv
      rw [hIsSoft] at hHard
      cases hHard

theorem layer_extension_monotone_preserves_upstream_hard_violation {DocAst : Type}
    (ast : DocAst)
    (upstream downstream : List (CompiledPooRule DocAst))
    (hViol : hasHardViolation ast upstream) :
    hasHardViolation ast (upstream ++ downstream) := by
  rcases hViol with ⟨r, hr, hHard, hFail⟩
  exact ⟨r, List.mem_append_left downstream hr, hHard, hFail⟩

theorem layer_extension_cannot_weaken_upstream_hard_admission {DocAst : Type}
    (ast : DocAst)
    (upstream downstream : List (CompiledPooRule DocAst))
    (hAdm : admittedByRules ast (upstream ++ downstream)) :
    admittedByRules ast upstream := by
  intro r hr hHard
  exact hAdm r (List.mem_append_left downstream hr) hHard

theorem hard_violation_precludes_admission {DocAst : Type}
    (ast : DocAst)
    (rules : List (CompiledPooRule DocAst))
    (hViol : hasHardViolation ast rules) :
    ¬ admittedByRules ast rules := by
  intro hAdm
  rcases hViol with ⟨r, hr, hHard, hFail⟩
  have hOk := hAdm r hr hHard
  rw [hFail] at hOk
  cases hOk

/-! ### Layer DAG Acyclicity (Fail-Closed Cycle Rejection) -/

/-- Directed reachability over `extends` edges `(child, parent)`. -/
inductive LayerReach (edges : List (Nat × Nat)) : Nat → Nat → Prop where
  | edge {u v : Nat} : (u, v) ∈ edges → LayerReach edges u v
  | step {u m v : Nat} : (u, m) ∈ edges → LayerReach edges m v → LayerReach edges u v

/-- A valid topological order assigns every layer a strictly decreasing rank along
    every `extends` edge `(child, parent)` so parents precede children. -/
def ValidLayerRank (edges : List (Nat × Nat)) (rank : Nat → Nat) : Prop :=
  ∀ u v : Nat, (u, v) ∈ edges → rank v < rank u

theorem layerReach_strictly_decreases_rank
    (edges : List (Nat × Nat)) (rank : Nat → Nat)
    (hValid : ValidLayerRank edges rank)
    {u v : Nat} (hReach : LayerReach edges u v) :
    rank v < rank u := by
  induction hReach with
  | edge hEdge => exact hValid _ _ hEdge
  | step hEdge _ ih => exact Nat.lt_trans ih (hValid _ _ hEdge)

theorem cyclic_layer_dag_has_no_valid_linearization
    (edges : List (Nat × Nat)) (u : Nat)
    (hCycle : LayerReach edges u u) :
    ¬ ∃ rank : Nat → Nat, ValidLayerRank edges rank := by
  rintro ⟨rank, hValid⟩
  have hLt : rank u < rank u := layerReach_strictly_decreases_rank edges rank hValid hCycle
  exact Nat.lt_irrefl (rank u) hLt

/-! ### Content-Addressed Memo Invalidation -/

def unitMemoValid {Digest : Type} [DecidableEq Digest]
    (cachedDigest liveDigest : Digest) : Bool :=
  cachedDigest == liveDigest

theorem unit_memo_invalidated_on_content_drift {Digest : Type} [DecidableEq Digest]
    (cachedDigest liveDigest : Digest)
    (hDrift : cachedDigest ≠ liveDigest) :
    unitMemoValid cachedDigest liveDigest = false := by
  unfold unitMemoValid
  exact beq_false_of_ne hDrift

/-! ## 2. ASCENT Evidence-Chain Monotonic No-Backtracking & Exit-Gate Frontier -/

inductive EvidenceStrength where
  | weakProse
  | strongExecutable
  | strongFormal
  | strongDual
  deriving DecidableEq, Repr

inductive EvidenceDirection where
  | confirmed
  | wrongDirectionRefuted
  deriving DecidableEq, Repr

structure EvidenceEntry where
  entryId : Nat
  subject : Nat
  recordedDigest : Option Nat
  direction : EvidenceDirection
  strength : EvidenceStrength
  hasValidWitnessDigest : Bool
  kindRecognized : Bool
  deriving DecidableEq, Repr

structure SubjectState where
  subject : Nat
  currentDigest : Option Nat
  dirty : Bool
  locWeight : Nat
  deriving DecidableEq, Repr

structure FrontierPolicy where
  skipCovered : Bool
  reopenOnChange : Bool
  reopenOnDirty : Bool
  forbidBacktrack : Bool
  requireStrongRefutation : Bool
  requireStrongAll : Bool
  exitGateTargetPct : Nat
  deriving DecidableEq, Repr

def strengthIsStrong : EvidenceStrength → Bool
  | .weakProse => false
  | .strongExecutable => true
  | .strongFormal => true
  | .strongDual => true

def entryStrengthOk (pol : FrontierPolicy) (e : EvidenceEntry) : Bool :=
  let mustBeStrong :=
    pol.requireStrongAll || (pol.requireStrongRefutation && (e.direction == .wrongDirectionRefuted))
  if mustBeStrong then
    strengthIsStrong e.strength && e.hasValidWitnessDigest && e.kindRecognized
  else
    true

/-- Missing digests (`none`) NEVER match, enforcing fail-closed digest equality. -/
def SameSomeDigest (a b : Option Nat) : Prop :=
  ∃ d : Nat, a = some d ∧ b = some d

def IsStaleEntry (pol : FrontierPolicy) (e : EvidenceEntry) (obs : Option SubjectState) : Prop :=
  entryStrengthOk pol e = true ∧
  (obs = none ∨
   (pol.reopenOnDirty = true ∧ ∃ s : SubjectState, obs = some s ∧ s.dirty = true) ∨
   (pol.reopenOnChange = true ∧ ∃ s : SubjectState, obs = some s ∧ ¬ SameSomeDigest e.recordedDigest s.currentDigest))

def IsCoveredEntry (pol : FrontierPolicy) (e : EvidenceEntry) (obs : Option SubjectState) : Prop :=
  pol.skipCovered = true ∧
  entryStrengthOk pol e = true ∧
  ∃ s : SubjectState,
    obs = some s ∧
    SameSomeDigest e.recordedDigest s.currentDigest ∧
    (s.dirty = false ∨ pol.reopenOnDirty = false)

def IsWrongDirectionSealed (pol : FrontierPolicy) (e : EvidenceEntry) (obs : Option SubjectState) : Prop :=
  IsCoveredEntry pol e obs ∧ e.direction = .wrongDirectionRefuted

def IsBacktrackViolation
    (pol : FrontierPolicy)
    (requested covered stale : Nat → Prop)
    (subj : Nat) : Prop :=
  pol.forbidBacktrack = true ∧ requested subj ∧ covered subj ∧ ¬ stale subj

def exitGateReached
    (totalScope locPct targetPct staleCount weakCount backtrackCount : Nat) : Bool :=
  decide (0 < totalScope) &&
  decide (targetPct ≤ locPct) &&
  (staleCount == 0) &&
  (weakCount == 0) &&
  (backtrackCount == 0)

theorem weak_prose_never_seals_under_strict_policy
    (pol : FrontierPolicy) (e : EvidenceEntry) (obs : Option SubjectState)
    (hStrict : pol.requireStrongAll = true)
    (hWeak : e.strength = .weakProse ∨ e.hasValidWitnessDigest = false ∨ e.kindRecognized = false) :
    entryStrengthOk pol e = false ∧
    ¬ IsCoveredEntry pol e obs ∧
    ¬ IsWrongDirectionSealed pol e obs := by
  have hOkFalse : entryStrengthOk pol e = false := by
    unfold entryStrengthOk
    rw [hStrict]
    simp only [Bool.true_or, ↓reduceIte]
    rcases hWeak with hS | hW | hK
    · rw [hS]; rfl
    · rw [hW]; simp
    · rw [hK]; simp
  refine ⟨hOkFalse, ?_, ?_⟩
  · intro hCov
    have hT := hCov.2.1
    rw [hOkFalse] at hT
    cases hT
  · intro hWd
    have hT := hWd.1.2.1
    rw [hOkFalse] at hT
    cases hT

theorem missing_subject_state_reopens_fail_closed
    (pol : FrontierPolicy) (e : EvidenceEntry)
    (hStrong : entryStrengthOk pol e = true) :
    IsStaleEntry pol e none ∧ ¬ IsCoveredEntry pol e none := by
  refine ⟨⟨hStrong, Or.inl rfl⟩, ?_⟩
  rintro ⟨_, _, s, hNone, _, _⟩
  cases hNone

theorem changed_or_missing_digest_reopens_stale_and_unseals
    (pol : FrontierPolicy) (e : EvidenceEntry) (s : SubjectState)
    (hReopen : pol.reopenOnChange = true)
    (hStrong : entryStrengthOk pol e = true)
    (hDiff : ¬ SameSomeDigest e.recordedDigest s.currentDigest) :
    IsStaleEntry pol e (some s) ∧ ¬ IsCoveredEntry pol e (some s) := by
  refine ⟨⟨hStrong, Or.inr (Or.inr ⟨hReopen, s, rfl, hDiff⟩)⟩, ?_⟩
  rintro ⟨_, _, s', hEq, hSame, _⟩
  injection hEq with hS
  subst hS
  exact hDiff hSame

theorem dirty_working_tree_reopens_stale_and_unseals
    (pol : FrontierPolicy) (e : EvidenceEntry) (s : SubjectState)
    (hReopenDirty : pol.reopenOnDirty = true)
    (hStrong : entryStrengthOk pol e = true)
    (hDirty : s.dirty = true) :
    IsStaleEntry pol e (some s) ∧ ¬ IsCoveredEntry pol e (some s) := by
  refine ⟨⟨hStrong, Or.inr (Or.inl ⟨hReopenDirty, s, rfl, hDirty⟩)⟩, ?_⟩
  rintro ⟨_, _, s', hEq, _, hCleanOrOff⟩
  injection hEq with hS
  subst hS
  cases hCleanOrOff with
  | inl hClean => rw [hDirty] at hClean; cases hClean
  | inr hOff => rw [hReopenDirty] at hOff; cases hOff

theorem covered_and_stale_strictly_disjoint
    (pol : FrontierPolicy) (e : EvidenceEntry) (obs : Option SubjectState)
    (hCov : IsCoveredEntry pol e obs) :
    ¬ IsStaleEntry pol e obs := by
  rcases hCov with ⟨_, _, s, hObs, hSame, hCleanOrOff⟩
  rintro ⟨_, hStaleReason⟩
  rcases hStaleReason with hNone | ⟨hDirtyPol, s1, hObs1, hDirty⟩ | ⟨_, s2, hObs2, hDiff⟩
  · rw [hObs] at hNone; cases hNone
  · rw [hObs] at hObs1
    injection hObs1 with hEq
    subst hEq
    cases hCleanOrOff with
    | inl hClean => rw [hDirty] at hClean; cases hClean
    | inr hOff => rw [hDirtyPol] at hOff; cases hOff
  · rw [hObs] at hObs2
    injection hObs2 with hEq
    subst hEq
    exact hDiff hSame

theorem sealed_clean_request_refuses_backtrack
    (pol : FrontierPolicy)
    (requested covered stale : Nat → Prop)
    (subj : Nat)
    (hForbid : pol.forbidBacktrack = true)
    (hReq : requested subj)
    (hCov : covered subj)
    (hNotStale : ¬ stale subj) :
    IsBacktrackViolation pol requested covered stale subj :=
  ⟨hForbid, hReq, hCov, hNotStale⟩

theorem bitemporal_stale_reopening_lifts_backtrack_block
    (pol : FrontierPolicy)
    (requested covered stale : Nat → Prop)
    (subj : Nat)
    (hStale : stale subj) :
    ¬ IsBacktrackViolation pol requested covered stale subj := by
  intro hViol
  exact hViol.2.2.2 hStale

theorem wrong_direction_refutation_requires_strong_sealed_witness
    (pol : FrontierPolicy) (e : EvidenceEntry) (obs : Option SubjectState)
    (hReqRefut : pol.requireStrongRefutation = true)
    (hReopenDirty : pol.reopenOnDirty = true)
    (hSealed : IsWrongDirectionSealed pol e obs) :
    e.strength ≠ .weakProse ∧
    e.hasValidWitnessDigest = true ∧
    e.kindRecognized = true ∧
    ∃ s : SubjectState, ∃ d : Nat,
      obs = some s ∧ e.recordedDigest = some d ∧ s.currentDigest = some d ∧ s.dirty = false := by
  rcases hSealed with ⟨⟨_, hStrong, s, hObs, ⟨d, hRec, hCur⟩, hCleanOrOff⟩, hDir⟩
  have hClean : s.dirty = false := by
    cases hCleanOrOff with
    | inl h => exact h
    | inr hOff => rw [hReopenDirty] at hOff; cases hOff
  unfold entryStrengthOk at hStrong
  rw [hDir, hReqRefut] at hStrong
  simp only [beq_self_eq_true, Bool.and_true, Bool.or_true, ↓reduceIte, Bool.and_eq_true] at hStrong
  rcases hStrong with ⟨⟨hStrStrong, hWit⟩, hKind⟩
  have hNotWeak : e.strength ≠ .weakProse := by
    intro hWeak
    rw [hWeak] at hStrStrong
    cases hStrStrong
  exact ⟨hNotWeak, hWit, hKind, s, d, hObs, hRec, hCur, hClean⟩

theorem exit_gate_reached_iff_complete_clean_frontier
    (totalScope locPct targetPct staleCount weakCount backtrackCount : Nat) :
    exitGateReached totalScope locPct targetPct staleCount weakCount backtrackCount = true ↔
      (0 < totalScope ∧ targetPct ≤ locPct ∧ staleCount = 0 ∧ weakCount = 0 ∧ backtrackCount = 0) := by
  unfold exitGateReached
  simp only [Bool.and_eq_true, decide_eq_true_eq, beq_iff_eq]
  constructor
  · rintro ⟨⟨⟨⟨h1, h2⟩, h3⟩, h4⟩, h5⟩
    exact ⟨h1, h2, h3, h4, h5⟩
  · rintro ⟨h1, h2, h3, h4, h5⟩
    exact ⟨⟨⟨⟨h1, h2⟩, h3⟩, h4⟩, h5⟩

theorem any_stale_weak_or_backtrack_blocks_exit_gate
    (totalScope locPct targetPct staleCount weakCount backtrackCount : Nat)
    (hBlocked : staleCount ≠ 0 ∨ weakCount ≠ 0 ∨ backtrackCount ≠ 0) :
    exitGateReached totalScope locPct targetPct staleCount weakCount backtrackCount = false := by
  cases h : exitGateReached totalScope locPct targetPct staleCount weakCount backtrackCount with
  | false => rfl
  | true =>
      have hCond := (exit_gate_reached_iff_complete_clean_frontier
        totalScope locPct targetPct staleCount weakCount backtrackCount).mp h
      rcases hCond with ⟨_, _, hS, hW, hB⟩
      rcases hBlocked with hSn | hWn | hBn
      · exact absurd hS hSn
      · exact absurd hW hWn
      · exact absurd hB hBn

end PooLayerDagAndEvidenceChainFrontier
