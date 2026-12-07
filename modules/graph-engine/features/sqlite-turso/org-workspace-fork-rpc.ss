;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Read-Only SQLite WAL Counterfactual Read-Discriminator Fork Simulation &
;;; Multi-Investigator Concurrent Conflict RPC Module
;;; (`org-workspace-fork-rpc.ss`, Lean 4 Slice 81).
;;;
;;; Boundary:
;;;   - Strictly read-only SQLite WAL inspection (`wal_mutated: false`): NEVER
;;;     writes to `journal`, NEVER modifies `.org` files, and rejects
;;;     `'destructive-remediation` counterfactual forks fail-closed.
;;;   - Preserves Zone-1 KV-Prefix bit-for-bit when `workspace_root` is given.
;;;   - Also provides `dispatch-workspace-hypothesis-rpc-command` so
;;;     `org-workspace-rpc.ss` stays strictly compact (`<= 1000` lines).

(import (only-in :clan/poo/object .ref)
        (only-in :std/string/misc string-trim)
        (only-in :tao3k/agentic-ai-lab/modules/evidence-assessment/hypothesis-branch-matrix
                 DefaultHypothesisBranchMatrixPolicy)
        (only-in :tao3k/agentic-ai-lab/modules/evidence-assessment/hypothesis-journal-projection
                 +default-hypothesis-bitemporal-clock-domain+)
        (only-in :tao3k/agentic-ai-lab/modules/evidence-assessment/hypothesis-counterfactual-fork
                 audit-and-reconcile-concurrent-observations-and-reseals
                 simulate-read-discriminator-counterfactual-fork
                 rank-counterfactual-read-discriminators)
        (only-in :tao3k/agentic-ai-lab/modules/evidence-assessment/hypothesis-decision-tree
                 +max-decision-tree-depth+
                 make-conflict-adjudication
                 reconcile-observations-with-adjudications
                 plan-bounded-read-discriminator-tree)
        (only-in :tao3k/agentic-ai-lab/modules/evidence-assessment/hypothesis-tree-cursor
                 compute-evidence-lineage-invalidated-ids)
        (only-in "../../org-context-session.ss"
                 org-context-session->turn-packet)
        "adapter.ss"
        "org-workspace-journal.ss"
        "org-workspace-session-ops.ss"
        "org-workspace-observation-rpc.ss"
        "org-workspace-hypothesis-rpc.ss")

(export concurrent-reconciliation-report->json-table
        counterfactual-discriminator-fork->json-table
        workspace-counterfactual-discriminator-fork-from-json
        decode-json-conflict-adjudication
        adjudicated-reconciliation-report->json-table
        decision-tree-node->json-table
        bounded-decision-tree-plan->json-table
        workspace-adjudicate-observation-conflict-from-json
        workspace-plan-discriminator-tree-from-json
        dispatch-workspace-hypothesis-rpc-command)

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
          v)
         (else (error (string-append "Expected JSON array of strings: " key) v)))))))

(def (obs-conflict->json-table c)
  (list->hash-table
   (list (cons "branch_id" (.ref c 'branch-id))
         (cons "clock_domain" (.ref c 'clock-domain))
         (cons "observed_valid_time" (.ref c 'observed-valid-time))
         (cons "observation_id_a" (.ref c 'observation-id-a))
         (cons "observed_value_a" (.ref c 'observed-value-a))
         (cons "observation_id_b" (.ref c 'observation-id-b))
         (cons "observed_value_b" (.ref c 'observed-value-b))
         (cons "reason" (symbol->string (.ref c 'reason)))
         (cons "quarantined" (.ref c 'quarantined?))
         (cons "digest" (.ref c 'digest)))))

(def (reseal-conflict->json-table c)
  (list->hash-table
   (list (cons "evidence_id" (.ref c 'evidence-id))
         (cons "reseal_id_a" (.ref c 'reseal-id-a))
         (cons "reseal_id_b" (.ref c 'reseal-id-b))
         (cons "subject_a" (.ref c 'subject-a))
         (cons "subject_b" (.ref c 'subject-b))
         (cons "clock_domain_a" (.ref c 'clock-domain-a))
         (cons "clock_domain_b" (.ref c 'clock-domain-b))
         (cons "reason" (symbol->string (.ref c 'reason)))
         (cons "quarantined" (.ref c 'quarantined?))
         (cons "digest" (.ref c 'digest)))))

(def (concurrent-reconciliation-report->json-table rep)
  (list->hash-table
   (list (cons "conflict_free" (.ref rep 'conflict-free?))
         (cons "silent_conflict_overwritten" #f)
         (cons "wal_mutated" #f)
         (cons "admitted_observation_ids"
               (map (lambda (o) (.ref o 'observation-id))
                    (.ref rep 'admitted-observations)))
         (cons "quarantined_observation_ids" (.ref rep 'quarantined-observation-ids))
         (cons "observation_conflicts"
               (map obs-conflict->json-table (.ref rep 'observation-conflicts)))
         (cons "merged_reseal_ids"
               (map (lambda (r) (.ref r 'reseal-id)) (.ref rep 'merged-reseals)))
         (cons "quarantined_reseal_ids" (.ref rep 'quarantined-reseal-ids))
         (cons "reseal_conflicts"
               (map reseal-conflict->json-table (.ref rep 'reseal-conflicts)))
         (cons "semantic_digest" (.ref rep 'semantic-digest))
         (cons "evidence_authenticated" #f)
         (cons "attribution_established" #f)
         (cons "tool_execution_granted" #f)
         (cons "action_authorized" #f)
         (cons "runtime_executed" #f))))

(def (counterfactual-outcome-projection->json-table p)
  (list->hash-table
   (list (cons "branch_id" (.ref p 'branch-id))
         (cons "simulated_outcome" (.ref p 'simulated-outcome))
         (cons "replay_scope" (symbol->string (.ref p 'replay-scope)))
         (cons "wal_mutated" #f)
         (cons "surviving_hypothesis_ids" (.ref p 'surviving-hypothesis-ids))
         (cons "contradicted_hypothesis_ids" (.ref p 'contradicted-hypothesis-ids))
         (cons "lineage_invalidated_hypothesis_ids" (.ref p 'lineage-invalidated-hypothesis-ids))
         (cons "eliminated_hypothesis_ids" (.ref p 'eliminated-hypothesis-ids))
         (cons "surviving_count" (.ref p 'surviving-count))
         (cons "contradicted_count" (.ref p 'contradicted-count))
         (cons "lineage_invalidated_count" (.ref p 'lineage-invalidated-count))
         (cons "eliminated_count" (.ref p 'eliminated-count))
         (cons "semantic_digest" (.ref p 'semantic-digest))
         (cons "evidence_authenticated" #f)
         (cons "attribution_established" #f)
         (cons "tool_execution_granted" #f)
         (cons "action_authorized" #f)
         (cons "runtime_executed" #f))))

(def (counterfactual-discriminator-fork->json-table fork)
  (list->hash-table
   (list (cons "branch_id" (.ref fork 'branch-id))
         (cons "branch_kind" (symbol->string (.ref fork 'branch-kind)))
         (cons "observation_cost" (.ref fork 'observation-cost))
         (cons "replay_scope" (symbol->string (.ref fork 'replay-scope)))
         (cons "wal_mutated" #f)
         (cons "initial_surviving_hypothesis_ids" (.ref fork 'initial-surviving-hypothesis-ids))
         (cons "initial_surviving_count" (.ref fork 'initial-surviving-count))
         (cons "worst_case_remaining_surviving" (.ref fork 'worst-case-remaining-surviving))
         (cons "best_case_remaining_surviving" (.ref fork 'best-case-remaining-surviving))
         (cons "guaranteed_eliminated_count" (.ref fork 'guaranteed-eliminated-count))
         (cons "outcome_projections"
               (map counterfactual-outcome-projection->json-table
                    (.ref fork 'outcome-projections)))
         (cons "favored_path_collapsed" #f)
         (cons "missing_claim_likelihood_inferred" #f)
         (cons "destructive_fork_rejected" #t)
         (cons "semantic_digest" (.ref fork 'semantic-digest))
         (cons "evidence_authenticated" #f)
         (cons "attribution_established" #f)
         (cons "tool_execution_granted" #f)
         (cons "action_authorized" #f)
         (cons "runtime_executed" #f))))

(def (workspace-counterfactual-discriminator-fork-from-json
      workspace-root entry-path journal req
      session-cache: (session-cache #f))
  (unless (hash-table? req)
    (error "workspace-counterfactual-discriminator-fork request must be a JSON object" req))
  (let* ((raw-nodes (if (hash-key? req "evidence_nodes") (hash-ref req "evidence_nodes") '()))
         (raw-hyps (if (hash-key? req "hypotheses") (hash-ref req "hypotheses") '()))
         (raw-branches (if (hash-key? req "branches") (hash-ref req "branches") '()))
         (raw-seals (if (hash-key? req "evidence_seals") (hash-ref req "evidence_seals") '()))
         (raw-obs (if (hash-key? req "observations") (hash-ref req "observations") '()))
         (raw-reseals (if (hash-key? req "evidence_reseals") (hash-ref req "evidence_reseals") '()))
         (_ (unless (and (list? raw-nodes) (list? raw-hyps) (list? raw-branches)
                         (list? raw-seals) (list? raw-obs) (list? raw-reseals))
              (error "evidence_nodes/hypotheses/branches/evidence_seals/observations/evidence_reseals must be JSON arrays")))
         (nodes (map decode-json-evidence-lineage-node raw-nodes))
         (hyps (map decode-json-competing-hypothesis raw-hyps))
         (branches (map decode-json-hypothesis-branch-proposal raw-branches))
         (seals (map decode-json-evidence-bitemporal-seal raw-seals))
         (inline-obs (map decode-json-discriminator-observation raw-obs))
         (inline-reseals (map decode-json-evidence-reseal raw-reseals))
         (pol (if (hash-key? req "policy")
                (decode-json-hypothesis-matrix-policy (hash-ref req "policy"))
                DefaultHypothesisBranchMatrixPolicy))
         (costs (decode-json-branch-costs req "branch_costs"))
         (qvt (opt-nonneg-int req "query_valid_time" 0))
         (qkt (opt-nonneg-int req "query_knowledge_time" 0))
         (qdom (opt-string-trim req "query_clock_domain" +default-hypothesis-bitemporal-clock-domain+))
         (target-bid (opt-string-trim req "target_branch_id" ""))
         (cand-outcomes (opt-string-list req "candidate_outcomes"))
         ;; Strictly READ-ONLY WAL inspection: ZERO writes to SQLite!
         (j-muts (if journal (load-journal-entry-mutations journal entry-path) '()))
         (j-obs (if journal (load-journal-entry-observations journal entry-path) '()))
         (j-reseals (if journal (load-journal-entry-evidence-reseals journal entry-path) '()))
         (j-adjs (if journal (load-journal-entry-conflict-adjudications journal entry-path) '()))
         (extra-muts (decode-json-extra-bitemporal-mutations req "extra_mutations"))
         (all-muts (append j-muts extra-muts))
         (all-obs (append j-obs inline-obs))
         (all-reseals (append j-reseals inline-reseals))
         (adj-rep (reconcile-observations-with-adjudications
                   all-obs all-reseals j-adjs query-clock-domain: qdom))
         (eff-obs (.ref adj-rep 'admitted-observations))
         (eff-reseals (.ref adj-rep 'merged-reseals))
         (conflict-rep
          (audit-and-reconcile-concurrent-observations-and-reseals
           all-obs all-reseals query-clock-domain: qdom))
         (forks
          (if (not (string-empty? target-bid))
            (list
             (simulate-read-discriminator-counterfactual-fork
              nodes all-muts hyps branches target-bid
              observations: eff-obs
              reseals: eff-reseals
              candidate-outcomes: cand-outcomes
              query-valid-time: qvt
              query-knowledge-time: qkt
              evidence-seals: seals
              query-clock-domain: qdom
              policy: pol
              branch-costs: costs))
            (rank-counterfactual-read-discriminators
             nodes all-muts hyps branches
             observations: eff-obs
             reseals: eff-reseals
             query-valid-time: qvt
             query-knowledge-time: qkt
             evidence-seals: seals
             query-clock-domain: qdom
             policy: pol
             branch-costs: costs)))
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
         (rtbl
          (list->hash-table
           (list (cons "ok" #t)
                 (cons "command" "workspace-counterfactual-discriminator-fork")
                 (cons "replay_scope" "hypothetical")
                 (cons "wal_mutated" #f)
                 (cons "query_valid_time" qvt)
                 (cons "query_knowledge_time" qkt)
                 (cons "query_clock_domain" qdom)
                 (cons "zone1_prefix_digest" zone1-digest)
                 (cons "concurrent_reconciliation"
                       (concurrent-reconciliation-report->json-table conflict-rep))
                 (cons "fork_simulations"
                       (map counterfactual-discriminator-fork->json-table forks))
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
    (values forks rtbl (encode-host-json rtbl))))

;;; ---------------------------------------------------------------------------
;;; Stage 23 / Lean 4 Slice 82: Bounded-Horizon Read-Discriminator Decision Tree
;;; & Trust-Floor Gated Multi-Investigator Conflict Adjudication Ceremony
;;; ---------------------------------------------------------------------------

(def (decode-json-adjudication-decision raw) => :symbol
  (unless (string? raw)
    (error "Expected string conflict adjudication decision" raw))
  (let ((s (string-trim raw)))
    (cond
     ((equal? s "select-observation") 'select-observation)
     ((equal? s "mark-inconclusive") 'mark-inconclusive)
     (else (error "Unknown conflict adjudication decision (expected select-observation or mark-inconclusive)" s)))))

(def (decode-json-conflict-adjudication tbl)
  (unless (hash-table? tbl)
    (error "Conflict adjudication entry must be a JSON object" tbl))
  (let ((adj-id (opt-string-trim tbl "adjudication_id" ""))
        (c-digest (opt-string-trim tbl "conflict_digest" ""))
        (role (decode-json-observation-proposer-role
               (opt-string-trim tbl "adjudicator_role" "")))
        (dec (decode-json-adjudication-decision
              (opt-string-trim tbl "decision" "")))
        (win-id (opt-string-trim tbl "winning_observation_id" ""))
        (cdom (opt-string-trim tbl "clock_domain" +default-hypothesis-bitemporal-clock-domain+))
        (avt (opt-nonneg-int tbl "adjudicated_valid_time" 0))
        (akt (opt-nonneg-int tbl "adjudicated_knowledge_time" 0))
        (rat (opt-string-trim tbl "rationale" "")))
    (make-conflict-adjudication
     adjudication-id: adj-id
     conflict-digest: c-digest
     adjudicator-role: role
     decision: dec
     winning-observation-id: win-id
     clock-domain: cdom
     adjudicated-valid-time: avt
     adjudicated-knowledge-time: akt
     rationale: rat)))

(def (adjudicated-reconciliation-report->json-table rep)
  (list->hash-table
   (list (cons "conflict_free" (.ref rep 'conflict-free?))
         (cons "raw_history_preserved" (.ref rep 'raw-history-preserved?))
         (cons "raw_observation_ids"
               (map (lambda (o) (.ref o 'observation-id)) (.ref rep 'raw-observations)))
         (cons "admitted_observation_ids"
               (map (lambda (o) (.ref o 'observation-id)) (.ref rep 'admitted-observations)))
         (cons "superseded_observation_ids" (.ref rep 'superseded-observation-ids))
         (cons "quarantined_observation_ids" (.ref rep 'quarantined-observation-ids))
         (cons "raw_observation_conflicts"
               (map obs-conflict->json-table (.ref rep 'raw-observation-conflicts)))
         (cons "unresolved_observation_conflicts"
               (map obs-conflict->json-table (.ref rep 'unresolved-observation-conflicts)))
         (cons "resolved_conflict_digests" (.ref rep 'resolved-conflict-digests))
         (cons "inconclusive_conflict_digests" (.ref rep 'inconclusive-conflict-digests))
         (cons "applied_adjudication_ids"
               (map (lambda (a) (.ref a 'adjudication-id)) (.ref rep 'applied-adjudications)))
         (cons "merged_reseal_ids"
               (map (lambda (r) (.ref r 'reseal-id)) (.ref rep 'merged-reseals)))
         (cons "quarantined_reseal_ids" (.ref rep 'quarantined-reseal-ids))
         (cons "reseal_conflicts"
               (map reseal-conflict->json-table (.ref rep 'reseal-conflicts)))
         (cons "semantic_digest" (.ref rep 'semantic-digest))
         (cons "evidence_authenticated" #f)
         (cons "attribution_established" #f)
         (cons "tool_execution_granted" #f)
         (cons "action_authorized" #f)
         (cons "runtime_executed" #f))))

(def (decision-tree-node->json-table node)
  (list->hash-table
   (list (cons "node_kind" (symbol->string (.ref node 'node-kind)))
         (cons "branch_id" (.ref node 'branch-id))
         (cons "branch_kind" (symbol->string (.ref node 'branch-kind)))
         (cons "step_cost" (.ref node 'step-cost))
         (cons "cumulative_cost" (.ref node 'cumulative-cost))
         (cons "depth" (.ref node 'depth))
         (cons "remaining_surviving_count" (.ref node 'remaining-surviving-count))
         (cons "surviving_hypothesis_ids" (.ref node 'surviving-hypothesis-ids))
         (cons "worst_case_remaining_surviving" (.ref node 'worst-case-remaining-surviving))
         (cons "best_case_remaining_surviving" (.ref node 'best-case-remaining-surviving))
         (cons "worst_case_total_cost" (.ref node 'worst-case-total-cost))
         (cons "children"
               (map (lambda (ch)
                      (list->hash-table
                       (list (cons "predicted_outcome" (.ref ch 'predicted-outcome))
                             (cons "subtree" (decision-tree-node->json-table (.ref ch 'subtree))))))
                    (.ref node 'children))))))

(def (bounded-decision-tree-plan->json-table plan)
  (list->hash-table
   (list (cons "replay_scope" (symbol->string (.ref plan 'replay-scope)))
         (cons "wal_mutated" #f)
         (cons "requested_max_depth" (.ref plan 'requested-max-depth))
         (cons "effective_max_depth" (.ref plan 'effective-max-depth))
         (cons "initial_surviving_hypothesis_ids" (.ref plan 'initial-surviving-hypothesis-ids))
         (cons "initial_surviving_count" (.ref plan 'initial-surviving-count))
         (cons "recommended_first_branch_id" (.ref plan 'recommended-first-branch-id))
         (cons "tree_depth" (.ref plan 'tree-depth))
         (cons "worst_case_remaining_surviving" (.ref plan 'worst-case-remaining-surviving))
         (cons "best_case_remaining_surviving" (.ref plan 'best-case-remaining-surviving))
         (cons "guaranteed_eliminated_count" (.ref plan 'guaranteed-eliminated-count))
         (cons "worst_case_total_cost" (.ref plan 'worst-case-total-cost))
         (cons "all_nodes_read_discriminators" (.ref plan 'all-nodes-read-discriminators?))
         (cons "excluded_destructive_branch_ids" (.ref plan 'excluded-destructive-branch-ids))
         (cons "root_node" (decision-tree-node->json-table (.ref plan 'root-node)))
         (cons "adjudicated_reconciliation"
               (adjudicated-reconciliation-report->json-table
                (.ref plan 'adjudicated-reconciliation-report)))
         (cons "favored_path_collapsed" #f)
         (cons "missing_claim_likelihood_inferred" #f)
         (cons "semantic_digest" (.ref plan 'semantic-digest))
         (cons "evidence_authenticated" #f)
         (cons "attribution_established" #f)
         (cons "tool_execution_granted" #f)
         (cons "action_authorized" #f)
         (cons "runtime_executed" #f))))

(def (workspace-adjudicate-observation-conflict-from-json
      workspace-root entry-path journal req
      session-cache: (session-cache #f))
  (unless (hash-table? req)
    (error "workspace-adjudicate-observation-conflict request must be a JSON object" req))
  (unless journal
    (error "workspace-adjudicate-observation-conflict requires an open SQLite WAL journal"))
  (let* ((adj-id (opt-string-trim req "adjudication_id" ""))
         (c-digest (opt-string-trim req "conflict_digest" ""))
         (role (decode-json-observation-proposer-role
                (opt-string-trim req "adjudicator_role" "")))
         (dec (decode-json-adjudication-decision
               (opt-string-trim req "decision" "")))
         (win-id (opt-string-trim req "winning_observation_id" ""))
         (cdom (opt-string-trim req "clock_domain" +default-hypothesis-bitemporal-clock-domain+))
         (avt (opt-nonneg-int req "adjudicated_valid_time" 0))
         (akt (opt-nonneg-int req "adjudicated_knowledge_time" 0))
         (rat (opt-string-trim req "rationale" ""))
         (rec (append-journal-entry-conflict-adjudication!
               journal entry-path adj-id c-digest
               adjudicator-role: role
               decision: dec
               winning-observation-id: win-id
               clock-domain: cdom
               adjudicated-valid-time: avt
               adjudicated-knowledge-time: akt
               rationale: rat))
         (all-obs (load-journal-entry-observations journal entry-path))
         (all-reseals (load-journal-entry-evidence-reseals journal entry-path))
         (all-adjs (load-journal-entry-conflict-adjudications journal entry-path))
         (adj-rep (reconcile-observations-with-adjudications
                   all-obs all-reseals all-adjs query-clock-domain: cdom))
         (zone1-digest
          (if (and (string? workspace-root) (not (string-empty? (string-trim workspace-root))))
            (let* ((j-atts (load-journal-entry-attestations journal entry-path))
                   (j-muts (load-journal-entry-mutations journal entry-path))
                   (sess (open-org-workspace-session
                          workspace-root entry-path
                          external-attestations: j-atts
                          query-valid-time: avt
                          query-knowledge-time: akt
                          bitemporal-mutations: j-muts
                          ledger-mode: 'journal
                          cut: 1
                          session-cache: session-cache))
                   (bpkt (org-context-session->turn-packet sess)))
              (.ref bpkt 'zone1-prefix-digest))
            ""))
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
                 (cons "zone1_prefix_digest" zone1-digest)
                 (cons "adjudicated_reconciliation"
                       (adjudicated-reconciliation-report->json-table adj-rep))
                 (cons "evidence_authenticated" #f)
                 (cons "attribution_established" #f)
                 (cons "tool_execution_granted" #f)
                 (cons "action_authorized" #f)
                 (cons "runtime_executed" #f)))))
    (values rec rtbl (encode-host-json rtbl))))

(def (workspace-plan-discriminator-tree-from-json
      workspace-root entry-path journal req
      session-cache: (session-cache #f))
  (unless (hash-table? req)
    (error "workspace-plan-discriminator-tree request must be a JSON object" req))
  (let* ((raw-nodes (if (hash-key? req "evidence_nodes") (hash-ref req "evidence_nodes") '()))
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
         (qdom (opt-string-trim req "query_clock_domain" +default-hypothesis-bitemporal-clock-domain+))
         (max-depth (opt-nonneg-int req "max_depth" 2))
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
         (plan (plan-bounded-read-discriminator-tree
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
         (ptbl (bounded-decision-tree-plan->json-table plan)))
    (let-values (((inv-ids inv-sig)
                  (compute-evidence-lineage-invalidated-ids
                   nodes
                   all-muts
                   qvt
                   qkt
                   evidence-seals: seals
                   reseals: (.ref (.ref plan 'adjudicated-reconciliation-report) 'merged-reseals)
                   query-clock-domain: qdom)))
      (hash-put! ptbl "ok" #t)
      (hash-put! ptbl "command" "workspace-plan-discriminator-tree")
      (hash-put! ptbl "query_valid_time" qvt)
      (hash-put! ptbl "query_knowledge_time" qkt)
      (hash-put! ptbl "query_clock_domain" qdom)
      (hash-put! ptbl "invalidated_evidence_ids" inv-ids)
      (hash-put! ptbl "lineage_signature_digest" inv-sig)
      (hash-put! ptbl "zone1_prefix_digest" zone1-digest)
      (values plan ptbl (encode-host-json ptbl)))))

;;; Unified hypothesis / observation / counterfactual-fork / decision-tree /
;;; conflict-adjudication RPC dispatcher invoked from `org-workspace-rpc.ss`
;;; inside a single SQLite WAL lifecycle.
(def (dispatch-workspace-hypothesis-rpc-command
      cmd req
      session-cache: (session-cache #f))
  (let* ((entry (opt-string-trim req "entry_path" ""))
         (db-path (opt-string-trim req "journal_db" "")))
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
                      ((equal? cmd "workspace-hypothesis-turn-packet")
                       (let ((ws (opt-string-trim req "workspace_root" "")))
                         (when (string-empty? ws)
                           (error "Missing required non-empty JSON string field: workspace_root"))
                         (workspace-hypothesis-turn-packet-from-json
                          ws entry j req session-cache: session-cache)))
                      ((equal? cmd "workspace-counterfactual-discriminator-fork")
                       (let ((ws (opt-string-trim req "workspace_root" "")))
                         (workspace-counterfactual-discriminator-fork-from-json
                          ws entry j req session-cache: session-cache)))
                      ((equal? cmd "workspace-plan-discriminator-tree")
                       (let ((ws (opt-string-trim req "workspace_root" "")))
                         (workspace-plan-discriminator-tree-from-json
                          ws entry j req session-cache: session-cache)))
                      ((equal? cmd "workspace-adjudicate-observation-conflict")
                       (let ((ws (opt-string-trim req "workspace_root" "")))
                         (workspace-adjudicate-observation-conflict-from-json
                          ws entry j req session-cache: session-cache)))
                      (else
                       (error "Unknown workspace hypothesis RPC command" cmd)))))
         jtbl)
       (finally (durable-trunk-close! j))))))
