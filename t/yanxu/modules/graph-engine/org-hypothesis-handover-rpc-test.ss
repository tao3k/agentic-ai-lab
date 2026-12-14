;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Fail-Closed JSON-Lines WAL RPC Suite for Converged Investigation Handover
;;; Envelope & External Signed-Attestation / Cedar Approval Boundary
;;; (`org-hypothesis-handover-rpc-test.ss`, Lean 4 Slice 84 / Stage 25).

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

(export org-hypothesis-handover-rpc-test)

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
                                   ("open_questions" . ("Q-hop-ip"))
                                   ("missing_claim_count" . 1) ("model_fit_score" . 99)))
               (list->hash-table '(("hypothesis_id" . "hyp-2") ("claim" . "Stale JWKS key rotation")
                                   ("supporting_evidence_ids" . ("ev-2"))
                                   ("open_questions" . ("Q-jwks-ttl"))
                                   ("missing_claim_count" . 7) ("model_fit_score" . 12)))
               (list->hash-table '(("hypothesis_id" . "hyp-3") ("claim" . "Connection pool saturation")
                                   ("supporting_evidence_ids" . ("ev-3"))
                                   ("open_questions" . ("Q-pool-cap"))
                                   ("missing_claim_count" . 3) ("model_fit_score" . 45)))))
   (cons "branches"
         (list (list->hash-table
                (list (cons "branch_id" "br-1-tls")
                      (cons "question" "Check TLS SNI / proxy hop header")
                      (cons "branch_kind" "read-discriminator")
                      (cons "evidence_refs" '("ev-1"))
                      (cons "predicted_observations"
                            (list->hash-table '(("hyp-1" . "hop-forged")
                                                ("hyp-2" . "hop-valid")
                                                ("hyp-3" . "hop-valid"))))))
               (list->hash-table
                (list (cons "branch_id" "br-2-jwks")
                      (cons "question" "Inspect JWKS key ID rotation cache")
                      (cons "branch_kind" "read-discriminator")
                      (cons "evidence_refs" '("ev-2"))
                      (cons "predicted_observations"
                            (list->hash-table '(("hyp-1" . "kid-ok")
                                                ("hyp-2" . "kid-stale")
                                                ("hyp-3" . "kid-ok"))))))
               (list->hash-table
                (list (cons "branch_id" "br-destr-flush")
                      (cons "question" "Flush JWKS cache and restart auth proxy")
                      (cons "branch_kind" "destructive-remediation")
                      (cons "evidence_refs" '("ev-2"))
                      (cons "predicted_observations"
                            (list->hash-table '(("hyp-1" . "s1")
                                                ("hyp-2" . "s2")
                                                ("hyp-3" . "s3"))))
                      (cons "cell_impacts"
                            (list->hash-table '(("hyp-1" . "destructive-under-alternative")
                                                ("hyp-2" . "benign-observation")
                                                ("hyp-3" . "destructive-under-alternative"))))))))
   (cons "branch_costs"
         (list->hash-table '(("br-1-tls" . 1) ("br-2-jwks" . 2) ("br-destr-flush" . 1))))))

(def org-hypothesis-handover-rpc-test
  (test-suite "org-hypothesis-handover-rpc (Lean 4 Slice 84 / Stage 25)"
    (test-case "Converged handover envelope, signed-attestation + Cedar approval gate, TOCTOU & WAL conflict rejections, zero WAL mutation, Zone-1 zero-drift"
      (let* ((tmp-dir (string-append (getenv "TMPDIR" "/tmp")
                                     "/org-hyp-handover-rpc-test-"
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
             (display ":PROPERTIES:\n:ID: doc-handover-case\n:CONTRACT_ID: context.governance.rules.v1\n:CONTRACT_REVISION: 1\n:PROJECT_ID: agentic-ai-lab\n:END:\n#+title: Handover Governance Case\n\n* TODO Inspect incident evidence\n:PROPERTIES:\n:ID: ob-handover-1\n:OBLIGATION_KIND: gate\n:REQUIRED_EVIDENCE: ev-1\n:MIN_TRUST_ROLE: observed-fact\n:DISCLOSURE_FLOOR: 2\n:END:\nBaseline handover workspace.\n" p)))
         ;; Step 1: Plan initial depth-2 read-discriminator tree
         (let* ((plan-req
                 (append (list (cons "id" "s25-plan-0")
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
                (zone1-base (hash-ref plan-res "zone1_prefix_digest")))
           ;; Record obs-1 (hop-valid) -> still on-track (2 surviving)
           (let ((rec1
                  (jstr (list (cons "id" "s25-obs-1")
                              (cons "command" "workspace-record-observation")
                              (cons "entry_path" entry-path)
                              (cons "journal_db" db-path)
                              (cons "observation_id" "obs-1")
                              (cons "branch_id" "br-1-tls")
                              (cons "branch_kind" "read-discriminator")
                              (cons "evidence_id" "ev-obs-1")
                              (cons "observed_value" "hop-valid")
                              (cons "proposer_role" "observed-fact")
                              (cons "observed_valid_time" 120)
                              (cons "observed_knowledge_time" 121)
                              (cons "requested_strong_witness" #t)))))
             (let-values (((_q r) (org-workspace-host-handle-json-request rec1 session-cache: cache)))
               (check (hash-ref (parse-json-obj r) "ok") => #t)))
           ;; Build handover envelope before convergence -> fails closed (not-converged)
           (let* ((env-unready-req
                   (append (list (cons "id" "s25-env-unready")
                                 (cons "command" "workspace-build-handover-envelope")
                                 (cons "workspace_root" tmp-dir)
                                 (cons "entry_path" entry-path)
                                 (cons "journal_db" db-path)
                                 (cons "query_valid_time" 120)
                                 (cons "query_knowledge_time" 121)
                                 (cons "prior_plan" plan-res))
                           (base-model-alist)))
                  (env-unready
                   (let-values (((_q r) (org-workspace-host-handle-json-request
                                         (jstr env-unready-req) session-cache: cache)))
                     (let ((f (parse-json-obj r)))
                       (check (hash-ref f "ok") => #t)
                       (hash-ref f "result")))))
             (check (hash-ref env-unready "status") => "not-converged")
             (check (hash-ref env-unready "winning_hypothesis_id") => "")
             (check (hash-ref env-unready "zone1_prefix_digest") => zone1-base)
             (check (hash-ref env-unready "wal_mutated") => #f))
           ;; Record obs-2 (kid-stale) -> converges uniquely to hyp-2
           (let ((rec2
                  (jstr (list (cons "id" "s25-obs-2")
                              (cons "command" "workspace-record-observation")
                              (cons "entry_path" entry-path)
                              (cons "journal_db" db-path)
                              (cons "observation_id" "obs-2")
                              (cons "branch_id" "br-2-jwks")
                              (cons "branch_kind" "read-discriminator")
                              (cons "evidence_id" "ev-obs-2")
                              (cons "observed_value" "kid-stale")
                              (cons "proposer_role" "observed-fact")
                              (cons "observed_valid_time" 120)
                              (cons "observed_knowledge_time" 122)
                              (cons "requested_strong_witness" #t)))))
             (let-values (((_q r) (org-workspace-host-handle-json-request rec2 session-cache: cache)))
               (check (hash-ref (parse-json-obj r) "ok") => #t)))
           ;; Capture WAL row counts BEFORE read-only envelope & approval RPCs
           (let* ((wal-before (wal-counts db-path entry-path))
                  (env-req
                   (append (list (cons "id" "s25-env-ready")
                                 (cons "command" "workspace-build-handover-envelope")
                                 (cons "workspace_root" tmp-dir)
                                 (cons "entry_path" entry-path)
                                 (cons "journal_db" db-path)
                                 (cons "query_valid_time" 120)
                                 (cons "query_knowledge_time" 122)
                                 (cons "prior_plan" plan-res))
                           (base-model-alist)))
                  (env-res
                   (let-values (((_q r) (org-workspace-host-handle-json-request
                                         (jstr env-req) session-cache: cache)))
                     (let ((f (parse-json-obj r)))
                       (check (hash-ref f "ok") => #t)
                       (hash-ref f "result"))))
                  (env-dig (hash-ref env-res "envelope_digest")))
             (check (hash-ref env-res "status") => "ready-for-approval")
             (check (hash-ref env-res "winning_hypothesis_id") => "hyp-2")
             (check (hash-ref env-res "competing_hypothesis_count") => 3)
             (check (length (hash-ref env-res "competing_hypothesis_summaries")) => 3)
             (check (hash-ref env-res "open_question_count") => 3)
             (check (length (hash-ref env-res "candidate_proposals")) => 1)
             (check (hash-ref (car (hash-ref env-res "candidate_proposals")) "branch_id")
                    => "br-destr-flush")
             (check (hash-ref (car (hash-ref env-res "candidate_proposals")) "candidate_proposal_only")
                    => #t)
             (check (hash-ref env-res "zone1_prefix_digest") => zone1-base)
             (check (hash-ref env-res "wal_mutated") => #f)
             (check (hash-ref env-res "action_authorized") => #f)
             (check (hash-ref env-res "runtime_executed") => #f)
             ;; Valid signed-attestation + Cedar permit -> handoff-ready (still non-executing!)
             (let* ((mk-eval-req
                     (lambda (req-id att-alist extra-alist)
                       (append
                        (list (cons "id" req-id)
                              (cons "command" "workspace-evaluate-handover-approval")
                              (cons "workspace_root" tmp-dir)
                              (cons "entry_path" entry-path)
                              (cons "journal_db" db-path)
                              (cons "query_valid_time" 120)
                              (cons "query_knowledge_time" 122)
                              (cons "envelope" env-res)
                              (cons "attestation" (list->hash-table att-alist)))
                        extra-alist
                        (base-model-alist))))
                    (ok-att (list (cons "attestation_id" "att-rpc-1")
                                  (cons "envelope_digest" env-dig)
                                  (cons "target_branch_id" "br-destr-flush")
                                  (cons "approver_id" "sec-lead@example.org")
                                  (cons "approver_role" "signed-attestation")
                                  (cons "cedar_decision" "permit")
                                  (cons "cedar_policy_digest" "sha256:cedar-1")))
                    (v-ok
                     (let-values (((_q r) (org-workspace-host-handle-json-request
                                           (jstr (mk-eval-req "s25-eval-ok" ok-att '()))
                                           session-cache: cache)))
                       (let ((f (parse-json-obj r)))
                         (check (hash-ref f "ok") => #t)
                         (hash-ref f "result")))))
               (check (hash-ref v-ok "status") => "handoff-ready")
               (check (hash-ref v-ok "rejection_reasons") => '())
               (check (hash-ref v-ok "bound_envelope_digest") => env-dig)
               (check (hash-ref v-ok "bound_winning_hypothesis_id") => "hyp-2")
               (check (hash-ref v-ok "bound_target_branch_id") => "br-destr-flush")
               (check (hash-ref v-ok "bound_attestation_id") => "att-rpc-1")
               (check (hash-ref v-ok "toctou_lineage_match") => #t)
               (check (hash-ref v-ok "zone1_prefix_digest") => zone1-base)
               (check (hash-ref v-ok "wal_mutated") => #f)
               (check (hash-ref v-ok "inference_layer_authorized") => #f)
               (check (hash-ref v-ok "action_authorized") => #f)
               (check (hash-ref v-ok "runtime_executed") => #f)
               ;; Adversarial 1: peer observed-fact role rejected
               (let* ((peer-att (list (cons "attestation_id" "att-peer")
                                      (cons "envelope_digest" env-dig)
                                      (cons "target_branch_id" "br-destr-flush")
                                      (cons "approver_id" "peer@example.org")
                                      (cons "approver_role" "observed-fact")
                                      (cons "cedar_decision" "permit")))
                      (v-peer
                       (let-values (((_q r) (org-workspace-host-handle-json-request
                                             (jstr (mk-eval-req "s25-eval-peer" peer-att '()))
                                             session-cache: cache)))
                         (hash-ref (parse-json-obj r) "result"))))
                 (check (hash-ref v-peer "status") => "rejected")
                 (check (if (member "below-signed-attestation-floor"
                                    (hash-ref v-peer "rejection_reasons")) #t #f) => #t))
               ;; Adversarial 2: Cedar deny rejected
               (let* ((deny-att (list (cons "attestation_id" "att-deny")
                                      (cons "envelope_digest" env-dig)
                                      (cons "target_branch_id" "br-destr-flush")
                                      (cons "approver_id" "sec-lead@example.org")
                                      (cons "approver_role" "signed-attestation")
                                      (cons "cedar_decision" "deny")))
                      (v-deny
                       (let-values (((_q r) (org-workspace-host-handle-json-request
                                             (jstr (mk-eval-req "s25-eval-deny" deny-att '()))
                                             session-cache: cache)))
                         (hash-ref (parse-json-obj r) "result"))))
                 (check (hash-ref v-deny "status") => "rejected")
                 (check (if (member "cedar-not-permitted"
                                    (hash-ref v-deny "rejection_reasons")) #t #f) => #t))
               ;; Adversarial 3: Bitemporal TOCTOU drift via extra_mutations
               (let* ((drift-mut (list (list->hash-table
                                        '(("mutation_id" . "mut-toctou-rpc")
                                          ("subject" . "ev-2")
                                          ("valid_time" . 90)
                                          ("knowledge_time" . 125)))))
                      (v-drift
                       (let-values (((_q r) (org-workspace-host-handle-json-request
                                             (jstr (mk-eval-req
                                                    "s25-eval-drift" ok-att
                                                    (list (cons "query_knowledge_time" 130)
                                                          (cons "extra_mutations" drift-mut))))
                                             session-cache: cache)))
                         (hash-ref (parse-json-obj r) "result"))))
                 (check (hash-ref v-drift "status") => "rejected")
                 (check (hash-ref v-drift "toctou_lineage_match") => #f)
                 (check (if (member "bitemporal-toctou-drift"
                                    (hash-ref v-drift "rejection_reasons")) #t #f) => #t))
               ;; Adversarial 4: Tampered action_authorized=true on envelope fails closed at decode
               (let ((tampered-env (hash-copy env-res)))
                 (hash-put! tampered-env "action_authorized" #t)
                 (let-values (((_q r) (org-workspace-host-handle-json-request
                                       (jstr (append
                                              (list (cons "id" "s25-eval-tampered")
                                                    (cons "command" "workspace-evaluate-handover-approval")
                                                    (cons "workspace_root" tmp-dir)
                                                    (cons "entry_path" entry-path)
                                                    (cons "journal_db" db-path)
                                                    (cons "query_valid_time" 120)
                                                    (cons "query_knowledge_time" 122)
                                                    (cons "envelope" tampered-env)
                                                    (cons "attestation" (list->hash-table ok-att)))
                                              (base-model-alist)))
                                       session-cache: cache)))
                   (check (hash-ref (parse-json-obj r) "ok") => #f)))
               ;; Verify ZERO WAL mutation across all read-only envelope & approval RPC calls
               (check (wal-counts db-path entry-path) => wal-before)
               ;; Adversarial 5: Appending a conflicting peer observation to WAL auto-blocks approval
               (let ((rec-conflict
                      (jstr (list (cons "id" "s25-obs-conflict")
                                  (cons "command" "workspace-record-observation")
                                  (cons "entry_path" entry-path)
                                  (cons "journal_db" db-path)
                                  (cons "observation_id" "obs-2-conflict")
                                  (cons "branch_id" "br-2-jwks")
                                  (cons "branch_kind" "read-discriminator")
                                  (cons "evidence_id" "ev-obs-2-conflict")
                                  (cons "observed_value" "kid-ok")
                                  (cons "proposer_role" "observed-fact")
                                  (cons "observed_valid_time" 120)
                                  (cons "observed_knowledge_time" 123)
                                  (cons "requested_strong_witness" #t)))))
                 (let-values (((_q r) (org-workspace-host-handle-json-request
                                       rec-conflict session-cache: cache)))
                   (check (hash-ref (parse-json-obj r) "ok") => #t)))
               (let ((v-wal-conflict
                      (let-values (((_q r) (org-workspace-host-handle-json-request
                                            (jstr (mk-eval-req "s25-eval-wal-conflict" ok-att '()))
                                            session-cache: cache)))
                        (hash-ref (parse-json-obj r) "result"))))
                 (check (hash-ref v-wal-conflict "status") => "rejected")
                 (check (if (member "unresolved-conflict"
                                    (hash-ref v-wal-conflict "rejection_reasons")) #t #f) => #t))
               ;; Adversarial 6: Core json-proto rejects unknown wire keys fail-closed with RFC 6901 pointer
               (let ((unknown-env (hash-copy env-res)))
                 (hash-put! unknown-env "forged_privilege" #t)
                 (let-values (((_q r) (org-workspace-host-handle-json-request
                                       (jstr (append
                                              (list (cons "id" "s25-eval-unknown-key")
                                                    (cons "command" "workspace-evaluate-handover-approval")
                                                    (cons "workspace_root" tmp-dir)
                                                    (cons "entry_path" entry-path)
                                                    (cons "journal_db" db-path)
                                                    (cons "query_valid_time" 120)
                                                    (cons "query_knowledge_time" 122)
                                                    (cons "envelope" unknown-env)
                                                    (cons "attestation" (list->hash-table ok-att)))
                                              (base-model-alist)))
                                       session-cache: cache)))
                   (check (hash-ref (parse-json-obj r) "ok") => #f))))))
         (finally (delete-tree! tmp-dir)))))))
