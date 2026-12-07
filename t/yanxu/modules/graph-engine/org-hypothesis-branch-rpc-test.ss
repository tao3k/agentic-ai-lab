;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Fail-Closed JSON-Lines RPC Suite for ASCENT Competing-Hypotheses
;;; Multi-Branch Security Inference Matrix
;;; (`org-hypothesis-branch-rpc-test.ss`, Lean 4 Slice 77 / Stage 18).

(import :std/test
        (only-in :std/encoding/json
                 json->string string->json
                 make-JSONReadOptions current-json-read-options)
        (only-in :std/list/list find)
        (only-in :tao3k/agentic-ai-lab/modules/graph-engine/features/sqlite-turso/org-workspace-host
                 org-workspace-host-handle-json-request))

(export org-hypothesis-branch-rpc-test)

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

(def (send-rpc tbl)
  (let-values (((stop? raw) (org-workspace-host-handle-json-request (json->string tbl))))
    (values stop? (parse-json-obj raw))))

(def (make-sample-req (retract-root? #f) (claims-exhaustive? #t) (missing-a 0) (fit-a 5) (max-branches 16))
  (list->hash-table
   (list
    (cons "id" "req-hyp-1")
    (cons "command" "evaluate-hypothesis-branches")
    (cons "policy"
          (list->hash-table
           (list (cons "max_branches" max-branches)
                 (cons "claims_exhaustive" claims-exhaustive?)
                 (cons "omitted_hypothesis_ids" '()))))
    (cons "evidence_nodes"
          (list
           (list->hash-table
            (list (cons "evidence_id" "ev-root")
                  (cons "premise_ids" '())
                  (cons "retracted" retract-root?)
                  (cons "strong" #t)
                  (cons "fresh" #t)))
           (list->hash-table
            (list (cons "evidence_id" "ev-derived")
                  (cons "premise_ids" '("ev-root"))
                  (cons "retracted" #f)
                  (cons "strong" #t)
                  (cons "fresh" #t)))
           (list->hash-table
            (list (cons "evidence_id" "ev-indep")
                  (cons "premise_ids" '())
                  (cons "retracted" #f)
                  (cons "strong" #t)
                  (cons "fresh" #t)))
           (list->hash-table
            (list (cons "evidence_id" "ev-weak-contra")
                  (cons "premise_ids" '())
                  (cons "retracted" #f)
                  (cons "strong" #f)
                  (cons "fresh" #t)))
           (list->hash-table
            (list (cons "evidence_id" "ev-strong-contra")
                  (cons "premise_ids" '())
                  (cons "retracted" #f)
                  (cons "strong" #t)
                  (cons "fresh" #t)))))
    (cons "hypotheses"
          (list
           (list->hash-table
            (list (cons "hypothesis_id" "H1")
                  (cons "claim" "CI key leaked")
                  (cons "supporting_evidence_ids" '("ev-derived"))
                  (cons "contradicting_evidence_ids" '("ev-weak-contra"))
                  (cons "open_questions" '("Check KMS rotation"))
                  (cons "missing_claim_count" missing-a)
                  (cons "model_fit_score" fit-a)))
           (list->hash-table
            (list (cons "hypothesis_id" "H2")
                  (cons "claim" "IAM policy drift")
                  (cons "supporting_evidence_ids" '("ev-indep"))
                  (cons "contradicting_evidence_ids" '())
                  (cons "open_questions" '("Inspect Terraform plan"))
                  (cons "missing_claim_count" 2)
                  (cons "model_fit_score" 15)))
           (list->hash-table
            (list (cons "hypothesis_id" "H3")
                  (cons "claim" "Refuted console login")
                  (cons "supporting_evidence_ids" '("ev-indep"))
                  (cons "contradicting_evidence_ids" '("ev-strong-contra"))
                  (cons "open_questions" '("Verify MFA logs"))
                  (cons "missing_claim_count" 0)
                  (cons "model_fit_score" 99)))))
    (cons "branches"
          (list
           (list->hash-table
            (list (cons "branch_id" "B1-probe")
                  (cons "question" "Inspect KMS IP attribution")
                  (cons "proposer" "investigator-1")
                  (cons "branch_kind" "read-discriminator")
                  (cons "evidence_refs" '("ev-indep"))
                  (cons "predicted_observations"
                        (list->hash-table
                         (list (cons "H1" "external-ip")
                               (cons "H2" "ci-ip")
                               (cons "H3" "console-ip"))))
                  (cons "cell_impacts"
                        (list->hash-table
                         (list (cons "H1" "benign-observation")
                               (cons "H2" "benign-observation")
                               (cons "H3" "benign-observation"))))))
           (list->hash-table
            (list (cons "branch_id" "B2-quarantine")
                  (cons "question" "Isolate staging replica")
                  (cons "proposer" "agent-1")
                  (cons "branch_kind" "destructive-remediation")
                  (cons "evidence_refs" '("ev-indep"))
                  (cons "predicted_observations"
                        (list->hash-table
                         (list (cons "H1" "isolated")
                               (cons "H2" "isolated")
                               (cons "H3" "isolated"))))
                  (cons "cell_impacts"
                        (list->hash-table
                         (list (cons "H1" "benign-observation")
                               (cons "H2" "benign-observation")
                               (cons "H3" "destructive-under-alternative")))))))))))

(def org-hypothesis-branch-rpc-test
  (test-suite "Org-Context JSON RPC Competing-Hypotheses Branch Matrix (Slice 77 / Stage 18)"

    (test-case "evaluate-hypothesis-branches preserves competing hypotheses, heuristic invariance, and zero authority"
      (let-values (((stop1 f1) (send-rpc (make-sample-req #f #t 0 5 16)))
                   ((stop2 f2) (send-rpc (make-sample-req #f #t 77 999 16)))
                   ((stop3 f3) (send-rpc (make-sample-req #t #t 0 5 16))))
        (check stop1 => #f)
        (check (hash-ref f1 "ok") => #t)
        (check (hash-ref f1 "exit_code") => 0)
        (let ((r1 (hash-ref f1 "result"))
              (r2 (hash-ref f2 "result"))
              (r3 (hash-ref f3 "result")))
          (check (hash-ref r1 "cell_count") => 6)
          (check (hash-ref r1 "surviving_hypothesis_ids") => '("H1" "H2"))
          (check (hash-ref r1 "contradicted_hypothesis_ids") => '("H3"))
          (check (hash-ref r1 "favored_path_collapsed") => #f)
          (check (hash-ref r1 "missing_claim_likelihood_inferred") => #f)
          (check (hash-ref r1 "evidence_authenticated") => #f)
          (check (hash-ref r1 "attribution_established") => #f)
          (check (hash-ref r1 "tool_execution_granted") => #f)
          (check (hash-ref r1 "action_authorized") => #f)
          (check (hash-ref r1 "runtime_executed") => #f)
          ;; Perturbing missing_claim_count and model_fit_score leaves digest identical
          (check (hash-ref r1 "semantic_digest") => (hash-ref r2 "semantic_digest"))
          ;; Retracting ev-root transitively invalidates ev-derived and H1, preserving H2
          (check (hash-ref r3 "invalidated_evidence_ids") => '("ev-derived" "ev-root"))
          (check (hash-ref r3 "lineage_invalidated_hypothesis_ids") => '("H1"))
          (check (hash-ref r3 "surviving_hypothesis_ids") => '("H2"))
          (let ((b2-clean (find (lambda (v) (equal? (hash-ref v "branch_id") "B2-quarantine"))
                                (hash-ref r1 "branch_verdicts")))
                (b2-stale (find (lambda (v) (equal? (hash-ref v "branch_id") "B2-quarantine"))
                                (hash-ref r3 "branch_verdicts"))))
            (check (hash-ref b2-clean "destructive_admissible") => #t)
            (check (hash-ref b2-clean "action_authorized") => #f)
            (check (hash-ref b2-stale "lineage_blocked") => #t)
            (check (hash-ref b2-stale "destructive_admissible") => #f)))))

    (test-case "fail-closed RPC rejects over-cap branches and unknown branch_kind or cell_impact"
      ;; Over-cap branches (max_branches = 1, 2 branches provided)
      (let-values (((_ f-cap) (send-rpc (make-sample-req #f #t 0 5 1))))
        (check (hash-ref f-cap "ok") => #f)
        (check (hash-ref f-cap "action_authorized") => #f))
      ;; Unknown branch_kind
      (let* ((bad-kind (make-sample-req))
             (b0 (car (hash-ref bad-kind "branches"))))
        (hash-put! b0 "branch_kind" "auto-execute-exploit")
        (let-values (((_ f-kind) (send-rpc bad-kind)))
          (check (hash-ref f-kind "ok") => #f)
          (check (hash-ref f-kind "action_authorized") => #f)))
      ;; Unknown cell_impact
      (let* ((bad-imp (make-sample-req))
             (b0 (car (hash-ref bad-imp "branches"))))
        (hash-put! (hash-ref b0 "cell_impacts") "H1" "trust-me-bro")
        (let-values (((_ f-imp) (send-rpc bad-imp)))
          (check (hash-ref f-imp "ok") => #f)
          (check (hash-ref f-imp "action_authorized") => #f))))

    (test-case "workspace-evaluate-hypotheses projects durable SQLite WAL mutations and ranks read-only discriminators (Slice 78 / Stage 19)"
      (let* ((tmp-dir (path-expand
                       (string-append "org-hyp-wal-" (number->string (##os-getpid)))
                       (getenv "TMPDIR" "/tmp")))
             (db-path (path-expand "journal.db" tmp-dir))
             (entry-path "index.org"))
        (delete-tree! tmp-dir)
        (create-directory* tmp-dir)
        (try
         (let ((make-ws-req
                (lambda (qvt qkt)
                  (let ((base (make-sample-req #f #t 0 5 16)))
                    (hash-put! base "id" "req-ws-hyp-1")
                    (hash-put! base "command" "workspace-evaluate-hypotheses")
                    (hash-put! base "entry_path" entry-path)
                    (hash-put! base "journal_db" db-path)
                    (hash-put! base "query_valid_time" qvt)
                    (hash-put! base "query_knowledge_time" qkt)
                    (hash-put! base "evidence_seals"
                               (list
                                (list->hash-table
                                 (list (cons "evidence_id" "ev-root")
                                       (cons "subject_identity" "subj:root-log")
                                       (cons "sealed_valid_time" 100)
                                       (cons "sealed_knowledge_time" 100)))
                                (list->hash-table
                                 (list (cons "evidence_id" "ev-derived")
                                       (cons "subject_identity" "subj:derived")
                                       (cons "sealed_valid_time" 100)
                                       (cons "sealed_knowledge_time" 100)))
                                (list->hash-table
                                 (list (cons "evidence_id" "ev-indep")
                                       (cons "subject_identity" "subj:indep")
                                       (cons "sealed_valid_time" 100)
                                       (cons "sealed_knowledge_time" 100)))
                                (list->hash-table
                                 (list (cons "evidence_id" "ev-contra-strong")
                                       (cons "subject_identity" "subj:contra")
                                       (cons "sealed_valid_time" 100)
                                       (cons "sealed_knowledge_time" 100)))))
                    (hash-put! base "branch_costs"
                               (list->hash-table
                                (list (cons "B1-probe" 4)
                                      (cons "B2-quarantine" 0))))
                    base))))
           ;; 1. Clean WAL -> only read-discriminator B1-probe ranked; B2-quarantine NEVER ranked
           (let-values (((_ f-clean) (send-rpc (make-ws-req 200 200))))
             (check (hash-ref f-clean "ok") => #t)
             (let* ((res (hash-ref f-clean "result"))
                    (rdisc (hash-ref res "read_discriminators"))
                    (mat (hash-ref res "matrix")))
               (check (hash-ref res "reopened_evidence_ids") => '())
               (check (hash-ref res "invalidating_mutation_ids") => '())
               (check (hash-ref res "destructive_ranked") => #f)
               (check (hash-ref res "favored_path_collapsed") => #f)
               (check (hash-ref res "missing_claim_likelihood_inferred") => #f)
               (check (hash-ref res "evidence_authenticated") => #f)
               (check (hash-ref res "attribution_established") => #f)
               (check (hash-ref res "tool_execution_granted") => #f)
               (check (hash-ref res "action_authorized") => #f)
               (check (hash-ref res "runtime_executed") => #f)
               (check (map (lambda (c) (hash-ref c "branch_id")) rdisc) => '("B1-probe"))
               (check (hash-ref (car rdisc) "observation_cost") => 4)
               (check (hash-ref (car rdisc) "branch_kind") => "read-discriminator")
               (check (hash-ref (car rdisc) "action_authorized") => #f)
               (check (hash-ref mat "surviving_hypothesis_ids") => '("H1" "H2"))))
           ;; 2. Record durable bitemporal WAL mutation on subj:root-log at (vt=150, kt=160)
           (let-values (((_ f-mut)
                         (send-rpc
                          (list->hash-table
                           (list (cons "id" "req-rec-mut")
                                 (cons "command" "record-mutation")
                                 (cons "workspace_root" tmp-dir)
                                 (cons "entry_path" entry-path)
                                 (cons "journal_db" db-path)
                                 (cons "mutation_id" "mut:root-log-tampered")
                                 (cons "subject" "subj:root-log")
                                 (cons "valid_time" 150)
                                 (cons "knowledge_time" 160))))))
             (check (hash-ref f-mut "ok") => #t))
           ;; 3. Re-evaluate from durable WAL -> ev-root reopened, ev-derived & H1 transitively invalidated, H2 survives!
           (let-values (((_ f-dirty) (send-rpc (make-ws-req 200 200))))
             (check (hash-ref f-dirty "ok") => #t)
             (let* ((res (hash-ref f-dirty "result"))
                    (mat (hash-ref res "matrix")))
               (check (hash-ref res "journal_mutation_count") => 1)
               (check (hash-ref res "reopened_evidence_ids") => '("ev-root"))
               (check (hash-ref res "invalidating_mutation_ids") => '("mut:root-log-tampered"))
               (check (hash-ref mat "invalidated_evidence_ids") => '("ev-derived" "ev-root"))
               (check (hash-ref mat "lineage_invalidated_hypothesis_ids") => '("H1"))
               (check (hash-ref mat "surviving_hypothesis_ids") => '("H2"))
               (check (hash-ref res "read_discriminators") => '())
               (let ((b2 (find (lambda (v) (equal? (hash-ref v "branch_id") "B2-quarantine"))
                               (hash-ref mat "branch_verdicts"))))
                 (check (hash-ref b2 "lineage_blocked") => #t)
                 (check (hash-ref b2 "destructive_admissible") => #f))))
           ;; 4. Fail-closed on negative branch_costs
           (let ((bad-cost (make-ws-req 200 200)))
             (hash-put! bad-cost "branch_costs" (list->hash-table (list (cons "B1-probe" -1))))
             (let-values (((_ f-bad) (send-rpc bad-cost)))
               (check (hash-ref f-bad "ok") => #f)
               (check (hash-ref f-bad "action_authorized") => #f))))
         (finally
          (delete-tree! tmp-dir)))))))
