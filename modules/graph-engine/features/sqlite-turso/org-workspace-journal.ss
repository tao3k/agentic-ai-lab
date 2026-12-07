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
        (only-in :tao3k/agentic-ai-lab/modules/ai-agentic-context/org-contract/paths
                 normalize-confined-org-path)
        (only-in "../../org-temporal-gql-context.ss"
                 +default-org-bitemporal-clock-domain+
                 make-org-bitemporal-mutation)
        (only-in :tao3k/agentic-ai-lab/modules/evidence-assessment/hypothesis-journal-projection
                 +default-hypothesis-bitemporal-clock-domain+)
        (only-in :tao3k/agentic-ai-lab/modules/evidence-assessment/hypothesis-observation-reseal
                 observation-strong-witness-eligible?
                 make-discriminator-observation
                 make-evidence-reseal
                 validate-discriminator-observation
                 validate-and-apply-evidence-reseals)
        (only-in :tao3k/agentic-ai-lab/modules/evidence-assessment/hypothesis-counterfactual-fork
                 audit-and-reconcile-concurrent-observations-and-reseals)
        (only-in :tao3k/agentic-ai-lab/modules/evidence-assessment/hypothesis-decision-tree
                 make-conflict-adjudication
                 validate-conflict-adjudication
                 reconcile-observations-with-adjudications)
        (only-in :tao3k/agentic-ai-lab/modules/evidence-assessment/hypothesis-handoff-redemption
                 RedemptionLedgerEntry.
                 redeem-handoff-ticket))

(export load-journal-entry-attestations
        save-journal-entry-attestations!
        load-journal-entry-mutations
        append-journal-entry-mutation!
        load-journal-entry-observations
        append-journal-entry-observation!
        load-journal-entry-evidence-reseals
        append-journal-entry-evidence-reseal!
        load-journal-entry-conflict-adjudications
        append-journal-entry-conflict-adjudication!
        load-journal-entry-handoff-redemptions
        append-journal-entry-handoff-redemption!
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

(def (journal-observations-state-key canonical-entry)
  (using (canonical-entry : :string)
    (string-append "org-discriminator-observations:" canonical-entry)))

(def (journal-evidence-reseals-state-key canonical-entry)
  (using (canonical-entry : :string)
    (string-append "org-evidence-reseals:" canonical-entry)))

(def (journal-conflict-adjudications-state-key canonical-entry)
  (using (canonical-entry : :string)
    (string-append "org-conflict-adjudications:" canonical-entry)))

(def (journal-handoff-redemptions-state-key canonical-entry)
  (using (canonical-entry : :string)
    (string-append "org-handoff-redemptions:" canonical-entry)))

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

;;; ---------------------------------------------------------------------------
;;; Durable SQLite WAL Read-Discriminator Observation & Evidence Re-Seal Logs
;;; (Lean 4 Slice 80: trust-floor gated observations + monotone bitemporal
;;;  evidence reseals surviving cold restarts with ZERO in-memory replay).
;;; ---------------------------------------------------------------------------

(def (load-journal-entry-observation-records journal entry-path)
  (using (entry-path : :string)
    (if (not journal)
      '()
      (let ((canonical-entry (normalize-confined-org-path "" entry-path)))
        (journal-verify! journal)
        (let ((raw (journal-get journal (journal-observations-state-key canonical-entry))))
          (if (list? raw) raw '()))))))

(def (load-journal-entry-observations journal (entry-path : :string)) => :list
  (map (lambda (rec)
         (make-discriminator-observation
          (.ref rec 'observation-id)
          (.ref rec 'branch-id)
          (.ref rec 'evidence-id)
          (.ref rec 'observed-value)
          branch-kind: (.ref rec 'branch-kind)
          proposer-role: (.ref rec 'proposer-role)
          observed-valid-time: (.ref rec 'observed-valid-time)
          observed-knowledge-time: (.ref rec 'observed-knowledge-time)
          clock-domain: (.ref rec 'clock-domain)
          requested-strong-witness?: (.ref rec 'requested-strong-witness?)))
       (load-journal-entry-observation-records journal entry-path)))

(def (append-journal-entry-observation!
      journal
      entry-path
      observation-id
      branch-id
      evidence-id
      observed-value
      branch-kind: (branch-kind 'read-discriminator)
      proposer-role: (proposer-role 'observed-fact)
      observed-valid-time: (observed-valid-time 0)
      observed-knowledge-time: (observed-knowledge-time 0)
      clock-domain: (clock-domain +default-hypothesis-bitemporal-clock-domain+)
      requested-strong-witness?: (requested-strong-witness? #t)
      query-clock-domain: (query-clock-domain #f))
  ;; Validate strictly fail-closed via Slice 80 rules BEFORE touching SQLite WAL.
  (let ((spec (make-discriminator-observation
               observation-id branch-id evidence-id observed-value
               branch-kind: branch-kind
               proposer-role: proposer-role
               observed-valid-time: observed-valid-time
               observed-knowledge-time: observed-knowledge-time
               clock-domain: clock-domain
               requested-strong-witness?: requested-strong-witness?)))
    (validate-discriminator-observation spec query-clock-domain: query-clock-domain)
    (let* ((canonical-entry (normalize-confined-org-path "" entry-path))
           (obs-key (journal-observations-state-key canonical-entry))
           (causal-key (journal-causal-events-state-key canonical-entry))
           (existing (load-journal-entry-observation-records journal canonical-entry))
           (existing-events (load-journal-causal-events journal canonical-entry))
           (strong? (and requested-strong-witness?
                         (observation-strong-witness-eligible? proposer-role)))
           (new-rec (.o (kind := 'agentic-ai-lab.graph-engine.journal-discriminator-observation.v1)
                        (entry-path := canonical-entry)
                        (observation-id)
                        (branch-id)
                        (branch-kind)
                        (evidence-id)
                        (observed-value)
                        (proposer-role)
                        (observed-valid-time)
                        (observed-knowledge-time)
                        (clock-domain)
                        (requested-strong-witness?)
                        (digest := (.ref spec 'digest))))
           (prior (let loop ((rest existing))
                    (cond
                     ((null? rest) #f)
                     ((equal? (.ref (car rest) 'observation-id) observation-id) (car rest))
                     (else (loop (cdr rest)))))))
      (cond
       ((and prior
             (equal? (digest (list 'jobs.v1 prior)) (digest (list 'jobs.v1 new-rec))))
        (.o (recorded? := #t)
            (changed? := #f)
            (observation-id)
            (branch-id)
            (evidence-id)
            (observed-value)
            (proposer-role)
            (strong-witness? := strong?)
            (observed-valid-time)
            (observed-knowledge-time)
            (clock-domain)
            (total-observations := (length existing))
            (causal-event-id := (or (latest-causal-event-id-for-subject existing-events evidence-id) ""))
            (digest := (.ref spec 'digest))
            (authenticates-evidence? := #f)
            (establishes-attribution? := #f)
            (grants-tool-execution? := #f)
            (action-authorized? := #f)
            (runtime-executed? := #f)))
       (prior
        (error "Conflicting discriminator observation identity already recorded in Journal"
               observation-id))
       (else
        (let* ((next-obs (append existing (list new-rec)))
               (next-pos (length existing-events))
               (parent-eids (causal-parent-ids-for-subject-at-vt existing-events evidence-id observed-valid-time))
               (causal-eid (string-append "ev:observation:" observation-id ":seq" (number->string next-pos)))
               (ev-rec (.o (kind := 'agentic-ai-lab.graph-engine.org-causal-event.v1)
                           (event-id := causal-eid)
                           (obligation-id := evidence-id)
                           (event-kind := 'observation)
                           (logical-position := next-pos)
                           (parent-ids := parent-eids)
                           (valid-time := observed-valid-time)
                           (knowledge-time := observed-knowledge-time)
                           (payload-id := (.ref spec 'digest))))
               (next-events (append existing-events (list ev-rec)))
               (wal-id (string-append "obs:" canonical-entry ":" observation-id ":" (.ref spec 'digest))))
          (journal-evidence! journal (string-append "obs:" canonical-entry ":" observation-id) new-rec)
          (journal-receive! journal wal-id new-rec)
          (journal-begin! journal wal-id)
          (journal-put! journal obs-key next-obs)
          (journal-put! journal causal-key next-events)
          (journal-commit! journal)
          (.o (recorded? := #t)
              (changed? := #t)
              (observation-id)
              (branch-id)
              (evidence-id)
              (observed-value)
              (proposer-role)
              (strong-witness? := strong?)
              (observed-valid-time)
              (observed-knowledge-time)
              (clock-domain)
              (total-observations := (length next-obs))
              (causal-event-id := causal-eid)
              (digest := (.ref spec 'digest))
              (authenticates-evidence? := #f)
              (establishes-attribution? := #f)
              (grants-tool-execution? := #f)
              (action-authorized? := #f)
              (runtime-executed? := #f))))))))

(def (load-journal-entry-evidence-reseal-records journal entry-path)
  (using (entry-path : :string)
    (if (not journal)
      '()
      (let ((canonical-entry (normalize-confined-org-path "" entry-path)))
        (journal-verify! journal)
        (let ((raw (journal-get journal (journal-evidence-reseals-state-key canonical-entry))))
          (if (list? raw) raw '()))))))

(def (load-journal-entry-evidence-reseals journal (entry-path : :string)) => :list
  (map (lambda (rec)
         (make-evidence-reseal
          (.ref rec 'reseal-id)
          (.ref rec 'evidence-id)
          subject-identity: (.ref rec 'subject-identity)
          resealed-valid-time: (.ref rec 'resealed-valid-time)
          resealed-knowledge-time: (.ref rec 'resealed-knowledge-time)
          clock-domain: (.ref rec 'clock-domain)
          proposer-role: (.ref rec 'proposer-role)
          observation-ref: (.ref rec 'observation-ref)))
       (load-journal-entry-evidence-reseal-records journal entry-path)))

(def (append-journal-entry-evidence-reseal!
      journal
      entry-path
      reseal-id
      evidence-id
      subject-identity: (subject-identity #f)
      resealed-valid-time: (resealed-valid-time 0)
      resealed-knowledge-time: (resealed-knowledge-time 0)
      clock-domain: (clock-domain +default-hypothesis-bitemporal-clock-domain+)
      proposer-role: (proposer-role 'observed-fact)
      observation-ref: (observation-ref "")
      base-evidence-seals: (base-evidence-seals '()))
  (let* ((spec (make-evidence-reseal
                reseal-id evidence-id
                subject-identity: subject-identity
                resealed-valid-time: resealed-valid-time
                resealed-knowledge-time: resealed-knowledge-time
                clock-domain: clock-domain
                proposer-role: proposer-role
                observation-ref: observation-ref))
         (subj (.ref spec 'subject-identity))
         (canonical-entry (normalize-confined-org-path "" entry-path))
         (rs-key (journal-evidence-reseals-state-key canonical-entry))
         (causal-key (journal-causal-events-state-key canonical-entry))
         (existing-recs (load-journal-entry-evidence-reseal-records journal canonical-entry))
         (existing-specs (load-journal-entry-evidence-reseals journal canonical-entry))
         (existing-events (load-journal-causal-events journal canonical-entry))
         (new-rec (.o (kind := 'agentic-ai-lab.graph-engine.journal-evidence-reseal.v1)
                      (entry-path := canonical-entry)
                      (reseal-id)
                      (evidence-id)
                      (subject-identity := subj)
                      (resealed-valid-time)
                      (resealed-knowledge-time)
                      (clock-domain)
                      (proposer-role)
                      (observation-ref)
                      (digest := (.ref spec 'digest))))
         (prior (let loop ((rest existing-recs))
                  (cond
                   ((null? rest) #f)
                   ((equal? (.ref (car rest) 'reseal-id) reseal-id) (car rest))
                   (else (loop (cdr rest)))))))
    (cond
     ((and prior
           (equal? (digest (list 'jrs.v1 prior)) (digest (list 'jrs.v1 new-rec))))
      ;; Still validate monotonicity/trust-floor fail-closed on idempotent replay.
      (validate-and-apply-evidence-reseals base-evidence-seals existing-specs)
      (.o (recorded? := #t)
          (changed? := #f)
          (reseal-id)
          (evidence-id)
          (subject-identity := subj)
          (resealed-valid-time)
          (resealed-knowledge-time)
          (clock-domain)
          (proposer-role)
          (observation-ref)
          (total-reseals := (length existing-recs))
          (causal-event-id := (or (latest-causal-event-id-for-subject existing-events subj) ""))
          (digest := (.ref spec 'digest))
          (authenticates-evidence? := #f)
          (establishes-attribution? := #f)
          (grants-tool-execution? := #f)
          (action-authorized? := #f)
          (runtime-executed? := #f)))
     (prior
      (error "Conflicting evidence re-seal identity already recorded in Journal" reseal-id))
     (else
      ;; Validate monotonicity + trust floor against base seals AND all prior WAL reseals!
      (validate-and-apply-evidence-reseals base-evidence-seals (append existing-specs (list spec)))
      (let* ((next-recs (append existing-recs (list new-rec)))
             (next-pos (length existing-events))
             (parent-eids (causal-parent-ids-for-subject-at-vt existing-events subj resealed-valid-time))
             (causal-eid (string-append "ev:reseal:" reseal-id ":seq" (number->string next-pos)))
             (ev-rec (.o (kind := 'agentic-ai-lab.graph-engine.org-causal-event.v1)
                         (event-id := causal-eid)
                         (obligation-id := subj)
                         (event-kind := 'evidence-reseal)
                         (logical-position := next-pos)
                         (parent-ids := parent-eids)
                         (valid-time := resealed-valid-time)
                         (knowledge-time := resealed-knowledge-time)
                         (payload-id := (.ref spec 'digest))))
             (next-events (append existing-events (list ev-rec)))
             (wal-id (string-append "rs:" canonical-entry ":" reseal-id ":" (.ref spec 'digest))))
        (journal-evidence! journal (string-append "rs:" canonical-entry ":" reseal-id) new-rec)
        (journal-receive! journal wal-id new-rec)
        (journal-begin! journal wal-id)
        (journal-put! journal rs-key next-recs)
        (journal-put! journal causal-key next-events)
        (journal-commit! journal)
        (.o (recorded? := #t)
            (changed? := #t)
            (reseal-id)
            (evidence-id)
            (subject-identity := subj)
            (resealed-valid-time)
            (resealed-knowledge-time)
            (clock-domain)
            (proposer-role)
            (observation-ref)
            (total-reseals := (length next-recs))
            (causal-event-id := causal-eid)
            (digest := (.ref spec 'digest))
            (authenticates-evidence? := #f)
            (establishes-attribution? := #f)
            (grants-tool-execution? := #f)
            (action-authorized? := #f)
            (runtime-executed? := #f)))))))

;;; ---------------------------------------------------------------------------
;;; Durable Append-Only Conflict Adjudication Log (Lean 4 Slice 82 / Stage 23)
;;; Requires `'signed-attestation` trust floor (rank >= 3) and exact match
;;; against an active observation conflict in WAL. NEVER deletes raw WAL
;;; observations.
;;; ---------------------------------------------------------------------------

(def (load-journal-entry-conflict-adjudication-records journal entry-path)
  (using (entry-path : :string)
    (if (not journal)
      '()
      (let ((canonical-entry (normalize-confined-org-path "" entry-path)))
        (journal-verify! journal)
        (let ((raw (journal-get journal (journal-conflict-adjudications-state-key canonical-entry))))
          (if (list? raw) raw '()))))))

(def (load-journal-entry-conflict-adjudications journal (entry-path : :string)) => :list
  (map (lambda (rec)
         (make-conflict-adjudication
          adjudication-id: (.ref rec 'adjudication-id)
          conflict-digest: (.ref rec 'conflict-digest)
          adjudicator-role: (.ref rec 'adjudicator-role)
          decision: (.ref rec 'decision)
          winning-observation-id: (.ref rec 'winning-observation-id)
          clock-domain: (.ref rec 'clock-domain)
          adjudicated-valid-time: (.ref rec 'adjudicated-valid-time)
          adjudicated-knowledge-time: (.ref rec 'adjudicated-knowledge-time)
          rationale: (.ref rec 'rationale)))
       (load-journal-entry-conflict-adjudication-records journal entry-path)))

(def (append-journal-entry-conflict-adjudication!
      journal
      entry-path
      adjudication-id
      conflict-digest
      adjudicator-role: (adjudicator-role 'signed-attestation)
      decision: (decision 'mark-inconclusive)
      winning-observation-id: (winning-observation-id "")
      clock-domain: (clock-domain +default-hypothesis-bitemporal-clock-domain+)
      adjudicated-valid-time: (adjudicated-valid-time 0)
      adjudicated-knowledge-time: (adjudicated-knowledge-time 0)
      rationale: (rationale ""))
  (let* ((spec (make-conflict-adjudication
                adjudication-id: adjudication-id
                conflict-digest: conflict-digest
                adjudicator-role: adjudicator-role
                decision: decision
                winning-observation-id: winning-observation-id
                clock-domain: clock-domain
                adjudicated-valid-time: adjudicated-valid-time
                adjudicated-knowledge-time: adjudicated-knowledge-time
                rationale: rationale))
         (canonical-entry (normalize-confined-org-path "" entry-path))
         (adj-key (journal-conflict-adjudications-state-key canonical-entry))
         (causal-key (journal-causal-events-state-key canonical-entry))
         (raw-obs (load-journal-entry-observations journal canonical-entry))
         (raw-reseals (load-journal-entry-evidence-reseals journal canonical-entry))
         (base-report (audit-and-reconcile-concurrent-observations-and-reseals
                       raw-obs raw-reseals query-clock-domain: clock-domain))
         (raw-conflicts (.ref base-report 'observation-conflicts))
         ;; Fail-closed validation: trust floor >= signed-attestation, exact
         ;; conflict-digest, clock-domain, and winning-observation-id membership.
         (matched-conflict (validate-conflict-adjudication spec raw-conflicts))
         (existing-recs (load-journal-entry-conflict-adjudication-records journal canonical-entry))
         (existing-specs (load-journal-entry-conflict-adjudications journal canonical-entry))
         (existing-events (load-journal-causal-events journal canonical-entry))
         (new-rec (.o (kind := 'agentic-ai-lab.graph-engine.journal-conflict-adjudication.v1)
                      (entry-path := canonical-entry)
                      (adjudication-id)
                      (conflict-digest)
                      (adjudicator-role)
                      (decision)
                      (winning-observation-id)
                      (clock-domain)
                      (adjudicated-valid-time)
                      (adjudicated-knowledge-time)
                      (rationale)
                      (branch-id := (.ref matched-conflict 'branch-id))
                      (digest := (.ref spec 'digest))))
         (prior (let loop ((rest existing-recs))
                  (cond
                   ((null? rest) #f)
                   ((equal? (.ref (car rest) 'adjudication-id) adjudication-id) (car rest))
                   (else (loop (cdr rest)))))))
    (cond
     ((and prior
           (equal? (digest (list 'jadj.v1 prior)) (digest (list 'jadj.v1 new-rec))))
      (reconcile-observations-with-adjudications
       raw-obs raw-reseals existing-specs query-clock-domain: clock-domain)
      (.o (recorded? := #t)
          (changed? := #f)
          (adjudication-id)
          (conflict-digest)
          (adjudicator-role)
          (decision)
          (winning-observation-id)
          (clock-domain)
          (adjudicated-valid-time)
          (adjudicated-knowledge-time)
          (rationale)
          (branch-id := (.ref matched-conflict 'branch-id))
          (total-adjudications := (length existing-recs))
          (raw-observation-count := (length raw-obs))
          (raw-history-preserved? := #t)
          (causal-event-id := (or (latest-causal-event-id-for-subject existing-events conflict-digest) ""))
          (digest := (.ref spec 'digest))
          (authenticates-evidence? := #f)
          (establishes-attribution? := #f)
          (grants-tool-execution? := #f)
          (action-authorized? := #f)
          (runtime-executed? := #f)))
     (prior
      (error "Conflicting adjudication identity already recorded in Journal" adjudication-id))
     (else
      ;; Validate full consistency across all prior adjudications BEFORE WAL commit!
      (reconcile-observations-with-adjudications
       raw-obs raw-reseals (append existing-specs (list spec))
       query-clock-domain: clock-domain)
      (let* ((next-recs (append existing-recs (list new-rec)))
             (next-pos (length existing-events))
             (parent-eids (causal-parent-ids-for-subject-at-vt
                           existing-events conflict-digest adjudicated-valid-time))
             (causal-eid (string-append "ev:adj:" adjudication-id ":seq" (number->string next-pos)))
             (ev-rec (.o (kind := 'agentic-ai-lab.graph-engine.org-causal-event.v1)
                         (event-id := causal-eid)
                         (obligation-id := conflict-digest)
                         (event-kind := 'conflict-adjudication)
                         (logical-position := next-pos)
                         (parent-ids := parent-eids)
                         (valid-time := adjudicated-valid-time)
                         (knowledge-time := adjudicated-knowledge-time)
                         (payload-id := (.ref spec 'digest))))
             (next-events (append existing-events (list ev-rec)))
             (wal-id (string-append "adj:" canonical-entry ":" adjudication-id ":" (.ref spec 'digest))))
        (journal-evidence! journal (string-append "adj:" canonical-entry ":" adjudication-id) new-rec)
        (journal-receive! journal wal-id new-rec)
        (journal-begin! journal wal-id)
        (journal-put! journal adj-key next-recs)
        (journal-put! journal causal-key next-events)
        (journal-commit! journal)
        (.o (recorded? := #t)
            (changed? := #t)
            (adjudication-id)
            (conflict-digest)
            (adjudicator-role)
            (decision)
            (winning-observation-id)
            (clock-domain)
            (adjudicated-valid-time)
            (adjudicated-knowledge-time)
            (rationale)
            (branch-id := (.ref matched-conflict 'branch-id))
            (total-adjudications := (length next-recs))
            (raw-observation-count := (length raw-obs))
            (raw-history-preserved? := #t)
            (causal-event-id := causal-eid)
            (digest := (.ref spec 'digest))
            (authenticates-evidence? := #f)
            (establishes-attribution? := #f)
            (grants-tool-execution? := #f)
            (action-authorized? := #f)
            (runtime-executed? := #f)))))))

;;; ---------------------------------------------------------------------------
;;; Durable Append-Only One-Shot Handoff Ticket Redemption Ledger
;;; (Lean 4 Slice 85 / Stage 26)
;;; Persists plain data records in SQLite WAL and rehydrates into full
;;; `RedemptionLedgerEntry.` POO prototypes. Never overwrites prior entries
;;; and writes ZERO WAL rows on idempotent replay or fail-closed rejection.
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

(def (append-journal-entry-handoff-redemption!
      journal
      (entry-path : :string)
      verdict
      receipt
      sealed-clock-domain: (sealed-clock-domain #f)
      approval-time: (approval-time 0))
  (let* ((canonical-entry (normalize-confined-org-path "" entry-path))
         (red-key (journal-handoff-redemptions-state-key canonical-entry))
         (causal-key (journal-causal-events-state-key canonical-entry))
         (existing-recs (load-journal-entry-handoff-redemption-records journal canonical-entry))
         (existing-entries (map journal-record->redemption-ledger-entry existing-recs))
         (res (redeem-handoff-ticket
               existing-entries verdict receipt
               sealed-clock-domain: sealed-clock-domain
               approval-time: approval-time)))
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

