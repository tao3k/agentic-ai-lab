;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Pure Org Anchor Hierarchy, Lease Exclusivity, Claim/Handover Writebacks &
;;; Selective Upstream Policy Invalidation (`modules/graph-engine/org-fleet-leases.ss`).

(import (only-in :clan/poo/object .def .o .ref .slot? object?)
        (only-in :clan/poo/type Type. define-type)
        (only-in :std/list/list every filter filter-map find append-map delete-duplicates/hash)
        (only-in :std/string/misc string-trim)
        (only-in :gerbil-ascent/program/api
                 relational-fragment relational-compose
                 relational-prepare-queries relational-open-session
                 relational-session-prepare-replacements)
        (only-in :tao3k/agentic-ai-lab/modules/query/semantic/org-native-scan
                 org-scan-headlines org-prop-ref)
        (only-in :tao3k/agentic-ai-lab/modules/query/semantic/orgize-source-interface
                 org-edit-op?
                 org-edit-upsert-properties)
        (only-in :tao3k/agentic-ai-lab/modules/ai-agentic-context/types
                 agentic-ai-lab-ai-agentic-context-trust-role?)
        (only-in :tao3k/agentic-ai-lab/modules/ai-agentic-context/funs-scope
                 agentic-ai-lab-ai-agentic-context-digest)
        (only-in :tao3k/agentic-ai-lab/modules/ai-agentic-context/org-contract/elements
                 DefaultOrgContractCatalog)
        (only-in :tao3k/agentic-ai-lab/modules/ai-agentic-context/org-contract/layers
                 org-context-layer-graph?
                 normalize-confined-org-path)
        (only-in "obligation-graph.ss" evidence-authority-rank obligation-graph?)
        "task-actor.ss"
        "org-context-writeback.ss")

(export OrgUpstreamInvalidationReport.
        OrgUpstreamInvalidationReportType
        org-upstream-invalidation-report?
        opt-ref
        parse-nonneg-int-or
        index-strings
        compute-org-document-digest
        extract-org-anchor-hierarchy
        extract-org-active-leases
        extract-org-anchor-hierarchy-and-leases
        resolve-edit-op-targets
        propagate-upstream-org-change
        can-archive-org-governed-actor?)

(def digest agentic-ai-lab-ai-agentic-context-digest)

(def (opt-ref obj (key : :symbol) default)
  (if (and (object? obj) (.slot? obj key))
    (.ref obj key)
    default))

(def (compute-org-document-digest (source-path : :string) (org-text : :string)) => :string
  (digest (list 'org-writeback-doc.v1 (normalize-confined-org-path "" source-path) org-text)))

(def (parse-nonneg-int-or raw (default : :fixnum)) => :fixnum
  (let ((n (and (string? raw) (string->number (string-trim raw)))))
    (if (and (fixnum? n) (>= n 0))
      (fx+ n 0)
      default)))

(def (index-strings (ids : :list))
  (let* ((uniq (delete-duplicates/hash ids))
         (id->idx (make-hash-table))
         (idx->id (make-vector (length uniq))))
    (let loop ((rest uniq) (i 1))
      (unless (null? rest)
        (let ((s (car rest)))
          (hash-put! id->idx s i)
          (vector-set! idx->id (- i 1) s)
          (loop (cdr rest) (+ i 1)))))
    (values id->idx idx->id)))


(.def OrgUpstreamInvalidationReport.
  (kind := 'agentic-ai-lab.graph-engine.org-upstream-invalidation-report.v1)
  (action-authorized? := #f))


(def (org-upstream-invalidation-report? v) => :boolean
  (if (and (object? v)
           (every (lambda (k) (.slot? v k))
                  '(kind updated-paths invalidated-actors unaffected-actors
                    bitemporal-events action-authorized?))
           (eq? (.ref v 'kind) 'agentic-ai-lab.graph-engine.org-upstream-invalidation-report.v1)
           (list? (.ref v 'updated-paths))
           (list? (.ref v 'invalidated-actors))
           (list? (.ref v 'unaffected-actors))
           (list? (.ref v 'bitemporal-events))
           (eq? (.ref v 'action-authorized?) #f))
    #t #f))

(define-type (OrgUpstreamInvalidationReportType @ Type.)
  .element?: org-upstream-invalidation-report?)


;;; ---------------------------------------------------------------------------
;;; 2. Native Orgize Anchor Hierarchy, Active Leases & Edit Target Resolution
;;; ---------------------------------------------------------------------------

(def (anchor-hierarchy-from-headlines headlines)
  (let ((sec->pid (make-hash-table-eqv))
        (sec->parent (make-hash-table-eqv))
        (anchored-rev '()))
    (for-each
     (lambda (h)
       (let ((sid (.ref h 'id))
             (parent-sid (.ref h 'parent-id))
             (pid (string-trim (or (org-prop-ref (.ref h 'properties) "ID") ""))))
         (when parent-sid
           (hash-put! sec->parent sid parent-sid))
         (unless (string-empty? pid)
           (hash-put! sec->pid sid pid)
           (set! anchored-rev (cons (cons sid pid) anchored-rev)))))
     headlines)
    (let* ((anchored (reverse anchored-rev))
           (parent-edges
            (filter-map
             (lambda (entry)
               (let ((cid (cdr entry)))
                 (let walk ((p (hash-get sec->parent (car entry))))
                   (and p
                        (let ((ppid (hash-get sec->pid p)))
                          (if (and ppid (not (equal? ppid cid)))
                            (cons ppid cid)
                            (walk (hash-get sec->parent p))))))))
             anchored))
           (anchor-ids (map cdr anchored)))
      (.o (kind := 'agentic-ai-lab.graph-engine.org-anchor-hierarchy.v1)
          (anchor-ids)
          (parent-edges)
          (first-anchor-id := (and (pair? anchor-ids) (car anchor-ids)))
          (last-anchor-id := (and (pair? anchor-ids) (car (reverse anchor-ids))))))))

(def (active-leases-from-headlines headlines (now : :fixnum)) => :list
  (filter-map
   (lambda (r)
     (let* ((props (.ref r 'properties))
            (pid (string-trim (or (org-prop-ref props "ID") "")))
            (owner (string-trim (or (org-prop-ref props "OWNER_ACTOR") "")))
            (state (string-downcase (string-trim (or (org-prop-ref props "CLAIM_STATE") ""))))
            (hb (parse-nonneg-int-or (org-prop-ref props "CLAIM_HEARTBEAT_AT") 0))
            (ttl (parse-nonneg-int-or (org-prop-ref props "CLAIM_TTL_SEC") 120))
            (wt (string-trim (or (org-prop-ref props "CLAIM_WORKTREE") "main")))
            (epoch (parse-nonneg-int-or (org-prop-ref props "CLAIM_LEASE_EPOCH") 0)))
       (and (not (string-empty? pid))
            (not (string-empty? owner))
            (equal? state "claimed-active")
            (< now (+ hb ttl))
            (.o (anchor-id := pid)
                (owner-actor := owner)
                (owner-worktree := wt)
                (lease-epoch := epoch)
                (heartbeat := hb)
                (ttl := ttl)))))
   headlines))

;;; Extracts exact headline anchor list, `(parent-id . child-id)` containment
;;; edges from official Orgize native event nesting, and the ordered list of
;;; headline IDs in O(N) time.
(def (extract-org-anchor-hierarchy (org-text : :string))
  (let-values (((headlines _all-props _root-props) (org-scan-headlines org-text)))
    (anchor-hierarchy-from-headlines headlines)))

;;; Extracts active `:OWNER_ACTOR:` / `:CLAIM_STATE:` leases natively from Orgize
;;; properties (active iff `CLAIM_STATE = "claimed-active"` and `now < heartbeat + ttl`).
(def (extract-org-active-leases (org-text : :string) (now : :fixnum := 0)) => :list
  (let-values (((headlines _all-props _root-props) (org-scan-headlines org-text)))
    (active-leases-from-headlines headlines now)))

;;; Single-pass combined extraction of anchor hierarchy and active leases.
(def (extract-org-anchor-hierarchy-and-leases (org-text : :string) (now : :fixnum := 0))
  (let-values (((headlines _all-props _root-props) (org-scan-headlines org-text)))
    (values (anchor-hierarchy-from-headlines headlines)
            (active-leases-from-headlines headlines now))))

(def (section-spec-property-id spec)
  (and (object? spec)
       (.slot? spec 'properties)
       (let ((pair (find (lambda (kv) (and (pair? kv) (string-ci=? (car kv) "ID")))
                         (.ref spec 'properties))))
         (and pair (string? (cdr pair)) (let ((s (string-trim (cdr pair))))
                                          (and (not (string-empty? s)) s))))))

;;; Resolves the exact target anchor IDs touched by an official Orgize `org-edit-op?`.
;;; Fail-Closed: returns `(values #f reason)` on any non-op or ambiguous target!
(def (resolve-edit-op-targets op (hierarchy :~ object?))
  (cond
   ((not (org-edit-op? op))
    (values #f 'invalid-org-edit-op))
   (else
    (let ((op-kind (.ref op 'op))
          (target (.ref op 'target))
          (payload (.ref op 'payload)))
      (cond
       ((eq? op-kind 'append-section)
        (let* ((spec (and (pair? payload) (car payload)))
               (lvl (and (object? spec) (opt-ref spec 'level 1)))
               (new-id (section-spec-property-id spec))
               (last-id (.ref hierarchy 'last-anchor-id)))
          (cond
           ((not new-id)
            (values #f 'append-section-requires-explicit-id))
           ;; Level-1 append creates a sibling top-level anchor; level > 1 nests
           ;; under the last headline, so it ALSO claims `last-id` to prevent
           ;; concurrent nesting corruption!
           ((and (exact-integer? lvl) (> lvl 1))
            (if last-id
              (values (list new-id last-id) #f)
              (values (list new-id) #f)))
           (else
            (values (list new-id) #f)))))
       ((string? target)
        (let ((trimmed (string-trim target)))
          (if (string-empty? trimmed)
            (values #f 'ambiguous-concurrent-edit-target)
            (values (list trimmed) #f))))
       ((eq? target 'first)
        (if (.ref hierarchy 'first-anchor-id)
          (values (list (.ref hierarchy 'first-anchor-id)) #f)
          (values #f 'ambiguous-concurrent-edit-target)))
       ((eq? target 'last)
        (if (.ref hierarchy 'last-anchor-id)
          (values (list (.ref hierarchy 'last-anchor-id)) #f)
          (values #f 'ambiguous-concurrent-edit-target)))
       (else
        (values #f 'ambiguous-concurrent-edit-target)))))))


;;; ---------------------------------------------------------------------------
;;; 5. Native `gerbil-ascent` Selective Upstream Policy Invalidation & Archive Gate
;;; ---------------------------------------------------------------------------

;;; Given a list of actor bindings `((.o (actor-id := ...) (task-id := ...) (import-graph := ig)) ...)`
;;; and a list of updated workspace-relative `.org` paths, computes exact transitive
;;; import-DAG invalidation using `gerbil-ascent` (Slice 64 Section 3):
;;;   - Dependent actors are flagged stale with exact triggering upstream paths +
;;;     bitemporal `advance-cut` / `defeater-discovered` events.
;;;   - Independent actors are guaranteed untouched (`unaffected-actors`).
(def *upstream-invalidation-session-mutex* (make-mutex 'upstream-invalidation-session))
(def *upstream-invalidation-session-state* #f)

(def (ensure-upstream-invalidation-session!)
  (or *upstream-invalidation-session-state*
      (let* ((frag
              (relational-fragment
               (import)
               (source
                (actor_node (a) '())
                (actor_imports_file (a f) '())
                (import_edge (from_f to_f) '())
                (updated_file (f) '()))
               (private
                (affected_file (f))
                (stale_import_actor (a f))
                (invalidated_actor (a))
                (unaffected_actor (a)))
               (export
                (actor_node actor_node)
                (actor_imports_file actor_imports_file)
                (import_edge import_edge)
                (updated_file updated_file)
                (affected_file affected_file)
                (stale_import_actor stale_import_actor)
                (invalidated_actor invalidated_actor)
                (unaffected_actor unaffected_actor))
               (rule (affected_file ?f) (updated_file ?f))
               (rule (affected_file ?from) (import_edge ?from ?to) (affected_file ?to))
               (rule (stale_import_actor ?a ?f)
                     (actor_imports_file ?a ?f)
                     (affected_file ?f))
               (rule (invalidated_actor ?a) (stale_import_actor ?a ?_))
               (rule (unaffected_actor ?a)
                     (actor_node ?a)
                     (not (invalidated_actor ?a)))))
             (composed (relational-compose (list frag) 1024 4096 4096))
             (sess (relational-open-session composed))
             (prep-rep (relational-session-prepare-replacements sess frag))
             (prep-q (relational-prepare-queries
                      frag
                      '(stale_import_actor invalidated_actor unaffected_actor)))
             (state (vector prep-rep prep-q)))
        (set! *upstream-invalidation-session-state* state)
        state)))

(def (propagate-upstream-org-change
      (actor-bindings : :list)
      (updated-org-paths : :list))
  (let* ((norm-updated
          (delete-duplicates/hash
           (map (lambda (p) (normalize-confined-org-path "" p)) updated-org-paths)))
         (updated-set (make-hash-table))
         (binding-by-actor (make-hash-table))
         (all-actor-ids (map (lambda (b) (.ref b 'actor-id)) actor-bindings))
         (all-files
          (append
           norm-updated
           (append-map
            (lambda (b)
              (let ((ig (or (opt-ref b 'layer-graph #f) (opt-ref b 'import-graph #f))))
                (unless (org-context-layer-graph? ig)
                  (error "propagate-upstream-org-change requires OrgContextLayerGraph." (.ref b 'actor-id)))
                (append (.ref ig 'ordered-paths)
                        (append-map (lambda (e) (list (car e) (cadr e)))
                                    (.ref ig 'layer-edges)))))
            actor-bindings))))
    (for-each (lambda (p) (hash-put! updated-set p #t)) norm-updated)
    (for-each (lambda (b) (hash-put! binding-by-actor (.ref b 'actor-id) b)) actor-bindings)
    (let-values (((act->i i->act) (index-strings all-actor-ids))
                 ((file->i i->file) (index-strings all-files)))
      (let* ((actor-node-rows (map (lambda (a) (list (hash-get act->i a)))
                                   (delete-duplicates/hash all-actor-ids)))
             (actor-imports-rows
              (append-map
               (lambda (b)
                 (let ((ai (hash-get act->i (.ref b 'actor-id)))
                       (ig (or (opt-ref b 'layer-graph #f) (opt-ref b 'import-graph #f))))
                   (filter-map (lambda (p)
                                 (let ((fi (hash-get file->i p)))
                                   (and ai fi (list ai fi))))
                               (.ref ig 'ordered-paths))))
               actor-bindings))
             (import-edge-rows
              (append-map
               (lambda (b)
                 (let ((ig (or (opt-ref b 'layer-graph #f) (opt-ref b 'import-graph #f))))
                   (filter-map (lambda (e)
                                 (let ((fi (hash-get file->i (car e)))
                                       (ti (hash-get file->i (cadr e))))
                                   (and fi ti (list fi ti))))
                               (.ref ig 'layer-edges))))
               actor-bindings))
             (updated-file-rows
              (filter-map (lambda (p)
                            (let ((fi (hash-get file->i p)))
                              (and fi (list fi))))
                          norm-updated))
             (replacements
              (list (cons 'actor_node actor-node-rows)
                    (cons 'actor_imports_file actor-imports-rows)
                    (cons 'import_edge import-edge-rows)
                    (cons 'updated_file updated-file-rows)))
             (qres
              (begin
                (mutex-lock! *upstream-invalidation-session-mutex*)
                (try
                 (let* ((state (ensure-upstream-invalidation-session!))
                        (sol ((vector-ref state 0) replacements)))
                   ((vector-ref state 1) sol))
                 (catch (e)
                   (set! *upstream-invalidation-session-state* #f)
                   (raise e))
                 (finally
                  (mutex-unlock! *upstream-invalidation-session-mutex*)))))
             (stale-pairs (car qres))
             (inv-ids (map (lambda (row) (vector-ref i->act (- (car row) 1))) (cadr qres)))
             (unaff-ids (map (lambda (row) (vector-ref i->act (- (car row) 1))) (caddr qres)))
             (invalidated-entries
              (map (lambda (aid)
                     (let* ((binding (hash-get binding-by-actor aid))
                            (triggered
                             (delete-duplicates/hash
                              (filter-map (lambda (pair)
                                            (let ((pa (vector-ref i->act (- (car pair) 1)))
                                                  (pf (vector-ref i->file (- (cadr pair) 1))))
                                              (and (equal? pa aid)
                                                   (hash-get updated-set pf)
                                                   pf)))
                                          stale-pairs))))
                       (let ((ig (or (opt-ref binding 'layer-graph #f) (opt-ref binding 'import-graph #f))))
                         (.o (actor-id := aid)
                             (task-id := (opt-ref binding 'task-id aid))
                             (triggered-upstream-paths := triggered)
                             (stale-layer-digest := (.ref ig 'layer-digest))
                             (stale-import-digest := (.ref ig 'layer-digest))))))
                   inv-ids))
             (events
              (map (lambda (entry)
                     (.o (event-kind := 'defeater-discovered)
                         (actor-id := (.ref entry 'actor-id))
                         (task-id := (.ref entry 'task-id))
                         (obligation-id := (opt-ref (hash-get binding-by-actor (.ref entry 'actor-id))
                                                    'apex-obligation-id
                                                    (.ref entry 'task-id)))
                         (defeater-id := (string-append "stale-upstream-org:"
                                                        (string-join (.ref entry 'triggered-upstream-paths) ",")))))
                   invalidated-entries)))
        (.o (:: @ OrgUpstreamInvalidationReport.)
            (updated-paths := norm-updated)
            (invalidated-actors := invalidated-entries)
            (unaffected-actors := unaff-ids)
            (bitemporal-events := events))))))

;;; Fail-Closed Fleet Archive Gate (Slice 64 Section 3):
;;; Blocks archiving an Org-governed actor whenever ANY pending Org writeback
;;; conflict, active ObligationGraph defeater, `blocker-active` detour, or stale
;;; `OrgImportGraph.` digest exists.
(def (can-archive-org-governed-actor?
      actor
      obligation-graph
      pending-org-conflicts: (pending-org-conflicts '())
      actor-import-digest: (actor-import-digest #f)
      live-import-digest: (live-import-digest #f))
  (let ((reasons '()))
    (when (pair? pending-org-conflicts)
      (set! reasons (cons 'unresolved-org-writeback-conflicts reasons)))
    (when (find (lambda (o) (pair? (.ref o 'active-defeaters)))
                (.ref obligation-graph 'obligations))
      (set! reasons (cons 'active-obligation-defeaters reasons)))
    (when (eq? (opt-ref actor 'detour-mode 'mainline) 'blocker-active)
      (set! reasons (cons 'blocker-detour-active reasons)))
    (when (and (string? live-import-digest)
               (not (equal? actor-import-digest live-import-digest)))
      (set! reasons (cons 'stale-import-graph-digest reasons)))
    (let ((rev-reasons (reverse reasons)))
      (.o (kind := 'agentic-ai-lab.graph-engine.org-actor-archive-gate.v1)
          (task-id := (.ref actor 'task-id))
          (can-archive? := (null? rev-reasons))
          (blocking-reasons := rev-reasons)
          (action-authorized? := #f)))))
