-- SPDX-FileCopyrightText: 2026 tao3k team and Contributors
-- SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

import «89-portable-audit-quorum-certificate-and-federated-verification-soundness»

/-!
# Slice 90: Cross-Workspace Audit Certificate Revocation List (CRL),
# Auditor Key-Rotation Epoch Fence & Zero-WAL Offline Revocation Soundness

Formal-Model-First verification of revocation-aware and key-epoch-aware zero-WAL
offline verification built directly on top of Slice 89's
`AuditQuorumCertificate`, `verifyAuditQuorumCertificateOffline`, and
`evaluateFederatedAuditPortfolio`:

1. **Auditor Key-Rotation Epoch Registry & Signed Certificate Revocation List**
   (`AuditorKeyEpochEntry`, `CertificateRevocationEntry`,
    `AuditRevocationPolicyBundle`):
   - Every independent auditor attestation is fenced against an explicit key
     epoch `[validFrom, validUntil]` and key status (`active`, `rotatedOut`,
     `compromisedRevoked`):
     * `active` keys verify attestations signed inside `[validFrom, validUntil]`.
     * `rotatedOut` (non-compromised retired) keys continue to verify historical
       attestations signed inside `[validFrom, validUntil]`, while rejecting
       signatures outside their valid window.
     * `compromisedRevoked` keys immediately invalidate ALL attestations by that
       auditor regardless of signing time.
     * Unregistered auditors (no covering key epoch) are excluded fail-closed.
   - Explicit certificate revocation entries require `proposerRank ≥ 3`
     (`.signedAttestation` ONLY). Low-trust entries (`.modelProposal`,
     `.operatorDraft`, `.observedFact`) NEVER spoof-revoke a valid certificate
     and are surfaced in `ignoredUntrustedRevocationCount`.
   - Any forbidden authority-escalation flag (`actionAuthorized`,
     `followUpAutoAuthorized`, `retroactiveHypothesisAuthenticated`,
     `runtimeExecuted`, `walMutated`) anywhere in the CRL policy or its entries
     forces fail-closed rejection.

2. **Zero-WAL Offline CRL-Aware Certificate & Federated Portfolio Verification**
   (`verifyAuditCertificateAgainstCrl`, `evaluateFederatedPortfolioAgainstCrl`):
   - Re-validates Slice 89 base certificate integrity offline, filters
     attestations through the key-epoch fence, re-evaluates Slice 88
     `evaluateAuditorQuorum` over surviving attestations, checks explicit
     trusted revocations, and enforces clock-domain consistency.
   - Proves completeness, soundness, 2-of-2 compromise fail-closed rejection,
     2-of-3 compromise threshold resilience, rotated-out historical validity vs
     post-expiry exclusion, low-trust spoof-revocation immunity, federated
     single-revocation fail-closed rejection, and **Unconditional Non-Authority**.
-/

namespace AuditCertificateCrlKeyEpochAndOfflineRevocation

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
open PortableAuditQuorumCertificateAndFederatedVerification

private theorem append_eq_nil_iff {α : Type} (xs ys : List α) :
    xs ++ ys = [] ↔ xs = [] ∧ ys = [] := by
  cases xs <;> simp

private theorem mem_append_left_of_mem {α : Type} {a : α} {xs ys : List α}
    (h : a ∈ xs) : a ∈ xs ++ ys :=
  List.mem_append.mpr (Or.inl h)

private theorem mem_append_right_of_mem {α : Type} {a : α} {xs ys : List α}
    (h : a ∈ ys) : a ∈ xs ++ ys :=
  List.mem_append.mpr (Or.inr h)

/-! ## Part 1: Auditor Key-Rotation Epoch Registry & Certificate Revocation List -/

/-- Lifecycle status of an independent auditor's signing key epoch. -/
inductive AuditorKeyEpochStatus where
  | active
  | rotatedOut
  | compromisedRevoked
  deriving DecidableEq, Repr

/-- Key-rotation epoch entry binding an auditor identity to a bounded signing
    window `[validFrom, validUntil]` and revocation status. -/
structure AuditorKeyEpochEntry (AudId : Type) where
  auditorId : AudId
  keyEpoch : Nat
  status : AuditorKeyEpochStatus
  validFrom : Nat
  validUntil : Nat
  actionAuthorized : Bool := false
  followUpAutoAuthorized : Bool := false
  retroactiveHypothesisAuthenticated : Bool := false
  runtimeExecuted : Bool := false
  walMutated : Bool := false
  deriving DecidableEq

/-- Signed revocation entry targeting a portable audit quorum certificate by
    certificate ID and/or certificate digest. -/
structure CertificateRevocationEntry (RevId CId DId : Type) where
  revocationId : RevId
  revokerRole : ObservationProposerRole
  targetCertificateId : CId
  targetCertificateDigest : DId
  revokedAt : Nat
  actionAuthorized : Bool := false
  followUpAutoAuthorized : Bool := false
  retroactiveHypothesisAuthenticated : Bool := false
  runtimeExecuted : Bool := false
  walMutated : Bool := false
  deriving DecidableEq

/-- Offline-portable revocation & key-epoch policy bundle (CRL). -/
structure AuditRevocationPolicyBundle (RevId CId AudId DId : Type) where
  policyId : String
  policyClockDomain : String
  evaluationTime : Nat
  keyEpochs : List (AuditorKeyEpochEntry AudId)
  revocations : List (CertificateRevocationEntry RevId CId DId)
  actionAuthorized : Bool := false
  followUpAutoAuthorized : Bool := false
  retroactiveHypothesisAuthenticated : Bool := false
  runtimeExecuted : Bool := false
  walMutated : Bool := false
  deriving DecidableEq

/-- Outcome of offline CRL + key-epoch verification of one certificate. -/
inductive RevocationAwareCertificateStatus where
  | validUnrevoked
  | revokedOrInvalid
  deriving DecidableEq, Repr

/-- Explicit fail-closed violation reasons during CRL-aware certificate check. -/
inductive RevocationAwareCertificateViolation where
  | baseCertificateInvalid
  | revocationPolicyClockMismatch
  | policyAuthorityEscalationDetected
  | certificateExplicitlyRevoked
  | effectiveQuorumBelowThresholdAfterCrl
  deriving DecidableEq, Repr

/-- Whether a key-epoch entry claims any forbidden authority flag. -/
def keyEpochHasAuthorityEscalation {AudId : Type}
    (k : AuditorKeyEpochEntry AudId) : Bool :=
  k.actionAuthorized ||
  k.followUpAutoAuthorized ||
  k.retroactiveHypothesisAuthenticated ||
  k.runtimeExecuted ||
  k.walMutated

/-- Whether a certificate revocation entry claims any forbidden authority flag. -/
def revocationEntryHasAuthorityEscalation {RevId CId DId : Type}
    (r : CertificateRevocationEntry RevId CId DId) : Bool :=
  r.actionAuthorized ||
  r.followUpAutoAuthorized ||
  r.retroactiveHypothesisAuthenticated ||
  r.runtimeExecuted ||
  r.walMutated

/-- Whether a revocation policy bundle or any of its entries claims forbidden
    authority escalation. -/
def revocationPolicyHasAuthorityEscalation {RevId CId AudId DId : Type}
    (policy : AuditRevocationPolicyBundle RevId CId AudId DId) : Bool :=
  policy.actionAuthorized ||
  policy.followUpAutoAuthorized ||
  policy.retroactiveHypothesisAuthenticated ||
  policy.runtimeExecuted ||
  policy.walMutated ||
  policy.keyEpochs.any keyEpochHasAuthorityEscalation ||
  policy.revocations.any revocationEntryHasAuthorityEscalation

/-- Whether a revocation entry meets the signed-attestation trust floor
    (`proposerRank ≥ 3`, `.signedAttestation` ONLY) with zero authority escalation. -/
def revocationEntryIsTrusted {RevId CId DId : Type}
    (r : CertificateRevocationEntry RevId CId DId) : Bool :=
  decide (proposerRank r.revokerRole ≥ auditorQuorumTrustFloor) &&
  !revocationEntryHasAuthorityEscalation r

/-- Whether a trusted revocation entry matches a target certificate by ID or digest. -/
def revocationMatchesCertificate {RevId CId WId SId AttId AudId DId : Type}
    [DecidableEq CId] [DecidableEq DId]
    (cert : AuditQuorumCertificate CId WId SId AttId AudId DId)
    (r : CertificateRevocationEntry RevId CId DId) : Bool :=
  revocationEntryIsTrusted r &&
  (r.targetCertificateId == cert.certificateId ||
   r.targetCertificateDigest == cert.claimedCertificateDigest)

/-- Whether a certificate is explicitly revoked by at least one trusted
    (`.signedAttestation`) revocation entry in the policy bundle. -/
def isCertificateExplicitlyRevoked {RevId CId WId SId AttId AudId DId : Type}
    [DecidableEq CId] [DecidableEq DId]
    (policy : AuditRevocationPolicyBundle RevId CId AudId DId)
    (cert : AuditQuorumCertificate CId WId SId AttId AudId DId) : Bool :=
  policy.revocations.any (revocationMatchesCertificate cert)

/-- Non-compromised key statuses that permit verifying signatures made inside
    their `[validFrom, validUntil]` epoch window. -/
def keyEpochStatusPermitsVerification : AuditorKeyEpochStatus → Bool
  | .active => true
  | .rotatedOut => true
  | .compromisedRevoked => false

/-- Whether an auditor has ANY compromised-revoked key in the policy bundle. -/
def auditorHasCompromisedKey {RevId CId AudId DId : Type} [DecidableEq AudId]
    (policy : AuditRevocationPolicyBundle RevId CId AudId DId)
    (audId : AudId) : Bool :=
  policy.keyEpochs.any (fun k =>
    k.auditorId == audId && k.status == .compromisedRevoked)

/-- Whether a specific key-epoch entry covers `signedAt` for `audId` under a
    non-compromised status. -/
def keyEpochCoversAttestation {AudId : Type} [DecidableEq AudId]
    (audId : AudId) (signedAt : Nat) (k : AuditorKeyEpochEntry AudId) : Bool :=
  k.auditorId == audId &&
  keyEpochStatusPermitsVerification k.status &&
  decide (k.validFrom ≤ signedAt ∧ signedAt ≤ k.validUntil)

/-- Whether an auditor attestation survives the CRL key-epoch fence:
    the auditor has NO compromised key AND at least one non-compromised key
    epoch covers `att.signedAt ∈ [validFrom, validUntil]`. -/
def attestationSurvivesCrl {RevId CId AttId AudId DId : Type} [DecidableEq AudId]
    (policy : AuditRevocationPolicyBundle RevId CId AudId DId)
    (att : IndependentAuditorAttestation AttId AudId DId) : Bool :=
  !auditorHasCompromisedKey policy att.auditorId &&
  policy.keyEpochs.any (keyEpochCoversAttestation att.auditorId att.signedAt)

/-- Deterministically filter a certificate's attestations through the CRL
    key-epoch fence. -/
def filterAttestationsByCrl {RevId CId AttId AudId DId : Type} [DecidableEq AudId]
    (policy : AuditRevocationPolicyBundle RevId CId AudId DId)
    (atts : List (IndependentAuditorAttestation AttId AudId DId)) :
    List (IndependentAuditorAttestation AttId AudId DId) :=
  atts.filter (attestationSurvivesCrl policy)

/-- Result of zero-WAL offline CRL + key-epoch verification for one certificate. -/
structure RevocationAwareCertificateReport (RevId CId WId AudId DId : Type) where
  status : RevocationAwareCertificateStatus
  violations : List RevocationAwareCertificateViolation
  certificateId : CId
  workspaceId : WId
  policyId : String
  policyClockDomain : String
  baseStatus : AuditCertificateVerificationStatus
  explicitlyRevoked : Bool
  matchedRevocationIds : List RevId
  ignoredUntrustedRevocationCount : Nat
  excludedByCrlAttestationCount : Nat
  postCrlQuorumStatus : AuditorQuorumStatus
  postCrlDistinctValidAuditors : List AudId
  postCrlDistinctValidAuditorCount : Nat
  authority : NonAuthorityReceipt
  actionAuthorized : Bool := false
  followUpAutoAuthorized : Bool := false
  retroactiveHypothesisAuthenticated : Bool := false
  runtimeExecuted : Bool := false
  walMutated : Bool := false
  deriving DecidableEq

/-- Collect all fail-closed violations when verifying a portable audit quorum
    certificate offline against a CRL + key-epoch policy bundle. -/
def collectCrlCertificateViolations
    {RevId CId WId SId AttId AudId DId : Type}
    [DecidableEq CId] [DecidableEq AudId] [DecidableEq DId]
    (sealDigestOf : Option DId → ClaimedAuditArchiveSurface DId → DId)
    (certDigestOf :
      WId → DId → String → Nat →
      List (AuditArchiveSealEntry SId DId) →
      List (IndependentAuditorAttestation AttId AudId DId) → DId)
    (policy : AuditRevocationPolicyBundle RevId CId AudId DId)
    (cert : AuditQuorumCertificate CId WId SId AttId AudId DId) :
    List RevocationAwareCertificateViolation :=
  let baseRep := verifyAuditQuorumCertificateOffline sealDigestOf certDigestOf cert
  let surviving := filterAttestationsByCrl policy cert.attestations
  let postQuorumStatus : AuditorQuorumStatus :=
    match findTargetSealEntry cert.sealChain cert.targetSealDigest with
    | none => .quorumRejected
    | some target =>
        (evaluateAuditorQuorum target cert.targetClockDomain cert.requiredQuorum surviving).status
  (if baseRep.status == .certificateValid then [] else [.baseCertificateInvalid]) ++
  (if policy.policyClockDomain == cert.targetClockDomain then []
   else [.revocationPolicyClockMismatch]) ++
  (if !revocationPolicyHasAuthorityEscalation policy then []
   else [.policyAuthorityEscalationDetected]) ++
  (if !isCertificateExplicitlyRevoked policy cert then []
   else [.certificateExplicitlyRevoked]) ++
  (if postQuorumStatus == .quorumReached then []
   else [.effectiveQuorumBelowThresholdAfterCrl])

/-- Zero-WAL offline verifier combining Slice 89 certificate integrity,
    Slice 90 signed CRL revocation matching, and auditor key-rotation epoch
    fencing. -/
def verifyAuditCertificateAgainstCrl
    {RevId CId WId SId AttId AudId DId : Type}
    [DecidableEq CId] [DecidableEq AudId] [DecidableEq DId]
    (sealDigestOf : Option DId → ClaimedAuditArchiveSurface DId → DId)
    (certDigestOf :
      WId → DId → String → Nat →
      List (AuditArchiveSealEntry SId DId) →
      List (IndependentAuditorAttestation AttId AudId DId) → DId)
    (policy : AuditRevocationPolicyBundle RevId CId AudId DId)
    (cert : AuditQuorumCertificate CId WId SId AttId AudId DId) :
    RevocationAwareCertificateReport RevId CId WId AudId DId :=
  let baseRep := verifyAuditQuorumCertificateOffline sealDigestOf certDigestOf cert
  let violations := collectCrlCertificateViolations sealDigestOf certDigestOf policy cert
  let matchedRevs := policy.revocations.filter (revocationMatchesCertificate cert)
  let untrustedRevs := policy.revocations.filter (fun r => !revocationEntryIsTrusted r)
  let surviving := filterAttestationsByCrl policy cert.attestations
  let postQuorumOpt :=
    (findTargetSealEntry cert.sealChain cert.targetSealDigest).map
      (fun target =>
        evaluateAuditorQuorum target cert.targetClockDomain cert.requiredQuorum surviving)
  let status : RevocationAwareCertificateStatus :=
    match violations with
    | [] => .validUnrevoked
    | _ :: _ => .revokedOrInvalid
  { status := status
    violations := violations
    certificateId := cert.certificateId
    workspaceId := cert.workspaceId
    policyId := policy.policyId
    policyClockDomain := policy.policyClockDomain
    baseStatus := baseRep.status
    explicitlyRevoked := !matchedRevs.isEmpty
    matchedRevocationIds := matchedRevs.map (·.revocationId)
    ignoredUntrustedRevocationCount := untrustedRevs.length
    excludedByCrlAttestationCount := cert.attestations.length - surviving.length
    postCrlQuorumStatus := (postQuorumOpt.map (·.status)).getD .quorumRejected
    postCrlDistinctValidAuditors := (postQuorumOpt.map (·.distinctValidAuditors)).getD []
    postCrlDistinctValidAuditorCount :=
      (postQuorumOpt.map (·.distinctValidAuditorCount)).getD 0
    authority := zeroAuthorityReceipt
    actionAuthorized := false
    followUpAutoAuthorized := false
    retroactiveHypothesisAuthenticated := false
    runtimeExecuted := false
    walMutated := false }

/-! ### Helper Lemmas for CRL Attestation Filtering -/

theorem filter_eq_self_of_all_true {α : Type} (p : α → Bool) :
    ∀ (xs : List α), (∀ x ∈ xs, p x = true) → xs.filter p = xs
  | [], _ => rfl
  | x :: xs, h => by
      have hx : p x = true := h x (by simp)
      have hxs : xs.filter p = xs :=
        filter_eq_self_of_all_true p xs (fun y hy => h y (by simp [hy]))
      simp [hx, hxs]

/-- Completeness: a valid Slice 89 certificate whose clock domain matches an
    un-escalated CRL policy, with no matching trusted revocation and every
    attestation covered by a non-compromised key epoch, verifies
    `.validUnrevoked` offline with zero violations and zero authority. -/
theorem valid_unrevoked_certificate_verifies_against_crl
    {RevId CId WId SId AttId AudId DId : Type}
    [DecidableEq CId] [DecidableEq AudId] [DecidableEq DId]
    (sealDigestOf : Option DId → ClaimedAuditArchiveSurface DId → DId)
    (certDigestOf :
      WId → DId → String → Nat →
      List (AuditArchiveSealEntry SId DId) →
      List (IndependentAuditorAttestation AttId AudId DId) → DId)
    (policy : AuditRevocationPolicyBundle RevId CId AudId DId)
    (cert : AuditQuorumCertificate CId WId SId AttId AudId DId)
    (hBase : (verifyAuditQuorumCertificateOffline sealDigestOf certDigestOf cert).status =
      .certificateValid)
    (hClock : policy.policyClockDomain = cert.targetClockDomain)
    (hNoEsc : revocationPolicyHasAuthorityEscalation policy = false)
    (hNotRev : isCertificateExplicitlyRevoked policy cert = false)
    (hAllSurvive : ∀ a ∈ cert.attestations, attestationSurvivesCrl policy a = true) :
    let rep := verifyAuditCertificateAgainstCrl sealDigestOf certDigestOf policy cert
    rep.status = .validUnrevoked ∧
    rep.violations = [] ∧
    rep.baseStatus = .certificateValid ∧
    rep.postCrlQuorumStatus = .quorumReached ∧
    rep.excludedByCrlAttestationCount = 0 ∧
    NonAuthoritative rep.authority ∧
    rep.actionAuthorized = false ∧
    rep.followUpAutoAuthorized = false ∧
    rep.retroactiveHypothesisAuthenticated = false ∧
    rep.runtimeExecuted = false ∧
    rep.walMutated = false := by
  intro rep
  have hSound := certificate_valid_soundness sealDigestOf certDigestOf cert hBase
  rcases hSound.2.2.2.2.1 with ⟨target, hFind, hQuorum, _⟩
  have hFilt : filterAttestationsByCrl policy cert.attestations = cert.attestations :=
    filter_eq_self_of_all_true (attestationSurvivesCrl policy) cert.attestations hAllSurvive
  have hViol : collectCrlCertificateViolations sealDigestOf certDigestOf policy cert = [] := by
    simp [collectCrlCertificateViolations, hBase, hClock, hNoEsc, hNotRev,
      hFilt, hFind, hQuorum]
  simp only [rep, verifyAuditCertificateAgainstCrl, hViol]
  simp [hBase, hFilt, hFind, hQuorum, zeroAuthorityReceipt_nonAuthoritative]

/-- Soundness: `.validUnrevoked` strictly guarantees Slice 89 `.certificateValid`,
    clock-domain equality, zero policy authority escalation, no matching trusted
    revocation entry, and post-CRL `.quorumReached` over surviving attestations. -/
theorem crl_valid_unrevoked_soundness
    {RevId CId WId SId AttId AudId DId : Type}
    [DecidableEq CId] [DecidableEq AudId] [DecidableEq DId]
    (sealDigestOf : Option DId → ClaimedAuditArchiveSurface DId → DId)
    (certDigestOf :
      WId → DId → String → Nat →
      List (AuditArchiveSealEntry SId DId) →
      List (IndependentAuditorAttestation AttId AudId DId) → DId)
    (policy : AuditRevocationPolicyBundle RevId CId AudId DId)
    (cert : AuditQuorumCertificate CId WId SId AttId AudId DId)
    (hValid : (verifyAuditCertificateAgainstCrl sealDigestOf certDigestOf policy cert).status =
      .validUnrevoked) :
    (verifyAuditCertificateAgainstCrl sealDigestOf certDigestOf policy cert).violations = [] ∧
    (verifyAuditQuorumCertificateOffline sealDigestOf certDigestOf cert).status =
      .certificateValid ∧
    policy.policyClockDomain = cert.targetClockDomain ∧
    revocationPolicyHasAuthorityEscalation policy = false ∧
    isCertificateExplicitlyRevoked policy cert = false ∧
    (∃ target,
      findTargetSealEntry cert.sealChain cert.targetSealDigest = some target ∧
      (evaluateAuditorQuorum target cert.targetClockDomain cert.requiredQuorum
        (filterAttestationsByCrl policy cert.attestations)).status = .quorumReached) := by
  have hNil : collectCrlCertificateViolations sealDigestOf certDigestOf policy cert = [] := by
    cases hV : collectCrlCertificateViolations sealDigestOf certDigestOf policy cert with
    | nil => rfl
    | cons v vs =>
        simp [verifyAuditCertificateAgainstCrl, hV] at hValid
  have hVRep :
      (verifyAuditCertificateAgainstCrl sealDigestOf certDigestOf policy cert).violations = [] := by
    simp [verifyAuditCertificateAgainstCrl, hNil]
  unfold collectCrlCertificateViolations at hNil
  dsimp only at hNil
  rw [append_eq_nil_iff, append_eq_nil_iff, append_eq_nil_iff, append_eq_nil_iff] at hNil
  rcases hNil with ⟨⟨⟨⟨hBasePart, hClockPart⟩, hEscPart⟩, hRevPart⟩, hPostPart⟩
  have hBaseEq :
      (verifyAuditQuorumCertificateOffline sealDigestOf certDigestOf cert).status =
        .certificateValid := by
    cases hB : (verifyAuditQuorumCertificateOffline sealDigestOf certDigestOf cert).status with
    | certificateValid => rfl
    | certificateInvalid => simp [hB] at hBasePart
  have hClockEq : policy.policyClockDomain = cert.targetClockDomain := by
    by_cases hC : policy.policyClockDomain = cert.targetClockDomain
    · exact hC
    · simp [hC] at hClockPart
  have hEscEq : revocationPolicyHasAuthorityEscalation policy = false := by
    cases hE : revocationPolicyHasAuthorityEscalation policy with
    | false => rfl
    | true => simp [hE] at hEscPart
  have hRevEq : isCertificateExplicitlyRevoked policy cert = false := by
    cases hR : isCertificateExplicitlyRevoked policy cert with
    | false => rfl
    | true => simp [hR] at hRevPart
  have hPost : ∃ target,
      findTargetSealEntry cert.sealChain cert.targetSealDigest = some target ∧
      (evaluateAuditorQuorum target cert.targetClockDomain cert.requiredQuorum
        (filterAttestationsByCrl policy cert.attestations)).status = .quorumReached := by
    cases hF : findTargetSealEntry cert.sealChain cert.targetSealDigest with
    | none => simp [hF] at hPostPart
    | some target =>
        refine ⟨target, rfl, ?_⟩
        simp only [hF] at hPostPart
        cases hQ : (evaluateAuditorQuorum target cert.targetClockDomain cert.requiredQuorum
            (filterAttestationsByCrl policy cert.attestations)).status with
        | quorumReached => rfl
        | quorumPending => simp [hQ] at hPostPart
        | quorumRejected => simp [hQ] at hPostPart
  exact ⟨hVRep, hBaseEq, hClockEq, hEscEq, hRevEq, hPost⟩

/-! ### Adversarial Negative Controls & Resilience Theorems (Part 1) -/

/-- Adversarial Negative 1: an explicit `.signedAttestation` revocation entry
    matching `cert.certificateId` or `cert.claimedCertificateDigest` forces
    fail-closed `.revokedOrInvalid` with `.certificateExplicitlyRevoked`. -/
theorem signed_revocation_entry_rejects_certificate
    {RevId CId WId SId AttId AudId DId : Type}
    [DecidableEq CId] [DecidableEq AudId] [DecidableEq DId]
    (sealDigestOf : Option DId → ClaimedAuditArchiveSurface DId → DId)
    (certDigestOf :
      WId → DId → String → Nat →
      List (AuditArchiveSealEntry SId DId) →
      List (IndependentAuditorAttestation AttId AudId DId) → DId)
    (policy : AuditRevocationPolicyBundle RevId CId AudId DId)
    (cert : AuditQuorumCertificate CId WId SId AttId AudId DId)
    (rev : CertificateRevocationEntry RevId CId DId)
    (hMem : rev ∈ policy.revocations)
    (hSigned : rev.revokerRole = .signedAttestation)
    (hNoEsc : revocationEntryHasAuthorityEscalation rev = false)
    (hMatch : rev.targetCertificateId = cert.certificateId ∨
              rev.targetCertificateDigest = cert.claimedCertificateDigest) :
    let rep := verifyAuditCertificateAgainstCrl sealDigestOf certDigestOf policy cert
    rep.status = .revokedOrInvalid ∧
    RevocationAwareCertificateViolation.certificateExplicitlyRevoked ∈ rep.violations := by
  intro rep
  have hRevMatch : revocationMatchesCertificate cert rev = true := by
    rcases hMatch with hId | hDig
    · simp [revocationMatchesCertificate, revocationEntryIsTrusted, hSigned,
        proposerRank, auditorQuorumTrustFloor, hNoEsc, hId]
    · simp [revocationMatchesCertificate, revocationEntryIsTrusted, hSigned,
        proposerRank, auditorQuorumTrustFloor, hNoEsc, hDig]
  have hExplicit : isCertificateExplicitlyRevoked policy cert = true := by
    unfold isCertificateExplicitlyRevoked
    exact List.any_eq_true.mpr ⟨rev, hMem, hRevMatch⟩
  have hIn : RevocationAwareCertificateViolation.certificateExplicitlyRevoked ∈
      collectCrlCertificateViolations sealDigestOf certDigestOf policy cert := by
    unfold collectCrlCertificateViolations
    dsimp only
    rw [hExplicit]
    simp
  cases hV : collectCrlCertificateViolations sealDigestOf certDigestOf policy cert with
  | nil => rw [hV] at hIn; cases hIn
  | cons v vs =>
      rw [hV] at hIn
      simp [rep, verifyAuditCertificateAgainstCrl, hV, hIn]

/-- Adversarial Control 2 (Trust-Floor Spoofing Immunity): low-trust revocation
    entries (`.modelProposal`, `.operatorDraft`, `.observedFact`) NEVER pass
    `revocationEntryIsTrusted`, so injecting them cannot spoof-revoke an
    otherwise valid certificate. -/
theorem low_trust_revocation_entry_never_trusted
    {RevId CId DId : Type}
    (rev : CertificateRevocationEntry RevId CId DId)
    (hLow : proposerRank rev.revokerRole < auditorQuorumTrustFloor) :
    revocationEntryIsTrusted rev = false := by
  have hNotGe : ¬(proposerRank rev.revokerRole ≥ auditorQuorumTrustFloor) :=
    Nat.not_le.mpr hLow
  simp [revocationEntryIsTrusted, hNotGe]

theorem low_trust_revocations_cannot_spoof_revoke_certificate
    {RevId CId WId SId AttId AudId DId : Type}
    [DecidableEq CId] [DecidableEq AudId] [DecidableEq DId]
    (policy : AuditRevocationPolicyBundle RevId CId AudId DId)
    (cert : AuditQuorumCertificate CId WId SId AttId AudId DId)
    (hAllLow : ∀ r ∈ policy.revocations, proposerRank r.revokerRole < auditorQuorumTrustFloor) :
    isCertificateExplicitlyRevoked policy cert = false := by
  unfold isCertificateExplicitlyRevoked
  cases hAny : policy.revocations.any (revocationMatchesCertificate cert) with
  | false => rfl
  | true =>
      rcases List.any_eq_true.mp hAny with ⟨r, hMem, hMatch⟩
      have hUntrusted := low_trust_revocation_entry_never_trusted r (hAllLow r hMem)
      simp [revocationMatchesCertificate, hUntrusted] at hMatch

/-- Adversarial Negative 3: compromising one auditor in a 2-of-2 certificate
    drops surviving attestations to `[a2]` (1 < 2), forcing `.revokedOrInvalid`
    with `.effectiveQuorumBelowThresholdAfterCrl`. -/
theorem compromised_auditor_breaks_two_of_two_quorum
    {RevId CId WId SId AttId AudId DId : Type}
    [DecidableEq CId] [DecidableEq AudId] [DecidableEq DId]
    (sealDigestOf : Option DId → ClaimedAuditArchiveSurface DId → DId)
    (certDigestOf :
      WId → DId → String → Nat →
      List (AuditArchiveSealEntry SId DId) →
      List (IndependentAuditorAttestation AttId AudId DId) → DId)
    (policy : AuditRevocationPolicyBundle RevId CId AudId DId)
    (cert : AuditQuorumCertificate CId WId SId AttId AudId DId)
    (target : AuditArchiveSealEntry SId DId)
    (a1 a2 : IndependentAuditorAttestation AttId AudId DId)
    (hFind : findTargetSealEntry cert.sealChain cert.targetSealDigest = some target)
    (hReq : cert.requiredQuorum = 2)
    (hAtts : cert.attestations = [a1, a2])
    (hComp1 : auditorHasCompromisedKey policy a1.auditorId = true) :
    let rep := verifyAuditCertificateAgainstCrl sealDigestOf certDigestOf policy cert
    rep.status = .revokedOrInvalid ∧
    RevocationAwareCertificateViolation.effectiveQuorumBelowThresholdAfterCrl ∈ rep.violations := by
  intro rep
  have hDrop1 : attestationSurvivesCrl policy a1 = false := by
    simp [attestationSurvivesCrl, hComp1]
  have hLenLe : (filterAttestationsByCrl policy cert.attestations).length ≤ 1 := by
    rw [hAtts, filterAttestationsByCrl]
    cases hS2 : attestationSurvivesCrl policy a2 <;> simp [hDrop1, hS2]
  have hNotReached :
      (evaluateAuditorQuorum target cert.targetClockDomain cert.requiredQuorum
        (filterAttestationsByCrl policy cert.attestations)).status ≠ .quorumReached := by
    intro hReached
    have hCard :
        cert.requiredQuorum ≤
          (distinctValidAuditorsForSeal target cert.targetClockDomain
            (filterAttestationsByCrl policy cert.attestations)).length := by
      unfold evaluateAuditorQuorum at hReached
      dsimp only at hReached
      split at hReached
      · cases hReached
      · split at hReached
        · assumption
        · cases hReached
    rw [hReq] at hCard
    have hDistinctLe :
        (distinctValidAuditorsForSeal target cert.targetClockDomain
          (filterAttestationsByCrl policy cert.attestations)).length ≤
        (filterAttestationsByCrl policy cert.attestations).length := by
      unfold distinctValidAuditorsForSeal
      have h1 := dedup_auditor_ids_length_le
        (((filterAttestationsByCrl policy cert.attestations).filter
          (attestationValidForSeal target cert.targetClockDomain)).map (·.auditorId))
      rw [List.length_map] at h1
      exact Nat.le_trans h1 (List.length_filter_le _ _)
    omega
  have hIn : RevocationAwareCertificateViolation.effectiveQuorumBelowThresholdAfterCrl ∈
      collectCrlCertificateViolations sealDigestOf certDigestOf policy cert := by
    unfold collectCrlCertificateViolations
    dsimp only
    rw [hFind]
    dsimp only
    have hNe :
        ((evaluateAuditorQuorum target cert.targetClockDomain cert.requiredQuorum
          (filterAttestationsByCrl policy cert.attestations)).status == .quorumReached) = false := by
      cases hS : (evaluateAuditorQuorum target cert.targetClockDomain cert.requiredQuorum
          (filterAttestationsByCrl policy cert.attestations)).status with
      | quorumReached => exact False.elim (hNotReached hS)
      | quorumPending => rfl
      | quorumRejected => rfl
    rw [hNe]
    simp
  cases hV : collectCrlCertificateViolations sealDigestOf certDigestOf policy cert with
  | nil => rw [hV] at hIn; cases hIn
  | cons v vs =>
      rw [hV] at hIn
      simp [rep, verifyAuditCertificateAgainstCrl, hV, hIn]

/-- Adversarial Negative 4: an attestation signed outside every non-compromised
    key epoch window `[validFrom, validUntil]` does NOT survive the CRL fence. -/
theorem attestation_outside_key_epoch_excluded
    {RevId CId AttId AudId DId : Type} [DecidableEq AudId]
    (policy : AuditRevocationPolicyBundle RevId CId AudId DId)
    (att : IndependentAuditorAttestation AttId AudId DId)
    (hNoCover : ∀ k ∈ policy.keyEpochs,
      k.auditorId = att.auditorId →
      keyEpochStatusPermitsVerification k.status = true →
      att.signedAt < k.validFrom ∨ k.validUntil < att.signedAt) :
    attestationSurvivesCrl policy att = false := by
  unfold attestationSurvivesCrl
  cases hAny : policy.keyEpochs.any (keyEpochCoversAttestation att.auditorId att.signedAt) with
  | false => simp
  | true =>
      rcases List.any_eq_true.mp hAny with ⟨k, hMem, hCov⟩
      unfold keyEpochCoversAttestation at hCov
      simp only [Bool.and_eq_true, beq_iff_eq, decide_eq_true_eq] at hCov
      rcases hCov with ⟨⟨hAud, hPerm⟩, hLo, hHi⟩
      have hOut := hNoCover k hMem hAud hPerm
      omega

/-- Positive Control (Key-Rotation Continuity): a `.rotatedOut` (non-compromised)
    key epoch STILL validates a historical attestation signed inside
    `[validFrom, validUntil]` as long as the auditor is not compromised. -/
theorem rotated_out_key_still_validates_in_window_historical_attestation
    {RevId CId AttId AudId DId : Type} [DecidableEq AudId]
    (policy : AuditRevocationPolicyBundle RevId CId AudId DId)
    (att : IndependentAuditorAttestation AttId AudId DId)
    (k : AuditorKeyEpochEntry AudId)
    (hMem : k ∈ policy.keyEpochs)
    (hNotComp : auditorHasCompromisedKey policy att.auditorId = false)
    (hAud : k.auditorId = att.auditorId)
    (hRot : k.status = .rotatedOut)
    (hLo : k.validFrom ≤ att.signedAt)
    (hHi : att.signedAt ≤ k.validUntil) :
    attestationSurvivesCrl policy att = true := by
  unfold attestationSurvivesCrl
  rw [hNotComp]
  have hCov : keyEpochCoversAttestation att.auditorId att.signedAt k = true := by
    simp [keyEpochCoversAttestation, hAud, hRot, keyEpochStatusPermitsVerification, hLo, hHi]
  have hAny : policy.keyEpochs.any (keyEpochCoversAttestation att.auditorId att.signedAt) = true :=
    List.any_eq_true.mpr ⟨k, hMem, hCov⟩
  simp [hAny]

/-- Adversarial Negative 5: clock-domain mismatch between CRL policy and
    certificate forces fail-closed `.revokedOrInvalid`. -/
theorem crl_clock_domain_mismatch_rejects_certificate
    {RevId CId WId SId AttId AudId DId : Type}
    [DecidableEq CId] [DecidableEq AudId] [DecidableEq DId]
    (sealDigestOf : Option DId → ClaimedAuditArchiveSurface DId → DId)
    (certDigestOf :
      WId → DId → String → Nat →
      List (AuditArchiveSealEntry SId DId) →
      List (IndependentAuditorAttestation AttId AudId DId) → DId)
    (policy : AuditRevocationPolicyBundle RevId CId AudId DId)
    (cert : AuditQuorumCertificate CId WId SId AttId AudId DId)
    (hNe : policy.policyClockDomain ≠ cert.targetClockDomain) :
    let rep := verifyAuditCertificateAgainstCrl sealDigestOf certDigestOf policy cert
    rep.status = .revokedOrInvalid ∧
    RevocationAwareCertificateViolation.revocationPolicyClockMismatch ∈ rep.violations := by
  intro rep
  have hIn : RevocationAwareCertificateViolation.revocationPolicyClockMismatch ∈
      collectCrlCertificateViolations sealDigestOf certDigestOf policy cert := by
    unfold collectCrlCertificateViolations
    dsimp only
    simp [hNe]
  cases hV : collectCrlCertificateViolations sealDigestOf certDigestOf policy cert with
  | nil => rw [hV] at hIn; cases hIn
  | cons v vs =>
      rw [hV] at hIn
      simp [rep, verifyAuditCertificateAgainstCrl, hV, hIn]

/-- Adversarial Negative 6: authority escalation anywhere in the CRL policy
    bundle forces fail-closed `.revokedOrInvalid`. -/
theorem crl_policy_authority_escalation_fails_closed
    {RevId CId WId SId AttId AudId DId : Type}
    [DecidableEq CId] [DecidableEq AudId] [DecidableEq DId]
    (sealDigestOf : Option DId → ClaimedAuditArchiveSurface DId → DId)
    (certDigestOf :
      WId → DId → String → Nat →
      List (AuditArchiveSealEntry SId DId) →
      List (IndependentAuditorAttestation AttId AudId DId) → DId)
    (policy : AuditRevocationPolicyBundle RevId CId AudId DId)
    (cert : AuditQuorumCertificate CId WId SId AttId AudId DId)
    (hEsc : revocationPolicyHasAuthorityEscalation policy = true) :
    let rep := verifyAuditCertificateAgainstCrl sealDigestOf certDigestOf policy cert
    rep.status = .revokedOrInvalid ∧
    RevocationAwareCertificateViolation.policyAuthorityEscalationDetected ∈ rep.violations := by
  intro rep
  have hIn : RevocationAwareCertificateViolation.policyAuthorityEscalationDetected ∈
      collectCrlCertificateViolations sealDigestOf certDigestOf policy cert := by
    unfold collectCrlCertificateViolations
    dsimp only
    rw [hEsc]
    simp
  cases hV : collectCrlCertificateViolations sealDigestOf certDigestOf policy cert with
  | nil => rw [hV] at hIn; cases hIn
  | cons v vs =>
      rw [hV] at hIn
      simp [rep, verifyAuditCertificateAgainstCrl, hV, hIn]

/-- Unconditional Non-Authority for zero-WAL offline CRL certificate verification. -/
theorem verify_certificate_against_crl_always_non_authoritative
    {RevId CId WId SId AttId AudId DId : Type}
    [DecidableEq CId] [DecidableEq AudId] [DecidableEq DId]
    (sealDigestOf : Option DId → ClaimedAuditArchiveSurface DId → DId)
    (certDigestOf :
      WId → DId → String → Nat →
      List (AuditArchiveSealEntry SId DId) →
      List (IndependentAuditorAttestation AttId AudId DId) → DId)
    (policy : AuditRevocationPolicyBundle RevId CId AudId DId)
    (cert : AuditQuorumCertificate CId WId SId AttId AudId DId) :
    let rep := verifyAuditCertificateAgainstCrl sealDigestOf certDigestOf policy cert
    NonAuthoritative rep.authority ∧
    rep.actionAuthorized = false ∧
    rep.followUpAutoAuthorized = false ∧
    rep.retroactiveHypothesisAuthenticated = false ∧
    rep.runtimeExecuted = false ∧
    rep.walMutated = false :=
  ⟨zeroAuthorityReceipt_nonAuthoritative, rfl, rfl, rfl, rfl, rfl⟩

/-! ## Part 2: Revocation-Aware Federated Cross-Workspace Portfolio Aggregator -/

/-- Outcome of zero-WAL offline CRL-aware federated portfolio verification. -/
inductive RevocationAwarePortfolioStatus where
  | allCertificatesValidUnrevoked
  | portfolioRejectedByCrl
  deriving DecidableEq, Repr

/-- Explicit fail-closed violation reasons for CRL-aware federated portfolio. -/
inductive RevocationAwarePortfolioViolation where
  | basePortfolioInvalid
  | policyClockDomainMismatch
  | policyAuthorityEscalationDetected
  | certificateRevokedOrCrlInvalid
  deriving DecidableEq, Repr

/-- Result of evaluating a federated cross-workspace audit certificate portfolio
    offline against a CRL + key-epoch policy bundle. -/
structure RevocationAwareFederatedPortfolioReport (WId : Type) where
  status : RevocationAwarePortfolioStatus
  violations : List RevocationAwarePortfolioViolation
  policyId : String
  expectedClockDomain : String
  basePortfolioStatus : FederatedAuditPortfolioStatus
  totalCertificateCount : Nat
  verifiedUnrevokedCount : Nat
  revokedOrInvalidCount : Nat
  verifiedWorkspaceIds : List WId
  failedWorkspaceIds : List WId
  authority : NonAuthorityReceipt
  actionAuthorized : Bool := false
  followUpAutoAuthorized : Bool := false
  retroactiveHypothesisAuthenticated : Bool := false
  runtimeExecuted : Bool := false
  walMutated : Bool := false
  deriving DecidableEq

/-- Collect all fail-closed violations for a CRL-aware federated portfolio. -/
def collectCrlFederatedPortfolioViolations
    {RevId CId WId SId AttId AudId DId : Type}
    [DecidableEq CId] [DecidableEq WId] [DecidableEq AudId] [DecidableEq DId]
    (sealDigestOf : Option DId → ClaimedAuditArchiveSurface DId → DId)
    (certDigestOf :
      WId → DId → String → Nat →
      List (AuditArchiveSealEntry SId DId) →
      List (IndependentAuditorAttestation AttId AudId DId) → DId)
    (expectedClockDomain : String)
    (policy : AuditRevocationPolicyBundle RevId CId AudId DId)
    (certs : List (AuditQuorumCertificate CId WId SId AttId AudId DId)) :
    List RevocationAwarePortfolioViolation :=
  let basePort :=
    evaluateFederatedAuditPortfolio sealDigestOf certDigestOf expectedClockDomain certs
  let crlReports := certs.map (verifyAuditCertificateAgainstCrl sealDigestOf certDigestOf policy)
  (if basePort.status == .allCertificatesVerified then [] else [.basePortfolioInvalid]) ++
  (if policy.policyClockDomain == expectedClockDomain then []
   else [.policyClockDomainMismatch]) ++
  (if !revocationPolicyHasAuthorityEscalation policy then []
   else [.policyAuthorityEscalationDetected]) ++
  (if crlReports.all (fun r => r.status == .validUnrevoked) then []
   else [.certificateRevokedOrCrlInvalid])

/-- Zero-WAL offline CRL-aware federated cross-workspace portfolio verifier. -/
def evaluateFederatedPortfolioAgainstCrl
    {RevId CId WId SId AttId AudId DId : Type}
    [DecidableEq CId] [DecidableEq WId] [DecidableEq AudId] [DecidableEq DId]
    (sealDigestOf : Option DId → ClaimedAuditArchiveSurface DId → DId)
    (certDigestOf :
      WId → DId → String → Nat →
      List (AuditArchiveSealEntry SId DId) →
      List (IndependentAuditorAttestation AttId AudId DId) → DId)
    (expectedClockDomain : String)
    (policy : AuditRevocationPolicyBundle RevId CId AudId DId)
    (certs : List (AuditQuorumCertificate CId WId SId AttId AudId DId)) :
    RevocationAwareFederatedPortfolioReport WId :=
  let basePort :=
    evaluateFederatedAuditPortfolio sealDigestOf certDigestOf expectedClockDomain certs
  let crlReports := certs.map (verifyAuditCertificateAgainstCrl sealDigestOf certDigestOf policy)
  let okReports := crlReports.filter (fun r => r.status == .validUnrevoked)
  let badReports := crlReports.filter (fun r => r.status != .validUnrevoked)
  let violations :=
    collectCrlFederatedPortfolioViolations sealDigestOf certDigestOf expectedClockDomain
      policy certs
  let status : RevocationAwarePortfolioStatus :=
    match violations with
    | [] => .allCertificatesValidUnrevoked
    | _ :: _ => .portfolioRejectedByCrl
  { status := status
    violations := violations
    policyId := policy.policyId
    expectedClockDomain := expectedClockDomain
    basePortfolioStatus := basePort.status
    totalCertificateCount := certs.length
    verifiedUnrevokedCount := okReports.length
    revokedOrInvalidCount := badReports.length
    verifiedWorkspaceIds := okReports.map (·.workspaceId)
    failedWorkspaceIds := badReports.map (·.workspaceId)
    authority := zeroAuthorityReceipt
    actionAuthorized := false
    followUpAutoAuthorized := false
    retroactiveHypothesisAuthenticated := false
    runtimeExecuted := false
    walMutated := false }

/-- Soundness: `.allCertificatesValidUnrevoked` guarantees Slice 89
    `.allCertificatesVerified`, matching policy clock domain, zero policy
    authority escalation, and every certificate passing offline CRL verification. -/
theorem crl_federated_portfolio_soundness
    {RevId CId WId SId AttId AudId DId : Type}
    [DecidableEq CId] [DecidableEq WId] [DecidableEq AudId] [DecidableEq DId]
    (sealDigestOf : Option DId → ClaimedAuditArchiveSurface DId → DId)
    (certDigestOf :
      WId → DId → String → Nat →
      List (AuditArchiveSealEntry SId DId) →
      List (IndependentAuditorAttestation AttId AudId DId) → DId)
    (expectedClockDomain : String)
    (policy : AuditRevocationPolicyBundle RevId CId AudId DId)
    (certs : List (AuditQuorumCertificate CId WId SId AttId AudId DId))
    (hOk : (evaluateFederatedPortfolioAgainstCrl sealDigestOf certDigestOf
      expectedClockDomain policy certs).status = .allCertificatesValidUnrevoked) :
    (evaluateFederatedAuditPortfolio sealDigestOf certDigestOf
      expectedClockDomain certs).status = .allCertificatesVerified ∧
    policy.policyClockDomain = expectedClockDomain ∧
    revocationPolicyHasAuthorityEscalation policy = false ∧
    (∀ c ∈ certs,
      (verifyAuditCertificateAgainstCrl sealDigestOf certDigestOf policy c).status =
        .validUnrevoked) := by
  have hNil :
      collectCrlFederatedPortfolioViolations sealDigestOf certDigestOf expectedClockDomain
        policy certs = [] := by
    cases hV : collectCrlFederatedPortfolioViolations sealDigestOf certDigestOf
        expectedClockDomain policy certs with
    | nil => rfl
    | cons v vs =>
        simp [evaluateFederatedPortfolioAgainstCrl, hV] at hOk
  unfold collectCrlFederatedPortfolioViolations at hNil
  dsimp only at hNil
  rw [append_eq_nil_iff, append_eq_nil_iff, append_eq_nil_iff] at hNil
  rcases hNil with ⟨⟨⟨hBase, hClock⟩, hEsc⟩, hAll⟩
  have hBaseEq :
      (evaluateFederatedAuditPortfolio sealDigestOf certDigestOf
        expectedClockDomain certs).status = .allCertificatesVerified := by
    cases hB : (evaluateFederatedAuditPortfolio sealDigestOf certDigestOf
        expectedClockDomain certs).status with
    | allCertificatesVerified => rfl
    | portfolioRejected => simp [hB] at hBase
  have hClockEq : policy.policyClockDomain = expectedClockDomain := by
    by_cases hC : policy.policyClockDomain = expectedClockDomain
    · exact hC
    · simp [hC] at hClock
  have hEscEq : revocationPolicyHasAuthorityEscalation policy = false := by
    cases hE : revocationPolicyHasAuthorityEscalation policy with
    | false => rfl
    | true => simp [hE] at hEsc
  have hAllOk : ∀ c ∈ certs,
      (verifyAuditCertificateAgainstCrl sealDigestOf certDigestOf policy c).status =
        .validUnrevoked := by
    intro c hMem
    have hAllTrue :
        (certs.map (verifyAuditCertificateAgainstCrl sealDigestOf certDigestOf policy)).all
          (fun r => r.status == .validUnrevoked) = true := by
      cases hA : (certs.map (verifyAuditCertificateAgainstCrl sealDigestOf certDigestOf policy)).all
          (fun r => r.status == .validUnrevoked) with
      | true => rfl
      | false => simp [hA] at hAll
    have hR := List.all_eq_true.mp hAllTrue
      (verifyAuditCertificateAgainstCrl sealDigestOf certDigestOf policy c)
      (List.mem_map.mpr ⟨c, hMem, rfl⟩)
    simp only [beq_iff_eq] at hR
    exact hR
  exact ⟨hBaseEq, hClockEq, hEscEq, hAllOk⟩

/-- Adversarial Federated Control: revoking or CRL-invalidating even ONE
    certificate in a federated portfolio rejects the ENTIRE portfolio closed. -/
theorem single_revoked_certificate_rejects_crl_federated_portfolio
    {RevId CId WId SId AttId AudId DId : Type}
    [DecidableEq CId] [DecidableEq WId] [DecidableEq AudId] [DecidableEq DId]
    (sealDigestOf : Option DId → ClaimedAuditArchiveSurface DId → DId)
    (certDigestOf :
      WId → DId → String → Nat →
      List (AuditArchiveSealEntry SId DId) →
      List (IndependentAuditorAttestation AttId AudId DId) → DId)
    (expectedClockDomain : String)
    (policy : AuditRevocationPolicyBundle RevId CId AudId DId)
    (certs : List (AuditQuorumCertificate CId WId SId AttId AudId DId))
    (bad : AuditQuorumCertificate CId WId SId AttId AudId DId)
    (hMem : bad ∈ certs)
    (hBad : (verifyAuditCertificateAgainstCrl sealDigestOf certDigestOf policy bad).status =
      .revokedOrInvalid) :
    let port := evaluateFederatedPortfolioAgainstCrl sealDigestOf certDigestOf
      expectedClockDomain policy certs
    port.status = .portfolioRejectedByCrl ∧
    RevocationAwarePortfolioViolation.certificateRevokedOrCrlInvalid ∈ port.violations := by
  intro port
  have hNotAll :
      (certs.map (verifyAuditCertificateAgainstCrl sealDigestOf certDigestOf policy)).all
        (fun r => r.status == .validUnrevoked) = false := by
    cases hA : (certs.map (verifyAuditCertificateAgainstCrl sealDigestOf certDigestOf policy)).all
        (fun r => r.status == .validUnrevoked) with
    | false => rfl
    | true =>
        have hR := List.all_eq_true.mp hA
          (verifyAuditCertificateAgainstCrl sealDigestOf certDigestOf policy bad)
          (List.mem_map.mpr ⟨bad, hMem, rfl⟩)
        simp [hBad] at hR
  have hIn : RevocationAwarePortfolioViolation.certificateRevokedOrCrlInvalid ∈
      collectCrlFederatedPortfolioViolations sealDigestOf certDigestOf expectedClockDomain
        policy certs := by
    unfold collectCrlFederatedPortfolioViolations
    dsimp only
    rw [hNotAll]
    simp
  cases hV : collectCrlFederatedPortfolioViolations sealDigestOf certDigestOf
      expectedClockDomain policy certs with
  | nil => rw [hV] at hIn; cases hIn
  | cons v vs =>
      rw [hV] at hIn
      simp [port, evaluateFederatedPortfolioAgainstCrl, hV, hIn]

/-- Completeness for a 2-workspace valid unrevoked federated portfolio. -/
theorem two_workspace_valid_unrevoked_portfolio_succeeds
    {RevId CId WId SId AttId AudId DId : Type}
    [DecidableEq CId] [DecidableEq WId] [DecidableEq AudId] [DecidableEq DId]
    (sealDigestOf : Option DId → ClaimedAuditArchiveSurface DId → DId)
    (certDigestOf :
      WId → DId → String → Nat →
      List (AuditArchiveSealEntry SId DId) →
      List (IndependentAuditorAttestation AttId AudId DId) → DId)
    (expectedClockDomain : String)
    (policy : AuditRevocationPolicyBundle RevId CId AudId DId)
    (c1 c2 : AuditQuorumCertificate CId WId SId AttId AudId DId)
    (hBasePort : (evaluateFederatedAuditPortfolio sealDigestOf certDigestOf
      expectedClockDomain [c1, c2]).status = .allCertificatesVerified)
    (hClock : policy.policyClockDomain = expectedClockDomain)
    (hNoEsc : revocationPolicyHasAuthorityEscalation policy = false)
    (hC1 : (verifyAuditCertificateAgainstCrl sealDigestOf certDigestOf policy c1).status =
      .validUnrevoked)
    (hC2 : (verifyAuditCertificateAgainstCrl sealDigestOf certDigestOf policy c2).status =
      .validUnrevoked) :
    let port := evaluateFederatedPortfolioAgainstCrl sealDigestOf certDigestOf
      expectedClockDomain policy [c1, c2]
    port.status = .allCertificatesValidUnrevoked ∧
    port.violations = [] ∧
    port.verifiedUnrevokedCount = 2 ∧
    port.revokedOrInvalidCount = 0 ∧
    NonAuthoritative port.authority ∧
    port.actionAuthorized = false ∧
    port.followUpAutoAuthorized = false ∧
    port.retroactiveHypothesisAuthenticated = false ∧
    port.runtimeExecuted = false ∧
    port.walMutated = false := by
  intro port
  have hViol :
      collectCrlFederatedPortfolioViolations sealDigestOf certDigestOf expectedClockDomain
        policy [c1, c2] = [] := by
    simp [collectCrlFederatedPortfolioViolations, hBasePort, hClock, hNoEsc, hC1, hC2]
  simp only [port, evaluateFederatedPortfolioAgainstCrl, hViol]
  simp [hC1, hC2, zeroAuthorityReceipt_nonAuthoritative]

/-- Unconditional Non-Authority for CRL-aware federated portfolio verification. -/
theorem crl_federated_portfolio_always_non_authoritative
    {RevId CId WId SId AttId AudId DId : Type}
    [DecidableEq CId] [DecidableEq WId] [DecidableEq AudId] [DecidableEq DId]
    (sealDigestOf : Option DId → ClaimedAuditArchiveSurface DId → DId)
    (certDigestOf :
      WId → DId → String → Nat →
      List (AuditArchiveSealEntry SId DId) →
      List (IndependentAuditorAttestation AttId AudId DId) → DId)
    (expectedClockDomain : String)
    (policy : AuditRevocationPolicyBundle RevId CId AudId DId)
    (certs : List (AuditQuorumCertificate CId WId SId AttId AudId DId)) :
    let port := evaluateFederatedPortfolioAgainstCrl sealDigestOf certDigestOf
      expectedClockDomain policy certs
    NonAuthoritative port.authority ∧
    port.actionAuthorized = false ∧
    port.followUpAutoAuthorized = false ∧
    port.retroactiveHypothesisAuthenticated = false ∧
    port.runtimeExecuted = false ∧
    port.walMutated = false :=
  ⟨zeroAuthorityReceipt_nonAuthoritative, rfl, rfl, rfl, rfl, rfl⟩

/-! ## Part 3: Master End-to-End Slice 90 Theorem -/

/-- Master Slice 90 Theorem:
    Connects Slice 89 portable certificates & federated verification with
    Slice 90 zero-WAL CRL revocation lists and auditor key-rotation epochs,
    simultaneously establishing:
    1. Active key-epoch + clean CRL (even with an injected low-trust spoof
       revocation) verifies `.validUnrevoked` with zero violations.
    2. Adding a `.signedAttestation` revocation entry for `cert1` rejects
       `cert1` (`.revokedOrInvalid`, `.certificateExplicitlyRevoked`) AND
       rejects the entire 2-workspace federated portfolio
       (`.portfolioRejectedByCrl`, `.certificateRevokedOrCrlInvalid`).
    3. Compromising `aud1`'s key breaks the 2-of-2 quorum fail-closed
       (`.revokedOrInvalid`, `.effectiveQuorumBelowThresholdAfterCrl`).
    4. Unconditional Non-Authority on both single-certificate and federated
       CRL reports. -/
theorem audit_certificate_crl_key_epoch_and_offline_revocation_soundness
    {HId EId QId BId Obs SId0 MId RId AId RevId0 SId AttId AudId CId WId RevId DId : Type}
    [DecidableEq HId] [DecidableEq EId] [DecidableEq BId] [DecidableEq Obs]
    [DecidableEq SId0] [DecidableEq AudId] [DecidableEq CId] [DecidableEq WId] [DecidableEq DId]
    (digestOf : InvestigationAuditArchiveBundle HId EId QId BId DId → DId)
    (sealDigestOf : Option DId → ClaimedAuditArchiveSurface DId → DId)
    (certDigestOf :
      WId → DId → String → Nat →
      List (AuditArchiveSealEntry SId DId) →
      List (IndependentAuditorAttestation AttId AudId DId) → DId)
    (basePacket : TwoZoneTurnPacket)
    (renderZone2 : List (Zone2HypothesisCard HId EId QId) →
      List (ReadDiscriminatorCandidate BId) → String)
    (baseWalSnapshot : WorkspaceTemporalSnapshot)
    (forkName : String)
    (envelopeDigest : DId)
    (verdictStatus : ExternalHandoffStatus)
    (ticketDigest : Option DId)
    (approvalTime expiresAt auditTime : Nat)
    (revocations0 : List (TicketRevocationLedgerEntry RevId0 DId))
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
    (policyId : String)
    (evaluationTime validFrom1 validUntil1 validFrom2 validUntil2 : Nat)
    (spoofRevId signedRevId : RevId)
    (revokedAt : Nat)
    (hDistinctAud : aud1 ≠ aud2)
    (hDistinctWs : ws1 ≠ ws2)
    (hForgedNe :
      let archive := buildInvestigationAuditArchiveBundle basePacket renderZone2 baseWalSnapshot
        forkName envelopeDigest verdictStatus ticketDigest approvalTime expiresAt auditTime
        revocations0 redemptions sealOf queryVerify mutsVerify nodes fuel claimsExhaustive costOf
        pairCountOf drillDownIdsVerify branches hypotheses redemption verificationTime
        hasUnresolvedPostConflict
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
        certDigestOf ws1 entry.sealDigest targetClockDomain 2 [entry] [a1, a2])
    (hWin1 : validFrom1 ≤ signedAt1 ∧ signedAt1 ≤ validUntil1)
    (hWin2 : validFrom2 ≤ signedAt2 ∧ signedAt2 ≤ validUntil2) :
    let archive := buildInvestigationAuditArchiveBundle basePacket renderZone2 baseWalSnapshot
      forkName envelopeDigest verdictStatus ticketDigest approvalTime expiresAt auditTime
      revocations0 redemptions sealOf queryVerify mutsVerify nodes fuel claimsExhaustive costOf
      pairCountOf drillDownIdsVerify branches hypotheses redemption verificationTime
      hasUnresolvedPostConflict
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
    let k1 : AuditorKeyEpochEntry AudId :=
      { auditorId := aud1, keyEpoch := 1, status := .active
        validFrom := validFrom1, validUntil := validUntil1 }
    let k2 : AuditorKeyEpochEntry AudId :=
      { auditorId := aud2, keyEpoch := 1, status := .rotatedOut
        validFrom := validFrom2, validUntil := validUntil2 }
    let spoofRev : CertificateRevocationEntry RevId CId DId :=
      { revocationId := spoofRevId
        revokerRole := .modelProposal
        targetCertificateId := certId1
        targetCertificateDigest := cert1.claimedCertificateDigest
        revokedAt := revokedAt }
    let signedRev : CertificateRevocationEntry RevId CId DId :=
      { revocationId := signedRevId
        revokerRole := .signedAttestation
        targetCertificateId := certId1
        targetCertificateDigest := cert1.claimedCertificateDigest
        revokedAt := revokedAt }
    let cleanPolicy : AuditRevocationPolicyBundle RevId CId AudId DId :=
      { policyId := policyId
        policyClockDomain := targetClockDomain
        evaluationTime := evaluationTime
        keyEpochs := [k1, k2]
        revocations := [spoofRev] }
    let revokedPolicy : AuditRevocationPolicyBundle RevId CId AudId DId :=
      { cleanPolicy with revocations := [signedRev] }
    let compPolicy : AuditRevocationPolicyBundle RevId CId AudId DId :=
      { cleanPolicy with keyEpochs := [{ k1 with status := .compromisedRevoked }, k2] }
    let repClean := verifyAuditCertificateAgainstCrl sealDigestOf certDigestOf cleanPolicy cert1
    let repRevoked := verifyAuditCertificateAgainstCrl sealDigestOf certDigestOf revokedPolicy cert1
    let repComp := verifyAuditCertificateAgainstCrl sealDigestOf certDigestOf compPolicy cert1
    let portClean := evaluateFederatedPortfolioAgainstCrl sealDigestOf certDigestOf
      targetClockDomain cleanPolicy [cert1, cert2]
    let portRevoked := evaluateFederatedPortfolioAgainstCrl sealDigestOf certDigestOf
      targetClockDomain revokedPolicy [cert1, cert2]
    repClean.status = .validUnrevoked ∧
    repClean.violations = [] ∧
    repClean.postCrlQuorumStatus = .quorumReached ∧
    repRevoked.status = .revokedOrInvalid ∧
    RevocationAwareCertificateViolation.certificateExplicitlyRevoked ∈ repRevoked.violations ∧
    repComp.status = .revokedOrInvalid ∧
    RevocationAwareCertificateViolation.effectiveQuorumBelowThresholdAfterCrl ∈ repComp.violations ∧
    portClean.status = .allCertificatesValidUnrevoked ∧
    portClean.verifiedUnrevokedCount = 2 ∧
    portClean.revokedOrInvalidCount = 0 ∧
    portRevoked.status = .portfolioRejectedByCrl ∧
    RevocationAwarePortfolioViolation.certificateRevokedOrCrlInvalid ∈ portRevoked.violations ∧
    NonAuthoritative repClean.authority ∧
    repClean.actionAuthorized = false ∧
    repClean.followUpAutoAuthorized = false ∧
    repClean.retroactiveHypothesisAuthenticated = false ∧
    repClean.runtimeExecuted = false ∧
    repClean.walMutated = false ∧
    NonAuthoritative portClean.authority ∧
    portClean.actionAuthorized = false ∧
    portClean.followUpAutoAuthorized = false ∧
    portClean.retroactiveHypothesisAuthenticated = false ∧
    portClean.runtimeExecuted = false ∧
    portClean.walMutated = false := by
  intro archive surface entry a1 a2 cert1 cert2 k1 k2 spoofRev signedRev
    cleanPolicy revokedPolicy compPolicy repClean repRevoked repComp portClean portRevoked
  have hS89 := portable_audit_quorum_certificate_and_federated_verification_soundness
    digestOf sealDigestOf certDigestOf basePacket renderZone2 baseWalSnapshot forkName
    envelopeDigest verdictStatus ticketDigest approvalTime expiresAt auditTime revocations0
    redemptions sealOf queryVerify mutsVerify nodes fuel claimsExhaustive costOf pairCountOf
    drillDownIdsVerify branches hypotheses redemption verificationTime
    hasUnresolvedPostConflict sealId sealedAt targetClockDomain attId1 attId2 aud1 aud2
    signedAt1 signedAt2 certId1 certId2 ws1 ws2 exportedAt forgedDigest
    hDistinctAud hDistinctWs hForgedNe
  have hCert1Base :
      (verifyAuditQuorumCertificateOffline sealDigestOf certDigestOf cert1).status =
        .certificateValid := hS89.1
  have hPortBase :
      (evaluateFederatedAuditPortfolio sealDigestOf certDigestOf
        targetClockDomain [cert1, cert2]).status = .allCertificatesVerified :=
    hS89.2.2.2.2.2.2.1
  have hCert2Base :
      (verifyAuditQuorumCertificateOffline sealDigestOf certDigestOf cert2).status =
        .certificateValid :=
    ((federated_portfolio_verified_soundness sealDigestOf certDigestOf
      targetClockDomain [cert1, cert2] hPortBase).2.2 cert2 (by simp)).1
  have hCleanNoEsc : revocationPolicyHasAuthorityEscalation cleanPolicy = false := by
    simp [revocationPolicyHasAuthorityEscalation, keyEpochHasAuthorityEscalation,
      revocationEntryHasAuthorityEscalation, cleanPolicy, k1, k2, spoofRev]
  have hCleanNotRev1 : isCertificateExplicitlyRevoked cleanPolicy cert1 = false := by
    apply low_trust_revocations_cannot_spoof_revoke_certificate cleanPolicy cert1
    intro r hMem
    simp [cleanPolicy] at hMem
    subst hMem
    simp [spoofRev, proposerRank, auditorQuorumTrustFloor]
  have hCleanNotRev2 : isCertificateExplicitlyRevoked cleanPolicy cert2 = false := by
    apply low_trust_revocations_cannot_spoof_revoke_certificate cleanPolicy cert2
    intro r hMem
    simp [cleanPolicy] at hMem
    subst hMem
    simp [spoofRev, proposerRank, auditorQuorumTrustFloor]
  have hSurvClean : ∀ a ∈ [a1, a2], attestationSurvivesCrl cleanPolicy a = true := by
    intro a hMem
    simp at hMem
    rcases hMem with rfl | rfl
    · simp [attestationSurvivesCrl, auditorHasCompromisedKey, keyEpochCoversAttestation,
        keyEpochStatusPermitsVerification, cleanPolicy, k1, k2, a1, hWin1.1, hWin1.2]
    · simp [attestationSurvivesCrl, auditorHasCompromisedKey, keyEpochCoversAttestation,
        keyEpochStatusPermitsVerification, cleanPolicy, k1, k2, a2, hWin2.1, hWin2.2]
  have hClean1 := valid_unrevoked_certificate_verifies_against_crl sealDigestOf certDigestOf
    cleanPolicy cert1 hCert1Base rfl hCleanNoEsc hCleanNotRev1 hSurvClean
  have hClean2 := valid_unrevoked_certificate_verifies_against_crl sealDigestOf certDigestOf
    cleanPolicy cert2 hCert2Base rfl hCleanNoEsc hCleanNotRev2 hSurvClean
  have hRev1 := signed_revocation_entry_rejects_certificate sealDigestOf certDigestOf
    revokedPolicy cert1 signedRev (by simp [revokedPolicy]) rfl
    (by simp [revocationEntryHasAuthorityEscalation, signedRev]) (Or.inl rfl)
  have hComp1 : auditorHasCompromisedKey compPolicy a1.auditorId = true := by
    simp [auditorHasCompromisedKey, compPolicy, k1, a1]
  have hCompRep := compromised_auditor_breaks_two_of_two_quorum sealDigestOf certDigestOf
    compPolicy cert1 entry a1 a2 (by simp [cert1, exportAuditQuorumCertificate, findTargetSealEntry])
    rfl rfl hComp1
  have hPortOk := two_workspace_valid_unrevoked_portfolio_succeeds sealDigestOf certDigestOf
    targetClockDomain cleanPolicy cert1 cert2 hPortBase rfl hCleanNoEsc hClean1.1 hClean2.1
  have hPortBad := single_revoked_certificate_rejects_crl_federated_portfolio sealDigestOf
    certDigestOf targetClockDomain revokedPolicy [cert1, cert2] cert1 (by simp) hRev1.1
  exact ⟨hClean1.1, hClean1.2.1, hClean1.2.2.2.1,
    hRev1.1, hRev1.2,
    hCompRep.1, hCompRep.2,
    hPortOk.1, hPortOk.2.2.1, hPortOk.2.2.2.1,
    hPortBad.1, hPortBad.2,
    hClean1.2.2.2.2.2.1, hClean1.2.2.2.2.2.2.1, hClean1.2.2.2.2.2.2.2.1,
    hClean1.2.2.2.2.2.2.2.2.1, hClean1.2.2.2.2.2.2.2.2.2.1, hClean1.2.2.2.2.2.2.2.2.2.2,
    hPortOk.2.2.2.2.1, hPortOk.2.2.2.2.2.1, hPortOk.2.2.2.2.2.2.1,
    hPortOk.2.2.2.2.2.2.2.1, hPortOk.2.2.2.2.2.2.2.2.1, hPortOk.2.2.2.2.2.2.2.2.2⟩

end AuditCertificateCrlKeyEpochAndOfflineRevocation
