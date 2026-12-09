-- SPDX-FileCopyrightText: 2026 tao3k team and Contributors
-- SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

import «90-audit-certificate-crl-key-epoch-and-offline-revocation-soundness»

/-!
# Slice 91: Signed CRL Snapshot Chain, Monotonic Revocation Continuity &
# Anti-Rollback Freshness Fence for Zero-WAL Offline Verification

Formal-Model-First defense against **CRL rollback / stale-CRL replay** and
**silent un-revocation** attacks on air-gapped zero-WAL verifiers, built
directly on top of Slice 90's `AuditRevocationPolicyBundle`,
`verifyAuditCertificateAgainstCrl`, and `evaluateFederatedPortfolioAgainstCrl`:

1. **Hash-Chained Monotonic CRL Snapshots (`CrlSnapshotEntry`)**:
   - Snapshots form a genesis-anchored, content-addressed sequence
     `[s_0, s_1, ..., s_k]` with `s_0.crlSeqIndex = 0`, `s_0.prevSnapshotDigest = none`,
     and for every link `s_i → s_{i+1}`:
     * `s_{i+1}.crlSeqIndex = s_i.crlSeqIndex + 1`
     * `s_{i+1}.prevSnapshotDigest = some s_i.snapshotDigest`
     * `s_i.publishedAt ≤ s_{i+1}.publishedAt` and `s_{i+1}.publishedAt ≤ s_{i+1}.policy.evaluationTime`
     * identical `policyClockDomain`
     * **Revocation monotonicity (`revocationSetMonotone`)**: every trusted
       (`.signedAttestation`) certificate revocation in `s_i` MUST remain
       present in `s_{i+1}` (preventing silent un-revocation across CRL updates).
     * **Compromise monotonicity (`compromisedAuditorsMonotone`)**: every
       `compromisedRevoked` auditor in `s_i` MUST remain `compromisedRevoked`
       in `s_{i+1}` (preventing silent key rehabilitation).
     * digest integrity `s.snapshotDigest = crlDigestOf s.prevSnapshotDigest s.crlSeqIndex s.publishedAt s.policy`
     * zero authority escalation across all entries.

2. **Signed CRL Issuer Quorum (`CrlIssuerAttestation`) & Anti-Rollback
   Freshness Fence (`CrlFreshnessPolicy`)**:
   - The chain head snapshot MUST be attested by at least `requiredIssuerQuorum > 0`
     distinct `.signedAttestation` (`proposerRank ≥ 3`) CRL issuers matching
     `head.snapshotDigest` and `targetClockDomain` with `head.publishedAt ≤ signedAt`.
   - The chain head MUST satisfy `minCrlSeqIndex ≤ head.crlSeqIndex`
     (anti-rollback sequence floor), `head.publishedAt ≤ verifierNow` (no
     future-dated snapshots), and `verifierNow - head.publishedAt ≤ maxCrlAge`
     (bounded staleness window).
   - Composes directly with Slice 90 `verifyAuditCertificateAgainstCrl` and
     `evaluateFederatedPortfolioAgainstCrl` under unconditional **Non-Authority**
     and zero SQLite WAL mutation.
-/

namespace SignedCrlSnapshotChainAndFreshnessMonotonicity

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
open AuditCertificateCrlKeyEpochAndOfflineRevocation

private theorem append_eq_nil_iff {α : Type} (xs ys : List α) :
    xs ++ ys = [] ↔ xs = [] ∧ ys = [] := by
  cases xs <;> simp

private theorem mem_append_left_of_mem {α : Type} {a : α} {xs ys : List α}
    (h : a ∈ xs) : a ∈ xs ++ ys :=
  List.mem_append.mpr (Or.inl h)

private theorem mem_append_right_of_mem {α : Type} {a : α} {xs ys : List α}
    (h : a ∈ ys) : a ∈ xs ++ ys :=
  List.mem_append.mpr (Or.inr h)

/-! ## Part 1: Hash-Chained Monotonic CRL Snapshots & Issuer Attestations -/

/-- One content-addressed snapshot in an append-only CRL policy chain. -/
structure CrlSnapshotEntry (SnapId RevId CId AudId DId : Type) where
  snapshotId : SnapId
  crlSeqIndex : Nat
  prevSnapshotDigest : Option DId
  snapshotDigest : DId
  publishedAt : Nat
  policy : AuditRevocationPolicyBundle RevId CId AudId DId
  actionAuthorized : Bool := false
  followUpAutoAuthorized : Bool := false
  retroactiveHypothesisAuthenticated : Bool := false
  runtimeExecuted : Bool := false
  walMutated : Bool := false
  deriving DecidableEq

/-- Signed attestation by an independent CRL issuer endorsing a CRL snapshot
    head digest inside a specific clock domain. -/
structure CrlIssuerAttestation (IssAttId IssId DId : Type) where
  attestationId : IssAttId
  issuerId : IssId
  issuerRole : ObservationProposerRole
  signedSnapshotDigest : DId
  clockDomain : String
  signedAt : Nat
  actionAuthorized : Bool := false
  followUpAutoAuthorized : Bool := false
  retroactiveHypothesisAuthenticated : Bool := false
  runtimeExecuted : Bool := false
  walMutated : Bool := false
  deriving DecidableEq

/-- Offline anti-rollback and freshness policy enforced by the zero-WAL verifier. -/
structure CrlFreshnessPolicy where
  targetClockDomain : String
  verifierNow : Nat
  maxCrlAge : Nat
  minCrlSeqIndex : Nat
  requiredIssuerQuorum : Nat
  actionAuthorized : Bool := false
  followUpAutoAuthorized : Bool := false
  retroactiveHypothesisAuthenticated : Bool := false
  runtimeExecuted : Bool := false
  walMutated : Bool := false
  deriving DecidableEq

/-- Fail-closed violation taxonomy for CRL snapshot chain & freshness checks. -/
inductive CrlChainFreshnessViolation where
  | emptyCrlSnapshotChain
  | invalidCrlSnapshotChain
  | crlFreshnessPolicyAuthorityEscalation
  | crlIssuerAttestationAuthorityEscalation
  | crlClockDomainMismatch
  | crlSequenceRollbackDetected
  | crlSnapshotFromFuture
  | crlSnapshotStale
  | crlIssuerQuorumBelowThreshold
  | certificateCrlVerificationFailed
  | federatedPortfolioCrlVerificationFailed
  deriving DecidableEq, Repr

/-- Status of single-certificate verification under a signed CRL snapshot chain. -/
inductive FreshnessVerifiedCertificateStatus where
  | validFreshUnrevoked
  | rejectedByCrlChainOrFreshness
  deriving DecidableEq, Repr

/-- Status of federated portfolio verification under a signed CRL snapshot chain. -/
inductive FreshnessVerifiedFederatedPortfolioStatus where
  | allCertificatesFreshValidUnrevoked
  | portfolioRejectedByCrlChainOrFreshness
  deriving DecidableEq, Repr

/-- Whether a CRL snapshot or its embedded policy claims forbidden authority. -/
def crlSnapshotHasAuthorityEscalation {SnapId RevId CId AudId DId : Type}
    (s : CrlSnapshotEntry SnapId RevId CId AudId DId) : Bool :=
  s.actionAuthorized ||
  s.followUpAutoAuthorized ||
  s.retroactiveHypothesisAuthenticated ||
  s.runtimeExecuted ||
  s.walMutated ||
  revocationPolicyHasAuthorityEscalation s.policy

/-- Whether a CRL issuer attestation claims forbidden authority. -/
def crlIssuerAttestationHasAuthorityEscalation {IssAttId IssId DId : Type}
    (a : CrlIssuerAttestation IssAttId IssId DId) : Bool :=
  a.actionAuthorized ||
  a.followUpAutoAuthorized ||
  a.retroactiveHypothesisAuthenticated ||
  a.runtimeExecuted ||
  a.walMutated

/-- Whether a freshness policy claims forbidden authority. -/
def crlFreshnessPolicyHasAuthorityEscalation (fp : CrlFreshnessPolicy) : Bool :=
  fp.actionAuthorized ||
  fp.followUpAutoAuthorized ||
  fp.retroactiveHypothesisAuthenticated ||
  fp.runtimeExecuted ||
  fp.walMutated

/-- Return the head (latest) entry of an ascending genesis-to-head CRL chain. -/
def crlChainHead {α : Type} : List α → Option α
  | [] => none
  | [x] => some x
  | _ :: xs => crlChainHead xs

/-- Deterministic deduplication of distinct CRL issuer IDs. -/
def dedupIssuerIds {IssId : Type} [DecidableEq IssId] : List IssId → List IssId
  | [] => []
  | x :: xs =>
      let rest := dedupIssuerIds xs
      if x ∈ rest then rest else x :: rest

theorem dedup_issuer_ids_length_le {IssId : Type} [DecidableEq IssId] :
    ∀ (xs : List IssId), (dedupIssuerIds xs).length ≤ xs.length
  | [] => Nat.le_refl 0
  | x :: xs => by
      have ih := dedup_issuer_ids_length_le xs
      simp only [dedupIssuerIds]
      split
      · exact Nat.le_trans ih (Nat.le_succ _)
      · simp [Nat.succ_le_succ ih]

/-- Whether a trusted revocation entry from snapshot `k` is preserved in snapshot `k+1`. -/
def revocationEntryPreserved {RevId CId DId : Type}
    [DecidableEq RevId] [DecidableEq CId] [DecidableEq DId]
    (curRevs : List (CertificateRevocationEntry RevId CId DId))
    (prevRev : CertificateRevocationEntry RevId CId DId) : Bool :=
  curRevs.any (fun r =>
    revocationEntryIsTrusted r &&
    r.revocationId == prevRev.revocationId &&
    r.targetCertificateId == prevRev.targetCertificateId &&
    r.targetCertificateDigest == prevRev.targetCertificateDigest)

/-- Monotonicity of trusted revocations: every trusted (`.signedAttestation`)
    revocation in `prevPolicy` MUST remain trusted in `curPolicy`. -/
def revocationSetMonotone {RevId CId AudId DId : Type}
    [DecidableEq RevId] [DecidableEq CId] [DecidableEq DId]
    (prevPolicy curPolicy : AuditRevocationPolicyBundle RevId CId AudId DId) : Bool :=
  prevPolicy.revocations.all (fun r =>
    !revocationEntryIsTrusted r || revocationEntryPreserved curPolicy.revocations r)

/-- Monotonicity of compromised auditor keys: every `compromisedRevoked`
    auditor in `prevPolicy` MUST remain `compromisedRevoked` in `curPolicy`. -/
def compromisedAuditorsMonotone {RevId CId AudId DId : Type} [DecidableEq AudId]
    (prevPolicy curPolicy : AuditRevocationPolicyBundle RevId CId AudId DId) : Bool :=
  prevPolicy.keyEpochs.all (fun k =>
    !(k.status == .compromisedRevoked) || auditorHasCompromisedKey curPolicy k.auditorId)

/-- Whether a snapshot's claimed digest matches the canonical digest function. -/
def crlSnapshotDigestValid {SnapId RevId CId AudId DId : Type} [DecidableEq DId]
    (crlDigestOf :
      Option DId → Nat → Nat → AuditRevocationPolicyBundle RevId CId AudId DId → DId)
    (s : CrlSnapshotEntry SnapId RevId CId AudId DId) : Bool :=
  s.snapshotDigest ==
    crlDigestOf s.prevSnapshotDigest s.crlSeqIndex s.publishedAt s.policy

/-- Genesis invariant for the first CRL snapshot (`crlSeqIndex = 0`, `prev = none`). -/
def crlGenesisValid {SnapId RevId CId AudId DId : Type} [DecidableEq DId]
    (crlDigestOf :
      Option DId → Nat → Nat → AuditRevocationPolicyBundle RevId CId AudId DId → DId)
    (g : CrlSnapshotEntry SnapId RevId CId AudId DId) : Bool :=
  g.crlSeqIndex == 0 &&
  g.prevSnapshotDigest == none &&
  decide (g.publishedAt ≤ g.policy.evaluationTime) &&
  crlSnapshotDigestValid crlDigestOf g &&
  !crlSnapshotHasAuthorityEscalation g

/-- Link invariant from `prev` to `cur` enforcing sequential numbering, hash
    chaining, non-decreasing publication time, clock-domain stability,
    monotonic revocations, monotonic compromises, digest validity, and zero
    authority escalation. -/
def crlSnapshotLinkValid {SnapId RevId CId AudId DId : Type}
    [DecidableEq RevId] [DecidableEq CId] [DecidableEq AudId] [DecidableEq DId]
    (crlDigestOf :
      Option DId → Nat → Nat → AuditRevocationPolicyBundle RevId CId AudId DId → DId)
    (prev cur : CrlSnapshotEntry SnapId RevId CId AudId DId) : Bool :=
  cur.crlSeqIndex == prev.crlSeqIndex + 1 &&
  cur.prevSnapshotDigest == some prev.snapshotDigest &&
  decide (prev.publishedAt ≤ cur.publishedAt) &&
  cur.policy.policyClockDomain == prev.policy.policyClockDomain &&
  decide (cur.publishedAt ≤ cur.policy.evaluationTime) &&
  revocationSetMonotone prev.policy cur.policy &&
  compromisedAuditorsMonotone prev.policy cur.policy &&
  crlSnapshotDigestValid crlDigestOf cur &&
  !crlSnapshotHasAuthorityEscalation cur

/-- Verify all consecutive hash/monotonicity links after genesis. -/
def verifyCrlSnapshotChainLinks {SnapId RevId CId AudId DId : Type}
    [DecidableEq RevId] [DecidableEq CId] [DecidableEq AudId] [DecidableEq DId]
    (crlDigestOf :
      Option DId → Nat → Nat → AuditRevocationPolicyBundle RevId CId AudId DId → DId)
    (prev : CrlSnapshotEntry SnapId RevId CId AudId DId) :
    List (CrlSnapshotEntry SnapId RevId CId AudId DId) → Bool
  | [] => true
  | cur :: rest =>
      crlSnapshotLinkValid crlDigestOf prev cur &&
      verifyCrlSnapshotChainLinks crlDigestOf cur rest

/-- Verify a complete ascending genesis-to-head CRL snapshot chain. -/
def verifyCrlSnapshotChain {SnapId RevId CId AudId DId : Type}
    [DecidableEq RevId] [DecidableEq CId] [DecidableEq AudId] [DecidableEq DId]
    (crlDigestOf :
      Option DId → Nat → Nat → AuditRevocationPolicyBundle RevId CId AudId DId → DId) :
    List (CrlSnapshotEntry SnapId RevId CId AudId DId) → Bool
  | [] => false
  | g :: rest =>
      crlGenesisValid crlDigestOf g &&
      verifyCrlSnapshotChainLinks crlDigestOf g rest

/-- Whether an issuer attestation is valid for `head` in `targetClockDomain`. -/
def crlIssuerAttestationValid {SnapId RevId CId AudId IssAttId IssId DId : Type}
    [DecidableEq DId]
    (head : CrlSnapshotEntry SnapId RevId CId AudId DId)
    (targetClockDomain : String)
    (a : CrlIssuerAttestation IssAttId IssId DId) : Bool :=
  decide (proposerRank a.issuerRole ≥ auditorQuorumTrustFloor) &&
  a.signedSnapshotDigest == head.snapshotDigest &&
  a.clockDomain == targetClockDomain &&
  decide (head.publishedAt ≤ a.signedAt) &&
  !crlIssuerAttestationHasAuthorityEscalation a

/-- Deduplicated distinct valid CRL issuer IDs attesting `head`. -/
def distinctValidCrlIssuers {SnapId RevId CId AudId IssAttId IssId DId : Type}
    [DecidableEq IssId] [DecidableEq DId]
    (head : CrlSnapshotEntry SnapId RevId CId AudId DId)
    (targetClockDomain : String)
    (attestations : List (CrlIssuerAttestation IssAttId IssId DId)) : List IssId :=
  dedupIssuerIds
    ((attestations.filter (crlIssuerAttestationValid head targetClockDomain)).map (·.issuerId))

/-- Whether the CRL head meets the required distinct signed-issuer quorum. -/
def crlIssuerQuorumReached {SnapId RevId CId AudId IssAttId IssId DId : Type}
    [DecidableEq IssId] [DecidableEq DId]
    (head : CrlSnapshotEntry SnapId RevId CId AudId DId)
    (targetClockDomain : String)
    (requiredQuorum : Nat)
    (attestations : List (CrlIssuerAttestation IssAttId IssId DId)) : Bool :=
  decide (requiredQuorum > 0) &&
  decide ((distinctValidCrlIssuers head targetClockDomain attestations).length ≥ requiredQuorum)

/-! ## Part 2: Zero-WAL Freshness-Fenced CRL Chain Verifiers -/

/-- Collect all CRL snapshot chain, issuer quorum, and freshness violations
    shared between single-certificate and federated-portfolio verification. -/
def collectCrlChainAndFreshnessViolations
    {SnapId RevId CId AudId IssAttId IssId DId : Type}
    [DecidableEq RevId] [DecidableEq CId] [DecidableEq AudId]
    [DecidableEq IssId] [DecidableEq DId]
    (crlDigestOf :
      Option DId → Nat → Nat → AuditRevocationPolicyBundle RevId CId AudId DId → DId)
    (fp : CrlFreshnessPolicy)
    (chain : List (CrlSnapshotEntry SnapId RevId CId AudId DId))
    (issuerAttestations : List (CrlIssuerAttestation IssAttId IssId DId)) :
    List CrlChainFreshnessViolation :=
  let chainValid := verifyCrlSnapshotChain crlDigestOf chain
  let baseEsc :=
    (if !crlFreshnessPolicyHasAuthorityEscalation fp then []
     else [.crlFreshnessPolicyAuthorityEscalation]) ++
    (if !issuerAttestations.any crlIssuerAttestationHasAuthorityEscalation then []
     else [.crlIssuerAttestationAuthorityEscalation])
  match crlChainHead chain with
  | none => [.emptyCrlSnapshotChain] ++ baseEsc
  | some head =>
      (if chainValid then [] else [.invalidCrlSnapshotChain]) ++
      baseEsc ++
      (if head.policy.policyClockDomain == fp.targetClockDomain then []
       else [.crlClockDomainMismatch]) ++
      (if decide (fp.minCrlSeqIndex ≤ head.crlSeqIndex) then []
       else [.crlSequenceRollbackDetected]) ++
      (if decide (head.publishedAt ≤ fp.verifierNow) then []
       else [.crlSnapshotFromFuture]) ++
      (if decide (fp.verifierNow - head.publishedAt ≤ fp.maxCrlAge) then []
       else [.crlSnapshotStale]) ++
      (if crlIssuerQuorumReached head fp.targetClockDomain fp.requiredIssuerQuorum issuerAttestations
       then []
       else [.crlIssuerQuorumBelowThreshold])

/-- Output report for zero-WAL single-certificate verification against a
    hash-chained, freshness-fenced CRL snapshot sequence. -/
structure FreshnessVerifiedCertificateReport
    (SnapId RevId CId WId AudId IssId DId : Type) where
  status : FreshnessVerifiedCertificateStatus
  violations : List CrlChainFreshnessViolation
  certificateId : CId
  workspaceId : WId
  headSnapshotId : Option SnapId
  headCrlSeqIndex : Option Nat
  headPublishedAt : Option Nat
  crlAge : Option Nat
  crlChainValid : Bool
  issuerQuorumReached : Bool
  distinctValidIssuers : List IssId
  distinctValidIssuerCount : Nat
  crlReportStatus : Option RevocationAwareCertificateStatus
  authority : NonAuthorityReceipt
  actionAuthorized : Bool := false
  followUpAutoAuthorized : Bool := false
  retroactiveHypothesisAuthenticated : Bool := false
  runtimeExecuted : Bool := false
  walMutated : Bool := false
  deriving DecidableEq

/-- Zero-WAL verifier combining CRL snapshot chain integrity, revocation/compromise
    monotonicity, signed CRL issuer quorum, anti-rollback freshness window, and
    Slice 90 revocation-aware certificate verification. -/
def verifyAuditCertificateWithCrlChain
    {SnapId RevId CId WId SId AttId AudId IssAttId IssId DId : Type}
    [DecidableEq RevId] [DecidableEq CId] [DecidableEq AudId]
    [DecidableEq IssId] [DecidableEq DId]
    (sealDigestOf : Option DId → ClaimedAuditArchiveSurface DId → DId)
    (certDigestOf :
      WId → DId → String → Nat →
      List (AuditArchiveSealEntry SId DId) →
      List (IndependentAuditorAttestation AttId AudId DId) → DId)
    (crlDigestOf :
      Option DId → Nat → Nat → AuditRevocationPolicyBundle RevId CId AudId DId → DId)
    (fp : CrlFreshnessPolicy)
    (chain : List (CrlSnapshotEntry SnapId RevId CId AudId DId))
    (issuerAttestations : List (CrlIssuerAttestation IssAttId IssId DId))
    (cert : AuditQuorumCertificate CId WId SId AttId AudId DId) :
    FreshnessVerifiedCertificateReport SnapId RevId CId WId AudId IssId DId :=
  let chainValid := verifyCrlSnapshotChain crlDigestOf chain
  let headOpt := crlChainHead chain
  let chainViolations :=
    collectCrlChainAndFreshnessViolations crlDigestOf fp chain issuerAttestations
  let certReportOpt :=
    headOpt.map (fun head =>
      verifyAuditCertificateAgainstCrl sealDigestOf certDigestOf head.policy cert)
  let certViolations : List CrlChainFreshnessViolation :=
    match certReportOpt with
    | none => [.certificateCrlVerificationFailed]
    | some rep =>
        if rep.status == .validUnrevoked then [] else [.certificateCrlVerificationFailed]
  let violations := chainViolations ++ certViolations
  let issuers :=
    match headOpt with
    | none => []
    | some head => distinctValidCrlIssuers head fp.targetClockDomain issuerAttestations
  let quorumOk :=
    match headOpt with
    | none => false
    | some head =>
        crlIssuerQuorumReached head fp.targetClockDomain fp.requiredIssuerQuorum issuerAttestations
  let status : FreshnessVerifiedCertificateStatus :=
    match violations with
    | [] => .validFreshUnrevoked
    | _ :: _ => .rejectedByCrlChainOrFreshness
  { status := status
    violations := violations
    certificateId := cert.certificateId
    workspaceId := cert.workspaceId
    headSnapshotId := headOpt.map (·.snapshotId)
    headCrlSeqIndex := headOpt.map (·.crlSeqIndex)
    headPublishedAt := headOpt.map (·.publishedAt)
    crlAge := headOpt.map (fun head => fp.verifierNow - head.publishedAt)
    crlChainValid := chainValid
    issuerQuorumReached := quorumOk
    distinctValidIssuers := issuers
    distinctValidIssuerCount := issuers.length
    crlReportStatus := certReportOpt.map (·.status)
    authority := zeroAuthorityReceipt
    actionAuthorized := false
    followUpAutoAuthorized := false
    retroactiveHypothesisAuthenticated := false
    runtimeExecuted := false
    walMutated := false }

/-- Output report for zero-WAL federated portfolio verification against a
    hash-chained, freshness-fenced CRL snapshot sequence. -/
structure FreshnessVerifiedFederatedPortfolioReport
    (SnapId RevId CId WId AudId IssId DId : Type) where
  status : FreshnessVerifiedFederatedPortfolioStatus
  violations : List CrlChainFreshnessViolation
  targetClockDomain : String
  headSnapshotId : Option SnapId
  headCrlSeqIndex : Option Nat
  headPublishedAt : Option Nat
  crlAge : Option Nat
  crlChainValid : Bool
  issuerQuorumReached : Bool
  distinctValidIssuers : List IssId
  distinctValidIssuerCount : Nat
  verifiedUnrevokedCount : Nat
  revokedOrInvalidCount : Nat
  portfolioStatus : Option RevocationAwarePortfolioStatus
  authority : NonAuthorityReceipt
  actionAuthorized : Bool := false
  followUpAutoAuthorized : Bool := false
  retroactiveHypothesisAuthenticated : Bool := false
  runtimeExecuted : Bool := false
  walMutated : Bool := false
  deriving DecidableEq

/-- Zero-WAL federated portfolio verifier combining CRL snapshot chain integrity,
    monotonicity, signed CRL issuer quorum, anti-rollback freshness window, and
    Slice 90 federated CRL verification. -/
def evaluateFederatedPortfolioWithCrlChain
    {SnapId RevId CId WId SId AttId AudId IssAttId IssId DId : Type}
    [DecidableEq RevId] [DecidableEq CId] [DecidableEq WId]
    [DecidableEq AudId] [DecidableEq IssId] [DecidableEq DId]
    (sealDigestOf : Option DId → ClaimedAuditArchiveSurface DId → DId)
    (certDigestOf :
      WId → DId → String → Nat →
      List (AuditArchiveSealEntry SId DId) →
      List (IndependentAuditorAttestation AttId AudId DId) → DId)
    (crlDigestOf :
      Option DId → Nat → Nat → AuditRevocationPolicyBundle RevId CId AudId DId → DId)
    (fp : CrlFreshnessPolicy)
    (chain : List (CrlSnapshotEntry SnapId RevId CId AudId DId))
    (issuerAttestations : List (CrlIssuerAttestation IssAttId IssId DId))
    (certs : List (AuditQuorumCertificate CId WId SId AttId AudId DId)) :
    FreshnessVerifiedFederatedPortfolioReport SnapId RevId CId WId AudId IssId DId :=
  let chainValid := verifyCrlSnapshotChain crlDigestOf chain
  let headOpt := crlChainHead chain
  let chainViolations :=
    collectCrlChainAndFreshnessViolations crlDigestOf fp chain issuerAttestations
  let portOpt :=
    headOpt.map (fun head =>
      evaluateFederatedPortfolioAgainstCrl sealDigestOf certDigestOf
        fp.targetClockDomain head.policy certs)
  let portViolations : List CrlChainFreshnessViolation :=
    match portOpt with
    | none => [.federatedPortfolioCrlVerificationFailed]
    | some p =>
        if p.status == .allCertificatesValidUnrevoked then []
        else [.federatedPortfolioCrlVerificationFailed]
  let violations := chainViolations ++ portViolations
  let issuers :=
    match headOpt with
    | none => []
    | some head => distinctValidCrlIssuers head fp.targetClockDomain issuerAttestations
  let quorumOk :=
    match headOpt with
    | none => false
    | some head =>
        crlIssuerQuorumReached head fp.targetClockDomain fp.requiredIssuerQuorum issuerAttestations
  let status : FreshnessVerifiedFederatedPortfolioStatus :=
    match violations with
    | [] => .allCertificatesFreshValidUnrevoked
    | _ :: _ => .portfolioRejectedByCrlChainOrFreshness
  { status := status
    violations := violations
    targetClockDomain := fp.targetClockDomain
    headSnapshotId := headOpt.map (·.snapshotId)
    headCrlSeqIndex := headOpt.map (·.crlSeqIndex)
    headPublishedAt := headOpt.map (·.publishedAt)
    crlAge := headOpt.map (fun head => fp.verifierNow - head.publishedAt)
    crlChainValid := chainValid
    issuerQuorumReached := quorumOk
    distinctValidIssuers := issuers
    distinctValidIssuerCount := issuers.length
    verifiedUnrevokedCount := (portOpt.map (·.verifiedUnrevokedCount)).getD 0
    revokedOrInvalidCount := (portOpt.map (·.revokedOrInvalidCount)).getD certs.length
    portfolioStatus := portOpt.map (·.status)
    authority := zeroAuthorityReceipt
    actionAuthorized := false
    followUpAutoAuthorized := false
    retroactiveHypothesisAuthenticated := false
    runtimeExecuted := false
    walMutated := false }

/-! ## Part 3: Completeness, Soundness & Adversarial Negative-Control Proofs -/

/-- Completeness: a valid CRL snapshot chain whose head satisfies anti-rollback
    sequence floor, bounded freshness window, signed issuer quorum, and Slice 90
    `.validUnrevoked` verifies `.validFreshUnrevoked` with zero violations and
    unconditional zero authority. -/
theorem valid_fresh_crl_chain_verifies_certificate
    {SnapId RevId CId WId SId AttId AudId IssAttId IssId DId : Type}
    [DecidableEq RevId] [DecidableEq CId] [DecidableEq AudId]
    [DecidableEq IssId] [DecidableEq DId]
    (sealDigestOf : Option DId → ClaimedAuditArchiveSurface DId → DId)
    (certDigestOf :
      WId → DId → String → Nat →
      List (AuditArchiveSealEntry SId DId) →
      List (IndependentAuditorAttestation AttId AudId DId) → DId)
    (crlDigestOf :
      Option DId → Nat → Nat → AuditRevocationPolicyBundle RevId CId AudId DId → DId)
    (fp : CrlFreshnessPolicy)
    (chain : List (CrlSnapshotEntry SnapId RevId CId AudId DId))
    (head : CrlSnapshotEntry SnapId RevId CId AudId DId)
    (issuerAttestations : List (CrlIssuerAttestation IssAttId IssId DId))
    (cert : AuditQuorumCertificate CId WId SId AttId AudId DId)
    (hHead : crlChainHead chain = some head)
    (hChainValid : verifyCrlSnapshotChain crlDigestOf chain = true)
    (hNoFpEsc : crlFreshnessPolicyHasAuthorityEscalation fp = false)
    (hNoIssEsc : issuerAttestations.any crlIssuerAttestationHasAuthorityEscalation = false)
    (hClock : head.policy.policyClockDomain = fp.targetClockDomain)
    (hSeq : fp.minCrlSeqIndex ≤ head.crlSeqIndex)
    (hNotFuture : head.publishedAt ≤ fp.verifierNow)
    (hFresh : fp.verifierNow - head.publishedAt ≤ fp.maxCrlAge)
    (hQuorum : crlIssuerQuorumReached head fp.targetClockDomain fp.requiredIssuerQuorum issuerAttestations = true)
    (hCertValid : (verifyAuditCertificateAgainstCrl sealDigestOf certDigestOf head.policy cert).status =
      .validUnrevoked) :
    let rep := verifyAuditCertificateWithCrlChain sealDigestOf certDigestOf crlDigestOf
      fp chain issuerAttestations cert
    rep.status = .validFreshUnrevoked ∧
    rep.violations = [] ∧
    rep.crlChainValid = true ∧
    rep.issuerQuorumReached = true ∧
    rep.crlReportStatus = some .validUnrevoked ∧
    NonAuthoritative rep.authority ∧
    rep.actionAuthorized = false ∧
    rep.followUpAutoAuthorized = false ∧
    rep.retroactiveHypothesisAuthenticated = false ∧
    rep.runtimeExecuted = false ∧
    rep.walMutated = false := by
  intro rep
  have hCV :
      collectCrlChainAndFreshnessViolations crlDigestOf fp chain issuerAttestations = [] := by
    simp [collectCrlChainAndFreshnessViolations, hHead, hChainValid, hNoFpEsc, hNoIssEsc,
      hClock, hSeq, hNotFuture, hFresh, hQuorum]
  simp [rep, verifyAuditCertificateWithCrlChain, hHead, hChainValid, hCV, hCertValid, hQuorum,
    zeroAuthorityReceipt_nonAuthoritative]

/-- Soundness: `.validFreshUnrevoked` strictly guarantees a non-empty valid
    monotonic CRL chain, anti-rollback sequence floor, non-future & bounded
    freshness window, signed issuer quorum, zero authority escalation, AND
    Slice 90 `.validUnrevoked` against the chain head policy. -/
theorem fresh_verified_certificate_soundness
    {SnapId RevId CId WId SId AttId AudId IssAttId IssId DId : Type}
    [DecidableEq RevId] [DecidableEq CId] [DecidableEq AudId]
    [DecidableEq IssId] [DecidableEq DId]
    (sealDigestOf : Option DId → ClaimedAuditArchiveSurface DId → DId)
    (certDigestOf :
      WId → DId → String → Nat →
      List (AuditArchiveSealEntry SId DId) →
      List (IndependentAuditorAttestation AttId AudId DId) → DId)
    (crlDigestOf :
      Option DId → Nat → Nat → AuditRevocationPolicyBundle RevId CId AudId DId → DId)
    (fp : CrlFreshnessPolicy)
    (chain : List (CrlSnapshotEntry SnapId RevId CId AudId DId))
    (issuerAttestations : List (CrlIssuerAttestation IssAttId IssId DId))
    (cert : AuditQuorumCertificate CId WId SId AttId AudId DId)
    (hOk : (verifyAuditCertificateWithCrlChain sealDigestOf certDigestOf crlDigestOf
      fp chain issuerAttestations cert).status = .validFreshUnrevoked) :
    verifyCrlSnapshotChain crlDigestOf chain = true ∧
    crlFreshnessPolicyHasAuthorityEscalation fp = false ∧
    issuerAttestations.any crlIssuerAttestationHasAuthorityEscalation = false ∧
    (∃ head,
      crlChainHead chain = some head ∧
      head.policy.policyClockDomain = fp.targetClockDomain ∧
      fp.minCrlSeqIndex ≤ head.crlSeqIndex ∧
      head.publishedAt ≤ fp.verifierNow ∧
      fp.verifierNow - head.publishedAt ≤ fp.maxCrlAge ∧
      crlIssuerQuorumReached head fp.targetClockDomain fp.requiredIssuerQuorum issuerAttestations = true ∧
      (verifyAuditCertificateAgainstCrl sealDigestOf certDigestOf head.policy cert).status =
        .validUnrevoked) := by
  have hNil :
      collectCrlChainAndFreshnessViolations crlDigestOf fp chain issuerAttestations ++
      (match (crlChainHead chain).map (fun head =>
          verifyAuditCertificateAgainstCrl sealDigestOf certDigestOf head.policy cert) with
       | none => [.certificateCrlVerificationFailed]
       | some rep =>
           if rep.status == .validUnrevoked then [] else [.certificateCrlVerificationFailed]) = [] := by
    cases hV :
        collectCrlChainAndFreshnessViolations crlDigestOf fp chain issuerAttestations ++
        (match (crlChainHead chain).map (fun head =>
            verifyAuditCertificateAgainstCrl sealDigestOf certDigestOf head.policy cert) with
         | none => [.certificateCrlVerificationFailed]
         | some rep =>
             if rep.status == .validUnrevoked then [] else [.certificateCrlVerificationFailed]) with
    | nil => rfl
    | cons v vs =>
        exfalso
        simp only [verifyAuditCertificateWithCrlChain] at hOk
        rw [hV] at hOk
        cases hOk
  rcases (append_eq_nil_iff _ _).mp hNil with ⟨hChainV, hCertV⟩
  cases hHead : crlChainHead chain with
  | none =>
      simp [collectCrlChainAndFreshnessViolations, hHead] at hChainV
  | some head =>
      simp only [collectCrlChainAndFreshnessViolations, hHead] at hChainV
      rcases (append_eq_nil_iff _ _).mp hChainV with ⟨h1, hQuorumNil⟩
      rcases (append_eq_nil_iff _ _).mp h1 with ⟨h2, hStaleNil⟩
      rcases (append_eq_nil_iff _ _).mp h2 with ⟨h3, hFutureNil⟩
      rcases (append_eq_nil_iff _ _).mp h3 with ⟨h4, hSeqNil⟩
      rcases (append_eq_nil_iff _ _).mp h4 with ⟨h5, hClockNil⟩
      rcases (append_eq_nil_iff _ _).mp h5 with ⟨hChainNil, hBaseEsc⟩
      rcases (append_eq_nil_iff _ _).mp hBaseEsc with ⟨hFpEscNil, hIssEscNil⟩
      have hChainTrue : verifyCrlSnapshotChain crlDigestOf chain = true := by
        cases hF : verifyCrlSnapshotChain crlDigestOf chain
        · simp [hF] at hChainNil
        · rfl
      have hFpFalse : crlFreshnessPolicyHasAuthorityEscalation fp = false := by
        cases hF : crlFreshnessPolicyHasAuthorityEscalation fp
        · rfl
        · simp [hF] at hFpEscNil
      have hIssFalse : issuerAttestations.any crlIssuerAttestationHasAuthorityEscalation = false := by
        cases hF : issuerAttestations.any crlIssuerAttestationHasAuthorityEscalation
        · rfl
        · simp [hF] at hIssEscNil
      have hClock : head.policy.policyClockDomain = fp.targetClockDomain := by
        by_cases hF : head.policy.policyClockDomain = fp.targetClockDomain
        · exact hF
        · simp [hF] at hClockNil
      have hSeq : fp.minCrlSeqIndex ≤ head.crlSeqIndex := by
        by_cases hF : fp.minCrlSeqIndex ≤ head.crlSeqIndex
        · exact hF
        · simp [hF] at hSeqNil
      have hNotFuture : head.publishedAt ≤ fp.verifierNow := by
        by_cases hF : head.publishedAt ≤ fp.verifierNow
        · exact hF
        · simp [hF] at hFutureNil
      have hFresh : fp.verifierNow - head.publishedAt ≤ fp.maxCrlAge := by
        by_cases hF : fp.verifierNow - head.publishedAt ≤ fp.maxCrlAge
        · exact hF
        · simp [hF] at hStaleNil
      have hQuorum :
          crlIssuerQuorumReached head fp.targetClockDomain fp.requiredIssuerQuorum issuerAttestations = true := by
        cases hF : crlIssuerQuorumReached head fp.targetClockDomain fp.requiredIssuerQuorum issuerAttestations
        · simp [hF] at hQuorumNil
        · rfl
      have hCertOk :
          (verifyAuditCertificateAgainstCrl sealDigestOf certDigestOf head.policy cert).status =
            .validUnrevoked := by
        simp only [hHead, Option.map_some] at hCertV
        cases hF : (verifyAuditCertificateAgainstCrl sealDigestOf certDigestOf head.policy cert).status
        · rfl
        · simp [hF] at hCertV
      exact ⟨hChainTrue, hFpFalse, hIssFalse,
        ⟨head, rfl, hClock, hSeq, hNotFuture, hFresh, hQuorum, hCertOk⟩⟩

/-- Negative Control 1 (Stale CRL Replay): feeding an expired CRL snapshot
    (`verifierNow - head.publishedAt > maxCrlAge`) ALWAYS fails closed with
    `.crlSnapshotStale`. -/
theorem stale_crl_snapshot_rejected
    {SnapId RevId CId WId SId AttId AudId IssAttId IssId DId : Type}
    [DecidableEq RevId] [DecidableEq CId] [DecidableEq AudId]
    [DecidableEq IssId] [DecidableEq DId]
    (sealDigestOf : Option DId → ClaimedAuditArchiveSurface DId → DId)
    (certDigestOf :
      WId → DId → String → Nat →
      List (AuditArchiveSealEntry SId DId) →
      List (IndependentAuditorAttestation AttId AudId DId) → DId)
    (crlDigestOf :
      Option DId → Nat → Nat → AuditRevocationPolicyBundle RevId CId AudId DId → DId)
    (fp : CrlFreshnessPolicy)
    (chain : List (CrlSnapshotEntry SnapId RevId CId AudId DId))
    (head : CrlSnapshotEntry SnapId RevId CId AudId DId)
    (issuerAttestations : List (CrlIssuerAttestation IssAttId IssId DId))
    (cert : AuditQuorumCertificate CId WId SId AttId AudId DId)
    (hHead : crlChainHead chain = some head)
    (hStale : ¬ (fp.verifierNow - head.publishedAt ≤ fp.maxCrlAge)) :
    let rep := verifyAuditCertificateWithCrlChain sealDigestOf certDigestOf crlDigestOf
      fp chain issuerAttestations cert
    rep.status = .rejectedByCrlChainOrFreshness ∧
    CrlChainFreshnessViolation.crlSnapshotStale ∈ rep.violations := by
  intro rep
  have hInChain :
      CrlChainFreshnessViolation.crlSnapshotStale ∈
        collectCrlChainAndFreshnessViolations crlDigestOf fp chain issuerAttestations := by
    simp only [collectCrlChainAndFreshnessViolations, hHead]
    apply mem_append_left_of_mem
    apply mem_append_right_of_mem
    simp [hStale]
  have hMem : CrlChainFreshnessViolation.crlSnapshotStale ∈ rep.violations :=
    mem_append_left_of_mem hInChain
  refine ⟨?_, hMem⟩
  cases hV : rep.violations with
  | nil => simp [hV] at hMem
  | cons v vs =>
      have hSt : rep.status = (match rep.violations with | [] => .validFreshUnrevoked | _ :: _ => .rejectedByCrlChainOrFreshness) := rfl
      rw [hSt, hV]

/-- Negative Control 2 (Future-Dated CRL Snapshot): a CRL head timestamped
    ahead of `verifierNow` fails closed with `.crlSnapshotFromFuture`. -/
theorem future_crl_snapshot_rejected
    {SnapId RevId CId WId SId AttId AudId IssAttId IssId DId : Type}
    [DecidableEq RevId] [DecidableEq CId] [DecidableEq AudId]
    [DecidableEq IssId] [DecidableEq DId]
    (sealDigestOf : Option DId → ClaimedAuditArchiveSurface DId → DId)
    (certDigestOf :
      WId → DId → String → Nat →
      List (AuditArchiveSealEntry SId DId) →
      List (IndependentAuditorAttestation AttId AudId DId) → DId)
    (crlDigestOf :
      Option DId → Nat → Nat → AuditRevocationPolicyBundle RevId CId AudId DId → DId)
    (fp : CrlFreshnessPolicy)
    (chain : List (CrlSnapshotEntry SnapId RevId CId AudId DId))
    (head : CrlSnapshotEntry SnapId RevId CId AudId DId)
    (issuerAttestations : List (CrlIssuerAttestation IssAttId IssId DId))
    (cert : AuditQuorumCertificate CId WId SId AttId AudId DId)
    (hHead : crlChainHead chain = some head)
    (hFuture : ¬ (head.publishedAt ≤ fp.verifierNow)) :
    let rep := verifyAuditCertificateWithCrlChain sealDigestOf certDigestOf crlDigestOf
      fp chain issuerAttestations cert
    rep.status = .rejectedByCrlChainOrFreshness ∧
    CrlChainFreshnessViolation.crlSnapshotFromFuture ∈ rep.violations := by
  intro rep
  have hInChain :
      CrlChainFreshnessViolation.crlSnapshotFromFuture ∈
        collectCrlChainAndFreshnessViolations crlDigestOf fp chain issuerAttestations := by
    simp only [collectCrlChainAndFreshnessViolations, hHead]
    apply mem_append_left_of_mem
    apply mem_append_left_of_mem
    apply mem_append_right_of_mem
    simp [hFuture]
  have hMem : CrlChainFreshnessViolation.crlSnapshotFromFuture ∈ rep.violations :=
    mem_append_left_of_mem hInChain
  refine ⟨?_, hMem⟩
  cases hV : rep.violations with
  | nil => simp [hV] at hMem
  | cons v vs =>
      have hSt : rep.status = (match rep.violations with | [] => .validFreshUnrevoked | _ :: _ => .rejectedByCrlChainOrFreshness) := rfl
      rw [hSt, hV]

/-- Negative Control 3 (CRL Rollback Attack): feeding a CRL chain whose head
    sequence index is strictly below `minCrlSeqIndex` ALWAYS fails closed with
    `.crlSequenceRollbackDetected`. -/
theorem crl_sequence_rollback_rejected
    {SnapId RevId CId WId SId AttId AudId IssAttId IssId DId : Type}
    [DecidableEq RevId] [DecidableEq CId] [DecidableEq AudId]
    [DecidableEq IssId] [DecidableEq DId]
    (sealDigestOf : Option DId → ClaimedAuditArchiveSurface DId → DId)
    (certDigestOf :
      WId → DId → String → Nat →
      List (AuditArchiveSealEntry SId DId) →
      List (IndependentAuditorAttestation AttId AudId DId) → DId)
    (crlDigestOf :
      Option DId → Nat → Nat → AuditRevocationPolicyBundle RevId CId AudId DId → DId)
    (fp : CrlFreshnessPolicy)
    (chain : List (CrlSnapshotEntry SnapId RevId CId AudId DId))
    (head : CrlSnapshotEntry SnapId RevId CId AudId DId)
    (issuerAttestations : List (CrlIssuerAttestation IssAttId IssId DId))
    (cert : AuditQuorumCertificate CId WId SId AttId AudId DId)
    (hHead : crlChainHead chain = some head)
    (hRollback : ¬ (fp.minCrlSeqIndex ≤ head.crlSeqIndex)) :
    let rep := verifyAuditCertificateWithCrlChain sealDigestOf certDigestOf crlDigestOf
      fp chain issuerAttestations cert
    rep.status = .rejectedByCrlChainOrFreshness ∧
    CrlChainFreshnessViolation.crlSequenceRollbackDetected ∈ rep.violations := by
  intro rep
  have hInChain :
      CrlChainFreshnessViolation.crlSequenceRollbackDetected ∈
        collectCrlChainAndFreshnessViolations crlDigestOf fp chain issuerAttestations := by
    simp only [collectCrlChainAndFreshnessViolations, hHead]
    apply mem_append_left_of_mem
    apply mem_append_left_of_mem
    apply mem_append_left_of_mem
    apply mem_append_right_of_mem
    simp [hRollback]
  have hMem : CrlChainFreshnessViolation.crlSequenceRollbackDetected ∈ rep.violations :=
    mem_append_left_of_mem hInChain
  refine ⟨?_, hMem⟩
  cases hV : rep.violations with
  | nil => simp [hV] at hMem
  | cons v vs =>
      have hSt : rep.status = (match rep.violations with | [] => .validFreshUnrevoked | _ :: _ => .rejectedByCrlChainOrFreshness) := rfl
      rw [hSt, hV]

/-- Negative Control 4 (Silent Un-Revocation Attack): erasing a trusted
    (`.signedAttestation`) revocation between `s0` and `s1` breaks
    `verifyCrlSnapshotChain` and forces `.invalidCrlSnapshotChain`. -/
theorem silent_unrevocation_breaks_crl_chain
    {SnapId RevId CId WId SId AttId AudId IssAttId IssId DId : Type}
    [DecidableEq RevId] [DecidableEq CId] [DecidableEq AudId]
    [DecidableEq IssId] [DecidableEq DId]
    (sealDigestOf : Option DId → ClaimedAuditArchiveSurface DId → DId)
    (certDigestOf :
      WId → DId → String → Nat →
      List (AuditArchiveSealEntry SId DId) →
      List (IndependentAuditorAttestation AttId AudId DId) → DId)
    (crlDigestOf :
      Option DId → Nat → Nat → AuditRevocationPolicyBundle RevId CId AudId DId → DId)
    (fp : CrlFreshnessPolicy)
    (s0 s1 : CrlSnapshotEntry SnapId RevId CId AudId DId)
    (r : CertificateRevocationEntry RevId CId DId)
    (issuerAttestations : List (CrlIssuerAttestation IssAttId IssId DId))
    (cert : AuditQuorumCertificate CId WId SId AttId AudId DId)
    (hMem : r ∈ s0.policy.revocations)
    (hTrusted : revocationEntryIsTrusted r = true)
    (hErased : revocationEntryPreserved s1.policy.revocations r = false) :
    let rep := verifyAuditCertificateWithCrlChain sealDigestOf certDigestOf crlDigestOf
      fp [s0, s1] issuerAttestations cert
    verifyCrlSnapshotChain crlDigestOf [s0, s1] = false ∧
    rep.status = .rejectedByCrlChainOrFreshness ∧
    CrlChainFreshnessViolation.invalidCrlSnapshotChain ∈ rep.violations := by
  intro rep
  have hNotMono : revocationSetMonotone s0.policy s1.policy = false := by
    simp only [revocationSetMonotone, List.all_eq_false]
    exact ⟨r, hMem, by simp [hTrusted, hErased]⟩
  have hLinkFalse : crlSnapshotLinkValid crlDigestOf s0 s1 = false := by
    simp [crlSnapshotLinkValid, hNotMono]
  have hChainFalse : verifyCrlSnapshotChain crlDigestOf [s0, s1] = false := by
    simp [verifyCrlSnapshotChain, verifyCrlSnapshotChainLinks, hLinkFalse]
  have hInChain :
      CrlChainFreshnessViolation.invalidCrlSnapshotChain ∈
        collectCrlChainAndFreshnessViolations crlDigestOf fp [s0, s1] issuerAttestations := by
    simp only [collectCrlChainAndFreshnessViolations, crlChainHead, hChainFalse]
    apply mem_append_left_of_mem
    apply mem_append_left_of_mem
    apply mem_append_left_of_mem
    apply mem_append_left_of_mem
    apply mem_append_left_of_mem
    apply mem_append_left_of_mem
    simp
  have hMemV : CrlChainFreshnessViolation.invalidCrlSnapshotChain ∈ rep.violations :=
    mem_append_left_of_mem hInChain
  refine ⟨hChainFalse, ?_, hMemV⟩
  cases hV : rep.violations with
  | nil => simp [hV] at hMemV
  | cons v vs =>
      have hSt : rep.status = (match rep.violations with | [] => .validFreshUnrevoked | _ :: _ => .rejectedByCrlChainOrFreshness) := rfl
      rw [hSt, hV]

/-- Negative Control 5 (Silent Key Rehabilitation / Un-Compromise Attack):
    removing a `compromisedRevoked` auditor key between `s0` and `s1` breaks
    `verifyCrlSnapshotChain` and forces `.invalidCrlSnapshotChain`. -/
theorem silent_uncompromise_breaks_crl_chain
    {SnapId RevId CId WId SId AttId AudId IssAttId IssId DId : Type}
    [DecidableEq RevId] [DecidableEq CId] [DecidableEq AudId]
    [DecidableEq IssId] [DecidableEq DId]
    (sealDigestOf : Option DId → ClaimedAuditArchiveSurface DId → DId)
    (certDigestOf :
      WId → DId → String → Nat →
      List (AuditArchiveSealEntry SId DId) →
      List (IndependentAuditorAttestation AttId AudId DId) → DId)
    (crlDigestOf :
      Option DId → Nat → Nat → AuditRevocationPolicyBundle RevId CId AudId DId → DId)
    (fp : CrlFreshnessPolicy)
    (s0 s1 : CrlSnapshotEntry SnapId RevId CId AudId DId)
    (k : AuditorKeyEpochEntry AudId)
    (issuerAttestations : List (CrlIssuerAttestation IssAttId IssId DId))
    (cert : AuditQuorumCertificate CId WId SId AttId AudId DId)
    (hMem : k ∈ s0.policy.keyEpochs)
    (hComp : k.status = .compromisedRevoked)
    (hCleared : auditorHasCompromisedKey s1.policy k.auditorId = false) :
    let rep := verifyAuditCertificateWithCrlChain sealDigestOf certDigestOf crlDigestOf
      fp [s0, s1] issuerAttestations cert
    verifyCrlSnapshotChain crlDigestOf [s0, s1] = false ∧
    rep.status = .rejectedByCrlChainOrFreshness ∧
    CrlChainFreshnessViolation.invalidCrlSnapshotChain ∈ rep.violations := by
  intro rep
  have hNotMono : compromisedAuditorsMonotone s0.policy s1.policy = false := by
    simp only [compromisedAuditorsMonotone, List.all_eq_false]
    exact ⟨k, hMem, by simp [hComp, hCleared]⟩
  have hLinkFalse : crlSnapshotLinkValid crlDigestOf s0 s1 = false := by
    simp [crlSnapshotLinkValid, hNotMono]
  have hChainFalse : verifyCrlSnapshotChain crlDigestOf [s0, s1] = false := by
    simp [verifyCrlSnapshotChain, verifyCrlSnapshotChainLinks, hLinkFalse]
  have hInChain :
      CrlChainFreshnessViolation.invalidCrlSnapshotChain ∈
        collectCrlChainAndFreshnessViolations crlDigestOf fp [s0, s1] issuerAttestations := by
    simp only [collectCrlChainAndFreshnessViolations, crlChainHead, hChainFalse]
    apply mem_append_left_of_mem
    apply mem_append_left_of_mem
    apply mem_append_left_of_mem
    apply mem_append_left_of_mem
    apply mem_append_left_of_mem
    apply mem_append_left_of_mem
    simp
  have hMemV : CrlChainFreshnessViolation.invalidCrlSnapshotChain ∈ rep.violations :=
    mem_append_left_of_mem hInChain
  refine ⟨hChainFalse, ?_, hMemV⟩
  cases hV : rep.violations with
  | nil => simp [hV] at hMemV
  | cons v vs =>
      have hSt : rep.status = (match rep.violations with | [] => .validFreshUnrevoked | _ :: _ => .rejectedByCrlChainOrFreshness) := rfl
      rw [hSt, hV]

/-- Helper: if every issuer attestation has `proposerRank < 3`, filtering yields `[]`. -/
theorem filter_low_trust_issuer_attestations_nil
    {SnapId RevId CId AudId IssAttId IssId DId : Type} [DecidableEq DId]
    (head : CrlSnapshotEntry SnapId RevId CId AudId DId)
    (targetClockDomain : String) :
    ∀ (xs : List (CrlIssuerAttestation IssAttId IssId DId)),
      (∀ a ∈ xs, proposerRank a.issuerRole < auditorQuorumTrustFloor) →
      xs.filter (crlIssuerAttestationValid head targetClockDomain) = []
  | [], _ => rfl
  | a :: xs, h => by
      have haLt : proposerRank a.issuerRole < auditorQuorumTrustFloor := h a (by simp)
      have haFalse : crlIssuerAttestationValid head targetClockDomain a = false := by
        have hNotGe : ¬ (proposerRank a.issuerRole ≥ auditorQuorumTrustFloor) := Nat.not_le.mpr haLt
        simp [crlIssuerAttestationValid, hNotGe]
      have hRest := filter_low_trust_issuer_attestations_nil head targetClockDomain xs
        (fun y hy => h y (by simp [hy]))
      simp [haFalse, hRest]

/-- Negative Control 6 (Low-Trust CRL Issuer Spoofing): non-`.signedAttestation`
    CRL issuer attestations NEVER satisfy the issuer quorum (`requiredIssuerQuorum ≥ 1`). -/
theorem low_trust_crl_issuers_cannot_satisfy_quorum
    {SnapId RevId CId WId SId AttId AudId IssAttId IssId DId : Type}
    [DecidableEq RevId] [DecidableEq CId] [DecidableEq AudId]
    [DecidableEq IssId] [DecidableEq DId]
    (sealDigestOf : Option DId → ClaimedAuditArchiveSurface DId → DId)
    (certDigestOf :
      WId → DId → String → Nat →
      List (AuditArchiveSealEntry SId DId) →
      List (IndependentAuditorAttestation AttId AudId DId) → DId)
    (crlDigestOf :
      Option DId → Nat → Nat → AuditRevocationPolicyBundle RevId CId AudId DId → DId)
    (fp : CrlFreshnessPolicy)
    (chain : List (CrlSnapshotEntry SnapId RevId CId AudId DId))
    (head : CrlSnapshotEntry SnapId RevId CId AudId DId)
    (issuerAttestations : List (CrlIssuerAttestation IssAttId IssId DId))
    (cert : AuditQuorumCertificate CId WId SId AttId AudId DId)
    (hHead : crlChainHead chain = some head)
    (hReqPos : fp.requiredIssuerQuorum > 0)
    (hLow : ∀ a ∈ issuerAttestations, proposerRank a.issuerRole < auditorQuorumTrustFloor) :
    let rep := verifyAuditCertificateWithCrlChain sealDigestOf certDigestOf crlDigestOf
      fp chain issuerAttestations cert
    rep.status = .rejectedByCrlChainOrFreshness ∧
    CrlChainFreshnessViolation.crlIssuerQuorumBelowThreshold ∈ rep.violations := by
  intro rep
  have hFiltNil :
      issuerAttestations.filter (crlIssuerAttestationValid head fp.targetClockDomain) = [] :=
    filter_low_trust_issuer_attestations_nil head fp.targetClockDomain issuerAttestations hLow
  have hQuorumFalse :
      crlIssuerQuorumReached head fp.targetClockDomain fp.requiredIssuerQuorum issuerAttestations =
        false := by
    have hNotGe : ¬ (0 ≥ fp.requiredIssuerQuorum) := Nat.not_le.mpr hReqPos
    simp [crlIssuerQuorumReached, distinctValidCrlIssuers, hFiltNil, dedupIssuerIds, hNotGe]
  have hInChain :
      CrlChainFreshnessViolation.crlIssuerQuorumBelowThreshold ∈
        collectCrlChainAndFreshnessViolations crlDigestOf fp chain issuerAttestations := by
    simp only [collectCrlChainAndFreshnessViolations, hHead]
    apply mem_append_right_of_mem
    simp [hQuorumFalse]
  have hMem : CrlChainFreshnessViolation.crlIssuerQuorumBelowThreshold ∈ rep.violations :=
    mem_append_left_of_mem hInChain
  refine ⟨?_, hMem⟩
  cases hV : rep.violations with
  | nil => simp [hV] at hMem
  | cons v vs =>
      have hSt : rep.status = (match rep.violations with | [] => .validFreshUnrevoked | _ :: _ => .rejectedByCrlChainOrFreshness) := rfl
      rw [hSt, hV]

/-- Completeness for 2-workspace federated portfolio under a valid fresh CRL
    snapshot chain. -/
theorem two_workspace_fresh_crl_chain_portfolio_succeeds
    {SnapId RevId CId WId SId AttId AudId IssAttId IssId DId : Type}
    [DecidableEq RevId] [DecidableEq CId] [DecidableEq WId]
    [DecidableEq AudId] [DecidableEq IssId] [DecidableEq DId]
    (sealDigestOf : Option DId → ClaimedAuditArchiveSurface DId → DId)
    (certDigestOf :
      WId → DId → String → Nat →
      List (AuditArchiveSealEntry SId DId) →
      List (IndependentAuditorAttestation AttId AudId DId) → DId)
    (crlDigestOf :
      Option DId → Nat → Nat → AuditRevocationPolicyBundle RevId CId AudId DId → DId)
    (fp : CrlFreshnessPolicy)
    (chain : List (CrlSnapshotEntry SnapId RevId CId AudId DId))
    (head : CrlSnapshotEntry SnapId RevId CId AudId DId)
    (issuerAttestations : List (CrlIssuerAttestation IssAttId IssId DId))
    (cert1 cert2 : AuditQuorumCertificate CId WId SId AttId AudId DId)
    (hHead : crlChainHead chain = some head)
    (hChainValid : verifyCrlSnapshotChain crlDigestOf chain = true)
    (hNoFpEsc : crlFreshnessPolicyHasAuthorityEscalation fp = false)
    (hNoIssEsc : issuerAttestations.any crlIssuerAttestationHasAuthorityEscalation = false)
    (hClock : head.policy.policyClockDomain = fp.targetClockDomain)
    (hSeq : fp.minCrlSeqIndex ≤ head.crlSeqIndex)
    (hNotFuture : head.publishedAt ≤ fp.verifierNow)
    (hFresh : fp.verifierNow - head.publishedAt ≤ fp.maxCrlAge)
    (hQuorum : crlIssuerQuorumReached head fp.targetClockDomain fp.requiredIssuerQuorum issuerAttestations = true)
    (hPortOk : (evaluateFederatedPortfolioAgainstCrl sealDigestOf certDigestOf
      fp.targetClockDomain head.policy [cert1, cert2]).status = .allCertificatesValidUnrevoked)
    (hVerified2 : (evaluateFederatedPortfolioAgainstCrl sealDigestOf certDigestOf
      fp.targetClockDomain head.policy [cert1, cert2]).verifiedUnrevokedCount = 2)
    (hRev0 : (evaluateFederatedPortfolioAgainstCrl sealDigestOf certDigestOf
      fp.targetClockDomain head.policy [cert1, cert2]).revokedOrInvalidCount = 0) :
    let rep := evaluateFederatedPortfolioWithCrlChain sealDigestOf certDigestOf crlDigestOf
      fp chain issuerAttestations [cert1, cert2]
    rep.status = .allCertificatesFreshValidUnrevoked ∧
    rep.violations = [] ∧
    rep.verifiedUnrevokedCount = 2 ∧
    rep.revokedOrInvalidCount = 0 ∧
    NonAuthoritative rep.authority ∧
    rep.actionAuthorized = false ∧
    rep.followUpAutoAuthorized = false ∧
    rep.retroactiveHypothesisAuthenticated = false ∧
    rep.runtimeExecuted = false ∧
    rep.walMutated = false := by
  intro rep
  have hCV :
      collectCrlChainAndFreshnessViolations crlDigestOf fp chain issuerAttestations = [] := by
    simp [collectCrlChainAndFreshnessViolations, hHead, hChainValid, hNoFpEsc, hNoIssEsc,
      hClock, hSeq, hNotFuture, hFresh, hQuorum]
  simp [rep, evaluateFederatedPortfolioWithCrlChain, hHead, hChainValid, hCV,
    hPortOk, hVerified2, hRev0, zeroAuthorityReceipt_nonAuthoritative]

/-- Negative Control 7 (Federated Portfolio Rejection under CRL Chain):
    if the head CRL policy rejects the federated portfolio, the CRL-chain
    federated verifier rejects the entire portfolio fail-closed. -/
theorem revoked_portfolio_rejected_by_crl_chain
    {SnapId RevId CId WId SId AttId AudId IssAttId IssId DId : Type}
    [DecidableEq RevId] [DecidableEq CId] [DecidableEq WId]
    [DecidableEq AudId] [DecidableEq IssId] [DecidableEq DId]
    (sealDigestOf : Option DId → ClaimedAuditArchiveSurface DId → DId)
    (certDigestOf :
      WId → DId → String → Nat →
      List (AuditArchiveSealEntry SId DId) →
      List (IndependentAuditorAttestation AttId AudId DId) → DId)
    (crlDigestOf :
      Option DId → Nat → Nat → AuditRevocationPolicyBundle RevId CId AudId DId → DId)
    (fp : CrlFreshnessPolicy)
    (chain : List (CrlSnapshotEntry SnapId RevId CId AudId DId))
    (head : CrlSnapshotEntry SnapId RevId CId AudId DId)
    (issuerAttestations : List (CrlIssuerAttestation IssAttId IssId DId))
    (certs : List (AuditQuorumCertificate CId WId SId AttId AudId DId))
    (hHead : crlChainHead chain = some head)
    (hPortRej : (evaluateFederatedPortfolioAgainstCrl sealDigestOf certDigestOf
      fp.targetClockDomain head.policy certs).status = .portfolioRejectedByCrl) :
    let rep := evaluateFederatedPortfolioWithCrlChain sealDigestOf certDigestOf crlDigestOf
      fp chain issuerAttestations certs
    rep.status = .portfolioRejectedByCrlChainOrFreshness ∧
    CrlChainFreshnessViolation.federatedPortfolioCrlVerificationFailed ∈ rep.violations := by
  intro rep
  have hMem :
      CrlChainFreshnessViolation.federatedPortfolioCrlVerificationFailed ∈ rep.violations := by
    simp only [rep, evaluateFederatedPortfolioWithCrlChain, hHead]
    apply mem_append_right_of_mem
    simp [hPortRej]
  refine ⟨?_, hMem⟩
  cases hV : rep.violations with
  | nil => simp [hV] at hMem
  | cons v vs =>
      have hSt : rep.status = (match rep.violations with | [] => .allCertificatesFreshValidUnrevoked | _ :: _ => .portfolioRejectedByCrlChainOrFreshness) := rfl
      rw [hSt, hV]

/-! ## Part 4: Master End-to-End Slice 91 Theorem -/

/-- Master Slice 91 Soundness Theorem: composes Slice 90 CRL + key-epoch
    verification with a 2-snapshot monotonic CRL chain (`s0` → `s1`), 2-of-2
    signed CRL issuer quorum, bounded freshness window, anti-rollback sequence
    floor, stale/rollback/silent-unrevocation/low-trust-issuer negative
    controls, 2-workspace federated CRL-chain verification, and unconditional
    **Non-Authority**. -/
theorem signed_crl_snapshot_chain_and_freshness_monotonicity_soundness
    {HId EId QId BId Obs SId0 MId RId AId RevId0 SId AttId AudId CId WId RevId
      SnapId IssAttId IssId DId : Type}
    [DecidableEq HId] [DecidableEq EId] [DecidableEq BId] [DecidableEq Obs]
    [DecidableEq SId0] [DecidableEq AudId] [DecidableEq CId] [DecidableEq WId]
    [DecidableEq RevId] [DecidableEq IssId] [DecidableEq DId]
    (digestOf : InvestigationAuditArchiveBundle HId EId QId BId DId → DId)
    (sealDigestOf : Option DId → ClaimedAuditArchiveSurface DId → DId)
    (certDigestOf :
      WId → DId → String → Nat →
      List (AuditArchiveSealEntry SId DId) →
      List (IndependentAuditorAttestation AttId AudId DId) → DId)
    (crlDigestOf :
      Option DId → Nat → Nat → AuditRevocationPolicyBundle RevId CId AudId DId → DId)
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
    (snapId0 snapId1 : SnapId)
    (pub0 pub1 verifierNow maxCrlAge : Nat)
    (issAttId1 issAttId2 : IssAttId)
    (iss1 iss2 : IssId)
    (issSignedAt1 issSignedAt2 : Nat)
    (hDistinctAud : aud1 ≠ aud2)
    (hDistinctWs : ws1 ≠ ws2)
    (hDistinctIss : iss1 ≠ iss2)
    (hForgedNe :
      let archive := buildInvestigationAuditArchiveBundle
        basePacket renderZone2 baseWalSnapshot forkName envelopeDigest verdictStatus ticketDigest
        approvalTime expiresAt auditTime revocations0 redemptions sealOf queryVerify mutsVerify
        nodes fuel claimsExhaustive costOf pairCountOf drillDownIdsVerify branches hypotheses
        redemption verificationTime hasUnresolvedPostConflict
      let surface := projectArchiveToClaimedSurface digestOf archive
      let entry : AuditArchiveSealEntry SId DId :=
        { sealId := sealId, seqIndex := 0, prevSealDigest := none
          sealDigest := sealDigestOf none surface, surface := surface
          custodyTransition := none, sealedAt := sealedAt
          authority := zeroAuthorityReceipt }
      let a1 : IndependentAuditorAttestation AttId AudId DId :=
        { attestationId := attId1, auditorId := aud1, auditorRole := .signedAttestation
          verifiedSealDigest := entry.sealDigest
          verifiedArchiveDigest := surface.claimedArchiveDigest
          verifiedEnvelopeDigest := surface.envelopeDigest
          clockDomain := targetClockDomain, signedAt := signedAt1 }
      let a2 : IndependentAuditorAttestation AttId AudId DId :=
        { attestationId := attId2, auditorId := aud2, auditorRole := .signedAttestation
          verifiedSealDigest := entry.sealDigest
          verifiedArchiveDigest := surface.claimedArchiveDigest
          verifiedEnvelopeDigest := surface.envelopeDigest
          clockDomain := targetClockDomain, signedAt := signedAt2 }
      forgedDigest ≠
        certDigestOf ws1 entry.sealDigest targetClockDomain 2 [entry] [a1, a2])
    (hWin1 : validFrom1 ≤ signedAt1 ∧ signedAt1 ≤ validUntil1)
    (hWin2 : validFrom2 ≤ signedAt2 ∧ signedAt2 ≤ validUntil2)
    (hPubOrder : pub0 ≤ pub1)
    (hPubEval : pub1 ≤ evaluationTime)
    (hNotFuture : pub1 ≤ verifierNow)
    (hFresh : verifierNow - pub1 ≤ maxCrlAge)
    (hIssTime1 : pub1 ≤ issSignedAt1)
    (hIssTime2 : pub1 ≤ issSignedAt2) :
    let archive := buildInvestigationAuditArchiveBundle
      basePacket renderZone2 baseWalSnapshot forkName envelopeDigest verdictStatus ticketDigest
      approvalTime expiresAt auditTime revocations0 redemptions sealOf queryVerify mutsVerify
      nodes fuel claimsExhaustive costOf pairCountOf drillDownIdsVerify branches hypotheses
      redemption verificationTime hasUnresolvedPostConflict
    let surface := projectArchiveToClaimedSurface digestOf archive
    let entry : AuditArchiveSealEntry SId DId :=
      { sealId := sealId, seqIndex := 0, prevSealDigest := none
        sealDigest := sealDigestOf none surface, surface := surface
        custodyTransition := none, sealedAt := sealedAt
        authority := zeroAuthorityReceipt }
    let a1 : IndependentAuditorAttestation AttId AudId DId :=
      { attestationId := attId1, auditorId := aud1, auditorRole := .signedAttestation
        verifiedSealDigest := entry.sealDigest
        verifiedArchiveDigest := surface.claimedArchiveDigest
        verifiedEnvelopeDigest := surface.envelopeDigest
        clockDomain := targetClockDomain, signedAt := signedAt1 }
    let a2 : IndependentAuditorAttestation AttId AudId DId :=
      { attestationId := attId2, auditorId := aud2, auditorRole := .signedAttestation
        verifiedSealDigest := entry.sealDigest
        verifiedArchiveDigest := surface.claimedArchiveDigest
        verifiedEnvelopeDigest := surface.envelopeDigest
        clockDomain := targetClockDomain, signedAt := signedAt2 }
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
      { revocationId := spoofRevId, revokerRole := .modelProposal
        targetCertificateId := certId1
        targetCertificateDigest := cert1.claimedCertificateDigest
        revokedAt := revokedAt }
    let signedRev : CertificateRevocationEntry RevId CId DId :=
      { revocationId := signedRevId, revokerRole := .signedAttestation
        targetCertificateId := certId1
        targetCertificateDigest := cert1.claimedCertificateDigest
        revokedAt := revokedAt }
    let cleanPolicy : AuditRevocationPolicyBundle RevId CId AudId DId :=
      { policyId := policyId, policyClockDomain := targetClockDomain
        evaluationTime := evaluationTime, keyEpochs := [k1, k2], revocations := [spoofRev] }
    let revokedPolicy : AuditRevocationPolicyBundle RevId CId AudId DId :=
      { cleanPolicy with revocations := [signedRev] }
    let s0 : CrlSnapshotEntry SnapId RevId CId AudId DId :=
      { snapshotId := snapId0, crlSeqIndex := 0, prevSnapshotDigest := none
        snapshotDigest := crlDigestOf none 0 pub0 cleanPolicy
        publishedAt := pub0, policy := cleanPolicy }
    let s1 : CrlSnapshotEntry SnapId RevId CId AudId DId :=
      { snapshotId := snapId1, crlSeqIndex := 1, prevSnapshotDigest := some s0.snapshotDigest
        snapshotDigest := crlDigestOf (some s0.snapshotDigest) 1 pub1 cleanPolicy
        publishedAt := pub1, policy := cleanPolicy }
    let sRev0 : CrlSnapshotEntry SnapId RevId CId AudId DId :=
      { snapshotId := snapId0, crlSeqIndex := 0, prevSnapshotDigest := none
        snapshotDigest := crlDigestOf none 0 pub0 revokedPolicy
        publishedAt := pub0, policy := revokedPolicy }
    let sErased1 : CrlSnapshotEntry SnapId RevId CId AudId DId :=
      { snapshotId := snapId1, crlSeqIndex := 1, prevSnapshotDigest := some sRev0.snapshotDigest
        snapshotDigest := crlDigestOf (some sRev0.snapshotDigest) 1 pub1 cleanPolicy
        publishedAt := pub1, policy := cleanPolicy }
    let ia1 : CrlIssuerAttestation IssAttId IssId DId :=
      { attestationId := issAttId1, issuerId := iss1, issuerRole := .signedAttestation
        signedSnapshotDigest := s1.snapshotDigest, clockDomain := targetClockDomain
        signedAt := issSignedAt1 }
    let ia2 : CrlIssuerAttestation IssAttId IssId DId :=
      { attestationId := issAttId2, issuerId := iss2, issuerRole := .signedAttestation
        signedSnapshotDigest := s1.snapshotDigest, clockDomain := targetClockDomain
        signedAt := issSignedAt2 }
    let fpFresh : CrlFreshnessPolicy :=
      { targetClockDomain := targetClockDomain, verifierNow := verifierNow
        maxCrlAge := maxCrlAge, minCrlSeqIndex := 1, requiredIssuerQuorum := 2 }
    let fpStale : CrlFreshnessPolicy :=
      { fpFresh with verifierNow := pub1 + maxCrlAge + 1 }
    let fpRollback : CrlFreshnessPolicy :=
      { fpFresh with minCrlSeqIndex := 2 }
    let repOk := verifyAuditCertificateWithCrlChain sealDigestOf certDigestOf crlDigestOf
      fpFresh [s0, s1] [ia1, ia2] cert1
    let repStale := verifyAuditCertificateWithCrlChain sealDigestOf certDigestOf crlDigestOf
      fpStale [s0, s1] [ia1, ia2] cert1
    let repRollback := verifyAuditCertificateWithCrlChain sealDigestOf certDigestOf crlDigestOf
      fpRollback [s0, s1] [ia1, ia2] cert1
    let repUnrev := verifyAuditCertificateWithCrlChain sealDigestOf certDigestOf crlDigestOf
      fpFresh [sRev0, sErased1] [ia1, ia2] cert1
    let portOk := evaluateFederatedPortfolioWithCrlChain sealDigestOf certDigestOf crlDigestOf
      fpFresh [s0, s1] [ia1, ia2] [cert1, cert2]
    repOk.status = .validFreshUnrevoked ∧
    repOk.violations = [] ∧
    repOk.crlChainValid = true ∧
    repOk.issuerQuorumReached = true ∧
    repStale.status = .rejectedByCrlChainOrFreshness ∧
    CrlChainFreshnessViolation.crlSnapshotStale ∈ repStale.violations ∧
    repRollback.status = .rejectedByCrlChainOrFreshness ∧
    CrlChainFreshnessViolation.crlSequenceRollbackDetected ∈ repRollback.violations ∧
    repUnrev.status = .rejectedByCrlChainOrFreshness ∧
    CrlChainFreshnessViolation.invalidCrlSnapshotChain ∈ repUnrev.violations ∧
    portOk.status = .allCertificatesFreshValidUnrevoked ∧
    portOk.verifiedUnrevokedCount = 2 ∧
    portOk.revokedOrInvalidCount = 0 ∧
    NonAuthoritative repOk.authority ∧
    repOk.actionAuthorized = false ∧
    repOk.followUpAutoAuthorized = false ∧
    repOk.retroactiveHypothesisAuthenticated = false ∧
    repOk.runtimeExecuted = false ∧
    repOk.walMutated = false ∧
    NonAuthoritative portOk.authority ∧
    portOk.actionAuthorized = false ∧
    portOk.followUpAutoAuthorized = false ∧
    portOk.retroactiveHypothesisAuthenticated = false ∧
    portOk.runtimeExecuted = false ∧
    portOk.walMutated = false := by
  intro archive surface entry a1 a2 cert1 cert2 k1 k2 spoofRev signedRev
    cleanPolicy revokedPolicy s0 s1 sRev0 sErased1 ia1 ia2
    fpFresh fpStale fpRollback repOk repStale repRollback repUnrev portOk
  have hS90 := audit_certificate_crl_key_epoch_and_offline_revocation_soundness
    digestOf sealDigestOf certDigestOf basePacket renderZone2 baseWalSnapshot forkName
    envelopeDigest verdictStatus ticketDigest approvalTime expiresAt auditTime revocations0
    redemptions sealOf queryVerify mutsVerify nodes fuel claimsExhaustive costOf pairCountOf
    drillDownIdsVerify branches hypotheses redemption verificationTime
    hasUnresolvedPostConflict sealId sealedAt targetClockDomain attId1 attId2 aud1 aud2
    signedAt1 signedAt2 certId1 certId2 ws1 ws2 exportedAt forgedDigest
    policyId evaluationTime validFrom1 validUntil1 validFrom2 validUntil2
    spoofRevId signedRevId revokedAt
    hDistinctAud hDistinctWs hForgedNe hWin1 hWin2
  have hCert1Crl :
      (verifyAuditCertificateAgainstCrl sealDigestOf certDigestOf cleanPolicy cert1).status =
        .validUnrevoked := hS90.1
  have hPortCrl :
      (evaluateFederatedPortfolioAgainstCrl sealDigestOf certDigestOf
        targetClockDomain cleanPolicy [cert1, cert2]).status = .allCertificatesValidUnrevoked :=
    hS90.2.2.2.2.2.2.2.1
  have hPortVer2 :
      (evaluateFederatedPortfolioAgainstCrl sealDigestOf certDigestOf
        targetClockDomain cleanPolicy [cert1, cert2]).verifiedUnrevokedCount = 2 :=
    hS90.2.2.2.2.2.2.2.2.1
  have hPortRev0 :
      (evaluateFederatedPortfolioAgainstCrl sealDigestOf certDigestOf
        targetClockDomain cleanPolicy [cert1, cert2]).revokedOrInvalidCount = 0 :=
    hS90.2.2.2.2.2.2.2.2.2.1
  have hPub0Eval : pub0 ≤ evaluationTime := Nat.le_trans hPubOrder hPubEval
  have hNoEscClean : revocationPolicyHasAuthorityEscalation cleanPolicy = false := by
    simp [revocationPolicyHasAuthorityEscalation, keyEpochHasAuthorityEscalation,
      revocationEntryHasAuthorityEscalation, cleanPolicy, k1, k2, spoofRev]
  have hRevMono : revocationSetMonotone cleanPolicy cleanPolicy = true := by
    simp [revocationSetMonotone, revocationEntryIsTrusted, cleanPolicy, spoofRev,
      proposerRank, auditorQuorumTrustFloor]
  have hCompMono : compromisedAuditorsMonotone cleanPolicy cleanPolicy = true := by
    simp [compromisedAuditorsMonotone, cleanPolicy, k1, k2]
  have hChainValid : verifyCrlSnapshotChain crlDigestOf [s0, s1] = true := by
    simp [verifyCrlSnapshotChain, crlGenesisValid, verifyCrlSnapshotChainLinks,
      crlSnapshotLinkValid, crlSnapshotDigestValid, crlSnapshotHasAuthorityEscalation,
      hNoEscClean, hPub0Eval, hPubOrder, hPubEval, hRevMono, hCompMono, s0, s1, cleanPolicy]
  have hFpNoEsc : crlFreshnessPolicyHasAuthorityEscalation fpFresh = false := by
    simp [crlFreshnessPolicyHasAuthorityEscalation, fpFresh]
  have hIssNoEsc : ([ia1, ia2] : List _).any crlIssuerAttestationHasAuthorityEscalation = false := by
    simp [crlIssuerAttestationHasAuthorityEscalation, ia1, ia2]
  have hQuorum :
      crlIssuerQuorumReached s1 targetClockDomain 2 [ia1, ia2] = true := by
    have hV1 : crlIssuerAttestationValid s1 targetClockDomain ia1 = true := by
      simp [crlIssuerAttestationValid, crlIssuerAttestationHasAuthorityEscalation,
        proposerRank, auditorQuorumTrustFloor, ia1, s1, hIssTime1]
    have hV2 : crlIssuerAttestationValid s1 targetClockDomain ia2 = true := by
      simp [crlIssuerAttestationValid, crlIssuerAttestationHasAuthorityEscalation,
        proposerRank, auditorQuorumTrustFloor, ia2, s1, hIssTime2]
    simp [crlIssuerQuorumReached, distinctValidCrlIssuers, hV1, hV2, dedupIssuerIds,
      ia1, ia2, hDistinctIss]
  have hRepOk := valid_fresh_crl_chain_verifies_certificate sealDigestOf certDigestOf crlDigestOf
    fpFresh [s0, s1] s1 [ia1, ia2] cert1 rfl hChainValid hFpNoEsc hIssNoEsc rfl
    (Nat.le_refl 1) hNotFuture hFresh hQuorum hCert1Crl
  have hStaleIneq : ¬ (fpStale.verifierNow - s1.publishedAt ≤ fpStale.maxCrlAge) := by
    simp only [fpStale, fpFresh, s1]
    omega
  have hRepStale := stale_crl_snapshot_rejected sealDigestOf certDigestOf crlDigestOf
    fpStale [s0, s1] s1 [ia1, ia2] cert1 rfl hStaleIneq
  have hRollbackIneq : ¬ (fpRollback.minCrlSeqIndex ≤ s1.crlSeqIndex) := by
    simp [fpRollback, s1]
  have hRepRollback := crl_sequence_rollback_rejected sealDigestOf certDigestOf crlDigestOf
    fpRollback [s0, s1] s1 [ia1, ia2] cert1 rfl hRollbackIneq
  have hSignedTrusted : revocationEntryIsTrusted signedRev = true := by
    simp [revocationEntryIsTrusted, revocationEntryHasAuthorityEscalation,
      proposerRank, auditorQuorumTrustFloor, signedRev]
  have hErased : revocationEntryPreserved sErased1.policy.revocations signedRev = false := by
    simp [revocationEntryPreserved, revocationEntryIsTrusted, sErased1, cleanPolicy, spoofRev,
      proposerRank, auditorQuorumTrustFloor]
  have hRepUnrev := silent_unrevocation_breaks_crl_chain sealDigestOf certDigestOf crlDigestOf
    fpFresh sRev0 sErased1 signedRev [ia1, ia2] cert1 (by simp [sRev0, revokedPolicy])
    hSignedTrusted hErased
  have hPortOk := two_workspace_fresh_crl_chain_portfolio_succeeds
    sealDigestOf certDigestOf crlDigestOf fpFresh [s0, s1] s1 [ia1, ia2] cert1 cert2
    rfl hChainValid hFpNoEsc hIssNoEsc rfl (Nat.le_refl 1) hNotFuture hFresh hQuorum
    hPortCrl hPortVer2 hPortRev0
  exact ⟨hRepOk.1, hRepOk.2.1, hRepOk.2.2.1, hRepOk.2.2.2.1,
    hRepStale.1, hRepStale.2,
    hRepRollback.1, hRepRollback.2,
    hRepUnrev.2.1, hRepUnrev.2.2,
    hPortOk.1, hPortOk.2.2.1, hPortOk.2.2.2.1,
    hRepOk.2.2.2.2.2.1, hRepOk.2.2.2.2.2.2.1, hRepOk.2.2.2.2.2.2.2.1,
    hRepOk.2.2.2.2.2.2.2.2.1, hRepOk.2.2.2.2.2.2.2.2.2.1, hRepOk.2.2.2.2.2.2.2.2.2.2,
    hPortOk.2.2.2.2.1, hPortOk.2.2.2.2.2.1, hPortOk.2.2.2.2.2.2.1,
    hPortOk.2.2.2.2.2.2.2.1, hPortOk.2.2.2.2.2.2.2.2.1, hPortOk.2.2.2.2.2.2.2.2.2⟩

end SignedCrlSnapshotChainAndFreshnessMonotonicity
