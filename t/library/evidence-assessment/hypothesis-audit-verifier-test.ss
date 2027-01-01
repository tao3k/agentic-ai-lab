;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Unit tests for Pure POO Offline Deterministic Audit Archive Verification
;;; & Cross-Session Multi-Archive Custody Diff
;;; (`modules/evidence-assessment/hypothesis-audit-verifier.ss`,
;;;  Lean 4 Slice 87 / Stage 28).

(import :std/test
        (only-in :clan/poo/object .o .ref)
        (only-in :tao3k/agentic-ai-lab/modules/temporal-causality/time/objects
                 agentic-ai-lab-temporal-instant
                 agentic-ai-lab-temporal-axes)
        (only-in :tao3k/agentic-ai-lab/modules/temporal-causality/time/bitemporal-cone
                 agentic-ai-lab-bitemporal-mutation)
        :tao3k/agentic-ai-lab/modules/evidence-assessment/interface)

(export hypothesis-audit-verifier-test)

(def (%mk-axes id vt kt)
  (let ((ev (agentic-ai-lab-temporal-instant
             (string-append id ":vt")
             +default-hypothesis-bitemporal-clock-domain+
             vt "audit-verifier-test" 'observed))
        (ig (agentic-ai-lab-temporal-instant
             (string-append id ":kt")
             +default-hypothesis-bitemporal-clock-domain+
             kt "audit-verifier-test" 'observed)))
    (agentic-ai-lab-temporal-axes id ev ig #f)))

(def (%converged-fixture (missing-h1 0) (fit-h1 10) (missing-h2 9) (fit-h2 99)
                         (missing-h3 4) (fit-h3 50))
  (let* ((e1 (make-evidence-lineage-node "ev-1" strong?: #t fresh?: #t retracted?: #f))
         (e2 (make-evidence-lineage-node "ev-2" strong?: #t fresh?: #t retracted?: #f))
         (e3 (make-evidence-lineage-node "ev-3" strong?: #t fresh?: #t retracted?: #f))
         (e-elim-2 (make-evidence-lineage-node "ev-elim-2" strong?: #t fresh?: #t retracted?: #f))
         (e-elim-3 (make-evidence-lineage-node "ev-elim-3" strong?: #t fresh?: #t retracted?: #f))
         (s1 (make-evidence-bitemporal-seal "ev-1" subject-identity: "ev-1"
                                            sealed-valid-time: 100 sealed-knowledge-time: 100))
         (s2 (make-evidence-bitemporal-seal "ev-2" subject-identity: "ev-2"
                                            sealed-valid-time: 100 sealed-knowledge-time: 100))
         (s3 (make-evidence-bitemporal-seal "ev-3" subject-identity: "ev-3"
                                            sealed-valid-time: 100 sealed-knowledge-time: 100))
         (se2 (make-evidence-bitemporal-seal "ev-elim-2" subject-identity: "ev-elim-2"
                                             sealed-valid-time: 100 sealed-knowledge-time: 100))
         (se3 (make-evidence-bitemporal-seal "ev-elim-3" subject-identity: "ev-elim-3"
                                             sealed-valid-time: 100 sealed-knowledge-time: 100))
         (h1 (make-competing-hypothesis-spec
              "H-cert-pin" "Stale TLS certificate pin on ingress"
              supporting-evidence-ids: '("ev-1")
              open-questions: '("Q-cert-rotation-window")
              missing-claim-count: missing-h1
              model-fit-score: fit-h1))
         (h2 (make-competing-hypothesis-spec
              "H-jwks-drift" "Stale JWKS key cache on auth proxy"
              supporting-evidence-ids: '("ev-2")
              contradicting-evidence-ids: '("ev-elim-2")
              open-questions: '("Q-jwks-ttl")
              missing-claim-count: missing-h2
              model-fit-score: fit-h2))
         (h3 (make-competing-hypothesis-spec
              "H-mtls-revoked" "Client mTLS leaf revoked by intermediate CA"
              supporting-evidence-ids: '("ev-3")
              contradicting-evidence-ids: '("ev-elim-3")
              open-questions: '("Q-crl-sync")
              missing-claim-count: missing-h3
              model-fit-score: fit-h3))
         (b-rem (make-hypothesis-branch-proposal-spec
                 "B-rotate-cert-pin"
                 "Rotate pinned ingress TLS certificate"
                 proposer: "operator:sre"
                 branch-kind: 'destructive-remediation
                 evidence-refs: '("ev-1")))
         (verdict (.o (:: @ ExternalHandoffVerdict.)
                      (status := 'handoff-ready)
                      (rejection-reasons := '())
                      (bound-envelope-digest := "sha256:env-converged-001")
                      (bound-winning-hypothesis-id := "H-cert-pin")
                      (bound-target-branch-id := "B-rotate-cert-pin")
                      (bound-attestation-id := "att-001")
                      (bound-approver-id := "sec-lead@example.org")
                      (bound-cedar-policy-digest := "sha256:cedar-permit-001")
                      (bound-clock-domain := +default-hypothesis-bitemporal-clock-domain+)
                      (sealed-lineage-signature-digest := "sha256:lin-001")
                      (live-lineage-signature-digest := "sha256:lin-001")
                      (toctou-lineage-match? := #t)
                      (verdict-digest := "sha256:ticket-001"))))
    (values (list e1 e2 e3 e-elim-2 e-elim-3)
            (list s1 s2 s3 se2 se3)
            (list h1 h2 h3)
            (list b-rem)
            verdict)))

(def (%valid-receipt verdict (receipt-id "exec-001") (execution-time 260))
  (make-external-execution-receipt
   receipt-id
   (.ref verdict 'verdict-digest)
   (.ref verdict 'bound-envelope-digest)
   (.ref verdict 'bound-winning-hypothesis-id)
   (.ref verdict 'bound-target-branch-id)
   (.ref verdict 'bound-attestation-id)
   "marlin-runner-01"
   cedar-decision: 'permit
   cedar-policy-digest: (.ref verdict 'bound-cedar-policy-digest)
   clock-domain: (.ref verdict 'bound-clock-domain)
   execution-time: execution-time
   outcome: 'succeeded
   summary: "Rotated ingress TLS pin cleanly"))

(def hypothesis-audit-verifier-test
  (test-suite "pure POO offline audit archive verifier and custody diff (Slice 87)"
    (test-case "completeness: authentic Slice 86 archive verifies cleanly and is heuristic-invariant"
      (let-values (((nodes seals hyps branches verdict) (%converged-fixture))
                   ((nodes2 seals2 hyps2 branches2 verdict2)
                    (%converged-fixture 999 0 0 100 100 0)))
        (let* ((receipt (%valid-receipt verdict))
               (fenced (redeem-handoff-ticket-fenced
                        '() '() verdict
                        (.ref verdict 'bound-clock-domain) 200 300 receipt))
               (archive
                (build-investigation-audit-archive-bundle
                 (.ref verdict 'bound-envelope-digest) verdict
                 nodes hyps branches '() '() (.ref fenced 'ledger-after) fenced
                 approval-time: 200 expires-at: 300 audit-time: 280
                 evidence-seals: seals verification-time: 280
                 zone1-digest: "sha256:z1-fixed"))
               (archive-perturbed
                (build-investigation-audit-archive-bundle
                 (.ref verdict2 'bound-envelope-digest) verdict2
                 nodes2 hyps2 branches2 '() '() (.ref fenced 'ledger-after) fenced
                 approval-time: 200 expires-at: 300 audit-time: 280
                 evidence-seals: seals2 verification-time: 280
                 zone1-digest: "sha256:z1-fixed"))
               (surface (project-archive-to-claimed-surface archive))
               (report (verify-investigation-audit-archive archive surface))
               (report-perturbed
                (verify-investigation-audit-archive archive-perturbed surface))
               (report-direct (verify-investigation-audit-archive archive archive)))
          (check (claimed-audit-archive-surface? surface) => #t)
          (check (audit-archive-verification-report? report) => #t)
          (check (.ref report 'status) => 'verified-authentic)
          (check (.ref report 'tamper-reasons) => '())
          (check (.ref report 'zone1-zero-drift?) => #t)
          (check (.ref report 'competing-hypotheses-preserved?) => #t)
          (check (.ref report 'zero-authority-verified?) => #t)
          (check (.ref report 'non-authoritative?) => #t)
          (check (.ref report 'action-authorized?) => #f)
          (check (.ref report 'wal-mutated?) => #f)
          (check (.ref report 'report-digest) => (.ref report-perturbed 'report-digest))
          (check (.ref report 'report-digest) => (.ref report-direct 'report-digest))
          ;; POO refine tamper check on report itself fails governance type
          (let ((tampered-report
                 ((.ref report 'refine) (.o (action-authorized? := #t)))))
            (check (audit-archive-verification-report? tampered-report) => #f)))))

    (test-case "adversarial tamper detection rejects every forged field fail-closed"
      (let-values (((nodes seals hyps branches verdict) (%converged-fixture)))
        (let* ((receipt (%valid-receipt verdict))
               (fenced (redeem-handoff-ticket-fenced
                        '() '() verdict
                        (.ref verdict 'bound-clock-domain) 200 300 receipt))
               (archive
                (build-investigation-audit-archive-bundle
                 (.ref verdict 'bound-envelope-digest) verdict
                 nodes hyps branches '() '() (.ref fenced 'ledger-after) fenced
                 approval-time: 200 expires-at: 300 audit-time: 280
                 evidence-seals: seals verification-time: 280
                 zone1-digest: "sha256:z1-fixed"))
               (surface (project-archive-to-claimed-surface archive))
               (r-digest
                (verify-investigation-audit-archive
                 archive ((.ref surface 'refine) (.o (archive-digest := "sha256:forged")))))
               (r-env
                (verify-investigation-audit-archive
                 archive ((.ref surface 'refine) (.o (envelope-digest := "sha256:other-env")))))
               (r-z1
                (verify-investigation-audit-archive
                 archive ((.ref surface 'refine) (.o (zone1-prefix-digest := "sha256:z1-drifted")))))
               (r-life
                (verify-investigation-audit-archive
                 archive ((.ref surface 'refine) (.o (lifecycle-state := 'expired-unredeemed)))))
               (r-ledger
                (verify-investigation-audit-archive
                 archive ((.ref surface 'refine) (.o (redemption-count := 0)))))
               (r-collapse
                (verify-investigation-audit-archive
                 archive ((.ref surface 'refine) (.o (favored-path-collapsed? := #t)))))
               (r-auth
                (verify-investigation-audit-archive
                 archive ((.ref surface 'refine) (.o (action-authorized? := #t)))))
               (r-wal
                (verify-investigation-audit-archive
                 archive ((.ref surface 'refine) (.o (wal-mutated? := #t))))))
          (check (.ref r-digest 'status) => 'tampered-or-drifted)
          (check (if (memq 'archive-digest-mismatch (.ref r-digest 'tamper-reasons)) #t #f) => #t)
          (check (.ref r-env 'status) => 'tampered-or-drifted)
          (check (if (memq 'envelope-digest-mismatch (.ref r-env 'tamper-reasons)) #t #f) => #t)
          (check (.ref r-z1 'status) => 'tampered-or-drifted)
          (check (.ref r-z1 'zone1-zero-drift?) => #f)
          (check (if (memq 'zone1-prefix-drift (.ref r-z1 'tamper-reasons)) #t #f) => #t)
          (check (.ref r-life 'status) => 'tampered-or-drifted)
          (check (if (memq 'lifecycle-state-mismatch (.ref r-life 'tamper-reasons)) #t #f) => #t)
          (check (.ref r-ledger 'status) => 'tampered-or-drifted)
          (check (if (memq 'ledger-count-mismatch (.ref r-ledger 'tamper-reasons)) #t #f) => #t)
          (check (.ref r-collapse 'status) => 'tampered-or-drifted)
          (check (.ref r-collapse 'competing-hypotheses-preserved?) => #f)
          (check (if (memq 'competing-hypothesis-collapsed (.ref r-collapse 'tamper-reasons)) #t #f) => #t)
          (check (.ref r-auth 'status) => 'tampered-or-drifted)
          (check (.ref r-auth 'zero-authority-verified?) => #f)
          (check (if (memq 'authority-escalation-detected (.ref r-auth 'tamper-reasons)) #t #f) => #t)
          (check (.ref r-wal 'status) => 'tampered-or-drifted)
          (check (.ref r-wal 'zero-authority-verified?) => #f)
          (check (if (memq 'authority-escalation-detected (.ref r-wal 'tamper-reasons)) #t #f) => #t))))

    (test-case "cross-session custody diff: identical replay, monotone advance, regression reopen, and rollback divergence"
      (let-values (((nodes seals hyps branches verdict) (%converged-fixture)))
        (let* ((arch-awaiting
                (build-investigation-audit-archive-bundle
                 (.ref verdict 'bound-envelope-digest) verdict
                 nodes hyps branches '() '() '() #f
                 approval-time: 200 expires-at: 300 audit-time: 220
                 evidence-seals: seals verification-time: 220
                 zone1-digest: "sha256:z1-fixed"))
               (receipt (%valid-receipt verdict))
               (fenced (redeem-handoff-ticket-fenced
                        '() '() verdict
                        (.ref verdict 'bound-clock-domain) 200 300 receipt))
               (arch-closed
                (build-investigation-audit-archive-bundle
                 (.ref verdict 'bound-envelope-digest) verdict
                 nodes hyps branches '() '() (.ref fenced 'ledger-after) fenced
                 approval-time: 200 expires-at: 300 audit-time: 280
                 evidence-seals: seals verification-time: 280
                 zone1-digest: "sha256:z1-fixed"))
               (late-mut (agentic-ai-lab-bitemporal-mutation
                          "m-late-ev1" "ev-1" (%mk-axes "m-late-ev1" 105 290)))
               (arch-reopened
                (build-investigation-audit-archive-bundle
                 (.ref verdict 'bound-envelope-digest) verdict
                 nodes hyps branches (list late-mut) '() (.ref fenced 'ledger-after) fenced
                 approval-time: 200 expires-at: 300 audit-time: 295
                 evidence-seals: seals verification-time: 295
                 zone1-digest: "sha256:z1-fixed"))
               (d-same (diff-investigation-audit-archives arch-closed arch-closed))
               (d-advance (diff-investigation-audit-archives arch-awaiting arch-closed))
               (d-reopen (diff-investigation-audit-archives arch-closed arch-reopened))
               (d-rollback (diff-investigation-audit-archives arch-closed arch-awaiting))
               (s-closed (project-archive-to-claimed-surface arch-closed))
               (d-z1-drift
                (diff-investigation-audit-archives
                 s-closed
                 ((.ref s-closed 'refine) (.o (zone1-prefix-digest := "sha256:z1-other")))))
               (d-esc
                (diff-investigation-audit-archives
                 s-closed
                 ((.ref s-closed 'refine) (.o (follow-up-auto-authorized? := #t))))))
          ;; 1. Identical replay
          (check (audit-archive-custody-diff? d-same) => #t)
          (check (.ref d-same 'diff-kind) => 'identical-replay)
          (check (.ref d-same 'divergence-reasons) => '())
          (check (.ref d-same 'redemption-delta) => 0)
          (check (.ref d-same 'revocation-delta) => 0)
          (check (.ref d-same 'zone1-zero-drift?) => #t)
          (check (.ref d-same 'monotone-ledger-counters?) => #t)
          (check (.ref d-same 'non-authoritative?) => #t)
          ;; 2. Monotone lifecycle advance (awaiting -> verified-closed)
          (check (.ref d-advance 'diff-kind) => 'monotone-lifecycle-advance)
          (check (.ref d-advance 'before-lifecycle) => 'awaiting-redemption)
          (check (.ref d-advance 'after-lifecycle) => 'verified-closed)
          (check (.ref d-advance 'redemption-delta) => 1)
          (check (.ref d-advance 'revocation-delta) => 0)
          (check (.ref d-advance 'zone1-zero-drift?) => #t)
          (check (.ref d-advance 'monotone-ledger-counters?) => #t)
          ;; 3. Regression reopened (verified-closed -> reopened-for-regression)
          (check (.ref d-reopen 'diff-kind) => 'regression-reopened)
          (check (.ref d-reopen 'after-lifecycle) => 'reopened-for-regression)
          (check (.ref d-reopen 'divergence-reasons) => '())
          ;; 4. Ledger rollback + non-monotone timestamp -> custody-divergence
          (check (.ref d-rollback 'diff-kind) => 'custody-divergence)
          (check (.ref d-rollback 'monotone-ledger-counters?) => #f)
          (check (if (memq 'redemption-ledger-rollback (.ref d-rollback 'divergence-reasons)) #t #f) => #t)
          (check (if (memq 'non-monotone-audit-timestamp (.ref d-rollback 'divergence-reasons)) #t #f) => #t)
          ;; 5. Zone-1 prefix drift -> custody-divergence
          (check (.ref d-z1-drift 'diff-kind) => 'custody-divergence)
          (check (.ref d-z1-drift 'zone1-zero-drift?) => #f)
          (check (if (memq 'zone1-prefix-drift (.ref d-z1-drift 'divergence-reasons)) #t #f) => #t)
          ;; 6. Authority escalation -> custody-divergence
          (check (.ref d-esc 'diff-kind) => 'custody-divergence)
          (check (if (memq 'authority-escalation-detected (.ref d-esc 'divergence-reasons)) #t #f) => #t)
          ;; 7. JSON serialization preserves inherited non-authoritative fields
          (let ((tbl (object->json-table d-advance)))
            (check (hash-ref tbl "diff_kind") => "monotone-lifecycle-advance")
            (check (hash-ref tbl "action_authorized") => #f)
            (check (hash-ref tbl "wal_mutated") => #f)))))))
