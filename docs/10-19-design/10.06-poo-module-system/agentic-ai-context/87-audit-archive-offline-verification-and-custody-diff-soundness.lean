-- SPDX-FileCopyrightText: 2026 tao3k team and Contributors
-- SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

import «86-ticket-revocation-expiry-and-audit-archive-closure-soundness»

/-!
# Slice 87: Offline Deterministic Cross-Session Audit Archive Verification,
# Chain-of-Custody Replay Attestation, & Multi-Archive Compliance Diff

Formal-Model-First verification of two read-only cross-session audit governance
primitives built directly on top of Slice 86's `InvestigationAuditArchiveBundle`:

1. **Offline Audit Archive Integrity & Cold-Replay Verifier**
   (`verifyInvestigationAuditArchive`):
   Given an untrusted serialized `ClaimedAuditArchiveSurface` and an independent
   cold recomputation of the `InvestigationAuditArchiveBundle` (plus its canonical
   content-addressed digest), checks all 9 fail-closed tamper & drift boundaries:
   - `archiveDigestMismatch`
   - `envelopeDigestMismatch`
   - `ticketDigestMismatch`
   - `zone1PrefixDrift`
   - `lifecycleStateMismatch`
   - `verificationStatusMismatch`
   - `ledgerCountMismatch`
   - `competingHypothesisCollapsed` (count drift OR `favoredPathCollapsed = true`)
   - `authorityEscalationDetected` (any execution/WAL/auto-auth/retro-auth flag)

   Proves:
   - **Completeness**: every genuine Slice 86 archive verifies `.verifiedAuthentic`.
   - **Soundness**: `.verifiedAuthentic` implies exact field equality with cold
     recomputation, 1-to-1 competing-hypothesis preservation, Zone-1 zero-drift,
     and zero authority flags.
   - **Adversarial Tamper Rejection**: mutating digest, envelope binding, Zone-1
     prefix, lifecycle state, ledger counts, competing-hypothesis preservation,
     or any authority flag fails closed with `.tamperedOrDrifted`.
   - **Heuristic Invariance & Zero Authority**: verification is invariant to
     `missingClaims`/`modelFit` perturbations and never grants execution or WAL
     mutation authority.

2. **Cross-Session Multi-Archive Custody Diff**
   (`diffInvestigationAuditArchives`):
   Compares two cross-session archive surfaces `(before, after)` and enforces
   8 fail-closed custody invariants (envelope & ticket binding, Zone-1 prefix
   invariance, monotone redemption & revocation ledger counters preventing
   WAL rollback/truncation, competing-hypothesis count invariance, monotone
   audit timestamps, and zero authority on both sides).

   Proves deterministic classification into `.identicalReplay`,
   `.monotoneLifecycleAdvance`, `.regressionReopened`, or `.custodyDivergence`,
   reflexivity on authentic archives, rollback/drift/escalation rejection,
   and unconditional non-authority.
-/

namespace AuditArchiveOfflineVerificationAndCustodyDiff

open CompetingHypothesesBranchMatrixAndLineage
open JournalProjectedHypothesisClosureAndDiscriminator
open TwoZoneHypothesisTurnPacketAndL3Escalation
open ConsumerLocalImportedAttestationAndTurnPacket
open TransitiveBitemporalCascadeAndCounterfactualFork
open ConvergedHandoverEnvelopeAndApprovalBoundary
open HandoffTicketRedemptionAndPostExecutionVerification
open TicketRevocationExpiryAndAuditArchiveClosure

/-! ## Part 1: Verification & Custody Diff Core Types -/

/-- Outcome of offline audit archive integrity & cold-replay verification. -/
inductive AuditArchiveVerificationStatus where
  | verifiedAuthentic
  | tamperedOrDrifted
  deriving DecidableEq, Repr

/-- Explicit fail-closed tamper or drift boundary reasons. -/
inductive AuditArchiveTamperReason where
  | archiveDigestMismatch
  | envelopeDigestMismatch
  | ticketDigestMismatch
  | zone1PrefixDrift
  | lifecycleStateMismatch
  | verificationStatusMismatch
  | ledgerCountMismatch
  | competingHypothesisCollapsed
  | authorityEscalationDetected
  deriving DecidableEq, Repr

/-- Deterministic cross-session custody comparison outcome. -/
inductive AuditArchiveCustodyDiffKind where
  | identicalReplay
  | monotoneLifecycleAdvance
  | regressionReopened
  | custodyDivergence
  deriving DecidableEq, Repr

/-- Explicit fail-closed cross-session custody divergence reasons. -/
inductive AuditArchiveCustodyDivergenceReason where
  | envelopeDigestMismatch
  | ticketDigestMismatch
  | zone1PrefixDrift
  | redemptionLedgerRollback
  | revocationLedgerRollback
  | competingHypothesisCountDrift
  | nonMonotoneAuditTimestamp
  | authorityEscalationDetected
  deriving DecidableEq, Repr

/-- Untrusted wire/serialized surface of an `InvestigationAuditArchiveBundle`
    presented to an offline verifier or cross-session custody comparator. -/
structure ClaimedAuditArchiveSurface (DId : Type) where
  claimedArchiveDigest : DId
  envelopeDigest : DId
  verdictStatus : ExternalHandoffStatus
  ticketDigest : Option DId
  approvalTime : Nat
  expiresAt : Nat
  auditTime : Nat
  lifecycleState : AuditArchiveLifecycleState
  redemptionStatus : TicketRedemptionStatus
  redemptionCount : Nat
  revocationCount : Nat
  verificationStatus : PostExecutionVerificationStatus
  competingHypothesisCount : Nat
  zone1PrefixText : String
  favoredPathCollapsed : Bool
  actionAuthorized : Bool
  followUpAutoAuthorized : Bool
  retroactiveHypothesisAuthenticated : Bool
  runtimeExecuted : Bool
  walMutated : Bool
  deriving DecidableEq, Repr

/-- Project a genuine Slice 86 `InvestigationAuditArchiveBundle` into its
    canonical `ClaimedAuditArchiveSurface` using a content-addressing digest
    function. -/
def projectArchiveToClaimedSurface
    {HId EId QId BId DId : Type}
    (digestOf : InvestigationAuditArchiveBundle HId EId QId BId DId → DId)
    (archive : InvestigationAuditArchiveBundle HId EId QId BId DId) :
    ClaimedAuditArchiveSurface DId :=
  { claimedArchiveDigest := digestOf archive
    envelopeDigest := archive.envelopeDigest
    verdictStatus := archive.verdictStatus
    ticketDigest := archive.ticketDigest
    approvalTime := archive.approvalTime
    expiresAt := archive.expiresAt
    auditTime := archive.auditTime
    lifecycleState := archive.lifecycleState
    redemptionStatus := archive.redemptionStatus
    redemptionCount := archive.redemptionCount
    revocationCount := archive.revocationCount
    verificationStatus := archive.verificationStatus
    competingHypothesisCount := archive.competingHypothesisCount
    zone1PrefixText := archive.zone1PrefixText
    favoredPathCollapsed := archive.postVerificationPacket.favoredPathCollapsed
    actionAuthorized := archive.actionAuthorized
    followUpAutoAuthorized := archive.followUpAutoAuthorized
    retroactiveHypothesisAuthenticated := archive.retroactiveHypothesisAuthenticated
    runtimeExecuted := archive.runtimeExecuted
    walMutated := archive.walMutated }

/-- Read-only offline audit archive verification report. -/
structure AuditArchiveVerificationReport (DId : Type) where
  status : AuditArchiveVerificationStatus
  tamperReasons : List AuditArchiveTamperReason
  claimedArchiveDigest : DId
  recomputedArchiveDigest : DId
  envelopeDigest : DId
  zone1ZeroDrift : Bool
  competingHypothesesPreserved : Bool
  zeroAuthorityVerified : Bool
  authority : NonAuthorityReceipt
  actionAuthorized : Bool
  followUpAutoAuthorized : Bool
  retroactiveHypothesisAuthenticated : Bool
  runtimeExecuted : Bool
  walMutated : Bool
  deriving DecidableEq

/-- Read-only cross-session multi-archive custody diff report. -/
structure AuditArchiveCustodyDiff (DId : Type) where
  diffKind : AuditArchiveCustodyDiffKind
  divergenceReasons : List AuditArchiveCustodyDivergenceReason
  beforeArchiveDigest : DId
  afterArchiveDigest : DId
  envelopeDigest : DId
  beforeLifecycle : AuditArchiveLifecycleState
  afterLifecycle : AuditArchiveLifecycleState
  redemptionDelta : Nat
  revocationDelta : Nat
  zone1ZeroDrift : Bool
  monotoneLedgerCounters : Bool
  authority : NonAuthorityReceipt
  actionAuthorized : Bool
  followUpAutoAuthorized : Bool
  retroactiveHypothesisAuthenticated : Bool
  runtimeExecuted : Bool
  walMutated : Bool
  deriving DecidableEq

/-! ## Part 2: Offline Audit Archive Verifier & Formal Proofs -/

/-- Whether a claimed archive surface attempts to assert any forbidden
    inference-layer execution, auto-authorization, retroactive authentication,
    or WAL mutation flag. -/
def claimedHasAuthorityEscalation {DId : Type}
    (claimed : ClaimedAuditArchiveSurface DId) : Bool :=
  claimed.actionAuthorized ||
  claimed.followUpAutoAuthorized ||
  claimed.retroactiveHypothesisAuthenticated ||
  claimed.runtimeExecuted ||
  claimed.walMutated

/-- Collect all fail-closed tamper or drift violations between an untrusted
    claimed archive surface and an independently cold-recomputed Slice 86
    `InvestigationAuditArchiveBundle`. -/
def collectAuditArchiveTamperReasons
    {HId EId QId BId DId : Type}
    [DecidableEq DId]
    (recomputedDigest : DId)
    (expected : InvestigationAuditArchiveBundle HId EId QId BId DId)
    (claimed : ClaimedAuditArchiveSurface DId) :
    List AuditArchiveTamperReason :=
  (if claimed.claimedArchiveDigest == recomputedDigest then []
   else [.archiveDigestMismatch]) ++
  (if claimed.envelopeDigest == expected.envelopeDigest then []
   else [.envelopeDigestMismatch]) ++
  (if claimed.ticketDigest == expected.ticketDigest then []
   else [.ticketDigestMismatch]) ++
  (if claimed.zone1PrefixText == expected.zone1PrefixText then []
   else [.zone1PrefixDrift]) ++
  (if claimed.lifecycleState == expected.lifecycleState then []
   else [.lifecycleStateMismatch]) ++
  (if claimed.verificationStatus == expected.verificationStatus then []
   else [.verificationStatusMismatch]) ++
  (if claimed.redemptionCount == expected.redemptionCount &&
      claimed.revocationCount == expected.revocationCount then []
   else [.ledgerCountMismatch]) ++
  (if claimed.competingHypothesisCount == expected.competingHypothesisCount &&
      !claimed.favoredPathCollapsed then []
   else [.competingHypothesisCollapsed]) ++
  (if !claimedHasAuthorityEscalation claimed then []
   else [.authorityEscalationDetected])

/-- Deterministically verify an untrusted claimed archive surface against an
    independent cold recomputation of a Slice 86 `InvestigationAuditArchiveBundle`. -/
def verifyInvestigationAuditArchive
    {HId EId QId BId DId : Type}
    [DecidableEq DId]
    (digestOf : InvestigationAuditArchiveBundle HId EId QId BId DId → DId)
    (expected : InvestigationAuditArchiveBundle HId EId QId BId DId)
    (claimed : ClaimedAuditArchiveSurface DId) :
    AuditArchiveVerificationReport DId :=
  let recomputedDigest := digestOf expected
  let reasons := collectAuditArchiveTamperReasons recomputedDigest expected claimed
  let status :=
    match reasons with
    | [] => .verifiedAuthentic
    | _ :: _ => .tamperedOrDrifted
  { status := status
    tamperReasons := reasons
    claimedArchiveDigest := claimed.claimedArchiveDigest
    recomputedArchiveDigest := recomputedDigest
    envelopeDigest := expected.envelopeDigest
    zone1ZeroDrift := claimed.zone1PrefixText == expected.zone1PrefixText
    competingHypothesesPreserved :=
      claimed.competingHypothesisCount == expected.competingHypothesisCount &&
      !claimed.favoredPathCollapsed
    zeroAuthorityVerified := !claimedHasAuthorityEscalation claimed
    authority := zeroAuthorityReceipt
    actionAuthorized := false
    followUpAutoAuthorized := false
    retroactiveHypothesisAuthenticated := false
    runtimeExecuted := false
    walMutated := false }

private theorem append_eq_nil_iff {α : Type} (xs ys : List α) :
    xs ++ ys = [] ↔ xs = [] ∧ ys = [] := by
  cases xs <;> simp

/-- Completeness: every genuine Slice 86 archive bundle produced by
    `buildInvestigationAuditArchiveBundle` passes offline verification with
    `.verifiedAuthentic`, zero tamper reasons, Zone-1 zero-drift, competing
    hypotheses preserved, and zero authority verified. -/
theorem verify_authentic_slice86_archive_succeeds
    {RevId RId AId BId HId EId QId Obs SId MId DId : Type}
    [DecidableEq BId] [DecidableEq EId] [DecidableEq HId] [DecidableEq Obs]
    [DecidableEq SId] [DecidableEq DId]
    (digestOf : InvestigationAuditArchiveBundle HId EId QId BId DId → DId)
    (basePacket : TwoZoneTurnPacket)
    (renderZone2 : List (Zone2HypothesisCard HId EId QId) →
      List (ReadDiscriminatorCandidate BId) → String)
    (baseWalSnapshot : WorkspaceTemporalSnapshot)
    (forkName : String)
    (envelopeDigest : DId)
    (verdictStatus : ExternalHandoffStatus)
    (ticketDigest : Option DId)
    (approvalTime expiresAt auditTime : Nat)
    (revocations : List (TicketRevocationLedgerEntry RevId DId))
    (redemptions : List (RedemptionLedgerEntry RId AId HId BId DId))
    (sealOf : EId → EvidenceSeal EId SId)
    (queryVerify : BitemporalCoord)
    (mutsVerify : List (JournalMutation SId MId))
    (nodes : List (EvidenceNode EId))
    (fuel : Nat)
    (claimsExhaustive : Bool)
    (costOf pairCountOf : BId → Nat)
    (drillDownIdsVerify : List HId)
    (branches : List (BoundedBranchProposal BId HId EId Obs))
    (hypotheses : List (CompetingHypothesis HId EId QId))
    (redemption : TicketRedemptionResult RId AId HId BId DId)
    (verificationTime : Nat)
    (hasUnresolvedPostConflict : Bool) :
    let archive := buildInvestigationAuditArchiveBundle basePacket renderZone2 baseWalSnapshot
      forkName envelopeDigest verdictStatus ticketDigest approvalTime expiresAt auditTime
      revocations redemptions sealOf queryVerify mutsVerify nodes fuel claimsExhaustive costOf
      pairCountOf drillDownIdsVerify branches hypotheses redemption verificationTime
      hasUnresolvedPostConflict
    let report := verifyInvestigationAuditArchive digestOf archive
      (projectArchiveToClaimedSurface digestOf archive)
    report.status = .verifiedAuthentic ∧
    report.tamperReasons = [] ∧
    report.zone1ZeroDrift = true ∧
    report.competingHypothesesPreserved = true ∧
    report.zeroAuthorityVerified = true := by
  intro archive report
  have hPres := audit_archive_preserves_all_competing_hypotheses basePacket renderZone2
    baseWalSnapshot forkName envelopeDigest verdictStatus ticketDigest approvalTime expiresAt
    auditTime revocations redemptions sealOf queryVerify mutsVerify nodes fuel claimsExhaustive
    costOf pairCountOf drillDownIdsVerify branches hypotheses redemption verificationTime
    hasUnresolvedPostConflict
  have hNonAuth := audit_archive_always_non_authoritative basePacket renderZone2
    baseWalSnapshot forkName envelopeDigest verdictStatus ticketDigest approvalTime expiresAt
    auditTime revocations redemptions sealOf queryVerify mutsVerify nodes fuel claimsExhaustive
    costOf pairCountOf drillDownIdsVerify branches hypotheses redemption verificationTime
    hasUnresolvedPostConflict
  have hNoCol : archive.postVerificationPacket.favoredPathCollapsed = false := hPres.2.1
  have hAct : archive.actionAuthorized = false := hNonAuth.2.1
  have hFollow : archive.followUpAutoAuthorized = false := hNonAuth.2.2.1
  have hRetro : archive.retroactiveHypothesisAuthenticated = false := hNonAuth.2.2.2.1
  have hExec : archive.runtimeExecuted = false := hNonAuth.2.2.2.2.1
  have hWal : archive.walMutated = false := hNonAuth.2.2.2.2.2.1
  have hReasons :
      collectAuditArchiveTamperReasons (digestOf archive) archive
        (projectArchiveToClaimedSurface digestOf archive) = [] := by
    simp [collectAuditArchiveTamperReasons, projectArchiveToClaimedSurface,
          claimedHasAuthorityEscalation, hNoCol, hAct, hFollow, hRetro, hExec, hWal]
  dsimp only [report, verifyInvestigationAuditArchive]
  rw [hReasons]
  simp [projectArchiveToClaimedSurface, claimedHasAuthorityEscalation,
        hNoCol, hAct, hFollow, hRetro, hExec, hWal]

/-- Soundness: whenever `verifyInvestigationAuditArchive` returns
    `.verifiedAuthentic`, every integrity invariant holds identically against
    the cold-recomputed archive and all 5 execution/WAL flags are `false`. -/
theorem verify_authentic_implies_exact_match_and_zero_authority
    {HId EId QId BId DId : Type}
    [DecidableEq DId]
    (digestOf : InvestigationAuditArchiveBundle HId EId QId BId DId → DId)
    (expected : InvestigationAuditArchiveBundle HId EId QId BId DId)
    (claimed : ClaimedAuditArchiveSurface DId)
    (hAuth : (verifyInvestigationAuditArchive digestOf expected claimed).status =
      .verifiedAuthentic) :
    claimed.claimedArchiveDigest = digestOf expected ∧
    claimed.envelopeDigest = expected.envelopeDigest ∧
    claimed.ticketDigest = expected.ticketDigest ∧
    claimed.zone1PrefixText = expected.zone1PrefixText ∧
    claimed.lifecycleState = expected.lifecycleState ∧
    claimed.verificationStatus = expected.verificationStatus ∧
    claimed.redemptionCount = expected.redemptionCount ∧
    claimed.revocationCount = expected.revocationCount ∧
    claimed.competingHypothesisCount = expected.competingHypothesisCount ∧
    claimed.favoredPathCollapsed = false ∧
    claimed.actionAuthorized = false ∧
    claimed.followUpAutoAuthorized = false ∧
    claimed.retroactiveHypothesisAuthenticated = false ∧
    claimed.runtimeExecuted = false ∧
    claimed.walMutated = false := by
  have hNil : collectAuditArchiveTamperReasons (digestOf expected) expected claimed = [] := by
    unfold verifyInvestigationAuditArchive at hAuth
    dsimp only at hAuth
    cases hR : collectAuditArchiveTamperReasons (digestOf expected) expected claimed with
    | nil => rfl
    | cons _ _ =>
        rw [hR] at hAuth
        cases hAuth
  unfold collectAuditArchiveTamperReasons at hNil
  repeat rw [append_eq_nil_iff] at hNil
  rcases hNil with ⟨⟨⟨⟨⟨⟨⟨⟨hDig, hEnv⟩, hTick⟩, hZ1⟩, hLife⟩, hVer⟩, hLed⟩, hComp⟩, hEsc⟩
  have hDigEq : claimed.claimedArchiveDigest = digestOf expected := by
    by_cases h : claimed.claimedArchiveDigest = digestOf expected
    · exact h
    · simp [h] at hDig
  have hEnvEq : claimed.envelopeDigest = expected.envelopeDigest := by
    by_cases h : claimed.envelopeDigest = expected.envelopeDigest
    · exact h
    · simp [h] at hEnv
  have hTickEq : claimed.ticketDigest = expected.ticketDigest := by
    by_cases h : claimed.ticketDigest = expected.ticketDigest
    · exact h
    · simp [h] at hTick
  have hZ1Eq : claimed.zone1PrefixText = expected.zone1PrefixText := by
    by_cases h : claimed.zone1PrefixText = expected.zone1PrefixText
    · exact h
    · simp [h] at hZ1
  have hLifeEq : claimed.lifecycleState = expected.lifecycleState := by
    by_cases h : claimed.lifecycleState = expected.lifecycleState
    · exact h
    · simp [h] at hLife
  have hVerEq : claimed.verificationStatus = expected.verificationStatus := by
    by_cases h : claimed.verificationStatus = expected.verificationStatus
    · exact h
    · simp [h] at hVer
  have hLedEq : claimed.redemptionCount = expected.redemptionCount ∧
                claimed.revocationCount = expected.revocationCount := by
    by_cases h1 : claimed.redemptionCount = expected.redemptionCount
    · by_cases h2 : claimed.revocationCount = expected.revocationCount
      · exact ⟨h1, h2⟩
      · simp [h1, h2] at hLed
    · simp [h1] at hLed
  have hCompEq : claimed.competingHypothesisCount = expected.competingHypothesisCount ∧
                 claimed.favoredPathCollapsed = false := by
    by_cases h1 : claimed.competingHypothesisCount = expected.competingHypothesisCount
    · cases h2 : claimed.favoredPathCollapsed
      · exact ⟨h1, rfl⟩
      · simp [h1, h2] at hComp
    · simp [h1] at hComp
  have hNoEsc : claimedHasAuthorityEscalation claimed = false := by
    cases h : claimedHasAuthorityEscalation claimed
    · rfl
    · simp [h] at hEsc
  unfold claimedHasAuthorityEscalation at hNoEsc
  have hFlags :
      claimed.actionAuthorized = false ∧
      claimed.followUpAutoAuthorized = false ∧
      claimed.retroactiveHypothesisAuthenticated = false ∧
      claimed.runtimeExecuted = false ∧
      claimed.walMutated = false := by
    cases h1 : claimed.actionAuthorized <;>
    cases h2 : claimed.followUpAutoAuthorized <;>
    cases h3 : claimed.retroactiveHypothesisAuthenticated <;>
    cases h4 : claimed.runtimeExecuted <;>
    cases h5 : claimed.walMutated <;>
    simp_all
  exact ⟨hDigEq, hEnvEq, hTickEq, hZ1Eq, hLifeEq, hVerEq, hLedEq.1, hLedEq.2,
         hCompEq.1, hCompEq.2, hFlags.1, hFlags.2.1, hFlags.2.2.1, hFlags.2.2.2.1,
         hFlags.2.2.2.2⟩

private theorem report_tampered_of_mem_reason
    {HId EId QId BId DId : Type}
    [DecidableEq DId]
    (digestOf : InvestigationAuditArchiveBundle HId EId QId BId DId → DId)
    (expected : InvestigationAuditArchiveBundle HId EId QId BId DId)
    (claimed : ClaimedAuditArchiveSurface DId)
    (reason : AuditArchiveTamperReason)
    (hMem : reason ∈ collectAuditArchiveTamperReasons (digestOf expected) expected claimed) :
    (verifyInvestigationAuditArchive digestOf expected claimed).status = .tamperedOrDrifted ∧
    reason ∈ (verifyInvestigationAuditArchive digestOf expected claimed).tamperReasons := by
  unfold verifyInvestigationAuditArchive
  dsimp only
  cases hR : collectAuditArchiveTamperReasons (digestOf expected) expected claimed with
  | nil =>
      rw [hR] at hMem
      cases hMem
  | cons r rs =>
      rw [hR] at hMem
      exact ⟨rfl, hMem⟩

/-- Adversarial Tamper Test 1: digest mismatch fails closed. -/
theorem verify_rejects_archive_digest_tamper
    {HId EId QId BId DId : Type}
    [DecidableEq DId]
    (digestOf : InvestigationAuditArchiveBundle HId EId QId BId DId → DId)
    (expected : InvestigationAuditArchiveBundle HId EId QId BId DId)
    (claimed : ClaimedAuditArchiveSurface DId)
    (hNe : claimed.claimedArchiveDigest ≠ digestOf expected) :
    let report := verifyInvestigationAuditArchive digestOf expected claimed
    report.status = .tamperedOrDrifted ∧
    .archiveDigestMismatch ∈ report.tamperReasons := by
  apply report_tampered_of_mem_reason
  simp [collectAuditArchiveTamperReasons, hNe]

/-- Adversarial Tamper Test 2: envelope digest mismatch fails closed. -/
theorem verify_rejects_envelope_digest_tamper
    {HId EId QId BId DId : Type}
    [DecidableEq DId]
    (digestOf : InvestigationAuditArchiveBundle HId EId QId BId DId → DId)
    (expected : InvestigationAuditArchiveBundle HId EId QId BId DId)
    (claimed : ClaimedAuditArchiveSurface DId)
    (hNe : claimed.envelopeDigest ≠ expected.envelopeDigest) :
    let report := verifyInvestigationAuditArchive digestOf expected claimed
    report.status = .tamperedOrDrifted ∧
    .envelopeDigestMismatch ∈ report.tamperReasons := by
  apply report_tampered_of_mem_reason
  simp [collectAuditArchiveTamperReasons, hNe]

/-- Adversarial Tamper Test 3: Zone-1 KV-prefix drift fails closed. -/
theorem verify_rejects_zone1_prefix_drift
    {HId EId QId BId DId : Type}
    [DecidableEq DId]
    (digestOf : InvestigationAuditArchiveBundle HId EId QId BId DId → DId)
    (expected : InvestigationAuditArchiveBundle HId EId QId BId DId)
    (claimed : ClaimedAuditArchiveSurface DId)
    (hNe : claimed.zone1PrefixText ≠ expected.zone1PrefixText) :
    let report := verifyInvestigationAuditArchive digestOf expected claimed
    report.status = .tamperedOrDrifted ∧
    .zone1PrefixDrift ∈ report.tamperReasons ∧
    report.zone1ZeroDrift = false := by
  have hBase := report_tampered_of_mem_reason digestOf expected claimed .zone1PrefixDrift
    (by simp [collectAuditArchiveTamperReasons, hNe])
  exact ⟨hBase.1, hBase.2, by simp [verifyInvestigationAuditArchive, hNe]⟩

/-- Adversarial Tamper Test 4: lifecycle state forgery fails closed. -/
theorem verify_rejects_lifecycle_tamper
    {HId EId QId BId DId : Type}
    [DecidableEq DId]
    (digestOf : InvestigationAuditArchiveBundle HId EId QId BId DId → DId)
    (expected : InvestigationAuditArchiveBundle HId EId QId BId DId)
    (claimed : ClaimedAuditArchiveSurface DId)
    (hNe : claimed.lifecycleState ≠ expected.lifecycleState) :
    let report := verifyInvestigationAuditArchive digestOf expected claimed
    report.status = .tamperedOrDrifted ∧
    .lifecycleStateMismatch ∈ report.tamperReasons := by
  apply report_tampered_of_mem_reason
  simp [collectAuditArchiveTamperReasons, hNe]

/-- Adversarial Tamper Test 5: ledger count truncation/inflation fails closed. -/
theorem verify_rejects_ledger_count_tamper
    {HId EId QId BId DId : Type}
    [DecidableEq DId]
    (digestOf : InvestigationAuditArchiveBundle HId EId QId BId DId → DId)
    (expected : InvestigationAuditArchiveBundle HId EId QId BId DId)
    (claimed : ClaimedAuditArchiveSurface DId)
    (hNe : claimed.redemptionCount ≠ expected.redemptionCount ∨
           claimed.revocationCount ≠ expected.revocationCount) :
    let report := verifyInvestigationAuditArchive digestOf expected claimed
    report.status = .tamperedOrDrifted ∧
    .ledgerCountMismatch ∈ report.tamperReasons := by
  apply report_tampered_of_mem_reason
  rcases hNe with h | h <;> simp [collectAuditArchiveTamperReasons, h]

/-- Adversarial Tamper Test 6: competing-hypothesis collapse or favored-path
    collapse fails closed. -/
theorem verify_rejects_hypothesis_collapse_or_favored_path
    {HId EId QId BId DId : Type}
    [DecidableEq DId]
    (digestOf : InvestigationAuditArchiveBundle HId EId QId BId DId → DId)
    (expected : InvestigationAuditArchiveBundle HId EId QId BId DId)
    (claimed : ClaimedAuditArchiveSurface DId)
    (hCol : claimed.competingHypothesisCount ≠ expected.competingHypothesisCount ∨
            claimed.favoredPathCollapsed = true) :
    let report := verifyInvestigationAuditArchive digestOf expected claimed
    report.status = .tamperedOrDrifted ∧
    .competingHypothesisCollapsed ∈ report.tamperReasons ∧
    report.competingHypothesesPreserved = false := by
  have hMem : .competingHypothesisCollapsed ∈
      collectAuditArchiveTamperReasons (digestOf expected) expected claimed := by
    rcases hCol with h | h <;> simp [collectAuditArchiveTamperReasons, h]
  have hBase := report_tampered_of_mem_reason digestOf expected claimed
    .competingHypothesisCollapsed hMem
  refine ⟨hBase.1, hBase.2, ?_⟩
  rcases hCol with h | h <;> simp [verifyInvestigationAuditArchive, h]

/-- Adversarial Tamper Test 7: setting ANY execution, auto-authorization,
    retroactive-authentication, runtime-execution, or WAL-mutation flag on a
    claimed archive fails closed with `.authorityEscalationDetected`. -/
theorem verify_rejects_authority_escalation
    {HId EId QId BId DId : Type}
    [DecidableEq DId]
    (digestOf : InvestigationAuditArchiveBundle HId EId QId BId DId → DId)
    (expected : InvestigationAuditArchiveBundle HId EId QId BId DId)
    (claimed : ClaimedAuditArchiveSurface DId)
    (hEsc : claimed.actionAuthorized = true ∨
            claimed.followUpAutoAuthorized = true ∨
            claimed.retroactiveHypothesisAuthenticated = true ∨
            claimed.runtimeExecuted = true ∨
            claimed.walMutated = true) :
    let report := verifyInvestigationAuditArchive digestOf expected claimed
    report.status = .tamperedOrDrifted ∧
    .authorityEscalationDetected ∈ report.tamperReasons ∧
    report.zeroAuthorityVerified = false := by
  have hFlag : claimedHasAuthorityEscalation claimed = true := by
    unfold claimedHasAuthorityEscalation
    rcases hEsc with h | h | h | h | h <;> simp [h]
  have hBase := report_tampered_of_mem_reason digestOf expected claimed
    .authorityEscalationDetected (by simp [collectAuditArchiveTamperReasons, hFlag])
  exact ⟨hBase.1, hBase.2, by simp [verifyInvestigationAuditArchive, hFlag]⟩

/-- Heuristic invariance: perturbing heuristic `missingClaims`/`modelFit` scores
    on the cold-recomputed hypotheses produces the exact same offline
    verification report. -/
theorem verify_archive_heuristic_invariance
    {RevId RId AId BId HId EId QId Obs SId MId DId : Type}
    [DecidableEq BId] [DecidableEq EId] [DecidableEq HId] [DecidableEq Obs]
    [DecidableEq SId] [DecidableEq DId]
    (digestOf : InvestigationAuditArchiveBundle HId EId QId BId DId → DId)
    (basePacket : TwoZoneTurnPacket)
    (renderZone2 : List (Zone2HypothesisCard HId EId QId) →
      List (ReadDiscriminatorCandidate BId) → String)
    (baseWalSnapshot : WorkspaceTemporalSnapshot)
    (forkName : String)
    (envelopeDigest : DId)
    (verdictStatus : ExternalHandoffStatus)
    (ticketDigest : Option DId)
    (approvalTime expiresAt auditTime : Nat)
    (revocations : List (TicketRevocationLedgerEntry RevId DId))
    (redemptions : List (RedemptionLedgerEntry RId AId HId BId DId))
    (sealOf : EId → EvidenceSeal EId SId)
    (queryVerify : BitemporalCoord)
    (mutsVerify : List (JournalMutation SId MId))
    (nodes : List (EvidenceNode EId))
    (fuel : Nat)
    (claimsExhaustive : Bool)
    (costOf pairCountOf : BId → Nat)
    (drillDownIdsVerify : List HId)
    (newMissing newFit : HId → Nat)
    (branches : List (BoundedBranchProposal BId HId EId Obs))
    (hypotheses : List (CompetingHypothesis HId EId QId))
    (redemption : TicketRedemptionResult RId AId HId BId DId)
    (verificationTime : Nat)
    (hasUnresolvedPostConflict : Bool)
    (claimed : ClaimedAuditArchiveSurface DId) :
    verifyInvestigationAuditArchive digestOf
      (buildInvestigationAuditArchiveBundle basePacket renderZone2 baseWalSnapshot forkName
        envelopeDigest verdictStatus ticketDigest approvalTime expiresAt auditTime
        revocations redemptions sealOf queryVerify mutsVerify nodes fuel claimsExhaustive costOf
        pairCountOf drillDownIdsVerify branches
        (hypotheses.map (perturbHeuristics newMissing newFit))
        redemption verificationTime hasUnresolvedPostConflict)
      claimed =
    verifyInvestigationAuditArchive digestOf
      (buildInvestigationAuditArchiveBundle basePacket renderZone2 baseWalSnapshot forkName
        envelopeDigest verdictStatus ticketDigest approvalTime expiresAt auditTime
        revocations redemptions sealOf queryVerify mutsVerify nodes fuel claimsExhaustive costOf
        pairCountOf drillDownIdsVerify branches hypotheses redemption verificationTime
        hasUnresolvedPostConflict)
      claimed := by
  have hArch := audit_archive_heuristic_invariance basePacket renderZone2 baseWalSnapshot forkName
    envelopeDigest verdictStatus ticketDigest approvalTime expiresAt auditTime
    revocations redemptions sealOf queryVerify mutsVerify nodes fuel claimsExhaustive costOf
    pairCountOf drillDownIdsVerify newMissing newFit branches hypotheses redemption
    verificationTime hasUnresolvedPostConflict
  rw [hArch]

/-- Unconditional non-authority of offline audit archive verification. -/
theorem verify_archive_always_non_authoritative
    {HId EId QId BId DId : Type}
    [DecidableEq DId]
    (digestOf : InvestigationAuditArchiveBundle HId EId QId BId DId → DId)
    (expected : InvestigationAuditArchiveBundle HId EId QId BId DId)
    (claimed : ClaimedAuditArchiveSurface DId) :
    let report := verifyInvestigationAuditArchive digestOf expected claimed
    NonAuthoritative report.authority ∧
    report.actionAuthorized = false ∧
    report.followUpAutoAuthorized = false ∧
    report.retroactiveHypothesisAuthenticated = false ∧
    report.runtimeExecuted = false ∧
    report.walMutated = false := by
  intro report
  exact ⟨zeroAuthorityReceipt_nonAuthoritative, rfl, rfl, rfl, rfl, rfl⟩

/-! ## Part 3: Cross-Session Multi-Archive Custody Diff & Formal Proofs -/

/-- Collect all fail-closed custody divergence violations between two
    cross-session archive surfaces `(before, after)`. -/
def collectCustodyDivergenceReasons
    {DId : Type} [DecidableEq DId]
    (before after : ClaimedAuditArchiveSurface DId) :
    List AuditArchiveCustodyDivergenceReason :=
  (if before.envelopeDigest == after.envelopeDigest then []
   else [.envelopeDigestMismatch]) ++
  (if before.ticketDigest == after.ticketDigest then []
   else [.ticketDigestMismatch]) ++
  (if before.zone1PrefixText == after.zone1PrefixText then []
   else [.zone1PrefixDrift]) ++
  (if decide (before.redemptionCount ≤ after.redemptionCount) then []
   else [.redemptionLedgerRollback]) ++
  (if decide (before.revocationCount ≤ after.revocationCount) then []
   else [.revocationLedgerRollback]) ++
  (if before.competingHypothesisCount == after.competingHypothesisCount then []
   else [.competingHypothesisCountDrift]) ++
  (if decide (before.auditTime ≤ after.auditTime) then []
   else [.nonMonotoneAuditTimestamp]) ++
  (if !claimedHasAuthorityEscalation before && !claimedHasAuthorityEscalation after &&
      !before.favoredPathCollapsed && !after.favoredPathCollapsed then []
   else [.authorityEscalationDetected])

/-- Deterministically compare two cross-session audit archive surfaces
    `(before, after)` to certify chain-of-custody replay or monotone lifecycle
    progression, failing closed on any rollback, prefix drift, or authority
    escalation. -/
def diffInvestigationAuditArchives
    {DId : Type} [DecidableEq DId]
    (before after : ClaimedAuditArchiveSurface DId) :
    AuditArchiveCustodyDiff DId :=
  let reasons := collectCustodyDivergenceReasons before after
  let kind : AuditArchiveCustodyDiffKind :=
    match reasons with
    | _ :: _ => .custodyDivergence
    | [] =>
        if before.claimedArchiveDigest == after.claimedArchiveDigest &&
           before.lifecycleState == after.lifecycleState &&
           before.redemptionCount == after.redemptionCount &&
           before.revocationCount == after.revocationCount then
          .identicalReplay
        else if after.lifecycleState == .reopenedForRegression then
          .regressionReopened
        else
          .monotoneLifecycleAdvance
  { diffKind := kind
    divergenceReasons := reasons
    beforeArchiveDigest := before.claimedArchiveDigest
    afterArchiveDigest := after.claimedArchiveDigest
    envelopeDigest := before.envelopeDigest
    beforeLifecycle := before.lifecycleState
    afterLifecycle := after.lifecycleState
    redemptionDelta := after.redemptionCount - before.redemptionCount
    revocationDelta := after.revocationCount - before.revocationCount
    zone1ZeroDrift := before.zone1PrefixText == after.zone1PrefixText
    monotoneLedgerCounters :=
      decide (before.redemptionCount ≤ after.redemptionCount) &&
      decide (before.revocationCount ≤ after.revocationCount)
    authority := zeroAuthorityReceipt
    actionAuthorized := false
    followUpAutoAuthorized := false
    retroactiveHypothesisAuthenticated := false
    runtimeExecuted := false
    walMutated := false }

private theorem custody_diverged_of_mem_reason
    {DId : Type} [DecidableEq DId]
    (before after : ClaimedAuditArchiveSurface DId)
    (reason : AuditArchiveCustodyDivergenceReason)
    (hMem : reason ∈ collectCustodyDivergenceReasons before after) :
    (diffInvestigationAuditArchives before after).diffKind = .custodyDivergence ∧
    reason ∈ (diffInvestigationAuditArchives before after).divergenceReasons := by
  unfold diffInvestigationAuditArchives
  cases hR : collectCustodyDivergenceReasons before after with
  | nil =>
      rw [hR] at hMem
      cases hMem
  | cons r rs =>
      rw [hR] at hMem
      exact ⟨rfl, hMem⟩

/-- Reflexivity: comparing any genuine Slice 86 archive surface with itself
    always classifies `.identicalReplay` with zero divergence reasons,
    Zone-1 zero-drift, monotone ledger counters, and zero deltas. -/
theorem custody_diff_reflexive_authentic
    {RevId RId AId BId HId EId QId Obs SId MId DId : Type}
    [DecidableEq BId] [DecidableEq EId] [DecidableEq HId] [DecidableEq Obs]
    [DecidableEq SId] [DecidableEq DId]
    (digestOf : InvestigationAuditArchiveBundle HId EId QId BId DId → DId)
    (basePacket : TwoZoneTurnPacket)
    (renderZone2 : List (Zone2HypothesisCard HId EId QId) →
      List (ReadDiscriminatorCandidate BId) → String)
    (baseWalSnapshot : WorkspaceTemporalSnapshot)
    (forkName : String)
    (envelopeDigest : DId)
    (verdictStatus : ExternalHandoffStatus)
    (ticketDigest : Option DId)
    (approvalTime expiresAt auditTime : Nat)
    (revocations : List (TicketRevocationLedgerEntry RevId DId))
    (redemptions : List (RedemptionLedgerEntry RId AId HId BId DId))
    (sealOf : EId → EvidenceSeal EId SId)
    (queryVerify : BitemporalCoord)
    (mutsVerify : List (JournalMutation SId MId))
    (nodes : List (EvidenceNode EId))
    (fuel : Nat)
    (claimsExhaustive : Bool)
    (costOf pairCountOf : BId → Nat)
    (drillDownIdsVerify : List HId)
    (branches : List (BoundedBranchProposal BId HId EId Obs))
    (hypotheses : List (CompetingHypothesis HId EId QId))
    (redemption : TicketRedemptionResult RId AId HId BId DId)
    (verificationTime : Nat)
    (hasUnresolvedPostConflict : Bool) :
    let archive := buildInvestigationAuditArchiveBundle basePacket renderZone2 baseWalSnapshot
      forkName envelopeDigest verdictStatus ticketDigest approvalTime expiresAt auditTime
      revocations redemptions sealOf queryVerify mutsVerify nodes fuel claimsExhaustive costOf
      pairCountOf drillDownIdsVerify branches hypotheses redemption verificationTime
      hasUnresolvedPostConflict
    let surface := projectArchiveToClaimedSurface digestOf archive
    let diff := diffInvestigationAuditArchives surface surface
    diff.diffKind = .identicalReplay ∧
    diff.divergenceReasons = [] ∧
    diff.zone1ZeroDrift = true ∧
    diff.monotoneLedgerCounters = true ∧
    diff.redemptionDelta = 0 ∧
    diff.revocationDelta = 0 := by
  intro archive surface diff
  have hPres := audit_archive_preserves_all_competing_hypotheses basePacket renderZone2
    baseWalSnapshot forkName envelopeDigest verdictStatus ticketDigest approvalTime expiresAt
    auditTime revocations redemptions sealOf queryVerify mutsVerify nodes fuel claimsExhaustive
    costOf pairCountOf drillDownIdsVerify branches hypotheses redemption verificationTime
    hasUnresolvedPostConflict
  have hNonAuth := audit_archive_always_non_authoritative basePacket renderZone2
    baseWalSnapshot forkName envelopeDigest verdictStatus ticketDigest approvalTime expiresAt
    auditTime revocations redemptions sealOf queryVerify mutsVerify nodes fuel claimsExhaustive
    costOf pairCountOf drillDownIdsVerify branches hypotheses redemption verificationTime
    hasUnresolvedPostConflict
  have hNoCol : archive.postVerificationPacket.favoredPathCollapsed = false := hPres.2.1
  have hAct : archive.actionAuthorized = false := hNonAuth.2.1
  have hFollow : archive.followUpAutoAuthorized = false := hNonAuth.2.2.1
  have hRetro : archive.retroactiveHypothesisAuthenticated = false := hNonAuth.2.2.2.1
  have hExec : archive.runtimeExecuted = false := hNonAuth.2.2.2.2.1
  have hWal : archive.walMutated = false := hNonAuth.2.2.2.2.2.1
  have hReasons : collectCustodyDivergenceReasons surface surface = [] := by
    simp [collectCustodyDivergenceReasons, surface, projectArchiveToClaimedSurface,
          claimedHasAuthorityEscalation, hNoCol, hAct, hFollow, hRetro, hExec, hWal]
  dsimp only [diff, diffInvestigationAuditArchives]
  rw [hReasons]
  simp [surface, projectArchiveToClaimedSurface]

/-- Adversarial Custody Test 1: redemption ledger rollback / truncation fails
    closed into `.custodyDivergence`. -/
theorem custody_diff_rejects_redemption_rollback
    {DId : Type} [DecidableEq DId]
    (before after : ClaimedAuditArchiveSurface DId)
    (hRoll : after.redemptionCount < before.redemptionCount) :
    let diff := diffInvestigationAuditArchives before after
    diff.diffKind = .custodyDivergence ∧
    .redemptionLedgerRollback ∈ diff.divergenceReasons ∧
    diff.monotoneLedgerCounters = false := by
  have hNotLe : ¬ (before.redemptionCount ≤ after.redemptionCount) := Nat.not_le.mpr hRoll
  have hBase := custody_diverged_of_mem_reason before after .redemptionLedgerRollback
    (by simp [collectCustodyDivergenceReasons, hNotLe])
  exact ⟨hBase.1, hBase.2, by simp [diffInvestigationAuditArchives, hNotLe]⟩

/-- Adversarial Custody Test 2: revocation ledger rollback / truncation fails
    closed into `.custodyDivergence`. -/
theorem custody_diff_rejects_revocation_rollback
    {DId : Type} [DecidableEq DId]
    (before after : ClaimedAuditArchiveSurface DId)
    (hRoll : after.revocationCount < before.revocationCount) :
    let diff := diffInvestigationAuditArchives before after
    diff.diffKind = .custodyDivergence ∧
    .revocationLedgerRollback ∈ diff.divergenceReasons ∧
    diff.monotoneLedgerCounters = false := by
  have hNotLe : ¬ (before.revocationCount ≤ after.revocationCount) := Nat.not_le.mpr hRoll
  have hBase := custody_diverged_of_mem_reason before after .revocationLedgerRollback
    (by simp [collectCustodyDivergenceReasons, hNotLe])
  exact ⟨hBase.1, hBase.2, by simp [diffInvestigationAuditArchives, hNotLe]⟩

/-- Adversarial Custody Test 3: Zone-1 KV-prefix drift across sessions fails
    closed into `.custodyDivergence`. -/
theorem custody_diff_rejects_zone1_drift
    {DId : Type} [DecidableEq DId]
    (before after : ClaimedAuditArchiveSurface DId)
    (hDrift : before.zone1PrefixText ≠ after.zone1PrefixText) :
    let diff := diffInvestigationAuditArchives before after
    diff.diffKind = .custodyDivergence ∧
    .zone1PrefixDrift ∈ diff.divergenceReasons ∧
    diff.zone1ZeroDrift = false := by
  have hBase := custody_diverged_of_mem_reason before after .zone1PrefixDrift
    (by simp [collectCustodyDivergenceReasons, hDrift])
  exact ⟨hBase.1, hBase.2, by simp [diffInvestigationAuditArchives, hDrift]⟩

/-- Adversarial Custody Test 4: cross-envelope comparison fails closed into
    `.custodyDivergence`. -/
theorem custody_diff_rejects_envelope_mismatch
    {DId : Type} [DecidableEq DId]
    (before after : ClaimedAuditArchiveSurface DId)
    (hNe : before.envelopeDigest ≠ after.envelopeDigest) :
    let diff := diffInvestigationAuditArchives before after
    diff.diffKind = .custodyDivergence ∧
    .envelopeDigestMismatch ∈ diff.divergenceReasons := by
  apply custody_diverged_of_mem_reason
  simp [collectCustodyDivergenceReasons, hNe]

/-- Adversarial Custody Test 5: any authority escalation or favored-path
    collapse on either archive fails closed into `.custodyDivergence`. -/
theorem custody_diff_rejects_authority_escalation
    {DId : Type} [DecidableEq DId]
    (before after : ClaimedAuditArchiveSurface DId)
    (hEsc : claimedHasAuthorityEscalation before = true ∨
            claimedHasAuthorityEscalation after = true ∨
            before.favoredPathCollapsed = true ∨
            after.favoredPathCollapsed = true) :
    let diff := diffInvestigationAuditArchives before after
    diff.diffKind = .custodyDivergence ∧
    .authorityEscalationDetected ∈ diff.divergenceReasons := by
  apply custody_diverged_of_mem_reason
  rcases hEsc with h | h | h | h <;> simp [collectCustodyDivergenceReasons, h]

/-- Soundness of non-divergent custody diffs: whenever `diffKind ≠ .custodyDivergence`,
    envelopes and tickets match, Zone-1 zero-drift holds, both ledger counters
    and audit timestamps are monotone non-decreasing, competing-hypothesis count
    is invariant, and both archives carry zero authority. -/
theorem custody_diff_non_divergent_implies_monotone_and_zero_drift
    {DId : Type} [DecidableEq DId]
    (before after : ClaimedAuditArchiveSurface DId)
    (hOk : (diffInvestigationAuditArchives before after).diffKind ≠ .custodyDivergence) :
    before.envelopeDigest = after.envelopeDigest ∧
    before.ticketDigest = after.ticketDigest ∧
    before.zone1PrefixText = after.zone1PrefixText ∧
    before.redemptionCount ≤ after.redemptionCount ∧
    before.revocationCount ≤ after.revocationCount ∧
    before.competingHypothesisCount = after.competingHypothesisCount ∧
    before.auditTime ≤ after.auditTime ∧
    claimedHasAuthorityEscalation before = false ∧
    claimedHasAuthorityEscalation after = false ∧
    before.favoredPathCollapsed = false ∧
    after.favoredPathCollapsed = false := by
  have hNil : collectCustodyDivergenceReasons before after = [] := by
    unfold diffInvestigationAuditArchives at hOk
    cases hR : collectCustodyDivergenceReasons before after with
    | nil => rfl
    | cons _ _ =>
        rw [hR] at hOk
        exact False.elim (hOk rfl)
  unfold collectCustodyDivergenceReasons at hNil
  repeat rw [append_eq_nil_iff] at hNil
  rcases hNil with ⟨⟨⟨⟨⟨⟨⟨hEnv, hTick⟩, hZ1⟩, hRed⟩, hRev⟩, hComp⟩, hTime⟩, hEsc⟩
  have hEnvEq : before.envelopeDigest = after.envelopeDigest := by
    by_cases h : before.envelopeDigest = after.envelopeDigest
    · exact h
    · simp [h] at hEnv
  have hTickEq : before.ticketDigest = after.ticketDigest := by
    by_cases h : before.ticketDigest = after.ticketDigest
    · exact h
    · simp [h] at hTick
  have hZ1Eq : before.zone1PrefixText = after.zone1PrefixText := by
    by_cases h : before.zone1PrefixText = after.zone1PrefixText
    · exact h
    · simp [h] at hZ1
  have hRedLe : before.redemptionCount ≤ after.redemptionCount := by
    by_cases h : before.redemptionCount ≤ after.redemptionCount
    · exact h
    · simp [h] at hRed
  have hRevLe : before.revocationCount ≤ after.revocationCount := by
    by_cases h : before.revocationCount ≤ after.revocationCount
    · exact h
    · simp [h] at hRev
  have hCompEq : before.competingHypothesisCount = after.competingHypothesisCount := by
    by_cases h : before.competingHypothesisCount = after.competingHypothesisCount
    · exact h
    · simp [h] at hComp
  have hTimeLe : before.auditTime ≤ after.auditTime := by
    by_cases h : before.auditTime ≤ after.auditTime
    · exact h
    · simp [h] at hTime
  have hNoEsc :
      claimedHasAuthorityEscalation before = false ∧
      claimedHasAuthorityEscalation after = false ∧
      before.favoredPathCollapsed = false ∧
      after.favoredPathCollapsed = false := by
    cases h1 : claimedHasAuthorityEscalation before <;>
    cases h2 : claimedHasAuthorityEscalation after <;>
    cases h3 : before.favoredPathCollapsed <;>
    cases h4 : after.favoredPathCollapsed <;>
    simp_all
  exact ⟨hEnvEq, hTickEq, hZ1Eq, hRedLe, hRevLe, hCompEq, hTimeLe,
         hNoEsc.1, hNoEsc.2.1, hNoEsc.2.2.1, hNoEsc.2.2.2⟩

/-- Classification theorem: a clean transition into `.reopenedForRegression`
    classifies `.regressionReopened`. -/
theorem custody_diff_classifies_regression_reopen
    {DId : Type} [DecidableEq DId]
    (before after : ClaimedAuditArchiveSurface DId)
    (hClean : collectCustodyDivergenceReasons before after = [])
    (hDigNe : before.claimedArchiveDigest ≠ after.claimedArchiveDigest)
    (hReopen : after.lifecycleState = .reopenedForRegression) :
    (diffInvestigationAuditArchives before after).diffKind = .regressionReopened := by
  unfold diffInvestigationAuditArchives
  rw [hClean]
  simp [hDigNe, hReopen]

/-- Classification theorem: a clean non-identical transition whose target
    lifecycle is not `.reopenedForRegression` classifies
    `.monotoneLifecycleAdvance`. -/
theorem custody_diff_classifies_monotone_lifecycle_advance
    {DId : Type} [DecidableEq DId]
    (before after : ClaimedAuditArchiveSurface DId)
    (hClean : collectCustodyDivergenceReasons before after = [])
    (hDigNe : before.claimedArchiveDigest ≠ after.claimedArchiveDigest)
    (hNotReopen : after.lifecycleState ≠ .reopenedForRegression) :
    (diffInvestigationAuditArchives before after).diffKind = .monotoneLifecycleAdvance := by
  unfold diffInvestigationAuditArchives
  rw [hClean]
  simp [hDigNe, hNotReopen]

/-- Unconditional non-authority of cross-session multi-archive custody diffs. -/
theorem custody_diff_always_non_authoritative
    {DId : Type} [DecidableEq DId]
    (before after : ClaimedAuditArchiveSurface DId) :
    let diff := diffInvestigationAuditArchives before after
    NonAuthoritative diff.authority ∧
    diff.actionAuthorized = false ∧
    diff.followUpAutoAuthorized = false ∧
    diff.retroactiveHypothesisAuthenticated = false ∧
    diff.runtimeExecuted = false ∧
    diff.walMutated = false := by
  intro diff
  exact ⟨zeroAuthorityReceipt_nonAuthoritative, rfl, rfl, rfl, rfl, rfl⟩

/-! ## Part 4: Master Slice 87 Soundness Theorem -/

/-- Master Slice 87 Soundness Theorem:
    Unifies offline deterministic audit archive verification (completeness on
    genuine Slice 86 archives, heuristic invariance, unconditional non-authority)
    and cross-session multi-archive custody diff (reflexive identical replay,
    Zone-1 zero-drift, monotone ledger counters, unconditional non-authority). -/
theorem audit_archive_offline_verification_and_custody_diff_soundness
    {RevId RId AId BId HId EId QId Obs SId MId DId : Type}
    [DecidableEq BId] [DecidableEq EId] [DecidableEq HId] [DecidableEq Obs]
    [DecidableEq SId] [DecidableEq DId]
    (digestOf : InvestigationAuditArchiveBundle HId EId QId BId DId → DId)
    (basePacket : TwoZoneTurnPacket)
    (renderZone2 : List (Zone2HypothesisCard HId EId QId) →
      List (ReadDiscriminatorCandidate BId) → String)
    (baseWalSnapshot : WorkspaceTemporalSnapshot)
    (forkName : String)
    (envelopeDigest : DId)
    (verdictStatus : ExternalHandoffStatus)
    (ticketDigest : Option DId)
    (approvalTime expiresAt auditTime : Nat)
    (revocations : List (TicketRevocationLedgerEntry RevId DId))
    (redemptions : List (RedemptionLedgerEntry RId AId HId BId DId))
    (sealOf : EId → EvidenceSeal EId SId)
    (queryVerify : BitemporalCoord)
    (mutsVerify : List (JournalMutation SId MId))
    (nodes : List (EvidenceNode EId))
    (fuel : Nat)
    (claimsExhaustive : Bool)
    (costOf pairCountOf : BId → Nat)
    (drillDownIdsVerify : List HId)
    (newMissing newFit : HId → Nat)
    (branches : List (BoundedBranchProposal BId HId EId Obs))
    (hypotheses : List (CompetingHypothesis HId EId QId))
    (redemption : TicketRedemptionResult RId AId HId BId DId)
    (verificationTime : Nat)
    (hasUnresolvedPostConflict : Bool) :
    let archive := buildInvestigationAuditArchiveBundle basePacket renderZone2 baseWalSnapshot
      forkName envelopeDigest verdictStatus ticketDigest approvalTime expiresAt auditTime
      revocations redemptions sealOf queryVerify mutsVerify nodes fuel claimsExhaustive costOf
      pairCountOf drillDownIdsVerify branches hypotheses redemption verificationTime
      hasUnresolvedPostConflict
    let surface := projectArchiveToClaimedSurface digestOf archive
    let report := verifyInvestigationAuditArchive digestOf archive surface
    let diff := diffInvestigationAuditArchives surface surface
    report.status = .verifiedAuthentic ∧
    report.tamperReasons = [] ∧
    report.zone1ZeroDrift = true ∧
    report.competingHypothesesPreserved = true ∧
    report.zeroAuthorityVerified = true ∧
    verifyInvestigationAuditArchive digestOf
      (buildInvestigationAuditArchiveBundle basePacket renderZone2 baseWalSnapshot forkName
        envelopeDigest verdictStatus ticketDigest approvalTime expiresAt auditTime
        revocations redemptions sealOf queryVerify mutsVerify nodes fuel claimsExhaustive costOf
        pairCountOf drillDownIdsVerify branches
        (hypotheses.map (perturbHeuristics newMissing newFit))
        redemption verificationTime hasUnresolvedPostConflict)
      surface = report ∧
    NonAuthoritative report.authority ∧
    report.actionAuthorized = false ∧
    report.followUpAutoAuthorized = false ∧
    report.retroactiveHypothesisAuthenticated = false ∧
    report.runtimeExecuted = false ∧
    report.walMutated = false ∧
    diff.diffKind = .identicalReplay ∧
    diff.divergenceReasons = [] ∧
    diff.zone1ZeroDrift = true ∧
    diff.monotoneLedgerCounters = true ∧
    diff.redemptionDelta = 0 ∧
    diff.revocationDelta = 0 ∧
    NonAuthoritative diff.authority ∧
    diff.actionAuthorized = false ∧
    diff.followUpAutoAuthorized = false ∧
    diff.retroactiveHypothesisAuthenticated = false ∧
    diff.runtimeExecuted = false ∧
    diff.walMutated = false := by
  intro archive surface report diff
  have hVer := verify_authentic_slice86_archive_succeeds digestOf basePacket renderZone2
    baseWalSnapshot forkName envelopeDigest verdictStatus ticketDigest approvalTime expiresAt
    auditTime revocations redemptions sealOf queryVerify mutsVerify nodes fuel claimsExhaustive
    costOf pairCountOf drillDownIdsVerify branches hypotheses redemption verificationTime
    hasUnresolvedPostConflict
  have hHeur := verify_archive_heuristic_invariance digestOf basePacket renderZone2
    baseWalSnapshot forkName envelopeDigest verdictStatus ticketDigest approvalTime expiresAt
    auditTime revocations redemptions sealOf queryVerify mutsVerify nodes fuel claimsExhaustive
    costOf pairCountOf drillDownIdsVerify newMissing newFit branches hypotheses redemption
    verificationTime hasUnresolvedPostConflict surface
  have hVerNonAuth := verify_archive_always_non_authoritative digestOf archive surface
  have hDiffRefl := custody_diff_reflexive_authentic digestOf basePacket renderZone2
    baseWalSnapshot forkName envelopeDigest verdictStatus ticketDigest approvalTime expiresAt
    auditTime revocations redemptions sealOf queryVerify mutsVerify nodes fuel claimsExhaustive
    costOf pairCountOf drillDownIdsVerify branches hypotheses redemption verificationTime
    hasUnresolvedPostConflict
  have hDiffNonAuth := custody_diff_always_non_authoritative surface surface
  exact ⟨hVer.1, hVer.2.1, hVer.2.2.1, hVer.2.2.2.1, hVer.2.2.2.2,
         hHeur,
         hVerNonAuth.1, hVerNonAuth.2.1, hVerNonAuth.2.2.1, hVerNonAuth.2.2.2.1,
         hVerNonAuth.2.2.2.2.1, hVerNonAuth.2.2.2.2.2,
         hDiffRefl.1, hDiffRefl.2.1, hDiffRefl.2.2.1, hDiffRefl.2.2.2.1,
         hDiffRefl.2.2.2.2.1, hDiffRefl.2.2.2.2.2,
         hDiffNonAuth.1, hDiffNonAuth.2.1, hDiffNonAuth.2.2.1, hDiffNonAuth.2.2.2.1,
         hDiffNonAuth.2.2.2.2.1, hDiffNonAuth.2.2.2.2.2⟩

end AuditArchiveOfflineVerificationAndCustodyDiff
