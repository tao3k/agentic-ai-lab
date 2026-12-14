;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later
;;; Checkpoint/restore serialization and Org Query consumer enrollment &
;;; re-admission for the Context Session Host.
(import (only-in :clan/poo/object .o .ref .slot? object?)
        (only-in :tao3k/agentic-ai-lab/modules/session/funs-attempt
                 agentic-ai-lab-session-schedule
                 agentic-ai-lab-session-recover)
        (only-in :tao3k/agentic-ai-lab/modules/temporal-causality/evaluator/proof-host
                 agentic-ai-lab-temporal-proof-host-retained-digest
                 agentic-ai-lab-temporal-proof-host-source-snapshot
                 agentic-ai-lab-temporal-proof-host-refresh!)
        "funs-scope.ss" "funs-features.ss" "use-host.ss" "query-provider.ss"
        "session-host-state.ss" "session-host-propagation.ss")
(export context-host-checkpoint
        context-host-restore!
        context-host-enroll-query!
        context-host-refresh-query!)

(def (context-host-checkpoint host)
  (let (s (state host))
    (def (binding b)
      (and b (let ((registration-value (proof-binding-registration b))
                   (source-generation-value (proof-binding-source-generation b))
                   (state-generation-value (proof-binding-state-generation b))
                   (policy-generation-value (proof-binding-policy-generation b))
                   (policy-digest-value (proof-binding-policy-digest b)) (budget-value (proof-binding-budget b))
                   (digest-value (proof-binding-digest b)) (authority-value (proof-binding-authority b))
                   (parents-value (map parent (proof-binding-parents b))) (admission-value (proof-binding-admission b))
                   (source-snapshot-value (agentic-ai-lab-temporal-proof-host-source-snapshot (proof-binding-host b) (proof-binding-registration b)))
                   (original-value (agentic-ai-lab-temporal-proof-host-retained-digest (proof-binding-host b) (proof-binding-registration b))))
        (.o registration: registration-value source-generation: source-generation-value state-generation: state-generation-value
          policy-generation: policy-generation-value policy-digest: policy-digest-value budget: budget-value digest: digest-value
          authority: authority-value parents: parents-value original-proof: original-value admission: admission-value source-snapshot: source-snapshot-value
          query: (export-query (proof-binding-query b))))))
    (def (parent p)
      (using (p :- context-parent)
        (let ((sid (context-parent-session p)) (bound (binding (context-parent-binding p))))
        (.o session: sid binding: bound))))
    (let ((rows (map (lambda (id)
      (let* ((r (entry s id)) (b (hash-get (session-owner-state-proofs s) id))
             (id-value id) (generation-value (source-entry-generation r)) (source-value (source-entry-source r))
             (scope-value (source-entry-scope r)) (restriction-value (source-entry-restriction r))
             (memory-value (if (memq 'ai-agentic-context/memory (.ref (source-entry-projection r) 'feature-ids)) #t #f))
             (task-revision-value (source-entry-task-revision r)) (ids-value (source-entry-ids r))
             (grant-value (source-entry-grant-id r)) (grant-generation-value (source-entry-grant-generation r))
             (authority-value (source-entry-authority r)) (binding-value (binding b))
             (parents-value (map parent (or (hash-get (session-owner-state-parents s) id) '())))
             (task-value (copy-value (source-entry-task r))) (schedule-value (copy-value (source-entry-schedule r)))
             (terminals-value (map copy-value (owner-publication-terminals (source-entry-publication r))))
             (propagation-value (copy-value (owner-publication-propagation (source-entry-publication r)))))
        (.o identity: id-value generation: generation-value source: source-value scope: scope-value restriction: restriction-value
          memory?: memory-value task-revision: task-revision-value ids: ids-value grant: grant-value grant-generation: grant-generation-value
          authority: authority-value binding: binding-value parents: parents-value task: task-value schedule: schedule-value
          terminals: terminals-value propagation: propagation-value
          query: (export-query (source-entry-query r)))))
      (list-sort string<? (hash-keys (session-owner-state-entries s)))))
      (log-value (session-owner-state-propagation-log s)))
      (.o kind: 'context.owner-checkpoint.v1 entries: rows propagation-log: log-value))))
(def (context-host-restore! host checkpoint resolver (query-provider #f))
  (let* ((s (state host)) (versions (make-hash-table)) (rows (make-hash-table)))
    (unless (and (eq? (.ref checkpoint 'kind) 'context.owner-checkpoint.v1)
                 (<= (length (.ref checkpoint 'entries)) 128)) (error "Invalid Context checkpoint"))
    (define restored-query-owners (make-hash-table))
    (def (restore-query saved)
      (and saved
        (let* ((key (agentic-ai-lab-ai-agentic-context-digest
                     (map (lambda (cut) (.ref cut 'semantic-digest)) (.ref saved 'history))))
               (known (or query-provider (hash-get restored-query-owners key))))
          (let-values (((provider observed) (context-query-restore saved known)))
            ;; A catalog root is not a consumer's Query observation. Restoring
            ;; sources alone must never manufacture an admitted Context binding.
            (unless observed (error "Context consumer requires a Query observation"))
            (hash-put! restored-query-owners key provider)
            (make-query-binding provider observed)))))
    (def (binding value)
      (and value
        (or (hash-get versions (.ref value 'digest))
          (let* ((proof (resolver (.ref value 'registration)))
                 (original (agentic-ai-lab-temporal-proof-host-retained-digest proof (.ref value 'registration)))
                 (saved-source (.ref value 'source-snapshot))
                 (_ (agentic-ai-lab-temporal-proof-host-refresh! proof (.ref saved-source 'identity) (.ref saved-source 'generation)
                      (.ref saved-source 'program) (.ref saved-source 'journal)))
                 (parents (map parent (.ref value 'parents)))
                 (b (make-proof-binding proof (.ref value 'registration) (.ref value 'state-generation)
                    (.ref value 'policy-generation) (.ref value 'policy-digest) (.ref value 'budget)
                    (.ref value 'source-generation) (.ref value 'digest) parents (.ref value 'authority) (.ref value 'admission)
                    (restore-query (and (.slot? value 'query) (.ref value 'query))))))
            (unless (equal? original (.ref value 'original-proof)) (error "Recovered original proof mismatch"))
            (hash-put! versions (.ref value 'digest) b) b))))
    (def (parent p)
      (using (p :~ object?)
        (let (b (binding (.ref p 'binding)))
        (make-context-parent (.ref p 'session) b (proof-binding-parents b)))))
    (for-each (lambda (value)
      (let* ((b (binding (.ref value 'binding)))
             (qb (restore-query (and (.slot? value 'query) (.ref value 'query))))
             (memory? (.ref value 'memory?))
             (profile (begin
                        (unless (boolean? memory?) (error "invalid Context checkpoint memory flag"))
                        (context-profile-from-feature-ids
                          (if memory? '(ai-agentic-context/core ai-agentic-context/memory)
                            '(ai-agentic-context/core)))))
             (schedule (.ref value 'schedule))
             ;; Owner death alone is no terminal/isolation evidence.
             (recovered (if (.ref schedule 'active)
               (.ref (agentic-ai-lab-session-recover schedule (.ref schedule 'revision)) 'schedule) schedule)))
        (let-values (((projection task) (build-task (.ref value 'source) (.ref value 'scope) (.ref value 'restriction)
          profile (.ref value 'task-revision) (.ref value 'ids)
          (.ref value 'grant) (.ref value 'grant-generation) (and b (proof-binding-digest b)) qb)))
          (unless (equal? (.ref (.ref task 'input) 'digest) (.ref (.ref (.ref value 'task) 'input) 'digest))
            (error "Recovered Context source/input mismatch"))
          (hash-put! rows (.ref value 'identity)
            (make-source-entry (.ref value 'generation) (.ref value 'source) (.ref value 'scope) (.ref value 'restriction)
              profile (.ref value 'task-revision) (.ref value 'ids)
              projection task (make-owner-publication recovered (.ref value 'terminals) (.ref value 'propagation))
              (.ref value 'grant) (.ref value 'grant-generation) (.ref value 'authority) qb))
          (when b (hash-put! (session-owner-state-proofs s) (.ref value 'identity) b))
          (hash-put! (session-owner-state-parents s) (.ref value 'identity) (map parent (.ref value 'parents))))))
      (.ref checkpoint 'entries))
    (set! (session-owner-state-entries s) rows)
    (set! (session-owner-state-workers s) (make-hash-table-eq))
    (set! (session-owner-state-observations s) (make-hash-table-eq))
    (set! (session-owner-state-propagation-log s) (.ref checkpoint 'propagation-log))
    (agentic-ai-lab-ai-agentic-context-session-host-enable-propagation! host)))
(def (install-query-task! host row provider observed)
  (using (row : source-entry)
    (let* ((s (state host))
         (binding (make-query-binding provider observed)))
    (let-values (((projection task)
                  (build-task
                    (source-entry-source row)
                    (source-entry-scope row)
                    (source-entry-restriction row)
                    (source-entry-profile row)
                    (source-entry-task-revision row)
                    (source-entry-ids row)
                    (source-entry-grant-id row)
                    (source-entry-grant-generation row)
                    #f
                    binding)))
      ;; Register the mandatory source feed before publishing the new input.
      (when (session-owner-state-propagation-enabled? s)
        (ensure-query-observer! host provider))
      (set! (source-entry-query row) binding)
      (set! (source-entry-projection row) projection)
      (set! (source-entry-task row) task)))))

(def (context-host-enroll-query! host provider source-id query scope restriction
                                profile task-revision grant-id grant-generation)
  (let* ((s (state host))
         (scope-value (agentic-ai-lab-ai-agentic-context-scope-admit scope))
         (session-id (.ref scope-value 'session)))
    (check-query-owner! s provider)
    (unless (and (text? session-id) (text? grant-id)
                 (coordinate? grant-generation) (> grant-generation 0)
                 (not (hash-get (session-owner-state-entries s) session-id))
                 (< (hash-length (session-owner-state-entries s)) 128))
      (error "Invalid Query consumer enrollment"))
    ;; Source bytes are supplied by an admitted in-memory catalog, never opened
    ;; by this adapter. Consumer authority is checked before Query evaluation.
    (let* ((grant-view
             (agentic-ai-lab-context-use-host-observe
               (session-owner-state-grants s) (session-owner-state-policies s)
               grant-id grant-generation 'display))
           (contract (.ref (.ref grant-view 'grant) 'contract)))
      (unless (and (eq? (.ref grant-view 'decision) 'allowed)
                   (equal? (.ref contract 'actor) (.ref scope-value 'actor))
                   (equal? (.ref contract 'task) (.ref scope-value 'task)))
        (error "Query consumer requires current matching authority")))
    (let* ((observed (context-query-execute provider source-id query))
           (cut (.ref observed 'source-cut))
           (ids (.ref (context-query-lineage observed) 'org-ids))
           (binding (make-query-binding provider observed)))
      (unless (and (pair? ids) (query-current? binding))
        (error "Query requires a current nonempty Context selection"))
      (when (.ref cut 'session-identity)
        (unless (equal? (.ref cut 'session-identity) session-id)
          (error "Consumer Org Contract belongs to another Session")))
      (let-values (((projection task)
                    (build-task
                      (.ref cut 'source) scope-value restriction profile
                      task-revision ids grant-id grant-generation #f binding)))
        (let (row
                (make-source-entry
                  (.ref cut 'generation) (.ref cut 'source) scope-value
                  (.ref projection 'restriction) profile task-revision ids
                  projection task
                  (make-owner-publication (agentic-ai-lab-session-schedule session-id) '() #f)
                  (string-copy grant-id) grant-generation
                  (capture-authority s grant-id grant-generation) binding))
          (unless (observe-grant s row)
            (error "Query Context flow restriction denied"))
          ;; Every Task/anchor and subscriber is prepared before the sole row
          ;; publication. A subscription failure cannot leave a legacy unbound
          ;; input behind, even when the caller disabled the domain-proof gate.
          (when (session-owner-state-propagation-enabled? s)
            (ensure-query-observer! host provider)
            (ensure-authority-observers! host))
          (hash-put! (session-owner-state-entries s) session-id row)
          (view row #t 'query-enrolled #t))))))

;;; Re-admission updates Context input within the existing independent Session.
;;; Pending workers must first be reconciled; re-querying is not termination
;;; evidence and cannot erase an old Attempt obligation.
(def (context-host-refresh-query! host session-id revision generation query)
  (let* ((s (state host))
         (old (entry s session-id))
         (q (source-entry-query old))
         (schedule (source-entry-schedule old)))
    (unless (and q (owner-match old revision generation)
                 (eq? (.ref schedule 'status) 'idle)
                 (null? (.ref schedule 'obligations)))
      (error "Query re-admission requires a current idle Session"))
    (let* ((provider (query-binding-owner q))
           (source-id (.ref (.ref (query-binding-observation q) 'source-cut) 'identity))
           (observed (context-query-execute provider source-id query))
           (cut (.ref observed 'source-cut))
           (ids (.ref (context-query-lineage observed) 'org-ids)))
      (when (.ref cut 'session-identity)
        (unless (equal? (.ref cut 'session-identity)
                       (.ref (source-entry-scope old) 'session))
          (error "Consumer Org Contract cannot change Session during re-admission")))
      (unless (and (> (.ref cut 'generation) generation) (pair? ids))
        (error "Query re-admission requires a new source version and selected IDs"))
      (let (row
              (make-source-entry
                (.ref cut 'generation) (.ref cut 'source)
                (source-entry-scope old) (source-entry-restriction old)
                (source-entry-profile old) (source-entry-task-revision old)
                ids #f #f
                (make-owner-publication schedule
                  (owner-publication-terminals (source-entry-publication old)) #f)
                (source-entry-grant-id old) (source-entry-grant-generation old)
                (source-entry-authority old) #f))
        (install-query-task! host row provider observed)
        (unless (observe-grant s row)
          (error "Query re-admission requires a current grant"))
        (hash-remove! (session-owner-state-proofs s) session-id)
        (hash-put! (session-owner-state-entries s) session-id row)
        (view row #t 'query-readmitted #t)))))
