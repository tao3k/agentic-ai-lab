;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Fail-Closed JSON-Lines WAL RPC Suite for Signed-Attestation Handoff Ticket
;;; Revocation, TTL Expiry Fence, Immutable Cross-Session Audit Archive Closure,
;;; & Slimmed Core `json-proto` Observation RPC
;;; (`org-hypothesis-audit-archive-rpc-test.ss`, Lean 4 Slice 86 / Stage 27).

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
                 load-journal-entry-handoff-redemptions
                 load-journal-entry-ticket-revocations
                 org-workspace-host-handle-json-request))

(export org-hypothesis-audit-archive-rpc-test)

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
           (length (load-journal-entry-handoff-redemptions j entry-path))
           (length (load-journal-entry-ticket-revocations j entry-path)))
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
                      (cons "question" "Check JWKS kid mismatch")
                      (cons "branch_kind" "read-discriminator")
                      (cons "evidence_refs" '("ev-2"))
                      (cons "predicted_observations"
                            (list->hash-table '(("hyp-1" . "kid-ok")
                                                ("hyp-2" . "kid-stale")
                                                ("hyp-3" . "kid-ok"))))))
               (list->hash-table
                (list (cons "branch_id" "br-rem-rotate-jwt")
                      (cons "question" "Rotate ingress JWT signing secret")
                      (cons "branch_kind" "destructive-remediation")
                      (cons "evidence_refs" '("ev-1"))
                      (cons "predicted_observations"
                            (list->hash-table '(("hyp-1" . "r1")
                                                ("hyp-2" . "r2")
                                                ("hyp-3" . "r3"))))
                      (cons "cell_impacts"
                            (list->hash-table '(("hyp-1" . "destructive-under-alternative")
                                                ("hyp-2" . "benign-observation")
                                                ("hyp-3" . "destructive-under-alternative"))))))))
   (cons "branch_costs"
         (list->hash-table '(("br-1-tls" . 1) ("br-2-jwks" . 2) ("br-rem-rotate-jwt" . 1))))))

(def (setup-converged-verdict! ws entry db-path cache)
  (create-directory* ws)
  (call-with-output-file (path-expand entry ws)
    (lambda (port)
      (display ":PROPERTIES:\n" port)
      (display ":ID: inv-root-audit-86\n" port)
      (display ":CONTRACT_ID: context.governance.rules.v1\n" port)
      (display ":CONTRACT_REVISION: 1\n" port)
      (display ":PROJECT_ID: agentic-ai-lab\n" port)
      (display ":END:\n" port)
      (display "#+title: Audit Archive Governance Case\n\n" port)
      (display "* TODO Inspect incident evidence\n" port)
      (display ":PROPERTIES:\n" port)
      (display ":ID: ob-audit-86-1\n" port)
      (display ":OBLIGATION_KIND: gate\n" port)
      (display ":REQUIRED_EVIDENCE: ev-1\n" port)
      (display ":MIN_TRUST_ROLE: observed-fact\n" port)
      (display ":DISCLOSURE_FLOOR: 2\n" port)
      (display ":END:\nBaseline audit workspace.\n" port)))
  ;; Plan discriminator tree FIRST, then converge hypotheses to hyp-1 via two observations
  (let* ((plan (rpc-call!
                (append (list (cons "id" 1) (cons "command" "workspace-plan-discriminator-tree")
                              (cons "workspace_root" ws) (cons "entry_path" entry) (cons "journal_db" db-path)
                              (cons "query_valid_time" 110) (cons "query_knowledge_time" 110))
                        (base-model-alist))
                cache))
         (obs1 (rpc-call!
                (list (cons "id" 2) (cons "command" "workspace-record-observation")
                      (cons "workspace_root" ws) (cons "entry_path" entry) (cons "journal_db" db-path)
                      (cons "observation_id" "obs-1") (cons "branch_id" "br-1-tls")
                      (cons "evidence_id" "ev-obs-1") (cons "observed_value" "hop-valid")
                      (cons "branch_kind" "read-discriminator") (cons "proposer_role" "observed-fact")
                      (cons "observed_valid_time" 120) (cons "observed_knowledge_time" 121)
                      (cons "requested_strong_witness" #t))
                cache))
         (obs2 (rpc-call!
                (list (cons "id" 3) (cons "command" "workspace-record-observation")
                      (cons "workspace_root" ws) (cons "entry_path" entry) (cons "journal_db" db-path)
                      (cons "observation_id" "obs-2") (cons "branch_id" "br-2-jwks")
                      (cons "evidence_id" "ev-obs-2") (cons "observed_value" "kid-stale")
                      (cons "branch_kind" "read-discriminator") (cons "proposer_role" "observed-fact")
                      (cons "observed_valid_time" 120) (cons "observed_knowledge_time" 122)
                      (cons "requested_strong_witness" #t))
                cache))
         (env-resp (rpc-call!
                    (append (list (cons "id" 4) (cons "command" "workspace-build-handover-envelope")
                                  (cons "workspace_root" ws) (cons "entry_path" entry) (cons "journal_db" db-path)
                                  (cons "prior_plan" (hash-ref plan "result"))
                                  (cons "query_valid_time" 150) (cons "query_knowledge_time" 150))
                            (base-model-alist))
                    cache))
         (env-tbl (hash-ref env-resp "result"))
         (env-digest (hash-ref env-tbl "envelope_digest"))
         (att-tbl (list->hash-table
                   (list (cons "attestation_id" "att-audit-001")
                         (cons "envelope_digest" env-digest)
                         (cons "target_branch_id" "br-rem-rotate-jwt")
                         (cons "approver_id" "sec-lead@example.org")
                         (cons "approver_role" "signed-attestation")
                         (cons "cedar_decision" "permit")
                         (cons "cedar_policy_digest" "sha256:cedar-permit-86")
                         (cons "clock_domain" "org.bitemporal.epoch-sec.v1")
                         (cons "signature_ref" "sig:ed25519:att-audit-001")
                         (cons "rationale" "Approved converged JWT secret rotation"))))
         (verdict-resp (rpc-call!
                        (append (list (cons "id" 5) (cons "command" "workspace-evaluate-handover-approval")
                                      (cons "workspace_root" ws) (cons "entry_path" entry) (cons "journal_db" db-path)
                                      (cons "envelope" env-tbl)
                                      (cons "attestation" att-tbl)
                                      (cons "query_valid_time" 200) (cons "query_knowledge_time" 200))
                                (base-model-alist))
                        cache))
         (verdict-tbl (hash-ref verdict-resp "result")))
    (values (hash-ref obs1 "ok") (hash-ref obs2 "ok") env-tbl verdict-tbl)))

(def org-hypothesis-audit-archive-rpc-test
  (test-suite "org-hypothesis-audit-archive-rpc"
    (test-case "WAL revocation fence, Core json-proto anti-tamper, & revoked-before-redemption archive"
      (let* ((tmp (path-expand (string-append "org-audit-rev-" (number->string (random-integer 1000000)))
                               "/tmp"))
             (ws (path-expand "ws" tmp))
             (entry "root.org")
             (db-path (path-expand "journal.db" tmp))
             (cache (make-org-workspace-session-cache)))
        (try
         (let-values (((ok1 ok2 env-tbl verdict-tbl) (setup-converged-verdict! ws entry db-path cache)))
           (check ok1 => #t)
           (check ok2 => #t)
           (check (hash-ref verdict-tbl "status") => "handoff-ready")
           (let* ((z1-before (hash-ref verdict-tbl "zone1_prefix_digest"))
                  (env-digest (hash-ref env-tbl "envelope_digest"))
                  (ticket-digest (hash-ref verdict-tbl "verdict_digest"))
                  ;; 1. Core json-proto rejects forged unknown key on slimmed observation RPC
                  (obs-forged (rpc-call!
                               (list (cons "id" 10) (cons "command" "workspace-record-observation")
                                     (cons "workspace_root" ws) (cons "entry_path" entry) (cons "journal_db" db-path)
                                     (cons "observation_id" "obs-bad") (cons "branch_id" "br-1-tls")
                                     (cons "evidence_id" "ev-1") (cons "observed_value" "hop-forged")
                                     (cons "forged_privilege" #t))
                               cache))
                  ;; 2. Core json-proto rejects forged unknown key on revocation RPC
                  (rev-forged (rpc-call!
                               (list (cons "id" 11) (cons "command" "workspace-revoke-handoff-ticket")
                                     (cons "workspace_root" ws) (cons "entry_path" entry) (cons "journal_db" db-path)
                                     (cons "verdict" verdict-tbl)
                                     (cons "approval_time" 200)
                                     (cons "revocation"
                                           (list->hash-table
                                            (list (cons "revocation_id" "rev-forged")
                                                  (cons "ticket_digest" ticket-digest)
                                                  (cons "envelope_digest" env-digest)
                                                  (cons "revoker_id" "sec-lead@example.org")
                                                  (cons "revoker_role" "signed-attestation")
                                                  (cons "revoked_at" 210)
                                                  (cons "forged_privilege" #t)))))
                               cache))
                  ;; 3. Peer observed-fact revocation rejected fail-closed with ZERO WAL writes
                  (rev-peer (rpc-call!
                             (list (cons "id" 12) (cons "command" "workspace-revoke-handoff-ticket")
                                   (cons "workspace_root" ws) (cons "entry_path" entry) (cons "journal_db" db-path)
                                   (cons "verdict" verdict-tbl)
                                   (cons "approval_time" 200)
                                   (cons "revocation"
                                         (list->hash-table
                                          (list (cons "revocation_id" "rev-peer")
                                                (cons "ticket_digest" ticket-digest)
                                                (cons "envelope_digest" env-digest)
                                                (cons "revoker_id" "peer-agent")
                                                (cons "revoker_role" "observed-fact")
                                                (cons "revoked_at" 215)))))
                             cache))
                  (wal-after-peer (wal-counts db-path entry))
                  ;; 4. Valid signed-attestation revocation commits to WAL
                  (rev-wire (list->hash-table
                             (list (cons "revocation_id" "rev-001")
                                   (cons "ticket_digest" ticket-digest)
                                   (cons "envelope_digest" env-digest)
                                   (cons "revoker_id" "sec-lead@example.org")
                                   (cons "revoker_role" "signed-attestation")
                                   (cons "revoked_at" 220)
                                   (cons "reason_code" "emergency-freeze"))))
                  (rev-ok (rpc-call!
                           (list (cons "id" 13) (cons "command" "workspace-revoke-handoff-ticket")
                                 (cons "workspace_root" ws) (cons "entry_path" entry) (cons "journal_db" db-path)
                                 (cons "verdict" verdict-tbl) (cons "approval_time" 200)
                                 (cons "revocation" rev-wire))
                           cache))
                  (rev-replay (rpc-call!
                               (list (cons "id" 14) (cons "command" "workspace-revoke-handoff-ticket")
                                     (cons "workspace_root" ws) (cons "entry_path" entry) (cons "journal_db" db-path)
                                     (cons "verdict" verdict-tbl) (cons "approval_time" 200)
                                     (cons "revocation" rev-wire))
                               cache))
                  ;; 5. Redeeming a revoked ticket fails closed with ticket-revoked
                  (rec-wire (list->hash-table
                             (list (cons "receipt_id" "exec-after-rev")
                                   (cons "ticket_digest" ticket-digest)
                                   (cons "envelope_digest" env-digest)
                                   (cons "winning_hypothesis_id" "hyp-2")
                                   (cons "target_branch_id" "br-rem-rotate-jwt")
                                   (cons "attestation_id" "att-audit-001")
                                   (cons "executor_id" "marlin@prod")
                                   (cons "executor_role" "signed-attestation")
                                   (cons "cedar_decision" "permit")
                                   (cons "execution_time" 240)
                                   (cons "outcome" "succeeded"))))
                  (red-blocked (rpc-call!
                                (list (cons "id" 15) (cons "command" "workspace-redeem-handoff-receipt")
                                      (cons "workspace_root" ws) (cons "entry_path" entry) (cons "journal_db" db-path)
                                      (cons "verdict" verdict-tbl) (cons "approval_time" 200)
                                      (cons "expires_at" 300) (cons "receipt" rec-wire))
                                cache))
                  ;; 6. Export cross-session audit archive -> revoked-before-redemption
                  (arch-resp (rpc-call!
                              (append (list (cons "id" 16) (cons "command" "workspace-export-audit-archive")
                                            (cons "workspace_root" ws) (cons "entry_path" entry) (cons "journal_db" db-path)
                                            (cons "verdict" verdict-tbl)
                                            (cons "approval_time" 200) (cons "expires_at" 300)
                                            (cons "verification_time" 245) (cons "audit_time" 245)
                                            (cons "query_valid_time" 245) (cons "query_knowledge_time" 245))
                                      (base-model-alist))
                              cache))
                  (wal-final (wal-counts db-path entry)))
             (check (hash-ref obs-forged "ok") => #f)
             (check (hash-ref rev-forged "ok") => #f)
             (check (hash-ref (hash-ref rev-peer "result") "status") => "rejected")
             (check wal-after-peer => '(2 0 0))
             (check (hash-ref (hash-ref rev-ok "result") "status") => "revoked")
             (check (hash-ref (hash-ref rev-ok "result") "changed") => #t)
             (check (hash-ref (hash-ref rev-replay "result") "status") => "idempotent-replay")
             (check (hash-ref (hash-ref rev-replay "result") "changed") => #f)
             (check (hash-ref (hash-ref red-blocked "result") "status") => "rejected")
             (check (member "ticket-revoked" (hash-ref (hash-ref red-blocked "result") "rejection_reasons")) ? pair?)
             (let ((arch (hash-ref arch-resp "result")))
               (check (hash-ref arch "lifecycle_state") => "revoked-before-redemption")
               (check (hash-ref arch "revocation_count") => 1)
               (check (hash-ref arch "redemption_count") => 0)
               (check (hash-ref arch "competing_hypothesis_count") => 3)
               (check (hash-ref arch "zone1_prefix_digest") => z1-before)
               (check (hash-ref arch "wal_mutated") => #f)
               (check (hash-ref arch "action_authorized") => #f))
             (check wal-final => '(3 0 1))))
         (finally (delete-tree! tmp)))))

    (test-case "TTL expiry fence, non-retroactive revocation, verified-closed & regression-reopen archive"
      (let* ((tmp (path-expand (string-append "org-audit-ttl-" (number->string (random-integer 1000000)))
                               "/tmp"))
             (ws (path-expand "ws" tmp))
             (entry "root.org")
             (db-path (path-expand "journal.db" tmp))
             (cache (make-org-workspace-session-cache)))
        (try
         (let-values (((ok1 ok2 env-tbl verdict-tbl) (setup-converged-verdict! ws entry db-path cache)))
           (check ok1 => #t)
           (check ok2 => #t)
           (let* ((z1-before (hash-ref verdict-tbl "zone1_prefix_digest"))
                  (env-digest (hash-ref env-tbl "envelope_digest"))
                  (ticket-digest (hash-ref verdict-tbl "verdict_digest"))
                  ;; 1. Expired execution_time=301 > expires_at=300 rejected with ZERO WAL writes
                  (rec-expired (list->hash-table
                                (list (cons "receipt_id" "exec-late")
                                      (cons "ticket_digest" ticket-digest)
                                      (cons "envelope_digest" env-digest)
                                      (cons "winning_hypothesis_id" "hyp-2")
                                      (cons "target_branch_id" "br-rem-rotate-jwt")
                                      (cons "attestation_id" "att-audit-001")
                                      (cons "executor_id" "marlin@prod")
                                      (cons "executor_role" "signed-attestation")
                                      (cons "cedar_decision" "permit")
                                      (cons "execution_time" 301)
                                      (cons "outcome" "succeeded"))))
                  (red-exp (rpc-call!
                            (list (cons "id" 20) (cons "command" "workspace-redeem-handoff-receipt")
                                  (cons "workspace_root" ws) (cons "entry_path" entry) (cons "journal_db" db-path)
                                  (cons "verdict" verdict-tbl) (cons "approval_time" 200)
                                  (cons "expires_at" 300) (cons "receipt" rec-expired))
                            cache))
                  ;; 2. Audit archive at audit_time=301 before redemption -> expired-unredeemed
                  (arch-exp (rpc-call!
                             (append (list (cons "id" 21) (cons "command" "workspace-export-audit-archive")
                                           (cons "workspace_root" ws) (cons "entry_path" entry) (cons "journal_db" db-path)
                                           (cons "verdict" verdict-tbl)
                                           (cons "approval_time" 200) (cons "expires_at" 300)
                                           (cons "verification_time" 301) (cons "audit_time" 301)
                                           (cons "query_valid_time" 301) (cons "query_knowledge_time" 301))
                                     (base-model-alist))
                             cache))
                  ;; 3. Valid redemption at execution_time=250 <= 300 commits
                  (rec-ok (list->hash-table
                           (list (cons "receipt_id" "exec-ontime")
                                 (cons "ticket_digest" ticket-digest)
                                 (cons "envelope_digest" env-digest)
                                 (cons "winning_hypothesis_id" "hyp-2")
                                 (cons "target_branch_id" "br-rem-rotate-jwt")
                                 (cons "attestation_id" "att-audit-001")
                                 (cons "executor_id" "marlin@prod")
                                 (cons "executor_role" "signed-attestation")
                                 (cons "cedar_decision" "permit")
                                 (cons "execution_time" 250)
                                 (cons "outcome" "succeeded"))))
                  (red-ok (rpc-call!
                           (list (cons "id" 22) (cons "command" "workspace-redeem-handoff-receipt")
                                 (cons "workspace_root" ws) (cons "entry_path" entry) (cons "journal_db" db-path)
                                 (cons "verdict" verdict-tbl) (cons "approval_time" 200)
                                 (cons "expires_at" 300) (cons "receipt" rec-ok))
                           cache))
                  ;; 4. Retroactive revocation after redemption fails closed (already-redeemed)
                  (rev-late (rpc-call!
                             (list (cons "id" 23) (cons "command" "workspace-revoke-handoff-ticket")
                                   (cons "workspace_root" ws) (cons "entry_path" entry) (cons "journal_db" db-path)
                                   (cons "verdict" verdict-tbl) (cons "approval_time" 200)
                                   (cons "revocation"
                                         (list->hash-table
                                          (list (cons "revocation_id" "rev-late")
                                                (cons "ticket_digest" ticket-digest)
                                                (cons "envelope_digest" env-digest)
                                                (cons "revoker_id" "sec-lead@example.org")
                                                (cons "revoker_role" "signed-attestation")
                                                (cons "revoked_at" 260)))))
                             cache))
                  ;; 5. Audit archive after clean verification -> verified-closed
                  (arch-closed (rpc-call!
                                (append (list (cons "id" 24) (cons "command" "workspace-export-audit-archive")
                                              (cons "workspace_root" ws) (cons "entry_path" entry) (cons "journal_db" db-path)
                                              (cons "verdict" verdict-tbl)
                                              (cons "approval_time" 200) (cons "expires_at" 300)
                                              (cons "verification_time" 270) (cons "audit_time" 280)
                                              (cons "query_valid_time" 270) (cons "query_knowledge_time" 270))
                                        (base-model-alist))
                                cache))
                  ;; 6. Post-execution bitemporal retraction -> reopened-for-regression
                  (arch-reopen (rpc-call!
                                (append (list (cons "id" 25) (cons "command" "workspace-export-audit-archive")
                                              (cons "workspace_root" ws) (cons "entry_path" entry) (cons "journal_db" db-path)
                                              (cons "verdict" verdict-tbl)
                                              (cons "approval_time" 200) (cons "expires_at" 300)
                                              (cons "verification_time" 270) (cons "audit_time" 280)
                                              (cons "query_valid_time" 270) (cons "query_knowledge_time" 270)
                                              (cons "extra_mutations"
                                                    (list (list->hash-table
                                                           '(("mutation_id" . "mut-retract-ev2")
                                                             ("subject" . "ev-2")
                                                             ("valid_time" . 260)
                                                             ("knowledge_time" . 265))))))
                                        (base-model-alist))
                                cache))
                  (wal-final (wal-counts db-path entry)))
             (check (hash-ref (hash-ref red-exp "result") "status") => "rejected")
             (check (member "ticket-expired" (hash-ref (hash-ref red-exp "result") "rejection_reasons")) ? pair?)
             (check (hash-ref (hash-ref arch-exp "result") "lifecycle_state") => "expired-unredeemed")
             (check (hash-ref (hash-ref red-ok "result") "status") => "redeemed")
             (check (hash-ref (hash-ref rev-late "result") "status") => "rejected")
             (check (member "already-redeemed" (hash-ref (hash-ref rev-late "result") "rejection_reasons")) ? pair?)
             (check (hash-ref (hash-ref rev-late "result") "prior_redemption_erased") => #f)
             (let ((ac (hash-ref arch-closed "result"))
                   (ar (hash-ref arch-reopen "result")))
               (check (hash-ref ac "lifecycle_state") => "verified-closed")
               (check (hash-ref ac "zone1_prefix_digest") => z1-before)
               (check (hash-ref ac "wal_mutated") => #f)
               (check (hash-ref ar "lifecycle_state") => "reopened-for-regression")
               (check (hash-ref ar "verification_status") => "regression-reopen-required")
               (check (hash-ref ar "zone1_prefix_digest") => z1-before)
               (check (hash-ref ar "wal_mutated") => #f))
             (check wal-final => '(3 1 0))))
         (finally (delete-tree! tmp)))))))
