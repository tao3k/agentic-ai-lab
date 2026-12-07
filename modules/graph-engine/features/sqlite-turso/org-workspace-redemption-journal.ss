;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Durable Append-Only SQLite WAL Handoff Ticket Redemption & Signed-Attestation
;;; Ticket Revocation Ledgers (`org-workspace-redemption-journal.ss`,
;;; Lean 4 Slices 85 & 86 / Stages 26 & 27).
;;;
;;; Persists plain data POO records in SQLite WAL (zero closure serialization)
;;; and rehydrates into full `RedemptionLedgerEntry.` and
;;; `TicketRevocationLedgerEntry.` POO prototypes. Never overwrites prior
;;; entries and writes ZERO WAL rows on idempotent replay or fail-closed
;;; rejection.

(import (only-in :clan/poo/object .o .ref)
        (only-in :tao3k/agentic-ai-lab/modules/temporal-causality/runtime/durable-journal
                 journal-get
                 journal-put!
                 journal-evidence!
                 journal-receive!
                 journal-begin!
                 journal-commit!
                 journal-verify!)
        (only-in :tao3k/agentic-ai-lab/modules/ai-agentic-context/org-contract/paths
                 normalize-confined-org-path)
        (only-in :tao3k/agentic-ai-lab/modules/evidence-assessment/hypothesis-handoff-redemption
                 RedemptionLedgerEntry.
                 redeem-handoff-ticket)
        (only-in :tao3k/agentic-ai-lab/modules/evidence-assessment/hypothesis-audit-archive
                 TicketRevocationLedgerEntry.
                 record-ticket-revocation
                 redeem-handoff-ticket-fenced)
        "org-workspace-journal.ss")

(export load-journal-entry-handoff-redemptions
        append-journal-entry-handoff-redemption!
        load-journal-entry-ticket-revocations
        append-journal-entry-ticket-revocation!)

(def (journal-handoff-redemptions-state-key canonical-entry)
  (using (canonical-entry : :string)
    (string-append "org-handoff-redemptions:" canonical-entry)))

(def (journal-ticket-revocations-state-key canonical-entry)
  (using (canonical-entry : :string)
    (string-append "org-ticket-revocations:" canonical-entry)))

;;; ---------------------------------------------------------------------------
;;; 1. Handoff Ticket Redemption WAL Ledger (Slice 85 + Slice 86 Fence)
;;; ---------------------------------------------------------------------------

(def (load-journal-entry-handoff-redemption-records journal entry-path)
  (using (entry-path : :string)
    (if (not journal)
      '()
      (let ((canonical-entry (normalize-confined-org-path "" entry-path)))
        (journal-verify! journal)
        (let ((raw (journal-get journal (journal-handoff-redemptions-state-key canonical-entry))))
          (if (list? raw) raw '()))))))

(def (journal-record->redemption-ledger-entry rec)
  (.o (:: @ RedemptionLedgerEntry.)
      (ticket-digest := (.ref rec 'ticket-digest))
      (envelope-digest := (.ref rec 'envelope-digest))
      (winning-hypothesis-id := (.ref rec 'winning-hypothesis-id))
      (target-branch-id := (.ref rec 'target-branch-id))
      (attestation-id := (.ref rec 'attestation-id))
      (receipt-id := (.ref rec 'receipt-id))
      (receipt-digest := (.ref rec 'receipt-digest))
      (executor-id := (.ref rec 'executor-id))
      (clock-domain := (.ref rec 'clock-domain))
      (execution-time := (.ref rec 'execution-time))
      (outcome := (.ref rec 'outcome))
      (summary := (.ref rec 'summary))))

(def (redemption-ledger-entry->journal-record entry)
  (.o (kind := 'agentic-ai-lab.graph-engine.org-handoff-redemption.v1)
      (ticket-digest := (.ref entry 'ticket-digest))
      (envelope-digest := (.ref entry 'envelope-digest))
      (winning-hypothesis-id := (.ref entry 'winning-hypothesis-id))
      (target-branch-id := (.ref entry 'target-branch-id))
      (attestation-id := (.ref entry 'attestation-id))
      (receipt-id := (.ref entry 'receipt-id))
      (receipt-digest := (.ref entry 'receipt-digest))
      (executor-id := (.ref entry 'executor-id))
      (clock-domain := (.ref entry 'clock-domain))
      (execution-time := (.ref entry 'execution-time))
      (outcome := (.ref entry 'outcome))
      (summary := (.ref entry 'summary))))

(def (load-journal-entry-handoff-redemptions journal (entry-path : :string)) => :list
  (map journal-record->redemption-ledger-entry
       (load-journal-entry-handoff-redemption-records journal entry-path)))

;;; ---------------------------------------------------------------------------
;;; 2. Signed-Attestation Ticket Revocation WAL Ledger (Slice 86)
;;; ---------------------------------------------------------------------------

(def (load-journal-entry-ticket-revocation-records journal entry-path)
  (using (entry-path : :string)
    (if (not journal)
      '()
      (let ((canonical-entry (normalize-confined-org-path "" entry-path)))
        (journal-verify! journal)
        (let ((raw (journal-get journal (journal-ticket-revocations-state-key canonical-entry))))
          (if (list? raw) raw '()))))))

(def (journal-record->ticket-revocation-ledger-entry rec)
  (.o (:: @ TicketRevocationLedgerEntry.)
      (revocation-id := (.ref rec 'revocation-id))
      (revocation-digest := (.ref rec 'revocation-digest))
      (ticket-digest := (.ref rec 'ticket-digest))
      (envelope-digest := (.ref rec 'envelope-digest))
      (revoker-id := (.ref rec 'revoker-id))
      (clock-domain := (.ref rec 'clock-domain))
      (revoked-at := (.ref rec 'revoked-at))
      (reason-code := (.ref rec 'reason-code))
      (signature-ref := (.ref rec 'signature-ref))
      (summary := (.ref rec 'summary))))

(def (ticket-revocation-ledger-entry->journal-record entry)
  (.o (kind := 'agentic-ai-lab.graph-engine.org-ticket-revocation.v1)
      (revocation-id := (.ref entry 'revocation-id))
      (revocation-digest := (.ref entry 'revocation-digest))
      (ticket-digest := (.ref entry 'ticket-digest))
      (envelope-digest := (.ref entry 'envelope-digest))
      (revoker-id := (.ref entry 'revoker-id))
      (clock-domain := (.ref entry 'clock-domain))
      (revoked-at := (.ref entry 'revoked-at))
      (reason-code := (.ref entry 'reason-code))
      (signature-ref := (.ref entry 'signature-ref))
      (summary := (.ref entry 'summary))))

(def (load-journal-entry-ticket-revocations journal (entry-path : :string)) => :list
  (map journal-record->ticket-revocation-ledger-entry
       (load-journal-entry-ticket-revocation-records journal entry-path)))

;;; ---------------------------------------------------------------------------
;;; 3. Atomic Append-Only WAL Transitions (Zero Writes on Replay / Rejection)
;;; ---------------------------------------------------------------------------

(def (append-journal-entry-handoff-redemption!
      journal
      (entry-path : :string)
      verdict
      receipt
      sealed-clock-domain: (sealed-clock-domain #f)
      approval-time: (approval-time 0)
      expires-at: (expires-at #f))
  (let* ((canonical-entry (normalize-confined-org-path "" entry-path))
         (red-key (journal-handoff-redemptions-state-key canonical-entry))
         (causal-key (journal-causal-events-state-key canonical-entry))
         (existing-recs (load-journal-entry-handoff-redemption-records journal canonical-entry))
         (existing-entries (map journal-record->redemption-ledger-entry existing-recs))
         (existing-revs (load-journal-entry-ticket-revocations journal canonical-entry))
         (eff-clock (or sealed-clock-domain (.ref verdict 'bound-clock-domain)))
         (res
          (if (or expires-at (not (null? existing-revs)))
            (redeem-handoff-ticket-fenced
             existing-revs existing-entries verdict eff-clock approval-time
             (or expires-at (max approval-time (.ref receipt 'execution-time)))
             receipt)
            (redeem-handoff-ticket
             existing-entries verdict receipt
             sealed-clock-domain: sealed-clock-domain
             approval-time: approval-time))))
    (when (and journal (.ref res 'changed?) (eq? (.ref res 'status) 'redeemed))
      (let* ((entry (.ref res 'redeemed-entry))
             (new-rec (redemption-ledger-entry->journal-record entry))
             (next-recs (append existing-recs (list new-rec)))
             (existing-events (load-journal-causal-events journal canonical-entry))
             (next-pos (length existing-events))
             (exec-time (.ref entry 'execution-time))
             (ticket-dig (.ref entry 'ticket-digest))
             (parent-eids (causal-parent-ids-for-subject-at-vt
                           existing-events ticket-dig exec-time))
             (causal-eid (string-append "ev:redeem:" (.ref entry 'receipt-id)
                                        ":seq" (number->string next-pos)))
             (ev-rec (.o (kind := 'agentic-ai-lab.graph-engine.org-causal-event.v1)
                         (event-id := causal-eid)
                         (obligation-id := ticket-dig)
                         (event-kind := 'handoff-ticket-redemption)
                         (logical-position := next-pos)
                         (parent-ids := parent-eids)
                         (valid-time := exec-time)
                         (knowledge-time := exec-time)
                         (payload-id := (.ref entry 'receipt-digest))))
             (next-events (append existing-events (list ev-rec)))
             (wal-id (string-append "redeem:" canonical-entry ":"
                                    (.ref entry 'receipt-id) ":" (.ref entry 'receipt-digest))))
        (journal-evidence! journal (string-append "redeem:" canonical-entry ":" ticket-dig) new-rec)
        (journal-receive! journal wal-id new-rec)
        (journal-begin! journal wal-id)
        (journal-put! journal red-key next-recs)
        (journal-put! journal causal-key next-events)
        (journal-commit! journal)))
    res))

(def (append-journal-entry-ticket-revocation!
      journal
      (entry-path : :string)
      verdict
      request
      sealed-clock-domain: (sealed-clock-domain #f)
      approval-time: (approval-time 0))
  (let* ((canonical-entry (normalize-confined-org-path "" entry-path))
         (rev-key (journal-ticket-revocations-state-key canonical-entry))
         (causal-key (journal-causal-events-state-key canonical-entry))
         (existing-rev-recs (load-journal-entry-ticket-revocation-records journal canonical-entry))
         (existing-revs (map journal-record->ticket-revocation-ledger-entry existing-rev-recs))
         (existing-reds (load-journal-entry-handoff-redemptions journal canonical-entry))
         (eff-clock (or sealed-clock-domain (.ref verdict 'bound-clock-domain)))
         (res (record-ticket-revocation
               existing-revs existing-reds verdict eff-clock approval-time request)))
    (when (and journal (.ref res 'changed?) (eq? (.ref res 'status) 'revoked))
      (let* ((entry (.ref res 'revocation-entry))
             (new-rec (ticket-revocation-ledger-entry->journal-record entry))
             (next-recs (append existing-rev-recs (list new-rec)))
             (existing-events (load-journal-causal-events journal canonical-entry))
             (next-pos (length existing-events))
             (rev-time (.ref entry 'revoked-at))
             (ticket-dig (.ref entry 'ticket-digest))
             (parent-eids (causal-parent-ids-for-subject-at-vt
                           existing-events ticket-dig rev-time))
             (causal-eid (string-append "ev:revoke:" (.ref entry 'revocation-id)
                                        ":seq" (number->string next-pos)))
             (ev-rec (.o (kind := 'agentic-ai-lab.graph-engine.org-causal-event.v1)
                         (event-id := causal-eid)
                         (obligation-id := ticket-dig)
                         (event-kind := 'handoff-ticket-revocation)
                         (logical-position := next-pos)
                         (parent-ids := parent-eids)
                         (valid-time := rev-time)
                         (knowledge-time := rev-time)
                         (payload-id := (.ref entry 'revocation-digest))))
             (next-events (append existing-events (list ev-rec)))
             (wal-id (string-append "revoke:" canonical-entry ":"
                                    (.ref entry 'revocation-id) ":" (.ref entry 'revocation-digest))))
        (journal-evidence! journal (string-append "revoke:" canonical-entry ":" ticket-dig) new-rec)
        (journal-receive! journal wal-id new-rec)
        (journal-begin! journal wal-id)
        (journal-put! journal rev-key next-recs)
        (journal-put! journal causal-key next-events)
        (journal-commit! journal)))
    res))
