-- SPDX-FileCopyrightText: 2026 tao3k team and Contributors
-- SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

import «79-two-zone-hypothesis-turn-packet-and-l3-escalation-soundness»

/-!
Slice 80 — Read-Discriminator Observation Ingestion, Monotone Bitemporal Evidence
Re-Seal & Two-Zone Competing-Hypothesis Convergence Soundness
(`DiscriminatorObservationIngestionResealAndConvergence`).

Formally proves the Stage 21 closed-loop investigative governance invariants
composing Slice 77 (competing-hypothesis matrix & transitive lineage),
Slice 78 (bitemporal WAL journal projection & read-only discriminator ranking),
and Slice 79 (Two-Zone KV-Prefix-Stable Hypothesis Turn Packet & selective L3):

1. **Trust-Floor Gated Observation Ingestion (Fail-Closed)**:
   - Only `.readDiscriminator` observations in the active clock domain may be
     ingested (`destructive_branch_observation_rejected`,
     `clock_mismatch_observation_rejected`).
   - Elevating an observation into a strong contradiction witness strictly
     requires `proposerRank ≥ observedFactFloor` (`.observedFact` or
     `.signedAttestation`): a `.modelProposal` or `.operatorDraft` claiming
     strong-witness status is rejected fail-closed and NEVER mints a strong
     witness (`untrusted_strong_witness_rejected`,
     `model_proposal_never_mints_strong_witness`).
2. **Monotone Bitemporal Evidence Re-Seal Soundness**:
   - Re-sealing an evidence leaf requires matching evidence ID, matching subject,
     matching clock domain, and non-decreasing `(validTime, knowledgeTime)`
     (`reseal_rejects_clock_domain_mismatch`,
      `reseal_rejects_valid_time_regression`,
      `reseal_rejects_knowledge_time_regression`).
   - A valid re-seal superseding all prior in-cone WAL mutations cleanly heals
     `evidenceConeDirtyB = false` (`valid_reseal_clears_prior_in_cone_mutations`),
     while ANY strictly newer in-cone WAL mutation still invalidates it
     fail-closed (`valid_reseal_still_invalidated_by_subsequent_mutation`), and
     every unrelated evidence seal is preserved unchanged
     (`reseal_preserves_other_evidence_seals`).
3. **Selective Contradiction Attachment Without Single-Path Collapse**:
   - An ingested observation attaches a contradiction ref ONLY to hypotheses
     whose predicted observation disagrees with `observedValue`; every consistent
     competing hypothesis remains completely unchanged and surviving — NEVER
     collapsing to a single favored attack path
     (`consistent_hypothesis_unchanged_by_observation`,
      `mismatched_hypothesis_receives_observation_contradiction`,
      `mismatched_hypothesis_contradicted_when_observed_fact_strong`,
      `consistent_competing_hypotheses_all_preserved`).
4. **Full Closed-Loop Zone-1 KV-Prefix Zero-Drift, Heuristic Invariance &
   Unconditional Zero Authority**:
   - Across `clean turn → WAL invalidation (L3) → observation ingestion &
     bitemporal re-seal → converged Zone-2 turn packet`, `zone1PrefixText` stays
     bit-for-bit identical (`closed_loop_zone1_kv_prefix_zero_drift`), all
     competing hypotheses remain preserved 1-to-1, heuristic perturbations
     (`missingClaimCount`, `modelFitScore`) produce bit-for-bit identical
     packets (`converged_turn_packet_heuristic_invariance`), and zero execution
     authority holds unconditionally
     (`converged_turn_packet_unconditional_non_authority`,
      `discriminator_observation_reseal_convergence_soundness`).
-/

namespace DiscriminatorObservationIngestionResealAndConvergence

open ConsumerLocalImportedAttestationAndTurnPacket
open CompetingHypothesesBranchMatrixAndLineage
open JournalProjectedHypothesisClosureAndDiscriminator
open TwoZoneHypothesisTurnPacketAndL3Escalation

/-! ## Part 1: Trust-Floor Gated Read-Discriminator Observation Admission -/

inductive ObservationProposerRole where
  | modelProposal
  | operatorDraft
  | observedFact
  | signedAttestation
  deriving DecidableEq, Repr

def proposerRank : ObservationProposerRole → Nat
  | .modelProposal => 0
  | .operatorDraft => 1
  | .observedFact => 2
  | .signedAttestation => 3

def observedFactFloor : Nat := 2

structure DiscriminatorObservation (OId BId EId Obs : Type) where
  observationId : OId
  branchId : BId
  branchKind : BranchKind
  evidenceId : EId
  observedValue : Obs
  proposerRole : ObservationProposerRole
  coord : BitemporalCoord
  requestedStrongWitness : Bool
  deriving DecidableEq

/-- Fail-closed admission predicate for a read-discriminator observation:
    - Must originate from a `.readDiscriminator` branch (never destructive).
    - Must match the query clock domain.
    - Strong contradiction witness elevation requires `proposerRank ≥ observedFactFloor`. -/
def observationAdmissibleB {OId BId EId Obs : Type}
    (queryClockDomain : Nat)
    (obs : DiscriminatorObservation OId BId EId Obs) : Bool :=
  (obs.branchKind == .readDiscriminator) &&
  (obs.coord.clockDomain == queryClockDomain) &&
  (!obs.requestedStrongWitness || decide (observedFactFloor ≤ proposerRank obs.proposerRole))

/-- Effective strong-witness bit of an ingested observation:
    never `true` below `observedFactFloor`. -/
def observationEvidenceStrongB {OId BId EId Obs : Type}
    (obs : DiscriminatorObservation OId BId EId Obs) : Bool :=
  obs.requestedStrongWitness && decide (observedFactFloor ≤ proposerRank obs.proposerRole)

theorem destructive_branch_observation_rejected {OId BId EId Obs : Type}
    (queryClockDomain : Nat)
    (obs : DiscriminatorObservation OId BId EId Obs)
    (hDest : obs.branchKind = .destructiveRemediation) :
    observationAdmissibleB queryClockDomain obs = false := by
  simp [observationAdmissibleB, hDest]

theorem clock_mismatch_observation_rejected {OId BId EId Obs : Type}
    (queryClockDomain : Nat)
    (obs : DiscriminatorObservation OId BId EId Obs)
    (hMismatch : obs.coord.clockDomain ≠ queryClockDomain) :
    observationAdmissibleB queryClockDomain obs = false := by
  have hBeq : (obs.coord.clockDomain == queryClockDomain) = false :=
    beq_false_of_ne hMismatch
  simp [observationAdmissibleB, hBeq]

theorem untrusted_strong_witness_rejected {OId BId EId Obs : Type}
    (queryClockDomain : Nat)
    (obs : DiscriminatorObservation OId BId EId Obs)
    (hLowTrust : proposerRank obs.proposerRole < observedFactFloor)
    (hReqStrong : obs.requestedStrongWitness = true) :
    observationAdmissibleB queryClockDomain obs = false := by
  have hNotGe : ¬ (observedFactFloor ≤ proposerRank obs.proposerRole) :=
    Nat.not_le.mpr hLowTrust
  simp [observationAdmissibleB, hReqStrong, hNotGe]

theorem model_proposal_never_mints_strong_witness {OId BId EId Obs : Type}
    (obs : DiscriminatorObservation OId BId EId Obs)
    (hModel : obs.proposerRole = .modelProposal) :
    observationEvidenceStrongB obs = false := by
  simp [observationEvidenceStrongB, hModel, proposerRank, observedFactFloor]

theorem observed_fact_strong_witness_admissible {OId BId EId Obs : Type}
    (queryClockDomain : Nat)
    (obs : DiscriminatorObservation OId BId EId Obs)
    (hRead : obs.branchKind = .readDiscriminator)
    (hDom : obs.coord.clockDomain = queryClockDomain)
    (hTrust : observedFactFloor ≤ proposerRank obs.proposerRole) :
    observationAdmissibleB queryClockDomain obs = true := by
  simp [observationAdmissibleB, hRead, hDom, hTrust]

/-! ## Part 2: Monotone Bitemporal Evidence Re-Seal Soundness -/

structure EvidenceReseal (EId SId : Type) where
  evidenceId : EId
  subject : SId
  resealed : BitemporalCoord
  deriving DecidableEq, Repr

/-- Fail-closed monotonicity & domain-compatibility guard for re-sealing an
    evidence leaf after verified re-observation. -/
def resealValidB {EId SId : Type} [DecidableEq EId] [DecidableEq SId]
    (prior : EvidenceSeal EId SId)
    (r : EvidenceReseal EId SId) : Bool :=
  (r.evidenceId == prior.evidenceId) &&
  (r.subject == prior.subject) &&
  (r.resealed.clockDomain == prior.sealed.clockDomain) &&
  decide (prior.sealed.validTime ≤ r.resealed.validTime) &&
  decide (prior.sealed.knowledgeTime ≤ r.resealed.knowledgeTime)

def applyReseal {EId SId : Type} [DecidableEq EId] [DecidableEq SId]
    (sealOf : EId → EvidenceSeal EId SId)
    (r : EvidenceReseal EId SId)
    (eid : EId) : EvidenceSeal EId SId :=
  if eid == r.evidenceId then
    let prior := sealOf eid
    if resealValidB prior r then
      { evidenceId := eid, subject := r.subject, sealed := r.resealed }
    else
      prior
  else
    sealOf eid

theorem reseal_rejects_clock_domain_mismatch {EId SId : Type}
    [DecidableEq EId] [DecidableEq SId]
    (prior : EvidenceSeal EId SId)
    (r : EvidenceReseal EId SId)
    (hMismatch : r.resealed.clockDomain ≠ prior.sealed.clockDomain) :
    resealValidB prior r = false := by
  have hBeq : (r.resealed.clockDomain == prior.sealed.clockDomain) = false :=
    beq_false_of_ne hMismatch
  simp [resealValidB, hBeq]

theorem reseal_rejects_valid_time_regression {EId SId : Type}
    [DecidableEq EId] [DecidableEq SId]
    (prior : EvidenceSeal EId SId)
    (r : EvidenceReseal EId SId)
    (hBack : r.resealed.validTime < prior.sealed.validTime) :
    resealValidB prior r = false := by
  have hNotLe : ¬ (prior.sealed.validTime ≤ r.resealed.validTime) :=
    Nat.not_le.mpr hBack
  simp [resealValidB, hNotLe]

theorem reseal_rejects_knowledge_time_regression {EId SId : Type}
    [DecidableEq EId] [DecidableEq SId]
    (prior : EvidenceSeal EId SId)
    (r : EvidenceReseal EId SId)
    (hBack : r.resealed.knowledgeTime < prior.sealed.knowledgeTime) :
    resealValidB prior r = false := by
  have hNotLe : ¬ (prior.sealed.knowledgeTime ≤ r.resealed.knowledgeTime) :=
    Nat.not_le.mpr hBack
  simp [resealValidB, hNotLe]

theorem invalid_reseal_leaves_seal_unchanged {EId SId : Type}
    [DecidableEq EId] [DecidableEq SId]
    (sealOf : EId → EvidenceSeal EId SId)
    (r : EvidenceReseal EId SId)
    (hInvalid : resealValidB (sealOf r.evidenceId) r = false)
    (eid : EId) :
    applyReseal sealOf r eid = sealOf eid := by
  unfold applyReseal
  by_cases hEq : eid = r.evidenceId
  · subst hEq
    simp [hInvalid]
  · have hBeq : (eid == r.evidenceId) = false := beq_false_of_ne hEq
    simp [hBeq]

theorem reseal_preserves_other_evidence_seals {EId SId : Type}
    [DecidableEq EId] [DecidableEq SId]
    (sealOf : EId → EvidenceSeal EId SId)
    (r : EvidenceReseal EId SId)
    (eid : EId)
    (hNe : eid ≠ r.evidenceId) :
    applyReseal sealOf r eid = sealOf eid := by
  have hBeq : (eid == r.evidenceId) = false := beq_false_of_ne hNe
  simp [applyReseal, hBeq]

/-- A valid monotone re-seal superseding all prior in-cone WAL mutations on `r.subject`
    cleanly clears `evidenceConeDirtyB` for `r.evidenceId`. -/
theorem valid_reseal_clears_prior_in_cone_mutations {EId SId MId : Type}
    [DecidableEq EId] [DecidableEq SId]
    (sealOf : EId → EvidenceSeal EId SId)
    (r : EvidenceReseal EId SId)
    (query : BitemporalCoord)
    (muts : List (JournalMutation SId MId))
    (hValid : resealValidB (sealOf r.evidenceId) r = true)
    (hDomQ : r.resealed.clockDomain = query.clockDomain)
    (hSupersedes : ∀ m ∈ muts, m.subject = r.subject →
      m.coord.clockDomain = query.clockDomain ∧
      m.coord.validTime ≤ r.resealed.validTime ∧
      m.coord.knowledgeTime ≤ r.resealed.knowledgeTime) :
    evidenceConeDirtyB (applyReseal sealOf r) query muts r.evidenceId = false := by
  unfold evidenceConeDirtyB
  have hSeal : applyReseal sealOf r r.evidenceId =
      { evidenceId := r.evidenceId, subject := r.subject, sealed := r.resealed } := by
    simp [applyReseal, hValid]
  rw [hSeal]
  simp only [hDomQ, bne_self_eq_false, Bool.false_eq_true, ↓reduceIte]
  rw [Bool.eq_false_iff]
  intro hAny
  rw [List.any_eq_true] at hAny
  rcases hAny with ⟨m, hmMem, hmHit⟩
  rw [Bool.and_eq_true] at hmHit
  rcases hmHit with ⟨hSubjBeq, hInv⟩
  have hSubj : m.subject = r.subject := eq_of_beq hSubjBeq
  rcases hSupersedes m hmMem hSubj with ⟨hMDom, hMVt, hMKt⟩
  have hNotLtVt : ¬ (r.resealed.validTime < m.coord.validTime) := Nat.not_lt.mpr hMVt
  have hNotLtKt : ¬ (r.resealed.knowledgeTime < m.coord.knowledgeTime) := Nat.not_lt.mpr hMKt
  simp [mutationInvalidatesConeB, hDomQ, hMDom, hNotLtVt, hNotLtKt] at hInv

/-- Even after a valid re-seal, any subsequent in-cone WAL mutation with strictly
    newer `knowledgeTime` (or `validTime`) still invalidates the re-sealed evidence
    leaf fail-closed. -/
theorem valid_reseal_still_invalidated_by_subsequent_mutation {EId SId MId : Type}
    [DecidableEq EId] [DecidableEq SId]
    (sealOf : EId → EvidenceSeal EId SId)
    (r : EvidenceReseal EId SId)
    (query : BitemporalCoord)
    (muts : List (JournalMutation SId MId))
    (mNew : JournalMutation SId MId)
    (hValid : resealValidB (sealOf r.evidenceId) r = true)
    (hSubj : mNew.subject = r.subject)
    (hDomR : r.resealed.clockDomain = query.clockDomain)
    (hDomM : mNew.coord.clockDomain = query.clockDomain)
    (hVtLe : mNew.coord.validTime ≤ query.validTime)
    (hKtLe : mNew.coord.knowledgeTime ≤ query.knowledgeTime)
    (hNewer : r.resealed.validTime < mNew.coord.validTime ∨
              r.resealed.knowledgeTime < mNew.coord.knowledgeTime) :
    evidenceConeDirtyB (applyReseal sealOf r) query (muts ++ [mNew]) r.evidenceId = true := by
  unfold evidenceConeDirtyB
  have hSeal : applyReseal sealOf r r.evidenceId =
      { evidenceId := r.evidenceId, subject := r.subject, sealed := r.resealed } := by
    simp [applyReseal, hValid]
  rw [hSeal]
  simp only [hDomR, bne_self_eq_false, Bool.false_eq_true, ↓reduceIte]
  rw [List.any_eq_true]
  refine ⟨mNew, by simp, ?_⟩
  rw [Bool.and_eq_true]
  refine ⟨by simp [hSubj], ?_⟩
  unfold mutationInvalidatesConeB
  simp only [hDomR, hDomM, bne_self_eq_false, Bool.or_self, Bool.false_eq_true, ↓reduceIte]
  simp only [Bool.and_eq_true, Bool.or_eq_true, decide_eq_true_eq]
  exact ⟨⟨hVtLe, hKtLe⟩, hNewer⟩

/-! ## Part 3: Selective Contradiction Attachment Without Single-Path Collapse -/

def observationEvidenceNode {OId BId EId Obs : Type}
    (obs : DiscriminatorObservation OId BId EId Obs) : EvidenceNode EId :=
  { id := obs.evidenceId
    premises := []
    retracted := false
    strong := observationEvidenceStrongB obs
    fresh := true }

/-- Attaches an ingested read-discriminator observation as a contradiction ref ONLY
    to hypotheses whose predicted observation disagrees with `obs.observedValue`.
    Every consistent competing hypothesis is preserved unchanged. -/
def attachObservationToHypothesis {BId HId EId QId OId Obs : Type} [DecidableEq Obs]
    (b : BoundedBranchProposal BId HId EId Obs)
    (obs : DiscriminatorObservation OId BId EId Obs)
    (h : CompetingHypothesis HId EId QId) : CompetingHypothesis HId EId QId :=
  if b.predict h.id != obs.observedValue then
    { h with contradictionRefs := obs.evidenceId :: h.contradictionRefs }
  else
    h

def reconcileHypothesesWithObservation {BId HId EId QId OId Obs : Type} [DecidableEq Obs]
    (b : BoundedBranchProposal BId HId EId Obs)
    (obs : DiscriminatorObservation OId BId EId Obs)
    (hypotheses : List (CompetingHypothesis HId EId QId)) :
    List (CompetingHypothesis HId EId QId) :=
  hypotheses.map (attachObservationToHypothesis b obs)

theorem consistent_hypothesis_unchanged_by_observation
    {BId HId EId QId OId Obs : Type} [DecidableEq Obs]
    (b : BoundedBranchProposal BId HId EId Obs)
    (obs : DiscriminatorObservation OId BId EId Obs)
    (h : CompetingHypothesis HId EId QId)
    (hMatch : b.predict h.id = obs.observedValue) :
    attachObservationToHypothesis b obs h = h := by
  simp [attachObservationToHypothesis, hMatch]

theorem mismatched_hypothesis_receives_observation_contradiction
    {BId HId EId QId OId Obs : Type} [DecidableEq Obs]
    (b : BoundedBranchProposal BId HId EId Obs)
    (obs : DiscriminatorObservation OId BId EId Obs)
    (h : CompetingHypothesis HId EId QId)
    (hDisagree : b.predict h.id ≠ obs.observedValue) :
    obs.evidenceId ∈ (attachObservationToHypothesis b obs h).contradictionRefs := by
  have hBne : (b.predict h.id != obs.observedValue) = true := by
    simp [bne, beq_false_of_ne hDisagree]
  simp [attachObservationToHypothesis, hBne]

/-- When an observed-fact strong contradiction witness disagrees with a clean
    hypothesis `h`, `h` transitions deterministically to `.contradictedWithWitness`. -/
theorem mismatched_hypothesis_contradicted_when_observed_fact_strong
    {BId HId EId QId OId Obs : Type} [DecidableEq Obs]
    (lineageInvalid strongLive : EId → Bool)
    (b : BoundedBranchProposal BId HId EId Obs)
    (obs : DiscriminatorObservation OId BId EId Obs)
    (h : CompetingHypothesis HId EId QId)
    (hDisagree : b.predict h.id ≠ obs.observedValue)
    (hNotStale : hypothesisLineageStale lineageInvalid h = false)
    (hStrongLive : strongLive obs.evidenceId = true) :
    hypothesisStatusOf lineageInvalid strongLive (attachObservationToHypothesis b obs h) =
      .contradictedWithWitness := by
  have hBne : (b.predict h.id != obs.observedValue) = true := by
    simp [bne, beq_false_of_ne hDisagree]
  unfold attachObservationToHypothesis
  simp only [hBne, ↓reduceIte]
  unfold hypothesisStatusOf
  have hStaleSame : hypothesisLineageStale lineageInvalid
      { h with contradictionRefs := obs.evidenceId :: h.contradictionRefs } = false := hNotStale
  rw [hStaleSame]
  simp [strongContradictionWitnesses, hStrongLive]

/-- Anti-collapse preservation: if two distinct competing hypotheses `h1, h2` both
    predict `obs.observedValue`, BOTH remain unchanged in the reconciled list and
    total hypothesis cardinality is strictly preserved. -/
theorem consistent_competing_hypotheses_all_preserved
    {BId HId EId QId OId Obs : Type} [DecidableEq Obs]
    (b : BoundedBranchProposal BId HId EId Obs)
    (obs : DiscriminatorObservation OId BId EId Obs)
    (hypotheses : List (CompetingHypothesis HId EId QId))
    (h1 h2 : CompetingHypothesis HId EId QId)
    (hMem1 : h1 ∈ hypotheses)
    (hMem2 : h2 ∈ hypotheses)
    (hMatch1 : b.predict h1.id = obs.observedValue)
    (hMatch2 : b.predict h2.id = obs.observedValue) :
    h1 ∈ reconcileHypothesesWithObservation b obs hypotheses ∧
    h2 ∈ reconcileHypothesesWithObservation b obs hypotheses ∧
    (reconcileHypothesesWithObservation b obs hypotheses).length = hypotheses.length := by
  refine ⟨?_, ?_, List.length_map _⟩
  · rw [reconcileHypothesesWithObservation, List.mem_map]
    exact ⟨h1, hMem1, consistent_hypothesis_unchanged_by_observation b obs h1 hMatch1⟩
  · rw [reconcileHypothesesWithObservation, List.mem_map]
    exact ⟨h2, hMem2, consistent_hypothesis_unchanged_by_observation b obs h2 hMatch2⟩

theorem attachObservationToHypothesis_commutes_with_perturbHeuristics
    {BId HId EId QId OId Obs : Type} [DecidableEq Obs]
    (b : BoundedBranchProposal BId HId EId Obs)
    (obs : DiscriminatorObservation OId BId EId Obs)
    (newMissing newFit : HId → Nat)
    (h : CompetingHypothesis HId EId QId) :
    attachObservationToHypothesis b obs (perturbHeuristics newMissing newFit h) =
    perturbHeuristics newMissing newFit (attachObservationToHypothesis b obs h) := by
  unfold attachObservationToHypothesis perturbHeuristics
  by_cases hDiff : (b.predict h.id != obs.observedValue) = true
  · simp [hDiff]
  · simp [hDiff]

theorem reconcileHypotheses_commutes_with_perturbHeuristics
    {BId HId EId QId OId Obs : Type} [DecidableEq Obs]
    (b : BoundedBranchProposal BId HId EId Obs)
    (obs : DiscriminatorObservation OId BId EId Obs)
    (newMissing newFit : HId → Nat)
    (hypotheses : List (CompetingHypothesis HId EId QId)) :
    reconcileHypothesesWithObservation b obs (hypotheses.map (perturbHeuristics newMissing newFit)) =
    (reconcileHypothesesWithObservation b obs hypotheses).map (perturbHeuristics newMissing newFit) := by
  unfold reconcileHypothesesWithObservation
  rw [List.map_map, List.map_map]
  apply List.map_congr_left
  intro h _
  exact attachObservationToHypothesis_commutes_with_perturbHeuristics b obs newMissing newFit h

/-! ## Part 4: Closed-Loop Converged Two-Zone Turn Packet & Master Soundness -/

/-- Closed-loop TurnPacket composer after ingesting a discriminator observation and
    applying a bitemporal evidence re-seal:
    - Re-seals `sealOf` via `applyReseal` (fail-closed if invalid/regressive/mismatched).
    - When `obs` is admissible and matches branch `obsBranch.id`, appends
      `observationEvidenceNode obs` and reconciles `hypotheses` without collapsing
      consistent competing hypotheses.
    - Delegates directly to Slice 79's `buildTwoZoneHypothesisTurnPacket` so Zone 1
      remains bit-for-bit invariant and zero execution authority holds unconditionally. -/
def buildConvergedObservationTurnPacket
    {BId HId EId QId OId Obs SId MId : Type}
    [DecidableEq BId] [DecidableEq EId] [DecidableEq HId] [DecidableEq Obs] [DecidableEq SId]
    (basePacket : TwoZoneTurnPacket)
    (renderZone2 : List (Zone2HypothesisCard HId EId QId) →
      List (ReadDiscriminatorCandidate BId) → String)
    (sealOf : EId → EvidenceSeal EId SId)
    (reseal : EvidenceReseal EId SId)
    (obsBranch : BoundedBranchProposal BId HId EId Obs)
    (obs : DiscriminatorObservation OId BId EId Obs)
    (query : BitemporalCoord)
    (muts : List (JournalMutation SId MId))
    (nodes : List (EvidenceNode EId))
    (fuel : Nat)
    (claimsExhaustive : Bool)
    (costOf pairCountOf : BId → Nat)
    (drillDownIds : List HId)
    (branches : List (BoundedBranchProposal BId HId EId Obs))
    (hypotheses : List (CompetingHypothesis HId EId QId)) :
    TwoZoneHypothesisTurnPacket HId EId QId BId :=
  let nextSealOf := applyReseal sealOf reseal
  let admitObs := observationAdmissibleB query.clockDomain obs && (obs.branchId == obsBranch.id)
  let nextNodes := if admitObs then observationEvidenceNode obs :: nodes else nodes
  let nextHyps := if admitObs then reconcileHypothesesWithObservation obsBranch obs hypotheses
                  else hypotheses
  buildTwoZoneHypothesisTurnPacket basePacket renderZone2 nextSealOf query muts nextNodes
    fuel claimsExhaustive costOf pairCountOf drillDownIds branches nextHyps

/-- Full Closed-Loop Zone-1 KV-Prefix Zero-Drift Invariance:
    Across clean turn → WAL mutation → read-discriminator observation ingestion &
    bitemporal evidence re-seal → converged Zone-2 turn packet, `zone1PrefixText`
    remains bit-for-bit identical. -/
theorem closed_loop_zone1_kv_prefix_zero_drift
    {BId HId EId QId OId Obs SId MId : Type}
    [DecidableEq BId] [DecidableEq EId] [DecidableEq HId] [DecidableEq Obs] [DecidableEq SId]
    (basePacket : TwoZoneTurnPacket)
    (renderZone2 : List (Zone2HypothesisCard HId EId QId) →
      List (ReadDiscriminatorCandidate BId) → String)
    (sealOf : EId → EvidenceSeal EId SId)
    (reseal : EvidenceReseal EId SId)
    (obsBranch : BoundedBranchProposal BId HId EId Obs)
    (obs : DiscriminatorObservation OId BId EId Obs)
    (query : BitemporalCoord)
    (mutsBefore mutsAfter : List (JournalMutation SId MId))
    (nodes : List (EvidenceNode EId))
    (fuel : Nat)
    (claimsExhaustive : Bool)
    (costOf pairCountOf : BId → Nat)
    (drillDownIdsBefore drillDownIdsAfter : List HId)
    (branches : List (BoundedBranchProposal BId HId EId Obs))
    (hypotheses : List (CompetingHypothesis HId EId QId)) :
    (buildTwoZoneHypothesisTurnPacket basePacket renderZone2 sealOf query mutsBefore nodes
      fuel claimsExhaustive costOf pairCountOf drillDownIdsBefore branches hypotheses).zone1PrefixText =
    (buildConvergedObservationTurnPacket basePacket renderZone2 sealOf reseal obsBranch obs
      query mutsAfter nodes fuel claimsExhaustive costOf pairCountOf drillDownIdsAfter
      branches hypotheses).zone1PrefixText :=
  rfl

theorem converged_turn_packet_preserves_all_competing_hypotheses
    {BId HId EId QId OId Obs SId MId : Type}
    [DecidableEq BId] [DecidableEq EId] [DecidableEq HId] [DecidableEq Obs] [DecidableEq SId]
    (basePacket : TwoZoneTurnPacket)
    (renderZone2 : List (Zone2HypothesisCard HId EId QId) →
      List (ReadDiscriminatorCandidate BId) → String)
    (sealOf : EId → EvidenceSeal EId SId)
    (reseal : EvidenceReseal EId SId)
    (obsBranch : BoundedBranchProposal BId HId EId Obs)
    (obs : DiscriminatorObservation OId BId EId Obs)
    (query : BitemporalCoord)
    (muts : List (JournalMutation SId MId))
    (nodes : List (EvidenceNode EId))
    (fuel : Nat)
    (claimsExhaustive : Bool)
    (costOf pairCountOf : BId → Nat)
    (drillDownIds : List HId)
    (branches : List (BoundedBranchProposal BId HId EId Obs))
    (hypotheses : List (CompetingHypothesis HId EId QId)) :
    let pkt := buildConvergedObservationTurnPacket basePacket renderZone2 sealOf reseal
      obsBranch obs query muts nodes fuel claimsExhaustive costOf pairCountOf drillDownIds
      branches hypotheses
    pkt.hypothesisCards.length = hypotheses.length ∧
    pkt.favoredPathCollapsed = false := by
  intro pkt
  unfold pkt buildConvergedObservationTurnPacket
  dsimp only
  cases hAdmit : (observationAdmissibleB query.clockDomain obs && (obs.branchId == obsBranch.id)) with
  | false =>
      simp only [Bool.false_eq_true, ↓reduceIte]
      rcases every_competing_hypothesis_preserved_in_zone2
          basePacket renderZone2 (applyReseal sealOf reseal) query muts nodes fuel
          claimsExhaustive costOf pairCountOf drillDownIds branches hypotheses with ⟨hLen, _, hNoCol⟩
      exact ⟨hLen, hNoCol⟩
  | true =>
      simp only [↓reduceIte]
      rcases every_competing_hypothesis_preserved_in_zone2
          basePacket renderZone2 (applyReseal sealOf reseal) query muts
          (observationEvidenceNode obs :: nodes) fuel claimsExhaustive costOf pairCountOf
          drillDownIds branches (reconcileHypothesesWithObservation obsBranch obs hypotheses) with
        ⟨hLen, _, hNoCol⟩
      rw [reconcileHypothesesWithObservation, List.length_map] at hLen
      exact ⟨hLen, hNoCol⟩

theorem converged_turn_packet_heuristic_invariance
    {BId HId EId QId OId Obs SId MId : Type}
    [DecidableEq BId] [DecidableEq EId] [DecidableEq HId] [DecidableEq Obs] [DecidableEq SId]
    (basePacket : TwoZoneTurnPacket)
    (renderZone2 : List (Zone2HypothesisCard HId EId QId) →
      List (ReadDiscriminatorCandidate BId) → String)
    (sealOf : EId → EvidenceSeal EId SId)
    (reseal : EvidenceReseal EId SId)
    (obsBranch : BoundedBranchProposal BId HId EId Obs)
    (obs : DiscriminatorObservation OId BId EId Obs)
    (query : BitemporalCoord)
    (muts : List (JournalMutation SId MId))
    (nodes : List (EvidenceNode EId))
    (fuel : Nat)
    (claimsExhaustive : Bool)
    (costOf pairCountOf : BId → Nat)
    (drillDownIds : List HId)
    (newMissing newFit : HId → Nat)
    (branches : List (BoundedBranchProposal BId HId EId Obs))
    (hypotheses : List (CompetingHypothesis HId EId QId)) :
    buildConvergedObservationTurnPacket basePacket renderZone2 sealOf reseal obsBranch obs
      query muts nodes fuel claimsExhaustive costOf pairCountOf drillDownIds branches
      (hypotheses.map (perturbHeuristics newMissing newFit)) =
    buildConvergedObservationTurnPacket basePacket renderZone2 sealOf reseal obsBranch obs
      query muts nodes fuel claimsExhaustive costOf pairCountOf drillDownIds branches
      hypotheses := by
  unfold buildConvergedObservationTurnPacket
  dsimp only
  cases hAdmit : (observationAdmissibleB query.clockDomain obs && (obs.branchId == obsBranch.id)) with
  | false =>
      simp only [Bool.false_eq_true, ↓reduceIte]
      exact zone2_hypothesis_turn_packet_heuristic_invariance
        basePacket renderZone2 (applyReseal sealOf reseal) query muts nodes fuel
        claimsExhaustive costOf pairCountOf drillDownIds newMissing newFit branches hypotheses
  | true =>
      simp only [↓reduceIte]
      rw [reconcileHypotheses_commutes_with_perturbHeuristics]
      exact zone2_hypothesis_turn_packet_heuristic_invariance
        basePacket renderZone2 (applyReseal sealOf reseal) query muts
        (observationEvidenceNode obs :: nodes) fuel claimsExhaustive costOf pairCountOf
        drillDownIds newMissing newFit branches
        (reconcileHypothesesWithObservation obsBranch obs hypotheses)

theorem converged_turn_packet_unconditional_non_authority
    {BId HId EId QId OId Obs SId MId : Type}
    [DecidableEq BId] [DecidableEq EId] [DecidableEq HId] [DecidableEq Obs] [DecidableEq SId]
    (basePacket : TwoZoneTurnPacket)
    (renderZone2 : List (Zone2HypothesisCard HId EId QId) →
      List (ReadDiscriminatorCandidate BId) → String)
    (sealOf : EId → EvidenceSeal EId SId)
    (reseal : EvidenceReseal EId SId)
    (obsBranch : BoundedBranchProposal BId HId EId Obs)
    (obs : DiscriminatorObservation OId BId EId Obs)
    (query : BitemporalCoord)
    (muts : List (JournalMutation SId MId))
    (nodes : List (EvidenceNode EId))
    (fuel : Nat)
    (claimsExhaustive : Bool)
    (costOf pairCountOf : BId → Nat)
    (drillDownIds : List HId)
    (branches : List (BoundedBranchProposal BId HId EId Obs))
    (hypotheses : List (CompetingHypothesis HId EId QId)) :
    let pkt := buildConvergedObservationTurnPacket basePacket renderZone2 sealOf reseal
      obsBranch obs query muts nodes fuel claimsExhaustive costOf pairCountOf drillDownIds
      branches hypotheses
    NonAuthoritative pkt.authority ∧
    pkt.actionAuthorized = false ∧
    (∀ c ∈ pkt.hypothesisCards, NonAuthoritative c.authority) ∧
    (∀ d ∈ pkt.readDiscriminators, NonAuthoritative d.authority) := by
  intro pkt
  unfold pkt buildConvergedObservationTurnPacket
  exact two_zone_hypothesis_turn_packet_non_authoritative _ _ _ _ _ _ _ _ _ _ _ _ _

/-- Master Stage 21 / Slice 80 Soundness Theorem:
    Jointly guarantees closed-loop Zone-1 KV-prefix zero-drift invariance,
    1-to-1 competing-hypothesis preservation without single-path collapse,
    heuristic invariance, and unconditional zero execution authority across
    observation ingestion and bitemporal evidence re-sealing. -/
theorem discriminator_observation_reseal_convergence_soundness
    {BId HId EId QId OId Obs SId MId : Type}
    [DecidableEq BId] [DecidableEq EId] [DecidableEq HId] [DecidableEq Obs] [DecidableEq SId]
    (basePacket : TwoZoneTurnPacket)
    (renderZone2 : List (Zone2HypothesisCard HId EId QId) →
      List (ReadDiscriminatorCandidate BId) → String)
    (sealOf : EId → EvidenceSeal EId SId)
    (reseal : EvidenceReseal EId SId)
    (obsBranch : BoundedBranchProposal BId HId EId Obs)
    (obs : DiscriminatorObservation OId BId EId Obs)
    (query : BitemporalCoord)
    (mutsBefore mutsAfter : List (JournalMutation SId MId))
    (nodes : List (EvidenceNode EId))
    (fuel : Nat)
    (claimsExhaustive : Bool)
    (costOf pairCountOf : BId → Nat)
    (drillDownIdsBefore drillDownIdsAfter : List HId)
    (newMissing newFit : HId → Nat)
    (branches : List (BoundedBranchProposal BId HId EId Obs))
    (hypotheses : List (CompetingHypothesis HId EId QId)) :
    let pktBefore := buildTwoZoneHypothesisTurnPacket basePacket renderZone2 sealOf query
      mutsBefore nodes fuel claimsExhaustive costOf pairCountOf drillDownIdsBefore
      branches hypotheses
    let pktAfter := buildConvergedObservationTurnPacket basePacket renderZone2 sealOf reseal
      obsBranch obs query mutsAfter nodes fuel claimsExhaustive costOf pairCountOf
      drillDownIdsAfter branches hypotheses
    pktBefore.zone1PrefixText = pktAfter.zone1PrefixText ∧
    pktAfter.hypothesisCards.length = hypotheses.length ∧
    pktAfter.favoredPathCollapsed = false ∧
    buildConvergedObservationTurnPacket basePacket renderZone2 sealOf reseal obsBranch obs
      query mutsAfter nodes fuel claimsExhaustive costOf pairCountOf drillDownIdsAfter
      branches (hypotheses.map (perturbHeuristics newMissing newFit)) = pktAfter ∧
    NonAuthoritative pktAfter.authority ∧
    pktAfter.actionAuthorized = false := by
  intro pktBefore pktAfter
  rcases converged_turn_packet_preserves_all_competing_hypotheses
      basePacket renderZone2 sealOf reseal obsBranch obs query mutsAfter nodes fuel
      claimsExhaustive costOf pairCountOf drillDownIdsAfter branches hypotheses with
    ⟨hLen, hNoCol⟩
  rcases converged_turn_packet_unconditional_non_authority
      basePacket renderZone2 sealOf reseal obsBranch obs query mutsAfter nodes fuel
      claimsExhaustive costOf pairCountOf drillDownIdsAfter branches hypotheses with
    ⟨hNonAuth, hNoAct, _, _⟩
  exact ⟨rfl, hLen, hNoCol,
         converged_turn_packet_heuristic_invariance
           basePacket renderZone2 sealOf reseal obsBranch obs query mutsAfter nodes fuel
           claimsExhaustive costOf pairCountOf drillDownIdsAfter newMissing newFit
           branches hypotheses,
         hNonAuth, hNoAct⟩

end DiscriminatorObservationIngestionResealAndConvergence
