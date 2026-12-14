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
        (only-in :std/list/list any find)
        (only-in :tao3k/agentic-ai-lab/modules/evidence-assessment/hypothesis-governance-base
                 HypotheticalReadOnlyResult.)
        (only-in :tao3k/agentic-ai-lab/modules/evidence-assessment/hypothesis-audit-archive
                 TicketRevocationLedgerEntry.
                 record-ticket-revocation
                 redeem-handoff-ticket-fenced)
        (only-in :tao3k/agentic-ai-lab/modules/evidence-assessment/hypothesis-audit-verifier
                 make-claimed-audit-archive-surface)
        (only-in :tao3k/agentic-ai-lab/modules/evidence-assessment/hypothesis-audit-seal-quorum
                 make-audit-archive-seal-entry
                 append-audit-archive-seal
                 make-independent-auditor-attestation
                 collect-attestation-exclusion-reasons)
        "org-workspace-journal.ss")

(export load-journal-entry-handoff-redemptions
        append-journal-entry-handoff-redemption!
        load-journal-entry-ticket-revocations
        append-journal-entry-ticket-revocation!
        load-journal-entry-audit-archive-seals
        append-journal-entry-audit-archive-seal!
        load-journal-entry-auditor-attestations
        append-journal-entry-auditor-attestation!)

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

;;; ---------------------------------------------------------------------------
;;; 4. Chained Audit Archive Seal Ledger & Independent Auditor Attestations
;;;    (Lean 4 Slice 88 / Stage 29 — Plain Data WAL Records, Zero Closures)
;;; ---------------------------------------------------------------------------

(def (journal-audit-archive-seals-state-key canonical-entry)
  (using (canonical-entry : :string)
    (string-append "org-audit-archive-seals:" canonical-entry)))

(def (journal-auditor-attestations-state-key canonical-entry)
  (using (canonical-entry : :string)
    (string-append "org-auditor-attestations:" canonical-entry)))

(def (load-journal-entry-audit-archive-seal-records journal entry-path)
  (using (entry-path : :string)
    (if (not journal)
      '()
      (let ((canonical-entry (normalize-confined-org-path "" entry-path)))
        (journal-verify! journal)
        (let ((raw (journal-get journal (journal-audit-archive-seals-state-key canonical-entry))))
          (if (list? raw) raw '()))))))

(def (journal-record->audit-archive-seal-entry rec)
  (let ((surface
         (make-claimed-audit-archive-surface
          (.ref rec 'archive-digest)
          (.ref rec 'envelope-digest)
          verdict-status: (.ref rec 'verdict-status)
          ticket-digest: (.ref rec 'ticket-digest)
          approval-time: (.ref rec 'approval-time)
          expires-at: (.ref rec 'expires-at)
          audit-time: (.ref rec 'audit-time)
          lifecycle-state: (.ref rec 'lifecycle-state)
          redemption-status: (.ref rec 'redemption-status)
          redemption-count: (.ref rec 'redemption-count)
          revocation-count: (.ref rec 'revocation-count)
          verification-status: (.ref rec 'verification-status)
          competing-hypothesis-count: (.ref rec 'competing-hypothesis-count)
          zone1-prefix-digest: (.ref rec 'zone1-prefix-digest))))
    (make-audit-archive-seal-entry
     (.ref rec 'seal-id)
     (.ref rec 'seq-index)
     (.ref rec 'prev-seal-digest)
     surface
     (.ref rec 'custody-transition)
     (.ref rec 'sealed-at)
     seal-digest: (.ref rec 'seal-digest))))

(def (audit-archive-seal-entry->journal-record entry)
  (let ((s (.ref entry 'surface)))
    (.o (kind := 'agentic-ai-lab.graph-engine.org-audit-archive-seal.v1)
        (seal-id := (.ref entry 'seal-id))
        (seq-index := (.ref entry 'seq-index))
        (prev-seal-digest := (.ref entry 'prev-seal-digest))
        (seal-digest := (.ref entry 'seal-digest))
        (custody-transition := (.ref entry 'custody-transition))
        (sealed-at := (.ref entry 'sealed-at))
        (archive-digest := (.ref s 'archive-digest))
        (envelope-digest := (.ref s 'envelope-digest))
        (verdict-status := (.ref s 'verdict-status))
        (ticket-digest := (.ref s 'ticket-digest))
        (approval-time := (.ref s 'approval-time))
        (expires-at := (.ref s 'expires-at))
        (audit-time := (.ref s 'audit-time))
        (lifecycle-state := (.ref s 'lifecycle-state))
        (redemption-status := (.ref s 'redemption-status))
        (redemption-count := (.ref s 'redemption-count))
        (revocation-count := (.ref s 'revocation-count))
        (verification-status := (.ref s 'verification-status))
        (competing-hypothesis-count := (.ref s 'competing-hypothesis-count))
        (zone1-prefix-digest := (.ref s 'zone1-prefix-digest)))))

(def (load-journal-entry-audit-archive-seals journal (entry-path : :string)) => :list
  (map journal-record->audit-archive-seal-entry
       (load-journal-entry-audit-archive-seal-records journal entry-path)))

(def (append-journal-entry-audit-archive-seal!
      journal
      (entry-path : :string)
      (seal-id : :string)
      (claimed-prev-seal-digest : :string)
      verification-report
      candidate-surface
      (sealed-at : :fixnum))
  (let* ((canonical-entry (normalize-confined-org-path "" entry-path))
         (seal-key (journal-audit-archive-seals-state-key canonical-entry))
         (causal-key (journal-causal-events-state-key canonical-entry))
         (existing-recs (load-journal-entry-audit-archive-seal-records journal canonical-entry))
         (existing-entries (map journal-record->audit-archive-seal-entry existing-recs))
         (res (append-audit-archive-seal
               existing-entries seal-id claimed-prev-seal-digest
               verification-report candidate-surface sealed-at)))
    (when (and journal (eq? (.ref res 'status) 'sealed-appended))
      (let* ((entry (.ref res 'appended-entry))
             (new-rec (audit-archive-seal-entry->journal-record entry))
             (next-recs (append existing-recs (list new-rec)))
             (existing-events (load-journal-causal-events journal canonical-entry))
             (next-pos (length existing-events))
             (seal-dig (.ref entry 'seal-digest))
             (parent-eids (causal-parent-ids-for-subject-at-vt
                           existing-events seal-dig sealed-at))
             (causal-eid (string-append "ev:audit-seal:" (.ref entry 'seal-id)
                                        ":seq" (number->string next-pos)))
             (ev-rec (.o (kind := 'agentic-ai-lab.graph-engine.org-causal-event.v1)
                         (event-id := causal-eid)
                         (obligation-id := seal-dig)
                         (event-kind := 'audit-archive-seal)
                         (logical-position := next-pos)
                         (parent-ids := parent-eids)
                         (valid-time := sealed-at)
                         (knowledge-time := sealed-at)
                         (payload-id := seal-dig)))
             (next-events (append existing-events (list ev-rec)))
             (wal-id (string-append "audit-seal:" canonical-entry ":"
                                    (.ref entry 'seal-id) ":" seal-dig)))
        (journal-evidence! journal (string-append "audit-seal:" canonical-entry ":" seal-dig) new-rec)
        (journal-receive! journal wal-id new-rec)
        (journal-begin! journal wal-id)
        (journal-put! journal seal-key next-recs)
        (journal-put! journal causal-key next-events)
        (journal-commit! journal)))
    res))

(def (load-journal-entry-auditor-attestation-records journal entry-path)
  (using (entry-path : :string)
    (if (not journal)
      '()
      (let ((canonical-entry (normalize-confined-org-path "" entry-path)))
        (journal-verify! journal)
        (let ((raw (journal-get journal (journal-auditor-attestations-state-key canonical-entry))))
          (if (list? raw) raw '()))))))

(def (journal-record->auditor-attestation rec)
  (make-independent-auditor-attestation
   (.ref rec 'attestation-id)
   (.ref rec 'auditor-id)
   (.ref rec 'verified-seal-digest)
   (.ref rec 'verified-archive-digest)
   (.ref rec 'verified-envelope-digest)
   (.ref rec 'clock-domain)
   (.ref rec 'signed-at)
   auditor-role: (.ref rec 'auditor-role)
   attestation-digest: (.ref rec 'attestation-digest)))

(def (auditor-attestation->journal-record att)
  (.o (kind := 'agentic-ai-lab.graph-engine.org-auditor-attestation.v1)
      (attestation-id := (.ref att 'attestation-id))
      (attestation-digest := (.ref att 'attestation-digest))
      (auditor-id := (.ref att 'auditor-id))
      (auditor-role := (.ref att 'auditor-role))
      (verified-seal-digest := (.ref att 'verified-seal-digest))
      (verified-archive-digest := (.ref att 'verified-archive-digest))
      (verified-envelope-digest := (.ref att 'verified-envelope-digest))
      (clock-domain := (.ref att 'clock-domain))
      (signed-at := (.ref att 'signed-at))))

(def (load-journal-entry-auditor-attestations journal (entry-path : :string)) => :list
  (map journal-record->auditor-attestation
       (load-journal-entry-auditor-attestation-records journal entry-path)))

(def (%auditor-attestations-conflict? a b)
  (and (string=? (.ref a 'auditor-id) (.ref b 'auditor-id))
       (or (not (string=? (.ref a 'verified-seal-digest)
                          (.ref b 'verified-seal-digest)))
           (not (string=? (.ref a 'verified-archive-digest)
                          (.ref b 'verified-archive-digest)))
           (not (string=? (.ref a 'verified-envelope-digest)
                          (.ref b 'verified-envelope-digest)))
           (not (string=? (.ref a 'clock-domain)
                          (.ref b 'clock-domain))))))

(def AuditorAttestationRecordResult.
  (.o (:: self HypotheticalReadOnlyResult.)
      kind: 'agentic-ai-lab.evidence-assessment.auditor-attestation-record-result.v1
      status: 'rejected
      changed?: #f
      reject-reasons: '()
      ledger-before-count: 0
      ledger-after-count: 0
      attestation-id: ""
      attestation-digest: ""
      auditor-id: ""
      verified-seal-digest: ""
      (json-alist (sup)
        (append
         (list (cons "kind" (symbol->string (.ref self 'kind)))
               (cons "status" (symbol->string (.ref self 'status)))
               (cons "changed" (.ref self 'changed?))
               (cons "reject_reasons"
                     (map symbol->string (.ref self 'reject-reasons)))
               (cons "ledger_before_count" (.ref self 'ledger-before-count))
               (cons "ledger_after_count" (.ref self 'ledger-after-count))
               (cons "attestation_id" (.ref self 'attestation-id))
               (cons "attestation_digest" (.ref self 'attestation-digest))
               (cons "auditor_id" (.ref self 'auditor-id))
               (cons "verified_seal_digest" (.ref self 'verified-seal-digest)))
         (sup)))))

(def (%make-auditor-attestation-record-result
      st chg reasons before-cnt after-cnt att)
  (.o (:: @ AuditorAttestationRecordResult.)
      (status := st)
      (changed? := chg)
      (reject-reasons := reasons)
      (ledger-before-count := before-cnt)
      (ledger-after-count := after-cnt)
      (attestation-id := (.ref att 'attestation-id))
      (attestation-digest := (.ref att 'attestation-digest))
      (auditor-id := (.ref att 'auditor-id))
      (verified-seal-digest := (.ref att 'verified-seal-digest))))

(def (append-journal-entry-auditor-attestation!
      journal
      (entry-path : :string)
      (target-clock-domain : :string)
      att)
  (let* ((canonical-entry (normalize-confined-org-path "" entry-path))
         (att-key (journal-auditor-attestations-state-key canonical-entry))
         (causal-key (journal-causal-events-state-key canonical-entry))
         (seals (load-journal-entry-audit-archive-seals journal canonical-entry))
         (target-seal (find (lambda (e)
                              (string=? (.ref e 'seal-digest)
                                        (.ref att 'verified-seal-digest)))
                            seals))
         (existing-recs (load-journal-entry-auditor-attestation-records journal canonical-entry))
         (existing-atts (map journal-record->auditor-attestation existing-recs))
         (before-count (length existing-atts))
         (exact-dup (find (lambda (e)
                            (and (string=? (.ref e 'attestation-id)
                                           (.ref att 'attestation-id))
                                 (string=? (.ref e 'attestation-digest)
                                           (.ref att 'attestation-digest))))
                          existing-atts))
         (conflict? (any (lambda (e) (%auditor-attestations-conflict? e att))
                         existing-atts))
         (excl-reasons
          (if target-seal
            (collect-attestation-exclusion-reasons target-seal target-clock-domain att)
            '(seal-not-found)))
         (reject-reasons
          (append excl-reasons
                  (if conflict? '(conflicting-auditor-attestation) '()))))
    (cond
     ((and exact-dup (null? reject-reasons))
      (%make-auditor-attestation-record-result
       'idempotent-replay #f '() before-count before-count att))
     ((null? reject-reasons)
      (when journal
        (let* ((new-rec (auditor-attestation->journal-record att))
               (next-recs (append existing-recs (list new-rec)))
               (existing-events (load-journal-causal-events journal canonical-entry))
               (next-pos (length existing-events))
               (s-time (.ref att 'signed-at))
               (att-dig (.ref att 'attestation-digest))
               (seal-dig (.ref att 'verified-seal-digest))
               (parent-eids (causal-parent-ids-for-subject-at-vt
                             existing-events seal-dig s-time))
               (causal-eid (string-append "ev:auditor-att:" (.ref att 'attestation-id)
                                          ":seq" (number->string next-pos)))
               (ev-rec (.o (kind := 'agentic-ai-lab.graph-engine.org-causal-event.v1)
                           (event-id := causal-eid)
                           (obligation-id := seal-dig)
                           (event-kind := 'auditor-attestation)
                           (logical-position := next-pos)
                           (parent-ids := parent-eids)
                           (valid-time := s-time)
                           (knowledge-time := s-time)
                           (payload-id := att-dig)))
               (next-events (append existing-events (list ev-rec)))
               (wal-id (string-append "auditor-att:" canonical-entry ":"
                                      (.ref att 'attestation-id) ":" att-dig)))
          (journal-evidence! journal
                             (string-append "auditor-att:" canonical-entry ":"
                                            seal-dig ":" (.ref att 'attestation-id))
                             new-rec)
          (journal-receive! journal wal-id new-rec)
          (journal-begin! journal wal-id)
          (journal-put! journal att-key next-recs)
          (journal-put! journal causal-key next-events)
          (journal-commit! journal)))
      (%make-auditor-attestation-record-result
       'recorded #t '() before-count (+ before-count 1) att))
     (else
      (%make-auditor-attestation-record-result
       'rejected #f reject-reasons before-count before-count att)))))
