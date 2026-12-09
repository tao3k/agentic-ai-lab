;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Pure POO Unit & Adversarial Suite for Cross-Workspace Audit Certificate
;;; Revocation List (CRL), Auditor Key-Rotation Epoch Fence & Zero-WAL Offline
;;; Revocation-Aware Certificate / Federated Portfolio Verification
;;; (`t/library/evidence-assessment/hypothesis-audit-crl-test.ss`,
;;;  Lean 4 Slice 90).

(import :std/test
        (only-in :clan/poo/object .call .o .ref)
        :tao3k/agentic-ai-lab/modules/evidence-assessment/hypothesis-governance-base
        :tao3k/agentic-ai-lab/modules/evidence-assessment/hypothesis-audit-verifier
        :tao3k/agentic-ai-lab/modules/evidence-assessment/hypothesis-audit-seal-quorum
        :tao3k/agentic-ai-lab/modules/evidence-assessment/hypothesis-audit-certificate
        :tao3k/agentic-ai-lab/modules/evidence-assessment/hypothesis-audit-crl)

(export hypothesis-audit-crl-test)

(def (%mk-surface archive-digest envelope-digest)
  (make-claimed-audit-archive-surface
   archive-digest
   envelope-digest
   verdict-status: 'handoff-ready
   ticket-digest: "tkt-crl-001"
   approval-time: 10
   expires-at: 500
   audit-time: 90
   lifecycle-state: 'awaiting-redemption
   redemption-status: 'rejected
   redemption-count: 0
   revocation-count: 0
   verification-status: 'awaiting-redemption
   competing-hypothesis-count: 2
   zone1-prefix-digest: "zone1-crl-001"))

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
                          (list 'mock-ver (.ref surface 'archive-digest)))))))

(def (%mk-valid-chain)
  (let* ((s0 (%mk-surface "arch-crl-001" "env-crl-001"))
         (r0 (%mk-verified-report s0))
         (res0 (append-audit-archive-seal '() "seal-crl-0" "" r0 s0 100)))
    (list (.ref res0 'ledger)
          (car (.ref res0 'ledger))
          s0)))

(def (%mk-att att-id aud-id entry signed-at)
  (let ((s (.ref entry 'surface)))
    (make-independent-auditor-attestation
     att-id
     aud-id
     (.ref entry 'seal-digest)
     (.ref s 'archive-digest)
     (.ref s 'envelope-digest)
     "utc-prod"
     signed-at
     auditor-role: 'signed-attestation)))

(def hypothesis-audit-crl-test
  (test-suite "hypothesis-audit-crl"
    (test-case "completeness: active + rotated-out in-window keys + ignored low-trust spoof verify valid-unrevoked"
      (let* ((chain-data (%mk-valid-chain))
             (chain (car chain-data))
             (entry (cadr chain-data))
             (a1 (%mk-att "att-1" "aud-alpha" entry 150))
             (a2 (%mk-att "att-2" "aud-beta" entry 160))
             (cert1 (export-audit-quorum-certificate
                     "cert-ws1" "ws-alpha" (.ref entry 'seal-digest)
                     "utc-prod" 2 chain (list a1 a2) 200))
             (k1 (make-auditor-key-epoch-entry "aud-alpha" 1 'active 100 300))
             (k2 (make-auditor-key-epoch-entry "aud-beta" 1 'rotated-out 100 180))
             (spoof-rev (make-certificate-revocation-entry
                         "rev-spoof" 'model-proposal
                         "cert-ws1" (.ref cert1 'claimed-certificate-digest) 210))
             (policy (make-audit-revocation-policy-bundle
                      "crl-pol-1" "utc-prod" 220 (list k1 k2) (list spoof-rev)))
             (rep (verify-audit-certificate-against-crl policy cert1))
             (tbl (object->json-table rep)))
        ;; POO incremental inheritance checks
        (check (.ref k1 'non-authoritative?) => #t)
        (check (.ref policy 'non-authoritative?) => #t)
        (check (.ref rep 'non-authoritative?) => #t)
        (check (revocation-aware-certificate-report? rep) => #t)
        (check (.ref rep 'status) => 'valid-unrevoked)
        (check (.ref rep 'violations) => '())
        (check (.ref rep 'base-status) => 'certificate-valid)
        (check (.ref rep 'explicitly-revoked?) => #f)
        (check (.ref rep 'matched-revocation-ids) => '())
        (check (.ref rep 'ignored-untrusted-revocation-count) => 1)
        (check (.ref rep 'compromised-auditor-ids) => '())
        (check (.ref rep 'excluded-by-crl-attestation-count) => 0)
        (check (.ref rep 'post-crl-quorum-status) => 'quorum-reached)
        (check (.ref rep 'post-crl-distinct-valid-auditor-count) => 2)
        (check (hash-ref tbl "status") => "valid-unrevoked")
        (check (hash-ref tbl "action_authorized") => #f)
        (check (hash-ref tbl "wal_mutated") => #f)))

    (test-case "adversarial: signed revocation rejects cert; compromised key breaks 2-of-2 but 2-of-3 survives; expired epoch fails closed"
      (let* ((chain-data (%mk-valid-chain))
             (chain (car chain-data))
             (entry (cadr chain-data))
             (a1 (%mk-att "att-1" "aud-alpha" entry 150))
             (a2 (%mk-att "att-2" "aud-beta" entry 160))
             (a3 (%mk-att "att-3" "aud-gamma" entry 165))
             (cert-2of2 (export-audit-quorum-certificate
                         "cert-2of2" "ws-alpha" (.ref entry 'seal-digest)
                         "utc-prod" 2 chain (list a1 a2) 200))
             (cert-2of3 (export-audit-quorum-certificate
                         "cert-2of3" "ws-resilient" (.ref entry 'seal-digest)
                         "utc-prod" 2 chain (list a1 a2 a3) 200))
             (k1 (make-auditor-key-epoch-entry "aud-alpha" 1 'active 100 300))
             (k2 (make-auditor-key-epoch-entry "aud-beta" 1 'active 100 300))
             (k3 (make-auditor-key-epoch-entry "aud-gamma" 1 'active 100 300))
             ;; 1. Signed explicit revocation
             (signed-rev (make-certificate-revocation-entry
                          "rev-signed-1" 'signed-attestation
                          "cert-2of2" (.ref cert-2of2 'claimed-certificate-digest) 210))
             (pol-revoked (make-audit-revocation-policy-bundle
                           "crl-rev" "utc-prod" 220 (list k1 k2) (list signed-rev)))
             (rep-revoked (verify-audit-certificate-against-crl pol-revoked cert-2of2))
             ;; 2. Compromised aud-alpha key
             (k1-comp (make-auditor-key-epoch-entry
                       "aud-alpha" 1 'compromised-revoked 100 300))
             (pol-comp (make-audit-revocation-policy-bundle
                        "crl-comp" "utc-prod" 220 (list k1-comp k2 k3) '()))
             (rep-comp-2of2 (verify-audit-certificate-against-crl pol-comp cert-2of2))
             (rep-comp-2of3 (verify-audit-certificate-against-crl pol-comp cert-2of3))
             ;; 3. Expired rotated-out epoch window (validUntil=155 < signedAt=160)
             (k2-expired (make-auditor-key-epoch-entry
                          "aud-beta" 1 'rotated-out 100 155))
             (pol-expired (make-audit-revocation-policy-bundle
                           "crl-exp" "utc-prod" 220 (list k1 k2-expired) '()))
             (rep-expired (verify-audit-certificate-against-crl pol-expired cert-2of2))
             ;; 4. Clock-domain mismatch & policy authority escalation
             (pol-clock (make-audit-revocation-policy-bundle
                         "crl-clock" "utc-staging" 220 (list k1 k2) '()))
             (rep-clock (verify-audit-certificate-against-crl pol-clock cert-2of2))
             (pol-esc (make-audit-revocation-policy-bundle
                       "crl-esc" "utc-prod" 220 (list k1 k2) '()
                       action-authorized?: #t))
             (rep-esc (verify-audit-certificate-against-crl pol-esc cert-2of2)))
        (check (.ref rep-revoked 'status) => 'revoked-or-invalid)
        (check (.ref rep-revoked 'explicitly-revoked?) => #t)
        (check (.ref rep-revoked 'matched-revocation-ids) => '("rev-signed-1"))
        (check (if (memq 'certificate-explicitly-revoked (.ref rep-revoked 'violations)) #t #f)
               => #t)
        ;; 2-of-2 compromised -> fails closed
        (check (.ref rep-comp-2of2 'status) => 'revoked-or-invalid)
        (check (.ref rep-comp-2of2 'compromised-auditor-ids) => '("aud-alpha"))
        (check (.ref rep-comp-2of2 'excluded-by-crl-attestation-count) => 1)
        (check (.ref rep-comp-2of2 'post-crl-distinct-valid-auditor-count) => 1)
        (check (if (memq 'effective-quorum-below-threshold-after-crl
                         (.ref rep-comp-2of2 'violations))
                 #t #f)
               => #t)
        ;; 2-of-3 compromised -> graceful threshold resilience (2 remaining valid!)
        (check (.ref rep-comp-2of3 'status) => 'valid-unrevoked)
        (check (.ref rep-comp-2of3 'compromised-auditor-ids) => '("aud-alpha"))
        (check (.ref rep-comp-2of3 'excluded-by-crl-attestation-count) => 1)
        (check (.ref rep-comp-2of3 'post-crl-distinct-valid-auditor-count) => 2)
        ;; Expired rotated-out key excludes a2 -> 1 < 2 fails closed
        (check (.ref rep-expired 'status) => 'revoked-or-invalid)
        (check (.ref rep-expired 'excluded-by-crl-attestation-count) => 1)
        (check (if (memq 'effective-quorum-below-threshold-after-crl
                         (.ref rep-expired 'violations))
                 #t #f)
               => #t)
        ;; Clock mismatch & authority escalation fail closed with zero authority
        (check (.ref rep-clock 'status) => 'revoked-or-invalid)
        (check (if (memq 'revocation-policy-clock-mismatch (.ref rep-clock 'violations)) #t #f)
               => #t)
        (check (.ref rep-esc 'status) => 'revoked-or-invalid)
        (check (if (memq 'policy-authority-escalation-detected (.ref rep-esc 'violations)) #t #f)
               => #t)
        (check (.ref rep-esc 'non-authoritative?) => #t)))

    (test-case "federated CRL portfolio: 2-workspace passes clean; revoking 1 workspace rejects entire portfolio"
      (let* ((chain-data (%mk-valid-chain))
             (chain (car chain-data))
             (entry (cadr chain-data))
             (a1 (%mk-att "att-1" "aud-alpha" entry 150))
             (a2 (%mk-att "att-2" "aud-beta" entry 160))
             (cert1 (export-audit-quorum-certificate
                     "cert-ws1" "ws-alpha" (.ref entry 'seal-digest)
                     "utc-prod" 2 chain (list a1 a2) 200))
             (cert2 (export-audit-quorum-certificate
                     "cert-ws2" "ws-beta" (.ref entry 'seal-digest)
                     "utc-prod" 2 chain (list a1 a2) 200))
             (k1 (make-auditor-key-epoch-entry "aud-alpha" 1 'active 100 300))
             (k2 (make-auditor-key-epoch-entry "aud-beta" 1 'rotated-out 100 180))
             (pol-clean (make-audit-revocation-policy-bundle
                         "crl-fed-clean" "utc-prod" 220 (list k1 k2) '()))
             (signed-rev (make-certificate-revocation-entry
                          "rev-ws1" 'signed-attestation
                          "cert-ws1" (.ref cert1 'claimed-certificate-digest) 215))
             (pol-rev1 (make-audit-revocation-policy-bundle
                        "crl-fed-rev1" "utc-prod" 220 (list k1 k2) (list signed-rev)))
             (port-ok (evaluate-federated-portfolio-against-crl
                       "utc-prod" pol-clean (list cert1 cert2)))
             (port-bad (evaluate-federated-portfolio-against-crl
                        "utc-prod" pol-rev1 (list cert1 cert2))))
        (check (revocation-aware-federated-portfolio-report? port-ok) => #t)
        (check (.ref port-ok 'non-authoritative?) => #t)
        (check (.ref port-ok 'status) => 'all-certificates-valid-unrevoked)
        (check (.ref port-ok 'violations) => '())
        (check (.ref port-ok 'verified-unrevoked-count) => 2)
        (check (.ref port-ok 'revoked-or-invalid-count) => 0)
        (check (.ref port-ok 'verified-workspace-ids) => '("ws-alpha" "ws-beta"))
        (check (.ref port-bad 'status) => 'portfolio-rejected-by-crl)
        (check (.ref port-bad 'verified-unrevoked-count) => 1)
        (check (.ref port-bad 'revoked-or-invalid-count) => 1)
        (check (.ref port-bad 'failed-workspace-ids) => '("ws-alpha"))
        (check (if (memq 'certificate-revoked-or-crl-invalid (.ref port-bad 'violations)) #t #f)
               => #t)
        (check (.ref port-bad 'non-authoritative?) => #t)))))
