;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Unit tests for Pure POO Chained Checkpoint Relay & CRL-Issuer Key-Rotation
;;; Epoch Fence (`modules/evidence-assessment/hypothesis-audit-crl-relay.ss`,
;;; Lean 4 Slice 93 / Stage 34).

(import :std/test
        (only-in :clan/poo/object .call .o .ref)
        :tao3k/agentic-ai-lab/modules/evidence-assessment/interface)

(export hypothesis-audit-crl-relay-test)

(def (%mk-surface archive-digest envelope-digest)
  (make-claimed-audit-archive-surface
   archive-digest envelope-digest
   verdict-status: 'handoff-ready
   ticket-digest: "tkt-crl-relay-001"
   approval-time: 10 expires-at: 500 audit-time: 90
   lifecycle-state: 'awaiting-redemption
   redemption-status: 'rejected
   redemption-count: 0 revocation-count: 0
   verification-status: 'awaiting-redemption
   competing-hypothesis-count: 2
   zone1-prefix-digest: "zone1-crl-relay-001"))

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
                          (list 'mock-ver-relay (.ref surface 'archive-digest)))))))

(def (%mk-cert cert-id ws-id arch-dig env-dig domain)
  (let* ((surf (%mk-surface arch-dig env-dig))
         (rep (%mk-verified-report surf))
         (res (append-audit-archive-seal '() (string-append "seal-" cert-id) "" rep surf 100))
         (ledger (.ref res 'ledger))
         (entry (car ledger))
         (a1 (make-independent-auditor-attestation
              (string-append "att-1-" cert-id) "aud-a"
              (.ref entry 'seal-digest) arch-dig env-dig domain 150
              auditor-role: 'signed-attestation))
         (a2 (make-independent-auditor-attestation
              (string-append "att-2-" cert-id) "aud-b"
              (.ref entry 'seal-digest) arch-dig env-dig domain 160
              auditor-role: 'signed-attestation)))
    (export-audit-quorum-certificate
     cert-id ws-id (.ref entry 'seal-digest) domain 2 ledger (list a1 a2) 180)))

(def (%mk-snapshot-chain n pol)
  (let loop ((i 0) (chain '()))
    (if (= i n)
      chain
      (let* ((pub (+ 300 (* i 100)))
             (next (append-crl-snapshot-entry
                    chain (string-append "snap-" (number->string i)) pub pol)))
        (loop (+ i 1) next)))))

(def (%mk-iss-att att-id iss-id digest domain signed-at)
  (make-crl-issuer-attestation att-id iss-id 'signed-attestation digest domain signed-at))

(def hypothesis-audit-crl-relay-test
  (test-suite "Chained Checkpoint Relay & CRL-Issuer Key-Rotation Epoch Fence (Slice 93)"
    (test-case "multi-epoch key rotation succeeds for single cert and 2-workspace federated portfolio"
      (let* ((domain "utc-monotonic-relay")
             (cert1 (%mk-cert "cert-ws-1" "ws-alpha" "arch-dig-1" "env-dig-1" domain))
             (cert2 (%mk-cert "cert-ws-2" "ws-beta" "arch-dig-2" "env-dig-2" domain))
             (k-aud1 (make-auditor-key-epoch-entry "aud-a" 1 'active 100 400))
             (k-aud2 (make-auditor-key-epoch-entry "aud-b" 1 'rotated-out 100 400))
             (clean-pol (make-audit-revocation-policy-bundle
                         "pol-clean" domain 1000 (list k-aud1 k-aud2) '()))
             (chain (%mk-snapshot-chain 5 clean-pol))
             (s0 (list-ref chain 0))
             (s2 (list-ref chain 2))
             (s3 (list-ref chain 3))
             (s4 (list-ref chain 4))
             ;; Three compaction epochs: cp0 (seq 0) -> cp1 (seq 2) -> cp2 (seq 3), suffix [s4]
             (cp0 (create-crl-checkpoint-anchor "cp-0" s0))
             (cp1 (create-crl-checkpoint-anchor "cp-1" s2))
             (cp2 (create-crl-checkpoint-anchor "cp-2" s3))
             ;; Epoch 1 issuers (rotated-out): iss-1, iss-2 valid [250, 450]
             ;; Epoch 2 issuers (rotated-out): iss-3, iss-4 valid [450, 620]
             ;; Epoch 3 issuers (active):      iss-5, iss-6 valid [600, 900]
             (ep-keys
              (list (make-crl-issuer-key-epoch-entry "iss-1" 'rotated-out
                      key-epoch: 1 valid-from: 250 valid-until: 450)
                    (make-crl-issuer-key-epoch-entry "iss-2" 'rotated-out
                      key-epoch: 1 valid-from: 250 valid-until: 450)
                    (make-crl-issuer-key-epoch-entry "iss-3" 'rotated-out
                      key-epoch: 2 valid-from: 450 valid-until: 620)
                    (make-crl-issuer-key-epoch-entry "iss-4" 'rotated-out
                      key-epoch: 2 valid-from: 450 valid-until: 620)
                    (make-crl-issuer-key-epoch-entry "iss-5" 'active
                      key-epoch: 3 valid-from: 600 valid-until: 900)
                    (make-crl-issuer-key-epoch-entry "iss-6" 'active
                      key-epoch: 3 valid-from: 600 valid-until: 900)))
             (anchor-atts
              (list (%mk-iss-att "a-att-1" "iss-1" (.ref cp0 'checkpoint-digest) domain 310)
                    (%mk-iss-att "a-att-2" "iss-2" (.ref cp0 'checkpoint-digest) domain 315)))
             (rd1 (compute-crl-relay-link-digest
                   (.ref cp0 'checkpoint-digest) (.ref cp1 'checkpoint-digest) 2))
             (link1 (create-crl-checkpoint-relay-link
                     "relay-0-to-1" cp0 cp1
                     (list (%mk-iss-att "r1-att-1" "iss-3" rd1 domain 510)
                           (%mk-iss-att "r1-att-2" "iss-4" rd1 domain 515))))
             (rd2 (compute-crl-relay-link-digest
                   (.ref cp1 'checkpoint-digest) (.ref cp2 'checkpoint-digest) 3))
             (link2 (create-crl-checkpoint-relay-link
                     "relay-1-to-2" cp1 cp2
                     (list (%mk-iss-att "r2-att-1" "iss-5" rd2 domain 610)
                           (%mk-iss-att "r2-att-2" "iss-6" rd2 domain 615))))
             (head-atts
              (list (%mk-iss-att "h-att-1" "iss-5" (.ref s4 'snapshot-digest) domain 710)
                    (%mk-iss-att "h-att-2" "iss-6" (.ref s4 'snapshot-digest) domain 715)))
             (fp (make-crl-freshness-policy domain 740 100 4 2))
             (cp-pol (make-crl-compaction-policy fp 2 1))
             (rp (make-crl-relay-policy cp-pol 2 2))
             (rep (verify-audit-certificate-with-checkpoint-relay
                   rp ep-keys cp0 anchor-atts (list link1 link2) (list s4) head-atts cert1))
             (fed (evaluate-federated-portfolio-with-checkpoint-relay
                   rp ep-keys cp0 anchor-atts (list link1 link2) (list s4) head-atts
                   (list cert1 cert2))))
        (check-equal? (verify-checkpoint-relay-links? domain ep-keys 2 cp0 (list link1 link2)) #t)
        (check-equal? (.ref rep 'status) 'valid-relay-fresh-unrevoked)
        (check-equal? (.ref rep 'violations) '())
        (check-equal? (.ref rep 'trust-anchor-checkpoint-id) "cp-0")
        (check-equal? (.ref rep 'final-checkpoint-id) "cp-2")
        (check-equal? (.ref rep 'relay-hop-count) 2)
        (check-equal? (.ref rep 'suffix-window-length) 1)
        (check-equal? (.ref rep 'head-seq-index) 4)
        (check-equal? (.ref rep 'non-authoritative?) #t)
        (check-equal? (.ref rep 'wal-mutated?) #f)
        (check-equal? (.ref fed 'status) 'all-certificates-relay-fresh-valid-unrevoked)
        (check-equal? (.ref fed 'verified-unrevoked-count) 2)
        (check-equal? (.ref fed 'revoked-or-invalid-count) 0)
        (check-equal? (.ref fed 'non-authoritative?) #t)
        (check-equal? (hash-ref (.call rep ->json-table) "status")
                      "valid-relay-fresh-unrevoked")))

    (test-case "adversarial key compromise, out-of-window signature, hop overflow, and silent un-revocation all fail closed"
      (let* ((domain "utc-monotonic-relay")
             (cert1 (%mk-cert "cert-ws-1" "ws-alpha" "arch-dig-1" "env-dig-1" domain))
             (k-aud1 (make-auditor-key-epoch-entry "aud-a" 1 'active 100 400))
             (k-aud2 (make-auditor-key-epoch-entry "aud-b" 1 'active 100 400))
             (signed-rev (make-certificate-revocation-entry
                          "rev-1"
                          'signed-attestation
                          (.ref cert1 'certificate-id)
                          (.ref cert1 'claimed-certificate-digest)
                          350))
             (clean-pol (make-audit-revocation-policy-bundle
                         "pol-clean" domain 1000 (list k-aud1 k-aud2) '()))
             (rev-pol (make-audit-revocation-policy-bundle
                       "pol-rev" domain 1000 (list k-aud1 k-aud2) (list signed-rev)))
             (chain (%mk-snapshot-chain 3 clean-pol))
             (s0 (list-ref chain 0))
             (s1 (list-ref chain 1))
             (s2 (list-ref chain 2))
             (s0-rev (make-crl-snapshot-entry "snap-0-rev" 0 #f 300 rev-pol))
             (cp0 (create-crl-checkpoint-anchor "cp-0" s0))
             (cp1 (create-crl-checkpoint-anchor "cp-1" s1))
             (cp0-rev (create-crl-checkpoint-anchor "cp-0-rev" s0-rev))
             (keys-ok
              (list (make-crl-issuer-key-epoch-entry "iss-1" 'rotated-out
                      key-epoch: 1 valid-from: 250 valid-until: 350)
                    (make-crl-issuer-key-epoch-entry "iss-2" 'rotated-out
                      key-epoch: 1 valid-from: 250 valid-until: 350)
                    (make-crl-issuer-key-epoch-entry "iss-3" 'active
                      key-epoch: 2 valid-from: 350 valid-until: 600)
                    (make-crl-issuer-key-epoch-entry "iss-4" 'active
                      key-epoch: 2 valid-from: 350 valid-until: 600)))
             (keys-comp
              (list (make-crl-issuer-key-epoch-entry "iss-1" 'rotated-out
                      key-epoch: 1 valid-from: 250 valid-until: 350)
                    (make-crl-issuer-key-epoch-entry "iss-2" 'rotated-out
                      key-epoch: 1 valid-from: 250 valid-until: 350)
                    (make-crl-issuer-key-epoch-entry "iss-3" 'compromised-revoked
                      key-epoch: 2 valid-from: 350 valid-until: 600)
                    (make-crl-issuer-key-epoch-entry "iss-4" 'active
                      key-epoch: 2 valid-from: 350 valid-until: 600)))
             (anchor-atts
              (list (%mk-iss-att "a1" "iss-1" (.ref cp0 'checkpoint-digest) domain 310)
                    (%mk-iss-att "a2" "iss-2" (.ref cp0 'checkpoint-digest) domain 315)))
             (rd1 (compute-crl-relay-link-digest
                   (.ref cp0 'checkpoint-digest) (.ref cp1 'checkpoint-digest) 1))
             (link1 (create-crl-checkpoint-relay-link
                     "relay-1" cp0 cp1
                     (list (%mk-iss-att "r1" "iss-3" rd1 domain 410)
                           (%mk-iss-att "r2" "iss-4" rd1 domain 415))))
             (link-out-of-win
              (create-crl-checkpoint-relay-link
               "relay-out" cp0 cp1
               (list (%mk-iss-att "r1-late" "iss-3" rd1 domain 700)
                     (%mk-iss-att "r2" "iss-4" rd1 domain 415))))
             (rd-unrev (compute-crl-relay-link-digest
                        (.ref cp0-rev 'checkpoint-digest) (.ref cp1 'checkpoint-digest) 1))
             (link-unrev
              (create-crl-checkpoint-relay-link
               "relay-unrev" cp0-rev cp1
               (list (%mk-iss-att "r1u" "iss-3" rd-unrev domain 410)
                     (%mk-iss-att "r2u" "iss-4" rd-unrev domain 415))))
             (head-atts
              (list (%mk-iss-att "h1" "iss-3" (.ref s2 'snapshot-digest) domain 510)
                    (%mk-iss-att "h2" "iss-4" (.ref s2 'snapshot-digest) domain 515)))
             (fp (make-crl-freshness-policy domain 540 100 2 2))
             (cp-pol (make-crl-compaction-policy fp 2 1))
             (rp (make-crl-relay-policy cp-pol 2 1))
             (rp-tight (make-crl-relay-policy cp-pol 2 0))
             (rep-comp (verify-audit-certificate-with-checkpoint-relay
                        rp keys-comp cp0 anchor-atts (list link1) (list s2) head-atts cert1))
             (rep-out (verify-audit-certificate-with-checkpoint-relay
                       rp keys-ok cp0 anchor-atts (list link-out-of-win) (list s2) head-atts cert1))
             (rep-hops (verify-audit-certificate-with-checkpoint-relay
                        rp-tight keys-ok cp0 anchor-atts (list link1) (list s2) head-atts cert1))
             (rep-unrev (verify-audit-certificate-with-checkpoint-relay
                         rp keys-ok cp0-rev anchor-atts (list link-unrev) (list s2) head-atts cert1)))
        (check-equal? (crl-issuer-key-valid-at? keys-comp "iss-3" 410) #f)
        (check-equal? (.ref rep-comp 'status) 'rejected-by-relay-crl-or-key-epoch)
        (check-equal? (and (memq 'invalid-checkpoint-relay-chain (.ref rep-comp 'violations)) #t) #t)
        (check-equal? (and (memq 'head-issuer-quorum-below-threshold (.ref rep-comp 'violations)) #t) #t)
        (check-equal? (.ref rep-out 'status) 'rejected-by-relay-crl-or-key-epoch)
        (check-equal? (and (memq 'invalid-checkpoint-relay-chain (.ref rep-out 'violations)) #t) #t)
        (check-equal? (.ref rep-hops 'status) 'rejected-by-relay-crl-or-key-epoch)
        (check-equal? (and (memq 'relay-hops-exceed-max-length (.ref rep-hops 'violations)) #t) #t)
        (check-equal? (.ref rep-unrev 'status) 'rejected-by-relay-crl-or-key-epoch)
        (check-equal? (and (memq 'invalid-checkpoint-relay-chain (.ref rep-unrev 'violations)) #t) #t)))))
