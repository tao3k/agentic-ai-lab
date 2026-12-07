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
         (extra-muts (decode-json-extra-bitemporal-mutations req "extra_mutations"))
         (all-muts (append j-muts extra-muts))
         (all-obs (append j-obs inline-obs))
         (all-reseals (append j-reseals inline-reseals))
         (conflict-rep
          (audit-and-reconcile-concurrent-observations-and-reseals
           all-obs all-reseals query-clock-domain: qdom))
         (forks
          (if (not (string-empty? target-bid))
            (list
             (simulate-read-discriminator-counterfactual-fork
              nodes all-muts hyps branches target-bid
              observations: all-obs
              reseals: all-reseals
              candidate-outcomes: cand-outcomes
              query-valid-time: qvt
              query-knowledge-time: qkt
              evidence-seals: seals
              query-clock-domain: qdom
              policy: pol
              branch-costs: costs))
            (rank-counterfactual-read-discriminators
             nodes all-muts hyps branches
             observations: all-obs
             reseals: all-reseals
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

;;; Unified hypothesis / observation / counterfactual-fork RPC dispatcher
;;; invoked from `org-workspace-rpc.ss` inside a single SQLite WAL lifecycle.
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
                      (else
                       (error "Unknown workspace hypothesis RPC command" cmd)))))
         jtbl)
       (finally (durable-trunk-close! j))))))
