;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Read-Only SQLite WAL Counterfactual Read-Discriminator Fork Simulation,
;;; Bounded-Horizon Decision Tree Planner, & Trust-Floor Conflict Adjudication
;;; RPC Module (`org-workspace-fork-rpc.ss`, Lean 4 Slices 81–82).
;;;
;;; Incrementally extends `OrgWorkspaceReadOnlyRpcHandler.` and delegates all
;;; wire decoding to canonical Core `json-proto` (`org-workspace-json-codec.ss`)
;;; and serialization to inherited POO `object->json-table`.

(import (only-in :clan/poo/object .o .ref)
        (only-in :std/string/misc string-trim)
        (only-in :tao3k/agentic-ai-lab/modules/evidence-assessment/hypothesis-governance-base
                 object->json-table)
        (only-in :tao3k/agentic-ai-lab/modules/evidence-assessment/hypothesis-counterfactual-fork
                 audit-and-reconcile-concurrent-observations-and-reseals
                 simulate-read-discriminator-counterfactual-fork
                 rank-counterfactual-read-discriminators)
        (only-in :tao3k/agentic-ai-lab/modules/evidence-assessment/hypothesis-decision-tree
                 reconcile-observations-with-adjudications
                 plan-bounded-read-discriminator-tree)
        (only-in :tao3k/agentic-ai-lab/modules/evidence-assessment/hypothesis-tree-cursor
                 compute-evidence-lineage-invalidated-ids)
        "adapter.ss"
        "org-workspace-journal.ss"
        "org-workspace-session-ops.ss"
        "org-workspace-observation-rpc.ss"
        "org-workspace-hypothesis-rpc.ss"
        "org-workspace-json-codec.ss")

(export concurrent-reconciliation-report->json-table
        counterfactual-discriminator-fork->json-table
        workspace-counterfactual-discriminator-fork-from-json
        decode-json-conflict-adjudication
        adjudicated-reconciliation-report->json-table
        decision-tree-node->json-table
        bounded-decision-tree-plan->json-table
        WorkspaceCounterfactualForkRpc.
        WorkspacePlanTreeRpc.
        workspace-adjudicate-observation-conflict-from-json
        workspace-plan-discriminator-tree-from-json
        dispatch-workspace-hypothesis-rpc-command)

;;; Thin 1-line facades over inherited POO `object->json-table` methods
(def (concurrent-reconciliation-report->json-table rep) (object->json-table rep))
(def (counterfactual-discriminator-fork->json-table fork) (object->json-table fork))
(def (adjudicated-reconciliation-report->json-table rep) (object->json-table rep))
(def (decision-tree-node->json-table node) (object->json-table node))
(def (bounded-decision-tree-plan->json-table plan) (object->json-table plan))

(def WorkspaceCounterfactualForkRpc.
  (.o (:: self OrgWorkspaceReadOnlyRpcHandler.)
      command-name: "workspace-counterfactual-discriminator-fork"
      handle:
      (lambda (workspace-root entry-path journal req session-cache)
        (unless (hash-table? req)
          (error "workspace-counterfactual-discriminator-fork request must be a JSON object" req))
        (let* ((ctx ((.ref self 'load-wal-context) entry-path journal req))
               (target-bid (json-opt-string-trim req "target_branch_id" ""))
               (cand-outcomes (json-opt-string-list req "candidate_outcomes"))
               (adj-rep (reconcile-observations-with-adjudications
                         (.ref ctx 'all-obs) (.ref ctx 'all-reseals) (.ref ctx 'all-adjs)
                         query-clock-domain: (.ref ctx 'qdom)))
               (conflict-rep
                (audit-and-reconcile-concurrent-observations-and-reseals
                 (.ref ctx 'all-obs) (.ref ctx 'all-reseals)
                 query-clock-domain: (.ref ctx 'qdom)))
               (forks
                (if (not (string-empty? target-bid))
                  (list (simulate-read-discriminator-counterfactual-fork
                         (.ref ctx 'nodes) (.ref ctx 'all-muts) (.ref ctx 'hyps)
                         (.ref ctx 'branches) target-bid
                         observations: (.ref adj-rep 'admitted-observations)
                         reseals: (.ref adj-rep 'merged-reseals)
                         candidate-outcomes: cand-outcomes
                         query-valid-time: (.ref ctx 'qvt)
                         query-knowledge-time: (.ref ctx 'qkt)
                         evidence-seals: (.ref ctx 'seals)
                         query-clock-domain: (.ref ctx 'qdom)
                         policy: (.ref ctx 'policy)
                         branch-costs: (.ref ctx 'costs)))
                  (rank-counterfactual-read-discriminators
                   (.ref ctx 'nodes) (.ref ctx 'all-muts) (.ref ctx 'hyps)
                   (.ref ctx 'branches)
                   observations: (.ref adj-rep 'admitted-observations)
                   reseals: (.ref adj-rep 'merged-reseals)
                   query-valid-time: (.ref ctx 'qvt)
                   query-knowledge-time: (.ref ctx 'qkt)
                   evidence-seals: (.ref ctx 'seals)
                   query-clock-domain: (.ref ctx 'qdom)
                   policy: (.ref ctx 'policy)
                   branch-costs: (.ref ctx 'costs))))
               (z1 ((.ref self 'compute-zone1-digest)
                    workspace-root entry-path journal ctx session-cache))
               (rtbl
                (list->hash-table
                 (list (cons "ok" #t)
                       (cons "command" (.ref self 'command-name))
                       (cons "replay_scope" "hypothetical")
                       (cons "wal_mutated" #f)
                       (cons "query_valid_time" (.ref ctx 'qvt))
                       (cons "query_knowledge_time" (.ref ctx 'qkt))
                       (cons "query_clock_domain" (.ref ctx 'qdom))
                       (cons "zone1_prefix_digest" z1)
                       (cons "concurrent_reconciliation" (object->json-table conflict-rep))
                       (cons "fork_simulations" (map object->json-table forks))
                       (cons "recommended_branch_ids"
                             (map (lambda (f) (.ref f 'branch-id)) forks))
                       (cons "favored_path_collapsed" #f)
                       (cons "missing_claim_likelihood_inferred" #f)
                       (cons "destructive_fork_rejected" #t)
                       (cons "evidence_authenticated" #f)
                       (cons "attribution_established" #f)
                       (cons "tool_execution_granted" #f)
                       (cons "action_authorized" #f)
                       (cons "runtime_executed" #f)))))
          (values forks rtbl (encode-host-json rtbl))))))

(def (workspace-counterfactual-discriminator-fork-from-json
      workspace-root entry-path journal req
      session-cache: (session-cache #f))
  ((.ref WorkspaceCounterfactualForkRpc. 'handle)
   workspace-root entry-path journal req session-cache))

(def (workspace-adjudicate-observation-conflict-from-json
      workspace-root entry-path journal req
      session-cache: (session-cache #f))
  (unless (hash-table? req)
    (error "workspace-adjudicate-observation-conflict request must be a JSON object" req))
  (unless journal
    (error "workspace-adjudicate-observation-conflict requires an open SQLite WAL journal"))
  ;; Reuse canonical json-proto ConflictAdjudicationWireContract decoder!
  (let* ((adj-tbl (make-hash-table)))
    (for-each
     (lambda (k)
       (when (hash-key? req k) (hash-put! adj-tbl k (hash-ref req k))))
     '("adjudication_id" "conflict_digest" "adjudicator_role" "decision"
       "winning_observation_id" "clock_domain" "adjudicated_valid_time"
       "adjudicated_knowledge_time" "rationale"))
    (let* ((adj (decode-json-conflict-adjudication adj-tbl))
           (cdom (.ref adj 'clock-domain))
           (avt (.ref adj 'adjudicated-valid-time))
           (akt (.ref adj 'adjudicated-knowledge-time))
           (rec (append-journal-entry-conflict-adjudication!
                 journal entry-path
                 (.ref adj 'adjudication-id) (.ref adj 'conflict-digest)
                 adjudicator-role: (.ref adj 'adjudicator-role)
                 decision: (.ref adj 'decision)
                 winning-observation-id: (.ref adj 'winning-observation-id)
                 clock-domain: cdom
                 adjudicated-valid-time: avt
                 adjudicated-knowledge-time: akt
                 rationale: (.ref adj 'rationale)))
           (all-obs (load-journal-entry-observations journal entry-path))
           (all-reseals (load-journal-entry-evidence-reseals journal entry-path))
           (all-adjs (load-journal-entry-conflict-adjudications journal entry-path))
           (adj-rep (reconcile-observations-with-adjudications
                     all-obs all-reseals all-adjs query-clock-domain: cdom))
           (ctx (.o (qvt := avt) (qkt := akt)
                    (all-muts := (load-journal-entry-mutations journal entry-path))))
           (z1 ((.ref OrgWorkspaceReadOnlyRpcHandler. 'compute-zone1-digest)
                workspace-root entry-path journal ctx session-cache))
           (rtbl
            (list->hash-table
             (list (cons "ok" #t)
                   (cons "command" "workspace-adjudicate-observation-conflict")
                   (cons "recorded" (.ref rec 'recorded?))
                   (cons "changed" (.ref rec 'changed?))
                   (cons "adjudication_id" (.ref rec 'adjudication-id))
                   (cons "conflict_digest" (.ref rec 'conflict-digest))
                   (cons "adjudicator_role" (symbol->string (.ref rec 'adjudicator-role)))
                   (cons "decision" (symbol->string (.ref rec 'decision)))
                   (cons "winning_observation_id" (.ref rec 'winning-observation-id))
                   (cons "clock_domain" (.ref rec 'clock-domain))
                   (cons "adjudicated_valid_time" (.ref rec 'adjudicated-valid-time))
                   (cons "adjudicated_knowledge_time" (.ref rec 'adjudicated-knowledge-time))
                   (cons "rationale" (.ref rec 'rationale))
                   (cons "branch_id" (.ref rec 'branch-id))
                   (cons "total_adjudications" (.ref rec 'total-adjudications))
                   (cons "raw_observation_count" (.ref rec 'raw-observation-count))
                   (cons "raw_history_preserved" #t)
                   (cons "causal_event_id" (.ref rec 'causal-event-id))
                   (cons "digest" (.ref rec 'digest))
                   (cons "zone1_prefix_digest" z1)
                   (cons "adjudicated_reconciliation" (object->json-table adj-rep))
                   (cons "evidence_authenticated" #f)
                   (cons "attribution_established" #f)
                   (cons "tool_execution_granted" #f)
                   (cons "action_authorized" #f)
                   (cons "runtime_executed" #f)))))
      (values rec rtbl (encode-host-json rtbl)))))

(def WorkspacePlanTreeRpc.
  (.o (:: self OrgWorkspaceReadOnlyRpcHandler.)
      command-name: "workspace-plan-discriminator-tree"
      handle:
      (lambda (workspace-root entry-path journal req session-cache)
        (unless (hash-table? req)
          (error "workspace-plan-discriminator-tree request must be a JSON object" req))
        (let* ((ctx ((.ref self 'load-wal-context) entry-path journal req))
               (max-depth (json-opt-nonneg-int req "max_depth" 2))
               (plan (plan-bounded-read-discriminator-tree
                      hypotheses: (.ref ctx 'hyps)
                      branches: (.ref ctx 'branches)
                      evidence-nodes: (.ref ctx 'nodes)
                      evidence-seals: (.ref ctx 'seals)
                      journal-mutations: (.ref ctx 'all-muts)
                      query-valid-time: (.ref ctx 'qvt)
                      query-knowledge-time: (.ref ctx 'qkt)
                      query-clock-domain: (.ref ctx 'qdom)
                      observations: (.ref ctx 'all-obs)
                      reseals: (.ref ctx 'all-reseals)
                      adjudications: (.ref ctx 'all-adjs)
                      branch-costs: (.ref ctx 'costs)
                      max-depth: max-depth
                      policy: (.ref ctx 'policy))))
          (let-values (((inv-ids inv-sig)
                        (compute-evidence-lineage-invalidated-ids
                         (.ref ctx 'nodes) (.ref ctx 'all-muts)
                         (.ref ctx 'qvt) (.ref ctx 'qkt)
                         evidence-seals: (.ref ctx 'seals)
                         reseals: (.ref (.ref plan 'adjudicated-reconciliation-report) 'merged-reseals)
                         query-clock-domain: (.ref ctx 'qdom))))
            ((.ref self 'frame-result)
             plan workspace-root entry-path journal ctx session-cache
             (cons "invalidated_evidence_ids" inv-ids)
             (cons "lineage_signature_digest" inv-sig)))))))

(def (workspace-plan-discriminator-tree-from-json
      workspace-root entry-path journal req
      session-cache: (session-cache #f))
  ((.ref WorkspacePlanTreeRpc. 'handle)
   workspace-root entry-path journal req session-cache))

(def (dispatch-workspace-hypothesis-rpc-command
      cmd req
      session-cache: (session-cache #f))
  (let* ((entry (json-opt-string-trim req "entry_path" ""))
         (db-path (json-opt-string-trim req "journal_db" "")))
    (when (string-empty? entry)
      (error "Missing required non-empty JSON string field: entry_path"))
    (when (string-empty? db-path)
      (error "Missing required non-empty JSON string field: journal_db"))
    (let ((j (durable-trunk-open db-path)))
      (try
       (let-values (((_res jtbl _jstr)
                     (cond
                      ((equal? cmd "workspace-evaluate-hypotheses")
                       (workspace-evaluate-hypotheses-from-json j entry req))
                      ((equal? cmd "workspace-record-observation")
                       (workspace-record-observation-from-json j entry req))
                      ((equal? cmd "workspace-reseal-evidence")
                       (workspace-reseal-evidence-from-json j entry req))
                      ((member cmd '("workspace-hypothesis-turn-packet"
                                     "workspace-counterfactual-discriminator-fork"
                                     "workspace-plan-discriminator-tree"
                                     "workspace-adjudicate-observation-conflict"))
                       (let ((ws (json-opt-string-trim req "workspace_root" "")))
                         (when (string-empty? ws)
                           (error "Missing required non-empty JSON string field: workspace_root"))
                         (cond
                          ((equal? cmd "workspace-hypothesis-turn-packet")
                           (workspace-hypothesis-turn-packet-from-json
                            ws entry j req session-cache: session-cache))
                          ((equal? cmd "workspace-counterfactual-discriminator-fork")
                           (workspace-counterfactual-discriminator-fork-from-json
                            ws entry j req session-cache: session-cache))
                          ((equal? cmd "workspace-plan-discriminator-tree")
                           (workspace-plan-discriminator-tree-from-json
                            ws entry j req session-cache: session-cache))
                          (else
                           (workspace-adjudicate-observation-conflict-from-json
                            ws entry j req session-cache: session-cache)))))
                      (else
                       (error "Unknown workspace hypothesis RPC command" cmd)))))
         jtbl)
       (finally (durable-trunk-close! j))))))
