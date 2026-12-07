-- SPDX-FileCopyrightText: 2026 tao3k team and Contributors
-- SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

/-!
Slice 77 — Competing-Hypotheses Multi-Branch Security Inference, Transitive
Evidence-Lineage Soundness & Non-Authoritative Branch Matrix Evaluation:

Directly refines `AGENTS.md` Core Invariant #7 and extends Slice 43 & Slice 76
with an executable relational branch-matrix specification:
1. **Transitive Evidence-Lineage Soundness**:
   - Retracted, stale, or missing upstream evidence leaves propagate
     transitively across premise edges (`LineageInvalidated`), and a
     fuel-bounded evaluator `isLineageInvalidB` is sound w.r.t. the inductive
     closure (`isLineageInvalidB_sound`).
   - Mutating an evidence node outside a premise-closed subgraph preserves
     `LineageInvalidated` for every node in the unaffected subgraph
     (`closed_subgraph_unaffected_by_disjoint_mutation`).
   - Weak or retracted evidence NEVER counts as a strong contradiction witness
     (`weak_or_retracted_never_strongLive`).
2. **All-Branch × All-Hypothesis Total Evaluation & Heuristic Invariance**:
   - `evaluateMatrix` evaluates every `(branch, hypothesis)` pair with exact
     cardinality `branches.length * hypotheses.length` (`evaluateMatrix_length`,
     `evaluateMatrix_total_coverage`) and preserves every hypothesis's
     contradictions and open questions without collapsing to a favored attack
     path or hard-coded next step.
   - Perturbing `missingClaimCount` or `modelFitScore` across arbitrarily many
     hypotheses leaves both `hypothesisStatusOf` and `evaluateBranchVerdict`
     strictly identical (`missing_claim_and_model_fit_invariance_verdict`).
3. **Destructive-Remediation Admissibility & Unconditional Non-Authority**:
   - A `destructiveRemediation` branch is admissible iff `claimsExhaustive = true`
     (zero omitted alternatives), `completeMatrix = true`, `!lineageBlocked`,
     and `safeForAllSurviving = true`
     (`destructive_admissible_iff_exhaustive_complete_clean_and_safe`).
   - Every matrix cell and every branch verdict unconditionally carries
     `authenticatesEvidence = false`, `establishesAttribution = false`,
     `grantsToolExecution = false`, and `authorizesEffect = false`
     (`every_cell_non_authoritative`, `every_branch_verdict_non_authoritative`).
   - Bounded POO branch admission strictly enforces `branches.length ≤ maxBranches`
     and unique branch identities (`bounded_branch_admission_enforces_cap`).
-/

namespace CompetingHypothesesBranchMatrixAndLineage

/-! ## Part 1: Transitive Evidence-Lineage Graph & Strong Contradiction Witnesses -/

structure EvidenceNode (EId : Type) where
  id : EId
  premises : List EId
  retracted : Bool
  strong : Bool
  fresh : Bool
  deriving DecidableEq, Repr

def lookupEvidence {EId : Type} [DecidableEq EId]
    (nodes : List (EvidenceNode EId)) (eid : EId) : Option (EvidenceNode EId) :=
  nodes.find? (fun n => n.id == eid)

def DirectlyInvalid {EId : Type} [DecidableEq EId]
    (nodes : List (EvidenceNode EId)) (eid : EId) : Prop :=
  match lookupEvidence nodes eid with
  | none => True
  | some n => n.retracted = true ∨ n.fresh = false

inductive LineageInvalidated {EId : Type} [DecidableEq EId]
    (nodes : List (EvidenceNode EId)) : EId → Prop where
  | direct {e : EId} :
      DirectlyInvalid nodes e →
      LineageInvalidated nodes e
  | transitive {e p : EId} {n : EvidenceNode EId} :
      lookupEvidence nodes e = some n →
      p ∈ n.premises →
      LineageInvalidated nodes p →
      LineageInvalidated nodes e

def StrongLiveEvidence {EId : Type} [DecidableEq EId]
    (nodes : List (EvidenceNode EId)) (eid : EId) : Prop :=
  (∃ n, lookupEvidence nodes eid = some n ∧
    n.strong = true ∧ n.fresh = true ∧ n.retracted = false) ∧
  ¬ LineageInvalidated nodes eid

def isDirectlyInvalidB {EId : Type} [DecidableEq EId]
    (nodes : List (EvidenceNode EId)) (eid : EId) : Bool :=
  match lookupEvidence nodes eid with
  | none => true
  | some n => n.retracted || !n.fresh

theorem isDirectlyInvalidB_iff {EId : Type} [DecidableEq EId]
    (nodes : List (EvidenceNode EId)) (eid : EId) :
    isDirectlyInvalidB nodes eid = true ↔ DirectlyInvalid nodes eid := by
  unfold isDirectlyInvalidB DirectlyInvalid
  cases hLook : lookupEvidence nodes eid with
  | none =>
      simp
  | some n =>
      simp [Bool.or_eq_true]

def isLineageInvalidB {EId : Type} [DecidableEq EId]
    : Nat → List (EvidenceNode EId) → EId → Bool
  | 0, nodes, eid => isDirectlyInvalidB nodes eid
  | fuel + 1, nodes, eid =>
      if isDirectlyInvalidB nodes eid then
        true
      else
        match lookupEvidence nodes eid with
        | none => true
        | some n => n.premises.any (fun p => isLineageInvalidB fuel nodes p)

theorem isLineageInvalidB_sound {EId : Type} [DecidableEq EId]
    (fuel : Nat) (nodes : List (EvidenceNode EId)) (eid : EId)
    (hTrue : isLineageInvalidB fuel nodes eid = true) :
    LineageInvalidated nodes eid := by
  induction fuel generalizing eid with
  | zero =>
      exact LineageInvalidated.direct ((isDirectlyInvalidB_iff nodes eid).mp hTrue)
  | succ k ih =>
      unfold isLineageInvalidB at hTrue
      by_cases hDir : isDirectlyInvalidB nodes eid = true
      · exact LineageInvalidated.direct ((isDirectlyInvalidB_iff nodes eid).mp hDir)
      · simp [hDir] at hTrue
        cases hLook : lookupEvidence nodes eid with
        | none =>
            apply LineageInvalidated.direct
            unfold DirectlyInvalid
            rw [hLook]
            trivial
        | some n =>
            rw [hLook] at hTrue
            rw [List.any_eq_true] at hTrue
            rcases hTrue with ⟨p, hpMem, hpInv⟩
            exact LineageInvalidated.transitive hLook hpMem (ih p hpInv)

theorem transitive_premise_invalidation_propagates {EId : Type} [DecidableEq EId]
    (nodes : List (EvidenceNode EId)) (e p : EId) (n : EvidenceNode EId)
    (hLook : lookupEvidence nodes e = some n)
    (hPrem : p ∈ n.premises)
    (hInv : LineageInvalidated nodes p) :
    LineageInvalidated nodes e :=
  LineageInvalidated.transitive hLook hPrem hInv

theorem weak_or_retracted_never_strongLive {EId : Type} [DecidableEq EId]
    (nodes : List (EvidenceNode EId)) (eid : EId) (n : EvidenceNode EId)
    (hLook : lookupEvidence nodes eid = some n)
    (hBad : n.strong = false ∨ n.retracted = true ∨ n.fresh = false) :
    ¬ StrongLiveEvidence nodes eid := by
  rintro ⟨⟨n', hLook', hStrong, hFresh, hRetr⟩, _⟩
  rw [hLook] at hLook'
  injection hLook' with hEq
  subst hEq
  rcases hBad with hWeak | hRetrTrue | hStale
  · rw [hWeak] at hStrong
    cases hStrong
  · rw [hRetrTrue] at hRetr
    cases hRetr
  · rw [hStale] at hFresh
    cases hFresh

theorem invalidated_lineage_never_strongLive {EId : Type} [DecidableEq EId]
    (nodes : List (EvidenceNode EId)) (eid : EId)
    (hInv : LineageInvalidated nodes eid) :
    ¬ StrongLiveEvidence nodes eid := by
  intro hLive
  exact hLive.2 hInv

/-- A set of evidence IDs `S` is premise-closed under `nodes` when every
    premise of every node in `S` also lies in `S`. -/
def PremiseClosed {EId : Type} [DecidableEq EId]
    (nodes : List (EvidenceNode EId)) (S : EId → Prop) : Prop :=
  ∀ e n p, S e → lookupEvidence nodes e = some n → p ∈ n.premises → S p

/-- Disjointness / frame preservation: if two evidence stores agree on every
    node in a premise-closed subgraph `S`, then `LineageInvalidated` is
    preserved across arbitrary mutations outside `S`. -/
theorem closed_subgraph_lineage_invariant {EId : Type} [DecidableEq EId]
    (nodes₁ nodes₂ : List (EvidenceNode EId))
    (S : EId → Prop)
    (hClosed : PremiseClosed nodes₁ S)
    (hAgree : ∀ e, S e → lookupEvidence nodes₁ e = lookupEvidence nodes₂ e)
    (e : EId) (heS : S e) (hInv : LineageInvalidated nodes₁ e) :
    LineageInvalidated nodes₂ e := by
  induction hInv with
  | @direct x hDir =>
      apply LineageInvalidated.direct
      unfold DirectlyInvalid at hDir ⊢
      rw [← hAgree x heS]
      exact hDir
  | @transitive x p n hLook hPrem _ ih =>
      have hpS : S p := hClosed x n p heS hLook hPrem
      have hLook₂ : lookupEvidence nodes₂ x = some n := by
        rw [← hAgree x heS]
        exact hLook
      exact LineageInvalidated.transitive hLook₂ hPrem (ih hpS)

theorem closed_subgraph_lineage_iff {EId : Type} [DecidableEq EId]
    (nodes₁ nodes₂ : List (EvidenceNode EId))
    (S : EId → Prop)
    (hClosed₁ : PremiseClosed nodes₁ S)
    (hAgree : ∀ e, S e → lookupEvidence nodes₁ e = lookupEvidence nodes₂ e)
    (e : EId) (heS : S e) :
    LineageInvalidated nodes₁ e ↔ LineageInvalidated nodes₂ e := by
  have hClosed₂ : PremiseClosed nodes₂ S := by
    intro x n p hxS hLook₂ hPrem
    have hLook₁ : lookupEvidence nodes₁ x = some n := by
      rw [hAgree x hxS]
      exact hLook₂
    exact hClosed₁ x n p hxS hLook₁ hPrem
  constructor
  · exact closed_subgraph_lineage_invariant nodes₁ nodes₂ S hClosed₁ hAgree e heS
  · exact closed_subgraph_lineage_invariant nodes₂ nodes₁ S hClosed₂
      (fun x hx => (hAgree x hx).symm) e heS

/-! ## Part 2: Competing Hypotheses, Bounded Branches & Total Matrix Evaluation -/

inductive BranchKind where
  | readDiscriminator
  | destructiveRemediation
  deriving DecidableEq, Repr

inductive CellImpact where
  | benignObservation
  | destructiveUnderAlternative
  deriving DecidableEq, Repr

inductive HypothesisStatus where
  | surviving
  | contradictedWithWitness
  | lineageInvalidated
  deriving DecidableEq, Repr

structure CompetingHypothesis (HId EId QId : Type) where
  id : HId
  supportRefs : List EId
  contradictionRefs : List EId
  openQuestions : List QId
  missingClaimCount : Nat
  modelFitScore : Nat

structure BoundedBranchProposal (BId HId EId Obs : Type) where
  id : BId
  branchKind : BranchKind
  evidenceRefs : List EId
  predict : HId → Obs
  impact : HId → CellImpact

structure NonAuthorityReceipt where
  authenticatesEvidence : Bool := false
  establishesAttribution : Bool := false
  grantsToolExecution : Bool := false
  authorizesEffect : Bool := false
  deriving DecidableEq, Repr

def NonAuthoritative (r : NonAuthorityReceipt) : Prop :=
  r.authenticatesEvidence = false ∧
  r.establishesAttribution = false ∧
  r.grantsToolExecution = false ∧
  r.authorizesEffect = false

def zeroAuthorityReceipt : NonAuthorityReceipt :=
  { authenticatesEvidence := false,
    establishesAttribution := false,
    grantsToolExecution := false,
    authorizesEffect := false }

theorem zeroAuthorityReceipt_nonAuthoritative :
    NonAuthoritative zeroAuthorityReceipt :=
  ⟨rfl, rfl, rfl, rfl⟩

structure MatrixCell (BId HId EId QId Obs : Type) where
  branchId : BId
  hypothesisId : HId
  hypothesisStatus : HypothesisStatus
  predictedObservation : Obs
  cellImpact : CellImpact
  lineageStale : Bool
  contradictionWitnesses : List EId
  openQuestions : List QId
  authority : NonAuthorityReceipt

structure BranchVerdict (BId : Type) where
  branchId : BId
  evaluatedCount : Nat
  completeMatrix : Bool
  discriminatesSurvivingPair : Bool
  safeForAllSurviving : Bool
  lineageBlocked : Bool
  omissionBlocked : Bool
  destructiveAdmissible : Bool
  authority : NonAuthorityReceipt

def strongContradictionWitnesses {HId EId QId : Type}
    (strongLive : EId → Bool)
    (h : CompetingHypothesis HId EId QId) : List EId :=
  h.contradictionRefs.filter strongLive

def hypothesisLineageStale {HId EId QId : Type}
    (lineageInvalid : EId → Bool)
    (h : CompetingHypothesis HId EId QId) : Bool :=
  h.supportRefs.any lineageInvalid

def hypothesisStatusOf {HId EId QId : Type}
    (lineageInvalid strongLive : EId → Bool)
    (h : CompetingHypothesis HId EId QId) : HypothesisStatus :=
  if hypothesisLineageStale lineageInvalid h then
    .lineageInvalidated
  else if !(strongContradictionWitnesses strongLive h).isEmpty then
    .contradictedWithWitness
  else
    .surviving

def evaluateCell {BId HId EId QId Obs : Type}
    (lineageInvalid strongLive : EId → Bool)
    (b : BoundedBranchProposal BId HId EId Obs)
    (h : CompetingHypothesis HId EId QId) : MatrixCell BId HId EId QId Obs :=
  let hStale := hypothesisLineageStale lineageInvalid h
  let bStale := b.evidenceRefs.any lineageInvalid
  { branchId := b.id,
    hypothesisId := h.id,
    hypothesisStatus := hypothesisStatusOf lineageInvalid strongLive h,
    predictedObservation := b.predict h.id,
    cellImpact := b.impact h.id,
    lineageStale := hStale || bStale,
    contradictionWitnesses := strongContradictionWitnesses strongLive h,
    openQuestions := h.openQuestions,
    authority := zeroAuthorityReceipt }

def evaluateMatrix {BId HId EId QId Obs : Type}
    (lineageInvalid strongLive : EId → Bool)
    (branches : List (BoundedBranchProposal BId HId EId Obs))
    (hypotheses : List (CompetingHypothesis HId EId QId)) :
    List (MatrixCell BId HId EId QId Obs) :=
  branches.flatMap (fun b => hypotheses.map (evaluateCell lineageInvalid strongLive b))

def survivingHypotheses {HId EId QId : Type}
    (lineageInvalid strongLive : EId → Bool)
    (hypotheses : List (CompetingHypothesis HId EId QId)) :
    List (CompetingHypothesis HId EId QId) :=
  hypotheses.filter (fun h => hypothesisStatusOf lineageInvalid strongLive h == .surviving)

def branchDiscriminatesSurviving {BId HId EId QId Obs : Type}
    [DecidableEq HId] [DecidableEq Obs]
    (lineageInvalid strongLive : EId → Bool)
    (b : BoundedBranchProposal BId HId EId Obs)
    (hypotheses : List (CompetingHypothesis HId EId QId)) : Bool :=
  let surv := survivingHypotheses lineageInvalid strongLive hypotheses
  surv.any (fun h1 =>
    surv.any (fun h2 =>
      (h1.id != h2.id) && (b.predict h1.id != b.predict h2.id)))

def branchSafeForAllSurviving {BId HId EId QId Obs : Type}
    (lineageInvalid strongLive : EId → Bool)
    (b : BoundedBranchProposal BId HId EId Obs)
    (hypotheses : List (CompetingHypothesis HId EId QId)) : Bool :=
  (survivingHypotheses lineageInvalid strongLive hypotheses).all
    (fun h => b.impact h.id == .benignObservation)

def evaluateBranchVerdict {BId HId EId QId Obs : Type}
    [DecidableEq HId] [DecidableEq Obs]
    (lineageInvalid strongLive : EId → Bool)
    (claimsExhaustive : Bool)
    (b : BoundedBranchProposal BId HId EId Obs)
    (hypotheses : List (CompetingHypothesis HId EId QId)) : BranchVerdict BId :=
  let cells := hypotheses.map (evaluateCell lineageInvalid strongLive b)
  let complete := cells.length == hypotheses.length
  let lineageBlk :=
    b.evidenceRefs.any lineageInvalid ||
    hypotheses.any (hypothesisLineageStale lineageInvalid)
  let safe := branchSafeForAllSurviving lineageInvalid strongLive b hypotheses
  let disc := branchDiscriminatesSurviving lineageInvalid strongLive b hypotheses
  let omissionBlk := (b.branchKind == .destructiveRemediation) && !claimsExhaustive
  let destrAdmissible :=
    (b.branchKind == .destructiveRemediation) &&
    claimsExhaustive && complete && !lineageBlk && safe
  { branchId := b.id,
    evaluatedCount := cells.length,
    completeMatrix := complete,
    discriminatesSurvivingPair := disc,
    safeForAllSurviving := safe,
    lineageBlocked := lineageBlk,
    omissionBlocked := omissionBlk,
    destructiveAdmissible := destrAdmissible,
    authority := zeroAuthorityReceipt }

/-! ## Part 3: Core Theorems (Total Coverage, Heuristic Invariance, Non-Authority) -/

theorem evaluateMatrix_length {BId HId EId QId Obs : Type}
    (lineageInvalid strongLive : EId → Bool)
    (branches : List (BoundedBranchProposal BId HId EId Obs))
    (hypotheses : List (CompetingHypothesis HId EId QId)) :
    (evaluateMatrix lineageInvalid strongLive branches hypotheses).length =
      branches.length * hypotheses.length := by
  unfold evaluateMatrix
  induction branches with
  | nil =>
      simp
  | cons b bs ih =>
      simp only [List.flatMap_cons, List.length_append, List.length_map, List.length_cons, ih,
                 Nat.succ_mul, Nat.add_comm]

theorem evaluateMatrix_total_coverage {BId HId EId QId Obs : Type}
    (lineageInvalid strongLive : EId → Bool)
    (branches : List (BoundedBranchProposal BId HId EId Obs))
    (hypotheses : List (CompetingHypothesis HId EId QId))
    (b : BoundedBranchProposal BId HId EId Obs)
    (h : CompetingHypothesis HId EId QId)
    (hb : b ∈ branches) (hh : h ∈ hypotheses) :
    evaluateCell lineageInvalid strongLive b h ∈
      evaluateMatrix lineageInvalid strongLive branches hypotheses := by
  unfold evaluateMatrix
  rw [List.mem_flatMap]
  exact ⟨b, hb, List.mem_map_of_mem hh⟩

theorem all_hypotheses_preserved_for_every_branch {BId HId EId QId Obs : Type}
    (lineageInvalid strongLive : EId → Bool)
    (branches : List (BoundedBranchProposal BId HId EId Obs))
    (hypotheses : List (CompetingHypothesis HId EId QId))
    (b : BoundedBranchProposal BId HId EId Obs)
    (h : CompetingHypothesis HId EId QId)
    (hb : b ∈ branches) (hh : h ∈ hypotheses) :
    ∃ c ∈ evaluateMatrix lineageInvalid strongLive branches hypotheses,
      c.branchId = b.id ∧
      c.hypothesisId = h.id ∧
      c.openQuestions = h.openQuestions ∧
      NonAuthoritative c.authority := by
  refine ⟨evaluateCell lineageInvalid strongLive b h,
          evaluateMatrix_total_coverage lineageInvalid strongLive branches hypotheses b h hb hh,
          rfl, rfl, rfl, zeroAuthorityReceipt_nonAuthoritative⟩

def perturbHeuristics {HId EId QId : Type}
    (newMissing newFit : HId → Nat)
    (h : CompetingHypothesis HId EId QId) : CompetingHypothesis HId EId QId :=
  { h with missingClaimCount := newMissing h.id, modelFitScore := newFit h.id }

theorem missing_claim_and_model_fit_invariance_status {HId EId QId : Type}
    (lineageInvalid strongLive : EId → Bool)
    (newMissing newFit : HId → Nat)
    (h : CompetingHypothesis HId EId QId) :
    hypothesisStatusOf lineageInvalid strongLive (perturbHeuristics newMissing newFit h) =
      hypothesisStatusOf lineageInvalid strongLive h :=
  rfl

theorem survivingHypotheses_map_perturb {HId EId QId : Type}
    (lineageInvalid strongLive : EId → Bool)
    (newMissing newFit : HId → Nat)
    (hypotheses : List (CompetingHypothesis HId EId QId)) :
    survivingHypotheses lineageInvalid strongLive
      (hypotheses.map (perturbHeuristics newMissing newFit)) =
      (survivingHypotheses lineageInvalid strongLive hypotheses).map
        (perturbHeuristics newMissing newFit) := by
  unfold survivingHypotheses
  induction hypotheses with
  | nil => rfl
  | cons h hs ih =>
      simp only [List.map_cons, List.filter_cons,
                 missing_claim_and_model_fit_invariance_status]
      by_cases hc : (hypothesisStatusOf lineageInvalid strongLive h == .surviving) = true <;>
        simp [hc, ih]

theorem missing_claim_and_model_fit_invariance_safe {BId HId EId QId Obs : Type}
    (lineageInvalid strongLive : EId → Bool)
    (newMissing newFit : HId → Nat)
    (b : BoundedBranchProposal BId HId EId Obs)
    (hypotheses : List (CompetingHypothesis HId EId QId)) :
    branchSafeForAllSurviving lineageInvalid strongLive b
      (hypotheses.map (perturbHeuristics newMissing newFit)) =
      branchSafeForAllSurviving lineageInvalid strongLive b hypotheses := by
  unfold branchSafeForAllSurviving
  rw [survivingHypotheses_map_perturb, List.all_map]
  rfl

theorem missing_claim_and_model_fit_invariance_discriminates {BId HId EId QId Obs : Type}
    [DecidableEq HId] [DecidableEq Obs]
    (lineageInvalid strongLive : EId → Bool)
    (newMissing newFit : HId → Nat)
    (b : BoundedBranchProposal BId HId EId Obs)
    (hypotheses : List (CompetingHypothesis HId EId QId)) :
    branchDiscriminatesSurviving lineageInvalid strongLive b
      (hypotheses.map (perturbHeuristics newMissing newFit)) =
      branchDiscriminatesSurviving lineageInvalid strongLive b hypotheses := by
  unfold branchDiscriminatesSurviving
  rw [survivingHypotheses_map_perturb, List.any_map]
  congr 1
  funext h1
  simp only [Function.comp_apply, List.any_map]
  rfl

theorem missing_claim_and_model_fit_invariance_verdict {BId HId EId QId Obs : Type}
    [DecidableEq HId] [DecidableEq Obs]
    (lineageInvalid strongLive : EId → Bool)
    (claimsExhaustive : Bool)
    (newMissing newFit : HId → Nat)
    (b : BoundedBranchProposal BId HId EId Obs)
    (hypotheses : List (CompetingHypothesis HId EId QId)) :
    evaluateBranchVerdict lineageInvalid strongLive claimsExhaustive b
      (hypotheses.map (perturbHeuristics newMissing newFit)) =
      evaluateBranchVerdict lineageInvalid strongLive claimsExhaustive b hypotheses := by
  unfold evaluateBranchVerdict
  simp only [List.length_map, List.any_map,
             missing_claim_and_model_fit_invariance_safe,
             missing_claim_and_model_fit_invariance_discriminates]
  rfl

theorem destructive_admissible_iff_exhaustive_complete_clean_and_safe
    {BId HId EId QId Obs : Type} [DecidableEq HId] [DecidableEq Obs]
    (lineageInvalid strongLive : EId → Bool)
    (claimsExhaustive : Bool)
    (b : BoundedBranchProposal BId HId EId Obs)
    (hypotheses : List (CompetingHypothesis HId EId QId))
    (hDestr : b.branchKind = .destructiveRemediation) :
    let v := evaluateBranchVerdict lineageInvalid strongLive claimsExhaustive b hypotheses
    v.destructiveAdmissible = true ↔
      claimsExhaustive = true ∧
      v.completeMatrix = true ∧
      v.lineageBlocked = false ∧
      v.safeForAllSurviving = true := by
  intro v
  simp only [v, evaluateBranchVerdict, hDestr, beq_self_eq_true, Bool.true_and,
             Bool.and_eq_true, Bool.not_eq_true']
  exact ⟨fun ⟨⟨⟨h1, h2⟩, h3⟩, h4⟩ => ⟨h1, h2, h3, h4⟩,
         fun ⟨h1, h2, h3, h4⟩ => ⟨⟨⟨h1, h2⟩, h3⟩, h4⟩⟩

theorem omitted_alternatives_blocks_destructive_branch
    {BId HId EId QId Obs : Type} [DecidableEq HId] [DecidableEq Obs]
    (lineageInvalid strongLive : EId → Bool)
    (b : BoundedBranchProposal BId HId EId Obs)
    (hypotheses : List (CompetingHypothesis HId EId QId)) :
    (evaluateBranchVerdict lineageInvalid strongLive false b hypotheses).destructiveAdmissible = false := by
  simp [evaluateBranchVerdict]

theorem stale_lineage_blocks_destructive_branch
    {BId HId EId QId Obs : Type} [DecidableEq HId] [DecidableEq Obs]
    (lineageInvalid strongLive : EId → Bool)
    (claimsExhaustive : Bool)
    (b : BoundedBranchProposal BId HId EId Obs)
    (hypotheses : List (CompetingHypothesis HId EId QId))
    (hStale : (evaluateBranchVerdict lineageInvalid strongLive claimsExhaustive b hypotheses).lineageBlocked = true) :
    (evaluateBranchVerdict lineageInvalid strongLive claimsExhaustive b hypotheses).destructiveAdmissible = false := by
  simp only [evaluateBranchVerdict] at hStale ⊢
  rw [hStale]
  simp

theorem every_cell_non_authoritative {BId HId EId QId Obs : Type}
    (lineageInvalid strongLive : EId → Bool)
    (branches : List (BoundedBranchProposal BId HId EId Obs))
    (hypotheses : List (CompetingHypothesis HId EId QId))
    (c : MatrixCell BId HId EId QId Obs)
    (hc : c ∈ evaluateMatrix lineageInvalid strongLive branches hypotheses) :
    NonAuthoritative c.authority := by
  unfold evaluateMatrix at hc
  rw [List.mem_flatMap] at hc
  rcases hc with ⟨b, _, hcMap⟩
  rw [List.mem_map] at hcMap
  rcases hcMap with ⟨h, _, rfl⟩
  exact zeroAuthorityReceipt_nonAuthoritative

theorem every_branch_verdict_non_authoritative {BId HId EId QId Obs : Type}
    [DecidableEq HId] [DecidableEq Obs]
    (lineageInvalid strongLive : EId → Bool)
    (claimsExhaustive : Bool)
    (b : BoundedBranchProposal BId HId EId Obs)
    (hypotheses : List (CompetingHypothesis HId EId QId)) :
    NonAuthoritative
      (evaluateBranchVerdict lineageInvalid strongLive claimsExhaustive b hypotheses).authority :=
  zeroAuthorityReceipt_nonAuthoritative

/-! ## Part 4: Bounded POO Branch Admission Cap & Uniqueness -/

def allUniqueB {α : Type} [DecidableEq α] : List α → Bool
  | [] => true
  | x :: xs => !(xs.contains x) && allUniqueB xs

theorem allUniqueB_iff_nodup {α : Type} [DecidableEq α] (xs : List α) :
    allUniqueB xs = true ↔ xs.Nodup := by
  induction xs with
  | nil =>
      simp [allUniqueB]
  | cons x rest ih =>
      simp only [allUniqueB, Bool.and_eq_true, Bool.not_eq_true',
                 Bool.eq_false_iff, ne_eq, List.contains_iff_mem, List.nodup_cons, ih]

def admitBranchProposals {BId HId EId Obs : Type} [DecidableEq BId]
    (maxBranches : Nat)
    (branches : List (BoundedBranchProposal BId HId EId Obs)) : Bool :=
  decide (branches.length ≤ maxBranches) && allUniqueB (branches.map (·.id))

theorem bounded_branch_admission_enforces_cap {BId HId EId Obs : Type} [DecidableEq BId]
    (maxBranches : Nat)
    (branches : List (BoundedBranchProposal BId HId EId Obs)) :
    admitBranchProposals maxBranches branches = true ↔
      branches.length ≤ maxBranches ∧ (branches.map (·.id)).Nodup := by
  unfold admitBranchProposals
  rw [Bool.and_eq_true, decide_eq_true_eq, allUniqueB_iff_nodup]

end CompetingHypothesesBranchMatrixAndLineage
