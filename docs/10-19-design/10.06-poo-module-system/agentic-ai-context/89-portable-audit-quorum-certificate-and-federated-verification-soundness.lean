-- SPDX-FileCopyrightText: 2026 tao3k team and Contributors
-- SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

import «88-chained-audit-archive-seal-and-auditor-quorum-soundness»

/-!
# Slice 89: Portable Cross-Workspace Audit Quorum Certificate Bundle,
# Zero-WAL Offline Verifier & Federated Multi-Workspace Portfolio Soundness

Formal-Model-First verification of two zero-WAL cross-workspace audit
governance layers built directly on top of Slice 88's `AuditArchiveSealEntry`,
`verifyAuditSealChain`, `IndependentAuditorAttestation`, and
`evaluateAuditorQuorum`:

1. **Portable Audit Quorum Certificate Bundle & Zero-WAL Offline Verifier**
   (`exportAuditQuorumCertificate`, `verifyAuditQuorumCertificateOffline`):
   Packages a workspace's hash-chained audit archive seal ledger (`sealChain`),
   target `targetSealDigest`, `targetClockDomain`, `requiredQuorum`, independent
   auditor attestations (`attestations`), claimed verification summary, and
   content-addressed `claimedCertificateDigest` into a self-contained bundle
   that external auditors or air-gapped verifiers can validate **without ever
   opening any SQLite WAL**.

   Offline verification NEVER trusts claimed booleans or counts: it recomputes
   the cryptographic certificate digest, re-validates the entire seal chain via
   `verifyAuditSealChain`, locates `targetSealDigest` inside `sealChain`,
   re-evaluates `evaluateAuditorQuorum` from raw attestations, enforces
   `.quorumReached`, and rejects any authority-escalation flag.

2. **Federated Cross-Workspace Audit Certificate Portfolio Aggregator**
   (`evaluateFederatedAuditPortfolio`):
   Aggregates and verifies a list of cross-workspace certificates offline under
   an explicit `expectedClockDomain`. Enforces fail-closed rejection on:
   - `emptyPortfolio` (vacuous 0-certificate portfolio never passes)
   - `duplicateWorkspaceConflict` (conflicting certificates for the same workspace)
   - `certificateVerificationFailed` (poisoning even 1 certificate rejects the whole portfolio)
   - `clockDomainInconsistent` (clock-domain drift across workspaces)
   - `authorityEscalationDetected` (any forbidden execution/WAL/auto-auth/retro-auth flag)
   - **Unconditional Non-Authority**: exporting, offline-verifying, or
     federating audit certificates NEVER authorizes tool execution, follow-up
     auto-authorization, retroactive hypothesis authentication, or WAL mutation.
-/

namespace PortableAuditQuorumCertificateAndFederatedVerification

open CompetingHypothesesBranchMatrixAndLineage
open JournalProjectedHypothesisClosureAndDiscriminator
open TwoZoneHypothesisTurnPacketAndL3Escalation
open ConsumerLocalImportedAttestationAndTurnPacket
open DiscriminatorObservationIngestionResealAndConvergence
open TransitiveBitemporalCascadeAndCounterfactualFork
open ConvergedHandoverEnvelopeAndApprovalBoundary
open HandoffTicketRedemptionAndPostExecutionVerification
open TicketRevocationExpiryAndAuditArchiveClosure
open AuditArchiveOfflineVerificationAndCustodyDiff
open ChainedAuditArchiveSealAndAuditorQuorum

private theorem append_eq_nil_iff {α : Type} (xs ys : List α) :
    xs ++ ys = [] ↔ xs = [] ∧ ys = [] := by
  cases xs <;> simp

/-! ## Helper Bridge Lemmas from Slice 88 -/

/-- Every entry in a verified audit seal chain satisfies `sealEntryHasZeroAuthority`. -/
theorem verify_seal_chain_implies_all_zero_authority
    {SId DId : Type} [DecidableEq DId]
    (sealDigestOf : Option DId → ClaimedAuditArchiveSurface DId → DId) :
    ∀ (chain : List (AuditArchiveSealEntry SId DId)),
      verifyAuditSealChain sealDigestOf chain = true →
      chain.all sealEntryHasZeroAuthority = true
  | [], _ => rfl
  | [g], h => by
      simp [verifyAuditSealChain] at h
      simp [h.2]
  | cur :: prev :: rest, h => by
      simp [verifyAuditSealChain] at h
      have hTail := verify_seal_chain_implies_all_zero_authority sealDigestOf (prev :: rest) h.2
      simp [h.1.2, hTail]

/-- Whenever `evaluateAuditorQuorum` reaches `.quorumReached`, no attestation in
    the input list carries an authority-escalation flag. -/
theorem quorum_reached_implies_no_attestation_escalation
    {SId AttId AudId DId : Type} [DecidableEq AudId] [DecidableEq DId]
    (target : AuditArchiveSealEntry SId DId)
    (targetClockDomain : String)
    (requiredQuorum : Nat)
    (atts : List (IndependentAuditorAttestation AttId AudId DId))
    (hReached : (evaluateAuditorQuorum target targetClockDomain requiredQuorum atts).status =
      .quorumReached) :
    atts.any attestationHasAuthorityEscalation = false := by
  by_cases hEsc : atts.any attestationHasAuthorityEscalation = true
  · have hRej :=
      auditor_authority_escalation_fails_closed
        target targetClockDomain requiredQuorum atts hEsc
    have hEq : AuditorQuorumStatus.quorumRejected = .quorumReached := hRej.1.symm.trans hReached
    cases hEq
  · cases hVal : atts.any attestationHasAuthorityEscalation with
    | false => rfl
    | true => exact False.elim (hEsc hVal)

/-! ## Part 1: Portable Audit Quorum Certificate Bundle & Zero-WAL Offline Verifier -/

/-- Outcome of offline zero-WAL verification of an audit quorum certificate bundle. -/
inductive AuditCertificateVerificationStatus where
  | certificateValid
  | certificateInvalid
  deriving DecidableEq, Repr

/-- Explicit fail-closed violation reasons during offline certificate verification. -/
inductive AuditCertificateViolationReason where
  | certificateDigestMismatch
  | emptySealChain
  | invalidSealChain
  | targetSealNotInChain
  | quorumVerdictMismatch
  | quorumNotReached
  | authorityEscalationDetected
  deriving DecidableEq, Repr

/-- Self-contained, content-addressed portable audit quorum certificate bundle
    for cross-workspace or air-gapped external verification. -/
structure AuditQuorumCertificate (CId WId SId AttId AudId DId : Type) where
  certificateId : CId
  workspaceId : WId
  targetSealDigest : DId
  targetClockDomain : String
  requiredQuorum : Nat
  sealChain : List (AuditArchiveSealEntry SId DId)
  attestations : List (IndependentAuditorAttestation AttId AudId DId)
  claimedChainValid : Bool
  claimedQuorumStatus : AuditorQuorumStatus
  claimedValidAuditorCount : Nat
  claimedCertificateDigest : DId
  exportedAt : Nat
  authority : NonAuthorityReceipt
  actionAuthorized : Bool := false
  followUpAutoAuthorized : Bool := false
  retroactiveHypothesisAuthenticated : Bool := false
  runtimeExecuted : Bool := false
  walMutated : Bool := false
  deriving DecidableEq

/-- Deterministic result of verifying a portable audit quorum certificate bundle
    completely offline (zero WAL access). -/
structure AuditCertificateVerificationReport (CId WId AudId DId : Type) where
  status : AuditCertificateVerificationStatus
  violations : List AuditCertificateViolationReason
  certificateId : CId
  workspaceId : WId
  targetSealDigest : DId
  targetClockDomain : String
  recomputedChainValid : Bool
  recomputedQuorumStatus : AuditorQuorumStatus
  recomputedDistinctValidAuditors : List AudId
  recomputedDistinctValidAuditorCount : Nat
  recomputedCertificateDigest : DId
  authority : NonAuthorityReceipt
  actionAuthorized : Bool := false
  followUpAutoAuthorized : Bool := false
  retroactiveHypothesisAuthenticated : Bool := false
  runtimeExecuted : Bool := false
  walMutated : Bool := false
  deriving DecidableEq

/-- Whether a certificate bundle (or any nested seal entry or auditor
    attestation inside it) asserts any forbidden execution, auto-authorization,
    retroactive authentication, or WAL mutation flag. -/
def certificateHasAuthorityEscalation
    {CId WId SId AttId AudId DId : Type}
    (cert : AuditQuorumCertificate CId WId SId AttId AudId DId) : Bool :=
  cert.actionAuthorized ||
  cert.followUpAutoAuthorized ||
  cert.retroactiveHypothesisAuthenticated ||
  cert.runtimeExecuted ||
  cert.walMutated ||
  !(cert.sealChain.all sealEntryHasZeroAuthority) ||
  cert.attestations.any attestationHasAuthorityEscalation

/-- Locate the target sealed audit archive entry in a head-first seal chain. -/
def findTargetSealEntry
    {SId DId : Type} [DecidableEq DId]
    (chain : List (AuditArchiveSealEntry SId DId))
    (targetSealDigest : DId) : Option (AuditArchiveSealEntry SId DId) :=
  chain.find? (fun e => e.sealDigest == targetSealDigest)

/-- Deterministically export a portable, content-addressed audit quorum
    certificate bundle from a workspace's seal chain and independent auditor
    attestations. -/
def exportAuditQuorumCertificate
    {CId WId SId AttId AudId DId : Type} [DecidableEq AudId] [DecidableEq DId]
    (sealDigestOf : Option DId → ClaimedAuditArchiveSurface DId → DId)
    (certDigestOf :
      WId → DId → String → Nat →
      List (AuditArchiveSealEntry SId DId) →
      List (IndependentAuditorAttestation AttId AudId DId) → DId)
    (certificateId : CId)
    (workspaceId : WId)
    (targetSealDigest : DId)
    (targetClockDomain : String)
    (requiredQuorum : Nat)
    (sealChain : List (AuditArchiveSealEntry SId DId))
    (attestations : List (IndependentAuditorAttestation AttId AudId DId))
    (exportedAt : Nat) :
    AuditQuorumCertificate CId WId SId AttId AudId DId :=
  let chainOk : Bool := !sealChain.isEmpty && verifyAuditSealChain sealDigestOf sealChain
  let quorumOpt :=
    (findTargetSealEntry sealChain targetSealDigest).map
      (fun target => evaluateAuditorQuorum target targetClockDomain requiredQuorum attestations)
  let digest :=
    certDigestOf workspaceId targetSealDigest targetClockDomain requiredQuorum
      sealChain attestations
  { certificateId := certificateId
    workspaceId := workspaceId
    targetSealDigest := targetSealDigest
    targetClockDomain := targetClockDomain
    requiredQuorum := requiredQuorum
    sealChain := sealChain
    attestations := attestations
    claimedChainValid := chainOk
    claimedQuorumStatus := (quorumOpt.map (·.status)).getD .quorumRejected
    claimedValidAuditorCount := (quorumOpt.map (·.distinctValidAuditorCount)).getD 0
    claimedCertificateDigest := digest
    exportedAt := exportedAt
    authority := zeroAuthorityReceipt
    actionAuthorized := false
    followUpAutoAuthorized := false
    retroactiveHypothesisAuthenticated := false
    runtimeExecuted := false
    walMutated := false }

/-- Collect all fail-closed violations when verifying a portable audit quorum
    certificate bundle completely offline without trusting any claimed flags. -/
def collectAuditCertificateViolations
    {CId WId SId AttId AudId DId : Type} [DecidableEq AudId] [DecidableEq DId]
    (sealDigestOf : Option DId → ClaimedAuditArchiveSurface DId → DId)
    (certDigestOf :
      WId → DId → String → Nat →
      List (AuditArchiveSealEntry SId DId) →
      List (IndependentAuditorAttestation AttId AudId DId) → DId)
    (cert : AuditQuorumCertificate CId WId SId AttId AudId DId) :
    List AuditCertificateViolationReason :=
  let recomputedDigest :=
    certDigestOf cert.workspaceId cert.targetSealDigest cert.targetClockDomain
      cert.requiredQuorum cert.sealChain cert.attestations
  let chainValid := verifyAuditSealChain sealDigestOf cert.sealChain
  (if cert.claimedCertificateDigest == recomputedDigest then []
   else [.certificateDigestMismatch]) ++
  (if !cert.sealChain.isEmpty then [] else [.emptySealChain]) ++
  (if chainValid then [] else [.invalidSealChain]) ++
  (match findTargetSealEntry cert.sealChain cert.targetSealDigest with
   | none => [.targetSealNotInChain]
   | some target =>
       let q := evaluateAuditorQuorum target cert.targetClockDomain cert.requiredQuorum
         cert.attestations
       (if cert.claimedChainValid == (!cert.sealChain.isEmpty && chainValid) &&
           cert.claimedQuorumStatus == q.status &&
           cert.claimedValidAuditorCount == q.distinctValidAuditorCount
        then []
        else [.quorumVerdictMismatch]) ++
       (if q.status == .quorumReached then [] else [.quorumNotReached])) ++
  (if !certificateHasAuthorityEscalation cert then []
   else [.authorityEscalationDetected])

/-- Deterministically verify a portable audit quorum certificate bundle
    completely offline (zero WAL access). -/
def verifyAuditQuorumCertificateOffline
    {CId WId SId AttId AudId DId : Type} [DecidableEq AudId] [DecidableEq DId]
    (sealDigestOf : Option DId → ClaimedAuditArchiveSurface DId → DId)
    (certDigestOf :
      WId → DId → String → Nat →
      List (AuditArchiveSealEntry SId DId) →
      List (IndependentAuditorAttestation AttId AudId DId) → DId)
    (cert : AuditQuorumCertificate CId WId SId AttId AudId DId) :
    AuditCertificateVerificationReport CId WId AudId DId :=
  let recomputedDigest :=
    certDigestOf cert.workspaceId cert.targetSealDigest cert.targetClockDomain
      cert.requiredQuorum cert.sealChain cert.attestations
  let chainValid := !cert.sealChain.isEmpty && verifyAuditSealChain sealDigestOf cert.sealChain
  let violations := collectAuditCertificateViolations sealDigestOf certDigestOf cert
  let quorumOpt :=
    (findTargetSealEntry cert.sealChain cert.targetSealDigest).map
      (fun target => evaluateAuditorQuorum target cert.targetClockDomain
        cert.requiredQuorum cert.attestations)
  let status : AuditCertificateVerificationStatus :=
    match violations with
    | [] => .certificateValid
    | _ :: _ => .certificateInvalid
  { status := status
    violations := violations
    certificateId := cert.certificateId
    workspaceId := cert.workspaceId
    targetSealDigest := cert.targetSealDigest
    targetClockDomain := cert.targetClockDomain
    recomputedChainValid := chainValid
    recomputedQuorumStatus := (quorumOpt.map (·.status)).getD .quorumRejected
    recomputedDistinctValidAuditors := (quorumOpt.map (·.distinctValidAuditors)).getD []
    recomputedDistinctValidAuditorCount := (quorumOpt.map (·.distinctValidAuditorCount)).getD 0
    recomputedCertificateDigest := recomputedDigest
    authority := zeroAuthorityReceipt
    actionAuthorized := false
    followUpAutoAuthorized := false
    retroactiveHypothesisAuthenticated := false
    runtimeExecuted := false
    walMutated := false }

/-- Completeness: exporting a certificate from a non-empty valid seal chain
    containing `target` with a `.quorumReached` Slice 88 quorum verdict verifies
    `.certificateValid` offline with zero violations and zero authority. -/
theorem export_valid_quorum_certificate_verifies_offline
    {CId WId SId AttId AudId DId : Type} [DecidableEq AudId] [DecidableEq DId]
    (sealDigestOf : Option DId → ClaimedAuditArchiveSurface DId → DId)
    (certDigestOf :
      WId → DId → String → Nat →
      List (AuditArchiveSealEntry SId DId) →
      List (IndependentAuditorAttestation AttId AudId DId) → DId)
    (certificateId : CId)
    (workspaceId : WId)
    (targetSealDigest : DId)
    (targetClockDomain : String)
    (requiredQuorum : Nat)
    (sealChain : List (AuditArchiveSealEntry SId DId))
    (attestations : List (IndependentAuditorAttestation AttId AudId DId))
    (exportedAt : Nat)
    (target : AuditArchiveSealEntry SId DId)
    (hNonEmpty : sealChain.isEmpty = false)
    (hChain : verifyAuditSealChain sealDigestOf sealChain = true)
    (hFind : findTargetSealEntry sealChain targetSealDigest = some target)
    (hQuorum : (evaluateAuditorQuorum target targetClockDomain requiredQuorum attestations).status =
      .quorumReached) :
    let cert := exportAuditQuorumCertificate sealDigestOf certDigestOf
      certificateId workspaceId targetSealDigest targetClockDomain requiredQuorum
      sealChain attestations exportedAt
    let rep := verifyAuditQuorumCertificateOffline sealDigestOf certDigestOf cert
    rep.status = .certificateValid ∧
    rep.violations = [] ∧
    rep.recomputedChainValid = true ∧
    rep.recomputedQuorumStatus = .quorumReached ∧
    NonAuthoritative rep.authority ∧
    rep.actionAuthorized = false ∧
    rep.followUpAutoAuthorized = false ∧
    rep.retroactiveHypothesisAuthenticated = false ∧
    rep.runtimeExecuted = false ∧
    rep.walMutated = false := by
  intro cert rep
  have hAllZero : sealChain.all sealEntryHasZeroAuthority = true :=
    verify_seal_chain_implies_all_zero_authority sealDigestOf sealChain hChain
  have hNoEsc : attestations.any attestationHasAuthorityEscalation = false :=
    quorum_reached_implies_no_attestation_escalation target targetClockDomain requiredQuorum
      attestations hQuorum
  have hViol : collectAuditCertificateViolations sealDigestOf certDigestOf cert = [] := by
    simp [cert, exportAuditQuorumCertificate, collectAuditCertificateViolations,
      certificateHasAuthorityEscalation, hNonEmpty, hChain, hFind, hQuorum, hAllZero, hNoEsc]
  simp only [rep, verifyAuditQuorumCertificateOffline, hViol]
  simp [cert, exportAuditQuorumCertificate, hNonEmpty, hChain, hFind, hQuorum,
    zeroAuthorityReceipt_nonAuthoritative]

/-- Soundness: offline `.certificateValid` strictly guarantees matching
    certificate digest, non-empty valid seal chain, membership of `target` in
    `sealChain`, recomputed `.quorumReached` verdict, matching claimed status,
    and zero authority escalation. -/
theorem certificate_valid_soundness
    {CId WId SId AttId AudId DId : Type} [DecidableEq AudId] [DecidableEq DId]
    (sealDigestOf : Option DId → ClaimedAuditArchiveSurface DId → DId)
    (certDigestOf :
      WId → DId → String → Nat →
      List (AuditArchiveSealEntry SId DId) →
      List (IndependentAuditorAttestation AttId AudId DId) → DId)
    (cert : AuditQuorumCertificate CId WId SId AttId AudId DId)
    (hValid : (verifyAuditQuorumCertificateOffline sealDigestOf certDigestOf cert).status =
      .certificateValid) :
    (verifyAuditQuorumCertificateOffline sealDigestOf certDigestOf cert).violations = [] ∧
    cert.claimedCertificateDigest =
      certDigestOf cert.workspaceId cert.targetSealDigest cert.targetClockDomain
        cert.requiredQuorum cert.sealChain cert.attestations ∧
    cert.sealChain.isEmpty = false ∧
    verifyAuditSealChain sealDigestOf cert.sealChain = true ∧
    (∃ target,
      findTargetSealEntry cert.sealChain cert.targetSealDigest = some target ∧
      (evaluateAuditorQuorum target cert.targetClockDomain cert.requiredQuorum
        cert.attestations).status = .quorumReached ∧
      cert.claimedQuorumStatus = .quorumReached) ∧
    certificateHasAuthorityEscalation cert = false := by
  have hNil : collectAuditCertificateViolations sealDigestOf certDigestOf cert = [] := by
    cases hV : collectAuditCertificateViolations sealDigestOf certDigestOf cert with
    | nil => rfl
    | cons v vs =>
        simp [verifyAuditQuorumCertificateOffline, hV] at hValid
  have hVRep : (verifyAuditQuorumCertificateOffline sealDigestOf certDigestOf cert).violations = [] := by
    simp [verifyAuditQuorumCertificateOffline, hNil]
  unfold collectAuditCertificateViolations at hNil
  dsimp only at hNil
  rw [append_eq_nil_iff, append_eq_nil_iff, append_eq_nil_iff, append_eq_nil_iff] at hNil
  rcases hNil with ⟨⟨⟨⟨hDig, hNonEmpty⟩, hChain⟩, hFindPart⟩, hEsc⟩
  have hDigEq : cert.claimedCertificateDigest =
      certDigestOf cert.workspaceId cert.targetSealDigest cert.targetClockDomain
        cert.requiredQuorum cert.sealChain cert.attestations := by
    by_cases h : cert.claimedCertificateDigest =
        certDigestOf cert.workspaceId cert.targetSealDigest cert.targetClockDomain
          cert.requiredQuorum cert.sealChain cert.attestations
    · exact h
    · simp [h] at hDig
  have hNonEmptyEq : cert.sealChain.isEmpty = false := by
    cases hE : cert.sealChain.isEmpty with
    | false => rfl
    | true => simp [hE] at hNonEmpty
  have hChainEq : verifyAuditSealChain sealDigestOf cert.sealChain = true := by
    cases hC : verifyAuditSealChain sealDigestOf cert.sealChain with
    | true => rfl
    | false => simp [hC] at hChain
  have hEscEq : certificateHasAuthorityEscalation cert = false := by
    cases hA : certificateHasAuthorityEscalation cert with
    | false => rfl
    | true => simp [hA] at hEsc
  have hTarget : ∃ target,
      findTargetSealEntry cert.sealChain cert.targetSealDigest = some target ∧
      (evaluateAuditorQuorum target cert.targetClockDomain cert.requiredQuorum
        cert.attestations).status = .quorumReached ∧
      cert.claimedQuorumStatus = .quorumReached := by
    cases hF : findTargetSealEntry cert.sealChain cert.targetSealDigest with
    | none =>
        simp [hF] at hFindPart
    | some target =>
        simp only [hF] at hFindPart
        rw [append_eq_nil_iff] at hFindPart
        rcases hFindPart with ⟨hMatch, hReached⟩
        have hQReached :
            (evaluateAuditorQuorum target cert.targetClockDomain cert.requiredQuorum
              cert.attestations).status = .quorumReached := by
          by_cases hQ : (evaluateAuditorQuorum target cert.targetClockDomain cert.requiredQuorum
              cert.attestations).status = .quorumReached
          · exact hQ
          · simp [hQ] at hReached
        have hClaimed : cert.claimedQuorumStatus = .quorumReached := by
          by_cases hM :
              (cert.claimedChainValid == (!cert.sealChain.isEmpty &&
                verifyAuditSealChain sealDigestOf cert.sealChain) &&
               cert.claimedQuorumStatus ==
                 (evaluateAuditorQuorum target cert.targetClockDomain cert.requiredQuorum
                   cert.attestations).status &&
               cert.claimedValidAuditorCount ==
                 (evaluateAuditorQuorum target cert.targetClockDomain cert.requiredQuorum
                   cert.attestations).distinctValidAuditorCount) = true
          · simp [hQReached] at hM
            exact hM.1.2
          · simp [hM] at hMatch
        exact ⟨target, rfl, hQReached, hClaimed⟩
  exact ⟨hVRep, hDigEq, hNonEmptyEq, hChainEq, hTarget, hEscEq⟩

/-- Adversarial Negative 1: forging or tampering with `claimedCertificateDigest`
    fails offline verification closed with `.certificateDigestMismatch`. -/
theorem forged_certificate_digest_fails_offline_verification
    {CId WId SId AttId AudId DId : Type} [DecidableEq AudId] [DecidableEq DId]
    (sealDigestOf : Option DId → ClaimedAuditArchiveSurface DId → DId)
    (certDigestOf :
      WId → DId → String → Nat →
      List (AuditArchiveSealEntry SId DId) →
      List (IndependentAuditorAttestation AttId AudId DId) → DId)
    (cert : AuditQuorumCertificate CId WId SId AttId AudId DId)
    (hNe : cert.claimedCertificateDigest ≠
      certDigestOf cert.workspaceId cert.targetSealDigest cert.targetClockDomain
        cert.requiredQuorum cert.sealChain cert.attestations) :
    let rep := verifyAuditQuorumCertificateOffline sealDigestOf certDigestOf cert
    rep.status = .certificateInvalid ∧
    AuditCertificateViolationReason.certificateDigestMismatch ∈ rep.violations := by
  intro rep
  have hMem :
      AuditCertificateViolationReason.certificateDigestMismatch ∈
        collectAuditCertificateViolations sealDigestOf certDigestOf cert := by
    simp [collectAuditCertificateViolations, hNe]
  have hNonNil :
      collectAuditCertificateViolations sealDigestOf certDigestOf cert ≠ [] := by
    intro hNil
    rw [hNil] at hMem
    simp at hMem
  cases hV : collectAuditCertificateViolations sealDigestOf certDigestOf cert with
  | nil => exact False.elim (hNonNil hV)
  | cons v vs =>
      have hMem' : AuditCertificateViolationReason.certificateDigestMismatch ∈ v :: vs := by
        rw [← hV]; exact hMem
      simp [rep, verifyAuditQuorumCertificateOffline, hV, hMem']

/-- Adversarial Negative 2: any certificate carrying a tampered or broken
    `sealChain` fails offline verification closed with `.invalidSealChain`. -/
theorem tampered_seal_chain_fails_offline_verification
    {CId WId SId AttId AudId DId : Type} [DecidableEq AudId] [DecidableEq DId]
    (sealDigestOf : Option DId → ClaimedAuditArchiveSurface DId → DId)
    (certDigestOf :
      WId → DId → String → Nat →
      List (AuditArchiveSealEntry SId DId) →
      List (IndependentAuditorAttestation AttId AudId DId) → DId)
    (cert : AuditQuorumCertificate CId WId SId AttId AudId DId)
    (hBadChain : verifyAuditSealChain sealDigestOf cert.sealChain = false) :
    let rep := verifyAuditQuorumCertificateOffline sealDigestOf certDigestOf cert
    rep.status = .certificateInvalid ∧
    AuditCertificateViolationReason.invalidSealChain ∈ rep.violations := by
  intro rep
  have hMem :
      AuditCertificateViolationReason.invalidSealChain ∈
        collectAuditCertificateViolations sealDigestOf certDigestOf cert := by
    simp [collectAuditCertificateViolations, hBadChain]
  have hNonNil :
      collectAuditCertificateViolations sealDigestOf certDigestOf cert ≠ [] := by
    intro hNil
    rw [hNil] at hMem
    simp at hMem
  cases hV : collectAuditCertificateViolations sealDigestOf certDigestOf cert with
  | nil => exact False.elim (hNonNil hV)
  | cons v vs =>
      have hMem' : AuditCertificateViolationReason.invalidSealChain ∈ v :: vs := by
        rw [← hV]; exact hMem
      simp [rep, verifyAuditQuorumCertificateOffline, hV, hMem']

/-- Adversarial Negative 3: a certificate whose `targetSealDigest` is absent
    from `sealChain` fails offline verification closed with `.targetSealNotInChain`. -/
theorem missing_target_seal_fails_offline_verification
    {CId WId SId AttId AudId DId : Type} [DecidableEq AudId] [DecidableEq DId]
    (sealDigestOf : Option DId → ClaimedAuditArchiveSurface DId → DId)
    (certDigestOf :
      WId → DId → String → Nat →
      List (AuditArchiveSealEntry SId DId) →
      List (IndependentAuditorAttestation AttId AudId DId) → DId)
    (cert : AuditQuorumCertificate CId WId SId AttId AudId DId)
    (hMissing : findTargetSealEntry cert.sealChain cert.targetSealDigest = none) :
    let rep := verifyAuditQuorumCertificateOffline sealDigestOf certDigestOf cert
    rep.status = .certificateInvalid ∧
    AuditCertificateViolationReason.targetSealNotInChain ∈ rep.violations := by
  intro rep
  have hMem :
      AuditCertificateViolationReason.targetSealNotInChain ∈
        collectAuditCertificateViolations sealDigestOf certDigestOf cert := by
    simp [collectAuditCertificateViolations, hMissing]
  have hNonNil :
      collectAuditCertificateViolations sealDigestOf certDigestOf cert ≠ [] := by
    intro hNil
    rw [hNil] at hMem
    simp at hMem
  cases hV : collectAuditCertificateViolations sealDigestOf certDigestOf cert with
  | nil => exact False.elim (hNonNil hV)
  | cons v vs =>
      have hMem' : AuditCertificateViolationReason.targetSealNotInChain ∈ v :: vs := by
        rw [← hV]; exact hMem
      simp [rep, verifyAuditQuorumCertificateOffline, hV, hMem']

/-- Adversarial Negative 4: forging `claimedQuorumStatus := .quorumReached`
    (e.g. over Sybil duplicate or low-trust attestations) cannot fool offline
    verification — recomputation fails closed with `.quorumNotReached`. -/
theorem forged_claimed_quorum_status_fails_offline_verification
    {CId WId SId AttId AudId DId : Type} [DecidableEq AudId] [DecidableEq DId]
    (sealDigestOf : Option DId → ClaimedAuditArchiveSurface DId → DId)
    (certDigestOf :
      WId → DId → String → Nat →
      List (AuditArchiveSealEntry SId DId) →
      List (IndependentAuditorAttestation AttId AudId DId) → DId)
    (cert : AuditQuorumCertificate CId WId SId AttId AudId DId)
    (target : AuditArchiveSealEntry SId DId)
    (hFind : findTargetSealEntry cert.sealChain cert.targetSealDigest = some target)
    (hNotReached :
      (evaluateAuditorQuorum target cert.targetClockDomain cert.requiredQuorum
        cert.attestations).status ≠ .quorumReached) :
    let rep := verifyAuditQuorumCertificateOffline sealDigestOf certDigestOf cert
    rep.status = .certificateInvalid ∧
    AuditCertificateViolationReason.quorumNotReached ∈ rep.violations := by
  intro rep
  have hMem :
      AuditCertificateViolationReason.quorumNotReached ∈
        collectAuditCertificateViolations sealDigestOf certDigestOf cert := by
    simp [collectAuditCertificateViolations, hFind, hNotReached]
  have hNonNil :
      collectAuditCertificateViolations sealDigestOf certDigestOf cert ≠ [] := by
    intro hNil
    rw [hNil] at hMem
    simp at hMem
  cases hV : collectAuditCertificateViolations sealDigestOf certDigestOf cert with
  | nil => exact False.elim (hNonNil hV)
  | cons v vs =>
      have hMem' : AuditCertificateViolationReason.quorumNotReached ∈ v :: vs := by
        rw [← hV]; exact hMem
      simp [rep, verifyAuditQuorumCertificateOffline, hV, hMem']

/-- Adversarial Negative 5: any authority-escalation flag on the certificate,
    its seal entries, or its attestations fails offline verification closed with
    `.authorityEscalationDetected`. -/
theorem certificate_authority_escalation_fails_offline_verification
    {CId WId SId AttId AudId DId : Type} [DecidableEq AudId] [DecidableEq DId]
    (sealDigestOf : Option DId → ClaimedAuditArchiveSurface DId → DId)
    (certDigestOf :
      WId → DId → String → Nat →
      List (AuditArchiveSealEntry SId DId) →
      List (IndependentAuditorAttestation AttId AudId DId) → DId)
    (cert : AuditQuorumCertificate CId WId SId AttId AudId DId)
    (hEsc : certificateHasAuthorityEscalation cert = true) :
    let rep := verifyAuditQuorumCertificateOffline sealDigestOf certDigestOf cert
    rep.status = .certificateInvalid ∧
    AuditCertificateViolationReason.authorityEscalationDetected ∈ rep.violations := by
  intro rep
  have hMem :
      AuditCertificateViolationReason.authorityEscalationDetected ∈
        collectAuditCertificateViolations sealDigestOf certDigestOf cert := by
    simp [collectAuditCertificateViolations, hEsc]
  have hNonNil :
      collectAuditCertificateViolations sealDigestOf certDigestOf cert ≠ [] := by
    intro hNil
    rw [hNil] at hMem
    simp at hMem
  cases hV : collectAuditCertificateViolations sealDigestOf certDigestOf cert with
  | nil => exact False.elim (hNonNil hV)
  | cons v vs =>
      have hMem' : AuditCertificateViolationReason.authorityEscalationDetected ∈ v :: vs := by
        rw [← hV]; exact hMem
      simp [rep, verifyAuditQuorumCertificateOffline, hV, hMem']

/-- Unconditional Non-Authority for exporting an audit quorum certificate. -/
theorem export_certificate_always_non_authoritative
    {CId WId SId AttId AudId DId : Type} [DecidableEq AudId] [DecidableEq DId]
    (sealDigestOf : Option DId → ClaimedAuditArchiveSurface DId → DId)
    (certDigestOf :
      WId → DId → String → Nat →
      List (AuditArchiveSealEntry SId DId) →
      List (IndependentAuditorAttestation AttId AudId DId) → DId)
    (certificateId : CId)
    (workspaceId : WId)
    (targetSealDigest : DId)
    (targetClockDomain : String)
    (requiredQuorum : Nat)
    (sealChain : List (AuditArchiveSealEntry SId DId))
    (attestations : List (IndependentAuditorAttestation AttId AudId DId))
    (exportedAt : Nat) :
    let cert := exportAuditQuorumCertificate sealDigestOf certDigestOf
      certificateId workspaceId targetSealDigest targetClockDomain requiredQuorum
      sealChain attestations exportedAt
    NonAuthoritative cert.authority ∧
    cert.actionAuthorized = false ∧
    cert.followUpAutoAuthorized = false ∧
    cert.retroactiveHypothesisAuthenticated = false ∧
    cert.runtimeExecuted = false ∧
    cert.walMutated = false := by
  exact ⟨zeroAuthorityReceipt_nonAuthoritative, rfl, rfl, rfl, rfl, rfl⟩

/-- Unconditional Non-Authority for offline certificate verification. -/
theorem verify_certificate_always_non_authoritative
    {CId WId SId AttId AudId DId : Type} [DecidableEq AudId] [DecidableEq DId]
    (sealDigestOf : Option DId → ClaimedAuditArchiveSurface DId → DId)
    (certDigestOf :
      WId → DId → String → Nat →
      List (AuditArchiveSealEntry SId DId) →
      List (IndependentAuditorAttestation AttId AudId DId) → DId)
    (cert : AuditQuorumCertificate CId WId SId AttId AudId DId) :
    let rep := verifyAuditQuorumCertificateOffline sealDigestOf certDigestOf cert
    NonAuthoritative rep.authority ∧
    rep.actionAuthorized = false ∧
    rep.followUpAutoAuthorized = false ∧
    rep.retroactiveHypothesisAuthenticated = false ∧
    rep.runtimeExecuted = false ∧
    rep.walMutated = false := by
  exact ⟨zeroAuthorityReceipt_nonAuthoritative, rfl, rfl, rfl, rfl, rfl⟩

/-! ## Part 2: Federated Cross-Workspace Audit Certificate Portfolio Aggregator -/

/-- Outcome of evaluating a federated cross-workspace portfolio of portable
    audit quorum certificates completely offline. -/
inductive FederatedAuditPortfolioStatus where
  | allCertificatesVerified
  | portfolioRejected
  deriving DecidableEq, Repr

/-- Explicit fail-closed violation reasons for federated portfolio evaluation. -/
inductive FederatedPortfolioViolation where
  | emptyPortfolio
  | duplicateWorkspaceConflict
  | certificateVerificationFailed
  | clockDomainInconsistent
  | authorityEscalationDetected
  deriving DecidableEq, Repr

/-- Deterministic report of evaluating a federated cross-workspace audit
    certificate portfolio offline (zero WAL access). -/
structure FederatedAuditPortfolioReport (CId WId AudId DId : Type) where
  status : FederatedAuditPortfolioStatus
  violations : List FederatedPortfolioViolation
  expectedClockDomain : String
  certificateCount : Nat
  verifiedCertificateCount : Nat
  failedCertificateCount : Nat
  distinctWorkspaceIds : List WId
  certificateReports : List (AuditCertificateVerificationReport CId WId AudId DId)
  authority : NonAuthorityReceipt
  actionAuthorized : Bool := false
  followUpAutoAuthorized : Bool := false
  retroactiveHypothesisAuthenticated : Bool := false
  runtimeExecuted : Bool := false
  walMutated : Bool := false
  deriving DecidableEq

/-- Deduplicate workspace IDs preserving order. -/
def dedupWorkspaceIds {WId : Type} [DecidableEq WId] : List WId → List WId
  | [] => []
  | w :: rest =>
      let tail := dedupWorkspaceIds rest
      if w ∈ tail then tail else w :: tail

/-- Check whether two certificates in a portfolio belong to the same
    `workspaceId` but carry conflicting `claimedCertificateDigest` or
    `targetSealDigest` values. -/
def certificatesWorkspaceConflict
    {CId WId SId AttId AudId DId : Type} [DecidableEq WId] [DecidableEq DId]
    (a b : AuditQuorumCertificate CId WId SId AttId AudId DId) : Bool :=
  a.workspaceId == b.workspaceId &&
  (a.claimedCertificateDigest != b.claimedCertificateDigest ||
   a.targetSealDigest != b.targetSealDigest ||
   a.targetClockDomain != b.targetClockDomain)

/-- Check whether any pair of certificates in a portfolio exhibits a
    duplicate-workspace conflict. -/
def hasDuplicateWorkspaceConflict
    {CId WId SId AttId AudId DId : Type} [DecidableEq WId] [DecidableEq DId]
    (certs : List (AuditQuorumCertificate CId WId SId AttId AudId DId)) : Bool :=
  certs.any (fun a => certs.any (fun b => certificatesWorkspaceConflict a b))

/-- Collect all fail-closed violations for a federated cross-workspace audit
    certificate portfolio. -/
def collectFederatedPortfolioViolations
    {CId WId SId AttId AudId DId : Type}
    [DecidableEq WId] [DecidableEq AudId] [DecidableEq DId]
    (sealDigestOf : Option DId → ClaimedAuditArchiveSurface DId → DId)
    (certDigestOf :
      WId → DId → String → Nat →
      List (AuditArchiveSealEntry SId DId) →
      List (IndependentAuditorAttestation AttId AudId DId) → DId)
    (expectedClockDomain : String)
    (certs : List (AuditQuorumCertificate CId WId SId AttId AudId DId)) :
    List FederatedPortfolioViolation :=
  let reports := certs.map (verifyAuditQuorumCertificateOffline sealDigestOf certDigestOf)
  (if !certs.isEmpty then [] else [.emptyPortfolio]) ++
  (if !hasDuplicateWorkspaceConflict certs then [] else [.duplicateWorkspaceConflict]) ++
  (if reports.all (fun r => r.status == .certificateValid) then []
   else [.certificateVerificationFailed]) ++
  (if certs.all (fun c => c.targetClockDomain == expectedClockDomain) then []
   else [.clockDomainInconsistent]) ++
  (if !certs.any certificateHasAuthorityEscalation then []
   else [.authorityEscalationDetected])

/-- Deterministically evaluate a federated cross-workspace portfolio of portable
    audit quorum certificates completely offline (zero WAL access). -/
def evaluateFederatedAuditPortfolio
    {CId WId SId AttId AudId DId : Type}
    [DecidableEq WId] [DecidableEq AudId] [DecidableEq DId]
    (sealDigestOf : Option DId → ClaimedAuditArchiveSurface DId → DId)
    (certDigestOf :
      WId → DId → String → Nat →
      List (AuditArchiveSealEntry SId DId) →
      List (IndependentAuditorAttestation AttId AudId DId) → DId)
    (expectedClockDomain : String)
    (certs : List (AuditQuorumCertificate CId WId SId AttId AudId DId)) :
    FederatedAuditPortfolioReport CId WId AudId DId :=
  let reports := certs.map (verifyAuditQuorumCertificateOffline sealDigestOf certDigestOf)
  let violations :=
    collectFederatedPortfolioViolations sealDigestOf certDigestOf expectedClockDomain certs
  let verifiedCount := (reports.filter (fun r => r.status == .certificateValid)).length
  let failedCount := (reports.filter (fun r => r.status != .certificateValid)).length
  let status : FederatedAuditPortfolioStatus :=
    match violations with
    | [] => .allCertificatesVerified
    | _ :: _ => .portfolioRejected
  { status := status
    violations := violations
    expectedClockDomain := expectedClockDomain
    certificateCount := certs.length
    verifiedCertificateCount := verifiedCount
    failedCertificateCount := failedCount
    distinctWorkspaceIds := dedupWorkspaceIds (certs.map (·.workspaceId))
    certificateReports := reports
    authority := zeroAuthorityReceipt
    actionAuthorized := false
    followUpAutoAuthorized := false
    retroactiveHypothesisAuthenticated := false
    runtimeExecuted := false
    walMutated := false }

/-- Adversarial Negative 6: an empty federated portfolio never verifies
    vacuously — it fails closed with `.emptyPortfolio`. -/
theorem empty_federated_portfolio_fails_closed
    {CId WId SId AttId AudId DId : Type}
    [DecidableEq WId] [DecidableEq AudId] [DecidableEq DId]
    (sealDigestOf : Option DId → ClaimedAuditArchiveSurface DId → DId)
    (certDigestOf :
      WId → DId → String → Nat →
      List (AuditArchiveSealEntry SId DId) →
      List (IndependentAuditorAttestation AttId AudId DId) → DId)
    (expectedClockDomain : String) :
    let port := evaluateFederatedAuditPortfolio (CId := CId) (WId := WId) (SId := SId)
      (AttId := AttId) (AudId := AudId) (DId := DId)
      sealDigestOf certDigestOf expectedClockDomain []
    port.status = .portfolioRejected ∧
    FederatedPortfolioViolation.emptyPortfolio ∈ port.violations := by
  simp [evaluateFederatedAuditPortfolio, collectFederatedPortfolioViolations,
    hasDuplicateWorkspaceConflict]

/-- Adversarial Negative 7: poisoning even a single certificate in a federated
    portfolio rejects the ENTIRE portfolio with `.certificateVerificationFailed`. -/
theorem poisoned_certificate_rejects_entire_federated_portfolio
    {CId WId SId AttId AudId DId : Type}
    [DecidableEq WId] [DecidableEq AudId] [DecidableEq DId]
    (sealDigestOf : Option DId → ClaimedAuditArchiveSurface DId → DId)
    (certDigestOf :
      WId → DId → String → Nat →
      List (AuditArchiveSealEntry SId DId) →
      List (IndependentAuditorAttestation AttId AudId DId) → DId)
    (expectedClockDomain : String)
    (certs : List (AuditQuorumCertificate CId WId SId AttId AudId DId))
    (badCert : AuditQuorumCertificate CId WId SId AttId AudId DId)
    (hMemCert : badCert ∈ certs)
    (hInvalid :
      (verifyAuditQuorumCertificateOffline sealDigestOf certDigestOf badCert).status =
        .certificateInvalid) :
    let port := evaluateFederatedAuditPortfolio sealDigestOf certDigestOf expectedClockDomain certs
    port.status = .portfolioRejected ∧
    FederatedPortfolioViolation.certificateVerificationFailed ∈ port.violations := by
  intro port
  have hAllFalse :
      (certs.map (verifyAuditQuorumCertificateOffline sealDigestOf certDigestOf)).all
        (fun r => r.status == .certificateValid) = false := by
    cases hAll : (certs.map (verifyAuditQuorumCertificateOffline sealDigestOf certDigestOf)).all
        (fun r => r.status == .certificateValid) with
    | false => rfl
    | true =>
        have hBadRepMem :
            verifyAuditQuorumCertificateOffline sealDigestOf certDigestOf badCert ∈
              certs.map (verifyAuditQuorumCertificateOffline sealDigestOf certDigestOf) :=
          List.mem_map_of_mem hMemCert
        have hForall := List.all_eq_true.mp hAll _ hBadRepMem
        simp [hInvalid] at hForall
  have hMem :
      FederatedPortfolioViolation.certificateVerificationFailed ∈
        collectFederatedPortfolioViolations sealDigestOf certDigestOf expectedClockDomain certs := by
    simp [collectFederatedPortfolioViolations, hAllFalse]
  have hNonNil :
      collectFederatedPortfolioViolations sealDigestOf certDigestOf expectedClockDomain certs ≠ [] := by
    intro hNil
    rw [hNil] at hMem
    simp at hMem
  cases hV : collectFederatedPortfolioViolations sealDigestOf certDigestOf expectedClockDomain certs with
  | nil => exact False.elim (hNonNil hV)
  | cons v vs =>
      have hMem' : FederatedPortfolioViolation.certificateVerificationFailed ∈ v :: vs := by
        rw [← hV]; exact hMem
      simp [port, evaluateFederatedAuditPortfolio, hV, hMem']

/-- Adversarial Negative 8: clock-domain drift in any certificate rejects the
    entire federated portfolio with `.clockDomainInconsistent`. -/
theorem clock_domain_drift_rejects_federated_portfolio
    {CId WId SId AttId AudId DId : Type}
    [DecidableEq WId] [DecidableEq AudId] [DecidableEq DId]
    (sealDigestOf : Option DId → ClaimedAuditArchiveSurface DId → DId)
    (certDigestOf :
      WId → DId → String → Nat →
      List (AuditArchiveSealEntry SId DId) →
      List (IndependentAuditorAttestation AttId AudId DId) → DId)
    (expectedClockDomain : String)
    (certs : List (AuditQuorumCertificate CId WId SId AttId AudId DId))
    (driftCert : AuditQuorumCertificate CId WId SId AttId AudId DId)
    (hMemCert : driftCert ∈ certs)
    (hDrift : driftCert.targetClockDomain ≠ expectedClockDomain) :
    let port := evaluateFederatedAuditPortfolio sealDigestOf certDigestOf expectedClockDomain certs
    port.status = .portfolioRejected ∧
    FederatedPortfolioViolation.clockDomainInconsistent ∈ port.violations := by
  intro port
  have hAllFalse : certs.all (fun c => c.targetClockDomain == expectedClockDomain) = false := by
    cases hAll : certs.all (fun c => c.targetClockDomain == expectedClockDomain) with
    | false => rfl
    | true =>
        have hEq := List.all_eq_true.mp hAll driftCert hMemCert
        simp [hDrift] at hEq
  have hMem :
      FederatedPortfolioViolation.clockDomainInconsistent ∈
        collectFederatedPortfolioViolations sealDigestOf certDigestOf expectedClockDomain certs := by
    simp [collectFederatedPortfolioViolations, hAllFalse]
  have hNonNil :
      collectFederatedPortfolioViolations sealDigestOf certDigestOf expectedClockDomain certs ≠ [] := by
    intro hNil
    rw [hNil] at hMem
    simp at hMem
  cases hV : collectFederatedPortfolioViolations sealDigestOf certDigestOf expectedClockDomain certs with
  | nil => exact False.elim (hNonNil hV)
  | cons v vs =>
      have hMem' : FederatedPortfolioViolation.clockDomainInconsistent ∈ v :: vs := by
        rw [← hV]; exact hMem
      simp [port, evaluateFederatedAuditPortfolio, hV, hMem']

/-- Adversarial Negative 9: conflicting certificates for the same workspace
    reject the federated portfolio with `.duplicateWorkspaceConflict`. -/
theorem duplicate_workspace_conflict_rejects_federated_portfolio
    {CId WId SId AttId AudId DId : Type}
    [DecidableEq WId] [DecidableEq AudId] [DecidableEq DId]
    (sealDigestOf : Option DId → ClaimedAuditArchiveSurface DId → DId)
    (certDigestOf :
      WId → DId → String → Nat →
      List (AuditArchiveSealEntry SId DId) →
      List (IndependentAuditorAttestation AttId AudId DId) → DId)
    (expectedClockDomain : String)
    (certs : List (AuditQuorumCertificate CId WId SId AttId AudId DId))
    (hConf : hasDuplicateWorkspaceConflict certs = true) :
    let port := evaluateFederatedAuditPortfolio sealDigestOf certDigestOf expectedClockDomain certs
    port.status = .portfolioRejected ∧
    FederatedPortfolioViolation.duplicateWorkspaceConflict ∈ port.violations := by
  intro port
  have hMem :
      FederatedPortfolioViolation.duplicateWorkspaceConflict ∈
        collectFederatedPortfolioViolations sealDigestOf certDigestOf expectedClockDomain certs := by
    simp [collectFederatedPortfolioViolations, hConf]
  have hNonNil :
      collectFederatedPortfolioViolations sealDigestOf certDigestOf expectedClockDomain certs ≠ [] := by
    intro hNil
    rw [hNil] at hMem
    simp at hMem
  cases hV : collectFederatedPortfolioViolations sealDigestOf certDigestOf expectedClockDomain certs with
  | nil => exact False.elim (hNonNil hV)
  | cons v vs =>
      have hMem' : FederatedPortfolioViolation.duplicateWorkspaceConflict ∈ v :: vs := by
        rw [← hV]; exact hMem
      simp [port, evaluateFederatedAuditPortfolio, hV, hMem']

/-- Soundness: `.allCertificatesVerified` strictly guarantees a non-empty
    portfolio, zero duplicate-workspace conflicts, every certificate passing
    offline verification, uniform `expectedClockDomain`, and zero authority
    escalations. -/
theorem federated_portfolio_verified_soundness
    {CId WId SId AttId AudId DId : Type}
    [DecidableEq WId] [DecidableEq AudId] [DecidableEq DId]
    (sealDigestOf : Option DId → ClaimedAuditArchiveSurface DId → DId)
    (certDigestOf :
      WId → DId → String → Nat →
      List (AuditArchiveSealEntry SId DId) →
      List (IndependentAuditorAttestation AttId AudId DId) → DId)
    (expectedClockDomain : String)
    (certs : List (AuditQuorumCertificate CId WId SId AttId AudId DId))
    (hOk : (evaluateFederatedAuditPortfolio sealDigestOf certDigestOf
      expectedClockDomain certs).status = .allCertificatesVerified) :
    certs.isEmpty = false ∧
    hasDuplicateWorkspaceConflict certs = false ∧
    (∀ c ∈ certs,
      (verifyAuditQuorumCertificateOffline sealDigestOf certDigestOf c).status =
        .certificateValid ∧
      c.targetClockDomain = expectedClockDomain ∧
      certificateHasAuthorityEscalation c = false) := by
  have hNil :
      collectFederatedPortfolioViolations sealDigestOf certDigestOf expectedClockDomain certs = [] := by
    cases hV : collectFederatedPortfolioViolations sealDigestOf certDigestOf
        expectedClockDomain certs with
    | nil => rfl
    | cons v vs =>
        simp [evaluateFederatedAuditPortfolio, hV] at hOk
  unfold collectFederatedPortfolioViolations at hNil
  dsimp only at hNil
  rw [append_eq_nil_iff, append_eq_nil_iff, append_eq_nil_iff, append_eq_nil_iff] at hNil
  rcases hNil with ⟨⟨⟨⟨hNonEmpty, hNoConf⟩, hAllValid⟩, hAllClk⟩, hNoEsc⟩
  have hNonEmptyEq : certs.isEmpty = false := by
    cases hE : certs.isEmpty with
    | false => rfl
    | true => simp [hE] at hNonEmpty
  have hNoConfEq : hasDuplicateWorkspaceConflict certs = false := by
    cases hC : hasDuplicateWorkspaceConflict certs with
    | false => rfl
    | true => simp [hC] at hNoConf
  have hAllValidEq :
      (certs.map (verifyAuditQuorumCertificateOffline sealDigestOf certDigestOf)).all
        (fun r => r.status == .certificateValid) = true := by
    cases hV : (certs.map (verifyAuditQuorumCertificateOffline sealDigestOf certDigestOf)).all
        (fun r => r.status == .certificateValid) with
    | true => rfl
    | false => simp [hV] at hAllValid
  have hAllClkEq : certs.all (fun c => c.targetClockDomain == expectedClockDomain) = true := by
    cases hK : certs.all (fun c => c.targetClockDomain == expectedClockDomain) with
    | true => rfl
    | false => simp [hK] at hAllClk
  have hNoEscEq : certs.any certificateHasAuthorityEscalation = false := by
    cases hA : certs.any certificateHasAuthorityEscalation with
    | false => rfl
    | true => simp [hA] at hNoEsc
  refine ⟨hNonEmptyEq, hNoConfEq, ?_⟩
  intro c hMem
  have hRepValid :
      (verifyAuditQuorumCertificateOffline sealDigestOf certDigestOf c).status =
        .certificateValid := by
    have hRepMem :
        verifyAuditQuorumCertificateOffline sealDigestOf certDigestOf c ∈
          certs.map (verifyAuditQuorumCertificateOffline sealDigestOf certDigestOf) :=
      List.mem_map_of_mem hMem
    have hB := List.all_eq_true.mp hAllValidEq _ hRepMem
    simpa using hB
  have hClkEq : c.targetClockDomain = expectedClockDomain := by
    have hB := List.all_eq_true.mp hAllClkEq c hMem
    simpa using hB
  have hEscFalse : certificateHasAuthorityEscalation c = false := by
    cases hCA : certificateHasAuthorityEscalation c with
    | false => rfl
    | true =>
        have hAnyTrue : certs.any certificateHasAuthorityEscalation = true :=
          List.any_eq_true.mpr ⟨c, hMem, hCA⟩
        rw [hNoEscEq] at hAnyTrue
        cases hAnyTrue
  exact ⟨hRepValid, hClkEq, hEscFalse⟩

/-- Two-workspace federated completeness: two distinct workspaces with valid
    exported certificates in the same clock domain achieve
    `.allCertificatesVerified` with `verifiedCertificateCount = 2` and
    `failedCertificateCount = 0`. -/
theorem two_workspace_valid_federated_portfolio_succeeds
    {CId WId SId AttId AudId DId : Type}
    [DecidableEq WId] [DecidableEq AudId] [DecidableEq DId]
    (sealDigestOf : Option DId → ClaimedAuditArchiveSurface DId → DId)
    (certDigestOf :
      WId → DId → String → Nat →
      List (AuditArchiveSealEntry SId DId) →
      List (IndependentAuditorAttestation AttId AudId DId) → DId)
    (expectedClockDomain : String)
    (c1 c2 : AuditQuorumCertificate CId WId SId AttId AudId DId)
    (hDistinctWs : c1.workspaceId ≠ c2.workspaceId)
    (hValid1 :
      (verifyAuditQuorumCertificateOffline sealDigestOf certDigestOf c1).status =
        .certificateValid)
    (hValid2 :
      (verifyAuditQuorumCertificateOffline sealDigestOf certDigestOf c2).status =
        .certificateValid)
    (hClk1 : c1.targetClockDomain = expectedClockDomain)
    (hClk2 : c2.targetClockDomain = expectedClockDomain) :
    let port := evaluateFederatedAuditPortfolio sealDigestOf certDigestOf
      expectedClockDomain [c1, c2]
    port.status = .allCertificatesVerified ∧
    port.violations = [] ∧
    port.verifiedCertificateCount = 2 ∧
    port.failedCertificateCount = 0 ∧
    NonAuthoritative port.authority ∧
    port.actionAuthorized = false ∧
    port.followUpAutoAuthorized = false ∧
    port.retroactiveHypothesisAuthenticated = false ∧
    port.runtimeExecuted = false ∧
    port.walMutated = false := by
  intro port
  have hEsc1 : certificateHasAuthorityEscalation c1 = false :=
    (certificate_valid_soundness sealDigestOf certDigestOf c1 hValid1).2.2.2.2.2
  have hEsc2 : certificateHasAuthorityEscalation c2 = false :=
    (certificate_valid_soundness sealDigestOf certDigestOf c2 hValid2).2.2.2.2.2
  have hNoConf : hasDuplicateWorkspaceConflict [c1, c2] = false := by
    have hNeSym : c2.workspaceId ≠ c1.workspaceId := Ne.symm hDistinctWs
    simp [hasDuplicateWorkspaceConflict, certificatesWorkspaceConflict, hDistinctWs, hNeSym]
  have hViol :
      collectFederatedPortfolioViolations sealDigestOf certDigestOf
        expectedClockDomain [c1, c2] = [] := by
    simp [collectFederatedPortfolioViolations, hNoConf, hValid1, hValid2, hClk1, hClk2,
      hEsc1, hEsc2]
  simp [port, evaluateFederatedAuditPortfolio, hViol, hValid1, hValid2,
    zeroAuthorityReceipt_nonAuthoritative]

/-- Unconditional Non-Authority for federated portfolio evaluation. -/
theorem evaluate_federated_portfolio_always_non_authoritative
    {CId WId SId AttId AudId DId : Type}
    [DecidableEq WId] [DecidableEq AudId] [DecidableEq DId]
    (sealDigestOf : Option DId → ClaimedAuditArchiveSurface DId → DId)
    (certDigestOf :
      WId → DId → String → Nat →
      List (AuditArchiveSealEntry SId DId) →
      List (IndependentAuditorAttestation AttId AudId DId) → DId)
    (expectedClockDomain : String)
    (certs : List (AuditQuorumCertificate CId WId SId AttId AudId DId)) :
    let port := evaluateFederatedAuditPortfolio sealDigestOf certDigestOf expectedClockDomain certs
    NonAuthoritative port.authority ∧
    port.actionAuthorized = false ∧
    port.followUpAutoAuthorized = false ∧
    port.retroactiveHypothesisAuthenticated = false ∧
    port.runtimeExecuted = false ∧
    port.walMutated = false := by
  exact ⟨zeroAuthorityReceipt_nonAuthoritative, rfl, rfl, rfl, rfl, rfl⟩

/-! ## Part 3: End-to-End Slice 89 Master Theorem -/

/-- Master Slice 89 Theorem:
    Starting from any verified Slice 86/87 archive sealed via Slice 88 genesis
    with a 2-of-2 independent `.signedAttestation` quorum:
    1. Exporting a portable `AuditQuorumCertificate` verifies `.certificateValid`
       completely offline (zero WAL access) with zero violations and zero authority.
    2. Forging its `claimedCertificateDigest` fails closed with `.certificateDigestMismatch`.
    3. Evaluating a 2-workspace federated portfolio of valid certificates reaches
       `.allCertificatesVerified` with `verifiedCertificateCount = 2` and zero authority,
       while poisoning either certificate rejects the entire portfolio closed with
       `.certificateVerificationFailed`. -/
theorem portable_audit_quorum_certificate_and_federated_verification_soundness
    {CId WId SId AttId AudId RevId RId AId BId HId EId QId Obs SId0 MId DId : Type}
    [DecidableEq WId] [DecidableEq AudId] [DecidableEq BId] [DecidableEq EId]
    [DecidableEq HId] [DecidableEq Obs] [DecidableEq SId0] [DecidableEq DId]
    (digestOf : InvestigationAuditArchiveBundle HId EId QId BId DId → DId)
    (sealDigestOf : Option DId → ClaimedAuditArchiveSurface DId → DId)
    (certDigestOf :
      WId → DId → String → Nat →
      List (AuditArchiveSealEntry SId DId) →
      List (IndependentAuditorAttestation AttId AudId DId) → DId)
    (basePacket : TwoZoneTurnPacket)
    (renderZone2 :
      List (Zone2HypothesisCard HId EId QId) →
      List (ReadDiscriminatorCandidate BId) → String)
    (baseWalSnapshot : WorkspaceTemporalSnapshot)
    (forkName : String)
    (envelopeDigest : DId)
    (verdictStatus : ExternalHandoffStatus)
    (ticketDigest : Option DId)
    (approvalTime expiresAt auditTime : Nat)
    (revocations : List (TicketRevocationLedgerEntry RevId DId))
    (redemptions : List (RedemptionLedgerEntry RId AId HId BId DId))
    (sealOf : EId → EvidenceSeal EId SId0)
    (queryVerify : BitemporalCoord)
    (mutsVerify : List (JournalMutation SId0 MId))
    (nodes : List (EvidenceNode EId))
    (fuel : Nat)
    (claimsExhaustive : Bool)
    (costOf pairCountOf : BId → Nat)
    (drillDownIdsVerify : List HId)
    (branches : List (BoundedBranchProposal BId HId EId Obs))
    (hypotheses : List (CompetingHypothesis HId EId QId))
    (redemption : TicketRedemptionResult RId AId HId BId DId)
    (verificationTime : Nat)
    (hasUnresolvedPostConflict : Bool)
    (sealId : SId)
    (sealedAt : Nat)
    (targetClockDomain : String)
    (attId1 attId2 : AttId)
    (aud1 aud2 : AudId)
    (signedAt1 signedAt2 : Nat)
    (certId1 certId2 : CId)
    (ws1 ws2 : WId)
    (exportedAt : Nat)
    (forgedDigest : DId)
    (hDistinctAud : aud1 ≠ aud2)
    (hDistinctWs : ws1 ≠ ws2)
    (hForgedNe :
      let archive := buildInvestigationAuditArchiveBundle
        basePacket renderZone2 baseWalSnapshot forkName envelopeDigest verdictStatus ticketDigest
        approvalTime expiresAt auditTime revocations redemptions sealOf queryVerify mutsVerify
        nodes fuel claimsExhaustive costOf pairCountOf drillDownIdsVerify branches hypotheses
        redemption verificationTime hasUnresolvedPostConflict
      let surface := projectArchiveToClaimedSurface digestOf archive
      let entry : AuditArchiveSealEntry SId DId :=
        { sealId := sealId
          seqIndex := 0
          prevSealDigest := none
          sealDigest := sealDigestOf none surface
          surface := surface
          custodyTransition := none
          sealedAt := sealedAt
          authority := zeroAuthorityReceipt }
      let a1 : IndependentAuditorAttestation AttId AudId DId :=
        { attestationId := attId1
          auditorId := aud1
          auditorRole := .signedAttestation
          verifiedSealDigest := entry.sealDigest
          verifiedArchiveDigest := surface.claimedArchiveDigest
          verifiedEnvelopeDigest := surface.envelopeDigest
          clockDomain := targetClockDomain
          signedAt := signedAt1 }
      let a2 : IndependentAuditorAttestation AttId AudId DId :=
        { attestationId := attId2
          auditorId := aud2
          auditorRole := .signedAttestation
          verifiedSealDigest := entry.sealDigest
          verifiedArchiveDigest := surface.claimedArchiveDigest
          verifiedEnvelopeDigest := surface.envelopeDigest
          clockDomain := targetClockDomain
          signedAt := signedAt2 }
      forgedDigest ≠
        certDigestOf ws1 entry.sealDigest targetClockDomain 2 [entry] [a1, a2]) :
    let archive := buildInvestigationAuditArchiveBundle
      basePacket renderZone2 baseWalSnapshot forkName envelopeDigest verdictStatus ticketDigest
      approvalTime expiresAt auditTime revocations redemptions sealOf queryVerify mutsVerify
      nodes fuel claimsExhaustive costOf pairCountOf drillDownIdsVerify branches hypotheses
      redemption verificationTime hasUnresolvedPostConflict
    let surface := projectArchiveToClaimedSurface digestOf archive
    let entry : AuditArchiveSealEntry SId DId :=
      { sealId := sealId
        seqIndex := 0
        prevSealDigest := none
        sealDigest := sealDigestOf none surface
        surface := surface
        custodyTransition := none
        sealedAt := sealedAt
        authority := zeroAuthorityReceipt }
    let a1 : IndependentAuditorAttestation AttId AudId DId :=
      { attestationId := attId1
        auditorId := aud1
        auditorRole := .signedAttestation
        verifiedSealDigest := entry.sealDigest
        verifiedArchiveDigest := surface.claimedArchiveDigest
        verifiedEnvelopeDigest := surface.envelopeDigest
        clockDomain := targetClockDomain
        signedAt := signedAt1 }
    let a2 : IndependentAuditorAttestation AttId AudId DId :=
      { attestationId := attId2
        auditorId := aud2
        auditorRole := .signedAttestation
        verifiedSealDigest := entry.sealDigest
        verifiedArchiveDigest := surface.claimedArchiveDigest
        verifiedEnvelopeDigest := surface.envelopeDigest
        clockDomain := targetClockDomain
        signedAt := signedAt2 }
    let cert1 := exportAuditQuorumCertificate sealDigestOf certDigestOf
      certId1 ws1 entry.sealDigest targetClockDomain 2 [entry] [a1, a2] exportedAt
    let cert2 := exportAuditQuorumCertificate sealDigestOf certDigestOf
      certId2 ws2 entry.sealDigest targetClockDomain 2 [entry] [a1, a2] exportedAt
    let rep1 := verifyAuditQuorumCertificateOffline sealDigestOf certDigestOf cert1
    let forgedCert := { cert1 with claimedCertificateDigest := forgedDigest }
    let forgedRep := verifyAuditQuorumCertificateOffline sealDigestOf certDigestOf forgedCert
    let portOk := evaluateFederatedAuditPortfolio sealDigestOf certDigestOf
      targetClockDomain [cert1, cert2]
    let portBad := evaluateFederatedAuditPortfolio sealDigestOf certDigestOf
      targetClockDomain [forgedCert, cert2]
    rep1.status = .certificateValid ∧
    rep1.violations = [] ∧
    rep1.recomputedChainValid = true ∧
    rep1.recomputedQuorumStatus = .quorumReached ∧
    forgedRep.status = .certificateInvalid ∧
    AuditCertificateViolationReason.certificateDigestMismatch ∈ forgedRep.violations ∧
    portOk.status = .allCertificatesVerified ∧
    portOk.verifiedCertificateCount = 2 ∧
    portOk.failedCertificateCount = 0 ∧
    portBad.status = .portfolioRejected ∧
    FederatedPortfolioViolation.certificateVerificationFailed ∈ portBad.violations ∧
    NonAuthoritative rep1.authority ∧
    rep1.actionAuthorized = false ∧
    rep1.followUpAutoAuthorized = false ∧
    rep1.retroactiveHypothesisAuthenticated = false ∧
    rep1.runtimeExecuted = false ∧
    rep1.walMutated = false ∧
    NonAuthoritative portOk.authority ∧
    portOk.actionAuthorized = false ∧
    portOk.followUpAutoAuthorized = false ∧
    portOk.retroactiveHypothesisAuthenticated = false ∧
    portOk.runtimeExecuted = false ∧
    portOk.walMutated = false := by
  intro archive surface entry a1 a2 cert1 cert2 rep1 forgedCert forgedRep portOk portBad
  have hS88 := chained_audit_archive_seal_and_auditor_quorum_soundness
    digestOf sealDigestOf basePacket renderZone2 baseWalSnapshot forkName envelopeDigest
    verdictStatus ticketDigest approvalTime expiresAt auditTime revocations redemptions
    sealOf queryVerify mutsVerify nodes fuel claimsExhaustive costOf pairCountOf
    drillDownIdsVerify branches hypotheses redemption verificationTime
    hasUnresolvedPostConflict sealId sealedAt targetClockDomain attId1 attId2 aud1 aud2
    signedAt1 signedAt2 hDistinctAud
  have hChain : verifyAuditSealChain sealDigestOf [entry] = true := by
    simp [verifyAuditSealChain, sealEntryHasZeroAuthority, entry, surface,
      projectArchiveToClaimedSurface, claimedHasAuthorityEscalation,
      archive, buildInvestigationAuditArchiveBundle]
  have hQuorum : (evaluateAuditorQuorum entry targetClockDomain 2 [a1, a2]).status = .quorumReached :=
    hS88.2.2.2.2.2.2.2.2.2.2.1
  have hFind : findTargetSealEntry [entry] entry.sealDigest = some entry := by
    simp [findTargetSealEntry]
  have hCert1 := export_valid_quorum_certificate_verifies_offline
    sealDigestOf certDigestOf certId1 ws1 entry.sealDigest targetClockDomain 2
    [entry] [a1, a2] exportedAt entry rfl hChain hFind hQuorum
  have hCert2 := export_valid_quorum_certificate_verifies_offline
    sealDigestOf certDigestOf certId2 ws2 entry.sealDigest targetClockDomain 2
    [entry] [a1, a2] exportedAt entry rfl hChain hFind hQuorum
  have hForged := forged_certificate_digest_fails_offline_verification
    sealDigestOf certDigestOf forgedCert hForgedNe
  have hPortOk := two_workspace_valid_federated_portfolio_succeeds
    sealDigestOf certDigestOf targetClockDomain cert1 cert2 hDistinctWs
    hCert1.1 hCert2.1 rfl rfl
  have hPortBad := poisoned_certificate_rejects_entire_federated_portfolio
    sealDigestOf certDigestOf targetClockDomain [forgedCert, cert2] forgedCert
    (by simp) hForged.1
  exact ⟨hCert1.1, hCert1.2.1, hCert1.2.2.1, hCert1.2.2.2.1,
    hForged.1, hForged.2,
    hPortOk.1, hPortOk.2.2.1, hPortOk.2.2.2.1,
    hPortBad.1, hPortBad.2,
    hCert1.2.2.2.2.1, hCert1.2.2.2.2.2.1, hCert1.2.2.2.2.2.2.1,
    hCert1.2.2.2.2.2.2.2.1, hCert1.2.2.2.2.2.2.2.2.1, hCert1.2.2.2.2.2.2.2.2.2,
    hPortOk.2.2.2.2.1, hPortOk.2.2.2.2.2.1, hPortOk.2.2.2.2.2.2.1,
    hPortOk.2.2.2.2.2.2.2.1, hPortOk.2.2.2.2.2.2.2.2.1, hPortOk.2.2.2.2.2.2.2.2.2⟩

end PortableAuditQuorumCertificateAndFederatedVerification
