-- SPDX-FileCopyrightText: 2026 tao3k team and Contributors
-- SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

import «83-decision-tree-cursor-advancement-and-bitemporal-replan-soundness»

/-!
Slice 84 — Converged Investigation Handover Envelope & External
Signed-Attestation / Cedar Approval Boundary Soundness
(`ConvergedHandoverEnvelopeAndApprovalBoundary`).

Formally proves the Stage 25 invariants completing the investigation-to-remediation
governance boundary extending Slice 83:

1. **Read-Only Non-Authoritative Converged Handover Envelope**:
   - When an adaptive decision-tree cursor converges to a unique surviving
     hypothesis (`cur.status = .converged`, `surviving.length = 1`, zero
     unresolved conflicts, zero bitemporal lineage drift), the inference layer
     seals a read-only `InvestigationHandoverEnvelope`.
   - The envelope preserves ALL competing hypotheses 1-to-1 (never collapsing
     away eliminated hypotheses, contradiction witnesses, or open questions:
     `handover_envelope_preserves_all_competing_hypotheses`), preserves Zone-1
     KV-Prefix zero-drift (`handover_envelope_zone1_zero_drift`), and is
     bit-for-bit invariant to heuristic scores (`missingClaimCount`,
     `modelFitScore`: `handover_envelope_heuristic_invariance`).
   - Excluded `.destructiveRemediation` branches are packaged strictly as
     unexecuted `CandidateRemediationProposal` records
     (`handover_envelope_candidate_proposals_strictly_unexecuted`), and the
     envelope itself unconditionally carries zero execution authority
     (`handover_envelope_always_non_authoritative`).
2. **Fail-Closed External Signed-Attestation & Cedar Approval Gate (TOCTOU Fence)**:
   - Evaluating an external remediation approval attestation enforces all 8
     fail-closed boundary guards:
     (1) envelope must be `.readyForApproval` (`approval_gate_rejects_unready_envelope`),
     (2) zero unresolved peer observation conflicts (`approval_gate_rejects_unresolved_conflict`),
     (3) zero bitemporal lineage TOCTOU drift between envelope seal and approval
         check (`approval_gate_rejects_bitemporal_toctou_drift`),
     (4) approver role meets `'signed-attestation` floor `rank ≥ 3` — rejecting
         `.modelProposal` (0), `.operatorDraft` (1), and peer `.observedFact` (2)
         (`approval_gate_rejects_below_signed_attestation`),
     (5) exact `envelopeDigest` binding (`approval_gate_rejects_envelope_digest_mismatch`),
     (6) target branch belongs to the envelope's candidate remediation proposals
         (`approval_gate_rejects_non_candidate_branch`),
     (7) exact `clockDomain` binding (`approval_gate_rejects_clock_domain_mismatch`),
     (8) explicit external Cedar `.permit` verdict (`approval_gate_rejects_cedar_non_permit`).
   - Positive completeness: when all 8 guards hold, the gate emits
     `.handoffReady` with cryptographically bound `(envelopeDigest,
     winningHypothesisId, targetBranchId, attestationId)`
     (`approval_gate_admits_when_all_guards_satisfied`).
3. **Unconditional Non-Execution & Zero WAL Mutation Across the Boundary**:
   - Even when the approval gate emits `.handoffReady`, the inference/context
     governance layer NEVER executes an effect or mutates the WAL
     (`approval_gate_never_executes_or_mutates_wal`: `walMutated = false`,
     `NonAuthoritative inferenceAuthority`, `inferenceLayerAuthorized = false`,
     `runtimeExecuted = false`). Actual execution belongs strictly to an
     external Marlin / Cedar executor consuming the bound handoff ticket.
-/

namespace ConvergedHandoverEnvelopeAndApprovalBoundary

open TransitiveBitemporalCascadeAndCounterfactualFork
open ConsumerLocalImportedAttestationAndTurnPacket
open CompetingHypothesesBranchMatrixAndLineage
open JournalProjectedHypothesisClosureAndDiscriminator
open TwoZoneHypothesisTurnPacketAndL3Escalation
open DiscriminatorObservationIngestionResealAndConvergence
open CounterfactualDiscriminatorForkAndConcurrentObservationConflict
open BoundedDecisionTreeAndConflictAdjudication
open DecisionTreeCursorAdvancementAndBitemporalReplan

/-! ## Part 1: Handover Envelope Types & Pure Constructor -/

/-- Readiness status of a converged investigation handover envelope. -/
inductive HandoverEnvelopeStatus where
  | readyForApproval
  | notConverged
  deriving DecidableEq, Repr

/-- Exhaustive fail-closed reasons why an investigation cannot yet seal a
    handover envelope for external approval review. -/
inductive HandoverNotReadyReason where
  | cursorNotConverged
  | survivingNotUnique
  | unresolvedConflict
  | bitemporalLineageDrift
  deriving DecidableEq, Repr

/-- Candidate remediation proposal packaged strictly as unexecuted data inside
    the handover envelope (excluded from read-discriminator exploration). -/
structure CandidateRemediationProposal (BId : Type) where
  branchId : BId
  branchKind : BranchKind
  candidateProposalOnly : Bool
  actionAuthorized : Bool
  runtimeExecuted : Bool
  deriving DecidableEq, Repr

/-- Read-only, non-authoritative investigation handover envelope sealed from
    a decision-tree cursor and live WAL projection. -/
structure InvestigationHandoverEnvelope (HId EId QId BId DId : Type) where
  envelopeDigest : DId
  scope : ReplayScope
  baseWalSnapshot : WorkspaceTemporalSnapshot
  walMutated : Bool
  status : HandoverEnvelopeStatus
  notReadyReasons : List HandoverNotReadyReason
  winningHypothesisId : Option HId
  survivingHypothesisIds : List HId
  competingHypothesisCount : Nat
  previewPacket : TwoZoneHypothesisTurnPacket HId EId QId BId
  openQuestionCount : Nat
  candidateProposals : List (CandidateRemediationProposal BId)
  sealedLineageSignature : List Bool
  sealedClockDomain : Nat
  authority : NonAuthorityReceipt
  actionAuthorized : Bool
  runtimeExecuted : Bool
  deriving DecidableEq

/-- Extract destructive remediation branches strictly as unexecuted candidate
    proposals. Never authorizes or executes any branch. -/
def extractCandidateRemediationProposals {BId HId EId Obs : Type}
    (branches : List (BoundedBranchProposal BId HId EId Obs)) :
    List (CandidateRemediationProposal BId) :=
  (branches.filter (fun b => b.branchKind == BranchKind.destructiveRemediation)).map
    (fun b =>
      { branchId := b.id
        branchKind := b.branchKind
        candidateProposalOnly := true
        actionAuthorized := false
        runtimeExecuted := false })

/-- Total count of open questions preserved across all competing hypotheses. -/
def countTotalOpenQuestions {HId EId QId : Type}
    (hypotheses : List (CompetingHypothesis HId EId QId)) : Nat :=
  hypotheses.foldl (fun acc h => acc + h.openQuestions.length) 0

theorem countTotalOpenQuestions_perturbHeuristics {HId EId QId : Type}
    (newMissing newFit : HId → Nat)
    (hypotheses : List (CompetingHypothesis HId EId QId)) :
    countTotalOpenQuestions (hypotheses.map (perturbHeuristics newMissing newFit)) =
    countTotalOpenQuestions hypotheses := by
  unfold countTotalOpenQuestions
  suffices ∀ (acc : Nat),
      (hypotheses.map (perturbHeuristics newMissing newFit)).foldl
        (fun a h => a + h.openQuestions.length) acc =
      hypotheses.foldl (fun a h => a + h.openQuestions.length) acc from this 0
  induction hypotheses with
  | nil => intro acc; rfl
  | cons h hs ih =>
      intro acc
      simp only [List.map_cons, List.foldl_cons, perturbHeuristics]
      exact ih (acc + h.openQuestions.length)

/-- Deterministic fail-closed readiness reasons for sealing a handover envelope. -/
def detectHandoverNotReadyReasons
    (cursorStatus : TreeCursorStatus)
    (survivingCount : Nat)
    (hasUnresolvedConflict : Bool)
    (lineageDrift : Bool) : List HandoverNotReadyReason :=
  (if cursorStatus != TreeCursorStatus.converged then [HandoverNotReadyReason.cursorNotConverged] else []) ++
  (if survivingCount != 1 then [HandoverNotReadyReason.survivingNotUnique] else []) ++
  (if hasUnresolvedConflict then [HandoverNotReadyReason.unresolvedConflict] else []) ++
  (if lineageDrift then [HandoverNotReadyReason.bitemporalLineageDrift] else [])

theorem cursor_not_converged_in_reasons
    (cursorStatus : TreeCursorStatus)
    (survivingCount : Nat)
    (hasUnresolvedConflict lineageDrift : Bool)
    (hNotConv : cursorStatus ≠ TreeCursorStatus.converged) :
    HandoverNotReadyReason.cursorNotConverged ∈
      detectHandoverNotReadyReasons cursorStatus survivingCount hasUnresolvedConflict lineageDrift := by
  have hNe : (cursorStatus != TreeCursorStatus.converged) = true := by
    simp [bne_iff_ne, hNotConv]
  simp [detectHandoverNotReadyReasons, hNe]

theorem surviving_not_unique_in_reasons
    (cursorStatus : TreeCursorStatus)
    (survivingCount : Nat)
    (hasUnresolvedConflict lineageDrift : Bool)
    (hNotOne : survivingCount ≠ 1) :
    HandoverNotReadyReason.survivingNotUnique ∈
      detectHandoverNotReadyReasons cursorStatus survivingCount hasUnresolvedConflict lineageDrift := by
  have hNe : (survivingCount != 1) = true := by
    simp [bne_iff_ne, hNotOne]
  simp [detectHandoverNotReadyReasons, hNe]

/-- Pure read-only builder sealing an `InvestigationHandoverEnvelope` from an
    adaptive decision-tree cursor and live bitemporal WAL projection. -/
def buildConvergedHandoverEnvelope
    {BId HId EId QId Obs SId MId DId : Type}
    [DecidableEq BId] [DecidableEq EId] [DecidableEq HId] [DecidableEq Obs] [DecidableEq SId]
    (basePacket : TwoZoneTurnPacket)
    (renderZone2 : List (Zone2HypothesisCard HId EId QId) →
      List (ReadDiscriminatorCandidate BId) → String)
    (baseWalSnapshot : WorkspaceTemporalSnapshot)
    (forkName : String)
    (envelopeDigest : DId)
    (sealOf : EId → EvidenceSeal EId SId)
    (query : BitemporalCoord)
    (mutsPrior mutsLive : List (JournalMutation SId MId))
    (nodes : List (EvidenceNode EId))
    (fuel : Nat)
    (claimsExhaustive : Bool)
    (costOf pairCountOf : BId → Nat)
    (drillDownIds : List HId)
    (requestedDepth : Nat)
    (branches : List (BoundedBranchProposal BId HId EId Obs))
    (hypotheses : List (CompetingHypothesis HId EId QId))
    (admittedSteps : List (BId × Obs))
    (hasUnresolvedConflict stalePlanDigest : Bool) :
    InvestigationHandoverEnvelope HId EId QId BId DId :=
  let cur := buildAdaptiveDecisionTreeCursor basePacket renderZone2 baseWalSnapshot forkName
    sealOf query mutsPrior mutsLive nodes fuel claimsExhaustive costOf pairCountOf drillDownIds
    requestedDepth branches hypotheses admittedSteps hasUnresolvedConflict stalePlanDigest
  let projectedLive := projectEvidenceNodes sealOf query mutsLive nodes
  let linInvLive := isLineageInvalidB fuel projectedLive
  let strongLive := fun e => isStrongLiveB fuel projectedLive e
  let liveSurviving := hypotheses.filter
    (fun h => hypothesisStatusOf linInvLive strongLive h == .surviving)
  let survivingIds := liveSurviving.map (fun h => h.id)
  let lineageDrift := bitemporalLineageDriftedB sealOf query mutsPrior mutsLive nodes fuel
  let reasons := detectHandoverNotReadyReasons
    cur.status survivingIds.length hasUnresolvedConflict lineageDrift
  let sealedSig := lineageInvalidationSignature fuel projectedLive nodes
  let candidates := extractCandidateRemediationProposals branches
  let (status, winningId) :=
    match reasons, survivingIds with
    | [], [winId] => (HandoverEnvelopeStatus.readyForApproval, some winId)
    | _, _ => (HandoverEnvelopeStatus.notConverged, none)
  { envelopeDigest := envelopeDigest
    scope := ReplayScope.hypothetical forkName
    baseWalSnapshot := baseWalSnapshot
    walMutated := false
    status := status
    notReadyReasons := reasons
    winningHypothesisId := winningId
    survivingHypothesisIds := survivingIds
    competingHypothesisCount := hypotheses.length
    previewPacket := cur.previewPacket
    openQuestionCount := countTotalOpenQuestions hypotheses
    candidateProposals := candidates
    sealedLineageSignature := sealedSig
    sealedClockDomain := query.clockDomain
    authority := zeroAuthorityReceipt
    actionAuthorized := false
    runtimeExecuted := false }

/-! ## Part 2: Handover Envelope Invariants -/

theorem handover_envelope_preserves_all_competing_hypotheses
    {BId HId EId QId Obs SId MId DId : Type}
    [DecidableEq BId] [DecidableEq EId] [DecidableEq HId] [DecidableEq Obs] [DecidableEq SId]
    (basePacket : TwoZoneTurnPacket)
    (renderZone2 : List (Zone2HypothesisCard HId EId QId) →
      List (ReadDiscriminatorCandidate BId) → String)
    (baseWalSnapshot : WorkspaceTemporalSnapshot)
    (forkName : String)
    (envelopeDigest : DId)
    (sealOf : EId → EvidenceSeal EId SId)
    (query : BitemporalCoord)
    (mutsPrior mutsLive : List (JournalMutation SId MId))
    (nodes : List (EvidenceNode EId))
    (fuel : Nat)
    (claimsExhaustive : Bool)
    (costOf pairCountOf : BId → Nat)
    (drillDownIds : List HId)
    (requestedDepth : Nat)
    (branches : List (BoundedBranchProposal BId HId EId Obs))
    (hypotheses : List (CompetingHypothesis HId EId QId))
    (admittedSteps : List (BId × Obs))
    (hasUnresolvedConflict stalePlanDigest : Bool) :
    let env := buildConvergedHandoverEnvelope basePacket renderZone2 baseWalSnapshot forkName
      envelopeDigest sealOf query mutsPrior mutsLive nodes fuel claimsExhaustive costOf
      pairCountOf drillDownIds requestedDepth branches hypotheses admittedSteps
      hasUnresolvedConflict stalePlanDigest
    env.previewPacket.hypothesisCards.length = hypotheses.length ∧
    env.previewPacket.favoredPathCollapsed = false ∧
    env.competingHypothesisCount = hypotheses.length := by
  intro env
  have hCur := cursor_advancement_preserves_all_competing_hypotheses basePacket renderZone2
    baseWalSnapshot forkName sealOf query mutsPrior mutsLive nodes fuel claimsExhaustive
    costOf pairCountOf drillDownIds requestedDepth branches hypotheses admittedSteps
    hasUnresolvedConflict stalePlanDigest
  exact ⟨hCur.1, hCur.2, rfl⟩

theorem handover_envelope_always_non_authoritative
    {BId HId EId QId Obs SId MId DId : Type}
    [DecidableEq BId] [DecidableEq EId] [DecidableEq HId] [DecidableEq Obs] [DecidableEq SId]
    (basePacket : TwoZoneTurnPacket)
    (renderZone2 : List (Zone2HypothesisCard HId EId QId) →
      List (ReadDiscriminatorCandidate BId) → String)
    (baseWalSnapshot : WorkspaceTemporalSnapshot)
    (forkName : String)
    (envelopeDigest : DId)
    (sealOf : EId → EvidenceSeal EId SId)
    (query : BitemporalCoord)
    (mutsPrior mutsLive : List (JournalMutation SId MId))
    (nodes : List (EvidenceNode EId))
    (fuel : Nat)
    (claimsExhaustive : Bool)
    (costOf pairCountOf : BId → Nat)
    (drillDownIds : List HId)
    (requestedDepth : Nat)
    (branches : List (BoundedBranchProposal BId HId EId Obs))
    (hypotheses : List (CompetingHypothesis HId EId QId))
    (admittedSteps : List (BId × Obs))
    (hasUnresolvedConflict stalePlanDigest : Bool) :
    let env := buildConvergedHandoverEnvelope basePacket renderZone2 baseWalSnapshot forkName
      envelopeDigest sealOf query mutsPrior mutsLive nodes fuel claimsExhaustive costOf
      pairCountOf drillDownIds requestedDepth branches hypotheses admittedSteps
      hasUnresolvedConflict stalePlanDigest
    NonAuthoritative env.authority ∧
    env.actionAuthorized = false ∧
    env.runtimeExecuted = false ∧
    env.walMutated = false ∧
    env.baseWalSnapshot = baseWalSnapshot ∧
    env.scope = ReplayScope.hypothetical forkName := by
  intro env
  exact ⟨zeroAuthorityReceipt_nonAuthoritative, rfl, rfl, rfl, rfl, rfl⟩

theorem handover_envelope_candidate_proposals_strictly_unexecuted
    {BId HId EId QId Obs SId MId DId : Type}
    [DecidableEq BId] [DecidableEq EId] [DecidableEq HId] [DecidableEq Obs] [DecidableEq SId]
    (basePacket : TwoZoneTurnPacket)
    (renderZone2 : List (Zone2HypothesisCard HId EId QId) →
      List (ReadDiscriminatorCandidate BId) → String)
    (baseWalSnapshot : WorkspaceTemporalSnapshot)
    (forkName : String)
    (envelopeDigest : DId)
    (sealOf : EId → EvidenceSeal EId SId)
    (query : BitemporalCoord)
    (mutsPrior mutsLive : List (JournalMutation SId MId))
    (nodes : List (EvidenceNode EId))
    (fuel : Nat)
    (claimsExhaustive : Bool)
    (costOf pairCountOf : BId → Nat)
    (drillDownIds : List HId)
    (requestedDepth : Nat)
    (branches : List (BoundedBranchProposal BId HId EId Obs))
    (hypotheses : List (CompetingHypothesis HId EId QId))
    (admittedSteps : List (BId × Obs))
    (hasUnresolvedConflict stalePlanDigest : Bool)
    (p : CandidateRemediationProposal BId)
    (hMem : p ∈ (buildConvergedHandoverEnvelope basePacket renderZone2 baseWalSnapshot forkName
      envelopeDigest sealOf query mutsPrior mutsLive nodes fuel claimsExhaustive costOf
      pairCountOf drillDownIds requestedDepth branches hypotheses admittedSteps
      hasUnresolvedConflict stalePlanDigest).candidateProposals) :
    p.branchKind = BranchKind.destructiveRemediation ∧
    p.candidateProposalOnly = true ∧
    p.actionAuthorized = false ∧
    p.runtimeExecuted = false := by
  simp only [buildConvergedHandoverEnvelope, extractCandidateRemediationProposals,
    List.mem_map, List.mem_filter] at hMem
  rcases hMem with ⟨b, ⟨_, hKind⟩, rfl⟩
  exact ⟨beq_iff_eq.mp hKind, rfl, rfl, rfl⟩

theorem handover_envelope_zone1_zero_drift
    {BId HId EId QId Obs SId MId DId : Type}
    [DecidableEq BId] [DecidableEq EId] [DecidableEq HId] [DecidableEq Obs] [DecidableEq SId]
    (basePacket : TwoZoneTurnPacket)
    (renderZone2 : List (Zone2HypothesisCard HId EId QId) →
      List (ReadDiscriminatorCandidate BId) → String)
    (baseWalSnapshot : WorkspaceTemporalSnapshot)
    (forkName : String)
    (envelopeDigest : DId)
    (sealOf : EId → EvidenceSeal EId SId)
    (query : BitemporalCoord)
    (mutsBefore mutsPrior mutsLive : List (JournalMutation SId MId))
    (nodes : List (EvidenceNode EId))
    (fuel : Nat)
    (claimsExhaustive : Bool)
    (costOf pairCountOf : BId → Nat)
    (drillDownIdsBefore drillDownIdsLive : List HId)
    (requestedDepth : Nat)
    (branches : List (BoundedBranchProposal BId HId EId Obs))
    (hypotheses : List (CompetingHypothesis HId EId QId))
    (admittedSteps : List (BId × Obs))
    (hasUnresolvedConflict stalePlanDigest : Bool) :
    (buildTwoZoneHypothesisTurnPacket basePacket renderZone2 sealOf query mutsBefore nodes fuel
      claimsExhaustive costOf pairCountOf drillDownIdsBefore branches hypotheses).zone1PrefixText =
    (buildConvergedHandoverEnvelope basePacket renderZone2 baseWalSnapshot forkName
      envelopeDigest sealOf query mutsPrior mutsLive nodes fuel claimsExhaustive costOf
      pairCountOf drillDownIdsLive requestedDepth branches hypotheses admittedSteps
      hasUnresolvedConflict stalePlanDigest).previewPacket.zone1PrefixText :=
  cursor_advancement_zone1_zero_drift basePacket renderZone2 baseWalSnapshot forkName
    sealOf query mutsBefore mutsPrior mutsLive nodes fuel claimsExhaustive costOf pairCountOf
    drillDownIdsBefore drillDownIdsLive requestedDepth branches hypotheses admittedSteps
    hasUnresolvedConflict stalePlanDigest

theorem handover_envelope_heuristic_invariance
    {BId HId EId QId Obs SId MId DId : Type}
    [DecidableEq BId] [DecidableEq EId] [DecidableEq HId] [DecidableEq Obs] [DecidableEq SId]
    (basePacket : TwoZoneTurnPacket)
    (renderZone2 : List (Zone2HypothesisCard HId EId QId) →
      List (ReadDiscriminatorCandidate BId) → String)
    (baseWalSnapshot : WorkspaceTemporalSnapshot)
    (forkName : String)
    (envelopeDigest : DId)
    (sealOf : EId → EvidenceSeal EId SId)
    (query : BitemporalCoord)
    (mutsPrior mutsLive : List (JournalMutation SId MId))
    (nodes : List (EvidenceNode EId))
    (fuel : Nat)
    (claimsExhaustive : Bool)
    (costOf pairCountOf : BId → Nat)
    (drillDownIds : List HId)
    (requestedDepth : Nat)
    (newMissing newFit : HId → Nat)
    (branches : List (BoundedBranchProposal BId HId EId Obs))
    (hypotheses : List (CompetingHypothesis HId EId QId))
    (admittedSteps : List (BId × Obs))
    (hasUnresolvedConflict stalePlanDigest : Bool) :
    buildConvergedHandoverEnvelope basePacket renderZone2 baseWalSnapshot forkName
      envelopeDigest sealOf query mutsPrior mutsLive nodes fuel claimsExhaustive costOf
      pairCountOf drillDownIds requestedDepth branches
      (hypotheses.map (perturbHeuristics newMissing newFit))
      admittedSteps hasUnresolvedConflict stalePlanDigest =
    buildConvergedHandoverEnvelope basePacket renderZone2 baseWalSnapshot forkName
      envelopeDigest sealOf query mutsPrior mutsLive nodes fuel claimsExhaustive costOf
      pairCountOf drillDownIds requestedDepth branches hypotheses admittedSteps
      hasUnresolvedConflict stalePlanDigest := by
  unfold buildConvergedHandoverEnvelope
  have hCur := cursor_advancement_heuristic_invariance basePacket renderZone2 baseWalSnapshot
    forkName sealOf query mutsPrior mutsLive nodes fuel claimsExhaustive costOf pairCountOf
    drillDownIds requestedDepth newMissing newFit branches hypotheses admittedSteps
    hasUnresolvedConflict stalePlanDigest
  have hSurvIds :
      ((hypotheses.map (perturbHeuristics newMissing newFit)).filter (fun h =>
        hypothesisStatusOf (isLineageInvalidB fuel (projectEvidenceNodes sealOf query mutsLive nodes))
          (fun e => isStrongLiveB fuel (projectEvidenceNodes sealOf query mutsLive nodes) e) h ==
        .surviving)).map (fun h => h.id) =
      (hypotheses.filter (fun h =>
        hypothesisStatusOf (isLineageInvalidB fuel (projectEvidenceNodes sealOf query mutsLive nodes))
          (fun e => isStrongLiveB fuel (projectEvidenceNodes sealOf query mutsLive nodes) e) h ==
        .surviving)).map (fun h => h.id) := by
    clear hCur
    induction hypotheses with
    | nil => rfl
    | cons h hs ih =>
        simp only [List.map_cons, List.filter_cons]
        have hStat :
            hypothesisStatusOf
              (isLineageInvalidB fuel (projectEvidenceNodes sealOf query mutsLive nodes))
              (fun e => isStrongLiveB fuel (projectEvidenceNodes sealOf query mutsLive nodes) e)
              (perturbHeuristics newMissing newFit h) =
            hypothesisStatusOf
              (isLineageInvalidB fuel (projectEvidenceNodes sealOf query mutsLive nodes))
              (fun e => isStrongLiveB fuel (projectEvidenceNodes sealOf query mutsLive nodes) e) h := by
          simp [hypothesisStatusOf, hypothesisLineageStale, strongContradictionWitnesses,
                perturbHeuristics]
        rw [hStat]
        by_cases hMatch :
            (hypothesisStatusOf
              (isLineageInvalidB fuel (projectEvidenceNodes sealOf query mutsLive nodes))
              (fun e => isStrongLiveB fuel (projectEvidenceNodes sealOf query mutsLive nodes) e) h ==
             .surviving) = true
        · simp [hMatch, perturbHeuristics, ih]
        · simp [hMatch, ih]
  have hOpenQ := countTotalOpenQuestions_perturbHeuristics newMissing newFit hypotheses
  have hLenMap : (hypotheses.map (perturbHeuristics newMissing newFit)).length = hypotheses.length :=
    List.length_map ..
  dsimp only
  rw [hCur, hSurvIds, hOpenQ, hLenMap]

theorem handover_envelope_not_ready_when_cursor_unconverged
    {BId HId EId QId Obs SId MId DId : Type}
    [DecidableEq BId] [DecidableEq EId] [DecidableEq HId] [DecidableEq Obs] [DecidableEq SId]
    (basePacket : TwoZoneTurnPacket)
    (renderZone2 : List (Zone2HypothesisCard HId EId QId) →
      List (ReadDiscriminatorCandidate BId) → String)
    (baseWalSnapshot : WorkspaceTemporalSnapshot)
    (forkName : String)
    (envelopeDigest : DId)
    (sealOf : EId → EvidenceSeal EId SId)
    (query : BitemporalCoord)
    (mutsPrior mutsLive : List (JournalMutation SId MId))
    (nodes : List (EvidenceNode EId))
    (fuel : Nat)
    (claimsExhaustive : Bool)
    (costOf pairCountOf : BId → Nat)
    (drillDownIds : List HId)
    (requestedDepth : Nat)
    (branches : List (BoundedBranchProposal BId HId EId Obs))
    (hypotheses : List (CompetingHypothesis HId EId QId))
    (admittedSteps : List (BId × Obs))
    (hasUnresolvedConflict stalePlanDigest : Bool)
    (hNotConv :
      (buildAdaptiveDecisionTreeCursor basePacket renderZone2 baseWalSnapshot forkName
        sealOf query mutsPrior mutsLive nodes fuel claimsExhaustive costOf pairCountOf drillDownIds
        requestedDepth branches hypotheses admittedSteps hasUnresolvedConflict stalePlanDigest).status ≠
      TreeCursorStatus.converged) :
    let env := buildConvergedHandoverEnvelope basePacket renderZone2 baseWalSnapshot forkName
      envelopeDigest sealOf query mutsPrior mutsLive nodes fuel claimsExhaustive costOf
      pairCountOf drillDownIds requestedDepth branches hypotheses admittedSteps
      hasUnresolvedConflict stalePlanDigest
    env.status = HandoverEnvelopeStatus.notConverged ∧
    env.winningHypothesisId = none ∧
    HandoverNotReadyReason.cursorNotConverged ∈ env.notReadyReasons := by
  intro env
  dsimp only [env, buildConvergedHandoverEnvelope]
  have hMem : HandoverNotReadyReason.cursorNotConverged ∈
      detectHandoverNotReadyReasons
        (buildAdaptiveDecisionTreeCursor basePacket renderZone2 baseWalSnapshot forkName
          sealOf query mutsPrior mutsLive nodes fuel claimsExhaustive costOf pairCountOf drillDownIds
          requestedDepth branches hypotheses admittedSteps hasUnresolvedConflict stalePlanDigest).status
        ((hypotheses.filter (fun h =>
          hypothesisStatusOf (isLineageInvalidB fuel (projectEvidenceNodes sealOf query mutsLive nodes))
            (fun e => isStrongLiveB fuel (projectEvidenceNodes sealOf query mutsLive nodes) e) h ==
          .surviving)).map (fun h => h.id)).length
        hasUnresolvedConflict
        (bitemporalLineageDriftedB sealOf query mutsPrior mutsLive nodes fuel) :=
    cursor_not_converged_in_reasons _ _ _ _ hNotConv
  split
  · rename_i _ hEmpty _
    rw [hEmpty] at hMem
    cases hMem
  · exact ⟨rfl, rfl, hMem⟩

theorem handover_envelope_not_ready_when_surviving_not_unique
    {BId HId EId QId Obs SId MId DId : Type}
    [DecidableEq BId] [DecidableEq EId] [DecidableEq HId] [DecidableEq Obs] [DecidableEq SId]
    (basePacket : TwoZoneTurnPacket)
    (renderZone2 : List (Zone2HypothesisCard HId EId QId) →
      List (ReadDiscriminatorCandidate BId) → String)
    (baseWalSnapshot : WorkspaceTemporalSnapshot)
    (forkName : String)
    (envelopeDigest : DId)
    (sealOf : EId → EvidenceSeal EId SId)
    (query : BitemporalCoord)
    (mutsPrior mutsLive : List (JournalMutation SId MId))
    (nodes : List (EvidenceNode EId))
    (fuel : Nat)
    (claimsExhaustive : Bool)
    (costOf pairCountOf : BId → Nat)
    (drillDownIds : List HId)
    (requestedDepth : Nat)
    (branches : List (BoundedBranchProposal BId HId EId Obs))
    (hypotheses : List (CompetingHypothesis HId EId QId))
    (admittedSteps : List (BId × Obs))
    (hasUnresolvedConflict stalePlanDigest : Bool)
    (hNotOne :
      (hypotheses.filter (fun h =>
        hypothesisStatusOf (isLineageInvalidB fuel (projectEvidenceNodes sealOf query mutsLive nodes))
          (fun e => isStrongLiveB fuel (projectEvidenceNodes sealOf query mutsLive nodes) e) h ==
        .surviving)).length ≠ 1) :
    let env := buildConvergedHandoverEnvelope basePacket renderZone2 baseWalSnapshot forkName
      envelopeDigest sealOf query mutsPrior mutsLive nodes fuel claimsExhaustive costOf
      pairCountOf drillDownIds requestedDepth branches hypotheses admittedSteps
      hasUnresolvedConflict stalePlanDigest
    env.status = HandoverEnvelopeStatus.notConverged ∧
    env.winningHypothesisId = none ∧
    HandoverNotReadyReason.survivingNotUnique ∈ env.notReadyReasons := by
  intro env
  dsimp only [env, buildConvergedHandoverEnvelope]
  have hMapNe :
      ((hypotheses.filter (fun h =>
        hypothesisStatusOf (isLineageInvalidB fuel (projectEvidenceNodes sealOf query mutsLive nodes))
          (fun e => isStrongLiveB fuel (projectEvidenceNodes sealOf query mutsLive nodes) e) h ==
        .surviving)).map (fun h => h.id)).length ≠ 1 := by
    rw [List.length_map]
    exact hNotOne
  have hMem : HandoverNotReadyReason.survivingNotUnique ∈
      detectHandoverNotReadyReasons
        (buildAdaptiveDecisionTreeCursor basePacket renderZone2 baseWalSnapshot forkName
          sealOf query mutsPrior mutsLive nodes fuel claimsExhaustive costOf pairCountOf drillDownIds
          requestedDepth branches hypotheses admittedSteps hasUnresolvedConflict stalePlanDigest).status
        ((hypotheses.filter (fun h =>
          hypothesisStatusOf (isLineageInvalidB fuel (projectEvidenceNodes sealOf query mutsLive nodes))
            (fun e => isStrongLiveB fuel (projectEvidenceNodes sealOf query mutsLive nodes) e) h ==
          .surviving)).map (fun h => h.id)).length
        hasUnresolvedConflict
        (bitemporalLineageDriftedB sealOf query mutsPrior mutsLive nodes fuel) :=
    surviving_not_unique_in_reasons _ _ _ _ hMapNe
  split
  · rename_i _ hEmpty _
    rw [hEmpty] at hMem
    cases hMem
  · exact ⟨rfl, rfl, hMem⟩

/-! ## Part 3: External Signed-Attestation & Cedar Approval Boundary (TOCTOU Fence) -/

/-- External Cedar policy evaluation verdict supplied across the boundary. -/
inductive CedarPolicyDecision where
  | permit
  | deny
  | absent
  deriving DecidableEq, Repr

/-- Signed-attestation approval request targeting a candidate remediation branch
    of a sealed `InvestigationHandoverEnvelope`. -/
structure HandoverApprovalAttestation (AId BId DId : Type) where
  attestationId : AId
  envelopeDigest : DId
  targetBranchId : BId
  approverRole : ObservationProposerRole
  cedarDecision : CedarPolicyDecision
  clockDomain : Nat
  authority : NonAuthorityReceipt := zeroAuthorityReceipt
  deriving DecidableEq

/-- Exhaustive fail-closed rejection reasons enforced by the approval gate. -/
inductive ApprovalRejectionReason where
  | envelopeNotReady
  | unresolvedConflict
  | bitemporalToctouDrift
  | belowSignedAttestationFloor
  | envelopeDigestMismatch
  | targetBranchNotCandidate
  | clockDomainMismatch
  | cedarNotPermitted
  deriving DecidableEq, Repr

/-- Outcome status of the external handover approval boundary. -/
inductive ExternalHandoffStatus where
  | handoffReady
  | rejected
  deriving DecidableEq, Repr

/-- Cryptographically bound, fail-closed handoff ticket or rejection verdict.
    Even `.handoffReady` carries zero inference-layer execution authority and
    zero WAL mutation — actual execution belongs strictly to an external
    Marlin / Cedar runtime. -/
structure ExternalHandoffVerdict (AId HId BId DId : Type) where
  scope : ReplayScope
  baseWalSnapshot : WorkspaceTemporalSnapshot
  walMutated : Bool
  status : ExternalHandoffStatus
  rejectionReasons : List ApprovalRejectionReason
  boundEnvelopeDigest : Option DId
  boundWinningHypothesisId : Option HId
  boundTargetBranchId : Option BId
  boundAttestationId : Option AId
  inferenceAuthority : NonAuthorityReceipt
  inferenceLayerAuthorized : Bool
  runtimeExecuted : Bool
  deriving DecidableEq

/-- Deterministic fail-closed evaluation of all 8 approval-boundary guards. -/
def detectApprovalRejectionReasons
    {AId HId EId QId BId DId : Type}
    [DecidableEq BId] [DecidableEq DId]
    (env : InvestigationHandoverEnvelope HId EId QId BId DId)
    (liveLineageSignature : List Bool)
    (liveUnresolvedConflict : Bool)
    (att : HandoverApprovalAttestation AId BId DId) :
    List ApprovalRejectionReason :=
  (if env.status != HandoverEnvelopeStatus.readyForApproval then
      [ApprovalRejectionReason.envelopeNotReady] else []) ++
  (if liveUnresolvedConflict then
      [ApprovalRejectionReason.unresolvedConflict] else []) ++
  (if env.sealedLineageSignature != liveLineageSignature then
      [ApprovalRejectionReason.bitemporalToctouDrift] else []) ++
  (if !(decide (adjudicationTrustFloor ≤ proposerRank att.approverRole)) then
      [ApprovalRejectionReason.belowSignedAttestationFloor] else []) ++
  (if att.envelopeDigest != env.envelopeDigest then
      [ApprovalRejectionReason.envelopeDigestMismatch] else []) ++
  (if !(env.candidateProposals.any (fun p => p.branchId == att.targetBranchId)) then
      [ApprovalRejectionReason.targetBranchNotCandidate] else []) ++
  (if att.clockDomain != env.sealedClockDomain then
      [ApprovalRejectionReason.clockDomainMismatch] else []) ++
  (if att.cedarDecision != CedarPolicyDecision.permit then
      [ApprovalRejectionReason.cedarNotPermitted] else [])

/-- Pure fail-closed approval boundary gate. Re-verifies live bitemporal lineage
    signature (TOCTOU fence), `'signed-attestation` trust floor (`rank ≥ 3`),
    exact envelope/branch/clock-domain binding, and explicit Cedar `.permit`. -/
def evaluateHandoverApprovalGate
    {AId HId EId QId BId DId : Type}
    [DecidableEq BId] [DecidableEq DId]
    (env : InvestigationHandoverEnvelope HId EId QId BId DId)
    (liveLineageSignature : List Bool)
    (liveUnresolvedConflict : Bool)
    (att : HandoverApprovalAttestation AId BId DId) :
    ExternalHandoffVerdict AId HId BId DId :=
  let reasons := detectApprovalRejectionReasons env liveLineageSignature liveUnresolvedConflict att
  match reasons, env.winningHypothesisId with
  | [], some winId =>
      { scope := env.scope
        baseWalSnapshot := env.baseWalSnapshot
        walMutated := false
        status := ExternalHandoffStatus.handoffReady
        rejectionReasons := []
        boundEnvelopeDigest := some env.envelopeDigest
        boundWinningHypothesisId := some winId
        boundTargetBranchId := some att.targetBranchId
        boundAttestationId := some att.attestationId
        inferenceAuthority := zeroAuthorityReceipt
        inferenceLayerAuthorized := false
        runtimeExecuted := false }
  | _, _ =>
      let effectiveReasons :=
        if reasons.isEmpty then [ApprovalRejectionReason.envelopeNotReady] else reasons
      { scope := env.scope
        baseWalSnapshot := env.baseWalSnapshot
        walMutated := false
        status := ExternalHandoffStatus.rejected
        rejectionReasons := effectiveReasons
        boundEnvelopeDigest := none
        boundWinningHypothesisId := none
        boundTargetBranchId := none
        boundAttestationId := none
        inferenceAuthority := zeroAuthorityReceipt
        inferenceLayerAuthorized := false
        runtimeExecuted := false }

/-! ## Part 4: Fail-Closed Approval Boundary Soundness Theorems -/

private theorem evaluateHandoverApprovalGate_rejected_of_reason_mem
    {AId HId EId QId BId DId : Type}
    [DecidableEq BId] [DecidableEq DId]
    (env : InvestigationHandoverEnvelope HId EId QId BId DId)
    (liveLineageSignature : List Bool)
    (liveUnresolvedConflict : Bool)
    (att : HandoverApprovalAttestation AId BId DId)
    (r : ApprovalRejectionReason)
    (hMem : r ∈ detectApprovalRejectionReasons env liveLineageSignature liveUnresolvedConflict att) :
    let v := evaluateHandoverApprovalGate env liveLineageSignature liveUnresolvedConflict att
    v.status = ExternalHandoffStatus.rejected ∧
    v.boundEnvelopeDigest = none ∧
    v.boundTargetBranchId = none ∧
    r ∈ v.rejectionReasons := by
  intro v
  dsimp only [v, evaluateHandoverApprovalGate]
  split
  · rename_i _ hEmpty _
    rw [hEmpty] at hMem
    cases hMem
  · have hNonEmpty :
        (detectApprovalRejectionReasons env liveLineageSignature liveUnresolvedConflict att).isEmpty = false := by
      cases hList : detectApprovalRejectionReasons env liveLineageSignature liveUnresolvedConflict att with
      | nil => rw [hList] at hMem; cases hMem
      | cons _ _ => rfl
    simp [hNonEmpty, hMem]

theorem approval_gate_rejects_unready_envelope
    {AId HId EId QId BId DId : Type}
    [DecidableEq BId] [DecidableEq DId]
    (env : InvestigationHandoverEnvelope HId EId QId BId DId)
    (liveLineageSignature : List Bool)
    (liveUnresolvedConflict : Bool)
    (att : HandoverApprovalAttestation AId BId DId)
    (hNotReady : env.status ≠ HandoverEnvelopeStatus.readyForApproval) :
    let v := evaluateHandoverApprovalGate env liveLineageSignature liveUnresolvedConflict att
    v.status = ExternalHandoffStatus.rejected ∧
    v.boundEnvelopeDigest = none ∧
    v.boundTargetBranchId = none ∧
    ApprovalRejectionReason.envelopeNotReady ∈ v.rejectionReasons := by
  apply evaluateHandoverApprovalGate_rejected_of_reason_mem
  have hNe : (env.status != HandoverEnvelopeStatus.readyForApproval) = true := by
    simp [bne_iff_ne, hNotReady]
  simp [detectApprovalRejectionReasons, hNe]

theorem approval_gate_rejects_unresolved_conflict
    {AId HId EId QId BId DId : Type}
    [DecidableEq BId] [DecidableEq DId]
    (env : InvestigationHandoverEnvelope HId EId QId BId DId)
    (liveLineageSignature : List Bool)
    (att : HandoverApprovalAttestation AId BId DId) :
    let v := evaluateHandoverApprovalGate env liveLineageSignature true att
    v.status = ExternalHandoffStatus.rejected ∧
    v.boundEnvelopeDigest = none ∧
    v.boundTargetBranchId = none ∧
    ApprovalRejectionReason.unresolvedConflict ∈ v.rejectionReasons := by
  apply evaluateHandoverApprovalGate_rejected_of_reason_mem
  simp [detectApprovalRejectionReasons]

theorem approval_gate_rejects_bitemporal_toctou_drift
    {AId HId EId QId BId DId : Type}
    [DecidableEq BId] [DecidableEq DId]
    (env : InvestigationHandoverEnvelope HId EId QId BId DId)
    (liveLineageSignature : List Bool)
    (liveUnresolvedConflict : Bool)
    (att : HandoverApprovalAttestation AId BId DId)
    (hDrift : env.sealedLineageSignature ≠ liveLineageSignature) :
    let v := evaluateHandoverApprovalGate env liveLineageSignature liveUnresolvedConflict att
    v.status = ExternalHandoffStatus.rejected ∧
    v.boundEnvelopeDigest = none ∧
    v.boundTargetBranchId = none ∧
    ApprovalRejectionReason.bitemporalToctouDrift ∈ v.rejectionReasons := by
  apply evaluateHandoverApprovalGate_rejected_of_reason_mem
  have hNe : (env.sealedLineageSignature != liveLineageSignature) = true := by
    simp [bne_iff_ne, hDrift]
  simp [detectApprovalRejectionReasons, hNe]

theorem approval_gate_rejects_below_signed_attestation
    {AId HId EId QId BId DId : Type}
    [DecidableEq BId] [DecidableEq DId]
    (env : InvestigationHandoverEnvelope HId EId QId BId DId)
    (liveLineageSignature : List Bool)
    (liveUnresolvedConflict : Bool)
    (att : HandoverApprovalAttestation AId BId DId)
    (hLow : proposerRank att.approverRole < adjudicationTrustFloor) :
    let v := evaluateHandoverApprovalGate env liveLineageSignature liveUnresolvedConflict att
    v.status = ExternalHandoffStatus.rejected ∧
    v.boundEnvelopeDigest = none ∧
    v.boundTargetBranchId = none ∧
    ApprovalRejectionReason.belowSignedAttestationFloor ∈ v.rejectionReasons := by
  apply evaluateHandoverApprovalGate_rejected_of_reason_mem
  have hFalse : decide (adjudicationTrustFloor ≤ proposerRank att.approverRole) = false := by
    simp [decide_eq_false_iff_not]
    omega
  simp [detectApprovalRejectionReasons, hFalse]

theorem approval_gate_rejects_peer_observed_fact
    {AId HId EId QId BId DId : Type}
    [DecidableEq BId] [DecidableEq DId]
    (env : InvestigationHandoverEnvelope HId EId QId BId DId)
    (liveLineageSignature : List Bool)
    (liveUnresolvedConflict : Bool)
    (att : HandoverApprovalAttestation AId BId DId)
    (hRole : att.approverRole = ObservationProposerRole.observedFact) :
    let v := evaluateHandoverApprovalGate env liveLineageSignature liveUnresolvedConflict att
    v.status = ExternalHandoffStatus.rejected ∧
    ApprovalRejectionReason.belowSignedAttestationFloor ∈ v.rejectionReasons := by
  have hLow : proposerRank att.approverRole < adjudicationTrustFloor := by
    rw [hRole]; decide
  have hRej := approval_gate_rejects_below_signed_attestation env liveLineageSignature
    liveUnresolvedConflict att hLow
  exact ⟨hRej.1, hRej.2.2.2⟩

theorem approval_gate_rejects_envelope_digest_mismatch
    {AId HId EId QId BId DId : Type}
    [DecidableEq BId] [DecidableEq DId]
    (env : InvestigationHandoverEnvelope HId EId QId BId DId)
    (liveLineageSignature : List Bool)
    (liveUnresolvedConflict : Bool)
    (att : HandoverApprovalAttestation AId BId DId)
    (hNe : att.envelopeDigest ≠ env.envelopeDigest) :
    let v := evaluateHandoverApprovalGate env liveLineageSignature liveUnresolvedConflict att
    v.status = ExternalHandoffStatus.rejected ∧
    v.boundEnvelopeDigest = none ∧
    v.boundTargetBranchId = none ∧
    ApprovalRejectionReason.envelopeDigestMismatch ∈ v.rejectionReasons := by
  apply evaluateHandoverApprovalGate_rejected_of_reason_mem
  have hBne : (att.envelopeDigest != env.envelopeDigest) = true := by
    simp [bne_iff_ne, hNe]
  simp [detectApprovalRejectionReasons, hBne]

theorem approval_gate_rejects_non_candidate_branch
    {AId HId EId QId BId DId : Type}
    [DecidableEq BId] [DecidableEq DId]
    (env : InvestigationHandoverEnvelope HId EId QId BId DId)
    (liveLineageSignature : List Bool)
    (liveUnresolvedConflict : Bool)
    (att : HandoverApprovalAttestation AId BId DId)
    (hNotCand : env.candidateProposals.any (fun p => p.branchId == att.targetBranchId) = false) :
    let v := evaluateHandoverApprovalGate env liveLineageSignature liveUnresolvedConflict att
    v.status = ExternalHandoffStatus.rejected ∧
    v.boundEnvelopeDigest = none ∧
    v.boundTargetBranchId = none ∧
    ApprovalRejectionReason.targetBranchNotCandidate ∈ v.rejectionReasons := by
  apply evaluateHandoverApprovalGate_rejected_of_reason_mem
  simp [detectApprovalRejectionReasons, hNotCand]

theorem approval_gate_rejects_clock_domain_mismatch
    {AId HId EId QId BId DId : Type}
    [DecidableEq BId] [DecidableEq DId]
    (env : InvestigationHandoverEnvelope HId EId QId BId DId)
    (liveLineageSignature : List Bool)
    (liveUnresolvedConflict : Bool)
    (att : HandoverApprovalAttestation AId BId DId)
    (hNe : att.clockDomain ≠ env.sealedClockDomain) :
    let v := evaluateHandoverApprovalGate env liveLineageSignature liveUnresolvedConflict att
    v.status = ExternalHandoffStatus.rejected ∧
    v.boundEnvelopeDigest = none ∧
    v.boundTargetBranchId = none ∧
    ApprovalRejectionReason.clockDomainMismatch ∈ v.rejectionReasons := by
  apply evaluateHandoverApprovalGate_rejected_of_reason_mem
  have hBne : (att.clockDomain != env.sealedClockDomain) = true := by
    simp [bne_iff_ne, hNe]
  simp [detectApprovalRejectionReasons, hBne]

theorem approval_gate_rejects_cedar_non_permit
    {AId HId EId QId BId DId : Type}
    [DecidableEq BId] [DecidableEq DId]
    (env : InvestigationHandoverEnvelope HId EId QId BId DId)
    (liveLineageSignature : List Bool)
    (liveUnresolvedConflict : Bool)
    (att : HandoverApprovalAttestation AId BId DId)
    (hNoPermit : att.cedarDecision ≠ CedarPolicyDecision.permit) :
    let v := evaluateHandoverApprovalGate env liveLineageSignature liveUnresolvedConflict att
    v.status = ExternalHandoffStatus.rejected ∧
    v.boundEnvelopeDigest = none ∧
    v.boundTargetBranchId = none ∧
    ApprovalRejectionReason.cedarNotPermitted ∈ v.rejectionReasons := by
  apply evaluateHandoverApprovalGate_rejected_of_reason_mem
  have hBne : (att.cedarDecision != CedarPolicyDecision.permit) = true := by
    simp [bne_iff_ne, hNoPermit]
  simp [detectApprovalRejectionReasons, hBne]

theorem approval_gate_never_executes_or_mutates_wal
    {AId HId EId QId BId DId : Type}
    [DecidableEq BId] [DecidableEq DId]
    (env : InvestigationHandoverEnvelope HId EId QId BId DId)
    (liveLineageSignature : List Bool)
    (liveUnresolvedConflict : Bool)
    (att : HandoverApprovalAttestation AId BId DId) :
    let v := evaluateHandoverApprovalGate env liveLineageSignature liveUnresolvedConflict att
    v.walMutated = false ∧
    v.baseWalSnapshot = env.baseWalSnapshot ∧
    v.scope = env.scope ∧
    NonAuthoritative v.inferenceAuthority ∧
    v.inferenceLayerAuthorized = false ∧
    v.runtimeExecuted = false := by
  intro v
  dsimp only [v, evaluateHandoverApprovalGate]
  split
  · exact ⟨rfl, rfl, rfl, zeroAuthorityReceipt_nonAuthoritative, rfl, rfl⟩
  · exact ⟨rfl, rfl, rfl, zeroAuthorityReceipt_nonAuthoritative, rfl, rfl⟩

theorem approval_gate_admits_when_all_guards_satisfied
    {AId HId EId QId BId DId : Type}
    [DecidableEq BId] [DecidableEq DId]
    (env : InvestigationHandoverEnvelope HId EId QId BId DId)
    (liveLineageSignature : List Bool)
    (att : HandoverApprovalAttestation AId BId DId)
    (winId : HId)
    (hReady : env.status = HandoverEnvelopeStatus.readyForApproval)
    (hWin : env.winningHypothesisId = some winId)
    (hNoDrift : env.sealedLineageSignature = liveLineageSignature)
    (hFloor : adjudicationTrustFloor ≤ proposerRank att.approverRole)
    (hDigest : att.envelopeDigest = env.envelopeDigest)
    (hCand : env.candidateProposals.any (fun p => p.branchId == att.targetBranchId) = true)
    (hClock : att.clockDomain = env.sealedClockDomain)
    (hCedar : att.cedarDecision = CedarPolicyDecision.permit) :
    let v := evaluateHandoverApprovalGate env liveLineageSignature false att
    v.status = ExternalHandoffStatus.handoffReady ∧
    v.rejectionReasons = [] ∧
    v.boundEnvelopeDigest = some env.envelopeDigest ∧
    v.boundWinningHypothesisId = some winId ∧
    v.boundTargetBranchId = some att.targetBranchId ∧
    v.boundAttestationId = some att.attestationId ∧
    v.walMutated = false ∧
    NonAuthoritative v.inferenceAuthority ∧
    v.inferenceLayerAuthorized = false ∧
    v.runtimeExecuted = false := by
  intro v
  have hReasons :
      detectApprovalRejectionReasons env liveLineageSignature false att = [] := by
    simp [detectApprovalRejectionReasons, hReady, hNoDrift, hFloor, hDigest, hCand, hClock, hCedar]
  dsimp only [v, evaluateHandoverApprovalGate]
  rw [hReasons, hWin]
  exact ⟨rfl, rfl, rfl, rfl, rfl, rfl, rfl, zeroAuthorityReceipt_nonAuthoritative, rfl, rfl⟩

/-! ## Part 5: Master Stage 25 / Slice 84 Soundness Theorem -/

/-- Master Stage 25 / Slice 84 Soundness Theorem:
    Jointly proves across converged investigation handover envelope sealing and
    external signed-attestation / Cedar approval gate evaluation:
    1. 1-to-1 competing hypothesis preservation (zero single-path collapse).
    2. Bit-for-bit Zone-1 KV-Prefix zero-drift invariance.
    3. Bit-for-bit heuristic invariance against `missingClaimCount` / `modelFitScore`.
    4. Every candidate remediation proposal is strictly `.destructiveRemediation`,
       `candidateProposalOnly = true`, `actionAuthorized = false`, `runtimeExecuted = false`.
    5. The handover envelope is unconditionally non-authoritative, non-executing,
       and WAL-immutable in `ReplayScope.hypothetical forkName`.
    6. The external approval gate unconditionally preserves zero WAL mutation,
       `NonAuthoritative` inference authority, `inferenceLayerAuthorized = false`,
       and `runtimeExecuted = false` — even when emitting `.handoffReady`. -/
theorem converged_handover_envelope_and_approval_boundary_soundness
    {AId BId HId EId QId Obs SId MId DId : Type}
    [DecidableEq BId] [DecidableEq EId] [DecidableEq HId]
    [DecidableEq Obs] [DecidableEq SId] [DecidableEq DId]
    (basePacket : TwoZoneTurnPacket)
    (renderZone2 : List (Zone2HypothesisCard HId EId QId) →
      List (ReadDiscriminatorCandidate BId) → String)
    (baseWalSnapshot : WorkspaceTemporalSnapshot)
    (forkName : String)
    (envelopeDigest : DId)
    (sealOf : EId → EvidenceSeal EId SId)
    (query : BitemporalCoord)
    (mutsBefore mutsPrior mutsLive : List (JournalMutation SId MId))
    (nodes : List (EvidenceNode EId))
    (fuel : Nat)
    (claimsExhaustive : Bool)
    (costOf pairCountOf : BId → Nat)
    (drillDownIdsBefore drillDownIdsLive : List HId)
    (requestedDepth : Nat)
    (newMissing newFit : HId → Nat)
    (branches : List (BoundedBranchProposal BId HId EId Obs))
    (hypotheses : List (CompetingHypothesis HId EId QId))
    (admittedSteps : List (BId × Obs))
    (hasUnresolvedConflict stalePlanDigest : Bool)
    (liveLineageSignatureAtApproval : List Bool)
    (liveUnresolvedConflictAtApproval : Bool)
    (att : HandoverApprovalAttestation AId BId DId) :
    let pktBefore := buildTwoZoneHypothesisTurnPacket basePacket renderZone2 sealOf query
      mutsBefore nodes fuel claimsExhaustive costOf pairCountOf drillDownIdsBefore
      branches hypotheses
    let env := buildConvergedHandoverEnvelope basePacket renderZone2 baseWalSnapshot forkName
      envelopeDigest sealOf query mutsPrior mutsLive nodes fuel claimsExhaustive costOf
      pairCountOf drillDownIdsLive requestedDepth branches hypotheses admittedSteps
      hasUnresolvedConflict stalePlanDigest
    let verdict := evaluateHandoverApprovalGate env liveLineageSignatureAtApproval
      liveUnresolvedConflictAtApproval att
    env.previewPacket.hypothesisCards.length = hypotheses.length ∧
    env.previewPacket.favoredPathCollapsed = false ∧
    env.competingHypothesisCount = hypotheses.length ∧
    pktBefore.zone1PrefixText = env.previewPacket.zone1PrefixText ∧
    buildConvergedHandoverEnvelope basePacket renderZone2 baseWalSnapshot forkName
      envelopeDigest sealOf query mutsPrior mutsLive nodes fuel claimsExhaustive costOf
      pairCountOf drillDownIdsLive requestedDepth branches
      (hypotheses.map (perturbHeuristics newMissing newFit))
      admittedSteps hasUnresolvedConflict stalePlanDigest = env ∧
    (∀ p ∈ env.candidateProposals,
      p.branchKind = BranchKind.destructiveRemediation ∧
      p.candidateProposalOnly = true ∧
      p.actionAuthorized = false ∧
      p.runtimeExecuted = false) ∧
    NonAuthoritative env.authority ∧
    env.actionAuthorized = false ∧
    env.runtimeExecuted = false ∧
    env.walMutated = false ∧
    env.baseWalSnapshot = baseWalSnapshot ∧
    env.scope = ReplayScope.hypothetical forkName ∧
    verdict.walMutated = false ∧
    verdict.baseWalSnapshot = baseWalSnapshot ∧
    verdict.scope = ReplayScope.hypothetical forkName ∧
    NonAuthoritative verdict.inferenceAuthority ∧
    verdict.inferenceLayerAuthorized = false ∧
    verdict.runtimeExecuted = false := by
  intro pktBefore env verdict
  rcases handover_envelope_preserves_all_competing_hypotheses basePacket renderZone2
      baseWalSnapshot forkName envelopeDigest sealOf query mutsPrior mutsLive nodes fuel
      claimsExhaustive costOf pairCountOf drillDownIdsLive requestedDepth branches hypotheses
      admittedSteps hasUnresolvedConflict stalePlanDigest with ⟨hLen, hNoCol, hCompCnt⟩
  have hZ1 := handover_envelope_zone1_zero_drift basePacket renderZone2 baseWalSnapshot forkName
    envelopeDigest sealOf query mutsBefore mutsPrior mutsLive nodes fuel claimsExhaustive costOf
    pairCountOf drillDownIdsBefore drillDownIdsLive requestedDepth branches hypotheses
    admittedSteps hasUnresolvedConflict stalePlanDigest
  have hHeur := handover_envelope_heuristic_invariance basePacket renderZone2 baseWalSnapshot
    forkName envelopeDigest sealOf query mutsPrior mutsLive nodes fuel claimsExhaustive costOf
    pairCountOf drillDownIdsLive requestedDepth newMissing newFit branches hypotheses
    admittedSteps hasUnresolvedConflict stalePlanDigest
  have hCand : ∀ p ∈ env.candidateProposals,
      p.branchKind = BranchKind.destructiveRemediation ∧
      p.candidateProposalOnly = true ∧
      p.actionAuthorized = false ∧
      p.runtimeExecuted = false := fun p hp =>
    handover_envelope_candidate_proposals_strictly_unexecuted basePacket renderZone2
      baseWalSnapshot forkName envelopeDigest sealOf query mutsPrior mutsLive nodes fuel
      claimsExhaustive costOf pairCountOf drillDownIdsLive requestedDepth branches hypotheses
      admittedSteps hasUnresolvedConflict stalePlanDigest p hp
  rcases handover_envelope_always_non_authoritative basePacket renderZone2 baseWalSnapshot
      forkName envelopeDigest sealOf query mutsPrior mutsLive nodes fuel claimsExhaustive costOf
      pairCountOf drillDownIdsLive requestedDepth branches hypotheses admittedSteps
      hasUnresolvedConflict stalePlanDigest with
    ⟨hEnvNonAuth, hEnvNoAct, hEnvNoExec, hEnvWal, hEnvSnap, hEnvScope⟩
  rcases approval_gate_never_executes_or_mutates_wal env liveLineageSignatureAtApproval
      liveUnresolvedConflictAtApproval att with
    ⟨hVerWal, hVerSnap, hVerScope, hVerNonAuth, hVerNoInfAuth, hVerNoExec⟩
  rw [hEnvSnap] at hVerSnap
  rw [hEnvScope] at hVerScope
  exact ⟨hLen, hNoCol, hCompCnt, hZ1, hHeur, hCand, hEnvNonAuth, hEnvNoAct, hEnvNoExec,
         hEnvWal, hEnvSnap, hEnvScope, hVerWal, hVerSnap, hVerScope, hVerNonAuth,
         hVerNoInfAuth, hVerNoExec⟩

end ConvergedHandoverEnvelopeAndApprovalBoundary
