;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Pure POO Unit & Adversarial Suite for CRL Checkpoint Anchoring &
;;; Bounded-Window Snapshot Compaction
;;; (`t/library/evidence-assessment/hypothesis-audit-crl-checkpoint-test.ss`,
;;;  Lean 4 Slice 92 / Stage 33).

(import :std/test
        (only-in :clan/poo/object .call .o .ref)
        :tao3k/agentic-ai-lab/modules/evidence-assessment/hypothesis-governance-base
        :tao3k/agentic-ai-lab/modules/evidence-assessment/hypothesis-audit-verifier
        :tao3k/agentic-ai-lab/modules/evidence-assessment/hypothesis-audit-seal-quorum
        :tao3k/agentic-ai-lab/modules/evidence-assessment/hypothesis-audit-certificate
        :tao3k/agentic-ai-lab/modules/evidence-assessment/hypothesis-audit-crl
        :tao3k/agentic-ai-lab/modules/evidence-assessment/hypothesis-audit-crl-chain
        :tao3k/agentic-ai-lab/modules/evidence-assessment/hypothesis-audit-crl-checkpoint)

(export hypothesis-audit-crl-checkpoint-test)

(def (%mk-surface archive-digest envelope-digest)
  (make-claimed-audit-archive-surface
   archive-digest
   envelope-digest
   verdict-status: 'handoff-ready
   ticket-digest: "tkt-crl-cp-001"
   approval-time: 10
   expires-at: 500
   audit-time: 90
   lifecycle-state: 'awaiting-redemption
   redemption-status: 'rejected
   redemption-count: 0
   revocation-count: 0
   verification-status: 'awaiting-redemption
   competing-hypothesis-count: 2
   zone1-prefix-digest: "zone1-crl-cp-001"))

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
                          (list 'mock-ver-cp (.ref surface 'archive-digest)))))))

(def (%mk-valid-chain)
  (let* ((s0 (%mk-surface "arch-crl-cp-001" "env-crl-cp-001"))
         (r0 (%mk-verified-report s0))
         (res0 (append-audit-archive-seal '() "seal-crl-cp-0" "" r0 s0 100)))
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

(def (%mk-5-snapshot-chain k1 k2 spoof-rev)
  (let loop ((i 0) (chain '()))
    (if (= i 5)
      chain
      (let* ((pub (+ 210 (* i 20)))
             (eval-t (+ pub 20))
             (pol (make-audit-revocation-policy-bundle
                   (string-append "crl-pol-" (number->string i))
                   "utc-prod" eval-t (list k1 k2) (list spoof-rev)))
             (next (append-crl-snapshot-entry
                    chain (string-append "snap-" (number->string i)) pub pol)))
        (loop (+ i 1) next)))))

(def hypothesis-audit-crl-checkpoint-test
  (test-suite "hypothesis-audit-crl-checkpoint"
    (test-case "completeness: 5-snapshot chain compacted at seq=3 into bounded suffix=1 matches full-chain verdict & zero authority"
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
             (full-chain (%mk-5-snapshot-chain k1 k2 spoof-rev))
             (bundle (compact-crl-snapshot-chain "cp-seq3" full-chain anchor-seq-index: 3))
             (cp (.ref bundle 'checkpoint))
             (suffix (.ref bundle 'suffix-chain))
             (head (compacted-crl-head cp suffix))
             (cp-att1 (make-crl-issuer-attestation
                       "cp-att-1" "crl-issuer-alpha" 'signed-attestation
                       (.ref cp 'checkpoint-digest) "utc-prod" 272))
             (cp-att2 (make-crl-issuer-attestation
                       "cp-att-2" "crl-issuer-beta" 'signed-attestation
                       (.ref cp 'checkpoint-digest) "utc-prod" 273))
             (head-att1 (make-crl-issuer-attestation
                         "head-att-1" "crl-issuer-alpha" 'signed-attestation
                         (.ref head 'snapshot-digest) "utc-prod" 292))
             (head-att2 (make-crl-issuer-attestation
                         "head-att-2" "crl-issuer-beta" 'signed-attestation
                         (.ref head 'snapshot-digest) "utc-prod" 293))
             (fp (make-crl-freshness-policy "utc-prod" 305 30 4 2))
             (cp-pol (make-crl-compaction-policy fp 2 1))
             (full-rep (verify-audit-certificate-with-crl-chain
                        fp full-chain (list head-att1 head-att2) cert1))
             (comp-rep (verify-audit-certificate-with-compacted-crl
                        cp-pol cp (list cp-att1 cp-att2) suffix (list head-att1 head-att2) cert1))
             (json-tbl (.call comp-rep ->json-table)))
        (check (compacted-crl-window-bundle? bundle) => #t)
        (check (.ref bundle 'original-chain-length) => 5)
        (check (.ref bundle 'compacted-suffix-length) => 1)
        (check (.ref bundle 'pruned-prefix-count) => 3)
        (check (verify-compacted-crl-window? cp suffix 1) => #t)
        (check (.ref full-rep 'status) => 'valid-fresh-unrevoked)
        (check (.ref comp-rep 'status) => 'valid-compacted-fresh-unrevoked)
        (check (.ref comp-rep 'violations) => '())
        (check (.ref comp-rep 'checkpoint-id) => "cp-seq3")
        (check (.ref comp-rep 'anchor-seq-index) => 3)
        (check (.ref comp-rep 'head-snapshot-id) => "snap-4")
        (check (.ref comp-rep 'head-crl-seq-index) => 4)
        (check (.ref comp-rep 'suffix-length) => 1)
        (check (.ref comp-rep 'max-suffix-window-length) => 1)
        (check (.ref comp-rep 'checkpoint-valid?) => #t)
        (check (.ref comp-rep 'checkpoint-quorum-reached?) => #t)
        (check (.ref comp-rep 'window-bounded?) => #t)
        (check (.ref comp-rep 'suffix-chain-valid?) => #t)
        (check (.ref comp-rep 'head-issuer-quorum-reached?) => #t)
        (check (.ref comp-rep 'crl-report-status) => 'valid-unrevoked)
        (check (.ref comp-rep 'non-authoritative?) => #t)
        (check (.ref comp-rep 'wal-mutated?) => #f)
        (check (hash-ref json-tbl "status") => "valid-compacted-fresh-unrevoked")))

    (test-case "completeness: empty-suffix compaction (head == checkpoint) verifies cleanly"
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
             (full-chain (%mk-5-snapshot-chain k1 k2 spoof-rev))
             (bundle (compact-crl-snapshot-chain "cp-head" full-chain))
             (cp (.ref bundle 'checkpoint))
             (suffix (.ref bundle 'suffix-chain))
             (head (compacted-crl-head cp suffix))
             (cp-att1 (make-crl-issuer-attestation
                       "cp-att-1" "crl-issuer-alpha" 'signed-attestation
                       (.ref cp 'checkpoint-digest) "utc-prod" 295))
             (cp-att2 (make-crl-issuer-attestation
                       "cp-att-2" "crl-issuer-beta" 'signed-attestation
                       (.ref cp 'checkpoint-digest) "utc-prod" 296))
             (head-att1 (make-crl-issuer-attestation
                         "head-att-1" "crl-issuer-alpha" 'signed-attestation
                         (.ref head 'snapshot-digest) "utc-prod" 295))
             (head-att2 (make-crl-issuer-attestation
                         "head-att-2" "crl-issuer-beta" 'signed-attestation
                         (.ref head 'snapshot-digest) "utc-prod" 296))
             (fp (make-crl-freshness-policy "utc-prod" 305 30 4 2))
             (cp-pol (make-crl-compaction-policy fp 2 0))
             (rep (verify-audit-certificate-with-compacted-crl
                   cp-pol cp (list cp-att1 cp-att2) suffix (list head-att1 head-att2) cert1)))
        (check (null? suffix) => #t)
        (check (.ref bundle 'pruned-prefix-count) => 4)
        (check (.ref rep 'status) => 'valid-compacted-fresh-unrevoked)
        (check (.ref rep 'suffix-length) => 0)
        (check (.ref rep 'head-crl-seq-index) => 4)))

    (test-case "adversarial: forged checkpoint digest, oversized suffix, low checkpoint quorum, stale & rollback all rejected fail-closed"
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
             (full-chain (%mk-5-snapshot-chain k1 k2 spoof-rev))
             (bundle (compact-crl-snapshot-chain "cp-seq2" full-chain anchor-seq-index: 2))
             (cp (.ref bundle 'checkpoint))
             (suffix (.ref bundle 'suffix-chain))
             (head (compacted-crl-head cp suffix))
             (cp-forged (.call cp refine (.o (checkpoint-digest := "forged-cp-digest-deadbeef"))))
             (cp-att1 (make-crl-issuer-attestation
                       "cp-att-1" "crl-issuer-alpha" 'signed-attestation
                       (.ref cp 'checkpoint-digest) "utc-prod" 260))
             (cp-att2 (make-crl-issuer-attestation
                       "cp-att-2" "crl-issuer-beta" 'signed-attestation
                       (.ref cp 'checkpoint-digest) "utc-prod" 261))
             (cp-att-low (make-crl-issuer-attestation
                          "cp-att-low" "crl-issuer-beta" 'model-proposal
                          (.ref cp 'checkpoint-digest) "utc-prod" 261))
             (head-att1 (make-crl-issuer-attestation
                         "head-att-1" "crl-issuer-alpha" 'signed-attestation
                         (.ref head 'snapshot-digest) "utc-prod" 295))
             (head-att2 (make-crl-issuer-attestation
                         "head-att-2" "crl-issuer-beta" 'signed-attestation
                         (.ref head 'snapshot-digest) "utc-prod" 296))
             (fp-ok (make-crl-freshness-policy "utc-prod" 305 30 4 2))
             (cp-pol-ok (make-crl-compaction-policy fp-ok 2 2))
             (cp-pol-tight (make-crl-compaction-policy fp-ok 2 1))
             (cp-pol-stale (make-crl-compaction-policy
                            (make-crl-freshness-policy "utc-prod" 400 30 4 2) 2 2))
             (cp-pol-rollback (make-crl-compaction-policy
                               (make-crl-freshness-policy "utc-prod" 305 30 5 2) 2 2))
             (cp-pol-esc (make-crl-compaction-policy fp-ok 2 2 action-authorized?: #t))
             (rep-forged (verify-audit-certificate-with-compacted-crl
                          cp-pol-ok cp-forged (list cp-att1 cp-att2) suffix
                          (list head-att1 head-att2) cert1))
             (rep-over (verify-audit-certificate-with-compacted-crl
                        cp-pol-tight cp (list cp-att1 cp-att2) suffix
                        (list head-att1 head-att2) cert1))
             (rep-lowq (verify-audit-certificate-with-compacted-crl
                        cp-pol-ok cp (list cp-att1 cp-att-low) suffix
                        (list head-att1 head-att2) cert1))
             (rep-stale (verify-audit-certificate-with-compacted-crl
                         cp-pol-stale cp (list cp-att1 cp-att2) suffix
                         (list head-att1 head-att2) cert1))
             (rep-roll (verify-audit-certificate-with-compacted-crl
                        cp-pol-rollback cp (list cp-att1 cp-att2) suffix
                        (list head-att1 head-att2) cert1))
             (rep-esc (verify-audit-certificate-with-compacted-crl
                       cp-pol-esc cp (list cp-att1 cp-att2) suffix
                       (list head-att1 head-att2) cert1)))
        (check (.ref rep-forged 'status) => 'rejected-by-compacted-crl-or-freshness)
        (check (pair? (memq 'invalid-crl-checkpoint-anchor (.ref rep-forged 'violations))) => #t)
        (check (.ref rep-over 'status) => 'rejected-by-compacted-crl-or-freshness)
        (check (pair? (memq 'suffix-window-exceeds-max-length (.ref rep-over 'violations))) => #t)
        (check (.ref rep-lowq 'status) => 'rejected-by-compacted-crl-or-freshness)
        (check (pair? (memq 'checkpoint-quorum-below-threshold (.ref rep-lowq 'violations))) => #t)
        (check (.ref rep-stale 'status) => 'rejected-by-compacted-crl-or-freshness)
        (check (pair? (memq 'crl-snapshot-stale (.ref rep-stale 'violations))) => #t)
        (check (.ref rep-roll 'status) => 'rejected-by-compacted-crl-or-freshness)
        (check (pair? (memq 'crl-sequence-rollback-detected (.ref rep-roll 'violations))) => #t)
        (check (.ref rep-esc 'status) => 'rejected-by-compacted-crl-or-freshness)
        (check (pair? (memq 'compaction-policy-authority-escalation (.ref rep-esc 'violations))) => #t)))

    (test-case "adversarial: silent un-revocation and silent key un-compromise across checkpoint boundary are rejected"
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
             (k2-comp (make-auditor-key-epoch-entry "aud-beta" 1 'compromised-revoked 100 180))
             (signed-rev (make-certificate-revocation-entry
                          "rev-signed-1" 'signed-attestation
                          "cert-ws1" (.ref cert1 'claimed-certificate-digest) 210))
             (pol-rev (make-audit-revocation-policy-bundle
                       "crl-pol-rev" "utc-prod" 260 (list k1 k2) (list signed-rev)))
             (pol-comp (make-audit-revocation-policy-bundle
                        "crl-pol-comp" "utc-prod" 260 (list k1 k2-comp) '()))
             (pol-clean (make-audit-revocation-policy-bundle
                         "crl-pol-clean" "utc-prod" 290 (list k1 k2) '()))
             (s-rev (make-crl-snapshot-entry "snap-rev-1" 1 "prev-digest-0" 240 pol-rev))
             (cp-rev (create-crl-checkpoint-anchor "cp-rev" s-rev))
             (s-erased-rev (make-crl-snapshot-entry
                            "snap-erased-2" 2 (.ref s-rev 'snapshot-digest) 270 pol-clean))
             (s-comp (make-crl-snapshot-entry "snap-comp-1" 1 "prev-digest-0" 240 pol-comp))
             (cp-comp (create-crl-checkpoint-anchor "cp-comp" s-comp))
             (s-erased-comp (make-crl-snapshot-entry
                             "snap-uncomp-2" 2 (.ref s-comp 'snapshot-digest) 270 pol-clean))
             (fp (make-crl-freshness-policy "utc-prod" 280 30 2 1))
             (cp-pol (make-crl-compaction-policy fp 1 2))
             (cp-rev-att (make-crl-issuer-attestation
                          "cpr-1" "iss-1" 'signed-attestation
                          (.ref cp-rev 'checkpoint-digest) "utc-prod" 245))
             (h-rev-att (make-crl-issuer-attestation
                         "hr-1" "iss-1" 'signed-attestation
                         (.ref s-erased-rev 'snapshot-digest) "utc-prod" 275))
             (cp-comp-att (make-crl-issuer-attestation
                           "cpc-1" "iss-1" 'signed-attestation
                           (.ref cp-comp 'checkpoint-digest) "utc-prod" 245))
             (h-comp-att (make-crl-issuer-attestation
                          "hc-1" "iss-1" 'signed-attestation
                          (.ref s-erased-comp 'snapshot-digest) "utc-prod" 275))
             (rep-unrev (verify-audit-certificate-with-compacted-crl
                         cp-pol cp-rev (list cp-rev-att) (list s-erased-rev)
                         (list h-rev-att) cert1))
             (rep-uncomp (verify-audit-certificate-with-compacted-crl
                          cp-pol cp-comp (list cp-comp-att) (list s-erased-comp)
                          (list h-comp-att) cert1)))
        (check (verify-compacted-crl-suffix-links? cp-rev (list s-erased-rev)) => #f)
        (check (.ref rep-unrev 'status) => 'rejected-by-compacted-crl-or-freshness)
        (check (pair? (memq 'invalid-compacted-suffix-chain (.ref rep-unrev 'violations))) => #t)
        (check (verify-compacted-crl-suffix-links? cp-comp (list s-erased-comp)) => #f)
        (check (.ref rep-uncomp 'status) => 'rejected-by-compacted-crl-or-freshness)
        (check (pair? (memq 'invalid-compacted-suffix-chain (.ref rep-uncomp 'violations))) => #t)))

    (test-case "federated portfolio: 2-workspace verification against compacted bounded CRL window"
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
             (spoof-rev (make-certificate-revocation-entry
                         "rev-spoof" 'model-proposal
                         "cert-ws1" (.ref cert1 'claimed-certificate-digest) 210))
             (full-chain (%mk-5-snapshot-chain k1 k2 spoof-rev))
             (bundle (compact-crl-snapshot-chain "cp-fed" full-chain anchor-seq-index: 3))
             (cp (.ref bundle 'checkpoint))
             (suffix (.ref bundle 'suffix-chain))
             (head (compacted-crl-head cp suffix))
             (cp-att1 (make-crl-issuer-attestation
                       "cp-att-1" "crl-issuer-alpha" 'signed-attestation
                       (.ref cp 'checkpoint-digest) "utc-prod" 272))
             (cp-att2 (make-crl-issuer-attestation
                       "cp-att-2" "crl-issuer-beta" 'signed-attestation
                       (.ref cp 'checkpoint-digest) "utc-prod" 273))
             (head-att1 (make-crl-issuer-attestation
                         "head-att-1" "crl-issuer-alpha" 'signed-attestation
                         (.ref head 'snapshot-digest) "utc-prod" 292))
             (head-att2 (make-crl-issuer-attestation
                         "head-att-2" "crl-issuer-beta" 'signed-attestation
                         (.ref head 'snapshot-digest) "utc-prod" 293))
             (fp (make-crl-freshness-policy "utc-prod" 305 30 4 2))
             (cp-pol (make-crl-compaction-policy fp 2 1))
             (port-ok (evaluate-federated-portfolio-with-compacted-crl
                       cp-pol cp (list cp-att1 cp-att2) suffix
                       (list head-att1 head-att2) (list cert1 cert2)))
             (port-over (evaluate-federated-portfolio-with-compacted-crl
                         (make-crl-compaction-policy fp 2 0)
                         cp (list cp-att1 cp-att2) suffix
                         (list head-att1 head-att2) (list cert1 cert2))))
        (check (.ref port-ok 'status) => 'all-certificates-compacted-fresh-valid-unrevoked)
        (check (.ref port-ok 'violations) => '())
        (check (.ref port-ok 'verified-unrevoked-count) => 2)
        (check (.ref port-ok 'revoked-or-invalid-count) => 0)
        (check (.ref port-ok 'non-authoritative?) => #t)
        (check (.ref port-ok 'wal-mutated?) => #f)
        (check (.ref port-over 'status) => 'portfolio-rejected-by-compacted-crl-or-freshness)
        (check (pair? (memq 'suffix-window-exceeds-max-length (.ref port-over 'violations))) => #t)))))
