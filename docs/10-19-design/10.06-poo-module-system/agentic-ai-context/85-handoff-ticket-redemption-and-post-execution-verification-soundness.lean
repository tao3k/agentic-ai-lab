-- SPDX-FileCopyrightText: 2026 tao3k team and Contributors
-- SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

import «84-converged-handover-envelope-and-approval-boundary-soundness»

/-!
Slice 85 — Idempotent One-Shot External Handoff Ticket Redemption,
External Execution Receipt Ingestion, & Post-Execution Bitemporal Verification
Closure Soundness (`HandoffTicketRedemptionAndPostExecutionVerification`).

Formally proves the Stage 26 invariants completing the closed-loop governance
lifecycle after Slice 84 emits a cryptographically bound `.handoffReady` ticket:

1. **One-Shot Replay-Proof Handoff Ticket Redemption Ledger**:
   - Redeeming an external Marlin/Cedar execution receipt against a Slice 84
     `ExternalHandoffVerdict` enforces 10 fail-closed boundary guards:
     (1) verdict status must be `.handoffReady` (`redemption_rejects_non_ready_verdict`),
     (2) executor role meets `'signed-attestation` floor `rank ≥ 3` — rejecting
         `.modelProposal` (0), `.operatorDraft` (1), and peer `.observedFact` (2)
         (`redemption_rejects_below_signed_attestation`),
     (3) external Cedar verdict must be `.permit` (`redemption_rejects_cedar_non_permit`),
     (4) exact `envelopeDigest` binding (`redemption_rejects_envelope_digest_mismatch`),
     (5) exact `winningHypothesisId` binding (`redemption_rejects_winning_hypothesis_mismatch`),
     (6) exact `targetBranchId` binding (`redemption_rejects_target_branch_mismatch`),
     (7) exact `attestationId` binding (`redemption_rejects_attestation_mismatch`),
     (8) exact `clockDomain` binding (`redemption_rejects_clock_domain_mismatch`),
     (9) monotone execution time `executionTime ≥ approvalTime`
         (`redemption_rejects_non_monotone_execution_time`),
     (10) one-shot anti-replay fence: if `ticketDigest` was already redeemed by
         a DIFFERENT `receiptDigest`, reject fail-closed with
         `.duplicateTicketReplay` and zero ledger mutation
         (`redemption_rejects_conflicting_duplicate_ticket_replay`).
   - Exact idempotent retry: re-submitting the exact same
     `(ticketDigest, receiptDigest)` when structural guards hold yields
     `.idempotentReplay` with `changed = false` and an identical ledger
     (`redemption_idempotent_on_identical_receipt`).
   - Append-only monotonicity: prior ledger entries are NEVER deleted or
     overwritten (`redemption_ledger_append_only_monotonic`), and redemption
     never grants follow-up authority or retroactively authenticates prior
     hypotheses (`redemption_always_non_authoritative`).
2. **Post-Execution Non-Collapsing Bitemporal Verification Closure**:
   - Ingesting post-execution read-only verification observations preserves ALL
     competing hypotheses 1-to-1 (`post_execution_verification_preserves_all_competing_hypotheses`),
     preserves Zone-1 KV-Prefix zero-drift (`post_execution_verification_zone1_zero_drift`),
     and is bit-for-bit invariant to heuristic scores (`missingClaimCount`,
     `modelFitScore`: `post_execution_verification_heuristic_invariance`).
   - Any execution failure/rollback/abort, non-monotone verification timestamp,
     contradicted winning hypothesis, resurrected competitor, or unresolved
     post-execution conflict fails closed into `.regressionReopenRequired`
     rather than falsely closing the investigation.
   - Even `.verifiedStable` carries zero follow-up execution authority, zero
     retroactive hypothesis authentication, and zero WAL mutation in the pure
     verification evaluator (`post_execution_verification_always_non_authoritative`).
-/

namespace HandoffTicketRedemptionAndPostExecutionVerification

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

/-! ## Part 1: One-Shot Handoff Ticket Redemption Types & Ledger Transition -/

/-- Outcome reported by an external Marlin/Cedar executor after running an
    externally approved remediation branch. -/
inductive ExternalExecutionOutcome where
  | succeeded
  | failed
  | rolledBack
  | aborted
  deriving DecidableEq, Repr

/-- Signed-attestation execution receipt produced by an external executor after
    consuming a Slice 84 `.handoffReady` ticket. -/
structure ExternalExecutionReceipt (RId AId HId BId DId : Type) where
  receiptId : RId
  receiptDigest : DId
  ticketDigest : DId
  envelopeDigest : DId
  winningHypothesisId : HId
  targetBranchId : BId
  attestationId : AId
  executorRole : ObservationProposerRole
  cedarDecision : CedarPolicyDecision
  clockDomain : Nat
  executionTime : Nat
  outcome : ExternalExecutionOutcome
  authority : NonAuthorityReceipt := zeroAuthorityReceipt
  deriving DecidableEq

/-- Append-only durable ledger entry recording one redeemed handoff ticket. -/
structure RedemptionLedgerEntry (RId AId HId BId DId : Type) where
  ticketDigest : DId
  envelopeDigest : DId
  winningHypothesisId : HId
  targetBranchId : BId
  attestationId : AId
  receiptId : RId
  receiptDigest : DId
  executionTime : Nat
  outcome : ExternalExecutionOutcome
  deriving DecidableEq

/-- Exhaustive fail-closed rejection reasons enforced by the one-shot ticket
    redemption boundary. -/
inductive RedemptionRejectionReason where
  | verdictNotHandoffReady
  | belowSignedAttestationFloor
  | cedarNotPermitted
  | envelopeDigestMismatch
  | winningHypothesisMismatch
  | targetBranchMismatch
  | attestationIdMismatch
  | clockDomainMismatch
  | nonMonotoneExecutionTime
  | duplicateTicketReplay
  deriving DecidableEq, Repr

/-- Outcome status of attempting to redeem a handoff ticket. -/
inductive TicketRedemptionStatus where
  | redeemed
  | idempotentReplay
  | rejected
  deriving DecidableEq, Repr

/-- Result of evaluating one external execution receipt against the append-only
    redemption ledger. Always non-authoritative for follow-up execution. -/
structure TicketRedemptionResult (RId AId HId BId DId : Type) where
  status : TicketRedemptionStatus
  rejectionReasons : List RedemptionRejectionReason
  changed : Bool
  ledgerBefore : List (RedemptionLedgerEntry RId AId HId BId DId)
  ledgerAfter : List (RedemptionLedgerEntry RId AId HId BId DId)
  redeemedEntry : Option (RedemptionLedgerEntry RId AId HId BId DId)
  inferenceAuthority : NonAuthorityReceipt
  followUpActionAuthorized : Bool
  retroactiveHypothesisAuthenticated : Bool
  runtimeExecuted : Bool
  deriving DecidableEq

/-- Look up an existing ledger entry by `ticketDigest`. -/
def findLedgerEntryByTicket {RId AId HId BId DId : Type} [DecidableEq DId]
    (ledger : List (RedemptionLedgerEntry RId AId HId BId DId))
    (ticketDigest : DId) : Option (RedemptionLedgerEntry RId AId HId BId DId) :=
  ledger.find? (fun e => e.ticketDigest == ticketDigest)

/-- Structural, authority-floor, binding, and monotone-time guards checked
    before recording an external execution receipt. -/
def detectRedemptionStructuralRejections
    {RId AId HId BId DId : Type}
    [DecidableEq AId] [DecidableEq HId] [DecidableEq BId] [DecidableEq DId]
    (verdict : ExternalHandoffVerdict AId HId BId DId)
    (sealedClockDomain : Nat)
    (approvalTime : Nat)
    (receipt : ExternalExecutionReceipt RId AId HId BId DId) :
    List RedemptionRejectionReason :=
  (if verdict.status != ExternalHandoffStatus.handoffReady
    then [RedemptionRejectionReason.verdictNotHandoffReady] else []) ++
  (if decide (proposerRank receipt.executorRole < 3)
    then [RedemptionRejectionReason.belowSignedAttestationFloor] else []) ++
  (if receipt.cedarDecision != CedarPolicyDecision.permit
    then [RedemptionRejectionReason.cedarNotPermitted] else []) ++
  (if verdict.boundEnvelopeDigest != some receipt.envelopeDigest
    then [RedemptionRejectionReason.envelopeDigestMismatch] else []) ++
  (if verdict.boundWinningHypothesisId != some receipt.winningHypothesisId
    then [RedemptionRejectionReason.winningHypothesisMismatch] else []) ++
  (if verdict.boundTargetBranchId != some receipt.targetBranchId
    then [RedemptionRejectionReason.targetBranchMismatch] else []) ++
  (if verdict.boundAttestationId != some receipt.attestationId
    then [RedemptionRejectionReason.attestationIdMismatch] else []) ++
  (if receipt.clockDomain != sealedClockDomain
    then [RedemptionRejectionReason.clockDomainMismatch] else []) ++
  (if decide (receipt.executionTime < approvalTime)
    then [RedemptionRejectionReason.nonMonotoneExecutionTime] else [])

/-- Pure one-shot idempotent handoff ticket redemption transition. -/
def redeemHandoffTicket
    {RId AId HId BId DId : Type}
    [DecidableEq AId] [DecidableEq HId] [DecidableEq BId] [DecidableEq DId]
    (ledger : List (RedemptionLedgerEntry RId AId HId BId DId))
    (verdict : ExternalHandoffVerdict AId HId BId DId)
    (sealedClockDomain : Nat)
    (approvalTime : Nat)
    (receipt : ExternalExecutionReceipt RId AId HId BId DId) :
    TicketRedemptionResult RId AId HId BId DId :=
  let structural := detectRedemptionStructuralRejections verdict sealedClockDomain approvalTime receipt
  match findLedgerEntryByTicket ledger receipt.ticketDigest with
  | some existing =>
      if existing.receiptDigest == receipt.receiptDigest then
        if structural.isEmpty then
          { status := TicketRedemptionStatus.idempotentReplay
            rejectionReasons := []
            changed := false
            ledgerBefore := ledger
            ledgerAfter := ledger
            redeemedEntry := some existing
            inferenceAuthority := zeroAuthorityReceipt
            followUpActionAuthorized := false
            retroactiveHypothesisAuthenticated := false
            runtimeExecuted := false }
        else
          { status := TicketRedemptionStatus.rejected
            rejectionReasons := structural
            changed := false
            ledgerBefore := ledger
            ledgerAfter := ledger
            redeemedEntry := none
            inferenceAuthority := zeroAuthorityReceipt
            followUpActionAuthorized := false
            retroactiveHypothesisAuthenticated := false
            runtimeExecuted := false }
      else
        { status := TicketRedemptionStatus.rejected
          rejectionReasons := structural ++ [RedemptionRejectionReason.duplicateTicketReplay]
          changed := false
          ledgerBefore := ledger
          ledgerAfter := ledger
          redeemedEntry := none
          inferenceAuthority := zeroAuthorityReceipt
          followUpActionAuthorized := false
          retroactiveHypothesisAuthenticated := false
          runtimeExecuted := false }
  | none =>
      if structural.isEmpty then
        let entry : RedemptionLedgerEntry RId AId HId BId DId :=
          { ticketDigest := receipt.ticketDigest
            envelopeDigest := receipt.envelopeDigest
            winningHypothesisId := receipt.winningHypothesisId
            targetBranchId := receipt.targetBranchId
            attestationId := receipt.attestationId
            receiptId := receipt.receiptId
            receiptDigest := receipt.receiptDigest
            executionTime := receipt.executionTime
            outcome := receipt.outcome }
        { status := TicketRedemptionStatus.redeemed
          rejectionReasons := []
          changed := true
          ledgerBefore := ledger
          ledgerAfter := ledger ++ [entry]
          redeemedEntry := some entry
          inferenceAuthority := zeroAuthorityReceipt
          followUpActionAuthorized := false
          retroactiveHypothesisAuthenticated := false
          runtimeExecuted := false }
      else
        { status := TicketRedemptionStatus.rejected
          rejectionReasons := structural
          changed := false
          ledgerBefore := ledger
          ledgerAfter := ledger
          redeemedEntry := none
          inferenceAuthority := zeroAuthorityReceipt
          followUpActionAuthorized := false
          retroactiveHypothesisAuthenticated := false
          runtimeExecuted := false }

/-! ## Part 2: Redemption Boundary Theorems (Adversarial & Positive) -/

private theorem redeem_rejected_of_structural_mem
    {RId AId HId BId DId : Type}
    [DecidableEq AId] [DecidableEq HId] [DecidableEq BId] [DecidableEq DId]
    (ledger : List (RedemptionLedgerEntry RId AId HId BId DId))
    (verdict : ExternalHandoffVerdict AId HId BId DId)
    (sealedClockDomain approvalTime : Nat)
    (receipt : ExternalExecutionReceipt RId AId HId BId DId)
    (r : RedemptionRejectionReason)
    (hMem : r ∈ detectRedemptionStructuralRejections verdict sealedClockDomain approvalTime receipt) :
    let res := redeemHandoffTicket ledger verdict sealedClockDomain approvalTime receipt
    res.status = TicketRedemptionStatus.rejected ∧
    res.changed = false ∧
    res.ledgerAfter = ledger ∧
    res.redeemedEntry = none ∧
    r ∈ res.rejectionReasons := by
  intro res
  have hNotEmpty :
      (detectRedemptionStructuralRejections verdict sealedClockDomain approvalTime receipt).isEmpty = false := by
    cases hEq : detectRedemptionStructuralRejections verdict sealedClockDomain approvalTime receipt with
    | nil => rw [hEq] at hMem; cases hMem
    | cons _ _ => rfl
  dsimp only [res, redeemHandoffTicket]
  cases findLedgerEntryByTicket ledger receipt.ticketDigest with
  | none =>
      simp [hNotEmpty, hMem]
  | some existing =>
      by_cases hDig : (existing.receiptDigest == receipt.receiptDigest) = true
      · simp [hDig, hNotEmpty, hMem]
      · simp [hDig, hMem]

theorem redemption_rejects_non_ready_verdict
    {RId AId HId BId DId : Type}
    [DecidableEq AId] [DecidableEq HId] [DecidableEq BId] [DecidableEq DId]
    (ledger : List (RedemptionLedgerEntry RId AId HId BId DId))
    (verdict : ExternalHandoffVerdict AId HId BId DId)
    (sealedClockDomain approvalTime : Nat)
    (receipt : ExternalExecutionReceipt RId AId HId BId DId)
    (hNotReady : verdict.status ≠ ExternalHandoffStatus.handoffReady) :
    let res := redeemHandoffTicket ledger verdict sealedClockDomain approvalTime receipt
    res.status = TicketRedemptionStatus.rejected ∧
    res.changed = false ∧
    res.ledgerAfter = ledger ∧
    RedemptionRejectionReason.verdictNotHandoffReady ∈ res.rejectionReasons := by
  have hNe : (verdict.status != ExternalHandoffStatus.handoffReady) = true := by
    simp [bne_iff_ne, hNotReady]
  have hMem : RedemptionRejectionReason.verdictNotHandoffReady ∈
      detectRedemptionStructuralRejections verdict sealedClockDomain approvalTime receipt := by
    simp [detectRedemptionStructuralRejections, hNe]
  rcases redeem_rejected_of_structural_mem ledger verdict sealedClockDomain approvalTime receipt _ hMem with
    ⟨hS, hC, hL, _, hR⟩
  exact ⟨hS, hC, hL, hR⟩

theorem redemption_rejects_below_signed_attestation
    {RId AId HId BId DId : Type}
    [DecidableEq AId] [DecidableEq HId] [DecidableEq BId] [DecidableEq DId]
    (ledger : List (RedemptionLedgerEntry RId AId HId BId DId))
    (verdict : ExternalHandoffVerdict AId HId BId DId)
    (sealedClockDomain approvalTime : Nat)
    (receipt : ExternalExecutionReceipt RId AId HId BId DId)
    (hLow : proposerRank receipt.executorRole < 3) :
    let res := redeemHandoffTicket ledger verdict sealedClockDomain approvalTime receipt
    res.status = TicketRedemptionStatus.rejected ∧
    res.changed = false ∧
    res.ledgerAfter = ledger ∧
    RedemptionRejectionReason.belowSignedAttestationFloor ∈ res.rejectionReasons := by
  have hMem : RedemptionRejectionReason.belowSignedAttestationFloor ∈
      detectRedemptionStructuralRejections verdict sealedClockDomain approvalTime receipt := by
    simp [detectRedemptionStructuralRejections, hLow]
  rcases redeem_rejected_of_structural_mem ledger verdict sealedClockDomain approvalTime receipt _ hMem with
    ⟨hS, hC, hL, _, hR⟩
  exact ⟨hS, hC, hL, hR⟩

theorem redemption_rejects_peer_observed_fact
    {RId AId HId BId DId : Type}
    [DecidableEq AId] [DecidableEq HId] [DecidableEq BId] [DecidableEq DId]
    (ledger : List (RedemptionLedgerEntry RId AId HId BId DId))
    (verdict : ExternalHandoffVerdict AId HId BId DId)
    (sealedClockDomain approvalTime : Nat)
    (receipt : ExternalExecutionReceipt RId AId HId BId DId)
    (hPeer : receipt.executorRole = ObservationProposerRole.observedFact) :
    let res := redeemHandoffTicket ledger verdict sealedClockDomain approvalTime receipt
    res.status = TicketRedemptionStatus.rejected ∧
    res.changed = false ∧
    res.ledgerAfter = ledger ∧
    RedemptionRejectionReason.belowSignedAttestationFloor ∈ res.rejectionReasons := by
  apply redemption_rejects_below_signed_attestation
  rw [hPeer]; decide

theorem redemption_rejects_cedar_non_permit
    {RId AId HId BId DId : Type}
    [DecidableEq AId] [DecidableEq HId] [DecidableEq BId] [DecidableEq DId]
    (ledger : List (RedemptionLedgerEntry RId AId HId BId DId))
    (verdict : ExternalHandoffVerdict AId HId BId DId)
    (sealedClockDomain approvalTime : Nat)
    (receipt : ExternalExecutionReceipt RId AId HId BId DId)
    (hNoPermit : receipt.cedarDecision ≠ CedarPolicyDecision.permit) :
    let res := redeemHandoffTicket ledger verdict sealedClockDomain approvalTime receipt
    res.status = TicketRedemptionStatus.rejected ∧
    res.changed = false ∧
    res.ledgerAfter = ledger ∧
    RedemptionRejectionReason.cedarNotPermitted ∈ res.rejectionReasons := by
  have hNe : (receipt.cedarDecision != CedarPolicyDecision.permit) = true := by
    simp [bne_iff_ne, hNoPermit]
  have hMem : RedemptionRejectionReason.cedarNotPermitted ∈
      detectRedemptionStructuralRejections verdict sealedClockDomain approvalTime receipt := by
    simp [detectRedemptionStructuralRejections, hNe]
  rcases redeem_rejected_of_structural_mem ledger verdict sealedClockDomain approvalTime receipt _ hMem with
    ⟨hS, hC, hL, _, hR⟩
  exact ⟨hS, hC, hL, hR⟩

theorem redemption_rejects_envelope_digest_mismatch
    {RId AId HId BId DId : Type}
    [DecidableEq AId] [DecidableEq HId] [DecidableEq BId] [DecidableEq DId]
    (ledger : List (RedemptionLedgerEntry RId AId HId BId DId))
    (verdict : ExternalHandoffVerdict AId HId BId DId)
    (sealedClockDomain approvalTime : Nat)
    (receipt : ExternalExecutionReceipt RId AId HId BId DId)
    (hMismatch : verdict.boundEnvelopeDigest ≠ some receipt.envelopeDigest) :
    let res := redeemHandoffTicket ledger verdict sealedClockDomain approvalTime receipt
    res.status = TicketRedemptionStatus.rejected ∧
    res.changed = false ∧
    res.ledgerAfter = ledger ∧
    RedemptionRejectionReason.envelopeDigestMismatch ∈ res.rejectionReasons := by
  have hNe : (verdict.boundEnvelopeDigest != some receipt.envelopeDigest) = true := by
    simp [bne_iff_ne, hMismatch]
  have hMem : RedemptionRejectionReason.envelopeDigestMismatch ∈
      detectRedemptionStructuralRejections verdict sealedClockDomain approvalTime receipt := by
    simp [detectRedemptionStructuralRejections, hNe]
  rcases redeem_rejected_of_structural_mem ledger verdict sealedClockDomain approvalTime receipt _ hMem with
    ⟨hS, hC, hL, _, hR⟩
  exact ⟨hS, hC, hL, hR⟩

theorem redemption_rejects_winning_hypothesis_mismatch
    {RId AId HId BId DId : Type}
    [DecidableEq AId] [DecidableEq HId] [DecidableEq BId] [DecidableEq DId]
    (ledger : List (RedemptionLedgerEntry RId AId HId BId DId))
    (verdict : ExternalHandoffVerdict AId HId BId DId)
    (sealedClockDomain approvalTime : Nat)
    (receipt : ExternalExecutionReceipt RId AId HId BId DId)
    (hMismatch : verdict.boundWinningHypothesisId ≠ some receipt.winningHypothesisId) :
    let res := redeemHandoffTicket ledger verdict sealedClockDomain approvalTime receipt
    res.status = TicketRedemptionStatus.rejected ∧
    res.changed = false ∧
    res.ledgerAfter = ledger ∧
    RedemptionRejectionReason.winningHypothesisMismatch ∈ res.rejectionReasons := by
  have hNe : (verdict.boundWinningHypothesisId != some receipt.winningHypothesisId) = true := by
    simp [bne_iff_ne, hMismatch]
  have hMem : RedemptionRejectionReason.winningHypothesisMismatch ∈
      detectRedemptionStructuralRejections verdict sealedClockDomain approvalTime receipt := by
    simp [detectRedemptionStructuralRejections, hNe]
  rcases redeem_rejected_of_structural_mem ledger verdict sealedClockDomain approvalTime receipt _ hMem with
    ⟨hS, hC, hL, _, hR⟩
  exact ⟨hS, hC, hL, hR⟩

theorem redemption_rejects_target_branch_mismatch
    {RId AId HId BId DId : Type}
    [DecidableEq AId] [DecidableEq HId] [DecidableEq BId] [DecidableEq DId]
    (ledger : List (RedemptionLedgerEntry RId AId HId BId DId))
    (verdict : ExternalHandoffVerdict AId HId BId DId)
    (sealedClockDomain approvalTime : Nat)
    (receipt : ExternalExecutionReceipt RId AId HId BId DId)
    (hMismatch : verdict.boundTargetBranchId ≠ some receipt.targetBranchId) :
    let res := redeemHandoffTicket ledger verdict sealedClockDomain approvalTime receipt
    res.status = TicketRedemptionStatus.rejected ∧
    res.changed = false ∧
    res.ledgerAfter = ledger ∧
    RedemptionRejectionReason.targetBranchMismatch ∈ res.rejectionReasons := by
  have hNe : (verdict.boundTargetBranchId != some receipt.targetBranchId) = true := by
    simp [bne_iff_ne, hMismatch]
  have hMem : RedemptionRejectionReason.targetBranchMismatch ∈
      detectRedemptionStructuralRejections verdict sealedClockDomain approvalTime receipt := by
    simp [detectRedemptionStructuralRejections, hNe]
  rcases redeem_rejected_of_structural_mem ledger verdict sealedClockDomain approvalTime receipt _ hMem with
    ⟨hS, hC, hL, _, hR⟩
  exact ⟨hS, hC, hL, hR⟩

theorem redemption_rejects_attestation_mismatch
    {RId AId HId BId DId : Type}
    [DecidableEq AId] [DecidableEq HId] [DecidableEq BId] [DecidableEq DId]
    (ledger : List (RedemptionLedgerEntry RId AId HId BId DId))
    (verdict : ExternalHandoffVerdict AId HId BId DId)
    (sealedClockDomain approvalTime : Nat)
    (receipt : ExternalExecutionReceipt RId AId HId BId DId)
    (hMismatch : verdict.boundAttestationId ≠ some receipt.attestationId) :
    let res := redeemHandoffTicket ledger verdict sealedClockDomain approvalTime receipt
    res.status = TicketRedemptionStatus.rejected ∧
    res.changed = false ∧
    res.ledgerAfter = ledger ∧
    RedemptionRejectionReason.attestationIdMismatch ∈ res.rejectionReasons := by
  have hNe : (verdict.boundAttestationId != some receipt.attestationId) = true := by
    simp [bne_iff_ne, hMismatch]
  have hMem : RedemptionRejectionReason.attestationIdMismatch ∈
      detectRedemptionStructuralRejections verdict sealedClockDomain approvalTime receipt := by
    simp [detectRedemptionStructuralRejections, hNe]
  rcases redeem_rejected_of_structural_mem ledger verdict sealedClockDomain approvalTime receipt _ hMem with
    ⟨hS, hC, hL, _, hR⟩
  exact ⟨hS, hC, hL, hR⟩

theorem redemption_rejects_clock_domain_mismatch
    {RId AId HId BId DId : Type}
    [DecidableEq AId] [DecidableEq HId] [DecidableEq BId] [DecidableEq DId]
    (ledger : List (RedemptionLedgerEntry RId AId HId BId DId))
    (verdict : ExternalHandoffVerdict AId HId BId DId)
    (sealedClockDomain approvalTime : Nat)
    (receipt : ExternalExecutionReceipt RId AId HId BId DId)
    (hMismatch : receipt.clockDomain ≠ sealedClockDomain) :
    let res := redeemHandoffTicket ledger verdict sealedClockDomain approvalTime receipt
    res.status = TicketRedemptionStatus.rejected ∧
    res.changed = false ∧
    res.ledgerAfter = ledger ∧
    RedemptionRejectionReason.clockDomainMismatch ∈ res.rejectionReasons := by
  have hNe : (receipt.clockDomain != sealedClockDomain) = true := by
    simp [bne_iff_ne, hMismatch]
  have hMem : RedemptionRejectionReason.clockDomainMismatch ∈
      detectRedemptionStructuralRejections verdict sealedClockDomain approvalTime receipt := by
    simp [detectRedemptionStructuralRejections, hNe]
  rcases redeem_rejected_of_structural_mem ledger verdict sealedClockDomain approvalTime receipt _ hMem with
    ⟨hS, hC, hL, _, hR⟩
  exact ⟨hS, hC, hL, hR⟩

theorem redemption_rejects_non_monotone_execution_time
    {RId AId HId BId DId : Type}
    [DecidableEq AId] [DecidableEq HId] [DecidableEq BId] [DecidableEq DId]
    (ledger : List (RedemptionLedgerEntry RId AId HId BId DId))
    (verdict : ExternalHandoffVerdict AId HId BId DId)
    (sealedClockDomain approvalTime : Nat)
    (receipt : ExternalExecutionReceipt RId AId HId BId DId)
    (hBefore : receipt.executionTime < approvalTime) :
    let res := redeemHandoffTicket ledger verdict sealedClockDomain approvalTime receipt
    res.status = TicketRedemptionStatus.rejected ∧
    res.changed = false ∧
    res.ledgerAfter = ledger ∧
    RedemptionRejectionReason.nonMonotoneExecutionTime ∈ res.rejectionReasons := by
  have hMem : RedemptionRejectionReason.nonMonotoneExecutionTime ∈
      detectRedemptionStructuralRejections verdict sealedClockDomain approvalTime receipt := by
    simp [detectRedemptionStructuralRejections, hBefore]
  rcases redeem_rejected_of_structural_mem ledger verdict sealedClockDomain approvalTime receipt _ hMem with
    ⟨hS, hC, hL, _, hR⟩
  exact ⟨hS, hC, hL, hR⟩

theorem redemption_rejects_conflicting_duplicate_ticket_replay
    {RId AId HId BId DId : Type}
    [DecidableEq AId] [DecidableEq HId] [DecidableEq BId] [DecidableEq DId]
    (ledger : List (RedemptionLedgerEntry RId AId HId BId DId))
    (verdict : ExternalHandoffVerdict AId HId BId DId)
    (sealedClockDomain approvalTime : Nat)
    (receipt : ExternalExecutionReceipt RId AId HId BId DId)
    (existing : RedemptionLedgerEntry RId AId HId BId DId)
    (hFound : findLedgerEntryByTicket ledger receipt.ticketDigest = some existing)
    (hDiffDigest : existing.receiptDigest ≠ receipt.receiptDigest) :
    let res := redeemHandoffTicket ledger verdict sealedClockDomain approvalTime receipt
    res.status = TicketRedemptionStatus.rejected ∧
    res.changed = false ∧
    res.ledgerAfter = ledger ∧
    res.redeemedEntry = none ∧
    RedemptionRejectionReason.duplicateTicketReplay ∈ res.rejectionReasons := by
  intro res
  have hEqFalse : (existing.receiptDigest == receipt.receiptDigest) = false := by
    simp [beq_eq_false_iff_ne, hDiffDigest]
  dsimp only [res, redeemHandoffTicket]
  rw [hFound]
  simp [hEqFalse]

private theorem detectRedemptionStructuralRejections_empty_of_guards
    {RId AId HId BId DId : Type}
    [DecidableEq AId] [DecidableEq HId] [DecidableEq BId] [DecidableEq DId]
    (verdict : ExternalHandoffVerdict AId HId BId DId)
    (sealedClockDomain approvalTime : Nat)
    (receipt : ExternalExecutionReceipt RId AId HId BId DId)
    (hReady : verdict.status = ExternalHandoffStatus.handoffReady)
    (hFloor : 3 ≤ proposerRank receipt.executorRole)
    (hPermit : receipt.cedarDecision = CedarPolicyDecision.permit)
    (hEnv : verdict.boundEnvelopeDigest = some receipt.envelopeDigest)
    (hWin : verdict.boundWinningHypothesisId = some receipt.winningHypothesisId)
    (hBranch : verdict.boundTargetBranchId = some receipt.targetBranchId)
    (hAtt : verdict.boundAttestationId = some receipt.attestationId)
    (hClock : receipt.clockDomain = sealedClockDomain)
    (hMono : approvalTime ≤ receipt.executionTime) :
    detectRedemptionStructuralRejections verdict sealedClockDomain approvalTime receipt = [] := by
  have hNotLtRank : ¬ proposerRank receipt.executorRole < 3 := Nat.not_lt.mpr hFloor
  have hNotLtTime : ¬ receipt.executionTime < approvalTime := Nat.not_lt.mpr hMono
  simp [detectRedemptionStructuralRejections, hReady, hNotLtRank, hPermit,
        hEnv, hWin, hBranch, hAtt, hClock, hNotLtTime]

theorem redemption_idempotent_on_identical_receipt
    {RId AId HId BId DId : Type}
    [DecidableEq AId] [DecidableEq HId] [DecidableEq BId] [DecidableEq DId]
    (ledger : List (RedemptionLedgerEntry RId AId HId BId DId))
    (verdict : ExternalHandoffVerdict AId HId BId DId)
    (sealedClockDomain approvalTime : Nat)
    (receipt : ExternalExecutionReceipt RId AId HId BId DId)
    (existing : RedemptionLedgerEntry RId AId HId BId DId)
    (hFound : findLedgerEntryByTicket ledger receipt.ticketDigest = some existing)
    (hSameDigest : existing.receiptDigest = receipt.receiptDigest)
    (hReady : verdict.status = ExternalHandoffStatus.handoffReady)
    (hFloor : 3 ≤ proposerRank receipt.executorRole)
    (hPermit : receipt.cedarDecision = CedarPolicyDecision.permit)
    (hEnv : verdict.boundEnvelopeDigest = some receipt.envelopeDigest)
    (hWin : verdict.boundWinningHypothesisId = some receipt.winningHypothesisId)
    (hBranch : verdict.boundTargetBranchId = some receipt.targetBranchId)
    (hAtt : verdict.boundAttestationId = some receipt.attestationId)
    (hClock : receipt.clockDomain = sealedClockDomain)
    (hMono : approvalTime ≤ receipt.executionTime) :
    let res := redeemHandoffTicket ledger verdict sealedClockDomain approvalTime receipt
    res.status = TicketRedemptionStatus.idempotentReplay ∧
    res.rejectionReasons = [] ∧
    res.changed = false ∧
    res.ledgerAfter = ledger ∧
    res.redeemedEntry = some existing := by
  intro res
  have hEmpty := detectRedemptionStructuralRejections_empty_of_guards
    verdict sealedClockDomain approvalTime receipt
    hReady hFloor hPermit hEnv hWin hBranch hAtt hClock hMono
  dsimp only [res, redeemHandoffTicket]
  rw [hFound, hEmpty]
  simp [hSameDigest]

theorem redemption_admits_fresh_valid_receipt
    {RId AId HId BId DId : Type}
    [DecidableEq AId] [DecidableEq HId] [DecidableEq BId] [DecidableEq DId]
    (ledger : List (RedemptionLedgerEntry RId AId HId BId DId))
    (verdict : ExternalHandoffVerdict AId HId BId DId)
    (sealedClockDomain approvalTime : Nat)
    (receipt : ExternalExecutionReceipt RId AId HId BId DId)
    (hUnused : findLedgerEntryByTicket ledger receipt.ticketDigest = none)
    (hReady : verdict.status = ExternalHandoffStatus.handoffReady)
    (hFloor : 3 ≤ proposerRank receipt.executorRole)
    (hPermit : receipt.cedarDecision = CedarPolicyDecision.permit)
    (hEnv : verdict.boundEnvelopeDigest = some receipt.envelopeDigest)
    (hWin : verdict.boundWinningHypothesisId = some receipt.winningHypothesisId)
    (hBranch : verdict.boundTargetBranchId = some receipt.targetBranchId)
    (hAtt : verdict.boundAttestationId = some receipt.attestationId)
    (hClock : receipt.clockDomain = sealedClockDomain)
    (hMono : approvalTime ≤ receipt.executionTime) :
    let res := redeemHandoffTicket ledger verdict sealedClockDomain approvalTime receipt
    res.status = TicketRedemptionStatus.redeemed ∧
    res.rejectionReasons = [] ∧
    res.changed = true ∧
    res.ledgerAfter.length = ledger.length + 1 := by
  intro res
  have hEmpty := detectRedemptionStructuralRejections_empty_of_guards
    verdict sealedClockDomain approvalTime receipt
    hReady hFloor hPermit hEnv hWin hBranch hAtt hClock hMono
  dsimp only [res, redeemHandoffTicket]
  rw [hUnused, hEmpty]
  simp

theorem redemption_ledger_append_only_monotonic
    {RId AId HId BId DId : Type}
    [DecidableEq AId] [DecidableEq HId] [DecidableEq BId] [DecidableEq DId]
    (ledger : List (RedemptionLedgerEntry RId AId HId BId DId))
    (verdict : ExternalHandoffVerdict AId HId BId DId)
    (sealedClockDomain approvalTime : Nat)
    (receipt : ExternalExecutionReceipt RId AId HId BId DId) :
    let res := redeemHandoffTicket ledger verdict sealedClockDomain approvalTime receipt
    (∀ e ∈ ledger, e ∈ res.ledgerAfter) ∧
    ledger.length ≤ res.ledgerAfter.length := by
  intro res
  dsimp only [res, redeemHandoffTicket]
  cases findLedgerEntryByTicket ledger receipt.ticketDigest with
  | none =>
      by_cases hEmpty :
          (detectRedemptionStructuralRejections verdict sealedClockDomain approvalTime receipt).isEmpty = true
      · simp only [hEmpty, ↓reduceIte]
        constructor
        · intro e he; exact List.mem_append_left _ he
        · simp
      · simp only [hEmpty]
        exact ⟨fun _ he => he, Nat.le_refl _⟩
  | some existing =>
      by_cases hDig : (existing.receiptDigest == receipt.receiptDigest) = true
      · by_cases hEmpty :
            (detectRedemptionStructuralRejections verdict sealedClockDomain approvalTime receipt).isEmpty = true
        · simp only [hDig, hEmpty, ↓reduceIte]
          exact ⟨fun _ he => he, Nat.le_refl _⟩
        · simp only [hDig, hEmpty, ↓reduceIte]
          exact ⟨fun _ he => he, Nat.le_refl _⟩
      · simp only [hDig]
        exact ⟨fun _ he => he, Nat.le_refl _⟩

theorem redemption_always_non_authoritative
    {RId AId HId BId DId : Type}
    [DecidableEq AId] [DecidableEq HId] [DecidableEq BId] [DecidableEq DId]
    (ledger : List (RedemptionLedgerEntry RId AId HId BId DId))
    (verdict : ExternalHandoffVerdict AId HId BId DId)
    (sealedClockDomain approvalTime : Nat)
    (receipt : ExternalExecutionReceipt RId AId HId BId DId) :
    let res := redeemHandoffTicket ledger verdict sealedClockDomain approvalTime receipt
    NonAuthoritative res.inferenceAuthority ∧
    res.followUpActionAuthorized = false ∧
    res.retroactiveHypothesisAuthenticated = false ∧
    res.runtimeExecuted = false := by
  intro res
  dsimp only [res, redeemHandoffTicket]
  cases findLedgerEntryByTicket ledger receipt.ticketDigest with
  | none =>
      by_cases hEmpty :
          (detectRedemptionStructuralRejections verdict sealedClockDomain approvalTime receipt).isEmpty = true
      · simp [hEmpty, zeroAuthorityReceipt_nonAuthoritative]
      · simp [hEmpty, zeroAuthorityReceipt_nonAuthoritative]
  | some existing =>
      by_cases hDig : (existing.receiptDigest == receipt.receiptDigest) = true
      · by_cases hEmpty :
            (detectRedemptionStructuralRejections verdict sealedClockDomain approvalTime receipt).isEmpty = true
        · simp [hDig, hEmpty, zeroAuthorityReceipt_nonAuthoritative]
        · simp [hDig, hEmpty, zeroAuthorityReceipt_nonAuthoritative]
      · simp [hDig, zeroAuthorityReceipt_nonAuthoritative]

/-! ## Part 3: Post-Execution Non-Collapsing Bitemporal Verification Closure -/

/-- Outcome status of post-execution read-only verification closure. -/
inductive PostExecutionVerificationStatus where
  | verifiedStable
  | regressionReopenRequired
  | awaitingRedemption
  deriving DecidableEq, Repr

/-- Exhaustive fail-closed reasons why post-execution verification cannot close
    cleanly and must reopen investigation rather than suppressing contradictions. -/
inductive PostExecutionReopenReason where
  | redemptionNotCompleted
  | executionNotSucceeded
  | nonMonotoneVerificationTime
  | winningHypothesisContradicted
  | competingHypothesisResurrected
  | unresolvedPostExecutionConflict
  deriving DecidableEq, Repr

/-- Read-only, non-authoritative post-execution bitemporal verification closure
    preserving every competing hypothesis and Zone-1 KV-prefix bit-for-bit. -/
structure PostExecutionVerificationClosure (HId EId QId BId DId : Type) where
  scope : ReplayScope
  baseWalSnapshot : WorkspaceTemporalSnapshot
  walMutated : Bool
  status : PostExecutionVerificationStatus
  reopenReasons : List PostExecutionReopenReason
  boundEnvelopeDigest : DId
  boundWinningHypothesisId : Option HId
  postSurvivingHypothesisIds : List HId
  competingHypothesisCount : Nat
  postVerificationPacket : TwoZoneHypothesisTurnPacket HId EId QId BId
  openQuestionCount : Nat
  authority : NonAuthorityReceipt
  actionAuthorized : Bool
  followUpAutoAuthorized : Bool
  retroactiveHypothesisAuthenticated : Bool
  runtimeExecuted : Bool
  deriving DecidableEq

/-- Deterministic fail-closed reopen diagnostics for post-execution verification. -/
def detectPostExecutionReopenReasons
    {RId AId HId BId DId : Type} [DecidableEq HId]
    (redemption : TicketRedemptionResult RId AId HId BId DId)
    (verificationTime : Nat)
    (postSurvivingIds : List HId)
    (hasUnresolvedPostConflict : Bool) :
    List PostExecutionReopenReason :=
  match redemption.redeemedEntry with
  | none => [PostExecutionReopenReason.redemptionNotCompleted]
  | some entry =>
      (if entry.outcome != ExternalExecutionOutcome.succeeded
        then [PostExecutionReopenReason.executionNotSucceeded] else []) ++
      (if decide (verificationTime < entry.executionTime)
        then [PostExecutionReopenReason.nonMonotoneVerificationTime] else []) ++
      (if decide (entry.winningHypothesisId ∉ postSurvivingIds)
        then [PostExecutionReopenReason.winningHypothesisContradicted] else []) ++
      (if postSurvivingIds != [entry.winningHypothesisId]
        then [PostExecutionReopenReason.competingHypothesisResurrected] else []) ++
      (if hasUnresolvedPostConflict
        then [PostExecutionReopenReason.unresolvedPostExecutionConflict] else [])

/-- Pure read-only builder computing post-execution bitemporal verification
    closure over post-execution WAL mutations without collapsing any competing
    hypothesis or mutating Zone-1 KV-prefix. -/
def buildPostExecutionVerificationClosure
    {RId AId BId HId EId QId Obs SId MId DId : Type}
    [DecidableEq BId] [DecidableEq EId] [DecidableEq HId] [DecidableEq Obs] [DecidableEq SId]
    (basePacket : TwoZoneTurnPacket)
    (renderZone2 : List (Zone2HypothesisCard HId EId QId) →
      List (ReadDiscriminatorCandidate BId) → String)
    (baseWalSnapshot : WorkspaceTemporalSnapshot)
    (forkName : String)
    (envelopeDigest : DId)
    (sealOf : EId → EvidenceSeal EId SId)
    (queryVerify : BitemporalCoord)
    (mutsVerify : List (JournalMutation SId MId))
    (nodes : List (EvidenceNode EId))
    (fuel : Nat)
    (claimsExhaustive : Bool)
    (costOf pairCountOf : BId → Nat)
    (drillDownIds : List HId)
    (branches : List (BoundedBranchProposal BId HId EId Obs))
    (hypotheses : List (CompetingHypothesis HId EId QId))
    (redemption : TicketRedemptionResult RId AId HId BId DId)
    (verificationTime : Nat)
    (hasUnresolvedPostConflict : Bool) :
    PostExecutionVerificationClosure HId EId QId BId DId :=
  let postPkt := buildTwoZoneHypothesisTurnPacket basePacket renderZone2 sealOf queryVerify
    mutsVerify nodes fuel claimsExhaustive costOf pairCountOf drillDownIds branches hypotheses
  let projectedVerify := projectEvidenceNodes sealOf queryVerify mutsVerify nodes
  let linInvVerify := isLineageInvalidB fuel projectedVerify
  let strongVerify := fun e => isStrongLiveB fuel projectedVerify e
  let postSurviving := hypotheses.filter
    (fun h => hypothesisStatusOf linInvVerify strongVerify h == .surviving)
  let postSurvivingIds := postSurviving.map (fun h => h.id)
  let reasons := detectPostExecutionReopenReasons
    redemption verificationTime postSurvivingIds hasUnresolvedPostConflict
  let status :=
    match redemption.redeemedEntry, reasons with
    | none, _ => PostExecutionVerificationStatus.awaitingRedemption
    | some _, [] => PostExecutionVerificationStatus.verifiedStable
    | some _, _ :: _ => PostExecutionVerificationStatus.regressionReopenRequired
  let boundWin := redemption.redeemedEntry.map (fun e => e.winningHypothesisId)
  { scope := ReplayScope.hypothetical forkName
    baseWalSnapshot := baseWalSnapshot
    walMutated := false
    status := status
    reopenReasons := reasons
    boundEnvelopeDigest := envelopeDigest
    boundWinningHypothesisId := boundWin
    postSurvivingHypothesisIds := postSurvivingIds
    competingHypothesisCount := hypotheses.length
    postVerificationPacket := postPkt
    openQuestionCount := countTotalOpenQuestions hypotheses
    authority := zeroAuthorityReceipt
    actionAuthorized := false
    followUpAutoAuthorized := false
    retroactiveHypothesisAuthenticated := false
    runtimeExecuted := false }

/-! ## Part 4: Post-Execution Verification Theorems -/

theorem post_execution_verification_preserves_all_competing_hypotheses
    {RId AId BId HId EId QId Obs SId MId DId : Type}
    [DecidableEq BId] [DecidableEq EId] [DecidableEq HId] [DecidableEq Obs] [DecidableEq SId]
    (basePacket : TwoZoneTurnPacket)
    (renderZone2 : List (Zone2HypothesisCard HId EId QId) →
      List (ReadDiscriminatorCandidate BId) → String)
    (baseWalSnapshot : WorkspaceTemporalSnapshot)
    (forkName : String)
    (envelopeDigest : DId)
    (sealOf : EId → EvidenceSeal EId SId)
    (queryVerify : BitemporalCoord)
    (mutsVerify : List (JournalMutation SId MId))
    (nodes : List (EvidenceNode EId))
    (fuel : Nat)
    (claimsExhaustive : Bool)
    (costOf pairCountOf : BId → Nat)
    (drillDownIds : List HId)
    (branches : List (BoundedBranchProposal BId HId EId Obs))
    (hypotheses : List (CompetingHypothesis HId EId QId))
    (redemption : TicketRedemptionResult RId AId HId BId DId)
    (verificationTime : Nat)
    (hasUnresolvedPostConflict : Bool) :
    let closure := buildPostExecutionVerificationClosure basePacket renderZone2 baseWalSnapshot
      forkName envelopeDigest sealOf queryVerify mutsVerify nodes fuel claimsExhaustive costOf
      pairCountOf drillDownIds branches hypotheses redemption verificationTime
      hasUnresolvedPostConflict
    closure.postVerificationPacket.hypothesisCards.length = hypotheses.length ∧
    closure.postVerificationPacket.favoredPathCollapsed = false ∧
    closure.competingHypothesisCount = hypotheses.length := by
  intro closure
  have hPkt := every_competing_hypothesis_preserved_in_zone2 basePacket renderZone2
    sealOf queryVerify mutsVerify nodes fuel claimsExhaustive costOf pairCountOf drillDownIds
    branches hypotheses
  exact ⟨hPkt.1, hPkt.2.2, rfl⟩

theorem post_execution_verification_zone1_zero_drift
    {RId AId BId HId EId QId Obs SId MId DId : Type}
    [DecidableEq BId] [DecidableEq EId] [DecidableEq HId] [DecidableEq Obs] [DecidableEq SId]
    (basePacket : TwoZoneTurnPacket)
    (renderZone2 : List (Zone2HypothesisCard HId EId QId) →
      List (ReadDiscriminatorCandidate BId) → String)
    (baseWalSnapshot : WorkspaceTemporalSnapshot)
    (forkName : String)
    (envelopeDigest : DId)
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
    let closure := buildPostExecutionVerificationClosure basePacket renderZone2 baseWalSnapshot
      forkName envelopeDigest sealOf queryVerify mutsVerify nodes fuel claimsExhaustive costOf
      pairCountOf drillDownIdsVerify branches hypotheses redemption verificationTime
      hasUnresolvedPostConflict
    pktBefore.zone1PrefixText = closure.postVerificationPacket.zone1PrefixText := by
  intro pktBefore closure
  rfl

theorem post_execution_verification_heuristic_invariance
    {RId AId BId HId EId QId Obs SId MId DId : Type}
    [DecidableEq BId] [DecidableEq EId] [DecidableEq HId] [DecidableEq Obs] [DecidableEq SId]
    (basePacket : TwoZoneTurnPacket)
    (renderZone2 : List (Zone2HypothesisCard HId EId QId) →
      List (ReadDiscriminatorCandidate BId) → String)
    (baseWalSnapshot : WorkspaceTemporalSnapshot)
    (forkName : String)
    (envelopeDigest : DId)
    (sealOf : EId → EvidenceSeal EId SId)
    (queryVerify : BitemporalCoord)
    (mutsVerify : List (JournalMutation SId MId))
    (nodes : List (EvidenceNode EId))
    (fuel : Nat)
    (claimsExhaustive : Bool)
    (costOf pairCountOf : BId → Nat)
    (drillDownIds : List HId)
    (newMissing newFit : HId → Nat)
    (branches : List (BoundedBranchProposal BId HId EId Obs))
    (hypotheses : List (CompetingHypothesis HId EId QId))
    (redemption : TicketRedemptionResult RId AId HId BId DId)
    (verificationTime : Nat)
    (hasUnresolvedPostConflict : Bool) :
    buildPostExecutionVerificationClosure basePacket renderZone2 baseWalSnapshot forkName
      envelopeDigest sealOf queryVerify mutsVerify nodes fuel claimsExhaustive costOf pairCountOf
      drillDownIds branches (hypotheses.map (perturbHeuristics newMissing newFit)) redemption
      verificationTime hasUnresolvedPostConflict =
    buildPostExecutionVerificationClosure basePacket renderZone2 baseWalSnapshot forkName
      envelopeDigest sealOf queryVerify mutsVerify nodes fuel claimsExhaustive costOf pairCountOf
      drillDownIds branches hypotheses redemption verificationTime hasUnresolvedPostConflict := by
  have hPkt := zone2_hypothesis_turn_packet_heuristic_invariance basePacket renderZone2 sealOf queryVerify
    mutsVerify nodes fuel claimsExhaustive costOf pairCountOf drillDownIds newMissing newFit
    branches hypotheses
  have hSurvIds :
      ((hypotheses.map (perturbHeuristics newMissing newFit)).filter (fun h =>
        hypothesisStatusOf (isLineageInvalidB fuel (projectEvidenceNodes sealOf queryVerify mutsVerify nodes))
          (fun e => isStrongLiveB fuel (projectEvidenceNodes sealOf queryVerify mutsVerify nodes) e) h ==
        .surviving)).map (fun h => h.id) =
      (hypotheses.filter (fun h =>
        hypothesisStatusOf (isLineageInvalidB fuel (projectEvidenceNodes sealOf queryVerify mutsVerify nodes))
          (fun e => isStrongLiveB fuel (projectEvidenceNodes sealOf queryVerify mutsVerify nodes) e) h ==
        .surviving)).map (fun h => h.id) := by
    clear hPkt
    induction hypotheses with
    | nil => rfl
    | cons h hs ih =>
        simp only [List.map_cons, List.filter_cons]
        have hSt :
            hypothesisStatusOf (isLineageInvalidB fuel (projectEvidenceNodes sealOf queryVerify mutsVerify nodes))
              (fun e => isStrongLiveB fuel (projectEvidenceNodes sealOf queryVerify mutsVerify nodes) e)
              (perturbHeuristics newMissing newFit h) =
            hypothesisStatusOf (isLineageInvalidB fuel (projectEvidenceNodes sealOf queryVerify mutsVerify nodes))
              (fun e => isStrongLiveB fuel (projectEvidenceNodes sealOf queryVerify mutsVerify nodes) e) h := by
          simp [hypothesisStatusOf, hypothesisLineageStale, strongContradictionWitnesses,
                perturbHeuristics]
        rw [hSt]
        by_cases hMatch :
            (hypothesisStatusOf (isLineageInvalidB fuel (projectEvidenceNodes sealOf queryVerify mutsVerify nodes))
              (fun e => isStrongLiveB fuel (projectEvidenceNodes sealOf queryVerify mutsVerify nodes) e) h ==
              .surviving) = true
        · simp [hMatch, perturbHeuristics, ih]
        · simp [hMatch, ih]
  have hOpenQ := countTotalOpenQuestions_perturbHeuristics newMissing newFit hypotheses
  have hLenMap : (hypotheses.map (perturbHeuristics newMissing newFit)).length = hypotheses.length :=
    List.length_map _
  unfold buildPostExecutionVerificationClosure
  dsimp only
  rw [hPkt, hSurvIds, hOpenQ, hLenMap]

theorem post_execution_verification_reopens_on_failed_execution
    {RId AId BId HId EId QId Obs SId MId DId : Type}
    [DecidableEq BId] [DecidableEq EId] [DecidableEq HId] [DecidableEq Obs] [DecidableEq SId]
    (basePacket : TwoZoneTurnPacket)
    (renderZone2 : List (Zone2HypothesisCard HId EId QId) →
      List (ReadDiscriminatorCandidate BId) → String)
    (baseWalSnapshot : WorkspaceTemporalSnapshot)
    (forkName : String)
    (envelopeDigest : DId)
    (sealOf : EId → EvidenceSeal EId SId)
    (queryVerify : BitemporalCoord)
    (mutsVerify : List (JournalMutation SId MId))
    (nodes : List (EvidenceNode EId))
    (fuel : Nat)
    (claimsExhaustive : Bool)
    (costOf pairCountOf : BId → Nat)
    (drillDownIds : List HId)
    (branches : List (BoundedBranchProposal BId HId EId Obs))
    (hypotheses : List (CompetingHypothesis HId EId QId))
    (redemption : TicketRedemptionResult RId AId HId BId DId)
    (entry : RedemptionLedgerEntry RId AId HId BId DId)
    (hEntry : redemption.redeemedEntry = some entry)
    (hFailed : entry.outcome ≠ ExternalExecutionOutcome.succeeded)
    (verificationTime : Nat)
    (hasUnresolvedPostConflict : Bool) :
    let closure := buildPostExecutionVerificationClosure basePacket renderZone2 baseWalSnapshot
      forkName envelopeDigest sealOf queryVerify mutsVerify nodes fuel claimsExhaustive costOf
      pairCountOf drillDownIds branches hypotheses redemption verificationTime
      hasUnresolvedPostConflict
    closure.status = PostExecutionVerificationStatus.regressionReopenRequired ∧
    PostExecutionReopenReason.executionNotSucceeded ∈ closure.reopenReasons := by
  intro closure
  have hNe : (entry.outcome != ExternalExecutionOutcome.succeeded) = true := by
    simp [bne_iff_ne, hFailed]
  dsimp only [closure, buildPostExecutionVerificationClosure, detectPostExecutionReopenReasons]
  rw [hEntry]
  simp [hNe]

theorem post_execution_verification_reopens_on_winning_contradicted
    {RId AId BId HId EId QId Obs SId MId DId : Type}
    [DecidableEq BId] [DecidableEq EId] [DecidableEq HId] [DecidableEq Obs] [DecidableEq SId]
    (basePacket : TwoZoneTurnPacket)
    (renderZone2 : List (Zone2HypothesisCard HId EId QId) →
      List (ReadDiscriminatorCandidate BId) → String)
    (baseWalSnapshot : WorkspaceTemporalSnapshot)
    (forkName : String)
    (envelopeDigest : DId)
    (sealOf : EId → EvidenceSeal EId SId)
    (queryVerify : BitemporalCoord)
    (mutsVerify : List (JournalMutation SId MId))
    (nodes : List (EvidenceNode EId))
    (fuel : Nat)
    (claimsExhaustive : Bool)
    (costOf pairCountOf : BId → Nat)
    (drillDownIds : List HId)
    (branches : List (BoundedBranchProposal BId HId EId Obs))
    (hypotheses : List (CompetingHypothesis HId EId QId))
    (redemption : TicketRedemptionResult RId AId HId BId DId)
    (entry : RedemptionLedgerEntry RId AId HId BId DId)
    (hEntry : redemption.redeemedEntry = some entry)
    (hContradicted :
      entry.winningHypothesisId ∉
        (hypotheses.filter (fun h =>
          hypothesisStatusOf (isLineageInvalidB fuel (projectEvidenceNodes sealOf queryVerify mutsVerify nodes))
            (fun e => isStrongLiveB fuel (projectEvidenceNodes sealOf queryVerify mutsVerify nodes) e) h ==
          .surviving)).map (fun h => h.id))
    (verificationTime : Nat)
    (hasUnresolvedPostConflict : Bool) :
    let closure := buildPostExecutionVerificationClosure basePacket renderZone2 baseWalSnapshot
      forkName envelopeDigest sealOf queryVerify mutsVerify nodes fuel claimsExhaustive costOf
      pairCountOf drillDownIds branches hypotheses redemption verificationTime
      hasUnresolvedPostConflict
    closure.status = PostExecutionVerificationStatus.regressionReopenRequired ∧
    PostExecutionReopenReason.winningHypothesisContradicted ∈ closure.reopenReasons := by
  intro closure
  let postSurvivingIds :=
    (hypotheses.filter (fun h =>
      hypothesisStatusOf (isLineageInvalidB fuel (projectEvidenceNodes sealOf queryVerify mutsVerify nodes))
        (fun e => isStrongLiveB fuel (projectEvidenceNodes sealOf queryVerify mutsVerify nodes) e) h ==
      .surviving)).map (fun h => h.id)
  have hMem : PostExecutionReopenReason.winningHypothesisContradicted ∈
      detectPostExecutionReopenReasons redemption verificationTime postSurvivingIds hasUnresolvedPostConflict := by
    simp [detectPostExecutionReopenReasons, hEntry, postSurvivingIds, hContradicted]
  dsimp only [closure, buildPostExecutionVerificationClosure]
  change (match redemption.redeemedEntry,
            detectPostExecutionReopenReasons redemption verificationTime postSurvivingIds hasUnresolvedPostConflict with
          | none, _ => PostExecutionVerificationStatus.awaitingRedemption
          | some _, [] => PostExecutionVerificationStatus.verifiedStable
          | some _, _ :: _ => PostExecutionVerificationStatus.regressionReopenRequired) =
        PostExecutionVerificationStatus.regressionReopenRequired ∧
      PostExecutionReopenReason.winningHypothesisContradicted ∈
        detectPostExecutionReopenReasons redemption verificationTime postSurvivingIds hasUnresolvedPostConflict
  rw [hEntry]
  cases hReasons : detectPostExecutionReopenReasons redemption verificationTime postSurvivingIds hasUnresolvedPostConflict with
  | nil =>
      rw [hReasons] at hMem
      cases hMem
  | cons _ _ =>
      exact ⟨rfl, by rw [← hReasons]; exact hMem⟩

theorem post_execution_verification_reopens_on_resurrected_competitor
    {RId AId BId HId EId QId Obs SId MId DId : Type}
    [DecidableEq BId] [DecidableEq EId] [DecidableEq HId] [DecidableEq Obs] [DecidableEq SId]
    (basePacket : TwoZoneTurnPacket)
    (renderZone2 : List (Zone2HypothesisCard HId EId QId) →
      List (ReadDiscriminatorCandidate BId) → String)
    (baseWalSnapshot : WorkspaceTemporalSnapshot)
    (forkName : String)
    (envelopeDigest : DId)
    (sealOf : EId → EvidenceSeal EId SId)
    (queryVerify : BitemporalCoord)
    (mutsVerify : List (JournalMutation SId MId))
    (nodes : List (EvidenceNode EId))
    (fuel : Nat)
    (claimsExhaustive : Bool)
    (costOf pairCountOf : BId → Nat)
    (drillDownIds : List HId)
    (branches : List (BoundedBranchProposal BId HId EId Obs))
    (hypotheses : List (CompetingHypothesis HId EId QId))
    (redemption : TicketRedemptionResult RId AId HId BId DId)
    (entry : RedemptionLedgerEntry RId AId HId BId DId)
    (hEntry : redemption.redeemedEntry = some entry)
    (hNotUniqueWin :
      (hypotheses.filter (fun h =>
        hypothesisStatusOf (isLineageInvalidB fuel (projectEvidenceNodes sealOf queryVerify mutsVerify nodes))
          (fun e => isStrongLiveB fuel (projectEvidenceNodes sealOf queryVerify mutsVerify nodes) e) h ==
        .surviving)).map (fun h => h.id) ≠ [entry.winningHypothesisId])
    (verificationTime : Nat)
    (hasUnresolvedPostConflict : Bool) :
    let closure := buildPostExecutionVerificationClosure basePacket renderZone2 baseWalSnapshot
      forkName envelopeDigest sealOf queryVerify mutsVerify nodes fuel claimsExhaustive costOf
      pairCountOf drillDownIds branches hypotheses redemption verificationTime
      hasUnresolvedPostConflict
    closure.status = PostExecutionVerificationStatus.regressionReopenRequired ∧
    PostExecutionReopenReason.competingHypothesisResurrected ∈ closure.reopenReasons := by
  intro closure
  let postSurvivingIds :=
    (hypotheses.filter (fun h =>
      hypothesisStatusOf (isLineageInvalidB fuel (projectEvidenceNodes sealOf queryVerify mutsVerify nodes))
        (fun e => isStrongLiveB fuel (projectEvidenceNodes sealOf queryVerify mutsVerify nodes) e) h ==
      .surviving)).map (fun h => h.id)
  have hNe : (postSurvivingIds != [entry.winningHypothesisId]) = true := by
    simp [bne_iff_ne, postSurvivingIds, hNotUniqueWin]
  have hMem : PostExecutionReopenReason.competingHypothesisResurrected ∈
      detectPostExecutionReopenReasons redemption verificationTime postSurvivingIds hasUnresolvedPostConflict := by
    simp [detectPostExecutionReopenReasons, hEntry, hNe]
  dsimp only [closure, buildPostExecutionVerificationClosure]
  change (match redemption.redeemedEntry,
            detectPostExecutionReopenReasons redemption verificationTime postSurvivingIds hasUnresolvedPostConflict with
          | none, _ => PostExecutionVerificationStatus.awaitingRedemption
          | some _, [] => PostExecutionVerificationStatus.verifiedStable
          | some _, _ :: _ => PostExecutionVerificationStatus.regressionReopenRequired) =
        PostExecutionVerificationStatus.regressionReopenRequired ∧
      PostExecutionReopenReason.competingHypothesisResurrected ∈
        detectPostExecutionReopenReasons redemption verificationTime postSurvivingIds hasUnresolvedPostConflict
  rw [hEntry]
  cases hReasons : detectPostExecutionReopenReasons redemption verificationTime postSurvivingIds hasUnresolvedPostConflict with
  | nil =>
      rw [hReasons] at hMem
      cases hMem
  | cons _ _ =>
      exact ⟨rfl, by rw [← hReasons]; exact hMem⟩

theorem post_execution_verification_always_non_authoritative
    {RId AId BId HId EId QId Obs SId MId DId : Type}
    [DecidableEq BId] [DecidableEq EId] [DecidableEq HId] [DecidableEq Obs] [DecidableEq SId]
    (basePacket : TwoZoneTurnPacket)
    (renderZone2 : List (Zone2HypothesisCard HId EId QId) →
      List (ReadDiscriminatorCandidate BId) → String)
    (baseWalSnapshot : WorkspaceTemporalSnapshot)
    (forkName : String)
    (envelopeDigest : DId)
    (sealOf : EId → EvidenceSeal EId SId)
    (queryVerify : BitemporalCoord)
    (mutsVerify : List (JournalMutation SId MId))
    (nodes : List (EvidenceNode EId))
    (fuel : Nat)
    (claimsExhaustive : Bool)
    (costOf pairCountOf : BId → Nat)
    (drillDownIds : List HId)
    (branches : List (BoundedBranchProposal BId HId EId Obs))
    (hypotheses : List (CompetingHypothesis HId EId QId))
    (redemption : TicketRedemptionResult RId AId HId BId DId)
    (verificationTime : Nat)
    (hasUnresolvedPostConflict : Bool) :
    let closure := buildPostExecutionVerificationClosure basePacket renderZone2 baseWalSnapshot
      forkName envelopeDigest sealOf queryVerify mutsVerify nodes fuel claimsExhaustive costOf
      pairCountOf drillDownIds branches hypotheses redemption verificationTime
      hasUnresolvedPostConflict
    NonAuthoritative closure.authority ∧
    closure.actionAuthorized = false ∧
    closure.followUpAutoAuthorized = false ∧
    closure.retroactiveHypothesisAuthenticated = false ∧
    closure.runtimeExecuted = false ∧
    closure.walMutated = false ∧
    closure.baseWalSnapshot = baseWalSnapshot ∧
    closure.scope = ReplayScope.hypothetical forkName := by
  intro closure
  exact ⟨zeroAuthorityReceipt_nonAuthoritative, rfl, rfl, rfl, rfl, rfl, rfl, rfl⟩

/-! ## Part 5: Master Soundness Theorem -/

/-- Master Slice 85 Soundness Theorem:
    Unifies append-only one-shot replay-proof handoff ticket redemption and
    post-execution non-collapsing bitemporal verification closure with
    unconditional Zone-1 KV-prefix zero-drift, heuristic invariance, and zero
    inference-layer follow-up execution authority. -/
theorem handoff_ticket_redemption_and_post_execution_verification_soundness
    {RId AId BId HId EId QId Obs SId MId DId : Type}
    [DecidableEq AId] [DecidableEq BId] [DecidableEq EId] [DecidableEq HId]
    [DecidableEq Obs] [DecidableEq SId] [DecidableEq DId]
    (basePacket : TwoZoneTurnPacket)
    (renderZone2 : List (Zone2HypothesisCard HId EId QId) →
      List (ReadDiscriminatorCandidate BId) → String)
    (baseWalSnapshot : WorkspaceTemporalSnapshot)
    (forkName : String)
    (envelopeDigest : DId)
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
    (ledger : List (RedemptionLedgerEntry RId AId HId BId DId))
    (verdict : ExternalHandoffVerdict AId HId BId DId)
    (sealedClockDomain approvalTime verificationTime : Nat)
    (receipt : ExternalExecutionReceipt RId AId HId BId DId)
    (hasUnresolvedPostConflict : Bool) :
    let pktBefore := buildTwoZoneHypothesisTurnPacket basePacket renderZone2 sealOf queryBefore
      mutsBefore nodes fuel claimsExhaustive costOf pairCountOf drillDownIdsBefore branches hypotheses
    let redemption := redeemHandoffTicket ledger verdict sealedClockDomain approvalTime receipt
    let closure := buildPostExecutionVerificationClosure basePacket renderZone2 baseWalSnapshot
      forkName envelopeDigest sealOf queryVerify mutsVerify nodes fuel claimsExhaustive costOf
      pairCountOf drillDownIdsVerify branches hypotheses redemption verificationTime
      hasUnresolvedPostConflict
    (∀ e ∈ ledger, e ∈ redemption.ledgerAfter) ∧
    ledger.length ≤ redemption.ledgerAfter.length ∧
    NonAuthoritative redemption.inferenceAuthority ∧
    redemption.followUpActionAuthorized = false ∧
    redemption.retroactiveHypothesisAuthenticated = false ∧
    redemption.runtimeExecuted = false ∧
    closure.postVerificationPacket.hypothesisCards.length = hypotheses.length ∧
    closure.postVerificationPacket.favoredPathCollapsed = false ∧
    closure.competingHypothesisCount = hypotheses.length ∧
    pktBefore.zone1PrefixText = closure.postVerificationPacket.zone1PrefixText ∧
    buildPostExecutionVerificationClosure basePacket renderZone2 baseWalSnapshot forkName
      envelopeDigest sealOf queryVerify mutsVerify nodes fuel claimsExhaustive costOf pairCountOf
      drillDownIdsVerify branches (hypotheses.map (perturbHeuristics newMissing newFit))
      redemption verificationTime hasUnresolvedPostConflict = closure ∧
    NonAuthoritative closure.authority ∧
    closure.actionAuthorized = false ∧
    closure.followUpAutoAuthorized = false ∧
    closure.retroactiveHypothesisAuthenticated = false ∧
    closure.runtimeExecuted = false ∧
    closure.walMutated = false ∧
    closure.baseWalSnapshot = baseWalSnapshot ∧
    closure.scope = ReplayScope.hypothetical forkName := by
  intro pktBefore redemption closure
  have hMono := redemption_ledger_append_only_monotonic ledger verdict sealedClockDomain approvalTime receipt
  have hRedNonAuth := redemption_always_non_authoritative ledger verdict sealedClockDomain approvalTime receipt
  have hPres := post_execution_verification_preserves_all_competing_hypotheses basePacket renderZone2
    baseWalSnapshot forkName envelopeDigest sealOf queryVerify mutsVerify nodes fuel claimsExhaustive
    costOf pairCountOf drillDownIdsVerify branches hypotheses redemption verificationTime
    hasUnresolvedPostConflict
  have hZ1 := post_execution_verification_zone1_zero_drift basePacket renderZone2 baseWalSnapshot
    forkName envelopeDigest sealOf queryBefore queryVerify mutsBefore mutsVerify nodes fuel
    claimsExhaustive costOf pairCountOf drillDownIdsBefore drillDownIdsVerify branches hypotheses
    redemption verificationTime hasUnresolvedPostConflict
  have hHeur := post_execution_verification_heuristic_invariance basePacket renderZone2 baseWalSnapshot
    forkName envelopeDigest sealOf queryVerify mutsVerify nodes fuel claimsExhaustive costOf
    pairCountOf drillDownIdsVerify newMissing newFit branches hypotheses redemption verificationTime
    hasUnresolvedPostConflict
  have hClosNonAuth := post_execution_verification_always_non_authoritative basePacket renderZone2
    baseWalSnapshot forkName envelopeDigest sealOf queryVerify mutsVerify nodes fuel claimsExhaustive
    costOf pairCountOf drillDownIdsVerify branches hypotheses redemption verificationTime
    hasUnresolvedPostConflict
  exact ⟨hMono.1, hMono.2, hRedNonAuth.1, hRedNonAuth.2.1, hRedNonAuth.2.2.1, hRedNonAuth.2.2.2,
         hPres.1, hPres.2.1, hPres.2.2, hZ1, hHeur,
         hClosNonAuth.1, hClosNonAuth.2.1, hClosNonAuth.2.2.1, hClosNonAuth.2.2.2.1,
         hClosNonAuth.2.2.2.2.1, hClosNonAuth.2.2.2.2.2.1, hClosNonAuth.2.2.2.2.2.2.1,
         hClosNonAuth.2.2.2.2.2.2.2⟩

end HandoffTicketRedemptionAndPostExecutionVerification
