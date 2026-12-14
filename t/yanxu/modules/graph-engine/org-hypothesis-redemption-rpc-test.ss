;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Fail-Closed JSON-Lines WAL RPC Suite for Idempotent One-Shot External
;;; Handoff Ticket Redemption & Post-Execution Bitemporal Verification Closure
;;; (`org-hypothesis-redemption-rpc-test.ss`, Lean 4 Slice 85 / Stage 26).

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
                 load-journal-entry-handoff-redemptions
                 org-workspace-host-handle-json-request))

(export org-hypothesis-redemption-rpc-test)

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
           (length (load-journal-entry-conflict-adjudications j entry-path))
           (length (load-journal-entry-handoff-redemptions j entry-path)))
     (finally (durable-trunk-close! j)))))

(def (rpc-call! req-alist cache)
  (let-values (((_stop resp-json)
                (org-workspace-host-handle-json-request (jstr req-alist) session-cache: cache)))
    (parse-json-obj resp-json)))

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
                            (list->hash-table '(("hyp-1" . "jwks-fresh")
                                                ("hyp-2" . "jwks-stale")
                                                ("hyp-3" . "jwks-fresh"))))))
               (list->hash-table
                (list (cons "branch_id" "br-3-rotate-jwks")
                      (cons "question" "Rotate JWKS signing cache on auth proxy")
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
         (list->hash-table '(("br-1-tls" . 1) ("br-2-jwks" . 2) ("br-3-rotate-jwks" . 1))))))

(def (mk-verdict-wire verdict-res)
  (list->hash-table
   (list (cons "status" (hash-ref verdict-res "status"))
         (cons "rejection_reasons" (hash-ref verdict-res "rejection_reasons"))
         (cons "bound_envelope_digest" (hash-ref verdict-res "bound_envelope_digest"))
         (cons "bound_winning_hypothesis_id" (hash-ref verdict-res "bound_winning_hypothesis_id"))
         (cons "bound_target_branch_id" (hash-ref verdict-res "bound_target_branch_id"))
         (cons "bound_attestation_id" (hash-ref verdict-res "bound_attestation_id"))
         (cons "bound_approver_id" (hash-ref verdict-res "bound_approver_id"))
         (cons "bound_cedar_policy_digest" (hash-ref verdict-res "bound_cedar_policy_digest"))
         (cons "bound_clock_domain" (hash-ref verdict-res "bound_clock_domain"))
         (cons "sealed_lineage_signature_digest"
               (hash-ref verdict-res "sealed_lineage_signature_digest"))
         (cons "live_lineage_signature_digest"
               (hash-ref verdict-res "live_lineage_signature_digest"))
         (cons "toctou_lineage_match" (hash-ref verdict-res "toctou_lineage_match"))
         (cons "verdict_digest" (hash-ref verdict-res "verdict_digest")))))

(def (mk-receipt-wire verdict-res receipt-id
                      executor-role: (executor-role "signed-attestation")
                      cedar-decision: (cedar-decision "permit")
                      execution-time: (execution-time 260)
                      outcome: (outcome "succeeded")
                      extra-pairs: (extra-pairs '()))
  (list->hash-table
   (append
    (list (cons "receipt_id" receipt-id)
          (cons "ticket_digest" (hash-ref verdict-res "verdict_digest"))
          (cons "envelope_digest" (hash-ref verdict-res "bound_envelope_digest"))
          (cons "winning_hypothesis_id" (hash-ref verdict-res "bound_winning_hypothesis_id"))
          (cons "target_branch_id" (hash-ref verdict-res "bound_target_branch_id"))
          (cons "attestation_id" (hash-ref verdict-res "bound_attestation_id"))
          (cons "executor_id" "marlin-executor-prod-01")
          (cons "executor_role" executor-role)
          (cons "cedar_decision" cedar-decision)
          (cons "cedar_policy_digest" (hash-ref verdict-res "bound_cedar_policy_digest"))
          (cons "clock_domain" (hash-ref verdict-res "bound_clock_domain"))
          (cons "execution_time" execution-time)
          (cons "outcome" outcome)
          (cons "signature_ref" "sig:ed25519:marlin-prod-01")
          (cons "summary" "Rotated JWKS signing cache cleanly"))
    extra-pairs)))

(def org-hypothesis-redemption-rpc-test
  (test-suite "org-hypothesis-redemption-rpc (Lean 4 Slice 85 / Stage 26)"
    (test-case "End-to-end WAL redemption, idempotent replay, anti-replay, json-proto strictness, & post-execution verification"
      (let* ((tmp (path-expand
                   (string-append "org-redemption-rpc-"
                                  (number->string (inexact->exact (floor (time->seconds (current-time))))))
                   "/tmp"))
             (entry "incident.org")
             (entry-abs (path-expand entry tmp))
             (db-path (path-expand "workspace.wal.sqlite" tmp))
             (cache (make-org-workspace-session-cache)))
        (create-directory* tmp)
        (try
         (call-with-output-file entry-abs
           (lambda (p)
             (display ":PROPERTIES:\n:ID: doc-redemption-case\n:CONTRACT_ID: context.governance.rules.v1\n:CONTRACT_REVISION: 1\n:PROJECT_ID: agentic-ai-lab\n:END:\n#+title: Redemption Governance Case\n\n* TODO Inspect incident evidence\n:PROPERTIES:\n:ID: ob-redemption-1\n:OBLIGATION_KIND: gate\n:REQUIRED_EVIDENCE: ev-1\n:MIN_TRUST_ROLE: observed-fact\n:DISCLOSURE_FLOOR: 2\n:END:\nBaseline redemption workspace.\n" p)))
         ;; 1. Plan discriminator tree and record two observations converging uniquely to hyp-2
         (let* ((plan-resp (rpc-call!
                            (append (list (cons "id" "plan-1")
                                          (cons "command" "workspace-plan-discriminator-tree")
                                          (cons "workspace_root" tmp)
                                          (cons "entry_path" entry)
                                          (cons "journal_db" db-path)
                                          (cons "query_valid_time" 120)
                                          (cons "query_knowledge_time" 120))
                                    (base-model-alist))
                            cache))
                (plan-res (hash-ref plan-resp "result"))
                (obs1 (rpc-call!
                       (list (cons "id" "obs-1")
                             (cons "command" "workspace-record-observation")
                             (cons "entry_path" entry)
                             (cons "journal_db" db-path)
                             (cons "observation_id" "obs-tls-1")
                             (cons "branch_id" "br-1-tls")
                             (cons "branch_kind" "read-discriminator")
                             (cons "evidence_id" "ev-obs-1")
                             (cons "observed_value" "hop-valid")
                             (cons "proposer_role" "observed-fact")
                             (cons "observed_valid_time" 120)
                             (cons "observed_knowledge_time" 121)
                             (cons "requested_strong_witness" #t))
                       cache))
                (obs2 (rpc-call!
                       (list (cons "id" "obs-2")
                             (cons "command" "workspace-record-observation")
                             (cons "entry_path" entry)
                             (cons "journal_db" db-path)
                             (cons "observation_id" "obs-jwks-1")
                             (cons "branch_id" "br-2-jwks")
                             (cons "branch_kind" "read-discriminator")
                             (cons "evidence_id" "ev-obs-2")
                             (cons "observed_value" "jwks-stale")
                             (cons "proposer_role" "observed-fact")
                             (cons "observed_valid_time" 120)
                             (cons "observed_knowledge_time" 122)
                             (cons "requested_strong_witness" #t))
                       cache)))
           (check (hash-ref plan-resp "ok") => #t)
           (check (hash-ref obs1 "ok") => #t)
           (check (hash-ref obs2 "ok") => #t)
         ;; 2. Build converged handover envelope & approve via signed-attestation + Cedar permit
         (let* ((env-resp (rpc-call!
                           (append (list (cons "id" "env-1")
                                         (cons "command" "workspace-build-handover-envelope")
                                         (cons "workspace_root" tmp)
                                         (cons "entry_path" entry)
                                         (cons "journal_db" db-path)
                                         (cons "query_valid_time" 150)
                                         (cons "query_knowledge_time" 150)
                                         (cons "prior_plan" plan-res))
                                   (base-model-alist))
                           cache))
                (env-res (hash-ref env-resp "result"))
                (z1-env (hash-ref env-res "zone1_prefix_digest"))
                (env-digest (hash-ref env-res "envelope_digest")))
           (check (hash-ref env-resp "ok") => #t)
           (check (hash-ref env-res "status") => "ready-for-approval")
           (check (hash-ref env-res "winning_hypothesis_id") => "hyp-2")
           (let* ((env-wire
                   (list->hash-table
                    (list (cons "status" (hash-ref env-res "status"))
                          (cons "not_ready_reasons" (hash-ref env-res "not_ready_reasons"))
                          (cons "winning_hypothesis_id" (hash-ref env-res "winning_hypothesis_id"))
                          (cons "surviving_hypothesis_ids" (hash-ref env-res "surviving_hypothesis_ids"))
                          (cons "contradicted_hypothesis_ids" (hash-ref env-res "contradicted_hypothesis_ids"))
                          (cons "lineage_invalidated_hypothesis_ids"
                                (hash-ref env-res "lineage_invalidated_hypothesis_ids"))
                          (cons "competing_hypothesis_count" (hash-ref env-res "competing_hypothesis_count"))
                          (cons "competing_hypothesis_summaries"
                                (hash-ref env-res "competing_hypothesis_summaries"))
                          (cons "open_question_count" (hash-ref env-res "open_question_count"))
                          (cons "open_questions" (hash-ref env-res "open_questions"))
                          (cons "candidate_proposals" (hash-ref env-res "candidate_proposals"))
                          (cons "sealed_invalidated_evidence_ids"
                                (hash-ref env-res "sealed_invalidated_evidence_ids"))
                          (cons "sealed_lineage_signature_digest"
                                (hash-ref env-res "sealed_lineage_signature_digest"))
                          (cons "sealed_clock_domain" (hash-ref env-res "sealed_clock_domain"))
                          (cons "cursor_status" (hash-ref env-res "cursor_status"))
                          (cons "cursor_semantic_digest" (hash-ref env-res "cursor_semantic_digest"))
                          (cons "prior_plan_digest" (hash-ref env-res "prior_plan_digest"))
                          (cons "adjudication_count" (hash-ref env-res "adjudication_count"))
                          (cons "unresolved_conflict_count" (hash-ref env-res "unresolved_conflict_count"))
                          (cons "envelope_digest" env-digest))))
                  (att-wire
                   (list->hash-table
                    (list (cons "attestation_id" "att-prod-01")
                          (cons "envelope_digest" env-digest)
                          (cons "target_branch_id" "br-3-rotate-jwks")
                          (cons "approver_id" "sec-lead@example.org")
                          (cons "approver_role" "signed-attestation")
                          (cons "cedar_decision" "permit")
                          (cons "cedar_policy_digest" "sha256:cedar-jwks-01")
                          (cons "clock_domain" (hash-ref env-res "sealed_clock_domain")))))
                  (verdict-resp (rpc-call!
                                 (append (list (cons "id" "ver-1")
                                               (cons "command" "workspace-evaluate-handover-approval")
                                               (cons "workspace_root" tmp)
                                               (cons "entry_path" entry)
                                               (cons "journal_db" db-path)
                                               (cons "query_valid_time" 150)
                                               (cons "query_knowledge_time" 150)
                                               (cons "envelope" env-wire)
                                               (cons "attestation" att-wire))
                                         (base-model-alist))
                                 cache))
                  (verdict-res (hash-ref verdict-resp "result"))
                  (verdict-wire (mk-verdict-wire verdict-res))
                  (ticket-digest (hash-ref verdict-res "verdict_digest"))
                  (counts-before-redeem (wal-counts db-path entry)))
             (check (hash-ref verdict-resp "ok") => #t)
             (check (hash-ref verdict-res "status") => "handoff-ready")
             ;; 3. Before redemption, post-execution verification returns awaiting-redemption & zero WAL write
             (let* ((vwait-resp (rpc-call!
                                 (append (list (cons "id" "verify-wait")
                                               (cons "command" "workspace-verify-post-execution")
                                               (cons "workspace_root" tmp)
                                               (cons "entry_path" entry)
                                               (cons "journal_db" db-path)
                                               (cons "envelope_digest" env-digest)
                                               (cons "ticket_digest" ticket-digest)
                                               (cons "verification_time" 300)
                                               (cons "query_valid_time" 300)
                                               (cons "query_knowledge_time" 300))
                                         (base-model-alist))
                                 cache))
                    (vwait-res (hash-ref vwait-resp "result")))
               (check (hash-ref vwait-resp "ok") => #t)
               (check (hash-ref vwait-res "status") => "awaiting-redemption")
               (check (hash-ref vwait-res "reopen_reasons") => '("redemption-not-completed"))
               (check (wal-counts db-path entry) => counts-before-redeem))
             ;; 4. Adversarial peer observed-fact redemption rejected with zero WAL write
             (let* ((peer-resp (rpc-call!
                                (list (cons "id" "redeem-peer")
                                      (cons "command" "workspace-redeem-handoff-receipt")
                                      (cons "workspace_root" tmp)
                                      (cons "entry_path" entry)
                                      (cons "journal_db" db-path)
                                      (cons "approval_time" 200)
                                      (cons "verdict" verdict-wire)
                                      (cons "receipt" (mk-receipt-wire verdict-res "rec-peer"
                                                                       executor-role: "observed-fact")))
                                cache))
                    (peer-res (hash-ref peer-resp "result")))
               (check (hash-ref peer-resp "ok") => #t)
               (check (hash-ref peer-res "status") => "rejected")
               (check (hash-ref peer-res "changed") => #f)
               (check (if (member "below-signed-attestation-floor"
                                  (hash-ref peer-res "rejection_reasons")) #t #f) => #t)
               (check (wal-counts db-path entry) => counts-before-redeem))
             ;; 5. Core json-proto strict unknown-key rejection (forged_privilege: true)
             (let ((forged-resp (rpc-call!
                                 (list (cons "id" "redeem-forged")
                                       (cons "command" "workspace-redeem-handoff-receipt")
                                       (cons "workspace_root" tmp)
                                       (cons "entry_path" entry)
                                       (cons "journal_db" db-path)
                                       (cons "approval_time" 200)
                                       (cons "verdict" verdict-wire)
                                       (cons "receipt" (mk-receipt-wire verdict-res "rec-forged"
                                                                        extra-pairs: '(("forged_privilege" . #t)))))
                                 cache)))
               (check (hash-ref forged-resp "ok") => #f)
               (check (wal-counts db-path entry) => counts-before-redeem))
             ;; 6. Valid signed-attestation + Cedar-permit redemption commits append-only to WAL
             (let* ((rec1 (mk-receipt-wire verdict-res "rec-prod-01" execution-time: 260))
                    (red1-resp (rpc-call!
                                (list (cons "id" "redeem-1")
                                      (cons "command" "workspace-redeem-handoff-receipt")
                                      (cons "workspace_root" tmp)
                                      (cons "entry_path" entry)
                                      (cons "journal_db" db-path)
                                      (cons "approval_time" 200)
                                      (cons "verdict" verdict-wire)
                                      (cons "receipt" rec1))
                                cache))
                    (red1-res (hash-ref red1-resp "result"))
                    (counts-after-redeem (wal-counts db-path entry)))
               (check (hash-ref red1-resp "ok") => #t)
               (check (hash-ref red1-res "status") => "redeemed")
               (check (hash-ref red1-res "changed") => #t)
               (check (hash-ref red1-res "ledger_before_count") => 0)
               (check (hash-ref red1-res "ledger_after_count") => 1)
               (check (hash-ref red1-res "follow_up_action_authorized") => #f)
               (check (hash-ref red1-res "retroactive_hypothesis_authenticated") => #f)
               (check (hash-ref red1-res "runtime_executed") => #f)
               (check (list-ref counts-after-redeem 5) => 1)
               ;; 7. Exact idempotent retry -> idempotent-replay, changed=#f, zero WAL growth
               (let* ((red-idem-resp (rpc-call!
                                      (list (cons "id" "redeem-idem")
                                            (cons "command" "workspace-redeem-handoff-receipt")
                                            (cons "workspace_root" tmp)
                                            (cons "entry_path" entry)
                                            (cons "journal_db" db-path)
                                            (cons "approval_time" 200)
                                            (cons "verdict" verdict-wire)
                                            (cons "receipt" rec1))
                                      cache))
                      (red-idem-res (hash-ref red-idem-resp "result")))
                 (check (hash-ref red-idem-resp "ok") => #t)
                 (check (hash-ref red-idem-res "status") => "idempotent-replay")
                 (check (hash-ref red-idem-res "changed") => #f)
                 (check (wal-counts db-path entry) => counts-after-redeem))
               ;; 8. Conflicting duplicate ticket replay -> rejected with duplicate-ticket-replay
               (let* ((rec-dup (mk-receipt-wire verdict-res "rec-prod-02-replay" execution-time: 270))
                      (red-dup-resp (rpc-call!
                                     (list (cons "id" "redeem-dup")
                                           (cons "command" "workspace-redeem-handoff-receipt")
                                           (cons "workspace_root" tmp)
                                           (cons "entry_path" entry)
                                           (cons "journal_db" db-path)
                                           (cons "approval_time" 200)
                                           (cons "verdict" verdict-wire)
                                           (cons "receipt" rec-dup))
                                     cache))
                      (red-dup-res (hash-ref red-dup-resp "result")))
                 (check (hash-ref red-dup-resp "ok") => #t)
                 (check (hash-ref red-dup-res "status") => "rejected")
                 (check (hash-ref red-dup-res "changed") => #f)
                 (check (if (member "duplicate-ticket-replay"
                                    (hash-ref red-dup-res "rejection_reasons")) #t #f) => #t)
                 (check (wal-counts db-path entry) => counts-after-redeem))
               ;; 9. Post-execution read-only verification -> verified-stable, Zone-1 zero-drift, zero WAL write
               (let* ((ver-ok-resp (rpc-call!
                                    (append (list (cons "id" "verify-ok")
                                                  (cons "command" "workspace-verify-post-execution")
                                                  (cons "workspace_root" tmp)
                                                  (cons "entry_path" entry)
                                                  (cons "journal_db" db-path)
                                                  (cons "envelope_digest" env-digest)
                                                  (cons "ticket_digest" ticket-digest)
                                                  (cons "verification_time" 300)
                                                  (cons "query_valid_time" 300)
                                                  (cons "query_knowledge_time" 300))
                                            (base-model-alist))
                                    cache))
                      (ver-ok-res (hash-ref ver-ok-resp "result")))
                 (check (hash-ref ver-ok-resp "ok") => #t)
                 (check (hash-ref ver-ok-res "status") => "verified-stable")
                 (check (hash-ref ver-ok-res "reopen_reasons") => '())
                 (check (hash-ref ver-ok-res "post_surviving_hypothesis_ids") => '("hyp-2"))
                 (check (hash-ref ver-ok-res "competing_hypothesis_count") => 3)
                 (check (hash-ref ver-ok-res "zone1_prefix_digest") => z1-env)
                 (check (hash-ref ver-ok-res "post_verification_zone1_digest") => z1-env)
                 (check (hash-ref ver-ok-res "wal_mutated") => #f)
                 (check (hash-ref ver-ok-res "follow_up_auto_authorized") => #f)
                 (check (hash-ref ver-ok-res "retroactive_hypothesis_authenticated") => #f)
                 (check (wal-counts db-path entry) => counts-after-redeem))
               ;; 10. Post-execution bitemporal retraction of ev-2 contradicts winning hyp-2 -> regression-reopen-required
               (let* ((ver-reg-resp (rpc-call!
                                     (append (list (cons "id" "verify-reg")
                                                   (cons "command" "workspace-verify-post-execution")
                                                   (cons "workspace_root" tmp)
                                                   (cons "entry_path" entry)
                                                   (cons "journal_db" db-path)
                                                   (cons "envelope_digest" env-digest)
                                                   (cons "ticket_digest" ticket-digest)
                                                   (cons "verification_time" 300)
                                                   (cons "query_valid_time" 300)
                                                   (cons "query_knowledge_time" 300)
                                                   (cons "extra_mutations"
                                                         (list (list->hash-table
                                                                '(("mutation_id" . "mut-post-retract-ev2")
                                                                  ("subject" . "ev-2")
                                                                  ("valid_time" . 90)
                                                                  ("knowledge_time" . 280))))))
                                             (base-model-alist))
                                     cache))
                      (ver-reg-res (hash-ref ver-reg-resp "result")))
                 (check (hash-ref ver-reg-resp "ok") => #t)
                 (check (hash-ref ver-reg-res "status") => "regression-reopen-required")
                 (check (if (member "winning-hypothesis-contradicted"
                                    (hash-ref ver-reg-res "reopen_reasons")) #t #f) => #t)
                 (check (hash-ref ver-reg-res "competing_hypothesis_count") => 3)
                 (check (hash-ref ver-reg-res "zone1_prefix_digest") => z1-env)
                 (check (wal-counts db-path entry) => counts-after-redeem))))))
         (finally (delete-tree! tmp)))))))
