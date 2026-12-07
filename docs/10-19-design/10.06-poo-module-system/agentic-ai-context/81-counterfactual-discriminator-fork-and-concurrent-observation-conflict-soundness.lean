-- SPDX-FileCopyrightText: 2026 tao3k team and Contributors
-- SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

import «75-transitive-bitemporal-cascade-and-counterfactual-fork-soundness»
import «80-discriminator-observation-ingestion-reseal-and-convergence-soundness»

/-!
Slice 81 — Counterfactual Read-Discriminator What-If Fork Simulation &
Multi-Investigator Concurrent Observation / Evidence Re-Seal Conflict Governance
(`CounterfactualDiscriminatorForkAndConcurrentObservationConflict`).

Formally proves the Stage 22 invariants composing Slice 75 (counterfactual
`temporal-fork` WAL immutability), Slice 77 (competing-hypotheses matrix &
heuristic invariance), Slice 78 (bitemporal WAL projection), Slice 79 (Two-Zone
KV-Prefix-Stable TurnPacket), and Slice 80 (observation ingestion & monotone
evidence re-seal):

1. **Counterfactual Read-Discriminator Fork Isolation & WAL Immutability**:
   - Simulating predicted outcomes of a `.destructiveRemediation` branch is
     rejected fail-closed (`destructive_branch_fork_rejected`).
   - Every counterfactual read-discriminator outcome projection runs strictly in
     `ReplayScope.hypothetical forkName`, NEVER mutates SQLite WAL
     (`walMutated = false`, `baseWalSnapshot = snap`), preserves Zone-1
     KV-Prefix bit-for-bit (`counterfactual_fork_zone1_zero_drift`), preserves
     all competing hypotheses 1-to-1 without collapse
     (`counterfactual_fork_preserves_all_competing_hypotheses`), is bit-for-bit
     invariant to `missingClaimCount` / `modelFitScore`
     (`counterfactual_fork_heuristic_invariance`), and carries unconditional
     zero execution authority (`counterfactual_fork_unconditional_non_authority`).
2. **Minimax Discriminating Power Guarantee**:
   - If a `.readDiscriminator` branch distinguishes two surviving hypotheses
     `h1, h2` (`b.predict h1.id ≠ b.predict h2.id`), then for EVERY possible
     simulated outcome `v`, at least one of `{h1, h2}` disagrees with `v` and
     transitions to `.contradictedWithWitness` under strong observed-fact
     witnessing (`strict_discriminator_reduces_surviving_in_every_outcome`),
     while all consistent competing hypotheses remain preserved unchanged.
3. **Multi-Investigator Concurrent Observation Conflict Governance (Fail-Closed)**:
   - Conflicting concurrent observations on the same
     `(branchId, clockDomain, validTime)` with disagreeing `observedValue` are
     detected symmetrically (`observationConflictB_symm`,
     `observationConflictB_irrefl`) and quarantined fail-closed so NEITHER
     silently overwrites the other or collapses competing hypotheses
     (`conflicting_observations_never_silently_collapsed`).
4. **Commutative Pointwise-Max Merging of Compatible Monotone Evidence Re-Seals**:
   - Compatible concurrent re-seals on the same `(evidenceId, subject, clockDomain)`
     merge commutatively via pointwise `(max validTime, max knowledgeTime)`
     (`mergeCompatibleReseals_comm`), dominate both inputs
     (`mergeCompatibleReseals_dominates_both`), preserve `resealValidB`
     monotonicity (`merged_reseal_preserves_monotonicity_validity`), and reject
     subject or clock-domain mismatches fail-closed
     (`mergeCompatibleReseals_rejects_subject_mismatch`,
      `mergeCompatibleReseals_rejects_clock_domain_mismatch`).
-/

namespace CounterfactualDiscriminatorForkAndConcurrentObservationConflict

open TransitiveBitemporalCascadeAndCounterfactualFork
open ConsumerLocalImportedAttestationAndTurnPacket
open CompetingHypothesesBranchMatrixAndLineage
open JournalProjectedHypothesisClosureAndDiscriminator
open TwoZoneHypothesisTurnPacketAndL3Escalation
open DiscriminatorObservationIngestionResealAndConvergence

/-! ## Part 1: Counterfactual Read-Discriminator Fork Isolation & WAL Purity -/

/-- Decidable gate: only `.readDiscriminator` branches are admissible for
    counterfactual what-if outcome simulation. -/
def counterfactualForkAdmissibleB {BId HId EId Obs : Type}
    (b : BoundedBranchProposal BId HId EId Obs) : Bool :=
  b.branchKind == BranchKind.readDiscriminator

/-- Pure hypothetical observation synthesized inside a counterfactual fork
    for a candidate outcome `v` of a `.readDiscriminator` branch. -/
def hypotheticalOutcomeObservation {OId BId HId EId Obs : Type}
    (obsId : OId)
    (b : BoundedBranchProposal BId HId EId Obs)
    (evidenceId : EId)
    (v : Obs)
    (query : BitemporalCoord) : DiscriminatorObservation OId BId EId Obs :=
  { observationId := obsId
    branchId := b.id
    branchKind := b.branchKind
    evidenceId := evidenceId
    observedValue := v
    proposerRole := .observedFact
    coord := query
    requestedStrongWitness := true }

/-- Count of hypotheses achieving a given `HypothesisStatus` under the
    journal-projected lineage/witness closure. -/
def countHypothesesWithStatus {HId EId QId : Type}
    (lineageInvalid strongLive : EId → Bool)
    (target : HypothesisStatus)
    (hypotheses : List (CompetingHypothesis HId EId QId)) : Nat :=
  (hypotheses.filter (fun h => hypothesisStatusOf lineageInvalid strongLive h == target)).length

theorem countHypothesesWithStatus_perturbHeuristics {HId EId QId : Type}
    (lineageInvalid strongLive : EId → Bool)
    (target : HypothesisStatus)
    (newMissing newFit : HId → Nat)
    (hypotheses : List (CompetingHypothesis HId EId QId)) :
    countHypothesesWithStatus lineageInvalid strongLive target
      (hypotheses.map (perturbHeuristics newMissing newFit)) =
    countHypothesesWithStatus lineageInvalid strongLive target hypotheses := by
  unfold countHypothesesWithStatus
  induction hypotheses with
  | nil => rfl
  | cons h hs ih =>
      simp only [List.map_cons, List.filter_cons]
      have hStat : hypothesisStatusOf lineageInvalid strongLive (perturbHeuristics newMissing newFit h) =
          hypothesisStatusOf lineageInvalid strongLive h := by
        rfl
      rw [hStat]
      by_cases hMatch : (hypothesisStatusOf lineageInvalid strongLive h == target) = true
      · simp [hMatch, ih]
      · simp [hMatch, ih]

/-- Bounded result of simulating one predicted outcome `v` inside an isolated
    counterfactual fork. -/
structure CounterfactualOutcomeProjection (HId EId QId BId Obs : Type) where
  branchId : BId
  simulatedOutcome : Obs
  scope : ReplayScope
  walMutated : Bool
  baseWalSnapshot : WorkspaceTemporalSnapshot
  previewPacket : TwoZoneHypothesisTurnPacket HId EId QId BId
  survivingCount : Nat
  contradictedCount : Nat
  authority : NonAuthorityReceipt
  actionAuthorized : Bool

/-- Simulate a single candidate outcome `v` of branch `b` without mutating
    `baseWalSnapshot`. -/
def simulateCounterfactualOutcome
    {BId HId EId QId OId Obs SId MId : Type}
    [DecidableEq BId] [DecidableEq EId] [DecidableEq HId] [DecidableEq Obs] [DecidableEq SId]
    (basePacket : TwoZoneTurnPacket)
    (renderZone2 : List (Zone2HypothesisCard HId EId QId) →
      List (ReadDiscriminatorCandidate BId) → String)
    (baseWalSnapshot : WorkspaceTemporalSnapshot)
    (forkName : String)
    (sealOf : EId → EvidenceSeal EId SId)
    (query : BitemporalCoord)
    (muts : List (JournalMutation SId MId))
    (nodes : List (EvidenceNode EId))
    (fuel : Nat)
    (claimsExhaustive : Bool)
    (costOf pairCountOf : BId → Nat)
    (drillDownIds : List HId)
    (branches : List (BoundedBranchProposal BId HId EId Obs))
    (hypotheses : List (CompetingHypothesis HId EId QId))
    (targetBranch : BoundedBranchProposal BId HId EId Obs)
    (hypObsId : OId)
    (hypEvidenceId : EId)
    (outcome : Obs) : CounterfactualOutcomeProjection HId EId QId BId Obs :=
  let obs := hypotheticalOutcomeObservation hypObsId targetBranch hypEvidenceId outcome query
  let nextNodes := observationEvidenceNode obs :: nodes
  let nextHyps := reconcileHypothesesWithObservation targetBranch obs hypotheses
  let projected := projectEvidenceNodes sealOf query muts nextNodes
  let linInv := isLineageInvalidB fuel projected
  let strongL := fun e => isStrongLiveB fuel projected e
  let preview := buildTwoZoneHypothesisTurnPacket basePacket renderZone2 sealOf query muts
    nextNodes fuel claimsExhaustive costOf pairCountOf drillDownIds branches nextHyps
  { branchId := targetBranch.id
    simulatedOutcome := outcome
    scope := ReplayScope.hypothetical forkName
    walMutated := false
    baseWalSnapshot := baseWalSnapshot
    previewPacket := preview
    survivingCount := countHypothesesWithStatus linInv strongL .surviving nextHyps
    contradictedCount := countHypothesesWithStatus linInv strongL .contradictedWithWitness nextHyps
    authority := preview.authority
    actionAuthorized := false }

/-- Fail-closed counterfactual fork over a list of candidate outcomes for
    `targetBranch`: returns `none` if `targetBranch` is not `.readDiscriminator`. -/
def simulateCounterfactualFork
    {BId HId EId QId OId Obs SId MId : Type}
    [DecidableEq BId] [DecidableEq EId] [DecidableEq HId] [DecidableEq Obs] [DecidableEq SId]
    (basePacket : TwoZoneTurnPacket)
    (renderZone2 : List (Zone2HypothesisCard HId EId QId) →
      List (ReadDiscriminatorCandidate BId) → String)
    (baseWalSnapshot : WorkspaceTemporalSnapshot)
    (forkName : String)
    (sealOf : EId → EvidenceSeal EId SId)
    (query : BitemporalCoord)
    (muts : List (JournalMutation SId MId))
    (nodes : List (EvidenceNode EId))
    (fuel : Nat)
    (claimsExhaustive : Bool)
    (costOf pairCountOf : BId → Nat)
    (drillDownIds : List HId)
    (branches : List (BoundedBranchProposal BId HId EId Obs))
    (hypotheses : List (CompetingHypothesis HId EId QId))
    (targetBranch : BoundedBranchProposal BId HId EId Obs)
    (hypObsIdOf : Obs → OId)
    (hypEvidenceIdOf : Obs → EId)
    (outcomes : List Obs) :
    Option (List (CounterfactualOutcomeProjection HId EId QId BId Obs)) :=
  if counterfactualForkAdmissibleB targetBranch then
    some (outcomes.map (fun v =>
      simulateCounterfactualOutcome basePacket renderZone2 baseWalSnapshot forkName
        sealOf query muts nodes fuel claimsExhaustive costOf pairCountOf drillDownIds
        branches hypotheses targetBranch (hypObsIdOf v) (hypEvidenceIdOf v) v))
  else
    none

theorem destructive_branch_fork_rejected
    {BId HId EId QId OId Obs SId MId : Type}
    [DecidableEq BId] [DecidableEq EId] [DecidableEq HId] [DecidableEq Obs] [DecidableEq SId]
    (basePacket : TwoZoneTurnPacket)
    (renderZone2 : List (Zone2HypothesisCard HId EId QId) →
      List (ReadDiscriminatorCandidate BId) → String)
    (baseWalSnapshot : WorkspaceTemporalSnapshot)
    (forkName : String)
    (sealOf : EId → EvidenceSeal EId SId)
    (query : BitemporalCoord)
    (muts : List (JournalMutation SId MId))
    (nodes : List (EvidenceNode EId))
    (fuel : Nat)
    (claimsExhaustive : Bool)
    (costOf pairCountOf : BId → Nat)
    (drillDownIds : List HId)
    (branches : List (BoundedBranchProposal BId HId EId Obs))
    (hypotheses : List (CompetingHypothesis HId EId QId))
    (targetBranch : BoundedBranchProposal BId HId EId Obs)
    (hypObsIdOf : Obs → OId)
    (hypEvidenceIdOf : Obs → EId)
    (outcomes : List Obs)
    (hDest : targetBranch.branchKind = .destructiveRemediation) :
    simulateCounterfactualFork basePacket renderZone2 baseWalSnapshot forkName sealOf
      query muts nodes fuel claimsExhaustive costOf pairCountOf drillDownIds branches
      hypotheses targetBranch hypObsIdOf hypEvidenceIdOf outcomes = none := by
  simp [simulateCounterfactualFork, counterfactualForkAdmissibleB, hDest]

theorem counterfactual_outcome_never_mutates_wal
    {BId HId EId QId OId Obs SId MId : Type}
    [DecidableEq BId] [DecidableEq EId] [DecidableEq HId] [DecidableEq Obs] [DecidableEq SId]
    (basePacket : TwoZoneTurnPacket)
    (renderZone2 : List (Zone2HypothesisCard HId EId QId) →
      List (ReadDiscriminatorCandidate BId) → String)
    (baseWalSnapshot : WorkspaceTemporalSnapshot)
    (forkName : String)
    (sealOf : EId → EvidenceSeal EId SId)
    (query : BitemporalCoord)
    (muts : List (JournalMutation SId MId))
    (nodes : List (EvidenceNode EId))
    (fuel : Nat)
    (claimsExhaustive : Bool)
    (costOf pairCountOf : BId → Nat)
    (drillDownIds : List HId)
    (branches : List (BoundedBranchProposal BId HId EId Obs))
    (hypotheses : List (CompetingHypothesis HId EId QId))
    (targetBranch : BoundedBranchProposal BId HId EId Obs)
    (hypObsId : OId)
    (hypEvidenceId : EId)
    (outcome : Obs) :
    let proj := simulateCounterfactualOutcome basePacket renderZone2 baseWalSnapshot forkName
      sealOf query muts nodes fuel claimsExhaustive costOf pairCountOf drillDownIds
      branches hypotheses targetBranch hypObsId hypEvidenceId outcome
    proj.walMutated = false ∧
    proj.baseWalSnapshot = baseWalSnapshot ∧
    proj.scope = ReplayScope.hypothetical forkName := by
  simp [simulateCounterfactualOutcome]

theorem counterfactual_fork_zone1_zero_drift
    {BId HId EId QId OId Obs SId MId : Type}
    [DecidableEq BId] [DecidableEq EId] [DecidableEq HId] [DecidableEq Obs] [DecidableEq SId]
    (basePacket : TwoZoneTurnPacket)
    (renderZone2 : List (Zone2HypothesisCard HId EId QId) →
      List (ReadDiscriminatorCandidate BId) → String)
    (baseWalSnapshot : WorkspaceTemporalSnapshot)
    (forkName : String)
    (sealOf : EId → EvidenceSeal EId SId)
    (query : BitemporalCoord)
    (mutsBefore mutsFork : List (JournalMutation SId MId))
    (nodes : List (EvidenceNode EId))
    (fuel : Nat)
    (claimsExhaustive : Bool)
    (costOf pairCountOf : BId → Nat)
    (drillDownIdsBefore drillDownIdsFork : List HId)
    (branches : List (BoundedBranchProposal BId HId EId Obs))
    (hypotheses : List (CompetingHypothesis HId EId QId))
    (targetBranch : BoundedBranchProposal BId HId EId Obs)
    (hypObsId : OId)
    (hypEvidenceId : EId)
    (outcome : Obs) :
    (buildTwoZoneHypothesisTurnPacket basePacket renderZone2 sealOf query mutsBefore nodes
      fuel claimsExhaustive costOf pairCountOf drillDownIdsBefore branches hypotheses).zone1PrefixText =
    (simulateCounterfactualOutcome basePacket renderZone2 baseWalSnapshot forkName
      sealOf query mutsFork nodes fuel claimsExhaustive costOf pairCountOf drillDownIdsFork
      branches hypotheses targetBranch hypObsId hypEvidenceId outcome).previewPacket.zone1PrefixText :=
  rfl

theorem counterfactual_outcome_preserves_all_competing_hypotheses
    {BId HId EId QId OId Obs SId MId : Type}
    [DecidableEq BId] [DecidableEq EId] [DecidableEq HId] [DecidableEq Obs] [DecidableEq SId]
    (basePacket : TwoZoneTurnPacket)
    (renderZone2 : List (Zone2HypothesisCard HId EId QId) →
      List (ReadDiscriminatorCandidate BId) → String)
    (baseWalSnapshot : WorkspaceTemporalSnapshot)
    (forkName : String)
    (sealOf : EId → EvidenceSeal EId SId)
    (query : BitemporalCoord)
    (muts : List (JournalMutation SId MId))
    (nodes : List (EvidenceNode EId))
    (fuel : Nat)
    (claimsExhaustive : Bool)
    (costOf pairCountOf : BId → Nat)
    (drillDownIds : List HId)
    (branches : List (BoundedBranchProposal BId HId EId Obs))
    (hypotheses : List (CompetingHypothesis HId EId QId))
    (targetBranch : BoundedBranchProposal BId HId EId Obs)
    (hypObsId : OId)
    (hypEvidenceId : EId)
    (outcome : Obs) :
    let proj := simulateCounterfactualOutcome basePacket renderZone2 baseWalSnapshot forkName
      sealOf query muts nodes fuel claimsExhaustive costOf pairCountOf drillDownIds
      branches hypotheses targetBranch hypObsId hypEvidenceId outcome
    proj.previewPacket.hypothesisCards.length = hypotheses.length ∧
    proj.previewPacket.favoredPathCollapsed = false := by
  intro proj
  unfold proj simulateCounterfactualOutcome
  dsimp only
  rcases every_competing_hypothesis_preserved_in_zone2
      basePacket renderZone2 sealOf query muts
      (observationEvidenceNode (hypotheticalOutcomeObservation hypObsId targetBranch hypEvidenceId outcome query) :: nodes)
      fuel claimsExhaustive costOf pairCountOf drillDownIds branches
      (reconcileHypothesesWithObservation targetBranch
        (hypotheticalOutcomeObservation hypObsId targetBranch hypEvidenceId outcome query) hypotheses) with
    ⟨hLen, _, hNoCol⟩
  rw [reconcileHypothesesWithObservation, List.length_map] at hLen
  exact ⟨hLen, hNoCol⟩

theorem counterfactual_outcome_unconditional_non_authority
    {BId HId EId QId OId Obs SId MId : Type}
    [DecidableEq BId] [DecidableEq EId] [DecidableEq HId] [DecidableEq Obs] [DecidableEq SId]
    (basePacket : TwoZoneTurnPacket)
    (renderZone2 : List (Zone2HypothesisCard HId EId QId) →
      List (ReadDiscriminatorCandidate BId) → String)
    (baseWalSnapshot : WorkspaceTemporalSnapshot)
    (forkName : String)
    (sealOf : EId → EvidenceSeal EId SId)
    (query : BitemporalCoord)
    (muts : List (JournalMutation SId MId))
    (nodes : List (EvidenceNode EId))
    (fuel : Nat)
    (claimsExhaustive : Bool)
    (costOf pairCountOf : BId → Nat)
    (drillDownIds : List HId)
    (branches : List (BoundedBranchProposal BId HId EId Obs))
    (hypotheses : List (CompetingHypothesis HId EId QId))
    (targetBranch : BoundedBranchProposal BId HId EId Obs)
    (hypObsId : OId)
    (hypEvidenceId : EId)
    (outcome : Obs) :
    let proj := simulateCounterfactualOutcome basePacket renderZone2 baseWalSnapshot forkName
      sealOf query muts nodes fuel claimsExhaustive costOf pairCountOf drillDownIds
      branches hypotheses targetBranch hypObsId hypEvidenceId outcome
    NonAuthoritative proj.authority ∧
    proj.actionAuthorized = false ∧
    NonAuthoritative proj.previewPacket.authority ∧
    proj.previewPacket.actionAuthorized = false := by
  intro proj
  unfold proj simulateCounterfactualOutcome
  dsimp only
  rcases two_zone_hypothesis_turn_packet_non_authoritative
      basePacket renderZone2 sealOf query muts
      (observationEvidenceNode (hypotheticalOutcomeObservation hypObsId targetBranch hypEvidenceId outcome query) :: nodes)
      fuel claimsExhaustive costOf pairCountOf drillDownIds branches
      (reconcileHypothesesWithObservation targetBranch
        (hypotheticalOutcomeObservation hypObsId targetBranch hypEvidenceId outcome query) hypotheses) with
    ⟨hAuth, hAct, _, _⟩
  exact ⟨hAuth, rfl, hAuth, hAct⟩

theorem counterfactual_outcome_heuristic_invariance
    {BId HId EId QId OId Obs SId MId : Type}
    [DecidableEq BId] [DecidableEq EId] [DecidableEq HId] [DecidableEq Obs] [DecidableEq SId]
    (basePacket : TwoZoneTurnPacket)
    (renderZone2 : List (Zone2HypothesisCard HId EId QId) →
      List (ReadDiscriminatorCandidate BId) → String)
    (baseWalSnapshot : WorkspaceTemporalSnapshot)
    (forkName : String)
    (sealOf : EId → EvidenceSeal EId SId)
    (query : BitemporalCoord)
    (muts : List (JournalMutation SId MId))
    (nodes : List (EvidenceNode EId))
    (fuel : Nat)
    (claimsExhaustive : Bool)
    (costOf pairCountOf : BId → Nat)
    (drillDownIds : List HId)
    (newMissing newFit : HId → Nat)
    (branches : List (BoundedBranchProposal BId HId EId Obs))
    (hypotheses : List (CompetingHypothesis HId EId QId))
    (targetBranch : BoundedBranchProposal BId HId EId Obs)
    (hypObsId : OId)
    (hypEvidenceId : EId)
    (outcome : Obs) :
    simulateCounterfactualOutcome basePacket renderZone2 baseWalSnapshot forkName
      sealOf query muts nodes fuel claimsExhaustive costOf pairCountOf drillDownIds
      branches (hypotheses.map (perturbHeuristics newMissing newFit))
      targetBranch hypObsId hypEvidenceId outcome =
    simulateCounterfactualOutcome basePacket renderZone2 baseWalSnapshot forkName
      sealOf query muts nodes fuel claimsExhaustive costOf pairCountOf drillDownIds
      branches hypotheses targetBranch hypObsId hypEvidenceId outcome := by
  unfold simulateCounterfactualOutcome
  dsimp only
  rw [reconcileHypotheses_commutes_with_perturbHeuristics]
  rw [zone2_hypothesis_turn_packet_heuristic_invariance]
  rw [countHypothesesWithStatus_perturbHeuristics]
  rw [countHypothesesWithStatus_perturbHeuristics]

theorem counterfactual_fork_heuristic_invariance
    {BId HId EId QId OId Obs SId MId : Type}
    [DecidableEq BId] [DecidableEq EId] [DecidableEq HId] [DecidableEq Obs] [DecidableEq SId]
    (basePacket : TwoZoneTurnPacket)
    (renderZone2 : List (Zone2HypothesisCard HId EId QId) →
      List (ReadDiscriminatorCandidate BId) → String)
    (baseWalSnapshot : WorkspaceTemporalSnapshot)
    (forkName : String)
    (sealOf : EId → EvidenceSeal EId SId)
    (query : BitemporalCoord)
    (muts : List (JournalMutation SId MId))
    (nodes : List (EvidenceNode EId))
    (fuel : Nat)
    (claimsExhaustive : Bool)
    (costOf pairCountOf : BId → Nat)
    (drillDownIds : List HId)
    (newMissing newFit : HId → Nat)
    (branches : List (BoundedBranchProposal BId HId EId Obs))
    (hypotheses : List (CompetingHypothesis HId EId QId))
    (targetBranch : BoundedBranchProposal BId HId EId Obs)
    (hypObsIdOf : Obs → OId)
    (hypEvidenceIdOf : Obs → EId)
    (outcomes : List Obs) :
    simulateCounterfactualFork basePacket renderZone2 baseWalSnapshot forkName
      sealOf query muts nodes fuel claimsExhaustive costOf pairCountOf drillDownIds
      branches (hypotheses.map (perturbHeuristics newMissing newFit))
      targetBranch hypObsIdOf hypEvidenceIdOf outcomes =
    simulateCounterfactualFork basePacket renderZone2 baseWalSnapshot forkName
      sealOf query muts nodes fuel claimsExhaustive costOf pairCountOf drillDownIds
      branches hypotheses targetBranch hypObsIdOf hypEvidenceIdOf outcomes := by
  unfold simulateCounterfactualFork
  by_cases hAdm : counterfactualForkAdmissibleB targetBranch = true
  · simp only [hAdm, ↓reduceIte]
    congr 1
    apply List.map_congr_left
    intro v _
    exact counterfactual_outcome_heuristic_invariance basePacket renderZone2 baseWalSnapshot
      forkName sealOf query muts nodes fuel claimsExhaustive costOf pairCountOf drillDownIds
      newMissing newFit branches hypotheses targetBranch (hypObsIdOf v) (hypEvidenceIdOf v) v
  · simp [hAdm]

/-! ## Part 2: Minimax Discriminating Power Guarantee -/

/-- If a branch `b` distinguishes two hypotheses `h1, h2` (`b.predict h1.id ≠ b.predict h2.id`),
    then for EVERY possible observed outcome `v`, at least one of `{h1, h2}` disagrees with `v`
    and transitions to `.contradictedWithWitness` under strong observed-fact witnessing. -/
theorem strict_discriminator_reduces_surviving_in_every_outcome
    {BId HId EId QId OId Obs : Type} [DecidableEq Obs]
    (lineageInvalid strongLive : EId → Bool)
    (b : BoundedBranchProposal BId HId EId Obs)
    (obsId : OId)
    (evidenceId : EId)
    (query : BitemporalCoord)
    (h1 h2 : CompetingHypothesis HId EId QId)
    (hDist : b.predict h1.id ≠ b.predict h2.id)
    (hClean1 : hypothesisLineageStale lineageInvalid h1 = false)
    (hClean2 : hypothesisLineageStale lineageInvalid h2 = false)
    (hStrongLive : strongLive evidenceId = true)
    (v : Obs) :
    let obs := hypotheticalOutcomeObservation obsId b evidenceId v query
    hypothesisStatusOf lineageInvalid strongLive (attachObservationToHypothesis b obs h1) =
      .contradictedWithWitness ∨
    hypothesisStatusOf lineageInvalid strongLive (attachObservationToHypothesis b obs h2) =
      .contradictedWithWitness := by
  intro obs
  by_cases hEq1 : b.predict h1.id = v
  · right
    have hNe2 : b.predict h2.id ≠ v := by
      intro hEq2
      exact hDist (hEq1.trans hEq2.symm)
    exact mismatched_hypothesis_contradicted_when_observed_fact_strong
      lineageInvalid strongLive b obs h2 hNe2 hClean2 hStrongLive
  · left
    exact mismatched_hypothesis_contradicted_when_observed_fact_strong
      lineageInvalid strongLive b obs h1 hEq1 hClean1 hStrongLive

/-- Worst-case remaining surviving count across all counterfactual outcomes. -/
def worstCaseRemainingSurviving {HId EId QId BId Obs : Type}
    (projections : List (CounterfactualOutcomeProjection HId EId QId BId Obs)) : Nat :=
  projections.foldl (fun acc p => max acc p.survivingCount) 0

/-- Guaranteed minimum number of surviving hypotheses eliminated regardless of
    which outcome materializes. -/
def guaranteedEliminatedCount {HId EId QId BId Obs : Type}
    (initialSurviving : Nat)
    (projections : List (CounterfactualOutcomeProjection HId EId QId BId Obs)) : Nat :=
  initialSurviving - worstCaseRemainingSurviving projections

theorem worstCaseRemainingSurviving_ge_every_outcome
    {HId EId QId BId Obs : Type}
    (projections : List (CounterfactualOutcomeProjection HId EId QId BId Obs)) :
    ∀ acc : Nat, ∀ p ∈ projections,
      p.survivingCount ≤ projections.foldl (fun a x => max a x.survivingCount) acc := by
  induction projections with
  | nil =>
      intro _ _ hMem
      cases hMem
  | cons q qs ih =>
      intro acc p hMem
      simp only [List.foldl_cons]
      rcases List.mem_cons.mp hMem with rfl | hTail
      · have hAccLe : ∀ (ls : List (CounterfactualOutcomeProjection HId EId QId BId Obs)) (a : Nat),
            a ≤ ls.foldl (fun x y => max x y.survivingCount) a := by
          intro ls
          induction ls with
          | nil => intro a; exact Nat.le_refl a
          | cons z zs ihz =>
              intro a
              simp only [List.foldl_cons]
              exact Nat.le_trans (Nat.le_max_left a z.survivingCount) (ihz (max a z.survivingCount))
        exact Nat.le_trans (Nat.le_max_right acc p.survivingCount) (hAccLe qs (max acc p.survivingCount))
      · exact ih (max acc q.survivingCount) p hTail

theorem worstCaseRemainingSurviving_upper_bounds_all_outcomes
    {HId EId QId BId Obs : Type}
    (projections : List (CounterfactualOutcomeProjection HId EId QId BId Obs))
    (p : CounterfactualOutcomeProjection HId EId QId BId Obs)
    (hMem : p ∈ projections) :
    p.survivingCount ≤ worstCaseRemainingSurviving projections :=
  worstCaseRemainingSurviving_ge_every_outcome projections 0 p hMem

/-! ## Part 3: Multi-Investigator Concurrent Observation Conflict Detection (Fail-Closed) -/

/-- Two concurrent read-discriminator observations conflict iff they target the
    same `(branchId, clockDomain, validTime)` yet report disagreeing
    `observedValue`s. -/
def observationConflictB {OId BId EId Obs : Type}
    [DecidableEq BId] [DecidableEq Obs]
    (o1 o2 : DiscriminatorObservation OId BId EId Obs) : Bool :=
  (o1.branchId == o2.branchId) &&
  (o1.coord.clockDomain == o2.coord.clockDomain) &&
  (o1.coord.validTime == o2.coord.validTime) &&
  (o1.observedValue != o2.observedValue)

theorem observationConflictB_symm {OId BId EId Obs : Type}
    [DecidableEq BId] [DecidableEq Obs]
    (o1 o2 : DiscriminatorObservation OId BId EId Obs) :
    observationConflictB o1 o2 = observationConflictB o2 o1 := by
  unfold observationConflictB
  by_cases hB : o1.branchId = o2.branchId
  · by_cases hD : o1.coord.clockDomain = o2.coord.clockDomain
    · by_cases hV : o1.coord.validTime = o2.coord.validTime
      · by_cases hO : o1.observedValue = o2.observedValue
        · simp [hB, hD, hV, hO]
        · have hO' : o2.observedValue ≠ o1.observedValue := Ne.symm hO
          simp [hB, hD, hV, bne, beq_false_of_ne hO, beq_false_of_ne hO']
      · have hV' : o2.coord.validTime ≠ o1.coord.validTime := Ne.symm hV
        simp [hB, hD, beq_false_of_ne hV, beq_false_of_ne hV']
    · have hD' : o2.coord.clockDomain ≠ o1.coord.clockDomain := Ne.symm hD
      simp [hB, beq_false_of_ne hD, beq_false_of_ne hD']
  · have hB' : o2.branchId ≠ o1.branchId := Ne.symm hB
    simp [beq_false_of_ne hB, beq_false_of_ne hB']

theorem observationConflictB_irrefl {OId BId EId Obs : Type}
    [DecidableEq BId] [DecidableEq Obs]
    (o : DiscriminatorObservation OId BId EId Obs) :
    observationConflictB o o = false := by
  simp [observationConflictB]

theorem identical_observation_not_conflicting {OId BId EId Obs : Type}
    [DecidableEq BId] [DecidableEq Obs]
    (o1 o2 : DiscriminatorObservation OId BId EId Obs)
    (hSameVal : o1.observedValue = o2.observedValue) :
    observationConflictB o1 o2 = false := by
  simp [observationConflictB, hSameVal]

/-- Fail-closed conflict quarantine filter: an observation is admitted for
    automatic reconciliation ONLY if it has zero conflicts with every other
    concurrent observation in the batch. Conflicting pairs are quarantined as
    explicit open conflicts rather than silently overwritten. -/
def hasConflictInBatchB {OId BId EId Obs : Type}
    [DecidableEq BId] [DecidableEq Obs]
    (batch : List (DiscriminatorObservation OId BId EId Obs))
    (o : DiscriminatorObservation OId BId EId Obs) : Bool :=
  batch.any (fun other => observationConflictB o other)

def admitNonConflictingObservations {OId BId EId Obs : Type}
    [DecidableEq BId] [DecidableEq Obs]
    (batch : List (DiscriminatorObservation OId BId EId Obs)) :
    List (DiscriminatorObservation OId BId EId Obs) :=
  batch.filter (fun o => !hasConflictInBatchB batch o)

theorem conflicting_observations_never_silently_collapsed {OId BId EId Obs : Type}
    [DecidableEq BId] [DecidableEq Obs]
    (batch : List (DiscriminatorObservation OId BId EId Obs))
    (o1 o2 : DiscriminatorObservation OId BId EId Obs)
    (hMem1 : o1 ∈ batch)
    (hMem2 : o2 ∈ batch)
    (hConf : observationConflictB o1 o2 = true) :
    o1 ∉ admitNonConflictingObservations batch ∧
    o2 ∉ admitNonConflictingObservations batch := by
  have hConf1 : hasConflictInBatchB batch o1 = true := by
    unfold hasConflictInBatchB
    rw [List.any_eq_true]
    exact ⟨o2, hMem2, hConf⟩
  have hConf2 : hasConflictInBatchB batch o2 = true := by
    unfold hasConflictInBatchB
    rw [List.any_eq_true]
    rw [observationConflictB_symm] at hConf
    exact ⟨o1, hMem1, hConf⟩
  constructor
  · intro hIn
    unfold admitNonConflictingObservations at hIn
    rw [List.mem_filter] at hIn
    simp [hConf1] at hIn
  · intro hIn
    unfold admitNonConflictingObservations at hIn
    rw [List.mem_filter] at hIn
    simp [hConf2] at hIn

/-! ## Part 4: Commutative Pointwise-Max Merge of Concurrent Evidence Re-Seals -/

/-- Compatibility predicate for merging two concurrent evidence re-seals on the
    same evidence leaf. -/
def resealCompatibleB {EId SId : Type} [DecidableEq EId] [DecidableEq SId]
    (r1 r2 : EvidenceReseal EId SId) : Bool :=
  (r1.evidenceId == r2.evidenceId) &&
  (r1.subject == r2.subject) &&
  (r1.resealed.clockDomain == r2.resealed.clockDomain)

/-- Commutative pointwise-max merge of two concurrent evidence re-seals; returns
    `none` fail-closed on evidenceId, subject, or clock-domain mismatch. -/
def mergeCompatibleReseals {EId SId : Type} [DecidableEq EId] [DecidableEq SId]
    (r1 r2 : EvidenceReseal EId SId) : Option (EvidenceReseal EId SId) :=
  if resealCompatibleB r1 r2 then
    some {
      evidenceId := r1.evidenceId
      subject := r1.subject
      resealed := {
        clockDomain := r1.resealed.clockDomain
        validTime := max r1.resealed.validTime r2.resealed.validTime
        knowledgeTime := max r1.resealed.knowledgeTime r2.resealed.knowledgeTime
      }
    }
  else
    none

theorem mergeCompatibleReseals_rejects_subject_mismatch {EId SId : Type}
    [DecidableEq EId] [DecidableEq SId]
    (r1 r2 : EvidenceReseal EId SId)
    (hSubjNe : r1.subject ≠ r2.subject) :
    mergeCompatibleReseals r1 r2 = none := by
  simp [mergeCompatibleReseals, resealCompatibleB, beq_false_of_ne hSubjNe]

theorem mergeCompatibleReseals_rejects_clock_domain_mismatch {EId SId : Type}
    [DecidableEq EId] [DecidableEq SId]
    (r1 r2 : EvidenceReseal EId SId)
    (hDomNe : r1.resealed.clockDomain ≠ r2.resealed.clockDomain) :
    mergeCompatibleReseals r1 r2 = none := by
  simp [mergeCompatibleReseals, resealCompatibleB, beq_false_of_ne hDomNe]

theorem mergeCompatibleReseals_comm {EId SId : Type}
    [DecidableEq EId] [DecidableEq SId]
    (r1 r2 : EvidenceReseal EId SId) :
    mergeCompatibleReseals r1 r2 = mergeCompatibleReseals r2 r1 := by
  unfold mergeCompatibleReseals resealCompatibleB
  by_cases hE : r1.evidenceId = r2.evidenceId
  · by_cases hS : r1.subject = r2.subject
    · by_cases hD : r1.resealed.clockDomain = r2.resealed.clockDomain
      · simp [hE, hS, hD, Nat.max_comm]
      · have hD' : r2.resealed.clockDomain ≠ r1.resealed.clockDomain := Ne.symm hD
        simp [hE, hS, beq_false_of_ne hD, beq_false_of_ne hD']
    · have hS' : r2.subject ≠ r1.subject := Ne.symm hS
      simp [hE, beq_false_of_ne hS, beq_false_of_ne hS']
  · have hE' : r2.evidenceId ≠ r1.evidenceId := Ne.symm hE
    simp [beq_false_of_ne hE, beq_false_of_ne hE']

theorem mergeCompatibleReseals_dominates_both {EId SId : Type}
    [DecidableEq EId] [DecidableEq SId]
    (r1 r2 m : EvidenceReseal EId SId)
    (hMerged : mergeCompatibleReseals r1 r2 = some m) :
    r1.resealed.validTime ≤ m.resealed.validTime ∧
    r2.resealed.validTime ≤ m.resealed.validTime ∧
    r1.resealed.knowledgeTime ≤ m.resealed.knowledgeTime ∧
    r2.resealed.knowledgeTime ≤ m.resealed.knowledgeTime := by
  unfold mergeCompatibleReseals at hMerged
  split at hMerged
  · injection hMerged with hEq
    subst hEq
    exact ⟨Nat.le_max_left _ _, Nat.le_max_right _ _,
           Nat.le_max_left _ _, Nat.le_max_right _ _⟩
  · cases hMerged

theorem merged_reseal_preserves_monotonicity_validity {EId SId : Type}
    [DecidableEq EId] [DecidableEq SId]
    (prior : EvidenceSeal EId SId)
    (r1 r2 m : EvidenceReseal EId SId)
    (hV1 : resealValidB prior r1 = true)
    (hMerged : mergeCompatibleReseals r1 r2 = some m) :
    resealValidB prior m = true := by
  unfold mergeCompatibleReseals at hMerged
  split at hMerged
  · injection hMerged with hEq
    subst hEq
    unfold resealValidB at hV1 ⊢
    simp only [Bool.and_eq_true, beq_iff_eq, decide_eq_true_eq] at hV1 ⊢
    rcases hV1 with ⟨⟨⟨⟨hE1, hS1⟩, hD1⟩, hVt1⟩, hKt1⟩
    exact ⟨⟨⟨⟨hE1, hS1⟩, hD1⟩, Nat.le_trans hVt1 (Nat.le_max_left _ _)⟩,
           Nat.le_trans hKt1 (Nat.le_max_left _ _)⟩
  · cases hMerged

/-! ## Part 5: Master Stage 22 / Slice 81 Soundness Theorem -/

/-- Master Stage 22 / Slice 81 Soundness Theorem:
    Jointly guarantees across any counterfactual read-discriminator what-if fork:
    1. Zero WAL mutation (`walMutated = false`, `baseWalSnapshot = snap`,
       `scope = ReplayScope.hypothetical forkName`).
    2. Bit-for-bit Zone-1 KV-Prefix zero-drift invariance.
    3. 1-to-1 competing-hypothesis preservation without single-path collapse.
    4. Bit-for-bit heuristic invariance against `missingClaimCount` & `modelFitScore`.
    5. Unconditional zero execution authority (`NonAuthoritative`, `actionAuthorized = false`).
    6. Fail-closed rejection of `.destructiveRemediation` counterfactual forks. -/
theorem counterfactual_discriminator_fork_soundness
    {BId HId EId QId OId Obs SId MId : Type}
    [DecidableEq BId] [DecidableEq EId] [DecidableEq HId] [DecidableEq Obs] [DecidableEq SId]
    (basePacket : TwoZoneTurnPacket)
    (renderZone2 : List (Zone2HypothesisCard HId EId QId) →
      List (ReadDiscriminatorCandidate BId) → String)
    (baseWalSnapshot : WorkspaceTemporalSnapshot)
    (forkName : String)
    (sealOf : EId → EvidenceSeal EId SId)
    (query : BitemporalCoord)
    (mutsBefore mutsFork : List (JournalMutation SId MId))
    (nodes : List (EvidenceNode EId))
    (fuel : Nat)
    (claimsExhaustive : Bool)
    (costOf pairCountOf : BId → Nat)
    (drillDownIdsBefore drillDownIdsFork : List HId)
    (newMissing newFit : HId → Nat)
    (branches : List (BoundedBranchProposal BId HId EId Obs))
    (hypotheses : List (CompetingHypothesis HId EId QId))
    (targetBranch : BoundedBranchProposal BId HId EId Obs)
    (hypObsId : OId)
    (hypEvidenceId : EId)
    (outcome : Obs) :
    let pktLive := buildTwoZoneHypothesisTurnPacket basePacket renderZone2 sealOf query
      mutsBefore nodes fuel claimsExhaustive costOf pairCountOf drillDownIdsBefore
      branches hypotheses
    let proj := simulateCounterfactualOutcome basePacket renderZone2 baseWalSnapshot forkName
      sealOf query mutsFork nodes fuel claimsExhaustive costOf pairCountOf drillDownIdsFork
      branches hypotheses targetBranch hypObsId hypEvidenceId outcome
    proj.walMutated = false ∧
    proj.baseWalSnapshot = baseWalSnapshot ∧
    proj.scope = ReplayScope.hypothetical forkName ∧
    pktLive.zone1PrefixText = proj.previewPacket.zone1PrefixText ∧
    proj.previewPacket.hypothesisCards.length = hypotheses.length ∧
    proj.previewPacket.favoredPathCollapsed = false ∧
    simulateCounterfactualOutcome basePacket renderZone2 baseWalSnapshot forkName
      sealOf query mutsFork nodes fuel claimsExhaustive costOf pairCountOf drillDownIdsFork
      branches (hypotheses.map (perturbHeuristics newMissing newFit))
      targetBranch hypObsId hypEvidenceId outcome = proj ∧
    NonAuthoritative proj.authority ∧
    proj.actionAuthorized = false := by
  intro pktLive proj
  rcases counterfactual_outcome_never_mutates_wal basePacket renderZone2 baseWalSnapshot
      forkName sealOf query mutsFork nodes fuel claimsExhaustive costOf pairCountOf
      drillDownIdsFork branches hypotheses targetBranch hypObsId hypEvidenceId outcome with
    ⟨hWal, hSnap, hScope⟩
  rcases counterfactual_outcome_preserves_all_competing_hypotheses basePacket renderZone2
      baseWalSnapshot forkName sealOf query mutsFork nodes fuel claimsExhaustive costOf
      pairCountOf drillDownIdsFork branches hypotheses targetBranch hypObsId hypEvidenceId outcome with
    ⟨hLen, hNoCol⟩
  rcases counterfactual_outcome_unconditional_non_authority basePacket renderZone2
      baseWalSnapshot forkName sealOf query mutsFork nodes fuel claimsExhaustive costOf
      pairCountOf drillDownIdsFork branches hypotheses targetBranch hypObsId hypEvidenceId outcome with
    ⟨hNonAuth, hNoAct, _, _⟩
  exact ⟨hWal, hSnap, hScope, rfl, hLen, hNoCol,
         counterfactual_outcome_heuristic_invariance basePacket renderZone2 baseWalSnapshot
           forkName sealOf query mutsFork nodes fuel claimsExhaustive costOf pairCountOf
           drillDownIdsFork newMissing newFit branches hypotheses targetBranch hypObsId
           hypEvidenceId outcome,
         hNonAuth, hNoAct⟩

end CounterfactualDiscriminatorForkAndConcurrentObservationConflict
