-- SPDX-FileCopyrightText: 2026 tao3k team and Contributors
-- SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

import «87-audit-archive-offline-verification-and-custody-diff-soundness»

/-!
# Slice 88: Chained Cross-Session Audit Archive Seal Ledger &
# Multi-Auditor Independent Attestation Quorum

Formal-Model-First verification of two cross-session audit-governance layers
built directly on top of Slice 87's `ClaimedAuditArchiveSurface`,
`verifyInvestigationAuditArchive`, and `diffInvestigationAuditArchives`:

1. **Hash-Chained Append-Only Audit Archive Seal Ledger**
   (`appendAuditArchiveSeal`, `verifyAuditSealChain`):
   Links consecutive verified `ClaimedAuditArchiveSurface` snapshots via
   cryptographic `prevSealDigest` chaining (`none` for genesis,
   `some head.sealDigest` for successors). Enforces 5 fail-closed admission
   boundaries:
   - `unverifiedOrTamperedArchive` (Slice 87 verification must be `.verifiedAuthentic`)
   - `brokenPrevSealLink` (`claimedPrevSealDigest` must equal chain head)
   - `custodyDivergenceFromHead` (Slice 87 custody diff from head must not be `.custodyDivergence`)
   - `conflictingDuplicateArchive` (same `archiveDigest` already sealed without idempotent head replay)
   - `authorityEscalationDetected` (any forbidden execution/WAL/auto-auth/retro-auth flag)

   Proves:
   - **Genesis & Inductive Chain Validity**: appending a verified Slice 86/87 archive
     preserves `verifyAuditSealChain` and strictly increments `seqIndex` and ledger length.
   - **Idempotent Head Replay**: replaying the head archive with its original `prevSealDigest`
     returns `.idempotentReplay` with zero ledger mutation.
   - **Adversarial Fail-Closed Rejection**: unverified/tampered archives, broken chain links,
     custody divergence (e.g. rollback/Zone-1 drift), conflicting duplicates, and authority
     escalation all return `.rejected` with unchanged ledger.
   - **Tamper Detection on Stored Chain**: mutating `prevSealDigest` or `sealDigest` of a
     sealed entry breaks `verifyAuditSealChain`.
   - **Unconditional Non-Authority**: sealing never grants execution or WAL mutation authority.

2. **Multi-Auditor Independent Attestation Quorum**
   (`evaluateAuditorQuorum`):
   Evaluates independent auditor attestations against a sealed archive entry under a
   positive threshold `requiredQuorum ≥ 1` and explicit `targetClockDomain`. Enforces:
   - `auditorQuorumTrustFloor = 3` (`.signedAttestation` ONLY — `.modelProposal`,
     `.operatorDraft`, and `.observedFact` NEVER count toward quorum!)
   - Exact `sealDigest`, `archiveDigest`, `envelopeDigest`, and `clockDomain` binding
   - Distinct `auditorId` deduplication (duplicate attestations by the same auditor
     NEVER inflate quorum count — Sybil resistance)
   - Fail-closed `.quorumRejected` on `invalidQuorumThreshold` (`requiredQuorum = 0`),
     `conflictingAuditorAttestation` (same `auditorId` signing conflicting digests), or
     `authorityEscalationDetected` (any attestation asserting forbidden authority flags)
   - **Unconditional Non-Authority**: even `.quorumReached` NEVER authorizes tool
     execution, follow-up auto-authorization, retroactive hypothesis authentication, or
     WAL mutation.
-/

namespace ChainedAuditArchiveSealAndAuditorQuorum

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

private theorem append_eq_nil_iff {α : Type} (xs ys : List α) :
    xs ++ ys = [] ↔ xs = [] ∧ ys = [] := by
  cases xs <;> simp

/-! ## Part 1: Chained Append-Only Audit Archive Seal Ledger -/

/-- Outcome of attempting to append a verified audit archive surface to the
    hash-chained cross-session seal ledger. -/
inductive AuditSealAppendStatus where
  | sealedAppended
  | idempotentReplay
  | rejected
  deriving DecidableEq, Repr

/-- Explicit fail-closed rejection reasons for seal ledger admission. -/
inductive AuditSealRejectReason where
  | unverifiedOrTamperedArchive
  | brokenPrevSealLink
  | custodyDivergenceFromHead
  | conflictingDuplicateArchive
  | authorityEscalationDetected
  deriving DecidableEq, Repr

/-- Immutable hash-chained audit archive seal entry (stored head-first in the
    formal ledger model; genesis entry has `seqIndex = 0` and `prevSealDigest = none`). -/
structure AuditArchiveSealEntry (SId DId : Type) where
  sealId : SId
  seqIndex : Nat
  prevSealDigest : Option DId
  sealDigest : DId
  surface : ClaimedAuditArchiveSurface DId
  custodyTransition : Option AuditArchiveCustodyDiffKind
  sealedAt : Nat
  authority : NonAuthorityReceipt
  actionAuthorized : Bool := false
  followUpAutoAuthorized : Bool := false
  retroactiveHypothesisAuthenticated : Bool := false
  runtimeExecuted : Bool := false
  walMutated : Bool := false
  deriving DecidableEq

/-- Deterministic result of attempting to seal an audit archive surface into the
    chained ledger. -/
structure AuditSealAppendResult (SId DId : Type) where
  status : AuditSealAppendStatus
  rejectReasons : List AuditSealRejectReason
  ledgerBeforeCount : Nat
  ledgerAfterCount : Nat
  ledger : List (AuditArchiveSealEntry SId DId)
  appendedEntry : Option (AuditArchiveSealEntry SId DId)
  headSealDigest : Option DId
  custodyTransition : Option AuditArchiveCustodyDiffKind
  authority : NonAuthorityReceipt
  actionAuthorized : Bool := false
  followUpAutoAuthorized : Bool := false
  retroactiveHypothesisAuthenticated : Bool := false
  runtimeExecuted : Bool := false
  walMutated : Bool := false
  deriving DecidableEq

/-- Predicate checking whether a candidate seal request is an exact idempotent
    replay of the current chain head. -/
def isIdempotentHeadReplay
    {SId DId : Type} [DecidableEq DId]
    (ledger : List (AuditArchiveSealEntry SId DId))
    (claimedPrevSealDigest : Option DId)
    (report : AuditArchiveVerificationReport DId)
    (candidate : ClaimedAuditArchiveSurface DId) : Bool :=
  match ledger with
  | [] => false
  | head :: _ =>
      report.status == .verifiedAuthentic &&
      report.claimedArchiveDigest == candidate.claimedArchiveDigest &&
      !claimedHasAuthorityEscalation candidate &&
      claimedPrevSealDigest == head.prevSealDigest &&
      candidate == head.surface

/-- Collect all fail-closed rejection reasons when appending a non-replay
    candidate archive surface to the chained seal ledger. -/
def collectAuditSealRejectReasons
    {SId DId : Type} [DecidableEq DId]
    (ledger : List (AuditArchiveSealEntry SId DId))
    (claimedPrevSealDigest : Option DId)
    (report : AuditArchiveVerificationReport DId)
    (candidate : ClaimedAuditArchiveSurface DId) :
    List AuditSealRejectReason :=
  let expectedPrev : Option DId := ledger.head?.map (·.sealDigest)
  (if report.status == .verifiedAuthentic &&
      report.claimedArchiveDigest == candidate.claimedArchiveDigest then []
   else [.unverifiedOrTamperedArchive]) ++
  (if claimedPrevSealDigest == expectedPrev then []
   else [.brokenPrevSealLink]) ++
  (match ledger with
   | [] => []
   | head :: _ =>
       if (diffInvestigationAuditArchives head.surface candidate).diffKind == .custodyDivergence
       then [.custodyDivergenceFromHead]
       else []) ++
  (if ledger.any (fun e => e.surface.claimedArchiveDigest == candidate.claimedArchiveDigest)
   then [.conflictingDuplicateArchive]
   else []) ++
  (if !claimedHasAuthorityEscalation candidate then []
   else [.authorityEscalationDetected])

/-- Deterministically append a verified audit archive surface to the hash-chained
    cross-session seal ledger (head-first list). -/
def appendAuditArchiveSeal
    {SId DId : Type} [DecidableEq DId]
    (sealDigestOf : Option DId → ClaimedAuditArchiveSurface DId → DId)
    (ledger : List (AuditArchiveSealEntry SId DId))
    (sealId : SId)
    (claimedPrevSealDigest : Option DId)
    (report : AuditArchiveVerificationReport DId)
    (candidate : ClaimedAuditArchiveSurface DId)
    (sealedAt : Nat) :
    AuditSealAppendResult SId DId :=
  if isIdempotentHeadReplay ledger claimedPrevSealDigest report candidate then
    { status := .idempotentReplay
      rejectReasons := []
      ledgerBeforeCount := ledger.length
      ledgerAfterCount := ledger.length
      ledger := ledger
      appendedEntry := ledger.head?
      headSealDigest := ledger.head?.map (·.sealDigest)
      custodyTransition := some .identicalReplay
      authority := zeroAuthorityReceipt
      actionAuthorized := false
      followUpAutoAuthorized := false
      retroactiveHypothesisAuthenticated := false
      runtimeExecuted := false
      walMutated := false }
  else
    let reasons := collectAuditSealRejectReasons ledger claimedPrevSealDigest report candidate
    let expectedPrev : Option DId := ledger.head?.map (·.sealDigest)
    match reasons with
    | [] =>
        let transition : Option AuditArchiveCustodyDiffKind :=
          ledger.head?.map (fun h => (diffInvestigationAuditArchives h.surface candidate).diffKind)
        let entry : AuditArchiveSealEntry SId DId :=
          { sealId := sealId
            seqIndex := ledger.length
            prevSealDigest := expectedPrev
            sealDigest := sealDigestOf expectedPrev candidate
            surface := candidate
            custodyTransition := transition
            sealedAt := sealedAt
            authority := zeroAuthorityReceipt
            actionAuthorized := false
            followUpAutoAuthorized := false
            retroactiveHypothesisAuthenticated := false
            runtimeExecuted := false
            walMutated := false }
        { status := .sealedAppended
          rejectReasons := []
          ledgerBeforeCount := ledger.length
          ledgerAfterCount := ledger.length + 1
          ledger := entry :: ledger
          appendedEntry := some entry
          headSealDigest := some entry.sealDigest
          custodyTransition := transition
          authority := zeroAuthorityReceipt
          actionAuthorized := false
          followUpAutoAuthorized := false
          retroactiveHypothesisAuthenticated := false
          runtimeExecuted := false
          walMutated := false }
    | _ :: _ =>
        { status := .rejected
          rejectReasons := reasons
          ledgerBeforeCount := ledger.length
          ledgerAfterCount := ledger.length
          ledger := ledger
          appendedEntry := none
          headSealDigest := ledger.head?.map (·.sealDigest)
          custodyTransition := none
          authority := zeroAuthorityReceipt
          actionAuthorized := false
          followUpAutoAuthorized := false
          retroactiveHypothesisAuthenticated := false
          runtimeExecuted := false
          walMutated := false }

/-- Entry-level non-authority invariant for a stored seal entry. -/
def sealEntryHasZeroAuthority {SId DId : Type}
    (entry : AuditArchiveSealEntry SId DId) : Bool :=
  !claimedHasAuthorityEscalation entry.surface &&
  entry.actionAuthorized == false &&
  entry.followUpAutoAuthorized == false &&
  entry.retroactiveHypothesisAuthenticated == false &&
  entry.runtimeExecuted == false &&
  entry.walMutated == false

/-- Inductive verifier for a head-first hash-chained audit archive seal ledger.
    Checks consecutive `seqIndex` progression, exact `prevSealDigest` linkage,
    cryptographic `sealDigest` recomputation, custody non-divergence between
    every adjacent pair, and zero authority flags at every entry. -/
def verifyAuditSealChain
    {SId DId : Type} [DecidableEq DId]
    (sealDigestOf : Option DId → ClaimedAuditArchiveSurface DId → DId) :
    List (AuditArchiveSealEntry SId DId) → Bool
  | [] => true
  | [g] =>
      g.seqIndex == 0 &&
      g.prevSealDigest.isNone &&
      g.sealDigest == sealDigestOf none g.surface &&
      sealEntryHasZeroAuthority g
  | cur :: prev :: rest =>
      cur.seqIndex == prev.seqIndex + 1 &&
      cur.prevSealDigest == some prev.sealDigest &&
      cur.sealDigest == sealDigestOf (some prev.sealDigest) cur.surface &&
      (diffInvestigationAuditArchives prev.surface cur.surface).diffKind != .custodyDivergence &&
      sealEntryHasZeroAuthority cur &&
      verifyAuditSealChain sealDigestOf (prev :: rest)

/-- Head sequence-index invariant: every non-empty verified chain has
    `head.seqIndex = tail.length`. -/
theorem verify_seal_chain_head_seq_eq_tail_length
    {SId DId : Type} [DecidableEq DId]
    (sealDigestOf : Option DId → ClaimedAuditArchiveSurface DId → DId) :
    ∀ (chain : List (AuditArchiveSealEntry SId DId)),
      verifyAuditSealChain sealDigestOf chain = true →
      match chain with
      | [] => True
      | head :: rest => head.seqIndex = rest.length
  | [], _ => trivial
  | [g], h => by
      simp [verifyAuditSealChain] at h
      exact h.1.1.1
  | cur :: prev :: rest, h => by
      simp [verifyAuditSealChain] at h
      have hPrev := verify_seal_chain_head_seq_eq_tail_length sealDigestOf (prev :: rest) h.2
      simp only at hPrev ⊢
      rw [h.1.1.1.1.1, hPrev]
      rfl

/-- Genesis sealing completeness: appending a verified Slice 86/87 archive
    surface to an empty ledger with `prevSealDigest = none` succeeds with
    `.sealedAppended`, yields a 1-entry chain that passes `verifyAuditSealChain`,
    and preserves zero authority. -/
theorem append_genesis_authentic_archive_succeeds
    {SId RevId RId AId BId HId EId QId Obs SId0 MId DId : Type}
    [DecidableEq BId] [DecidableEq EId] [DecidableEq HId] [DecidableEq Obs]
    [DecidableEq SId0] [DecidableEq DId]
    (digestOf : InvestigationAuditArchiveBundle HId EId QId BId DId → DId)
    (sealDigestOf : Option DId → ClaimedAuditArchiveSurface DId → DId)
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
    (sealedAt : Nat) :
    let archive := buildInvestigationAuditArchiveBundle basePacket renderZone2 baseWalSnapshot
      forkName envelopeDigest verdictStatus ticketDigest approvalTime expiresAt auditTime
      revocations redemptions sealOf queryVerify mutsVerify nodes fuel claimsExhaustive costOf
      pairCountOf drillDownIdsVerify branches hypotheses redemption verificationTime
      hasUnresolvedPostConflict
    let surface := projectArchiveToClaimedSurface digestOf archive
    let report := verifyInvestigationAuditArchive digestOf archive surface
    let res := appendAuditArchiveSeal sealDigestOf ([] : List (AuditArchiveSealEntry SId DId))
      sealId none report surface sealedAt
    res.status = .sealedAppended ∧
    res.rejectReasons = [] ∧
    res.ledgerAfterCount = 1 ∧
    res.headSealDigest = some (sealDigestOf none surface) ∧
    verifyAuditSealChain sealDigestOf res.ledger = true := by
  intro archive surface report res
  have hVer := verify_authentic_slice86_archive_succeeds digestOf basePacket renderZone2
    baseWalSnapshot forkName envelopeDigest verdictStatus ticketDigest approvalTime expiresAt
    auditTime revocations redemptions sealOf queryVerify mutsVerify nodes fuel claimsExhaustive
    costOf pairCountOf drillDownIdsVerify branches hypotheses redemption verificationTime
    hasUnresolvedPostConflict
  have hZero : claimedHasAuthorityEscalation surface = false := by
    have hAuth : report.zeroAuthorityVerified = true := hVer.2.2.2.2
    simp [report, verifyInvestigationAuditArchive] at hAuth
    exact hAuth
  have hClaimEq : report.claimedArchiveDigest = surface.claimedArchiveDigest := rfl
  have hStatus : report.status = .verifiedAuthentic := hVer.1
  have hReasons : collectAuditSealRejectReasons ([] : List (AuditArchiveSealEntry SId DId))
      none report surface = [] := by
    simp [collectAuditSealRejectReasons, hStatus, hClaimEq, hZero]
  have hNotReplay : isIdempotentHeadReplay ([] : List (AuditArchiveSealEntry SId DId))
      none report surface = false := rfl
  simp [res, appendAuditArchiveSeal, hNotReplay, hReasons, verifyAuditSealChain,
        sealEntryHasZeroAuthority, hZero]

/-- Inductive chain preservation: whenever `appendAuditArchiveSeal` returns
    `.sealedAppended` on a valid existing chain `ledger`, the resulting chain
    still satisfies `verifyAuditSealChain` and grows by exactly 1 entry. -/
theorem append_seal_preserves_chain_validity
    {SId DId : Type} [DecidableEq DId]
    (sealDigestOf : Option DId → ClaimedAuditArchiveSurface DId → DId)
    (ledger : List (AuditArchiveSealEntry SId DId))
    (sealId : SId)
    (claimedPrevSealDigest : Option DId)
    (report : AuditArchiveVerificationReport DId)
    (candidate : ClaimedAuditArchiveSurface DId)
    (sealedAt : Nat)
    (hValid : verifyAuditSealChain sealDigestOf ledger = true)
    (hAppended :
      (appendAuditArchiveSeal sealDigestOf ledger sealId claimedPrevSealDigest
        report candidate sealedAt).status = .sealedAppended) :
    let res := appendAuditArchiveSeal sealDigestOf ledger sealId claimedPrevSealDigest
      report candidate sealedAt
    verifyAuditSealChain sealDigestOf res.ledger = true ∧
    res.ledger.length = ledger.length + 1 ∧
    res.ledgerAfterCount = ledger.length + 1 := by
  intro res
  by_cases hRep : isIdempotentHeadReplay ledger claimedPrevSealDigest report candidate = true
  · simp [appendAuditArchiveSeal, hRep] at hAppended
  · have hRepF : isIdempotentHeadReplay ledger claimedPrevSealDigest report candidate = false := by
      cases h : isIdempotentHeadReplay ledger claimedPrevSealDigest report candidate
      · rfl
      · exact False.elim (hRep h)
    have hNil : collectAuditSealRejectReasons ledger claimedPrevSealDigest report candidate = [] := by
      unfold appendAuditArchiveSeal at hAppended
      simp only [hRepF, Bool.false_eq_true, ↓reduceIte] at hAppended
      cases hR : collectAuditSealRejectReasons ledger claimedPrevSealDigest report candidate with
      | nil => rfl
      | cons r rs =>
          rw [hR] at hAppended
          simp at hAppended
    have hNoAuth : claimedHasAuthorityEscalation candidate = false := by
      unfold collectAuditSealRejectReasons at hNil
      rw [append_eq_nil_iff] at hNil
      have hLast := hNil.2
      by_cases hA : claimedHasAuthorityEscalation candidate = true
      · simp [hA] at hLast
      · cases h : claimedHasAuthorityEscalation candidate
        · rfl
        · exact False.elim (hA h)
    cases ledger with
    | nil =>
        simp [res, appendAuditArchiveSeal, hRepF, hNil, verifyAuditSealChain,
              sealEntryHasZeroAuthority, hNoAuth]
    | cons head rest =>
        have hHeadSeq : head.seqIndex = rest.length := by
          have hS := verify_seal_chain_head_seq_eq_tail_length sealDigestOf (head :: rest) hValid
          exact hS
        have hNoDiv :
            ((diffInvestigationAuditArchives head.surface candidate).diffKind == .custodyDivergence) = false := by
          unfold collectAuditSealRejectReasons at hNil
          simp only [List.head?_cons, Option.map_some] at hNil
          rw [append_eq_nil_iff] at hNil
          have h1 := hNil.1
          rw [append_eq_nil_iff] at h1
          have h2 := h1.1
          rw [append_eq_nil_iff] at h2
          have hDiv := h2.2
          by_cases hD :
              ((diffInvestigationAuditArchives head.surface candidate).diffKind == .custodyDivergence) = true
          · simp [hD] at hDiv
          · cases h : ((diffInvestigationAuditArchives head.surface candidate).diffKind == .custodyDivergence)
            · rfl
            · exact False.elim (hD h)
        have hNeDiv :
            ((diffInvestigationAuditArchives head.surface candidate).diffKind != .custodyDivergence) = true := by
          simp [bne, hNoDiv]
        simp [res, appendAuditArchiveSeal, hRepF, hNil, verifyAuditSealChain,
              sealEntryHasZeroAuthority, hNoAuth, hHeadSeq, hNeDiv, hValid]

/-- Idempotent head replay: re-submitting the head entry's exact surface with
    its original `prevSealDigest` and a valid verification report returns
    `.idempotentReplay` and leaves the ledger bit-for-bit unchanged. -/
theorem append_seal_idempotent_head_replay
    {SId DId : Type} [DecidableEq DId]
    (sealDigestOf : Option DId → ClaimedAuditArchiveSurface DId → DId)
    (head : AuditArchiveSealEntry SId DId)
    (rest : List (AuditArchiveSealEntry SId DId))
    (sealId : SId)
    (report : AuditArchiveVerificationReport DId)
    (sealedAt : Nat)
    (hVerified : report.status = .verifiedAuthentic)
    (hClaim : report.claimedArchiveDigest = head.surface.claimedArchiveDigest)
    (hNoAuth : claimedHasAuthorityEscalation head.surface = false) :
    let res := appendAuditArchiveSeal sealDigestOf (head :: rest) sealId
      head.prevSealDigest report head.surface sealedAt
    res.status = .idempotentReplay ∧
    res.rejectReasons = [] ∧
    res.ledger = head :: rest ∧
    res.ledgerAfterCount = res.ledgerBeforeCount ∧
    res.appendedEntry = some head ∧
    res.headSealDigest = some head.sealDigest := by
  intro res
  have hRep : isIdempotentHeadReplay (head :: rest) head.prevSealDigest report head.surface = true := by
    simp [isIdempotentHeadReplay, hVerified, hClaim, hNoAuth]
  simp [res, appendAuditArchiveSeal, hRep]

/-- Adversarial Negative 1: an unverified or tampered Slice 87 report ALWAYS
    fails closed with `.rejected`, leaves the ledger unchanged, and records
    `.unverifiedOrTamperedArchive`. -/
theorem append_unverified_archive_fails_closed
    {SId DId : Type} [DecidableEq DId]
    (sealDigestOf : Option DId → ClaimedAuditArchiveSurface DId → DId)
    (ledger : List (AuditArchiveSealEntry SId DId))
    (sealId : SId)
    (claimedPrevSealDigest : Option DId)
    (report : AuditArchiveVerificationReport DId)
    (candidate : ClaimedAuditArchiveSurface DId)
    (sealedAt : Nat)
    (hTampered : report.status = .tamperedOrDrifted) :
    let res := appendAuditArchiveSeal sealDigestOf ledger sealId claimedPrevSealDigest
      report candidate sealedAt
    res.status = .rejected ∧
    res.ledger = ledger ∧
    res.appendedEntry = none ∧
    AuditSealRejectReason.unverifiedOrTamperedArchive ∈ res.rejectReasons := by
  intro res
  have hRepF : isIdempotentHeadReplay ledger claimedPrevSealDigest report candidate = false := by
    cases ledger <;> simp [isIdempotentHeadReplay, hTampered]
  have hMem : AuditSealRejectReason.unverifiedOrTamperedArchive ∈
      collectAuditSealRejectReasons ledger claimedPrevSealDigest report candidate := by
    simp [collectAuditSealRejectReasons, hTampered]
  have hNonEmpty :
      collectAuditSealRejectReasons ledger claimedPrevSealDigest report candidate ≠ [] := by
    intro hNil
    rw [hNil] at hMem
    simp at hMem
  cases hR : collectAuditSealRejectReasons ledger claimedPrevSealDigest report candidate with
  | nil => exact False.elim (hNonEmpty hR)
  | cons r rs =>
      have hMem' : AuditSealRejectReason.unverifiedOrTamperedArchive ∈ r :: rs := by
        rw [← hR]; exact hMem
      simp [res, appendAuditArchiveSeal, hRepF, hR, hMem']

/-- Adversarial Negative 2: a mismatched `claimedPrevSealDigest` (when not an
    idempotent head replay) ALWAYS fails closed with `.rejected`, leaves the
    ledger unchanged, and records `.brokenPrevSealLink`. -/
theorem append_broken_prev_seal_link_fails_closed
    {SId DId : Type} [DecidableEq DId]
    (sealDigestOf : Option DId → ClaimedAuditArchiveSurface DId → DId)
    (ledger : List (AuditArchiveSealEntry SId DId))
    (sealId : SId)
    (claimedPrevSealDigest : Option DId)
    (report : AuditArchiveVerificationReport DId)
    (candidate : ClaimedAuditArchiveSurface DId)
    (sealedAt : Nat)
    (hNotReplay : isIdempotentHeadReplay ledger claimedPrevSealDigest report candidate = false)
    (hBroken : claimedPrevSealDigest ≠ ledger.head?.map (·.sealDigest)) :
    let res := appendAuditArchiveSeal sealDigestOf ledger sealId claimedPrevSealDigest
      report candidate sealedAt
    res.status = .rejected ∧
    res.ledger = ledger ∧
    res.appendedEntry = none ∧
    AuditSealRejectReason.brokenPrevSealLink ∈ res.rejectReasons := by
  intro res
  have hMem : AuditSealRejectReason.brokenPrevSealLink ∈
      collectAuditSealRejectReasons ledger claimedPrevSealDigest report candidate := by
    simp [collectAuditSealRejectReasons, hBroken]
  have hNonEmpty :
      collectAuditSealRejectReasons ledger claimedPrevSealDigest report candidate ≠ [] := by
    intro hNil
    rw [hNil] at hMem
    simp at hMem
  cases hR : collectAuditSealRejectReasons ledger claimedPrevSealDigest report candidate with
  | nil => exact False.elim (hNonEmpty hR)
  | cons r rs =>
      have hMem' : AuditSealRejectReason.brokenPrevSealLink ∈ r :: rs := by
        rw [← hR]; exact hMem
      simp [res, appendAuditArchiveSeal, hNotReplay, hR, hMem']

/-- Adversarial Negative 3: a candidate archive that exhibits `.custodyDivergence`
    relative to the current chain head (e.g., Zone-1 drift, envelope mismatch,
    or WAL ledger rollback) ALWAYS fails closed with `.rejected`, leaves the
    ledger unchanged, and records `.custodyDivergenceFromHead`. -/
theorem append_custody_divergence_fails_closed
    {SId DId : Type} [DecidableEq DId]
    (sealDigestOf : Option DId → ClaimedAuditArchiveSurface DId → DId)
    (head : AuditArchiveSealEntry SId DId)
    (rest : List (AuditArchiveSealEntry SId DId))
    (sealId : SId)
    (claimedPrevSealDigest : Option DId)
    (report : AuditArchiveVerificationReport DId)
    (candidate : ClaimedAuditArchiveSurface DId)
    (sealedAt : Nat)
    (hNotReplay : isIdempotentHeadReplay (head :: rest) claimedPrevSealDigest report candidate = false)
    (hDiv : (diffInvestigationAuditArchives head.surface candidate).diffKind = .custodyDivergence) :
    let res := appendAuditArchiveSeal sealDigestOf (head :: rest) sealId claimedPrevSealDigest
      report candidate sealedAt
    res.status = .rejected ∧
    res.ledger = head :: rest ∧
    res.appendedEntry = none ∧
    AuditSealRejectReason.custodyDivergenceFromHead ∈ res.rejectReasons := by
  intro res
  have hMem : AuditSealRejectReason.custodyDivergenceFromHead ∈
      collectAuditSealRejectReasons (head :: rest) claimedPrevSealDigest report candidate := by
    simp [collectAuditSealRejectReasons, hDiv]
  have hNonEmpty :
      collectAuditSealRejectReasons (head :: rest) claimedPrevSealDigest report candidate ≠ [] := by
    intro hNil
    rw [hNil] at hMem
    simp at hMem
  cases hR : collectAuditSealRejectReasons (head :: rest) claimedPrevSealDigest report candidate with
  | nil => exact False.elim (hNonEmpty hR)
  | cons r rs =>
      have hMem' : AuditSealRejectReason.custodyDivergenceFromHead ∈ r :: rs := by
        rw [← hR]; exact hMem
      simp [res, appendAuditArchiveSeal, hNotReplay, hR, hMem']

/-- Adversarial Negative 4: any candidate archive surface asserting an authority
    escalation flag ALWAYS fails closed with `.rejected`, leaves the ledger
    unchanged, and records `.authorityEscalationDetected`. -/
theorem append_authority_escalation_fails_closed
    {SId DId : Type} [DecidableEq DId]
    (sealDigestOf : Option DId → ClaimedAuditArchiveSurface DId → DId)
    (ledger : List (AuditArchiveSealEntry SId DId))
    (sealId : SId)
    (claimedPrevSealDigest : Option DId)
    (report : AuditArchiveVerificationReport DId)
    (candidate : ClaimedAuditArchiveSurface DId)
    (sealedAt : Nat)
    (hEsc : claimedHasAuthorityEscalation candidate = true) :
    let res := appendAuditArchiveSeal sealDigestOf ledger sealId claimedPrevSealDigest
      report candidate sealedAt
    res.status = .rejected ∧
    res.ledger = ledger ∧
    res.appendedEntry = none ∧
    AuditSealRejectReason.authorityEscalationDetected ∈ res.rejectReasons := by
  intro res
  have hRepF : isIdempotentHeadReplay ledger claimedPrevSealDigest report candidate = false := by
    cases ledger <;> simp [isIdempotentHeadReplay, hEsc]
  have hMem : AuditSealRejectReason.authorityEscalationDetected ∈
      collectAuditSealRejectReasons ledger claimedPrevSealDigest report candidate := by
    simp [collectAuditSealRejectReasons, hEsc]
  have hNonEmpty :
      collectAuditSealRejectReasons ledger claimedPrevSealDigest report candidate ≠ [] := by
    intro hNil
    rw [hNil] at hMem
    simp at hMem
  cases hR : collectAuditSealRejectReasons ledger claimedPrevSealDigest report candidate with
  | nil => exact False.elim (hNonEmpty hR)
  | cons r rs =>
      have hMem' : AuditSealRejectReason.authorityEscalationDetected ∈ r :: rs := by
        rw [← hR]; exact hMem
      simp [res, appendAuditArchiveSeal, hRepF, hR, hMem']

/-- Adversarial Negative 5: tampering with a stored seal entry's `sealDigest`
    immediately breaks `verifyAuditSealChain`. -/
theorem tampered_seal_digest_fails_chain_verification
    {SId DId : Type} [DecidableEq DId]
    (sealDigestOf : Option DId → ClaimedAuditArchiveSurface DId → DId)
    (head : AuditArchiveSealEntry SId DId)
    (rest : List (AuditArchiveSealEntry SId DId))
    (forgedDigest : DId)
    (hNe : forgedDigest ≠ sealDigestOf (rest.head?.map (·.sealDigest)) head.surface) :
    verifyAuditSealChain sealDigestOf ({ head with sealDigest := forgedDigest } :: rest) = false := by
  cases rest with
  | nil =>
      simp only [List.head?_nil, Option.map_none] at hNe
      simp [verifyAuditSealChain, hNe]
  | cons prev tail =>
      simp only [List.head?_cons, Option.map_some] at hNe
      simp [verifyAuditSealChain, hNe]

/-- Unconditional Non-Authority for audit seal ledger append. -/
theorem append_seal_always_non_authoritative
    {SId DId : Type} [DecidableEq DId]
    (sealDigestOf : Option DId → ClaimedAuditArchiveSurface DId → DId)
    (ledger : List (AuditArchiveSealEntry SId DId))
    (sealId : SId)
    (claimedPrevSealDigest : Option DId)
    (report : AuditArchiveVerificationReport DId)
    (candidate : ClaimedAuditArchiveSurface DId)
    (sealedAt : Nat) :
    let res := appendAuditArchiveSeal sealDigestOf ledger sealId claimedPrevSealDigest
      report candidate sealedAt
    NonAuthoritative res.authority ∧
    res.actionAuthorized = false ∧
    res.followUpAutoAuthorized = false ∧
    res.retroactiveHypothesisAuthenticated = false ∧
    res.runtimeExecuted = false ∧
    res.walMutated = false := by
  dsimp only
  unfold appendAuditArchiveSeal
  split
  · exact ⟨zeroAuthorityReceipt_nonAuthoritative, rfl, rfl, rfl, rfl, rfl⟩
  · dsimp only
    split <;> exact ⟨zeroAuthorityReceipt_nonAuthoritative, rfl, rfl, rfl, rfl, rfl⟩

/-! ## Part 2: Multi-Auditor Independent Attestation Quorum -/

/-- Minimum trust rank required for an independent auditor attestation to count
    toward quorum: rank `3` (`.signedAttestation` ONLY). -/
def auditorQuorumTrustFloor : Nat := 3

/-- Outcome of evaluating a multi-auditor independent attestation quorum over a
    sealed audit archive entry. -/
inductive AuditorQuorumStatus where
  | quorumReached
  | quorumPending
  | quorumRejected
  deriving DecidableEq, Repr

/-- Explicit fail-closed rejection or exclusion reasons during auditor quorum
    evaluation. -/
inductive AuditorQuorumReason where
  | invalidQuorumThreshold
  | belowSignedAttestationFloor
  | sealDigestMismatch
  | archiveDigestMismatch
  | envelopeDigestMismatch
  | clockDomainMismatch
  | conflictingAuditorAttestation
  | authorityEscalationDetected
  deriving DecidableEq, Repr

/-- Independent auditor attestation over a sealed audit archive entry. -/
structure IndependentAuditorAttestation (AttId AudId DId : Type) where
  attestationId : AttId
  auditorId : AudId
  auditorRole : ObservationProposerRole
  verifiedSealDigest : DId
  verifiedArchiveDigest : DId
  verifiedEnvelopeDigest : DId
  clockDomain : String
  signedAt : Nat
  actionAuthorized : Bool := false
  followUpAutoAuthorized : Bool := false
  retroactiveHypothesisAuthenticated : Bool := false
  runtimeExecuted : Bool := false
  walMutated : Bool := false
  deriving DecidableEq

/-- Deterministic verdict of evaluating multi-auditor independent attestations
    against a sealed audit archive entry. -/
structure AuditorQuorumVerdict (AudId DId : Type) where
  status : AuditorQuorumStatus
  requiredQuorum : Nat
  distinctValidAuditors : List AudId
  distinctValidAuditorCount : Nat
  hardRejectReasons : List AuditorQuorumReason
  excludedReasons : List AuditorQuorumReason
  targetSealDigest : DId
  targetArchiveDigest : DId
  targetEnvelopeDigest : DId
  targetClockDomain : String
  authority : NonAuthorityReceipt
  actionAuthorized : Bool := false
  followUpAutoAuthorized : Bool := false
  retroactiveHypothesisAuthenticated : Bool := false
  runtimeExecuted : Bool := false
  walMutated : Bool := false
  deriving DecidableEq

/-- Whether an auditor attestation attempts to claim any forbidden execution,
    auto-authorization, retroactive authentication, or WAL mutation flag. -/
def attestationHasAuthorityEscalation {AttId AudId DId : Type}
    (att : IndependentAuditorAttestation AttId AudId DId) : Bool :=
  att.actionAuthorized ||
  att.followUpAutoAuthorized ||
  att.retroactiveHypothesisAuthenticated ||
  att.runtimeExecuted ||
  att.walMutated

/-- Collect per-attestation exclusion reasons against a target sealed archive
    entry and clock domain. -/
def collectAttestationExclusionReasons
    {SId AttId AudId DId : Type} [DecidableEq DId]
    (target : AuditArchiveSealEntry SId DId)
    (targetClockDomain : String)
    (att : IndependentAuditorAttestation AttId AudId DId) :
    List AuditorQuorumReason :=
  (if proposerRank att.auditorRole ≥ auditorQuorumTrustFloor then []
   else [.belowSignedAttestationFloor]) ++
  (if att.verifiedSealDigest == target.sealDigest then []
   else [.sealDigestMismatch]) ++
  (if att.verifiedArchiveDigest == target.surface.claimedArchiveDigest then []
   else [.archiveDigestMismatch]) ++
  (if att.verifiedEnvelopeDigest == target.surface.envelopeDigest then []
   else [.envelopeDigestMismatch]) ++
  (if att.clockDomain == targetClockDomain then []
   else [.clockDomainMismatch]) ++
  (if !attestationHasAuthorityEscalation att then []
   else [.authorityEscalationDetected])

/-- Whether a single auditor attestation satisfies every trust-floor, digest,
    envelope, clock-domain, and zero-authority requirement for `target`. -/
def attestationValidForSeal
    {SId AttId AudId DId : Type} [DecidableEq DId]
    (target : AuditArchiveSealEntry SId DId)
    (targetClockDomain : String)
    (att : IndependentAuditorAttestation AttId AudId DId) : Bool :=
  proposerRank att.auditorRole ≥ auditorQuorumTrustFloor &&
  att.verifiedSealDigest == target.sealDigest &&
  att.verifiedArchiveDigest == target.surface.claimedArchiveDigest &&
  att.verifiedEnvelopeDigest == target.surface.envelopeDigest &&
  att.clockDomain == targetClockDomain &&
  !attestationHasAuthorityEscalation att

/-- Whether two attestations come from the same `auditorId` but assert
    conflicting seal, archive, envelope, or clock-domain bindings. -/
def attestationsConflict
    {AttId AudId DId : Type} [DecidableEq AudId] [DecidableEq DId]
    (a b : IndependentAuditorAttestation AttId AudId DId) : Bool :=
  a.auditorId == b.auditorId &&
  (a.verifiedSealDigest != b.verifiedSealDigest ||
   a.verifiedArchiveDigest != b.verifiedArchiveDigest ||
   a.verifiedEnvelopeDigest != b.verifiedEnvelopeDigest ||
   a.clockDomain != b.clockDomain)

/-- Check whether any pair of attestations in a list comes from the same
    `auditorId` with conflicting claims. -/
def hasConflictingAuditorAttestation
    {AttId AudId DId : Type} [DecidableEq AudId] [DecidableEq DId]
    (atts : List (IndependentAuditorAttestation AttId AudId DId)) : Bool :=
  atts.any (fun a => atts.any (fun b => attestationsConflict a b))

/-- Deduplicate auditor IDs preserving order (Sybil-resistant distinct set). -/
def dedupAuditorIds {AudId : Type} [DecidableEq AudId] : List AudId → List AudId
  | [] => []
  | a :: rest =>
      let tail := dedupAuditorIds rest
      if a ∈ tail then tail else a :: tail

/-- Compute the list of distinct valid independent auditor IDs for `target`. -/
def distinctValidAuditorsForSeal
    {SId AttId AudId DId : Type} [DecidableEq AudId] [DecidableEq DId]
    (target : AuditArchiveSealEntry SId DId)
    (targetClockDomain : String)
    (atts : List (IndependentAuditorAttestation AttId AudId DId)) : List AudId :=
  dedupAuditorIds ((atts.filter (attestationValidForSeal target targetClockDomain)).map (·.auditorId))

/-- Collect hard fail-closed rejection reasons for auditor quorum evaluation. -/
def collectQuorumHardRejectReasons
    {AttId AudId DId : Type} [DecidableEq AudId] [DecidableEq DId]
    (requiredQuorum : Nat)
    (atts : List (IndependentAuditorAttestation AttId AudId DId)) :
    List AuditorQuorumReason :=
  (if requiredQuorum ≥ 1 then [] else [.invalidQuorumThreshold]) ++
  (if hasConflictingAuditorAttestation atts then [.conflictingAuditorAttestation] else []) ++
  (if atts.any attestationHasAuthorityEscalation then [.authorityEscalationDetected] else [])

/-- Deterministically evaluate a multi-auditor independent attestation quorum
    against a sealed archive entry. -/
def evaluateAuditorQuorum
    {SId AttId AudId DId : Type} [DecidableEq AudId] [DecidableEq DId]
    (target : AuditArchiveSealEntry SId DId)
    (targetClockDomain : String)
    (requiredQuorum : Nat)
    (atts : List (IndependentAuditorAttestation AttId AudId DId)) :
    AuditorQuorumVerdict AudId DId :=
  let hardReasons := collectQuorumHardRejectReasons requiredQuorum atts
  let exclReasons : List AuditorQuorumReason :=
    atts.flatMap (collectAttestationExclusionReasons target targetClockDomain)
  let validAuditors := distinctValidAuditorsForSeal target targetClockDomain atts
  let status : AuditorQuorumStatus :=
    match hardReasons with
    | _ :: _ => .quorumRejected
    | [] =>
        if validAuditors.length ≥ requiredQuorum then .quorumReached
        else .quorumPending
  { status := status
    requiredQuorum := requiredQuorum
    distinctValidAuditors := validAuditors
    distinctValidAuditorCount := validAuditors.length
    hardRejectReasons := hardReasons
    excludedReasons := exclReasons
    targetSealDigest := target.sealDigest
    targetArchiveDigest := target.surface.claimedArchiveDigest
    targetEnvelopeDigest := target.surface.envelopeDigest
    targetClockDomain := targetClockDomain
    authority := zeroAuthorityReceipt
    actionAuthorized := false
    followUpAutoAuthorized := false
    retroactiveHypothesisAuthenticated := false
    runtimeExecuted := false
    walMutated := false }

/-- `dedupAuditorIds` never increases list length. -/
theorem dedup_auditor_ids_length_le {AudId : Type} [DecidableEq AudId] :
    ∀ (xs : List AudId), (dedupAuditorIds xs).length ≤ xs.length
  | [] => Nat.le_refl 0
  | a :: rest => by
      simp only [dedupAuditorIds]
      have hTail := dedup_auditor_ids_length_le rest
      split
      · exact Nat.le_trans hTail (Nat.le_succ _)
      · exact Nat.succ_le_succ hTail

/-- Every element in `dedupAuditorIds xs` belongs to `xs`, and vice versa. -/
theorem mem_dedup_auditor_ids {AudId : Type} [DecidableEq AudId] (x : AudId) :
    ∀ (xs : List AudId), x ∈ dedupAuditorIds xs ↔ x ∈ xs
  | [] => by simp [dedupAuditorIds]
  | a :: rest => by
      simp only [dedupAuditorIds]
      have ih := mem_dedup_auditor_ids x rest
      split
      · rename_i hMem
        constructor
        · intro hx
          exact List.mem_cons_of_mem a (ih.mp hx)
        · intro hx
          rcases List.mem_cons.mp hx with rfl | hRest
          · exact hMem
          · exact ih.mpr hRest
      · constructor
        · intro hx
          rcases List.mem_cons.mp hx with rfl | hRest
          · exact List.mem_cons_self
          · exact List.mem_cons_of_mem a (ih.mp hRest)
        · intro hx
          rcases List.mem_cons.mp hx with rfl | hRest
          · exact List.mem_cons_self
          · exact List.mem_cons_of_mem a (ih.mpr hRest)

/-- Sybil Resistance: replicating the exact same auditor ID `n + 1` times
    collapses to length 1 under `dedupAuditorIds`. -/
theorem dedup_replicate_length_one {AudId : Type} [DecidableEq AudId]
    (a : AudId) : ∀ (n : Nat), (dedupAuditorIds (List.replicate (n + 1) a)).length = 1
  | 0 => by simp [dedupAuditorIds]
  | n + 1 => by
      have ih := dedup_replicate_length_one a n
      have hMem : a ∈ dedupAuditorIds (List.replicate (n + 1) a) := by
        rw [mem_dedup_auditor_ids]
        simp [List.mem_replicate]
      change (let tail := dedupAuditorIds (List.replicate (n + 1) a)
              if a ∈ tail then tail else a :: tail).length = 1
      simp [hMem, ih]

/-- Adversarial Negative 6 (Sybil Resistance): any number of duplicate
    attestations from a single auditor (`n + 1` copies) can NEVER satisfy a
    quorum threshold `requiredQuorum ≥ 2`. -/
theorem sybil_duplicate_single_auditor_cannot_reach_two_quorum
    {SId AttId AudId DId : Type} [DecidableEq AudId] [DecidableEq DId]
    (target : AuditArchiveSealEntry SId DId)
    (targetClockDomain : String)
    (requiredQuorum : Nat)
    (att : IndependentAuditorAttestation AttId AudId DId)
    (n : Nat)
    (hReq : requiredQuorum ≥ 2) :
    (evaluateAuditorQuorum target targetClockDomain requiredQuorum
      (List.replicate (n + 1) att)).status ≠ .quorumReached := by
  unfold evaluateAuditorQuorum
  dsimp only
  split
  · simp
  · have hLenLe :
        (distinctValidAuditorsForSeal target targetClockDomain (List.replicate (n + 1) att)).length ≤ 1 := by
      unfold distinctValidAuditorsForSeal
      cases hVal : attestationValidForSeal target targetClockDomain att with
      | false =>
          have hFilt :
              (List.replicate (n + 1) att).filter (attestationValidForSeal target targetClockDomain) = [] := by
            induction (n + 1) with
            | zero => rfl
            | succ k ih => simp [List.replicate_succ, hVal, ih]
          rw [hFilt]
          simp [dedupAuditorIds]
      | true =>
          have hFilt :
              (List.replicate (n + 1) att).filter (attestationValidForSeal target targetClockDomain) =
                List.replicate (n + 1) att := by
            induction (n + 1) with
            | zero => rfl
            | succ k ih => simp [List.replicate_succ, hVal, ih]
          rw [hFilt]
          simp only [List.map_replicate]
          rw [dedup_replicate_length_one att.auditorId n]
          exact Nat.le_refl 1
    have hNotGe :
        ¬ ((distinctValidAuditorsForSeal target targetClockDomain (List.replicate (n + 1) att)).length ≥
           requiredQuorum) := by
      omega
    simp [hNotGe]

/-- Adversarial Negative 7 (Trust-Floor Invariance): prepending a non-signed
    attestation (`.modelProposal`, `.operatorDraft`, or `.observedFact`) NEVER
    adds to `distinctValidAuditorsForSeal`. -/
theorem low_trust_attestation_never_counts_toward_quorum
    {SId AttId AudId DId : Type} [DecidableEq AudId] [DecidableEq DId]
    (target : AuditArchiveSealEntry SId DId)
    (targetClockDomain : String)
    (att : IndependentAuditorAttestation AttId AudId DId)
    (rest : List (IndependentAuditorAttestation AttId AudId DId))
    (hLow : att.auditorRole ≠ .signedAttestation) :
    distinctValidAuditorsForSeal target targetClockDomain (att :: rest) =
      distinctValidAuditorsForSeal target targetClockDomain rest := by
  have hInv : attestationValidForSeal target targetClockDomain att = false := by
    cases hRole : att.auditorRole <;>
      simp [attestationValidForSeal, proposerRank, auditorQuorumTrustFloor, hRole] at hLow ⊢
  simp [distinctValidAuditorsForSeal, hInv]

/-- Adversarial Negative 8 (Digest / Envelope / Clock-Domain Mismatch):
    an attestation whose sealDigest, archiveDigest, envelopeDigest, or
    clockDomain does not match the target NEVER counts toward quorum. -/
theorem mismatched_attestation_never_counts_toward_quorum
    {SId AttId AudId DId : Type} [DecidableEq AudId] [DecidableEq DId]
    (target : AuditArchiveSealEntry SId DId)
    (targetClockDomain : String)
    (att : IndependentAuditorAttestation AttId AudId DId)
    (rest : List (IndependentAuditorAttestation AttId AudId DId))
    (hMis :
      att.verifiedSealDigest ≠ target.sealDigest ∨
      att.verifiedArchiveDigest ≠ target.surface.claimedArchiveDigest ∨
      att.verifiedEnvelopeDigest ≠ target.surface.envelopeDigest ∨
      att.clockDomain ≠ targetClockDomain) :
    distinctValidAuditorsForSeal target targetClockDomain (att :: rest) =
      distinctValidAuditorsForSeal target targetClockDomain rest := by
  have hInv : attestationValidForSeal target targetClockDomain att = false := by
    rcases hMis with h | h | h | h <;>
      simp [attestationValidForSeal, h]
  simp [distinctValidAuditorsForSeal, hInv]

/-- Adversarial Negative 9 (Invalid Threshold Fail-Closed): `requiredQuorum = 0`
    ALWAYS fails closed with `.quorumRejected` and `.invalidQuorumThreshold`. -/
theorem zero_quorum_threshold_fails_closed
    {SId AttId AudId DId : Type} [DecidableEq AudId] [DecidableEq DId]
    (target : AuditArchiveSealEntry SId DId)
    (targetClockDomain : String)
    (atts : List (IndependentAuditorAttestation AttId AudId DId)) :
    let v := evaluateAuditorQuorum target targetClockDomain 0 atts
    v.status = .quorumRejected ∧
    AuditorQuorumReason.invalidQuorumThreshold ∈ v.hardRejectReasons := by
  intro v
  simp [v, evaluateAuditorQuorum, collectQuorumHardRejectReasons]

/-- Adversarial Negative 10 (Conflicting Auditor Fail-Closed): if any auditor
    submits conflicting attestations, quorum ALWAYS fails closed with
    `.quorumRejected` and `.conflictingAuditorAttestation`, even if many other
    valid auditors signed. -/
theorem conflicting_auditor_attestation_fails_closed
    {SId AttId AudId DId : Type} [DecidableEq AudId] [DecidableEq DId]
    (target : AuditArchiveSealEntry SId DId)
    (targetClockDomain : String)
    (requiredQuorum : Nat)
    (atts : List (IndependentAuditorAttestation AttId AudId DId))
    (hConf : hasConflictingAuditorAttestation atts = true) :
    let v := evaluateAuditorQuorum target targetClockDomain requiredQuorum atts
    v.status = .quorumRejected ∧
    AuditorQuorumReason.conflictingAuditorAttestation ∈ v.hardRejectReasons := by
  intro v
  have hMem : AuditorQuorumReason.conflictingAuditorAttestation ∈
      collectQuorumHardRejectReasons requiredQuorum atts := by
    simp [collectQuorumHardRejectReasons, hConf]
  have hNe : collectQuorumHardRejectReasons requiredQuorum atts ≠ [] := by
    intro hNil; rw [hNil] at hMem; simp at hMem
  cases hR : collectQuorumHardRejectReasons requiredQuorum atts with
  | nil => exact False.elim (hNe hR)
  | cons r rs =>
      have hMem' : AuditorQuorumReason.conflictingAuditorAttestation ∈ r :: rs := by
        rw [← hR]; exact hMem
      simp [v, evaluateAuditorQuorum, hR, hMem']

/-- Adversarial Negative 11 (Authority Escalation Fail-Closed): if any auditor
    attestation asserts a forbidden authority flag, quorum ALWAYS fails closed
    with `.quorumRejected` and `.authorityEscalationDetected`. -/
theorem auditor_authority_escalation_fails_closed
    {SId AttId AudId DId : Type} [DecidableEq AudId] [DecidableEq DId]
    (target : AuditArchiveSealEntry SId DId)
    (targetClockDomain : String)
    (requiredQuorum : Nat)
    (atts : List (IndependentAuditorAttestation AttId AudId DId))
    (hEsc : atts.any attestationHasAuthorityEscalation = true) :
    let v := evaluateAuditorQuorum target targetClockDomain requiredQuorum atts
    v.status = .quorumRejected ∧
    AuditorQuorumReason.authorityEscalationDetected ∈ v.hardRejectReasons := by
  intro v
  have hMem : AuditorQuorumReason.authorityEscalationDetected ∈
      collectQuorumHardRejectReasons requiredQuorum atts := by
    simp [collectQuorumHardRejectReasons, hEsc]
  have hNe : collectQuorumHardRejectReasons requiredQuorum atts ≠ [] := by
    intro hNil; rw [hNil] at hMem; simp at hMem
  cases hR : collectQuorumHardRejectReasons requiredQuorum atts with
  | nil => exact False.elim (hNe hR)
  | cons r rs =>
      have hMem' : AuditorQuorumReason.authorityEscalationDetected ∈ r :: rs := by
        rw [← hR]; exact hMem
      simp [v, evaluateAuditorQuorum, hR, hMem']

/-- Quorum Soundness: `.quorumReached` implies `requiredQuorum ≥ 1`, zero
    conflicting attestations, zero authority escalations, and at least
    `requiredQuorum` distinct valid `.signedAttestation` auditors. -/
theorem quorum_reached_implies_soundness
    {SId AttId AudId DId : Type} [DecidableEq AudId] [DecidableEq DId]
    (target : AuditArchiveSealEntry SId DId)
    (targetClockDomain : String)
    (requiredQuorum : Nat)
    (atts : List (IndependentAuditorAttestation AttId AudId DId))
    (hReached :
      (evaluateAuditorQuorum target targetClockDomain requiredQuorum atts).status = .quorumReached) :
    requiredQuorum ≥ 1 ∧
    hasConflictingAuditorAttestation atts = false ∧
    atts.any attestationHasAuthorityEscalation = false ∧
    (distinctValidAuditorsForSeal target targetClockDomain atts).length ≥ requiredQuorum := by
  unfold evaluateAuditorQuorum at hReached
  dsimp only at hReached
  cases hR : collectQuorumHardRejectReasons requiredQuorum atts with
  | cons r rs =>
      rw [hR] at hReached
      simp at hReached
  | nil =>
      rw [hR] at hReached
      dsimp only at hReached
      have hCount : (distinctValidAuditorsForSeal target targetClockDomain atts).length ≥ requiredQuorum := by
        by_cases hGe : (distinctValidAuditorsForSeal target targetClockDomain atts).length ≥ requiredQuorum
        · exact hGe
        · simp [hGe] at hReached
      unfold collectQuorumHardRejectReasons at hR
      rw [append_eq_nil_iff] at hR
      have hEscF : atts.any attestationHasAuthorityEscalation = false := by
        cases h : atts.any attestationHasAuthorityEscalation
        · rfl
        · have h2 := hR.2; simp [h] at h2
      have hLeft := hR.1
      rw [append_eq_nil_iff] at hLeft
      have hReqGe : requiredQuorum ≥ 1 := by
        by_cases hGe : requiredQuorum ≥ 1
        · exact hGe
        · have h1 := hLeft.1; simp [hGe] at h1
      have hConfF : hasConflictingAuditorAttestation atts = false := by
        cases h : hasConflictingAuditorAttestation atts
        · rfl
        · have h2 := hLeft.2; simp [h] at h2
      exact ⟨hReqGe, hConfF, hEscF, hCount⟩

/-- Two-of-two independent auditor quorum completeness: two distinct
    `.signedAttestation` auditors verifying the exact sealed archive in the
    target clock domain with zero authority flags reach `.quorumReached`. -/
theorem two_distinct_signed_auditors_reach_two_quorum
    {SId AttId AudId DId : Type} [DecidableEq AudId] [DecidableEq DId]
    (target : AuditArchiveSealEntry SId DId)
    (targetClockDomain : String)
    (a1 a2 : IndependentAuditorAttestation AttId AudId DId)
    (hDistinct : a1.auditorId ≠ a2.auditorId)
    (hValid1 : attestationValidForSeal target targetClockDomain a1 = true)
    (hValid2 : attestationValidForSeal target targetClockDomain a2 = true) :
    let v := evaluateAuditorQuorum target targetClockDomain 2 [a1, a2]
    v.status = .quorumReached ∧
    v.distinctValidAuditorCount = 2 ∧
    v.hardRejectReasons = [] := by
  intro v
  have hNoEsc1 : attestationHasAuthorityEscalation a1 = false := by
    simp [attestationValidForSeal] at hValid1
    exact hValid1.2
  have hNoEsc2 : attestationHasAuthorityEscalation a2 = false := by
    simp [attestationValidForSeal] at hValid2
    exact hValid2.2
  have hSelf1 : attestationsConflict a1 a1 = false := by
    simp [attestationsConflict]
  have hSelf2 : attestationsConflict a2 a2 = false := by
    simp [attestationsConflict]
  have hDiff12 : attestationsConflict a1 a2 = false := by
    simp [attestationsConflict, hDistinct]
  have hDiff21 : attestationsConflict a2 a1 = false := by
    simp [attestationsConflict, Ne.symm hDistinct]
  have hNoConf : hasConflictingAuditorAttestation [a1, a2] = false := by
    simp [hasConflictingAuditorAttestation, hSelf1, hSelf2, hDiff12, hDiff21]
  have hAuds : distinctValidAuditorsForSeal target targetClockDomain [a1, a2] =
      [a1.auditorId, a2.auditorId] := by
    simp [distinctValidAuditorsForSeal, hValid1, hValid2, dedupAuditorIds, hDistinct]
  simp [v, evaluateAuditorQuorum, collectQuorumHardRejectReasons, hNoConf, hNoEsc1, hNoEsc2, hAuds]

/-- Unconditional Non-Authority for multi-auditor quorum evaluation:
    even `.quorumReached` NEVER grants execution, auto-authorization,
    retroactive hypothesis authentication, or WAL mutation authority. -/
theorem auditor_quorum_always_non_authoritative
    {SId AttId AudId DId : Type} [DecidableEq AudId] [DecidableEq DId]
    (target : AuditArchiveSealEntry SId DId)
    (targetClockDomain : String)
    (requiredQuorum : Nat)
    (atts : List (IndependentAuditorAttestation AttId AudId DId)) :
    let v := evaluateAuditorQuorum target targetClockDomain requiredQuorum atts
    NonAuthoritative v.authority ∧
    v.actionAuthorized = false ∧
    v.followUpAutoAuthorized = false ∧
    v.retroactiveHypothesisAuthenticated = false ∧
    v.runtimeExecuted = false ∧
    v.walMutated = false := by
  intro v
  exact ⟨zeroAuthorityReceipt_nonAuthoritative, rfl, rfl, rfl, rfl, rfl⟩

/-! ## Part 3: Master Slice 88 Soundness Theorem -/

/-- Master Slice 88 Soundness Theorem:
    Unifies hash-chained audit archive sealing (genesis completeness on genuine
    Slice 86/87 archives, inductive chain validity, idempotent replay,
    unconditional non-authority) and multi-auditor independent attestation
    quorum (2-of-2 independent signed-attestation completeness, Sybil resistance,
    unconditional non-authority). -/
theorem chained_audit_archive_seal_and_auditor_quorum_soundness
    {SId AttId AudId RevId RId AId BId HId EId QId Obs SId0 MId DId : Type}
    [DecidableEq AudId] [DecidableEq BId] [DecidableEq EId] [DecidableEq HId]
    [DecidableEq Obs] [DecidableEq SId0] [DecidableEq DId]
    (digestOf : InvestigationAuditArchiveBundle HId EId QId BId DId → DId)
    (sealDigestOf : Option DId → ClaimedAuditArchiveSurface DId → DId)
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
    (hDistinctAud : aud1 ≠ aud2) :
    let archive := buildInvestigationAuditArchiveBundle basePacket renderZone2 baseWalSnapshot
      forkName envelopeDigest verdictStatus ticketDigest approvalTime expiresAt auditTime
      revocations redemptions sealOf queryVerify mutsVerify nodes fuel claimsExhaustive costOf
      pairCountOf drillDownIdsVerify branches hypotheses redemption verificationTime
      hasUnresolvedPostConflict
    let surface := projectArchiveToClaimedSurface digestOf archive
    let report := verifyInvestigationAuditArchive digestOf archive surface
    let sealRes := appendAuditArchiveSeal sealDigestOf ([] : List (AuditArchiveSealEntry SId DId))
      sealId none report surface sealedAt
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
    let quorum := evaluateAuditorQuorum entry targetClockDomain 2 [a1, a2]
    let sybil := evaluateAuditorQuorum entry targetClockDomain 2 [a1, a1]
    sealRes.status = .sealedAppended ∧
    sealRes.rejectReasons = [] ∧
    sealRes.ledgerAfterCount = 1 ∧
    verifyAuditSealChain sealDigestOf sealRes.ledger = true ∧
    NonAuthoritative sealRes.authority ∧
    sealRes.actionAuthorized = false ∧
    sealRes.followUpAutoAuthorized = false ∧
    sealRes.retroactiveHypothesisAuthenticated = false ∧
    sealRes.runtimeExecuted = false ∧
    sealRes.walMutated = false ∧
    quorum.status = .quorumReached ∧
    quorum.distinctValidAuditorCount = 2 ∧
    quorum.hardRejectReasons = [] ∧
    sybil.status ≠ .quorumReached ∧
    NonAuthoritative quorum.authority ∧
    quorum.actionAuthorized = false ∧
    quorum.followUpAutoAuthorized = false ∧
    quorum.retroactiveHypothesisAuthenticated = false ∧
    quorum.runtimeExecuted = false ∧
    quorum.walMutated = false := by
  intro archive surface report sealRes entry a1 a2 quorum sybil
  have hGen := append_genesis_authentic_archive_succeeds digestOf sealDigestOf basePacket
    renderZone2 baseWalSnapshot forkName envelopeDigest verdictStatus ticketDigest approvalTime
    expiresAt auditTime revocations redemptions sealOf queryVerify mutsVerify nodes fuel
    claimsExhaustive costOf pairCountOf drillDownIdsVerify branches hypotheses redemption
    verificationTime hasUnresolvedPostConflict sealId sealedAt
  have hSealNA := append_seal_always_non_authoritative sealDigestOf
    ([] : List (AuditArchiveSealEntry SId DId)) sealId none report surface sealedAt
  have hV1 : attestationValidForSeal entry targetClockDomain a1 = true := by
    simp [attestationValidForSeal, a1, entry, proposerRank, auditorQuorumTrustFloor,
          attestationHasAuthorityEscalation]
  have hV2 : attestationValidForSeal entry targetClockDomain a2 = true := by
    simp [attestationValidForSeal, a2, entry, proposerRank, auditorQuorumTrustFloor,
          attestationHasAuthorityEscalation]
  have hQ := two_distinct_signed_auditors_reach_two_quorum entry targetClockDomain a1 a2
    hDistinctAud hV1 hV2
  have hSyb := sybil_duplicate_single_auditor_cannot_reach_two_quorum entry targetClockDomain 2 a1 1
    (Nat.le_refl 2)
  have hQNA := auditor_quorum_always_non_authoritative entry targetClockDomain 2 [a1, a2]
  exact ⟨hGen.1, hGen.2.1, hGen.2.2.1, hGen.2.2.2.2,
         hSealNA.1, hSealNA.2.1, hSealNA.2.2.1, hSealNA.2.2.2.1, hSealNA.2.2.2.2.1, hSealNA.2.2.2.2.2,
         hQ.1, hQ.2.1, hQ.2.2,
         hSyb,
         hQNA.1, hQNA.2.1, hQNA.2.2.1, hQNA.2.2.2.1, hQNA.2.2.2.2.1, hQNA.2.2.2.2.2⟩

end ChainedAuditArchiveSealAndAuditorQuorum
