;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Unit tests for Pure POO Signed-Attestation Handoff Ticket Revocation,
;;; TTL Expiry Fence, & Immutable Cross-Session Audit Archive Closure
;;; (`modules/evidence-assessment/hypothesis-audit-archive.ss`,
;;;  Lean 4 Slice 86 / Stage 27).

(import :std/test
        (only-in :clan/poo/object .o .ref)
        (only-in :tao3k/agentic-ai-lab/modules/temporal-causality/time/objects
                 agentic-ai-lab-temporal-instant
                 agentic-ai-lab-temporal-axes)
        (only-in :tao3k/agentic-ai-lab/modules/temporal-causality/time/bitemporal-cone
                 agentic-ai-lab-bitemporal-mutation)
        :tao3k/agentic-ai-lab/modules/evidence-assessment/interface)

(export hypothesis-audit-archive-test)

(def (%mk-axes id vt kt)
  (let ((ev (agentic-ai-lab-temporal-instant
             (string-append id ":vt")
             +default-hypothesis-bitemporal-clock-domain+
             vt "audit-archive-test" 'observed))
        (ig (agentic-ai-lab-temporal-instant
             (string-append id ":kt")
             +default-hypothesis-bitemporal-clock-domain+
             kt "audit-archive-test" 'observed)))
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

(def (%valid-revocation verdict
                        revocation-id: (revocation-id "rev-001")
                        revoker-role: (revoker-role 'signed-attestation)
                        ticket-digest: (ticket-digest #f)
                        envelope-digest: (envelope-digest #f)
                        clock-domain: (clock-domain +default-hypothesis-bitemporal-clock-domain+)
                        revoked-at: (revoked-at 220)
                        reason-code: (reason-code "change-freeze-activated")
                        summary: (summary "Emergency change freeze revoked pending ticket"))
  (make-ticket-revocation-request
   revocation-id
   (or ticket-digest (.ref verdict 'verdict-digest))
   (or envelope-digest (.ref verdict 'bound-envelope-digest))
   "sec-lead@example.org"
   revoker-role: revoker-role
   clock-domain: clock-domain
   revoked-at: revoked-at
   reason-code: reason-code
   signature-ref: "sig:ed25519:rev-001"
   summary: summary))

(def (%valid-receipt verdict
                     receipt-id: (receipt-id "exec-001")
                     execution-time: (execution-time 250)
                     outcome: (outcome 'succeeded))
  (make-external-execution-receipt
   receipt-id
   (.ref verdict 'verdict-digest)
   (.ref verdict 'bound-envelope-digest)
   (.ref verdict 'bound-winning-hypothesis-id)
   (.ref verdict 'bound-target-branch-id)
   (.ref verdict 'bound-attestation-id)
   "marlin-executor@prod"
   executor-role: 'signed-attestation
   cedar-decision: 'permit
   cedar-policy-digest: "sha256:cedar-permit-001"
   clock-domain: +default-hypothesis-bitemporal-clock-domain+
   execution-time: execution-time
   outcome: outcome
   signature-ref: "sig:ed25519:exec-001"
   summary: "Rotated ingress cert pin"))

(def hypothesis-audit-archive-test
  (test-suite "hypothesis-audit-archive"
    (test-case "signed-attestation revocation: fresh commit, idempotent replay, & conflicting duplicate rejection"
      (let-values (((_nodes _seals _hyps _branches verdict) (%converged-fixture)))
        (let* ((req (%valid-revocation verdict))
               (res1 (record-ticket-revocation
                      '() '() verdict +default-hypothesis-bitemporal-clock-domain+ 200 req))
               (rev-ledger1 (.ref res1 'revocation-ledger-after))
               (res-replay (record-ticket-revocation
                            rev-ledger1 '() verdict +default-hypothesis-bitemporal-clock-domain+ 200 req))
               (req-conflict (%valid-revocation verdict revocation-id: "rev-002" revoked-at: 230))
               (res-conflict (record-ticket-revocation
                              rev-ledger1 '() verdict +default-hypothesis-bitemporal-clock-domain+ 200 req-conflict)))
          (check (ticket-revocation-result? res1) => #t)
          (check (.ref res1 'status) => 'revoked)
          (check (.ref res1 'changed?) => #t)
          (check (length rev-ledger1) => 1)
          (check (.ref res1 'non-authoritative?) => #t)
          (check (.ref res1 'follow-up-action-authorized?) => #f)
          (check (.ref res1 'prior-redemption-erased?) => #f)
          ;; Exact idempotent replay
          (check (.ref res-replay 'status) => 'idempotent-replay)
          (check (.ref res-replay 'changed?) => #f)
          (check (length (.ref res-replay 'revocation-ledger-after)) => 1)
          ;; Conflicting duplicate revocation fails closed
          (check (.ref res-conflict 'status) => 'rejected)
          (check (.ref res-conflict 'rejection-reasons) => '(conflicting-duplicate-revocation))
          (check (.ref res-conflict 'changed?) => #f)
          (check (length (.ref res-conflict 'revocation-ledger-after)) => 1))))

    (test-case "revocation enforces all 8 fail-closed boundary guards including peer floor & non-retroactivity"
      (let-values (((_nodes _seals _hyps _branches verdict) (%converged-fixture)))
        (let* ((not-ready
                ((.ref verdict 'refine)
                 (.o (status := 'rejected)
                     (rejection-reasons := '(cedar-not-permitted))
                     (bound-envelope-digest := "")
                     (bound-winning-hypothesis-id := "")
                     (bound-target-branch-id := "")
                     (bound-attestation-id := ""))))
               (r-not-ready (record-ticket-revocation
                             '() '() not-ready +default-hypothesis-bitemporal-clock-domain+ 200
                             (%valid-revocation verdict)))
               (r-peer (record-ticket-revocation
                        '() '() verdict +default-hypothesis-bitemporal-clock-domain+ 200
                        (%valid-revocation verdict revoker-role: 'observed-fact)))
               (r-model (record-ticket-revocation
                         '() '() verdict +default-hypothesis-bitemporal-clock-domain+ 200
                         (%valid-revocation verdict revoker-role: 'model-proposal)))
               (r-env (record-ticket-revocation
                       '() '() verdict +default-hypothesis-bitemporal-clock-domain+ 200
                       (%valid-revocation verdict envelope-digest: "sha256:wrong-env")))
               (r-ticket (record-ticket-revocation
                          '() '() verdict +default-hypothesis-bitemporal-clock-domain+ 200
                          (%valid-revocation verdict ticket-digest: "sha256:wrong-ticket")))
               (r-clock (record-ticket-revocation
                         '() '() verdict +default-hypothesis-bitemporal-clock-domain+ 200
                         (%valid-revocation verdict clock-domain: "clock:foreign")))
               (r-early (record-ticket-revocation
                         '() '() verdict +default-hypothesis-bitemporal-clock-domain+ 200
                         (%valid-revocation verdict revoked-at: 199)))
               ;; Already redeemed ticket cannot be retroactively revoked
               (rec (%valid-receipt verdict))
               (red (redeem-handoff-ticket
                     '() verdict rec
                     sealed-clock-domain: +default-hypothesis-bitemporal-clock-domain+
                     approval-time: 200))
               (r-already (record-ticket-revocation
                           '() (.ref red 'ledger-after) verdict
                           +default-hypothesis-bitemporal-clock-domain+ 200
                           (%valid-revocation verdict))))
          (check (memq 'verdict-not-handoff-ready (.ref r-not-ready 'rejection-reasons)) ? pair?)
          (check (memq 'below-signed-attestation-floor (.ref r-peer 'rejection-reasons)) ? pair?)
          (check (memq 'below-signed-attestation-floor (.ref r-model 'rejection-reasons)) ? pair?)
          (check (memq 'envelope-digest-mismatch (.ref r-env 'rejection-reasons)) ? pair?)
          (check (memq 'ticket-digest-mismatch (.ref r-ticket 'rejection-reasons)) ? pair?)
          (check (memq 'clock-domain-mismatch (.ref r-clock 'rejection-reasons)) ? pair?)
          (check (memq 'non-monotone-revocation-time (.ref r-early 'rejection-reasons)) ? pair?)
          (check (.ref r-already 'status) => 'rejected)
          (check (.ref r-already 'rejection-reasons) => '(already-redeemed))
          (check (.ref r-already 'redemption-ledger-count) => 1)
          (check (.ref r-already 'prior-redemption-erased?) => #f))))

    (test-case "fenced redemption enforces revocation fence, invalid expiry window, & TTL expiry"
      (let-values (((_nodes _seals _hyps _branches verdict) (%converged-fixture)))
        (let* ((rec-ok (%valid-receipt verdict execution-time: 250))
               (rec-expired (%valid-receipt verdict execution-time: 301))
               (rev (record-ticket-revocation
                     '() '() verdict +default-hypothesis-bitemporal-clock-domain+ 200
                     (%valid-revocation verdict)))
               (f-revoked (redeem-handoff-ticket-fenced
                           (.ref rev 'revocation-ledger-after) '() verdict
                           +default-hypothesis-bitemporal-clock-domain+ 200 300 rec-ok))
               (f-bad-win (redeem-handoff-ticket-fenced
                           '() '() verdict
                           +default-hypothesis-bitemporal-clock-domain+ 200 150 rec-ok))
               (f-expired (redeem-handoff-ticket-fenced
                           '() '() verdict
                           +default-hypothesis-bitemporal-clock-domain+ 200 300 rec-expired))
               (f-ok (redeem-handoff-ticket-fenced
                      '() '() verdict
                      +default-hypothesis-bitemporal-clock-domain+ 200 300 rec-ok)))
          (check (fenced-ticket-redemption-result? f-revoked) => #t)
          (check (.ref f-revoked 'status) => 'rejected)
          (check (memq 'ticket-revoked (.ref f-revoked 'rejection-reasons)) ? pair?)
          (check (.ref f-revoked 'changed?) => #f)
          (check (memq 'invalid-expiry-window (.ref f-bad-win 'rejection-reasons)) ? pair?)
          (check (memq 'ticket-expired (.ref f-expired 'rejection-reasons)) ? pair?)
          (check (fenced-ticket-redemption-result? f-ok) => #t)
          (check (.ref f-ok 'status) => 'redeemed)
          (check (.ref f-ok 'changed?) => #t)
          (check (.ref f-ok 'non-authoritative?) => #t))))

    (test-case "audit archive seals lifecycle states, heuristic invariance, Zone-1 zero-drift & zero authority"
      (let-values (((nodes1 seals1 hyps1 branches1 verdict1) (%converged-fixture 0 10 9 99 4 50))
                   ((nodes2 seals2 hyps2 branches2 verdict2) (%converged-fixture 99 1 0 100 77 3)))
        (let* ((z1 "sha256:zone1-stable-prefix-001")
               (rec (%valid-receipt verdict1 execution-time: 250))
               (f-ok (redeem-handoff-ticket-fenced
                      '() '() verdict1 +default-hypothesis-bitemporal-clock-domain+ 200 300 rec))
               (rev (record-ticket-revocation
                     '() '() verdict1 +default-hypothesis-bitemporal-clock-domain+ 200
                     (%valid-revocation verdict1)))
               ;; 1. verified-closed & heuristic invariance
               (arch1 (build-investigation-audit-archive-bundle
                       (.ref verdict1 'bound-envelope-digest) verdict1
                       nodes1 hyps1 branches1 '() '() (.ref f-ok 'ledger-after) f-ok
                       approval-time: 200 expires-at: 300 audit-time: 280
                       evidence-seals: seals1 verification-time: 270 zone1-digest: z1))
               (arch2 (build-investigation-audit-archive-bundle
                       (.ref verdict2 'bound-envelope-digest) verdict2
                       nodes2 hyps2 branches2 '() '() (.ref f-ok 'ledger-after) f-ok
                       approval-time: 200 expires-at: 300 audit-time: 280
                       evidence-seals: seals2 verification-time: 270 zone1-digest: z1))
               ;; 2. revoked-before-redemption
               (arch-rev (build-investigation-audit-archive-bundle
                          (.ref verdict1 'bound-envelope-digest) verdict1
                          nodes1 hyps1 branches1 '() (.ref rev 'revocation-ledger-after) '() #f
                          approval-time: 200 expires-at: 300 audit-time: 240
                          evidence-seals: seals1 verification-time: 240 zone1-digest: z1))
               ;; 3. expired-unredeemed
               (arch-exp (build-investigation-audit-archive-bundle
                          (.ref verdict1 'bound-envelope-digest) verdict1
                          nodes1 hyps1 branches1 '() '() '() #f
                          approval-time: 200 expires-at: 300 audit-time: 301
                          evidence-seals: seals1 verification-time: 301 zone1-digest: z1))
               ;; 4. reopened-for-regression via post-execution winning evidence retraction
               (m-retract (agentic-ai-lab-bitemporal-mutation
                           "mut-retract-ev1" "ev-1" (%mk-axes "mut-retract-ev1" 260 265)))
               (arch-reopen (build-investigation-audit-archive-bundle
                             (.ref verdict1 'bound-envelope-digest) verdict1
                             nodes1 hyps1 branches1 (list m-retract)
                             '() (.ref f-ok 'ledger-after) f-ok
                             approval-time: 200 expires-at: 300 audit-time: 280
                             evidence-seals: seals1 verification-time: 270 zone1-digest: z1))
               ;; 5. POO incremental refine tamper check
               (tampered ((.ref arch1 'refine) (.o (follow-up-auto-authorized? := #t)))))
          (check (investigation-audit-archive-bundle? arch1) => #t)
          (check (.ref arch1 'lifecycle-state) => 'verified-closed)
          (check (.ref arch1 'competing-hypothesis-count) => 3)
          (check (.ref arch1 'zone1-prefix-digest) => z1)
          (check (.ref arch1 'non-authoritative?) => #t)
          (check (.ref arch1 'wal-mutated?) => #f)
          (check (.ref arch1 'action-authorized?) => #f)
          (check (.ref arch1 'follow-up-auto-authorized?) => #f)
          (check (.ref arch1 'archive-digest) => (.ref arch2 'archive-digest))
          (check (.ref arch-rev 'lifecycle-state) => 'revoked-before-redemption)
          (check (.ref arch-exp 'lifecycle-state) => 'expired-unredeemed)
          (check (.ref arch-reopen 'lifecycle-state) => 'reopened-for-regression)
          (check (.ref arch-reopen 'verification-status) => 'regression-reopen-required)
          (check (investigation-audit-archive-bundle? tampered) => #f)
          (check (hash-table? (object->json-table arch1)) => #t))))))
