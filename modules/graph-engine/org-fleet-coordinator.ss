;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Pure Multi-Actor Concurrent Org-Context Fleet Coordinator &
;;; Cross-Worktree Writeback Algebra (`modules/graph-engine/org-fleet-coordinator.ss`).
;;; Re-exports modularized `org-fleet-leases.ss`.

(import (only-in :clan/poo/object .def .o .ref .slot? object?)
        (only-in :clan/poo/type Type. define-type)
        (only-in :std/error exception->string)
        (only-in :std/list/list every filter filter-map find foldl append-map delete-duplicates/hash)
        (only-in :std/string/misc string-trim)
        (only-in :gerbil-ascent/program/api
                 relational-fragment relational-compose
                 relational-prepare-queries relational-open-session
                 relational-session-prepare-replacements)
        (only-in :tao3k/agentic-ai-lab/modules/query/semantic/orgize-source-interface
                 org-edit-op? org-edit-upsert-properties)
        (only-in :tao3k/agentic-ai-lab/modules/ai-agentic-context/types
                 agentic-ai-lab-ai-agentic-context-trust-role?)
        (only-in :tao3k/agentic-ai-lab/modules/ai-agentic-context/funs-scope
                 agentic-ai-lab-ai-agentic-context-digest)
        (only-in :tao3k/agentic-ai-lab/modules/ai-agentic-context/org-contract/elements
                 DefaultOrgContractCatalog)
        (only-in :tao3k/agentic-ai-lab/modules/ai-agentic-context/org-contract/paths
                 normalize-confined-org-path)
        "obligation-graph.ss"
        "task-actor.ss"
        "org-context-compiler.ss"
        "org-context-writeback.ss"
        "org-fleet-leases.ss")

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


(def (org-worktree-writeback-proposal? v) => :boolean
  (if (and (object? v)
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
           (eq? (.ref v 'action-authorized?) #f))
    #t #f))

(define-type (OrgWorktreeWritebackProposalType @ Type.)
  .element?: org-worktree-writeback-proposal?)

(def (org-fleet-conflict-report? v) => :boolean
  (if (and (object? v)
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
           (eq? (.ref v 'action-authorized?) #f))
    #t #f))

(define-type (OrgFleetConflictReportType @ Type.)
  .element?: org-fleet-conflict-report?)

(def (org-fleet-rebase-receipt? v) => :boolean
  (if (and (object? v)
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
           (eq? (.ref v 'action-authorized?) #f))
    #t #f))

(define-type (OrgFleetRebaseReceiptType @ Type.)
  .element?: org-fleet-rebase-receipt?)


(def (make-org-worktree-writeback-proposal
      actor-id
      task-id
      worktree
      fencing-epoch
      source-path
      base-doc-digest
      edit-ops
      base-import-digest: (base-import-digest #f)
      proposer-role: (proposer-role 'model-proposal))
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
;;; 3. Native `gerbil-ascent` Concurrent Conflict & Lease Analysis (Slice 64)
;;; ---------------------------------------------------------------------------

(def *fleet-conflicts-session-mutex* (make-mutex 'fleet-conflicts-session))
(def *fleet-conflicts-session-state* #f)

(def (ensure-fleet-conflicts-session!)
  (or *fleet-conflicts-session-state*
      (let* ((frag
              (relational-fragment
               (import)
               (source
                (anchor_node (a) '())
                (anchor_parent (p c) '())
                (proposal_actor (p act) '())
                (proposal_target (p a) '())
                (active_lease (a owner) '()))
               (private
                (anchor_ancestor (p c))
                (anchor_overlaps (a b))
                (concurrent_conflict (p1 p2 t1 t2))
                (lease_conflict (p act t la owner)))
               (export
                (anchor_node anchor_node)
                (anchor_parent anchor_parent)
                (proposal_actor proposal_actor)
                (proposal_target proposal_target)
                (active_lease active_lease)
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
             (composed (relational-compose (list frag) 1024 4096 4096))
             (sess (relational-open-session composed))
             (prep-rep (relational-session-prepare-replacements sess frag))
             (prep-q (relational-prepare-queries frag '(concurrent_conflict lease_conflict)))
             (state (vector prep-rep prep-q)))
        (set! *fleet-conflicts-session-state* state)
        state)))

;;; Analyzes a batch of concurrent `OrgWorktreeWritebackProposal.`s targeting
;;; `source-path` / `before-org-text` against live `TaskActor.`s, `live-import-digest`,
;;; active Orgize leases, and transitive Orgize headline containment via `gerbil-ascent`.
(def (analyze-concurrent-org-writebacks
      source-path
      before-org-text
      proposals
      live-actors: (live-actors '())
      live-import-digest: (live-import-digest #f)
      now: (now 0)
      max-proposer-role: (max-proposer-role 'observed-fact))
  (let-values (((hierarchy leases) (extract-org-anchor-hierarchy-and-leases before-org-text now)))
    (let* ((canonical-path (normalize-confined-org-path "" source-path))
           (live-doc-digest (compute-org-document-digest canonical-path before-org-text))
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
             (using (why :- :symbol)
               (set! claim-rejections
               (cons (.o (actor-id := aid) (task-id := tid) (worktree := wt)
                         (fencing-epoch := ep) (reason := why))
                     claim-rejections))))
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
               (replacements
                (list (cons 'anchor_node anchor-node-rows)
                      (cons 'anchor_parent anchor-parent-rows)
                      (cons 'proposal_actor proposal-actor-rows)
                      (cons 'proposal_target proposal-target-rows)
                      (cons 'active_lease lease-rows)))
               (qres
                (begin
                  (mutex-lock! *fleet-conflicts-session-mutex*)
                  (try
                   (let* ((state (ensure-fleet-conflicts-session!))
                          (sol ((vector-ref state 0) replacements)))
                     ((vector-ref state 1) sol))
                   (catch (e)
                     (set! *fleet-conflicts-session-state* #f)
                     (raise e))
                   (finally
                    (mutex-unlock! *fleet-conflicts-session-mutex*)))))
               (raw-conflicts (car qres))
               (raw-lease-viols (cadr qres))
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
                                     ordered-entries)))))))))

;;; ---------------------------------------------------------------------------
;;; 4. Fail-Closed Multi-Actor Disjoint-Anchor Rebase Engine
;;; ---------------------------------------------------------------------------

(def (reconcile-concurrent-org-writebacks
      source-path
      before-org-text
      proposals
      live-actors: (live-actors '())
      source-resolver: (source-resolver #f)
      context-layer: (context-layer #f)
      catalog: (catalog DefaultOrgContractCatalog)
      live-import-digest: (live-import-digest #f)
      now: (now 0)
      generation: (generation 1)
      cut: (cut 1)
      evidence: (evidence '())
      case-signals: (case-signals '())
      extra-contract-definitions: (extra-contract-definitions '())
      max-proposer-role: (max-proposer-role 'observed-fact)
      before-compiled-graph: (before-compiled-graph #f))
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
                               context-layer: context-layer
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
                        context-layer: context-layer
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
;;; 6. Governed Durable Org Claim / Handover Writeback Bridge (Eliminates Bypass)
;;; ---------------------------------------------------------------------------

;;; Applies a durable shared-context `:OWNER_ACTOR:` lease claim strictly through
;;; `apply-governed-org-edits` + Slice 64 active-lease exclusivity so durable
;;; claim writes can NEVER bypass universal Org contracts or Slice 62/63/64!
(def (governed-durable-org-claim-writeback
      source-path
      before-org-text
      node-id
      actor-id
      worktree
      lease-epoch
      now: (now 0)
      ttl: (ttl 120)
      source-resolver: (source-resolver #f)
      context-layer: (context-layer #f)
      catalog: (catalog DefaultOrgContractCatalog)
      proposer-role: (proposer-role 'observed-fact)
      evidence: (evidence '())
      before-compiled-graph: (before-compiled-graph #f))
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
       context-layer: context-layer
       catalog: catalog
       proposer-role: proposer-role
       evidence: evidence
       before-compiled-graph: before-compiled-graph))))

;;; Applies a custody handover of an actively leased anchor strictly through
;;; `apply-governed-org-edits`, verifying current owner or explicit endorsement.
(def (governed-durable-org-handover-writeback
      source-path
      before-org-text
      node-id
      from-actor-id
      next-actor-id
      next-worktree
      next-lease-epoch
      custody-oid: (custody-oid "custody:transfer")
      now: (now 0)
      ttl: (ttl 120)
      source-resolver: (source-resolver #f)
      context-layer: (context-layer #f)
      catalog: (catalog DefaultOrgContractCatalog)
      proposer-role: (proposer-role 'observed-fact)
      evidence: (evidence '())
      before-compiled-graph: (before-compiled-graph #f))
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
       context-layer: context-layer
       catalog: catalog
       proposer-role: proposer-role
       evidence: evidence
       before-compiled-graph: before-compiled-graph))))

