;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

(import :std/test
        (only-in :clan/poo/object .call .o .ref)
        "../../../modules/evidence-assessment/hypothesis-governance-base.ss"
        "../../../modules/evidence-assessment/hypothesis-audit-verifier.ss"
        "../../../modules/evidence-assessment/hypothesis-audit-seal-quorum.ss"
        "../../../modules/evidence-assessment/hypothesis-audit-certificate.ss")

(export hypothesis-audit-certificate-test)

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

(def (%mk-valid-chain-and-attestations
      (ws-tag : :string)
      clock-domain: (clock-domain "utc-logical-2026"))
  (let* ((s0 (%mk-surface archive-digest: (string-append "sha256:arch-" ws-tag "-0")
                          envelope-digest: (string-append "sha256:env-" ws-tag)))
         (r0 (append-audit-archive-seal '() (string-append "seal-" ws-tag "-0")
                                        "" (%mk-report s0) s0 110))
         (e0 (.ref r0 'appended-entry))
         (s1 (%mk-surface archive-digest: (string-append "sha256:arch-" ws-tag "-1")
                          envelope-digest: (string-append "sha256:env-" ws-tag)
                          audit-time: 140
                          lifecycle-state: 'verified-closed
                          redemption-status: 'redeemed
                          redemption-count: 1
                          verification-status: 'verified-stable))
         (r1 (append-audit-archive-seal (.ref r0 'ledger)
                                        (string-append "seal-" ws-tag "-1")
                                        (.ref e0 'seal-digest)
                                        (%mk-report s1) s1 150))
         (e1 (.ref r1 'appended-entry))
         (chain (.ref r1 'ledger))
         (a1 (make-independent-auditor-attestation
              (string-append "att-" ws-tag "-1") "auditor-alice"
              (.ref e1 'seal-digest)
              (.ref (.ref e1 'surface) 'archive-digest)
              (.ref (.ref e1 'surface) 'envelope-digest)
              clock-domain 160))
         (a2 (make-independent-auditor-attestation
              (string-append "att-" ws-tag "-2") "auditor-bob"
              (.ref e1 'seal-digest)
              (.ref (.ref e1 'surface) 'archive-digest)
              (.ref (.ref e1 'surface) 'envelope-digest)
              clock-domain 165)))
    (values chain e1 (list a1 a2))))

(def hypothesis-audit-certificate-test
  (test-suite "pure POO portable audit quorum certificate & federated verifier (Slice 89)"
    (test-case "export and zero-WAL offline verification completeness + POO inheritance"
      (let-values (((chain head atts) (%mk-valid-chain-and-attestations "ws-a")))
        (let* ((cert (export-audit-quorum-certificate
                      "cert-ws-a-1" "workspace-alpha"
                      (.ref head 'seal-digest) "utc-logical-2026" 2
                      chain atts 200))
               (rep (verify-audit-quorum-certificate-offline cert))
               (tbl (object->json-table rep))
               (refined (.call rep refine (.o (certificate-id := "cert-ws-a-1-view")))))
          (check (audit-quorum-certificate? cert) => #t)
          (check (.ref cert 'non-authoritative?) => #t)
          (check (.ref cert 'claimed-chain-valid?) => #t)
          (check (.ref cert 'claimed-quorum-status) => 'quorum-reached)
          (check (.ref cert 'claimed-valid-auditor-count) => 2)
          (check (audit-certificate-verification-report? rep) => #t)
          (check (.ref rep 'status) => 'certificate-valid)
          (check (.ref rep 'violations) => '())
          (check (.ref rep 'recomputed-chain-valid?) => #t)
          (check (.ref rep 'recomputed-quorum-status) => 'quorum-reached)
          (check (.ref rep 'recomputed-distinct-valid-auditor-count) => 2)
          (check (.ref rep 'recomputed-distinct-valid-auditors)
                 => '("auditor-alice" "auditor-bob"))
          (check (.ref rep 'recomputed-certificate-digest)
                 => (.ref cert 'claimed-certificate-digest))
          (check (.ref rep 'non-authoritative?) => #t)
          (check (.ref rep 'wal-mutated?) => #f)
          (check (hash-ref tbl "status") => "certificate-valid")
          (check (hash-ref tbl "action_authorized") => #f)
          (check (.ref refined 'certificate-id) => "cert-ws-a-1-view")
          (check (.ref refined 'non-authoritative?) => #t))))

    (test-case "adversarial certificate tamperings all fail closed offline"
      (let-values (((chain head atts) (%mk-valid-chain-and-attestations "ws-adv")))
        (let* ((cert (export-audit-quorum-certificate
                      "cert-adv-1" "workspace-adv"
                      (.ref head 'seal-digest) "utc-logical-2026" 2
                      chain atts 210))
               ;; 1. Forged certificate digest
               (forged-dig (.call cert refine
                                  (.o (claimed-certificate-digest := "sha256:forged-cert"))))
               (rep-dig (verify-audit-quorum-certificate-offline forged-dig))
               ;; 2. Tampered seal chain digest
               (bad-head (.call head refine (.o (seal-digest := "sha256:tampered-seal"))))
               (bad-chain (list (car chain) bad-head))
               (cert-bad-chain (make-audit-quorum-certificate
                                "cert-bad-chain" "workspace-adv"
                                (.ref bad-head 'seal-digest) "utc-logical-2026" 2
                                bad-chain atts #t 'quorum-reached 2 211))
               (rep-chain (verify-audit-quorum-certificate-offline cert-bad-chain))
               ;; 3. Missing target seal in chain
               (cert-missing (make-audit-quorum-certificate
                              "cert-missing-target" "workspace-adv"
                              "sha256:nonexistent-seal" "utc-logical-2026" 2
                              chain atts #t 'quorum-reached 2 212))
               (rep-missing (verify-audit-quorum-certificate-offline cert-missing))
               ;; 4. Forged claimedQuorumStatus='quorum-reached over Sybil duplicates
               (sybil-atts (list (car atts) (car atts)))
               (cert-sybil (make-audit-quorum-certificate
                            "cert-sybil-forged" "workspace-adv"
                            (.ref head 'seal-digest) "utc-logical-2026" 2
                            chain sybil-atts #t 'quorum-reached 2 213))
               (rep-sybil (verify-audit-quorum-certificate-offline cert-sybil))
               ;; 5. Authority escalation on certificate itself
               (cert-esc (make-audit-quorum-certificate
                          "cert-esc" "workspace-adv"
                          (.ref head 'seal-digest) "utc-logical-2026" 2
                          chain atts #t 'quorum-reached 2 214
                          action-authorized?: #t))
               (rep-esc (verify-audit-quorum-certificate-offline cert-esc))
               ;; 6. Empty seal chain
               (cert-empty (make-audit-quorum-certificate
                            "cert-empty" "workspace-adv"
                            (.ref head 'seal-digest) "utc-logical-2026" 2
                            '() atts #t 'quorum-reached 2 215))
               (rep-empty (verify-audit-quorum-certificate-offline cert-empty)))
          (check (.ref rep-dig 'status) => 'certificate-invalid)
          (check (if (memq 'certificate-digest-mismatch (.ref rep-dig 'violations)) #t #f) => #t)
          (check (.ref rep-chain 'status) => 'certificate-invalid)
          (check (if (memq 'invalid-seal-chain (.ref rep-chain 'violations)) #t #f) => #t)
          (check (.ref rep-missing 'status) => 'certificate-invalid)
          (check (if (memq 'target-seal-not-in-chain (.ref rep-missing 'violations)) #t #f) => #t)
          (check (.ref rep-sybil 'status) => 'certificate-invalid)
          (check (if (memq 'quorum-verdict-mismatch (.ref rep-sybil 'violations)) #t #f) => #t)
          (check (if (memq 'quorum-not-reached (.ref rep-sybil 'violations)) #t #f) => #t)
          (check (.ref rep-sybil 'recomputed-quorum-status) => 'quorum-pending)
          (check (.ref rep-sybil 'recomputed-distinct-valid-auditor-count) => 1)
          (check (.ref rep-esc 'status) => 'certificate-invalid)
          (check (if (memq 'authority-escalation-detected (.ref rep-esc 'violations)) #t #f) => #t)
          (check (.ref rep-empty 'status) => 'certificate-invalid)
          (check (if (memq 'empty-seal-chain (.ref rep-empty 'violations)) #t #f) => #t))))

    (test-case "federated multi-workspace portfolio completeness and adversarial rejections"
      (let-values (((chain1 head1 atts1) (%mk-valid-chain-and-attestations "ws-1"))
                   ((chain2 head2 atts2) (%mk-valid-chain-and-attestations "ws-2"))
                   ((chain3 head3 atts3) (%mk-valid-chain-and-attestations
                                          "ws-3" clock-domain: "utc-logical-drift")))
        (let* ((c1 (export-audit-quorum-certificate
                    "cert-1" "workspace-1"
                    (.ref head1 'seal-digest) "utc-logical-2026" 2
                    chain1 atts1 300))
               (c2 (export-audit-quorum-certificate
                    "cert-2" "workspace-2"
                    (.ref head2 'seal-digest) "utc-logical-2026" 2
                    chain2 atts2 305))
               (c3-drift (export-audit-quorum-certificate
                          "cert-3" "workspace-3"
                          (.ref head3 'seal-digest) "utc-logical-drift" 2
                          chain3 atts3 310))
               ;; Valid 2-workspace federated portfolio
               (port-ok (evaluate-federated-audit-portfolio "utc-logical-2026" (list c1 c2)))
               ;; 1. Empty portfolio fails closed
               (port-empty (evaluate-federated-audit-portfolio "utc-logical-2026" '()))
               ;; 2. Poisoning 1 certificate rejects whole portfolio
               (c2-forged (.call c2 refine
                                 (.o (claimed-certificate-digest := "sha256:poisoned"))))
               (port-poison (evaluate-federated-audit-portfolio
                             "utc-logical-2026" (list c1 c2-forged)))
               ;; 3. Clock-domain drift fails closed
               (port-drift (evaluate-federated-audit-portfolio
                            "utc-logical-2026" (list c1 c3-drift)))
               ;; 4. Duplicate workspace conflict (same workspace-id, different target seal)
               (c1-alt (export-audit-quorum-certificate
                        "cert-1-alt" "workspace-1"
                        (.ref (car chain1) 'seal-digest) "utc-logical-2026" 2
                        chain1 atts1 320))
               (port-dup (evaluate-federated-audit-portfolio
                          "utc-logical-2026" (list c1 c1-alt))))
          (check (federated-audit-portfolio-report? port-ok) => #t)
          (check (.ref port-ok 'status) => 'all-certificates-verified)
          (check (.ref port-ok 'violations) => '())
          (check (.ref port-ok 'certificate-count) => 2)
          (check (.ref port-ok 'verified-certificate-count) => 2)
          (check (.ref port-ok 'failed-certificate-count) => 0)
          (check (.ref port-ok 'distinct-workspace-ids) => '("workspace-1" "workspace-2"))
          (check (.ref port-ok 'non-authoritative?) => #t)
          (check (.ref port-empty 'status) => 'portfolio-rejected)
          (check (if (memq 'empty-portfolio (.ref port-empty 'violations)) #t #f) => #t)
          (check (.ref port-poison 'status) => 'portfolio-rejected)
          (check (if (memq 'certificate-verification-failed (.ref port-poison 'violations)) #t #f) => #t)
          (check (.ref port-poison 'verified-certificate-count) => 1)
          (check (.ref port-poison 'failed-certificate-count) => 1)
          (check (.ref port-drift 'status) => 'portfolio-rejected)
          (check (if (memq 'clock-domain-inconsistent (.ref port-drift 'violations)) #t #f) => #t)
          (check (.ref port-dup 'status) => 'portfolio-rejected)
          (check (if (memq 'duplicate-workspace-conflict (.ref port-dup 'violations)) #t #f) => #t))))))
