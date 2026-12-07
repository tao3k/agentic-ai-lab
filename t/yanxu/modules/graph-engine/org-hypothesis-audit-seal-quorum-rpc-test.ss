;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; End-to-End Durable SQLite WAL JSON-Lines RPC Suite for:
;;;   1. Hash-Chained Cross-Session Audit Archive Seal Ledger
;;;      (`workspace-seal-audit-archive`, Lean 4 Slice 88 / Stage 29)
;;;   2. Multi-Auditor Independent Attestation Quorum
;;;      (`workspace-record-auditor-attestation`, `workspace-evaluate-auditor-quorum`)
;;;   3. Slimmed Core `json-proto` Legacy Hypothesis RPC Unknown-Key Rejection
;;;      (`evaluate-hypothesis-branches`)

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
                 load-journal-entry-audit-archive-seals
                 load-journal-entry-auditor-attestations
                 org-workspace-host-handle-json-request))

(export org-hypothesis-audit-seal-quorum-rpc-test)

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

(def (wal-seal-counts db-path entry-path)
  (let ((j (durable-trunk-open db-path)))
    (try
     (list (length (load-journal-causal-events j entry-path))
           (length (load-journal-entry-audit-archive-seals j entry-path))
           (length (load-journal-entry-auditor-attestations j entry-path)))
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
      (display ":ID: inv-root-audit-88\n" port)
      (display ":CONTRACT_ID: context.governance.rules.v1\n" port)
      (display ":CONTRACT_REVISION: 1\n" port)
      (display ":PROJECT_ID: agentic-ai-lab\n" port)
      (display ":END:\n" port)
      (display "#+title: Audit Seal Quorum Governance Case\n\n" port)
      (display "* TODO Inspect incident evidence\n" port)
      (display ":PROPERTIES:\n" port)
      (display ":ID: ob-audit-88-1\n" port)
      (display ":OBLIGATION_KIND: gate\n" port)
      (display ":REQUIRED_EVIDENCE: ev-1\n" port)
      (display ":MIN_TRUST_ROLE: observed-fact\n" port)
      (display ":DISCLOSURE_FLOOR: 2\n" port)
      (display ":END:\nBaseline audit seal quorum workspace.\n" port)))
  (let* ((plan (rpc-call!
                (append (list (cons "id" 1) (cons "command" "workspace-plan-discriminator-tree")
                              (cons "workspace_root" ws) (cons "entry_path" entry) (cons "journal_db" db-path)
                              (cons "query_valid_time" 110) (cons "query_knowledge_time" 110))
                        (base-model-alist))
                cache))
         (_r1 (rpc-call!
               (list (cons "id" 2) (cons "command" "workspace-record-observation")
                     (cons "workspace_root" ws) (cons "entry_path" entry) (cons "journal_db" db-path)
                     (cons "observation_id" "obs-88-1") (cons "branch_id" "br-1-tls")
                     (cons "evidence_id" "ev-obs-88-1") (cons "observed_value" "hop-valid")
                     (cons "branch_kind" "read-discriminator") (cons "proposer_role" "observed-fact")
                     (cons "observed_valid_time" 120) (cons "observed_knowledge_time" 121)
                     (cons "requested_strong_witness" #t))
               cache))
         (_r2 (rpc-call!
               (list (cons "id" 3) (cons "command" "workspace-record-observation")
                     (cons "workspace_root" ws) (cons "entry_path" entry) (cons "journal_db" db-path)
                     (cons "observation_id" "obs-88-2") (cons "branch_id" "br-2-jwks")
                     (cons "evidence_id" "ev-obs-88-2") (cons "observed_value" "kid-stale")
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
                                      (list (cons "attestation_id" "att-88-1")
                                            (cons "envelope_digest" env-digest)
                                            (cons "target_branch_id" "br-rem-rotate-jwt")
                                            (cons "approver_id" "sec-lead@example.org")
                                            (cons "approver_role" "signed-attestation")
                                            (cons "cedar_decision" "permit")
                                            (cons "cedar_policy_digest" "sha256:cedar-88")
                                            (cons "clock_domain" "org.bitemporal.epoch-sec.v1")
                                            (cons "signature_ref" "sig:kms-88")
                                            (cons "rationale" "Signed handoff approval")))))
                         (base-model-alist))
                        cache)))
    (values env (hash-ref verdict-resp "result"))))

(def org-hypothesis-audit-seal-quorum-rpc-test
  (test-suite "Org-Context WAL JSON-RPC Chained Audit Seal, Auditor Quorum & Slimmed Hypothesis RPC (Slice 88 / Stage 29)"

    (test-case "Core json-proto rejects forged unknown keys on slimmed evaluate-hypothesis-branches and auditor attestation"
      (let* ((bad-hyp (rpc-call!
                       (list (cons "id" "bad-hyp-1")
                             (cons "command" "evaluate-hypothesis-branches")
                             (cons "evidence_nodes"
                                   (list (list->hash-table
                                          '(("evidence_id" . "ev-1")
                                            ("forged_extra_key" . #t))))))
                       #f))
             (bad-att (rpc-call!
                       (list (cons "id" "bad-att-1")
                             (cons "command" "workspace-record-auditor-attestation")
                             (cons "workspace_root" "/tmp")
                             (cons "entry_path" "case.org")
                             (cons "journal_db" "/tmp/unused.db")
                             (cons "attestation"
                                   (list->hash-table
                                    '(("attestation_id" . "att-x")
                                      ("auditor_id" . "aud-1")
                                      ("verified_seal_digest" . "sha256:s1")
                                      ("verified_archive_digest" . "sha256:a1")
                                      ("verified_envelope_digest" . "sha256:e1")
                                      ("forged_slot" . "boom")))))
                       #f)))
        (check (hash-ref bad-hyp "ok") => #f)
        (check (hash-ref bad-att "ok") => #f)))

    (test-case "end-to-end durable WAL hash-chained audit sealing and multi-auditor independent quorum"
      (let* ((tmp (path-expand
                   (string-append "org-audit-seal-quorum-rpc-"
                                  (number->string (random-integer 1000000)))
                   "/tmp"))
             (ws (path-expand "ws" tmp))
             (entry "case.org")
             (db-path (path-expand "journal.sqlite" tmp))
             (cache (make-org-workspace-session-cache)))
        (try
         (let-values (((env verdict) (setup-converged-verdict! ws entry db-path cache)))
           (let* ((env-digest (hash-ref env "envelope_digest"))
                  (ticket-digest (hash-ref verdict "verdict_digest"))
                  (clock-dom "org.bitemporal.epoch-sec.v1")
                  (seal0-resp
                   (rpc-call!
                    (append
                     (list (cons "id" 10) (cons "command" "workspace-seal-audit-archive")
                           (cons "workspace_root" ws) (cons "entry_path" entry) (cons "journal_db" db-path)
                           (cons "seal_id" "seal-genesis-0")
                           (cons "prev_seal_digest" "")
                           (cons "sealed_at" 175)
                           (cons "query_valid_time" 170) (cons "query_knowledge_time" 170)
                           (cons "approval_time" 160) (cons "expires_at" 500)
                           (cons "audit_time" 170) (cons "verification_time" 170)
                           (cons "verdict" verdict))
                     (base-model-alist))
                    cache))
                  (seal0 (hash-ref seal0-resp "result"))
                  (seal0-digest (hash-ref seal0 "head_seal_digest"))
                  (counts-after-s0 (wal-seal-counts db-path entry)))
             (check (hash-ref seal0-resp "ok") => #t)
             (check (hash-ref seal0 "status") => "sealed-appended")
             (check (hash-ref seal0 "custody_transition") => "genesis")
             (check (hash-ref seal0 "ledger_after_count") => 1)
             (check (hash-ref (hash-ref seal0 "chain_verification") "valid") => #t)
             (check (hash-ref seal0 "action_authorized") => #f)
             (check (cadr counts-after-s0) => 1)

             ;; Exact idempotent head replay mutates ZERO WAL rows
             (let* ((replay-resp
                     (rpc-call!
                      (append
                       (list (cons "id" 11) (cons "command" "workspace-seal-audit-archive")
                             (cons "workspace_root" ws) (cons "entry_path" entry) (cons "journal_db" db-path)
                             (cons "seal_id" "seal-genesis-0-dup")
                             (cons "prev_seal_digest" "")
                             (cons "sealed_at" 176)
                             (cons "query_valid_time" 170) (cons "query_knowledge_time" 170)
                             (cons "approval_time" 160) (cons "expires_at" 500)
                             (cons "audit_time" 170) (cons "verification_time" 170)
                             (cons "verdict" verdict))
                       (base-model-alist))
                      cache))
                    (replay (hash-ref replay-resp "result")))
               (check (hash-ref replay-resp "ok") => #t)
               (check (hash-ref replay "status") => "idempotent-replay")
               (check (wal-seal-counts db-path entry) => counts-after-s0))

             ;; Broken prev_seal_digest fails closed with ZERO WAL writes
             (let* ((broken-resp
                     (rpc-call!
                      (append
                       (list (cons "id" 12) (cons "command" "workspace-seal-audit-archive")
                             (cons "workspace_root" ws) (cons "entry_path" entry) (cons "journal_db" db-path)
                             (cons "seal_id" "seal-broken")
                             (cons "prev_seal_digest" "sha256:forged-prev")
                             (cons "sealed_at" 185)
                             (cons "query_valid_time" 180) (cons "query_knowledge_time" 180)
                             (cons "approval_time" 160) (cons "expires_at" 500)
                             (cons "audit_time" 180) (cons "verification_time" 180)
                             (cons "verdict" verdict))
                       (base-model-alist))
                      cache))
                    (broken (hash-ref broken-resp "result")))
               (check (hash-ref broken-resp "ok") => #t)
               (check (hash-ref broken "status") => "rejected")
               (check (if (member "broken-prev-seal-link" (hash-ref broken "reject_reasons")) #t #f) => #t)
               (check (wal-seal-counts db-path entry) => counts-after-s0))

             ;; Tampered claimed_archive (action_authorized=true) fails closed with ZERO WAL writes
             (let* ((s0-surface (hash-ref (hash-ref seal0 "appended_entry") "surface"))
                    (tampered-surface (clone-hash-with s0-surface "action_authorized" #t))
                    (tamp-resp
                     (rpc-call!
                      (append
                       (list (cons "id" 13) (cons "command" "workspace-seal-audit-archive")
                             (cons "workspace_root" ws) (cons "entry_path" entry) (cons "journal_db" db-path)
                             (cons "seal_id" "seal-tamp")
                             (cons "prev_seal_digest" seal0-digest)
                             (cons "sealed_at" 186)
                             (cons "query_valid_time" 170) (cons "query_knowledge_time" 170)
                             (cons "approval_time" 160) (cons "expires_at" 500)
                             (cons "audit_time" 170) (cons "verification_time" 170)
                             (cons "verdict" verdict)
                             (cons "claimed_archive" tampered-surface))
                       (base-model-alist))
                      cache))
                    (tamp (hash-ref tamp-resp "result")))
               (check (hash-ref tamp-resp "ok") => #t)
               (check (hash-ref tamp "status") => "rejected")
               (check (if (member "authority-escalation-detected" (hash-ref tamp "reject_reasons")) #t #f) => #t)
               (check (wal-seal-counts db-path entry) => counts-after-s0))

             ;; Redeem ticket and append seal #2 (monotone-lifecycle-advance -> verified-closed)
             (let* ((redeem-resp
                     (rpc-call!
                      (list (cons "id" 14) (cons "command" "workspace-redeem-handoff-receipt")
                            (cons "workspace_root" ws) (cons "entry_path" entry) (cons "journal_db" db-path)
                            (cons "approval_time" 160) (cons "expires_at" 500)
                            (cons "verdict" verdict)
                            (cons "receipt"
                                  (list->hash-table
                                   (list (cons "receipt_id" "rcpt-88-1")
                                         (cons "ticket_digest" ticket-digest)
                                         (cons "envelope_digest" env-digest)
                                         (cons "winning_hypothesis_id" "hyp-2")
                                         (cons "target_branch_id" "br-rem-rotate-jwt")
                                         (cons "attestation_id" "att-88-1")
                                         (cons "executor_id" "marlin-worker-88")
                                         (cons "executor_role" "signed-attestation")
                                         (cons "cedar_decision" "permit")
                                         (cons "cedar_policy_digest" "sha256:cedar-88")
                                         (cons "clock_domain" clock-dom)
                                         (cons "execution_time" 200)
                                         (cons "outcome" "succeeded")
                                         (cons "summary" "Rotated JWKS secret")))))
                      cache))
                    (seal1-resp
                     (rpc-call!
                      (append
                       (list (cons "id" 15) (cons "command" "workspace-seal-audit-archive")
                             (cons "workspace_root" ws) (cons "entry_path" entry) (cons "journal_db" db-path)
                             (cons "seal_id" "seal-closed-1")
                             (cons "prev_seal_digest" seal0-digest)
                             (cons "sealed_at" 225)
                             (cons "query_valid_time" 220) (cons "query_knowledge_time" 220)
                             (cons "approval_time" 160) (cons "expires_at" 500)
                             (cons "audit_time" 220) (cons "verification_time" 220)
                             (cons "verdict" verdict))
                       (base-model-alist))
                      cache))
                    (seal1 (hash-ref seal1-resp "result"))
                    (seal1-digest (hash-ref seal1 "head_seal_digest"))
                    (seal1-arch (hash-ref (hash-ref (hash-ref seal1 "appended_entry") "surface")
                                          "archive_digest")))
               (check (hash-ref (hash-ref redeem-resp "result") "status") => "redeemed")
               (check (hash-ref seal1-resp "ok") => #t)
               (check (hash-ref seal1 "status") => "sealed-appended")
               (check (hash-ref seal1 "custody_transition") => "monotone-lifecycle-advance")
               (check (hash-ref seal1 "ledger_after_count") => 2)
               (check (hash-ref (hash-ref seal1 "chain_verification") "valid") => #t)

               ;; Append seal #3 via late ev-2 regression mutation (regression-reopened)
               (let* ((seal2-resp
                       (rpc-call!
                        (append
                         (list (cons "id" 16) (cons "command" "workspace-seal-audit-archive")
                               (cons "workspace_root" ws) (cons "entry_path" entry) (cons "journal_db" db-path)
                               (cons "seal_id" "seal-reopened-2")
                               (cons "prev_seal_digest" seal1-digest)
                               (cons "sealed_at" 265)
                               (cons "query_valid_time" 260) (cons "query_knowledge_time" 260)
                               (cons "approval_time" 160) (cons "expires_at" 500)
                               (cons "audit_time" 260) (cons "verification_time" 260)
                               (cons "verdict" verdict)
                               (cons "extra_mutations"
                                     (list (list->hash-table
                                            (list (cons "id" "mut-88-late")
                                                  (cons "subject" "ev-2")
                                                  (cons "valid_time" 105)
                                                  (cons "knowledge_time" 250)
                                                  (cons "clock_domain" clock-dom))))))
                         (base-model-alist))
                        cache))
                      (seal2 (hash-ref seal2-resp "result"))
                      (seal2-digest (hash-ref seal2 "head_seal_digest"))
                      (seal2-arch (hash-ref (hash-ref (hash-ref seal2 "appended_entry") "surface")
                                            "archive_digest"))
                      (counts-before-atts (wal-seal-counts db-path entry)))
                 (check (hash-ref seal2-resp "ok") => #t)
                 (check (hash-ref seal2 "status") => "sealed-appended")
                 (check (hash-ref seal2 "custody_transition") => "regression-reopened")
                 (check (hash-ref seal2 "ledger_after_count") => 3)
                 (check (hash-ref (hash-ref seal2 "chain_verification") "valid") => #t)
                 (check (cadr counts-before-atts) => 3)

                 ;; Multi-Auditor Attestation WAL Admission: low-trust observed-fact rejected
                 (let* ((low-resp
                         (rpc-call!
                          (list (cons "id" 17) (cons "command" "workspace-record-auditor-attestation")
                                (cons "workspace_root" ws) (cons "entry_path" entry) (cons "journal_db" db-path)
                                (cons "target_clock_domain" clock-dom)
                                (cons "attestation"
                                      (list->hash-table
                                       (list (cons "attestation_id" "aud-att-low")
                                             (cons "auditor_id" "agent-low")
                                             (cons "auditor_role" "observed-fact")
                                             (cons "verified_seal_digest" seal2-digest)
                                             (cons "verified_archive_digest" seal2-arch)
                                             (cons "verified_envelope_digest" env-digest)
                                             (cons "clock_domain" clock-dom)
                                             (cons "signed_at" 270)))))
                          cache))
                        (low (hash-ref low-resp "result")))
                   (check (hash-ref low-resp "ok") => #t)
                   (check (hash-ref low "status") => "rejected")
                   (check (if (member "below-signed-attestation-floor"
                                      (hash-ref low "reject_reasons")) #t #f) => #t)
                   (check (wal-seal-counts db-path entry) => counts-before-atts))

                 ;; Record Auditor 1 (signed-attestation) + idempotent replay
                 (let* ((att1-obj (list->hash-table
                                   (list (cons "attestation_id" "aud-att-1")
                                         (cons "auditor_id" "auditor-alice@example.org")
                                         (cons "auditor_role" "signed-attestation")
                                         (cons "verified_seal_digest" seal2-digest)
                                         (cons "verified_archive_digest" seal2-arch)
                                         (cons "verified_envelope_digest" env-digest)
                                         (cons "clock_domain" clock-dom)
                                         (cons "signed_at" 271))))
                        (rec1-resp (rpc-call!
                                    (list (cons "id" 18) (cons "command" "workspace-record-auditor-attestation")
                                          (cons "workspace_root" ws) (cons "entry_path" entry) (cons "journal_db" db-path)
                                          (cons "target_clock_domain" clock-dom)
                                          (cons "attestation" att1-obj))
                                    cache))
                        (rec1 (hash-ref rec1-resp "result"))
                        (counts-after-att1 (wal-seal-counts db-path entry))
                        (rec1-dup-resp (rpc-call!
                                        (list (cons "id" 19) (cons "command" "workspace-record-auditor-attestation")
                                              (cons "workspace_root" ws) (cons "entry_path" entry) (cons "journal_db" db-path)
                                              (cons "target_clock_domain" clock-dom)
                                              (cons "attestation" att1-obj))
                                        cache)))
                   (check (hash-ref rec1 "status") => "recorded")
                   (check (caddr counts-after-att1) => 1)
                   (check (hash-ref (hash-ref rec1-dup-resp "result") "status") => "idempotent-replay")
                   (check (wal-seal-counts db-path entry) => counts-after-att1)

                   ;; Sybil check: 1 persisted auditor-alice + duplicate extra auditor-alice + observed-fact => STILL 1!
                   (let* ((sybil-resp
                           (rpc-call!
                            (list (cons "id" 20) (cons "command" "workspace-evaluate-auditor-quorum")
                                  (cons "workspace_root" ws) (cons "entry_path" entry) (cons "journal_db" db-path)
                                  (cons "seal_digest" seal2-digest)
                                  (cons "required_quorum" 2)
                                  (cons "target_clock_domain" clock-dom)
                                  (cons "extra_attestations"
                                        (list (clone-hash-with att1-obj "attestation_id" "aud-att-1-sybil")
                                              (list->hash-table
                                               (list (cons "attestation_id" "aud-att-low-extra")
                                                     (cons "auditor_id" "auditor-agent-extra")
                                                     (cons "auditor_role" "observed-fact")
                                                     (cons "verified_seal_digest" seal2-digest)
                                                     (cons "verified_archive_digest" seal2-arch)
                                                     (cons "verified_envelope_digest" env-digest)
                                                     (cons "clock_domain" clock-dom)
                                                     (cons "signed_at" 272))))))
                            cache))
                          (sybil (hash-ref sybil-resp "result")))
                     (check (hash-ref sybil-resp "ok") => #t)
                     (check (hash-ref sybil "status") => "quorum-pending")
                     (check (hash-ref sybil "distinct_valid_auditor_count") => 1)
                     (check (wal-seal-counts db-path entry) => counts-after-att1))

                   ;; Record Auditor 2 (signed-attestation) -> 2-of-2 quorum reached!
                   (let* ((att2-obj (list->hash-table
                                     (list (cons "attestation_id" "aud-att-2")
                                           (cons "auditor_id" "auditor-bob@example.org")
                                           (cons "auditor_role" "signed-attestation")
                                           (cons "verified_seal_digest" seal2-digest)
                                           (cons "verified_archive_digest" seal2-arch)
                                           (cons "verified_envelope_digest" env-digest)
                                           (cons "clock_domain" clock-dom)
                                           (cons "signed_at" 275))))
                          (rec2-resp (rpc-call!
                                      (list (cons "id" 21) (cons "command" "workspace-record-auditor-attestation")
                                            (cons "workspace_root" ws) (cons "entry_path" entry) (cons "journal_db" db-path)
                                            (cons "target_clock_domain" clock-dom)
                                            (cons "attestation" att2-obj))
                                      cache))
                          (counts-after-att2 (wal-seal-counts db-path entry))
                          (quorum-resp
                           (rpc-call!
                            (list (cons "id" 22) (cons "command" "workspace-evaluate-auditor-quorum")
                                  (cons "workspace_root" ws) (cons "entry_path" entry) (cons "journal_db" db-path)
                                  (cons "seal_digest" seal2-digest)
                                  (cons "required_quorum" 2)
                                  (cons "target_clock_domain" clock-dom))
                            cache))
                          (quorum (hash-ref quorum-resp "result"))
                          ;; Conflicting extra attestation from auditor-alice -> quorum-rejected!
                          (conf-resp
                           (rpc-call!
                            (list (cons "id" 23) (cons "command" "workspace-evaluate-auditor-quorum")
                                  (cons "workspace_root" ws) (cons "entry_path" entry) (cons "journal_db" db-path)
                                  (cons "seal_digest" seal2-digest)
                                  (cons "required_quorum" 2)
                                  (cons "target_clock_domain" clock-dom)
                                  (cons "extra_attestations"
                                        (list (list->hash-table
                                               (list (cons "attestation_id" "aud-att-1-conf")
                                                     (cons "auditor_id" "auditor-alice@example.org")
                                                     (cons "auditor_role" "signed-attestation")
                                                     (cons "verified_seal_digest" seal1-digest)
                                                     (cons "verified_archive_digest" seal1-arch)
                                                     (cons "verified_envelope_digest" env-digest)
                                                     (cons "clock_domain" clock-dom)
                                                     (cons "signed_at" 276))))))
                            cache))
                          (conf (hash-ref conf-resp "result"))
                          ;; Authority-escalated extra attestation -> quorum-rejected!
                          (esc-resp
                           (rpc-call!
                            (list (cons "id" 24) (cons "command" "workspace-evaluate-auditor-quorum")
                                  (cons "workspace_root" ws) (cons "entry_path" entry) (cons "journal_db" db-path)
                                  (cons "seal_digest" seal2-digest)
                                  (cons "required_quorum" 2)
                                  (cons "target_clock_domain" clock-dom)
                                  (cons "extra_attestations"
                                        (list (clone-hash-with att2-obj "action_authorized" #t))))
                            cache))
                          (esc (hash-ref esc-resp "result")))
                     (check (hash-ref (hash-ref rec2-resp "result") "status") => "recorded")
                     (check (caddr counts-after-att2) => 2)
                     (check (hash-ref quorum-resp "ok") => #t)
                     (check (hash-ref quorum "status") => "quorum-reached")
                     (check (hash-ref quorum "distinct_valid_auditor_count") => 2)
                     (check (hash-ref quorum "seal_chain_valid") => #t)
                     (check (hash-ref quorum "seal_chain_length") => 3)
                     (check (hash-ref quorum "action_authorized") => #f)
                     (check (hash-ref quorum "runtime_executed") => #f)
                     (check (hash-ref quorum "wal_mutated") => #f)

                     (check (hash-ref conf "status") => "quorum-rejected")
                     (check (if (member "conflicting-auditor-attestation"
                                        (hash-ref conf "hard_reject_reasons")) #t #f) => #t)

                     (check (hash-ref esc "status") => "quorum-rejected")
                     (check (if (member "authority-escalation-detected"
                                        (hash-ref esc "hard_reject_reasons")) #t #f) => #t)
                     ;; Evaluating quorum NEVER mutates WAL!
                     (check (wal-seal-counts db-path entry) => counts-after-att2)))))))
         (finally (delete-tree! tmp)))))))
