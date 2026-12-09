;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Pure POO Unit & Adversarial Suite for Signed CRL Snapshot Chain,
;;; Monotonic Revocation/Compromise Continuity & Anti-Rollback Freshness Fence
;;; (`t/library/evidence-assessment/hypothesis-audit-crl-chain-test.ss`,
;;;  Lean 4 Slice 91 / Stage 32).

(import :std/test
        (only-in :clan/poo/object .call .o .ref)
        :tao3k/agentic-ai-lab/modules/evidence-assessment/hypothesis-governance-base
        :tao3k/agentic-ai-lab/modules/evidence-assessment/hypothesis-audit-verifier
        :tao3k/agentic-ai-lab/modules/evidence-assessment/hypothesis-audit-seal-quorum
        :tao3k/agentic-ai-lab/modules/evidence-assessment/hypothesis-audit-certificate
        :tao3k/agentic-ai-lab/modules/evidence-assessment/hypothesis-audit-crl
        :tao3k/agentic-ai-lab/modules/evidence-assessment/hypothesis-audit-crl-chain)

(export hypothesis-audit-crl-chain-test)

(def (%mk-surface archive-digest envelope-digest)
  (make-claimed-audit-archive-surface
   archive-digest
   envelope-digest
   verdict-status: 'handoff-ready
   ticket-digest: "tkt-crl-chain-001"
   approval-time: 10
   expires-at: 500
   audit-time: 90
   lifecycle-state: 'awaiting-redemption
   redemption-status: 'rejected
   redemption-count: 0
   revocation-count: 0
   verification-status: 'awaiting-redemption
   competing-hypothesis-count: 2
   zone1-prefix-digest: "zone1-crl-chain-001"))

(def (%mk-verified-report surface)
  (.call AuditArchiveVerificationReport. refine
   (.o (status := 'verified-authentic)
       (tamper-reasons := '())
       (claimed-archive-digest := (.ref surface 'archive-digest))
       (recomputed-archive-digest := (.ref surface 'archive-digest))
       (envelope-digest := (.ref surface 'envelope-digest))
       (zone1-zero-drift? := #t)
       (competing-hypotheses-preserved? := #t)
       (zero-authority-verified? := #t)
       (report-digest := (canonical-sha256-digest
                          (list 'mock-ver-chain (.ref surface 'archive-digest)))))))

(def (%mk-valid-chain)
  (let* ((s0 (%mk-surface "arch-crl-chain-001" "env-crl-chain-001"))
         (r0 (%mk-verified-report s0))
         (res0 (append-audit-archive-seal '() "seal-crl-chain-0" "" r0 s0 100)))
    (list (.ref res0 'ledger)
          (car (.ref res0 'ledger)))))

(def (%mk-att att-id aud-id entry signed-at)
  (let ((s (.ref entry 'surface)))
    (make-independent-auditor-attestation
     att-id aud-id
     (.ref entry 'seal-digest)
     (.ref s 'archive-digest)
     (.ref s 'envelope-digest)
     "utc-prod"
     signed-at
     auditor-role: 'signed-attestation)))

(def hypothesis-audit-crl-chain-test
  (test-suite "hypothesis-audit-crl-chain"
    (test-case "completeness: 2-snapshot monotonic CRL chain + 2-of-2 signed issuers + fresh window verifies valid-fresh-unrevoked"
      (let* ((chain-data (%mk-valid-chain))
             (seal-chain (car chain-data))
             (entry (cadr chain-data))
             (a1 (%mk-att "att-1" "aud-alpha" entry 150))
             (a2 (%mk-att "att-2" "aud-beta" entry 160))
             (cert1 (export-audit-quorum-certificate
                     "cert-ws1" "ws-alpha" (.ref entry 'seal-digest)
                     "utc-prod" 2 seal-chain (list a1 a2) 200))
             (k1 (make-auditor-key-epoch-entry "aud-alpha" 1 'active 100 400))
             (k2 (make-auditor-key-epoch-entry "aud-beta" 1 'rotated-out 100 180))
             (spoof-rev (make-certificate-revocation-entry
                         "rev-spoof" 'model-proposal
                         "cert-ws1" (.ref cert1 'claimed-certificate-digest) 210))
             (pol0 (make-audit-revocation-policy-bundle
                    "crl-pol-0" "utc-prod" 220 (list k1 k2) (list spoof-rev)))
             (pol1 (make-audit-revocation-policy-bundle
                    "crl-pol-1" "utc-prod" 250 (list k1 k2) (list spoof-rev)))
             (crl-chain0 (append-crl-snapshot-entry '() "snap-0" 210 pol0))
             (crl-chain1 (append-crl-snapshot-entry crl-chain0 "snap-1" 240 pol1))
             (head (crl-chain-head crl-chain1))
             (ia1 (make-crl-issuer-attestation
                   "iss-att-1" "crl-issuer-alpha" 'signed-attestation
                   (.ref head 'snapshot-digest) "utc-prod" 242))
             (ia2 (make-crl-issuer-attestation
                   "iss-att-2" "crl-issuer-beta" 'signed-attestation
                   (.ref head 'snapshot-digest) "utc-prod" 243))
             (fp (make-crl-freshness-policy "utc-prod" 255 30 1 2))
             (rep (verify-audit-certificate-with-crl-chain
                   fp crl-chain1 (list ia1 ia2) cert1))
             (tbl (object->json-table rep)))
        ;; True POO incremental inheritance checks
        (check (.ref head 'non-authoritative?) => #t)
        (check (.ref ia1 'non-authoritative?) => #t)
        (check (.ref fp 'non-authoritative?) => #t)
        (check (.ref rep 'non-authoritative?) => #t)
        (check (verify-crl-snapshot-chain? crl-chain1) => #t)
        (check (freshness-verified-certificate-report? rep) => #t)
        (check (.ref rep 'status) => 'valid-fresh-unrevoked)
        (check (.ref rep 'violations) => '())
        (check (.ref rep 'head-snapshot-id) => "snap-1")
        (check (.ref rep 'head-crl-seq-index) => 1)
        (check (.ref rep 'head-published-at) => 240)
        (check (.ref rep 'crl-age) => 15)
        (check (.ref rep 'crl-chain-valid?) => #t)
        (check (.ref rep 'issuer-quorum-reached?) => #t)
        (check (.ref rep 'distinct-valid-issuer-count) => 2)
        (check (.ref rep 'crl-report-status) => 'valid-unrevoked)
        (check (hash-ref tbl "status") => "valid-fresh-unrevoked")
        (check (hash-ref tbl "action_authorized") => #f)
        (check (hash-ref tbl "wal_mutated") => #f)))

    (test-case "adversarial: stale replay, future snapshot, rollback seq, low-trust issuers, and authority escalation all fail closed"
      (let* ((chain-data (%mk-valid-chain))
             (seal-chain (car chain-data))
             (entry (cadr chain-data))
             (a1 (%mk-att "att-1" "aud-alpha" entry 150))
             (a2 (%mk-att "att-2" "aud-beta" entry 160))
             (cert1 (export-audit-quorum-certificate
                     "cert-ws1" "ws-alpha" (.ref entry 'seal-digest)
                     "utc-prod" 2 seal-chain (list a1 a2) 200))
             (k1 (make-auditor-key-epoch-entry "aud-alpha" 1 'active 100 400))
             (k2 (make-auditor-key-epoch-entry "aud-beta" 1 'active 100 400))
             (pol0 (make-audit-revocation-policy-bundle
                    "crl-pol-0" "utc-prod" 220 (list k1 k2) '()))
             (pol1 (make-audit-revocation-policy-bundle
                    "crl-pol-1" "utc-prod" 250 (list k1 k2) '()))
             (crl-chain (append-crl-snapshot-entry
                         (append-crl-snapshot-entry '() "snap-0" 210 pol0)
                         "snap-1" 240 pol1))
             (head (crl-chain-head crl-chain))
             (ia1 (make-crl-issuer-attestation
                   "iss-att-1" "crl-issuer-alpha" 'signed-attestation
                   (.ref head 'snapshot-digest) "utc-prod" 242))
             (ia2 (make-crl-issuer-attestation
                   "iss-att-2" "crl-issuer-beta" 'signed-attestation
                   (.ref head 'snapshot-digest) "utc-prod" 243))
             (ia-low1 (make-crl-issuer-attestation
                       "iss-low-1" "llm-agent" 'model-proposal
                       (.ref head 'snapshot-digest) "utc-prod" 242))
             (ia-low2 (make-crl-issuer-attestation
                       "iss-low-2" "ops-draft" 'operator-draft
                       (.ref head 'snapshot-digest) "utc-prod" 243))
             ;; 1. Stale CRL replay (age = 271 - 240 = 31 > 30)
             (rep-stale (verify-audit-certificate-with-crl-chain
                         (make-crl-freshness-policy "utc-prod" 271 30 1 2)
                         crl-chain (list ia1 ia2) cert1))
             ;; 2. Future CRL snapshot (published_at 240 > verifier_now 239)
             (rep-future (verify-audit-certificate-with-crl-chain
                          (make-crl-freshness-policy "utc-prod" 239 30 1 2)
                          crl-chain (list ia1 ia2) cert1))
             ;; 3. Rollback seq floor (min_crl_seq_index 2 > head seq 1)
             (rep-rollback (verify-audit-certificate-with-crl-chain
                            (make-crl-freshness-policy "utc-prod" 255 30 2 2)
                            crl-chain (list ia1 ia2) cert1))
             ;; 4. Low-trust issuer spoofing
             (rep-low-iss (verify-audit-certificate-with-crl-chain
                           (make-crl-freshness-policy "utc-prod" 255 30 1 2)
                           crl-chain (list ia-low1 ia-low2) cert1))
             ;; 5. Authority escalation on freshness policy
             (rep-esc (verify-audit-certificate-with-crl-chain
                       (make-crl-freshness-policy "utc-prod" 255 30 1 2
                                                  action-authorized?: #t)
                       crl-chain (list ia1 ia2) cert1)))
        (check (.ref rep-stale 'status) => 'rejected-by-crl-chain-or-freshness)
        (check (if (memq 'crl-snapshot-stale (.ref rep-stale 'violations)) #t #f) => #t)
        (check (.ref rep-future 'status) => 'rejected-by-crl-chain-or-freshness)
        (check (if (memq 'crl-snapshot-from-future (.ref rep-future 'violations)) #t #f) => #t)
        (check (.ref rep-rollback 'status) => 'rejected-by-crl-chain-or-freshness)
        (check (if (memq 'crl-sequence-rollback-detected (.ref rep-rollback 'violations)) #t #f) => #t)
        (check (.ref rep-low-iss 'status) => 'rejected-by-crl-chain-or-freshness)
        (check (if (memq 'crl-issuer-quorum-below-threshold (.ref rep-low-iss 'violations)) #t #f) => #t)
        (check (.ref rep-esc 'status) => 'rejected-by-crl-chain-or-freshness)
        (check (if (memq 'crl-freshness-policy-authority-escalation (.ref rep-esc 'violations)) #t #f) => #t)))

    (test-case "adversarial: silent un-revocation, silent un-compromise, and forged snapshot digest break CRL chain"
      (let* ((chain-data (%mk-valid-chain))
             (seal-chain (car chain-data))
             (entry (cadr chain-data))
             (a1 (%mk-att "att-1" "aud-alpha" entry 150))
             (a2 (%mk-att "att-2" "aud-beta" entry 160))
             (cert1 (export-audit-quorum-certificate
                     "cert-ws1" "ws-alpha" (.ref entry 'seal-digest)
                     "utc-prod" 2 seal-chain (list a1 a2) 200))
             (k1 (make-auditor-key-epoch-entry "aud-alpha" 1 'active 100 400))
             (k1-comp (make-auditor-key-epoch-entry "aud-alpha" 1 'compromised-revoked 100 400))
             (k2 (make-auditor-key-epoch-entry "aud-beta" 1 'active 100 400))
             (signed-rev (make-certificate-revocation-entry
                          "rev-signed-1" 'signed-attestation
                          "cert-ws1" (.ref cert1 'claimed-certificate-digest) 205))
             (pol-rev (make-audit-revocation-policy-bundle
                       "crl-pol-rev" "utc-prod" 220 (list k1 k2) (list signed-rev)))
             (pol-comp (make-audit-revocation-policy-bundle
                        "crl-pol-comp" "utc-prod" 220 (list k1-comp k2) '()))
             (pol-clean (make-audit-revocation-policy-bundle
                         "crl-pol-clean" "utc-prod" 250 (list k1 k2) '()))
             ;; Silent un-revocation: snap-0 revokes cert1, snap-1 erases revocation
             (chain-unrev (append-crl-snapshot-entry
                           (append-crl-snapshot-entry '() "snap-0" 210 pol-rev)
                           "snap-1" 240 pol-clean))
             ;; Silent un-compromise: snap-0 compromises aud-alpha, snap-1 rehabilitates aud-alpha
             (chain-uncomp (append-crl-snapshot-entry
                            (append-crl-snapshot-entry '() "snap-0" 210 pol-comp)
                            "snap-1" 240 pol-clean))
             ;; Forged snapshot digest
             (forged-g (make-crl-snapshot-entry
                        "snap-forged" 0 #f 210 pol-clean
                        snapshot-digest: "forged-digest-deadbeef"))
             (fp (make-crl-freshness-policy "utc-prod" 255 30 0 1))
             (head-unrev (crl-chain-head chain-unrev))
             (ia-unrev (make-crl-issuer-attestation
                        "iss-1" "crl-issuer-alpha" 'signed-attestation
                        (.ref head-unrev 'snapshot-digest) "utc-prod" 242))
             (rep-unrev (verify-audit-certificate-with-crl-chain
                         fp chain-unrev (list ia-unrev) cert1))
             (head-uncomp (crl-chain-head chain-uncomp))
             (ia-uncomp (make-crl-issuer-attestation
                         "iss-2" "crl-issuer-alpha" 'signed-attestation
                         (.ref head-uncomp 'snapshot-digest) "utc-prod" 242))
             (rep-uncomp (verify-audit-certificate-with-crl-chain
                          fp chain-uncomp (list ia-uncomp) cert1))
             (rep-forged (verify-audit-certificate-with-crl-chain
                          fp (list forged-g)
                          (list (make-crl-issuer-attestation
                                 "iss-3" "crl-issuer-alpha" 'signed-attestation
                                 "forged-digest-deadbeef" "utc-prod" 212))
                          cert1)))
        (check (revocation-set-monotone? pol-rev pol-clean) => #f)
        (check (compromised-auditors-monotone? pol-comp pol-clean) => #f)
        (check (verify-crl-snapshot-chain? chain-unrev) => #f)
        (check (verify-crl-snapshot-chain? chain-uncomp) => #f)
        (check (verify-crl-snapshot-chain? (list forged-g)) => #f)
        (check (.ref rep-unrev 'status) => 'rejected-by-crl-chain-or-freshness)
        (check (if (memq 'invalid-crl-snapshot-chain (.ref rep-unrev 'violations)) #t #f) => #t)
        (check (.ref rep-uncomp 'status) => 'rejected-by-crl-chain-or-freshness)
        (check (if (memq 'invalid-crl-snapshot-chain (.ref rep-uncomp 'violations)) #t #f) => #t)
        (check (.ref rep-forged 'status) => 'rejected-by-crl-chain-or-freshness)
        (check (if (memq 'invalid-crl-snapshot-chain (.ref rep-forged 'violations)) #t #f) => #t)))

    (test-case "federated: 2-workspace portfolio succeeds on fresh monotonic chain and fails when snapshot 1 revokes cert1"
      (let* ((chain-data (%mk-valid-chain))
             (seal-chain (car chain-data))
             (entry (cadr chain-data))
             (a1 (%mk-att "att-1" "aud-alpha" entry 150))
             (a2 (%mk-att "att-2" "aud-beta" entry 160))
             (cert1 (export-audit-quorum-certificate
                     "cert-ws1" "ws-alpha" (.ref entry 'seal-digest)
                     "utc-prod" 2 seal-chain (list a1 a2) 200))
             (cert2 (export-audit-quorum-certificate
                     "cert-ws2" "ws-beta" (.ref entry 'seal-digest)
                     "utc-prod" 2 seal-chain (list a1 a2) 200))
             (k1 (make-auditor-key-epoch-entry "aud-alpha" 1 'active 100 400))
             (k2 (make-auditor-key-epoch-entry "aud-beta" 1 'rotated-out 100 180))
             (pol0 (make-audit-revocation-policy-bundle
                    "crl-pol-0" "utc-prod" 220 (list k1 k2) '()))
             (pol1-clean (make-audit-revocation-policy-bundle
                          "crl-pol-1" "utc-prod" 250 (list k1 k2) '()))
             (rev1 (make-certificate-revocation-entry
                    "rev-ws1" 'signed-attestation
                    "cert-ws1" (.ref cert1 'claimed-certificate-digest) 235))
             (pol1-rev (make-audit-revocation-policy-bundle
                        "crl-pol-1-rev" "utc-prod" 250 (list k1 k2) (list rev1)))
             (chain-clean (append-crl-snapshot-entry
                           (append-crl-snapshot-entry '() "snap-0" 210 pol0)
                           "snap-1" 240 pol1-clean))
             (chain-rev (append-crl-snapshot-entry
                         (append-crl-snapshot-entry '() "snap-0" 210 pol0)
                         "snap-1-rev" 240 pol1-rev))
             (head-c (crl-chain-head chain-clean))
             (head-r (crl-chain-head chain-rev))
             (fp (make-crl-freshness-policy "utc-prod" 255 30 1 2))
             (port-ok (evaluate-federated-portfolio-with-crl-chain
                       fp chain-clean
                       (list (make-crl-issuer-attestation
                              "ia-1" "crl-issuer-alpha" 'signed-attestation
                              (.ref head-c 'snapshot-digest) "utc-prod" 242)
                             (make-crl-issuer-attestation
                              "ia-2" "crl-issuer-beta" 'signed-attestation
                              (.ref head-c 'snapshot-digest) "utc-prod" 243))
                       (list cert1 cert2)))
             (port-rev (evaluate-federated-portfolio-with-crl-chain
                        fp chain-rev
                        (list (make-crl-issuer-attestation
                               "ia-r1" "crl-issuer-alpha" 'signed-attestation
                               (.ref head-r 'snapshot-digest) "utc-prod" 242)
                              (make-crl-issuer-attestation
                               "ia-r2" "crl-issuer-beta" 'signed-attestation
                               (.ref head-r 'snapshot-digest) "utc-prod" 243))
                        (list cert1 cert2))))
        (check (.ref port-ok 'non-authoritative?) => #t)
        (check (.ref port-ok 'status) => 'all-certificates-fresh-valid-unrevoked)
        (check (.ref port-ok 'violations) => '())
        (check (.ref port-ok 'verified-unrevoked-count) => 2)
        (check (.ref port-ok 'revoked-or-invalid-count) => 0)
        (check (.ref port-rev 'status) => 'portfolio-rejected-by-crl-chain-or-freshness)
        (check (verify-crl-snapshot-chain? chain-rev) => #t)
        (check (if (memq 'federated-portfolio-crl-verification-failed (.ref port-rev 'violations)) #t #f) => #t)
        (check (.ref port-rev 'verified-unrevoked-count) => 1)
        (check (.ref port-rev 'revoked-or-invalid-count) => 1)))))
