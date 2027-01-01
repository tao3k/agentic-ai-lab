-- SPDX-FileCopyrightText: 2026 tao3k team and Contributors
-- SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

import «85-handoff-ticket-redemption-and-post-execution-verification-soundness»

/-!
Slice 86 — Signed-Attestation Handoff Ticket Revocation, TTL Expiry Fence,
& Immutable Cross-Session Audit Archive Closure Soundness
(`TicketRevocationExpiryAndAuditArchiveClosure`).

Formally proves the Stage 27 governance closure extending Slice 85:

1. **Signed-Attestation Handoff Ticket Revocation Ledger (Append-Only, Replay-Safe)**:
   - Recording a ticket revocation enforces 8 fail-closed boundary guards:
     (1) verdict must be `.handoffReady` (`revocation_rejects_non_ready_verdict`),
     (2) revoker role meets `'signed-attestation` floor `rank ≥ 3` — rejecting
         `.modelProposal` (0), `.operatorDraft` (1), and peer `.observedFact` (2)
         (`revocation_rejects_below_signed_attestation`),
     (3) exact `envelopeDigest` binding (`revocation_rejects_envelope_digest_mismatch`),
     (4) exact `ticketDigest` binding against the verdict's bound ticket
         (`revocation_rejects_ticket_digest_mismatch`),
     (5) exact `clockDomain` binding (`revocation_rejects_clock_domain_mismatch`),
     (6) monotone revocation time `revokedAt ≥ approvalTime`
         (`revocation_rejects_non_monotone_revocation_time`),
     (7) non-retroactivity: cannot revoke a ticket already recorded in the
         redemption ledger (`revocation_rejects_already_redeemed_ticket`),
     (8) conflicting duplicate revocation anti-replay fence: if `ticketDigest`
         was already revoked under a DIFFERENT `revocationDigest`, reject
         fail-closed with zero mutation
         (`revocation_rejects_conflicting_duplicate_revocation`).
   - Exact idempotent retry: re-submitting the exact same
     `(ticketDigest, revocationDigest)` returns `.idempotentReplay` with
     `changed = false` (`revocation_idempotent_on_identical_request`).
   - Append-only monotonicity and non-retroactivity: prior revocations are never
     removed (`revocation_ledger_append_only_monotonic`), prior redemptions are
     never erased (`revocation_never_erases_prior_redemption`), and revocation
     never grants execution authority (`revocation_always_non_authoritative`).

2. **Fenced Ticket Redemption with TTL Expiry & Revocation Fence**:
   - Before delegating to Slice 85 `redeemHandoffTicket`, fenced redemption
     enforces:
     (a) zero active revocation entry for `receipt.ticketDigest`
         (`fenced_redemption_rejects_revoked_ticket`),
     (b) valid expiry window `approvalTime ≤ expiresAt`
         (`fenced_redemption_rejects_invalid_expiry_window`),
     (c) TTL expiry fence `receipt.executionTime ≤ expiresAt`
         (`fenced_redemption_rejects_expired_ticket`).
   - When unrevoked and within `[approvalTime, expiresAt]`, fenced redemption
     delegates cleanly to Slice 85 while preserving append-only ledger
     monotonicity and unconditional non-authority.

3. **Immutable Cross-Session Investigation Audit Archive Bundle**:
   - Seals a deterministic, read-only cross-session audit bundle combining the
     post-execution verification closure, redemption ledger count, revocation
     ledger count, TTL expiry window, and Zone-1 prefix digest.
   - Proves 1-to-1 competing-hypothesis preservation
     (`audit_archive_preserves_all_competing_hypotheses`), Zone-1 KV-prefix
     zero-drift (`audit_archive_zone1_zero_drift`), bit-for-bit heuristic
     invariance (`audit_archive_heuristic_invariance`), sound lifecycle
     classification (`revokedBeforeRedemption`, `expiredUnredeemed`,
     `reopenedForRegression`, `verifiedClosed`), and unconditional zero
     execution authority and zero WAL mutation
     (`audit_archive_always_non_authoritative`).
-/

namespace TicketRevocationExpiryAndAuditArchiveClosure

open TransitiveBitemporalCascadeAndCounterfactualFork
open ConsumerLocalImportedAttestationAndTurnPacket
open CompetingHypothesesBranchMatrixAndLineage
open JournalProjectedHypothesisClosureAndDiscriminator
open TwoZoneHypothesisTurnPacketAndL3Escalation
open DiscriminatorObservationIngestionResealAndConvergence
open CounterfactualDiscriminatorForkAndConcurrentObservationConflict
open BoundedDecisionTreeAndConflictAdjudication
open DecisionTreeCursorAdvancementAndBitemporalReplan
open ConvergedHandoverEnvelopeAndApprovalBoundary
open HandoffTicketRedemptionAndPostExecutionVerification

/-! ## Part 1: Signed-Attestation Handoff Ticket Revocation Ledger -/

/-- Signed-attestation request to revoke an unredeemed Slice 84 handoff ticket. -/
structure TicketRevocationRequest (RevId DId : Type) where
  revocationId : RevId
  revocationDigest : DId
  ticketDigest : DId
  envelopeDigest : DId
  revokerRole : ObservationProposerRole
  clockDomain : Nat
  revokedAt : Nat
  reasonCode : String
  authority : NonAuthorityReceipt := zeroAuthorityReceipt
  deriving DecidableEq

/-- Append-only durable ledger entry recording one revoked handoff ticket. -/
structure TicketRevocationLedgerEntry (RevId DId : Type) where
  revocationId : RevId
  revocationDigest : DId
  ticketDigest : DId
  envelopeDigest : DId
  clockDomain : Nat
  revokedAt : Nat
  reasonCode : String
  deriving DecidableEq

/-- Exhaustive fail-closed rejection reasons for the ticket revocation boundary. -/
inductive RevocationRejectionReason where
  | verdictNotHandoffReady
  | belowSignedAttestationFloor
  | envelopeDigestMismatch
  | ticketDigestMismatch
  | clockDomainMismatch
  | nonMonotoneRevocationTime
  | alreadyRedeemed
  | conflictingDuplicateRevocation
  deriving DecidableEq, Repr

/-- Outcome status of attempting to record a ticket revocation. -/
inductive TicketRevocationStatus where
  | revoked
  | idempotentReplay
  | rejected
  deriving DecidableEq, Repr

/-- Result of evaluating a ticket revocation request against the append-only
    revocation and redemption ledgers. Always non-authoritative. -/
structure TicketRevocationResult (RevId RId AId HId BId DId : Type) where
  status : TicketRevocationStatus
  rejectionReasons : List RevocationRejectionReason
  changed : Bool
  revocationLedgerBefore : List (TicketRevocationLedgerEntry RevId DId)
  revocationLedgerAfter : List (TicketRevocationLedgerEntry RevId DId)
  revocationEntry : Option (TicketRevocationLedgerEntry RevId DId)
  redemptionLedgerSnapshot : List (RedemptionLedgerEntry RId AId HId BId DId)
  inferenceAuthority : NonAuthorityReceipt
  followUpActionAuthorized : Bool
  priorRedemptionErased : Bool
  runtimeExecuted : Bool
  deriving DecidableEq

/-- Look up an existing revocation ledger entry by `ticketDigest`. -/
def findRevocationByTicket {RevId DId : Type} [DecidableEq DId]
    (revocations : List (TicketRevocationLedgerEntry RevId DId))
    (ticketDigest : DId) : Option (TicketRevocationLedgerEntry RevId DId) :=
  revocations.find? (fun e => e.ticketDigest == ticketDigest)

/-- Structural, authority-floor, binding, monotone-time, and non-retroactivity
    guards checked before recording a ticket revocation. -/
def detectRevocationStructuralRejections
    {RevId RId AId HId BId DId : Type}
    [DecidableEq DId]
    (redemptions : List (RedemptionLedgerEntry RId AId HId BId DId))
    (verdict : ExternalHandoffVerdict AId HId BId DId)
    (sealedTicketDigest : DId)
    (sealedClockDomain : Nat)
    (approvalTime : Nat)
    (req : TicketRevocationRequest RevId DId) :
    List RevocationRejectionReason :=
  (if verdict.status != ExternalHandoffStatus.handoffReady
    then [RevocationRejectionReason.verdictNotHandoffReady] else []) ++
  (if decide (proposerRank req.revokerRole < 3)
    then [RevocationRejectionReason.belowSignedAttestationFloor] else []) ++
  (if verdict.boundEnvelopeDigest != some req.envelopeDigest
    then [RevocationRejectionReason.envelopeDigestMismatch] else []) ++
  (if req.ticketDigest != sealedTicketDigest
    then [RevocationRejectionReason.ticketDigestMismatch] else []) ++
  (if req.clockDomain != sealedClockDomain
    then [RevocationRejectionReason.clockDomainMismatch] else []) ++
  (if decide (req.revokedAt < approvalTime)
    then [RevocationRejectionReason.nonMonotoneRevocationTime] else []) ++
  (if (findLedgerEntryByTicket redemptions req.ticketDigest).isSome
    then [RevocationRejectionReason.alreadyRedeemed] else [])

/-- Materialize a revocation ledger entry from an admitted request. -/
def makeRevocationLedgerEntry {RevId DId : Type}
    (req : TicketRevocationRequest RevId DId) :
    TicketRevocationLedgerEntry RevId DId :=
  { revocationId := req.revocationId
    revocationDigest := req.revocationDigest
    ticketDigest := req.ticketDigest
    envelopeDigest := req.envelopeDigest
    clockDomain := req.clockDomain
    revokedAt := req.revokedAt
    reasonCode := req.reasonCode }

/-- Pure append-only, replay-safe ticket revocation transition. -/
def recordTicketRevocation
    {RevId RId AId HId BId DId : Type}
    [DecidableEq DId]
    (revocations : List (TicketRevocationLedgerEntry RevId DId))
    (redemptions : List (RedemptionLedgerEntry RId AId HId BId DId))
    (verdict : ExternalHandoffVerdict AId HId BId DId)
    (sealedTicketDigest : DId)
    (sealedClockDomain : Nat)
    (approvalTime : Nat)
    (req : TicketRevocationRequest RevId DId) :
    TicketRevocationResult RevId RId AId HId BId DId :=
  match detectRevocationStructuralRejections redemptions verdict sealedTicketDigest
      sealedClockDomain approvalTime req with
  | r :: rs =>
      { status := .rejected
        rejectionReasons := r :: rs
        changed := false
        revocationLedgerBefore := revocations
        revocationLedgerAfter := revocations
        revocationEntry := none
        redemptionLedgerSnapshot := redemptions
        inferenceAuthority := zeroAuthorityReceipt
        followUpActionAuthorized := false
        priorRedemptionErased := false
        runtimeExecuted := false }
  | [] =>
      match findRevocationByTicket revocations req.ticketDigest with
      | some existing =>
          if existing.revocationDigest == req.revocationDigest then
            { status := .idempotentReplay
              rejectionReasons := []
              changed := false
              revocationLedgerBefore := revocations
              revocationLedgerAfter := revocations
              revocationEntry := some existing
              redemptionLedgerSnapshot := redemptions
              inferenceAuthority := zeroAuthorityReceipt
              followUpActionAuthorized := false
              priorRedemptionErased := false
              runtimeExecuted := false }
          else
            { status := .rejected
              rejectionReasons := [.conflictingDuplicateRevocation]
              changed := false
              revocationLedgerBefore := revocations
              revocationLedgerAfter := revocations
              revocationEntry := some existing
              redemptionLedgerSnapshot := redemptions
              inferenceAuthority := zeroAuthorityReceipt
              followUpActionAuthorized := false
              priorRedemptionErased := false
              runtimeExecuted := false }
      | none =>
          let entry := makeRevocationLedgerEntry req
          { status := .revoked
            rejectionReasons := []
            changed := true
            revocationLedgerBefore := revocations
            revocationLedgerAfter := revocations ++ [entry]
            revocationEntry := some entry
            redemptionLedgerSnapshot := redemptions
            inferenceAuthority := zeroAuthorityReceipt
            followUpActionAuthorized := false
            priorRedemptionErased := false
            runtimeExecuted := false }

/-! ## Part 2: Revocation Boundary Guard Proofs -/

private theorem recordRevocation_of_nonempty_structural
    {RevId RId AId HId BId DId : Type}
    [DecidableEq DId]
    (revocations : List (TicketRevocationLedgerEntry RevId DId))
    (redemptions : List (RedemptionLedgerEntry RId AId HId BId DId))
    (verdict : ExternalHandoffVerdict AId HId BId DId)
    (sealedTicketDigest : DId)
    (sealedClockDomain approvalTime : Nat)
    (req : TicketRevocationRequest RevId DId)
    (reason : RevocationRejectionReason)
    (hMem : reason ∈ detectRevocationStructuralRejections redemptions verdict
      sealedTicketDigest sealedClockDomain approvalTime req) :
    let res := recordTicketRevocation revocations redemptions verdict
      sealedTicketDigest sealedClockDomain approvalTime req
    res.status = .rejected ∧
    reason ∈ res.rejectionReasons ∧
    res.changed = false ∧
    res.revocationLedgerAfter = revocations ∧
    res.redemptionLedgerSnapshot = redemptions := by
  intro res
  dsimp only [res, recordTicketRevocation]
  cases hEq :
      detectRevocationStructuralRejections redemptions verdict
        sealedTicketDigest sealedClockDomain approvalTime req with
  | nil =>
      rw [hEq] at hMem
      exact absurd hMem (by simp)
  | cons r rs =>
      rw [hEq] at hMem
      exact ⟨rfl, hMem, rfl, rfl, rfl⟩

theorem revocation_rejects_non_ready_verdict
    {RevId RId AId HId BId DId : Type}
    [DecidableEq DId]
    (revocations : List (TicketRevocationLedgerEntry RevId DId))
    (redemptions : List (RedemptionLedgerEntry RId AId HId BId DId))
    (verdict : ExternalHandoffVerdict AId HId BId DId)
    (sealedTicketDigest : DId)
    (sealedClockDomain approvalTime : Nat)
    (req : TicketRevocationRequest RevId DId)
    (hNotReady : verdict.status ≠ .handoffReady) :
    let res := recordTicketRevocation revocations redemptions verdict
      sealedTicketDigest sealedClockDomain approvalTime req
    res.status = .rejected ∧
    RevocationRejectionReason.verdictNotHandoffReady ∈ res.rejectionReasons ∧
    res.changed = false ∧
    res.revocationLedgerAfter = revocations ∧
    res.redemptionLedgerSnapshot = redemptions := by
  apply recordRevocation_of_nonempty_structural
  have hNe : (verdict.status != ExternalHandoffStatus.handoffReady) = true :=
    bne_iff_ne.mpr hNotReady
  simp [detectRevocationStructuralRejections, hNe]

theorem revocation_rejects_below_signed_attestation
    {RevId RId AId HId BId DId : Type}
    [DecidableEq DId]
    (revocations : List (TicketRevocationLedgerEntry RevId DId))
    (redemptions : List (RedemptionLedgerEntry RId AId HId BId DId))
    (verdict : ExternalHandoffVerdict AId HId BId DId)
    (sealedTicketDigest : DId)
    (sealedClockDomain approvalTime : Nat)
    (req : TicketRevocationRequest RevId DId)
    (hLow : proposerRank req.revokerRole < 3) :
    let res := recordTicketRevocation revocations redemptions verdict
      sealedTicketDigest sealedClockDomain approvalTime req
    res.status = .rejected ∧
    RevocationRejectionReason.belowSignedAttestationFloor ∈ res.rejectionReasons ∧
    res.changed = false ∧
    res.revocationLedgerAfter = revocations ∧
    res.redemptionLedgerSnapshot = redemptions := by
  apply recordRevocation_of_nonempty_structural
  simp [detectRevocationStructuralRejections, hLow]

theorem revocation_rejects_peer_observed_fact
    {RevId RId AId HId BId DId : Type}
    [DecidableEq DId]
    (revocations : List (TicketRevocationLedgerEntry RevId DId))
    (redemptions : List (RedemptionLedgerEntry RId AId HId BId DId))
    (verdict : ExternalHandoffVerdict AId HId BId DId)
    (sealedTicketDigest : DId)
    (sealedClockDomain approvalTime : Nat)
    (req : TicketRevocationRequest RevId DId)
    (hPeer : req.revokerRole = .observedFact) :
    let res := recordTicketRevocation revocations redemptions verdict
      sealedTicketDigest sealedClockDomain approvalTime req
    res.status = .rejected ∧
    RevocationRejectionReason.belowSignedAttestationFloor ∈ res.rejectionReasons ∧
    res.changed = false ∧
    res.revocationLedgerAfter = revocations ∧
    res.redemptionLedgerSnapshot = redemptions := by
  apply revocation_rejects_below_signed_attestation
  simp [hPeer, proposerRank]

theorem revocation_rejects_envelope_digest_mismatch
    {RevId RId AId HId BId DId : Type}
    [DecidableEq DId]
    (revocations : List (TicketRevocationLedgerEntry RevId DId))
    (redemptions : List (RedemptionLedgerEntry RId AId HId BId DId))
    (verdict : ExternalHandoffVerdict AId HId BId DId)
    (sealedTicketDigest : DId)
    (sealedClockDomain approvalTime : Nat)
    (req : TicketRevocationRequest RevId DId)
    (hMismatch : verdict.boundEnvelopeDigest ≠ some req.envelopeDigest) :
    let res := recordTicketRevocation revocations redemptions verdict
      sealedTicketDigest sealedClockDomain approvalTime req
    res.status = .rejected ∧
    RevocationRejectionReason.envelopeDigestMismatch ∈ res.rejectionReasons ∧
    res.changed = false ∧
    res.revocationLedgerAfter = revocations ∧
    res.redemptionLedgerSnapshot = redemptions := by
  apply recordRevocation_of_nonempty_structural
  have hNe : (verdict.boundEnvelopeDigest != some req.envelopeDigest) = true :=
    bne_iff_ne.mpr hMismatch
  simp [detectRevocationStructuralRejections, hNe]

theorem revocation_rejects_ticket_digest_mismatch
    {RevId RId AId HId BId DId : Type}
    [DecidableEq DId]
    (revocations : List (TicketRevocationLedgerEntry RevId DId))
    (redemptions : List (RedemptionLedgerEntry RId AId HId BId DId))
    (verdict : ExternalHandoffVerdict AId HId BId DId)
    (sealedTicketDigest : DId)
    (sealedClockDomain approvalTime : Nat)
    (req : TicketRevocationRequest RevId DId)
    (hMismatch : req.ticketDigest ≠ sealedTicketDigest) :
    let res := recordTicketRevocation revocations redemptions verdict
      sealedTicketDigest sealedClockDomain approvalTime req
    res.status = .rejected ∧
    RevocationRejectionReason.ticketDigestMismatch ∈ res.rejectionReasons ∧
    res.changed = false ∧
    res.revocationLedgerAfter = revocations ∧
    res.redemptionLedgerSnapshot = redemptions := by
  apply recordRevocation_of_nonempty_structural
  have hNe : (req.ticketDigest != sealedTicketDigest) = true :=
    bne_iff_ne.mpr hMismatch
  simp [detectRevocationStructuralRejections, hNe]

theorem revocation_rejects_clock_domain_mismatch
    {RevId RId AId HId BId DId : Type}
    [DecidableEq DId]
    (revocations : List (TicketRevocationLedgerEntry RevId DId))
    (redemptions : List (RedemptionLedgerEntry RId AId HId BId DId))
    (verdict : ExternalHandoffVerdict AId HId BId DId)
    (sealedTicketDigest : DId)
    (sealedClockDomain approvalTime : Nat)
    (req : TicketRevocationRequest RevId DId)
    (hMismatch : req.clockDomain ≠ sealedClockDomain) :
    let res := recordTicketRevocation revocations redemptions verdict
      sealedTicketDigest sealedClockDomain approvalTime req
    res.status = .rejected ∧
    RevocationRejectionReason.clockDomainMismatch ∈ res.rejectionReasons ∧
    res.changed = false ∧
    res.revocationLedgerAfter = revocations ∧
    res.redemptionLedgerSnapshot = redemptions := by
  apply recordRevocation_of_nonempty_structural
  have hNe : (req.clockDomain != sealedClockDomain) = true :=
    bne_iff_ne.mpr hMismatch
  simp [detectRevocationStructuralRejections, hNe]

theorem revocation_rejects_non_monotone_revocation_time
    {RevId RId AId HId BId DId : Type}
    [DecidableEq DId]
    (revocations : List (TicketRevocationLedgerEntry RevId DId))
    (redemptions : List (RedemptionLedgerEntry RId AId HId BId DId))
    (verdict : ExternalHandoffVerdict AId HId BId DId)
    (sealedTicketDigest : DId)
    (sealedClockDomain approvalTime : Nat)
    (req : TicketRevocationRequest RevId DId)
    (hEarly : req.revokedAt < approvalTime) :
    let res := recordTicketRevocation revocations redemptions verdict
      sealedTicketDigest sealedClockDomain approvalTime req
    res.status = .rejected ∧
    RevocationRejectionReason.nonMonotoneRevocationTime ∈ res.rejectionReasons ∧
    res.changed = false ∧
    res.revocationLedgerAfter = revocations ∧
    res.redemptionLedgerSnapshot = redemptions := by
  apply recordRevocation_of_nonempty_structural
  simp [detectRevocationStructuralRejections, hEarly]

theorem revocation_rejects_already_redeemed_ticket
    {RevId RId AId HId BId DId : Type}
    [DecidableEq DId]
    (revocations : List (TicketRevocationLedgerEntry RevId DId))
    (redemptions : List (RedemptionLedgerEntry RId AId HId BId DId))
    (verdict : ExternalHandoffVerdict AId HId BId DId)
    (sealedTicketDigest : DId)
    (sealedClockDomain approvalTime : Nat)
    (req : TicketRevocationRequest RevId DId)
    (existing : RedemptionLedgerEntry RId AId HId BId DId)
    (hFound : findLedgerEntryByTicket redemptions req.ticketDigest = some existing) :
    let res := recordTicketRevocation revocations redemptions verdict
      sealedTicketDigest sealedClockDomain approvalTime req
    res.status = .rejected ∧
    RevocationRejectionReason.alreadyRedeemed ∈ res.rejectionReasons ∧
    res.changed = false ∧
    res.revocationLedgerAfter = revocations ∧
    res.redemptionLedgerSnapshot = redemptions := by
  apply recordRevocation_of_nonempty_structural
  simp [detectRevocationStructuralRejections, hFound]

private theorem detectRevocationStructural_nil_of_valid
    {RevId RId AId HId BId DId : Type}
    [DecidableEq DId]
    (redemptions : List (RedemptionLedgerEntry RId AId HId BId DId))
    (verdict : ExternalHandoffVerdict AId HId BId DId)
    (sealedTicketDigest : DId)
    (sealedClockDomain approvalTime : Nat)
    (req : TicketRevocationRequest RevId DId)
    (hReady : verdict.status = .handoffReady)
    (hRank : 3 ≤ proposerRank req.revokerRole)
    (hEnv : verdict.boundEnvelopeDigest = some req.envelopeDigest)
    (hTicket : req.ticketDigest = sealedTicketDigest)
    (hClock : req.clockDomain = sealedClockDomain)
    (hTime : approvalTime ≤ req.revokedAt)
    (hUnredeemed : findLedgerEntryByTicket redemptions req.ticketDigest = none) :
    detectRevocationStructuralRejections redemptions verdict sealedTicketDigest
      sealedClockDomain approvalTime req = [] := by
  have hNotLow : ¬ (proposerRank req.revokerRole < 3) := Nat.not_lt.mpr hRank
  have hNotEarly : ¬ (req.revokedAt < approvalTime) := Nat.not_lt.mpr hTime
  have hBneReady : (verdict.status != ExternalHandoffStatus.handoffReady) = false := by
    simp [hReady]
  have hBneEnv : (verdict.boundEnvelopeDigest != some req.envelopeDigest) = false := by
    simp [hEnv]
  have hBneTicket : (req.ticketDigest != sealedTicketDigest) = false := by
    simp [hTicket]
  have hBneClock : (req.clockDomain != sealedClockDomain) = false := by
    simp [hClock]
  simp [detectRevocationStructuralRejections, hBneReady, hNotLow, hBneEnv, hBneTicket,
    hBneClock, hNotEarly, hUnredeemed]

theorem revocation_rejects_conflicting_duplicate_revocation
    {RevId RId AId HId BId DId : Type}
    [DecidableEq DId]
    (revocations : List (TicketRevocationLedgerEntry RevId DId))
    (redemptions : List (RedemptionLedgerEntry RId AId HId BId DId))
    (verdict : ExternalHandoffVerdict AId HId BId DId)
    (sealedTicketDigest : DId)
    (sealedClockDomain approvalTime : Nat)
    (req : TicketRevocationRequest RevId DId)
    (existing : TicketRevocationLedgerEntry RevId DId)
    (hReady : verdict.status = .handoffReady)
    (hRank : 3 ≤ proposerRank req.revokerRole)
    (hEnv : verdict.boundEnvelopeDigest = some req.envelopeDigest)
    (hTicket : req.ticketDigest = sealedTicketDigest)
    (hClock : req.clockDomain = sealedClockDomain)
    (hTime : approvalTime ≤ req.revokedAt)
    (hUnredeemed : findLedgerEntryByTicket redemptions req.ticketDigest = none)
    (hFound : findRevocationByTicket revocations req.ticketDigest = some existing)
    (hDiff : existing.revocationDigest ≠ req.revocationDigest) :
    let res := recordTicketRevocation revocations redemptions verdict
      sealedTicketDigest sealedClockDomain approvalTime req
    res.status = .rejected ∧
    res.rejectionReasons = [.conflictingDuplicateRevocation] ∧
    res.changed = false ∧
    res.revocationLedgerAfter = revocations ∧
    res.revocationEntry = some existing := by
  have hNil := detectRevocationStructural_nil_of_valid redemptions verdict sealedTicketDigest
    sealedClockDomain approvalTime req hReady hRank hEnv hTicket hClock hTime hUnredeemed
  have hBeqFalse : (existing.revocationDigest == req.revocationDigest) = false :=
    beq_false_of_ne hDiff
  simp [recordTicketRevocation, hNil, hFound, hBeqFalse]

theorem revocation_idempotent_on_identical_request
    {RevId RId AId HId BId DId : Type}
    [DecidableEq DId]
    (revocations : List (TicketRevocationLedgerEntry RevId DId))
    (redemptions : List (RedemptionLedgerEntry RId AId HId BId DId))
    (verdict : ExternalHandoffVerdict AId HId BId DId)
    (sealedTicketDigest : DId)
    (sealedClockDomain approvalTime : Nat)
    (req : TicketRevocationRequest RevId DId)
    (existing : TicketRevocationLedgerEntry RevId DId)
    (hReady : verdict.status = .handoffReady)
    (hRank : 3 ≤ proposerRank req.revokerRole)
    (hEnv : verdict.boundEnvelopeDigest = some req.envelopeDigest)
    (hTicket : req.ticketDigest = sealedTicketDigest)
    (hClock : req.clockDomain = sealedClockDomain)
    (hTime : approvalTime ≤ req.revokedAt)
    (hUnredeemed : findLedgerEntryByTicket redemptions req.ticketDigest = none)
    (hFound : findRevocationByTicket revocations req.ticketDigest = some existing)
    (hSame : existing.revocationDigest = req.revocationDigest) :
    let res := recordTicketRevocation revocations redemptions verdict
      sealedTicketDigest sealedClockDomain approvalTime req
    res.status = .idempotentReplay ∧
    res.rejectionReasons = [] ∧
    res.changed = false ∧
    res.revocationLedgerAfter = revocations ∧
    res.revocationEntry = some existing := by
  have hNil := detectRevocationStructural_nil_of_valid redemptions verdict sealedTicketDigest
    sealedClockDomain approvalTime req hReady hRank hEnv hTicket hClock hTime hUnredeemed
  simp [recordTicketRevocation, hNil, hFound, hSame]

theorem revocation_accepts_valid_fresh_request
    {RevId RId AId HId BId DId : Type}
    [DecidableEq DId]
    (revocations : List (TicketRevocationLedgerEntry RevId DId))
    (redemptions : List (RedemptionLedgerEntry RId AId HId BId DId))
    (verdict : ExternalHandoffVerdict AId HId BId DId)
    (sealedTicketDigest : DId)
    (sealedClockDomain approvalTime : Nat)
    (req : TicketRevocationRequest RevId DId)
    (hReady : verdict.status = .handoffReady)
    (hRank : 3 ≤ proposerRank req.revokerRole)
    (hEnv : verdict.boundEnvelopeDigest = some req.envelopeDigest)
    (hTicket : req.ticketDigest = sealedTicketDigest)
    (hClock : req.clockDomain = sealedClockDomain)
    (hTime : approvalTime ≤ req.revokedAt)
    (hUnredeemed : findLedgerEntryByTicket redemptions req.ticketDigest = none)
    (hFresh : findRevocationByTicket revocations req.ticketDigest = none) :
    let res := recordTicketRevocation revocations redemptions verdict
      sealedTicketDigest sealedClockDomain approvalTime req
    res.status = .revoked ∧
    res.rejectionReasons = [] ∧
    res.changed = true ∧
    res.revocationLedgerAfter = revocations ++ [makeRevocationLedgerEntry req] ∧
    res.revocationEntry = some (makeRevocationLedgerEntry req) := by
  have hNil := detectRevocationStructural_nil_of_valid redemptions verdict sealedTicketDigest
    sealedClockDomain approvalTime req hReady hRank hEnv hTicket hClock hTime hUnredeemed
  simp [recordTicketRevocation, hNil, hFresh]

theorem revocation_ledger_append_only_monotonic
    {RevId RId AId HId BId DId : Type}
    [DecidableEq DId]
    (revocations : List (TicketRevocationLedgerEntry RevId DId))
    (redemptions : List (RedemptionLedgerEntry RId AId HId BId DId))
    (verdict : ExternalHandoffVerdict AId HId BId DId)
    (sealedTicketDigest : DId)
    (sealedClockDomain approvalTime : Nat)
    (req : TicketRevocationRequest RevId DId) :
    let res := recordTicketRevocation revocations redemptions verdict
      sealedTicketDigest sealedClockDomain approvalTime req
    (∀ e ∈ revocations, e ∈ res.revocationLedgerAfter) ∧
    revocations.length ≤ res.revocationLedgerAfter.length := by
  intro res
  dsimp only [res, recordTicketRevocation]
  cases detectRevocationStructuralRejections redemptions verdict sealedTicketDigest
      sealedClockDomain approvalTime req with
  | cons _ _ => exact ⟨fun _ h => h, Nat.le_refl _⟩
  | nil =>
      cases findRevocationByTicket revocations req.ticketDigest with
      | none =>
          refine ⟨fun _ h => List.mem_append_left _ h, ?_⟩
          simp
      | some existing =>
          by_cases hEq : (existing.revocationDigest == req.revocationDigest) = true
          · simp [hEq]
          · simp [hEq]

theorem revocation_never_erases_prior_redemption
    {RevId RId AId HId BId DId : Type}
    [DecidableEq DId]
    (revocations : List (TicketRevocationLedgerEntry RevId DId))
    (redemptions : List (RedemptionLedgerEntry RId AId HId BId DId))
    (verdict : ExternalHandoffVerdict AId HId BId DId)
    (sealedTicketDigest : DId)
    (sealedClockDomain approvalTime : Nat)
    (req : TicketRevocationRequest RevId DId) :
    let res := recordTicketRevocation revocations redemptions verdict
      sealedTicketDigest sealedClockDomain approvalTime req
    res.redemptionLedgerSnapshot = redemptions ∧
    res.priorRedemptionErased = false := by
  intro res
  dsimp only [res, recordTicketRevocation]
  cases detectRevocationStructuralRejections redemptions verdict sealedTicketDigest
      sealedClockDomain approvalTime req with
  | cons _ _ => exact ⟨rfl, rfl⟩
  | nil =>
      cases findRevocationByTicket revocations req.ticketDigest with
      | none => exact ⟨rfl, rfl⟩
      | some existing =>
          by_cases hEq : (existing.revocationDigest == req.revocationDigest) = true
          · simp [hEq]
          · simp [hEq]

theorem revocation_always_non_authoritative
    {RevId RId AId HId BId DId : Type}
    [DecidableEq DId]
    (revocations : List (TicketRevocationLedgerEntry RevId DId))
    (redemptions : List (RedemptionLedgerEntry RId AId HId BId DId))
    (verdict : ExternalHandoffVerdict AId HId BId DId)
    (sealedTicketDigest : DId)
    (sealedClockDomain approvalTime : Nat)
    (req : TicketRevocationRequest RevId DId) :
    let res := recordTicketRevocation revocations redemptions verdict
      sealedTicketDigest sealedClockDomain approvalTime req
    NonAuthoritative res.inferenceAuthority ∧
    res.followUpActionAuthorized = false ∧
    res.priorRedemptionErased = false ∧
    res.runtimeExecuted = false := by
  intro res
  dsimp only [res, recordTicketRevocation]
  cases detectRevocationStructuralRejections redemptions verdict sealedTicketDigest
      sealedClockDomain approvalTime req with
  | cons _ _ => exact ⟨zeroAuthorityReceipt_nonAuthoritative, rfl, rfl, rfl⟩
  | nil =>
      cases findRevocationByTicket revocations req.ticketDigest with
      | none => exact ⟨zeroAuthorityReceipt_nonAuthoritative, rfl, rfl, rfl⟩
      | some existing =>
          by_cases hEq : (existing.revocationDigest == req.revocationDigest) = true
          · simp [hEq, zeroAuthorityReceipt_nonAuthoritative]
          · simp [hEq, zeroAuthorityReceipt_nonAuthoritative]

/-! ## Part 3: Fenced Ticket Redemption with Revocation & TTL Expiry Fence -/

/-- Rejection reasons at the revocation + TTL-expiry fenced redemption boundary. -/
inductive FencedRedemptionRejectionReason where
  | baseRejection (reason : RedemptionRejectionReason)
  | ticketRevoked
  | invalidExpiryWindow
  | ticketExpired
  deriving DecidableEq, Repr

/-- Result of fenced ticket redemption with revocation and TTL expiry checks. -/
structure FencedTicketRedemptionResult (RId AId HId BId DId : Type) where
  status : TicketRedemptionStatus
  rejectionReasons : List FencedRedemptionRejectionReason
  changed : Bool
  ledgerBefore : List (RedemptionLedgerEntry RId AId HId BId DId)
  ledgerAfter : List (RedemptionLedgerEntry RId AId HId BId DId)
  redeemedEntry : Option (RedemptionLedgerEntry RId AId HId BId DId)
  inferenceAuthority : NonAuthorityReceipt
  followUpActionAuthorized : Bool
  retroactiveHypothesisAuthenticated : Bool
  runtimeExecuted : Bool
  deriving DecidableEq

/-- Detect pre-redemption revocation and TTL expiry fence violations. -/
def detectRedemptionFenceRejections
    {RevId RId AId HId BId DId : Type}
    [DecidableEq DId]
    (revocations : List (TicketRevocationLedgerEntry RevId DId))
    (approvalTime expiresAt : Nat)
    (receipt : ExternalExecutionReceipt RId AId HId BId DId) :
    List FencedRedemptionRejectionReason :=
  (if (findRevocationByTicket revocations receipt.ticketDigest).isSome
    then [FencedRedemptionRejectionReason.ticketRevoked] else []) ++
  (if decide (expiresAt < approvalTime)
    then [FencedRedemptionRejectionReason.invalidExpiryWindow] else []) ++
  (if decide (expiresAt < receipt.executionTime)
    then [FencedRedemptionRejectionReason.ticketExpired] else [])

/-- Fenced ticket redemption: enforces revocation & TTL expiry BEFORE
    delegating to Slice 85's one-shot idempotent redemption ledger. -/
def redeemHandoffTicketFenced
    {RevId RId AId HId BId DId : Type}
    [DecidableEq AId] [DecidableEq HId] [DecidableEq BId] [DecidableEq DId]
    (revocations : List (TicketRevocationLedgerEntry RevId DId))
    (ledger : List (RedemptionLedgerEntry RId AId HId BId DId))
    (verdict : ExternalHandoffVerdict AId HId BId DId)
    (sealedClockDomain approvalTime expiresAt : Nat)
    (receipt : ExternalExecutionReceipt RId AId HId BId DId) :
    FencedTicketRedemptionResult RId AId HId BId DId :=
  match detectRedemptionFenceRejections revocations approvalTime expiresAt receipt with
  | r :: rs =>
      { status := .rejected
        rejectionReasons := r :: rs
        changed := false
        ledgerBefore := ledger
        ledgerAfter := ledger
        redeemedEntry := none
        inferenceAuthority := zeroAuthorityReceipt
        followUpActionAuthorized := false
        retroactiveHypothesisAuthenticated := false
        runtimeExecuted := false }
  | [] =>
      let base := redeemHandoffTicket ledger verdict sealedClockDomain approvalTime receipt
      { status := base.status
        rejectionReasons := base.rejectionReasons.map FencedRedemptionRejectionReason.baseRejection
        changed := base.changed
        ledgerBefore := base.ledgerBefore
        ledgerAfter := base.ledgerAfter
        redeemedEntry := base.redeemedEntry
        inferenceAuthority := base.inferenceAuthority
        followUpActionAuthorized := base.followUpActionAuthorized
        retroactiveHypothesisAuthenticated := base.retroactiveHypothesisAuthenticated
        runtimeExecuted := base.runtimeExecuted }

private theorem redeemFenced_of_nonempty_fence
    {RevId RId AId HId BId DId : Type}
    [DecidableEq AId] [DecidableEq HId] [DecidableEq BId] [DecidableEq DId]
    (revocations : List (TicketRevocationLedgerEntry RevId DId))
    (ledger : List (RedemptionLedgerEntry RId AId HId BId DId))
    (verdict : ExternalHandoffVerdict AId HId BId DId)
    (sealedClockDomain approvalTime expiresAt : Nat)
    (receipt : ExternalExecutionReceipt RId AId HId BId DId)
    (reason : FencedRedemptionRejectionReason)
    (hMem : reason ∈ detectRedemptionFenceRejections revocations approvalTime expiresAt receipt) :
    let res := redeemHandoffTicketFenced revocations ledger verdict
      sealedClockDomain approvalTime expiresAt receipt
    res.status = .rejected ∧
    reason ∈ res.rejectionReasons ∧
    res.changed = false ∧
    res.ledgerAfter = ledger := by
  intro res
  dsimp only [res, redeemHandoffTicketFenced]
  cases hEq :
      detectRedemptionFenceRejections revocations approvalTime expiresAt receipt with
  | nil =>
      rw [hEq] at hMem
      exact absurd hMem (by simp)
  | cons r rs =>
      rw [hEq] at hMem
      exact ⟨rfl, hMem, rfl, rfl⟩

theorem fenced_redemption_rejects_revoked_ticket
    {RevId RId AId HId BId DId : Type}
    [DecidableEq AId] [DecidableEq HId] [DecidableEq BId] [DecidableEq DId]
    (revocations : List (TicketRevocationLedgerEntry RevId DId))
    (ledger : List (RedemptionLedgerEntry RId AId HId BId DId))
    (verdict : ExternalHandoffVerdict AId HId BId DId)
    (sealedClockDomain approvalTime expiresAt : Nat)
    (receipt : ExternalExecutionReceipt RId AId HId BId DId)
    (revEntry : TicketRevocationLedgerEntry RevId DId)
    (hRev : findRevocationByTicket revocations receipt.ticketDigest = some revEntry) :
    let res := redeemHandoffTicketFenced revocations ledger verdict
      sealedClockDomain approvalTime expiresAt receipt
    res.status = .rejected ∧
    FencedRedemptionRejectionReason.ticketRevoked ∈ res.rejectionReasons ∧
    res.changed = false ∧
    res.ledgerAfter = ledger := by
  apply redeemFenced_of_nonempty_fence
  simp [detectRedemptionFenceRejections, hRev]

theorem fenced_redemption_rejects_invalid_expiry_window
    {RevId RId AId HId BId DId : Type}
    [DecidableEq AId] [DecidableEq HId] [DecidableEq BId] [DecidableEq DId]
    (revocations : List (TicketRevocationLedgerEntry RevId DId))
    (ledger : List (RedemptionLedgerEntry RId AId HId BId DId))
    (verdict : ExternalHandoffVerdict AId HId BId DId)
    (sealedClockDomain approvalTime expiresAt : Nat)
    (receipt : ExternalExecutionReceipt RId AId HId BId DId)
    (hBadWindow : expiresAt < approvalTime) :
    let res := redeemHandoffTicketFenced revocations ledger verdict
      sealedClockDomain approvalTime expiresAt receipt
    res.status = .rejected ∧
    FencedRedemptionRejectionReason.invalidExpiryWindow ∈ res.rejectionReasons ∧
    res.changed = false ∧
    res.ledgerAfter = ledger := by
  apply redeemFenced_of_nonempty_fence
  simp [detectRedemptionFenceRejections, hBadWindow]

theorem fenced_redemption_rejects_expired_ticket
    {RevId RId AId HId BId DId : Type}
    [DecidableEq AId] [DecidableEq HId] [DecidableEq BId] [DecidableEq DId]
    (revocations : List (TicketRevocationLedgerEntry RevId DId))
    (ledger : List (RedemptionLedgerEntry RId AId HId BId DId))
    (verdict : ExternalHandoffVerdict AId HId BId DId)
    (sealedClockDomain approvalTime expiresAt : Nat)
    (receipt : ExternalExecutionReceipt RId AId HId BId DId)
    (hExpired : expiresAt < receipt.executionTime) :
    let res := redeemHandoffTicketFenced revocations ledger verdict
      sealedClockDomain approvalTime expiresAt receipt
    res.status = .rejected ∧
    FencedRedemptionRejectionReason.ticketExpired ∈ res.rejectionReasons ∧
    res.changed = false ∧
    res.ledgerAfter = ledger := by
  apply redeemFenced_of_nonempty_fence
  simp [detectRedemptionFenceRejections, hExpired]

theorem fenced_redemption_delegates_clean_unexpired_unrevoked
    {RevId RId AId HId BId DId : Type}
    [DecidableEq AId] [DecidableEq HId] [DecidableEq BId] [DecidableEq DId]
    (revocations : List (TicketRevocationLedgerEntry RevId DId))
    (ledger : List (RedemptionLedgerEntry RId AId HId BId DId))
    (verdict : ExternalHandoffVerdict AId HId BId DId)
    (sealedClockDomain approvalTime expiresAt : Nat)
    (receipt : ExternalExecutionReceipt RId AId HId BId DId)
    (hNotRev : findRevocationByTicket revocations receipt.ticketDigest = none)
    (hWindow : approvalTime ≤ expiresAt)
    (hNotExpired : receipt.executionTime ≤ expiresAt) :
    let fenced := redeemHandoffTicketFenced revocations ledger verdict
      sealedClockDomain approvalTime expiresAt receipt
    let base := redeemHandoffTicket ledger verdict sealedClockDomain approvalTime receipt
    fenced.status = base.status ∧
    fenced.changed = base.changed ∧
    fenced.ledgerAfter = base.ledgerAfter ∧
    fenced.redeemedEntry = base.redeemedEntry := by
  have hNoBadWindow : ¬ (expiresAt < approvalTime) := Nat.not_lt.mpr hWindow
  have hNoExpired : ¬ (expiresAt < receipt.executionTime) := Nat.not_lt.mpr hNotExpired
  simp [redeemHandoffTicketFenced, detectRedemptionFenceRejections, hNotRev,
    hNoBadWindow, hNoExpired]

theorem fenced_redemption_ledger_append_only_monotonic
    {RevId RId AId HId BId DId : Type}
    [DecidableEq AId] [DecidableEq HId] [DecidableEq BId] [DecidableEq DId]
    (revocations : List (TicketRevocationLedgerEntry RevId DId))
    (ledger : List (RedemptionLedgerEntry RId AId HId BId DId))
    (verdict : ExternalHandoffVerdict AId HId BId DId)
    (sealedClockDomain approvalTime expiresAt : Nat)
    (receipt : ExternalExecutionReceipt RId AId HId BId DId) :
    let res := redeemHandoffTicketFenced revocations ledger verdict
      sealedClockDomain approvalTime expiresAt receipt
    (∀ e ∈ ledger, e ∈ res.ledgerAfter) ∧
    ledger.length ≤ res.ledgerAfter.length := by
  intro res
  dsimp only [res, redeemHandoffTicketFenced]
  cases detectRedemptionFenceRejections revocations approvalTime expiresAt receipt with
  | cons _ _ => exact ⟨fun _ h => h, Nat.le_refl _⟩
  | nil => exact redemption_ledger_append_only_monotonic ledger verdict sealedClockDomain approvalTime receipt

theorem fenced_redemption_always_non_authoritative
    {RevId RId AId HId BId DId : Type}
    [DecidableEq AId] [DecidableEq HId] [DecidableEq BId] [DecidableEq DId]
    (revocations : List (TicketRevocationLedgerEntry RevId DId))
    (ledger : List (RedemptionLedgerEntry RId AId HId BId DId))
    (verdict : ExternalHandoffVerdict AId HId BId DId)
    (sealedClockDomain approvalTime expiresAt : Nat)
    (receipt : ExternalExecutionReceipt RId AId HId BId DId) :
    let res := redeemHandoffTicketFenced revocations ledger verdict
      sealedClockDomain approvalTime expiresAt receipt
    NonAuthoritative res.inferenceAuthority ∧
    res.followUpActionAuthorized = false ∧
    res.retroactiveHypothesisAuthenticated = false ∧
    res.runtimeExecuted = false := by
  intro res
  dsimp only [res, redeemHandoffTicketFenced]
  cases detectRedemptionFenceRejections revocations approvalTime expiresAt receipt with
  | cons _ _ => exact ⟨zeroAuthorityReceipt_nonAuthoritative, rfl, rfl, rfl⟩
  | nil => exact redemption_always_non_authoritative ledger verdict sealedClockDomain approvalTime receipt

/-! ## Part 4: Immutable Cross-Session Investigation Audit Archive Bundle -/

/-- Final read-only lifecycle state recorded in an immutable cross-session
    investigation audit archive bundle. -/
inductive AuditArchiveLifecycleState where
  | verifiedClosed
  | reopenedForRegression
  | revokedBeforeRedemption
  | expiredUnredeemed
  | awaitingRedemption
  deriving DecidableEq, Repr

/-- Immutable, deterministic, non-authoritative cross-session audit archive
    bundle sealing the complete investigation, handoff, revocation, expiry, and
    post-execution verification lineage. -/
structure InvestigationAuditArchiveBundle
    (HId EId QId BId DId : Type) where
  scope : ReplayScope
  baseWalSnapshot : WorkspaceTemporalSnapshot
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
  postVerificationPacket : TwoZoneHypothesisTurnPacket HId EId QId BId
  zone1PrefixText : String
  authority : NonAuthorityReceipt
  actionAuthorized : Bool
  followUpAutoAuthorized : Bool
  retroactiveHypothesisAuthenticated : Bool
  runtimeExecuted : Bool
  walMutated : Bool
  deriving DecidableEq

/-- Classify the archive lifecycle state deterministically from the
    post-execution verification closure, revocation ledger, and TTL expiry. -/
def classifyAuditArchiveLifecycle
    {RevId RId AId HId BId DId : Type}
    [DecidableEq DId]
    (revocations : List (TicketRevocationLedgerEntry RevId DId))
    (redemptions : List (RedemptionLedgerEntry RId AId HId BId DId))
    (ticketDigest : Option DId)
    (expiresAt auditTime : Nat)
    (verificationStatus : PostExecutionVerificationStatus) :
    AuditArchiveLifecycleState :=
  let isRevoked :=
    match ticketDigest with
    | some td => (findRevocationByTicket revocations td).isSome
    | none => false
  let isRedeemed :=
    match ticketDigest with
    | some td => (findLedgerEntryByTicket redemptions td).isSome
    | none => false
  match verificationStatus with
  | .regressionReopenRequired => .reopenedForRegression
  | .verifiedStable =>
      if isRevoked then .reopenedForRegression else .verifiedClosed
  | .awaitingRedemption =>
      if isRevoked && !isRedeemed then .revokedBeforeRedemption
      else if !isRedeemed && decide (expiresAt < auditTime) then .expiredUnredeemed
      else .awaitingRedemption

/-- Build an immutable cross-session investigation audit archive bundle directly
    on top of Slice 85's post-execution verification closure. -/
def buildInvestigationAuditArchiveBundle
    {RevId RId AId BId HId EId QId Obs SId MId DId : Type}
    [DecidableEq BId] [DecidableEq EId] [DecidableEq HId] [DecidableEq Obs]
    [DecidableEq SId] [DecidableEq DId]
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
    InvestigationAuditArchiveBundle HId EId QId BId DId :=
  let closure := buildPostExecutionVerificationClosure basePacket renderZone2 baseWalSnapshot
    forkName envelopeDigest sealOf queryVerify mutsVerify nodes fuel claimsExhaustive costOf
    pairCountOf drillDownIdsVerify branches hypotheses redemption verificationTime
    hasUnresolvedPostConflict
  let lifecycle := classifyAuditArchiveLifecycle revocations redemptions ticketDigest
    expiresAt auditTime closure.status
  { scope := closure.scope
    baseWalSnapshot := closure.baseWalSnapshot
    envelopeDigest := envelopeDigest
    verdictStatus := verdictStatus
    ticketDigest := ticketDigest
    approvalTime := approvalTime
    expiresAt := expiresAt
    auditTime := auditTime
    lifecycleState := lifecycle
    redemptionStatus := redemption.status
    redemptionCount := redemptions.length
    revocationCount := revocations.length
    verificationStatus := closure.status
    competingHypothesisCount := closure.competingHypothesisCount
    postVerificationPacket := closure.postVerificationPacket
    zone1PrefixText := closure.postVerificationPacket.zone1PrefixText
    authority := zeroAuthorityReceipt
    actionAuthorized := false
    followUpAutoAuthorized := false
    retroactiveHypothesisAuthenticated := false
    runtimeExecuted := false
    walMutated := false }

/-! ## Part 5: Audit Archive Soundness Proofs -/

theorem audit_archive_preserves_all_competing_hypotheses
    {RevId RId AId BId HId EId QId Obs SId MId DId : Type}
    [DecidableEq BId] [DecidableEq EId] [DecidableEq HId] [DecidableEq Obs]
    [DecidableEq SId] [DecidableEq DId]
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
    archive.postVerificationPacket.hypothesisCards.length = hypotheses.length ∧
    archive.postVerificationPacket.favoredPathCollapsed = false ∧
    archive.competingHypothesisCount = hypotheses.length := by
  simpa [buildInvestigationAuditArchiveBundle] using
    post_execution_verification_preserves_all_competing_hypotheses basePacket renderZone2
      baseWalSnapshot forkName envelopeDigest sealOf queryVerify mutsVerify nodes fuel
      claimsExhaustive costOf pairCountOf drillDownIdsVerify branches hypotheses redemption
      verificationTime hasUnresolvedPostConflict

theorem audit_archive_zone1_zero_drift
    {RevId RId AId BId HId EId QId Obs SId MId DId : Type}
    [DecidableEq BId] [DecidableEq EId] [DecidableEq HId] [DecidableEq Obs]
    [DecidableEq SId] [DecidableEq DId]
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
    (queryBefore queryVerify : BitemporalCoord)
    (mutsBefore mutsVerify : List (JournalMutation SId MId))
    (nodes : List (EvidenceNode EId))
    (fuel : Nat)
    (claimsExhaustive : Bool)
    (costOf pairCountOf : BId → Nat)
    (drillDownIdsBefore drillDownIdsVerify : List HId)
    (branches : List (BoundedBranchProposal BId HId EId Obs))
    (hypotheses : List (CompetingHypothesis HId EId QId))
    (redemption : TicketRedemptionResult RId AId HId BId DId)
    (verificationTime : Nat)
    (hasUnresolvedPostConflict : Bool) :
    let pktBefore := buildTwoZoneHypothesisTurnPacket basePacket renderZone2 sealOf queryBefore
      mutsBefore nodes fuel claimsExhaustive costOf pairCountOf drillDownIdsBefore branches hypotheses
    let archive := buildInvestigationAuditArchiveBundle basePacket renderZone2 baseWalSnapshot
      forkName envelopeDigest verdictStatus ticketDigest approvalTime expiresAt auditTime
      revocations redemptions sealOf queryVerify mutsVerify nodes fuel claimsExhaustive costOf
      pairCountOf drillDownIdsVerify branches hypotheses redemption verificationTime
      hasUnresolvedPostConflict
    pktBefore.zone1PrefixText = archive.zone1PrefixText := by
  simpa [buildInvestigationAuditArchiveBundle] using
    post_execution_verification_zone1_zero_drift basePacket renderZone2 baseWalSnapshot forkName
      envelopeDigest sealOf queryBefore queryVerify mutsBefore mutsVerify nodes fuel
      claimsExhaustive costOf pairCountOf drillDownIdsBefore drillDownIdsVerify branches hypotheses
      redemption verificationTime hasUnresolvedPostConflict

theorem audit_archive_heuristic_invariance
    {RevId RId AId BId HId EId QId Obs SId MId DId : Type}
    [DecidableEq BId] [DecidableEq EId] [DecidableEq HId] [DecidableEq Obs]
    [DecidableEq SId] [DecidableEq DId]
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
    buildInvestigationAuditArchiveBundle basePacket renderZone2 baseWalSnapshot forkName
      envelopeDigest verdictStatus ticketDigest approvalTime expiresAt auditTime
      revocations redemptions sealOf queryVerify mutsVerify nodes fuel claimsExhaustive costOf
      pairCountOf drillDownIdsVerify branches
      (hypotheses.map (perturbHeuristics newMissing newFit))
      redemption verificationTime hasUnresolvedPostConflict =
    buildInvestigationAuditArchiveBundle basePacket renderZone2 baseWalSnapshot forkName
      envelopeDigest verdictStatus ticketDigest approvalTime expiresAt auditTime
      revocations redemptions sealOf queryVerify mutsVerify nodes fuel claimsExhaustive costOf
      pairCountOf drillDownIdsVerify branches hypotheses redemption verificationTime
      hasUnresolvedPostConflict := by
  have hClos := post_execution_verification_heuristic_invariance basePacket renderZone2
    baseWalSnapshot forkName envelopeDigest sealOf queryVerify mutsVerify nodes fuel
    claimsExhaustive costOf pairCountOf drillDownIdsVerify newMissing newFit branches hypotheses
    redemption verificationTime hasUnresolvedPostConflict
  unfold buildInvestigationAuditArchiveBundle
  rw [hClos]

theorem audit_archive_classifies_revoked_before_redemption
    {RevId RId AId HId BId DId : Type}
    [DecidableEq DId]
    (revocations : List (TicketRevocationLedgerEntry RevId DId))
    (redemptions : List (RedemptionLedgerEntry RId AId HId BId DId))
    (td : DId)
    (expiresAt auditTime : Nat)
    (revEntry : TicketRevocationLedgerEntry RevId DId)
    (hRev : findRevocationByTicket revocations td = some revEntry)
    (hUnredeemed : findLedgerEntryByTicket redemptions td = none) :
    classifyAuditArchiveLifecycle revocations redemptions (some td) expiresAt auditTime
      .awaitingRedemption = .revokedBeforeRedemption := by
  simp [classifyAuditArchiveLifecycle, hRev, hUnredeemed]

theorem audit_archive_classifies_expired_unredeemed
    {RevId RId AId HId BId DId : Type}
    [DecidableEq DId]
    (revocations : List (TicketRevocationLedgerEntry RevId DId))
    (redemptions : List (RedemptionLedgerEntry RId AId HId BId DId))
    (td : DId)
    (expiresAt auditTime : Nat)
    (hNotRev : findRevocationByTicket revocations td = none)
    (hUnredeemed : findLedgerEntryByTicket redemptions td = none)
    (hExpired : expiresAt < auditTime) :
    classifyAuditArchiveLifecycle revocations redemptions (some td) expiresAt auditTime
      .awaitingRedemption = .expiredUnredeemed := by
  simp [classifyAuditArchiveLifecycle, hNotRev, hUnredeemed, hExpired]

theorem audit_archive_classifies_regression_reopen
    {RevId RId AId HId BId DId : Type}
    [DecidableEq DId]
    (revocations : List (TicketRevocationLedgerEntry RevId DId))
    (redemptions : List (RedemptionLedgerEntry RId AId HId BId DId))
    (ticketDigest : Option DId)
    (expiresAt auditTime : Nat) :
    classifyAuditArchiveLifecycle revocations redemptions ticketDigest expiresAt auditTime
      .regressionReopenRequired = .reopenedForRegression := by
  simp [classifyAuditArchiveLifecycle]

theorem audit_archive_classifies_verified_closed
    {RevId RId AId HId BId DId : Type}
    [DecidableEq DId]
    (revocations : List (TicketRevocationLedgerEntry RevId DId))
    (redemptions : List (RedemptionLedgerEntry RId AId HId BId DId))
    (td : DId)
    (expiresAt auditTime : Nat)
    (hNotRev : findRevocationByTicket revocations td = none) :
    classifyAuditArchiveLifecycle revocations redemptions (some td) expiresAt auditTime
      .verifiedStable = .verifiedClosed := by
  simp [classifyAuditArchiveLifecycle, hNotRev]

theorem audit_archive_always_non_authoritative
    {RevId RId AId BId HId EId QId Obs SId MId DId : Type}
    [DecidableEq BId] [DecidableEq EId] [DecidableEq HId] [DecidableEq Obs]
    [DecidableEq SId] [DecidableEq DId]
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
    NonAuthoritative archive.authority ∧
    archive.actionAuthorized = false ∧
    archive.followUpAutoAuthorized = false ∧
    archive.retroactiveHypothesisAuthenticated = false ∧
    archive.runtimeExecuted = false ∧
    archive.walMutated = false ∧
    archive.baseWalSnapshot = baseWalSnapshot ∧
    archive.scope = ReplayScope.hypothetical forkName := by
  intro archive
  exact ⟨zeroAuthorityReceipt_nonAuthoritative, rfl, rfl, rfl, rfl, rfl, rfl, rfl⟩

/-! ## Part 6: Master Soundness Theorem -/

/-- Master Slice 86 Soundness Theorem:
    Unifies signed-attestation ticket revocation (append-only, non-retroactive,
    replay-safe), TTL expiry & revocation fenced redemption, and immutable
    cross-session investigation audit archive closure with unconditional
    Zone-1 zero-drift, heuristic invariance, 1-to-1 competing-hypothesis
    preservation, and zero inference-layer authority. -/
theorem ticket_revocation_expiry_and_audit_archive_closure_soundness
    {RevId RId AId BId HId EId QId Obs SId MId DId : Type}
    [DecidableEq AId] [DecidableEq BId] [DecidableEq EId] [DecidableEq HId]
    [DecidableEq Obs] [DecidableEq SId] [DecidableEq DId]
    (basePacket : TwoZoneTurnPacket)
    (renderZone2 : List (Zone2HypothesisCard HId EId QId) →
      List (ReadDiscriminatorCandidate BId) → String)
    (baseWalSnapshot : WorkspaceTemporalSnapshot)
    (forkName : String)
    (envelopeDigest : DId)
    (verdict : ExternalHandoffVerdict AId HId BId DId)
    (sealedTicketDigest : DId)
    (sealedClockDomain approvalTime expiresAt auditTime verificationTime : Nat)
    (revocations : List (TicketRevocationLedgerEntry RevId DId))
    (redemptions : List (RedemptionLedgerEntry RId AId HId BId DId))
    (revReq : TicketRevocationRequest RevId DId)
    (receipt : ExternalExecutionReceipt RId AId HId BId DId)
    (sealOf : EId → EvidenceSeal EId SId)
    (queryBefore queryVerify : BitemporalCoord)
    (mutsBefore mutsVerify : List (JournalMutation SId MId))
    (nodes : List (EvidenceNode EId))
    (fuel : Nat)
    (claimsExhaustive : Bool)
    (costOf pairCountOf : BId → Nat)
    (drillDownIdsBefore drillDownIdsVerify : List HId)
    (newMissing newFit : HId → Nat)
    (branches : List (BoundedBranchProposal BId HId EId Obs))
    (hypotheses : List (CompetingHypothesis HId EId QId))
    (hasUnresolvedPostConflict : Bool) :
    let pktBefore := buildTwoZoneHypothesisTurnPacket basePacket renderZone2 sealOf queryBefore
      mutsBefore nodes fuel claimsExhaustive costOf pairCountOf drillDownIdsBefore branches hypotheses
    let revRes := recordTicketRevocation revocations redemptions verdict sealedTicketDigest
      sealedClockDomain approvalTime revReq
    let fenced := redeemHandoffTicketFenced revRes.revocationLedgerAfter redemptions verdict
      sealedClockDomain approvalTime expiresAt receipt
    let redemption := redeemHandoffTicket redemptions verdict sealedClockDomain approvalTime receipt
    let archive := buildInvestigationAuditArchiveBundle basePacket renderZone2 baseWalSnapshot
      forkName envelopeDigest verdict.status (some sealedTicketDigest) approvalTime expiresAt
      auditTime revRes.revocationLedgerAfter fenced.ledgerAfter sealOf queryVerify mutsVerify
      nodes fuel claimsExhaustive costOf pairCountOf drillDownIdsVerify branches hypotheses
      redemption verificationTime hasUnresolvedPostConflict
    (∀ e ∈ revocations, e ∈ revRes.revocationLedgerAfter) ∧
    revocations.length ≤ revRes.revocationLedgerAfter.length ∧
    revRes.redemptionLedgerSnapshot = redemptions ∧
    NonAuthoritative revRes.inferenceAuthority ∧
    revRes.followUpActionAuthorized = false ∧
    revRes.priorRedemptionErased = false ∧
    revRes.runtimeExecuted = false ∧
    (∀ e ∈ redemptions, e ∈ fenced.ledgerAfter) ∧
    redemptions.length ≤ fenced.ledgerAfter.length ∧
    NonAuthoritative fenced.inferenceAuthority ∧
    fenced.followUpActionAuthorized = false ∧
    fenced.retroactiveHypothesisAuthenticated = false ∧
    fenced.runtimeExecuted = false ∧
    archive.postVerificationPacket.hypothesisCards.length = hypotheses.length ∧
    archive.postVerificationPacket.favoredPathCollapsed = false ∧
    archive.competingHypothesisCount = hypotheses.length ∧
    pktBefore.zone1PrefixText = archive.zone1PrefixText ∧
    buildInvestigationAuditArchiveBundle basePacket renderZone2 baseWalSnapshot forkName
      envelopeDigest verdict.status (some sealedTicketDigest) approvalTime expiresAt auditTime
      revRes.revocationLedgerAfter fenced.ledgerAfter sealOf queryVerify mutsVerify nodes fuel
      claimsExhaustive costOf pairCountOf drillDownIdsVerify branches
      (hypotheses.map (perturbHeuristics newMissing newFit))
      redemption verificationTime hasUnresolvedPostConflict = archive ∧
    NonAuthoritative archive.authority ∧
    archive.actionAuthorized = false ∧
    archive.followUpAutoAuthorized = false ∧
    archive.retroactiveHypothesisAuthenticated = false ∧
    archive.runtimeExecuted = false ∧
    archive.walMutated = false ∧
    archive.baseWalSnapshot = baseWalSnapshot ∧
    archive.scope = ReplayScope.hypothetical forkName := by
  intro pktBefore revRes fenced redemption archive
  have hRevMono := revocation_ledger_append_only_monotonic revocations redemptions verdict
    sealedTicketDigest sealedClockDomain approvalTime revReq
  have hRevNoErase := revocation_never_erases_prior_redemption revocations redemptions verdict
    sealedTicketDigest sealedClockDomain approvalTime revReq
  have hRevNonAuth := revocation_always_non_authoritative revocations redemptions verdict
    sealedTicketDigest sealedClockDomain approvalTime revReq
  have hFencedMono := fenced_redemption_ledger_append_only_monotonic revRes.revocationLedgerAfter
    redemptions verdict sealedClockDomain approvalTime expiresAt receipt
  have hFencedNonAuth := fenced_redemption_always_non_authoritative revRes.revocationLedgerAfter
    redemptions verdict sealedClockDomain approvalTime expiresAt receipt
  have hPres := audit_archive_preserves_all_competing_hypotheses basePacket renderZone2
    baseWalSnapshot forkName envelopeDigest verdict.status (some sealedTicketDigest) approvalTime
    expiresAt auditTime revRes.revocationLedgerAfter fenced.ledgerAfter sealOf queryVerify
    mutsVerify nodes fuel claimsExhaustive costOf pairCountOf drillDownIdsVerify branches
    hypotheses redemption verificationTime hasUnresolvedPostConflict
  have hZ1 := audit_archive_zone1_zero_drift basePacket renderZone2 baseWalSnapshot forkName
    envelopeDigest verdict.status (some sealedTicketDigest) approvalTime expiresAt auditTime
    revRes.revocationLedgerAfter fenced.ledgerAfter sealOf queryBefore queryVerify mutsBefore
    mutsVerify nodes fuel claimsExhaustive costOf pairCountOf drillDownIdsBefore drillDownIdsVerify
    branches hypotheses redemption verificationTime hasUnresolvedPostConflict
  have hHeur := audit_archive_heuristic_invariance basePacket renderZone2 baseWalSnapshot forkName
    envelopeDigest verdict.status (some sealedTicketDigest) approvalTime expiresAt auditTime
    revRes.revocationLedgerAfter fenced.ledgerAfter sealOf queryVerify mutsVerify nodes fuel
    claimsExhaustive costOf pairCountOf drillDownIdsVerify newMissing newFit branches hypotheses
    redemption verificationTime hasUnresolvedPostConflict
  have hArchNonAuth := audit_archive_always_non_authoritative basePacket renderZone2
    baseWalSnapshot forkName envelopeDigest verdict.status (some sealedTicketDigest) approvalTime
    expiresAt auditTime revRes.revocationLedgerAfter fenced.ledgerAfter sealOf queryVerify
    mutsVerify nodes fuel claimsExhaustive costOf pairCountOf drillDownIdsVerify branches
    hypotheses redemption verificationTime hasUnresolvedPostConflict
  exact ⟨hRevMono.1, hRevMono.2, hRevNoErase.1,
         hRevNonAuth.1, hRevNonAuth.2.1, hRevNonAuth.2.2.1, hRevNonAuth.2.2.2,
         hFencedMono.1, hFencedMono.2,
         hFencedNonAuth.1, hFencedNonAuth.2.1, hFencedNonAuth.2.2.1, hFencedNonAuth.2.2.2,
         hPres.1, hPres.2.1, hPres.2.2, hZ1, hHeur,
         hArchNonAuth.1, hArchNonAuth.2.1, hArchNonAuth.2.2.1, hArchNonAuth.2.2.2.1,
         hArchNonAuth.2.2.2.2.1, hArchNonAuth.2.2.2.2.2.1, hArchNonAuth.2.2.2.2.2.2.1,
         hArchNonAuth.2.2.2.2.2.2.2⟩

end TicketRevocationExpiryAndAuditArchiveClosure
