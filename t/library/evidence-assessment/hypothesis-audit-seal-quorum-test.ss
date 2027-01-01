;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

(import :std/test
        (only-in :clan/poo/object .call .o .ref)
        "../../../modules/evidence-assessment/hypothesis-governance-base.ss"
        "../../../modules/evidence-assessment/hypothesis-audit-verifier.ss"
        "../../../modules/evidence-assessment/hypothesis-audit-seal-quorum.ss")

(export hypothesis-audit-seal-quorum-test)

(def (%mk-surface
      archive-digest: (archive-digest "sha256:arch-001")
      envelope-digest: (envelope-digest "sha256:env-001")
      ticket-digest: (ticket-digest "sha256:tkt-001")
      audit-time: (audit-time 100)
      lifecycle-state: (lifecycle-state 'awaiting-redemption)
      redemption-status: (redemption-status 'rejected)
      redemption-count: (redemption-count 0)
      revocation-count: (revocation-count 0)
      verification-status: (verification-status 'awaiting-redemption)
      competing-hypothesis-count: (competing-hypothesis-count 2)
      zone1-prefix-digest: (zone1-prefix-digest "sha256:z1-fixed")
      action-authorized?: (action-authorized? #f))
  (make-claimed-audit-archive-surface
   archive-digest envelope-digest
   verdict-status: 'handoff-ready
   ticket-digest: ticket-digest
   approval-time: 50
   expires-at: 500
   audit-time: audit-time
   lifecycle-state: lifecycle-state
   redemption-status: redemption-status
   redemption-count: redemption-count
   revocation-count: revocation-count
   verification-status: verification-status
   competing-hypothesis-count: competing-hypothesis-count
   zone1-prefix-digest: zone1-prefix-digest
   action-authorized?: action-authorized?))

(def (%mk-report surface status: (status 'verified-authentic))
  (.call AuditArchiveVerificationReport. refine
         (.o (status := status)
             (tamper-reasons := (if (eq? status 'verified-authentic)
                                  '() '(archive-digest-mismatch)))
             (claimed-archive-digest := (.ref surface 'archive-digest))
             (recomputed-archive-digest := (.ref surface 'archive-digest))
             (envelope-digest := (.ref surface 'envelope-digest))
             (zone1-zero-drift? := (eq? status 'verified-authentic))
             (competing-hypotheses-preserved? := (eq? status 'verified-authentic))
             (zero-authority-verified? := (eq? status 'verified-authentic))
             (report-digest := (canonical-sha256-digest
                                (list 'mock-ver (.ref surface 'archive-digest) status))))))

(def hypothesis-audit-seal-quorum-test
  (test-suite "hypothesis-audit-seal-quorum-test"
    (test-case "chained seal ledger genesis, idempotent replay, and monotone progression"
      (let* ((s0 (%mk-surface archive-digest: "sha256:arch-0"
                              audit-time: 100
                              lifecycle-state: 'awaiting-redemption
                              redemption-count: 0))
             (r0 (%mk-report s0))
             (app0 (append-audit-archive-seal '() "seal-0" "" r0 s0 105)))
        (check (audit-seal-append-result? app0) => #t)
        (check (.ref app0 'status) => 'sealed-appended)
        (check (.ref app0 'reject-reasons) => '())
        (check (.ref app0 'ledger-before-count) => 0)
        (check (.ref app0 'ledger-after-count) => 1)
        (check (.ref app0 'custody-transition) => 'genesis)
        (check (.ref app0 'chain-valid?) => #t)
        (check (.ref app0 'non-authoritative?) => #t)
        (let* ((ledger1 (.ref app0 'ledger))
               (e0 (.ref app0 'appended-entry))
               (head0 (.ref app0 'head-seal-digest))
               (replay0 (append-audit-archive-seal ledger1 "seal-0-dup" "" r0 s0 106)))
          ;; Exact idempotent head replay mutates nothing
          (check (.ref replay0 'status) => 'idempotent-replay)
          (check (.ref replay0 'ledger-before-count) => 1)
          (check (.ref replay0 'ledger-after-count) => 1)
          (check (.ref replay0 'head-seal-digest) => head0)
          (check (.ref replay0 'custody-transition) => 'identical-replay)
          ;; Monotone lifecycle advance: awaiting-redemption -> verified-closed
          (let* ((s1 (%mk-surface archive-digest: "sha256:arch-1"
                                  audit-time: 200
                                  lifecycle-state: 'verified-closed
                                  redemption-status: 'redeemed
                                  redemption-count: 1
                                  verification-status: 'verified-stable))
                 (r1 (%mk-report s1))
                 (app1 (append-audit-archive-seal ledger1 "seal-1" head0 r1 s1 205)))
            (check (.ref app1 'status) => 'sealed-appended)
            (check (.ref app1 'ledger-after-count) => 2)
            (check (.ref app1 'custody-transition) => 'monotone-lifecycle-advance)
            (check (.ref app1 'chain-valid?) => #t)
            (let* ((ledger2 (.ref app1 'ledger))
                   (head1 (.ref app1 'head-seal-digest))
                   (s2 (%mk-surface archive-digest: "sha256:arch-2"
                                    audit-time: 300
                                    lifecycle-state: 'reopened-for-regression
                                    redemption-status: 'redeemed
                                    redemption-count: 1
                                    verification-status: 'regression-reopen-required))
                   (r2 (%mk-report s2))
                   (app2 (append-audit-archive-seal ledger2 "seal-2" head1 r2 s2 305)))
              (check (.ref app2 'status) => 'sealed-appended)
              (check (.ref app2 'ledger-after-count) => 3)
              (check (.ref app2 'custody-transition) => 'regression-reopened)
              (check (.ref app2 'chain-valid?) => #t)
              (let ((cver (verify-audit-seal-chain (.ref app2 'ledger))))
                (check (audit-seal-chain-verification? cver) => #t)
                (check (.ref cver 'valid?) => #t)
                (check (.ref cver 'entry-count) => 3)
                (check (.ref cver 'head-seal-digest) => (.ref app2 'head-seal-digest))
                (check (.ref cver 'violation-reasons) => '())
                (check (hash-table? (object->json-table cver)) => #t))
              ;; Tampering with stored head seal-digest fails chain verification
              (let* ((e2 (.ref app2 'appended-entry))
                     (forged-e2 (.call e2 refine (.o (seal-digest := "sha256:forged"))))
                     (tampered-chain (list e0 (cadr ledger2) forged-e2))
                     (tver (verify-audit-seal-chain tampered-chain)))
                (check (.ref tver 'valid?) => #f)
                (check (if (memq 'seal-digest-mismatch (.ref tver 'violation-reasons)) #t #f) => #t)))))))

    (test-case "adversarial seal rejections fail closed without mutating ledger"
      (let* ((s0 (%mk-surface archive-digest: "sha256:arch-0"
                              audit-time: 100
                              lifecycle-state: 'verified-closed
                              redemption-status: 'redeemed
                              redemption-count: 1
                              verification-status: 'verified-stable))
             (r0 (%mk-report s0))
             (app0 (append-audit-archive-seal '() "seal-0" "" r0 s0 105))
             (ledger1 (.ref app0 'ledger))
             (head0 (.ref app0 'head-seal-digest))
             ;; 1. Unverified / tampered report
             (s1 (%mk-surface archive-digest: "sha256:arch-1" audit-time: 120
                              lifecycle-state: 'verified-closed redemption-count: 1))
             (bad-rep (%mk-report s1 status: 'tampered-or-drifted))
             (rej1 (append-audit-archive-seal ledger1 "seal-bad-1" head0 bad-rep s1 125))
             ;; 2. Broken prev-seal-digest link
             (good-r1 (%mk-report s1))
             (rej2 (append-audit-archive-seal ledger1 "seal-bad-2" "sha256:wrong-prev" good-r1 s1 125))
             ;; 3. Custody divergence (redemption ledger rollback 1 -> 0 + Zone-1 drift)
             (s-div (%mk-surface archive-digest: "sha256:arch-div" audit-time: 130
                                 redemption-count: 0 zone1-prefix-digest: "sha256:z1-drifted"))
             (r-div (%mk-report s-div))
             (rej3 (append-audit-archive-seal ledger1 "seal-bad-3" head0 r-div s-div 135))
             ;; 4. Conflicting duplicate archive digest with wrong prev link
             (rej4 (append-audit-archive-seal ledger1 "seal-bad-4" head0 r0 s0 140))
             ;; 5. Authority escalation flag
             (s-esc (%mk-surface archive-digest: "sha256:arch-esc" audit-time: 150
                                 redemption-count: 1 action-authorized?: #t))
             (r-esc (%mk-report s-esc))
             (rej5 (append-audit-archive-seal ledger1 "seal-bad-5" head0 r-esc s-esc 155)))
        (for-each
         (lambda (pair)
           (let ((res (car pair))
                 (expected-reason (cdr pair)))
             (check (.ref res 'status) => 'rejected)
             (check (.ref res 'ledger-after-count) => 1)
             (check (.ref res 'appended-entry) => #f)
             (check (.ref res 'non-authoritative?) => #t)
             (check (if (memq expected-reason (.ref res 'reject-reasons)) #t #f) => #t)))
         (list (cons rej1 'unverified-or-tampered-archive)
               (cons rej2 'broken-prev-seal-link)
               (cons rej3 'custody-divergence-from-head)
               (cons rej4 'conflicting-duplicate-archive)
               (cons rej5 'authority-escalation-detected)))))

    (test-case "multi-auditor independent attestation quorum, Sybil resistance, and fail-closed rejections"
      (let* ((s0 (%mk-surface archive-digest: "sha256:arch-q0"
                              envelope-digest: "sha256:env-q0"
                              audit-time: 200))
             (r0 (%mk-report s0))
             (app0 (append-audit-archive-seal '() "seal-q0" "" r0 s0 205))
             (entry (.ref app0 'appended-entry))
             (sd (.ref entry 'seal-digest))
             (ad (.ref s0 'archive-digest))
             (ed (.ref s0 'envelope-digest))
             (cd "prod-utc")
             (a1 (make-independent-auditor-attestation
                  "att-1" "auditor-alice" sd ad ed cd 210))
             (a1-dup (make-independent-auditor-attestation
                      "att-1b" "auditor-alice" sd ad ed cd 211))
             (a2 (make-independent-auditor-attestation
                  "att-2" "auditor-bob" sd ad ed cd 212))
             (low-trust (make-independent-auditor-attestation
                         "att-low" "auditor-agent" sd ad ed cd 213
                         auditor-role: 'observed-fact))
             (bad-clock (make-independent-auditor-attestation
                         "att-clk" "auditor-carol" sd ad ed "staging-utc" 214))
             (bad-seal (make-independent-auditor-attestation
                        "att-sl" "auditor-dave" "sha256:wrong-seal" ad ed cd 215))
             ;; 1. Sybil attack: 2 copies from auditor-alice + low-trust + bad-clock + bad-seal => STILL 1!
             (v-sybil (evaluate-auditor-quorum
                       entry cd 2 (list a1 a1-dup low-trust bad-clock bad-seal)))
             ;; 2. Genuine 2-of-2 independent signed-attestation quorum
             (v-ok (evaluate-auditor-quorum entry cd 2 (list a1 a2 low-trust)))
             ;; 3. Invalid quorum threshold 0 => fail-closed quorum-rejected
             (v-zero (evaluate-auditor-quorum entry cd 0 (list a1 a2)))
             ;; 4. Conflicting attestation by auditor-alice => fail-closed quorum-rejected
             (a1-conflict (make-independent-auditor-attestation
                           "att-1-conf" "auditor-alice" sd "sha256:arch-other" ed cd 216))
             (v-conf (evaluate-auditor-quorum entry cd 2 (list a1 a2 a1-conflict)))
             ;; 5. Authority escalation on attestation => fail-closed quorum-rejected
             (a-esc (make-independent-auditor-attestation
                     "att-esc" "auditor-eve" sd ad ed cd 217
                     action-authorized?: #t))
             (v-esc (evaluate-auditor-quorum entry cd 2 (list a1 a2 a-esc))))
        (check (auditor-quorum-verdict? v-sybil) => #t)
        (check (.ref v-sybil 'status) => 'quorum-pending)
        (check (.ref v-sybil 'distinct-valid-auditor-count) => 1)
        (check (.ref v-sybil 'distinct-valid-auditors) => '("auditor-alice"))
        (check (if (memq 'below-signed-attestation-floor (.ref v-sybil 'excluded-reasons)) #t #f) => #t)
        (check (if (memq 'clock-domain-mismatch (.ref v-sybil 'excluded-reasons)) #t #f) => #t)
        (check (if (memq 'seal-digest-mismatch (.ref v-sybil 'excluded-reasons)) #t #f) => #t)

        (check (auditor-quorum-verdict? v-ok) => #t)
        (check (.ref v-ok 'status) => 'quorum-reached)
        (check (.ref v-ok 'distinct-valid-auditor-count) => 2)
        (check (.ref v-ok 'distinct-valid-auditors) => '("auditor-alice" "auditor-bob"))
        (check (.ref v-ok 'hard-reject-reasons) => '())
        (check (.ref v-ok 'non-authoritative?) => #t)
        (check (.ref v-ok 'action-authorized?) => #f)
        (check (.ref v-ok 'wal-mutated?) => #f)
        (check (hash-table? (object->json-table v-ok)) => #t)

        (check (.ref v-zero 'status) => 'quorum-rejected)
        (check (if (memq 'invalid-quorum-threshold (.ref v-zero 'hard-reject-reasons)) #t #f) => #t)

        (check (.ref v-conf 'status) => 'quorum-rejected)
        (check (if (memq 'conflicting-auditor-attestation (.ref v-conf 'hard-reject-reasons)) #t #f) => #t)

        (check (.ref v-esc 'status) => 'quorum-rejected)
        (check (if (memq 'authority-escalation-detected (.ref v-esc 'hard-reject-reasons)) #t #f) => #t)
        (check (.ref v-esc 'non-authoritative?) => #t)))))
