;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; End-to-End Durable SQLite WAL + 100% Zero-WAL Offline JSON-Lines RPC Suite for:
;;;   1. Strict Core `json-proto` CRL & Key-Epoch Contract Unknown-Key Rejection
;;;   2. 100% Zero-WAL Offline CRL-Aware Certificate Verification
;;;      (`workspace-verify-audit-certificate-crl`, Lean 4 Slice 90 / Stage 31)
;;;   3. 100% Zero-WAL Offline CRL-Aware Federated Portfolio Verification
;;;      (`workspace-evaluate-federated-portfolio-crl`)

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
                 decode-json-audit-revocation-policy
                 org-workspace-host-handle-json-request))

(export org-hypothesis-audit-crl-rpc-test)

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
        (display (string-append ":ID: inv-root-crl-" ws-tag "\n") port)
        (display ":CONTRACT_ID: context.governance.rules.v1\n" port)
        (display ":CONTRACT_REVISION: 1\n" port)
        (display ":PROJECT_ID: agentic-ai-lab\n" port)
        (display ":END:\n" port)
        (display (string-append "#+title: Audit CRL Case " ws-tag "\n\n") port)
        (display "* TODO Inspect incident evidence\n" port)
        (display ":PROPERTIES:\n" port)
        (display (string-append ":ID: ob-crl-" ws-tag "-1\n") port)
        (display ":OBLIGATION_KIND: gate\n" port)
        (display ":REQUIRED_EVIDENCE: ev-1\n" port)
        (display ":MIN_TRUST_ROLE: observed-fact\n" port)
        (display ":DISCLOSURE_FLOOR: 2\n" port)
        (display ":END:\nBaseline audit CRL workspace.\n" port)))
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
                                       (cons "cedar_policy_digest" "sha256:cedar-90")
                                       (cons "clock_domain" clock-dom)
                                       (cons "signature_ref" "sig:kms-90")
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

(def org-hypothesis-audit-crl-rpc-test
  (test-suite "org-hypothesis-audit-crl-rpc"
    (test-case "Core json-proto CRL policy rejects unknown forged keys fail-closed"
      (check-exception
       (decode-json-audit-revocation-policy
        (list->hash-table
         '(("policy_id" . "pol-bad")
           ("policy_clock_domain" . "utc-prod")
           ("forged_unknown_key" . "inject"))))
       true))

    (test-case "zero-WAL offline CRL single-cert + 2-workspace federated verification & adversarial controls"
      (let* ((tmp-dir (path-expand
                       (string-append "org-audit-crl-rpc-"
                                      (number->string (inexact->exact (floor (time->seconds (current-time))))))
                       "/tmp"))
             (cache (make-org-workspace-session-cache)))
        (try
         (create-directory* tmp-dir)
         (let-values (((_ws1 entry1 db1 cert1)
                       (setup-certified-workspace! tmp-dir "alpha" "org.bitemporal.epoch-sec.v1" cache))
                      ((_ws2 entry2 db2 cert2)
                       (setup-certified-workspace! tmp-dir "beta" "org.bitemporal.epoch-sec.v1" cache)))
           (let* ((wal1-before (wal-counts db1 entry1))
                  (wal2-before (wal-counts db2 entry2))
                  (k1 (list->hash-table
                       '(("auditor_id" . "aud-alpha") ("key_epoch" . 1)
                         ("status" . "active") ("valid_from" . 100) ("valid_until" . 300))))
                  (k2-rot (list->hash-table
                           '(("auditor_id" . "aud-beta") ("key_epoch" . 1)
                             ("status" . "rotated-out") ("valid_from" . 100) ("valid_until" . 180))))
                  (spoof-rev (list->hash-table
                              (list (cons "revocation_id" "rev-spoof")
                                    (cons "revoker_role" "model-proposal")
                                    (cons "target_certificate_id" "cert-alpha")
                                    (cons "target_certificate_digest"
                                          (hash-ref cert1 "claimed_certificate_digest"))
                                    (cons "revoked_at" 190))))
                  (clean-pol (list->hash-table
                              (list (cons "policy_id" "crl-prod-1")
                                    (cons "policy_clock_domain" "org.bitemporal.epoch-sec.v1")
                                    (cons "evaluation_time" 200)
                                    (cons "key_epochs" (list k1 k2-rot))
                                    (cons "revocations" (list spoof-rev)))))
                  ;; 1. Clean CRL verification (zero WAL!)
                  (r-clean (rpc-call!
                            (list (cons "id" 10)
                                  (cons "command" "workspace-verify-audit-certificate-crl")
                                  (cons "revocation_policy" clean-pol)
                                  (cons "certificate" cert1))
                            cache))
                  (rep-clean (hash-ref r-clean "result"))
                  ;; 2. Signed explicit revocation
                  (signed-rev (list->hash-table
                               (list (cons "revocation_id" "rev-signed-1")
                                     (cons "revoker_role" "signed-attestation")
                                     (cons "target_certificate_id" "cert-alpha")
                                     (cons "target_certificate_digest"
                                           (hash-ref cert1 "claimed_certificate_digest"))
                                     (cons "revoked_at" 195))))
                  (revoked-pol (list->hash-table
                                (list (cons "policy_id" "crl-prod-rev")
                                      (cons "policy_clock_domain" "org.bitemporal.epoch-sec.v1")
                                      (cons "evaluation_time" 200)
                                      (cons "key_epochs" (list k1 k2-rot))
                                      (cons "revocations" (list signed-rev)))))
                  (r-revoked (rpc-call!
                              (list (cons "id" 11)
                                    (cons "command" "workspace-verify-audit-certificate-crl")
                                    (cons "revocation_policy" revoked-pol)
                                    (cons "certificate" cert1))
                              cache))
                  (rep-revoked (hash-ref r-revoked "result"))
                  ;; 3. Compromised auditor key drops 2-of-2 quorum
                  (k1-comp (list->hash-table
                            '(("auditor_id" . "aud-alpha") ("key_epoch" . 1)
                              ("status" . "compromised-revoked")
                              ("valid_from" . 100) ("valid_until" . 300))))
                  (comp-pol (list->hash-table
                             (list (cons "policy_id" "crl-prod-comp")
                                   (cons "policy_clock_domain" "org.bitemporal.epoch-sec.v1")
                                   (cons "evaluation_time" 200)
                                   (cons "key_epochs" (list k1-comp k2-rot))
                                   (cons "revocations" '()))))
                  (r-comp (rpc-call!
                           (list (cons "id" 12)
                                 (cons "command" "workspace-verify-audit-certificate-crl")
                                 (cons "revocation_policy" comp-pol)
                                 (cons "certificate" cert1))
                           cache))
                  (rep-comp (hash-ref r-comp "result"))
                  ;; 4. Federated 2-workspace CRL portfolio (clean vs 1 revoked)
                  (rp-clean (rpc-call!
                             (list (cons "id" 13)
                                   (cons "command" "workspace-evaluate-federated-portfolio-crl")
                                   (cons "expected_clock_domain" "org.bitemporal.epoch-sec.v1")
                                   (cons "revocation_policy" clean-pol)
                                   (cons "certificates" (list cert1 cert2)))
                             cache))
                  (port-clean (hash-ref rp-clean "result"))
                  (rp-revoked (rpc-call!
                               (list (cons "id" 14)
                                     (cons "command" "workspace-evaluate-federated-portfolio-crl")
                                     (cons "expected_clock_domain" "org.bitemporal.epoch-sec.v1")
                                     (cons "revocation_policy" revoked-pol)
                                     (cons "certificates" (list cert1 cert2)))
                               cache))
                  (port-revoked (hash-ref rp-revoked "result"))
                  ;; 5. Unknown key inside RPC revocation_policy fails closed with ok=#f
                  (bad-key-resp
                   (rpc-call!
                    (list (cons "id" 15)
                          (cons "command" "workspace-verify-audit-certificate-crl")
                          (cons "revocation_policy"
                                (list->hash-table
                                 '(("policy_id" . "crl-bad")
                                   ("policy_clock_domain" . "org.bitemporal.epoch-sec.v1")
                                   ("bogus_forged_key" . #t))))
                          (cons "certificate" cert1))
                    cache)))
             ;; Zero WAL mutations during all offline CRL checks
             (check (wal-counts db1 entry1) => wal1-before)
             (check (wal-counts db2 entry2) => wal2-before)
             ;; Clean CRL check
             (check (hash-ref r-clean "ok") => #t)
             (check (hash-ref rep-clean "offline_zero_wal") => #t)
             (check (hash-ref rep-clean "status") => "valid-unrevoked")
             (check (hash-ref rep-clean "violations") => '())
             (check (hash-ref rep-clean "ignored_untrusted_revocation_count") => 1)
             (check (hash-ref rep-clean "post_crl_distinct_valid_auditor_count") => 2)
             (check (hash-ref rep-clean "action_authorized") => #f)
             (check (hash-ref rep-clean "wal_mutated") => #f)
             ;; Signed revocation fails closed
             (check (hash-ref r-revoked "ok") => #t)
             (check (hash-ref rep-revoked "status") => "revoked-or-invalid")
             (check (hash-ref rep-revoked "explicitly_revoked") => #t)
             (check (if (member "certificate-explicitly-revoked"
                                (hash-ref rep-revoked "violations")) #t #f)
                    => #t)
             ;; Compromised auditor drops 2-of-2 quorum
             (check (hash-ref rep-comp "status") => "revoked-or-invalid")
             (check (hash-ref rep-comp "compromised_auditor_ids") => '("aud-alpha"))
             (check (if (member "effective-quorum-below-threshold-after-crl"
                                (hash-ref rep-comp "violations")) #t #f)
                    => #t)
             ;; Federated portfolio clean vs 1 revoked
             (check (hash-ref rp-clean "ok") => #t)
             (check (hash-ref port-clean "offline_zero_wal") => #t)
             (check (hash-ref port-clean "status") => "all-certificates-valid-unrevoked")
             (check (hash-ref port-clean "verified_unrevoked_count") => 2)
             (check (hash-ref port-clean "revoked_or_invalid_count") => 0)
             (check (hash-ref port-revoked "status") => "portfolio-rejected-by-crl")
             (check (hash-ref port-revoked "verified_unrevoked_count") => 1)
             (check (hash-ref port-revoked "revoked_or_invalid_count") => 1)
             (check (hash-ref port-revoked "failed_workspace_ids") => '("ws-alpha"))
             ;; Unknown wire key fails closed
             (check (hash-ref bad-key-resp "ok") => #f)))
         (finally (delete-tree! tmp-dir)))))))
