;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Pure POO Adaptive Multi-Step Decision Tree Cursor Advancement & Fail-Closed
;;; Bitemporal Drift / Unexpected-Outcome / Conflict Re-Planning Engine
;;; (`modules/evidence-assessment/hypothesis-tree-cursor.ss`,
;;;  Lean 4 Slice 83).
;;;
;;; Boundary & Core Invariants (AGENTS.md Core Invariant #7 + Slice 83):
;;;   1. 100% pure Scheme / POO — ZERO SQLite, ZERO disk I/O, ZERO eval, ZERO
;;;      silent exception swallowing. Composes directly with
;;;      `hypothesis-journal-projection.ss`, `hypothesis-observation-reseal.ss`,
;;;      and `hypothesis-decision-tree.ss`.
;;;   2. Fast-path O(depth) cursor advancement (`<= 3` steps):
;;;      - Walks admitted read-discriminator observations down a cached
;;;        `BoundedDecisionTreePlan.` without recomputing the full minimax tree.
;;;      - Strictly decreases remaining depth on every walked step.
;;;      - Preserves `'read-discriminator`-only purity at every descendant node.
;;;   3. Fail-closed re-planning triggers (zero silent fallback / collapse):
;;;      - `'unresolved-conflict`: any unresolved multi-investigator observation
;;;        or reseal conflict.
;;;      - `'bitemporal-lineage-drift`: live journal-projected invalidated
;;;        evidence set differs from the prior plan's invalidated evidence set.
;;;      - `'stale-plan-digest`: caller-supplied expected plan digest does not
;;;        match `(.ref prior-plan 'semantic-digest)`.
;;;      - `'unexpected-outcome`: an admitted observation mismatches the active
;;;        branch ID, reports an outcome absent from `children`, or arrives
;;;        after reaching a `'leaf`.
;;;      - On ANY trigger, sets `status: 'replan-required`, `fast-path-hit?: #f`,
;;;        `replan-executed?: #t`, and builds a fresh bounded decision tree
;;;        against live WAL state (`all-nodes-read-discriminators?: #t`).
;;;   4. Unconditional non-authority EVEN when `'converged` to `<= 1` surviving
;;;      hypothesis (`authenticates-evidence?: #f`, `establishes-attribution?: #f`,
;;;      `grants-tool-execution?: #f`, `authorizes-effect?: #f`,
;;;      `runtime-executed?: #f`, `action-authorized?: #f`,
;;;      `destructive-auto-authorized?: #f`, `wal-mutated?: #f`).

(import (only-in :clan/poo/object .o .ref)
        (only-in :std/list/list every filter)
        "hypothesis-governance-base.ss"
        "hypothesis-branch-matrix.ss"
        "hypothesis-journal-projection.ss"
        "hypothesis-observation-reseal.ss"
        "hypothesis-decision-tree.ss")

(export +decision-tree-cursor-statuses+
        +decision-tree-replan-reasons+
        DecisionTreeCursorStep.
        DecisionTreeCursorStepType
        decision-tree-cursor-step?
        DecisionTreeCursorResult.
        DecisionTreeCursorResultType
        decision-tree-cursor-result?
        compute-evidence-lineage-invalidated-ids
        walk-decision-tree-cursor
        advance-bounded-decision-tree-cursor)

(def +decision-tree-cursor-statuses+ '(on-track converged replan-required))
(def +decision-tree-replan-reasons+
  '(unresolved-conflict bitemporal-lineage-drift stale-plan-digest unexpected-outcome))

(def %sorted-unique-strings sorted-unique-strings)
(def %digest canonical-sha256-digest)

;;; ---------------------------------------------------------------------------
;;; 1. Incrementally Inherited POO Prototypes & Types — Decision Tree Cursor
;;; ---------------------------------------------------------------------------

(def DecisionTreeCursorStep.
  (.o (:: self NonAuthoritativeObject.)
      kind: 'agentic-ai-lab.evidence-assessment.decision-tree-cursor-step.v1
      step-index: 0
      branch-id: ""
      observation-id: ""
      observed-value: ""
      matched-outcome: ""
      remaining-depth-after: 0
      remaining-surviving-count-after: 0
      json-alist:
      (list (cons "step_index" (.ref self 'step-index))
            (cons "branch_id" (.ref self 'branch-id))
            (cons "observation_id" (.ref self 'observation-id))
            (cons "observed_value" (.ref self 'observed-value))
            (cons "matched_outcome" (.ref self 'matched-outcome))
            (cons "remaining_depth_after" (.ref self 'remaining-depth-after))
            (cons "remaining_surviving_count_after"
                  (.ref self 'remaining-surviving-count-after)))))

(def DecisionTreeCursorStepType
  (make-governance-type
   'agentic-ai-lab.evidence-assessment.decision-tree-cursor-step.v1
   '(step-index branch-id observation-id observed-value matched-outcome
     remaining-depth-after remaining-surviving-count-after)
   (lambda (v)
     (and (fixnum? (.ref v 'step-index)) (fx>= (.ref v 'step-index) 0)
          (every (lambda (s) (non-empty-text? (.ref v s)))
                 '(branch-id observation-id observed-value))
          (equal? (.ref v 'observed-value) (.ref v 'matched-outcome))
          (fixnum? (.ref v 'remaining-depth-after)) (fx>= (.ref v 'remaining-depth-after) 0)
          (fixnum? (.ref v 'remaining-surviving-count-after))
          (fx>= (.ref v 'remaining-surviving-count-after) 0)))
   require-non-auth?: #f))

(def (decision-tree-cursor-step? v) => :boolean
  (if ((.ref DecisionTreeCursorStepType '.element?) v) #t #f))

(def DecisionTreeCursorResult.
  (.o (:: self HypotheticalReadOnlyResult.)
      kind: 'agentic-ai-lab.evidence-assessment.decision-tree-cursor-result.v1
      status: 'on-track
      replan-reasons: '()
      fast-path-hit?: #f
      replan-executed?: #f
      prior-plan-digest: ""
      prior-lineage-signature-digest: ""
      live-lineage-signature-digest: ""
      prior-invalidated-evidence-ids: '()
      live-invalidated-evidence-ids: '()
      walked-steps: '()
      walked-step-count: 0
      prior-tree-depth: 0
      active-node: #f
      remaining-depth: 0
      recommended-next-branch-id: ""
      remaining-surviving-hypothesis-ids: '()
      remaining-surviving-count: 0
      worst-case-remaining-surviving: 0
      best-case-remaining-surviving: 0
      worst-case-total-cost: 0
      all-nodes-read-discriminators?: #t
      excluded-destructive-branch-ids: '()
      replanned-plan: #f
      adjudicated-reconciliation-report: #f
      semantic-digest: ""
      (json-alist (sup)
        (let ((rep-plan (.ref self 'replanned-plan)))
          (append
           (list (cons "status" (symbol->string (.ref self 'status)))
                 (cons "replan_reasons" (map symbol->string (.ref self 'replan-reasons)))
                 (cons "fast_path_hit" (.ref self 'fast-path-hit?))
                 (cons "replan_executed" (.ref self 'replan-executed?))
                 (cons "prior_plan_digest" (.ref self 'prior-plan-digest))
                 (cons "prior_lineage_signature_digest"
                       (.ref self 'prior-lineage-signature-digest))
                 (cons "live_lineage_signature_digest"
                       (.ref self 'live-lineage-signature-digest))
                 (cons "prior_invalidated_evidence_ids"
                       (.ref self 'prior-invalidated-evidence-ids))
                 (cons "live_invalidated_evidence_ids"
                       (.ref self 'live-invalidated-evidence-ids))
                 (cons "walked_steps" (map object->json-table (.ref self 'walked-steps)))
                 (cons "walked_step_count" (.ref self 'walked-step-count))
                 (cons "prior_tree_depth" (.ref self 'prior-tree-depth))
                 (cons "active_node" (object->json-table (.ref self 'active-node)))
                 (cons "remaining_depth" (.ref self 'remaining-depth))
                 (cons "recommended_next_branch_id" (.ref self 'recommended-next-branch-id))
                 (cons "remaining_surviving_hypothesis_ids"
                       (.ref self 'remaining-surviving-hypothesis-ids))
                 (cons "remaining_surviving_count" (.ref self 'remaining-surviving-count))
                 (cons "worst_case_remaining_surviving"
                       (.ref self 'worst-case-remaining-surviving))
                 (cons "best_case_remaining_surviving"
                       (.ref self 'best-case-remaining-surviving))
                 (cons "worst_case_total_cost" (.ref self 'worst-case-total-cost))
                 (cons "all_nodes_read_discriminators"
                       (.ref self 'all-nodes-read-discriminators?))
                 (cons "excluded_destructive_branch_ids"
                       (.ref self 'excluded-destructive-branch-ids))
                 (cons "replanned_plan" (if rep-plan (object->json-table rep-plan) #f))
                 (cons "adjudicated_reconciliation"
                       (object->json-table (.ref self 'adjudicated-reconciliation-report)))
                 (cons "semantic_digest" (.ref self 'semantic-digest)))
           (sup))))))

(def DecisionTreeCursorResultType
  (make-governance-type
   'agentic-ai-lab.evidence-assessment.decision-tree-cursor-result.v1
   '(status replan-reasons fast-path-hit? replan-executed?
     prior-plan-digest prior-lineage-signature-digest live-lineage-signature-digest
     prior-invalidated-evidence-ids live-invalidated-evidence-ids
     walked-steps walked-step-count prior-tree-depth active-node remaining-depth
     recommended-next-branch-id remaining-surviving-hypothesis-ids
     remaining-surviving-count worst-case-remaining-surviving
     best-case-remaining-surviving worst-case-total-cost
     all-nodes-read-discriminators? excluded-destructive-branch-ids
     replanned-plan adjudicated-reconciliation-report semantic-digest)
   (lambda (v)
     (and (if (memq (.ref v 'status) +decision-tree-cursor-statuses+) #t #f)
          (list? (.ref v 'replan-reasons))
          (every (lambda (r) (if (memq r +decision-tree-replan-reasons+) #t #f))
                 (.ref v 'replan-reasons))
          (boolean? (.ref v 'fast-path-hit?))
          (boolean? (.ref v 'replan-executed?))
          (not (and (.ref v 'fast-path-hit?) (.ref v 'replan-executed?)))
          (list? (.ref v 'walked-steps))
          (every decision-tree-cursor-step? (.ref v 'walked-steps))
          (bounded-decision-tree-node? (.ref v 'active-node))
          (eq? (.ref v 'all-nodes-read-discriminators?) #t)
          (decision-tree-all-read-discriminators? (.ref v 'active-node))
          (fixnum? (.ref v 'remaining-depth))
          (fx>= (.ref v 'remaining-depth) 0)
          (fx<= (.ref v 'remaining-depth) +max-decision-tree-depth+)
          (or (not (.ref v 'replanned-plan))
              (bounded-decision-tree-plan? (.ref v 'replanned-plan)))
          (adjudicated-reconciliation-report? (.ref v 'adjudicated-reconciliation-report))
          (non-empty-text? (.ref v 'semantic-digest))))))

(def (decision-tree-cursor-result? v) => :boolean
  (if ((.ref DecisionTreeCursorResultType '.element?) v) #t #f))

;;; ---------------------------------------------------------------------------
;;; 2. Pure Bitemporal Lineage Invalidation Signature (Slice 83 Part 2)
;;; ---------------------------------------------------------------------------

;;; Projects `journal-mutations` (with `reseals` monotonically applied onto
;;; `evidence-seals`) onto `evidence-nodes` and returns
;;; `(values sorted-invalidated-evidence-ids lineage-signature-digest)`.
(def (compute-evidence-lineage-invalidated-ids
      evidence-nodes
      journal-mutations
      query-valid-time
      query-knowledge-time
      evidence-seals: (evidence-seals '())
      reseals: (reseals '())
      query-clock-domain: (query-clock-domain +default-hypothesis-bitemporal-clock-domain+))
  (let-values (((effective-seals _applied-reseals)
                (validate-and-apply-evidence-reseals evidence-seals reseals)))
    (let-values (((projected-nodes reopened-ids _inv-muts uncertain-ids)
                  (project-journal-mutations-onto-evidence-nodes
                   evidence-nodes
                   journal-mutations
                   query-valid-time
                   query-knowledge-time
                   evidence-seals: effective-seals
                   query-clock-domain: query-clock-domain)))
      (let* ((stale-or-retracted
              (map (lambda (n) (.ref n 'evidence-id))
                   (filter (lambda (n)
                             (or (.ref n 'retracted?)
                                 (not (.ref n 'fresh?))))
                           projected-nodes)))
             (invalidated
              (%sorted-unique-strings
               (append stale-or-retracted reopened-ids uncertain-ids)))
             (sig-digest
              (%digest (list 'evidence-lineage-invalidated.v1
                             query-clock-domain
                             invalidated))))
        (values invalidated sig-digest)))))

;;; ---------------------------------------------------------------------------
;;; 3. Pure O(depth) Decision Tree Cursor Walker (Slice 83 Part 1)
;;; ---------------------------------------------------------------------------

(def (%lookup-decision-tree-child children observed-value)
  (let loop ((rest children))
    (cond
     ((null? rest) #f)
     ((equal? (.ref (car rest) 'predicted-outcome) observed-value)
      (car rest))
     (else (loop (cdr rest))))))

(def (%canonical-observation-order (observations : :list)) => :list
  (list-sort
   (lambda (a b)
     (let ((ka (.ref a 'observed-knowledge-time))
           (kb (.ref b 'observed-knowledge-time)))
       (cond
        ((fx< ka kb) #t)
        ((fx> ka kb) #f)
        (else
         (let ((va (.ref a 'observed-valid-time))
               (vb (.ref b 'observed-valid-time)))
           (cond
            ((fx< va vb) #t)
            ((fx> va vb) #f)
            (else (string<? (.ref a 'observation-id)
                            (.ref b 'observation-id)))))))))
   observations))

;;; Walks an ordered list of admitted `DiscriminatorObservationSpec.` down
;;; `root-node`. Returns `(values matched? active-node walked-steps)`.
;;; Fails closed (`matched? = #f`) on any branch mismatch, unexpected outcome,
;;; or extra observation past a `'leaf`.
(def (walk-decision-tree-cursor root-node (observations : :list))
  (unless (and (bounded-decision-tree-node? root-node)
               (decision-tree-all-read-discriminators? root-node))
    (error "walk-decision-tree-cursor requires read-discriminator BoundedDecisionTreeNode."
           root-node))
  (unless (every discriminator-observation-spec? observations)
    (error "walk-decision-tree-cursor requires DiscriminatorObservationSpec. list"
           observations))
  (let loop ((node root-node)
             (rest observations)
             (idx 0)
             (acc '()))
    (if (null? rest)
      (values #t node (reverse acc))
      (let ((obs (car rest)))
        (if (not (eq? (.ref node 'node-kind) 'branch))
          (values #f node (reverse acc))
          (let ((expected-bid (.ref node 'branch-id))
                (obs-bid (.ref obs 'branch-id)))
            (if (not (equal? obs-bid expected-bid))
              (values #f node (reverse acc))
              (let ((child (%lookup-decision-tree-child
                            (.ref node 'children)
                            (.ref obs 'observed-value))))
                (if (not child)
                  (values #f node (reverse acc))
                  (let* ((sub (.ref child 'subtree))
                         (step (.o (:: @ DecisionTreeCursorStep.)
                                   (step-index := idx)
                                   (branch-id := expected-bid)
                                   (observation-id := (.ref obs 'observation-id))
                                   (observed-value := (.ref obs 'observed-value))
                                   (matched-outcome := (.ref child 'predicted-outcome))
                                   (remaining-depth-after := (.ref sub 'depth))
                                   (remaining-surviving-count-after :=
                                    (.ref sub 'remaining-surviving-count)))))
                    (loop sub (cdr rest) (fx+ idx 1) (cons step acc))))))))))))

;;; ---------------------------------------------------------------------------
;;; 4. Adaptive Cursor Advancement & Fail-Closed Re-Planner (Slice 83 Part 3)
;;; ---------------------------------------------------------------------------

(def (%node-canonical-sexpr node)
  (list (.ref node 'node-kind)
        (.ref node 'branch-id)
        (.ref node 'branch-kind)
        (.ref node 'step-cost)
        (.ref node 'cumulative-cost)
        (.ref node 'depth)
        (.ref node 'surviving-hypothesis-ids)
        (.ref node 'worst-case-remaining-surviving)
        (.ref node 'best-case-remaining-surviving)
        (.ref node 'worst-case-total-cost)
        (map (lambda (c)
               (list (.ref c 'predicted-outcome)
                     (%node-canonical-sexpr (.ref c 'subtree))))
             (.ref node 'children))))

(def (advance-bounded-decision-tree-cursor
      prior-plan: prior-plan
      hypotheses: hypotheses
      branches: branches
      evidence-nodes: evidence-nodes
      evidence-seals: (evidence-seals '())
      journal-mutations: (journal-mutations '())
      query-valid-time: (query-valid-time 0)
      query-knowledge-time: (query-knowledge-time 0)
      query-clock-domain: (query-clock-domain +default-hypothesis-bitemporal-clock-domain+)
      observations: (observations '())
      reseals: (reseals '())
      adjudications: (adjudications '())
      baseline-observation-ids: (baseline-observation-ids '())
      prior-invalidated-evidence-ids: (prior-invalidated-evidence-ids '())
      expected-prior-plan-digest: (expected-prior-plan-digest #f)
      branch-costs: (branch-costs '())
      max-depth: (max-depth #f)
      policy: (policy DefaultHypothesisBranchMatrixPolicy))
  (unless (bounded-decision-tree-plan? prior-plan)
    (error "advance-bounded-decision-tree-cursor requires BoundedDecisionTreePlan." prior-plan))
  (unless (and (list? baseline-observation-ids) (every string? baseline-observation-ids))
    (error "advance-bounded-decision-tree-cursor requires string list baseline-observation-ids"))
  (unless (and (list? prior-invalidated-evidence-ids) (every string? prior-invalidated-evidence-ids))
    (error "advance-bounded-decision-tree-cursor requires string list prior-invalidated-evidence-ids"))
  (unless (or (not expected-prior-plan-digest) (string? expected-prior-plan-digest))
    (error "advance-bounded-decision-tree-cursor requires string or #f expected-prior-plan-digest"))
  (let* ((effective-max-depth
          (if (fixnum? max-depth)
            (min (max 0 max-depth) +max-decision-tree-depth+)
            (.ref prior-plan 'effective-max-depth)))
         (prior-root (.ref prior-plan 'root-node))
         (prior-digest (.ref prior-plan 'semantic-digest))
         (prior-invalidated (%sorted-unique-strings prior-invalidated-evidence-ids))
         (prior-lineage-digest
          (%digest (list 'evidence-lineage-invalidated.v1
                         query-clock-domain
                         prior-invalidated)))
         (adj-report
          (reconcile-observations-with-adjudications
           observations reseals adjudications
           query-clock-domain: query-clock-domain))
         (has-unresolved-conflict?
          (or (not (null? (.ref adj-report 'unresolved-observation-conflicts)))
              (not (null? (.ref adj-report 'reseal-conflicts))))))
    (let-values (((live-invalidated live-lineage-digest)
                  (compute-evidence-lineage-invalidated-ids
                   evidence-nodes
                   journal-mutations
                   query-valid-time
                   query-knowledge-time
                   evidence-seals: evidence-seals
                   reseals: (.ref adj-report 'merged-reseals)
                   query-clock-domain: query-clock-domain)))
      (let* ((lineage-drift? (not (equal? prior-invalidated live-invalidated)))
             (stale-digest?
              (and (string? expected-prior-plan-digest)
                   (> (string-length expected-prior-plan-digest) 0)
                   (not (equal? expected-prior-plan-digest prior-digest))))
             (baseline-set (make-hash-table))
             (_fill-baseline
              (for-each (lambda (oid) (hash-put! baseline-set oid #t))
                        baseline-observation-ids))
             (new-admitted-obs
              (%canonical-observation-order
               (filter (lambda (o) (not (hash-key? baseline-set (.ref o 'observation-id))))
                       (.ref adj-report 'admitted-observations)))))
        (let-values (((walk-ok? walked-node walked-steps)
                      (walk-decision-tree-cursor prior-root new-admitted-obs)))
          (let* ((reasons
                  (append
                   (if has-unresolved-conflict? '(unresolved-conflict) '())
                   (if lineage-drift? '(bitemporal-lineage-drift) '())
                   (if stale-digest? '(stale-plan-digest) '())
                   (if (not walk-ok?) '(unexpected-outcome) '())))
                 (excluded-destructive
                  (list-sort string<?
                             (map (lambda (b) (.ref b 'branch-id))
                                  (filter (lambda (b)
                                            (not (eq? (.ref b 'branch-kind) 'read-discriminator)))
                                          branches)))))
            (if (null? reasons)
              ;; Fast path: O(depth) subtree walk, zero full re-planning!
              (let* ((active walked-node)
                     (status (if (eq? (.ref active 'node-kind) 'leaf)
                               'converged
                               'on-track))
                     (rec-next (if (eq? (.ref active 'node-kind) 'branch)
                                 (.ref active 'branch-id)
                                 ""))
                     (surv-ids (.ref active 'surviving-hypothesis-ids))
                     (all-read? (decision-tree-all-read-discriminators? active))
                     (dig (%digest (list 'decision-tree-cursor-result.v1
                                         status
                                         '()
                                         #t
                                         #f
                                         prior-digest
                                         prior-lineage-digest
                                         live-lineage-digest
                                         (length walked-steps)
                                         (%node-canonical-sexpr active)))))
                (.o (:: @ DecisionTreeCursorResult.)
                    (status := status)
                    (replan-reasons := '())
                    (fast-path-hit? := #t)
                    (replan-executed? := #f)
                    (prior-plan-digest := prior-digest)
                    (prior-lineage-signature-digest := prior-lineage-digest)
                    (live-lineage-signature-digest := live-lineage-digest)
                    (prior-invalidated-evidence-ids := prior-invalidated)
                    (live-invalidated-evidence-ids := live-invalidated)
                    (walked-steps := walked-steps)
                    (walked-step-count := (length walked-steps))
                    (prior-tree-depth := (.ref prior-root 'depth))
                    (active-node := active)
                    (remaining-depth := (.ref active 'depth))
                    (recommended-next-branch-id := rec-next)
                    (remaining-surviving-hypothesis-ids := surv-ids)
                    (remaining-surviving-count := (length surv-ids))
                    (worst-case-remaining-surviving :=
                     (.ref active 'worst-case-remaining-surviving))
                    (best-case-remaining-surviving :=
                     (.ref active 'best-case-remaining-surviving))
                    (worst-case-total-cost := (.ref active 'worst-case-total-cost))
                    (all-nodes-read-discriminators? := all-read?)
                    (excluded-destructive-branch-ids := excluded-destructive)
                    (replanned-plan := #f)
                    (adjudicated-reconciliation-report := adj-report)
                    (semantic-digest := dig)))
              ;; Fail-closed re-plan path: recompute bounded decision tree on live WAL
              (let* ((replanned
                      (plan-bounded-read-discriminator-tree
                       hypotheses: hypotheses
                       branches: branches
                       evidence-nodes: evidence-nodes
                       evidence-seals: evidence-seals
                       journal-mutations: journal-mutations
                       query-valid-time: query-valid-time
                       query-knowledge-time: query-knowledge-time
                       query-clock-domain: query-clock-domain
                       observations: observations
                       reseals: reseals
                       adjudications: adjudications
                       branch-costs: branch-costs
                       max-depth: effective-max-depth
                       policy: policy))
                     (active (.ref replanned 'root-node))
                     (rec-next (.ref replanned 'recommended-first-branch-id))
                     (surv-ids (.ref active 'surviving-hypothesis-ids))
                     (all-read? (decision-tree-all-read-discriminators? active))
                     (dig (%digest (list 'decision-tree-cursor-result.v1
                                         'replan-required
                                         reasons
                                         #f
                                         #t
                                         prior-digest
                                         prior-lineage-digest
                                         live-lineage-digest
                                         0
                                         (.ref replanned 'semantic-digest)
                                         (%node-canonical-sexpr active)))))
                (.o (:: @ DecisionTreeCursorResult.)
                    (status := 'replan-required)
                    (replan-reasons := reasons)
                    (fast-path-hit? := #f)
                    (replan-executed? := #t)
                    (prior-plan-digest := prior-digest)
                    (prior-lineage-signature-digest := prior-lineage-digest)
                    (live-lineage-signature-digest := live-lineage-digest)
                    (prior-invalidated-evidence-ids := prior-invalidated)
                    (live-invalidated-evidence-ids := live-invalidated)
                    (walked-steps := '())
                    (walked-step-count := 0)
                    (prior-tree-depth := (.ref prior-root 'depth))
                    (active-node := active)
                    (remaining-depth := (.ref active 'depth))
                    (recommended-next-branch-id := rec-next)
                    (remaining-surviving-hypothesis-ids := surv-ids)
                    (remaining-surviving-count := (length surv-ids))
                    (worst-case-remaining-surviving :=
                     (.ref active 'worst-case-remaining-surviving))
                    (best-case-remaining-surviving :=
                     (.ref active 'best-case-remaining-surviving))
                    (worst-case-total-cost := (.ref active 'worst-case-total-cost))
                    (all-nodes-read-discriminators? := all-read?)
                    (excluded-destructive-branch-ids := excluded-destructive)
                    (replanned-plan := replanned)
                    (adjudicated-reconciliation-report := adj-report)
                    (semantic-digest := dig))))))))))
