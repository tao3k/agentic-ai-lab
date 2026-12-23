;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Fail-Closed JSON-Lines WAL RPC Suite for Offline Audit Archive Verification,
;;; Cross-Session Multi-Archive Custody Diff, & Slimmed Core `json-proto`
;;; Evidence Frontier RPC
;;; (`org-hypothesis-audit-verifier-rpc-test.ss`, Lean 4 Slice 87 / Stage 28).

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

(export org-hypothesis-audit-verifier-rpc-test)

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

(def (clone-hash-with tbl key val)
  (let ((out (make-hash-table)))
    (hash-for-each (lambda (k v) (hash-put! out k v)) tbl)
    (hash-put! out key val)
    out))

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
      (display ":ID: inv-root-audit-87\n" port)
      (display ":CONTRACT_ID: context.governance.rules.v1\n" port)
      (display ":CONTRACT_REVISION: 1\n" port)
      (display ":PROJECT_ID: agentic-ai-lab\n" port)
      (display ":END:\n" port)
      (display "#+title: Audit Verifier Governance Case\n\n" port)
      (display "* TODO Inspect incident evidence\n" port)
      (display ":PROPERTIES:\n" port)
      (display ":ID: ob-audit-87-1\n" port)
      (display ":OBLIGATION_KIND: gate\n" port)
      (display ":REQUIRED_EVIDENCE: ev-1\n" port)
      (display ":MIN_TRUST_ROLE: observed-fact\n" port)
      (display ":DISCLOSURE_FLOOR: 2\n" port)
      (display ":END:\nBaseline audit verifier workspace.\n" port)))
  (let* ((plan (rpc-call!
                (append (list (cons "id" 1) (cons "command" "workspace-plan-discriminator-tree")
                              (cons "workspace_root" ws) (cons "entry_path" entry) (cons "journal_db" db-path)
                              (cons "query_valid_time" 110) (cons "query_knowledge_time" 110))
                        (base-model-alist))
                cache))
         (r1 (rpc-call!
              (list (cons "id" 2) (cons "command" "workspace-record-observation")
                    (cons "workspace_root" ws) (cons "entry_path" entry) (cons "journal_db" db-path)
                    (cons "observation_id" "obs-87-1") (cons "branch_id" "br-1-tls")
                    (cons "evidence_id" "ev-obs-87-1") (cons "observed_value" "hop-valid")
                    (cons "branch_kind" "read-discriminator") (cons "proposer_role" "observed-fact")
                    (cons "observed_valid_time" 120) (cons "observed_knowledge_time" 121)
                    (cons "requested_strong_witness" #t))
              cache))
         (r2 (rpc-call!
              (list (cons "id" 3) (cons "command" "workspace-record-observation")
                    (cons "workspace_root" ws) (cons "entry_path" entry) (cons "journal_db" db-path)
                    (cons "observation_id" "obs-87-2") (cons "branch_id" "br-2-jwks")
                    (cons "evidence_id" "ev-obs-87-2") (cons "observed_value" "kid-stale")
                    (cons "branch_kind" "read-discriminator") (cons "proposer_role" "observed-fact")
                    (cons "observed_valid_time" 120) (cons "observed_knowledge_time" 122)
                    (cons "requested_strong_witness" #t))
              cache))
         (env-resp (rpc-call!
                    (append (list (cons "id" 4) (cons "command" "workspace-build-handover-envelope")
                                  (cons "workspace_root" ws) (cons "entry_path" entry) (cons "journal_db" db-path)
                                  (cons "query_valid_time" 150) (cons "query_knowledge_time" 150)
                                  (cons "prior_plan" (hash-ref plan "result")))
                            (base-model-alist))
                    cache))
         (env (hash-ref env-resp "result"))
         (env-digest (hash-ref env "envelope_digest"))
         (verdict-resp (rpc-call!
                        (append
                         (list (cons "id" 5) (cons "command" "workspace-evaluate-handover-approval")
                               (cons "workspace_root" ws) (cons "entry_path" entry) (cons "journal_db" db-path)
                               (cons "query_valid_time" 160) (cons "query_knowledge_time" 160)
                               (cons "envelope" env)
                               (cons "attestation"
                                     (list->hash-table
                                      (list (cons "attestation_id" "att-87-1")
                                            (cons "envelope_digest" env-digest)
                                            (cons "target_branch_id" "br-rem-rotate-jwt")
                                            (cons "approver_id" "sec-lead@example.org")
                                            (cons "approver_role" "signed-attestation")
                                            (cons "cedar_decision" "permit")
                                            (cons "cedar_policy_digest" "sha256:cedar-87")
                                            (cons "clock_domain" "org.bitemporal.epoch-sec.v1")
                                            (cons "signature_ref" "sig:kms-87")
                                            (cons "rationale" "Signed handoff approval")))))
                         (base-model-alist))
                        cache)))
    (values (hash-ref r1 "ok") (hash-ref r2 "ok") env (hash-ref verdict-resp "result"))))

(def org-hypothesis-audit-verifier-rpc-test
  (test-suite "Org-Context WAL JSON-RPC Offline Audit Verifier, Custody Diff & Slimmed Evidence RPC (Slice 87 / Stage 28)"

    (test-case "Core json-proto rejects forged unknown keys on evidence-frontier, verify-audit-archive, and diff-audit-archives"
      (let* ((bad-ev (rpc-call!
                      (list (cons "id" "bad-ev-1")
                            (cons "command" "reconcile-evidence-frontier")
                            (cons "prior_entries"
                                  (list (list->hash-table
                                         '(("entry_id" . "e1") ("subject" . "s1")
                                           ("forged_unknown_key" . #t))))))
                      #f))
             (bad-diff (rpc-call!
                        (list (cons "id" "bad-diff-1")
                              (cons "command" "workspace-diff-audit-archives")
                              (cons "before_archive"
                                    (list->hash-table
                                     '(("archive_digest" . "sha256:a1")
                                       ("envelope_digest" . "sha256:e1")
                                       ("forged_extra_slot" . "evil"))))
                              (cons "after_archive"
                                    (list->hash-table
                                     '(("archive_digest" . "sha256:a1")
                                       ("envelope_digest" . "sha256:e1")))))
                        #f)))
        (check (hash-ref bad-ev "ok") => #f)
        (check (hash-ref bad-diff "ok") => #f)))

    (test-case "End-to-end WAL export -> cold replay verify -> tamper rejection -> cross-session custody diff"
      (let* ((tmp (path-expand (string-append "org-audit-verifier-rpc-"
                                              (number->string (random-integer 1000000)))
                               "/tmp"))
             (ws (path-expand "ws" tmp))
             (entry "incident.org")
             (db-path (path-expand "journal.db" tmp))
             (cache (make-org-workspace-session-cache)))
        (try
         (let-values (((ok1 ok2 env verdict) (setup-converged-verdict! ws entry db-path cache)))
           (check ok1 => #t)
           (check ok2 => #t)
           (check (hash-ref verdict "status") => "handoff-ready")
           (let* ((env-digest (hash-ref env "envelope_digest"))
                  (ticket-digest (hash-ref verdict "verdict_digest"))
                  (winning-hyp (hash-ref verdict "bound_winning_hypothesis_id"))
                  ;; 1. Export Archive #1 (awaiting-redemption, t=180)
                  (exp1 (rpc-call!
                         (append
                          (list (cons "id" 10) (cons "command" "workspace-export-audit-archive")
                                (cons "workspace_root" ws) (cons "entry_path" entry) (cons "journal_db" db-path)
                                (cons "query_valid_time" 180) (cons "query_knowledge_time" 180)
                                (cons "verdict" verdict) (cons "envelope_digest" env-digest)
                                (cons "approval_time" 160) (cons "expires_at" 250)
                                (cons "verification_time" 180) (cons "audit_time" 180))
                          (base-model-alist))
                         cache))
                  (arch1 (hash-ref exp1 "result"))
                  (z1-initial (hash-ref arch1 "zone1_prefix_digest"))
                  (wal-before-verify (wal-counts db-path entry))
                  ;; 2. Cold-replay verify Archive #1 -> verified-authentic, ZERO WAL writes
                  (ver1 (rpc-call!
                         (append
                          (list (cons "id" 11) (cons "command" "workspace-verify-audit-archive")
                                (cons "workspace_root" ws) (cons "entry_path" entry) (cons "journal_db" db-path)
                                (cons "query_valid_time" 180) (cons "query_knowledge_time" 180)
                                (cons "verdict" verdict) (cons "envelope_digest" env-digest)
                                (cons "approval_time" 160) (cons "expires_at" 250)
                                (cons "verification_time" 180) (cons "audit_time" 180)
                                (cons "claimed_archive" arch1))
                          (base-model-alist))
                         cache))
                  (ver1-res (hash-ref ver1 "result"))
                  (wal-after-verify (wal-counts db-path entry)))
             (check (hash-ref exp1 "ok") => #t)
             (check (hash-ref arch1 "lifecycle_state") => "awaiting-redemption")
             (check (hash-ref ver1 "ok") => #t)
             (check (hash-ref ver1-res "status") => "verified-authentic")
             (check (hash-ref ver1-res "tamper_reasons") => '())
             (check (hash-ref ver1-res "zone1_zero_drift") => #t)
             (check (hash-ref ver1-res "competing_hypotheses_preserved") => #t)
             (check (hash-ref ver1-res "zero_authority_verified") => #t)
             (check (hash-ref ver1-res "action_authorized") => #f)
             (check (hash-ref ver1-res "wal_mutated") => #f)
             (check (hash-ref ver1-res "zone1_prefix_digest") => z1-initial)
             (check wal-after-verify => wal-before-verify)

             ;; 3. Adversarial tamper checks via RPC (digest, zone1 drift, authority escalation, collapse)
             (let* ((tampered-dig (clone-hash-with arch1 "archive_digest" "sha256:forged-87"))
                    (tampered-z1 (clone-hash-with arch1 "zone1_prefix_digest" "sha256:drifted-z1"))
                    (tampered-auth (clone-hash-with arch1 "action_authorized" #t))
                    (tampered-col (clone-hash-with arch1 "favored_path_collapsed" #t))
                    (forged-key (clone-hash-with arch1 "unrecognized_key" 123))
                    (v-dig (hash-ref
                            (rpc-call!
                             (append
                              (list (cons "id" 12) (cons "command" "workspace-verify-audit-archive")
                                    (cons "workspace_root" ws) (cons "entry_path" entry) (cons "journal_db" db-path)
                                    (cons "query_valid_time" 180) (cons "query_knowledge_time" 180)
                                    (cons "verdict" verdict) (cons "envelope_digest" env-digest)
                                    (cons "approval_time" 160) (cons "expires_at" 250)
                                    (cons "verification_time" 180) (cons "audit_time" 180)
                                    (cons "claimed_archive" tampered-dig))
                              (base-model-alist))
                             cache)
                            "result"))
                    (v-z1 (hash-ref
                           (rpc-call!
                            (append
                             (list (cons "id" 13) (cons "command" "workspace-verify-audit-archive")
                                   (cons "workspace_root" ws) (cons "entry_path" entry) (cons "journal_db" db-path)
                                   (cons "query_valid_time" 180) (cons "query_knowledge_time" 180)
                                   (cons "verdict" verdict) (cons "envelope_digest" env-digest)
                                   (cons "approval_time" 160) (cons "expires_at" 250)
                                   (cons "verification_time" 180) (cons "audit_time" 180)
                                   (cons "claimed_archive" tampered-z1))
                             (base-model-alist))
                            cache)
                           "result"))
                    (v-auth (hash-ref
                             (rpc-call!
                              (append
                               (list (cons "id" 14) (cons "command" "workspace-verify-audit-archive")
                                     (cons "workspace_root" ws) (cons "entry_path" entry) (cons "journal_db" db-path)
                                     (cons "query_valid_time" 180) (cons "query_knowledge_time" 180)
                                     (cons "verdict" verdict) (cons "envelope_digest" env-digest)
                                     (cons "approval_time" 160) (cons "expires_at" 250)
                                     (cons "verification_time" 180) (cons "audit_time" 180)
                                     (cons "claimed_archive" tampered-auth))
                               (base-model-alist))
                              cache)
                             "result"))
                    (v-col (hash-ref
                            (rpc-call!
                             (append
                              (list (cons "id" 15) (cons "command" "workspace-verify-audit-archive")
                                    (cons "workspace_root" ws) (cons "entry_path" entry) (cons "journal_db" db-path)
                                    (cons "query_valid_time" 180) (cons "query_knowledge_time" 180)
                                    (cons "verdict" verdict) (cons "envelope_digest" env-digest)
                                    (cons "approval_time" 160) (cons "expires_at" 250)
                                    (cons "verification_time" 180) (cons "audit_time" 180)
                                    (cons "claimed_archive" tampered-col))
                              (base-model-alist))
                             cache)
                            "result"))
                    (v-forged (rpc-call!
                               (append
                                (list (cons "id" 16) (cons "command" "workspace-verify-audit-archive")
                                      (cons "workspace_root" ws) (cons "entry_path" entry) (cons "journal_db" db-path)
                                      (cons "query_valid_time" 180) (cons "query_knowledge_time" 180)
                                      (cons "verdict" verdict) (cons "envelope_digest" env-digest)
                                      (cons "approval_time" 160) (cons "expires_at" 250)
                                      (cons "verification_time" 180) (cons "audit_time" 180)
                                      (cons "claimed_archive" forged-key))
                                (base-model-alist))
                               cache)))
               (check (hash-ref v-dig "status") => "tampered-or-drifted")
               (check (if (member "archive-digest-mismatch" (hash-ref v-dig "tamper_reasons")) #t #f) => #t)
               (check (hash-ref v-z1 "status") => "tampered-or-drifted")
               (check (hash-ref v-z1 "zone1_zero_drift") => #f)
               (check (if (member "zone1-prefix-drift" (hash-ref v-z1 "tamper_reasons")) #t #f) => #t)
               (check (hash-ref v-auth "status") => "tampered-or-drifted")
               (check (hash-ref v-auth "zero_authority_verified") => #f)
               (check (if (member "authority-escalation-detected" (hash-ref v-auth "tamper_reasons")) #t #f) => #t)
               (check (hash-ref v-col "status") => "tampered-or-drifted")
               (check (hash-ref v-col "competing_hypotheses_preserved") => #f)
               (check (if (member "competing-hypothesis-collapsed" (hash-ref v-col "tamper_reasons")) #t #f) => #t)
               (check (hash-ref v-forged "ok") => #f))

             ;; 4. Redeem ticket in WAL -> Export Archive #2 (verified-closed) -> Export Archive #3 (reopened-for-regression)
             (let* ((red (rpc-call!
                          (append
                           (list (cons "id" 20) (cons "command" "workspace-redeem-handoff-receipt")
                                 (cons "workspace_root" ws) (cons "entry_path" entry) (cons "journal_db" db-path)
                                 (cons "query_valid_time" 210) (cons "query_knowledge_time" 210)
                                 (cons "verdict" verdict)
                                 (cons "sealed_clock_domain" "org.bitemporal.epoch-sec.v1")
                                 (cons "approval_time" 160) (cons "expires_at" 250)
                                 (cons "receipt"
                                       (list->hash-table
                                        (list (cons "receipt_id" "rec-87-1")
                                              (cons "ticket_digest" ticket-digest)
                                              (cons "envelope_digest" env-digest)
                                              (cons "winning_hypothesis_id" winning-hyp)
                                              (cons "target_branch_id" "br-rem-rotate-jwt")
                                              (cons "attestation_id" "att-87-1")
                                              (cons "executor_id" "marlin-runner-87")
                                              (cons "executor_role" "signed-attestation")
                                              (cons "cedar_decision" "permit")
                                              (cons "cedar_policy_digest" "sha256:cedar-87")
                                              (cons "clock_domain" "org.bitemporal.epoch-sec.v1")
                                              (cons "execution_time" 210)
                                              (cons "outcome" "succeeded")
                                              (cons "summary" "Rotated JWT signing key")))))
                           (base-model-alist))
                          cache))
                    (exp2 (rpc-call!
                           (append
                            (list (cons "id" 21) (cons "command" "workspace-export-audit-archive")
                                  (cons "workspace_root" ws) (cons "entry_path" entry) (cons "journal_db" db-path)
                                  (cons "query_valid_time" 220) (cons "query_knowledge_time" 220)
                                  (cons "verdict" verdict) (cons "envelope_digest" env-digest)
                                  (cons "approval_time" 160) (cons "expires_at" 250)
                                  (cons "verification_time" 220) (cons "audit_time" 220))
                            (base-model-alist))
                           cache))
                    (arch2 (hash-ref exp2 "result"))
                    (exp3 (rpc-call!
                           (append
                            (list (cons "id" 22) (cons "command" "workspace-export-audit-archive")
                                  (cons "workspace_root" ws) (cons "entry_path" entry) (cons "journal_db" db-path)
                                  (cons "query_valid_time" 240) (cons "query_knowledge_time" 240)
                                  (cons "verdict" verdict) (cons "envelope_digest" env-digest)
                                  (cons "approval_time" 160) (cons "expires_at" 250)
                                  (cons "verification_time" 240) (cons "audit_time" 240)
                                  (cons "extra_mutations"
                                        (list (list->hash-table
                                               '(("mutation_id" . "mut-late-87")
                                                 ("subject" . "ev-2")
                                                 ("valid_time" . 105)
                                                 ("knowledge_time" . 235))))))
                            (base-model-alist))
                           cache))
                    (arch3 (hash-ref exp3 "result"))
                    (wal-before-diffs (wal-counts db-path entry))
                    ;; 5. Pure offline custody diffs (no journal_db or workspace_root needed!)
                    (d-same (hash-ref
                             (rpc-call!
                              (list (cons "id" 30) (cons "command" "workspace-diff-audit-archives")
                                    (cons "before_archive" arch2) (cons "after_archive" arch2))
                              cache)
                             "result"))
                    (d-adv (hash-ref
                            (rpc-call!
                             (list (cons "id" 31) (cons "command" "workspace-diff-audit-archives")
                                   (cons "before_archive" arch1) (cons "after_archive" arch2))
                             cache)
                            "result"))
                    (d-reopen (hash-ref
                               (rpc-call!
                                (list (cons "id" 32) (cons "command" "workspace-diff-audit-archives")
                                      (cons "before_archive" arch2) (cons "after_archive" arch3))
                                cache)
                               "result"))
                    (d-roll (hash-ref
                             (rpc-call!
                              (list (cons "id" 33) (cons "command" "workspace-diff-audit-archives")
                                    (cons "before_archive" arch2) (cons "after_archive" arch1))
                              cache)
                             "result"))
                    (wal-after-diffs (wal-counts db-path entry)))
               (check (hash-ref (hash-ref red "result") "status") => "redeemed")
               (check (hash-ref arch2 "lifecycle_state") => "verified-closed")
               (check (hash-ref arch2 "zone1_prefix_digest") => z1-initial)
               (check (hash-ref arch3 "lifecycle_state") => "reopened-for-regression")
               (check (hash-ref arch3 "zone1_prefix_digest") => z1-initial)
               ;; Diff 1: identical-replay
               (check (hash-ref d-same "diff_kind") => "identical-replay")
               (check (hash-ref d-same "divergence_reasons") => '())
               (check (hash-ref d-same "redemption_delta") => 0)
               (check (hash-ref d-same "zone1_zero_drift") => #t)
               (check (hash-ref d-same "monotone_ledger_counters") => #t)
               (check (hash-ref d-same "action_authorized") => #f)
               (check (hash-ref d-same "wal_mutated") => #f)
               ;; Diff 2: monotone-lifecycle-advance
               (check (hash-ref d-adv "diff_kind") => "monotone-lifecycle-advance")
               (check (hash-ref d-adv "before_lifecycle") => "awaiting-redemption")
               (check (hash-ref d-adv "after_lifecycle") => "verified-closed")
               (check (hash-ref d-adv "redemption_delta") => 1)
               (check (hash-ref d-adv "zone1_zero_drift") => #t)
               ;; Diff 3: regression-reopened
               (check (hash-ref d-reopen "diff_kind") => "regression-reopened")
               (check (hash-ref d-reopen "after_lifecycle") => "reopened-for-regression")
               (check (hash-ref d-reopen "divergence_reasons") => '())
               ;; Diff 4: rollback -> custody-divergence
               (check (hash-ref d-roll "diff_kind") => "custody-divergence")
               (check (hash-ref d-roll "monotone_ledger_counters") => #f)
               (check (if (member "redemption-ledger-rollback" (hash-ref d-roll "divergence_reasons")) #t #f) => #t)
               ;; WAL untouched across all diffs
               (check wal-after-diffs => wal-before-diffs))))
         (finally (delete-tree! tmp)))))))
