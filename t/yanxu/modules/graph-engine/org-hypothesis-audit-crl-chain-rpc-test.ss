;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; End-to-End Durable SQLite WAL + 100% Zero-WAL Offline JSON-Lines RPC Suite for:
;;;   1. Strict Core `json-proto` CRL Snapshot / Issuer / Freshness Unknown-Key Rejection
;;;   2. 100% Zero-WAL CRL Snapshot Chain Appender (`workspace-append-crl-snapshot`)
;;;   3. 100% Zero-WAL Offline CRL-Chain & Freshness-Fenced Certificate Verification
;;;      (`workspace-verify-audit-certificate-crl-chain`, Lean 4 Slice 91 / Stage 32)
;;;   4. 100% Zero-WAL Offline CRL-Chain Federated Portfolio Verification
;;;      (`workspace-evaluate-federated-portfolio-crl-chain`)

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
                 decode-json-crl-snapshot-entry
                 decode-json-crl-issuer-attestation
                 decode-json-crl-freshness-policy
                 org-workspace-host-handle-json-request))

(export org-hypothesis-audit-crl-chain-rpc-test)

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

(def (setup-certified-workspace! tmp-dir ws-tag clock-dom cache)
  (let* ((ws (path-expand (string-append "ws-" ws-tag) tmp-dir))
         (entry "case.org")
         (db-path (path-expand (string-append "j-" ws-tag ".sqlite") tmp-dir)))
    (create-directory* ws)
    (call-with-output-file (path-expand entry ws)
      (lambda (port)
        (display ":PROPERTIES:\n" port)
        (display (string-append ":ID: inv-root-crl-chain-" ws-tag "\n") port)
        (display ":CONTRACT_ID: context.governance.rules.v1\n" port)
        (display ":CONTRACT_REVISION: 1\n" port)
        (display ":PROJECT_ID: agentic-ai-lab\n" port)
        (display ":END:\n" port)
        (display (string-append "#+title: Audit CRL Chain Case " ws-tag "\n\n") port)
        (display "* TODO Inspect incident evidence\n" port)
        (display ":PROPERTIES:\n" port)
        (display (string-append ":ID: ob-crl-chain-" ws-tag "-1\n") port)
        (display ":OBLIGATION_KIND: gate\n" port)
        (display ":REQUIRED_EVIDENCE: ev-1\n" port)
        (display ":MIN_TRUST_ROLE: observed-fact\n" port)
        (display ":DISCLOSURE_FLOOR: 2\n" port)
        (display ":END:\nBaseline audit CRL chain workspace.\n" port)))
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
                                       (cons "cedar_policy_digest" "sha256:cedar-91")
                                       (cons "clock_domain" clock-dom)
                                       (cons "signature_ref" "sig:kms-91")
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

(def org-hypothesis-audit-crl-chain-rpc-test
  (test-suite "org-hypothesis-audit-crl-chain-rpc"
    (test-case "Core json-proto CRL chain wire contracts reject unknown forged keys fail-closed"
      (check-exception
       (decode-json-crl-freshness-policy
        (list->hash-table
         '(("target_clock_domain" . "org.bitemporal.epoch-sec.v1")
           ("verifier_now" . 250)
           ("max_crl_age" . 30)
           ("forged_unknown_field" . #t))))
       true)
      (check-exception
       (decode-json-crl-issuer-attestation
        (list->hash-table
         '(("attestation_id" . "ia-bad")
           ("issuer_id" . "iss-1")
           ("issuer_role" . "signed-attestation")
           ("signed_snapshot_digest" . "dig-1")
           ("clock_domain" . "org.bitemporal.epoch-sec.v1")
           ("forged_unknown_key" . 42))))
       true)
      (check-exception
       (decode-json-crl-snapshot-entry
        (list->hash-table
         (list (cons "snapshot_id" "snap-bad")
               (cons "policy" (list->hash-table
                               '(("policy_id" . "p")
                                 ("policy_clock_domain" . "org.bitemporal.epoch-sec.v1")
                                 ("key_epochs" . ())
                                 ("revocations" . ()))))
               (cons "forged_unknown_field" "nope"))))
       true))

    (test-case "zero-WAL offline CRL snapshot chain append, freshness fence, anti-rollback, silent un-revocation rejection & 2-workspace federated verification"
      (let* ((tmp-dir (string-append "/tmp/agentic-ai-lab-crl-chain-rpc-"
                                     (number->string (inexact->exact (floor (* (random-real) 1000000))))))
             (cache (make-org-workspace-session-cache))
             (clock-dom "org.bitemporal.epoch-sec.v1"))
        (try
         (let-values (((ws1 entry1 db1 cert1) (setup-certified-workspace! tmp-dir "alpha" clock-dom cache))
                      ((ws2 entry2 db2 cert2) (setup-certified-workspace! tmp-dir "beta" clock-dom cache)))
           (let* ((wal1-before (wal-counts db1 entry1))
                  (wal2-before (wal-counts db2 entry2))
                  (epochs (list (list->hash-table '(("auditor_id" . "aud-alpha") ("key_epoch" . 1)
                                                    ("status" . "active") ("valid_from" . 100) ("valid_until" . 300)))
                                (list->hash-table '(("auditor_id" . "aud-beta") ("key_epoch" . 1)
                                                    ("status" . "rotated-out") ("valid_from" . 100) ("valid_until" . 180)))))
                  (spoof-rev (list->hash-table
                              `(("revocation_id" . "rev-spoof-1")
                                ("revoker_role" . "model-proposal")
                                ("target_certificate_id" . ,(hash-ref cert1 "certificate_id"))
                                ("target_certificate_digest" . ,(hash-ref cert1 "claimed_certificate_digest"))
                                ("revoked_at" . 205))))
                  (signed-rev (list->hash-table
                               `(("revocation_id" . "rev-signed-1")
                                 ("revoker_role" . "signed-attestation")
                                 ("target_certificate_id" . ,(hash-ref cert1 "certificate_id"))
                                 ("target_certificate_digest" . ,(hash-ref cert1 "claimed_certificate_digest"))
                                 ("revoked_at" . 205))))
                  (pol0 (list->hash-table
                         `(("policy_id" . "crl-pol-0") ("policy_clock_domain" . ,clock-dom)
                           ("evaluation_time" . 220) ("key_epochs" . ,epochs) ("revocations" . (,spoof-rev)))))
                  (pol1 (list->hash-table
                         `(("policy_id" . "crl-pol-1") ("policy_clock_domain" . ,clock-dom)
                           ("evaluation_time" . 250) ("key_epochs" . ,epochs) ("revocations" . (,spoof-rev)))))
                  (pol0-rev (list->hash-table
                             `(("policy_id" . "crl-pol-0-rev") ("policy_clock_domain" . ,clock-dom)
                               ("evaluation_time" . 220) ("key_epochs" . ,epochs) ("revocations" . (,signed-rev)))))
                  ;; 1. Append genesis + snapshot 1 via zero-WAL RPC
                  (app0-r (rpc-call!
                           (list (cons "id" 20) (cons "command" "workspace-append-crl-snapshot")
                                 (cons "prev_chain" '())
                                 (cons "snapshot_id" "snap-0")
                                 (cons "published_at" 210)
                                 (cons "policy" pol0))
                           cache))
                  (app0 (hash-ref app0-r "result"))
                  (app1-r (rpc-call!
                           (list (cons "id" 21) (cons "command" "workspace-append-crl-snapshot")
                                 (cons "prev_chain" (hash-ref app0 "crl_snapshot_chain"))
                                 (cons "snapshot_id" "snap-1")
                                 (cons "published_at" 240)
                                 (cons "policy" pol1))
                           cache))
                  (app1 (hash-ref app1-r "result"))
                  (clean-chain (hash-ref app1 "crl_snapshot_chain"))
                  (head-dig (hash-ref app1 "head_snapshot_digest"))
                  (issuers (list (list->hash-table
                                  `(("attestation_id" . "ia-1") ("issuer_id" . "crl-iss-alpha")
                                    ("issuer_role" . "signed-attestation")
                                    ("signed_snapshot_digest" . ,head-dig)
                                    ("clock_domain" . ,clock-dom) ("signed_at" . 242)))
                                 (list->hash-table
                                  `(("attestation_id" . "ia-2") ("issuer_id" . "crl-iss-beta")
                                    ("issuer_role" . "signed-attestation")
                                    ("signed_snapshot_digest" . ,head-dig)
                                    ("clock_domain" . ,clock-dom) ("signed_at" . 243)))))
                  ;; 2. Verify cert1 against fresh monotonic CRL chain (zero WAL!)
                  (ver-ok-r (rpc-call!
                             (list (cons "id" 22) (cons "command" "workspace-verify-audit-certificate-crl-chain")
                                   (cons "freshness_policy"
                                         (list->hash-table
                                          `(("target_clock_domain" . ,clock-dom) ("verifier_now" . 255)
                                            ("max_crl_age" . 30) ("min_crl_seq_index" . 1)
                                            ("required_issuer_quorum" . 2))))
                                   (cons "crl_snapshot_chain" clean-chain)
                                   (cons "issuer_attestations" issuers)
                                   (cons "certificate" cert1))
                             cache))
                  (ver-ok (hash-ref ver-ok-r "result"))
                  ;; 3. Stale CRL replay fails closed
                  (ver-stale-r (rpc-call!
                                (list (cons "id" 23) (cons "command" "workspace-verify-audit-certificate-crl-chain")
                                      (cons "freshness_policy"
                                            (list->hash-table
                                             `(("target_clock_domain" . ,clock-dom) ("verifier_now" . 290)
                                               ("max_crl_age" . 30) ("min_crl_seq_index" . 1)
                                               ("required_issuer_quorum" . 2))))
                                      (cons "crl_snapshot_chain" clean-chain)
                                      (cons "issuer_attestations" issuers)
                                      (cons "certificate" cert1))
                                cache))
                  (ver-stale (hash-ref ver-stale-r "result"))
                  ;; 4. Rollback sequence floor fails closed
                  (ver-rollback-r (rpc-call!
                                   (list (cons "id" 24) (cons "command" "workspace-verify-audit-certificate-crl-chain")
                                         (cons "freshness_policy"
                                               (list->hash-table
                                                `(("target_clock_domain" . ,clock-dom) ("verifier_now" . 255)
                                                  ("max_crl_age" . 30) ("min_crl_seq_index" . 2)
                                                  ("required_issuer_quorum" . 2))))
                                         (cons "crl_snapshot_chain" clean-chain)
                                         (cons "issuer_attestations" issuers)
                                         (cons "certificate" cert1))
                                   cache))
                  (ver-rollback (hash-ref ver-rollback-r "result"))
                  ;; 5. Silent un-revocation chain fails closed
                  (app-rev0 (hash-ref (rpc-call!
                                       (list (cons "id" 25) (cons "command" "workspace-append-crl-snapshot")
                                             (cons "prev_chain" '()) (cons "snapshot_id" "snap-rev-0")
                                             (cons "published_at" 210) (cons "policy" pol0-rev))
                                       cache) "result"))
                  (app-unrev1 (hash-ref (rpc-call!
                                         (list (cons "id" 26) (cons "command" "workspace-append-crl-snapshot")
                                               (cons "prev_chain" (hash-ref app-rev0 "crl_snapshot_chain"))
                                               (cons "snapshot_id" "snap-unrev-1")
                                               (cons "published_at" 240) (cons "policy" pol1))
                                         cache) "result"))
                  (unrev-head-dig (hash-ref app-unrev1 "head_snapshot_digest"))
                  (ver-unrev (hash-ref (rpc-call!
                                        (list (cons "id" 27) (cons "command" "workspace-verify-audit-certificate-crl-chain")
                                              (cons "freshness_policy"
                                                    (list->hash-table
                                                     `(("target_clock_domain" . ,clock-dom) ("verifier_now" . 255)
                                                       ("max_crl_age" . 30) ("min_crl_seq_index" . 1)
                                                       ("required_issuer_quorum" . 1))))
                                              (cons "crl_snapshot_chain" (hash-ref app-unrev1 "crl_snapshot_chain"))
                                              (cons "issuer_attestations"
                                                    (list (list->hash-table
                                                           `(("attestation_id" . "ia-u1") ("issuer_id" . "crl-iss-alpha")
                                                             ("issuer_role" . "signed-attestation")
                                                             ("signed_snapshot_digest" . ,unrev-head-dig)
                                                             ("clock_domain" . ,clock-dom) ("signed_at" . 242)))))
                                              (cons "certificate" cert1))
                                        cache) "result"))
                  ;; 6. 2-workspace federated CRL-chain verification
                  (port-ok-r (rpc-call!
                              (list (cons "id" 28) (cons "command" "workspace-evaluate-federated-portfolio-crl-chain")
                                    (cons "freshness_policy"
                                          (list->hash-table
                                           `(("target_clock_domain" . ,clock-dom) ("verifier_now" . 255)
                                             ("max_crl_age" . 30) ("min_crl_seq_index" . 1)
                                             ("required_issuer_quorum" . 2))))
                                    (cons "crl_snapshot_chain" clean-chain)
                                    (cons "issuer_attestations" issuers)
                                    (cons "certificates" (list cert1 cert2)))
                              cache))
                  (port-ok (hash-ref port-ok-r "result"))
                  (wal1-after (wal-counts db1 entry1))
                  (wal2-after (wal-counts db2 entry2)))
             (check (hash-ref app0-r "ok") => #t)
             (check (hash-ref app1-r "ok") => #t)
             (check (hash-ref app1 "offline_zero_wal") => #t)
             (check (hash-ref app1 "crl_chain_valid") => #t)
             (check (hash-ref app1 "chain_length") => 2)
             (check (hash-ref ver-ok-r "ok") => #t)
             (check (hash-ref ver-ok "offline_zero_wal") => #t)
             (check (hash-ref ver-ok "status") => "valid-fresh-unrevoked")
             (check (hash-ref ver-ok "violations") => '())
             (check (hash-ref ver-ok "crl_chain_valid") => #t)
             (check (hash-ref ver-ok "issuer_quorum_reached") => #t)
             (check (hash-ref ver-ok "crl_age") => 15)
             (check (hash-ref ver-ok "action_authorized") => #f)
             (check (hash-ref ver-ok "wal_mutated") => #f)
             (check (hash-ref ver-stale "status") => "rejected-by-crl-chain-or-freshness")
             (check (if (member "crl-snapshot-stale" (hash-ref ver-stale "violations")) #t #f) => #t)
             (check (hash-ref ver-rollback "status") => "rejected-by-crl-chain-or-freshness")
             (check (if (member "crl-sequence-rollback-detected" (hash-ref ver-rollback "violations")) #t #f) => #t)
             (check (hash-ref app-unrev1 "crl_chain_valid") => #f)
             (check (hash-ref ver-unrev "status") => "rejected-by-crl-chain-or-freshness")
             (check (if (member "invalid-crl-snapshot-chain" (hash-ref ver-unrev "violations")) #t #f) => #t)
             (check (hash-ref port-ok-r "ok") => #t)
             (check (hash-ref port-ok "offline_zero_wal") => #t)
             (check (hash-ref port-ok "status") => "all-certificates-fresh-valid-unrevoked")
             (check (hash-ref port-ok "verified_unrevoked_count") => 2)
             (check (hash-ref port-ok "revoked_or_invalid_count") => 0)
             (check (hash-ref port-ok "action_authorized") => #f)
             (check (hash-ref port-ok "wal_mutated") => #f)
             ;; Zero SQLite WAL mutations proven across both workspaces
             (check wal1-after => wal1-before)
             (check wal2-after => wal2-before)))
         (finally (delete-tree! tmp-dir)))))))
