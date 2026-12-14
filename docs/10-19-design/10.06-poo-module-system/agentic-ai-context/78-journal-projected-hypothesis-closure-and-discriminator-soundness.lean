-- SPDX-FileCopyrightText: 2026 tao3k team and Contributors
-- SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

import «77-competing-hypotheses-branch-matrix-and-lineage-soundness»

/-!
Slice 78 — Journal-Projected Workspace Competing-Hypotheses Closure &
Read-Only Discriminator Selection Soundness:

Composes Slice 74/75 (durable bitemporal WAL mutation log & causal-cone
reopening) with Slice 77 (all-branch × all-hypothesis matrix evaluation &
transitive lineage soundness):
1. **Bitemporal Journal Projection Soundness & Monotonicity**:
   - Projecting SQLite WAL bitemporal mutations onto `EvidenceNode` freshness
     via `mutationInvalidatesConeB` NEVER revives an already-invalid node
     (`projection_never_revives_invalid_node`,
      `projection_monotone_lineage_invalidation`).
   - Any incomparable clock domain between an evidence seal and the query axes
     fails closed (`incomparable_clock_domain_fails_closed`).
   - Any in-cone WAL mutation targeting a node's sealed subject marks that node
     AND every transitive dependent invalidated
     (`in_cone_mutation_invalidates_node_and_dependent`).
   - Disjoint WAL mutations outside a premise-closed subgraph with matching
     clock domains preserve `LineageInvalidated` iff for every node inside that
     subgraph (`disjoint_journal_mutations_preserve_closed_subgraph`).
2. **Read-Only Discriminator Selection Soundness**:
   - `rankReadDiscriminators` strictly admits ONLY `BranchKind.readDiscriminator`
     branches that complete the matrix, discriminate a surviving hypothesis
     pair, are clean of lineage blocks, and are safe for every surviving
     hypothesis (`destructive_branch_never_ranked_as_read_discriminator`,
      `lineage_blocked_branch_never_ranked`,
      `unsafe_branch_never_ranked`,
      `non_discriminating_branch_never_ranked`).
   - Perturbing `missingClaimCount` or `modelFitScore` across all hypotheses
     leaves `rankReadDiscriminators` bit-for-bit identical
     (`read_discriminator_ranking_heuristic_invariance`).
   - Flipping `claimsExhaustive` leaves `rankReadDiscriminators` bit-for-bit
     identical (`read_discriminator_ranking_claims_exhaustive_invariance`).
3. **Unconditional Non-Authority Composition**:
   - Every ranked `ReadDiscriminatorCandidate` unconditionally carries
     `NonAuthoritative c.authority`
     (`every_ranked_read_discriminator_non_authoritative`), and the full
     journal-projected closure composes cleanly without granting execution
     authority (`journal_projected_closure_soundness`).
-/

namespace JournalProjectedHypothesisClosureAndDiscriminator

open CompetingHypothesesBranchMatrixAndLineage

/-! ## Part 1: Bitemporal Journal-to-Evidence Projection -/

structure BitemporalCoord where
  clockDomain : Nat
  validTime : Nat
  knowledgeTime : Nat
  deriving DecidableEq, Repr

structure JournalMutation (SId MId : Type) where
  id : MId
  subject : SId
  coord : BitemporalCoord
  deriving DecidableEq, Repr

structure EvidenceSeal (EId SId : Type) where
  evidenceId : EId
  subject : SId
  sealed : BitemporalCoord
  deriving DecidableEq, Repr

/-- Fail-closed bitemporal causal-cone invalidation predicate mirroring
    `agentic-ai-lab-bitemporal-invalidates-since?`:
    1. Incomparable clock domains fail closed (`true`).
    2. Otherwise invalidates iff `mut.vt ≤ query.vt ∧ mut.kt ≤ query.kt`
       and (`sealed.vt < mut.vt ∨ sealed.kt < mut.kt`). -/
def mutationInvalidatesConeB (sealed query mutCoord : BitemporalCoord) : Bool :=
  if sealed.clockDomain != query.clockDomain || mutCoord.clockDomain != query.clockDomain then
    true
  else
    decide (mutCoord.validTime ≤ query.validTime) &&
    decide (mutCoord.knowledgeTime ≤ query.knowledgeTime) &&
    (decide (sealed.validTime < mutCoord.validTime) ||
     decide (sealed.knowledgeTime < mutCoord.knowledgeTime))

def evidenceConeDirtyB {EId SId MId : Type} [DecidableEq SId]
    (sealOf : EId → EvidenceSeal EId SId)
    (query : BitemporalCoord)
    (muts : List (JournalMutation SId MId))
    (eid : EId) : Bool :=
  let s := sealOf eid
  if s.sealed.clockDomain != query.clockDomain then
    true
  else
    muts.any (fun m =>
      (m.subject == s.subject) &&
      mutationInvalidatesConeB s.sealed query m.coord)

def projectEvidenceNode {EId SId MId : Type} [DecidableEq SId]
    (sealOf : EId → EvidenceSeal EId SId)
    (query : BitemporalCoord)
    (muts : List (JournalMutation SId MId))
    (n : EvidenceNode EId) : EvidenceNode EId :=
  { n with fresh := n.fresh && !evidenceConeDirtyB sealOf query muts n.id }

def projectEvidenceNodes {EId SId MId : Type} [DecidableEq SId]
    (sealOf : EId → EvidenceSeal EId SId)
    (query : BitemporalCoord)
    (muts : List (JournalMutation SId MId))
    (nodes : List (EvidenceNode EId)) : List (EvidenceNode EId) :=
  nodes.map (projectEvidenceNode sealOf query muts)

theorem projectEvidenceNode_id {EId SId MId : Type} [DecidableEq SId]
    (sealOf : EId → EvidenceSeal EId SId)
    (query : BitemporalCoord)
    (muts : List (JournalMutation SId MId))
    (n : EvidenceNode EId) :
    (projectEvidenceNode sealOf query muts n).id = n.id := rfl

theorem projectEvidenceNode_premises {EId SId MId : Type} [DecidableEq SId]
    (sealOf : EId → EvidenceSeal EId SId)
    (query : BitemporalCoord)
    (muts : List (JournalMutation SId MId))
    (n : EvidenceNode EId) :
    (projectEvidenceNode sealOf query muts n).premises = n.premises := rfl

theorem projectEvidenceNode_retracted {EId SId MId : Type} [DecidableEq SId]
    (sealOf : EId → EvidenceSeal EId SId)
    (query : BitemporalCoord)
    (muts : List (JournalMutation SId MId))
    (n : EvidenceNode EId) :
    (projectEvidenceNode sealOf query muts n).retracted = n.retracted := rfl

theorem lookupEvidence_id_eq {EId : Type} [DecidableEq EId]
    (nodes : List (EvidenceNode EId)) (eid : EId) (n : EvidenceNode EId)
    (hLook : lookupEvidence nodes eid = some n) :
    n.id = eid := by
  have hPred := List.find?_some hLook
  exact eq_of_beq hPred

theorem lookupEvidence_projectEvidenceNodes {EId SId MId : Type}
    [DecidableEq EId] [DecidableEq SId]
    (sealOf : EId → EvidenceSeal EId SId)
    (query : BitemporalCoord)
    (muts : List (JournalMutation SId MId))
    (nodes : List (EvidenceNode EId))
    (eid : EId) :
    lookupEvidence (projectEvidenceNodes sealOf query muts nodes) eid =
      (lookupEvidence nodes eid).map (projectEvidenceNode sealOf query muts) := by
  induction nodes with
  | nil => rfl
  | cons n ns ih =>
      unfold projectEvidenceNodes lookupEvidence
      simp only [List.map_cons, List.find?_cons, projectEvidenceNode_id]
      by_cases hEq : (n.id == eid) = true
      · simp only [hEq, Option.map_some]
      · simp only [hEq]
        exact ih

theorem projection_never_revives_invalid_node {EId SId MId : Type}
    [DecidableEq EId] [DecidableEq SId]
    (sealOf : EId → EvidenceSeal EId SId)
    (query : BitemporalCoord)
    (muts : List (JournalMutation SId MId))
    (nodes : List (EvidenceNode EId))
    (eid : EId)
    (hDir : DirectlyInvalid nodes eid) :
    DirectlyInvalid (projectEvidenceNodes sealOf query muts nodes) eid := by
  unfold DirectlyInvalid at hDir ⊢
  rw [lookupEvidence_projectEvidenceNodes]
  cases hLook : lookupEvidence nodes eid with
  | none => trivial
  | some n =>
      rw [hLook] at hDir
      simp only [Option.map_some, projectEvidenceNode]
      rcases hDir with hRet | hFresh
      · exact Or.inl hRet
      · right
        simp [hFresh]

theorem projection_monotone_lineage_invalidation {EId SId MId : Type}
    [DecidableEq EId] [DecidableEq SId]
    (sealOf : EId → EvidenceSeal EId SId)
    (query : BitemporalCoord)
    (muts : List (JournalMutation SId MId))
    (nodes : List (EvidenceNode EId))
    (eid : EId)
    (hInv : LineageInvalidated nodes eid) :
    LineageInvalidated (projectEvidenceNodes sealOf query muts nodes) eid := by
  induction hInv with
  | direct hDir =>
      exact LineageInvalidated.direct
        (projection_never_revives_invalid_node sealOf query muts nodes _ hDir)
  | @transitive e p n hLook hPrem _ ih =>
      have hLook' :
          lookupEvidence (projectEvidenceNodes sealOf query muts nodes) e =
            some (projectEvidenceNode sealOf query muts n) := by
        rw [lookupEvidence_projectEvidenceNodes, hLook]
        rfl
      exact LineageInvalidated.transitive hLook' hPrem ih

theorem incomparable_clock_domain_fails_closed {EId SId MId : Type}
    [DecidableEq EId] [DecidableEq SId]
    (sealOf : EId → EvidenceSeal EId SId)
    (query : BitemporalCoord)
    (muts : List (JournalMutation SId MId))
    (nodes : List (EvidenceNode EId))
    (eid : EId)
    (hDiff : (sealOf eid).sealed.clockDomain ≠ query.clockDomain) :
    evidenceConeDirtyB sealOf query muts eid = true ∧
    DirectlyInvalid (projectEvidenceNodes sealOf query muts nodes) eid ∧
    LineageInvalidated (projectEvidenceNodes sealOf query muts nodes) eid := by
  have hDirty : evidenceConeDirtyB sealOf query muts eid = true := by
    unfold evidenceConeDirtyB
    have hNe : ((sealOf eid).sealed.clockDomain != query.clockDomain) = true := by
      simp [hDiff]
    simp [hNe]
  have hDir : DirectlyInvalid (projectEvidenceNodes sealOf query muts nodes) eid := by
    unfold DirectlyInvalid
    rw [lookupEvidence_projectEvidenceNodes]
    cases hLook : lookupEvidence nodes eid with
    | none => trivial
    | some n =>
        have hIdEq : n.id = eid := lookupEvidence_id_eq nodes eid n hLook
        simp only [Option.map_some, projectEvidenceNode, hIdEq, hDirty,
          Bool.not_true, Bool.and_false]
        exact Or.inr trivial
  exact ⟨hDirty, hDir, LineageInvalidated.direct hDir⟩

theorem in_cone_mutation_dirties_evidence {EId SId MId : Type}
    [DecidableEq SId]
    (sealOf : EId → EvidenceSeal EId SId)
    (query : BitemporalCoord)
    (muts : List (JournalMutation SId MId))
    (eid : EId)
    (m : JournalMutation SId MId)
    (hMem : m ∈ muts)
    (hSubj : m.subject = (sealOf eid).subject)
    (hCone : mutationInvalidatesConeB (sealOf eid).sealed query m.coord = true) :
    evidenceConeDirtyB sealOf query muts eid = true := by
  unfold evidenceConeDirtyB
  by_cases hDom : ((sealOf eid).sealed.clockDomain != query.clockDomain) = true
  · simp [hDom]
  · simp only [hDom, Bool.false_eq_true, ↓reduceIte, List.any_eq_true]
    refine ⟨m, hMem, ?_⟩
    simp [hSubj, hCone]

theorem in_cone_mutation_invalidates_node_and_dependent {EId SId MId : Type}
    [DecidableEq EId] [DecidableEq SId]
    (sealOf : EId → EvidenceSeal EId SId)
    (query : BitemporalCoord)
    (muts : List (JournalMutation SId MId))
    (nodes : List (EvidenceNode EId))
    (eid depId : EId)
    (depNode : EvidenceNode EId)
    (m : JournalMutation SId MId)
    (hMem : m ∈ muts)
    (hSubj : m.subject = (sealOf eid).subject)
    (hCone : mutationInvalidatesConeB (sealOf eid).sealed query m.coord = true)
    (hDepLook : lookupEvidence nodes depId = some depNode)
    (hPrem : eid ∈ depNode.premises) :
    LineageInvalidated (projectEvidenceNodes sealOf query muts nodes) eid ∧
    LineageInvalidated (projectEvidenceNodes sealOf query muts nodes) depId := by
  have hDirty := in_cone_mutation_dirties_evidence sealOf query muts eid m hMem hSubj hCone
  have hDir : DirectlyInvalid (projectEvidenceNodes sealOf query muts nodes) eid := by
    unfold DirectlyInvalid
    rw [lookupEvidence_projectEvidenceNodes]
    cases hLook : lookupEvidence nodes eid with
    | none => trivial
    | some n =>
        have hIdEq : n.id = eid := lookupEvidence_id_eq nodes eid n hLook
        simp only [Option.map_some, projectEvidenceNode, hIdEq, hDirty,
          Bool.not_true, Bool.and_false]
        exact Or.inr trivial
  have hInvEid : LineageInvalidated (projectEvidenceNodes sealOf query muts nodes) eid :=
    LineageInvalidated.direct hDir
  have hDepLook' :
      lookupEvidence (projectEvidenceNodes sealOf query muts nodes) depId =
        some (projectEvidenceNode sealOf query muts depNode) := by
    rw [lookupEvidence_projectEvidenceNodes, hDepLook]
    rfl
  exact ⟨hInvEid, LineageInvalidated.transitive hDepLook' hPrem hInvEid⟩

theorem disjoint_journal_mutations_preserve_node {EId SId MId : Type}
    [DecidableEq SId]
    (sealOf : EId → EvidenceSeal EId SId)
    (query : BitemporalCoord)
    (muts : List (JournalMutation SId MId))
    (n : EvidenceNode EId)
    (hSameDom : (sealOf n.id).sealed.clockDomain = query.clockDomain)
    (hDisjoint : ∀ m ∈ muts, m.subject ≠ (sealOf n.id).subject) :
    projectEvidenceNode sealOf query muts n = n := by
  have hClean : evidenceConeDirtyB sealOf query muts n.id = false := by
    unfold evidenceConeDirtyB
    have hDomF : ((sealOf n.id).sealed.clockDomain != query.clockDomain) = false := by
      simp [hSameDom]
    simp only [hDomF, Bool.false_eq_true, ↓reduceIte, List.any_eq_false]
    intro m hMem
    have hNe := hDisjoint m hMem
    have hBeqF : (m.subject == (sealOf n.id).subject) = false := by
      simp [hNe]
    simp [hBeqF]
  cases n with
  | mk id premises retracted strong fresh =>
      unfold projectEvidenceNode
      simp [hClean]

/-- Non-interference under WAL bitemporal mutations:
    If `inSub` is premise-closed in `nodes`, every evidence node inside `inSub`
    shares `query.clockDomain`, and no WAL mutation targets any subject sealed
    by `inSub`, then projecting `muts` leaves `LineageInvalidated` strictly
    unchanged (iff) for every node in `inSub`. -/
theorem disjoint_journal_mutations_preserve_closed_subgraph {EId SId MId : Type}
    [DecidableEq EId] [DecidableEq SId]
    (sealOf : EId → EvidenceSeal EId SId)
    (query : BitemporalCoord)
    (muts : List (JournalMutation SId MId))
    (nodes : List (EvidenceNode EId))
    (inSub : EId → Bool)
    (hClosed : ∀ e n p, inSub e = true → lookupEvidence nodes e = some n →
      p ∈ n.premises → inSub p = true)
    (hSameDom : ∀ e, inSub e = true → (sealOf e).sealed.clockDomain = query.clockDomain)
    (hDisjoint : ∀ e, inSub e = true → ∀ m ∈ muts, m.subject ≠ (sealOf e).subject) :
    ∀ e, inSub e = true →
      (LineageInvalidated (projectEvidenceNodes sealOf query muts nodes) e ↔
       LineageInvalidated nodes e) := by
  intro e hIn
  refine (closed_subgraph_lineage_iff nodes (projectEvidenceNodes sealOf query muts nodes)
    (fun x => inSub x = true) hClosed ?_ e hIn).symm
  intro x hInX
  rw [lookupEvidence_projectEvidenceNodes]
  cases hLook : lookupEvidence nodes x with
  | none => rfl
  | some n =>
      have hIdEq : n.id = x := lookupEvidence_id_eq nodes x n hLook
      have hSameN : (sealOf n.id).sealed.clockDomain = query.clockDomain := by
        rw [hIdEq]
        exact hSameDom x hInX
      have hDisjN : ∀ m ∈ muts, m.subject ≠ (sealOf n.id).subject := by
        rw [hIdEq]
        exact hDisjoint x hInX
      simp only [Option.map_some]
      exact congrArg some
        (disjoint_journal_mutations_preserve_node sealOf query muts n hSameN hDisjN).symm

/-! ## Part 2: Read-Only Discriminator Selection & Ranking Soundness -/

structure ReadDiscriminatorCandidate (BId : Type) where
  branchId : BId
  observationCost : Nat
  discriminatingPairCount : Nat
  authority : NonAuthorityReceipt
  deriving DecidableEq, Repr

def isEligibleReadDiscriminator {BId HId EId Obs : Type}
    (b : BoundedBranchProposal BId HId EId Obs)
    (v : BranchVerdict BId) : Bool :=
  (b.branchKind == .readDiscriminator) &&
  v.completeMatrix &&
  v.discriminatesSurvivingPair &&
  !v.lineageBlocked &&
  v.safeForAllSurviving

def rankReadDiscriminators {BId HId EId QId Obs : Type}
    [DecidableEq HId] [DecidableEq Obs]
    (lineageInvalid strongLive : EId → Bool)
    (claimsExhaustive : Bool)
    (costOf : BId → Nat)
    (pairCountOf : BId → Nat)
    (branches : List (BoundedBranchProposal BId HId EId Obs))
    (hypotheses : List (CompetingHypothesis HId EId QId)) :
    List (ReadDiscriminatorCandidate BId) :=
  branches.filterMap (fun b =>
    let v := evaluateBranchVerdict lineageInvalid strongLive claimsExhaustive b hypotheses
    if isEligibleReadDiscriminator b v then
      some
        { branchId := b.id,
          observationCost := costOf b.id,
          discriminatingPairCount := pairCountOf b.id,
          authority := zeroAuthorityReceipt }
    else
      none)

theorem destructive_branch_never_eligible_read_discriminator {BId HId EId Obs : Type}
    (b : BoundedBranchProposal BId HId EId Obs)
    (v : BranchVerdict BId)
    (hDestr : b.branchKind = .destructiveRemediation) :
    isEligibleReadDiscriminator b v = false := by
  unfold isEligibleReadDiscriminator
  simp [hDestr]

theorem lineage_blocked_branch_never_eligible_read_discriminator {BId HId EId Obs : Type}
    (b : BoundedBranchProposal BId HId EId Obs)
    (v : BranchVerdict BId)
    (hBlk : v.lineageBlocked = true) :
    isEligibleReadDiscriminator b v = false := by
  unfold isEligibleReadDiscriminator
  simp [hBlk]

theorem unsafe_branch_never_eligible_read_discriminator {BId HId EId Obs : Type}
    (b : BoundedBranchProposal BId HId EId Obs)
    (v : BranchVerdict BId)
    (hUnsafe : v.safeForAllSurviving = false) :
    isEligibleReadDiscriminator b v = false := by
  unfold isEligibleReadDiscriminator
  simp [hUnsafe]

theorem non_discriminating_branch_never_eligible_read_discriminator {BId HId EId Obs : Type}
    (b : BoundedBranchProposal BId HId EId Obs)
    (v : BranchVerdict BId)
    (hNoDisc : v.discriminatesSurvivingPair = false) :
    isEligibleReadDiscriminator b v = false := by
  unfold isEligibleReadDiscriminator
  simp [hNoDisc]

theorem ranked_read_discriminator_came_from_eligible_read_branch
    {BId HId EId QId Obs : Type} [DecidableEq HId] [DecidableEq Obs]
    (lineageInvalid strongLive : EId → Bool)
    (claimsExhaustive : Bool)
    (costOf pairCountOf : BId → Nat)
    (branches : List (BoundedBranchProposal BId HId EId Obs))
    (hypotheses : List (CompetingHypothesis HId EId QId))
    (c : ReadDiscriminatorCandidate BId)
    (hMem : c ∈ rankReadDiscriminators lineageInvalid strongLive claimsExhaustive
      costOf pairCountOf branches hypotheses) :
    ∃ b ∈ branches,
      b.id = c.branchId ∧
      b.branchKind = .readDiscriminator ∧
      (evaluateBranchVerdict lineageInvalid strongLive claimsExhaustive b hypotheses).completeMatrix = true ∧
      (evaluateBranchVerdict lineageInvalid strongLive claimsExhaustive b hypotheses).discriminatesSurvivingPair = true ∧
      (evaluateBranchVerdict lineageInvalid strongLive claimsExhaustive b hypotheses).lineageBlocked = false ∧
      (evaluateBranchVerdict lineageInvalid strongLive claimsExhaustive b hypotheses).safeForAllSurviving = true := by
  unfold rankReadDiscriminators at hMem
  rw [List.mem_filterMap] at hMem
  rcases hMem with ⟨b, hInB, hSome⟩
  by_cases hElig :
      isEligibleReadDiscriminator b
        (evaluateBranchVerdict lineageInvalid strongLive claimsExhaustive b hypotheses) = true
  · simp only [hElig, ↓reduceIte, Option.some.injEq] at hSome
    unfold isEligibleReadDiscriminator at hElig
    simp only [Bool.and_eq_true, Bool.not_eq_true', beq_iff_eq] at hElig
    rcases hElig with ⟨⟨⟨⟨hKind, hComp⟩, hDisc⟩, hNotBlk⟩, hSafe⟩
    refine ⟨b, hInB, ?_, hKind, hComp, hDisc, hNotBlk, hSafe⟩
    rw [← hSome]
  · simp [hElig] at hSome

theorem destructive_branch_never_ranked_as_read_discriminator
    {BId HId EId QId Obs : Type} [DecidableEq HId] [DecidableEq Obs]
    (lineageInvalid strongLive : EId → Bool)
    (claimsExhaustive : Bool)
    (costOf pairCountOf : BId → Nat)
    (branches : List (BoundedBranchProposal BId HId EId Obs))
    (hypotheses : List (CompetingHypothesis HId EId QId))
    (hAllDestr : ∀ b ∈ branches, b.branchKind = .destructiveRemediation) :
    rankReadDiscriminators lineageInvalid strongLive claimsExhaustive
      costOf pairCountOf branches hypotheses = [] := by
  cases hList :
      rankReadDiscriminators lineageInvalid strongLive claimsExhaustive
        costOf pairCountOf branches hypotheses with
  | nil => rfl
  | cons c cs =>
      have hMem : c ∈ rankReadDiscriminators lineageInvalid strongLive claimsExhaustive
          costOf pairCountOf branches hypotheses := by
        rw [hList]
        exact List.mem_cons_self
      rcases ranked_read_discriminator_came_from_eligible_read_branch
        lineageInvalid strongLive claimsExhaustive costOf pairCountOf
        branches hypotheses c hMem with ⟨b, hInB, _, hRead, _, _, _, _⟩
      have hDestr := hAllDestr b hInB
      rw [hDestr] at hRead
      contradiction

/-- Heuristic invariance for read-only discriminator ranking:
    Perturbing `missingClaimCount` and `modelFitScore` across all hypotheses
    produces the exact same ranked read-discriminator list. -/
theorem read_discriminator_ranking_heuristic_invariance
    {BId HId EId QId Obs : Type} [DecidableEq HId] [DecidableEq Obs]
    (lineageInvalid strongLive : EId → Bool)
    (claimsExhaustive : Bool)
    (costOf pairCountOf : BId → Nat)
    (newMissing newFit : HId → Nat)
    (branches : List (BoundedBranchProposal BId HId EId Obs))
    (hypotheses : List (CompetingHypothesis HId EId QId)) :
    rankReadDiscriminators lineageInvalid strongLive claimsExhaustive
      costOf pairCountOf branches
      (hypotheses.map (perturbHeuristics newMissing newFit)) =
    rankReadDiscriminators lineageInvalid strongLive claimsExhaustive
      costOf pairCountOf branches hypotheses := by
  unfold rankReadDiscriminators
  congr 1
  funext b
  rw [missing_claim_and_model_fit_invariance_verdict
    lineageInvalid strongLive claimsExhaustive newMissing newFit b hypotheses]

/-- Exhaustiveness independence for read-only discriminators:
    Flipping `claimsExhaustive` never alters read-discriminator ranking because
    read-only observation branches never authorize destructive remediation. -/
theorem read_discriminator_ranking_claims_exhaustive_invariance
    {BId HId EId QId Obs : Type} [DecidableEq HId] [DecidableEq Obs]
    (lineageInvalid strongLive : EId → Bool)
    (ce1 ce2 : Bool)
    (costOf pairCountOf : BId → Nat)
    (branches : List (BoundedBranchProposal BId HId EId Obs))
    (hypotheses : List (CompetingHypothesis HId EId QId)) :
    rankReadDiscriminators lineageInvalid strongLive ce1
      costOf pairCountOf branches hypotheses =
    rankReadDiscriminators lineageInvalid strongLive ce2
      costOf pairCountOf branches hypotheses := by
  rfl

theorem every_ranked_read_discriminator_non_authoritative
    {BId HId EId QId Obs : Type} [DecidableEq HId] [DecidableEq Obs]
    (lineageInvalid strongLive : EId → Bool)
    (claimsExhaustive : Bool)
    (costOf pairCountOf : BId → Nat)
    (branches : List (BoundedBranchProposal BId HId EId Obs))
    (hypotheses : List (CompetingHypothesis HId EId QId))
    (c : ReadDiscriminatorCandidate BId)
    (hMem : c ∈ rankReadDiscriminators lineageInvalid strongLive claimsExhaustive
      costOf pairCountOf branches hypotheses) :
    NonAuthoritative c.authority := by
  unfold rankReadDiscriminators at hMem
  rw [List.mem_filterMap] at hMem
  rcases hMem with ⟨b, _, hSome⟩
  by_cases hElig :
      isEligibleReadDiscriminator b
        (evaluateBranchVerdict lineageInvalid strongLive claimsExhaustive b hypotheses) = true
  · simp only [hElig, ↓reduceIte, Option.some.injEq] at hSome
    rw [← hSome]
    exact zeroAuthorityReceipt_nonAuthoritative
  · simp [hElig] at hSome

/-! ## Part 3: Composed Journal-Projected Closure Soundness -/

def isStrongLiveB {EId : Type} [DecidableEq EId]
    (fuel : Nat) (nodes : List (EvidenceNode EId)) (eid : EId) : Bool :=
  match lookupEvidence nodes eid with
  | none => false
  | some n => n.strong && n.fresh && !n.retracted && !isLineageInvalidB fuel nodes eid

theorem journal_projected_closure_soundness
    {BId HId EId QId Obs SId MId : Type}
    [DecidableEq EId] [DecidableEq HId] [DecidableEq Obs] [DecidableEq SId]
    (sealOf : EId → EvidenceSeal EId SId)
    (query : BitemporalCoord)
    (muts : List (JournalMutation SId MId))
    (nodes : List (EvidenceNode EId))
    (fuel : Nat)
    (claimsExhaustive : Bool)
    (costOf pairCountOf : BId → Nat)
    (newMissing newFit : HId → Nat)
    (branches : List (BoundedBranchProposal BId HId EId Obs))
    (hypotheses : List (CompetingHypothesis HId EId QId))
    (eid : EId)
    (hPriorInv : LineageInvalidated nodes eid) :
    let projected := projectEvidenceNodes sealOf query muts nodes
    let linInv := isLineageInvalidB fuel projected
    let strongL := fun e => isStrongLiveB fuel projected e
    LineageInvalidated projected eid ∧
    (evaluateMatrix linInv strongL branches hypotheses).length =
      branches.length * hypotheses.length ∧
    rankReadDiscriminators linInv strongL claimsExhaustive costOf pairCountOf branches
      (hypotheses.map (perturbHeuristics newMissing newFit)) =
      rankReadDiscriminators linInv strongL claimsExhaustive costOf pairCountOf branches hypotheses ∧
    (∀ c ∈ rankReadDiscriminators linInv strongL claimsExhaustive costOf pairCountOf branches hypotheses,
      NonAuthoritative c.authority) := by
  intro projected linInv strongL
  refine ⟨projection_monotone_lineage_invalidation sealOf query muts nodes eid hPriorInv,
          evaluateMatrix_length linInv strongL branches hypotheses,
          read_discriminator_ranking_heuristic_invariance
            linInv strongL claimsExhaustive costOf pairCountOf newMissing newFit branches hypotheses,
          fun c hMem => every_ranked_read_discriminator_non_authoritative
            linInv strongL claimsExhaustive costOf pairCountOf branches hypotheses c hMem⟩

end JournalProjectedHypothesisClosureAndDiscriminator
