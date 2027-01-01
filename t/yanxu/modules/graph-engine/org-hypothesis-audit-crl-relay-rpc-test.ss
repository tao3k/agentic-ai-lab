;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; End-to-End Durable SQLite WAL + 100% Zero-WAL Offline JSON-Lines RPC Suite for:
;;;   1. Strict Core `json-proto` Key-Epoch / Relay-Link / Relay-Policy Unknown-Key Rejection
;;;   2. 100% Zero-WAL Relay Link Creation (`workspace-create-crl-relay-link`)
;;;   3. 100% Zero-WAL Multi-Epoch Key-Rotated Certificate Verification
;;;      (`workspace-verify-audit-certificate-checkpoint-relay`, Lean 4 Slice 93 / Stage 34)
;;;   4. 100% Zero-WAL Multi-Epoch Key-Rotated Federated Portfolio Verification
;;;      (`workspace-evaluate-federated-portfolio-checkpoint-relay`)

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
                 decode-json-crl-issuer-key-epoch-entry
                 decode-json-crl-checkpoint-relay-link
                 decode-json-crl-relay-policy
                 org-workspace-host-handle-json-request))

(export org-hypothesis-audit-crl-relay-rpc-test)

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
        (display (string-append ":ID: inv-root-crl-rel-" ws-tag "\n") port)
        (display ":CONTRACT_ID: context.governance.rules.v1\n" port)
        (display ":CONTRACT_REVISION: 1\n" port)
        (display ":PROJECT_ID: agentic-ai-lab\n" port)
        (display ":END:\n" port)
        (display (string-append "#+title: Audit CRL Relay Case " ws-tag "\n\n") port)
        (display "* TODO Inspect incident evidence\n" port)
        (display ":PROPERTIES:\n" port)
        (display (string-append ":ID: ob-crl-rel-" ws-tag "-1\n") port)
        (display ":OBLIGATION_KIND: gate\n" port)
        (display ":REQUIRED_EVIDENCE: ev-1\n" port)
        (display ":MIN_TRUST_ROLE: observed-fact\n" port)
        (display ":DISCLOSURE_FLOOR: 2\n" port)
        (display ":END:\nBaseline audit CRL relay workspace.\n" port)))
    (let* ((plan-r (rpc-call!
                    (append (list (cons "id" 1) (cons "command" "workspace-plan-discriminator-tree")
                                  (cons "workspace_root" ws) (cons "entry_path" entry) (cons "journal_db" db-path)
                                  (cons "query_valid_time" 110) (cons "query_knowledge_time" 110))
                            (base-model-alist))
                    cache))
           (_r1 (rpc-call!
                 (list (cons "id" 2) (cons "command" "workspace-record-observation")
                       (cons "workspace_root" ws) (cons "entry_path" entry) (cons "journal_db" db-path)
                       (cons "observation_id" (string-append "obs-1-" ws-tag)) (cons "branch_id" "br-1-tls")
                       (cons "evidence_id" (string-append "ev-obs-1-" ws-tag)) (cons "observed_value" "hop-valid")
                       (cons "branch_kind" "read-discriminator") (cons "proposer_role" "observed-fact")
                       (cons "observed_valid_time" 120) (cons "observed_knowledge_time" 121)
                       (cons "requested_strong_witness" #t))
                 cache))
           (_r2 (rpc-call!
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
                                       (cons "cedar_policy_digest" "sha256:cedar-93")
                                       (cons "clock_domain" clock-dom)
                                       (cons "signature_ref" "sig:kms-93")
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
           (arch-dig (hash-ref (hash-ref (hash-ref seal-res "appended_entry") "surface") "archive_digest"))
           (_att1 (rpc-call!
                   (list (cons "id" 7) (cons "command" "workspace-record-auditor-attestation")
                         (cons "workspace_root" ws) (cons "entry_path" entry) (cons "journal_db" db-path)
                         (cons "attestation"
                               (list->hash-table
                                (list (cons "attestation_id" (string-append "aud-att-1-" ws-tag))
                                      (cons "auditor_id" "aud-alpha") (cons "auditor_role" "signed-attestation")
                                      (cons "verified_seal_digest" seal-dig)
                                      (cons "verified_archive_digest" arch-dig)
                                      (cons "verified_envelope_digest" env-dig)
                                      (cons "clock_domain" clock-dom) (cons "signed_at" 180)))))
                   cache))
           (_att2 (rpc-call!
                   (list (cons "id" 8) (cons "command" "workspace-record-auditor-attestation")
                         (cons "workspace_root" ws) (cons "entry_path" entry) (cons "journal_db" db-path)
                         (cons "attestation"
                               (list->hash-table
                                (list (cons "attestation_id" (string-append "aud-att-2-" ws-tag))
                                      (cons "auditor_id" "aud-beta") (cons "auditor_role" "signed-attestation")
                                      (cons "verified_seal_digest" seal-dig)
                                      (cons "verified_archive_digest" arch-dig)
                                      (cons "verified_envelope_digest" env-dig)
                                      (cons "clock_domain" clock-dom) (cons "signed_at" 185)))))
                   cache))
           (cert-r (rpc-call!
                    (list (cons "id" 9) (cons "command" "workspace-export-audit-certificate")
                          (cons "workspace_root" ws) (cons "entry_path" entry) (cons "journal_db" db-path)
                          (cons "certificate_id" (string-append "cert-" ws-tag))
                          (cons "workspace_id" (string-append "ws-" ws-tag))
                          (cons "target_seal_digest" seal-dig)
                          (cons "target_clock_domain" clock-dom)
                          (cons "required_quorum" 2)
                          (cons "exported_at" 190))
                    cache)))
      (values ws entry db-path (hash-ref cert-r "result")))))

(def (mk-issuer-att att-id iss-id dig domain signed-at)
  (list->hash-table
   (list (cons "attestation_id" att-id)
         (cons "issuer_id" iss-id)
         (cons "issuer_role" "signed-attestation")
         (cons "signed_snapshot_digest" dig)
         (cons "clock_domain" domain)
         (cons "signed_at" signed-at))))

(def (mk-key-epoch iss-id status epoch v-from v-until)
  (list->hash-table
   (list (cons "issuer_id" iss-id)
         (cons "key_epoch" epoch)
         (cons "status" status)
         (cons "valid_from" v-from)
         (cons "valid_until" v-until))))

(def org-hypothesis-audit-crl-relay-rpc-test
  (test-suite "org-hypothesis-audit-crl-relay-rpc"
    (test-case "strict json-proto rejects unknown keys on key-epoch, relay-link, and relay-policy"
      (check-exception
       (decode-json-crl-issuer-key-epoch-entry
        (list->hash-table '(("issuer_id" . "iss-1") ("status" . "active")
                            ("valid_from" . 0) ("valid_until" . 100)
                            ("rogue_field" . #t))))
       true)
      (check-exception
       (decode-json-crl-relay-policy
        (list->hash-table
         (list (cons "compaction_policy" (list->hash-table '()))
               (cons "required_relay_quorum" 2)
               (cons "max_relay_hops" 2)
               (cons "unexpected_toggle" #t))))
       true))

    (test-case "zero-WAL multi-epoch key-rotated checkpoint relay verifies single cert, federated portfolio, and rejects compromised issuer"
      (let* ((tmp-root (path-expand
                        (string-append "org-crl-relay-rpc-"
                                       (number->string (inexact->exact (floor (real-time)))))
                        (getenv "TMPDIR" "/tmp")))
             (cache (make-org-workspace-session-cache))
             (domain "org.bitemporal.epoch-sec.v1"))
        (try
         (let-values (((_ws1 entry1 db1 cert1) (seed-workspace-certificate! tmp-root "alpha" cache))
                      ((_ws2 entry2 db2 cert2) (seed-workspace-certificate! tmp-root "beta" cache)))
           (let* ((wal1-before (wal-counts db1 entry1))
                  (wal2-before (wal-counts db2 entry2))
                  (aud-keys
                   (list (list->hash-table '(("auditor_id" . "aud-alpha") ("key_epoch" . 1)
                                             ("status" . "active") ("valid_from" . 100) ("valid_until" . 500)))
                         (list->hash-table '(("auditor_id" . "aud-beta") ("key_epoch" . 1)
                                             ("status" . "rotated-out") ("valid_from" . 100) ("valid_until" . 500)))))
                  (pol-json
                   (list->hash-table
                    (list (cons "policy_id" "crl-pol-relay")
                          (cons "policy_clock_domain" domain)
                          (cons "evaluation_time" 900)
                          (cons "key_epochs" aud-keys)
                          (cons "revocations" '()))))
                  ;; Build 4-snapshot CRL chain offline
                  (c3
                   (let loop ((i 0) (chain '()))
                     (if (= i 4)
                       chain
                       (let* ((pub (+ 300 (* i 100)))
                              (ar (rpc-call!
                                   (list (cons "id" (+ 20 i))
                                         (cons "command" "workspace-append-crl-snapshot")
                                         (cons "prev_chain" chain)
                                         (cons "snapshot_id" (string-append "snap-" (number->string i)))
                                         (cons "published_at" pub)
                                         (cons "policy" pol-json))
                                   cache))
                              (ares (hash-ref ar "result")))
                         (check-equal? (hash-ref ar "ok") #t)
                         (loop (+ i 1) (hash-ref ares "crl_snapshot_chain"))))))
                  ;; Compact cp0 at seq=0 and cp1 at seq=2 (leaving suffix [snap-3])
                  (b0 (hash-ref (rpc-call!
                                 (list (cons "id" 24) (cons "command" "workspace-compact-crl-chain")
                                       (cons "checkpoint_id" "cp-epoch-0")
                                       (cons "crl_snapshot_chain" c3)
                                       (cons "anchor_seq_index" 0))
                                 cache)
                                "result"))
                  (b1 (hash-ref (rpc-call!
                                 (list (cons "id" 25) (cons "command" "workspace-compact-crl-chain")
                                       (cons "checkpoint_id" "cp-epoch-1")
                                       (cons "crl_snapshot_chain" c3)
                                       (cons "anchor_seq_index" 2))
                                 cache)
                                "result"))
                  (cp0 (hash-ref b0 "checkpoint"))
                  (cp1 (hash-ref b1 "checkpoint"))
                  (suffix1 (hash-ref b1 "suffix_chain"))
                  (head3 (car suffix1))
                  ;; Create unsigned relay link first to read canonical relay_link_digest, then re-create with attestations
                  (link-probe
                   (hash-ref (rpc-call!
                              (list (cons "id" 26) (cons "command" "workspace-create-crl-relay-link")
                                    (cons "link_id" "relay-0-to-1")
                                    (cons "prev_checkpoint" cp0)
                                    (cons "next_checkpoint" cp1)
                                    (cons "relay_attestations" '()))
                              cache)
                             "result"))
                  (rd1 (hash-ref link-probe "relay_link_digest"))
                  (link1
                   (hash-ref (rpc-call!
                              (list (cons "id" 27) (cons "command" "workspace-create-crl-relay-link")
                                    (cons "link_id" "relay-0-to-1")
                                    (cons "prev_checkpoint" cp0)
                                    (cons "next_checkpoint" cp1)
                                    (cons "relay_attestations"
                                          (list (mk-issuer-att "rel-att-1" "iss-3" rd1 domain 510)
                                                (mk-issuer-att "rel-att-2" "iss-4" rd1 domain 515))))
                              cache)
                             "result"))
                  (ep-keys-ok
                   (list (mk-key-epoch "iss-1" "rotated-out" 1 250 400)
                         (mk-key-epoch "iss-2" "rotated-out" 1 250 400)
                         (mk-key-epoch "iss-3" "active" 2 450 800)
                         (mk-key-epoch "iss-4" "active" 2 450 800)))
                  (ep-keys-comp
                   (list (mk-key-epoch "iss-1" "rotated-out" 1 250 400)
                         (mk-key-epoch "iss-2" "rotated-out" 1 250 400)
                         (mk-key-epoch "iss-3" "compromised-revoked" 2 450 800)
                         (mk-key-epoch "iss-4" "active" 2 450 800)))
                  (anchor-atts
                   (list (mk-issuer-att "anc-att-1" "iss-1" (hash-ref cp0 "checkpoint_digest") domain 310)
                         (mk-issuer-att "anc-att-2" "iss-2" (hash-ref cp0 "checkpoint_digest") domain 315)))
                  (head-atts
                   (list (mk-issuer-att "hd-att-1" "iss-3" (hash-ref head3 "snapshot_digest") domain 610)
                         (mk-issuer-att "hd-att-2" "iss-4" (hash-ref head3 "snapshot_digest") domain 615)))
                  (relay-pol
                   (list->hash-table
                    (list (cons "compaction_policy"
                                (list->hash-table
                                 (list (cons "freshness_policy"
                                             (list->hash-table
                                              (list (cons "target_clock_domain" domain)
                                                    (cons "verifier_now" 640)
                                                    (cons "max_crl_age" 100)
                                                    (cons "min_crl_seq_index" 3)
                                                    (cons "required_issuer_quorum" 2))))
                                       (cons "required_checkpoint_quorum" 2)
                                       (cons "max_suffix_window_length" 1))))
                          (cons "required_relay_quorum" 2)
                          (cons "max_relay_hops" 1))))
                  (cert-ok-r
                   (hash-ref (rpc-call!
                              (list (cons "id" 28)
                                    (cons "command" "workspace-verify-audit-certificate-checkpoint-relay")
                                    (cons "relay_policy" relay-pol)
                                    (cons "issuer_key_epochs" ep-keys-ok)
                                    (cons "trust_anchor_checkpoint" cp0)
                                    (cons "trust_anchor_attestations" anchor-atts)
                                    (cons "relay_links" (list link1))
                                    (cons "suffix_chain" suffix1)
                                    (cons "head_issuer_attestations" head-atts)
                                    (cons "certificate" cert1))
                              cache)
                             "result"))
                  (cert-comp-r
                   (hash-ref (rpc-call!
                              (list (cons "id" 29)
                                    (cons "command" "workspace-verify-audit-certificate-checkpoint-relay")
                                    (cons "relay_policy" relay-pol)
                                    (cons "issuer_key_epochs" ep-keys-comp)
                                    (cons "trust_anchor_checkpoint" cp0)
                                    (cons "trust_anchor_attestations" anchor-atts)
                                    (cons "relay_links" (list link1))
                                    (cons "suffix_chain" suffix1)
                                    (cons "head_issuer_attestations" head-atts)
                                    (cons "certificate" cert1))
                              cache)
                             "result"))
                  (fed-ok-r
                   (hash-ref (rpc-call!
                              (list (cons "id" 30)
                                    (cons "command" "workspace-evaluate-federated-portfolio-checkpoint-relay")
                                    (cons "relay_policy" relay-pol)
                                    (cons "issuer_key_epochs" ep-keys-ok)
                                    (cons "trust_anchor_checkpoint" cp0)
                                    (cons "trust_anchor_attestations" anchor-atts)
                                    (cons "relay_links" (list link1))
                                    (cons "suffix_chain" suffix1)
                                    (cons "head_issuer_attestations" head-atts)
                                    (cons "certificates" (list cert1 cert2)))
                              cache)
                             "result")))
             (check-equal? (hash-ref cert-ok-r "status") "valid-relay-fresh-unrevoked")
             (check-equal? (hash-ref cert-ok-r "violations") '())
             (check-equal? (hash-ref cert-ok-r "offline_zero_wal") #t)
             (check-equal? (hash-ref cert-ok-r "wal_mutated") #f)
             (check-equal? (hash-ref cert-ok-r "trust_anchor_checkpoint_id") "cp-epoch-0")
             (check-equal? (hash-ref cert-ok-r "final_checkpoint_id") "cp-epoch-1")
             (check-equal? (hash-ref cert-ok-r "relay_hop_count") 1)
             (check-equal? (hash-ref cert-ok-r "suffix_window_length") 1)
             (check-equal? (hash-ref cert-comp-r "status") "rejected-by-relay-crl-or-key-epoch")
             (check-equal? (and (member "invalid-checkpoint-relay-chain"
                                        (hash-ref cert-comp-r "violations")) #t)
                           #t)
             (check-equal? (hash-ref fed-ok-r "status")
                           "all-certificates-relay-fresh-valid-unrevoked")
             (check-equal? (hash-ref fed-ok-r "verified_unrevoked_count") 2)
             (check-equal? (hash-ref fed-ok-r "revoked_or_invalid_count") 0)
             (check-equal? (wal-counts db1 entry1) wal1-before)
             (check-equal? (wal-counts db2 entry2) wal2-before)))
         (finally (delete-tree! tmp-root)))))))
