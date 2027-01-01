;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Pure POO Signed-Attestation Handoff Ticket Revocation, TTL Expiry Fence,
;;; & Immutable Cross-Session Investigation Audit Archive Closure
;;; (`modules/evidence-assessment/hypothesis-audit-archive.ss`, Lean 4 Slice 86).
;;;
;;; Built natively on true Gerbil POO incremental prototype inheritance from
;;; `hypothesis-governance-base.ss` and `hypothesis-handoff-redemption.ss`
;;; (`NonAuthoritativeObject.`, `ReadOnlyGovernanceArtifact.`,
;;; `HypotheticalReadOnlyResult.`, `TicketRedemptionResult.`), carrying
;;; inherited `non-authoritative?`, `json-alist`, `object->json-table`, and
;;; `refine` with zero boilerplate duplication.

(import (only-in :clan/poo/object .o .ref)
        (only-in :std/list/list every find)
        "hypothesis-governance-base.ss"
        "hypothesis-branch-matrix.ss"
        "hypothesis-journal-projection.ss"
        "hypothesis-observation-reseal.ss"
        "hypothesis-handover-envelope.ss"
        "hypothesis-handoff-redemption.ss")

(export +revocation-rejection-reasons+
        +ticket-revocation-statuses+
        +fenced-redemption-rejection-reasons+
        +audit-archive-lifecycle-states+
        TicketRevocationRequest.
        TicketRevocationRequestType
        ticket-revocation-request?
        make-ticket-revocation-request
        TicketRevocationLedgerEntry.
        TicketRevocationLedgerEntryType
        ticket-revocation-ledger-entry?
        TicketRevocationResult.
        TicketRevocationResultType
        ticket-revocation-result?
        FencedTicketRedemptionResult.
        FencedTicketRedemptionResultType
        fenced-ticket-redemption-result?
        InvestigationAuditArchiveBundle.
        InvestigationAuditArchiveBundleType
        investigation-audit-archive-bundle?
        record-ticket-revocation
        redeem-handoff-ticket-fenced
        build-investigation-audit-archive-bundle)

(def +revocation-rejection-reasons+
  '(verdict-not-handoff-ready
    below-signed-attestation-floor
    envelope-digest-mismatch
    ticket-digest-mismatch
    clock-domain-mismatch
    non-monotone-revocation-time
    already-redeemed
    conflicting-duplicate-revocation))

(def +ticket-revocation-statuses+ '(revoked idempotent-replay rejected))

(def +fenced-redemption-rejection-reasons+
  (append '(ticket-revoked invalid-expiry-window ticket-expired)
          +redemption-rejection-reasons+))

(def +audit-archive-lifecycle-states+
  '(verified-closed reopened-for-regression revoked-before-redemption
    expired-unredeemed awaiting-redemption))

;;; ---------------------------------------------------------------------------
;;; 1. Incrementally Inherited POO Prototypes & Composed Types
;;; ---------------------------------------------------------------------------

(def TicketRevocationRequest.
  (.o (:: self NonAuthoritativeObject.)
      kind: 'agentic-ai-lab.evidence-assessment.ticket-revocation-request.v1
      revocation-id: ""
      revocation-digest: ""
      ticket-digest: ""
      envelope-digest: ""
      revoker-id: ""
      revoker-role: 'signed-attestation
      clock-domain: +default-hypothesis-bitemporal-clock-domain+
      revoked-at: 0
      reason-code: ""
      signature-ref: ""
      summary: ""
      (json-alist (sup)
        (append
         (list (cons "kind" (symbol->string (.ref self 'kind)))
               (cons "revocation_id" (.ref self 'revocation-id))
               (cons "revocation_digest" (.ref self 'revocation-digest))
               (cons "ticket_digest" (.ref self 'ticket-digest))
               (cons "envelope_digest" (.ref self 'envelope-digest))
               (cons "revoker_id" (.ref self 'revoker-id))
               (cons "revoker_role" (symbol->string (.ref self 'revoker-role)))
               (cons "clock_domain" (.ref self 'clock-domain))
               (cons "revoked_at" (.ref self 'revoked-at))
               (cons "reason_code" (.ref self 'reason-code))
               (cons "signature_ref" (.ref self 'signature-ref))
               (cons "summary" (.ref self 'summary)))
         (sup)))))

(def TicketRevocationRequestType
  (make-governance-type
   'agentic-ai-lab.evidence-assessment.ticket-revocation-request.v1
   '(revocation-id revocation-digest ticket-digest envelope-digest revoker-id
     revoker-role clock-domain revoked-at reason-code signature-ref summary)
   (lambda (v)
     (and (every (lambda (s) (non-empty-text? (.ref v s)))
                 '(revocation-id revocation-digest ticket-digest envelope-digest
                   revoker-id clock-domain reason-code))
          (if (memq (.ref v 'revoker-role) +observation-proposer-roles+) #t #f)
          (exact-integer? (.ref v 'revoked-at))
          (>= (.ref v 'revoked-at) 0)
          (every (lambda (s) (string? (.ref v s)))
                 '(signature-ref summary))))))

(def (ticket-revocation-request? v) => :boolean
  (if ((.ref TicketRevocationRequestType '.element?) v) #t #f))

(def (compute-revocation-digest
      revocation-id ticket-digest envelope-digest revoker-id revoker-role
      clock-domain revoked-at reason-code signature-ref summary) => :string
  (canonical-sha256-digest
   (list 'ticket-revocation-request-v1
         revocation-id ticket-digest envelope-digest revoker-id revoker-role
         clock-domain revoked-at reason-code signature-ref summary)))

(def (make-ticket-revocation-request
      (revocation-id : :string)
      (ticket-digest : :string)
      (envelope-digest : :string)
      (revoker-id : :string)
      revoker-role: (revoker-role 'signed-attestation)
      clock-domain: (clock-domain +default-hypothesis-bitemporal-clock-domain+)
      revoked-at: (revoked-at 0)
      reason-code: (reason-code "operator-revoked")
      signature-ref: (signature-ref "")
      summary: (summary "")
      revocation-digest: (revocation-digest #f))
  (let* ((digest
          (if (and (string? revocation-digest) (non-empty-text? revocation-digest))
            revocation-digest
            (compute-revocation-digest
             revocation-id ticket-digest envelope-digest revoker-id revoker-role
             clock-domain revoked-at reason-code signature-ref summary)))
         (req (.o (:: @ TicketRevocationRequest.)
                  (revocation-id := revocation-id)
                  (revocation-digest := digest)
                  (ticket-digest := ticket-digest)
                  (envelope-digest := envelope-digest)
                  (revoker-id := revoker-id)
                  (revoker-role := revoker-role)
                  (clock-domain := clock-domain)
                  (revoked-at := revoked-at)
                  (reason-code := reason-code)
                  (signature-ref := signature-ref)
                  (summary := summary))))
    (unless (ticket-revocation-request? req)
      (error "invalid ticket revocation request" revocation-id ticket-digest))
    req))

(def TicketRevocationLedgerEntry.
  (.o (:: self NonAuthoritativeObject.)
      kind: 'agentic-ai-lab.evidence-assessment.ticket-revocation-ledger-entry.v1
      revocation-id: ""
      revocation-digest: ""
      ticket-digest: ""
      envelope-digest: ""
      revoker-id: ""
      clock-domain: +default-hypothesis-bitemporal-clock-domain+
      revoked-at: 0
      reason-code: ""
      signature-ref: ""
      summary: ""
      (json-alist (sup)
        (append
         (list (cons "kind" (symbol->string (.ref self 'kind)))
               (cons "revocation_id" (.ref self 'revocation-id))
               (cons "revocation_digest" (.ref self 'revocation-digest))
               (cons "ticket_digest" (.ref self 'ticket-digest))
               (cons "envelope_digest" (.ref self 'envelope-digest))
               (cons "revoker_id" (.ref self 'revoker-id))
               (cons "clock_domain" (.ref self 'clock-domain))
               (cons "revoked_at" (.ref self 'revoked-at))
               (cons "reason_code" (.ref self 'reason-code))
               (cons "signature_ref" (.ref self 'signature-ref))
               (cons "summary" (.ref self 'summary)))
         (sup)))))

(def TicketRevocationLedgerEntryType
  (make-governance-type
   'agentic-ai-lab.evidence-assessment.ticket-revocation-ledger-entry.v1
   '(revocation-id revocation-digest ticket-digest envelope-digest revoker-id
     clock-domain revoked-at reason-code signature-ref summary)
   (lambda (v)
     (and (every (lambda (s) (non-empty-text? (.ref v s)))
                 '(revocation-id revocation-digest ticket-digest envelope-digest
                   revoker-id clock-domain reason-code))
          (exact-integer? (.ref v 'revoked-at))
          (>= (.ref v 'revoked-at) 0)
          (every (lambda (s) (string? (.ref v s)))
                 '(signature-ref summary))))))

(def (ticket-revocation-ledger-entry? v) => :boolean
  (if ((.ref TicketRevocationLedgerEntryType '.element?) v) #t #f))

(def TicketRevocationResult.
  (.o (:: self ReadOnlyGovernanceArtifact.)
      kind: 'agentic-ai-lab.evidence-assessment.ticket-revocation-result.v1
      status: 'rejected
      rejection-reasons: '()
      changed?: #f
      revocation-ledger-before: '()
      revocation-ledger-after: '()
      revocation-entry: #f
      redemption-ledger-count: 0
      follow-up-action-authorized?: #f
      prior-redemption-erased?: #f
      (non-authoritative? (sup)
        (and (sup)
             (not (.ref self 'follow-up-action-authorized?))
             (not (.ref self 'prior-redemption-erased?))))
      (json-alist (sup)
        (append
         (list (cons "kind" (symbol->string (.ref self 'kind)))
               (cons "status" (symbol->string (.ref self 'status)))
               (cons "rejection_reasons"
                     (map symbol->string (.ref self 'rejection-reasons)))
               (cons "changed" (.ref self 'changed?))
               (cons "revocation_ledger_before_count"
                     (length (.ref self 'revocation-ledger-before)))
               (cons "revocation_ledger_after_count"
                     (length (.ref self 'revocation-ledger-after)))
               (cons "revocation_entry"
                     (let ((entry (.ref self 'revocation-entry)))
                       (if entry (object->json-table entry) (void))))
               (cons "redemption_ledger_count" (.ref self 'redemption-ledger-count))
               (cons "follow_up_action_authorized"
                     (.ref self 'follow-up-action-authorized?))
               (cons "prior_redemption_erased"
                     (.ref self 'prior-redemption-erased?)))
         (sup)))))

(def TicketRevocationResultType
  (make-governance-type
   'agentic-ai-lab.evidence-assessment.ticket-revocation-result.v1
   '(status rejection-reasons changed? revocation-ledger-before
     revocation-ledger-after revocation-entry redemption-ledger-count
     follow-up-action-authorized? prior-redemption-erased?)
   (lambda (v)
     (and (if (memq (.ref v 'status) +ticket-revocation-statuses+) #t #f)
          (list? (.ref v 'rejection-reasons))
          (every (lambda (r) (if (memq r +revocation-rejection-reasons+) #t #f))
                 (.ref v 'rejection-reasons))
          (boolean? (.ref v 'changed?))
          (list? (.ref v 'revocation-ledger-before))
          (list? (.ref v 'revocation-ledger-after))
          (every ticket-revocation-ledger-entry? (.ref v 'revocation-ledger-before))
          (every ticket-revocation-ledger-entry? (.ref v 'revocation-ledger-after))
          (let ((entry (.ref v 'revocation-entry)))
            (or (not entry) (ticket-revocation-ledger-entry? entry)))
          (exact-integer? (.ref v 'redemption-ledger-count))
          (>= (.ref v 'redemption-ledger-count) 0)))))

(def (ticket-revocation-result? v) => :boolean
  (if ((.ref TicketRevocationResultType '.element?) v) #t #f))

;;; True incremental POO subclass of Slice 85 `TicketRedemptionResult.` adding
;;; TTL expiry window & revocation fence provenance with zero duplication.
(def FencedTicketRedemptionResult.
  (.o (:: self TicketRedemptionResult.)
      kind: 'agentic-ai-lab.evidence-assessment.fenced-ticket-redemption-result.v1
      approval-time: 0
      expires-at: 0
      revocation-checked?: #t
      expiry-checked?: #t
      (json-alist (sup)
        (append
         (sup)
         (list (cons "approval_time" (.ref self 'approval-time))
               (cons "expires_at" (.ref self 'expires-at))
               (cons "revocation_checked" (.ref self 'revocation-checked?))
               (cons "expiry_checked" (.ref self 'expiry-checked?)))))))

(def FencedTicketRedemptionResultType
  (make-governance-type
   'agentic-ai-lab.evidence-assessment.fenced-ticket-redemption-result.v1
   '(status rejection-reasons changed? ledger-before-count ledger-after-count
     ledger-after redeemed-entry result-digest
     follow-up-action-authorized? retroactive-hypothesis-authenticated?
     approval-time expires-at revocation-checked? expiry-checked?)
   (lambda (v)
     (and (if (memq (.ref v 'status) +ticket-redemption-statuses+) #t #f)
          (list? (.ref v 'rejection-reasons))
          (every (lambda (r) (if (memq r +fenced-redemption-rejection-reasons+) #t #f))
                 (.ref v 'rejection-reasons))
          (boolean? (.ref v 'changed?))
          (exact-integer? (.ref v 'ledger-before-count))
          (>= (.ref v 'ledger-before-count) 0)
          (exact-integer? (.ref v 'ledger-after-count))
          (>= (.ref v 'ledger-after-count) 0)
          (list? (.ref v 'ledger-after))
          (every redemption-ledger-entry? (.ref v 'ledger-after))
          (let ((entry (.ref v 'redeemed-entry)))
            (or (not entry) (redemption-ledger-entry? entry)))
          (non-empty-text? (.ref v 'result-digest))
          (exact-integer? (.ref v 'approval-time))
          (>= (.ref v 'approval-time) 0)
          (exact-integer? (.ref v 'expires-at))
          (>= (.ref v 'expires-at) 0)
          (boolean? (.ref v 'revocation-checked?))
          (boolean? (.ref v 'expiry-checked?))))))

(def (fenced-ticket-redemption-result? v) => :boolean
  (if ((.ref FencedTicketRedemptionResultType '.element?) v) #t #f))

(def InvestigationAuditArchiveBundle.
  (.o (:: self HypotheticalReadOnlyResult.)
      kind: 'agentic-ai-lab.evidence-assessment.investigation-audit-archive-bundle.v1
      archive-digest: ""
      envelope-digest: ""
      verdict-status: 'rejected
      ticket-digest: ""
      approval-time: 0
      expires-at: 0
      audit-time: 0
      lifecycle-state: 'awaiting-redemption
      redemption-status: 'rejected
      redemption-count: 0
      revocation-count: 0
      verification-status: 'awaiting-redemption
      reopen-reasons: '()
      competing-hypothesis-count: 0
      zone1-prefix-digest: ""
      post-verification-closure: #f
      follow-up-auto-authorized?: #f
      retroactive-hypothesis-authenticated?: #f
      (non-authoritative? (sup)
        (and (sup)
             (not (.ref self 'follow-up-auto-authorized?))
             (not (.ref self 'retroactive-hypothesis-authenticated?))))
      (json-alist (sup)
        (append
         (list (cons "kind" (symbol->string (.ref self 'kind)))
               (cons "archive_digest" (.ref self 'archive-digest))
               (cons "envelope_digest" (.ref self 'envelope-digest))
               (cons "verdict_status" (symbol->string (.ref self 'verdict-status)))
               (cons "ticket_digest" (.ref self 'ticket-digest))
               (cons "approval_time" (.ref self 'approval-time))
               (cons "expires_at" (.ref self 'expires-at))
               (cons "audit_time" (.ref self 'audit-time))
               (cons "lifecycle_state" (symbol->string (.ref self 'lifecycle-state)))
               (cons "redemption_status" (symbol->string (.ref self 'redemption-status)))
               (cons "redemption_count" (.ref self 'redemption-count))
               (cons "revocation_count" (.ref self 'revocation-count))
               (cons "verification_status"
                     (symbol->string (.ref self 'verification-status)))
               (cons "reopen_reasons"
                     (map symbol->string (.ref self 'reopen-reasons)))
               (cons "competing_hypothesis_count"
                     (.ref self 'competing-hypothesis-count))
               (cons "zone1_prefix_digest" (.ref self 'zone1-prefix-digest))
               (cons "post_verification_closure"
                     (let ((c (.ref self 'post-verification-closure)))
                       (if c (object->json-table c) (void))))
               (cons "follow_up_auto_authorized"
                     (.ref self 'follow-up-auto-authorized?))
               (cons "retroactive_hypothesis_authenticated"
                     (.ref self 'retroactive-hypothesis-authenticated?)))
         (sup)))))

(def InvestigationAuditArchiveBundleType
  (make-governance-type
   'agentic-ai-lab.evidence-assessment.investigation-audit-archive-bundle.v1
   '(archive-digest envelope-digest verdict-status ticket-digest approval-time
     expires-at audit-time lifecycle-state redemption-status redemption-count
     revocation-count verification-status reopen-reasons
     competing-hypothesis-count zone1-prefix-digest post-verification-closure
     follow-up-auto-authorized? retroactive-hypothesis-authenticated?)
   (lambda (v)
     (and (non-empty-text? (.ref v 'archive-digest))
          (non-empty-text? (.ref v 'envelope-digest))
          (if (memq (.ref v 'verdict-status) +external-handoff-statuses+) #t #f)
          (string? (.ref v 'ticket-digest))
          (exact-integer? (.ref v 'approval-time))
          (>= (.ref v 'approval-time) 0)
          (exact-integer? (.ref v 'expires-at))
          (>= (.ref v 'expires-at) 0)
          (exact-integer? (.ref v 'audit-time))
          (>= (.ref v 'audit-time) 0)
          (if (memq (.ref v 'lifecycle-state) +audit-archive-lifecycle-states+) #t #f)
          (if (memq (.ref v 'redemption-status) +ticket-redemption-statuses+) #t #f)
          (exact-integer? (.ref v 'redemption-count))
          (>= (.ref v 'redemption-count) 0)
          (exact-integer? (.ref v 'revocation-count))
          (>= (.ref v 'revocation-count) 0)
          (if (memq (.ref v 'verification-status) +post-execution-verification-statuses+) #t #f)
          (list? (.ref v 'reopen-reasons))
          (exact-integer? (.ref v 'competing-hypothesis-count))
          (>= (.ref v 'competing-hypothesis-count) 0)
          (string? (.ref v 'zone1-prefix-digest))
          (post-execution-verification-closure? (.ref v 'post-verification-closure))))))

(def (investigation-audit-archive-bundle? v) => :boolean
  (if ((.ref InvestigationAuditArchiveBundleType '.element?) v) #t #f))

;;; ---------------------------------------------------------------------------
;;; 2. Pure Append-Only Revocation Ledger Transition (Slice 86 Part 1)
;;; ---------------------------------------------------------------------------

(def (find-revocation-by-ticket (revocations : :list) (ticket-digest : :string))
  (find (lambda (entry) (string=? (.ref entry 'ticket-digest) ticket-digest))
        revocations))

(def (find-redemption-by-ticket (redemptions : :list) (ticket-digest : :string))
  (find (lambda (entry) (string=? (.ref entry 'ticket-digest) ticket-digest))
        redemptions))

(def (revocation-request->ledger-entry request)
  (.o (:: @ TicketRevocationLedgerEntry.)
      (revocation-id := (.ref request 'revocation-id))
      (revocation-digest := (.ref request 'revocation-digest))
      (ticket-digest := (.ref request 'ticket-digest))
      (envelope-digest := (.ref request 'envelope-digest))
      (revoker-id := (.ref request 'revoker-id))
      (clock-domain := (.ref request 'clock-domain))
      (revoked-at := (.ref request 'revoked-at))
      (reason-code := (.ref request 'reason-code))
      (signature-ref := (.ref request 'signature-ref))
      (summary := (.ref request 'summary))))

(def (detect-revocation-structural-rejections
      redemptions verdict sealed-clock-domain approval-time request) => :list
  (let* ((ticket-digest (.ref request 'ticket-digest))
         (bound-ticket (.ref verdict 'verdict-digest))
         (bound-env (.ref verdict 'bound-envelope-digest)))
    (append
     (if (not (eq? (.ref verdict 'status) 'handoff-ready))
       '(verdict-not-handoff-ready) '())
     (if (< (observation-proposer-rank (.ref request 'revoker-role)) 3)
       '(below-signed-attestation-floor) '())
     (if (not (and (non-empty-text? bound-env)
                   (string=? bound-env (.ref request 'envelope-digest))))
       '(envelope-digest-mismatch) '())
     (if (not (and (non-empty-text? bound-ticket)
                   (string=? bound-ticket ticket-digest)))
       '(ticket-digest-mismatch) '())
     (if (not (string=? (.ref request 'clock-domain) sealed-clock-domain))
       '(clock-domain-mismatch) '())
     (if (< (.ref request 'revoked-at) approval-time)
       '(non-monotone-revocation-time) '())
     (if (find-redemption-by-ticket redemptions ticket-digest)
       '(already-redeemed) '()))))

(def (record-ticket-revocation
      (revocations : :list)
      (redemptions : :list)
      verdict
      (sealed-clock-domain : :string)
      (approval-time : :integer)
      request)
  (unless (and (every ticket-revocation-ledger-entry? revocations)
               (every redemption-ledger-entry? redemptions))
    (error "invalid revocation or redemption ledger"))
  (unless (external-handoff-verdict? verdict)
    (error "invalid external handoff verdict"))
  (unless (and (non-empty-text? sealed-clock-domain)
               (exact-integer? approval-time) (>= approval-time 0))
    (error "invalid sealed clock domain or approval time"))
  (unless (ticket-revocation-request? request)
    (error "invalid ticket revocation request"))
  (let* ((structural
          (detect-revocation-structural-rejections
           redemptions verdict sealed-clock-domain approval-time request))
         (red-count (length redemptions)))
    (cond
     ((not (null? structural))
      (.o (:: @ TicketRevocationResult.)
          (status := 'rejected)
          (rejection-reasons := structural)
          (changed? := #f)
          (revocation-ledger-before := revocations)
          (revocation-ledger-after := revocations)
          (revocation-entry := #f)
          (redemption-ledger-count := red-count)))
     (else
      (let ((existing (find-revocation-by-ticket revocations (.ref request 'ticket-digest))))
        (cond
         ((and existing
               (string=? (.ref existing 'revocation-digest)
                         (.ref request 'revocation-digest)))
          (.o (:: @ TicketRevocationResult.)
              (status := 'idempotent-replay)
              (rejection-reasons := '())
              (changed? := #f)
              (revocation-ledger-before := revocations)
              (revocation-ledger-after := revocations)
              (revocation-entry := existing)
              (redemption-ledger-count := red-count)))
         (existing
          (.o (:: @ TicketRevocationResult.)
              (status := 'rejected)
              (rejection-reasons := '(conflicting-duplicate-revocation))
              (changed? := #f)
              (revocation-ledger-before := revocations)
              (revocation-ledger-after := revocations)
              (revocation-entry := existing)
              (redemption-ledger-count := red-count)))
         (else
          (let ((entry (revocation-request->ledger-entry request)))
            (.o (:: @ TicketRevocationResult.)
                (status := 'revoked)
                (rejection-reasons := '())
                (changed? := #t)
                (revocation-ledger-before := revocations)
                (revocation-ledger-after := (append revocations (list entry)))
                (revocation-entry := entry)
                (redemption-ledger-count := red-count))))))))))

;;; ---------------------------------------------------------------------------
;;; 3. Revocation & TTL-Expiry Fenced Redemption (Slice 86 Part 3)
;;; ---------------------------------------------------------------------------

(def (detect-redemption-fence-rejections
      revocations approval-time expires-at receipt) => :list
  (append
   (if (find-revocation-by-ticket revocations (.ref receipt 'ticket-digest))
     '(ticket-revoked) '())
   (if (< expires-at approval-time)
     '(invalid-expiry-window) '())
   (if (> (.ref receipt 'execution-time) expires-at)
     '(ticket-expired) '())))

(def (redeem-handoff-ticket-fenced
      (revocations : :list)
      (redemptions : :list)
      verdict
      (sealed-clock-domain : :string)
      (approval-time : :integer)
      (expires-at : :integer)
      receipt)
  (unless (every ticket-revocation-ledger-entry? revocations)
    (error "invalid revocation ledger"))
  (unless (and (exact-integer? approval-time) (>= approval-time 0)
               (exact-integer? expires-at) (>= expires-at 0))
    (error "invalid approval or expiry timestamp"))
  (unless (external-execution-receipt? receipt)
    (error "invalid external execution receipt"))
  (let ((fence-errors
         (detect-redemption-fence-rejections
          revocations approval-time expires-at receipt)))
    (if (not (null? fence-errors))
      (let ((digest (canonical-sha256-digest
                     (list 'fenced-ticket-redemption-result-v1
                           'rejected fence-errors #f (length redemptions)
                           (length redemptions) approval-time expires-at
                           (.ref receipt 'ticket-digest) (.ref receipt 'receipt-digest)))))
        (.o (:: @ FencedTicketRedemptionResult.)
            (status := 'rejected)
            (rejection-reasons := fence-errors)
            (changed? := #f)
            (ledger-before-count := (length redemptions))
            (ledger-after-count := (length redemptions))
            (ledger-after := redemptions)
            (redeemed-entry := #f)
            (result-digest := digest)
            (approval-time := approval-time)
            (expires-at := expires-at)))
      (let ((base (redeem-handoff-ticket
                   redemptions verdict receipt
                   sealed-clock-domain: sealed-clock-domain
                   approval-time: approval-time)))
        (.o (:: @ FencedTicketRedemptionResult.)
            (status := (.ref base 'status))
            (rejection-reasons := (.ref base 'rejection-reasons))
            (changed? := (.ref base 'changed?))
            (ledger-before-count := (.ref base 'ledger-before-count))
            (ledger-after-count := (.ref base 'ledger-after-count))
            (ledger-after := (.ref base 'ledger-after))
            (redeemed-entry := (.ref base 'redeemed-entry))
            (result-digest := (.ref base 'result-digest))
            (approval-time := approval-time)
            (expires-at := expires-at))))))

;;; ---------------------------------------------------------------------------
;;; 4. Immutable Cross-Session Audit Archive Bundle (Slice 86 Part 4)
;;; ---------------------------------------------------------------------------

(def (classify-audit-archive-lifecycle
      revocations redemptions ticket-digest expires-at audit-time
      verification-status) => :symbol
  (let ((is-revoked?
         (and (non-empty-text? ticket-digest)
              (if (find-revocation-by-ticket revocations ticket-digest) #t #f)))
        (is-redeemed?
         (and (non-empty-text? ticket-digest)
              (if (find-redemption-by-ticket redemptions ticket-digest) #t #f))))
    (case verification-status
      ((regression-reopen-required) 'reopened-for-regression)
      ((verified-stable)
       (if is-revoked? 'reopened-for-regression 'verified-closed))
      (else
       (cond
        ((and is-revoked? (not is-redeemed?)) 'revoked-before-redemption)
        ((and (not is-redeemed?) (> audit-time expires-at)) 'expired-unredeemed)
        (else 'awaiting-redemption))))))

(def (build-investigation-audit-archive-bundle
      (envelope-digest : :string)
      verdict
      (evidence-nodes : :list)
      (hypotheses : :list)
      (branches : :list)
      (journal-mutations-verify : :list)
      (revocations : :list)
      (redemptions : :list)
      redemption-or-entry
      approval-time: (approval-time 0)
      expires-at: (expires-at 0)
      audit-time: (audit-time 0)
      evidence-seals: (evidence-seals '())
      observations: (observations '())
      reseals: (reseals '())
      verification-time: (verification-time 0)
      clock-domain: (clock-domain +default-hypothesis-bitemporal-clock-domain+)
      zone1-digest: (zone1-digest "")
      has-unresolved-post-conflict?: (has-unresolved-post-conflict? #f)
      policy: (policy DefaultHypothesisBranchMatrixPolicy))
  (unless (external-handoff-verdict? verdict)
    (error "invalid external handoff verdict"))
  (unless (and (every ticket-revocation-ledger-entry? revocations)
               (every redemption-ledger-entry? redemptions))
    (error "invalid revocation or redemption ledger"))
  (unless (and (exact-integer? approval-time) (>= approval-time 0)
               (exact-integer? expires-at) (>= expires-at 0)
               (exact-integer? audit-time) (>= audit-time 0))
    (error "invalid archive timestamps"))
  (let* ((unwrapped-entry
          (cond
           ((not redemption-or-entry) #f)
           ((redemption-ledger-entry? redemption-or-entry) redemption-or-entry)
           ((or (fenced-ticket-redemption-result? redemption-or-entry)
                (ticket-redemption-result? redemption-or-entry))
            (.ref redemption-or-entry 'redeemed-entry))
           (else
            (error "invalid redemption result or entry"))))
         (red-status
          (cond
           ((or (fenced-ticket-redemption-result? redemption-or-entry)
                (ticket-redemption-result? redemption-or-entry))
            (.ref redemption-or-entry 'status))
           (unwrapped-entry 'redeemed)
           (else 'rejected)))
         (closure
          (build-post-execution-verification-closure
           envelope-digest evidence-nodes hypotheses branches
           journal-mutations-verify unwrapped-entry
           evidence-seals: evidence-seals
           observations: observations
           reseals: reseals
           verification-time: verification-time
           clock-domain: clock-domain
           zone1-digest: zone1-digest
           has-unresolved-post-conflict?: has-unresolved-post-conflict?
           policy: policy))
         (ticket-digest (.ref verdict 'verdict-digest))
         (ver-status (.ref closure 'status))
         (lifecycle
          (classify-audit-archive-lifecycle
           revocations redemptions ticket-digest expires-at audit-time ver-status))
         (z1-digest (.ref closure 'post-verification-zone1-digest))
         (comp-count (.ref closure 'competing-hypothesis-count))
         (reopen-reasons (.ref closure 'reopen-reasons))
         (verdict-status (.ref verdict 'status))
         (closure-digest (.ref closure 'closure-digest))
         (archive-digest
          (canonical-sha256-digest
           (list 'investigation-audit-archive-bundle-v1
                 envelope-digest verdict-status ticket-digest
                 approval-time expires-at audit-time
                 lifecycle red-status (length redemptions) (length revocations)
                 ver-status reopen-reasons comp-count z1-digest closure-digest))))
    (.o (:: @ InvestigationAuditArchiveBundle.)
        (archive-digest := archive-digest)
        (envelope-digest := envelope-digest)
        (verdict-status := verdict-status)
        (ticket-digest := ticket-digest)
        (approval-time := approval-time)
        (expires-at := expires-at)
        (audit-time := audit-time)
        (lifecycle-state := lifecycle)
        (redemption-status := red-status)
        (redemption-count := (length redemptions))
        (revocation-count := (length revocations))
        (verification-status := ver-status)
        (reopen-reasons := reopen-reasons)
        (competing-hypothesis-count := comp-count)
        (zone1-prefix-digest := z1-digest)
        (post-verification-closure := closure))))
