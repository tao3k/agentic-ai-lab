;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Pure Multi-Actor Concurrent Org-Context Fleet Coordinator &
;;; Cross-Worktree Writeback Algebra (`modules/graph-engine/org-fleet-coordinator.ss`).
;;;
;;; INVARIANT: 100% PURE functional / POO + native `gerbil-ascent` Datalog —
;;; ZERO disk I/O, ZERO SQLite, ZERO regex rewriting (`runtime-executed?: #f`,
;;; `handoff-required?: #t`, `action-authorized?: #f`).
;;;
;;; Formally backed by Lean 4 Slice 64 (`ConcurrentWorktreeOrgWriteback`):
;;;   1. Fencing-Epoch, Worktree, Detached-Actor, Active Lease & Cross-File
;;;      `OrgImportGraph.` Digest Consistency (Fail-Closed).
;;;   2. Native `gerbil-ascent` Datalog fixed-point over official Orgize byte-span
;;;      headline containment deriving transitive `anchor_ancestor`, `anchor_overlaps`,
;;;      `concurrent_conflict`, and `lease_conflict` (ZERO silent last-write-wins).
;;;   3. Canonical disjoint-anchor sequential rebase via `apply-governed-org-edits`
;;;      (preserving Slice 62 anti-downgrade & Slice 63 discharge-backed `DONE`
;;;      at every step) + unified `MarlinDispatchEnvelope.` projection.
;;;   4. Native `gerbil-ascent` selective upstream policy invalidation &
;;;      Fail-Closed fleet archive gate (`can-archive-org-governed-actor?`).

(import (only-in :clan/poo/object .def .o .ref .slot? object?)
        (only-in :clan/poo/type Type. define-type)
        (only-in :std/error exception->string)
        (only-in :std/list/list every filter filter-map find foldl append-map delete-duplicates/hash)
        (only-in :std/string/misc string-trim)
        (only-in :gerbil-ascent/program/api
                 relational-fragment relational-compose relational-admit
                 relational-solve relational-query)
        (only-in :orgize/languages/org/modules/org-elements/values
                 org-element-graph-records org-element-graph-field-of)
        (only-in :tao3k/agentic-ai-lab/modules/query/semantic/orgize-source-interface
                 org-source-element-graph
                 org-edit-op?
                 org-edit-upsert-properties)
        (only-in :tao3k/agentic-ai-lab/modules/ai-agentic-context/types
                 agentic-ai-lab-ai-agentic-context-trust-role?)
        (only-in :tao3k/agentic-ai-lab/modules/ai-agentic-context/funs-scope
                 agentic-ai-lab-ai-agentic-context-digest)
        (only-in :tao3k/agentic-ai-lab/modules/ai-agentic-context/org-contract/elements
                 DefaultOrgContractCatalog)
        (only-in :tao3k/agentic-ai-lab/modules/ai-agentic-context/org-contract/imports
                 org-import-graph?
                 normalize-confined-org-path)
        "obligation-graph.ss"
        "task-actor.ss"
        "org-context-compiler.ss"
        "org-context-writeback.ss")

(export OrgWorktreeWritebackProposal.
        OrgWorktreeWritebackProposalType
        org-worktree-writeback-proposal?
        OrgFleetConflictReport.
        OrgFleetConflictReportType
        org-fleet-conflict-report?
        OrgFleetRebaseReceipt.
        OrgFleetRebaseReceiptType
        org-fleet-rebase-receipt?
        OrgUpstreamInvalidationReport.
        OrgUpstreamInvalidationReportType
        org-upstream-invalidation-report?
        compute-org-document-digest
        make-org-worktree-writeback-proposal
        extract-org-anchor-hierarchy
        extract-org-active-leases
        analyze-concurrent-org-writebacks
        reconcile-concurrent-org-writebacks
        propagate-upstream-org-change
        can-archive-org-governed-actor?
        governed-durable-org-claim-writeback
        governed-durable-org-handover-writeback)

(def digest agentic-ai-lab-ai-agentic-context-digest)

(def (opt-ref obj key default)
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

(def (index-strings (ids :~ list?))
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

;;; ---------------------------------------------------------------------------
;;; 1. POO Prototypes, Types & Constructors
;;; ---------------------------------------------------------------------------

(.def OrgWorktreeWritebackProposal.
  (kind := 'agentic-ai-lab.graph-engine.org-worktree-writeback-proposal.v1)
  (handoff-required? := #t)
  (runtime-executed? := #f)
  (action-authorized? := #f))

(.def OrgFleetConflictReport.
  (kind := 'agentic-ai-lab.graph-engine.org-fleet-conflict-report.v1)
  (action-authorized? := #f))

(.def OrgFleetRebaseReceipt.
  (kind := 'agentic-ai-lab.graph-engine.org-fleet-rebase-receipt.v1)
  (handoff-required? := #t)
  (runtime-executed? := #f)
  (action-authorized? := #f))

(.def OrgUpstreamInvalidationReport.
  (kind := 'agentic-ai-lab.graph-engine.org-upstream-invalidation-report.v1)
  (action-authorized? := #f))

(def (org-worktree-writeback-proposal? v) => :boolean
  (and (object? v)
       (every (lambda (k) (.slot? v k))
              '(kind actor-id task-id worktree fencing-epoch source-path
                base-doc-digest base-import-digest proposer-role edit-ops
                handoff-required? runtime-executed? action-authorized?))
       (eq? (.ref v 'kind) 'agentic-ai-lab.graph-engine.org-worktree-writeback-proposal.v1)
       (string? (.ref v 'actor-id))
       (string? (.ref v 'task-id))
       (string? (.ref v 'worktree))
       (exact-integer? (.ref v 'fencing-epoch))
       (string? (.ref v 'source-path))
       (string? (.ref v 'base-doc-digest))
       (or (string? (.ref v 'base-import-digest)) (not (.ref v 'base-import-digest)))
       (agentic-ai-lab-ai-agentic-context-trust-role? (.ref v 'proposer-role))
       (list? (.ref v 'edit-ops))
       (eq? (.ref v 'handoff-required?) #t)
       (eq? (.ref v 'runtime-executed?) #f)
       (eq? (.ref v 'action-authorized?) #f)))

(define-type (OrgWorktreeWritebackProposalType @ Type.)
  .element?: org-worktree-writeback-proposal?)

(def (org-fleet-conflict-report? v) => :boolean
  (and (object? v)
       (every (lambda (k) (.slot? v k))
              '(kind admissible? source-path proposal-count claim-rejections
                concurrent-conflicts lease-conflicts actor-targets
                action-authorized?))
       (eq? (.ref v 'kind) 'agentic-ai-lab.graph-engine.org-fleet-conflict-report.v1)
       (boolean? (.ref v 'admissible?))
       (string? (.ref v 'source-path))
       (exact-integer? (.ref v 'proposal-count))
       (list? (.ref v 'claim-rejections))
       (list? (.ref v 'concurrent-conflicts))
       (list? (.ref v 'lease-conflicts))
       (list? (.ref v 'actor-targets))
       (eq? (.ref v 'action-authorized?) #f)))

(define-type (OrgFleetConflictReportType @ Type.)
  .element?: org-fleet-conflict-report?)

(def (org-fleet-rebase-receipt? v) => :boolean
  (and (object? v)
       (every (lambda (k) (.slot? v k))
              '(kind accepted? reason source-path before-digest after-digest
                next-org-text applied-actor-ids conflict-report step-receipts
                final-writeback-receipt marlin-handoff human-inbox-items
                blocker-escalations handoff-required? runtime-executed?
                action-authorized?))
       (eq? (.ref v 'kind) 'agentic-ai-lab.graph-engine.org-fleet-rebase-receipt.v1)
       (boolean? (.ref v 'accepted?))
       (symbol? (.ref v 'reason))
       (string? (.ref v 'source-path))
       (string? (.ref v 'before-digest))
       (list? (.ref v 'applied-actor-ids))
       (org-fleet-conflict-report? (.ref v 'conflict-report))
       (list? (.ref v 'step-receipts))
       (list? (.ref v 'human-inbox-items))
       (list? (.ref v 'blocker-escalations))
       (eq? (.ref v 'handoff-required?) #t)
       (eq? (.ref v 'runtime-executed?) #f)
       (eq? (.ref v 'action-authorized?) #f)))

(define-type (OrgFleetRebaseReceiptType @ Type.)
  .element?: org-fleet-rebase-receipt?)

(def (org-upstream-invalidation-report? v) => :boolean
  (and (object? v)
       (every (lambda (k) (.slot? v k))
              '(kind updated-paths invalidated-actors unaffected-actors
                bitemporal-events action-authorized?))
       (eq? (.ref v 'kind) 'agentic-ai-lab.graph-engine.org-upstream-invalidation-report.v1)
       (list? (.ref v 'updated-paths))
       (list? (.ref v 'invalidated-actors))
       (list? (.ref v 'unaffected-actors))
       (list? (.ref v 'bitemporal-events))
       (eq? (.ref v 'action-authorized?) #f)))

(define-type (OrgUpstreamInvalidationReportType @ Type.)
  .element?: org-upstream-invalidation-report?)

(def (make-org-worktree-writeback-proposal
      (actor-id : :string)
      (task-id : :string)
      (worktree : :string)
      (fencing-epoch : :fixnum)
      (source-path : :string)
      (base-doc-digest : :string)
      (edit-ops :~ list?)
      base-import-digest: (base-import-digest :? :string := #f)
      proposer-role: (proposer-role :~ agentic-ai-lab-ai-agentic-context-trust-role? := 'model-proposal))
  (.o (:: @ OrgWorktreeWritebackProposal.)
      (actor-id)
      (task-id)
      (worktree)
      (fencing-epoch)
      (source-path := (normalize-confined-org-path "" source-path))
      (base-doc-digest)
      (base-import-digest)
      (proposer-role)
      (edit-ops)))

;;; ---------------------------------------------------------------------------
;;; 2. Native Orgize Anchor Hierarchy, Active Leases & Edit Target Resolution
;;; ---------------------------------------------------------------------------

;;; Extracts exact headline anchor list, `(parent-id . child-id)` containment
;;; edges from official Orgize byte spans, and the ordered list of headline IDs.
(def (extract-org-anchor-hierarchy (org-text : :string))
  (let* ((view (org-source-element-graph org-text))
         (field-of (org-element-graph-field-of view))
         (headlines
          (list-sort (lambda (a b) (< (.ref a 'start) (.ref b 'start)))
                     (filter (lambda (r) (equal? (.ref r 'kind) "headline"))
                             (org-element-graph-records view))))
         (nodes
          (filter-map
           (lambda (r)
             (let ((pid (string-trim (or (field-of r "property:ID") ""))))
               (and (not (string-empty? pid))
                    (.o (anchor-id := pid)
                        (start := (.ref r 'start))
                        (end := (.ref r 'end))))))
           headlines))
         (parent-edges
          (filter-map
           (lambda (child)
             (let* ((cid (.ref child 'anchor-id))
                    (cs (.ref child 'start))
                    (ce (.ref child 'end))
                    (enclosing
                     (filter (lambda (p)
                               (and (not (equal? (.ref p 'anchor-id) cid))
                                    (< (.ref p 'start) cs)
                                    (<= ce (.ref p 'end))))
                             nodes))
                    ;; Innermost enclosing headline has the largest `start` offset.
                    (parent
                     (and (pair? enclosing)
                          (foldl (lambda (cand best)
                                   (if (> (.ref cand 'start) (.ref best 'start)) cand best))
                                 (car enclosing)
                                 (cdr enclosing)))))
               (and parent (cons (.ref parent 'anchor-id) cid))))
           nodes))
         (anchor-ids (map (lambda (n) (.ref n 'anchor-id)) nodes)))
    (.o (kind := 'agentic-ai-lab.graph-engine.org-anchor-hierarchy.v1)
        (anchor-ids)
        (parent-edges)
        (first-anchor-id := (and (pair? anchor-ids) (car anchor-ids)))
        (last-anchor-id := (and (pair? anchor-ids) (car (reverse anchor-ids)))))))

;;; Extracts active `:OWNER_ACTOR:` / `:CLAIM_STATE:` leases natively from Orgize
;;; properties (active iff `CLAIM_STATE = "claimed-active"` and `now < heartbeat + ttl`).
(def (extract-org-active-leases (org-text : :string) (now : :fixnum := 0))
  (let* ((view (org-source-element-graph org-text))
         (field-of (org-element-graph-field-of view))
         (headlines
          (list-sort (lambda (a b) (< (.ref a 'start) (.ref b 'start)))
                     (filter (lambda (r) (equal? (.ref r 'kind) "headline"))
                             (org-element-graph-records view)))))
    (filter-map
     (lambda (r)
       (let ((pid (string-trim (or (field-of r "property:ID") "")))
             (owner (string-trim (or (field-of r "property:OWNER_ACTOR") "")))
             (state (string-downcase (string-trim (or (field-of r "property:CLAIM_STATE") ""))))
             (hb (parse-nonneg-int-or (field-of r "property:CLAIM_HEARTBEAT_AT") 0))
             (ttl (parse-nonneg-int-or (field-of r "property:CLAIM_TTL_SEC") 120))
             (wt (string-trim (or (field-of r "property:CLAIM_WORKTREE") "main")))
             (epoch (parse-nonneg-int-or (field-of r "property:CLAIM_LEASE_EPOCH") 0)))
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
     headlines)))

(def (section-spec-property-id spec)
  (and (object? spec)
       (.slot? spec 'properties)
       (let ((pair (find (lambda (kv) (and (pair? kv) (string-ci=? (car kv) "ID")))
                         (.ref spec 'properties))))
         (and pair (string? (cdr pair)) (let ((s (string-trim (cdr pair))))
                                          (and (not (string-empty? s)) s))))))

;;; Resolves the exact target anchor IDs touched by an official Orgize `org-edit-op?`.
;;; Fail-Closed: returns `(values #f reason)` on any non-op or ambiguous target!
(def (resolve-edit-op-targets op hierarchy)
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
;;; 3. Native `gerbil-ascent` Concurrent Conflict & Lease Analysis (Slice 64)
;;; ---------------------------------------------------------------------------

;;; Analyzes a batch of concurrent `OrgWorktreeWritebackProposal.`s targeting
;;; `source-path` / `before-org-text` against live `TaskActor.`s, `live-import-digest`,
;;; active Orgize leases, and transitive Orgize headline containment via `gerbil-ascent`.
(def (analyze-concurrent-org-writebacks
      (source-path : :string)
      (before-org-text : :string)
      (proposals :~ list?)
      live-actors: (live-actors :~ list? := '())
      live-import-digest: (live-import-digest :? :string := #f)
      now: (now : :fixnum := 0)
      max-proposer-role: (max-proposer-role :~ agentic-ai-lab-ai-agentic-context-trust-role? := 'observed-fact))
  (let* ((canonical-path (normalize-confined-org-path "" source-path))
         (live-doc-digest (compute-org-document-digest canonical-path before-org-text))
         (hierarchy (extract-org-anchor-hierarchy before-org-text))
         (leases (extract-org-active-leases before-org-text now))
         (actor-by-task (make-hash-table))
         (claim-rejections '())
         (proposal-entries '())
         (extra-anchor-ids '())
         (prop-idx 0))
    (for-each
     (lambda (a)
       (when (task-actor? a)
         (hash-put! actor-by-task (.ref a 'task-id) a)))
     live-actors)
    ;; Phase 1: Validate every individual claim (Slice 64 Section 1)
    (for-each
     (lambda (prop)
       (set! prop-idx (+ prop-idx 1))
       (if (not (org-worktree-writeback-proposal? prop))
         (set! claim-rejections
           (cons (.o (actor-id := "unknown") (task-id := "unknown")
                     (reason := 'invalid-worktree-writeback-proposal))
                 claim-rejections))
         (let* ((aid (.ref prop 'actor-id))
                (tid (.ref prop 'task-id))
                (wt (.ref prop 'worktree))
                (ep (.ref prop 'fencing-epoch))
                (p-path (.ref prop 'source-path))
                (p-doc-dig (.ref prop 'base-doc-digest))
                (p-imp-dig (.ref prop 'base-import-digest))
                (p-role (.ref prop 'proposer-role))
                (ops (.ref prop 'edit-ops))
                (live-actor (hash-get actor-by-task tid)))
           (def (reject-claim! why)
             (set! claim-rejections
               (cons (.o (actor-id := aid) (task-id := tid) (worktree := wt)
                         (fencing-epoch := ep) (reason := why))
                     claim-rejections)))
           (cond
            ((not (equal? p-path canonical-path))
             (reject-claim! 'source-path-mismatch))
            ((> (evidence-authority-rank p-role) (evidence-authority-rank max-proposer-role))
             (reject-claim! 'proposer-role-escalation-blocked))
            ((and (pair? live-actors) (not live-actor))
             (reject-claim! 'unknown-live-task-actor))
            ((and live-actor (eq? (opt-ref live-actor 'scope-mode 'project) 'detached))
             (reject-claim! 'detached-actor-cannot-write-org))
            ((and live-actor (not (eq? (opt-ref live-actor 'status 'active) 'active)))
             (reject-claim! 'task-actor-not-active))
            ((and live-actor (not (= ep (opt-ref live-actor 'fencing-epoch 1))))
             (reject-claim! 'stale-fencing-epoch))
            ((and live-actor (not (equal? wt (opt-ref live-actor 'worktree "main"))))
             (reject-claim! 'worktree-mismatch))
            ((not (equal? p-doc-dig live-doc-digest))
             (reject-claim! 'stale-base-document-digest))
            ((and (string? live-import-digest)
                  (not (equal? p-imp-dig live-import-digest)))
             (reject-claim! 'stale-import-graph-digest))
            ((null? ops)
             (reject-claim! 'empty-org-edit-ops))
            (else
             ;; Resolve every `org-edit-op?` target Fail-Closed
             (let loop ((rest ops) (acc '()))
               (if (null? rest)
                 (let ((uniq-targets (delete-duplicates/hash (reverse acc))))
                   (set! extra-anchor-ids (append uniq-targets extra-anchor-ids))
                   (set! proposal-entries
                     (cons (.o (proposal-idx := prop-idx)
                               (actor-id := aid)
                               (task-id := tid)
                               (targets := uniq-targets))
                           proposal-entries)))
                 (let-values (((targets err) (resolve-edit-op-targets (car rest) hierarchy)))
                   (if err
                     (reject-claim! err)
                     (loop (cdr rest) (append (reverse targets) acc)))))))))))
     proposals)
    ;; Phase 2: Native `gerbil-ascent` fixed-point over anchor containment,
    ;; concurrent target overlaps (keyed per distinct proposal!), and active foreign leases
    (let* ((ordered-entries (reverse proposal-entries))
           (entry-by-idx (make-hash-table))
           (all-anchors
            (append (.ref hierarchy 'anchor-ids)
                    (map (lambda (l) (.ref l 'anchor-id)) leases)
                    extra-anchor-ids))
           (all-actors
            (append (map (lambda (e) (.ref e 'actor-id)) ordered-entries)
                    (map (lambda (l) (.ref l 'owner-actor)) leases))))
      (for-each (lambda (e) (hash-put! entry-by-idx (.ref e 'proposal-idx) e)) ordered-entries)
      (let-values (((anc->i i->anc) (index-strings all-anchors))
                   ((act->i i->act) (index-strings all-actors)))
        (let* ((anchor-node-rows
                (map (lambda (a) (list (hash-get anc->i a)))
                     (delete-duplicates/hash all-anchors)))
               (anchor-parent-rows
                (filter-map (lambda (e)
                              (let ((pi (hash-get anc->i (car e)))
                                    (ci (hash-get anc->i (cdr e))))
                                (and pi ci (list pi ci))))
                            (.ref hierarchy 'parent-edges)))
               (proposal-actor-rows
                (filter-map (lambda (e)
                              (let ((ai (hash-get act->i (.ref e 'actor-id))))
                                (and ai (list (.ref e 'proposal-idx) ai))))
                            ordered-entries))
               (proposal-target-rows
                (append-map (lambda (e)
                              (let ((pi (.ref e 'proposal-idx)))
                                (filter-map (lambda (t)
                                              (let ((ti (hash-get anc->i t)))
                                                (and ti (list pi ti))))
                                            (.ref e 'targets))))
                            ordered-entries))
               (lease-rows
                (filter-map (lambda (l)
                              (let ((li (hash-get anc->i (.ref l 'anchor-id)))
                                    (oi (hash-get act->i (.ref l 'owner-actor))))
                                (and li oi (list li oi))))
                            leases))
               (frag
                (relational-fragment
                 (import)
                 (source
                  (anchor_node (a) anchor-node-rows)
                  (anchor_parent (p c) anchor-parent-rows)
                  (proposal_actor (p act) proposal-actor-rows)
                  (proposal_target (p a) proposal-target-rows)
                  (active_lease (a owner) lease-rows))
                 (private
                  (anchor_ancestor (p c))
                  (anchor_overlaps (a b))
                  (concurrent_conflict (p1 p2 t1 t2))
                  (lease_conflict (p act t la owner)))
                 (export
                  (anchor_ancestor anchor_ancestor)
                  (anchor_overlaps anchor_overlaps)
                  (concurrent_conflict concurrent_conflict)
                  (lease_conflict lease_conflict))
                 (rule (anchor_ancestor ?p ?c) (anchor_parent ?p ?c))
                 (rule (anchor_ancestor ?p ?c) (anchor_parent ?p ?m) (anchor_ancestor ?m ?c))
                 (rule (anchor_overlaps ?a ?a) (anchor_node ?a))
                 (rule (anchor_overlaps ?a ?b) (anchor_ancestor ?a ?b))
                 (rule (anchor_overlaps ?a ?b) (anchor_ancestor ?b ?a))
                 (rule (concurrent_conflict ?p1 ?p2 ?t1 ?t2)
                       (proposal_target ?p1 ?t1)
                       (proposal_target ?p2 ?t2)
                       (anchor_overlaps ?t1 ?t2)
                       (where (< ?p1 ?p2)))
                 (rule (lease_conflict ?p ?act ?t ?la ?owner)
                       (proposal_actor ?p ?act)
                       (proposal_target ?p ?t)
                       (active_lease ?la ?owner)
                       (anchor_overlaps ?t ?la)
                       (where (< ?act ?owner)))
                 (rule (lease_conflict ?p ?act ?t ?la ?owner)
                       (proposal_actor ?p ?act)
                       (proposal_target ?p ?t)
                       (active_lease ?la ?owner)
                       (anchor_overlaps ?t ?la)
                       (where (< ?owner ?act)))))
               (sol (relational-solve (relational-admit (relational-compose (list frag) 1024 4096 4096))))
               (raw-conflicts (relational-query sol frag 'concurrent_conflict))
               (raw-lease-viols (relational-query sol frag 'lease_conflict))
               (concurrent-conflicts
                (map (lambda (row)
                       (let ((ea (hash-get entry-by-idx (car row)))
                             (eb (hash-get entry-by-idx (cadr row))))
                         (.o (actor-a := (.ref ea 'actor-id))
                             (task-a := (.ref ea 'task-id))
                             (actor-b := (.ref eb 'actor-id))
                             (task-b := (.ref eb 'task-id))
                             (target-a := (vector-ref i->anc (- (caddr row) 1)))
                             (target-b := (vector-ref i->anc (- (cadddr row) 1)))
                             (reason := 'concurrent-anchor-overlap))))
                     raw-conflicts))
               (lease-conflicts
                (map (lambda (row)
                       (let ((ep (hash-get entry-by-idx (car row))))
                         (.o (actor-id := (vector-ref i->act (- (cadr row) 1)))
                             (task-id := (.ref ep 'task-id))
                             (target-anchor := (vector-ref i->anc (- (caddr row) 1)))
                             (leased-anchor := (vector-ref i->anc (- (cadddr row) 1)))
                             (lease-owner := (vector-ref i->act (- (car (cddddr row)) 1)))
                             (reason := 'anchor-lease-conflict))))
                     raw-lease-viols))
               (rev-rejections (reverse claim-rejections))
               (admissible? (and (null? rev-rejections)
                                 (null? concurrent-conflicts)
                                 (null? lease-conflicts))))
          (.o (:: @ OrgFleetConflictReport.)
              (admissible?)
              (source-path := canonical-path)
              (live-doc-digest)
              (live-import-digest)
              (proposal-count := (length proposals))
              (claim-rejections := rev-rejections)
              (concurrent-conflicts)
              (lease-conflicts)
              (actor-targets := (map (lambda (e) (cons (.ref e 'actor-id) (.ref e 'targets)))
                                     ordered-entries))))))))

;;; ---------------------------------------------------------------------------
;;; 4. Fail-Closed Multi-Actor Disjoint-Anchor Rebase Engine
;;; ---------------------------------------------------------------------------

(def (reconcile-concurrent-org-writebacks
      (source-path : :string)
      (before-org-text : :string)
      (proposals :~ list?)
      live-actors: (live-actors :~ list? := '())
      source-resolver: (source-resolver : :t := #f)
      catalog: (catalog : :t := DefaultOrgContractCatalog)
      live-import-digest: (live-import-digest :? :string := #f)
      now: (now : :fixnum := 0)
      generation: (generation : :fixnum := 1)
      cut: (cut : :fixnum := 1)
      evidence: (evidence :~ list? := '())
      case-signals: (case-signals :~ list? := '())
      extra-contract-definitions: (extra-contract-definitions :~ list? := '())
      max-proposer-role: (max-proposer-role :~ agentic-ai-lab-ai-agentic-context-trust-role? := 'observed-fact)
      before-compiled-graph: (before-compiled-graph : :t := #f))
  (let* ((canonical-path (normalize-confined-org-path "" source-path))
         (before-dig (compute-org-document-digest canonical-path before-org-text))
         (report (analyze-concurrent-org-writebacks
                  canonical-path before-org-text proposals
                  live-actors: live-actors
                  live-import-digest: live-import-digest
                  now: now
                  max-proposer-role: max-proposer-role)))
    (cond
     ((null? proposals)
      (.o (:: @ OrgFleetRebaseReceipt.)
          (accepted? := #t)
          (reason := 'org-fleet-writeback-noop)
          (source-path := canonical-path)
          (before-digest := before-dig)
          (after-digest := before-dig)
          (next-org-text := before-org-text)
          (applied-actor-ids := '())
          (conflict-report := report)
          (step-receipts := '())
          (final-writeback-receipt := #f)
          (marlin-handoff := #f)
          (human-inbox-items := '())
          (blocker-escalations := '())))
     ((not (.ref report 'admissible?))
      (let* ((rej (.ref report 'claim-rejections))
             (cc (.ref report 'concurrent-conflicts))
             (lc (.ref report 'lease-conflicts))
             (primary-reason
              (cond
               ((pair? rej) (.ref (car rej) 'reason))
               ((pair? lc) 'anchor-lease-conflict)
               (else 'concurrent-anchor-overlap)))
             (inbox-items
              (append
               (map (lambda (r)
                      (.o (kind := 'org-fleet-claim-rejected)
                          (source-path := canonical-path)
                          (actor-id := (.ref r 'actor-id))
                          (task-id := (.ref r 'task-id))
                          (reason := (.ref r 'reason))))
                    rej)
               (map (lambda (c)
                      (.o (kind := 'org-fleet-concurrent-overlap)
                          (source-path := canonical-path)
                          (actor-a := (.ref c 'actor-a))
                          (actor-b := (.ref c 'actor-b))
                          (target-a := (.ref c 'target-a))
                          (target-b := (.ref c 'target-b))
                          (reason := 'concurrent-anchor-overlap)))
                    cc)
               (map (lambda (l)
                      (.o (kind := 'org-fleet-lease-conflict)
                          (source-path := canonical-path)
                          (actor-id := (.ref l 'actor-id))
                          (target-anchor := (.ref l 'target-anchor))
                          (lease-owner := (.ref l 'lease-owner))
                          (reason := 'anchor-lease-conflict)))
                    lc)))
             (escalated-actors
              (delete-duplicates/hash
               (append (map (lambda (r) (.ref r 'actor-id)) rej)
                       (append-map (lambda (c) (list (.ref c 'actor-a) (.ref c 'actor-b))) cc)
                       (map (lambda (l) (.ref l 'actor-id)) lc))))
             (blockers
              (map (lambda (aid)
                     (.o (actor-id := aid)
                         (detour-mode := 'blocker-active)
                         (reason := primary-reason)
                         (source-path := canonical-path)))
                   escalated-actors)))
        (.o (:: @ OrgFleetRebaseReceipt.)
            (accepted? := #f)
            (reason := primary-reason)
            (source-path := canonical-path)
            (before-digest := before-dig)
            (after-digest := #f)
            (next-org-text := #f)
            (applied-actor-ids := '())
            (conflict-report := report)
            (step-receipts := '())
            (final-writeback-receipt := #f)
            (marlin-handoff := #f)
            (human-inbox-items := inbox-items)
            (blocker-escalations := blockers))))
     (else
      ;; Canonical deterministic ordering by `(actor-id, task-id)` ensures
      ;; byte-reproducible rebase; Lean 4 Slice 64 proves semantic commutativity.
      (let ((ordered
             (list-sort (lambda (a b)
                          (or (string<? (.ref a 'actor-id) (.ref b 'actor-id))
                              (and (equal? (.ref a 'actor-id) (.ref b 'actor-id))
                                   (string<? (.ref a 'task-id) (.ref b 'task-id)))))
                        proposals)))
        (let loop ((rest ordered)
                   (cur-text before-org-text)
                   (cur-ccg before-compiled-graph)
                   (cur-gen generation)
                   (applied-ids '())
                   (receipts-rev '())
                   (all-ops-rev '()))
          (if (null? rest)
            ;; Final combined receipt anchored at `before-org-text -> cur-text`
            ;; verifying Slice 62/63 across the ENTIRE rebased batch.
            (let* ((last-wb (car receipts-rev))
                   (after-dig (compute-org-document-digest canonical-path cur-text))
                   (final-adm (admit-agent-org-mutation
                               canonical-path before-org-text cur-text
                               source-resolver: source-resolver
                               catalog: catalog
                               proposer-role: (foldl (lambda (p acc)
                                                       (if (< (evidence-authority-rank (.ref p 'proposer-role))
                                                              (evidence-authority-rank acc))
                                                         (.ref p 'proposer-role)
                                                         acc))
                                                     (.ref (car ordered) 'proposer-role)
                                                     (cdr ordered))
                               generation: generation
                               cut: cut
                               evidence: evidence
                               case-signals: case-signals
                               extra-contract-definitions: extra-contract-definitions
                               before-compiled-graph: before-compiled-graph
                               after-admission-receipt: (.ref last-wb 'admission-receipt))))
              (if (not (.ref final-adm 'accepted?))
                (.o (:: @ OrgFleetRebaseReceipt.)
                    (accepted? := #f)
                    (reason := (.ref final-adm 'reason))
                    (source-path := canonical-path)
                    (before-digest := before-dig)
                    (after-digest := #f)
                    (next-org-text := #f)
                    (applied-actor-ids := '())
                    (conflict-report := report)
                    (step-receipts := (reverse receipts-rev))
                    (final-writeback-receipt := #f)
                    (marlin-handoff := #f)
                    (human-inbox-items := (list (.o (kind := 'org-fleet-final-admission-rejected)
                                                    (source-path := canonical-path)
                                                    (reason := (.ref final-adm 'reason)))))
                    (blocker-escalations := (map (lambda (aid)
                                                   (.o (actor-id := aid)
                                                       (detour-mode := 'blocker-active)
                                                       (reason := (.ref final-adm 'reason))
                                                       (source-path := canonical-path)))
                                                 (reverse applied-ids))))
                (let* ((combined-wb
                        (.o (:: @ OrgWritebackReceipt.)
                            (accepted? := #t)
                            (changed? := (not (equal? before-org-text cur-text)))
                            (reason := 'org-writeback-admitted)
                            (source-path := canonical-path)
                            (proposer-role := (.ref last-wb 'proposer-role))
                            (edit-count := (length all-ops-rev))
                            (before-digest := before-dig)
                            (after-digest := after-dig)
                            (next-org-text := cur-text)
                            (admission-receipt := final-adm)
                            (violations := '())
                            (diagnostics := #f)))
                       (handoff (org-writeback-receipt->marlin-handoff combined-wb)))
                  (.o (:: @ OrgFleetRebaseReceipt.)
                      (accepted? := #t)
                      (reason := 'org-fleet-rebase-admitted)
                      (source-path := canonical-path)
                      (before-digest := before-dig)
                      (after-digest := after-dig)
                      (next-org-text := cur-text)
                      (applied-actor-ids := (reverse applied-ids))
                      (conflict-report := report)
                      (step-receipts := (reverse receipts-rev))
                      (final-writeback-receipt := combined-wb)
                      (marlin-handoff := handoff)
                      (human-inbox-items := '())
                      (blocker-escalations := '())))))
            (let* ((p (car rest))
                   (wb (apply-governed-org-edits
                        canonical-path
                        cur-text
                        (.ref p 'edit-ops)
                        source-resolver: source-resolver
                        catalog: catalog
                        proposer-role: (.ref p 'proposer-role)
                        generation: cur-gen
                        cut: cut
                        evidence: evidence
                        case-signals: case-signals
                        extra-contract-definitions: extra-contract-definitions
                        before-compiled-graph: cur-ccg)))
              (if (not (.ref wb 'accepted?))
                (.o (:: @ OrgFleetRebaseReceipt.)
                    (accepted? := #f)
                    (reason := (.ref wb 'reason))
                    (source-path := canonical-path)
                    (before-digest := before-dig)
                    (after-digest := #f)
                    (next-org-text := #f)
                    (applied-actor-ids := '())
                    (conflict-report := report)
                    (step-receipts := (reverse (cons wb receipts-rev)))
                    (final-writeback-receipt := #f)
                    (marlin-handoff := #f)
                    (human-inbox-items := (list (.o (kind := 'org-fleet-step-writeback-rejected)
                                                    (source-path := canonical-path)
                                                    (actor-id := (.ref p 'actor-id))
                                                    (task-id := (.ref p 'task-id))
                                                    (reason := (.ref wb 'reason)))))
                    (blocker-escalations := (list (.o (actor-id := (.ref p 'actor-id))
                                                      (detour-mode := 'blocker-active)
                                                      (reason := (.ref wb 'reason))
                                                      (source-path := canonical-path)))))
                (let* ((step-adm (.ref wb 'admission-receipt))
                       (next-ccg (and (object? step-adm) (opt-ref step-adm 'compiled-context-graph #f))))
                  (loop (cdr rest)
                        (.ref wb 'next-org-text)
                        next-ccg
                        (+ cur-gen 1)
                        (cons (.ref p 'actor-id) applied-ids)
                        (cons wb receipts-rev)
                        (append (reverse (.ref p 'edit-ops)) all-ops-rev))))))))))))

;;; ---------------------------------------------------------------------------
;;; 5. Native `gerbil-ascent` Selective Upstream Policy Invalidation & Archive Gate
;;; ---------------------------------------------------------------------------

;;; Given a list of actor bindings `((.o (actor-id := ...) (task-id := ...) (import-graph := ig)) ...)`
;;; and a list of updated workspace-relative `.org` paths, computes exact transitive
;;; import-DAG invalidation using `gerbil-ascent` (Slice 64 Section 3):
;;;   - Dependent actors are flagged stale with exact triggering upstream paths +
;;;     bitemporal `advance-cut` / `defeater-discovered` events.
;;;   - Independent actors are guaranteed untouched (`unaffected-actors`).
(def (propagate-upstream-org-change
      (actor-bindings :~ list?)
      (updated-org-paths :~ list?))
  (let* ((norm-updated
          (delete-duplicates/hash
           (map (lambda (p) (normalize-confined-org-path "" p)) updated-org-paths)))
         (all-actor-ids (map (lambda (b) (.ref b 'actor-id)) actor-bindings))
         (all-files
          (append
           norm-updated
           (append-map
            (lambda (b)
              (let ((ig (.ref b 'import-graph)))
                (unless (org-import-graph? ig)
                  (error "propagate-upstream-org-change requires OrgImportGraph." (.ref b 'actor-id)))
                (append (.ref ig 'ordered-paths)
                        (append-map (lambda (e) (list (car e) (cadr e)))
                                    (.ref ig 'import-edges)))))
            actor-bindings))))
    (let-values (((act->i i->act) (index-strings all-actor-ids))
                 ((file->i i->file) (index-strings all-files)))
      (let* ((actor-node-rows (map (lambda (a) (list (hash-get act->i a)))
                                   (delete-duplicates/hash all-actor-ids)))
             (actor-imports-rows
              (append-map
               (lambda (b)
                 (let ((ai (hash-get act->i (.ref b 'actor-id)))
                       (ig (.ref b 'import-graph)))
                   (filter-map (lambda (p)
                                 (let ((fi (hash-get file->i p)))
                                   (and ai fi (list ai fi))))
                               (.ref ig 'ordered-paths))))
               actor-bindings))
             (import-edge-rows
              (append-map
               (lambda (b)
                 (filter-map (lambda (e)
                               (let ((fi (hash-get file->i (car e)))
                                     (ti (hash-get file->i (cadr e))))
                                 (and fi ti (list fi ti))))
                             (.ref (.ref b 'import-graph) 'import-edges)))
               actor-bindings))
             (updated-file-rows
              (filter-map (lambda (p)
                            (let ((fi (hash-get file->i p)))
                              (and fi (list fi))))
                          norm-updated))
             (frag
              (relational-fragment
               (import)
               (source
                (actor_node (a) actor-node-rows)
                (actor_imports_file (a f) actor-imports-rows)
                (import_edge (from_f to_f) import-edge-rows)
                (updated_file (f) updated-file-rows))
               (private
                (affected_file (f))
                (stale_import_actor (a f))
                (invalidated_actor (a))
                (unaffected_actor (a)))
               (export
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
             (sol (relational-solve (relational-admit (relational-compose (list frag) 1024 4096 4096))))
             (stale-pairs (relational-query sol frag 'stale_import_actor))
             (inv-ids (map (lambda (row) (vector-ref i->act (- (car row) 1)))
                           (relational-query sol frag 'invalidated_actor)))
             (unaff-ids (map (lambda (row) (vector-ref i->act (- (car row) 1)))
                             (relational-query sol frag 'unaffected_actor)))
             (invalidated-entries
              (map (lambda (aid)
                     (let* ((binding (find (lambda (b) (equal? (.ref b 'actor-id) aid)) actor-bindings))
                            (triggered
                             (delete-duplicates/hash
                              (filter-map (lambda (pair)
                                            (let ((pa (vector-ref i->act (- (car pair) 1)))
                                                  (pf (vector-ref i->file (- (cadr pair) 1))))
                                              (and (equal? pa aid)
                                                   (member pf norm-updated)
                                                   pf)))
                                          stale-pairs))))
                       (.o (actor-id := aid)
                           (task-id := (opt-ref binding 'task-id aid))
                           (triggered-upstream-paths := triggered)
                           (stale-import-digest := (.ref (.ref binding 'import-graph) 'import-digest)))))
                   inv-ids))
             (events
              (map (lambda (entry)
                     (.o (event-kind := 'defeater-discovered)
                         (actor-id := (.ref entry 'actor-id))
                         (task-id := (.ref entry 'task-id))
                         (obligation-id := (opt-ref (find (lambda (b) (equal? (.ref b 'actor-id) (.ref entry 'actor-id)))
                                                          actor-bindings)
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
      (actor :~ task-actor?)
      (obligation-graph :~ obligation-graph?)
      pending-org-conflicts: (pending-org-conflicts :~ list? := '())
      actor-import-digest: (actor-import-digest :? :string := #f)
      live-import-digest: (live-import-digest :? :string := #f))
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

;;; ---------------------------------------------------------------------------
;;; 6. Governed Durable Org Claim / Handover Writeback Bridge (Eliminates Bypass)
;;; ---------------------------------------------------------------------------

;;; Applies a durable shared-context `:OWNER_ACTOR:` lease claim strictly through
;;; `apply-governed-org-edits` + Slice 64 active-lease exclusivity so durable
;;; claim writes can NEVER bypass universal Org contracts or Slice 62/63/64!
(def (governed-durable-org-claim-writeback
      (source-path : :string)
      (before-org-text : :string)
      (node-id : :string)
      (actor-id : :string)
      (worktree : :string)
      (lease-epoch : :fixnum)
      now: (now : :fixnum := 0)
      ttl: (ttl : :fixnum := 120)
      source-resolver: (source-resolver : :t := #f)
      catalog: (catalog : :t := DefaultOrgContractCatalog)
      proposer-role: (proposer-role :~ agentic-ai-lab-ai-agentic-context-trust-role? := 'observed-fact)
      evidence: (evidence :~ list? := '())
      before-compiled-graph: (before-compiled-graph : :t := #f))
  (let* ((canonical-path (normalize-confined-org-path "" source-path))
         (before-dig (compute-org-document-digest canonical-path before-org-text))
         (claim-ops
          (list (org-edit-upsert-properties
                 node-id
                 (list (cons "OWNER_ACTOR" actor-id)
                       (cons "CLAIM_STATE" "claimed-active")
                       (cons "CLAIM_LEASE_EPOCH" (number->string lease-epoch))
                       (cons "CLAIM_HEARTBEAT_AT" (number->string now))
                       (cons "CLAIM_TTL_SEC" (number->string ttl))
                       (cons "CLAIM_WORKTREE" worktree))
                 #f)))
         ;; Delegate directly to `gerbil-ascent` `analyze-concurrent-org-writebacks`
         ;; so active foreign leases on ANY ancestor OR descendant subtree also block!
         (probe-prop (make-org-worktree-writeback-proposal
                      actor-id (string-append "claim:" node-id) worktree 1
                      canonical-path before-dig claim-ops
                      proposer-role: proposer-role))
         (analysis (analyze-concurrent-org-writebacks
                    canonical-path before-org-text (list probe-prop)
                    now: now max-proposer-role: proposer-role))
         (lease-viols (.ref analysis 'lease-conflicts)))
    (if (pair? lease-viols)
      (.o (:: @ OrgWritebackReceipt.)
          (accepted? := #f)
          (changed? := #f)
          (reason := 'anchor-lease-conflict)
          (source-path := canonical-path)
          (proposer-role)
          (edit-count := 0)
          (before-digest := before-dig)
          (after-digest := #f)
          (next-org-text := #f)
          (admission-receipt := #f)
          (violations := (map (lambda (v)
                                (list 'anchor-lease-conflict
                                      (.ref v 'target-anchor)
                                      (.ref v 'leased-anchor)
                                      (.ref v 'lease-owner)))
                              lease-viols))
          (diagnostics := "Target anchor overlaps an active foreign durable lease"))
      (apply-governed-org-edits
       canonical-path
       before-org-text
       claim-ops
       source-resolver: source-resolver
       catalog: catalog
       proposer-role: proposer-role
       evidence: evidence
       before-compiled-graph: before-compiled-graph))))

;;; Applies a custody handover of an actively leased anchor strictly through
;;; `apply-governed-org-edits`, verifying current owner or explicit endorsement.
(def (governed-durable-org-handover-writeback
      (source-path : :string)
      (before-org-text : :string)
      (node-id : :string)
      (from-actor-id : :string)
      (next-actor-id : :string)
      (next-worktree : :string)
      (next-lease-epoch : :fixnum)
      custody-oid: (custody-oid : :string := "custody:transfer")
      now: (now : :fixnum := 0)
      ttl: (ttl : :fixnum := 120)
      source-resolver: (source-resolver : :t := #f)
      catalog: (catalog : :t := DefaultOrgContractCatalog)
      proposer-role: (proposer-role :~ agentic-ai-lab-ai-agentic-context-trust-role? := 'observed-fact)
      evidence: (evidence :~ list? := '())
      before-compiled-graph: (before-compiled-graph : :t := #f))
  (let* ((canonical-path (normalize-confined-org-path "" source-path))
         (active-leases (extract-org-active-leases before-org-text now))
         (existing (find (lambda (l) (equal? (.ref l 'anchor-id) node-id)) active-leases)))
    (if (and existing
             (not (equal? (.ref existing 'owner-actor) from-actor-id))
             (< (evidence-authority-rank proposer-role) (evidence-authority-rank 'user-intent)))
      (.o (:: @ OrgWritebackReceipt.)
          (accepted? := #f)
          (changed? := #f)
          (reason := 'unauthorized-lease-handover)
          (source-path := canonical-path)
          (proposer-role)
          (edit-count := 0)
          (before-digest := (compute-org-document-digest canonical-path before-org-text))
          (after-digest := #f)
          (next-org-text := #f)
          (admission-receipt := #f)
          (violations := (list (list 'unauthorized-lease-handover node-id (.ref existing 'owner-actor) from-actor-id)))
          (diagnostics := "Non-owner handover below user-intent authority rejected fail-closed"))
      (apply-governed-org-edits
       canonical-path
       before-org-text
       (list (org-edit-upsert-properties
              node-id
              (list (cons "OWNER_ACTOR" next-actor-id)
                    (cons "CLAIM_STATE" "claimed-active")
                    (cons "CLAIM_LEASE_EPOCH" (number->string next-lease-epoch))
                    (cons "CLAIM_HEARTBEAT_AT" (number->string now))
                    (cons "CLAIM_TTL_SEC" (number->string ttl))
                    (cons "CLAIM_WORKTREE" next-worktree)
                    (cons "CUSTODY_OID" custody-oid))
              #f))
       source-resolver: source-resolver
       catalog: catalog
       proposer-role: proposer-role
       evidence: evidence
       before-compiled-graph: before-compiled-graph))))
