;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Pure POO Idempotent One-Shot External Handoff Ticket Redemption &
;;; Post-Execution Non-Collapsing Bitemporal Verification Closure
;;; (`modules/evidence-assessment/hypothesis-handoff-redemption.ss`,
;;;  Lean 4 Slice 85).
;;;
;;; Inherits incrementally from `hypothesis-governance-base.ss`
;;; (`NonAuthoritativeObject.`, `ReadOnlyGovernanceArtifact.`,
;;; `HypotheticalReadOnlyResult.`) so every redemption artifact and
;;; post-execution verification closure carries inherited `non-authoritative?`,
;;; `json-alist`, `object->json-table`, and `.refine` without duplication.

(import (only-in :clan/poo/object .o .ref)
        (only-in :std/list/list every filter find foldl)
        (only-in :tao3k/agentic-ai-lab/modules/temporal-causality/time/bitemporal-cone
                 agentic-ai-lab-bitemporal-mutation?)
        "hypothesis-governance-base.ss"
        "hypothesis-branch-matrix.ss"
        "hypothesis-journal-projection.ss"
        "hypothesis-observation-reseal.ss"
        "hypothesis-handover-envelope.ss")

(export +external-execution-outcomes+
        +redemption-rejection-reasons+
        +ticket-redemption-statuses+
        +post-execution-verification-statuses+
        +post-execution-reopen-reasons+
        ExternalExecutionReceipt.
        ExternalExecutionReceiptType
        external-execution-receipt?
        make-external-execution-receipt
        RedemptionLedgerEntry.
        RedemptionLedgerEntryType
        redemption-ledger-entry?
        TicketRedemptionResult.
        TicketRedemptionResultType
        ticket-redemption-result?
        PostExecutionVerificationClosure.
        PostExecutionVerificationClosureType
        post-execution-verification-closure?
        redeem-handoff-ticket
        build-post-execution-verification-closure)

(def +external-execution-outcomes+ '(succeeded failed rolled-back aborted))
(def +redemption-rejection-reasons+
  '(verdict-not-handoff-ready ticket-digest-mismatch
    below-signed-attestation-floor cedar-not-permitted
    envelope-digest-mismatch winning-hypothesis-mismatch
    target-branch-mismatch attestation-id-mismatch
    clock-domain-mismatch non-monotone-execution-time
    duplicate-ticket-replay))
(def +ticket-redemption-statuses+ '(redeemed idempotent-replay rejected))
(def +post-execution-verification-statuses+
  '(verified-stable regression-reopen-required awaiting-redemption))
(def +post-execution-reopen-reasons+
  '(redemption-not-completed execution-not-succeeded
    non-monotone-verification-time winning-hypothesis-contradicted
    competing-hypothesis-resurrected unresolved-post-execution-conflict))

;;; ---------------------------------------------------------------------------
;;; 1. Incrementally Inherited POO Prototypes & Composed Types
;;; ---------------------------------------------------------------------------

(def ExternalExecutionReceipt.
  (.o (:: self NonAuthoritativeObject.)
      kind: 'agentic-ai-lab.evidence-assessment.external-execution-receipt.v1
      receipt-id: ""
      receipt-digest: ""
      ticket-digest: ""
      envelope-digest: ""
      winning-hypothesis-id: ""
      target-branch-id: ""
      attestation-id: ""
      executor-id: ""
      executor-role: 'signed-attestation
      cedar-decision: 'absent
      cedar-policy-digest: ""
      clock-domain: +default-hypothesis-bitemporal-clock-domain+
      execution-time: 0
      outcome: 'aborted
      signature-ref: ""
      summary: ""
      (json-alist (sup)
        (append
         (list (cons "kind" (symbol->string (.ref self 'kind)))
               (cons "receipt_id" (.ref self 'receipt-id))
               (cons "receipt_digest" (.ref self 'receipt-digest))
               (cons "ticket_digest" (.ref self 'ticket-digest))
               (cons "envelope_digest" (.ref self 'envelope-digest))
               (cons "winning_hypothesis_id" (.ref self 'winning-hypothesis-id))
               (cons "target_branch_id" (.ref self 'target-branch-id))
               (cons "attestation_id" (.ref self 'attestation-id))
               (cons "executor_id" (.ref self 'executor-id))
               (cons "executor_role" (symbol->string (.ref self 'executor-role)))
               (cons "cedar_decision" (symbol->string (.ref self 'cedar-decision)))
               (cons "cedar_policy_digest" (.ref self 'cedar-policy-digest))
               (cons "clock_domain" (.ref self 'clock-domain))
               (cons "execution_time" (.ref self 'execution-time))
               (cons "outcome" (symbol->string (.ref self 'outcome)))
               (cons "signature_ref" (.ref self 'signature-ref))
               (cons "summary" (.ref self 'summary)))
         (sup)))))

(def ExternalExecutionReceiptType
  (make-governance-type
   'agentic-ai-lab.evidence-assessment.external-execution-receipt.v1
   '(receipt-id receipt-digest ticket-digest envelope-digest winning-hypothesis-id
     target-branch-id attestation-id executor-id executor-role cedar-decision
     cedar-policy-digest clock-domain execution-time outcome signature-ref summary)
   (lambda (v)
     (and (every (lambda (s) (non-empty-text? (.ref v s)))
                 '(receipt-id receipt-digest ticket-digest envelope-digest
                   winning-hypothesis-id target-branch-id attestation-id
                   executor-id clock-domain))
          (if (memq (.ref v 'executor-role) +observation-proposer-roles+) #t #f)
          (if (memq (.ref v 'cedar-decision) +cedar-policy-decisions+) #t #f)
          (if (memq (.ref v 'outcome) +external-execution-outcomes+) #t #f)
          (exact-integer? (.ref v 'execution-time))
          (>= (.ref v 'execution-time) 0)
          (every (lambda (s) (string? (.ref v s)))
                 '(cedar-policy-digest signature-ref summary))))))

(def (external-execution-receipt? v) => :boolean
  (if ((.ref ExternalExecutionReceiptType '.element?) v) #t #f))

(def (compute-receipt-digest
      receipt-id ticket-digest envelope-digest winning-hypothesis-id
      target-branch-id attestation-id executor-id executor-role
      cedar-decision cedar-policy-digest clock-domain execution-time
      outcome signature-ref summary) => :string
  (canonical-sha256-digest
   (list 'external-execution-receipt-v1
         receipt-id ticket-digest envelope-digest winning-hypothesis-id
         target-branch-id attestation-id executor-id executor-role
         cedar-decision cedar-policy-digest clock-domain execution-time
         outcome signature-ref summary)))

(def (make-external-execution-receipt
      (receipt-id : :string)
      (ticket-digest : :string)
      (envelope-digest : :string)
      (winning-hypothesis-id : :string)
      (target-branch-id : :string)
      (attestation-id : :string)
      (executor-id : :string)
      executor-role: (executor-role 'signed-attestation)
      cedar-decision: (cedar-decision 'absent)
      cedar-policy-digest: (cedar-policy-digest "")
      clock-domain: (clock-domain +default-hypothesis-bitemporal-clock-domain+)
      execution-time: (execution-time 0)
      outcome: (outcome 'succeeded)
      signature-ref: (signature-ref "")
      summary: (summary "")
      receipt-digest: (receipt-digest #f))
  (let* ((digest
          (if (and (string? receipt-digest) (non-empty-text? receipt-digest))
            receipt-digest
            (compute-receipt-digest
             receipt-id ticket-digest envelope-digest winning-hypothesis-id
             target-branch-id attestation-id executor-id executor-role
             cedar-decision cedar-policy-digest clock-domain execution-time
             outcome signature-ref summary)))
         (rec (.o (:: @ ExternalExecutionReceipt.)
                  (receipt-id := receipt-id)
                  (receipt-digest := digest)
                  (ticket-digest := ticket-digest)
                  (envelope-digest := envelope-digest)
                  (winning-hypothesis-id := winning-hypothesis-id)
                  (target-branch-id := target-branch-id)
                  (attestation-id := attestation-id)
                  (executor-id := executor-id)
                  (executor-role := executor-role)
                  (cedar-decision := cedar-decision)
                  (cedar-policy-digest := cedar-policy-digest)
                  (clock-domain := clock-domain)
                  (execution-time := execution-time)
                  (outcome := outcome)
                  (signature-ref := signature-ref)
                  (summary := summary))))
    (unless (external-execution-receipt? rec)
      (error "make-external-execution-receipt: invalid execution receipt"
             receipt-id executor-role cedar-decision outcome))
    rec))

(def RedemptionLedgerEntry.
  (.o (:: self NonAuthoritativeObject.)
      kind: 'agentic-ai-lab.evidence-assessment.redemption-ledger-entry.v1
      ticket-digest: ""
      envelope-digest: ""
      winning-hypothesis-id: ""
      target-branch-id: ""
      attestation-id: ""
      receipt-id: ""
      receipt-digest: ""
      executor-id: ""
      clock-domain: +default-hypothesis-bitemporal-clock-domain+
      execution-time: 0
      outcome: 'aborted
      summary: ""
      (json-alist (sup)
        (append
         (list (cons "kind" (symbol->string (.ref self 'kind)))
               (cons "ticket_digest" (.ref self 'ticket-digest))
               (cons "envelope_digest" (.ref self 'envelope-digest))
               (cons "winning_hypothesis_id" (.ref self 'winning-hypothesis-id))
               (cons "target_branch_id" (.ref self 'target-branch-id))
               (cons "attestation_id" (.ref self 'attestation-id))
               (cons "receipt_id" (.ref self 'receipt-id))
               (cons "receipt_digest" (.ref self 'receipt-digest))
               (cons "executor_id" (.ref self 'executor-id))
               (cons "clock_domain" (.ref self 'clock-domain))
               (cons "execution_time" (.ref self 'execution-time))
               (cons "outcome" (symbol->string (.ref self 'outcome)))
               (cons "summary" (.ref self 'summary)))
         (sup)))))

(def RedemptionLedgerEntryType
  (make-governance-type
   'agentic-ai-lab.evidence-assessment.redemption-ledger-entry.v1
   '(ticket-digest envelope-digest winning-hypothesis-id target-branch-id
     attestation-id receipt-id receipt-digest executor-id clock-domain
     execution-time outcome summary)
   (lambda (v)
     (and (every (lambda (s) (non-empty-text? (.ref v s)))
                 '(ticket-digest envelope-digest winning-hypothesis-id
                   target-branch-id attestation-id receipt-id receipt-digest
                   executor-id clock-domain))
          (exact-integer? (.ref v 'execution-time))
          (>= (.ref v 'execution-time) 0)
          (if (memq (.ref v 'outcome) +external-execution-outcomes+) #t #f)
          (string? (.ref v 'summary))))))

(def (redemption-ledger-entry? v) => :boolean
  (if ((.ref RedemptionLedgerEntryType '.element?) v) #t #f))

(def TicketRedemptionResult.
  (.o (:: self ReadOnlyGovernanceArtifact.)
      kind: 'agentic-ai-lab.evidence-assessment.ticket-redemption-result.v1
      status: 'rejected
      rejection-reasons: '()
      changed?: #f
      ledger-before-count: 0
      ledger-after-count: 0
      ledger-after: '()
      redeemed-entry: #f
      follow-up-action-authorized?: #f
      retroactive-hypothesis-authenticated?: #f
      result-digest: ""
      (non-authoritative? (sup)
        (and (sup)
             (not (.ref self 'follow-up-action-authorized?))
             (not (.ref self 'retroactive-hypothesis-authenticated?))))
      (json-alist (sup)
        (append
         (list (cons "kind" (symbol->string (.ref self 'kind)))
               (cons "status" (symbol->string (.ref self 'status)))
               (cons "rejection_reasons" (map symbol->string (.ref self 'rejection-reasons)))
               (cons "changed" (.ref self 'changed?))
               (cons "ledger_before_count" (.ref self 'ledger-before-count))
               (cons "ledger_after_count" (.ref self 'ledger-after-count))
               (cons "redeemed_entry"
                     (let ((entry (.ref self 'redeemed-entry)))
                       (if entry (object->json-table entry) (void))))
               (cons "follow_up_action_authorized"
                     (.ref self 'follow-up-action-authorized?))
               (cons "retroactive_hypothesis_authenticated"
                     (.ref self 'retroactive-hypothesis-authenticated?))
               (cons "result_digest" (.ref self 'result-digest)))
         (sup)))))

(def TicketRedemptionResultType
  (make-governance-type
   'agentic-ai-lab.evidence-assessment.ticket-redemption-result.v1
   '(status rejection-reasons changed? ledger-before-count ledger-after-count
     ledger-after redeemed-entry follow-up-action-authorized?
     retroactive-hypothesis-authenticated? result-digest)
   (lambda (v)
     (and (if (memq (.ref v 'status) +ticket-redemption-statuses+) #t #f)
          (list? (.ref v 'rejection-reasons))
          (every (lambda (r) (if (memq r +redemption-rejection-reasons+) #t #f))
                 (.ref v 'rejection-reasons))
          (boolean? (.ref v 'changed?))
          (exact-integer? (.ref v 'ledger-before-count))
          (exact-integer? (.ref v 'ledger-after-count))
          (<= (.ref v 'ledger-before-count) (.ref v 'ledger-after-count))
          (list? (.ref v 'ledger-after))
          (every redemption-ledger-entry? (.ref v 'ledger-after))
          (let ((e (.ref v 'redeemed-entry)))
            (or (eq? e #f) (redemption-ledger-entry? e)))
          (non-empty-text? (.ref v 'result-digest))))))

(def (ticket-redemption-result? v) => :boolean
  (if ((.ref TicketRedemptionResultType '.element?) v) #t #f))

(def PostExecutionVerificationClosure.
  (.o (:: self HypotheticalReadOnlyResult.)
      kind: 'agentic-ai-lab.evidence-assessment.post-execution-verification-closure.v1
      status: 'awaiting-redemption
      reopen-reasons: '()
      bound-envelope-digest: ""
      bound-ticket-digest: ""
      bound-winning-hypothesis-id: ""
      bound-target-branch-id: ""
      bound-receipt-id: ""
      bound-execution-outcome: ""
      post-surviving-hypothesis-ids: '()
      competing-hypothesis-count: 0
      competing-hypothesis-summaries: '()
      open-question-count: 0
      post-verification-zone1-digest: ""
      verification-time: 0
      clock-domain: +default-hypothesis-bitemporal-clock-domain+
      closure-digest: ""
      follow-up-auto-authorized?: #f
      retroactive-hypothesis-authenticated?: #f
      (non-authoritative? (sup)
        (and (sup)
             (not (.ref self 'follow-up-auto-authorized?))
             (not (.ref self 'retroactive-hypothesis-authenticated?))))
      (json-alist (sup)
        (append
         (list (cons "kind" (symbol->string (.ref self 'kind)))
               (cons "status" (symbol->string (.ref self 'status)))
               (cons "reopen_reasons" (map symbol->string (.ref self 'reopen-reasons)))
               (cons "bound_envelope_digest" (.ref self 'bound-envelope-digest))
               (cons "bound_ticket_digest" (.ref self 'bound-ticket-digest))
               (cons "bound_winning_hypothesis_id" (.ref self 'bound-winning-hypothesis-id))
               (cons "bound_target_branch_id" (.ref self 'bound-target-branch-id))
               (cons "bound_receipt_id" (.ref self 'bound-receipt-id))
               (cons "bound_execution_outcome" (.ref self 'bound-execution-outcome))
               (cons "post_surviving_hypothesis_ids"
                     (.ref self 'post-surviving-hypothesis-ids))
               (cons "competing_hypothesis_count"
                     (.ref self 'competing-hypothesis-count))
               (cons "competing_hypothesis_summaries"
                     (map object->json-table (.ref self 'competing-hypothesis-summaries)))
               (cons "open_question_count" (.ref self 'open-question-count))
               (cons "post_verification_zone1_digest"
                     (.ref self 'post-verification-zone1-digest))
               (cons "verification_time" (.ref self 'verification-time))
               (cons "clock_domain" (.ref self 'clock-domain))
               (cons "closure_digest" (.ref self 'closure-digest))
               (cons "follow_up_auto_authorized" (.ref self 'follow-up-auto-authorized?))
               (cons "retroactive_hypothesis_authenticated"
                     (.ref self 'retroactive-hypothesis-authenticated?)))
         (sup)))))

(def PostExecutionVerificationClosureType
  (make-governance-type
   'agentic-ai-lab.evidence-assessment.post-execution-verification-closure.v1
   '(status reopen-reasons bound-envelope-digest bound-ticket-digest
     bound-winning-hypothesis-id bound-target-branch-id bound-receipt-id
     bound-execution-outcome post-surviving-hypothesis-ids
     competing-hypothesis-count competing-hypothesis-summaries open-question-count
     post-verification-zone1-digest verification-time clock-domain closure-digest
     follow-up-auto-authorized? retroactive-hypothesis-authenticated?)
   (lambda (v)
     (and (if (memq (.ref v 'status) +post-execution-verification-statuses+) #t #f)
          (list? (.ref v 'reopen-reasons))
          (every (lambda (r) (if (memq r +post-execution-reopen-reasons+) #t #f))
                 (.ref v 'reopen-reasons))
          (non-empty-text? (.ref v 'bound-envelope-digest))
          (every (lambda (s) (string? (.ref v s)))
                 '(bound-ticket-digest bound-winning-hypothesis-id
                   bound-target-branch-id bound-receipt-id bound-execution-outcome
                   post-verification-zone1-digest))
          (list? (.ref v 'post-surviving-hypothesis-ids))
          (every non-empty-text? (.ref v 'post-surviving-hypothesis-ids))
          (exact-integer? (.ref v 'competing-hypothesis-count))
          (list? (.ref v 'competing-hypothesis-summaries))
          (every competing-hypothesis-handover-summary?
                 (.ref v 'competing-hypothesis-summaries))
          (= (length (.ref v 'competing-hypothesis-summaries))
             (.ref v 'competing-hypothesis-count))
          (exact-integer? (.ref v 'open-question-count))
          (exact-integer? (.ref v 'verification-time))
          (>= (.ref v 'verification-time) 0)
          (non-empty-text? (.ref v 'clock-domain))
          (non-empty-text? (.ref v 'closure-digest))))))

(def (post-execution-verification-closure? v) => :boolean
  (if ((.ref PostExecutionVerificationClosureType '.element?) v) #t #f))

;;; ---------------------------------------------------------------------------
;;; 2. Pure One-Shot Idempotent Handoff Ticket Redemption (Slice 85 Part 1)
;;; ---------------------------------------------------------------------------

(def (detect-redemption-structural-rejections
      verdict sealed-clock-domain approval-time receipt) => :list
  (append
   (if (not (eq? (.ref verdict 'status) 'handoff-ready))
     '(verdict-not-handoff-ready) '())
   (if (not (string=? (.ref receipt 'ticket-digest) (.ref verdict 'verdict-digest)))
     '(ticket-digest-mismatch) '())
   (if (< (observation-proposer-rank (.ref receipt 'executor-role)) 3)
     '(below-signed-attestation-floor) '())
   (if (not (eq? (.ref receipt 'cedar-decision) 'permit))
     '(cedar-not-permitted) '())
   (if (not (string=? (.ref verdict 'bound-envelope-digest)
                      (.ref receipt 'envelope-digest)))
     '(envelope-digest-mismatch) '())
   (if (not (string=? (.ref verdict 'bound-winning-hypothesis-id)
                      (.ref receipt 'winning-hypothesis-id)))
     '(winning-hypothesis-mismatch) '())
   (if (not (string=? (.ref verdict 'bound-target-branch-id)
                      (.ref receipt 'target-branch-id)))
     '(target-branch-mismatch) '())
   (if (not (string=? (.ref verdict 'bound-attestation-id)
                      (.ref receipt 'attestation-id)))
     '(attestation-id-mismatch) '())
   (if (not (string=? (.ref receipt 'clock-domain) sealed-clock-domain))
     '(clock-domain-mismatch) '())
   (if (< (.ref receipt 'execution-time) approval-time)
     '(non-monotone-execution-time) '())))

(def (receipt->ledger-entry receipt)
  (.o (:: @ RedemptionLedgerEntry.)
      (ticket-digest := (.ref receipt 'ticket-digest))
      (envelope-digest := (.ref receipt 'envelope-digest))
      (winning-hypothesis-id := (.ref receipt 'winning-hypothesis-id))
      (target-branch-id := (.ref receipt 'target-branch-id))
      (attestation-id := (.ref receipt 'attestation-id))
      (receipt-id := (.ref receipt 'receipt-id))
      (receipt-digest := (.ref receipt 'receipt-digest))
      (executor-id := (.ref receipt 'executor-id))
      (clock-domain := (.ref receipt 'clock-domain))
      (execution-time := (.ref receipt 'execution-time))
      (outcome := (.ref receipt 'outcome))
      (summary := (.ref receipt 'summary))))

(def (make-redemption-result status reasons changed? before-count ledger-after entry)
  (let ((digest (canonical-sha256-digest
                 (list 'ticket-redemption-result-v1
                       status reasons changed? before-count (length ledger-after)
                       (and entry (.ref entry 'ticket-digest))
                       (and entry (.ref entry 'receipt-digest))))))
    (.o (:: @ TicketRedemptionResult.)
        (status := status)
        (rejection-reasons := reasons)
        (changed? := changed?)
        (ledger-before-count := before-count)
        (ledger-after-count := (length ledger-after))
        (ledger-after := ledger-after)
        (redeemed-entry := entry)
        (result-digest := digest))))

(def (redeem-handoff-ticket
      (ledger : :list)
      verdict
      receipt
      sealed-clock-domain: (sealed-clock-domain #f)
      approval-time: (approval-time 0))
  (unless (every redemption-ledger-entry? ledger)
    (error "redeem-handoff-ticket: ledger must contain valid RedemptionLedgerEntry objects"))
  (unless (external-handoff-verdict? verdict)
    (error "redeem-handoff-ticket: verdict must be an ExternalHandoffVerdict"))
  (unless (external-execution-receipt? receipt)
    (error "redeem-handoff-ticket: receipt must be an ExternalExecutionReceipt"))
  (unless (and (exact-integer? approval-time) (>= approval-time 0))
    (error "redeem-handoff-ticket: approval-time must be a non-negative integer" approval-time))
  (let* ((expected-clock
          (if (non-empty-text? sealed-clock-domain)
            sealed-clock-domain
            (if (non-empty-text? (.ref verdict 'bound-clock-domain))
              (.ref verdict 'bound-clock-domain)
              +default-hypothesis-bitemporal-clock-domain+)))
         (structural
          (detect-redemption-structural-rejections verdict expected-clock approval-time receipt))
         (existing
          (find (lambda (e) (string=? (.ref e 'ticket-digest) (.ref receipt 'ticket-digest)))
                ledger))
         (before-count (length ledger)))
    (cond
     (existing
      (if (string=? (.ref existing 'receipt-digest) (.ref receipt 'receipt-digest))
        (if (null? structural)
          (make-redemption-result 'idempotent-replay '() #f before-count ledger existing)
          (make-redemption-result 'rejected structural #f before-count ledger #f))
        (make-redemption-result 'rejected
                                (append structural '(duplicate-ticket-replay))
                                #f before-count ledger #f)))
     ((null? structural)
      (let* ((entry (receipt->ledger-entry receipt))
             (after (append ledger (list entry))))
        (make-redemption-result 'redeemed '() #t before-count after entry)))
     (else
      (make-redemption-result 'rejected structural #f before-count ledger #f)))))

;;; ---------------------------------------------------------------------------
;;; 3. Pure Post-Execution Non-Collapsing Bitemporal Verification Closure
;;;    (Slice 85 Part 2)
;;; ---------------------------------------------------------------------------

(def (detect-post-execution-reopen-reasons
      redeemed-entry verification-time post-surviving-ids has-unresolved-post-conflict?) => :list
  (if (not redeemed-entry)
    '(redemption-not-completed)
    (let ((win-id (.ref redeemed-entry 'winning-hypothesis-id)))
      (append
       (if (not (eq? (.ref redeemed-entry 'outcome) 'succeeded))
         '(execution-not-succeeded) '())
       (if (< verification-time (.ref redeemed-entry 'execution-time))
         '(non-monotone-verification-time) '())
       (if (not (member win-id post-surviving-ids))
         '(winning-hypothesis-contradicted) '())
       (if (not (equal? post-surviving-ids (list win-id)))
         '(competing-hypothesis-resurrected) '())
       (if has-unresolved-post-conflict?
         '(unresolved-post-execution-conflict) '())))))

(def (build-post-execution-summaries hyp-views) => :list
  (map (lambda (hv)
         (.o (:: @ CompetingHypothesisHandoverSummary.)
             (hypothesis-id := (.ref hv 'hypothesis-id))
             (claim := (.ref hv 'claim))
             (status := (.ref hv 'status))
             (supporting-evidence-ids := (sorted-unique-strings (.ref hv 'supporting-evidence-ids)))
             (contradicting-evidence-ids := (sorted-unique-strings (.ref hv 'contradicting-evidence-ids)))
             (strong-contradiction-witnesses :=
              (sorted-unique-strings (.ref hv 'strong-contradiction-witnesses)))
             (stale-lineage-refs := (sorted-unique-strings (.ref hv 'stale-lineage-refs)))
             (open-questions := (sorted-unique-strings (.ref hv 'open-questions)))))
       hyp-views))

(def (build-post-execution-verification-closure
      (envelope-digest : :string)
      (evidence-nodes : :list)
      (hypotheses : :list)
      (branches : :list)
      (journal-mutations-verify : :list)
      redemption-or-entry
      evidence-seals: (evidence-seals '())
      observations: (observations '())
      reseals: (reseals '())
      verification-time: (verification-time 0)
      clock-domain: (clock-domain +default-hypothesis-bitemporal-clock-domain+)
      zone1-digest: (zone1-digest "")
      has-unresolved-post-conflict?: (has-unresolved-post-conflict? #f)
      policy: (policy DefaultHypothesisBranchMatrixPolicy))
  (unless (non-empty-text? envelope-digest)
    (error "build-post-execution-verification-closure: envelope-digest must be non-empty"))
  (unless (and (list? evidence-nodes) (every evidence-lineage-node? evidence-nodes))
    (error "build-post-execution-verification-closure: invalid evidence-nodes"))
  (unless (and (list? evidence-seals) (every evidence-bitemporal-seal? evidence-seals))
    (error "build-post-execution-verification-closure: invalid evidence-seals"))
  (unless (every agentic-ai-lab-bitemporal-mutation? journal-mutations-verify)
    (error "build-post-execution-verification-closure: invalid bitemporal mutations"))
  (unless (and (exact-integer? verification-time) (>= verification-time 0))
    (error "build-post-execution-verification-closure: verification-time must be non-negative"))
  (unless (non-empty-text? clock-domain)
    (error "build-post-execution-verification-closure: clock-domain must be non-empty"))
  (let* ((entry
          (cond
           ((not redemption-or-entry) #f)
           ((redemption-ledger-entry? redemption-or-entry) redemption-or-entry)
           ((ticket-redemption-result? redemption-or-entry)
            (.ref redemption-or-entry 'redeemed-entry))
           (else
            (error "build-post-execution-verification-closure: expected TicketRedemptionResult, RedemptionLedgerEntry, or #f"))))
         (ingested
          (evaluate-observed-resealed-hypothesis-closure
           evidence-nodes journal-mutations-verify hypotheses branches
           observations: observations
           reseals: reseals
           query-valid-time: verification-time
           query-knowledge-time: verification-time
           evidence-seals: evidence-seals
           query-clock-domain: clock-domain
           policy: policy))
         (hyp-views (.ref (.ref (.ref ingested 'closure-result) 'matrix-result) 'hypotheses))
         (summaries (build-post-execution-summaries hyp-views))
         (post-surviving-ids
          (sorted-unique-strings
           (map (lambda (s) (.ref s 'hypothesis-id))
                (filter (lambda (s) (eq? (.ref s 'status) 'surviving)) summaries))))
         (open-q-count
          (foldl (lambda (h acc) (+ acc (length (.ref h 'open-questions)))) 0 hypotheses))
         (reasons
          (detect-post-execution-reopen-reasons
           entry verification-time post-surviving-ids (and has-unresolved-post-conflict? #t)))
         (status
          (cond
           ((not entry) 'awaiting-redemption)
           ((null? reasons) 'verified-stable)
           (else 'regression-reopen-required)))
         (bound-ticket (if entry (.ref entry 'ticket-digest) ""))
         (bound-win (if entry (.ref entry 'winning-hypothesis-id) ""))
         (bound-branch (if entry (.ref entry 'target-branch-id) ""))
         (bound-rec (if entry (.ref entry 'receipt-id) ""))
         (bound-out (if entry (symbol->string (.ref entry 'outcome)) ""))
         (digest
          (canonical-sha256-digest
           (list 'post-execution-verification-closure-v1
                 envelope-digest bound-ticket bound-win bound-branch bound-rec bound-out
                 status reasons post-surviving-ids (length summaries) open-q-count
                 zone1-digest verification-time clock-domain
                 (map (lambda (s)
                        (list (.ref s 'hypothesis-id) (.ref s 'status)
                              (.ref s 'strong-contradiction-witnesses)
                              (.ref s 'stale-lineage-refs) (.ref s 'open-questions)))
                      summaries)))))
    (.o (:: @ PostExecutionVerificationClosure.)
        (status := status)
        (reopen-reasons := reasons)
        (bound-envelope-digest := envelope-digest)
        (bound-ticket-digest := bound-ticket)
        (bound-winning-hypothesis-id := bound-win)
        (bound-target-branch-id := bound-branch)
        (bound-receipt-id := bound-rec)
        (bound-execution-outcome := bound-out)
        (post-surviving-hypothesis-ids := post-surviving-ids)
        (competing-hypothesis-count := (length summaries))
        (competing-hypothesis-summaries := summaries)
        (open-question-count := open-q-count)
        (post-verification-zone1-digest := zone1-digest)
        (verification-time := verification-time)
        (clock-domain := clock-domain)
        (closure-digest := digest))))
