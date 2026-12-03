;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later
;;; Explicit in-process coordinator. Its serialized owner enrolls source snapshots.
;;; Local claim publication is neither provider disclosure nor MRR/Data admission.
(import (only-in :clan/poo/object .o .ref .slot? object?)
        (only-in :std/list/list every find delete-duplicates/hash)
        (only-in :tao3k/agentic-ai-lab/modules/session/funs-attempt
                 agentic-ai-lab-session-schedule
                 agentic-ai-lab-session-claim agentic-ai-lab-session-recover
                 agentic-ai-lab-session-complete agentic-ai-lab-session-reconcile
                 agentic-ai-lab-session-close)
        (only-in :tao3k/agentic-ai-lab/modules/temporal-causality/evaluator/proof-host
                 agentic-ai-lab-temporal-proof-host-policy)
        "funs-scope.ss" "funs-features.ss" "query-provider.ss"
        "session-host-state.ss" "session-host-propagation.ss" "session-host-checkpoint.ss")
(export agentic-ai-lab-ai-agentic-context-session-host
        agentic-ai-lab-ai-agentic-context-session-host-enroll!
        agentic-ai-lab-ai-agentic-context-session-host-refresh!
        agentic-ai-lab-ai-agentic-context-session-host-current
        agentic-ai-lab-ai-agentic-context-session-host-claim!
        agentic-ai-lab-ai-agentic-context-session-host-observe
        agentic-ai-lab-ai-agentic-context-session-host-require-proof!
        agentic-ai-lab-ai-agentic-context-session-host-revalidate!
        agentic-ai-lab-ai-agentic-context-session-host-attach-worker!
        agentic-ai-lab-ai-agentic-context-session-host-observe-worker!
        agentic-ai-lab-ai-agentic-context-session-host-commit-result!
        agentic-ai-lab-ai-agentic-context-session-host-cancel!
        agentic-ai-lab-ai-agentic-context-session-host-recover!
        agentic-ai-lab-ai-agentic-context-session-host-reconcile!
        agentic-ai-lab-ai-agentic-context-session-host-close!
        agentic-ai-lab-ai-agentic-context-session-host-outcomes
        agentic-ai-lab-ai-agentic-context-session-host-enable-propagation!
        agentic-ai-lab-ai-agentic-context-session-host-depend-on!
        agentic-ai-lab-ai-agentic-context-session-host-propagations
        context-host-dispose! context-host-disposed? context-host-subscription-count
        context-host-checkpoint context-host-session? context-host-restore! context-host-query-provider context-observation-evidence
        context-host-enroll-query! context-host-refresh-query!)

(def (agentic-ai-lab-ai-agentic-context-session-host-enroll! host source-generation source scope restriction profile
                                                      task-revision ids grant-id grant-generation)
  (unless (and (coordinate? source-generation) (string? source) (text? grant-id)
               (coordinate? grant-generation) (> grant-generation 0)) (error "Invalid Session source enrollment"))
  (let* ((runtime-value (state host)) (scope-value (agentic-ai-lab-ai-agentic-context-scope-admit scope))
         (session-value (.ref scope-value 'session)) (source-value (string-copy source))
         (ids-value (map string-copy ids)) (grant-value (string-copy grant-id)))
    (unless (and (text? session-value) (not (hash-get (session-owner-state-entries runtime-value) session-value))
                 (< (hash-length (session-owner-state-entries runtime-value)) 128)) (error "Session enrollment conflict or capacity"))
    (let-values (((projection-value task-value) (build-task source-value scope-value restriction profile
                         task-revision ids-value grant-value grant-generation)))
      (let (row (make-source-entry source-generation source-value scope-value
                       (.ref projection-value 'restriction)
                       (context-profile-from-feature-ids (.ref projection-value 'feature-ids)) task-revision ids-value projection-value task-value
                       (make-owner-publication (agentic-ai-lab-session-schedule session-value) '() #f) grant-value grant-generation
                       (capture-authority runtime-value grant-value grant-generation) #f))
        (unless (observe-grant runtime-value row) (error "Session enrollment requires current matching registered grant"))
        (when (session-owner-state-propagation-enabled? runtime-value)
          (ensure-authority-observers! host))
        (hash-put! (session-owner-state-entries runtime-value) session-value row)
        (view row #t 'enrolled #t)))))
(def (agentic-ai-lab-ai-agentic-context-session-host-current host session-id)
  (view (entry (state host) session-id) #t 'current #f))
(def (agentic-ai-lab-ai-agentic-context-session-host-refresh! host session-id expected-source-generation
                                                      new-source-generation source new-scope)
  (let* ((runtime-value (state host)) (old (entry runtime-value session-id))
         (scope-value (agentic-ai-lab-ai-agentic-context-scope-admit new-scope)))
    (when (source-entry-query old)
      (error "Provider-backed Context requires explicit Query re-admission"))
    (unless (and (equal? expected-source-generation (source-entry-generation old))
                 (coordinate? new-source-generation) (> new-source-generation expected-source-generation)
                 (string? source)) (error "Stale or invalid source revision"))
    (unless (every (lambda (key) (equal? (.ref scope-value key) (.ref (source-entry-scope old) key)))
                '(bundle organization epoch project worktree actor task destination session turn))
      (error "Source refresh cannot retarget consumer Scope"))
    (let* ((source-value (string-copy source))
           (schedule-value (source-entry-schedule old))
           (recovery (and (.ref schedule-value 'active)
                      (agentic-ai-lab-session-recover schedule-value (.ref schedule-value 'revision)))))
      (when (and recovery (not (.ref recovery 'accepted?))) (error "Recovery coordinate exhausted; source refresh refused"))
      ;; Source removal/invalidity must invalidate old input, even when no new Task can be constructed.
      (let-values (((projection-value task-value)
        (with-catch (lambda (exception) (values #f #f))
          (lambda () (build-task source-value scope-value (source-entry-restriction old) (source-entry-profile old)
                           (source-entry-task-revision old) (source-entry-ids old)
                           (source-entry-grant-id old) (source-entry-grant-generation old))))))
        (let (row (make-source-entry new-source-generation source-value scope-value
                         (source-entry-restriction old) (source-entry-profile old)
                         (source-entry-task-revision old) (source-entry-ids old) projection-value task-value
                         (make-owner-publication (if recovery (.ref recovery 'schedule) schedule-value)
                           (owner-publication-terminals (source-entry-publication old))
                           (owner-publication-propagation (source-entry-publication old)))
                         (source-entry-grant-id old) (source-entry-grant-generation old) (source-entry-authority old) #f))
          (hash-put! (session-owner-state-entries runtime-value) session-id row)
          (view row #t (if task-value 'source-refreshed 'source-blocked) #t))))))
(def (agentic-ai-lab-ai-agentic-context-session-host-observe host session-id expected-revision expected-source-generation)
  (let* ((runtime-value (state host)) (row (entry runtime-value session-id)))
    (cond ((not (equal? expected-revision (.ref (source-entry-schedule row) 'revision))) (view row #f 'stale-revision #f))
          ((not (equal? expected-source-generation (source-entry-generation row))) (view row #f 'stale-source #f))
          ((row-invalidated? row) (view row #f 'context-invalidated #f))
          ((not (source-entry-task row)) (view row #f 'source-blocked #f))
          ((not (query-current? (source-entry-query row)))
           (view row #f 'context-query-denied #f))
          ((not (bound-parents-current? runtime-value session-id)) (view row #f 'context-dependency-denied #f))
          ((not (observe-proof runtime-value row session-id)) (view row #f 'temporal-proof-denied #f))
          ((not (observe-grant runtime-value row)) (view row #f 'current-grant-denied #f))
          (else (view row #t 'current-input-eligible #f)))))
(def (agentic-ai-lab-ai-agentic-context-session-host-claim! host session-id expected-revision expected-source-generation
                                                    attempt-id request-id)
  (let* ((runtime-value (state host)) (row (entry runtime-value session-id))
         (observed (agentic-ai-lab-ai-agentic-context-session-host-observe host session-id expected-revision expected-source-generation)))
    (if (not (.ref observed 'accepted?)) observed
      (let (proposal (agentic-ai-lab-session-claim (source-entry-schedule row) expected-revision (source-entry-task row)
                        attempt-id request-id (.ref (source-entry-scope row) 'turn)))
        (if (not (.ref proposal 'accepted?)) (view row #f (.ref proposal 'reason) #f)
          (begin (publish-schedule! row (.ref proposal 'schedule))
                 (view row #t 'claim-published #t)))))))
(def (agentic-ai-lab-ai-agentic-context-session-host-require-proof! host session-id expected-revision
        expected-source-generation proof-host registration state-generation policy-generation policy-digest budget)
  (unless (and (text? registration) (text? policy-digest) (coordinate? state-generation)
               (coordinate? policy-generation) (exact-integer? budget) (<= 0 budget 4096))
    (error "Invalid Context proof requirement"))
  (let* ((runtime-value (state host)) (row (entry runtime-value session-id))
         (schedule-value (source-entry-schedule row)))
    (unless (and (parents-current? runtime-value session-id) (= expected-revision (.ref schedule-value 'revision))
                 (= expected-source-generation (source-entry-generation row))
                 (eq? (.ref schedule-value 'status) 'idle) (source-entry-task row)
                 (observe-grant runtime-value row)
                 (query-current? (source-entry-query row)))
      (error "Proof binding requires current idle Session input"))
    (let* ((binding (make-proof-binding proof-host (string-copy registration) state-generation
                      policy-generation (string-copy policy-digest) budget expected-source-generation #f
                      (or (hash-get (session-owner-state-parents runtime-value) session-id) '())
                      (source-entry-authority row) #f (source-entry-query row)))
           (applicability (current-proof binding)))
      (unless (.ref applicability 'current?) (error "Context requires current original Temporal proof"))
      (set! (proof-binding-admission binding) applicability)
      (set! (proof-binding-digest binding)
        (agentic-ai-lab-ai-agentic-context-digest (list 'context-temporal-binding-v1
          (.ref (source-entry-scope row) 'semantic-digest) expected-source-generation
          (.ref (.ref (source-entry-task row) 'input) 'digest)
          (.ref applicability 'semantic-digest) (proof-binding-authority binding)
          (map (lambda (parent) (proof-binding-digest (context-parent-binding parent)))
            (or (hash-get (session-owner-state-parents runtime-value) session-id) '())))))
      (let-values (((projection-value task-value)
        (build-task (source-entry-source row) (source-entry-scope row) (source-entry-restriction row)
          (source-entry-profile row) (source-entry-task-revision row) (source-entry-ids row)
          (source-entry-grant-id row) (source-entry-grant-generation row) (proof-binding-digest binding)
          (source-entry-query row))))
        (let (fence (agentic-ai-lab-session-recover schedule-value expected-revision))
          (unless (.ref fence 'accepted?) (error "Proof binding coordinate exhausted"))
          ;; Enroll the mandatory source feed BEFORE publishing any input/head.
          ;; Capacity/pending failures must leave the old Context untouched.
          (when (session-owner-state-propagation-enabled? runtime-value)
            (ensure-source-observer! host proof-host)
            (let-values (((policy-owner policy-id) (agentic-ai-lab-temporal-proof-host-policy proof-host registration)))
              (ensure-policy-observer! host policy-owner)))
          (hash-put! (session-owner-state-proofs runtime-value) (string-copy session-id) binding)
          (set! (source-entry-projection row) projection-value)
          (set! (source-entry-task row) task-value)
          (set! (source-entry-publication row)
            (make-owner-publication (.ref fence 'schedule)
              (owner-publication-terminals (source-entry-publication row)) #f))
          (view row #t 'proof-bound #t))))))
(def (agentic-ai-lab-ai-agentic-context-session-host-revalidate! host session-id expected-revision expected-source-generation)
  (let* ((runtime-value (state host)) (row (entry runtime-value session-id))
         (observed (agentic-ai-lab-ai-agentic-context-session-host-observe host session-id expected-revision expected-source-generation)))
    (if (and (memq (.ref observed 'reason) '(temporal-proof-denied current-grant-denied source-blocked context-dependency-denied))
             (.ref (source-entry-schedule row) 'active))
      (let (fence (agentic-ai-lab-session-recover (source-entry-schedule row) expected-revision))
        (unless (.ref fence 'accepted?) (error "Invalidation coordinate exhausted"))
        (publish-schedule! row (.ref fence 'schedule))
        (view row #f (.ref observed 'reason) #t))
      observed)))
(def (worker-for runtime-value token session-id)
  (using (runtime-value : session-owner-state)
    (let (worker (hash-get (session-owner-state-workers runtime-value) token))
    (unless (and worker (equal? session-id (host-worker-session worker)))
      (error "Unknown or foreign runtime worker capability"))
    (using (worker : host-worker) worker))))
(def (observation-for runtime-value token session-id)
  (using (runtime-value : session-owner-state)
    (let (observation (hash-get (session-owner-state-observations runtime-value) token))
    (unless (and observation (equal? session-id (host-worker-session (runtime-observation-worker observation))))
      (error "Unknown or foreign runtime observation capability"))
    (using (observation : runtime-observation) observation))))
(def (agentic-ai-lab-ai-agentic-context-session-host-attach-worker! host session-id revision generation endpoint)
  (let* ((runtime-value (state host)) (row (entry runtime-value session-id))
         (schedule (source-entry-schedule row)) (attempt (.ref schedule 'active)))
    (unless (and (owner-match row revision generation) attempt (thread? endpoint)
                 (not (eq? endpoint (current-thread)))
                 (bound-parents-current? runtime-value session-id)
                 (query-current? (source-entry-query row))
                 (observe-proof runtime-value row session-id) (observe-grant runtime-value row)
                 (< (hash-length (session-owner-state-workers runtime-value)) 128))
      (error "Runtime worker enrollment requires exact active current input"))
    (when (find (lambda (w) (or (eq? endpoint (host-worker-thread w))
                     (and (equal? session-id (host-worker-session w))
                          (equal? (.ref attempt 'identity) (.ref (host-worker-attempt w) 'identity)))))
                (hash-values (session-owner-state-workers runtime-value)))
      (error "Runtime endpoint or Attempt already enrolled"))
    (let ((token (.o kind: 'agentic-ai-lab.ai-agentic-context.worker-capability.v1))
          (worker (let* ((binding (hash-get (session-owner-state-proofs runtime-value) session-id))
                         (proof (and binding (current-proof binding))))
                    (make-host-worker (string-copy session-id) (copy-value attempt) generation
                      (binding-digest runtime-value session-id)
                      (and binding (string-copy (proof-binding-registration binding)))
                      (and proof (string-copy (.ref proof 'proof-digest))) endpoint #f 'running
                      (and (source-entry-query row)
                        (context-query-lineage (query-binding-observation (source-entry-query row))))))))
      (hash-put! (session-owner-state-workers runtime-value) token worker) token)))
(def (agentic-ai-lab-ai-agentic-context-session-host-observe-worker! host session-id worker-token)
  (let* ((runtime-value (state host)) (worker (worker-for runtime-value worker-token session-id)))
    (or (host-worker-observation worker)
      (let* ((pending (list 'host-worker-pending))
             ;; Nonblocking actual join: a timeout never issues a terminal seal.
             (payload (thread-join! (host-worker-thread worker) 0 pending)))
        (if (eq? pending payload) #f
          (begin
            (unless (and (string? payload) (<= (string-length payload) 65536))
              (error "Runtime worker result requires bounded immutable text"))
            (let ((token (.o kind: 'agentic-ai-lab.ai-agentic-context.observation-capability.v1))
                  (observation (make-runtime-observation worker (string-copy payload))))
              (hash-put! (session-owner-state-observations runtime-value) token observation)
              (set! (host-worker-observation worker) token) token)))))))
(def (terminal-publication! runtime-value row session-id observation proposal outcome-value applicability)
  (using ((runtime-value : session-owner-state) (row : source-entry) (session-id : :string) (observation : runtime-observation) (proposal :~ object?) (outcome-value : :symbol))
    (let* ((worker (runtime-observation-worker observation)) (attempt-value (host-worker-attempt worker))
         (schedule (.ref proposal 'schedule))
         (terminal-value (.o kind: 'agentic-ai-lab.ai-agentic-context.terminal.v1
           session: (string-copy session-id) attempt: (string-copy (.ref attempt-value 'identity))
           generation: (.ref attempt-value 'generation) request: (string-copy (.ref attempt-value 'request))
           input-digest: (string-copy (.ref (.ref attempt-value 'input) 'digest))
           source-generation: (host-worker-source-generation worker)
           query-lineage: (host-worker-query worker)
           proof-binding: (host-worker-proof-digest worker)
           proof-registration: (host-worker-registration worker)
           proof-digest: (host-worker-original-proof worker)
           applicability-digest: (and applicability (string-copy (.ref applicability 'semantic-digest)))
           proof-state-generation: (and applicability (.ref applicability 'state-generation))
           proof-state-digest: (and applicability (string-copy (.ref applicability 'current-state-digest)))
           support-guard: (and applicability (string-copy (.ref (.ref applicability 'guard) 'semantic-digest)))
           support-evaluation: (and applicability (string-copy (.ref (.ref (.ref applicability 'guard) 'evaluation) 'semantic-digest)))
           support-program: (and applicability (string-copy (.ref (.ref (.ref applicability 'guard) 'evaluation) 'program-digest)))
           journal-cut: (and applicability (string-copy (.ref (.ref (.ref applicability 'guard) 'evaluation) 'cut-digest)))
           journal-projection: (and applicability (string-copy (.ref (.ref (.ref applicability 'guard) 'evaluation) 'projection-digest)))
           policy-digest: (and applicability (string-copy (.ref (.ref applicability 'guard) 'policy-digest)))
           grant-id: (string-copy (source-entry-grant-id row)) grant-generation: (source-entry-grant-generation row)
           purpose: 'display destination: (string-copy (.ref (source-entry-scope row) 'destination))
           propagation-event: (let (p (owner-publication-propagation (source-entry-publication row)))
                                (and p (string-copy (.ref p 'event))))
           revision: (.ref schedule 'revision) outcome: outcome-value
           payload: (string-copy (runtime-observation-payload observation))))
         ;; Force and copy the closed POO schema before the state pointer changes.
         (terminal-snapshot (copy-value terminal-value))
         (publication (make-owner-publication schedule
                        (cons terminal-value (owner-publication-terminals (source-entry-publication row)))
                        (owner-publication-propagation (source-entry-publication row)))))
    ;; Everything above is checked/allocated before the one-pointer owner CAS.
    ;; No caller callback, foreign I/O, yield or receipt resolver follows the guard.
    (set! (source-entry-publication row) publication)
    (.o (:: @ (view row #t outcome-value #t)) terminal: terminal-snapshot
        runtime-result-published?: (eq? outcome-value 'completed)))))
(def (agentic-ai-lab-ai-agentic-context-session-host-commit-result! host session-id revision generation observation-token)
  (let* ((runtime-value (state host)) (row (entry runtime-value session-id))
         (observation (observation-for runtime-value observation-token session-id))
         (worker (runtime-observation-worker observation)))
    (if (not (owner-match row revision generation)) (view row #f 'stale-revision #f)
      (let ((observed (agentic-ai-lab-ai-agentic-context-session-host-revalidate! host session-id revision generation)))
        (if (not (.ref observed 'accepted?)) observed
          (if (not (and (= generation (host-worker-source-generation worker))
                        (equal? (binding-digest runtime-value session-id) (host-worker-proof-digest worker))
                        (eq? (host-worker-mode worker) 'running)))
            (view row #f 'stale-worker-input #f)
            (let* ((proposal (agentic-ai-lab-session-complete (source-entry-schedule row) revision
                                (host-worker-attempt worker)))
                   (binding (hash-get (session-owner-state-proofs runtime-value) session-id))
                   (applicability (and binding (current-proof binding))))
              (cond ((not (.ref proposal 'accepted?)) (view row #f (.ref proposal 'reason) #f))
                    ;; Commit is in this serialized owner, including proof/grant owners.
                    ((not (and (owner-match row revision generation)
                               (or (not binding) (.ref applicability 'current?))
                               (observe-grant runtime-value row) (bound-parents-current? runtime-value session-id)))
                     (view row #f 'commit-fence-changed #f))
                    (else (terminal-publication! runtime-value row session-id observation proposal 'completed applicability))))))))))
(def (recover-owner! host session-id revision generation mode)
  (using (mode : :symbol)
    (let* ((runtime-value (state host)) (row (entry runtime-value session-id)))
    (if (not (owner-match row revision generation)) (view row #f 'stale-revision #f)
      (let* ((schedule (source-entry-schedule row))
             (active (or (.ref schedule 'active)
                       (and (pair? (.ref schedule 'obligations)) (car (.ref schedule 'obligations)))))
             (proposal (agentic-ai-lab-session-recover (source-entry-schedule row) revision)))
        (if (or (not (.ref proposal 'accepted?)) (and (eq? mode 'cancelled) (not active)))
          (view row #f (if (.ref proposal 'accepted?) 'no-active-attempt (.ref proposal 'reason)) #f)
          (begin
            (publish-schedule! row (.ref proposal 'schedule))
            (for-each (lambda (worker)
              (when (and active (equal? session-id (host-worker-session worker))
                         (equal? (.ref active 'identity) (.ref (host-worker-attempt worker) 'identity)))
                (unless (eq? (host-worker-mode worker) 'cancelled)
                  (set! (host-worker-mode worker) mode))
                (when (eq? mode 'cancelled)
                  ;; Failure to deliver leaves the already-published obligation.
                  (with-catch (lambda (exception) #f)
                    (lambda () (thread-send (host-worker-thread worker) 'cancel))))))
              (hash-values (session-owner-state-workers runtime-value)))
            (view row #t (if (eq? mode 'cancelled) 'cancellation-requested 'recovery-published) #t))))))))
(def (agentic-ai-lab-ai-agentic-context-session-host-cancel! host session-id revision generation)
  (recover-owner! host session-id revision generation 'cancelled))
(def (agentic-ai-lab-ai-agentic-context-session-host-recover! host session-id revision generation)
  (recover-owner! host session-id revision generation 'reconciled))
(def (agentic-ai-lab-ai-agentic-context-session-host-reconcile! host session-id revision generation observation-token)
  (let* ((runtime-value (state host)) (row (entry runtime-value session-id))
         (observation (observation-for runtime-value observation-token session-id))
         (worker (runtime-observation-worker observation)))
    (if (not (owner-match row revision generation)) (view row #f 'stale-revision #f)
      (let (proposal (agentic-ai-lab-session-reconcile (source-entry-schedule row) revision (host-worker-attempt worker)))
        (if (not (.ref proposal 'accepted?)) (view row #f (.ref proposal 'reason) #f)
          ;; Cleanup can resolve revoked inputs, but cannot admit their result.
          (terminal-publication! runtime-value row session-id observation proposal
            (if (eq? (host-worker-mode worker) 'cancelled) 'cancelled 'reconciled) #f))))))
(def (agentic-ai-lab-ai-agentic-context-session-host-close! host session-id revision generation)
  (let* ((runtime-value (state host)) (row (entry runtime-value session-id)))
    (if (not (owner-match row revision generation)) (view row #f 'stale-revision #f)
      (let (proposal (agentic-ai-lab-session-close (source-entry-schedule row) revision))
        (if (not (.ref proposal 'accepted?)) (view row #f (.ref proposal 'reason) #f)
          (begin (publish-schedule! row (.ref proposal 'schedule)) (view row #t 'closed #t)))))))
(def (agentic-ai-lab-ai-agentic-context-session-host-outcomes host session-id) => :list
  (let* ((runtime-value (state host)) (row (entry runtime-value session-id))
         (terminals (owner-publication-terminals (source-entry-publication row)))
         ;; Cleanup/history without a completed result has no current-use grant.
         ;; Only completed results need current proof/support/grant evaluation.
         (eligible (and (not (row-invalidated? row)) (find (lambda (terminal) (eq? (.ref terminal 'outcome) 'completed)) terminals)
                    (not (eq? (.ref (source-entry-schedule row) 'status) 'closed))
                    (source-entry-task row) (query-current? (source-entry-query row))
                    (observe-proof runtime-value row session-id) (observe-grant runtime-value row)
                    (bound-parents-current? runtime-value session-id))))
    (map (lambda (terminal)
      (.o (:: @ (copy-value terminal))
        current-use?: (and eligible (eq? (.ref terminal 'outcome) 'completed)
          (= (source-entry-generation row) (.ref terminal 'source-generation))
          (equal? (binding-digest runtime-value session-id) (.ref terminal 'proof-binding)))))
      (reverse terminals))))
(def (agentic-ai-lab-ai-agentic-context-session-host-depend-on! host session-id revision generation parents)
  (let* ((s (state host)) (row (entry s session-id)) (schedule (source-entry-schedule row)))
    (unless (and (owner-match row revision generation) (eq? (.ref schedule 'status) 'idle)
                 (list? parents) (<= (length parents) 128) (every text? parents)
                 (not (member session-id parents))
                 (= (length parents) (length (delete-duplicates/hash parents))))
      (error "Context dependency declaration requires an exact idle owner"))
    (let (captured (map (lambda (parent)
                     (entry s parent)
                     (let (binding (hash-get (session-owner-state-proofs s) parent))
                       (unless binding (error "Context dependency requires a registered original proof"))
                       (make-context-parent (string-copy parent) binding (proof-binding-parents binding)))) parents))
      (unless (parent-list-current? s captured) (error "Context dependency is not currently admitted"))
      ;; This stages exact immutable version references for the NEXT admission.
      ;; An existing current binding keeps its original parents until re-admitted.
      (hash-put! (session-owner-state-parents s) (string-copy session-id) captured)
      (view row #t (if (hash-get (session-owner-state-proofs s) session-id)
                    'dependencies-staged 'dependencies-enrolled) #f))))
;;; Trusted recovery projection. No worker/observation capability is serialized.
(def (context-observation-evidence host sid token)
  (let* ((s (state host)) (o (observation-for s token sid)) (w (runtime-observation-worker o)))
    (.o kind: 'context.runtime-observation-evidence.v1 session: (string-copy sid)
      attempt: (copy-value (host-worker-attempt w)) payload: (string-copy (runtime-observation-payload o))
      proof: (host-worker-original-proof w) binding: (host-worker-proof-digest w))))
