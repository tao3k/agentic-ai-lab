;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Read-Only SQLite WAL Adaptive Multi-Step Decision Tree Cursor Advancement &
;;; Fail-Closed Bitemporal / Unexpected-Outcome / Conflict Re-Planning RPC Module
;;; (`org-workspace-cursor-rpc.ss`, Lean 4 Slice 83 / Stage 24).
;;;
;;; Boundary:
;;;   - Strictly read-only SQLite WAL inspection (`wal_mutated: false`): NEVER
;;;     writes to `journal`, NEVER modifies `.org` files, and rejects any
;;;     tampered `'destructive-remediation` node in `prior_plan` fail-closed.
;;;   - Preserves Zone-1 KV-Prefix bit-for-bit when `workspace_root` is given.
;;;   - Unconditional non-authority EVEN when `status == "converged"` with
;;;     `remaining_surviving_count <= 1`.

(import (only-in :clan/poo/object .o .ref)
        (only-in :std/string/misc string-trim)
        (only-in :tao3k/agentic-ai-lab/modules/evidence-assessment/hypothesis-branch-matrix
                 DefaultHypothesisBranchMatrixPolicy)
        (only-in :tao3k/agentic-ai-lab/modules/evidence-assessment/hypothesis-journal-projection
                 +default-hypothesis-bitemporal-clock-domain+)
        (only-in :tao3k/agentic-ai-lab/modules/evidence-assessment/hypothesis-decision-tree
                 +max-decision-tree-depth+
                 BoundedDecisionTreeChild.
                 BoundedDecisionTreeNode.
                 BoundedDecisionTreePlan.
                 decision-tree-all-read-discriminators?)
        (only-in :tao3k/agentic-ai-lab/modules/evidence-assessment/hypothesis-tree-cursor
                 advance-bounded-decision-tree-cursor)
        (only-in "../../org-context-session.ss"
                 org-context-session->turn-packet)
        "adapter.ss"
        "org-workspace-journal.ss"
        "org-workspace-session-ops.ss"
        "org-workspace-observation-rpc.ss"
        "org-workspace-hypothesis-rpc.ss"
        "org-workspace-fork-rpc.ss")

(export decode-json-bounded-decision-tree-node
        decode-json-bounded-decision-tree-plan
        decision-tree-cursor-result->json-table
        workspace-advance-discriminator-tree-from-json
        dispatch-workspace-decision-tree-cursor-rpc)

(def (opt-string-trim tbl key default) => :string
  (using ((tbl :~ hash-table?) (key : :string) (default : :string))
    (if (not (hash-key? tbl key))
      default
      (let ((v (hash-get tbl key)))
        (cond
         ((or (not v) (eq? v (void))) default)
         ((string? v) (string-trim v))
         (else (error (string-append "Expected string field: " key) v)))))))

(def (opt-nonneg-int tbl key default) => :fixnum
  (using ((tbl :~ hash-table?) (key : :string) (default : :fixnum))
    (if (not (hash-key? tbl key))
      default
      (let ((v (hash-get tbl key)))
        (cond
         ((or (not v) (eq? v (void))) default)
         ((and (exact-integer? v) (fixnum? v) (fx>= v 0)) (fx+ v 0))
         (else (error (string-append "Expected non-negative integer field: " key) v)))))))

(def (opt-string-list tbl key) => :list
  (using ((tbl :~ hash-table?) (key : :string))
    (if (not (hash-key? tbl key))
      '()
      (let ((v (hash-get tbl key)))
        (cond
         ((or (not v) (eq? v (void))) '())
         ((list? v)
          (for-each
           (lambda (s)
             (unless (and (string? s) (> (string-length (string-trim s)) 0))
               (error (string-append "Expected non-empty string element in " key) s)))
           v)
          (map string-trim v))
         (else (error (string-append "Expected JSON string array field: " key) v)))))))

(def (decode-json-bounded-decision-tree-node tbl (nesting 0))
  (unless (hash-table? tbl)
    (error "Decision tree node must be a JSON object" tbl))
  (when (fx> nesting +max-decision-tree-depth+)
    (error "Decision tree node exceeds bounded max depth cap" nesting +max-decision-tree-depth+))
  (let* ((nk-str (opt-string-trim tbl "node_kind" ""))
         (nk (cond
              ((equal? nk-str "leaf") 'leaf)
              ((equal? nk-str "branch") 'branch)
              (else (error "Invalid decision tree node_kind (expected leaf or branch)" nk-str))))
         (bid (opt-string-trim tbl "branch_id" ""))
         (bk-str (opt-string-trim tbl "branch_kind" "read-discriminator"))
         (bk (cond
              ((equal? bk-str "read-discriminator") 'read-discriminator)
              (else
               (error "Fail-closed: decision tree node cannot use non-read-discriminator branch_kind"
                      bid bk-str))))
         (step-cost (opt-nonneg-int tbl "step_cost" 0))
         (cum-cost (opt-nonneg-int tbl "cumulative_cost" 0))
         (depth (opt-nonneg-int tbl "depth" 0))
         (surv-ids (opt-string-list tbl "surviving_hypothesis_ids"))
         (rem-count (opt-nonneg-int tbl "remaining_surviving_count" (length surv-ids)))
         (wc-rem (opt-nonneg-int tbl "worst_case_remaining_surviving" rem-count))
         (bc-rem (opt-nonneg-int tbl "best_case_remaining_surviving" rem-count))
         (wc-cost (opt-nonneg-int tbl "worst_case_total_cost" cum-cost))
         (raw-children (if (hash-key? tbl "children") (hash-ref tbl "children") '())))
    (when (and (eq? nk 'branch) (string-empty? bid))
      (error "Decision tree branch node requires non-empty branch_id"))
    (when (fx> depth +max-decision-tree-depth+)
      (error "Decision tree node depth exceeds bounded cap" depth +max-decision-tree-depth+))
    (unless (list? raw-children)
      (error "Decision tree node children must be a JSON array" raw-children))
    (let ((children
           (map (lambda (c)
                  (unless (hash-table? c)
                    (error "Decision tree child must be a JSON object" c))
                  (let ((po (opt-string-trim c "predicted_outcome" ""))
                        (sub-raw (and (hash-key? c "subtree") (hash-ref c "subtree"))))
                    (when (string-empty? po)
                      (error "Decision tree child requires non-empty predicted_outcome"))
                    (unless (hash-table? sub-raw)
                      (error "Decision tree child requires JSON object subtree"))
                    (.o (:: @ BoundedDecisionTreeChild.)
                        (predicted-outcome := po)
                        (subtree := (decode-json-bounded-decision-tree-node
                                     sub-raw (fx+ nesting 1))))))
                raw-children)))
      (.o (:: @ BoundedDecisionTreeNode.)
          (node-kind := nk)
          (branch-id := bid)
          (branch-kind := bk)
          (step-cost := step-cost)
          (cumulative-cost := cum-cost)
          (depth := depth)
          (remaining-surviving-count := rem-count)
          (surviving-hypothesis-ids := surv-ids)
          (worst-case-remaining-surviving := wc-rem)
          (best-case-remaining-surviving := bc-rem)
          (worst-case-total-cost := wc-cost)
          (children := children)))))

(def (decode-json-bounded-decision-tree-plan tbl)
  (unless (hash-table? tbl)
    (error "prior_plan must be a JSON object" tbl))
  (let* ((root-raw (and (hash-key? tbl "root_node") (hash-ref tbl "root_node")))
         (_ (unless (hash-table? root-raw)
              (error "prior_plan requires JSON object root_node")))
         (root (decode-json-bounded-decision-tree-node root-raw 0))
         (all-read? (decision-tree-all-read-discriminators? root))
         (_ (unless all-read?
              (error "Fail-closed: prior_plan root_node contains non-read-discriminator branch")))
         (tree-depth (.ref root 'depth))
         (eff-depth (min (max tree-depth (opt-nonneg-int tbl "effective_max_depth" tree-depth))
                         +max-decision-tree-depth+))
         (req-depth (opt-nonneg-int tbl "requested_max_depth" eff-depth))
         (init-ids (opt-string-list tbl "initial_surviving_hypothesis_ids"))
         (init-count (opt-nonneg-int tbl "initial_surviving_count"
                                     (max (length init-ids) (.ref root 'remaining-surviving-count))))
         (rec-first (opt-string-trim tbl "recommended_first_branch_id"
                                     (if (eq? (.ref root 'node-kind) 'branch)
                                       (.ref root 'branch-id)
                                       "")))
         (wc-rem (opt-nonneg-int tbl "worst_case_remaining_surviving"
                                 (.ref root 'worst-case-remaining-surviving)))
         (bc-rem (opt-nonneg-int tbl "best_case_remaining_surviving"
                                 (.ref root 'best-case-remaining-surviving)))
         (elim (opt-nonneg-int tbl "guaranteed_eliminated_count"
                               (max 0 (fx- init-count wc-rem))))
         (wc-cost (opt-nonneg-int tbl "worst_case_total_cost"
                                  (.ref root 'worst-case-total-cost)))
         (excl (opt-string-list tbl "excluded_destructive_branch_ids"))
         (sem-digest (opt-string-trim tbl "semantic_digest" "")))
    (when (string-empty? sem-digest)
      (error "prior_plan requires non-empty semantic_digest"))
    (.o (:: @ BoundedDecisionTreePlan.)
        (requested-max-depth := req-depth)
        (effective-max-depth := eff-depth)
        (initial-surviving-hypothesis-ids := init-ids)
        (initial-surviving-count := init-count)
        (root-node := root)
        (recommended-first-branch-id := rec-first)
        (tree-depth := tree-depth)
        (worst-case-remaining-surviving := wc-rem)
        (best-case-remaining-surviving := bc-rem)
        (guaranteed-eliminated-count := elim)
        (worst-case-total-cost := wc-cost)
        (all-nodes-read-discriminators? := all-read?)
        (excluded-destructive-branch-ids := excl)
        (adjudicated-reconciliation-report := #f)
        (semantic-digest := sem-digest))))

(def (decision-tree-cursor-step->json-table step)
  (list->hash-table
   (list (cons "step_index" (.ref step 'step-index))
         (cons "branch_id" (.ref step 'branch-id))
         (cons "observation_id" (.ref step 'observation-id))
         (cons "observed_value" (.ref step 'observed-value))
         (cons "matched_outcome" (.ref step 'matched-outcome))
         (cons "remaining_depth_after" (.ref step 'remaining-depth-after))
         (cons "remaining_surviving_count_after"
               (.ref step 'remaining-surviving-count-after)))))

(def (decision-tree-cursor-result->json-table cur)
  (let ((replanned (.ref cur 'replanned-plan)))
    (list->hash-table
     (list (cons "scope" (symbol->string (.ref cur 'scope)))
           (cons "wal_mutated" (.ref cur 'wal-mutated?))
           (cons "status" (symbol->string (.ref cur 'status)))
           (cons "replan_reasons"
                 (map symbol->string (.ref cur 'replan-reasons)))
           (cons "fast_path_hit" (.ref cur 'fast-path-hit?))
           (cons "replan_executed" (.ref cur 'replan-executed?))
           (cons "prior_plan_digest" (.ref cur 'prior-plan-digest))
           (cons "prior_lineage_signature_digest"
                 (.ref cur 'prior-lineage-signature-digest))
           (cons "live_lineage_signature_digest"
                 (.ref cur 'live-lineage-signature-digest))
           (cons "prior_invalidated_evidence_ids"
                 (.ref cur 'prior-invalidated-evidence-ids))
           (cons "live_invalidated_evidence_ids"
                 (.ref cur 'live-invalidated-evidence-ids))
           (cons "walked_steps"
                 (map decision-tree-cursor-step->json-table (.ref cur 'walked-steps)))
           (cons "walked_step_count" (.ref cur 'walked-step-count))
           (cons "prior_tree_depth" (.ref cur 'prior-tree-depth))
           (cons "active_node"
                 (decision-tree-node->json-table (.ref cur 'active-node)))
           (cons "remaining_depth" (.ref cur 'remaining-depth))
           (cons "recommended_next_branch_id"
                 (.ref cur 'recommended-next-branch-id))
           (cons "remaining_surviving_hypothesis_ids"
                 (.ref cur 'remaining-surviving-hypothesis-ids))
           (cons "remaining_surviving_count"
                 (.ref cur 'remaining-surviving-count))
           (cons "worst_case_remaining_surviving"
                 (.ref cur 'worst-case-remaining-surviving))
           (cons "best_case_remaining_surviving"
                 (.ref cur 'best-case-remaining-surviving))
           (cons "worst_case_total_cost"
                 (.ref cur 'worst-case-total-cost))
           (cons "all_nodes_read_discriminators"
                 (.ref cur 'all-nodes-read-discriminators?))
           (cons "excluded_destructive_branch_ids"
                 (.ref cur 'excluded-destructive-branch-ids))
           (cons "replanned_plan"
                 (if replanned (bounded-decision-tree-plan->json-table replanned) #f))
           (cons "adjudicated_reconciliation"
                 (adjudicated-reconciliation-report->json-table
                  (.ref cur 'adjudicated-reconciliation-report)))
           (cons "favored_path_collapsed" (.ref cur 'favored-path-collapsed?))
           (cons "semantic_digest" (.ref cur 'semantic-digest))
           (cons "evidence_authenticated" #f)
           (cons "attribution_established" #f)
           (cons "tool_execution_granted" #f)
           (cons "action_authorized" #f)
           (cons "destructive_auto_authorized" #f)
           (cons "runtime_executed" #f)))))

(def (workspace-advance-discriminator-tree-from-json
      workspace-root entry-path journal req
      session-cache: (session-cache #f))
  (unless (hash-table? req)
    (error "workspace-advance-discriminator-tree request must be a JSON object" req))
  (let* ((prior-plan-raw (and (hash-key? req "prior_plan") (hash-ref req "prior_plan")))
         (_ (unless (hash-table? prior-plan-raw)
              (error "workspace-advance-discriminator-tree requires JSON object prior_plan")))
         (prior-plan (decode-json-bounded-decision-tree-plan prior-plan-raw))
         (raw-nodes (if (hash-key? req "evidence_nodes") (hash-ref req "evidence_nodes") '()))
         (raw-hyps (if (hash-key? req "hypotheses") (hash-ref req "hypotheses") '()))
         (raw-branches (if (hash-key? req "branches") (hash-ref req "branches") '()))
         (raw-seals (if (hash-key? req "evidence_seals") (hash-ref req "evidence_seals") '()))
         (raw-obs (if (hash-key? req "observations") (hash-ref req "observations") '()))
         (raw-reseals (if (hash-key? req "evidence_reseals") (hash-ref req "evidence_reseals") '()))
         (raw-adjs (if (hash-key? req "adjudications") (hash-ref req "adjudications") '()))
         (_ (unless (and (list? raw-nodes) (list? raw-hyps) (list? raw-branches)
                         (list? raw-seals) (list? raw-obs) (list? raw-reseals)
                         (list? raw-adjs))
              (error "evidence_nodes/hypotheses/branches/evidence_seals/observations/evidence_reseals/adjudications must be JSON arrays")))
         (nodes (map decode-json-evidence-lineage-node raw-nodes))
         (hyps (map decode-json-competing-hypothesis raw-hyps))
         (branches (map decode-json-hypothesis-branch-proposal raw-branches))
         (seals (map decode-json-evidence-bitemporal-seal raw-seals))
         (inline-obs (map decode-json-discriminator-observation raw-obs))
         (inline-reseals (map decode-json-evidence-reseal raw-reseals))
         (inline-adjs (map decode-json-conflict-adjudication raw-adjs))
         (pol (if (hash-key? req "policy")
                (decode-json-hypothesis-matrix-policy (hash-ref req "policy"))
                DefaultHypothesisBranchMatrixPolicy))
         (costs (decode-json-branch-costs req "branch_costs"))
         (qvt (opt-nonneg-int req "query_valid_time" 0))
         (qkt (opt-nonneg-int req "query_knowledge_time" 0))
         (qdom (opt-string-trim req "query_clock_domain"
                                +default-hypothesis-bitemporal-clock-domain+))
         (max-depth (if (hash-key? req "max_depth")
                      (opt-nonneg-int req "max_depth" (.ref prior-plan 'effective-max-depth))
                      (.ref prior-plan 'effective-max-depth)))
         (baseline-obs-ids
          (if (hash-key? req "baseline_observation_ids")
            (opt-string-list req "baseline_observation_ids")
            (let ((adj-sub (and (hash-key? prior-plan-raw "adjudicated_reconciliation")
                                (hash-ref prior-plan-raw "adjudicated_reconciliation"))))
              (if (hash-table? adj-sub)
                (opt-string-list adj-sub "admitted_observation_ids")
                '()))))
         (prior-inv-ids
          (if (hash-key? req "prior_invalidated_evidence_ids")
            (opt-string-list req "prior_invalidated_evidence_ids")
            (opt-string-list prior-plan-raw "invalidated_evidence_ids")))
         (expected-digest-str (opt-string-trim req "expected_prior_plan_digest" ""))
         (expected-digest (if (string-empty? expected-digest-str) #f expected-digest-str))
         ;; Strictly READ-ONLY WAL inspection: ZERO writes to SQLite!
         (j-muts (if journal (load-journal-entry-mutations journal entry-path) '()))
         (j-obs (if journal (load-journal-entry-observations journal entry-path) '()))
         (j-reseals (if journal (load-journal-entry-evidence-reseals journal entry-path) '()))
         (j-adjs (if journal (load-journal-entry-conflict-adjudications journal entry-path) '()))
         (extra-muts (decode-json-extra-bitemporal-mutations req "extra_mutations"))
         (all-muts (append j-muts extra-muts))
         (all-obs (append j-obs inline-obs))
         (all-reseals (append j-reseals inline-reseals))
         (all-adjs (append j-adjs inline-adjs))
         (cur (advance-bounded-decision-tree-cursor
               prior-plan: prior-plan
               hypotheses: hyps
               branches: branches
               evidence-nodes: nodes
               evidence-seals: seals
               journal-mutations: all-muts
               query-valid-time: qvt
               query-knowledge-time: qkt
               query-clock-domain: qdom
               observations: all-obs
               reseals: all-reseals
               adjudications: all-adjs
               baseline-observation-ids: baseline-obs-ids
               prior-invalidated-evidence-ids: prior-inv-ids
               expected-prior-plan-digest: expected-digest
               branch-costs: costs
               max-depth: max-depth
               policy: pol))
         (zone1-digest
          (if (and (string? workspace-root) (not (string-empty? (string-trim workspace-root))))
            (let* ((j-atts (if journal (load-journal-entry-attestations journal entry-path) '()))
                   (sess (open-org-workspace-session
                          workspace-root entry-path
                          external-attestations: j-atts
                          query-valid-time: qvt
                          query-knowledge-time: qkt
                          bitemporal-mutations: all-muts
                          ledger-mode: 'journal
                          cut: 1
                          session-cache: session-cache))
                   (bpkt (org-context-session->turn-packet sess)))
              (.ref bpkt 'zone1-prefix-digest))
            ""))
         (ctbl (decision-tree-cursor-result->json-table cur)))
    (hash-put! ctbl "ok" #t)
    (hash-put! ctbl "command" "workspace-advance-discriminator-tree")
    (hash-put! ctbl "query_valid_time" qvt)
    (hash-put! ctbl "query_knowledge_time" qkt)
    (hash-put! ctbl "query_clock_domain" qdom)
    (hash-put! ctbl "zone1_prefix_digest" zone1-digest)
    (values cur ctbl (encode-host-json ctbl))))

(def (dispatch-workspace-decision-tree-cursor-rpc
      req
      session-cache: (session-cache #f))
  (let* ((entry (opt-string-trim req "entry_path" ""))
         (db-path (opt-string-trim req "journal_db" ""))
         (ws (opt-string-trim req "workspace_root" "")))
    (when (string-empty? entry)
      (error "Missing required non-empty JSON string field: entry_path"))
    (when (string-empty? db-path)
      (error "Missing required non-empty JSON string field: journal_db"))
    (let ((j (durable-trunk-open db-path)))
      (try
       (let-values (((_res jtbl _jstr)
                     (workspace-advance-discriminator-tree-from-json
                      ws entry j req session-cache: session-cache)))
         jtbl)
       (finally (durable-trunk-close! j))))))
