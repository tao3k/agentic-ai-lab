;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Pure POO Bounded-Horizon Sequential Read-Discriminator Decision Tree &
;;; Trust-Floor Gated Multi-Investigator Conflict Adjudication Engine
;;; (`modules/evidence-assessment/hypothesis-decision-tree.ss`,
;;;  Lean 4 Slice 82).
;;;
;;; Boundary & Core Invariants (AGENTS.md Core Invariant #7 + Slice 82):
;;;   1. 100% pure Scheme / POO — ZERO SQLite, ZERO disk I/O, ZERO eval, ZERO
;;;      silent exception swallowing. Composes directly with
;;;      `hypothesis-branch-matrix.ss`, `hypothesis-journal-projection.ss`,
;;;      `hypothesis-observation-reseal.ss`, and `hypothesis-counterfactual-fork.ss`.
;;;   2. Bounded-Horizon Sequential Read-Discriminator Decision Tree:
;;;      - Capped at `+max-decision-tree-depth+` (3).
;;;      - Strictly excludes `'destructive-remediation` branches at EVERY depth.
;;;      - Never repeats a branch along a root-to-leaf path.
;;;      - Minimizes `(worst-case-remaining-surviving, worst-case-total-cost,
;;;        best-case-remaining-surviving, depth, branch-id)` deterministically.
;;;      - 100% invariant to `missing-claim-count` and `model-fit-score`.
;;;      - Strictly `'hypothetical` scope with `wal-mutated?: #f` and
;;;        `favored-path-collapsed?: #f`.
;;;   3. Trust-Floor Gated Multi-Investigator Conflict Adjudication Ceremony:
;;;      - Strictly requires `'signed-attestation` (trust rank 3 >= 3);
;;;        `'model-proposal` (0), `'operator-draft` (1), and peer
;;;        `'observed-fact` (2) are rejected fail-closed.
;;;      - Validates exact `conflict-digest`, `clock-domain`, and membership of
;;;        `winning-observation-id` in the conflicting pair.
;;;      - Preserves append-only `raw-observations` verbatim (never deletes
;;;        either conflicting observation).
;;;   4. Unconditional non-authority (`authenticates-evidence?: #f`,
;;;      `establishes-attribution?: #f`, `grants-tool-execution?: #f`,
;;;      `authorizes-effect?: #f`, `runtime-executed?: #f`,
;;;      `action-authorized?: #f`, `wal-mutated?: #f`).

(import (only-in :clan/poo/object .o .ref)
        (only-in :std/list/list delete-duplicates/hash every filter foldl)
        "hypothesis-governance-base.ss"
        "hypothesis-branch-matrix.ss"
        "hypothesis-journal-projection.ss"
        "hypothesis-observation-reseal.ss"
        "hypothesis-counterfactual-fork.ss")

(export +max-decision-tree-depth+
        +conflict-adjudication-trust-floor+
        +conflict-adjudication-decisions+
        adjudicator-role-eligible?
        ConflictAdjudicationSpec.
        ConflictAdjudicationSpecType
        conflict-adjudication-spec?
        make-conflict-adjudication
        validate-conflict-adjudication
        AdjudicatedReconciliationReport.
        AdjudicatedReconciliationReportType
        adjudicated-reconciliation-report?
        reconcile-observations-with-adjudications
        BoundedDecisionTreeChild.
        BoundedDecisionTreeNode.
        BoundedDecisionTreeNodeType
        bounded-decision-tree-node?
        BoundedDecisionTreePlan.
        BoundedDecisionTreePlanType
        bounded-decision-tree-plan?
        decision-tree-all-read-discriminators?
        plan-bounded-read-discriminator-tree)

(def +max-decision-tree-depth+ 3)
(def +conflict-adjudication-trust-floor+ 3)
(def +conflict-adjudication-decisions+ '(select-observation mark-inconclusive))

(def %text? non-empty-text?)
(def %digest canonical-sha256-digest)

(def (%branch-cost-of branch-id branch-costs) => :fixnum
  (let ((entry (assoc branch-id branch-costs)))
    (if (and entry (fixnum? (cdr entry)) (fx>= (cdr entry) 0)) (cdr entry) 1)))

(def (adjudicator-role-eligible? role) => :boolean
  (if (and (memq role +observation-proposer-roles+)
           (fx>= (observation-proposer-rank role) +conflict-adjudication-trust-floor+))
    #t #f))

;;; ---------------------------------------------------------------------------
;;; 1. Incrementally Inherited POO Prototypes — Conflict Adjudication
;;; ---------------------------------------------------------------------------

(def ConflictAdjudicationSpec.
  (.o (:: self ReadOnlyGovernanceArtifact.)
      kind: 'agentic-ai-lab.evidence-assessment.conflict-adjudication.v1
      adjudication-id: ""
      conflict-digest: ""
      adjudicator-role: 'signed-attestation
      decision: 'mark-inconclusive
      winning-observation-id: ""
      clock-domain: +default-hypothesis-bitemporal-clock-domain+
      adjudicated-valid-time: 0
      adjudicated-knowledge-time: 0
      rationale: ""
      digest: ""))

(def ConflictAdjudicationSpecType
  (make-governance-type
   'agentic-ai-lab.evidence-assessment.conflict-adjudication.v1
   '(adjudication-id conflict-digest adjudicator-role decision
     winning-observation-id clock-domain adjudicated-valid-time
     adjudicated-knowledge-time rationale digest)
   (lambda (v)
     (and (non-empty-text? (.ref v 'adjudication-id))
          (non-empty-text? (.ref v 'conflict-digest))
          (if (memq (.ref v 'adjudicator-role) +observation-proposer-roles+) #t #f)
          (if (memq (.ref v 'decision) +conflict-adjudication-decisions+) #t #f)
          (string? (.ref v 'winning-observation-id))
          (or (eq? (.ref v 'decision) 'mark-inconclusive)
              (non-empty-text? (.ref v 'winning-observation-id)))
          (non-empty-text? (.ref v 'clock-domain))
          (fixnum? (.ref v 'adjudicated-valid-time))
          (fixnum? (.ref v 'adjudicated-knowledge-time))
          (string? (.ref v 'rationale))
          (non-empty-text? (.ref v 'digest))))))

(def (conflict-adjudication-spec? v) => :boolean
  (if ((.ref ConflictAdjudicationSpecType '.element?) v) #t #f))

(def (make-conflict-adjudication
      adjudication-id: adjudication-id
      conflict-digest: conflict-digest
      adjudicator-role: (adjudicator-role 'signed-attestation)
      decision: (decision 'mark-inconclusive)
      winning-observation-id: (winning-observation-id "")
      clock-domain: (clock-domain +default-hypothesis-bitemporal-clock-domain+)
      adjudicated-valid-time: (adjudicated-valid-time 0)
      adjudicated-knowledge-time: (adjudicated-knowledge-time 0)
      rationale: (rationale ""))
  (unless (%text? adjudication-id)
    (error "Conflict adjudication requires non-empty adjudication-id" adjudication-id))
  (unless (%text? conflict-digest)
    (error "Conflict adjudication requires non-empty conflict-digest" conflict-digest))
  (unless (memq adjudicator-role +observation-proposer-roles+)
    (error "Unknown adjudicator-role" adjudicator-role))
  (unless (memq decision +conflict-adjudication-decisions+)
    (error "Unknown conflict adjudication decision" decision))
  (unless (string? winning-observation-id)
    (error "Conflict adjudication winning-observation-id must be a string"
           winning-observation-id))
  (when (and (eq? decision 'select-observation)
             (not (%text? winning-observation-id)))
    (error "select-observation adjudication requires non-empty winning-observation-id"
           adjudication-id))
  (when (and (eq? decision 'mark-inconclusive)
             (%text? winning-observation-id))
    (error "mark-inconclusive adjudication must not specify winning-observation-id"
           winning-observation-id))
  (unless (%text? clock-domain)
    (error "Conflict adjudication requires non-empty clock-domain" clock-domain))
  (unless (and (fixnum? adjudicated-valid-time) (fx>= adjudicated-valid-time 0))
    (error "Conflict adjudication adjudicated-valid-time must be non-negative fixnum"
           adjudicated-valid-time))
  (unless (and (fixnum? adjudicated-knowledge-time) (fx>= adjudicated-knowledge-time 0))
    (error "Conflict adjudication adjudicated-knowledge-time must be non-negative fixnum"
           adjudicated-knowledge-time))
  (unless (string? rationale)
    (error "Conflict adjudication rationale must be a string" rationale))
  (let ((digest (%digest (list 'conflict-adjudication.v1
                               adjudication-id conflict-digest adjudicator-role
                               decision winning-observation-id clock-domain
                               adjudicated-valid-time adjudicated-knowledge-time
                               rationale))))
    (.o (:: @ ConflictAdjudicationSpec.)
        (adjudication-id := adjudication-id)
        (conflict-digest := conflict-digest)
        (adjudicator-role := adjudicator-role)
        (decision := decision)
        (winning-observation-id := winning-observation-id)
        (clock-domain := clock-domain)
        (adjudicated-valid-time := adjudicated-valid-time)
        (adjudicated-knowledge-time := adjudicated-knowledge-time)
        (rationale := rationale)
        (digest := digest))))

(def (%find-conflict-by-digest digest conflicts)
  (let loop ((rest conflicts))
    (cond
     ((null? rest) #f)
     ((string=? (.ref (car rest) 'digest) digest) (car rest))
     (else (loop (cdr rest))))))

(def (validate-conflict-adjudication adjudication conflicts)
  (unless (conflict-adjudication-spec? adjudication)
    (error "Expected ConflictAdjudicationSpec." adjudication))
  (unless (list? conflicts)
    (error "Expected list of ConcurrentObservationConflict." conflicts))
  (let ((role (.ref adjudication 'adjudicator-role))
        (c-digest (.ref adjudication 'conflict-digest))
        (decision (.ref adjudication 'decision))
        (win-id (.ref adjudication 'winning-observation-id))
        (c-domain (.ref adjudication 'clock-domain)))
    (unless (adjudicator-role-eligible? role)
      (error "Fail-closed: conflict adjudication requires signed-attestation trust floor (rank >= 3)"
             role (observation-proposer-rank role) +conflict-adjudication-trust-floor+))
    (let ((matched (%find-conflict-by-digest c-digest conflicts)))
      (unless matched
        (error "Fail-closed: conflict-digest does not match any active observation conflict"
               c-digest))
      (unless (string=? c-domain (.ref matched 'clock-domain))
        (error "Fail-closed: conflict adjudication clock-domain mismatch"
               c-domain (.ref matched 'clock-domain)))
      (when (eq? decision 'select-observation)
        (let ((id-a (.ref matched 'observation-id-a))
              (id-b (.ref matched 'observation-id-b)))
          (unless (or (string=? win-id id-a) (string=? win-id id-b))
            (error "Fail-closed: winning-observation-id is not part of the conflicting pair"
                   win-id id-a id-b))))
      matched)))

(def AdjudicatedReconciliationReport.
  (.o (:: self ReadOnlyGovernanceArtifact.)
      kind: 'agentic-ai-lab.evidence-assessment.adjudicated-reconciliation-report.v1
      raw-observations: '()
      admitted-observations: '()
      superseded-observation-ids: '()
      quarantined-observation-ids: '()
      raw-observation-conflicts: '()
      unresolved-observation-conflicts: '()
      resolved-conflict-digests: '()
      inconclusive-conflict-digests: '()
      applied-adjudications: '()
      merged-reseals: '()
      quarantined-reseal-ids: '()
      reseal-conflicts: '()
      conflict-free?: #t
      raw-history-preserved?: #t
      semantic-digest: ""
      (json-alist (sup)
        (append
         (list (cons "conflict_free" (.ref self 'conflict-free?))
               (cons "raw_history_preserved" (.ref self 'raw-history-preserved?))
               (cons "raw_observation_ids"
                     (map (lambda (o) (.ref o 'observation-id)) (.ref self 'raw-observations)))
               (cons "admitted_observation_ids"
                     (map (lambda (o) (.ref o 'observation-id)) (.ref self 'admitted-observations)))
               (cons "superseded_observation_ids" (.ref self 'superseded-observation-ids))
               (cons "quarantined_observation_ids" (.ref self 'quarantined-observation-ids))
               (cons "raw_observation_conflicts"
                     (map object->json-table (.ref self 'raw-observation-conflicts)))
               (cons "unresolved_observation_conflicts"
                     (map object->json-table (.ref self 'unresolved-observation-conflicts)))
               (cons "resolved_conflict_digests" (.ref self 'resolved-conflict-digests))
               (cons "inconclusive_conflict_digests" (.ref self 'inconclusive-conflict-digests))
               (cons "applied_adjudication_ids"
                     (map (lambda (a) (.ref a 'adjudication-id)) (.ref self 'applied-adjudications)))
               (cons "merged_reseal_ids"
                     (map (lambda (r) (.ref r 'reseal-id)) (.ref self 'merged-reseals)))
               (cons "quarantined_reseal_ids" (.ref self 'quarantined-reseal-ids))
               (cons "reseal_conflicts"
                     (map object->json-table (.ref self 'reseal-conflicts)))
               (cons "semantic_digest" (.ref self 'semantic-digest)))
         (sup)))))

(def AdjudicatedReconciliationReportType
  (make-governance-type
   'agentic-ai-lab.evidence-assessment.adjudicated-reconciliation-report.v1
   '(raw-observations admitted-observations superseded-observation-ids
     quarantined-observation-ids raw-observation-conflicts
     unresolved-observation-conflicts resolved-conflict-digests
     inconclusive-conflict-digests applied-adjudications merged-reseals
     quarantined-reseal-ids reseal-conflicts conflict-free?
     raw-history-preserved? semantic-digest)
   (lambda (v)
     (and (every (lambda (s) (list? (.ref v s)))
                 '(raw-observations admitted-observations superseded-observation-ids
                   quarantined-observation-ids unresolved-observation-conflicts))
          (eq? (.ref v 'raw-history-preserved?) #t)))))

(def (adjudicated-reconciliation-report? v) => :boolean
  (if ((.ref AdjudicatedReconciliationReportType '.element?) v) #t #f))

(def (%lookup-observation-by-id obs-id observations)
  (let loop ((rest observations))
    (cond
     ((null? rest) #f)
     ((string=? (.ref (car rest) 'observation-id) obs-id) (car rest))
     (else (loop (cdr rest))))))

(def (reconcile-observations-with-adjudications
      (observations : :list)
      (reseals : :list)
      (adjudications : :list)
      query-clock-domain: (query-clock-domain +default-hypothesis-bitemporal-clock-domain+))
  (let* ((base-report (audit-and-reconcile-concurrent-observations-and-reseals
                       observations reseals query-clock-domain: query-clock-domain))
         (raw-conflicts (.ref base-report 'observation-conflicts))
         (base-admitted (.ref base-report 'admitted-observations))
         (seen-digests (make-hash-table))
         (resolved-digests '())
         (inconclusive-digests '())
         (winning-obs-ids '())
         (superseded-ids '()))
    ;; Validate every adjudication fail-closed and detect conflicting duplicate adjudications
    (for-each
     (lambda (adj)
       (let* ((matched (validate-conflict-adjudication adj raw-conflicts))
              (c-digest (.ref adj 'conflict-digest))
              (decision (.ref adj 'decision))
              (win-id (.ref adj 'winning-observation-id))
              (prior (hash-get seen-digests c-digest)))
         (when prior
           (unless (and (eq? (car prior) decision)
                        (string=? (cdr prior) win-id))
             (error "Fail-closed: conflicting adjudications for the same conflict-digest"
                    c-digest prior (cons decision win-id))))
         (hash-put! seen-digests c-digest (cons decision win-id))
         (cond
          ((eq? decision 'select-observation)
           (let ((lose-id (if (string=? win-id (.ref matched 'observation-id-a))
                            (.ref matched 'observation-id-b)
                            (.ref matched 'observation-id-a))))
             (set! resolved-digests (cons c-digest resolved-digests))
             (set! winning-obs-ids (cons win-id winning-obs-ids))
             (set! superseded-ids (cons lose-id superseded-ids))))
          ((eq? decision 'mark-inconclusive)
           (set! inconclusive-digests (cons c-digest inconclusive-digests))))))
     adjudications)
    (let* ((resolved-uniq (list-sort string<? (delete-duplicates/hash resolved-digests)))
           (inconclusive-uniq (list-sort string<? (delete-duplicates/hash inconclusive-digests)))
           (superseded-uniq (list-sort string<? (delete-duplicates/hash superseded-ids)))
           (winning-uniq (list-sort string<? (delete-duplicates/hash winning-obs-ids)))
           ;; Ensure no winning observation is also superseded by another adjudication
           (overlap (filter (lambda (id) (member id superseded-uniq)) winning-uniq)))
      (unless (null? overlap)
        (error "Fail-closed: observation simultaneously selected and superseded across adjudications"
               overlap))
      (let* ((unresolved-conflicts
              (filter (lambda (c)
                        (not (member (.ref c 'digest) resolved-uniq)))
                      raw-conflicts))
             ;; An observation re-admitted by adjudication must not participate in any
             ;; still-unresolved conflict.
             (still-conflicted-ids
              (delete-duplicates/hash
               (foldl (lambda (c acc)
                        (cons (.ref c 'observation-id-a)
                              (cons (.ref c 'observation-id-b) acc)))
                      '()
                      unresolved-conflicts)))
             (admitted-from-adj
              (filter
               (lambda (o) o)
               (map (lambda (wid)
                      (if (member wid still-conflicted-ids)
                        #f
                        (%lookup-observation-by-id wid observations)))
                    winning-uniq)))
             (base-admitted-ids (map (lambda (o) (.ref o 'observation-id)) base-admitted))
             (final-admitted
              (append base-admitted
                      (filter (lambda (o)
                                (not (member (.ref o 'observation-id) base-admitted-ids)))
                              admitted-from-adj)))
             (quarantined-obs-ids
              (list-sort string<?
                         (filter (lambda (id) (not (member id superseded-uniq)))
                                 still-conflicted-ids)))
             (reseal-conflicts (.ref base-report 'reseal-conflicts))
             (conflict-free? (and (null? unresolved-conflicts)
                                  (null? reseal-conflicts)))
             (digest (%digest (list 'adjudicated-reconciliation.v1
                                    (map (lambda (o) (.ref o 'observation-id)) observations)
                                    (map (lambda (o) (.ref o 'observation-id)) final-admitted)
                                    superseded-uniq
                                    quarantined-obs-ids
                                    resolved-uniq
                                    inconclusive-uniq
                                    (map (lambda (c) (.ref c 'digest)) unresolved-conflicts)
                                    (map (lambda (c) (.ref c 'digest)) reseal-conflicts)))))
        (.o (:: @ AdjudicatedReconciliationReport.)
            (raw-observations := observations)
            (admitted-observations := final-admitted)
            (superseded-observation-ids := superseded-uniq)
            (quarantined-observation-ids := quarantined-obs-ids)
            (raw-observation-conflicts := raw-conflicts)
            (unresolved-observation-conflicts := unresolved-conflicts)
            (resolved-conflict-digests := resolved-uniq)
            (inconclusive-conflict-digests := inconclusive-uniq)
            (applied-adjudications := adjudications)
            (merged-reseals := (.ref base-report 'merged-reseals))
            (quarantined-reseal-ids := (.ref base-report 'quarantined-reseal-ids))
            (reseal-conflicts := reseal-conflicts)
            (conflict-free? := conflict-free?)
            (raw-history-preserved? := #t)
            (semantic-digest := digest))))))

;;; ---------------------------------------------------------------------------
;;; 2. POO Prototypes — Bounded-Horizon Read-Discriminator Decision Tree
;;; ---------------------------------------------------------------------------

(def BoundedDecisionTreeChild.
  (.o (:: self NonAuthoritativeObject.)
      kind: 'agentic-ai-lab.evidence-assessment.decision-tree-child.v1
      predicted-outcome: ""
      subtree: #f
      json-alist:
      (list (cons "predicted_outcome" (.ref self 'predicted-outcome))
            (cons "subtree" (object->json-table (.ref self 'subtree))))))

(def BoundedDecisionTreeNode.
  (.o (:: self NonAuthoritativeObject.)
      kind: 'agentic-ai-lab.evidence-assessment.decision-tree-node.v1
      node-kind: 'leaf
      branch-id: ""
      branch-kind: 'read-discriminator
      step-cost: 0
      cumulative-cost: 0
      depth: 0
      remaining-surviving-count: 0
      surviving-hypothesis-ids: '()
      worst-case-remaining-surviving: 0
      best-case-remaining-surviving: 0
      worst-case-total-cost: 0
      children: '()
      json-alist:
      (list (cons "node_kind" (symbol->string (.ref self 'node-kind)))
            (cons "branch_id" (.ref self 'branch-id))
            (cons "branch_kind" (symbol->string (.ref self 'branch-kind)))
            (cons "step_cost" (.ref self 'step-cost))
            (cons "cumulative_cost" (.ref self 'cumulative-cost))
            (cons "depth" (.ref self 'depth))
            (cons "remaining_surviving_count" (.ref self 'remaining-surviving-count))
            (cons "surviving_hypothesis_ids" (.ref self 'surviving-hypothesis-ids))
            (cons "worst_case_remaining_surviving" (.ref self 'worst-case-remaining-surviving))
            (cons "best_case_remaining_surviving" (.ref self 'best-case-remaining-surviving))
            (cons "worst_case_total_cost" (.ref self 'worst-case-total-cost))
            (cons "children" (map object->json-table (.ref self 'children))))))

(def BoundedDecisionTreeNodeType
  (make-governance-type
   'agentic-ai-lab.evidence-assessment.decision-tree-node.v1
   '(node-kind branch-id branch-kind step-cost cumulative-cost depth
     remaining-surviving-count surviving-hypothesis-ids
     worst-case-remaining-surviving best-case-remaining-surviving
     worst-case-total-cost children)
   (lambda (v)
     (and (if (memq (.ref v 'node-kind) '(leaf branch)) #t #f)
          (or (eq? (.ref v 'node-kind) 'leaf)
              (and (non-empty-text? (.ref v 'branch-id))
                   (eq? (.ref v 'branch-kind) 'read-discriminator)))
          (fixnum? (.ref v 'depth))
          (fixnum? (.ref v 'worst-case-remaining-surviving))
          (fixnum? (.ref v 'worst-case-total-cost))
          (list? (.ref v 'children))))
   require-non-auth?: #f))

(def (bounded-decision-tree-node? v) => :boolean
  (if ((.ref BoundedDecisionTreeNodeType '.element?) v) #t #f))

(def (decision-tree-all-read-discriminators? node) => :boolean
  (cond
   ((not (bounded-decision-tree-node? node)) #f)
   ((eq? (.ref node 'node-kind) 'leaf) #t)
   ((not (eq? (.ref node 'branch-kind) 'read-discriminator)) #f)
   (else
    (every (lambda (child) (decision-tree-all-read-discriminators? (.ref child 'subtree)))
           (.ref node 'children)))))

(def BoundedDecisionTreePlan.
  (.o (:: self ReadOnlyGovernanceArtifact.)
      kind: 'agentic-ai-lab.evidence-assessment.bounded-decision-tree-plan.v1
      replay-scope: 'hypothetical
      wal-mutated?: #f
      requested-max-depth: 1
      effective-max-depth: 1
      initial-surviving-hypothesis-ids: '()
      initial-surviving-count: 0
      root-node: #f
      recommended-first-branch-id: ""
      tree-depth: 0
      worst-case-remaining-surviving: 0
      best-case-remaining-surviving: 0
      guaranteed-eliminated-count: 0
      worst-case-total-cost: 0
      all-nodes-read-discriminators?: #t
      excluded-destructive-branch-ids: '()
      adjudicated-reconciliation-report: #f
      missing-claim-likelihood-inferred?: #f
      semantic-digest: ""
      (non-authoritative? (sup)
        (and (sup)
             (eq? (.ref self 'replay-scope) 'hypothetical)
             (not (.ref self 'wal-mutated?))
             (not (.ref self 'missing-claim-likelihood-inferred?))))
      (json-alist (sup)
        (append
         (list (cons "replay_scope" (symbol->string (.ref self 'replay-scope)))
               (cons "wal_mutated" (.ref self 'wal-mutated?))
               (cons "requested_max_depth" (.ref self 'requested-max-depth))
               (cons "effective_max_depth" (.ref self 'effective-max-depth))
               (cons "initial_surviving_hypothesis_ids"
                     (.ref self 'initial-surviving-hypothesis-ids))
               (cons "initial_surviving_count" (.ref self 'initial-surviving-count))
               (cons "recommended_first_branch_id" (.ref self 'recommended-first-branch-id))
               (cons "tree_depth" (.ref self 'tree-depth))
               (cons "worst_case_remaining_surviving"
                     (.ref self 'worst-case-remaining-surviving))
               (cons "best_case_remaining_surviving"
                     (.ref self 'best-case-remaining-surviving))
               (cons "guaranteed_eliminated_count" (.ref self 'guaranteed-eliminated-count))
               (cons "worst_case_total_cost" (.ref self 'worst-case-total-cost))
               (cons "all_nodes_read_discriminators"
                     (.ref self 'all-nodes-read-discriminators?))
               (cons "excluded_destructive_branch_ids"
                     (.ref self 'excluded-destructive-branch-ids))
               (cons "root_node" (object->json-table (.ref self 'root-node)))
               (cons "adjudicated_reconciliation"
                     (object->json-table (.ref self 'adjudicated-reconciliation-report)))
               (cons "missing_claim_likelihood_inferred"
                     (.ref self 'missing-claim-likelihood-inferred?))
               (cons "semantic_digest" (.ref self 'semantic-digest)))
         (sup)))))

(def BoundedDecisionTreePlanType
  (make-governance-type
   'agentic-ai-lab.evidence-assessment.bounded-decision-tree-plan.v1
   '(replay-scope wal-mutated? requested-max-depth effective-max-depth
     initial-surviving-hypothesis-ids initial-surviving-count root-node
     recommended-first-branch-id tree-depth worst-case-remaining-surviving
     best-case-remaining-surviving guaranteed-eliminated-count
     worst-case-total-cost all-nodes-read-discriminators?
     excluded-destructive-branch-ids adjudicated-reconciliation-report
     missing-claim-likelihood-inferred? semantic-digest)
   (lambda (v)
     (and (bounded-decision-tree-node? (.ref v 'root-node))
          (fx<= (.ref v 'effective-max-depth) +max-decision-tree-depth+)
          (fx<= (.ref v 'tree-depth) (.ref v 'effective-max-depth))
          (eq? (.ref v 'all-nodes-read-discriminators?) #t)))))

(def (bounded-decision-tree-plan? v) => :boolean
  (if ((.ref BoundedDecisionTreePlanType '.element?) v) #t #f))

;;; ---------------------------------------------------------------------------
;;; 3. Minimax Bounded-Horizon Decision Tree Construction (Lean 4 Slice 82 Part 1)
;;; ---------------------------------------------------------------------------

(def (%make-leaf-node surviving-ids accum-cost)
  (let ((count (length surviving-ids)))
    (.o (:: @ BoundedDecisionTreeNode.)
        (node-kind := 'leaf)
        (branch-id := "")
        (branch-kind := 'read-discriminator)
        (step-cost := 0)
        (cumulative-cost := accum-cost)
        (depth := 0)
        (remaining-surviving-count := count)
        (surviving-hypothesis-ids := surviving-ids)
        (worst-case-remaining-surviving := count)
        (best-case-remaining-surviving := count)
        (worst-case-total-cost := accum-cost)
        (children := '()))))

(def (%branch-prediction-for branch h-id)
  (let* ((preds (.ref branch 'predicted-observations))
         (entry (assoc h-id preds)))
    (if (and entry (string? (cdr entry)))
      (cdr entry)
      "unpredicted")))

(def (%distinct-predicted-outcomes branch surviving-ids)
  (list-sort string<?
             (delete-duplicates/hash
              (map (lambda (h-id) (%branch-prediction-for branch h-id))
                   surviving-ids))))

(def (%node-better? cand best) => :boolean
  (let ((wc-c (.ref cand 'worst-case-remaining-surviving))
        (wc-b (.ref best 'worst-case-remaining-surviving))
        (cost-c (.ref cand 'worst-case-total-cost))
        (cost-b (.ref best 'worst-case-total-cost))
        (bc-c (.ref cand 'best-case-remaining-surviving))
        (bc-b (.ref best 'best-case-remaining-surviving))
        (d-c (.ref cand 'depth))
        (d-b (.ref best 'depth))
        (id-c (.ref cand 'branch-id))
        (id-b (.ref best 'branch-id)))
    (cond
     ((fx< wc-c wc-b) #t)
     ((fx> wc-c wc-b) #f)
     ((fx< cost-c cost-b) #t)
     ((fx> cost-c cost-b) #f)
     ((fx< bc-c bc-b) #t)
     ((fx> bc-c bc-b) #f)
     ((fx< d-c d-b) #t)
     ((fx> d-c d-b) #f)
     ((and (eq? (.ref cand 'node-kind) 'branch)
           (eq? (.ref best 'node-kind) 'branch))
      (string<? id-c id-b))
     (else #f))))

(def (%build-bounded-tree fuel read-branches surviving-ids accum-cost branch-costs)
  (let ((base-leaf (%make-leaf-node surviving-ids accum-cost)))
    (if (or (fx<= fuel 0)
            (fx<= (length surviving-ids) 1)
            (null? read-branches))
      base-leaf
      (let ((candidate-nodes
             (map
              (lambda (b)
                (let* ((bid (.ref b 'branch-id))
                       (step-cost (%branch-cost-of bid branch-costs))
                       (next-cost (fx+ accum-cost step-cost))
                       (remaining-branches
                        (filter (lambda (other)
                                  (not (string=? (.ref other 'branch-id) bid)))
                                read-branches))
                       (outcomes (%distinct-predicted-outcomes b surviving-ids))
                       (children
                        (map (lambda (v)
                               (let* ((next-surv
                                       (filter (lambda (h-id)
                                                 (string=? (%branch-prediction-for b h-id) v))
                                               surviving-ids))
                                      (sub (%build-bounded-tree
                                            (fx- fuel 1)
                                            remaining-branches
                                            next-surv
                                            next-cost
                                            branch-costs)))
                                 (.o (:: @ BoundedDecisionTreeChild.)
                                     (predicted-outcome := v)
                                     (subtree := sub))))
                             outcomes))
                       (max-child-depth
                        (foldl (lambda (c acc) (max acc (.ref (.ref c 'subtree) 'depth)))
                               0
                               children))
                       (wc-rem
                        (foldl (lambda (c acc)
                                 (max acc (.ref (.ref c 'subtree) 'worst-case-remaining-surviving)))
                               0
                               children))
                       (bc-rem
                        (if (null? children)
                          (length surviving-ids)
                          (foldl (lambda (c acc)
                                   (min acc (.ref (.ref c 'subtree) 'best-case-remaining-surviving)))
                                 (.ref (.ref (car children) 'subtree) 'best-case-remaining-surviving)
                                 (cdr children))))
                       (wc-cost
                        (if (null? children)
                          next-cost
                          (foldl (lambda (c acc)
                                   (max acc (.ref (.ref c 'subtree) 'worst-case-total-cost)))
                                 next-cost
                                 children))))
                  (.o (:: @ BoundedDecisionTreeNode.)
                      (node-kind := 'branch)
                      (branch-id := bid)
                      (branch-kind := 'read-discriminator)
                      (step-cost := step-cost)
                      (cumulative-cost := next-cost)
                      (depth := (fx+ 1 max-child-depth))
                      (remaining-surviving-count := (length surviving-ids))
                      (surviving-hypothesis-ids := surviving-ids)
                      (worst-case-remaining-surviving := wc-rem)
                      (best-case-remaining-surviving := bc-rem)
                      (worst-case-total-cost := wc-cost)
                      (children := children))))
              read-branches)))
        (foldl (lambda (cand best)
                 (if (%node-better? cand best) cand best))
               base-leaf
               candidate-nodes)))))

(def (%node->canonical-sexpr node)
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
                     (%node->canonical-sexpr (.ref c 'subtree))))
             (.ref node 'children))))

(def (plan-bounded-read-discriminator-tree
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
      branch-costs: (branch-costs '())
      max-depth: (max-depth 2)
      policy: (policy DefaultHypothesisBranchMatrixPolicy))
  (unless (and (fixnum? max-depth) (fx>= max-depth 0))
    (error "plan-bounded-read-discriminator-tree requires non-negative fixnum max-depth"
           max-depth))
  (let* ((effective-depth (min max-depth +max-decision-tree-depth+))
         (adj-report (reconcile-observations-with-adjudications
                      observations reseals adjudications
                      query-clock-domain: query-clock-domain))
         (closure (evaluate-observed-resealed-hypothesis-closure
                   evidence-nodes
                   journal-mutations
                   hypotheses
                   branches
                   observations: (.ref adj-report 'admitted-observations)
                   reseals: (.ref adj-report 'merged-reseals)
                   query-valid-time: query-valid-time
                   query-knowledge-time: query-knowledge-time
                   evidence-seals: evidence-seals
                   query-clock-domain: query-clock-domain
                   branch-costs: branch-costs
                   policy: policy))
         (journal-closure (.ref closure 'closure-result))
         (matrix-result (.ref journal-closure 'matrix-result))
         (surviving-ids
          (list-sort string<?
                     (map (lambda (hr) (.ref hr 'hypothesis-id))
                          (filter (lambda (hr) (eq? (.ref hr 'status) 'surviving))
                                  (.ref matrix-result 'hypotheses)))))
         ;; Strictly partition read-discriminator vs destructive-remediation branches
         (read-branches
          (list-sort (lambda (a b) (string<? (.ref a 'branch-id) (.ref b 'branch-id)))
                     (filter (lambda (b) (eq? (.ref b 'branch-kind) 'read-discriminator))
                             branches)))
         (excluded-destructive
          (list-sort string<?
                     (map (lambda (b) (.ref b 'branch-id))
                          (filter (lambda (b) (not (eq? (.ref b 'branch-kind) 'read-discriminator)))
                                  branches))))
         (root (%build-bounded-tree effective-depth read-branches surviving-ids 0 branch-costs))
         (init-count (length surviving-ids))
         (wc-rem (.ref root 'worst-case-remaining-surviving))
         (bc-rem (.ref root 'best-case-remaining-surviving))
         (guaranteed-elim (max 0 (fx- init-count wc-rem)))
         (rec-first (if (eq? (.ref root 'node-kind) 'branch)
                      (.ref root 'branch-id)
                      ""))
         (all-read? (decision-tree-all-read-discriminators? root))
         (digest (%digest (list 'bounded-decision-tree-plan.v1
                                effective-depth
                                surviving-ids
                                excluded-destructive
                                (.ref adj-report 'semantic-digest)
                                (%node->canonical-sexpr root)))))
    (.o (:: @ BoundedDecisionTreePlan.)
        (requested-max-depth := max-depth)
        (effective-max-depth := effective-depth)
        (initial-surviving-hypothesis-ids := surviving-ids)
        (initial-surviving-count := init-count)
        (root-node := root)
        (recommended-first-branch-id := rec-first)
        (tree-depth := (.ref root 'depth))
        (worst-case-remaining-surviving := wc-rem)
        (best-case-remaining-surviving := bc-rem)
        (guaranteed-eliminated-count := guaranteed-elim)
        (worst-case-total-cost := (.ref root 'worst-case-total-cost))
        (all-nodes-read-discriminators? := all-read?)
        (excluded-destructive-branch-ids := excluded-destructive)
        (adjudicated-reconciliation-report := adj-report)
        (semantic-digest := digest))))
