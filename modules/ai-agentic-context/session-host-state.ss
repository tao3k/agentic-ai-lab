;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later
;;; Internal owner state structs, query/proof/grant/parent predicates, and
;;; immutable snapshot views for the Context Session Host.
(import (only-in :clan/poo/object .o .ref .slot? object? object<-alist .call)
        (only-in :std/list/list every find delete-duplicates/hash)
        (only-in :tao3k/agentic-ai-lab/modules/temporal-causality/evaluator/proof-host
                 agentic-ai-lab-temporal-proof-host-current
                 agentic-ai-lab-temporal-proof-host-unwatch!)
        (only-in :tao3k/agentic-ai-lab/modules/temporal-causality/truth-maintenance/support/policy-host
                 agentic-ai-lab-temporal-support-policy-host-unwatch!)
        "funs-scope.ss" "funs-features.ss" "funs-projection.ss" "funs-session.ss" "use-host.ss"
        "query-provider.ss"
        (only-in :tao3k/agentic-ai-lab/modules/query/semantic/context-restriction
                 agentic-ai-lab-context-flow-decision))
(export (struct-out session-owner-state)
        (struct-out owner-publication)
        (struct-out source-entry)
        (struct-out proof-binding)
        (struct-out host-worker)
        (struct-out runtime-observation)
        (struct-out context-parent)
        (struct-out query-binding)
        source-entry-schedule
        publish-schedule!
        text?
        coordinate?
        agentic-ai-lab-ai-agentic-context-session-host
        state
        context-host-disposed?
        context-host-subscription-count
        context-host-dispose!
        entry
        copy-value
        view
        build-task
        observe-grant
        context-host-session?
        current-proof
        observe-proof
        binding-digest
        owner-match
        row-invalidated?
        parent-list-current?
        bound-parents-current?
        parents-current?
        capture-authority
        query-current?
        export-query
        context-host-query-provider
        check-query-owner!)

(defstruct session-owner-state (entries owner grants policies proofs proof-required? workers observations propagation-enabled? watchers parents propagation-log disposed?) final: #t)
;;; The schedule and immutable terminal history publish through ONE row pointer.
(defstruct owner-publication (schedule terminals propagation) final: #t)
(defstruct source-entry (generation source scope restriction profile task-revision ids
                        projection task publication grant-id grant-generation authority query)
  final: #t)
(defstruct proof-binding (host registration state-generation policy-generation policy-digest budget source-generation digest parents authority admission query) final: #t)
(defstruct host-worker (session attempt source-generation proof-digest registration original-proof thread observation mode query) final: #t)
(defstruct runtime-observation (worker payload) final: #t)
(defstruct context-parent (session binding parents) final: #t)
;;; Runtime Provider ownership is kept outside the portable lineage.
(defstruct query-binding (owner observation) final: #t)
(def (source-entry-schedule (row : source-entry)) (owner-publication-schedule (source-entry-publication row)))
(def (publish-schedule! (row : source-entry) schedule)
  (set! (source-entry-publication row)
    (make-owner-publication schedule (owner-publication-terminals (source-entry-publication row))
      (owner-publication-propagation (source-entry-publication row)))))
(def (text? x) => :boolean (if (and (string? x) (< 0 (string-length x) 257)) #t #f))
(def (coordinate? x) => :boolean (if (and (exact-integer? x) (<= 0 x 65535)) #t #f))
(def (agentic-ai-lab-ai-agentic-context-session-host grants policies proof-required-value (eager-value #t))
  (unless (and (boolean? proof-required-value) (boolean? eager-value)) (error "Context proof requirement must be explicit"))
  (let (runtime-value (make-session-owner-state (make-hash-table test: equal?)
                         (current-thread) grants policies (make-hash-table test: equal?) proof-required-value
                         (make-hash-table-eq) (make-hash-table-eq) eager-value (make-hash-table-eq) (make-hash-table) '() #f))
    (.o kind: 'agentic-ai-lab.ai-agentic-context.session-host.v1 private-runtime-state: runtime-value)))
(def (state host (allow-disposed? : :boolean := #f)) => session-owner-state
  (unless (and (object? host) (.slot? host 'kind)
               (eq? (.ref host 'kind) 'agentic-ai-lab.ai-agentic-context.session-host.v1)
               (.slot? host 'private-runtime-state)
               (session-owner-state? (.ref host 'private-runtime-state))) (error "Invalid Context Session Host"))
  (let (runtime-value (.ref host 'private-runtime-state))
    (using (runtime-value :- session-owner-state)
      (when (and (session-owner-state-disposed? runtime-value) (not allow-disposed?))
        (error "Context runtime is disposed"))
      (unless (or (session-owner-state-disposed? runtime-value)
                  (eq? (session-owner-state-owner runtime-value) (current-thread)))
        (error "Context Session Host requires its serialized owner thread"))
      runtime-value)))
;;; Disposal releases this runtime's observer leases only. It is deliberately
;;; separate from Session close/cancel: durable work obligations and terminal
;;; evidence are not rewritten, nor are independent endpoint workers killed.
(def (context-host-disposed? host) => :boolean
  (if (session-owner-state-disposed? (state host #t)) #t #f))
(def (context-host-subscription-count host) => :fixnum
  (hash-length (session-owner-state-watchers (state host #t))))
(def (context-host-dispose! host) => :boolean
  (let (s (state host #t))
    (unless (session-owner-state-disposed? s)
      (for-each (lambda (publisher)
        (let (observer (hash-ref (session-owner-state-watchers s) publisher))
          (case (.ref publisher 'kind)
            ((temporal.proof-host.v1)
             (agentic-ai-lab-temporal-proof-host-unwatch! publisher observer))
            ((agentic-ai-lab.context-use-host.v1)
             (agentic-ai-lab-context-use-host-unwatch! publisher observer))
            ((agentic-ai-lab.temporal-causality.policy-host.v1)
             (agentic-ai-lab-temporal-support-policy-host-unwatch! publisher observer))
            ((context.query-provider-host.v1) (context-query-unwatch! publisher observer))
            (else (error "Unknown Context observer owner")))))
        (hash-keys (session-owner-state-watchers s)))
      (set! (session-owner-state-watchers s) (make-hash-table-eq))
      (set! (session-owner-state-entries s) (make-hash-table))
      (set! (session-owner-state-proofs s) (make-hash-table))
      (set! (session-owner-state-workers s) (make-hash-table-eq))
      (set! (session-owner-state-observations s) (make-hash-table-eq))
      (set! (session-owner-state-parents s) (make-hash-table))
      (set! (session-owner-state-propagation-log s) '())
      (set! (session-owner-state-grants s) #f)
      (set! (session-owner-state-policies s) #f)
      (set! (session-owner-state-owner s) #f)
      (set! (session-owner-state-disposed? s) #t))
    #t))

(def (entry (runtime-value : session-owner-state) session-id)
  (or (hash-get (session-owner-state-entries runtime-value) session-id) (error "Unknown enrolled Session")))
;;; Snapshot only closed runtime schemas. No live object/string aliases escape.
(def (copy-value value)
  (cond ((string? value) (string-copy value))
        ((pair? value) (map copy-value value))
        ((object? value)
         (let (keys (case (.ref value 'kind)
           ((agentic-ai-lab.ai-agentic-context.propagation.v1)
            '(kind event source generation changed-subjects proof-index context-index affected-contexts
              affected? invalidated? previous-revision revision previous-cut revised-cut previous-program revised-program))
           ((agentic-ai-lab.ai-agentic-context.terminal.v1)
            '(kind session attempt generation request input-digest source-generation proof-binding
              proof-registration proof-digest applicability-digest proof-state-generation proof-state-digest
              support-guard support-evaluation support-program journal-cut journal-projection query-lineage
              policy-digest grant-id grant-generation purpose destination revision outcome payload propagation-event))
           ((context.query-lineage.v1)
            '(kind source generation source-digest contract contract-revision query-digest
              result-digest org-ids proof-digests support-digest journal-digest semantic-digest))
           ((agentic-ai-lab.session.schedule.v1) '(kind identity revision generation status active obligations completed))
           ((agentic-ai-lab.session.attempt.v1) '(kind session task task-revision identity generation turn request input anchor-refs))
           ((agentic-ai-lab.session.input-ref.v1) '(kind producer contract identity digest scope-digest source-vector-digest
              query-digest restriction-digest profile-digest receipt-ref complete? consumer-session consumer-turn))
           ((agentic-ai-lab.session.task.v1) '(kind identity revision input anchor-refs anchor-bindings))
           ((agentic-ai-lab.ai-agentic-context.org-anchor.v1) '(kind org-id container-kind container-start value-start value-end
              source-digest parser-identity projection-digest scope-digest session turn semantic-digest
              source-authenticated? action-authorized?))
           (else (error "Unsupported Host snapshot schema"))))
           (object<-alist
             (map (lambda (key) (cons key (copy-value (.ref value key))))
               (filter (lambda (key) (or (not (eq? key 'query-lineage)) (.slot? value key))) keys)))))
        (else value)))
(def (view (row : source-entry) (accepted-value : :boolean) (reason-value : :symbol) (published-value : :boolean))
  (let ((schedule-value (copy-value (source-entry-schedule row)))
        (task-value (and (source-entry-task row) (copy-value (source-entry-task row))))
        (source-generation-value (source-entry-generation row)))
    (.o kind: 'agentic-ai-lab.ai-agentic-context.session-host-receipt.v1 accepted?: accepted-value reason: reason-value
        source-generation: source-generation-value schedule: schedule-value task: task-value
        context-state: (if (row-invalidated? row) 'invalidated 'admitted)
        propagation: (copy-value (owner-publication-propagation (source-entry-publication row)))
        runtime-published?: published-value source-authenticated?: #f action-authorized?: #f
        provider-disclosed?: #f provider-result-admitted?: #f durable?: #f
        query-lineage: (and (source-entry-query row)
          (copy-value (context-query-lineage (query-binding-observation (source-entry-query row))))))))
(def (build-task (source : :string) scope restriction profile revision (ids : :list) (grant-id : :string) (grant-generation : :fixnum) (proof-digest : :t := #f) (query-binding-value : :t := #f))
  (let* ((projection-value (agentic-ai-lab-ai-agentic-context-org-project scope source restriction profile))
         (receipt-value (agentic-ai-lab-ai-agentic-context-digest
             (append
               (list 'session-host-producer-reference-v1 (.ref projection-value 'semantic-digest)
                 grant-id grant-generation revision ids proof-digest)
               (if query-binding-value
                 (list (.ref (query-binding-observation query-binding-value) 'semantic-digest))
                 '()))))
         (base-task (agentic-ai-lab-ai-agentic-context-session-task
                      source projection-value scope receipt-value revision ids))
         (task-value
           (if query-binding-value
             (bind-query-task base-task query-binding-value)
             base-task)))
    (values projection-value task-value)))
(def (observe-grant (runtime-value : session-owner-state) (row : source-entry)) => :boolean
  (let* ((observation-value (agentic-ai-lab-context-use-host-observe (session-owner-state-grants runtime-value)
           (session-owner-state-policies runtime-value) (source-entry-grant-id row)
           (source-entry-grant-generation row) 'display))
         (contract-value (.ref (.ref observation-value 'grant) 'contract))
         (scope-value (source-entry-scope row))
         (projection-value (source-entry-projection row))
         (flow-value (agentic-ai-lab-context-flow-decision (source-entry-restriction row)
           (.ref projection-value 'source-digest) (.ref projection-value 'semantic-digest)
           (.ref scope-value 'actor) (.ref scope-value 'destination)
           (.ref (.ref (.ref observation-value 'policy-snapshot) 'effective-at) 'coordinate))))
    (if (and (eq? (.ref flow-value 'status) 'eligible)
             (eq? (.ref observation-value 'decision) 'allowed)
             (equal? (.ref contract-value 'actor) (.ref scope-value 'actor))
             (equal? (.ref contract-value 'task) (.ref scope-value 'task)))
      #t #f)))
(def (context-host-session? host session-id) => :boolean
  ;; Consult the existing owner table; a transport adapter must not maintain
  ;; a second Session registry or poison its owner on an unknown wire target.
  (if (hash-get (session-owner-state-entries (state host)) session-id) #t #f))
;;; Proof requirements are owner-enrolled capabilities, never wire verdicts.
;;; A binding change fences prepared claims through the same Session revision CAS.
(def (current-proof (binding : proof-binding))
  (agentic-ai-lab-temporal-proof-host-current (proof-binding-host binding)
    (proof-binding-registration binding) (proof-binding-state-generation binding)
    (proof-binding-policy-generation binding) (proof-binding-policy-digest binding)
    (proof-binding-budget binding)))
(def (observe-proof (runtime-value : session-owner-state) (row : source-entry) session-id) => :boolean
  (let (binding (hash-get (session-owner-state-proofs runtime-value) session-id))
    (if (or (and (not binding) (not (session-owner-state-proof-required? runtime-value)))
            (and binding (query-current? (proof-binding-query binding))
                 (= (source-entry-generation row) (proof-binding-source-generation binding))
                 (with-catch (lambda (exception) #f)
                   (lambda () (.ref (current-proof binding) 'current?)))))
      #t #f)))
(def (binding-digest (runtime-value : session-owner-state) session-id)
  (let (binding (hash-get (session-owner-state-proofs runtime-value) session-id))
    (and binding (proof-binding-digest binding))))
(def (owner-match (row : source-entry) revision generation) => :boolean
  (if (and (equal? revision (.ref (source-entry-schedule row) 'revision))
           (equal? generation (source-entry-generation row)))
    #t #f))
(def (row-invalidated? (row : source-entry)) => :boolean
  (let (p (owner-publication-propagation (source-entry-publication row)))
    (if (and p (.ref p 'invalidated?)) #t #f)))
(def (parent-list-current? (s : session-owner-state) (parents : :list)) => :boolean
  (def (valid? parent)
    (using (parent :- context-parent)
      (let* ((id (context-parent-session parent)) (row (entry s id))
           (captured (context-parent-binding parent))
           (live (hash-get (session-owner-state-proofs s) id)))
      (if (and (not (and live (equal? (proof-binding-digest live) (proof-binding-digest captured))
                         (row-invalidated? row)))
               (with-catch (lambda (exception) #f) (lambda () (.ref (current-proof captured) 'current?)))
               (captured-authority-current? s (proof-binding-authority captured))
               (query-current? (proof-binding-query captured))
               (every valid? (context-parent-parents parent)))
        #t #f))))
  (if (every valid? parents) #t #f))
(def (bound-parents-current? (s : session-owner-state) session-id) => :boolean
  (let (binding (hash-get (session-owner-state-proofs s) session-id))
    (parent-list-current? s (if binding (proof-binding-parents binding)
      (or (hash-get (session-owner-state-parents s) session-id) '())))))
(def (parents-current? (s : session-owner-state) session-id) => :boolean
  (parent-list-current? s (or (hash-get (session-owner-state-parents s) session-id) '())))
;;; Exact authority dependencies belong to an admitted Context VERSION.
(def (capture-authority (s : session-owner-state) (id : :string) (generation : :fixnum)) => :list
  (let (grant-value (agentic-ai-lab-context-use-host-current (session-owner-state-grants s) id))
    (unless (= generation (.ref grant-value 'generation)) (error "Stale grant at admission"))
    (map (lambda (v) (if (string? v) (string-copy v) v))
      (list id generation (.ref grant-value 'policy-identity) (.ref grant-value 'policy-digest)))))
(def (captured-authority-current? (s : session-owner-state) (captured : :list)) => :boolean
  (with-catch (lambda (exception) #f)
    (lambda () (eq? (.ref (agentic-ai-lab-context-use-host-observe (session-owner-state-grants s)
      (session-owner-state-policies s) (car captured) (cadr captured) 'display) 'decision) 'allowed))))
;;; The Session input records this Provider's actual GQL and lineage digest.
;;; Session remains a pure consumer of an admitted input reference; it never
;;; parses Org, runs a Query or owns the Provider's source catalog.
(def (bind-query-task (task :~ object?) (binding : query-binding))
  (let* ((observed (query-binding-observation binding))
         (lineage (context-query-lineage observed))
         (base-input (.ref task 'input))
         (query-digest-value (.ref lineage 'query-digest))
         (identity-value
           (agentic-ai-lab-ai-agentic-context-digest
             (list 'query-context-input-v1
                   (.ref base-input 'identity)
                   (.ref lineage 'semantic-digest))))
         (digest-value
           (agentic-ai-lab-ai-agentic-context-digest
             (list 'query-session-input-v1
                   "org-query-projection-v1"
                   (.ref base-input 'digest)
                   identity-value
                   query-digest-value)))
         (input-value
           (.o (:: @ base-input)
               identity: identity-value
               contract: "org-query-projection-v1"
               digest: digest-value
               query-digest: query-digest-value)))
    (.o (:: @ task) input: input-value)))

(def (query-current? binding) => :boolean
  (if (or (not binding)
          (context-query-current?
            (query-binding-owner binding)
            (query-binding-observation binding)))
    #t #f))

(def (export-query binding)
  (and binding
       (context-query-export
         (query-binding-owner binding)
         (query-binding-observation binding))))

;;; This initial Provider profile has one catalog owner per Context coordinator.
;;; Source identities are qualified within that catalog. Silently merging two
;;; independently mutable catalogs with equal labels would lose dependency edges.
(def (context-host-query-provider host)
  (let (provider-value #f)
    (for-each
     (lambda (row)
       (let (binding (source-entry-query row))
         (when binding
           (let (candidate (query-binding-owner binding))
             (when (and provider-value (not (eq? candidate provider-value)))
               (error "Context coordinator contains different Query owners"))
             (set! provider-value candidate)))))
     (hash-values (session-owner-state-entries (state host))))
    provider-value))

(def (check-query-owner! (runtime-value : session-owner-state) provider)
  (for-each
    (lambda (row)
      (let (q (source-entry-query row))
        (when (and q (not (eq? provider (query-binding-owner q))))
          (error "Context Query catalog owner cannot be silently replaced"))))
    (hash-values (session-owner-state-entries runtime-value))))
