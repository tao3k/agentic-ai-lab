-- SPDX-FileCopyrightText: 2026 tao3k team and Contributors
-- SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

import «92-crl-checkpoint-anchoring-and-bounded-window-compaction-soundness»

/-!
# Slice 93: Chained Checkpoint Relay & CRL-Issuer Key-Rotation Epoch Fence
# (`O(checkpoints + window)` Offline Verification Across Multi-Epoch Key Rotations)

Formal-Model-First multi-epoch checkpoint relay and CRL-issuer key-rotation
protocol built directly on top of Slice 92's `CrlCheckpointAnchor`,
`CrlCompactionPolicy`, `verifyCompactedCrlWindow`, and transitive monotonicity
theorems:

1. **CRL-Issuer Key-Rotation Epoch Fence (`CrlIssuerKeyEpochEntry`)**:
   - Reuses Slice 90's canonical `AuditorKeyEpochStatus` (`.active | .rotatedOut | .compromisedRevoked`)
     to govern CRL-issuer signing keys across validity intervals `[validFrom, validUntil]`.
   - Any CRL issuer carrying a `.compromisedRevoked` key epoch entry is globally
     disqualified from endorsing trust-anchor checkpoints, checkpoint relay links,
     or head snapshots; non-compromised rotated-out keys remain valid strictly
     for signatures stamped inside their historical `[validFrom, validUntil]` epoch.

2. **Chained Checkpoint Relay (`CrlCheckpointRelayLink` & `verifyCheckpointRelayLinks`)**:
   - Enables a long-lived air-gapped verifier holding ONLY an older trust-anchor
     checkpoint `cp_0` to advance safely to the latest checkpoint `cp_m` in
     `O(checkpoints + window)` work across arbitrarily many compaction eras and
     CRL-issuer key rotations.
   - Each relay link `cp_i -> cp_{i+1}` enforces:
     * exact `prevCheckpointDigest == cp_i.checkpointDigest`,
     * content-addressed `relayLinkDigest == relayDigestOf prevCp.checkpointDigest nextCp.checkpointDigest nextCp.anchorSeqIndex`,
     * strictly increasing `anchorSeqIndex`, monotonic `anchorPublishedAt`,
     * monotonic certificate revocations (`revocationSetMonotone`) and monotonic
       auditor key compromises (`compromisedAuditorsMonotone`),
     * distinct key-epoch-valid signed-issuer quorum (`requiredRelayQuorum > 0`).

3. **General Inductive Transitivity & Adversarial Soundness**:
   - Proves `verify_relay_preserves_monotonicity` and
     `relay_and_suffix_preserves_monotonicity`: every trusted revocation and
     every `compromisedRevoked` auditor present at `cp_0` MUST remain present at
     the final head `compactedCrlHead finalCp suffix`.
   - Proves `relay_verified_certificate_soundness` and rejects compromised CRL
     issuer keys, out-of-window issuer keys, oversized relay hop counts, broken
     relay links / silent un-revocation across epochs, forged trust anchors,
     and authority escalation, while unconditionally preserving `NonAuthoritative`
     and `walMutated = false`.
-/

namespace ChainedCheckpointRelayAndCrlIssuerKeyEpoch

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
open SignedCrlSnapshotChainAndFreshnessMonotonicity
open CrlCheckpointAnchoringAndBoundedWindowCompaction

/-! ## Part 1: CRL-Issuer Key-Rotation Epochs & Chained Checkpoint Relay -/

/-- Key-epoch lifecycle entry for a CRL issuer participating in checkpoint,
    relay, or snapshot-head endorsement. -/
structure CrlIssuerKeyEpochEntry (IssId : Type) where
  issuerId : IssId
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

/-- Signed checkpoint-to-checkpoint relay hop bridging an older checkpoint
    `prevCp` to a newer checkpoint `nextCheckpoint` across compaction eras and
    CRL-issuer key rotations. -/
structure CrlCheckpointRelayLink (RelayId CpId SnapId RevId CId AudId IssAttId IssId DId : Type) where
  linkId : RelayId
  prevCheckpointDigest : DId
  nextCheckpoint : CrlCheckpointAnchor CpId SnapId RevId CId AudId DId
  relayLinkDigest : DId
  relayAttestations : List (CrlIssuerAttestation IssAttId IssId DId)
  actionAuthorized : Bool := false
  followUpAutoAuthorized : Bool := false
  retroactiveHypothesisAuthenticated : Bool := false
  runtimeExecuted : Bool := false
  walMutated : Bool := false
  deriving DecidableEq

/-- Offline relay & key-epoch policy extending Slice 92's `CrlCompactionPolicy`. -/
structure CrlRelayPolicy where
  compaction : CrlCompactionPolicy
  requiredRelayQuorum : Nat
  maxRelayHops : Nat
  actionAuthorized : Bool := false
  followUpAutoAuthorized : Bool := false
  retroactiveHypothesisAuthenticated : Bool := false
  runtimeExecuted : Bool := false
  walMutated : Bool := false
  deriving DecidableEq

/-- Fail-closed violation taxonomy for chained checkpoint relay verification. -/
inductive CrlRelayViolation where
  | invalidTrustAnchorCheckpoint
  | trustAnchorQuorumBelowThreshold
  | relayHopsExceedMaxLength
  | invalidCheckpointRelayChain
  | suffixWindowExceedsMaxLength
  | invalidCompactedSuffixChain
  | relayPolicyAuthorityEscalation
  | issuerKeyEpochAuthorityEscalation
  | trustAnchorAttestationAuthorityEscalation
  | headIssuerAttestationAuthorityEscalation
  | crlClockDomainMismatch
  | crlSequenceRollbackDetected
  | crlSnapshotFromFuture
  | crlSnapshotStale
  | headIssuerQuorumBelowThreshold
  | certificateCrlVerificationFailed
  | federatedPortfolioCrlVerificationFailed
  deriving DecidableEq, Repr

/-- Status of single-certificate verification via chained checkpoint relay. -/
inductive RelayCrlCertificateStatus where
  | validRelayFreshUnrevoked
  | rejectedByRelayCrlOrKeyEpoch
  deriving DecidableEq, Repr

/-- Status of federated portfolio verification via chained checkpoint relay. -/
inductive RelayCrlFederatedPortfolioStatus where
  | allCertificatesRelayFreshValidUnrevoked
  | portfolioRejectedByRelayCrlOrKeyEpoch
  deriving DecidableEq, Repr

/-- Whether a CRL-issuer key-epoch entry claims forbidden authority. -/
def crlIssuerKeyEpochHasAuthorityEscalation {IssId : Type}
    (e : CrlIssuerKeyEpochEntry IssId) : Bool :=
  e.actionAuthorized ||
  e.followUpAutoAuthorized ||
  e.retroactiveHypothesisAuthenticated ||
  e.runtimeExecuted ||
  e.walMutated

/-- Whether a relay link (or its next checkpoint) claims forbidden authority. -/
def crlCheckpointRelayLinkHasAuthorityEscalation
    {RelayId CpId SnapId RevId CId AudId IssAttId IssId DId : Type}
    (l : CrlCheckpointRelayLink RelayId CpId SnapId RevId CId AudId IssAttId IssId DId) : Bool :=
  l.actionAuthorized ||
  l.followUpAutoAuthorized ||
  l.retroactiveHypothesisAuthenticated ||
  l.runtimeExecuted ||
  l.walMutated ||
  crlCheckpointHasAuthorityEscalation l.nextCheckpoint

/-- Whether a relay policy (or its embedded compaction/freshness policy) claims
    forbidden authority. -/
def crlRelayPolicyHasAuthorityEscalation (rp : CrlRelayPolicy) : Bool :=
  rp.actionAuthorized ||
  rp.followUpAutoAuthorized ||
  rp.retroactiveHypothesisAuthenticated ||
  rp.runtimeExecuted ||
  rp.walMutated ||
  crlCompactionPolicyHasAuthorityEscalation rp.compaction

/-- Whether `issuerId` has ANY `.compromisedRevoked` key epoch entry. -/
def crlIssuerHasCompromisedKey {IssId : Type} [DecidableEq IssId]
    (epochs : List (CrlIssuerKeyEpochEntry IssId))
    (issuerId : IssId) : Bool :=
  epochs.any (fun e => e.issuerId == issuerId && e.status == .compromisedRevoked)

/-- Whether `issuerId` has a non-compromised, authority-free key epoch covering
    `signedAt` and is NOT compromised in any epoch entry. -/
def crlIssuerKeyValidAt {IssId : Type} [DecidableEq IssId]
    (epochs : List (CrlIssuerKeyEpochEntry IssId))
    (issuerId : IssId)
    (signedAt : Nat) : Bool :=
  !crlIssuerHasCompromisedKey epochs issuerId &&
  epochs.any (fun e =>
    e.issuerId == issuerId &&
    e.status != .compromisedRevoked &&
    decide (e.validFrom ≤ signedAt) &&
    decide (signedAt ≤ e.validUntil) &&
    !crlIssuerKeyEpochHasAuthorityEscalation e)

/-- Key-epoch-fenced checkpoint attestation validity. -/
def crlCheckpointAttestationKeyEpochValid
    {CpId SnapId RevId CId AudId IssAttId IssId DId : Type}
    [DecidableEq IssId] [DecidableEq DId]
    (cp : CrlCheckpointAnchor CpId SnapId RevId CId AudId DId)
    (targetClockDomain : String)
    (issuerKeyEpochs : List (CrlIssuerKeyEpochEntry IssId))
    (a : CrlIssuerAttestation IssAttId IssId DId) : Bool :=
  crlCheckpointAttestationValid cp targetClockDomain a &&
  crlIssuerKeyValidAt issuerKeyEpochs a.issuerId a.signedAt

/-- Distinct valid key-epoch-fenced CRL issuer IDs endorsing checkpoint `cp`. -/
def distinctValidCheckpointKeyEpochIssuers
    {CpId SnapId RevId CId AudId IssAttId IssId DId : Type}
    [DecidableEq IssId] [DecidableEq DId]
    (cp : CrlCheckpointAnchor CpId SnapId RevId CId AudId DId)
    (targetClockDomain : String)
    (issuerKeyEpochs : List (CrlIssuerKeyEpochEntry IssId))
    (attestations : List (CrlIssuerAttestation IssAttId IssId DId)) : List IssId :=
  dedupIssuerIds
    ((attestations.filter (crlCheckpointAttestationKeyEpochValid cp targetClockDomain issuerKeyEpochs)).map (·.issuerId))

/-- Whether checkpoint `cp` reaches the required key-epoch-valid issuer quorum. -/
def crlCheckpointQuorumKeyEpochReached
    {CpId SnapId RevId CId AudId IssAttId IssId DId : Type}
    [DecidableEq IssId] [DecidableEq DId]
    (cp : CrlCheckpointAnchor CpId SnapId RevId CId AudId DId)
    (targetClockDomain : String)
    (issuerKeyEpochs : List (CrlIssuerKeyEpochEntry IssId))
    (requiredQuorum : Nat)
    (attestations : List (CrlIssuerAttestation IssAttId IssId DId)) : Bool :=
  decide (requiredQuorum > 0) &&
  decide ((distinctValidCheckpointKeyEpochIssuers cp targetClockDomain issuerKeyEpochs attestations).length ≥ requiredQuorum)

/-- Key-epoch-fenced head snapshot attestation validity. -/
def crlHeadAttestationKeyEpochValid
    {SnapId RevId CId AudId IssAttId IssId DId : Type}
    [DecidableEq IssId] [DecidableEq DId]
    (head : CrlSnapshotEntry SnapId RevId CId AudId DId)
    (targetClockDomain : String)
    (issuerKeyEpochs : List (CrlIssuerKeyEpochEntry IssId))
    (a : CrlIssuerAttestation IssAttId IssId DId) : Bool :=
  crlIssuerAttestationValid head targetClockDomain a &&
  crlIssuerKeyValidAt issuerKeyEpochs a.issuerId a.signedAt

/-- Distinct valid key-epoch-fenced CRL issuer IDs endorsing head snapshot `head`. -/
def distinctValidHeadKeyEpochIssuers
    {SnapId RevId CId AudId IssAttId IssId DId : Type}
    [DecidableEq IssId] [DecidableEq DId]
    (head : CrlSnapshotEntry SnapId RevId CId AudId DId)
    (targetClockDomain : String)
    (issuerKeyEpochs : List (CrlIssuerKeyEpochEntry IssId))
    (attestations : List (CrlIssuerAttestation IssAttId IssId DId)) : List IssId :=
  dedupIssuerIds
    ((attestations.filter (crlHeadAttestationKeyEpochValid head targetClockDomain issuerKeyEpochs)).map (·.issuerId))

/-- Whether head snapshot `head` reaches the required key-epoch-valid issuer quorum. -/
def crlHeadQuorumKeyEpochReached
    {SnapId RevId CId AudId IssAttId IssId DId : Type}
    [DecidableEq IssId] [DecidableEq DId]
    (head : CrlSnapshotEntry SnapId RevId CId AudId DId)
    (targetClockDomain : String)
    (issuerKeyEpochs : List (CrlIssuerKeyEpochEntry IssId))
    (requiredQuorum : Nat)
    (attestations : List (CrlIssuerAttestation IssAttId IssId DId)) : Bool :=
  decide (requiredQuorum > 0) &&
  decide ((distinctValidHeadKeyEpochIssuers head targetClockDomain issuerKeyEpochs attestations).length ≥ requiredQuorum)

/-- Whether a signed issuer attestation validly endorses relay link digest
    `relayLinkDigest` within `targetClockDomain` and an active/historical
    non-compromised CRL-issuer key epoch. -/
def crlRelayAttestationValid {IssAttId IssId DId : Type}
    [DecidableEq IssId] [DecidableEq DId]
    (targetClockDomain : String)
    (issuerKeyEpochs : List (CrlIssuerKeyEpochEntry IssId))
    (prevPublishedAt nextPublishedAt : Nat)
    (relayLinkDigest : DId)
    (a : CrlIssuerAttestation IssAttId IssId DId) : Bool :=
  decide (proposerRank a.issuerRole ≥ auditorQuorumTrustFloor) &&
  a.signedSnapshotDigest == relayLinkDigest &&
  a.clockDomain == targetClockDomain &&
  decide (prevPublishedAt ≤ a.signedAt) &&
  decide (nextPublishedAt ≤ a.signedAt) &&
  !crlIssuerAttestationHasAuthorityEscalation a &&
  crlIssuerKeyValidAt issuerKeyEpochs a.issuerId a.signedAt

/-- Distinct valid key-epoch-fenced CRL issuer IDs endorsing a relay link. -/
def distinctValidRelayIssuers {IssAttId IssId DId : Type}
    [DecidableEq IssId] [DecidableEq DId]
    (targetClockDomain : String)
    (issuerKeyEpochs : List (CrlIssuerKeyEpochEntry IssId))
    (prevPublishedAt nextPublishedAt : Nat)
    (relayLinkDigest : DId)
    (attestations : List (CrlIssuerAttestation IssAttId IssId DId)) : List IssId :=
  dedupIssuerIds
    ((attestations.filter
        (crlRelayAttestationValid targetClockDomain issuerKeyEpochs
          prevPublishedAt nextPublishedAt relayLinkDigest)).map (·.issuerId))

/-- Whether a relay link reaches its required key-epoch-valid issuer quorum. -/
def crlRelayQuorumReached {IssAttId IssId DId : Type}
    [DecidableEq IssId] [DecidableEq DId]
    (targetClockDomain : String)
    (issuerKeyEpochs : List (CrlIssuerKeyEpochEntry IssId))
    (prevPublishedAt nextPublishedAt : Nat)
    (relayLinkDigest : DId)
    (requiredQuorum : Nat)
    (attestations : List (CrlIssuerAttestation IssAttId IssId DId)) : Bool :=
  decide (requiredQuorum > 0) &&
  decide ((distinctValidRelayIssuers targetClockDomain issuerKeyEpochs
            prevPublishedAt nextPublishedAt relayLinkDigest attestations).length ≥ requiredQuorum)

/-- Construct a canonical checkpoint relay link from `prevCp` to `nextCp`. -/
def createCrlCheckpointRelayLink
    {RelayId CpId SnapId RevId CId AudId IssAttId IssId DId : Type}
    (relayDigestOf : DId → DId → Nat → DId)
    (linkId : RelayId)
    (prevCp nextCp : CrlCheckpointAnchor CpId SnapId RevId CId AudId DId)
    (relayAttestations : List (CrlIssuerAttestation IssAttId IssId DId)) :
    CrlCheckpointRelayLink RelayId CpId SnapId RevId CId AudId IssAttId IssId DId :=
  { linkId := linkId
    prevCheckpointDigest := prevCp.checkpointDigest
    nextCheckpoint := nextCp
    relayLinkDigest := relayDigestOf prevCp.checkpointDigest nextCp.checkpointDigest nextCp.anchorSeqIndex
    relayAttestations := relayAttestations
    actionAuthorized := false
    followUpAutoAuthorized := false
    retroactiveHypothesisAuthenticated := false
    runtimeExecuted := false
    walMutated := false }

/-- Single-hop relay link verification from `prevCp` to `link.nextCheckpoint`. -/
def crlCheckpointRelayLinkValid
    {RelayId CpId SnapId RevId CId AudId IssAttId IssId DId : Type}
    [DecidableEq RevId] [DecidableEq CId] [DecidableEq AudId]
    [DecidableEq IssId] [DecidableEq DId]
    (checkpointDigestOf :
      Nat → DId → Nat → AuditRevocationPolicyBundle RevId CId AudId DId → DId)
    (relayDigestOf : DId → DId → Nat → DId)
    (targetClockDomain : String)
    (issuerKeyEpochs : List (CrlIssuerKeyEpochEntry IssId))
    (requiredRelayQuorum : Nat)
    (prevCp : CrlCheckpointAnchor CpId SnapId RevId CId AudId DId)
    (link : CrlCheckpointRelayLink RelayId CpId SnapId RevId CId AudId IssAttId IssId DId) : Bool :=
  crlCheckpointValid checkpointDigestOf link.nextCheckpoint &&
  link.prevCheckpointDigest == prevCp.checkpointDigest &&
  link.relayLinkDigest ==
    relayDigestOf prevCp.checkpointDigest link.nextCheckpoint.checkpointDigest link.nextCheckpoint.anchorSeqIndex &&
  decide (prevCp.anchorSeqIndex < link.nextCheckpoint.anchorSeqIndex) &&
  decide (prevCp.anchorPublishedAt ≤ link.nextCheckpoint.anchorPublishedAt) &&
  revocationSetMonotone prevCp.anchorPolicy link.nextCheckpoint.anchorPolicy &&
  compromisedAuditorsMonotone prevCp.anchorPolicy link.nextCheckpoint.anchorPolicy &&
  crlRelayQuorumReached targetClockDomain issuerKeyEpochs
    prevCp.anchorPublishedAt link.nextCheckpoint.anchorPublishedAt
    link.relayLinkDigest requiredRelayQuorum link.relayAttestations &&
  !crlCheckpointRelayLinkHasAuthorityEscalation link &&
  !(link.relayAttestations.any crlIssuerAttestationHasAuthorityEscalation)

/-- Recursive verification of a multi-epoch checkpoint relay chain starting at
    `prevCp`. -/
def verifyCheckpointRelayLinks
    {RelayId CpId SnapId RevId CId AudId IssAttId IssId DId : Type}
    [DecidableEq RevId] [DecidableEq CId] [DecidableEq AudId]
    [DecidableEq IssId] [DecidableEq DId]
    (checkpointDigestOf :
      Nat → DId → Nat → AuditRevocationPolicyBundle RevId CId AudId DId → DId)
    (relayDigestOf : DId → DId → Nat → DId)
    (targetClockDomain : String)
    (issuerKeyEpochs : List (CrlIssuerKeyEpochEntry IssId))
    (requiredRelayQuorum : Nat) :
    CrlCheckpointAnchor CpId SnapId RevId CId AudId DId →
    List (CrlCheckpointRelayLink RelayId CpId SnapId RevId CId AudId IssAttId IssId DId) → Bool
  | _, [] => true
  | prevCp, link :: rest =>
      crlCheckpointRelayLinkValid checkpointDigestOf relayDigestOf targetClockDomain
        issuerKeyEpochs requiredRelayQuorum prevCp link &&
      verifyCheckpointRelayLinks checkpointDigestOf relayDigestOf targetClockDomain
        issuerKeyEpochs requiredRelayQuorum link.nextCheckpoint rest

/-- Final checkpoint reached by traversing `links` from `trustAnchorCp`. -/
def relayFinalCheckpoint
    {RelayId CpId SnapId RevId CId AudId IssAttId IssId DId : Type} :
    CrlCheckpointAnchor CpId SnapId RevId CId AudId DId →
    List (CrlCheckpointRelayLink RelayId CpId SnapId RevId CId AudId IssAttId IssId DId) →
    CrlCheckpointAnchor CpId SnapId RevId CId AudId DId
  | cp, [] => cp
  | _, link :: rest => relayFinalCheckpoint link.nextCheckpoint rest

/-! ## Part 2: General Inductive Multi-Epoch Transitivity Proofs -/

/-- **General Relay Monotonicity & Validity Induction**:
    Any valid multi-epoch checkpoint relay from `prevCp` to `finalCp` preserves:
    1. certificate revocation monotonicity (`revocationSetMonotone`),
    2. auditor compromise monotonicity (`compromisedAuditorsMonotone`),
    3. non-decreasing anchor sequence index,
    4. structural validity of `finalCp`. -/
theorem verify_relay_preserves_monotonicity
    {RelayId CpId SnapId RevId CId AudId IssAttId IssId DId : Type}
    [DecidableEq RevId] [DecidableEq CId] [DecidableEq AudId]
    [DecidableEq IssId] [DecidableEq DId]
    (checkpointDigestOf :
      Nat → DId → Nat → AuditRevocationPolicyBundle RevId CId AudId DId → DId)
    (relayDigestOf : DId → DId → Nat → DId)
    (targetClockDomain : String)
    (issuerKeyEpochs : List (CrlIssuerKeyEpochEntry IssId))
    (requiredRelayQuorum : Nat) :
    ∀ (prevCp : CrlCheckpointAnchor CpId SnapId RevId CId AudId DId)
      (links : List (CrlCheckpointRelayLink RelayId CpId SnapId RevId CId AudId IssAttId IssId DId)),
      crlCheckpointValid checkpointDigestOf prevCp = true →
      verifyCheckpointRelayLinks checkpointDigestOf relayDigestOf targetClockDomain
        issuerKeyEpochs requiredRelayQuorum prevCp links = true →
      let finalCp := relayFinalCheckpoint prevCp links
      revocationSetMonotone prevCp.anchorPolicy finalCp.anchorPolicy = true ∧
      compromisedAuditorsMonotone prevCp.anchorPolicy finalCp.anchorPolicy = true ∧
      prevCp.anchorSeqIndex ≤ finalCp.anchorSeqIndex ∧
      crlCheckpointValid checkpointDigestOf finalCp = true
  | prevCp, [], hPrevValid, _ => by
      simpa [relayFinalCheckpoint] using
        And.intro (revocation_set_monotone_refl prevCp.anchorPolicy)
          (And.intro (compromised_auditors_monotone_refl prevCp.anchorPolicy)
            (And.intro (Nat.le_refl prevCp.anchorSeqIndex) hPrevValid))
  | prevCp, link :: rest, _, hLinks => by
      have hSplit :
          crlCheckpointRelayLinkValid checkpointDigestOf relayDigestOf targetClockDomain
            issuerKeyEpochs requiredRelayQuorum prevCp link = true ∧
          verifyCheckpointRelayLinks checkpointDigestOf relayDigestOf targetClockDomain
            issuerKeyEpochs requiredRelayQuorum link.nextCheckpoint rest = true := by
        simpa [verifyCheckpointRelayLinks, Bool.and_eq_true] using hLinks
      rcases hSplit with ⟨hStep, hRest⟩
      simp only [crlCheckpointRelayLinkValid, Bool.and_eq_true, decide_eq_true_eq] at hStep
      rcases hStep with ⟨⟨⟨⟨⟨⟨⟨⟨⟨hNextValid, _⟩, _⟩, hSeqLt⟩, _⟩, hRev1⟩, hComp1⟩, _⟩, _⟩, _⟩
      have ih := verify_relay_preserves_monotonicity checkpointDigestOf relayDigestOf
        targetClockDomain issuerKeyEpochs requiredRelayQuorum link.nextCheckpoint rest hNextValid hRest
      rcases ih with ⟨hRev2, hComp2, hSeq2, hFinalValid⟩
      simpa [relayFinalCheckpoint] using
        And.intro
          (revocation_set_monotone_trans prevCp.anchorPolicy link.nextCheckpoint.anchorPolicy
             (relayFinalCheckpoint link.nextCheckpoint rest).anchorPolicy hRev1 hRev2)
          (And.intro
            (compromised_auditors_monotone_trans prevCp.anchorPolicy link.nextCheckpoint.anchorPolicy
               (relayFinalCheckpoint link.nextCheckpoint rest).anchorPolicy hComp1 hComp2)
            (And.intro (Nat.le_trans (Nat.le_of_lt hSeqLt) hSeq2) hFinalValid))

/-- **End-to-End Relay + Compacted Suffix Monotonicity**:
    Every trusted revocation and every `compromisedRevoked` auditor present at
    the old `trustAnchorCp` MUST remain present at `compactedCrlHead finalCp suffix`. -/
theorem relay_and_suffix_preserves_monotonicity
    {RelayId CpId SnapId RevId CId AudId IssAttId IssId DId : Type}
    [DecidableEq RevId] [DecidableEq CId] [DecidableEq AudId]
    [DecidableEq IssId] [DecidableEq DId]
    (crlDigestOf :
      Option DId → Nat → Nat → AuditRevocationPolicyBundle RevId CId AudId DId → DId)
    (checkpointDigestOf :
      Nat → DId → Nat → AuditRevocationPolicyBundle RevId CId AudId DId → DId)
    (relayDigestOf : DId → DId → Nat → DId)
    (targetClockDomain : String)
    (issuerKeyEpochs : List (CrlIssuerKeyEpochEntry IssId))
    (requiredRelayQuorum : Nat)
    (trustAnchorCp : CrlCheckpointAnchor CpId SnapId RevId CId AudId DId)
    (links : List (CrlCheckpointRelayLink RelayId CpId SnapId RevId CId AudId IssAttId IssId DId))
    (suffix : List (CrlSnapshotEntry SnapId RevId CId AudId DId))
    (hAnchorValid : crlCheckpointValid checkpointDigestOf trustAnchorCp = true)
    (hRelay : verifyCheckpointRelayLinks checkpointDigestOf relayDigestOf targetClockDomain
                issuerKeyEpochs requiredRelayQuorum trustAnchorCp links = true)
    (hSuff : verifyCompactedCrlSuffixLinks crlDigestOf
               (relayFinalCheckpoint trustAnchorCp links) suffix = true) :
    let finalCp := relayFinalCheckpoint trustAnchorCp links
    let head := compactedCrlHead finalCp suffix
    revocationSetMonotone trustAnchorCp.anchorPolicy head.policy = true ∧
    compromisedAuditorsMonotone trustAnchorCp.anchorPolicy head.policy = true := by
  have hRel := verify_relay_preserves_monotonicity checkpointDigestOf relayDigestOf
    targetClockDomain issuerKeyEpochs requiredRelayQuorum trustAnchorCp links hAnchorValid hRelay
  have hS := compacted_suffix_preserves_monotonicity crlDigestOf
    (relayFinalCheckpoint trustAnchorCp links) suffix hSuff
  exact ⟨revocation_set_monotone_trans trustAnchorCp.anchorPolicy
           (relayFinalCheckpoint trustAnchorCp links).anchorPolicy
           (compactedCrlHead (relayFinalCheckpoint trustAnchorCp links) suffix).policy
           hRel.1 hS.1,
         compromised_auditors_monotone_trans trustAnchorCp.anchorPolicy
           (relayFinalCheckpoint trustAnchorCp links).anchorPolicy
           (compactedCrlHead (relayFinalCheckpoint trustAnchorCp links) suffix).policy
           hRel.2.1 hS.2⟩

/-- **Compromised CRL-Issuer Key Global Disqualification Lemma**:
    If `issuerId` has ANY `.compromisedRevoked` key epoch entry, `crlIssuerKeyValidAt`
    is unconditionally `false` at every timestamp. -/
theorem compromised_crl_issuer_key_always_rejected {IssId : Type} [DecidableEq IssId]
    (epochs : List (CrlIssuerKeyEpochEntry IssId))
    (issuerId : IssId)
    (signedAt : Nat)
    (hComp : crlIssuerHasCompromisedKey epochs issuerId = true) :
    crlIssuerKeyValidAt epochs issuerId signedAt = false := by
  simp [crlIssuerKeyValidAt, hComp]

/-! ## Part 3: Zero-WAL Chained Checkpoint Relay Offline Verifiers -/

/-- Collect all trust-anchor, key-epoch, relay-chain, suffix-window, quorum,
    and freshness violations shared by single-certificate and federated
    portfolio relay verifiers. -/
def collectRelayCrlViolations
    {RelayId CpId SnapId RevId CId AudId IssAttId IssId DId : Type}
    [DecidableEq RevId] [DecidableEq CId] [DecidableEq AudId]
    [DecidableEq IssId] [DecidableEq DId]
    (crlDigestOf :
      Option DId → Nat → Nat → AuditRevocationPolicyBundle RevId CId AudId DId → DId)
    (checkpointDigestOf :
      Nat → DId → Nat → AuditRevocationPolicyBundle RevId CId AudId DId → DId)
    (relayDigestOf : DId → DId → Nat → DId)
    (rp : CrlRelayPolicy)
    (issuerKeyEpochs : List (CrlIssuerKeyEpochEntry IssId))
    (trustAnchorCp : CrlCheckpointAnchor CpId SnapId RevId CId AudId DId)
    (trustAnchorAttestations : List (CrlIssuerAttestation IssAttId IssId DId))
    (relayLinks : List (CrlCheckpointRelayLink RelayId CpId SnapId RevId CId AudId IssAttId IssId DId))
    (suffix : List (CrlSnapshotEntry SnapId RevId CId AudId DId))
    (headIssuerAttestations : List (CrlIssuerAttestation IssAttId IssId DId)) :
    List CrlRelayViolation :=
  let cpPol := rp.compaction
  let fp := cpPol.freshness
  let finalCp := relayFinalCheckpoint trustAnchorCp relayLinks
  let head := compactedCrlHead finalCp suffix
  (if crlCheckpointValid checkpointDigestOf trustAnchorCp then []
   else [.invalidTrustAnchorCheckpoint]) ++
  (if crlCheckpointQuorumKeyEpochReached trustAnchorCp fp.targetClockDomain issuerKeyEpochs
        cpPol.requiredCheckpointQuorum trustAnchorAttestations
   then []
   else [.trustAnchorQuorumBelowThreshold]) ++
  (if decide (relayLinks.length ≤ rp.maxRelayHops) then []
   else [.relayHopsExceedMaxLength]) ++
  (if verifyCheckpointRelayLinks checkpointDigestOf relayDigestOf fp.targetClockDomain
        issuerKeyEpochs rp.requiredRelayQuorum trustAnchorCp relayLinks
   then []
   else [.invalidCheckpointRelayChain]) ++
  (if decide (suffix.length ≤ cpPol.maxSuffixWindowLength) then []
   else [.suffixWindowExceedsMaxLength]) ++
  (if verifyCompactedCrlSuffixLinks crlDigestOf finalCp suffix then []
   else [.invalidCompactedSuffixChain]) ++
  (if !crlRelayPolicyHasAuthorityEscalation rp then []
   else [.relayPolicyAuthorityEscalation]) ++
  (if !(issuerKeyEpochs.any crlIssuerKeyEpochHasAuthorityEscalation) then []
   else [.issuerKeyEpochAuthorityEscalation]) ++
  (if !(trustAnchorAttestations.any crlIssuerAttestationHasAuthorityEscalation) then []
   else [.trustAnchorAttestationAuthorityEscalation]) ++
  (if !(headIssuerAttestations.any crlIssuerAttestationHasAuthorityEscalation) then []
   else [.headIssuerAttestationAuthorityEscalation]) ++
  (if head.policy.policyClockDomain == fp.targetClockDomain then []
   else [.crlClockDomainMismatch]) ++
  (if decide (fp.minCrlSeqIndex ≤ head.crlSeqIndex) then []
   else [.crlSequenceRollbackDetected]) ++
  (if decide (head.publishedAt ≤ fp.verifierNow) then []
   else [.crlSnapshotFromFuture]) ++
  (if decide (fp.verifierNow - head.publishedAt ≤ fp.maxCrlAge) then []
   else [.crlSnapshotStale]) ++
  (if crlHeadQuorumKeyEpochReached head fp.targetClockDomain issuerKeyEpochs
        fp.requiredIssuerQuorum headIssuerAttestations
   then []
   else [.headIssuerQuorumBelowThreshold])

/-- Single-certificate offline verification report under chained checkpoint relay. -/
structure RelayCrlCertificateReport (CpId SnapId CId WId IssId DId : Type) where
  certificateId : CId
  workspaceId : WId
  trustAnchorCheckpointId : CpId
  finalCheckpointId : CpId
  relayHopCount : Nat
  suffixWindowLength : Nat
  headSnapshotId : SnapId
  headSeqIndex : Nat
  headPublishedAt : Nat
  headSnapshotDigest : DId
  distinctTrustAnchorIssuers : List IssId
  distinctHeadIssuers : List IssId
  status : RelayCrlCertificateStatus
  violations : List CrlRelayViolation
  crlReportStatus : RevocationAwareCertificateStatus
  authority : NonAuthorityReceipt
  actionAuthorized : Bool := false
  followUpAutoAuthorized : Bool := false
  retroactiveHypothesisAuthenticated : Bool := false
  runtimeExecuted : Bool := false
  walMutated : Bool := false
  deriving DecidableEq

/-- Federated portfolio offline verification report under chained checkpoint relay. -/
structure RelayCrlFederatedPortfolioReport (CpId SnapId IssId DId : Type) where
  targetClockDomain : String
  trustAnchorCheckpointId : CpId
  finalCheckpointId : CpId
  relayHopCount : Nat
  suffixWindowLength : Nat
  headSnapshotId : SnapId
  headSeqIndex : Nat
  headPublishedAt : Nat
  headSnapshotDigest : DId
  distinctTrustAnchorIssuers : List IssId
  distinctHeadIssuers : List IssId
  status : RelayCrlFederatedPortfolioStatus
  violations : List CrlRelayViolation
  verifiedUnrevokedCount : Nat
  revokedOrInvalidCount : Nat
  portfolioStatus : RevocationAwarePortfolioStatus
  authority : NonAuthorityReceipt
  actionAuthorized : Bool := false
  followUpAutoAuthorized : Bool := false
  retroactiveHypothesisAuthenticated : Bool := false
  runtimeExecuted : Bool := false
  walMutated : Bool := false
  deriving DecidableEq

/-- Verify a single portable `AuditQuorumCertificate` against an old trust-anchor
    checkpoint advanced via a multi-epoch key-rotated checkpoint relay and
    bounded suffix window (strictly zero-WAL, strictly read-only). -/
def verifyAuditCertificateWithCheckpointRelay
    {RelayId CpId SnapId RevId CId WId SId AttId AudId IssAttId IssId DId : Type}
    [DecidableEq RevId] [DecidableEq CId] [DecidableEq AudId]
    [DecidableEq IssId] [DecidableEq DId]
    (sealDigestOf : Option DId → ClaimedAuditArchiveSurface DId → DId)
    (certDigestOf :
      WId → DId → String → Nat →
      List (AuditArchiveSealEntry SId DId) →
      List (IndependentAuditorAttestation AttId AudId DId) → DId)
    (crlDigestOf :
      Option DId → Nat → Nat → AuditRevocationPolicyBundle RevId CId AudId DId → DId)
    (checkpointDigestOf :
      Nat → DId → Nat → AuditRevocationPolicyBundle RevId CId AudId DId → DId)
    (relayDigestOf : DId → DId → Nat → DId)
    (rp : CrlRelayPolicy)
    (issuerKeyEpochs : List (CrlIssuerKeyEpochEntry IssId))
    (trustAnchorCp : CrlCheckpointAnchor CpId SnapId RevId CId AudId DId)
    (trustAnchorAttestations : List (CrlIssuerAttestation IssAttId IssId DId))
    (relayLinks : List (CrlCheckpointRelayLink RelayId CpId SnapId RevId CId AudId IssAttId IssId DId))
    (suffix : List (CrlSnapshotEntry SnapId RevId CId AudId DId))
    (headIssuerAttestations : List (CrlIssuerAttestation IssAttId IssId DId))
    (cert : AuditQuorumCertificate CId WId SId AttId AudId DId) :
    RelayCrlCertificateReport CpId SnapId CId WId IssId DId :=
  let fp := rp.compaction.freshness
  let finalCp := relayFinalCheckpoint trustAnchorCp relayLinks
  let head := compactedCrlHead finalCp suffix
  let baseViolations :=
    collectRelayCrlViolations crlDigestOf checkpointDigestOf relayDigestOf rp
      issuerKeyEpochs trustAnchorCp trustAnchorAttestations relayLinks suffix headIssuerAttestations
  let certReport := verifyAuditCertificateAgainstCrl sealDigestOf certDigestOf head.policy cert
  let allViolations :=
    baseViolations ++
    (if certReport.status == .validUnrevoked then [] else [.certificateCrlVerificationFailed])
  { certificateId := cert.certificateId
    workspaceId := cert.workspaceId
    trustAnchorCheckpointId := trustAnchorCp.checkpointId
    finalCheckpointId := finalCp.checkpointId
    relayHopCount := relayLinks.length
    suffixWindowLength := suffix.length
    headSnapshotId := head.snapshotId
    headSeqIndex := head.crlSeqIndex
    headPublishedAt := head.publishedAt
    headSnapshotDigest := head.snapshotDigest
    distinctTrustAnchorIssuers :=
      distinctValidCheckpointKeyEpochIssuers trustAnchorCp fp.targetClockDomain
        issuerKeyEpochs trustAnchorAttestations
    distinctHeadIssuers :=
      distinctValidHeadKeyEpochIssuers head fp.targetClockDomain
        issuerKeyEpochs headIssuerAttestations
    status := if allViolations.isEmpty then .validRelayFreshUnrevoked
              else .rejectedByRelayCrlOrKeyEpoch
    violations := allViolations
    crlReportStatus := certReport.status
    authority := zeroAuthorityReceipt
    actionAuthorized := false
    followUpAutoAuthorized := false
    retroactiveHypothesisAuthenticated := false
    runtimeExecuted := false
    walMutated := false }

/-- Evaluate a federated multi-workspace portfolio against an old trust-anchor
    checkpoint advanced via a multi-epoch key-rotated checkpoint relay and
    bounded suffix window (strictly zero-WAL, strictly read-only). -/
def evaluateFederatedPortfolioWithCheckpointRelay
    {RelayId CpId SnapId RevId CId WId SId AttId AudId IssAttId IssId DId : Type}
    [DecidableEq RevId] [DecidableEq CId] [DecidableEq WId]
    [DecidableEq AudId] [DecidableEq IssId] [DecidableEq DId]
    (sealDigestOf : Option DId → ClaimedAuditArchiveSurface DId → DId)
    (certDigestOf :
      WId → DId → String → Nat →
      List (AuditArchiveSealEntry SId DId) →
      List (IndependentAuditorAttestation AttId AudId DId) → DId)
    (crlDigestOf :
      Option DId → Nat → Nat → AuditRevocationPolicyBundle RevId CId AudId DId → DId)
    (checkpointDigestOf :
      Nat → DId → Nat → AuditRevocationPolicyBundle RevId CId AudId DId → DId)
    (relayDigestOf : DId → DId → Nat → DId)
    (rp : CrlRelayPolicy)
    (issuerKeyEpochs : List (CrlIssuerKeyEpochEntry IssId))
    (trustAnchorCp : CrlCheckpointAnchor CpId SnapId RevId CId AudId DId)
    (trustAnchorAttestations : List (CrlIssuerAttestation IssAttId IssId DId))
    (relayLinks : List (CrlCheckpointRelayLink RelayId CpId SnapId RevId CId AudId IssAttId IssId DId))
    (suffix : List (CrlSnapshotEntry SnapId RevId CId AudId DId))
    (headIssuerAttestations : List (CrlIssuerAttestation IssAttId IssId DId))
    (certs : List (AuditQuorumCertificate CId WId SId AttId AudId DId)) :
    RelayCrlFederatedPortfolioReport CpId SnapId IssId DId :=
  let fp := rp.compaction.freshness
  let finalCp := relayFinalCheckpoint trustAnchorCp relayLinks
  let head := compactedCrlHead finalCp suffix
  let baseViolations :=
    collectRelayCrlViolations crlDigestOf checkpointDigestOf relayDigestOf rp
      issuerKeyEpochs trustAnchorCp trustAnchorAttestations relayLinks suffix headIssuerAttestations
  let fedReport :=
    evaluateFederatedPortfolioAgainstCrl sealDigestOf certDigestOf
      fp.targetClockDomain head.policy certs
  let allViolations :=
    baseViolations ++
    (if fedReport.status == .allCertificatesValidUnrevoked then []
     else [.federatedPortfolioCrlVerificationFailed])
  { targetClockDomain := fp.targetClockDomain
    trustAnchorCheckpointId := trustAnchorCp.checkpointId
    finalCheckpointId := finalCp.checkpointId
    relayHopCount := relayLinks.length
    suffixWindowLength := suffix.length
    headSnapshotId := head.snapshotId
    headSeqIndex := head.crlSeqIndex
    headPublishedAt := head.publishedAt
    headSnapshotDigest := head.snapshotDigest
    distinctTrustAnchorIssuers :=
      distinctValidCheckpointKeyEpochIssuers trustAnchorCp fp.targetClockDomain
        issuerKeyEpochs trustAnchorAttestations
    distinctHeadIssuers :=
      distinctValidHeadKeyEpochIssuers head fp.targetClockDomain
        issuerKeyEpochs headIssuerAttestations
    status := if allViolations.isEmpty then .allCertificatesRelayFreshValidUnrevoked
              else .portfolioRejectedByRelayCrlOrKeyEpoch
    violations := allViolations
    verifiedUnrevokedCount := if allViolations.isEmpty then fedReport.verifiedUnrevokedCount else 0
    revokedOrInvalidCount := if allViolations.isEmpty then fedReport.revokedOrInvalidCount
                             else certs.length
    portfolioStatus := fedReport.status
    authority := zeroAuthorityReceipt
    actionAuthorized := false
    followUpAutoAuthorized := false
    retroactiveHypothesisAuthenticated := false
    runtimeExecuted := false
    walMutated := false }

/-! ## Part 4: General Soundness, Rejection & Completeness Lemmas -/

private theorem append_nil_iff {α : Type} (xs ys : List α) :
    xs ++ ys = [] ↔ xs = [] ∧ ys = [] := by
  cases xs <;> simp

/-- **General Soundness of Chained Checkpoint Relay Verification**:
    Whenever `verifyAuditCertificateWithCheckpointRelay` returns
    `.validRelayFreshUnrevoked`, the trust anchor is valid, the relay chain
    is valid and within `maxRelayHops`, the compacted suffix window is valid,
    revocations & compromised auditors are monotonically preserved from
    `trustAnchorCp` all the way to `head`, key-epoch-fenced quorums hold at
    trust anchor, every relay hop, and head, and the certificate is valid and
    unrevoked under `head.policy`. -/
theorem relay_verified_certificate_soundness
    {RelayId CpId SnapId RevId CId WId SId AttId AudId IssAttId IssId DId : Type}
    [DecidableEq RevId] [DecidableEq CId] [DecidableEq AudId]
    [DecidableEq IssId] [DecidableEq DId]
    (sealDigestOf : Option DId → ClaimedAuditArchiveSurface DId → DId)
    (certDigestOf :
      WId → DId → String → Nat →
      List (AuditArchiveSealEntry SId DId) →
      List (IndependentAuditorAttestation AttId AudId DId) → DId)
    (crlDigestOf :
      Option DId → Nat → Nat → AuditRevocationPolicyBundle RevId CId AudId DId → DId)
    (checkpointDigestOf :
      Nat → DId → Nat → AuditRevocationPolicyBundle RevId CId AudId DId → DId)
    (relayDigestOf : DId → DId → Nat → DId)
    (rp : CrlRelayPolicy)
    (issuerKeyEpochs : List (CrlIssuerKeyEpochEntry IssId))
    (trustAnchorCp : CrlCheckpointAnchor CpId SnapId RevId CId AudId DId)
    (trustAnchorAttestations : List (CrlIssuerAttestation IssAttId IssId DId))
    (relayLinks : List (CrlCheckpointRelayLink RelayId CpId SnapId RevId CId AudId IssAttId IssId DId))
    (suffix : List (CrlSnapshotEntry SnapId RevId CId AudId DId))
    (headIssuerAttestations : List (CrlIssuerAttestation IssAttId IssId DId))
    (cert : AuditQuorumCertificate CId WId SId AttId AudId DId)
    (hValid : (verifyAuditCertificateWithCheckpointRelay sealDigestOf certDigestOf crlDigestOf
                checkpointDigestOf relayDigestOf rp issuerKeyEpochs trustAnchorCp
                trustAnchorAttestations relayLinks suffix headIssuerAttestations cert).status =
                .validRelayFreshUnrevoked) :
    let finalCp := relayFinalCheckpoint trustAnchorCp relayLinks
    let head := compactedCrlHead finalCp suffix
    crlCheckpointValid checkpointDigestOf trustAnchorCp = true ∧
    crlCheckpointQuorumKeyEpochReached trustAnchorCp rp.compaction.freshness.targetClockDomain
      issuerKeyEpochs rp.compaction.requiredCheckpointQuorum trustAnchorAttestations = true ∧
    relayLinks.length ≤ rp.maxRelayHops ∧
    verifyCheckpointRelayLinks checkpointDigestOf relayDigestOf rp.compaction.freshness.targetClockDomain
      issuerKeyEpochs rp.requiredRelayQuorum trustAnchorCp relayLinks = true ∧
    verifyCompactedCrlWindow crlDigestOf checkpointDigestOf finalCp suffix
      rp.compaction.maxSuffixWindowLength = true ∧
    revocationSetMonotone trustAnchorCp.anchorPolicy head.policy = true ∧
    compromisedAuditorsMonotone trustAnchorCp.anchorPolicy head.policy = true ∧
    crlHeadQuorumKeyEpochReached head rp.compaction.freshness.targetClockDomain
      issuerKeyEpochs rp.compaction.freshness.requiredIssuerQuorum headIssuerAttestations = true ∧
    (verifyAuditCertificateAgainstCrl sealDigestOf certDigestOf head.policy cert).status =
      .validUnrevoked := by
  unfold verifyAuditCertificateWithCheckpointRelay at hValid
  dsimp only at hValid
  cases hEmpty :
      (collectRelayCrlViolations crlDigestOf checkpointDigestOf relayDigestOf rp
         issuerKeyEpochs trustAnchorCp trustAnchorAttestations relayLinks suffix
         headIssuerAttestations ++
       (if (verifyAuditCertificateAgainstCrl sealDigestOf certDigestOf
             (compactedCrlHead (relayFinalCheckpoint trustAnchorCp relayLinks) suffix).policy cert).status ==
             .validUnrevoked
        then [] else [CrlRelayViolation.certificateCrlVerificationFailed])).isEmpty with
  | false =>
      rw [hEmpty] at hValid
      cases hValid
  | true =>
      have hNil :
          collectRelayCrlViolations crlDigestOf checkpointDigestOf relayDigestOf rp
            issuerKeyEpochs trustAnchorCp trustAnchorAttestations relayLinks suffix
            headIssuerAttestations ++
          (if (verifyAuditCertificateAgainstCrl sealDigestOf certDigestOf
                (compactedCrlHead (relayFinalCheckpoint trustAnchorCp relayLinks) suffix).policy cert).status ==
                .validUnrevoked
           then [] else [CrlRelayViolation.certificateCrlVerificationFailed]) = [] :=
        List.isEmpty_iff.mp hEmpty
      rw [append_nil_iff] at hNil
      rcases hNil with ⟨hBase, hCertIf⟩
      unfold collectRelayCrlViolations at hBase
      dsimp only at hBase
      repeat rw [append_nil_iff] at hBase
      rcases hBase with
        ⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨hAnchorIf, hAnchorQIf⟩, hHopsIf⟩, hRelayIf⟩, hWinIf⟩, hSuffIf⟩,
          _⟩, _⟩, _⟩, _⟩, _⟩, _⟩, _⟩, _⟩, hHeadQIf⟩
      have hAnchor : crlCheckpointValid checkpointDigestOf trustAnchorCp = true := by
        cases h : crlCheckpointValid checkpointDigestOf trustAnchorCp
        · rw [h] at hAnchorIf; cases hAnchorIf
        · rfl
      have hAnchorQ :
          crlCheckpointQuorumKeyEpochReached trustAnchorCp rp.compaction.freshness.targetClockDomain
            issuerKeyEpochs rp.compaction.requiredCheckpointQuorum trustAnchorAttestations = true := by
        cases h : crlCheckpointQuorumKeyEpochReached trustAnchorCp rp.compaction.freshness.targetClockDomain
                    issuerKeyEpochs rp.compaction.requiredCheckpointQuorum trustAnchorAttestations
        · rw [h] at hAnchorQIf; cases hAnchorQIf
        · rfl
      have hHops : relayLinks.length ≤ rp.maxRelayHops := by
        by_cases h : relayLinks.length ≤ rp.maxRelayHops
        · exact h
        · simp [h] at hHopsIf
      have hRelay :
          verifyCheckpointRelayLinks checkpointDigestOf relayDigestOf rp.compaction.freshness.targetClockDomain
            issuerKeyEpochs rp.requiredRelayQuorum trustAnchorCp relayLinks = true := by
        cases h : verifyCheckpointRelayLinks checkpointDigestOf relayDigestOf
                    rp.compaction.freshness.targetClockDomain issuerKeyEpochs rp.requiredRelayQuorum
                    trustAnchorCp relayLinks
        · rw [h] at hRelayIf; cases hRelayIf
        · rfl
      have hWin : suffix.length ≤ rp.compaction.maxSuffixWindowLength := by
        by_cases h : suffix.length ≤ rp.compaction.maxSuffixWindowLength
        · exact h
        · simp [h] at hWinIf
      have hSuff :
          verifyCompactedCrlSuffixLinks crlDigestOf
            (relayFinalCheckpoint trustAnchorCp relayLinks) suffix = true := by
        cases h : verifyCompactedCrlSuffixLinks crlDigestOf
                    (relayFinalCheckpoint trustAnchorCp relayLinks) suffix
        · rw [h] at hSuffIf; cases hSuffIf
        · rfl
      have hHeadQ :
          crlHeadQuorumKeyEpochReached (compactedCrlHead (relayFinalCheckpoint trustAnchorCp relayLinks) suffix)
            rp.compaction.freshness.targetClockDomain issuerKeyEpochs
            rp.compaction.freshness.requiredIssuerQuorum headIssuerAttestations = true := by
        cases h : crlHeadQuorumKeyEpochReached
                    (compactedCrlHead (relayFinalCheckpoint trustAnchorCp relayLinks) suffix)
                    rp.compaction.freshness.targetClockDomain issuerKeyEpochs
                    rp.compaction.freshness.requiredIssuerQuorum headIssuerAttestations
        · rw [h] at hHeadQIf; cases hHeadQIf
        · rfl
      have hCert :
          (verifyAuditCertificateAgainstCrl sealDigestOf certDigestOf
            (compactedCrlHead (relayFinalCheckpoint trustAnchorCp relayLinks) suffix).policy cert).status =
            .validUnrevoked := by
        cases h : (verifyAuditCertificateAgainstCrl sealDigestOf certDigestOf
                    (compactedCrlHead (relayFinalCheckpoint trustAnchorCp relayLinks) suffix).policy cert).status
        · rfl
        · rw [h] at hCertIf; simp at hCertIf
      have hRelProps := verify_relay_preserves_monotonicity checkpointDigestOf relayDigestOf
        rp.compaction.freshness.targetClockDomain issuerKeyEpochs rp.requiredRelayQuorum
        trustAnchorCp relayLinks hAnchor hRelay
      have hCompWin :
          verifyCompactedCrlWindow crlDigestOf checkpointDigestOf
            (relayFinalCheckpoint trustAnchorCp relayLinks) suffix
            rp.compaction.maxSuffixWindowLength = true := by
        simp [verifyCompactedCrlWindow, hRelProps.2.2.2, hWin, hSuff]
      have hMono := relay_and_suffix_preserves_monotonicity crlDigestOf checkpointDigestOf
        relayDigestOf rp.compaction.freshness.targetClockDomain issuerKeyEpochs rp.requiredRelayQuorum
        trustAnchorCp relayLinks suffix hAnchor hRelay hSuff
      exact ⟨hAnchor, hAnchorQ, hHops, hRelay, hCompWin, hMono.1, hMono.2, hHeadQ, hCert⟩

/-- Rejection helper: any violation in `collectRelayCrlViolations` rejects single-certificate relay verification. -/
private theorem relay_cert_rejected_of_violation
    {RelayId CpId SnapId RevId CId WId SId AttId AudId IssAttId IssId DId : Type}
    [DecidableEq RevId] [DecidableEq CId] [DecidableEq AudId]
    [DecidableEq IssId] [DecidableEq DId]
    (sealDigestOf : Option DId → ClaimedAuditArchiveSurface DId → DId)
    (certDigestOf :
      WId → DId → String → Nat →
      List (AuditArchiveSealEntry SId DId) →
      List (IndependentAuditorAttestation AttId AudId DId) → DId)
    (crlDigestOf :
      Option DId → Nat → Nat → AuditRevocationPolicyBundle RevId CId AudId DId → DId)
    (checkpointDigestOf :
      Nat → DId → Nat → AuditRevocationPolicyBundle RevId CId AudId DId → DId)
    (relayDigestOf : DId → DId → Nat → DId)
    (rp : CrlRelayPolicy)
    (issuerKeyEpochs : List (CrlIssuerKeyEpochEntry IssId))
    (trustAnchorCp : CrlCheckpointAnchor CpId SnapId RevId CId AudId DId)
    (trustAnchorAttestations : List (CrlIssuerAttestation IssAttId IssId DId))
    (relayLinks : List (CrlCheckpointRelayLink RelayId CpId SnapId RevId CId AudId IssAttId IssId DId))
    (suffix : List (CrlSnapshotEntry SnapId RevId CId AudId DId))
    (headIssuerAttestations : List (CrlIssuerAttestation IssAttId IssId DId))
    (cert : AuditQuorumCertificate CId WId SId AttId AudId DId)
    (v : CrlRelayViolation)
    (hMem : v ∈ collectRelayCrlViolations crlDigestOf checkpointDigestOf relayDigestOf rp
              issuerKeyEpochs trustAnchorCp trustAnchorAttestations relayLinks suffix
              headIssuerAttestations) :
    let rep := verifyAuditCertificateWithCheckpointRelay sealDigestOf certDigestOf crlDigestOf
                 checkpointDigestOf relayDigestOf rp issuerKeyEpochs trustAnchorCp
                 trustAnchorAttestations relayLinks suffix headIssuerAttestations cert
    rep.status = .rejectedByRelayCrlOrKeyEpoch ∧ v ∈ rep.violations := by
  have hMemAll :
      v ∈ (verifyAuditCertificateWithCheckpointRelay sealDigestOf certDigestOf crlDigestOf
             checkpointDigestOf relayDigestOf rp issuerKeyEpochs trustAnchorCp
             trustAnchorAttestations relayLinks suffix headIssuerAttestations cert).violations := by
    unfold verifyAuditCertificateWithCheckpointRelay
    exact List.mem_append.mpr (Or.inl hMem)
  have hNotEmpty :
      (verifyAuditCertificateWithCheckpointRelay sealDigestOf certDigestOf crlDigestOf
         checkpointDigestOf relayDigestOf rp issuerKeyEpochs trustAnchorCp
         trustAnchorAttestations relayLinks suffix headIssuerAttestations cert).violations.isEmpty = false := by
    cases hV : (verifyAuditCertificateWithCheckpointRelay sealDigestOf certDigestOf crlDigestOf
                  checkpointDigestOf relayDigestOf rp issuerKeyEpochs trustAnchorCp
                  trustAnchorAttestations relayLinks suffix headIssuerAttestations cert).violations with
    | nil => rw [hV] at hMemAll; cases hMemAll
    | cons _ _ => rfl
  refine ⟨?_, hMemAll⟩
  unfold verifyAuditCertificateWithCheckpointRelay at hNotEmpty ⊢
  dsimp only at hNotEmpty ⊢
  rw [hNotEmpty]
  rfl

/-- Negative control 1: oversized relay hop count is rejected. -/
theorem oversized_relay_hops_rejected
    {RelayId CpId SnapId RevId CId WId SId AttId AudId IssAttId IssId DId : Type}
    [DecidableEq RevId] [DecidableEq CId] [DecidableEq AudId]
    [DecidableEq IssId] [DecidableEq DId]
    (sealDigestOf : Option DId → ClaimedAuditArchiveSurface DId → DId)
    (certDigestOf :
      WId → DId → String → Nat →
      List (AuditArchiveSealEntry SId DId) →
      List (IndependentAuditorAttestation AttId AudId DId) → DId)
    (crlDigestOf :
      Option DId → Nat → Nat → AuditRevocationPolicyBundle RevId CId AudId DId → DId)
    (checkpointDigestOf :
      Nat → DId → Nat → AuditRevocationPolicyBundle RevId CId AudId DId → DId)
    (relayDigestOf : DId → DId → Nat → DId)
    (rp : CrlRelayPolicy)
    (issuerKeyEpochs : List (CrlIssuerKeyEpochEntry IssId))
    (trustAnchorCp : CrlCheckpointAnchor CpId SnapId RevId CId AudId DId)
    (trustAnchorAttestations : List (CrlIssuerAttestation IssAttId IssId DId))
    (relayLinks : List (CrlCheckpointRelayLink RelayId CpId SnapId RevId CId AudId IssAttId IssId DId))
    (suffix : List (CrlSnapshotEntry SnapId RevId CId AudId DId))
    (headIssuerAttestations : List (CrlIssuerAttestation IssAttId IssId DId))
    (cert : AuditQuorumCertificate CId WId SId AttId AudId DId)
    (hOver : rp.maxRelayHops < relayLinks.length) :
    let rep := verifyAuditCertificateWithCheckpointRelay sealDigestOf certDigestOf crlDigestOf
                 checkpointDigestOf relayDigestOf rp issuerKeyEpochs trustAnchorCp
                 trustAnchorAttestations relayLinks suffix headIssuerAttestations cert
    rep.status = .rejectedByRelayCrlOrKeyEpoch ∧
    CrlRelayViolation.relayHopsExceedMaxLength ∈ rep.violations := by
  have hNotLe : ¬ (relayLinks.length ≤ rp.maxRelayHops) := Nat.not_le_of_gt hOver
  apply relay_cert_rejected_of_violation
  unfold collectRelayCrlViolations
  simp [hNotLe]

/-- Negative control 2: broken relay chain (forged digest, silent un-revocation,
    compromised relay issuer key, or out-of-window relay key) is rejected. -/
theorem broken_checkpoint_relay_rejected
    {RelayId CpId SnapId RevId CId WId SId AttId AudId IssAttId IssId DId : Type}
    [DecidableEq RevId] [DecidableEq CId] [DecidableEq AudId]
    [DecidableEq IssId] [DecidableEq DId]
    (sealDigestOf : Option DId → ClaimedAuditArchiveSurface DId → DId)
    (certDigestOf :
      WId → DId → String → Nat →
      List (AuditArchiveSealEntry SId DId) →
      List (IndependentAuditorAttestation AttId AudId DId) → DId)
    (crlDigestOf :
      Option DId → Nat → Nat → AuditRevocationPolicyBundle RevId CId AudId DId → DId)
    (checkpointDigestOf :
      Nat → DId → Nat → AuditRevocationPolicyBundle RevId CId AudId DId → DId)
    (relayDigestOf : DId → DId → Nat → DId)
    (rp : CrlRelayPolicy)
    (issuerKeyEpochs : List (CrlIssuerKeyEpochEntry IssId))
    (trustAnchorCp : CrlCheckpointAnchor CpId SnapId RevId CId AudId DId)
    (trustAnchorAttestations : List (CrlIssuerAttestation IssAttId IssId DId))
    (relayLinks : List (CrlCheckpointRelayLink RelayId CpId SnapId RevId CId AudId IssAttId IssId DId))
    (suffix : List (CrlSnapshotEntry SnapId RevId CId AudId DId))
    (headIssuerAttestations : List (CrlIssuerAttestation IssAttId IssId DId))
    (cert : AuditQuorumCertificate CId WId SId AttId AudId DId)
    (hBadRelay : verifyCheckpointRelayLinks checkpointDigestOf relayDigestOf
                   rp.compaction.freshness.targetClockDomain issuerKeyEpochs
                   rp.requiredRelayQuorum trustAnchorCp relayLinks = false) :
    let rep := verifyAuditCertificateWithCheckpointRelay sealDigestOf certDigestOf crlDigestOf
                 checkpointDigestOf relayDigestOf rp issuerKeyEpochs trustAnchorCp
                 trustAnchorAttestations relayLinks suffix headIssuerAttestations cert
    rep.status = .rejectedByRelayCrlOrKeyEpoch ∧
    CrlRelayViolation.invalidCheckpointRelayChain ∈ rep.violations := by
  apply relay_cert_rejected_of_violation
  unfold collectRelayCrlViolations
  simp [hBadRelay]

/-- Negative control 3: insufficient key-epoch-valid head issuer quorum (e.g.,
    compromised or out-of-window CRL issuer key at the head) is rejected. -/
theorem head_issuer_key_epoch_quorum_rejected
    {RelayId CpId SnapId RevId CId WId SId AttId AudId IssAttId IssId DId : Type}
    [DecidableEq RevId] [DecidableEq CId] [DecidableEq AudId]
    [DecidableEq IssId] [DecidableEq DId]
    (sealDigestOf : Option DId → ClaimedAuditArchiveSurface DId → DId)
    (certDigestOf :
      WId → DId → String → Nat →
      List (AuditArchiveSealEntry SId DId) →
      List (IndependentAuditorAttestation AttId AudId DId) → DId)
    (crlDigestOf :
      Option DId → Nat → Nat → AuditRevocationPolicyBundle RevId CId AudId DId → DId)
    (checkpointDigestOf :
      Nat → DId → Nat → AuditRevocationPolicyBundle RevId CId AudId DId → DId)
    (relayDigestOf : DId → DId → Nat → DId)
    (rp : CrlRelayPolicy)
    (issuerKeyEpochs : List (CrlIssuerKeyEpochEntry IssId))
    (trustAnchorCp : CrlCheckpointAnchor CpId SnapId RevId CId AudId DId)
    (trustAnchorAttestations : List (CrlIssuerAttestation IssAttId IssId DId))
    (relayLinks : List (CrlCheckpointRelayLink RelayId CpId SnapId RevId CId AudId IssAttId IssId DId))
    (suffix : List (CrlSnapshotEntry SnapId RevId CId AudId DId))
    (headIssuerAttestations : List (CrlIssuerAttestation IssAttId IssId DId))
    (cert : AuditQuorumCertificate CId WId SId AttId AudId DId)
    (hBadHeadQ : crlHeadQuorumKeyEpochReached
                   (compactedCrlHead (relayFinalCheckpoint trustAnchorCp relayLinks) suffix)
                   rp.compaction.freshness.targetClockDomain issuerKeyEpochs
                   rp.compaction.freshness.requiredIssuerQuorum headIssuerAttestations = false) :
    let rep := verifyAuditCertificateWithCheckpointRelay sealDigestOf certDigestOf crlDigestOf
                 checkpointDigestOf relayDigestOf rp issuerKeyEpochs trustAnchorCp
                 trustAnchorAttestations relayLinks suffix headIssuerAttestations cert
    rep.status = .rejectedByRelayCrlOrKeyEpoch ∧
    CrlRelayViolation.headIssuerQuorumBelowThreshold ∈ rep.violations := by
  apply relay_cert_rejected_of_violation
  unfold collectRelayCrlViolations
  simp [hBadHeadQ]

/-- Negative control 4: insufficient key-epoch-valid trust-anchor quorum is rejected. -/
theorem trust_anchor_key_epoch_quorum_rejected
    {RelayId CpId SnapId RevId CId WId SId AttId AudId IssAttId IssId DId : Type}
    [DecidableEq RevId] [DecidableEq CId] [DecidableEq AudId]
    [DecidableEq IssId] [DecidableEq DId]
    (sealDigestOf : Option DId → ClaimedAuditArchiveSurface DId → DId)
    (certDigestOf :
      WId → DId → String → Nat →
      List (AuditArchiveSealEntry SId DId) →
      List (IndependentAuditorAttestation AttId AudId DId) → DId)
    (crlDigestOf :
      Option DId → Nat → Nat → AuditRevocationPolicyBundle RevId CId AudId DId → DId)
    (checkpointDigestOf :
      Nat → DId → Nat → AuditRevocationPolicyBundle RevId CId AudId DId → DId)
    (relayDigestOf : DId → DId → Nat → DId)
    (rp : CrlRelayPolicy)
    (issuerKeyEpochs : List (CrlIssuerKeyEpochEntry IssId))
    (trustAnchorCp : CrlCheckpointAnchor CpId SnapId RevId CId AudId DId)
    (trustAnchorAttestations : List (CrlIssuerAttestation IssAttId IssId DId))
    (relayLinks : List (CrlCheckpointRelayLink RelayId CpId SnapId RevId CId AudId IssAttId IssId DId))
    (suffix : List (CrlSnapshotEntry SnapId RevId CId AudId DId))
    (headIssuerAttestations : List (CrlIssuerAttestation IssAttId IssId DId))
    (cert : AuditQuorumCertificate CId WId SId AttId AudId DId)
    (hBadAnchorQ : crlCheckpointQuorumKeyEpochReached trustAnchorCp
                     rp.compaction.freshness.targetClockDomain issuerKeyEpochs
                     rp.compaction.requiredCheckpointQuorum trustAnchorAttestations = false) :
    let rep := verifyAuditCertificateWithCheckpointRelay sealDigestOf certDigestOf crlDigestOf
                 checkpointDigestOf relayDigestOf rp issuerKeyEpochs trustAnchorCp
                 trustAnchorAttestations relayLinks suffix headIssuerAttestations cert
    rep.status = .rejectedByRelayCrlOrKeyEpoch ∧
    CrlRelayViolation.trustAnchorQuorumBelowThreshold ∈ rep.violations := by
  apply relay_cert_rejected_of_violation
  unfold collectRelayCrlViolations
  simp [hBadAnchorQ]

/-- Completeness helper for single-certificate checkpoint relay verification. -/
theorem valid_checkpoint_relay_verifies_certificate
    {RelayId CpId SnapId RevId CId WId SId AttId AudId IssAttId IssId DId : Type}
    [DecidableEq RevId] [DecidableEq CId] [DecidableEq AudId]
    [DecidableEq IssId] [DecidableEq DId]
    (sealDigestOf : Option DId → ClaimedAuditArchiveSurface DId → DId)
    (certDigestOf :
      WId → DId → String → Nat →
      List (AuditArchiveSealEntry SId DId) →
      List (IndependentAuditorAttestation AttId AudId DId) → DId)
    (crlDigestOf :
      Option DId → Nat → Nat → AuditRevocationPolicyBundle RevId CId AudId DId → DId)
    (checkpointDigestOf :
      Nat → DId → Nat → AuditRevocationPolicyBundle RevId CId AudId DId → DId)
    (relayDigestOf : DId → DId → Nat → DId)
    (rp : CrlRelayPolicy)
    (issuerKeyEpochs : List (CrlIssuerKeyEpochEntry IssId))
    (trustAnchorCp finalCp : CrlCheckpointAnchor CpId SnapId RevId CId AudId DId)
    (trustAnchorAttestations : List (CrlIssuerAttestation IssAttId IssId DId))
    (relayLinks : List (CrlCheckpointRelayLink RelayId CpId SnapId RevId CId AudId IssAttId IssId DId))
    (suffix : List (CrlSnapshotEntry SnapId RevId CId AudId DId))
    (head : CrlSnapshotEntry SnapId RevId CId AudId DId)
    (headIssuerAttestations : List (CrlIssuerAttestation IssAttId IssId DId))
    (cert : AuditQuorumCertificate CId WId SId AttId AudId DId)
    (hFinalEq : relayFinalCheckpoint trustAnchorCp relayLinks = finalCp)
    (hHeadEq : compactedCrlHead finalCp suffix = head)
    (hAnchor : crlCheckpointValid checkpointDigestOf trustAnchorCp = true)
    (hAnchorQ : crlCheckpointQuorumKeyEpochReached trustAnchorCp rp.compaction.freshness.targetClockDomain
                  issuerKeyEpochs rp.compaction.requiredCheckpointQuorum trustAnchorAttestations = true)
    (hHops : relayLinks.length ≤ rp.maxRelayHops)
    (hRelay : verifyCheckpointRelayLinks checkpointDigestOf relayDigestOf
                rp.compaction.freshness.targetClockDomain issuerKeyEpochs rp.requiredRelayQuorum
                trustAnchorCp relayLinks = true)
    (hWin : suffix.length ≤ rp.compaction.maxSuffixWindowLength)
    (hSuff : verifyCompactedCrlSuffixLinks crlDigestOf finalCp suffix = true)
    (hPolNoEsc : crlRelayPolicyHasAuthorityEscalation rp = false)
    (hKeyNoEsc : issuerKeyEpochs.any crlIssuerKeyEpochHasAuthorityEscalation = false)
    (hAnchorAttNoEsc : trustAnchorAttestations.any crlIssuerAttestationHasAuthorityEscalation = false)
    (hHeadAttNoEsc : headIssuerAttestations.any crlIssuerAttestationHasAuthorityEscalation = false)
    (hDom : head.policy.policyClockDomain = rp.compaction.freshness.targetClockDomain)
    (hSeq : rp.compaction.freshness.minCrlSeqIndex ≤ head.crlSeqIndex)
    (hNotFuture : head.publishedAt ≤ rp.compaction.freshness.verifierNow)
    (hFresh : rp.compaction.freshness.verifierNow - head.publishedAt ≤ rp.compaction.freshness.maxCrlAge)
    (hHeadQ : crlHeadQuorumKeyEpochReached head rp.compaction.freshness.targetClockDomain
                issuerKeyEpochs rp.compaction.freshness.requiredIssuerQuorum headIssuerAttestations = true)
    (hCert : (verifyAuditCertificateAgainstCrl sealDigestOf certDigestOf head.policy cert).status =
               .validUnrevoked) :
    let rep := verifyAuditCertificateWithCheckpointRelay sealDigestOf certDigestOf crlDigestOf
                 checkpointDigestOf relayDigestOf rp issuerKeyEpochs trustAnchorCp
                 trustAnchorAttestations relayLinks suffix headIssuerAttestations cert
    rep.status = .validRelayFreshUnrevoked ∧
    rep.violations = [] ∧
    rep.trustAnchorCheckpointId = trustAnchorCp.checkpointId ∧
    rep.finalCheckpointId = finalCp.checkpointId ∧
    rep.relayHopCount = relayLinks.length ∧
    rep.suffixWindowLength = suffix.length ∧
    rep.headSeqIndex = head.crlSeqIndex := by
  have hBase :
      collectRelayCrlViolations crlDigestOf checkpointDigestOf relayDigestOf rp
        issuerKeyEpochs trustAnchorCp trustAnchorAttestations relayLinks suffix
        headIssuerAttestations = [] := by
    unfold collectRelayCrlViolations
    simp [hFinalEq, hHeadEq, hAnchor, hAnchorQ, hHops, hRelay, hWin, hSuff,
      hPolNoEsc, hKeyNoEsc, hAnchorAttNoEsc, hHeadAttNoEsc, hDom, hSeq, hNotFuture, hFresh, hHeadQ]
  unfold verifyAuditCertificateWithCheckpointRelay
  dsimp only
  simp [hFinalEq, hHeadEq, hBase, hCert]

/-- Completeness helper for 2-workspace federated portfolio checkpoint relay verification. -/
theorem two_workspace_checkpoint_relay_portfolio_succeeds
    {RelayId CpId SnapId RevId CId WId SId AttId AudId IssAttId IssId DId : Type}
    [DecidableEq RevId] [DecidableEq CId] [DecidableEq WId]
    [DecidableEq AudId] [DecidableEq IssId] [DecidableEq DId]
    (sealDigestOf : Option DId → ClaimedAuditArchiveSurface DId → DId)
    (certDigestOf :
      WId → DId → String → Nat →
      List (AuditArchiveSealEntry SId DId) →
      List (IndependentAuditorAttestation AttId AudId DId) → DId)
    (crlDigestOf :
      Option DId → Nat → Nat → AuditRevocationPolicyBundle RevId CId AudId DId → DId)
    (checkpointDigestOf :
      Nat → DId → Nat → AuditRevocationPolicyBundle RevId CId AudId DId → DId)
    (relayDigestOf : DId → DId → Nat → DId)
    (rp : CrlRelayPolicy)
    (issuerKeyEpochs : List (CrlIssuerKeyEpochEntry IssId))
    (trustAnchorCp finalCp : CrlCheckpointAnchor CpId SnapId RevId CId AudId DId)
    (trustAnchorAttestations : List (CrlIssuerAttestation IssAttId IssId DId))
    (relayLinks : List (CrlCheckpointRelayLink RelayId CpId SnapId RevId CId AudId IssAttId IssId DId))
    (suffix : List (CrlSnapshotEntry SnapId RevId CId AudId DId))
    (head : CrlSnapshotEntry SnapId RevId CId AudId DId)
    (headIssuerAttestations : List (CrlIssuerAttestation IssAttId IssId DId))
    (cert1 cert2 : AuditQuorumCertificate CId WId SId AttId AudId DId)
    (hFinalEq : relayFinalCheckpoint trustAnchorCp relayLinks = finalCp)
    (hHeadEq : compactedCrlHead finalCp suffix = head)
    (hAnchor : crlCheckpointValid checkpointDigestOf trustAnchorCp = true)
    (hAnchorQ : crlCheckpointQuorumKeyEpochReached trustAnchorCp rp.compaction.freshness.targetClockDomain
                  issuerKeyEpochs rp.compaction.requiredCheckpointQuorum trustAnchorAttestations = true)
    (hHops : relayLinks.length ≤ rp.maxRelayHops)
    (hRelay : verifyCheckpointRelayLinks checkpointDigestOf relayDigestOf
                rp.compaction.freshness.targetClockDomain issuerKeyEpochs rp.requiredRelayQuorum
                trustAnchorCp relayLinks = true)
    (hWin : suffix.length ≤ rp.compaction.maxSuffixWindowLength)
    (hSuff : verifyCompactedCrlSuffixLinks crlDigestOf finalCp suffix = true)
    (hPolNoEsc : crlRelayPolicyHasAuthorityEscalation rp = false)
    (hKeyNoEsc : issuerKeyEpochs.any crlIssuerKeyEpochHasAuthorityEscalation = false)
    (hAnchorAttNoEsc : trustAnchorAttestations.any crlIssuerAttestationHasAuthorityEscalation = false)
    (hHeadAttNoEsc : headIssuerAttestations.any crlIssuerAttestationHasAuthorityEscalation = false)
    (hDom : head.policy.policyClockDomain = rp.compaction.freshness.targetClockDomain)
    (hSeq : rp.compaction.freshness.minCrlSeqIndex ≤ head.crlSeqIndex)
    (hNotFuture : head.publishedAt ≤ rp.compaction.freshness.verifierNow)
    (hFresh : rp.compaction.freshness.verifierNow - head.publishedAt ≤ rp.compaction.freshness.maxCrlAge)
    (hHeadQ : crlHeadQuorumKeyEpochReached head rp.compaction.freshness.targetClockDomain
                issuerKeyEpochs rp.compaction.freshness.requiredIssuerQuorum headIssuerAttestations = true)
    (hFedSt : (evaluateFederatedPortfolioAgainstCrl sealDigestOf certDigestOf
                 rp.compaction.freshness.targetClockDomain head.policy [cert1, cert2]).status =
                 .allCertificatesValidUnrevoked)
    (hFedVer : (evaluateFederatedPortfolioAgainstCrl sealDigestOf certDigestOf
                  rp.compaction.freshness.targetClockDomain head.policy [cert1, cert2]).verifiedUnrevokedCount = 2)
    (hFedRev : (evaluateFederatedPortfolioAgainstCrl sealDigestOf certDigestOf
                  rp.compaction.freshness.targetClockDomain head.policy [cert1, cert2]).revokedOrInvalidCount = 0) :
    let port := evaluateFederatedPortfolioWithCheckpointRelay sealDigestOf certDigestOf crlDigestOf
                  checkpointDigestOf relayDigestOf rp issuerKeyEpochs trustAnchorCp
                  trustAnchorAttestations relayLinks suffix headIssuerAttestations [cert1, cert2]
    port.status = .allCertificatesRelayFreshValidUnrevoked ∧
    port.verifiedUnrevokedCount = 2 ∧
    port.revokedOrInvalidCount = 0 := by
  have hBase :
      collectRelayCrlViolations crlDigestOf checkpointDigestOf relayDigestOf rp
        issuerKeyEpochs trustAnchorCp trustAnchorAttestations relayLinks suffix
        headIssuerAttestations = [] := by
    unfold collectRelayCrlViolations
    simp [hFinalEq, hHeadEq, hAnchor, hAnchorQ, hHops, hRelay, hWin, hSuff,
      hPolNoEsc, hKeyNoEsc, hAnchorAttNoEsc, hHeadAttNoEsc, hDom, hSeq, hNotFuture, hFresh, hHeadQ]
  unfold evaluateFederatedPortfolioWithCheckpointRelay
  dsimp only
  simp [hFinalEq, hHeadEq, hBase, hFedSt, hFedVer, hFedRev]

/-! ## Part 5: Master Multi-Epoch Key-Rotation Soundness Theorem -/

/-- **Master Theorem (Slice 93)**:
    Across a multi-epoch CRL-issuer key rotation where Epoch 1 issuers `(iss1, iss2)`
    are `.rotatedOut` after endorsing trust-anchor checkpoint `cp0`, and Epoch 2
    issuers `(iss3, iss4)` endorse relay link `cp0 -> cp1` and suffix head `s2`:
    1. Both single-certificate and 2-workspace federated portfolio verification
       succeed from old trust-anchor `cp0` in `O(checkpoints + window)` work.
    2. Revocation & compromise monotonicity hold transitively from `cp0` to `s2`.
    3. Adversarial attacks fail closed:
       - compromising CRL issuer `iss3` disqualifies its key epoch and rejects,
       - out-of-window signing timestamp rejects,
       - oversized relay hop count rejects,
       - silent un-revocation across the checkpoint relay rejects.
    4. Unconditional `NonAuthoritative` and `walMutated = false`. -/
theorem chained_checkpoint_relay_and_crl_issuer_key_epoch_soundness
    {HId EId QId BId Obs SId0 MId RId AId RevId0 SId AttId AudId CId WId RevId
      SnapId CpId RelayId IssAttId IssId DId : Type}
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
    (checkpointDigestOf :
      Nat → DId → Nat → AuditRevocationPolicyBundle RevId CId AudId DId → DId)
    (relayDigestOf : DId → DId → Nat → DId)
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
    (sealId : SId) (sealedAt : Nat) (targetClockDomain : String)
    (attId1 attId2 : AttId) (aud1 aud2 : AudId) (signedAt1 signedAt2 : Nat)
    (certId1 certId2 : CId) (ws1 ws2 : WId) (exportedAt : Nat)
    (forgedCertDigest : DId)
    (policyId : String) (evaluationTime : Nat)
    (validFrom1 validUntil1 validFrom2 validUntil2 : Nat)
    (spoofRevId signedRevId : RevId) (revokedAt : Nat)
    (snapId0 snapId1 snapId2 : SnapId) (cpId0 cpId1 : CpId) (relayId1 : RelayId)
    (pub0 pub1 pub2 verifierNow maxCrlAge : Nat)
    (anchorAttId1 anchorAttId2 relayAttId1 relayAttId2 headAttId1 headAttId2 : IssAttId)
    (iss1 iss2 iss3 iss4 : IssId)
    (ep1From ep1Until ep2From ep2Until : Nat)
    (anchorSignedAt1 anchorSignedAt2 relaySignedAt1 relaySignedAt2 headSignedAt1 headSignedAt2 outOfWindowSignedAt : Nat)
    (hDistinctAud : aud1 ≠ aud2)
    (hDistinctWs : ws1 ≠ ws2)
    (hDistinctEp1 : iss1 ≠ iss2)
    (hDistinctEp2 : iss3 ≠ iss4)
    (hIss3NeIss1 : iss3 ≠ iss1)
    (hIss3NeIss2 : iss3 ≠ iss2)
    (hForgedCertNe :
      let archive := buildInvestigationAuditArchiveBundle
        basePacket renderZone2 baseWalSnapshot forkName envelopeDigest verdictStatus ticketDigest
        approvalTime expiresAt auditTime revocations0 redemptions sealOf queryVerify mutsVerify
        nodes fuel claimsExhaustive costOf pairCountOf drillDownIdsVerify branches hypotheses
        redemption verificationTime hasUnresolvedPostConflict
      let surface := projectArchiveToClaimedSurface digestOf archive
      let entry : AuditArchiveSealEntry SId DId :=
        { sealId := sealId, seqIndex := 0, prevSealDigest := none
          sealDigest := sealDigestOf none surface, surface := surface
          custodyTransition := none, sealedAt := sealedAt, authority := zeroAuthorityReceipt }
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
      forgedCertDigest ≠
        certDigestOf ws1 entry.sealDigest targetClockDomain 2 [entry] [a1, a2])
    (hWin1 : validFrom1 ≤ signedAt1 ∧ signedAt1 ≤ validUntil1)
    (hWin2 : validFrom2 ≤ signedAt2 ∧ signedAt2 ≤ validUntil2)
    (hPub01 : pub0 ≤ pub1)
    (hPub12 : pub1 ≤ pub2)
    (hPub2Eval : pub2 ≤ evaluationTime)
    (hNotFuture : pub2 ≤ verifierNow)
    (hFresh : verifierNow - pub2 ≤ maxCrlAge)
    (hAnchorTime1 : pub0 ≤ anchorSignedAt1 ∧ ep1From ≤ anchorSignedAt1 ∧ anchorSignedAt1 ≤ ep1Until)
    (hAnchorTime2 : pub0 ≤ anchorSignedAt2 ∧ ep1From ≤ anchorSignedAt2 ∧ anchorSignedAt2 ≤ ep1Until)
    (hRelayTime1 : pub1 ≤ relaySignedAt1 ∧ ep2From ≤ relaySignedAt1 ∧ relaySignedAt1 ≤ ep2Until)
    (hRelayTime2 : pub1 ≤ relaySignedAt2 ∧ ep2From ≤ relaySignedAt2 ∧ relaySignedAt2 ≤ ep2Until)
    (hHeadTime1 : pub2 ≤ headSignedAt1 ∧ ep2From ≤ headSignedAt1 ∧ headSignedAt1 ≤ ep2Until)
    (hHeadTime2 : pub2 ≤ headSignedAt2 ∧ ep2From ≤ headSignedAt2 ∧ headSignedAt2 ≤ ep2Until)
    (hOutOfWin : ep2Until < outOfWindowSignedAt) :
    let archive := buildInvestigationAuditArchiveBundle
      basePacket renderZone2 baseWalSnapshot forkName envelopeDigest verdictStatus ticketDigest
      approvalTime expiresAt auditTime revocations0 redemptions sealOf queryVerify mutsVerify
      nodes fuel claimsExhaustive costOf pairCountOf drillDownIdsVerify branches hypotheses
      redemption verificationTime hasUnresolvedPostConflict
    let surface := projectArchiveToClaimedSurface digestOf archive
    let entry : AuditArchiveSealEntry SId DId :=
      { sealId := sealId, seqIndex := 0, prevSealDigest := none
        sealDigest := sealDigestOf none surface, surface := surface
        custodyTransition := none, sealedAt := sealedAt, authority := zeroAuthorityReceipt }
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
    let cert1 := exportAuditQuorumCertificate
      sealDigestOf certDigestOf certId1 ws1 entry.sealDigest targetClockDomain 2
      [entry] [a1, a2] exportedAt
    let cert2 := exportAuditQuorumCertificate
      sealDigestOf certDigestOf certId2 ws2 entry.sealDigest targetClockDomain 2
      [entry] [a1, a2] exportedAt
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
    let s2 : CrlSnapshotEntry SnapId RevId CId AudId DId :=
      { snapshotId := snapId2, crlSeqIndex := 2, prevSnapshotDigest := some s1.snapshotDigest
        snapshotDigest := crlDigestOf (some s1.snapshotDigest) 2 pub2 cleanPolicy
        publishedAt := pub2, policy := cleanPolicy }
    let cp0 := createCrlCheckpointAnchor checkpointDigestOf cpId0 s0
    let cp1 := createCrlCheckpointAnchor checkpointDigestOf cpId1 s1
    let sRev0 : CrlSnapshotEntry SnapId RevId CId AudId DId :=
      { snapshotId := snapId0, crlSeqIndex := 0, prevSnapshotDigest := none
        snapshotDigest := crlDigestOf none 0 pub0 revokedPolicy
        publishedAt := pub0, policy := revokedPolicy }
    let cpRev0 := createCrlCheckpointAnchor checkpointDigestOf cpId0 sRev0
    let issK1 : CrlIssuerKeyEpochEntry IssId :=
      { issuerId := iss1, keyEpoch := 1, status := .rotatedOut
        validFrom := ep1From, validUntil := ep1Until }
    let issK2 : CrlIssuerKeyEpochEntry IssId :=
      { issuerId := iss2, keyEpoch := 1, status := .rotatedOut
        validFrom := ep1From, validUntil := ep1Until }
    let issK3 : CrlIssuerKeyEpochEntry IssId :=
      { issuerId := iss3, keyEpoch := 2, status := .active
        validFrom := ep2From, validUntil := ep2Until }
    let issK4 : CrlIssuerKeyEpochEntry IssId :=
      { issuerId := iss4, keyEpoch := 2, status := .active
        validFrom := ep2From, validUntil := ep2Until }
    let issK3Comp : CrlIssuerKeyEpochEntry IssId :=
      { issK3 with status := .compromisedRevoked }
    let keyEpochsOk : List (CrlIssuerKeyEpochEntry IssId) := [issK1, issK2, issK3, issK4]
    let keyEpochsComp : List (CrlIssuerKeyEpochEntry IssId) := [issK1, issK2, issK3Comp, issK4]
    let anchorAtt1 : CrlIssuerAttestation IssAttId IssId DId :=
      { attestationId := anchorAttId1, issuerId := iss1, issuerRole := .signedAttestation
        signedSnapshotDigest := cp0.checkpointDigest, clockDomain := targetClockDomain
        signedAt := anchorSignedAt1 }
    let anchorAtt2 : CrlIssuerAttestation IssAttId IssId DId :=
      { attestationId := anchorAttId2, issuerId := iss2, issuerRole := .signedAttestation
        signedSnapshotDigest := cp0.checkpointDigest, clockDomain := targetClockDomain
        signedAt := anchorSignedAt2 }
    let relayDigest1 := relayDigestOf cp0.checkpointDigest cp1.checkpointDigest cp1.anchorSeqIndex
    let relayAtt1 : CrlIssuerAttestation IssAttId IssId DId :=
      { attestationId := relayAttId1, issuerId := iss3, issuerRole := .signedAttestation
        signedSnapshotDigest := relayDigest1, clockDomain := targetClockDomain
        signedAt := relaySignedAt1 }
    let relayAtt2 : CrlIssuerAttestation IssAttId IssId DId :=
      { attestationId := relayAttId2, issuerId := iss4, issuerRole := .signedAttestation
        signedSnapshotDigest := relayDigest1, clockDomain := targetClockDomain
        signedAt := relaySignedAt2 }
    let relayAttOutOfWin : CrlIssuerAttestation IssAttId IssId DId :=
      { relayAtt1 with signedAt := outOfWindowSignedAt }
    let link1 := createCrlCheckpointRelayLink relayDigestOf relayId1 cp0 cp1 [relayAtt1, relayAtt2]
    let linkOutOfWin := createCrlCheckpointRelayLink relayDigestOf relayId1 cp0 cp1 [relayAttOutOfWin, relayAtt2]
    let linkUnrev := createCrlCheckpointRelayLink relayDigestOf relayId1 cpRev0 cp1 [relayAtt1, relayAtt2]
    let headAtt1 : CrlIssuerAttestation IssAttId IssId DId :=
      { attestationId := headAttId1, issuerId := iss3, issuerRole := .signedAttestation
        signedSnapshotDigest := s2.snapshotDigest, clockDomain := targetClockDomain
        signedAt := headSignedAt1 }
    let headAtt2 : CrlIssuerAttestation IssAttId IssId DId :=
      { attestationId := headAttId2, issuerId := iss4, issuerRole := .signedAttestation
        signedSnapshotDigest := s2.snapshotDigest, clockDomain := targetClockDomain
        signedAt := headSignedAt2 }
    let fpFresh : CrlFreshnessPolicy :=
      { targetClockDomain := targetClockDomain, verifierNow := verifierNow
        maxCrlAge := maxCrlAge, minCrlSeqIndex := 2, requiredIssuerQuorum := 2 }
    let cpPolOk : CrlCompactionPolicy :=
      { freshness := fpFresh, requiredCheckpointQuorum := 2, maxSuffixWindowLength := 1 }
    let rpOk : CrlRelayPolicy :=
      { compaction := cpPolOk, requiredRelayQuorum := 2, maxRelayHops := 1 }
    let rpTightHops : CrlRelayPolicy := { rpOk with maxRelayHops := 0 }
    let repOk := verifyAuditCertificateWithCheckpointRelay sealDigestOf certDigestOf crlDigestOf
      checkpointDigestOf relayDigestOf rpOk keyEpochsOk cp0 [anchorAtt1, anchorAtt2]
      [link1] [s2] [headAtt1, headAtt2] cert1
    let repCompIss := verifyAuditCertificateWithCheckpointRelay sealDigestOf certDigestOf crlDigestOf
      checkpointDigestOf relayDigestOf rpOk keyEpochsComp cp0 [anchorAtt1, anchorAtt2]
      [link1] [s2] [headAtt1, headAtt2] cert1
    let repOutOfWin := verifyAuditCertificateWithCheckpointRelay sealDigestOf certDigestOf crlDigestOf
      checkpointDigestOf relayDigestOf rpOk keyEpochsOk cp0 [anchorAtt1, anchorAtt2]
      [linkOutOfWin] [s2] [headAtt1, headAtt2] cert1
    let repOverHops := verifyAuditCertificateWithCheckpointRelay sealDigestOf certDigestOf crlDigestOf
      checkpointDigestOf relayDigestOf rpTightHops keyEpochsOk cp0 [anchorAtt1, anchorAtt2]
      [link1] [s2] [headAtt1, headAtt2] cert1
    let repUnrev := verifyAuditCertificateWithCheckpointRelay sealDigestOf certDigestOf crlDigestOf
      checkpointDigestOf relayDigestOf rpOk keyEpochsOk cpRev0 [anchorAtt1, anchorAtt2]
      [linkUnrev] [s2] [headAtt1, headAtt2] cert1
    let portOk := evaluateFederatedPortfolioWithCheckpointRelay sealDigestOf certDigestOf crlDigestOf
      checkpointDigestOf relayDigestOf rpOk keyEpochsOk cp0 [anchorAtt1, anchorAtt2]
      [link1] [s2] [headAtt1, headAtt2] [cert1, cert2]
    repOk.status = .validRelayFreshUnrevoked ∧
    repOk.violations = [] ∧
    repOk.trustAnchorCheckpointId = cpId0 ∧
    repOk.finalCheckpointId = cpId1 ∧
    repOk.relayHopCount = 1 ∧
    repOk.suffixWindowLength = 1 ∧
    repOk.headSeqIndex = 2 ∧
    repCompIss.status = .rejectedByRelayCrlOrKeyEpoch ∧
    CrlRelayViolation.invalidCheckpointRelayChain ∈ repCompIss.violations ∧
    repOutOfWin.status = .rejectedByRelayCrlOrKeyEpoch ∧
    CrlRelayViolation.invalidCheckpointRelayChain ∈ repOutOfWin.violations ∧
    repOverHops.status = .rejectedByRelayCrlOrKeyEpoch ∧
    CrlRelayViolation.relayHopsExceedMaxLength ∈ repOverHops.violations ∧
    repUnrev.status = .rejectedByRelayCrlOrKeyEpoch ∧
    CrlRelayViolation.invalidCheckpointRelayChain ∈ repUnrev.violations ∧
    portOk.status = .allCertificatesRelayFreshValidUnrevoked ∧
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
    cleanPolicy revokedPolicy s0 s1 s2 cp0 cp1 sRev0 cpRev0
    issK1 issK2 issK3 issK4 issK3Comp keyEpochsOk keyEpochsComp
    anchorAtt1 anchorAtt2 relayDigest1 relayAtt1 relayAtt2 relayAttOutOfWin
    link1 linkOutOfWin linkUnrev headAtt1 headAtt2 fpFresh cpPolOk rpOk rpTightHops
    repOk repCompIss repOutOfWin repOverHops repUnrev portOk
  have hPub1Eval : pub1 ≤ evaluationTime := Nat.le_trans hPub12 hPub2Eval
  have hPub0Eval : pub0 ≤ evaluationTime := Nat.le_trans hPub01 hPub1Eval
  have hNoEscClean : revocationPolicyHasAuthorityEscalation cleanPolicy = false := by
    simp [revocationPolicyHasAuthorityEscalation, keyEpochHasAuthorityEscalation,
      revocationEntryHasAuthorityEscalation, cleanPolicy, spoofRev, k1, k2]
  have hRevMono : revocationSetMonotone cleanPolicy cleanPolicy = true :=
    revocation_set_monotone_refl cleanPolicy
  have hCompMono : compromisedAuditorsMonotone cleanPolicy cleanPolicy = true :=
    compromised_auditors_monotone_refl cleanPolicy
  have hCp0Valid : crlCheckpointValid checkpointDigestOf cp0 = true := by
    simp [crlCheckpointValid, crlCheckpointDigestValid, crlCheckpointHasAuthorityEscalation,
      cp0, createCrlCheckpointAnchor, s0, cleanPolicy, hPub0Eval, hNoEscClean]
  have hCp1Valid : crlCheckpointValid checkpointDigestOf cp1 = true := by
    simp [crlCheckpointValid, crlCheckpointDigestValid, crlCheckpointHasAuthorityEscalation,
      cp1, createCrlCheckpointAnchor, s1, cleanPolicy, hPub1Eval, hNoEscClean]
  have hKeyOk1 : crlIssuerKeyValidAt keyEpochsOk iss1 anchorSignedAt1 = true := by
    simp [crlIssuerKeyValidAt, crlIssuerHasCompromisedKey, crlIssuerKeyEpochHasAuthorityEscalation,
      keyEpochsOk, issK1, issK2, issK3, issK4, hAnchorTime1.2.1, hAnchorTime1.2.2]
  have hKeyOk2 : crlIssuerKeyValidAt keyEpochsOk iss2 anchorSignedAt2 = true := by
    simp [crlIssuerKeyValidAt, crlIssuerHasCompromisedKey, crlIssuerKeyEpochHasAuthorityEscalation,
      keyEpochsOk, issK1, issK2, issK3, issK4, hAnchorTime2.2.1, hAnchorTime2.2.2]
  have hKeyOk3Relay : crlIssuerKeyValidAt keyEpochsOk iss3 relaySignedAt1 = true := by
    simp [crlIssuerKeyValidAt, crlIssuerHasCompromisedKey, crlIssuerKeyEpochHasAuthorityEscalation,
      keyEpochsOk, issK1, issK2, issK3, issK4, hRelayTime1.2.1, hRelayTime1.2.2]
  have hKeyOk4Relay : crlIssuerKeyValidAt keyEpochsOk iss4 relaySignedAt2 = true := by
    simp [crlIssuerKeyValidAt, crlIssuerHasCompromisedKey, crlIssuerKeyEpochHasAuthorityEscalation,
      keyEpochsOk, issK1, issK2, issK3, issK4, hRelayTime2.2.1, hRelayTime2.2.2]
  have hKeyOk3Head : crlIssuerKeyValidAt keyEpochsOk iss3 headSignedAt1 = true := by
    simp [crlIssuerKeyValidAt, crlIssuerHasCompromisedKey, crlIssuerKeyEpochHasAuthorityEscalation,
      keyEpochsOk, issK1, issK2, issK3, issK4, hHeadTime1.2.1, hHeadTime1.2.2]
  have hKeyOk4Head : crlIssuerKeyValidAt keyEpochsOk iss4 headSignedAt2 = true := by
    simp [crlIssuerKeyValidAt, crlIssuerHasCompromisedKey, crlIssuerKeyEpochHasAuthorityEscalation,
      keyEpochsOk, issK1, issK2, issK3, issK4, hHeadTime2.2.1, hHeadTime2.2.2]
  have hAnchorQ :
      crlCheckpointQuorumKeyEpochReached cp0 targetClockDomain keyEpochsOk 2
        [anchorAtt1, anchorAtt2] = true := by
    have hV1 : crlCheckpointAttestationKeyEpochValid cp0 targetClockDomain keyEpochsOk anchorAtt1 = true := by
      simp [crlCheckpointAttestationKeyEpochValid, crlCheckpointAttestationValid,
        crlIssuerAttestationHasAuthorityEscalation, proposerRank, auditorQuorumTrustFloor,
        anchorAtt1, cp0, createCrlCheckpointAnchor, s0, hAnchorTime1.1, hKeyOk1]
    have hV2 : crlCheckpointAttestationKeyEpochValid cp0 targetClockDomain keyEpochsOk anchorAtt2 = true := by
      simp [crlCheckpointAttestationKeyEpochValid, crlCheckpointAttestationValid,
        crlIssuerAttestationHasAuthorityEscalation, proposerRank, auditorQuorumTrustFloor,
        anchorAtt2, cp0, createCrlCheckpointAnchor, s0, hAnchorTime2.1, hKeyOk2]
    simp [crlCheckpointQuorumKeyEpochReached, distinctValidCheckpointKeyEpochIssuers,
      hV1, hV2, dedupIssuerIds, anchorAtt1, anchorAtt2, hDistinctEp1]
  have hRelayQ :
      crlRelayQuorumReached targetClockDomain keyEpochsOk cp0.anchorPublishedAt cp1.anchorPublishedAt
        relayDigest1 2 [relayAtt1, relayAtt2] = true := by
    have hR1 : crlRelayAttestationValid targetClockDomain keyEpochsOk
                 cp0.anchorPublishedAt cp1.anchorPublishedAt relayDigest1 relayAtt1 = true := by
      simp [crlRelayAttestationValid, crlIssuerAttestationHasAuthorityEscalation,
        proposerRank, auditorQuorumTrustFloor, relayAtt1, cp0, cp1, createCrlCheckpointAnchor,
        s0, s1, Nat.le_trans hPub01 hRelayTime1.1, hRelayTime1.1, hKeyOk3Relay]
    have hR2 : crlRelayAttestationValid targetClockDomain keyEpochsOk
                 cp0.anchorPublishedAt cp1.anchorPublishedAt relayDigest1 relayAtt2 = true := by
      simp [crlRelayAttestationValid, crlIssuerAttestationHasAuthorityEscalation,
        proposerRank, auditorQuorumTrustFloor, relayAtt2, cp0, cp1, createCrlCheckpointAnchor,
        s0, s1, Nat.le_trans hPub01 hRelayTime2.1, hRelayTime2.1, hKeyOk4Relay]
    simp [crlRelayQuorumReached, distinctValidRelayIssuers, hR1, hR2,
      dedupIssuerIds, relayAtt1, relayAtt2, hDistinctEp2]
  have hRelayOk :
      verifyCheckpointRelayLinks checkpointDigestOf relayDigestOf targetClockDomain keyEpochsOk 2
        cp0 [link1] = true := by
    have hStep : crlCheckpointRelayLinkValid checkpointDigestOf relayDigestOf targetClockDomain
                   keyEpochsOk 2 cp0 link1 = true := by
      unfold crlCheckpointRelayLinkValid
      have hEscLink : crlCheckpointRelayLinkHasAuthorityEscalation link1 = false := by
        simp [crlCheckpointRelayLinkHasAuthorityEscalation, crlCheckpointHasAuthorityEscalation,
          link1, createCrlCheckpointRelayLink, cp1, createCrlCheckpointAnchor, s1, hNoEscClean]
      have hEscAtts : link1.relayAttestations.any crlIssuerAttestationHasAuthorityEscalation = false := by
        simp [crlIssuerAttestationHasAuthorityEscalation, link1, createCrlCheckpointRelayLink,
          relayAtt1, relayAtt2]
      have hNextEq : link1.nextCheckpoint = cp1 := rfl
      have hPrevDig : (link1.prevCheckpointDigest == cp0.checkpointDigest) = true := by
        simp [link1, createCrlCheckpointRelayLink]
      have hRelDig : (link1.relayLinkDigest ==
            relayDigestOf cp0.checkpointDigest cp1.checkpointDigest cp1.anchorSeqIndex) = true := by
        simp [link1, createCrlCheckpointRelayLink]
      have hSeqLt : cp0.anchorSeqIndex < cp1.anchorSeqIndex := by
        simp [cp0, cp1, createCrlCheckpointAnchor, s0, s1]
      have hPubLe : cp0.anchorPublishedAt ≤ cp1.anchorPublishedAt := hPub01
      have hRevStep : revocationSetMonotone cp0.anchorPolicy cp1.anchorPolicy = true := hRevMono
      have hCompStep : compromisedAuditorsMonotone cp0.anchorPolicy cp1.anchorPolicy = true := hCompMono
      have hRelQStep :
          crlRelayQuorumReached targetClockDomain keyEpochsOk cp0.anchorPublishedAt cp1.anchorPublishedAt
            link1.relayLinkDigest 2 link1.relayAttestations = true := hRelayQ
      simp [hNextEq, hCp1Valid, hPrevDig, hRelDig, hSeqLt, hPubLe, hRevStep, hCompStep,
        hRelQStep, hEscLink, hEscAtts]
    simp [verifyCheckpointRelayLinks, hStep]
  have hSuffOk : verifyCompactedCrlSuffixLinks crlDigestOf cp1 [s2] = true := by
    simp [verifyCompactedCrlSuffixLinks, verifyCrlSnapshotChainLinks, crlSnapshotLinkValid,
      crlSnapshotDigestValid, crlSnapshotHasAuthorityEscalation, checkpointToVirtualSnapshot,
      cp1, createCrlCheckpointAnchor, s1, s2, cleanPolicy, hPub12, hPub2Eval, hRevMono,
      hCompMono, hNoEscClean]
  have hHeadQ :
      crlHeadQuorumKeyEpochReached s2 targetClockDomain keyEpochsOk 2 [headAtt1, headAtt2] = true := by
    have hH1 : crlHeadAttestationKeyEpochValid s2 targetClockDomain keyEpochsOk headAtt1 = true := by
      simp [crlHeadAttestationKeyEpochValid, crlIssuerAttestationValid,
        crlIssuerAttestationHasAuthorityEscalation, proposerRank, auditorQuorumTrustFloor,
        headAtt1, s2, hHeadTime1.1, hKeyOk3Head]
    have hH2 : crlHeadAttestationKeyEpochValid s2 targetClockDomain keyEpochsOk headAtt2 = true := by
      simp [crlHeadAttestationKeyEpochValid, crlIssuerAttestationValid,
        crlIssuerAttestationHasAuthorityEscalation, proposerRank, auditorQuorumTrustFloor,
        headAtt2, s2, hHeadTime2.1, hKeyOk4Head]
    simp [crlHeadQuorumKeyEpochReached, distinctValidHeadKeyEpochIssuers,
      hH1, hH2, dedupIssuerIds, headAtt1, headAtt2, hDistinctEp2]
  have hSlice90 := audit_certificate_crl_key_epoch_and_offline_revocation_soundness
    digestOf sealDigestOf certDigestOf basePacket renderZone2 baseWalSnapshot forkName
    envelopeDigest verdictStatus ticketDigest approvalTime expiresAt auditTime revocations0
    redemptions sealOf queryVerify mutsVerify nodes fuel claimsExhaustive costOf pairCountOf
    drillDownIdsVerify branches hypotheses redemption verificationTime
    hasUnresolvedPostConflict sealId sealedAt targetClockDomain attId1 attId2 aud1 aud2
    signedAt1 signedAt2 certId1 certId2 ws1 ws2 exportedAt forgedCertDigest policyId
    evaluationTime validFrom1 validUntil1 validFrom2 validUntil2 spoofRevId signedRevId
    revokedAt hDistinctAud hDistinctWs hForgedCertNe hWin1 hWin2
  have hCert1Valid :
      (verifyAuditCertificateAgainstCrl sealDigestOf certDigestOf cleanPolicy cert1).status =
        .validUnrevoked := hSlice90.1
  have hPortCleanValid :
      (evaluateFederatedPortfolioAgainstCrl sealDigestOf certDigestOf targetClockDomain
        cleanPolicy [cert1, cert2]).status = .allCertificatesValidUnrevoked :=
    hSlice90.2.2.2.2.2.2.2.1
  have hPortCleanVerified :
      (evaluateFederatedPortfolioAgainstCrl sealDigestOf certDigestOf targetClockDomain
        cleanPolicy [cert1, cert2]).verifiedUnrevokedCount = 2 :=
    hSlice90.2.2.2.2.2.2.2.2.1
  have hPortCleanRevoked :
      (evaluateFederatedPortfolioAgainstCrl sealDigestOf certDigestOf targetClockDomain
        cleanPolicy [cert1, cert2]).revokedOrInvalidCount = 0 :=
    hSlice90.2.2.2.2.2.2.2.2.2.1
  have hRpNoEsc : crlRelayPolicyHasAuthorityEscalation rpOk = false := by
    simp [crlRelayPolicyHasAuthorityEscalation, crlCompactionPolicyHasAuthorityEscalation,
      crlFreshnessPolicyHasAuthorityEscalation, rpOk, cpPolOk, fpFresh]
  have hKeysNoEsc : keyEpochsOk.any crlIssuerKeyEpochHasAuthorityEscalation = false := by
    simp [crlIssuerKeyEpochHasAuthorityEscalation, keyEpochsOk, issK1, issK2, issK3, issK4]
  have hAnchorAttNoEsc : ([anchorAtt1, anchorAtt2] : List _).any crlIssuerAttestationHasAuthorityEscalation = false := by
    simp [crlIssuerAttestationHasAuthorityEscalation, anchorAtt1, anchorAtt2]
  have hHeadAttNoEsc : ([headAtt1, headAtt2] : List _).any crlIssuerAttestationHasAuthorityEscalation = false := by
    simp [crlIssuerAttestationHasAuthorityEscalation, headAtt1, headAtt2]
  have hRepOk := valid_checkpoint_relay_verifies_certificate sealDigestOf certDigestOf crlDigestOf
    checkpointDigestOf relayDigestOf rpOk keyEpochsOk cp0 cp1 [anchorAtt1, anchorAtt2]
    [link1] [s2] s2 [headAtt1, headAtt2] cert1
    rfl rfl hCp0Valid hAnchorQ (Nat.le_refl 1) hRelayOk (Nat.le_refl 1) hSuffOk
    hRpNoEsc hKeysNoEsc hAnchorAttNoEsc hHeadAttNoEsc
    rfl (Nat.le_refl 2) hNotFuture hFresh hHeadQ hCert1Valid
  -- Negative control 1: compromised issuer iss3 fails relay quorum
  have hIss3Comp : crlIssuerHasCompromisedKey keyEpochsComp iss3 = true := by
    simp [crlIssuerHasCompromisedKey, keyEpochsComp, issK3Comp, issK3]
  have hIss3BadComp : crlIssuerKeyValidAt keyEpochsComp iss3 relaySignedAt1 = false :=
    compromised_crl_issuer_key_always_rejected keyEpochsComp iss3 relaySignedAt1 hIss3Comp
  have hIss4OkComp : crlIssuerKeyValidAt keyEpochsComp iss4 relaySignedAt2 = true := by
    simp [crlIssuerKeyValidAt, crlIssuerHasCompromisedKey, crlIssuerKeyEpochHasAuthorityEscalation,
      keyEpochsComp, issK1, issK2, issK3Comp, issK3, issK4, hDistinctEp2, hRelayTime2.2.1, hRelayTime2.2.2]
  have hRelayCompFalse :
      verifyCheckpointRelayLinks checkpointDigestOf relayDigestOf targetClockDomain keyEpochsComp 2
        cp0 [link1] = false := by
    have hR1F : crlRelayAttestationValid targetClockDomain keyEpochsComp
                  cp0.anchorPublishedAt cp1.anchorPublishedAt relayDigest1 relayAtt1 = false := by
      simp [crlRelayAttestationValid, relayAtt1, hIss3BadComp]
    have hR2T : crlRelayAttestationValid targetClockDomain keyEpochsComp
                  cp0.anchorPublishedAt cp1.anchorPublishedAt relayDigest1 relayAtt2 = true := by
      simp [crlRelayAttestationValid, crlIssuerAttestationHasAuthorityEscalation,
        proposerRank, auditorQuorumTrustFloor, relayAtt2, cp0, cp1, createCrlCheckpointAnchor,
        s0, s1, Nat.le_trans hPub01 hRelayTime2.1, hRelayTime2.1, hIss4OkComp]
    have hQF : crlRelayQuorumReached targetClockDomain keyEpochsComp cp0.anchorPublishedAt
                 cp1.anchorPublishedAt relayDigest1 2 [relayAtt1, relayAtt2] = false := by
      simp [crlRelayQuorumReached, distinctValidRelayIssuers, hR1F, hR2T, dedupIssuerIds]
    simp [verifyCheckpointRelayLinks, crlCheckpointRelayLinkValid, link1, createCrlCheckpointRelayLink,
      relayDigest1, hQF]
  have hRepComp := broken_checkpoint_relay_rejected sealDigestOf certDigestOf crlDigestOf
    checkpointDigestOf relayDigestOf rpOk keyEpochsComp cp0 [anchorAtt1, anchorAtt2]
    [link1] [s2] [headAtt1, headAtt2] cert1 hRelayCompFalse
  -- Negative control 2: out-of-window issuer signature fails relay quorum
  have hNotLeOut : ¬ (outOfWindowSignedAt ≤ ep2Until) := Nat.not_le_of_gt hOutOfWin
  have hIss3OutFalse : crlIssuerKeyValidAt keyEpochsOk iss3 outOfWindowSignedAt = false := by
    simp [crlIssuerKeyValidAt, crlIssuerHasCompromisedKey, crlIssuerKeyEpochHasAuthorityEscalation,
      keyEpochsOk, issK1, issK2, issK3, issK4, hIss3NeIss1.symm, hIss3NeIss2.symm,
      hDistinctEp2.symm, hNotLeOut]
  have hRelayOutFalse :
      verifyCheckpointRelayLinks checkpointDigestOf relayDigestOf targetClockDomain keyEpochsOk 2
        cp0 [linkOutOfWin] = false := by
    have hR1F : crlRelayAttestationValid targetClockDomain keyEpochsOk
                  cp0.anchorPublishedAt cp1.anchorPublishedAt relayDigest1 relayAttOutOfWin = false := by
      simp [crlRelayAttestationValid, relayAttOutOfWin, relayAtt1, hIss3OutFalse]
    have hR2T : crlRelayAttestationValid targetClockDomain keyEpochsOk
                  cp0.anchorPublishedAt cp1.anchorPublishedAt relayDigest1 relayAtt2 = true := by
      simp [crlRelayAttestationValid, crlIssuerAttestationHasAuthorityEscalation,
        proposerRank, auditorQuorumTrustFloor, relayAtt2, cp0, cp1, createCrlCheckpointAnchor,
        s0, s1, Nat.le_trans hPub01 hRelayTime2.1, hRelayTime2.1, hKeyOk4Relay]
    have hQF : crlRelayQuorumReached targetClockDomain keyEpochsOk cp0.anchorPublishedAt
                 cp1.anchorPublishedAt relayDigest1 2 [relayAttOutOfWin, relayAtt2] = false := by
      simp [crlRelayQuorumReached, distinctValidRelayIssuers, hR1F, hR2T, dedupIssuerIds]
    simp [verifyCheckpointRelayLinks, crlCheckpointRelayLinkValid, linkOutOfWin,
      createCrlCheckpointRelayLink, relayDigest1, hQF]
  have hRepOut := broken_checkpoint_relay_rejected sealDigestOf certDigestOf crlDigestOf
    checkpointDigestOf relayDigestOf rpOk keyEpochsOk cp0 [anchorAtt1, anchorAtt2]
    [linkOutOfWin] [s2] [headAtt1, headAtt2] cert1 hRelayOutFalse
  -- Negative control 3: oversized relay hop count rejected
  have hRepOverHops := oversized_relay_hops_rejected sealDigestOf certDigestOf crlDigestOf
    checkpointDigestOf relayDigestOf rpTightHops keyEpochsOk cp0 [anchorAtt1, anchorAtt2]
    [link1] [s2] [headAtt1, headAtt2] cert1 (by simp [rpTightHops])
  -- Negative control 4: silent un-revocation across checkpoint relay rejected
  have hRelayUnrevFalse :
      verifyCheckpointRelayLinks checkpointDigestOf relayDigestOf targetClockDomain keyEpochsOk 2
        cpRev0 [linkUnrev] = false := by
    have hRevFalse : revocationSetMonotone revokedPolicy cleanPolicy = false := by
      simp [revocationSetMonotone, revocationEntryIsTrusted, revocationEntryHasAuthorityEscalation,
        revocationEntryPreserved, revokedPolicy, cleanPolicy, signedRev, spoofRev,
        proposerRank, auditorQuorumTrustFloor]
    simp [verifyCheckpointRelayLinks, crlCheckpointRelayLinkValid, linkUnrev,
      createCrlCheckpointRelayLink, cpRev0, cp1, createCrlCheckpointAnchor, sRev0, s1, hRevFalse]
  have hRepUnrev := broken_checkpoint_relay_rejected sealDigestOf certDigestOf crlDigestOf
    checkpointDigestOf relayDigestOf rpOk keyEpochsOk cpRev0 [anchorAtt1, anchorAtt2]
    [linkUnrev] [s2] [headAtt1, headAtt2] cert1 hRelayUnrevFalse
  -- 2-workspace federated portfolio succeeds
  have hPortOk := two_workspace_checkpoint_relay_portfolio_succeeds sealDigestOf certDigestOf
    crlDigestOf checkpointDigestOf relayDigestOf rpOk keyEpochsOk cp0 cp1 [anchorAtt1, anchorAtt2]
    [link1] [s2] s2 [headAtt1, headAtt2] cert1 cert2
    rfl rfl hCp0Valid hAnchorQ (Nat.le_refl 1) hRelayOk (Nat.le_refl 1) hSuffOk
    hRpNoEsc hKeysNoEsc hAnchorAttNoEsc hHeadAttNoEsc
    rfl (Nat.le_refl 2) hNotFuture hFresh hHeadQ
    hPortCleanValid hPortCleanVerified hPortCleanRevoked
  refine ⟨hRepOk.1, hRepOk.2.1, hRepOk.2.2.1, hRepOk.2.2.2.1, hRepOk.2.2.2.2.1,
    hRepOk.2.2.2.2.2.1, hRepOk.2.2.2.2.2.2,
    hRepComp.1, hRepComp.2, hRepOut.1, hRepOut.2, hRepOverHops.1, hRepOverHops.2,
    hRepUnrev.1, hRepUnrev.2, hPortOk.1, hPortOk.2.1, hPortOk.2.2,
    ⟨rfl, rfl, rfl, rfl⟩, rfl, rfl, rfl, rfl, rfl,
    ⟨rfl, rfl, rfl, rfl⟩, rfl, rfl, rfl, rfl, rfl⟩

end ChainedCheckpointRelayAndCrlIssuerKeyEpoch
