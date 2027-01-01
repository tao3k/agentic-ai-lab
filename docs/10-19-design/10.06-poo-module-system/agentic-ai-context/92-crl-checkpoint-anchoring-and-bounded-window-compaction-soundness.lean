-- SPDX-FileCopyrightText: 2026 tao3k team and Contributors
-- SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

import «91-signed-crl-snapshot-chain-and-freshness-monotonicity-soundness»

/-!
# Slice 92: CRL Checkpoint Anchoring & Bounded-Window Snapshot Compaction
# (`O(window)` Offline Verification with Monotonic Revocation Continuity)

Formal-Model-First compaction protocol for long-running air-gapped zero-WAL
audit verifiers, built directly on top of Slice 91's `CrlSnapshotEntry`,
`verifyCrlSnapshotChainLinks`, `revocationSetMonotone`, and
`compromisedAuditorsMonotone`:

1. **Signed CRL Checkpoint Anchor (`CrlCheckpointAnchor`)**:
   - Compresses an arbitrarily long valid genesis-to-`k` CRL chain prefix
     `[s_0, ..., s_k]` into a compact content-addressed checkpoint anchor
     capturing `(anchorSnapshotId, anchorSeqIndex, anchorSnapshotDigest,
     anchorPublishedAt, anchorPolicy, checkpointDigest)` attested by at least
     `requiredCheckpointQuorum > 0` distinct `.signedAttestation` issuers.
   - Eliminates `O(N)` full-genesis replay for air-gapped verifiers while
     preserving anti-rollback sequence floors and freshness windows.

2. **Bounded-Window Suffix Chain & Transitive Monotonicity Theorems**:
   - A compacted verifier checks ONLY the signed checkpoint anchor plus a
     bounded suffix `suffix` with `suffix.length ≤ maxSuffixWindowLength`,
     using Slice 91's exact `verifyCrlSnapshotChainLinks` anchored at
     `checkpointToVirtualSnapshot cp`.
   - Proves **General Compaction Preservation (`compaction_preserves_chain_validity`)**:
     splitting any valid genesis-to-head CRL chain `prefix ++ suffix` at the
     head of `prefix` yields a valid compacted window whose effective head
     policy is identical to the full chain's head.
   - Proves **Transitive Revocation & Compromise Monotonicity**
     (`compacted_suffix_preserves_revocation_monotonicity`,
      `compacted_suffix_preserves_compromise_monotonicity`):
     every trusted revocation and every `compromisedRevoked` auditor present
     at the checkpoint anchor MUST remain present at the compacted head across
     any suffix length.

3. **Adversarial Rejection & Zero-Authority Invariant**:
   - Rejects forged checkpoint digests, insufficient/low-trust checkpoint
     issuer quorums, oversized suffix windows (`suffix.length > maxSuffixWindowLength`),
     silent un-revocation or key rehabilitation across the checkpoint boundary,
     sequence rollbacks, and stale heads, while unconditionally enforcing
     `NonAuthoritative` and `walMutated = false`.
-/

namespace CrlCheckpointAnchoringAndBoundedWindowCompaction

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

private theorem append_eq_nil_iff {α : Type} (xs ys : List α) :
    xs ++ ys = [] ↔ xs = [] ∧ ys = [] := by
  cases xs <;> simp

private theorem mem_append_left_of_mem {α : Type} {a : α} {xs ys : List α}
    (h : a ∈ xs) : a ∈ xs ++ ys :=
  List.mem_append.mpr (Or.inl h)

private theorem mem_append_right_of_mem {α : Type} {a : α} {xs ys : List α}
    (h : a ∈ ys) : a ∈ xs ++ ys :=
  List.mem_append.mpr (Or.inr h)

/-! ## Part 1: Signed CRL Checkpoint Anchors & Compaction Policy -/

/-- Compact content-addressed checkpoint summarizing a valid genesis-to-`k`
    CRL snapshot chain prefix. -/
structure CrlCheckpointAnchor (CpId SnapId RevId CId AudId DId : Type) where
  checkpointId : CpId
  anchorSnapshotId : SnapId
  anchorSeqIndex : Nat
  anchorSnapshotDigest : DId
  anchorPublishedAt : Nat
  anchorPolicy : AuditRevocationPolicyBundle RevId CId AudId DId
  checkpointDigest : DId
  actionAuthorized : Bool := false
  followUpAutoAuthorized : Bool := false
  retroactiveHypothesisAuthenticated : Bool := false
  runtimeExecuted : Bool := false
  walMutated : Bool := false
  deriving DecidableEq

/-- Offline compaction & freshness policy enforced by the bounded-window
    zero-WAL verifier. -/
structure CrlCompactionPolicy where
  freshness : CrlFreshnessPolicy
  requiredCheckpointQuorum : Nat
  maxSuffixWindowLength : Nat
  actionAuthorized : Bool := false
  followUpAutoAuthorized : Bool := false
  retroactiveHypothesisAuthenticated : Bool := false
  runtimeExecuted : Bool := false
  walMutated : Bool := false
  deriving DecidableEq

/-- Fail-closed violation taxonomy for checkpoint-anchored compacted CRL checks. -/
inductive CrlCompactionViolation where
  | invalidCrlCheckpointAnchor
  | checkpointQuorumBelowThreshold
  | suffixWindowExceedsMaxLength
  | invalidCompactedSuffixChain
  | compactionPolicyAuthorityEscalation
  | checkpointAttestationAuthorityEscalation
  | headIssuerAttestationAuthorityEscalation
  | crlClockDomainMismatch
  | crlSequenceRollbackDetected
  | crlSnapshotFromFuture
  | crlSnapshotStale
  | headIssuerQuorumBelowThreshold
  | certificateCrlVerificationFailed
  | federatedPortfolioCrlVerificationFailed
  deriving DecidableEq, Repr

/-- Status of single-certificate verification against a checkpoint-anchored
    bounded-window compacted CRL. -/
inductive CompactedCrlCertificateStatus where
  | validCompactedFreshUnrevoked
  | rejectedByCompactedCrlOrFreshness
  deriving DecidableEq, Repr

/-- Status of federated portfolio verification against a checkpoint-anchored
    bounded-window compacted CRL. -/
inductive CompactedCrlFederatedPortfolioStatus where
  | allCertificatesCompactedFreshValidUnrevoked
  | portfolioRejectedByCompactedCrlOrFreshness
  deriving DecidableEq, Repr

/-- Whether a checkpoint anchor or its embedded policy claims forbidden authority. -/
def crlCheckpointHasAuthorityEscalation {CpId SnapId RevId CId AudId DId : Type}
    (cp : CrlCheckpointAnchor CpId SnapId RevId CId AudId DId) : Bool :=
  cp.actionAuthorized ||
  cp.followUpAutoAuthorized ||
  cp.retroactiveHypothesisAuthenticated ||
  cp.runtimeExecuted ||
  cp.walMutated ||
  revocationPolicyHasAuthorityEscalation cp.anchorPolicy

/-- Whether a compaction policy (or its embedded freshness policy) claims
    forbidden authority. -/
def crlCompactionPolicyHasAuthorityEscalation (cpPol : CrlCompactionPolicy) : Bool :=
  cpPol.actionAuthorized ||
  cpPol.followUpAutoAuthorized ||
  cpPol.retroactiveHypothesisAuthenticated ||
  cpPol.runtimeExecuted ||
  cpPol.walMutated ||
  crlFreshnessPolicyHasAuthorityEscalation cpPol.freshness

/-- Canonical projection from a checkpoint anchor to the virtual `CrlSnapshotEntry`
    used to anchor Slice 91's `verifyCrlSnapshotChainLinks`. -/
def checkpointToVirtualSnapshot {CpId SnapId RevId CId AudId DId : Type}
    (cp : CrlCheckpointAnchor CpId SnapId RevId CId AudId DId) :
    CrlSnapshotEntry SnapId RevId CId AudId DId :=
  { snapshotId := cp.anchorSnapshotId
    crlSeqIndex := cp.anchorSeqIndex
    prevSnapshotDigest := none
    snapshotDigest := cp.anchorSnapshotDigest
    publishedAt := cp.anchorPublishedAt
    policy := cp.anchorPolicy
    actionAuthorized := false
    followUpAutoAuthorized := false
    retroactiveHypothesisAuthenticated := false
    runtimeExecuted := false
    walMutated := false }

/-- Construct a canonical checkpoint anchor from any CRL snapshot entry. -/
def createCrlCheckpointAnchor {CpId SnapId RevId CId AudId DId : Type}
    (checkpointDigestOf :
      Nat → DId → Nat → AuditRevocationPolicyBundle RevId CId AudId DId → DId)
    (checkpointId : CpId)
    (anchor : CrlSnapshotEntry SnapId RevId CId AudId DId) :
    CrlCheckpointAnchor CpId SnapId RevId CId AudId DId :=
  { checkpointId := checkpointId
    anchorSnapshotId := anchor.snapshotId
    anchorSeqIndex := anchor.crlSeqIndex
    anchorSnapshotDigest := anchor.snapshotDigest
    anchorPublishedAt := anchor.publishedAt
    anchorPolicy := anchor.policy
    checkpointDigest :=
      checkpointDigestOf anchor.crlSeqIndex anchor.snapshotDigest anchor.publishedAt anchor.policy
    actionAuthorized := false
    followUpAutoAuthorized := false
    retroactiveHypothesisAuthenticated := false
    runtimeExecuted := false
    walMutated := false }

/-- Whether a checkpoint anchor's digest matches the canonical checkpoint digest. -/
def crlCheckpointDigestValid {CpId SnapId RevId CId AudId DId : Type} [DecidableEq DId]
    (checkpointDigestOf :
      Nat → DId → Nat → AuditRevocationPolicyBundle RevId CId AudId DId → DId)
    (cp : CrlCheckpointAnchor CpId SnapId RevId CId AudId DId) : Bool :=
  cp.checkpointDigest ==
    checkpointDigestOf cp.anchorSeqIndex cp.anchorSnapshotDigest cp.anchorPublishedAt cp.anchorPolicy

/-- Structural integrity invariant for a CRL checkpoint anchor. -/
def crlCheckpointValid {CpId SnapId RevId CId AudId DId : Type} [DecidableEq DId]
    (checkpointDigestOf :
      Nat → DId → Nat → AuditRevocationPolicyBundle RevId CId AudId DId → DId)
    (cp : CrlCheckpointAnchor CpId SnapId RevId CId AudId DId) : Bool :=
  decide (cp.anchorPublishedAt ≤ cp.anchorPolicy.evaluationTime) &&
  crlCheckpointDigestValid checkpointDigestOf cp &&
  !crlCheckpointHasAuthorityEscalation cp

/-- Whether a signed issuer attestation validly endorses checkpoint anchor `cp`
    in `targetClockDomain`. -/
def crlCheckpointAttestationValid {CpId SnapId RevId CId AudId IssAttId IssId DId : Type}
    [DecidableEq DId]
    (cp : CrlCheckpointAnchor CpId SnapId RevId CId AudId DId)
    (targetClockDomain : String)
    (a : CrlIssuerAttestation IssAttId IssId DId) : Bool :=
  decide (proposerRank a.issuerRole ≥ auditorQuorumTrustFloor) &&
  a.signedSnapshotDigest == cp.checkpointDigest &&
  a.clockDomain == targetClockDomain &&
  decide (cp.anchorPublishedAt ≤ a.signedAt) &&
  !crlIssuerAttestationHasAuthorityEscalation a

/-- Deduplicated distinct valid CRL issuer IDs endorsing checkpoint anchor `cp`. -/
def distinctValidCheckpointIssuers {CpId SnapId RevId CId AudId IssAttId IssId DId : Type}
    [DecidableEq IssId] [DecidableEq DId]
    (cp : CrlCheckpointAnchor CpId SnapId RevId CId AudId DId)
    (targetClockDomain : String)
    (attestations : List (CrlIssuerAttestation IssAttId IssId DId)) : List IssId :=
  dedupIssuerIds
    ((attestations.filter (crlCheckpointAttestationValid cp targetClockDomain)).map (·.issuerId))

/-- Whether checkpoint anchor `cp` reaches the required distinct signed-issuer quorum. -/
def crlCheckpointQuorumReached {CpId SnapId RevId CId AudId IssAttId IssId DId : Type}
    [DecidableEq IssId] [DecidableEq DId]
    (cp : CrlCheckpointAnchor CpId SnapId RevId CId AudId DId)
    (targetClockDomain : String)
    (requiredQuorum : Nat)
    (attestations : List (CrlIssuerAttestation IssAttId IssId DId)) : Bool :=
  decide (requiredQuorum > 0) &&
  decide ((distinctValidCheckpointIssuers cp targetClockDomain attestations).length ≥ requiredQuorum)

/-- Effective head snapshot of a compacted CRL window (either the last suffix
    entry, or the checkpoint's virtual snapshot when `suffix = []`). -/
def compactedCrlHead {CpId SnapId RevId CId AudId DId : Type}
    (cp : CrlCheckpointAnchor CpId SnapId RevId CId AudId DId)
    (suffix : List (CrlSnapshotEntry SnapId RevId CId AudId DId)) :
    CrlSnapshotEntry SnapId RevId CId AudId DId :=
  match crlChainHead suffix with
  | none => checkpointToVirtualSnapshot cp
  | some h => h

/-- Verify every link in `suffix` starting from checkpoint anchor `cp`. -/
def verifyCompactedCrlSuffixLinks {CpId SnapId RevId CId AudId DId : Type}
    [DecidableEq RevId] [DecidableEq CId] [DecidableEq AudId] [DecidableEq DId]
    (crlDigestOf :
      Option DId → Nat → Nat → AuditRevocationPolicyBundle RevId CId AudId DId → DId)
    (cp : CrlCheckpointAnchor CpId SnapId RevId CId AudId DId)
    (suffix : List (CrlSnapshotEntry SnapId RevId CId AudId DId)) : Bool :=
  verifyCrlSnapshotChainLinks crlDigestOf (checkpointToVirtualSnapshot cp) suffix

/-- Verify a checkpoint-anchored bounded-window compacted CRL suffix. -/
def verifyCompactedCrlWindow {CpId SnapId RevId CId AudId DId : Type}
    [DecidableEq RevId] [DecidableEq CId] [DecidableEq AudId] [DecidableEq DId]
    (crlDigestOf :
      Option DId → Nat → Nat → AuditRevocationPolicyBundle RevId CId AudId DId → DId)
    (checkpointDigestOf :
      Nat → DId → Nat → AuditRevocationPolicyBundle RevId CId AudId DId → DId)
    (cp : CrlCheckpointAnchor CpId SnapId RevId CId AudId DId)
    (suffix : List (CrlSnapshotEntry SnapId RevId CId AudId DId))
    (maxSuffixWindowLength : Nat) : Bool :=
  crlCheckpointValid checkpointDigestOf cp &&
  decide (suffix.length ≤ maxSuffixWindowLength) &&
  verifyCompactedCrlSuffixLinks crlDigestOf cp suffix

/-! ## Part 2: General Algebraic Compaction & Transitive Monotonicity Proofs -/

/-- Any non-empty list has a `some` head under `crlChainHead`. -/
theorem crl_chain_head_cons_ne_none {α : Type} :
    ∀ (x : α) (xs : List α), ∃ h, crlChainHead (x :: xs) = some h
  | x, [] => ⟨x, rfl⟩
  | x, y :: ys => by
      rcases crl_chain_head_cons_ne_none y ys with ⟨h, hh⟩
      exact ⟨h, by simpa [crlChainHead] using hh⟩

/-- `crlChainHead` distributes over list append when the suffix is non-empty or empty. -/
theorem crl_chain_head_append {α : Type} :
    ∀ (xs ys : List α),
      crlChainHead (xs ++ ys) =
        match crlChainHead ys with
        | none => crlChainHead xs
        | some h => some h
  | [], ys => by
      cases hY : crlChainHead ys with
      | none => simp [crlChainHead, hY]
      | some h => simp [hY]
  | [x], [] => by simp [crlChainHead]
  | [x], y :: ys => by
      rcases crl_chain_head_cons_ne_none y ys with ⟨h, hh⟩
      simp [crlChainHead, hh]
  | x :: x' :: xs, ys => by
      have ih := crl_chain_head_append (x' :: xs) ys
      simpa [crlChainHead] using ih

/-- `crlSnapshotLinkValid` depends only on `(crlSeqIndex, snapshotDigest, publishedAt, policy)`
    of its predecessor `prev`. -/
theorem crl_snapshot_link_valid_eq_of_fields {SnapId RevId CId AudId DId : Type}
    [DecidableEq RevId] [DecidableEq CId] [DecidableEq AudId] [DecidableEq DId]
    (crlDigestOf :
      Option DId → Nat → Nat → AuditRevocationPolicyBundle RevId CId AudId DId → DId)
    (p1 p2 cur : CrlSnapshotEntry SnapId RevId CId AudId DId)
    (hSeq : p1.crlSeqIndex = p2.crlSeqIndex)
    (hDig : p1.snapshotDigest = p2.snapshotDigest)
    (hPub : p1.publishedAt = p2.publishedAt)
    (hPol : p1.policy = p2.policy) :
    crlSnapshotLinkValid crlDigestOf p1 cur = crlSnapshotLinkValid crlDigestOf p2 cur := by
  simp [crlSnapshotLinkValid, hSeq, hDig, hPub, hPol]

/-- `verifyCrlSnapshotChainLinks` depends only on `(crlSeqIndex, snapshotDigest, publishedAt, policy)`
    of its starting predecessor `prev`. -/
theorem verify_links_eq_of_prev_fields {SnapId RevId CId AudId DId : Type}
    [DecidableEq RevId] [DecidableEq CId] [DecidableEq AudId] [DecidableEq DId]
    (crlDigestOf :
      Option DId → Nat → Nat → AuditRevocationPolicyBundle RevId CId AudId DId → DId)
    (p1 p2 : CrlSnapshotEntry SnapId RevId CId AudId DId)
    (hSeq : p1.crlSeqIndex = p2.crlSeqIndex)
    (hDig : p1.snapshotDigest = p2.snapshotDigest)
    (hPub : p1.publishedAt = p2.publishedAt)
    (hPol : p1.policy = p2.policy) :
    ∀ (suffix : List (CrlSnapshotEntry SnapId RevId CId AudId DId)),
      verifyCrlSnapshotChainLinks crlDigestOf p1 suffix =
      verifyCrlSnapshotChainLinks crlDigestOf p2 suffix
  | [] => rfl
  | cur :: rest => by
      simp only [verifyCrlSnapshotChainLinks]
      rw [crl_snapshot_link_valid_eq_of_fields crlDigestOf p1 p2 cur hSeq hDig hPub hPol]

/-- Splitting a verified chain link sequence at any boundary preserves validity
    on both prefix and suffix. -/
theorem verify_links_append {SnapId RevId CId AudId DId : Type}
    [DecidableEq RevId] [DecidableEq CId] [DecidableEq AudId] [DecidableEq DId]
    (crlDigestOf :
      Option DId → Nat → Nat → AuditRevocationPolicyBundle RevId CId AudId DId → DId) :
    ∀ (prev : CrlSnapshotEntry SnapId RevId CId AudId DId)
      (xs ys : List (CrlSnapshotEntry SnapId RevId CId AudId DId)),
      verifyCrlSnapshotChainLinks crlDigestOf prev (xs ++ ys) =
        (verifyCrlSnapshotChainLinks crlDigestOf prev xs &&
         verifyCrlSnapshotChainLinks crlDigestOf
           (match crlChainHead xs with | none => prev | some h => h) ys)
  | prev, [], ys => by simp [verifyCrlSnapshotChainLinks, crlChainHead]
  | prev, x :: xs, ys => by
      have ih := verify_links_append crlDigestOf x xs ys
      cases xs with
      | nil => simp [verifyCrlSnapshotChainLinks, crlChainHead]
      | cons x' xs' =>
          rcases crl_chain_head_cons_ne_none x' xs' with ⟨h, hh⟩
          change (crlSnapshotLinkValid crlDigestOf prev x &&
                  verifyCrlSnapshotChainLinks crlDigestOf x ((x' :: xs') ++ ys)) =
                 ((crlSnapshotLinkValid crlDigestOf prev x &&
                   verifyCrlSnapshotChainLinks crlDigestOf x (x' :: xs')) &&
                  verifyCrlSnapshotChainLinks crlDigestOf
                    (match crlChainHead (x' :: xs') with | none => prev | some h => h) ys)
          rw [ih, hh, Bool.and_assoc]

/-- Every entry in a verified CRL chain satisfies `publishedAt ≤ policy.evaluationTime`
    and zero authority escalation, in particular its head. -/
theorem verify_links_head_invariant {SnapId RevId CId AudId DId : Type}
    [DecidableEq RevId] [DecidableEq CId] [DecidableEq AudId] [DecidableEq DId]
    (crlDigestOf :
      Option DId → Nat → Nat → AuditRevocationPolicyBundle RevId CId AudId DId → DId) :
    ∀ (prev : CrlSnapshotEntry SnapId RevId CId AudId DId)
      (xs : List (CrlSnapshotEntry SnapId RevId CId AudId DId)),
      prev.publishedAt ≤ prev.policy.evaluationTime →
      crlSnapshotHasAuthorityEscalation prev = false →
      verifyCrlSnapshotChainLinks crlDigestOf prev xs = true →
      let h := match crlChainHead xs with | none => prev | some e => e
      h.publishedAt ≤ h.policy.evaluationTime ∧
      crlSnapshotHasAuthorityEscalation h = false
  | prev, [], hPub, hNoEsc, _ => by
      simpa [crlChainHead] using And.intro hPub hNoEsc
  | prev, x :: xs, _, _, hLinks => by
      have hSplit :
          crlSnapshotLinkValid crlDigestOf prev x = true ∧
          verifyCrlSnapshotChainLinks crlDigestOf x xs = true := by
        simpa [verifyCrlSnapshotChainLinks, Bool.and_eq_true] using hLinks
      rcases hSplit with ⟨hLink, hRest⟩
      simp only [crlSnapshotLinkValid, Bool.and_eq_true, decide_eq_true_eq,
        Bool.not_eq_true'] at hLink
      rcases hLink with ⟨⟨⟨⟨⟨⟨⟨⟨_, _⟩, _⟩, _⟩, hXPub⟩, _⟩, _⟩, _⟩, hXNoEsc⟩
      cases xs with
      | nil => simpa [crlChainHead] using And.intro hXPub hXNoEsc
      | cons x' xs' =>
          rcases crl_chain_head_cons_ne_none x' xs' with ⟨h, hh⟩
          have ih := verify_links_head_invariant crlDigestOf x (x' :: xs') hXPub hXNoEsc hRest
          simpa [crlChainHead, hh] using ih

/-- **General Compaction Preservation Theorem**:
    Given ANY valid genesis-to-head CRL chain `(g :: prefixTail) ++ suffix`,
    creating a canonical checkpoint anchor `cp` at the head `anchor` of `g :: prefixTail`
    produces a valid compacted bounded window whenever `suffix.length ≤ maxWindow`,
    AND the effective head policy/metadata of `(cp, suffix)` equals the full chain's head! -/
theorem compaction_preserves_chain_validity
    {CpId SnapId RevId CId AudId DId : Type}
    [DecidableEq RevId] [DecidableEq CId] [DecidableEq AudId] [DecidableEq DId]
    (crlDigestOf :
      Option DId → Nat → Nat → AuditRevocationPolicyBundle RevId CId AudId DId → DId)
    (checkpointDigestOf :
      Nat → DId → Nat → AuditRevocationPolicyBundle RevId CId AudId DId → DId)
    (cpId : CpId)
    (g : CrlSnapshotEntry SnapId RevId CId AudId DId)
    (prefixTail suffix : List (CrlSnapshotEntry SnapId RevId CId AudId DId))
    (maxWindow : Nat)
    (hFull : verifyCrlSnapshotChain crlDigestOf ((g :: prefixTail) ++ suffix) = true)
    (hWin : suffix.length ≤ maxWindow) :
    let anchor := match crlChainHead prefixTail with | none => g | some h => h
    let cp := createCrlCheckpointAnchor checkpointDigestOf cpId anchor
    verifyCompactedCrlWindow crlDigestOf checkpointDigestOf cp suffix maxWindow = true ∧
    (compactedCrlHead cp suffix).policy =
      (match crlChainHead ((g :: prefixTail) ++ suffix) with | none => g | some h => h).policy ∧
    (compactedCrlHead cp suffix).crlSeqIndex =
      (match crlChainHead ((g :: prefixTail) ++ suffix) with | none => g | some h => h).crlSeqIndex ∧
    (compactedCrlHead cp suffix).snapshotDigest =
      (match crlChainHead ((g :: prefixTail) ++ suffix) with | none => g | some h => h).snapshotDigest ∧
    (compactedCrlHead cp suffix).publishedAt =
      (match crlChainHead ((g :: prefixTail) ++ suffix) with | none => g | some h => h).publishedAt := by
  intro anchor cp
  simp only [List.cons_append, verifyCrlSnapshotChain, Bool.and_eq_true] at hFull
  rcases hFull with ⟨hGen, hAllLinks⟩
  rw [verify_links_append] at hAllLinks
  simp only [Bool.and_eq_true] at hAllLinks
  rcases hAllLinks with ⟨hPrefLinks, hSuffLinks⟩
  simp only [crlGenesisValid, Bool.and_eq_true, decide_eq_true_eq, Bool.not_eq_true'] at hGen
  rcases hGen with ⟨⟨⟨⟨_, _⟩, hGPub⟩, _⟩, hGNoEsc⟩
  have hAnchorInv :=
    verify_links_head_invariant crlDigestOf g prefixTail hGPub hGNoEsc hPrefLinks
  have hAnchorPub : anchor.publishedAt ≤ anchor.policy.evaluationTime := hAnchorInv.1
  have hAnchorNoEsc : crlSnapshotHasAuthorityEscalation anchor = false := hAnchorInv.2
  have hAnchorPolNoEsc : revocationPolicyHasAuthorityEscalation anchor.policy = false := by
    simp only [crlSnapshotHasAuthorityEscalation, Bool.or_eq_false_iff] at hAnchorNoEsc
    exact hAnchorNoEsc.2
  have hCpValid : crlCheckpointValid checkpointDigestOf cp = true := by
    simp [cp, createCrlCheckpointAnchor, crlCheckpointValid, crlCheckpointDigestValid,
      crlCheckpointHasAuthorityEscalation, hAnchorPub, hAnchorPolNoEsc]
  have hSuffEq :
      verifyCompactedCrlSuffixLinks crlDigestOf cp suffix = true := by
    unfold verifyCompactedCrlSuffixLinks
    rw [verify_links_eq_of_prev_fields crlDigestOf (checkpointToVirtualSnapshot cp) anchor
      rfl rfl rfl rfl suffix]
    exact hSuffLinks
  have hWindowOk :
      verifyCompactedCrlWindow crlDigestOf checkpointDigestOf cp suffix maxWindow = true := by
    simp [verifyCompactedCrlWindow, hCpValid, hWin, hSuffEq]
  have hHeadEq :
      crlChainHead ((g :: prefixTail) ++ suffix) =
        match crlChainHead suffix with
        | none => some anchor
        | some h => some h := by
    rw [crl_chain_head_append]
    cases hS : crlChainHead suffix with
    | none =>
        cases hPT : prefixTail with
        | nil => simp [anchor, crlChainHead, hPT]
        | cons x xs =>
            rcases crl_chain_head_cons_ne_none x xs with ⟨h, hh⟩
            simp [anchor, crlChainHead, hPT, hh]
    | some h => simp
  have hHeadFields :
      (compactedCrlHead cp suffix).policy =
        (match crlChainHead ((g :: prefixTail) ++ suffix) with | none => g | some h => h).policy ∧
      (compactedCrlHead cp suffix).crlSeqIndex =
        (match crlChainHead ((g :: prefixTail) ++ suffix) with | none => g | some h => h).crlSeqIndex ∧
      (compactedCrlHead cp suffix).snapshotDigest =
        (match crlChainHead ((g :: prefixTail) ++ suffix) with | none => g | some h => h).snapshotDigest ∧
      (compactedCrlHead cp suffix).publishedAt =
        (match crlChainHead ((g :: prefixTail) ++ suffix) with | none => g | some h => h).publishedAt := by
    rw [hHeadEq]
    cases hS : crlChainHead suffix with
    | none =>
        simp [compactedCrlHead, hS, checkpointToVirtualSnapshot, cp, createCrlCheckpointAnchor]
    | some h =>
        simp [compactedCrlHead, hS]
  exact ⟨hWindowOk, hHeadFields.1, hHeadFields.2.1, hHeadFields.2.2.1, hHeadFields.2.2.2⟩

/-- Transitivity of `revocationSetMonotone`. -/
theorem revocation_set_monotone_trans {RevId CId AudId DId : Type}
    [DecidableEq RevId] [DecidableEq CId] [DecidableEq DId]
    (p1 p2 p3 : AuditRevocationPolicyBundle RevId CId AudId DId)
    (h12 : revocationSetMonotone p1 p2 = true)
    (h23 : revocationSetMonotone p2 p3 = true) :
    revocationSetMonotone p1 p3 = true := by
  simp only [revocationSetMonotone, List.all_eq_true] at h12 h23 ⊢
  intro r hr1
  have hr12 := h12 r hr1
  simp only [Bool.or_eq_true, Bool.not_eq_true'] at hr12 ⊢
  cases hr12 with
  | inl hUntrusted => exact Or.inl hUntrusted
  | inr hPres12 =>
      right
      simp only [revocationEntryPreserved, List.any_eq_true, Bool.and_eq_true, beq_iff_eq] at hPres12 ⊢
      rcases hPres12 with ⟨r2, hr2Mem, ⟨⟨⟨hR2Trust, hR2Id⟩, hR2Cert⟩, hR2Dig⟩⟩
      have hr23 := h23 r2 hr2Mem
      simp only [Bool.or_eq_true, Bool.not_eq_true', hR2Trust] at hr23
      rcases hr23 with hContra | hPres23
      · cases hContra
      · simp only [revocationEntryPreserved, List.any_eq_true, Bool.and_eq_true, beq_iff_eq] at hPres23
        rcases hPres23 with ⟨r3, hr3Mem, ⟨⟨⟨hR3Trust, hR3Id⟩, hR3Cert⟩, hR3Dig⟩⟩
        exact ⟨r3, hr3Mem, ⟨⟨⟨hR3Trust, hR3Id.trans hR2Id⟩, hR3Cert.trans hR2Cert⟩, hR3Dig.trans hR2Dig⟩⟩

/-- Reflexivity of `revocationSetMonotone`. -/
theorem revocation_set_monotone_refl {RevId CId AudId DId : Type}
    [DecidableEq RevId] [DecidableEq CId] [DecidableEq DId]
    (p : AuditRevocationPolicyBundle RevId CId AudId DId) :
    revocationSetMonotone p p = true := by
  simp only [revocationSetMonotone, List.all_eq_true]
  intro r hr
  cases hT : revocationEntryIsTrusted r with
  | false => simp
  | true =>
      simp only [Bool.not_true, Bool.false_or, revocationEntryPreserved, List.any_eq_true,
        Bool.and_eq_true, beq_iff_eq]
      exact ⟨r, hr, ⟨⟨⟨hT, rfl⟩, rfl⟩, rfl⟩⟩

/-- Transitivity of `compromisedAuditorsMonotone`. -/
theorem compromised_auditors_monotone_trans {RevId CId AudId DId : Type}
    [DecidableEq AudId]
    (p1 p2 p3 : AuditRevocationPolicyBundle RevId CId AudId DId)
    (h12 : compromisedAuditorsMonotone p1 p2 = true)
    (h23 : compromisedAuditorsMonotone p2 p3 = true) :
    compromisedAuditorsMonotone p1 p3 = true := by
  simp only [compromisedAuditorsMonotone, List.all_eq_true] at h12 h23 ⊢
  intro k hk1
  have hk12 := h12 k hk1
  simp only [Bool.or_eq_true, Bool.not_eq_true'] at hk12 ⊢
  cases hk12 with
  | inl hNotComp => exact Or.inl hNotComp
  | inr hComp2 =>
      right
      simp only [auditorHasCompromisedKey, List.any_eq_true, Bool.and_eq_true, beq_iff_eq] at hComp2 ⊢
      rcases hComp2 with ⟨k2, hk2Mem, hK2Aud, hK2Stat⟩
      have hk23 := h23 k2 hk2Mem
      simp only [Bool.or_eq_true, Bool.not_eq_true', hK2Stat, beq_self_eq_true] at hk23
      rcases hk23 with hContra | hComp3
      · cases hContra
      · simp only [auditorHasCompromisedKey, List.any_eq_true, Bool.and_eq_true, beq_iff_eq] at hComp3
        rcases hComp3 with ⟨k3, hk3Mem, hK3Aud, hK3Stat⟩
        exact ⟨k3, hk3Mem, hK3Aud.trans hK2Aud, hK3Stat⟩

/-- Reflexivity of `compromisedAuditorsMonotone`. -/
theorem compromised_auditors_monotone_refl {RevId CId AudId DId : Type}
    [DecidableEq AudId]
    (p : AuditRevocationPolicyBundle RevId CId AudId DId) :
    compromisedAuditorsMonotone p p = true := by
  simp only [compromisedAuditorsMonotone, List.all_eq_true]
  intro k hk
  cases hS : (k.status == .compromisedRevoked) with
  | false => simp
  | true =>
      simp only [Bool.not_true, Bool.false_or, auditorHasCompromisedKey, List.any_eq_true,
        Bool.and_eq_true, beq_iff_eq]
      exact ⟨k, hk, rfl, by simpa using hS⟩

/-- Inductive helper: any verified link chain preserves both revocation and
    compromise monotonicity from `prev` to the chain head. -/
theorem verify_links_preserves_monotonicity {SnapId RevId CId AudId DId : Type}
    [DecidableEq RevId] [DecidableEq CId] [DecidableEq AudId] [DecidableEq DId]
    (crlDigestOf :
      Option DId → Nat → Nat → AuditRevocationPolicyBundle RevId CId AudId DId → DId) :
    ∀ (prev : CrlSnapshotEntry SnapId RevId CId AudId DId)
      (xs : List (CrlSnapshotEntry SnapId RevId CId AudId DId)),
      verifyCrlSnapshotChainLinks crlDigestOf prev xs = true →
      let h := match crlChainHead xs with | none => prev | some e => e
      revocationSetMonotone prev.policy h.policy = true ∧
      compromisedAuditorsMonotone prev.policy h.policy = true
  | prev, [], _ => by
      simpa [crlChainHead] using
        And.intro (revocation_set_monotone_refl prev.policy)
                  (compromised_auditors_monotone_refl prev.policy)
  | prev, x :: xs, hLinks => by
      have hSplit :
          crlSnapshotLinkValid crlDigestOf prev x = true ∧
          verifyCrlSnapshotChainLinks crlDigestOf x xs = true := by
        simpa [verifyCrlSnapshotChainLinks, Bool.and_eq_true] using hLinks
      rcases hSplit with ⟨hLink, hRest⟩
      simp only [crlSnapshotLinkValid, Bool.and_eq_true] at hLink
      rcases hLink with ⟨⟨⟨⟨⟨⟨⟨⟨_, _⟩, _⟩, _⟩, _⟩, hRev1⟩, hComp1⟩, _⟩, _⟩
      cases xs with
      | nil => simpa [crlChainHead] using And.intro hRev1 hComp1
      | cons x' xs' =>
          rcases crl_chain_head_cons_ne_none x' xs' with ⟨h, hh⟩
          have ih := verify_links_preserves_monotonicity crlDigestOf x (x' :: xs') hRest
          rw [hh] at ih
          rcases ih with ⟨hRev2, hComp2⟩
          simpa [crlChainHead, hh] using
            And.intro
              (revocation_set_monotone_trans prev.policy x.policy h.policy hRev1 hRev2)
              (compromised_auditors_monotone_trans prev.policy x.policy h.policy hComp1 hComp2)

/-- **Transitive Monotonicity Across Compacted Suffixes**:
    Every trusted revocation and every `compromisedRevoked` auditor present
    at the checkpoint anchor is GUARANTEED to remain present at the head of
    any verified compacted CRL suffix. -/
theorem compacted_suffix_preserves_monotonicity
    {CpId SnapId RevId CId AudId DId : Type}
    [DecidableEq RevId] [DecidableEq CId] [DecidableEq AudId] [DecidableEq DId]
    (crlDigestOf :
      Option DId → Nat → Nat → AuditRevocationPolicyBundle RevId CId AudId DId → DId)
    (cp : CrlCheckpointAnchor CpId SnapId RevId CId AudId DId)
    (suffix : List (CrlSnapshotEntry SnapId RevId CId AudId DId))
    (hSuff : verifyCompactedCrlSuffixLinks crlDigestOf cp suffix = true) :
    revocationSetMonotone cp.anchorPolicy (compactedCrlHead cp suffix).policy = true ∧
    compromisedAuditorsMonotone cp.anchorPolicy (compactedCrlHead cp suffix).policy = true := by
  have h := verify_links_preserves_monotonicity crlDigestOf (checkpointToVirtualSnapshot cp) suffix hSuff
  simpa [compactedCrlHead, checkpointToVirtualSnapshot] using h

/-! ## Part 3: Zero-WAL Bounded-Window Offline Verifiers -/

/-- Collect all checkpoint, window-bound, suffix-chain, quorum, and freshness
    violations shared by single-certificate and federated-portfolio verifiers. -/
def collectCompactedCrlViolations
    {CpId SnapId RevId CId AudId IssAttId IssId DId : Type}
    [DecidableEq RevId] [DecidableEq CId] [DecidableEq AudId]
    [DecidableEq IssId] [DecidableEq DId]
    (crlDigestOf :
      Option DId → Nat → Nat → AuditRevocationPolicyBundle RevId CId AudId DId → DId)
    (checkpointDigestOf :
      Nat → DId → Nat → AuditRevocationPolicyBundle RevId CId AudId DId → DId)
    (cpPol : CrlCompactionPolicy)
    (cp : CrlCheckpointAnchor CpId SnapId RevId CId AudId DId)
    (checkpointAttestations : List (CrlIssuerAttestation IssAttId IssId DId))
    (suffix : List (CrlSnapshotEntry SnapId RevId CId AudId DId))
    (headIssuerAttestations : List (CrlIssuerAttestation IssAttId IssId DId)) :
    List CrlCompactionViolation :=
  let head := compactedCrlHead cp suffix
  let fp := cpPol.freshness
  (if crlCheckpointValid checkpointDigestOf cp then []
   else [.invalidCrlCheckpointAnchor]) ++
  (if crlCheckpointQuorumReached cp fp.targetClockDomain cpPol.requiredCheckpointQuorum
        checkpointAttestations
   then []
   else [.checkpointQuorumBelowThreshold]) ++
  (if decide (suffix.length ≤ cpPol.maxSuffixWindowLength) then []
   else [.suffixWindowExceedsMaxLength]) ++
  (if verifyCompactedCrlSuffixLinks crlDigestOf cp suffix then []
   else [.invalidCompactedSuffixChain]) ++
  (if !crlCompactionPolicyHasAuthorityEscalation cpPol then []
   else [.compactionPolicyAuthorityEscalation]) ++
  (if !checkpointAttestations.any crlIssuerAttestationHasAuthorityEscalation then []
   else [.checkpointAttestationAuthorityEscalation]) ++
  (if !headIssuerAttestations.any crlIssuerAttestationHasAuthorityEscalation then []
   else [.headIssuerAttestationAuthorityEscalation]) ++
  (if head.policy.policyClockDomain == fp.targetClockDomain then []
   else [.crlClockDomainMismatch]) ++
  (if decide (fp.minCrlSeqIndex ≤ head.crlSeqIndex) then []
   else [.crlSequenceRollbackDetected]) ++
  (if decide (head.publishedAt ≤ fp.verifierNow) then []
   else [.crlSnapshotFromFuture]) ++
  (if decide (fp.verifierNow - head.publishedAt ≤ fp.maxCrlAge) then []
   else [.crlSnapshotStale]) ++
  (if crlIssuerQuorumReached head fp.targetClockDomain fp.requiredIssuerQuorum
        headIssuerAttestations
   then []
   else [.headIssuerQuorumBelowThreshold])

/-- Output report for zero-WAL single-certificate verification against a
    checkpoint-anchored bounded-window compacted CRL. -/
structure CompactedCrlCertificateReport
    (CpId SnapId RevId CId WId AudId IssId DId : Type) where
  status : CompactedCrlCertificateStatus
  violations : List CrlCompactionViolation
  certificateId : CId
  workspaceId : WId
  checkpointId : CpId
  anchorSeqIndex : Nat
  headSnapshotId : SnapId
  headCrlSeqIndex : Nat
  headPublishedAt : Nat
  suffixLength : Nat
  maxSuffixWindowLength : Nat
  crlAge : Nat
  checkpointValid : Bool
  checkpointQuorumReached : Bool
  distinctCheckpointIssuers : List IssId
  distinctCheckpointIssuerCount : Nat
  windowBounded : Bool
  suffixChainValid : Bool
  headIssuerQuorumReached : Bool
  distinctHeadIssuers : List IssId
  distinctHeadIssuerCount : Nat
  crlReportStatus : RevocationAwareCertificateStatus
  authority : NonAuthorityReceipt
  actionAuthorized : Bool := false
  followUpAutoAuthorized : Bool := false
  retroactiveHypothesisAuthenticated : Bool := false
  runtimeExecuted : Bool := false
  walMutated : Bool := false
  deriving DecidableEq

/-- Zero-WAL verifier evaluating a portable `AuditQuorumCertificate` against a
    signed CRL checkpoint anchor + bounded suffix window. -/
def verifyAuditCertificateWithCompactedCrl
    {CpId SnapId RevId CId WId SId AttId AudId IssAttId IssId DId : Type}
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
    (cpPol : CrlCompactionPolicy)
    (cp : CrlCheckpointAnchor CpId SnapId RevId CId AudId DId)
    (checkpointAttestations : List (CrlIssuerAttestation IssAttId IssId DId))
    (suffix : List (CrlSnapshotEntry SnapId RevId CId AudId DId))
    (headIssuerAttestations : List (CrlIssuerAttestation IssAttId IssId DId))
    (cert : AuditQuorumCertificate CId WId SId AttId AudId DId) :
    CompactedCrlCertificateReport CpId SnapId RevId CId WId AudId IssId DId :=
  let fp := cpPol.freshness
  let head := compactedCrlHead cp suffix
  let cpValid := crlCheckpointValid checkpointDigestOf cp
  let cpIssuers := distinctValidCheckpointIssuers cp fp.targetClockDomain checkpointAttestations
  let cpQuorum :=
    crlCheckpointQuorumReached cp fp.targetClockDomain cpPol.requiredCheckpointQuorum
      checkpointAttestations
  let winBounded := decide (suffix.length ≤ cpPol.maxSuffixWindowLength)
  let suffValid := verifyCompactedCrlSuffixLinks crlDigestOf cp suffix
  let headIssuers := distinctValidCrlIssuers head fp.targetClockDomain headIssuerAttestations
  let headQuorum :=
    crlIssuerQuorumReached head fp.targetClockDomain fp.requiredIssuerQuorum
      headIssuerAttestations
  let windowViolations :=
    collectCompactedCrlViolations crlDigestOf checkpointDigestOf cpPol cp
      checkpointAttestations suffix headIssuerAttestations
  let certReport := verifyAuditCertificateAgainstCrl sealDigestOf certDigestOf head.policy cert
  let certViolations : List CrlCompactionViolation :=
    if certReport.status == .validUnrevoked then [] else [.certificateCrlVerificationFailed]
  let violations := windowViolations ++ certViolations
  let status : CompactedCrlCertificateStatus :=
    match violations with
    | [] => .validCompactedFreshUnrevoked
    | _ :: _ => .rejectedByCompactedCrlOrFreshness
  { status := status
    violations := violations
    certificateId := cert.certificateId
    workspaceId := cert.workspaceId
    checkpointId := cp.checkpointId
    anchorSeqIndex := cp.anchorSeqIndex
    headSnapshotId := head.snapshotId
    headCrlSeqIndex := head.crlSeqIndex
    headPublishedAt := head.publishedAt
    suffixLength := suffix.length
    maxSuffixWindowLength := cpPol.maxSuffixWindowLength
    crlAge := fp.verifierNow - head.publishedAt
    checkpointValid := cpValid
    checkpointQuorumReached := cpQuorum
    distinctCheckpointIssuers := cpIssuers
    distinctCheckpointIssuerCount := cpIssuers.length
    windowBounded := winBounded
    suffixChainValid := suffValid
    headIssuerQuorumReached := headQuorum
    distinctHeadIssuers := headIssuers
    distinctHeadIssuerCount := headIssuers.length
    crlReportStatus := certReport.status
    authority := zeroAuthorityReceipt
    actionAuthorized := false
    followUpAutoAuthorized := false
    retroactiveHypothesisAuthenticated := false
    runtimeExecuted := false
    walMutated := false }

/-- Output report for zero-WAL federated portfolio verification against a
    checkpoint-anchored bounded-window compacted CRL. -/
structure CompactedCrlFederatedPortfolioReport
    (CpId SnapId RevId CId WId AudId IssId DId : Type) where
  status : CompactedCrlFederatedPortfolioStatus
  violations : List CrlCompactionViolation
  targetClockDomain : String
  checkpointId : CpId
  anchorSeqIndex : Nat
  headSnapshotId : SnapId
  headCrlSeqIndex : Nat
  headPublishedAt : Nat
  suffixLength : Nat
  maxSuffixWindowLength : Nat
  crlAge : Nat
  checkpointValid : Bool
  checkpointQuorumReached : Bool
  distinctCheckpointIssuers : List IssId
  distinctCheckpointIssuerCount : Nat
  windowBounded : Bool
  suffixChainValid : Bool
  headIssuerQuorumReached : Bool
  distinctHeadIssuers : List IssId
  distinctHeadIssuerCount : Nat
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

/-- Zero-WAL federated portfolio verifier against a signed CRL checkpoint anchor
    plus bounded suffix window. -/
def evaluateFederatedPortfolioWithCompactedCrl
    {CpId SnapId RevId CId WId SId AttId AudId IssAttId IssId DId : Type}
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
    (cpPol : CrlCompactionPolicy)
    (cp : CrlCheckpointAnchor CpId SnapId RevId CId AudId DId)
    (checkpointAttestations : List (CrlIssuerAttestation IssAttId IssId DId))
    (suffix : List (CrlSnapshotEntry SnapId RevId CId AudId DId))
    (headIssuerAttestations : List (CrlIssuerAttestation IssAttId IssId DId))
    (certs : List (AuditQuorumCertificate CId WId SId AttId AudId DId)) :
    CompactedCrlFederatedPortfolioReport CpId SnapId RevId CId WId AudId IssId DId :=
  let fp := cpPol.freshness
  let head := compactedCrlHead cp suffix
  let cpValid := crlCheckpointValid checkpointDigestOf cp
  let cpIssuers := distinctValidCheckpointIssuers cp fp.targetClockDomain checkpointAttestations
  let cpQuorum :=
    crlCheckpointQuorumReached cp fp.targetClockDomain cpPol.requiredCheckpointQuorum
      checkpointAttestations
  let winBounded := decide (suffix.length ≤ cpPol.maxSuffixWindowLength)
  let suffValid := verifyCompactedCrlSuffixLinks crlDigestOf cp suffix
  let headIssuers := distinctValidCrlIssuers head fp.targetClockDomain headIssuerAttestations
  let headQuorum :=
    crlIssuerQuorumReached head fp.targetClockDomain fp.requiredIssuerQuorum
      headIssuerAttestations
  let windowViolations :=
    collectCompactedCrlViolations crlDigestOf checkpointDigestOf cpPol cp
      checkpointAttestations suffix headIssuerAttestations
  let portReport :=
    evaluateFederatedPortfolioAgainstCrl sealDigestOf certDigestOf fp.targetClockDomain
      head.policy certs
  let portViolations : List CrlCompactionViolation :=
    if portReport.status == .allCertificatesValidUnrevoked then []
    else [.federatedPortfolioCrlVerificationFailed]
  let violations := windowViolations ++ portViolations
  let status : CompactedCrlFederatedPortfolioStatus :=
    match violations with
    | [] => .allCertificatesCompactedFreshValidUnrevoked
    | _ :: _ => .portfolioRejectedByCompactedCrlOrFreshness
  { status := status
    violations := violations
    targetClockDomain := fp.targetClockDomain
    checkpointId := cp.checkpointId
    anchorSeqIndex := cp.anchorSeqIndex
    headSnapshotId := head.snapshotId
    headCrlSeqIndex := head.crlSeqIndex
    headPublishedAt := head.publishedAt
    suffixLength := suffix.length
    maxSuffixWindowLength := cpPol.maxSuffixWindowLength
    crlAge := fp.verifierNow - head.publishedAt
    checkpointValid := cpValid
    checkpointQuorumReached := cpQuorum
    distinctCheckpointIssuers := cpIssuers
    distinctCheckpointIssuerCount := cpIssuers.length
    windowBounded := winBounded
    suffixChainValid := suffValid
    headIssuerQuorumReached := headQuorum
    distinctHeadIssuers := headIssuers
    distinctHeadIssuerCount := headIssuers.length
    verifiedUnrevokedCount := portReport.verifiedUnrevokedCount
    revokedOrInvalidCount := portReport.revokedOrInvalidCount
    portfolioStatus := portReport.status
    authority := zeroAuthorityReceipt
    actionAuthorized := false
    followUpAutoAuthorized := false
    retroactiveHypothesisAuthenticated := false
    runtimeExecuted := false
    walMutated := false }

/-! ## Part 4: General Soundness, Equivalence & Non-Authority Theorems -/

/-- Unconditional non-authority and zero-WAL invariant for single-certificate
    compacted CRL verification. -/
theorem compacted_cert_report_non_authoritative
    {CpId SnapId RevId CId WId SId AttId AudId IssAttId IssId DId : Type}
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
    (cpPol : CrlCompactionPolicy)
    (cp : CrlCheckpointAnchor CpId SnapId RevId CId AudId DId)
    (checkpointAttestations : List (CrlIssuerAttestation IssAttId IssId DId))
    (suffix : List (CrlSnapshotEntry SnapId RevId CId AudId DId))
    (headIssuerAttestations : List (CrlIssuerAttestation IssAttId IssId DId))
    (cert : AuditQuorumCertificate CId WId SId AttId AudId DId) :
    let rep := verifyAuditCertificateWithCompactedCrl sealDigestOf certDigestOf crlDigestOf
      checkpointDigestOf cpPol cp checkpointAttestations suffix headIssuerAttestations cert
    NonAuthoritative rep.authority ∧
    rep.actionAuthorized = false ∧
    rep.followUpAutoAuthorized = false ∧
    rep.retroactiveHypothesisAuthenticated = false ∧
    rep.runtimeExecuted = false ∧
    rep.walMutated = false := by
  refine ⟨⟨rfl, rfl, rfl, rfl⟩, rfl, rfl, rfl, rfl, rfl⟩

/-- Unconditional non-authority and zero-WAL invariant for federated portfolio
    compacted CRL verification. -/
theorem compacted_portfolio_report_non_authoritative
    {CpId SnapId RevId CId WId SId AttId AudId IssAttId IssId DId : Type}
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
    (cpPol : CrlCompactionPolicy)
    (cp : CrlCheckpointAnchor CpId SnapId RevId CId AudId DId)
    (checkpointAttestations : List (CrlIssuerAttestation IssAttId IssId DId))
    (suffix : List (CrlSnapshotEntry SnapId RevId CId AudId DId))
    (headIssuerAttestations : List (CrlIssuerAttestation IssAttId IssId DId))
    (certs : List (AuditQuorumCertificate CId WId SId AttId AudId DId)) :
    let rep := evaluateFederatedPortfolioWithCompactedCrl sealDigestOf certDigestOf crlDigestOf
      checkpointDigestOf cpPol cp checkpointAttestations suffix headIssuerAttestations certs
    NonAuthoritative rep.authority ∧
    rep.actionAuthorized = false ∧
    rep.followUpAutoAuthorized = false ∧
    rep.retroactiveHypothesisAuthenticated = false ∧
    rep.runtimeExecuted = false ∧
    rep.walMutated = false := by
  refine ⟨⟨rfl, rfl, rfl, rfl⟩, rfl, rfl, rfl, rfl, rfl⟩

/-- **General Soundness Theorem**:
    Whenever `verifyAuditCertificateWithCompactedCrl` returns `.validCompactedFreshUnrevoked`,
    it has ZERO violations, a valid checkpoint anchor, a reached checkpoint issuer quorum,
    a bounded suffix window (`suffix.length ≤ maxSuffixWindowLength`), a valid hash-chained
    monotonic suffix, a reached head issuer quorum, and Slice 90 `.validUnrevoked` status. -/
theorem compacted_verified_certificate_soundness
    {CpId SnapId RevId CId WId SId AttId AudId IssAttId IssId DId : Type}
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
    (cpPol : CrlCompactionPolicy)
    (cp : CrlCheckpointAnchor CpId SnapId RevId CId AudId DId)
    (checkpointAttestations : List (CrlIssuerAttestation IssAttId IssId DId))
    (suffix : List (CrlSnapshotEntry SnapId RevId CId AudId DId))
    (headIssuerAttestations : List (CrlIssuerAttestation IssAttId IssId DId))
    (cert : AuditQuorumCertificate CId WId SId AttId AudId DId)
    (hOk :
      (verifyAuditCertificateWithCompactedCrl sealDigestOf certDigestOf crlDigestOf
        checkpointDigestOf cpPol cp checkpointAttestations suffix headIssuerAttestations cert).status =
      .validCompactedFreshUnrevoked) :
    let rep := verifyAuditCertificateWithCompactedCrl sealDigestOf certDigestOf crlDigestOf
      checkpointDigestOf cpPol cp checkpointAttestations suffix headIssuerAttestations cert
    rep.violations = [] ∧
    rep.checkpointValid = true ∧
    rep.checkpointQuorumReached = true ∧
    rep.windowBounded = true ∧
    rep.suffixChainValid = true ∧
    rep.headIssuerQuorumReached = true ∧
    rep.crlReportStatus = .validUnrevoked := by
  intro rep
  have hViolNil : rep.violations = [] := by
    cases hV : rep.violations with
    | nil => rfl
    | cons v vs =>
        exfalso
        change (match rep.violations with
          | [] => CompactedCrlCertificateStatus.validCompactedFreshUnrevoked
          | _ :: _ => CompactedCrlCertificateStatus.rejectedByCompactedCrlOrFreshness) =
          CompactedCrlCertificateStatus.validCompactedFreshUnrevoked at hOk
        rw [hV] at hOk
        cases hOk
  have hSplit := hViolNil
  simp only [rep, verifyAuditCertificateWithCompactedCrl, append_eq_nil_iff] at hSplit
  rcases hSplit with ⟨hWinViol, hCertViol⟩
  have hCertStat :
      (verifyAuditCertificateAgainstCrl sealDigestOf certDigestOf
        (compactedCrlHead cp suffix).policy cert).status = .validUnrevoked := by
    cases hC : ((verifyAuditCertificateAgainstCrl sealDigestOf certDigestOf
        (compactedCrlHead cp suffix).policy cert).status == .validUnrevoked) with
    | true => simpa using hC
    | false => simp [hC] at hCertViol
  simp only [collectCompactedCrlViolations, append_eq_nil_iff] at hWinViol
  rcases hWinViol with
    ⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨⟨hCpV, hCpQ⟩, hWinB⟩, hSuffV⟩, _⟩, _⟩, _⟩, _⟩, _⟩, _⟩, _⟩, hHeadQ⟩
  have hCpValidTrue : crlCheckpointValid checkpointDigestOf cp = true := by
    cases h : crlCheckpointValid checkpointDigestOf cp with
    | true => rfl
    | false => simp [h] at hCpV
  have hCpQuorumTrue :
      crlCheckpointQuorumReached cp cpPol.freshness.targetClockDomain
        cpPol.requiredCheckpointQuorum checkpointAttestations = true := by
    cases h : crlCheckpointQuorumReached cp cpPol.freshness.targetClockDomain
        cpPol.requiredCheckpointQuorum checkpointAttestations with
    | true => rfl
    | false => simp [h] at hCpQ
  have hWinBoundedTrue : decide (suffix.length ≤ cpPol.maxSuffixWindowLength) = true := by
    cases h : decide (suffix.length ≤ cpPol.maxSuffixWindowLength) with
    | true => rfl
    | false => simp [h] at hWinB
  have hSuffValidTrue : verifyCompactedCrlSuffixLinks crlDigestOf cp suffix = true := by
    cases h : verifyCompactedCrlSuffixLinks crlDigestOf cp suffix with
    | true => rfl
    | false => simp [h] at hSuffV
  have hHeadQuorumTrue :
      crlIssuerQuorumReached (compactedCrlHead cp suffix) cpPol.freshness.targetClockDomain
        cpPol.freshness.requiredIssuerQuorum headIssuerAttestations = true := by
    cases h : crlIssuerQuorumReached (compactedCrlHead cp suffix) cpPol.freshness.targetClockDomain
        cpPol.freshness.requiredIssuerQuorum headIssuerAttestations with
    | true => rfl
    | false => simp [h] at hHeadQ
  exact ⟨hViolNil, hCpValidTrue, hCpQuorumTrue, hWinBoundedTrue, hSuffValidTrue,
         hHeadQuorumTrue, hCertStat⟩

/-! ## Part 5: Adversarial Negative Control Theorems -/

/-- Adversarial control 1: Forged checkpoint digest is rejected fail-closed. -/
theorem forged_checkpoint_digest_rejected
    {CpId SnapId RevId CId WId SId AttId AudId IssAttId IssId DId : Type}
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
    (cpPol : CrlCompactionPolicy)
    (cp : CrlCheckpointAnchor CpId SnapId RevId CId AudId DId)
    (checkpointAttestations : List (CrlIssuerAttestation IssAttId IssId DId))
    (suffix : List (CrlSnapshotEntry SnapId RevId CId AudId DId))
    (headIssuerAttestations : List (CrlIssuerAttestation IssAttId IssId DId))
    (cert : AuditQuorumCertificate CId WId SId AttId AudId DId)
    (hForged :
      cp.checkpointDigest ≠
        checkpointDigestOf cp.anchorSeqIndex cp.anchorSnapshotDigest cp.anchorPublishedAt cp.anchorPolicy) :
    let rep := verifyAuditCertificateWithCompactedCrl sealDigestOf certDigestOf crlDigestOf
      checkpointDigestOf cpPol cp checkpointAttestations suffix headIssuerAttestations cert
    rep.status = .rejectedByCompactedCrlOrFreshness ∧
    CrlCompactionViolation.invalidCrlCheckpointAnchor ∈ rep.violations := by
  intro rep
  have hDigFalse : crlCheckpointDigestValid checkpointDigestOf cp = false := by
    simp [crlCheckpointDigestValid, beq_eq_false_iff_ne.mpr hForged]
  have hCpFalse : crlCheckpointValid checkpointDigestOf cp = false := by
    simp [crlCheckpointValid, hDigFalse]
  have hMem : CrlCompactionViolation.invalidCrlCheckpointAnchor ∈ rep.violations := by
    refine mem_append_left_of_mem ?_
    simp only [collectCompactedCrlViolations, hCpFalse, Bool.false_eq_true, ↓reduceIte]
    exact mem_append_left_of_mem (mem_append_left_of_mem (mem_append_left_of_mem
      (mem_append_left_of_mem (mem_append_left_of_mem (mem_append_left_of_mem
      (mem_append_left_of_mem (mem_append_left_of_mem (mem_append_left_of_mem
      (mem_append_left_of_mem (mem_append_left_of_mem (List.Mem.head _)))))))))))
  refine ⟨?_, hMem⟩
  cases hV : rep.violations with
  | nil => rw [hV] at hMem; cases hMem
  | cons v vs =>
      change (match rep.violations with
        | [] => CompactedCrlCertificateStatus.validCompactedFreshUnrevoked
        | _ :: _ => CompactedCrlCertificateStatus.rejectedByCompactedCrlOrFreshness) = _
      rw [hV]

/-- Adversarial control 2: Suffix window exceeding `maxSuffixWindowLength` is
    rejected fail-closed. -/
theorem oversized_suffix_window_rejected
    {CpId SnapId RevId CId WId SId AttId AudId IssAttId IssId DId : Type}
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
    (cpPol : CrlCompactionPolicy)
    (cp : CrlCheckpointAnchor CpId SnapId RevId CId AudId DId)
    (checkpointAttestations : List (CrlIssuerAttestation IssAttId IssId DId))
    (suffix : List (CrlSnapshotEntry SnapId RevId CId AudId DId))
    (headIssuerAttestations : List (CrlIssuerAttestation IssAttId IssId DId))
    (cert : AuditQuorumCertificate CId WId SId AttId AudId DId)
    (hOver : cpPol.maxSuffixWindowLength < suffix.length) :
    let rep := verifyAuditCertificateWithCompactedCrl sealDigestOf certDigestOf crlDigestOf
      checkpointDigestOf cpPol cp checkpointAttestations suffix headIssuerAttestations cert
    rep.status = .rejectedByCompactedCrlOrFreshness ∧
    CrlCompactionViolation.suffixWindowExceedsMaxLength ∈ rep.violations := by
  intro rep
  have hWinFalse : decide (suffix.length ≤ cpPol.maxSuffixWindowLength) = false := by
    simp [Nat.not_le_of_gt hOver]
  have hMem : CrlCompactionViolation.suffixWindowExceedsMaxLength ∈ rep.violations := by
    refine mem_append_left_of_mem ?_
    simp only [collectCompactedCrlViolations, hWinFalse, Bool.false_eq_true, ↓reduceIte]
    exact mem_append_left_of_mem (mem_append_left_of_mem (mem_append_left_of_mem
      (mem_append_left_of_mem (mem_append_left_of_mem (mem_append_left_of_mem
      (mem_append_left_of_mem (mem_append_left_of_mem (mem_append_left_of_mem
      (mem_append_right_of_mem (List.Mem.head _))))))))))
  refine ⟨?_, hMem⟩
  cases hV : rep.violations with
  | nil => rw [hV] at hMem; cases hMem
  | cons v vs =>
      change (match rep.violations with
        | [] => CompactedCrlCertificateStatus.validCompactedFreshUnrevoked
        | _ :: _ => CompactedCrlCertificateStatus.rejectedByCompactedCrlOrFreshness) = _
      rw [hV]

/-- Adversarial control 3: Insufficient checkpoint issuer quorum is rejected fail-closed. -/
theorem checkpoint_quorum_below_threshold_rejected
    {CpId SnapId RevId CId WId SId AttId AudId IssAttId IssId DId : Type}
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
    (cpPol : CrlCompactionPolicy)
    (cp : CrlCheckpointAnchor CpId SnapId RevId CId AudId DId)
    (checkpointAttestations : List (CrlIssuerAttestation IssAttId IssId DId))
    (suffix : List (CrlSnapshotEntry SnapId RevId CId AudId DId))
    (headIssuerAttestations : List (CrlIssuerAttestation IssAttId IssId DId))
    (cert : AuditQuorumCertificate CId WId SId AttId AudId DId)
    (hLow :
      crlCheckpointQuorumReached cp cpPol.freshness.targetClockDomain
        cpPol.requiredCheckpointQuorum checkpointAttestations = false) :
    let rep := verifyAuditCertificateWithCompactedCrl sealDigestOf certDigestOf crlDigestOf
      checkpointDigestOf cpPol cp checkpointAttestations suffix headIssuerAttestations cert
    rep.status = .rejectedByCompactedCrlOrFreshness ∧
    CrlCompactionViolation.checkpointQuorumBelowThreshold ∈ rep.violations := by
  intro rep
  have hMem : CrlCompactionViolation.checkpointQuorumBelowThreshold ∈ rep.violations := by
    refine mem_append_left_of_mem ?_
    simp only [collectCompactedCrlViolations, hLow, Bool.false_eq_true, ↓reduceIte]
    exact mem_append_left_of_mem (mem_append_left_of_mem (mem_append_left_of_mem
      (mem_append_left_of_mem (mem_append_left_of_mem (mem_append_left_of_mem
      (mem_append_left_of_mem (mem_append_left_of_mem (mem_append_left_of_mem
      (mem_append_left_of_mem (mem_append_right_of_mem (List.Mem.head _)))))))))))
  refine ⟨?_, hMem⟩
  cases hV : rep.violations with
  | nil => rw [hV] at hMem; cases hMem
  | cons v vs =>
      change (match rep.violations with
        | [] => CompactedCrlCertificateStatus.validCompactedFreshUnrevoked
        | _ :: _ => CompactedCrlCertificateStatus.rejectedByCompactedCrlOrFreshness) = _
      rw [hV]

/-- Adversarial control 4: Any broken compacted suffix link (including silent
    un-revocation or key rehabilitation across the checkpoint boundary) is
    rejected fail-closed. -/
theorem broken_compacted_suffix_rejected
    {CpId SnapId RevId CId WId SId AttId AudId IssAttId IssId DId : Type}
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
    (cpPol : CrlCompactionPolicy)
    (cp : CrlCheckpointAnchor CpId SnapId RevId CId AudId DId)
    (checkpointAttestations : List (CrlIssuerAttestation IssAttId IssId DId))
    (suffix : List (CrlSnapshotEntry SnapId RevId CId AudId DId))
    (headIssuerAttestations : List (CrlIssuerAttestation IssAttId IssId DId))
    (cert : AuditQuorumCertificate CId WId SId AttId AudId DId)
    (hBad : verifyCompactedCrlSuffixLinks crlDigestOf cp suffix = false) :
    let rep := verifyAuditCertificateWithCompactedCrl sealDigestOf certDigestOf crlDigestOf
      checkpointDigestOf cpPol cp checkpointAttestations suffix headIssuerAttestations cert
    rep.status = .rejectedByCompactedCrlOrFreshness ∧
    CrlCompactionViolation.invalidCompactedSuffixChain ∈ rep.violations := by
  intro rep
  have hMem : CrlCompactionViolation.invalidCompactedSuffixChain ∈ rep.violations := by
    refine mem_append_left_of_mem ?_
    simp only [collectCompactedCrlViolations, hBad, Bool.false_eq_true, ↓reduceIte]
    exact mem_append_left_of_mem (mem_append_left_of_mem (mem_append_left_of_mem
      (mem_append_left_of_mem (mem_append_left_of_mem (mem_append_left_of_mem
      (mem_append_left_of_mem (mem_append_left_of_mem (mem_append_right_of_mem (List.Mem.head _)))))))))
  refine ⟨?_, hMem⟩
  cases hV : rep.violations with
  | nil => rw [hV] at hMem; cases hMem
  | cons v vs =>
      change (match rep.violations with
        | [] => CompactedCrlCertificateStatus.validCompactedFreshUnrevoked
        | _ :: _ => CompactedCrlCertificateStatus.rejectedByCompactedCrlOrFreshness) = _
      rw [hV]

/-- Adversarial control 5: Stale compacted CRL head is rejected fail-closed. -/
theorem stale_compacted_head_rejected
    {CpId SnapId RevId CId WId SId AttId AudId IssAttId IssId DId : Type}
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
    (cpPol : CrlCompactionPolicy)
    (cp : CrlCheckpointAnchor CpId SnapId RevId CId AudId DId)
    (checkpointAttestations : List (CrlIssuerAttestation IssAttId IssId DId))
    (suffix : List (CrlSnapshotEntry SnapId RevId CId AudId DId))
    (headIssuerAttestations : List (CrlIssuerAttestation IssAttId IssId DId))
    (cert : AuditQuorumCertificate CId WId SId AttId AudId DId)
    (hStale :
      cpPol.freshness.maxCrlAge <
        cpPol.freshness.verifierNow - (compactedCrlHead cp suffix).publishedAt) :
    let rep := verifyAuditCertificateWithCompactedCrl sealDigestOf certDigestOf crlDigestOf
      checkpointDigestOf cpPol cp checkpointAttestations suffix headIssuerAttestations cert
    rep.status = .rejectedByCompactedCrlOrFreshness ∧
    CrlCompactionViolation.crlSnapshotStale ∈ rep.violations := by
  intro rep
  have hStaleFalse :
      decide (cpPol.freshness.verifierNow - (compactedCrlHead cp suffix).publishedAt ≤
        cpPol.freshness.maxCrlAge) = false := by
    simp [Nat.not_le_of_gt hStale]
  have hMem : CrlCompactionViolation.crlSnapshotStale ∈ rep.violations := by
    refine mem_append_left_of_mem ?_
    simp only [collectCompactedCrlViolations, hStaleFalse, Bool.false_eq_true, ↓reduceIte]
    exact mem_append_left_of_mem (mem_append_right_of_mem (List.Mem.head _))
  refine ⟨?_, hMem⟩
  cases hV : rep.violations with
  | nil => rw [hV] at hMem; cases hMem
  | cons v vs =>
      change (match rep.violations with
        | [] => CompactedCrlCertificateStatus.validCompactedFreshUnrevoked
        | _ :: _ => CompactedCrlCertificateStatus.rejectedByCompactedCrlOrFreshness) = _
      rw [hV]

/-- Adversarial control 6: Compacted CRL head below `minCrlSeqIndex` is rejected
    as sequence rollback. -/
theorem rollback_compacted_head_rejected
    {CpId SnapId RevId CId WId SId AttId AudId IssAttId IssId DId : Type}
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
    (cpPol : CrlCompactionPolicy)
    (cp : CrlCheckpointAnchor CpId SnapId RevId CId AudId DId)
    (checkpointAttestations : List (CrlIssuerAttestation IssAttId IssId DId))
    (suffix : List (CrlSnapshotEntry SnapId RevId CId AudId DId))
    (headIssuerAttestations : List (CrlIssuerAttestation IssAttId IssId DId))
    (cert : AuditQuorumCertificate CId WId SId AttId AudId DId)
    (hRoll : (compactedCrlHead cp suffix).crlSeqIndex < cpPol.freshness.minCrlSeqIndex) :
    let rep := verifyAuditCertificateWithCompactedCrl sealDigestOf certDigestOf crlDigestOf
      checkpointDigestOf cpPol cp checkpointAttestations suffix headIssuerAttestations cert
    rep.status = .rejectedByCompactedCrlOrFreshness ∧
    CrlCompactionViolation.crlSequenceRollbackDetected ∈ rep.violations := by
  intro rep
  have hRollFalse :
      decide (cpPol.freshness.minCrlSeqIndex ≤ (compactedCrlHead cp suffix).crlSeqIndex) = false := by
    simp [Nat.not_le_of_gt hRoll]
  have hMem : CrlCompactionViolation.crlSequenceRollbackDetected ∈ rep.violations := by
    refine mem_append_left_of_mem ?_
    simp only [collectCompactedCrlViolations, hRollFalse, Bool.false_eq_true, ↓reduceIte]
    exact mem_append_left_of_mem (mem_append_left_of_mem (mem_append_left_of_mem
      (mem_append_right_of_mem (List.Mem.head _))))
  refine ⟨?_, hMem⟩
  cases hV : rep.violations with
  | nil => rw [hV] at hMem; cases hMem
  | cons v vs =>
      change (match rep.violations with
        | [] => CompactedCrlCertificateStatus.validCompactedFreshUnrevoked
        | _ :: _ => CompactedCrlCertificateStatus.rejectedByCompactedCrlOrFreshness) = _
      rw [hV]

/-- Completeness lemma: a valid checkpoint-anchored bounded CRL window with
    reached checkpoint & head quorums and a valid unrevoked certificate
    produces `.validCompactedFreshUnrevoked` with zero violations. -/
theorem valid_compacted_crl_verifies_certificate
    {CpId SnapId RevId CId WId SId AttId AudId IssAttId IssId DId : Type}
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
    (cpPol : CrlCompactionPolicy)
    (cp : CrlCheckpointAnchor CpId SnapId RevId CId AudId DId)
    (checkpointAttestations : List (CrlIssuerAttestation IssAttId IssId DId))
    (suffix : List (CrlSnapshotEntry SnapId RevId CId AudId DId))
    (head : CrlSnapshotEntry SnapId RevId CId AudId DId)
    (headIssuerAttestations : List (CrlIssuerAttestation IssAttId IssId DId))
    (cert : AuditQuorumCertificate CId WId SId AttId AudId DId)
    (hHead : compactedCrlHead cp suffix = head)
    (hCpValid : crlCheckpointValid checkpointDigestOf cp = true)
    (hCpQuorum :
      crlCheckpointQuorumReached cp cpPol.freshness.targetClockDomain
        cpPol.requiredCheckpointQuorum checkpointAttestations = true)
    (hWin : suffix.length ≤ cpPol.maxSuffixWindowLength)
    (hSuffValid : verifyCompactedCrlSuffixLinks crlDigestOf cp suffix = true)
    (hPolNoEsc : crlCompactionPolicyHasAuthorityEscalation cpPol = false)
    (hCpAttNoEsc : checkpointAttestations.any crlIssuerAttestationHasAuthorityEscalation = false)
    (hHeadAttNoEsc : headIssuerAttestations.any crlIssuerAttestationHasAuthorityEscalation = false)
    (hDomain : head.policy.policyClockDomain = cpPol.freshness.targetClockDomain)
    (hSeq : cpPol.freshness.minCrlSeqIndex ≤ head.crlSeqIndex)
    (hNotFuture : head.publishedAt ≤ cpPol.freshness.verifierNow)
    (hFresh : cpPol.freshness.verifierNow - head.publishedAt ≤ cpPol.freshness.maxCrlAge)
    (hHeadQuorum :
      crlIssuerQuorumReached head cpPol.freshness.targetClockDomain
        cpPol.freshness.requiredIssuerQuorum headIssuerAttestations = true)
    (hCertValid :
      (verifyAuditCertificateAgainstCrl sealDigestOf certDigestOf head.policy cert).status =
        .validUnrevoked) :
    let rep := verifyAuditCertificateWithCompactedCrl sealDigestOf certDigestOf crlDigestOf
      checkpointDigestOf cpPol cp checkpointAttestations suffix headIssuerAttestations cert
    rep.status = .validCompactedFreshUnrevoked ∧
    rep.violations = [] ∧
    rep.checkpointValid = true ∧
    rep.checkpointQuorumReached = true ∧
    rep.windowBounded = true ∧
    rep.suffixChainValid = true ∧
    rep.headIssuerQuorumReached = true := by
  intro rep
  have hWinViol :
      collectCompactedCrlViolations crlDigestOf checkpointDigestOf cpPol cp
        checkpointAttestations suffix headIssuerAttestations = [] := by
    simp [collectCompactedCrlViolations, hHead, hCpValid, hCpQuorum, hWin, hSuffValid,
      hPolNoEsc, hCpAttNoEsc, hHeadAttNoEsc, hDomain, hSeq, hNotFuture, hFresh, hHeadQuorum]
  have hViol : rep.violations = [] := by
    simp [rep, verifyAuditCertificateWithCompactedCrl, hWinViol, hHead, hCertValid]
  have hStat : rep.status = .validCompactedFreshUnrevoked := by
    change (match rep.violations with
      | [] => CompactedCrlCertificateStatus.validCompactedFreshUnrevoked
      | _ :: _ => CompactedCrlCertificateStatus.rejectedByCompactedCrlOrFreshness) = _
    rw [hViol]
  refine ⟨hStat, hViol, hCpValid, hCpQuorum, by simp [rep, verifyAuditCertificateWithCompactedCrl, hWin],
    hSuffValid, by simpa [rep, verifyAuditCertificateWithCompactedCrl, hHead] using hHeadQuorum⟩

/-- Completeness lemma: a valid checkpoint-anchored bounded CRL window
    verifies a 2-workspace federated portfolio with zero violations. -/
theorem two_workspace_compacted_crl_portfolio_succeeds
    {CpId SnapId RevId CId WId SId AttId AudId IssAttId IssId DId : Type}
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
    (cpPol : CrlCompactionPolicy)
    (cp : CrlCheckpointAnchor CpId SnapId RevId CId AudId DId)
    (checkpointAttestations : List (CrlIssuerAttestation IssAttId IssId DId))
    (suffix : List (CrlSnapshotEntry SnapId RevId CId AudId DId))
    (head : CrlSnapshotEntry SnapId RevId CId AudId DId)
    (headIssuerAttestations : List (CrlIssuerAttestation IssAttId IssId DId))
    (cert1 cert2 : AuditQuorumCertificate CId WId SId AttId AudId DId)
    (hHead : compactedCrlHead cp suffix = head)
    (hCpValid : crlCheckpointValid checkpointDigestOf cp = true)
    (hCpQuorum :
      crlCheckpointQuorumReached cp cpPol.freshness.targetClockDomain
        cpPol.requiredCheckpointQuorum checkpointAttestations = true)
    (hWin : suffix.length ≤ cpPol.maxSuffixWindowLength)
    (hSuffValid : verifyCompactedCrlSuffixLinks crlDigestOf cp suffix = true)
    (hPolNoEsc : crlCompactionPolicyHasAuthorityEscalation cpPol = false)
    (hCpAttNoEsc : checkpointAttestations.any crlIssuerAttestationHasAuthorityEscalation = false)
    (hHeadAttNoEsc : headIssuerAttestations.any crlIssuerAttestationHasAuthorityEscalation = false)
    (hDomain : head.policy.policyClockDomain = cpPol.freshness.targetClockDomain)
    (hSeq : cpPol.freshness.minCrlSeqIndex ≤ head.crlSeqIndex)
    (hNotFuture : head.publishedAt ≤ cpPol.freshness.verifierNow)
    (hFresh : cpPol.freshness.verifierNow - head.publishedAt ≤ cpPol.freshness.maxCrlAge)
    (hHeadQuorum :
      crlIssuerQuorumReached head cpPol.freshness.targetClockDomain
        cpPol.freshness.requiredIssuerQuorum headIssuerAttestations = true)
    (hPortValid :
      (evaluateFederatedPortfolioAgainstCrl sealDigestOf certDigestOf
        cpPol.freshness.targetClockDomain head.policy [cert1, cert2]).status =
        .allCertificatesValidUnrevoked)
    (hPortVer :
      (evaluateFederatedPortfolioAgainstCrl sealDigestOf certDigestOf
        cpPol.freshness.targetClockDomain head.policy [cert1, cert2]).verifiedUnrevokedCount = 2)
    (hPortRev :
      (evaluateFederatedPortfolioAgainstCrl sealDigestOf certDigestOf
        cpPol.freshness.targetClockDomain head.policy [cert1, cert2]).revokedOrInvalidCount = 0) :
    let rep := evaluateFederatedPortfolioWithCompactedCrl sealDigestOf certDigestOf crlDigestOf
      checkpointDigestOf cpPol cp checkpointAttestations suffix headIssuerAttestations [cert1, cert2]
    rep.status = .allCertificatesCompactedFreshValidUnrevoked ∧
    rep.verifiedUnrevokedCount = 2 ∧
    rep.revokedOrInvalidCount = 0 := by
  intro rep
  have hWinViol :
      collectCompactedCrlViolations crlDigestOf checkpointDigestOf cpPol cp
        checkpointAttestations suffix headIssuerAttestations = [] := by
    simp [collectCompactedCrlViolations, hHead, hCpValid, hCpQuorum, hWin, hSuffValid,
      hPolNoEsc, hCpAttNoEsc, hHeadAttNoEsc, hDomain, hSeq, hNotFuture, hFresh, hHeadQuorum]
  have hViol : rep.violations = [] := by
    simp [rep, evaluateFederatedPortfolioWithCompactedCrl, hWinViol, hHead, hPortValid]
  have hStat : rep.status = .allCertificatesCompactedFreshValidUnrevoked := by
    change (match rep.violations with
      | [] => CompactedCrlFederatedPortfolioStatus.allCertificatesCompactedFreshValidUnrevoked
      | _ :: _ => CompactedCrlFederatedPortfolioStatus.portfolioRejectedByCompactedCrlOrFreshness) = _
    rw [hViol]
  exact ⟨hStat,
    by simpa [rep, evaluateFederatedPortfolioWithCompactedCrl, hHead] using hPortVer,
    by simpa [rep, evaluateFederatedPortfolioWithCompactedCrl, hHead] using hPortRev⟩

/-! ## Part 6: Master End-to-End Slice 92 Closure Theorem -/

/-- Master Slice 92 theorem:
    Compacting a valid 3-snapshot CRL chain `[s0, s1, s2]` at checkpoint anchor `s1`
    into `(cp1, [s2])` with `maxSuffixWindowLength = 1` preserves full chain validity,
    verifies single-certificate and 2-workspace federated portfolios in bounded window,
    rejects forged checkpoint digests, oversized windows, insufficient checkpoint quorums,
    and silent un-revocation across the checkpoint boundary, and carries unconditional
    `NonAuthoritative` and `walMutated = false`. -/
theorem crl_checkpoint_anchoring_and_bounded_window_compaction_soundness
    {HId EId QId BId Obs SId0 MId RId AId RevId0 SId AttId AudId CId WId RevId
      SnapId CpId IssAttId IssId DId : Type}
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
    (forgedCertDigest forgedCpDigest : DId)
    (policyId : String) (evaluationTime : Nat)
    (validFrom1 validUntil1 validFrom2 validUntil2 : Nat)
    (spoofRevId signedRevId : RevId) (revokedAt : Nat)
    (snapId0 snapId1 snapId2 : SnapId) (cpId : CpId)
    (pub0 pub1 pub2 verifierNow maxCrlAge : Nat)
    (cpAttId1 cpAttId2 headAttId1 headAttId2 : IssAttId)
    (iss1 iss2 : IssId)
    (cpSignedAt1 cpSignedAt2 headSignedAt1 headSignedAt2 : Nat)
    (hDistinctAud : aud1 ≠ aud2)
    (hDistinctWs : ws1 ≠ ws2)
    (hDistinctIss : iss1 ≠ iss2)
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
    (hForgedCpNe :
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
      let cleanPolicy : AuditRevocationPolicyBundle RevId CId AudId DId :=
        { policyId := policyId, policyClockDomain := targetClockDomain
          evaluationTime := evaluationTime, keyEpochs := [k1, k2], revocations := [spoofRev] }
      let d0 := crlDigestOf none 0 pub0 cleanPolicy
      let d1 := crlDigestOf (some d0) 1 pub1 cleanPolicy
      forgedCpDigest ≠ checkpointDigestOf 1 d1 pub1 cleanPolicy)
    (hWin1 : validFrom1 ≤ signedAt1 ∧ signedAt1 ≤ validUntil1)
    (hWin2 : validFrom2 ≤ signedAt2 ∧ signedAt2 ≤ validUntil2)
    (hPub01 : pub0 ≤ pub1)
    (hPub12 : pub1 ≤ pub2)
    (hPub2Eval : pub2 ≤ evaluationTime)
    (hNotFuture : pub2 ≤ verifierNow)
    (hFresh : verifierNow - pub2 ≤ maxCrlAge)
    (hCpTime1 : pub1 ≤ cpSignedAt1)
    (hCpTime2 : pub1 ≤ cpSignedAt2)
    (hHeadTime1 : pub2 ≤ headSignedAt1)
    (hHeadTime2 : pub2 ≤ headSignedAt2) :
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
    let cp1 := createCrlCheckpointAnchor checkpointDigestOf cpId s1
    let cp1Forged := { cp1 with checkpointDigest := forgedCpDigest }
    let sRev1 : CrlSnapshotEntry SnapId RevId CId AudId DId :=
      { snapshotId := snapId1, crlSeqIndex := 1, prevSnapshotDigest := some s0.snapshotDigest
        snapshotDigest := crlDigestOf (some s0.snapshotDigest) 1 pub1 revokedPolicy
        publishedAt := pub1, policy := revokedPolicy }
    let cpRev1 := createCrlCheckpointAnchor checkpointDigestOf cpId sRev1
    let sErased2 : CrlSnapshotEntry SnapId RevId CId AudId DId :=
      { snapshotId := snapId2, crlSeqIndex := 2, prevSnapshotDigest := some sRev1.snapshotDigest
        snapshotDigest := crlDigestOf (some sRev1.snapshotDigest) 2 pub2 cleanPolicy
        publishedAt := pub2, policy := cleanPolicy }
    let cpAtt1 : CrlIssuerAttestation IssAttId IssId DId :=
      { attestationId := cpAttId1, issuerId := iss1, issuerRole := .signedAttestation
        signedSnapshotDigest := cp1.checkpointDigest, clockDomain := targetClockDomain
        signedAt := cpSignedAt1 }
    let cpAtt2 : CrlIssuerAttestation IssAttId IssId DId :=
      { attestationId := cpAttId2, issuerId := iss2, issuerRole := .signedAttestation
        signedSnapshotDigest := cp1.checkpointDigest, clockDomain := targetClockDomain
        signedAt := cpSignedAt2 }
    let headAtt1 : CrlIssuerAttestation IssAttId IssId DId :=
      { attestationId := headAttId1, issuerId := iss1, issuerRole := .signedAttestation
        signedSnapshotDigest := s2.snapshotDigest, clockDomain := targetClockDomain
        signedAt := headSignedAt1 }
    let headAtt2 : CrlIssuerAttestation IssAttId IssId DId :=
      { attestationId := headAttId2, issuerId := iss2, issuerRole := .signedAttestation
        signedSnapshotDigest := s2.snapshotDigest, clockDomain := targetClockDomain
        signedAt := headSignedAt2 }
    let fpFresh : CrlFreshnessPolicy :=
      { targetClockDomain := targetClockDomain, verifierNow := verifierNow
        maxCrlAge := maxCrlAge, minCrlSeqIndex := 2, requiredIssuerQuorum := 2 }
    let cpPolOk : CrlCompactionPolicy :=
      { freshness := fpFresh, requiredCheckpointQuorum := 2, maxSuffixWindowLength := 1 }
    let cpPolTight : CrlCompactionPolicy :=
      { cpPolOk with maxSuffixWindowLength := 0 }
    let repOk := verifyAuditCertificateWithCompactedCrl
      sealDigestOf certDigestOf crlDigestOf checkpointDigestOf
      cpPolOk cp1 [cpAtt1, cpAtt2] [s2] [headAtt1, headAtt2] cert1
    let repForged := verifyAuditCertificateWithCompactedCrl
      sealDigestOf certDigestOf crlDigestOf checkpointDigestOf
      cpPolOk cp1Forged [cpAtt1, cpAtt2] [s2] [headAtt1, headAtt2] cert1
    let repOver := verifyAuditCertificateWithCompactedCrl
      sealDigestOf certDigestOf crlDigestOf checkpointDigestOf
      cpPolTight cp1 [cpAtt1, cpAtt2] [s2] [headAtt1, headAtt2] cert1
    let repLowCpQ := verifyAuditCertificateWithCompactedCrl
      sealDigestOf certDigestOf crlDigestOf checkpointDigestOf
      cpPolOk cp1 [cpAtt1] [s2] [headAtt1, headAtt2] cert1
    let repUnrev := verifyAuditCertificateWithCompactedCrl
      sealDigestOf certDigestOf crlDigestOf checkpointDigestOf
      cpPolOk cpRev1 [cpAtt1, cpAtt2] [sErased2] [headAtt1, headAtt2] cert1
    let portOk := evaluateFederatedPortfolioWithCompactedCrl
      sealDigestOf certDigestOf crlDigestOf checkpointDigestOf
      cpPolOk cp1 [cpAtt1, cpAtt2] [s2] [headAtt1, headAtt2] [cert1, cert2]
    verifyCompactedCrlWindow crlDigestOf checkpointDigestOf cp1 [s2] 1 = true ∧
    repOk.status = .validCompactedFreshUnrevoked ∧
    repOk.violations = [] ∧
    repOk.checkpointValid = true ∧
    repOk.checkpointQuorumReached = true ∧
    repOk.windowBounded = true ∧
    repOk.suffixChainValid = true ∧
    repOk.headIssuerQuorumReached = true ∧
    repForged.status = .rejectedByCompactedCrlOrFreshness ∧
    CrlCompactionViolation.invalidCrlCheckpointAnchor ∈ repForged.violations ∧
    repOver.status = .rejectedByCompactedCrlOrFreshness ∧
    CrlCompactionViolation.suffixWindowExceedsMaxLength ∈ repOver.violations ∧
    repLowCpQ.status = .rejectedByCompactedCrlOrFreshness ∧
    CrlCompactionViolation.checkpointQuorumBelowThreshold ∈ repLowCpQ.violations ∧
    repUnrev.status = .rejectedByCompactedCrlOrFreshness ∧
    CrlCompactionViolation.invalidCompactedSuffixChain ∈ repUnrev.violations ∧
    portOk.status = .allCertificatesCompactedFreshValidUnrevoked ∧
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
    cleanPolicy revokedPolicy s0 s1 s2 cp1 cp1Forged sRev1 cpRev1 sErased2
    cpAtt1 cpAtt2 headAtt1 headAtt2 fpFresh cpPolOk cpPolTight
    repOk repForged repOver repLowCpQ repUnrev portOk
  have hPub0Eval : pub0 ≤ evaluationTime := Nat.le_trans hPub01 (Nat.le_trans hPub12 hPub2Eval)
  have hPub1Eval : pub1 ≤ evaluationTime := Nat.le_trans hPub12 hPub2Eval
  have hNoEscClean : revocationPolicyHasAuthorityEscalation cleanPolicy = false := by
    simp [revocationPolicyHasAuthorityEscalation, keyEpochHasAuthorityEscalation,
      revocationEntryHasAuthorityEscalation, cleanPolicy, k1, k2, spoofRev]
  have hRevMono : revocationSetMonotone cleanPolicy cleanPolicy = true := by
    simp [revocationSetMonotone, revocationEntryIsTrusted, cleanPolicy, spoofRev,
      proposerRank, auditorQuorumTrustFloor]
  have hCompMono : compromisedAuditorsMonotone cleanPolicy cleanPolicy = true := by
    simp [compromisedAuditorsMonotone, cleanPolicy, k1, k2]
  have hFullChain : verifyCrlSnapshotChain crlDigestOf ([s0, s1] ++ [s2]) = true := by
    simp [verifyCrlSnapshotChain, crlGenesisValid, verifyCrlSnapshotChainLinks,
      crlSnapshotLinkValid, crlSnapshotDigestValid, crlSnapshotHasAuthorityEscalation,
      hNoEscClean, hRevMono, hCompMono, hPub0Eval, hPub1Eval, hPub2Eval, hPub01, hPub12,
      s0, s1, s2, cleanPolicy]
  have hCompacted := compaction_preserves_chain_validity crlDigestOf checkpointDigestOf cpId
    s0 [s1] [s2] 1 hFullChain (Nat.le_refl 1)
  have hWinValid : verifyCompactedCrlWindow crlDigestOf checkpointDigestOf cp1 [s2] 1 = true := by
    simpa [cp1, crlChainHead] using hCompacted.1
  have hWinSplit :
      (crlCheckpointValid checkpointDigestOf cp1 = true ∧ decide ([s2].length ≤ 1) = true) ∧
      verifyCompactedCrlSuffixLinks crlDigestOf cp1 [s2] = true := by
    simpa [verifyCompactedCrlWindow, Bool.and_eq_true] using hWinValid
  have hCpValid : crlCheckpointValid checkpointDigestOf cp1 = true := hWinSplit.1.1
  have hSuffValid : verifyCompactedCrlSuffixLinks crlDigestOf cp1 [s2] = true := hWinSplit.2
  have hCpQuorum :
      crlCheckpointQuorumReached cp1 targetClockDomain 2 [cpAtt1, cpAtt2] = true := by
    have hV1 : crlCheckpointAttestationValid cp1 targetClockDomain cpAtt1 = true := by
      simp [crlCheckpointAttestationValid, crlIssuerAttestationHasAuthorityEscalation,
        proposerRank, auditorQuorumTrustFloor, cpAtt1, cp1, createCrlCheckpointAnchor, s1, hCpTime1]
    have hV2 : crlCheckpointAttestationValid cp1 targetClockDomain cpAtt2 = true := by
      simp [crlCheckpointAttestationValid, crlIssuerAttestationHasAuthorityEscalation,
        proposerRank, auditorQuorumTrustFloor, cpAtt2, cp1, createCrlCheckpointAnchor, s1, hCpTime2]
    simp [crlCheckpointQuorumReached, distinctValidCheckpointIssuers, hV1, hV2,
      dedupIssuerIds, cpAtt1, cpAtt2, hDistinctIss]
  have hHeadQuorum :
      crlIssuerQuorumReached s2 targetClockDomain 2 [headAtt1, headAtt2] = true := by
    have hV1 : crlIssuerAttestationValid s2 targetClockDomain headAtt1 = true := by
      simp [crlIssuerAttestationValid, crlIssuerAttestationHasAuthorityEscalation,
        proposerRank, auditorQuorumTrustFloor, headAtt1, s2, hHeadTime1]
    have hV2 : crlIssuerAttestationValid s2 targetClockDomain headAtt2 = true := by
      simp [crlIssuerAttestationValid, crlIssuerAttestationHasAuthorityEscalation,
        proposerRank, auditorQuorumTrustFloor, headAtt2, s2, hHeadTime2]
    simp [crlIssuerQuorumReached, distinctValidCrlIssuers, hV1, hV2,
      dedupIssuerIds, headAtt1, headAtt2, hDistinctIss]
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
  have hCpPolNoEsc : crlCompactionPolicyHasAuthorityEscalation cpPolOk = false := by
    simp [crlCompactionPolicyHasAuthorityEscalation, crlFreshnessPolicyHasAuthorityEscalation,
      cpPolOk, fpFresh]
  have hCpAttNoEsc : ([cpAtt1, cpAtt2] : List _).any crlIssuerAttestationHasAuthorityEscalation = false := by
    simp [crlIssuerAttestationHasAuthorityEscalation, cpAtt1, cpAtt2]
  have hHeadAttNoEsc : ([headAtt1, headAtt2] : List _).any crlIssuerAttestationHasAuthorityEscalation = false := by
    simp [crlIssuerAttestationHasAuthorityEscalation, headAtt1, headAtt2]
  have hRepOk := valid_compacted_crl_verifies_certificate sealDigestOf certDigestOf crlDigestOf
    checkpointDigestOf cpPolOk cp1 [cpAtt1, cpAtt2] [s2] s2 [headAtt1, headAtt2] cert1
    rfl hCpValid hCpQuorum (Nat.le_refl 1) hSuffValid hCpPolNoEsc hCpAttNoEsc hHeadAttNoEsc
    rfl (Nat.le_refl 2) hNotFuture hFresh hHeadQuorum hCert1Valid
  have hForged := forged_checkpoint_digest_rejected sealDigestOf certDigestOf crlDigestOf
    checkpointDigestOf cpPolOk cp1Forged [cpAtt1, cpAtt2] [s2] [headAtt1, headAtt2] cert1
    (by simpa [cp1Forged, cp1, createCrlCheckpointAnchor, s1, s0] using hForgedCpNe)
  have hOver := oversized_suffix_window_rejected sealDigestOf certDigestOf crlDigestOf
    checkpointDigestOf cpPolTight cp1 [cpAtt1, cpAtt2] [s2] [headAtt1, headAtt2] cert1
    (by simp [cpPolTight])
  have hLowCpQFalse :
      crlCheckpointQuorumReached cp1 targetClockDomain 2 [cpAtt1] = false := by
    have hV1 : crlCheckpointAttestationValid cp1 targetClockDomain cpAtt1 = true := by
      simp [crlCheckpointAttestationValid, crlIssuerAttestationHasAuthorityEscalation,
        proposerRank, auditorQuorumTrustFloor, cpAtt1, cp1, createCrlCheckpointAnchor, s1, hCpTime1]
    simp [crlCheckpointQuorumReached, distinctValidCheckpointIssuers, hV1, dedupIssuerIds]
  have hLowCpQ := checkpoint_quorum_below_threshold_rejected sealDigestOf certDigestOf crlDigestOf
    checkpointDigestOf cpPolOk cp1 [cpAtt1] [s2] [headAtt1, headAtt2] cert1 hLowCpQFalse
  have hUnrevBad : verifyCompactedCrlSuffixLinks crlDigestOf cpRev1 [sErased2] = false := by
    have hRevFalse : revocationSetMonotone revokedPolicy cleanPolicy = false := by
      simp [revocationSetMonotone, revocationEntryIsTrusted, revocationEntryHasAuthorityEscalation,
        revocationEntryPreserved, revokedPolicy, cleanPolicy, signedRev, spoofRev,
        proposerRank, auditorQuorumTrustFloor]
    simp [verifyCompactedCrlSuffixLinks, verifyCrlSnapshotChainLinks, crlSnapshotLinkValid,
      checkpointToVirtualSnapshot, cpRev1, createCrlCheckpointAnchor, sRev1, sErased2, hRevFalse]
  have hUnrev := broken_compacted_suffix_rejected sealDigestOf certDigestOf crlDigestOf
    checkpointDigestOf cpPolOk cpRev1 [cpAtt1, cpAtt2] [sErased2] [headAtt1, headAtt2] cert1
    hUnrevBad
  have hPortOk := two_workspace_compacted_crl_portfolio_succeeds sealDigestOf certDigestOf crlDigestOf
    checkpointDigestOf cpPolOk cp1 [cpAtt1, cpAtt2] [s2] s2 [headAtt1, headAtt2] cert1 cert2
    rfl hCpValid hCpQuorum (Nat.le_refl 1) hSuffValid hCpPolNoEsc hCpAttNoEsc hHeadAttNoEsc
    rfl (Nat.le_refl 2) hNotFuture hFresh hHeadQuorum
    hPortCleanValid hPortCleanVerified hPortCleanRevoked
  refine ⟨hWinValid, hRepOk.1, hRepOk.2.1, hRepOk.2.2.1, hRepOk.2.2.2.1,
    hRepOk.2.2.2.2.1, hRepOk.2.2.2.2.2.1, hRepOk.2.2.2.2.2.2,
    hForged.1, hForged.2, hOver.1, hOver.2, hLowCpQ.1, hLowCpQ.2, hUnrev.1, hUnrev.2,
    hPortOk.1, hPortOk.2.1, hPortOk.2.2,
    ⟨rfl, rfl, rfl, rfl⟩, rfl, rfl, rfl, rfl, rfl,
    ⟨rfl, rfl, rfl, rfl⟩, rfl, rfl, rfl, rfl, rfl⟩

end CrlCheckpointAnchoringAndBoundedWindowCompaction
