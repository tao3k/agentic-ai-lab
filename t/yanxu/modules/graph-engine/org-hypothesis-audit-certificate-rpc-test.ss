;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; End-to-End Durable SQLite WAL + Zero-WAL Offline JSON-Lines RPC Suite for:
;;;   1. Read-Only WAL Portable Audit Quorum Certificate Export
;;;      (`workspace-export-audit-certificate`, Lean 4 Slice 89 / Stage 30)
;;;   2. 100% Zero-WAL Offline Certificate Verification
;;;      (`workspace-verify-audit-certificate`)
;;;   3. 100% Zero-WAL Offline Federated Multi-Workspace Portfolio Aggregation
;;;      (`workspace-evaluate-federated-audit-portfolio`)
;;;   4. Slimmed Core `json-proto` Legacy `org-workspace-rpc.ss` Unknown-Key
;;;      Fail-Closed Rejection (`decode-json-evidence-fact`, `decode-json-org-edit-op`)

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
                 decode-json-evidence-fact
                 decode-json-org-edit-op
                 org-workspace-host-handle-json-request))

(export org-hypothesis-audit-certificate-rpc-test)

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

(def (setup-sealed-quorum-workspace! tmp-dir ws-tag cache)
  (let* ((ws (path-expand ws-tag tmp-dir))
         (entry "case.org")
         (db-path (path-expand (string-append ws-tag "-journal.sqlite") tmp-dir))
         (clock-dom "org.bitemporal.epoch-sec.v1"))
    (create-directory* ws)
    (call-with-output-file (path-expand entry ws)
      (lambda (port)
        (display ":PROPERTIES:\n" port)
        (display (string-append ":ID: inv-root-audit-" ws-tag "\n") port)
        (display ":CONTRACT_ID: context.governance.rules.v1\n" port)
        (display ":CONTRACT_REVISION: 1\n" port)
        (display ":PROJECT_ID: agentic-ai-lab\n" port)
        (display ":END:\n" port)
        (display (string-append "#+title: Audit Certificate Case " ws-tag "\n\n") port)
        (display "* TODO Inspect incident evidence\n" port)
        (display ":PROPERTIES:\n" port)
        (display (string-append ":ID: ob-audit-" ws-tag "-1\n") port)
        (display ":OBLIGATION_KIND: gate\n" port)
        (display ":REQUIRED_EVIDENCE: ev-1\n" port)
        (display ":MIN_TRUST_ROLE: observed-fact\n" port)
        (display ":DISCLOSURE_FLOOR: 2\n" port)
        (display ":END:\nBaseline audit certificate workspace.\n" port)))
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
                                       (cons "cedar_policy_digest" "sha256:cedar-89")
                                       (cons "clock_domain" clock-dom)
                                       (cons "signature_ref" "sig:kms-89")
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
                                    ("auditor_id" . ,(cdr aud-pair))
                                    ("auditor_role" . "signed-attestation")
                                    ("verified_seal_digest" . ,seal-dig)
                                    ("verified_archive_digest" . ,arch-dig)
                                    ("verified_envelope_digest" . ,env-dig)
                                    ("clock_domain" . ,clock-dom)
                                    ("signed_at" . 180)))))
                     cache))
                (ares (hash-ref ar "result")))
           (check (hash-ref ar "ok") => #t)
           (check (hash-ref ares "status") => "recorded")))
       (list (cons (string-append "att-a-" ws-tag) "auditor-alice")
             (cons (string-append "att-b-" ws-tag) "auditor-bob")))
      (values ws entry db-path seal-dig))))

(def org-hypothesis-audit-certificate-rpc-test
  (test-suite "Stage 30: Portable Audit Certificate, Zero-WAL Offline Verifier & Federated RPC"
    (test-case "slimmed Core json-proto decoders reject unknown wire keys fail-closed"
      (check-exception
       (decode-json-evidence-fact
        (list->hash-table '(("evidence_id" . "ev:1")
                            ("origin_tier" . "observed-fact")
                            ("forged_admin_bypass" . #t))))
       true)
      (check-exception
       (decode-json-org-edit-op
        (list->hash-table '(("op" . "set-todo")
                            ("target_id" . "n1")
                            ("keyword" . "DONE")
                            ("rogue_flag" . #t))))
       true))

    (test-case "export -> zero-WAL offline verify -> adversarial tamper -> 2-workspace federated portfolio"
      (let* ((tmp-dir (path-expand
                       (string-append "org-audit-certificate-rpc-"
                                      (number->string (inexact->exact (floor (time->seconds (current-time))))))
                       "/tmp"))
             (cache (make-org-workspace-session-cache)))
        (try
         (let-values (((ws1 entry1 db1 seal1) (setup-sealed-quorum-workspace! tmp-dir "ws-alpha" cache))
                      ((ws2 entry2 db2 seal2) (setup-sealed-quorum-workspace! tmp-dir "ws-beta" cache)))
           (let* ((wal1-before (wal-counts db1 entry1))
                  ;; Export workspace-alpha certificate (STRICTLY READ-ONLY WAL!)
                  (exp1-r (rpc-call!
                           (list (cons "id" 20) (cons "command" "workspace-export-audit-certificate")
                                 (cons "workspace_root" ws1) (cons "entry_path" entry1) (cons "journal_db" db1)
                                 (cons "certificate_id" "cert-alpha-1")
                                 (cons "workspace_id" "workspace-alpha")
                                 (cons "target_seal_digest" seal1)
                                 (cons "target_clock_domain" "org.bitemporal.epoch-sec.v1")
                                 (cons "required_quorum" 2)
                                 (cons "exported_at" 200))
                           cache))
                  (cert1 (hash-ref exp1-r "result"))
                  (exp2-r (rpc-call!
                           (list (cons "id" 21) (cons "command" "workspace-export-audit-certificate")
                                 (cons "workspace_root" ws2) (cons "entry_path" entry2) (cons "journal_db" db2)
                                 (cons "certificate_id" "cert-beta-1")
                                 (cons "workspace_id" "workspace-beta")
                                 (cons "target_seal_digest" seal2)
                                 (cons "target_clock_domain" "org.bitemporal.epoch-sec.v1")
                                 (cons "required_quorum" 2)
                                 (cons "exported_at" 205))
                           cache))
                  (cert2 (hash-ref exp2-r "result")))
             (check (hash-ref exp1-r "ok") => #t)
             (check (hash-ref cert1 "claimed_chain_valid") => #t)
             (check (hash-ref cert1 "claimed_quorum_status") => "quorum-reached")
             (check (hash-ref cert1 "claimed_valid_auditor_count") => 2)
             (check (hash-ref cert1 "action_authorized") => #f)
             (check (hash-ref cert1 "wal_mutated") => #f)
             ;; Zero WAL writes on certificate export
             (check (wal-counts db1 entry1) => wal1-before)

             ;; 1. 100% ZERO-WAL OFFLINE VERIFICATION (NO journal_db, NO workspace_root!)
             (let* ((ver1-r (rpc-call!
                             (list (cons "id" 22) (cons "command" "workspace-verify-audit-certificate")
                                   (cons "certificate" cert1))
                             cache))
                    (ver1 (hash-ref ver1-r "result")))
               (check (hash-ref ver1-r "ok") => #t)
               (check (hash-ref ver1 "offline_zero_wal") => #t)
               (check (hash-ref ver1 "status") => "certificate-valid")
               (check (hash-ref ver1 "violations") => '())
               (check (hash-ref ver1 "recomputed_chain_valid") => #t)
               (check (hash-ref ver1 "recomputed_quorum_status") => "quorum-reached")
               (check (hash-ref ver1 "recomputed_distinct_valid_auditor_count") => 2)
               (check (hash-ref ver1 "action_authorized") => #f)
               (check (hash-ref ver1 "wal_mutated") => #f))

             ;; 2. Strict Core json-proto rejects unknown wire key on certificate
             (let ((unk-r (rpc-call!
                           (list (cons "id" 23) (cons "command" "workspace-verify-audit-certificate")
                                 (cons "certificate" (clone-hash-with cert1 "rogue_bypass" #t)))
                           cache)))
               (check (hash-ref unk-r "ok") => #f))

             ;; 3. Adversarial: forged digest, Sybil quorum forgery, authority escalation
             (let* ((cert-forged (clone-hash-with cert1 "claimed_certificate_digest" "sha256:forged"))
                    (vf-r (rpc-call!
                           (list (cons "id" 24) (cons "command" "workspace-verify-audit-certificate")
                                 (cons "certificate" cert-forged))
                           cache))
                    (vf (hash-ref vf-r "result"))
                    (first-att (car (hash-ref cert1 "attestations")))
                    (cert-sybil (clone-hash-with cert1 "attestations" (list first-att first-att)))
                    (vs-r (rpc-call!
                           (list (cons "id" 25) (cons "command" "workspace-verify-audit-certificate")
                                 (cons "certificate" cert-sybil))
                           cache))
                    (vs (hash-ref vs-r "result"))
                    (cert-esc (clone-hash-with cert1 "action_authorized" #t))
                    (ve-r (rpc-call!
                           (list (cons "id" 26) (cons "command" "workspace-verify-audit-certificate")
                                 (cons "certificate" cert-esc))
                           cache))
                    (ve (hash-ref ve-r "result")))
               (check (hash-ref vf "status") => "certificate-invalid")
               (check (if (member "certificate-digest-mismatch" (hash-ref vf "violations")) #t #f) => #t)
               (check (hash-ref vs "status") => "certificate-invalid")
               (check (if (member "quorum-not-reached" (hash-ref vs "violations")) #t #f) => #t)
               (check (hash-ref vs "recomputed_quorum_status") => "quorum-pending")
               (check (hash-ref ve "status") => "certificate-invalid")
               (check (if (member "authority-escalation-detected" (hash-ref ve "violations")) #t #f) => #t)

               ;; 4. 100% ZERO-WAL OFFLINE FEDERATED 2-WORKSPACE PORTFOLIO
               (let* ((port-ok-r (rpc-call!
                                  (list (cons "id" 27)
                                        (cons "command" "workspace-evaluate-federated-audit-portfolio")
                                        (cons "expected_clock_domain" "org.bitemporal.epoch-sec.v1")
                                        (cons "certificates" (list cert1 cert2)))
                                  cache))
                      (port-ok (hash-ref port-ok-r "result"))
                      (port-empty-r (rpc-call!
                                     (list (cons "id" 28)
                                           (cons "command" "workspace-evaluate-federated-audit-portfolio")
                                           (cons "expected_clock_domain" "org.bitemporal.epoch-sec.v1")
                                           (cons "certificates" '()))
                                     cache))
                      (port-empty (hash-ref port-empty-r "result"))
                      (port-poison-r (rpc-call!
                                      (list (cons "id" 29)
                                            (cons "command" "workspace-evaluate-federated-audit-portfolio")
                                            (cons "expected_clock_domain" "org.bitemporal.epoch-sec.v1")
                                            (cons "certificates" (list cert-forged cert2)))
                                      cache))
                      (port-poison (hash-ref port-poison-r "result"))
                      (port-drift-r (rpc-call!
                                     (list (cons "id" 30)
                                           (cons "command" "workspace-evaluate-federated-audit-portfolio")
                                           (cons "expected_clock_domain" "utc-drifted-domain")
                                           (cons "certificates" (list cert1 cert2)))
                                     cache))
                      (port-drift (hash-ref port-drift-r "result"))
                      (cert2-as-alpha (clone-hash-with cert2 "workspace_id" "workspace-alpha"))
                      (port-dup-r (rpc-call!
                                   (list (cons "id" 31)
                                         (cons "command" "workspace-evaluate-federated-audit-portfolio")
                                         (cons "expected_clock_domain" "org.bitemporal.epoch-sec.v1")
                                         (cons "certificates" (list cert1 cert2-as-alpha)))
                                   cache))
                      (port-dup (hash-ref port-dup-r "result")))
                 (check (hash-ref port-ok-r "ok") => #t)
                 (check (hash-ref port-ok "offline_zero_wal") => #t)
                 (check (hash-ref port-ok "status") => "all-certificates-verified")
                 (check (hash-ref port-ok "violations") => '())
                 (check (hash-ref port-ok "verified_certificate_count") => 2)
                 (check (hash-ref port-ok "failed_certificate_count") => 0)
                 (check (hash-ref port-ok "distinct_workspace_ids")
                        => '("workspace-alpha" "workspace-beta"))
                 (check (hash-ref port-ok "action_authorized") => #f)
                 (check (hash-ref port-ok "wal_mutated") => #f)
                 (check (hash-ref port-empty "status") => "portfolio-rejected")
                 (check (if (member "empty-portfolio" (hash-ref port-empty "violations")) #t #f) => #t)
                 (check (hash-ref port-poison "status") => "portfolio-rejected")
                 (check (if (member "certificate-verification-failed" (hash-ref port-poison "violations")) #t #f) => #t)
                 (check (hash-ref port-poison "verified_certificate_count") => 1)
                 (check (hash-ref port-poison "failed_certificate_count") => 1)
                 (check (hash-ref port-drift "status") => "portfolio-rejected")
                 (check (if (member "clock-domain-inconsistent" (hash-ref port-drift "violations")) #t #f) => #t)
                 (check (hash-ref port-dup "status") => "portfolio-rejected")
                 (check (if (member "duplicate-workspace-conflict" (hash-ref port-dup "violations")) #t #f) => #t)
                 ;; WAL completely untouched throughout all offline verification & federation calls
                 (check (wal-counts db1 entry1) => wal1-before)))))
         (finally (delete-tree! tmp-dir)))))))
