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
          (check (hash-ref f-imp "action_authorized") => #f))))))
