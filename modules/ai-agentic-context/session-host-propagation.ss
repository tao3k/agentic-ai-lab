;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later
;;; Source, authority, policy, and Org-Query reverse-dependency propagation
;;; observers for the Context Session Host.
(import (only-in :clan/poo/object .o .ref .slot? object?)
        (only-in :std/list/list find delete-duplicates/hash)
        (only-in :tao3k/agentic-ai-lab/modules/session/funs-attempt
                 agentic-ai-lab-session-recover)
        (only-in :tao3k/agentic-ai-lab/modules/temporal-causality/evaluator/proof-host
                 agentic-ai-lab-temporal-proof-host-watch!
                 agentic-ai-lab-temporal-proof-host-policy)
        (only-in :tao3k/agentic-ai-lab/modules/temporal-causality/truth-maintenance/objects
                 agentic-ai-lab-temporal-derivation)
        (only-in :tao3k/agentic-ai-lab/modules/temporal-causality/truth-maintenance/func
                 agentic-ai-lab-temporal-dependency-index
                 agentic-ai-lab-temporal-reverse-dependency-plan)
        (only-in :tao3k/agentic-ai-lab/modules/temporal-causality/truth-maintenance/support/policy-host
                 agentic-ai-lab-temporal-support-policy-host-watch!)
        (only-in :tao3k/agentic-ai-lab/modules/temporal-causality/truth-maintenance/support/policy
                 agentic-ai-lab-temporal-support-policy-status)
        "use-host.ss"
        "query-provider.ss"
        "session-host-state.ss")
(export agentic-ai-lab-ai-agentic-context-session-host-enable-propagation!
        agentic-ai-lab-ai-agentic-context-session-host-propagations
        ensure-source-observer!
        ensure-authority-observers!
        ensure-policy-observer!
        ensure-query-observer!)

(def (agentic-ai-lab-ai-agentic-context-session-host-enable-propagation! host) => :boolean
  (let ((s (state host)) (seen (make-hash-table-eq)))
    (def (visit binding)
      (using (binding :- proof-binding)
        (unless (hash-get seen binding)
        (hash-put! seen binding #t)
        (ensure-source-observer! host (proof-binding-host binding))
        (let-values (((policy-owner policy-id) (agentic-ai-lab-temporal-proof-host-policy
                       (proof-binding-host binding) (proof-binding-registration binding))))
          (ensure-policy-observer! host policy-owner))
        ;; Retired parent heads can still be required by current descendants.
        (for-each (lambda (parent) (visit (context-parent-binding parent))) (proof-binding-parents binding)))))
    (ensure-authority-observers! host)
    (for-each (lambda (row)
      (when (source-entry-query row)
        (ensure-query-observer! host (query-binding-owner (source-entry-query row)))))
      (hash-values (session-owner-state-entries s)))
    (for-each visit (hash-values (session-owner-state-proofs s)))
    (set! (session-owner-state-propagation-enabled? s) #t) #t))
(def (ensure-source-observer! host proof-host)
  (let (s (state host))
    (unless (hash-get (session-owner-state-watchers s) proof-host)
      (let (observer (.o kind: 'temporal.source-observer.v1
               .prepare: (lambda (self event) (prepare-propagation host proof-host event))))
        (agentic-ai-lab-temporal-proof-host-watch! proof-host observer)
        (hash-put! (session-owner-state-watchers s) proof-host observer)))))
(def (prepare-propagation host proof-host (event :~ object?))
  (let* ((s (state host)) (ids (list-sort string<? (hash-keys (session-owner-state-entries s))))
         (event-proofs (.ref event 'proof-identities))
         (old-cut (.ref event 'previous-cut)) (new-cut (.ref event 'revised-cut))
         (projection (.ref event 'previous-program)) (event-id (.ref event 'semantic-digest))
         (versions (make-hash-table)) (nodes '()) (bindings '()) (seen-bindings (make-hash-table-eq)))
    (unless (and (eq? (.ref event 'kind) 'temporal.source-change.v1) (.ref event 'inventory-complete?))
      (error "Context propagation requires complete selected support inventory"))
    (def (related? binding)
      (using (binding :- proof-binding)
        (if (and (eq? proof-host (proof-binding-host binding))
               (member (proof-binding-registration binding) event-proofs))
        #t #f)))
    (def (version! binding parents)
      (using ((binding :- proof-binding) (parents :- :list))
        (let (id (string-append "version:" (proof-binding-digest binding)))
        (unless (hash-get versions id)
          (hash-put! versions id #t)
          (let (parent-ids (map (lambda (parent) (version! (context-parent-binding parent) (context-parent-parents parent))) parents))
            (set! nodes (cons (agentic-ai-lab-temporal-derivation id old-cut projection "context"
              (if (related? binding) (list (proof-binding-registration binding)) '()) parent-ids) nodes)))
          (when (and (related? binding) (not (hash-get seen-bindings binding)))
            (hash-put! seen-bindings binding #t) (set! bindings (cons binding bindings)))) id)))
    (def (consumer-id id) (using (id :- :string)
        (string-append "consumer:" id)))
    (for-each (lambda (id)
      (let* ((binding (hash-get (session-owner-state-proofs s) id))
             (parents (if binding (proof-binding-parents binding)
                        (or (hash-get (session-owner-state-parents s) id) '())))
             (dependencies (if binding (list (version! binding parents))
               (map (lambda (parent) (version! (context-parent-binding parent) (context-parent-parents parent))) parents))))
        (set! nodes (cons (agentic-ai-lab-temporal-derivation (consumer-id id) old-cut projection "context" '() dependencies) nodes)))) ids)
    (let* ((index (agentic-ai-lab-temporal-dependency-index "context-versions-and-consumers" old-cut projection #t nodes))
           (stale (map proof-binding-registration (filter (lambda (b)
                    (not (= (.ref event 'previous-generation) (proof-binding-state-generation b)))) bindings)))
           (roots (delete-duplicates/hash (append (.ref event 'affected-proofs) stale)))
           ;; Event identity is the revised ROUTING projection, not a replacement
           ;; program digest. This also routes a generation-only owner advance.
           (plan (agentic-ai-lab-temporal-reverse-dependency-plan index new-cut event-id roots))
           (all-plan (agentic-ai-lab-temporal-reverse-dependency-plan index new-cut event-id event-proofs))
           (affected (filter (lambda (id) (member (consumer-id id) (.ref plan 'affected-conclusion-identities))) ids))
           (related (filter (lambda (id) (member (consumer-id id) (.ref all-plan 'affected-conclusion-identities))) ids)))
      (when (> (+ (length (session-owner-state-propagation-log s)) (length related)) 128)
        (error "Context propagation receipt capacity"))
      (.o kind: 'temporal.source-propagation-batch.v1
        .publish!: (lambda (self) (publish-propagation! host event related affected (.ref index 'semantic-digest) bindings))))))
(def (publish-propagation! host (event-value :~ object?) (related : :list) (affected : :list) (index-digest : :string) (bindings : :list)) => :boolean
  (let* ((s (state host)) (event-id (.ref event-value 'semantic-digest))
         (ids (list-sort string<? (delete-duplicates/hash (append related affected))))
         (plans (map (lambda (id)
            (let* ((row (entry s id)) (old (source-entry-publication row))
                   (previous (owner-publication-propagation old))
                   (schedule (owner-publication-schedule old))
                   (hit? (if (member id affected) #t #f))
                   (same? (and previous (equal? (.ref previous 'event) event-id)))
                   (proposal (and hit? (not same?) (.ref schedule 'active)
                               (agentic-ai-lab-session-recover schedule (.ref schedule 'revision))))
                   (next (if proposal (.ref proposal 'schedule) schedule)))
              (when (and proposal (not (.ref proposal 'accepted?))) (error "Propagation fencing exhausted"))
              (let* ((receipt (.o kind: 'agentic-ai-lab.ai-agentic-context.propagation.v1
                        event: (string-copy event-id) source: (string-copy (.ref event-value 'source))
                        previous-cut: (string-copy (.ref event-value 'previous-cut)) revised-cut: (string-copy (.ref event-value 'revised-cut))
                        previous-program: (string-copy (.ref event-value 'previous-program)) revised-program: (string-copy (.ref event-value 'revised-program))
                        generation: (.ref event-value 'generation) changed-subjects: (map string-copy (.ref event-value 'changed-subjects))
                        proof-index: (string-copy (.ref event-value 'index-digest)) context-index: (string-copy index-digest)
                        affected-contexts: (map string-copy affected) affected?: hit?
                        invalidated?: (if (or hit? (row-invalidated? row)) #t #f)
                        previous-revision: (.ref schedule 'revision) revision: (.ref next 'revision)))
                     (owned (copy-value (if same? previous receipt)))
                     (publication (if same? old (make-owner-publication next (owner-publication-terminals old) owned))))
                (list row publication id #f owned)))) ids)))
    ;; Compute every row first. Retries rebase on actual cancellation/recovery /
    ;; cleanup state; they never overwrite a newer terminal or restore old allow.
    (for-each (lambda (plan)
      (set! (source-entry-publication (car plan)) (cadr plan))) plans)
    (for-each (lambda (binding) (set! (proof-binding-state-generation binding) (.ref event-value 'generation))) bindings)
    (unless (find (lambda (receipt) (equal? (.ref receipt 'event) event-id)) (session-owner-state-propagation-log s))
      (set! (session-owner-state-propagation-log s)
        (append (map (lambda (plan) (list-ref plan 4)) plans) (session-owner-state-propagation-log s))))
    #t))
(def (agentic-ai-lab-ai-agentic-context-session-host-propagations host) => :list
  (map copy-value (reverse (session-owner-state-propagation-log (state host)))))
(def (ensure-authority-observers! host)
  (let* ((s (state host)) (owner (session-owner-state-grants s)))
    (unless (hash-get (session-owner-state-watchers s) owner)
      (let (observer (.o kind: 'temporal.source-observer.v1
          .prepare: (lambda (self event) (prepare-authority-propagation host owner event))))
        (agentic-ai-lab-context-use-host-watch! owner observer)
        (hash-put! (session-owner-state-watchers s) owner observer)))
    (ensure-policy-observer! host (session-owner-state-policies s))))
(def (ensure-policy-observer! host owner)
  (let (s (state host))
    (unless (hash-get (session-owner-state-watchers s) owner)
      (let (observer (.o kind: 'temporal.source-observer.v1
          .prepare: (lambda (self event) (prepare-authority-propagation host owner event))))
        (agentic-ai-lab-temporal-support-policy-host-watch! owner observer)
        (hash-put! (session-owner-state-watchers s) owner observer)))))
(def (prepare-authority-propagation host authority-owner (event-value :~ object?))
  (let* ((s (state host)) (ids (list-sort string<? (hash-keys (session-owner-state-entries s))))
         (old-cut (.ref event-value 'previous-cut)) (projection (.ref event-value 'previous-program))
         (kind-value (.ref event-value 'authority-kind)) (identity-value (.ref event-value 'identity))
         (revised (.ref event-value 'revised)) (versions (make-hash-table)) (nodes '()))
    (unless (eq? (.ref event-value 'kind) 'temporal.authority-change.v1) (error "Invalid authority event"))
    (def (use-hit? captured)
      (using (captured :- :list)
        (case kind-value
        ((grant) (and (eq? authority-owner (session-owner-state-grants s))
                      (equal? identity-value (car captured))
                      (not (= (cadr captured) (.ref revised 'generation)))))
        ((policy) (and (eq? authority-owner (session-owner-state-policies s))
                       (equal? identity-value (list-ref captured 2))
                       (not (eq? (agentic-ai-lab-temporal-support-policy-status
                         (.ref revised 'policy) (list-ref captured 3) (.ref revised 'effective-at)) 'applicable))))
        (else (error "Unknown authority event kind")))))
    (def (proof-hit? binding)
      (using (binding :- proof-binding)
        (if (and (eq? kind-value 'policy)
               (let-values (((policy-owner policy-id) (agentic-ai-lab-temporal-proof-host-policy
                              (proof-binding-host binding) (proof-binding-registration binding))))
                 (and (eq? policy-owner authority-owner) (equal? policy-id identity-value)
                      (not (= (proof-binding-policy-generation binding) (.ref revised 'generation))))))
        #t #f)))
    (def (version! binding)
      (using (binding :- proof-binding)
        (let (id (string-append "version:" (proof-binding-digest binding)))
        (unless (hash-get versions id)
          (hash-put! versions id #t)
          (let ((parents (map (lambda (p) (version! (context-parent-binding p))) (proof-binding-parents binding)))
                (hit? (or (use-hit? (proof-binding-authority binding)) (proof-hit? binding))))
            (set! nodes (cons (agentic-ai-lab-temporal-derivation id old-cut projection "authority"
              (if hit? '("authority-root") '()) parents) nodes)))) id)))
    (for-each (lambda (id)
      (let* ((row (entry s id)) (binding (hash-get (session-owner-state-proofs s) id))
             (parents (if binding (list (version! binding))
               (map (lambda (p) (version! (context-parent-binding p)))
                 (or (hash-get (session-owner-state-parents s) id) '())))))
        (set! nodes (cons (agentic-ai-lab-temporal-derivation (string-append "consumer:" id) old-cut projection
          "authority" (if (use-hit? (source-entry-authority row)) '("authority-root") '()) parents) nodes)))) ids)
    (let* ((index (agentic-ai-lab-temporal-dependency-index "authority-context-versions" old-cut projection #t nodes))
           (plan (agentic-ai-lab-temporal-reverse-dependency-plan index (.ref event-value 'revised-cut)
                   (.ref event-value 'semantic-digest) '("authority-root")))
           (affected (filter (lambda (id) (member (string-append "consumer:" id)
                        (.ref plan 'affected-conclusion-identities))) ids))
           (related (if (pair? affected) ids '())))
      (when (> (+ (length related) (length (session-owner-state-propagation-log s))) 128)
        (error "Context authority receipt capacity"))
      (.o kind: 'temporal.source-propagation-batch.v1
          .publish!: (lambda (self)
            (publish-propagation! host event-value related affected (.ref index 'semantic-digest) '()))))))
(def (ensure-query-observer! host provider)
  (let (s (state host))
    (unless (hash-get (session-owner-state-watchers s) provider)
      (let (observer
              (.o kind: 'temporal.source-observer.v1
                  .prepare:
                  (lambda (self event)
                    (prepare-query-propagation host provider event))))
        (context-query-watch! provider observer)
        (hash-put! (session-owner-state-watchers s) provider observer)))))

;;; Build the real reverse-dependency inventory over captured Context versions,
;;; not merely over current Session labels. A consumer of a recalled parent
;;; version stays linked to that version even when its own source is different.
(def (prepare-query-propagation host provider (event :~ object?))
  (let* ((s (state host))
         (ids (list-sort string<? (hash-keys (session-owner-state-entries s))))
         (old-cut (.ref event 'previous-cut))
         (projection (.ref event 'previous-program))
         (source-id (.ref event 'identity))
         (versions (make-hash-table))
         (nodes '()))
    (unless (eq? (.ref event 'authority-kind) 'org-source)
      (error "Expected an Org source event"))
    (def (hit? q) => :boolean
      (if (and q
               (eq? provider (query-binding-owner q))
               (equal? source-id
                 (.ref (.ref (query-binding-observation q) 'source-cut) 'identity)))
        #t #f))
    (def (version! binding)
      (using (binding :- proof-binding)
        (let (id (string-append "version:" (proof-binding-digest binding)))
        (unless (hash-get versions id)
          (hash-put! versions id #t)
          (let (parents
                  (map
                    (lambda (p) (version! (context-parent-binding p)))
                    (proof-binding-parents binding)))
            (set! nodes
              (cons
                (agentic-ai-lab-temporal-derivation
                  id old-cut projection "org-query-version"
                  (if (hit? (proof-binding-query binding)) '("org-source-root") '())
                  parents)
                nodes))))
        id)))
    (for-each
      (lambda (id)
        (let* ((row (entry s id))
               (binding (hash-get (session-owner-state-proofs s) id))
               (parents
                 (if binding
                   (list (version! binding))
                   (map
                     (lambda (p) (version! (context-parent-binding p)))
                     (or (hash-get (session-owner-state-parents s) id) '())))))
          (set! nodes
            (cons
              (agentic-ai-lab-temporal-derivation
                (string-append "consumer:" id) old-cut projection
                "org-query-consumer"
                (if (hit? (source-entry-query row)) '("org-source-root") '())
                parents)
              nodes))))
      ids)
    (let* ((index
             (agentic-ai-lab-temporal-dependency-index
               "org-query-versions" old-cut projection #t nodes))
           (plan
             (agentic-ai-lab-temporal-reverse-dependency-plan
               index (.ref event 'revised-cut) (.ref event 'semantic-digest)
               '("org-source-root")))
           (affected
             (filter
               (lambda (id)
                 (member (string-append "consumer:" id)
                   (.ref plan 'affected-conclusion-identities)))
               ids)))
      (when (> (+ (length ids) (length (session-owner-state-propagation-log s))) 128)
        (error "Query propagation receipt capacity"))
      (.o kind: 'temporal.source-propagation-batch.v1
          .publish!:
          (lambda (self)
            (publish-propagation!
              host event (if (pair? affected) ids '()) affected
              (.ref index 'semantic-digest) '()))))))
