;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Fail-Closed JSON-Lines WAL RPC Suite for Adaptive Multi-Step Decision Tree
;;; Cursor Advancement & Bitemporal / Unexpected-Outcome / Conflict Re-Planning
;;; (`org-hypothesis-cursor-rpc-test.ss`, Lean 4 Slice 83 / Stage 24).

(import :std/test
        (only-in :std/encoding/json
                 json->string string->json
                 make-JSONReadOptions current-json-read-options)
        (only-in :tao3k/agentic-ai-lab/modules/graph-engine/features/sqlite-turso/adapter
                 durable-trunk-open
                 durable-trunk-close!)
        (only-in :tao3k/agentic-ai-lab/modules/graph-engine/features/sqlite-turso/org-workspace-host
                 make-org-workspace-session-cache
                 load-journal-causal-events
                 load-journal-entry-mutations
                 load-journal-entry-observations
                 load-journal-entry-evidence-reseals
                 load-journal-entry-conflict-adjudications
                 org-workspace-host-handle-json-request))

(export org-hypothesis-cursor-rpc-test)

(def (delete-tree! path)
  (when (file-exists? path #f)
    (let ((kind (file-info-type (file-info path #f))))
      (if (eq? kind 'directory)
        (begin
          (for-each (lambda (name) (delete-tree! (path-expand name path)))
                    (directory-files path))
          (delete-directory path))
        (delete-file path)))))

(def (parse-json-obj (s : :string))
  (parameterize ((current-json-read-options (make-JSONReadOptions object-as-hash: #t)))
    (string->json s)))

(def (jstr alist)
  (json->string (list->hash-table alist)))

(def (wal-counts db-path entry-path)
  (let ((j (durable-trunk-open db-path)))
    (try
     (list (length (load-journal-causal-events j entry-path))
           (length (load-journal-entry-mutations j entry-path))
           (length (load-journal-entry-observations j entry-path))
           (length (load-journal-entry-evidence-reseals j entry-path))
           (length (load-journal-entry-conflict-adjudications j entry-path)))
     (finally (durable-trunk-close! j)))))

(def (base-model-alist)
  (list
   (cons "evidence_nodes"
         (list (list->hash-table '(("evidence_id" . "ev-1") ("strong" . #t) ("fresh" . #t)))
               (list->hash-table '(("evidence_id" . "ev-2") ("strong" . #t) ("fresh" . #t)))
               (list->hash-table '(("evidence_id" . "ev-3") ("strong" . #t) ("fresh" . #t)))))
   (cons "evidence_seals"
         (list (list->hash-table '(("evidence_id" . "ev-1") ("subject_identity" . "ev-1")
                                   ("sealed_valid_time" . 100) ("sealed_knowledge_time" . 100)))
               (list->hash-table '(("evidence_id" . "ev-2") ("subject_identity" . "ev-2")
                                   ("sealed_valid_time" . 100) ("sealed_knowledge_time" . 100)))
               (list->hash-table '(("evidence_id" . "ev-3") ("subject_identity" . "ev-3")
                                   ("sealed_valid_time" . 100) ("sealed_knowledge_time" . 100)))))
   (cons "hypotheses"
         (list (list->hash-table '(("hypothesis_id" . "hyp-1") ("claim" . "Spoofed proxy JWT")
                                   ("supporting_evidence_ids" . ("ev-1"))
                                   ("missing_claim_count" . 1) ("model_fit_score" . 99)))
               (list->hash-table '(("hypothesis_id" . "hyp-2") ("claim" . "Stale JWKS key rotation")
                                   ("supporting_evidence_ids" . ("ev-2"))
                                   ("missing_claim_count" . 7) ("model_fit_score" . 12)))
               (list->hash-table '(("hypothesis_id" . "hyp-3") ("claim" . "Connection pool saturation")
                                   ("supporting_evidence_ids" . ("ev-3"))
                                   ("missing_claim_count" . 3) ("model_fit_score" . 45)))))
   (cons "branches"
         (list (list->hash-table
                (list (cons "branch_id" "br-1-tls")
                      (cons "question" "Check TLS SNI / proxy hop header")
                      (cons "proposer" "investigator")
                      (cons "branch_kind" "read-discriminator")
                      (cons "evidence_refs" '("ev-1"))
                      (cons "predicted_observations"
                            (list->hash-table '(("hyp-1" . "proxy-hop")
                                                ("hyp-2" . "proxy-hop")
                                                ("hyp-3" . "direct-db"))))
                      (cons "cell_impacts"
                            (list->hash-table '(("hyp-1" . "benign-observation")
                                                ("hyp-2" . "benign-observation")
                                                ("hyp-3" . "benign-observation"))))))
               (list->hash-table
                (list (cons "branch_id" "br-2-jwks")
                      (cons "question" "Verify JWKS kid cache digest")
                      (cons "proposer" "investigator")
                      (cons "branch_kind" "read-discriminator")
                      (cons "evidence_refs" '("ev-2"))
                      (cons "predicted_observations"
                            (list->hash-table '(("hyp-1" . "kid-forged")
                                                ("hyp-2" . "kid-rotated")
                                                ("hyp-3" . "kid-rotated"))))
                      (cons "cell_impacts"
                            (list->hash-table '(("hyp-1" . "benign-observation")
                                                ("hyp-2" . "benign-observation")
                                                ("hyp-3" . "benign-observation"))))))
               (list->hash-table
                (list (cons "branch_id" "br-destr-flush")
                      (cons "question" "Force flush auth keys")
                      (cons "proposer" "agent")
                      (cons "branch_kind" "destructive-remediation")
                      (cons "evidence_refs" '("ev-1"))
                      (cons "predicted_observations"
                            (list->hash-table '(("hyp-1" . "s1")
                                                ("hyp-2" . "s2")
                                                ("hyp-3" . "s3"))))
                      (cons "cell_impacts"
                            (list->hash-table '(("hyp-1" . "destructive-under-alternative")
                                                ("hyp-2" . "destructive-under-alternative")
                                                ("hyp-3" . "destructive-under-alternative"))))))))
   (cons "branch_costs"
         (list->hash-table '(("br-1-tls" . 1) ("br-2-jwks" . 2) ("br-destr-flush" . 1))))))

(def org-hypothesis-cursor-rpc-test
  (test-suite "org-hypothesis-cursor-rpc (Lean 4 Slice 83 / Stage 24)"
    (test-case "Fast-path on-track -> converged cursor walk, fail-closed replans, zero WAL mutation, Zone-1 zero-drift"
      (let* ((tmp-dir (string-append (getenv "TMPDIR" "/tmp")
                                     "/org-hyp-cursor-rpc-test-"
                                     (number->string (inexact->exact (floor (time->seconds (current-time)))))
                                     "-" (number->string (random-integer 100000))))
             (entry-path "case.org")
             (entry-abs (path-expand entry-path tmp-dir))
             (db-path (path-expand "journal.sqlite" tmp-dir))
             (cache (make-org-workspace-session-cache)))
        (create-directory tmp-dir)
        (try
         (call-with-output-file entry-abs
           (lambda (p)
             (display ":PROPERTIES:\n:ID: doc-cursor-case\n:CONTRACT_ID: context.governance.rules.v1\n:CONTRACT_REVISION: 1\n:PROJECT_ID: agentic-ai-lab\n:END:\n#+title: Cursor Governance Case\n\n* TODO Inspect incident evidence\n:PROPERTIES:\n:ID: ob-cursor-1\n:OBLIGATION_KIND: gate\n:REQUIRED_EVIDENCE: ev-1\n:MIN_TRUST_ROLE: observed-fact\n:DISCLOSURE_FLOOR: 2\n:END:\nBaseline incident workspace.\n" p)))
         ;; Turn 0: plan initial depth-2 read-discriminator decision tree
         (let* ((plan-req
                 (append (list (cons "id" "s24-plan-0")
                               (cons "command" "workspace-plan-discriminator-tree")
                               (cons "workspace_root" tmp-dir)
                               (cons "entry_path" entry-path)
                               (cons "journal_db" db-path)
                               (cons "query_valid_time" 120)
                               (cons "query_knowledge_time" 120)
                               (cons "max_depth" 2))
                         (base-model-alist)))
                (plan-res
                 (let-values (((_q r) (org-workspace-host-handle-json-request
                                       (jstr plan-req) session-cache: cache)))
                   (let ((f (parse-json-obj r)))
                     (check (hash-ref f "ok") => #t)
                     (hash-ref f "result"))))
                (z1-baseline (hash-ref plan-res "zone1_prefix_digest")))
           (check (hash-ref plan-res "wal_mutated") => #f)
           (check (hash-ref plan-res "recommended_first_branch_id") => "br-1-tls")
           (check (hash-ref plan-res "tree_depth") => 2)
           (check (hash-ref plan-res "invalidated_evidence_ids") => '())
           (check (wal-counts db-path entry-path) => '(0 0 0 0 0))

           ;; Turn 1: record br-1-tls = proxy-hop in SQLite WAL
           (let-values (((_q r)
                         (org-workspace-host-handle-json-request
                          (jstr (list (cons "id" "s24-obs-1")
                                      (cons "command" "workspace-record-observation")
                                      (cons "entry_path" entry-path)
                                      (cons "journal_db" db-path)
                                      (cons "observation_id" "obs:cursor-1")
                                      (cons "branch_id" "br-1-tls")
                                      (cons "branch_kind" "read-discriminator")
                                      (cons "evidence_id" "ev:cursor-1")
                                      (cons "observed_value" "proxy-hop")
                                      (cons "proposer_role" "observed-fact")
                                      (cons "observed_valid_time" 121)
                                      (cons "observed_knowledge_time" 121)
                                      (cons "requested_strong_witness" #t))))))
             (check (hash-ref (parse-json-obj r) "ok") => #t))

           ;; Advance cursor: O(depth) fast-path -> on-track, depth 2 -> 1, zero WAL mutation
           (let* ((counts-before-c1 (wal-counts db-path entry-path))
                  (c1-req
                   (append (list (cons "id" "s24-cur-1")
                                 (cons "command" "workspace-advance-discriminator-tree")
                                 (cons "workspace_root" tmp-dir)
                                 (cons "entry_path" entry-path)
                                 (cons "journal_db" db-path)
                                 (cons "query_valid_time" 125)
                                 (cons "query_knowledge_time" 125)
                                 (cons "prior_plan" plan-res))
                           (base-model-alist)))
                  (c1-res
                   (let-values (((_q r) (org-workspace-host-handle-json-request
                                         (jstr c1-req) session-cache: cache)))
                     (let ((f (parse-json-obj r)))
                       (check (hash-ref f "ok") => #t)
                       (hash-ref f "result")))))
             (check (hash-ref c1-res "status") => "on-track")
             (check (hash-ref c1-res "fast_path_hit") => #t)
             (check (hash-ref c1-res "replan_executed") => #f)
             (check (hash-ref c1-res "walked_step_count") => 1)
             (check (hash-ref c1-res "remaining_depth") => 1)
             (check (hash-ref c1-res "recommended_next_branch_id") => "br-2-jwks")
             (check (hash-ref c1-res "remaining_surviving_hypothesis_ids") => '("hyp-1" "hyp-2"))
             (check (hash-ref c1-res "wal_mutated") => #f)
             (check (hash-ref c1-res "zone1_prefix_digest") => z1-baseline)
             (check (hash-ref c1-res "action_authorized") => #f)
             (check (hash-ref c1-res "destructive_auto_authorized") => #f)
             (check (wal-counts db-path entry-path) => counts-before-c1))

           ;; Adversarial A: bitemporal lineage drift via extra_mutations reopening ev-1
           (let* ((drift-req
                   (append (list (cons "id" "s24-drift")
                                 (cons "command" "workspace-advance-discriminator-tree")
                                 (cons "workspace_root" tmp-dir)
                                 (cons "entry_path" entry-path)
                                 (cons "journal_db" db-path)
                                 (cons "query_valid_time" 125)
                                 (cons "query_knowledge_time" 125)
                                 (cons "prior_plan" plan-res)
                                 (cons "extra_mutations"
                                       (list (list->hash-table
                                              '(("mutation_id" . "mut-reopen-ev1")
                                                ("subject" . "ev-1")
                                                ("valid_time" . 95)
                                                ("knowledge_time" . 115))))))
                           (base-model-alist)))
                  (drift-res
                   (let-values (((_q r) (org-workspace-host-handle-json-request
                                         (jstr drift-req) session-cache: cache)))
                     (let ((f (parse-json-obj r)))
                       (check (hash-ref f "ok") => #t)
                       (hash-ref f "result")))))
             (check (hash-ref drift-res "status") => "replan-required")
             (check (if (member "bitemporal-lineage-drift" (hash-ref drift-res "replan_reasons")) #t #f) => #t)
             (check (hash-ref drift-res "fast_path_hit") => #f)
             (check (hash-ref drift-res "replan_executed") => #t)
             (check (hash-ref drift-res "live_invalidated_evidence_ids") => '("ev-1"))
             (check (hash-ref drift-res "all_nodes_read_discriminators") => #t)
             (check (hash-ref drift-res "zone1_prefix_digest") => z1-baseline)
             (check (hash-ref drift-res "wal_mutated") => #f))

           ;; Adversarial B: stale plan digest triggers fail-closed replan-required
           (let* ((stale-req
                   (append (list (cons "id" "s24-stale")
                                 (cons "command" "workspace-advance-discriminator-tree")
                                 (cons "workspace_root" tmp-dir)
                                 (cons "entry_path" entry-path)
                                 (cons "journal_db" db-path)
                                 (cons "query_valid_time" 125)
                                 (cons "query_knowledge_time" 125)
                                 (cons "prior_plan" plan-res)
                                 (cons "expected_prior_plan_digest" "sha256:stale-digest"))
                           (base-model-alist)))
                  (stale-res
                   (let-values (((_q r) (org-workspace-host-handle-json-request
                                         (jstr stale-req) session-cache: cache)))
                     (let ((f (parse-json-obj r)))
                       (check (hash-ref f "ok") => #t)
                       (hash-ref f "result")))))
             (check (hash-ref stale-res "status") => "replan-required")
             (check (if (member "stale-plan-digest" (hash-ref stale-res "replan_reasons")) #t #f) => #t)
             (check (hash-ref stale-res "replan_executed") => #t))

           ;; Adversarial C: unexpected inline outcome on br-2-jwks -> replan-required
           (let* ((unexp-req
                   (append (list (cons "id" "s24-unexp")
                                 (cons "command" "workspace-advance-discriminator-tree")
                                 (cons "workspace_root" tmp-dir)
                                 (cons "entry_path" entry-path)
                                 (cons "journal_db" db-path)
                                 (cons "query_valid_time" 125)
                                 (cons "query_knowledge_time" 125)
                                 (cons "prior_plan" plan-res)
                                 (cons "observations"
                                       (list (list->hash-table
                                              '(("observation_id" . "obs:unexp-2")
                                                ("branch_id" . "br-2-jwks")
                                                ("branch_kind" . "read-discriminator")
                                                ("evidence_id" . "ev:unexp-2")
                                                ("observed_value" . "unmodeled-anomaly")
                                                ("proposer_role" . "observed-fact")
                                                ("observed_valid_time" . 122)
                                                ("observed_knowledge_time" . 122)
                                                ("requested_strong_witness" . #t))))))
                           (base-model-alist)))
                  (unexp-res
                   (let-values (((_q r) (org-workspace-host-handle-json-request
                                         (jstr unexp-req) session-cache: cache)))
                     (let ((f (parse-json-obj r)))
                       (check (hash-ref f "ok") => #t)
                       (hash-ref f "result")))))
             (check (hash-ref unexp-res "status") => "replan-required")
             (check (if (member "unexpected-outcome" (hash-ref unexp-res "replan_reasons")) #t #f) => #t)
             (check (hash-ref unexp-res "replan_executed") => #t))

           ;; Adversarial D: tampered destructive node inside prior_plan -> rejected fail-closed!
           (let* ((bad-root (list->hash-table
                             '(("node_kind" . "branch")
                               ("branch_id" . "br-destr-flush")
                               ("branch_kind" . "destructive-remediation")
                               ("depth" . 1)
                               ("children" . ()))))
                  (bad-plan (list->hash-table
                             (list (cons "root_node" bad-root)
                                   (cons "semantic_digest" "sha256:tampered"))))
                  (bad-req
                   (append (list (cons "id" "s24-tampered")
                                 (cons "command" "workspace-advance-discriminator-tree")
                                 (cons "entry_path" entry-path)
                                 (cons "journal_db" db-path)
                                 (cons "prior_plan" bad-plan))
                           (base-model-alist))))
             (let-values (((_q r) (org-workspace-host-handle-json-request
                                   (jstr bad-req) session-cache: cache)))
               (check (hash-ref (parse-json-obj r) "ok") => #f)))

           ;; Turn 2: record br-2-jwks = kid-forged in WAL -> converges to unique hyp-1 (STILL non-authoritative!)
           (let-values (((_q r)
                         (org-workspace-host-handle-json-request
                          (jstr (list (cons "id" "s24-obs-2")
                                      (cons "command" "workspace-record-observation")
                                      (cons "entry_path" entry-path)
                                      (cons "journal_db" db-path)
                                      (cons "observation_id" "obs:cursor-2")
                                      (cons "branch_id" "br-2-jwks")
                                      (cons "branch_kind" "read-discriminator")
                                      (cons "evidence_id" "ev:cursor-2")
                                      (cons "observed_value" "kid-forged")
                                      (cons "proposer_role" "observed-fact")
                                      (cons "observed_valid_time" 122)
                                      (cons "observed_knowledge_time" 122)
                                      (cons "requested_strong_witness" #t))))))
             (check (hash-ref (parse-json-obj r) "ok") => #t))

           (let* ((counts-before-c2 (wal-counts db-path entry-path))
                  (c2-req
                   (append (list (cons "id" "s24-cur-2")
                                 (cons "command" "workspace-advance-discriminator-tree")
                                 (cons "workspace_root" tmp-dir)
                                 (cons "entry_path" entry-path)
                                 (cons "journal_db" db-path)
                                 (cons "query_valid_time" 125)
                                 (cons "query_knowledge_time" 125)
                                 (cons "prior_plan" plan-res))
                           (base-model-alist)))
                  (c2-res
                   (let-values (((_q r) (org-workspace-host-handle-json-request
                                         (jstr c2-req) session-cache: cache)))
                     (let ((f (parse-json-obj r)))
                       (check (hash-ref f "ok") => #t)
                       (hash-ref f "result")))))
             (check (hash-ref c2-res "status") => "converged")
             (check (hash-ref c2-res "fast_path_hit") => #t)
             (check (hash-ref c2-res "replan_executed") => #f)
             (check (hash-ref c2-res "walked_step_count") => 2)
             (check (hash-ref c2-res "remaining_depth") => 0)
             (check (hash-ref c2-res "recommended_next_branch_id") => "")
             (check (hash-ref c2-res "remaining_surviving_hypothesis_ids") => '("hyp-1"))
             (check (hash-ref c2-res "remaining_surviving_count") => 1)
             (check (hash-ref c2-res "wal_mutated") => #f)
             (check (hash-ref c2-res "zone1_prefix_digest") => z1-baseline)
             (check (hash-ref c2-res "action_authorized") => #f)
             (check (hash-ref c2-res "destructive_auto_authorized") => #f)
             (check (hash-ref c2-res "tool_execution_granted") => #f)
             (check (wal-counts db-path entry-path) => counts-before-c2)))
         (finally
          (delete-tree! tmp-dir)))))))
