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
        (only-in :tao3k/agentic-ai-lab/modules/graph-engine/features/sqlite-turso/adapter
                 durable-trunk-open
                 durable-trunk-close!)
        (only-in :tao3k/agentic-ai-lab/modules/graph-engine/features/sqlite-turso/org-workspace-host
                 make-org-workspace-session-cache
                 load-journal-causal-events
                 load-journal-entry-observations
                 load-journal-entry-evidence-reseals
                 load-journal-entry-conflict-adjudications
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
          (delete-tree! tmp-dir)))))

    (test-case "Stage 20 persistent JSONL RPC workspace-hypothesis-turn-packet keeps Zone-1 zero-drift across WAL L3 escalation"
      (let* ((tmp-dir (string-append (getenv "TMPDIR" "/tmp")
                                     "/org-hyp-tp-rpc-test-"
                                     (number->string (##os-getpid))))
             (entry-path "work.org")
             (entry-abs (string-append tmp-dir "/" entry-path))
             (db-path (string-append tmp-dir "/journal.sqlite"))
             (cache (make-org-workspace-session-cache)))
        (when (file-exists? tmp-dir) (delete-tree! tmp-dir))
        (create-directory* tmp-dir)
        (try
         (call-with-output-file entry-abs
           (lambda (p)
             (display ":PROPERTIES:\n:ID: doc-work\n:CONTRACT_ID: context.governance.rules.v1\n:CONTRACT_REVISION: 1\n:PROJECT_ID: agentic-ai-lab\n:END:\n#+title: Hypothesis Turn Packet Workspace\n\n* TODO Verify host log\n:PROPERTIES:\n:ID: ob-host-log\n:OBLIGATION_KIND: gate\n:REQUIRED_EVIDENCE: ev-host\n:MIN_TRUST_ROLE: observed-fact\n:DISCLOSURE_FLOOR: 2\n:END:\nInspect host log.\n" p)))
         (let ((make-tp-req
                (lambda (req-id vt kt (hyp-drills '()))
                  (let ((base (make-sample-req #f #t)))
                    (hash-put! base "id" req-id)
                    (hash-put! base "command" "workspace-hypothesis-turn-packet")
                    (hash-put! base "workspace_root" tmp-dir)
                    (hash-put! base "entry_path" entry-path)
                    (hash-put! base "journal_db" db-path)
                    (hash-put! base "ledger_mode" "journal")
                    (hash-put! base "query_valid_time" vt)
                    (hash-put! base "query_knowledge_time" kt)
                    (hash-put! base "drill_down_hypothesis_ids" hyp-drills)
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
                                (list (cons "B1-probe" 3)
                                      (cons "B2-quarantine" 0))))
                    base))))
           ;; Turn 1: Clean WAL
           (let-values (((_ f-clean)
                         (let-values (((_ resp) (org-workspace-host-handle-json-request
                                                 (json->string (make-tp-req "tp-clean" 200 200))
                                                 session-cache: cache)))
                           (values #f (parse-json-obj resp)))))
             (check (hash-ref f-clean "ok") => #t)
             (let* ((res1 (hash-ref f-clean "result"))
                    (z1-clean (hash-ref res1 "zone1_prefix_digest")))
               (check (> (string-length z1-clean) 10) => #t)
               (check (hash-ref res1 "escalated_l3_hypothesis_ids") => '())
               (check (hash-ref res1 "contested_l2_hypothesis_ids") => '("H1" "H3"))
               (check (hash-ref res1 "folded_l1_hypothesis_ids") => '("H2"))
               (check (map (lambda (c) (hash-ref c "branch_id"))
                           (hash-ref res1 "read_discriminators"))
                      => '("B1-probe"))
               (check (hash-ref res1 "destructive_ranked") => #f)
               (check (hash-ref res1 "favored_path_collapsed") => #f)
               (check (hash-ref res1 "action_authorized") => #f)
               ;; Record durable WAL mutation targeting subj:root-log -> ev-root -> ev-derived -> H1
               (let-values (((_ f-mut) (send-rpc
                                        (list->hash-table
                                         (list (cons "id" "tp-mut")
                                               (cons "command" "record-mutation")
                                               (cons "workspace_root" tmp-dir)
                                               (cons "entry_path" entry-path)
                                               (cons "journal_db" db-path)
                                               (cons "mutation_id" "mut:root-stale")
                                               (cons "subject" "subj:root-log")
                                               (cons "valid_time" 150)
                                               (cons "knowledge_time" 160))))))
                 (check (hash-ref f-mut "ok") => #t))
               ;; Turn 2: Dirty WAL -> Zone-1 prefix digest BIT-FOR-BIT IDENTICAL; ONLY H1 escalates to L3!
               (let-values (((_ resp2) (org-workspace-host-handle-json-request
                                        (json->string (make-tp-req "tp-dirty" 200 200))
                                        session-cache: cache)))
                 (let* ((f-dirty (parse-json-obj resp2))
                        (res2 (hash-ref f-dirty "result")))
                   (check (hash-ref f-dirty "ok") => #t)
                   (check (hash-ref res2 "zone1_prefix_digest") => z1-clean)
                   (check (hash-ref res2 "escalated_l3_hypothesis_ids") => '("H1"))
                   (check (hash-ref res2 "contested_l2_hypothesis_ids") => '("H3"))
                   (check (hash-ref res2 "folded_l1_hypothesis_ids") => '("H2"))
                   (check (hash-ref res2 "reopened_evidence_ids") => '("ev-root"))
                   (check (hash-ref res2 "invalidating_mutation_ids") => '("mut:root-stale"))
                   (check (hash-ref res2 "read_discriminators") => '())
                   (check (hash-ref res2 "action_authorized") => #f)))
               ;; Turn 3: Explicit drill-down on H2 -> H1 & H2 at L3, Zone-1 STILL zero-drift!
               (let-values (((_ resp3) (org-workspace-host-handle-json-request
                                        (json->string (make-tp-req "tp-drill" 200 200 '("H2")))
                                        session-cache: cache)))
                 (let* ((f-drill (parse-json-obj resp3))
                        (res3 (hash-ref f-drill "result")))
                   (check (hash-ref f-drill "ok") => #t)
                   (check (hash-ref res3 "zone1_prefix_digest") => z1-clean)
                   (check (hash-ref res3 "escalated_l3_hypothesis_ids") => '("H1" "H2"))
                   (check (hash-ref res3 "folded_l1_hypothesis_ids") => '())
                   (check (hash-ref res3 "hypothesis_omission_receipt") => '())))
               ;; Turn 4: Fail-closed on invalid ledger_mode
               (let ((bad-req (make-tp-req "tp-bad" 200 200)))
                 (hash-put! bad-req "ledger_mode" "invalid-mode")
                 (let-values (((_ resp-bad) (org-workspace-host-handle-json-request
                                             (json->string bad-req)
                                             session-cache: cache)))
                   (let ((f-bad (parse-json-obj resp-bad)))
                     (check (hash-ref f-bad "ok") => #f)
                     (check (hash-ref f-bad "action_authorized") => #f))))
               ;; Stage 21 / Slice 80: Fail-closed observation & reseal guards over WAL RPC
               (let-values (((_ f-bad-obs-trust)
                             (send-rpc
                              (list->hash-table
                               (list (cons "id" "obs-bad-trust")
                                     (cons "command" "workspace-record-observation")
                                     (cons "entry_path" entry-path)
                                     (cons "journal_db" db-path)
                                     (cons "observation_id" "obs:untrusted")
                                     (cons "branch_id" "B1-probe")
                                     (cons "evidence_id" "ev:obs-untrusted")
                                     (cons "observed_value" "external-ip")
                                     (cons "proposer_role" "model-proposal")
                                     (cons "requested_strong_witness" #t)
                                     (cons "observed_valid_time" 175)
                                     (cons "observed_knowledge_time" 175))))))
                 (check (hash-ref f-bad-obs-trust "ok") => #f)
                 (check (hash-ref f-bad-obs-trust "action_authorized") => #f))
               (let-values (((_ f-bad-obs-dest)
                             (send-rpc
                              (list->hash-table
                               (list (cons "id" "obs-bad-dest")
                                     (cons "command" "workspace-record-observation")
                                     (cons "entry_path" entry-path)
                                     (cons "journal_db" db-path)
                                     (cons "observation_id" "obs:dest")
                                     (cons "branch_id" "B2-quarantine")
                                     (cons "branch_kind" "destructive-remediation")
                                     (cons "evidence_id" "ev:obs-dest")
                                     (cons "observed_value" "isolated")
                                     (cons "proposer_role" "signed-attestation")
                                     (cons "requested_strong_witness" #t)
                                     (cons "observed_valid_time" 175)
                                     (cons "observed_knowledge_time" 175))))))
                 (check (hash-ref f-bad-obs-dest "ok") => #f))
               (let-values (((_ f-bad-rs-back)
                             (send-rpc
                              (list->hash-table
                               (list (cons "id" "rs-bad-back")
                                     (cons "command" "workspace-reseal-evidence")
                                     (cons "entry_path" entry-path)
                                     (cons "journal_db" db-path)
                                     (cons "reseal_id" "rs:backward")
                                     (cons "evidence_id" "ev-root")
                                     (cons "subject_identity" "subj:root-log")
                                     (cons "resealed_valid_time" 80)
                                     (cons "resealed_knowledge_time" 170)
                                     (cons "proposer_role" "observed-fact")
                                     (cons "base_evidence_seals"
                                           (list
                                            (list->hash-table
                                             (list (cons "evidence_id" "ev-root")
                                                   (cons "subject_identity" "subj:root-log")
                                                   (cons "sealed_valid_time" 100)
                                                   (cons "sealed_knowledge_time" 100))))))))))
                 (check (hash-ref f-bad-rs-back "ok") => #f))
               ;; Valid durable WAL evidence re-seal (170 >= 160) + observed-fact observation
               (let-values (((_ f-rs-ok)
                             (send-rpc
                              (list->hash-table
                               (list (cons "id" "rs-ok")
                                     (cons "command" "workspace-reseal-evidence")
                                     (cons "entry_path" entry-path)
                                     (cons "journal_db" db-path)
                                     (cons "reseal_id" "rs:root-1")
                                     (cons "evidence_id" "ev-root")
                                     (cons "subject_identity" "subj:root-log")
                                     (cons "resealed_valid_time" 170)
                                     (cons "resealed_knowledge_time" 170)
                                     (cons "proposer_role" "observed-fact")
                                     (cons "observation_ref" "obs:kms-1")
                                     (cons "base_evidence_seals"
                                           (list
                                            (list->hash-table
                                             (list (cons "evidence_id" "ev-root")
                                                   (cons "subject_identity" "subj:root-log")
                                                   (cons "sealed_valid_time" 100)
                                                   (cons "sealed_knowledge_time" 100))))))))))
                 (check (hash-ref f-rs-ok "ok") => #t)
                 (let ((r (hash-ref f-rs-ok "result")))
                   (check (hash-ref r "recorded") => #t)
                   (check (hash-ref r "changed") => #t)
                   (check (hash-ref r "action_authorized") => #f)))
               (let-values (((_ f-obs-ok)
                             (send-rpc
                              (list->hash-table
                               (list (cons "id" "obs-ok")
                                     (cons "command" "workspace-record-observation")
                                     (cons "entry_path" entry-path)
                                     (cons "journal_db" db-path)
                                     (cons "observation_id" "obs:kms-1")
                                     (cons "branch_id" "B1-probe")
                                     (cons "evidence_id" "ev:obs-kms-1")
                                     (cons "observed_value" "external-ip")
                                     (cons "proposer_role" "observed-fact")
                                     (cons "requested_strong_witness" #t)
                                     (cons "observed_valid_time" 175)
                                     (cons "observed_knowledge_time" 175))))))
                 (check (hash-ref f-obs-ok "ok") => #t)
                 (let ((r (hash-ref f-obs-ok "result")))
                   (check (hash-ref r "recorded") => #t)
                   (check (hash-ref r "changed") => #t)
                   (check (hash-ref r "strong_witness") => #t)
                   (check (hash-ref r "action_authorized") => #f)))
               ;; Turn 5: Converged Two-Zone Turn Packet auto-loads WAL observation & reseal!
               (let-values (((_ resp5) (org-workspace-host-handle-json-request
                                        (json->string (make-tp-req "tp-converged" 200 200))
                                        session-cache: cache)))
                 (let* ((f-conv (parse-json-obj resp5))
                        (res5 (hash-ref f-conv "result"))
                        (cards5 (hash-ref res5 "hypothesis_cards"))
                        (status-of-card
                         (lambda (hid)
                           (let loop ((cs cards5))
                             (cond
                              ((null? cs) "")
                              ((equal? (hash-ref (car cs) "hypothesis_id") hid)
                               (hash-ref (car cs) "status"))
                              (else (loop (cdr cs))))))))
                   (check (hash-ref f-conv "ok") => #t)
                   ;; Zone-1 KV-Prefix BIT-FOR-BIT ZERO-DRIFT across entire closed loop!
                   (check (hash-ref res5 "zone1_prefix_digest") => z1-clean)
                   (check (hash-ref res5 "reopened_evidence_ids") => '())
                   (check (hash-ref res5 "escalated_l3_hypothesis_ids") => '())
                   (check (hash-ref res5 "applied_observation_ids") => '("obs:kms-1"))
                   (check (hash-ref res5 "applied_reseal_ids") => '("rs:root-1"))
                   ;; H1 healed to surviving; H2 contradicted by observed-fact strong witness!
                   (check (status-of-card "H1") => "surviving")
                   (check (status-of-card "H2") => "contradicted-with-witness")
                   (check (status-of-card "H3") => "contradicted-with-witness")
                   (check (length cards5) => 3)
                   (check (hash-ref res5 "favored_path_collapsed") => #f)
                   (check (hash-ref res5 "action_authorized") => #f)))
               ;; Stage 22 / Slice 81: Counterfactual Read-Discriminator Fork &
               ;; Multi-Investigator Concurrent Conflict RPC (ZERO WAL mutation!)
               (let* ((snapshot-wal-counts
                       (lambda ()
                         (let ((j (durable-trunk-open db-path)))
                           (try
                            (list (length (load-journal-causal-events j entry-path))
                                  (length (load-journal-entry-observations j entry-path))
                                  (length (load-journal-entry-evidence-reseals j entry-path)))
                            (finally (durable-trunk-close! j))))))
                      (before-counts (snapshot-wal-counts))
                      (make-cf-req
                       (lambda (req-id target-bid extra-obs)
                         (let ((base (make-tp-req req-id 200 200)))
                           (hash-put! base "command" "workspace-counterfactual-discriminator-fork")
                           (when target-bid
                             (hash-put! base "target_branch_id" target-bid))
                           (when (pair? extra-obs)
                             (hash-put! base "observations" extra-obs))
                           base))))
                 ;; 1. Destructive counterfactual fork rejected fail-closed
                 (let-values (((_ resp-dest)
                               (org-workspace-host-handle-json-request
                                (json->string (make-cf-req "cf-bad-dest" "B2-remediate" '()))
                                session-cache: cache)))
                   (let ((f-dest (parse-json-obj resp-dest)))
                     (check (hash-ref f-dest "ok") => #f)))
                 ;; 2. Ranked counterfactual fork over all clean read-discriminators
                 ;;    with inline conflicting concurrent observations -> quarantined fail-closed!
                 (let* ((conf-obs-1
                         (list->hash-table
                          (list (cons "observation_id" "obs:conc-1")
                                (cons "branch_id" "B1-probe")
                                (cons "evidence_id" "ev:conc-1")
                                (cons "observed_value" "external-ip")
                                (cons "proposer_role" "observed-fact")
                                (cons "observed_valid_time" 180)
                                (cons "observed_knowledge_time" 181)
                                (cons "requested_strong_witness" #t))))
                        (conf-obs-2
                         (list->hash-table
                          (list (cons "observation_id" "obs:conc-2")
                                (cons "branch_id" "B1-probe")
                                (cons "evidence_id" "ev:conc-2")
                                (cons "observed_value" "internal-loopback")
                                (cons "proposer_role" "observed-fact")
                                (cons "observed_valid_time" 180)
                                (cons "observed_knowledge_time" 182)
                                (cons "requested_strong_witness" #t)))))
                   (let-values (((_ resp-cf)
                                 (org-workspace-host-handle-json-request
                                  (json->string (make-cf-req "cf-ok" #f (list conf-obs-1 conf-obs-2)))
                                  session-cache: cache)))
                     (let* ((f-cf (parse-json-obj resp-cf))
                            (res-cf (hash-ref f-cf "result"))
                            (conc (hash-ref res-cf "concurrent_reconciliation"))
                            (sims (hash-ref res-cf "fork_simulations")))
                       (check (hash-ref f-cf "ok") => #t)
                       (check (hash-ref res-cf "replay_scope") => "hypothetical")
                       (check (hash-ref res-cf "wal_mutated") => #f)
                       (check (hash-ref res-cf "destructive_fork_rejected") => #t)
                       (check (hash-ref res-cf "favored_path_collapsed") => #f)
                       (check (hash-ref res-cf "action_authorized") => #f)
                       ;; Zone-1 KV-Prefix bit-for-bit identical!
                       (check (hash-ref res-cf "zone1_prefix_digest") => z1-clean)
                       ;; Both conflicting concurrent observations quarantined fail-closed!
                       (check (hash-ref conc "conflict_free") => #f)
                       (check (hash-ref conc "silent_conflict_overwritten") => #f)
                       (check (hash-ref conc "quarantined_observation_ids")
                              => '("obs:conc-1" "obs:conc-2"))
                       ;; B2-remediate excluded; only B1-probe simulated
                       (check (hash-ref res-cf "recommended_branch_ids") => '("B1-probe"))
                       (check (length sims) => 1)
                       (let ((s0 (car sims)))
                         (check (hash-ref s0 "wal_mutated") => #f)
                         (check (hash-ref s0 "action_authorized") => #f))))
                   ;; 3. Exact SQLite WAL row counts unchanged before vs after counterfactual fork!
                   (check (snapshot-wal-counts) => before-counts)
                   ;; ---------------------------------------------------------
                   ;; Stage 23 / Lean 4 Slice 82: Bounded Decision Tree &
                   ;; Signed-Attestation Conflict Adjudication WAL Ceremony
                   ;; ---------------------------------------------------------
                   (let* ((db2-path (string-append tmp-dir "/stage23-journal.sqlite"))
                          (jstr (lambda (alist) (json->string (list->hash-table alist))))
                          (snapshot-wal-counts-with-adj
                           (lambda ()
                             (let ((j (durable-trunk-open db2-path)))
                               (try
                                (list (length (load-journal-causal-events j entry-path))
                                      (length (load-journal-entry-observations j entry-path))
                                      (length (load-journal-entry-evidence-reseals j entry-path))
                                      (length (load-journal-entry-conflict-adjudications j entry-path)))
                                (finally (durable-trunk-close! j))))))
                          (pre-tree-counts (snapshot-wal-counts-with-adj))
                          (tree-req-base
                           (lambda (max-d)
                             (list (cons "id" "stage23-tree")
                                   (cons "command" "workspace-plan-discriminator-tree")
                                   (cons "workspace_root" tmp-dir)
                                   (cons "entry_path" entry-path)
                                   (cons "journal_db" db2-path)
                                   (cons "query_valid_time" 12)
                                   (cons "query_knowledge_time" 12)
                                   (cons "max_depth" max-d)
                                   (cons "evidence_nodes"
                                         (list (list->hash-table '(("evidence_id" . "ev-1") ("strong" . #t) ("fresh" . #t)))
                                               (list->hash-table '(("evidence_id" . "ev-2") ("strong" . #t) ("fresh" . #t)))))
                                   (cons "evidence_seals"
                                         (list (list->hash-table '(("evidence_id" . "ev-1") ("subject_identity" . "subj-1") ("sealed_valid_time" . 10) ("sealed_knowledge_time" . 10)))
                                               (list->hash-table '(("evidence_id" . "ev-2") ("subject_identity" . "subj-2") ("sealed_valid_time" . 10) ("sealed_knowledge_time" . 10)))))
                                   (cons "hypotheses"
                                         (list (list->hash-table '(("hypothesis_id" . "H1") ("claim" . "C1") ("supporting_evidence_ids" . ("ev-1"))))
                                               (list->hash-table '(("hypothesis_id" . "H2") ("claim" . "C2") ("supporting_evidence_ids" . ("ev-2"))))))
                                   (cons "branches"
                                         (list (list->hash-table
                                                (list (cons "branch_id" "B1-probe")
                                                      (cons "question" "Read probe")
                                                      (cons "proposer" "investigator")
                                                      (cons "branch_kind" "read-discriminator")
                                                      (cons "predicted_observations"
                                                            (list->hash-table '(("H1" . "sig-a") ("H2" . "sig-b"))))))
                                               (list->hash-table
                                                (list (cons "branch_id" "B2-remediate")
                                                      (cons "question" "Destructive reset")
                                                      (cons "proposer" "agent")
                                                      (cons "branch_kind" "destructive-remediation")
                                                      (cons "predicted_observations"
                                                            (list->hash-table '(("H1" . "x") ("H2" . "y"))))))))
                                   (cons "observations"
                                         (list (list->hash-table
                                                '(("observation_id" . "obs:conc-1")
                                                  ("branch_id" . "B1-probe")
                                                  ("branch_kind" . "read-discriminator")
                                                  ("evidence_id" . "ev:conc-1")
                                                  ("observed_value" . "sig-a")
                                                  ("proposer_role" . "observed-fact")
                                                  ("observed_valid_time" . 12)
                                                  ("observed_knowledge_time" . 12)
                                                  ("requested_strong_witness" . #t)))
                                               (list->hash-table
                                                '(("observation_id" . "obs:conc-2")
                                                  ("branch_id" . "B1-probe")
                                                  ("branch_kind" . "read-discriminator")
                                                  ("evidence_id" . "ev:conc-2")
                                                  ("observed_value" . "sig-b")
                                                  ("proposer_role" . "observed-fact")
                                                  ("observed_valid_time" . 12)
                                                  ("observed_knowledge_time" . 12)
                                                  ("requested_strong_witness" . #t)))))))))
                     (let-values (((_q resp-tree)
                                   (org-workspace-host-handle-json-request
                                    (jstr (tree-req-base 99))
                                    session-cache: cache)))
                       (let* ((f-tr (parse-json-obj resp-tree))
                              (res-tr (hash-ref f-tr "result"))
                              (adj-rec (hash-ref res-tr "adjudicated_reconciliation")))
                         (check (hash-ref f-tr "ok") => #t)
                         (check (hash-ref res-tr "replay_scope") => "hypothetical")
                         (check (hash-ref res-tr "wal_mutated") => #f)
                         (check (hash-ref res-tr "effective_max_depth") => 3)
                         (check (hash-ref res-tr "all_nodes_read_discriminators") => #t)
                         (check (hash-ref res-tr "excluded_destructive_branch_ids") => '("B2-remediate"))
                         (check (hash-ref res-tr "recommended_first_branch_id") => "B1-probe")
                         (check (hash-ref res-tr "worst_case_remaining_surviving") => 1)
                         (check (hash-ref res-tr "zone1_prefix_digest") => z1-clean)
                         (check (hash-ref res-tr "action_authorized") => #f)
                         (check (hash-ref adj-rec "conflict_free") => #f)))
                     ;; Read-only tree planning MUST NOT mutate WAL!
                     (check (snapshot-wal-counts-with-adj) => pre-tree-counts)
                     ;; Record two conflicting peer observed-fact observations into WAL
                     (let-values (((_q1 r1)
                                   (org-workspace-host-handle-json-request
                                    (jstr
                                     (list (cons "id" "s23-obs-a")
                                           (cons "command" "workspace-record-observation")
                                           (cons "entry_path" entry-path)
                                           (cons "journal_db" db2-path)
                                           (cons "observation_id" "obs:wal-conf-a")
                                           (cons "branch_id" "B1-probe")
                                           (cons "branch_kind" "read-discriminator")
                                           (cons "evidence_id" "ev:wal-conf-a")
                                           (cons "observed_value" "sig-a")
                                           (cons "proposer_role" "observed-fact")
                                           (cons "observed_valid_time" 15)
                                           (cons "observed_knowledge_time" 15)
                                           (cons "requested_strong_witness" #t)))))
                                  ((_q2 r2)
                                   (org-workspace-host-handle-json-request
                                    (jstr
                                     (list (cons "id" "s23-obs-b")
                                           (cons "command" "workspace-record-observation")
                                           (cons "entry_path" entry-path)
                                           (cons "journal_db" db2-path)
                                           (cons "observation_id" "obs:wal-conf-b")
                                           (cons "branch_id" "B1-probe")
                                           (cons "branch_kind" "read-discriminator")
                                           (cons "evidence_id" "ev:wal-conf-b")
                                           (cons "observed_value" "sig-b")
                                           (cons "proposer_role" "observed-fact")
                                           (cons "observed_valid_time" 15)
                                           (cons "observed_knowledge_time" 15)
                                           (cons "requested_strong_witness" #t))))))
                       (check (hash-ref (parse-json-obj r1) "ok") => #t)
                       (check (hash-ref (parse-json-obj r2) "ok") => #t))
                     ;; Inspect WAL conflict digest via read-only plan-discriminator-tree
                     (let* ((wal-tree-req
                             (list (cons "id" "s23-wal-tree-pre")
                                   (cons "command" "workspace-plan-discriminator-tree")
                                   (cons "workspace_root" tmp-dir)
                                   (cons "entry_path" entry-path)
                                   (cons "journal_db" db2-path)
                                   (cons "query_valid_time" 15)
                                   (cons "query_knowledge_time" 15)
                                   (cons "max_depth" 2)
                                   (cons "evidence_nodes"
                                         (list (list->hash-table '(("evidence_id" . "ev-1") ("strong" . #t) ("fresh" . #t)))
                                               (list->hash-table '(("evidence_id" . "ev-2") ("strong" . #t) ("fresh" . #t)))))
                                   (cons "evidence_seals"
                                         (list (list->hash-table '(("evidence_id" . "ev-1") ("subject_identity" . "subj-1") ("sealed_valid_time" . 10) ("sealed_knowledge_time" . 10)))
                                               (list->hash-table '(("evidence_id" . "ev-2") ("subject_identity" . "subj-2") ("sealed_valid_time" . 10) ("sealed_knowledge_time" . 10)))))
                                   (cons "hypotheses"
                                         (list (list->hash-table '(("hypothesis_id" . "H1") ("claim" . "C1") ("supporting_evidence_ids" . ("ev-1"))))
                                               (list->hash-table '(("hypothesis_id" . "H2") ("claim" . "C2") ("supporting_evidence_ids" . ("ev-2"))))))
                                   (cons "branches"
                                         (list (list->hash-table
                                                (list (cons "branch_id" "B1-probe")
                                                      (cons "question" "Read probe")
                                                      (cons "proposer" "investigator")
                                                      (cons "branch_kind" "read-discriminator")
                                                      (cons "predicted_observations"
                                                            (list->hash-table '(("H1" . "sig-a") ("H2" . "sig-b"))))))))))
                            (conflict-digest
                             (let-values (((_q resp-pre)
                                           (org-workspace-host-handle-json-request
                                            (jstr wal-tree-req)
                                            session-cache: cache)))
                               (let* ((res-pre (hash-ref (parse-json-obj resp-pre) "result"))
                                      (rec-pre (hash-ref res-pre "adjudicated_reconciliation"))
                                      (unres (hash-ref rec-pre "unresolved_observation_conflicts")))
                                 (check (hash-ref res-pre "initial_surviving_count") => 2)
                                 (check (length unres) => 1)
                                 (hash-ref (car unres) "digest")))))
                       ;; Peer observed-fact (rank 2 < 3) MUST be rejected fail-closed!
                       (let-values (((_q resp-bad-adj)
                                     (org-workspace-host-handle-json-request
                                      (jstr
                                       (list (cons "id" "s23-adj-low")
                                             (cons "command" "workspace-adjudicate-observation-conflict")
                                             (cons "workspace_root" tmp-dir)
                                             (cons "entry_path" entry-path)
                                             (cons "journal_db" db2-path)
                                             (cons "adjudication_id" "adj-peer-fail")
                                             (cons "conflict_digest" conflict-digest)
                                             (cons "adjudicator_role" "observed-fact")
                                             (cons "decision" "select-observation")
                                             (cons "winning_observation_id" "obs:wal-conf-a")
                                             (cons "adjudicated_valid_time" 16)
                                             (cons "adjudicated_knowledge_time" 16)))
                                      session-cache: cache)))
                         (check (hash-ref (parse-json-obj resp-bad-adj) "ok") => #f))
                       ;; Signed-attestation (rank 3) succeeds append-only, preserves BOTH raw WAL observations,
                       ;; and converges subsequent decision-tree with Zone-1 zero-drift!
                       (let-values (((_q resp-ok-adj)
                                     (org-workspace-host-handle-json-request
                                      (jstr
                                       (list (cons "id" "s23-adj-ok")
                                             (cons "command" "workspace-adjudicate-observation-conflict")
                                             (cons "workspace_root" tmp-dir)
                                             (cons "entry_path" entry-path)
                                             (cons "journal_db" db2-path)
                                             (cons "adjudication_id" "adj-signed-a")
                                             (cons "conflict_digest" conflict-digest)
                                             (cons "adjudicator_role" "signed-attestation")
                                             (cons "decision" "select-observation")
                                             (cons "winning_observation_id" "obs:wal-conf-a")
                                             (cons "adjudicated_valid_time" 16)
                                             (cons "adjudicated_knowledge_time" 16)
                                             (cons "rationale" "Signed TPM quote verifies obs:wal-conf-a")))
                                      session-cache: cache)))
                         (let* ((f-adj (parse-json-obj resp-ok-adj))
                                (r-adj (hash-ref f-adj "result"))
                                (rec-adj (hash-ref r-adj "adjudicated_reconciliation")))
                           (check (hash-ref f-adj "ok") => #t)
                           (check (hash-ref r-adj "recorded") => #t)
                           (check (hash-ref r-adj "raw_history_preserved") => #t)
                           (check (hash-ref r-adj "raw_observation_count") => 2)
                           (check (hash-ref r-adj "zone1_prefix_digest") => z1-clean)
                           (check (hash-ref r-adj "action_authorized") => #f)
                           (check (hash-ref rec-adj "conflict_free") => #t)
                           (check (hash-ref rec-adj "admitted_observation_ids") => '("obs:wal-conf-a"))
                           (check (hash-ref rec-adj "superseded_observation_ids") => '("obs:wal-conf-b"))))
                       ;; Re-run decision tree: H2 is now contradicted by adjudicated obs:wal-conf-a -> only H1 survives!
                       (let-values (((_q resp-post)
                                     (org-workspace-host-handle-json-request
                                      (jstr wal-tree-req)
                                      session-cache: cache)))
                         (let ((res-post (hash-ref (parse-json-obj resp-post) "result")))
                           (check (hash-ref res-post "initial_surviving_hypothesis_ids") => '("H1"))
                           (check (hash-ref res-post "initial_surviving_count") => 1)
                           (check (hash-ref res-post "tree_depth") => 0)
                           (check (hash-ref res-post "zone1_prefix_digest") => z1-clean)
                           (check (hash-ref res-post "wal_mutated") => #f)
                           (check (hash-ref res-post "action_authorized") => #f))))))))))
         (finally
          (delete-tree! tmp-dir)))))))
