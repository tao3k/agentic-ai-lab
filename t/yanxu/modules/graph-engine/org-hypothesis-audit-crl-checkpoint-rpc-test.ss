;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; End-to-End Durable SQLite WAL + 100% Zero-WAL Offline JSON-Lines RPC Suite for:
;;;   1. Strict Core `json-proto` Checkpoint & Compaction Policy Unknown-Key Rejection
;;;   2. 100% Zero-WAL CRL Chain Compaction (`workspace-compact-crl-chain`)
;;;   3. 100% Zero-WAL Bounded-Window Certificate Verification
;;;      (`workspace-verify-audit-certificate-compacted-crl`, Lean 4 Slice 92 / Stage 33)
;;;   4. 100% Zero-WAL Bounded-Window Federated Portfolio Verification
;;;      (`workspace-evaluate-federated-portfolio-compacted-crl`)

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
                 decode-json-crl-checkpoint-anchor
                 decode-json-crl-compaction-policy
                 org-workspace-host-handle-json-request))

(export org-hypothesis-audit-crl-checkpoint-rpc-test)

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

(def (seed-workspace-certificate! tmp-root ws-tag cache)
  (let* ((ws (path-expand (string-append "ws-" ws-tag) tmp-root))
         (entry "case.org")
         (db-path (path-expand (string-append "j-" ws-tag ".sqlite") tmp-root))
         (clock-dom "org.bitemporal.epoch-sec.v1"))
    (create-directory* ws)
    (call-with-output-file (path-expand entry ws)
      (lambda (port)
        (display ":PROPERTIES:\n" port)
        (display (string-append ":ID: inv-root-crl-cp-" ws-tag "\n") port)
        (display ":CONTRACT_ID: context.governance.rules.v1\n" port)
        (display ":CONTRACT_REVISION: 1\n" port)
        (display ":PROJECT_ID: agentic-ai-lab\n" port)
        (display ":END:\n" port)
        (display (string-append "#+title: Audit CRL Checkpoint Case " ws-tag "\n\n") port)
        (display "* TODO Inspect incident evidence\n" port)
        (display ":PROPERTIES:\n" port)
        (display (string-append ":ID: ob-crl-cp-" ws-tag "-1\n") port)
        (display ":OBLIGATION_KIND: gate\n" port)
        (display ":REQUIRED_EVIDENCE: ev-1\n" port)
        (display ":MIN_TRUST_ROLE: observed-fact\n" port)
        (display ":DISCLOSURE_FLOOR: 2\n" port)
        (display ":END:\nBaseline audit CRL checkpoint workspace.\n" port)))
    (let* ((plan-r (rpc-call!
                    (append (list (cons "id" 1) (cons "command" "workspace-plan-discriminator-tree")
                                  (cons "workspace_root" ws) (cons "entry_path" entry) (cons "journal_db" db-path)
                                  (cons "query_valid_time" 110) (cons "query_knowledge_time" 110))
                            (base-model-alist))
                    cache))
           (r1 (rpc-call!
                (list (cons "id" 2) (cons "command" "workspace-record-observation")
                      (cons "workspace_root" ws) (cons "entry_path" entry) (cons "journal_db" db-path)
                      (cons "observation_id" (string-append "obs-1-" ws-tag)) (cons "branch_id" "br-1-tls")
                      (cons "evidence_id" (string-append "ev-obs-1-" ws-tag)) (cons "observed_value" "hop-valid")
                      (cons "branch_kind" "read-discriminator") (cons "proposer_role" "observed-fact")
                      (cons "observed_valid_time" 120) (cons "observed_knowledge_time" 121)
                      (cons "requested_strong_witness" #t))
                cache))
           (r2 (rpc-call!
                (list (cons "id" 3) (cons "command" "workspace-record-observation")
                      (cons "workspace_root" ws) (cons "entry_path" entry) (cons "journal_db" db-path)
                      (cons "observation_id" (string-append "obs-2-" ws-tag)) (cons "branch_id" "br-2-jwks")
                      (cons "evidence_id" (string-append "ev-obs-2-" ws-tag)) (cons "observed_value" "kid-stale")
                      (cons "branch_kind" "read-discriminator") (cons "proposer_role" "observed-fact")
                      (cons "observed_valid_time" 120) (cons "observed_knowledge_time" 122)
                      (cons "requested_strong_witness" #t))
                cache))
           (env-r (rpc-call!
                   (append (list (cons "id" 4) (cons "command" "workspace-build-handover-envelope")
                                 (cons "workspace_root" ws) (cons "entry_path" entry) (cons "journal_db" db-path)
                                 (cons "query_valid_time" 150) (cons "query_knowledge_time" 150)
                                 (cons "prior_plan" (hash-ref plan-r "result")))
                           (base-model-alist))
                   cache))
           (env (hash-ref env-r "result"))
           (env-dig (hash-ref env "envelope_digest"))
           (ver-r (rpc-call!
                   (append
                    (list (cons "id" 5) (cons "command" "workspace-evaluate-handover-approval")
                          (cons "workspace_root" ws) (cons "entry_path" entry) (cons "journal_db" db-path)
                          (cons "query_valid_time" 160) (cons "query_knowledge_time" 160)
                          (cons "envelope" env)
                          (cons "attestation"
                                (list->hash-table
                                 (list (cons "attestation_id" (string-append "apr-" ws-tag))
                                       (cons "envelope_digest" env-dig)
                                       (cons "target_branch_id" "br-rem-rotate-jwt")
                                       (cons "approver_id" "sec-lead@example.org")
                                       (cons "approver_role" "signed-attestation")
                                       (cons "cedar_decision" "permit")
                                       (cons "cedar_policy_digest" "sha256:cedar-92")
                                       (cons "clock_domain" clock-dom)
                                       (cons "signature_ref" "sig:kms-92")
                                       (cons "rationale" "Signed handoff approval")))))
                    (base-model-alist))
                   cache))
           (verdict (hash-ref ver-r "result"))
           (seal-r (rpc-call!
                    (append
                     (list (cons "id" 6) (cons "command" "workspace-seal-audit-archive")
                           (cons "workspace_root" ws) (cons "entry_path" entry) (cons "journal_db" db-path)
                           (cons "seal_id" (string-append "seal-0-" ws-tag))
                           (cons "prev_seal_digest" "")
                           (cons "sealed_at" 175)
                           (cons "query_valid_time" 170) (cons "query_knowledge_time" 170)
                           (cons "approval_time" 160) (cons "expires_at" 500)
                           (cons "audit_time" 170) (cons "verification_time" 170)
                           (cons "verdict" verdict))
                     (base-model-alist))
                    cache))
           (seal-res (hash-ref seal-r "result"))
           (seal-dig (hash-ref seal-res "head_seal_digest"))
           (arch-dig (hash-ref (hash-ref (hash-ref seal-res "appended_entry") "surface") "archive_digest")))
      (check (hash-ref r1 "ok") => #t)
      (check (hash-ref r2 "ok") => #t)
      (check (hash-ref seal-res "status") => "sealed-appended")
      (for-each
       (lambda (aud-pair)
         (let* ((ar (rpc-call!
                     (list (cons "id" 7) (cons "command" "workspace-record-auditor-attestation")
                           (cons "workspace_root" ws) (cons "entry_path" entry) (cons "journal_db" db-path)
                           (cons "attestation"
                                 (list->hash-table
                                  `(("attestation_id" . ,(car aud-pair))
                                    ("auditor_id" . ,(cadr aud-pair))
                                    ("auditor_role" . "signed-attestation")
                                    ("verified_seal_digest" . ,seal-dig)
                                    ("verified_archive_digest" . ,arch-dig)
                                    ("verified_envelope_digest" . ,env-dig)
                                    ("clock_domain" . ,clock-dom)
                                    ("signed_at" . ,(caddr aud-pair))))))
                     cache))
                (ares (hash-ref ar "result")))
           (check (hash-ref ar "ok") => #t)
           (check (hash-ref ares "status") => "recorded")))
       (list (list (string-append "att-a-" ws-tag) "aud-alpha" 150)
             (list (string-append "att-b-" ws-tag) "aud-beta" 160)))
      (let* ((exp-r (rpc-call!
                     (list (cons "id" 8) (cons "command" "workspace-export-audit-certificate")
                           (cons "workspace_root" ws) (cons "entry_path" entry) (cons "journal_db" db-path)
                           (cons "certificate_id" (string-append "cert-" ws-tag))
                           (cons "workspace_id" (string-append "ws-" ws-tag))
                           (cons "target_seal_digest" seal-dig)
                           (cons "target_clock_domain" clock-dom)
                           (cons "required_quorum" 2)
                           (cons "exported_at" 175))
                     cache)))
        (check (hash-ref exp-r "ok") => #t)
        (values ws entry db-path (hash-ref exp-r "result"))))))

(def org-hypothesis-audit-crl-checkpoint-rpc-test
  (test-suite "org-hypothesis-audit-crl-checkpoint-rpc"
    (test-case "Core json-proto CRL checkpoint & compaction wire contracts reject unknown keys fail-closed"
      (check-exception
       (decode-json-crl-checkpoint-anchor
        (list->hash-table
         '(("checkpoint_id" . "cp-1")
           ("anchor_snapshot_id" . "snap-1")
           ("anchor_seq_index" . 1)
           ("anchor_snapshot_digest" . "sha256:snap-1")
           ("anchor_published_at" . 200)
           ("anchor_policy" . #f)
           ("unknown_forged_key" . #t))))
       true)
      (check-exception
       (decode-json-crl-compaction-policy
        (list->hash-table
         '(("freshness_policy" . #f)
           ("required_checkpoint_quorum" . 2)
           ("max_suffix_window_length" . 2)
           ("unknown_forged_key" . "boom"))))
       true))

    (test-case "Zero-WAL CRL chain compaction + bounded-window cert & federated verification preserves SQLite WAL invariants"
      (let* ((tmp-root (path-expand
                        (string-append "agentic-ai-lab-crl-cp-rpc-"
                                       (number->string (inexact->exact (floor (time->seconds (current-time))))))
                        "/tmp"))
             (cache (make-org-workspace-session-cache))
             (clock-dom "org.bitemporal.epoch-sec.v1"))
        (try
         (let-values (((_ws1 entry1 db1 cert1) (seed-workspace-certificate! tmp-root "alpha" cache))
                      ((_ws2 entry2 db2 cert2) (seed-workspace-certificate! tmp-root "beta" cache)))
           (let* ((wal1-before (wal-counts db1 entry1))
                  (wal2-before (wal-counts db2 entry2))
                  (k1 (list->hash-table '(("auditor_id" . "aud-alpha") ("key_epoch" . 1)
                                          ("status" . "active") ("valid_from" . 100) ("valid_until" . 500))))
                  (k2 (list->hash-table '(("auditor_id" . "aud-beta") ("key_epoch" . 1)
                                          ("status" . "rotated-out") ("valid_from" . 100) ("valid_until" . 200))))
                  (mk-pol
                   (lambda (idx eval-t)
                     (list->hash-table
                      `(("policy_id" . ,(string-append "pol-" (number->string idx)))
                        ("policy_clock_domain" . ,clock-dom)
                        ("evaluation_time" . ,eval-t)
                        ("key_epochs" . ,(list k1 k2))
                        ("revocations" . ())))))
                  ;; Build a 5-snapshot CRL chain via zero-WAL workspace-append-crl-snapshot
                  (full-chain
                   (let loop ((i 0) (chain '()))
                     (if (= i 5)
                       chain
                       (let* ((pub (+ 200 (* i 20)))
                              (ar (rpc-call!
                                   `(("id" . ,(+ 10 i))
                                     ("command" . "workspace-append-crl-snapshot")
                                     ("prev_chain" . ,chain)
                                     ("snapshot_id" . ,(string-append "snap-" (number->string i)))
                                     ("published_at" . ,pub)
                                     ("policy" . ,(mk-pol i (+ pub 20))))
                                   cache))
                              (ares (hash-ref ar "result")))
                         (check (hash-ref ar "ok") => #t)
                         (check (hash-ref ares "offline_zero_wal") => #t)
                         (loop (+ i 1) (hash-ref ares "crl_snapshot_chain"))))))
                  ;; Compact 5-snapshot chain at anchor_seq_index=3 (pruning 3 prefix snapshots, keeping 1 suffix)
                  (comp-r (rpc-call!
                           `(("id" . 20)
                             ("command" . "workspace-compact-crl-chain")
                             ("checkpoint_id" . "cp-rpc-seq3")
                             ("crl_snapshot_chain" . ,full-chain)
                             ("anchor_seq_index" . 3))
                           cache))
                  (comp-res (hash-ref comp-r "result"))
                  (cp (hash-ref comp-res "checkpoint"))
                  (suffix (hash-ref comp-res "suffix_chain"))
                  (head (car suffix))
                  (cp-att1 (list->hash-table
                            `(("attestation_id" . "cp-att-1")
                              ("issuer_id" . "issuer-alpha")
                              ("issuer_role" . "signed-attestation")
                              ("signed_snapshot_digest" . ,(hash-ref cp "checkpoint_digest"))
                              ("clock_domain" . ,clock-dom)
                              ("signed_at" . 262))))
                  (cp-att2 (list->hash-table
                            `(("attestation_id" . "cp-att-2")
                              ("issuer_id" . "issuer-beta")
                              ("issuer_role" . "signed-attestation")
                              ("signed_snapshot_digest" . ,(hash-ref cp "checkpoint_digest"))
                              ("clock_domain" . ,clock-dom)
                              ("signed_at" . 263))))
                  (head-att1 (list->hash-table
                              `(("attestation_id" . "head-att-1")
                                ("issuer_id" . "issuer-alpha")
                                ("issuer_role" . "signed-attestation")
                                ("signed_snapshot_digest" . ,(hash-ref head "snapshot_digest"))
                                ("clock_domain" . ,clock-dom)
                                ("signed_at" . 282))))
                  (head-att2 (list->hash-table
                              `(("attestation_id" . "head-att-2")
                                ("issuer_id" . "issuer-beta")
                                ("issuer_role" . "signed-attestation")
                                ("signed_snapshot_digest" . ,(hash-ref head "snapshot_digest"))
                                ("clock_domain" . ,clock-dom)
                                ("signed_at" . 283))))
                  (fp-ok (list->hash-table
                          `(("target_clock_domain" . ,clock-dom)
                            ("verifier_now" . 295)
                            ("max_crl_age" . 30)
                            ("min_crl_seq_index" . 4)
                            ("required_issuer_quorum" . 2))))
                  (cp-pol-ok (list->hash-table
                              `(("freshness_policy" . ,fp-ok)
                                ("required_checkpoint_quorum" . 2)
                                ("max_suffix_window_length" . 1))))
                  (cp-pol-tight (list->hash-table
                                 `(("freshness_policy" . ,fp-ok)
                                   ("required_checkpoint_quorum" . 2)
                                   ("max_suffix_window_length" . 0))))
                  ;; Verify single certificate against compacted CRL window
                  (ver-r (rpc-call!
                          `(("id" . 21)
                            ("command" . "workspace-verify-audit-certificate-compacted-crl")
                            ("compaction_policy" . ,cp-pol-ok)
                            ("checkpoint" . ,cp)
                            ("checkpoint_attestations" . ,(list cp-att1 cp-att2))
                            ("suffix_chain" . ,suffix)
                            ("head_issuer_attestations" . ,(list head-att1 head-att2))
                            ("certificate" . ,cert1))
                          cache))
                  (ver-res (hash-ref ver-r "result"))
                  ;; Adversarial: oversized suffix window rejected fail-closed
                  (over-r (rpc-call!
                           `(("id" . 22)
                             ("command" . "workspace-verify-audit-certificate-compacted-crl")
                             ("compaction_policy" . ,cp-pol-tight)
                             ("checkpoint" . ,cp)
                             ("checkpoint_attestations" . ,(list cp-att1 cp-att2))
                             ("suffix_chain" . ,suffix)
                             ("head_issuer_attestations" . ,(list head-att1 head-att2))
                             ("certificate" . ,cert1))
                           cache))
                  (over-res (hash-ref over-r "result"))
                  ;; Federated 2-workspace verification against compacted CRL window
                  (fed-r (rpc-call!
                          `(("id" . 23)
                            ("command" . "workspace-evaluate-federated-portfolio-compacted-crl")
                            ("compaction_policy" . ,cp-pol-ok)
                            ("checkpoint" . ,cp)
                            ("checkpoint_attestations" . ,(list cp-att1 cp-att2))
                            ("suffix_chain" . ,suffix)
                            ("head_issuer_attestations" . ,(list head-att1 head-att2))
                            ("certificates" . ,(list cert1 cert2)))
                          cache))
                  (fed-res (hash-ref fed-r "result"))
                  (wal1-after (wal-counts db1 entry1))
                  (wal2-after (wal-counts db2 entry2)))
             (check (hash-ref comp-r "ok") => #t)
             (check (hash-ref comp-res "offline_zero_wal") => #t)
             (check (hash-ref comp-res "original_chain_length") => 5)
             (check (hash-ref comp-res "compacted_suffix_length") => 1)
             (check (hash-ref comp-res "pruned_prefix_count") => 3)
             (check (hash-ref comp-res "compacted_window_valid") => #t)
             (check (hash-ref ver-r "ok") => #t)
             (check (hash-ref ver-res "offline_zero_wal") => #t)
             (check (hash-ref ver-res "status") => "valid-compacted-fresh-unrevoked")
             (check (hash-ref ver-res "violations") => '())
             (check (hash-ref ver-res "checkpoint_valid") => #t)
             (check (hash-ref ver-res "checkpoint_quorum_reached") => #t)
             (check (hash-ref ver-res "window_bounded") => #t)
             (check (hash-ref ver-res "suffix_chain_valid") => #t)
             (check (hash-ref ver-res "head_issuer_quorum_reached") => #t)
             (check (hash-ref ver-res "wal_mutated") => #f)
             (check (hash-ref over-r "ok") => #t)
             (check (hash-ref over-res "status") => "rejected-by-compacted-crl-or-freshness")
             (check (pair? (member "suffix-window-exceeds-max-length"
                                   (hash-ref over-res "violations"))) => #t)
             (check (hash-ref fed-r "ok") => #t)
             (check (hash-ref fed-res "offline_zero_wal") => #t)
             (check (hash-ref fed-res "status") => "all-certificates-compacted-fresh-valid-unrevoked")
             (check (hash-ref fed-res "verified_unrevoked_count") => 2)
             (check (hash-ref fed-res "revoked_or_invalid_count") => 0)
             (check (hash-ref fed-res "wal_mutated") => #f)
             ;; Zero SQLite WAL mutations across BOTH workspaces
             (check wal1-after => wal1-before)
             (check wal2-after => wal2-before)))
         (finally (delete-tree! tmp-root)))))))
