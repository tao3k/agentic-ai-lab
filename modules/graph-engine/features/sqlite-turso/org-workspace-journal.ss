;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Externalized SQLite WAL Journal Discharge Attestation Ledger, Durable
;;; Bitemporal Mutation Log & Causal Event Log (`org-workspace-journal.ss`,
;;; Lean 4 Slices 73 & 74). Lives strictly inside optional `+sqlite-turso`.

(import (only-in :clan/poo/object .o .ref .slot? object?)
        (only-in :std/list/list filter)
        (only-in :tao3k/agentic-ai-lab/modules/temporal-causality/runtime/durable-journal
                 journal-get
                 journal-put!
                 journal-evidence!
                 journal-receive!
                 journal-begin!
                 journal-commit!
                 journal-verify!)
        (only-in :tao3k/agentic-ai-lab/modules/ai-agentic-context/funs-scope
                 agentic-ai-lab-ai-agentic-context-digest)
        (only-in :tao3k/agentic-ai-lab/modules/ai-agentic-context/org-contract/imports
                 normalize-confined-org-path)
        (only-in "../../org-temporal-gql-context.ss"
                 +default-org-bitemporal-clock-domain+
                 make-org-bitemporal-mutation))

(export load-journal-entry-attestations
        save-journal-entry-attestations!
        load-journal-entry-mutations
        append-journal-entry-mutation!
        load-journal-causal-events)

(def digest agentic-ai-lab-ai-agentic-context-digest)

;;; ---------------------------------------------------------------------------
;;; Externalized SQLite WAL Journal Discharge Attestation Ledger (Lean 4 Slice 73)
;;; Keeps `.org` files 100% pure human text while preserving hash-chained
;;; anti-spoof, consumer-local isolation, contract-tamper detection, and
;;; bitemporal causal-cone coordinates in SQLite WAL.
;;; ---------------------------------------------------------------------------

(def (journal-attestation-state-key canonical-entry)
  (using (canonical-entry : :string)
    (string-append "org-discharge-attestations:" canonical-entry)))

(def (journal-mutation-state-key canonical-entry)
  (using (canonical-entry : :string)
    (string-append "org-bitemporal-mutations:" canonical-entry)))

(def (journal-causal-events-state-key canonical-entry)
  (using (canonical-entry : :string)
    (string-append "org-causal-events:" canonical-entry)))

(def (load-journal-entry-attestations journal (entry-path : :string)) => :list
  (if (not journal)
    '()
    (let ((canonical-entry (normalize-confined-org-path "" entry-path)))
      (journal-verify! journal)
      (let ((raw (journal-get journal (journal-attestation-state-key canonical-entry))))
        (if (list? raw) raw '())))))

(def (load-journal-causal-events journal (entry-path : :string)) => :list
  (if (not journal)
    '()
    (let ((canonical-entry (normalize-confined-org-path "" entry-path)))
      (journal-verify! journal)
      (let ((raw (journal-get journal (journal-causal-events-state-key canonical-entry))))
        (if (list? raw) raw '())))))

(def (load-journal-entry-mutation-records journal entry-path)
  (using (entry-path : :string)
    (if (not journal)
    '()
    (let ((canonical-entry (normalize-confined-org-path "" entry-path)))
      (journal-verify! journal)
      (let ((raw (journal-get journal (journal-mutation-state-key canonical-entry))))
        (if (list? raw) raw '()))))))

(def (load-journal-entry-mutations journal (entry-path : :string)) => :list
  (map (lambda (rec)
         (make-org-bitemporal-mutation
          (.ref rec 'mutation-id)
          (.ref rec 'subject)
          (.ref rec 'valid-time)
          (.ref rec 'knowledge-time)
          clock-domain: (.ref rec 'clock-domain)))
       (load-journal-entry-mutation-records journal entry-path)))

;;; Selects minimal valid-time-causal parent event IDs for `subj` at `child-vt`:
;;; only events with `parent.valid-time <= child-vt` can be causal parents
;;; (prevents retroactive bitemporal mutations from creating valid-time order
;;; violations in `:gerbil-ascent/temporal/lens`), including the latest prior
;;; discharge AND any subsequent mutation(s) after that discharge.
(def (causal-parent-ids-for-subject-at-vt events subj child-vt)
  (using ((events : :list) (subj : :string) (child-vt : :fixnum))
    (let* ((eligible
          (filter (lambda (ev)
                    (and (equal? (.ref ev 'obligation-id) subj)
                         (fx<= (.ref ev 'valid-time) child-vt)))
                  events))
         (latest-discharge
          (let loop ((rest (reverse eligible)))
            (cond
             ((null? rest) #f)
             ((eq? (.ref (car rest) 'event-kind) 'discharge) (car rest))
             (else (loop (cdr rest))))))
         (discharge-pos (if latest-discharge (.ref latest-discharge 'logical-position) -1))
         (post-mutations
          (filter (lambda (ev)
                    (and (eq? (.ref ev 'event-kind) 'mutation)
                         (fx> (.ref ev 'logical-position) discharge-pos)))
                  eligible))
         (picked (append (if latest-discharge (list (.ref latest-discharge 'event-id)) '())
                         (map (lambda (ev) (.ref ev 'event-id)) post-mutations))))
    (using (picked : :list) picked))))

(def (latest-causal-event-id-for-subject events subj)
  (using ((events : :list) (subj : :string))
    (let loop ((rest (reverse events)))
    (cond
     ((null? rest) #f)
     ((equal? (.ref (car rest) 'obligation-id) subj)
      (.ref (car rest) 'event-id))
     (else (loop (cdr rest)))))))

(def (build-next-causal-events-for-attestations existing-events existing-atts new-atts)
  (using ((existing-events : :list) (existing-atts : :list) (new-atts : :list))
    (let ((existing-by-oid (make-hash-table))
        (cur-events existing-events)
        (next-pos (length existing-events)))
    (for-each
     (lambda (att)
       (hash-put! existing-by-oid (.ref att 'obligation-id) att))
     existing-atts)
    (for-each
     (lambda (att)
       (let* ((oid (.ref att 'obligation-id))
              (prev-att (hash-get existing-by-oid oid))
              (prev-dig (and prev-att (digest (list 'att-row.v1 prev-att))))
              (cur-dig (digest (list 'att-row.v1 att))))
         (unless (and prev-att (equal? prev-dig cur-dig))
           (let* ((svt (.ref att 'sealed-valid-time))
                  (skt (.ref att 'sealed-knowledge-time))
                  (deps (if (.slot? att 'dependency-subjects) (.ref att 'dependency-subjects) '()))
                  (parent-ids-raw
                   (apply append
                          (map (lambda (s) (causal-parent-ids-for-subject-at-vt cur-events s svt))
                               deps)))
                  (parent-ids
                   (let loop ((ps parent-ids-raw) (acc '()))
                     (if (null? ps) (reverse acc)
                       (if (member (car ps) acc)
                         (loop (cdr ps) acc)
                         (loop (cdr ps) (cons (car ps) acc))))))
                  (eid (string-append "ev:discharge:" oid ":seq" (number->string next-pos)))
                  (ev-rec (.o (kind := 'agentic-ai-lab.graph-engine.org-causal-event.v1)
                              (event-id := eid)
                              (obligation-id := oid)
                              (event-kind := 'discharge)
                              (logical-position := next-pos)
                              (parent-ids)
                              (valid-time := svt)
                              (knowledge-time := skt)
                              (payload-id := (.ref att 'receipt)))))
             (set! cur-events (append cur-events (list ev-rec)))
             (set! next-pos (fx+ next-pos 1))))))
     new-atts)
    (using (cur-events : :list) cur-events))))

(def (save-journal-entry-attestations! journal (entry-path : :string) (new-attestations : :list)) => :fixnum
  (if (or (not journal) (null? new-attestations))
    0
    (let* ((canonical-entry (normalize-confined-org-path "" entry-path))
           (state-key (journal-attestation-state-key canonical-entry))
           (causal-key (journal-causal-events-state-key canonical-entry))
           (existing (load-journal-entry-attestations journal canonical-entry))
           (existing-events (load-journal-causal-events journal canonical-entry))
           (merged-tbl (make-hash-table)))
      (for-each
       (lambda (att)
         (let ((oid (if (object? att) (.ref att 'obligation-id) (cdr (assq 'obligation-id att)))))
           (hash-put! merged-tbl oid att)))
       existing)
      (for-each
       (lambda (att)
         (let ((oid (if (object? att) (.ref att 'obligation-id) (cdr (assq 'obligation-id att)))))
           (hash-put! merged-tbl oid att)))
       new-attestations)
      (let ((merged-list '()))
        (hash-for-each (lambda (_k v) (set! merged-list (cons v merged-list))) merged-tbl)
        (let* ((sorted
                (list-sort
                 (lambda (a b)
                   (let ((ka (if (object? a) (.ref a 'obligation-id) (cdr (assq 'obligation-id a))))
                         (kb (if (object? b) (.ref b 'obligation-id) (cdr (assq 'obligation-id b)))))
                     (string<? ka kb)))
                 merged-list))
               (existing-dig (digest (list 'journal-att-list.v1 canonical-entry existing)))
               (sorted-dig (digest (list 'journal-att-list.v1 canonical-entry sorted))))
          (if (equal? existing-dig sorted-dig)
            0
            (let* ((next-events (build-next-causal-events-for-attestations
                                 existing-events existing new-attestations))
                   (event-id (string-append "att:" canonical-entry ":" sorted-dig)))
              (for-each
               (lambda (att)
                 (let* ((oid (if (object? att) (.ref att 'obligation-id) (cdr (assq 'obligation-id att))))
                        (rcpt (if (object? att) (.ref att 'receipt) (cdr (assq 'receipt att))))
                        (svt (if (and (object? att) (.slot? att 'sealed-valid-time))
                               (.ref att 'sealed-valid-time) 0))
                        (skt (if (and (object? att) (.slot? att 'sealed-knowledge-time))
                               (.ref att 'sealed-knowledge-time) 0))
                        (ev-key (string-append "att:" canonical-entry ":" oid ":" rcpt
                                               ":" (number->string svt) ":" (number->string skt))))
                   (journal-evidence! journal ev-key att)))
               new-attestations)
              (journal-receive! journal event-id
                                (.o (kind := 'agentic-ai-lab.graph-engine.journal-attestation-commit.v1)
                                    (entry-path := canonical-entry)
                                    (digest := sorted-dig)
                                    (count := (length sorted))))
              (journal-begin! journal event-id)
              (journal-put! journal state-key sorted)
              (journal-put! journal causal-key next-events)
              (journal-commit! journal)
              (length new-attestations))))))))

;;; Durably records a bitemporal mutation into SQLite WAL Journal + causal event log
;;; (Lean 4 Slice 74: survives cold restarts with ZERO in-memory replay).
(def (append-journal-entry-mutation!
      journal
      entry-path
      mutation-id
      subject
      valid-time
      knowledge-time
      clock-domain: (clock-domain +default-org-bitemporal-clock-domain+))
  ;; Validate strictly via real `make-org-bitemporal-mutation` before persistence!
  (make-org-bitemporal-mutation mutation-id subject valid-time knowledge-time clock-domain: clock-domain)
  (let* ((canonical-entry (normalize-confined-org-path "" entry-path))
         (mut-key (journal-mutation-state-key canonical-entry))
         (causal-key (journal-causal-events-state-key canonical-entry))
         (existing (load-journal-entry-mutation-records journal canonical-entry))
         (existing-events (load-journal-causal-events journal canonical-entry))
         (new-rec (.o (kind := 'agentic-ai-lab.graph-engine.journal-bitemporal-mutation.v1)
                      (entry-path := canonical-entry)
                      (mutation-id)
                      (subject)
                      (valid-time)
                      (knowledge-time)
                      (clock-domain)))
         (prior (let loop ((rest existing))
                  (cond
                   ((null? rest) #f)
                   ((equal? (.ref (car rest) 'mutation-id) mutation-id) (car rest))
                   (else (loop (cdr rest)))))))
    (cond
     ((and prior
           (equal? (digest (list 'jmut.v1 prior)) (digest (list 'jmut.v1 new-rec))))
      (.o (recorded? := #t)
          (changed? := #f)
          (mutation-id)
          (subject)
          (total-mutations := (length existing))
          (causal-event-id := (or (latest-causal-event-id-for-subject existing-events subject) ""))
          (action-authorized? := #f)))
     (prior
      (error "Conflicting bitemporal mutation identity already recorded in Journal" mutation-id))
     (else
      (let* ((next-muts (append existing (list new-rec)))
             (next-pos (length existing-events))
             (parent-eids (causal-parent-ids-for-subject-at-vt existing-events subject valid-time))
             (causal-eid (string-append "ev:mutation:" mutation-id ":seq" (number->string next-pos)))
             (ev-rec (.o (kind := 'agentic-ai-lab.graph-engine.org-causal-event.v1)
                         (event-id := causal-eid)
                         (obligation-id := subject)
                         (event-kind := 'mutation)
                         (logical-position := next-pos)
                         (parent-ids := parent-eids)
                         (valid-time)
                         (knowledge-time)
                         (payload-id := (digest (list 'jmut.v1 new-rec)))))
             (next-events (append existing-events (list ev-rec)))
             (wal-id (string-append "mut:" canonical-entry ":" mutation-id ":"
                                    (digest (list 'jmut.v1 new-rec)))))
        (journal-evidence! journal (string-append "mut:" canonical-entry ":" mutation-id) new-rec)
        (journal-receive! journal wal-id new-rec)
        (journal-begin! journal wal-id)
        (journal-put! journal mut-key next-muts)
        (journal-put! journal causal-key next-events)
        (journal-commit! journal)
        (.o (recorded? := #t)
            (changed? := #t)
            (mutation-id)
            (subject)
            (total-mutations := (length next-muts))
            (causal-event-id := causal-eid)
            (action-authorized? := #f)))))))

