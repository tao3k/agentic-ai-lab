;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Unit tests for Pure POO Idempotent One-Shot External Handoff Ticket
;;; Redemption & Post-Execution Non-Collapsing Bitemporal Verification Closure
;;; (`modules/evidence-assessment/hypothesis-handoff-redemption.ss`,
;;;  Lean 4 Slice 85 / Stage 26).

(import :std/test
        (only-in :clan/poo/object .o .ref)
        (only-in :tao3k/agentic-ai-lab/modules/temporal-causality/time/objects
                 agentic-ai-lab-temporal-instant
                 agentic-ai-lab-temporal-axes)
        (only-in :tao3k/agentic-ai-lab/modules/temporal-causality/time/bitemporal-cone
                 agentic-ai-lab-bitemporal-mutation)
        :tao3k/agentic-ai-lab/modules/evidence-assessment/interface)

(export hypothesis-handoff-redemption-test)

(def (%mk-axes id vt kt)
  (let ((ev (agentic-ai-lab-temporal-instant
             (string-append id ":vt")
             +default-hypothesis-bitemporal-clock-domain+
             vt "handoff-redemption-test" 'observed))
        (ig (agentic-ai-lab-temporal-instant
             (string-append id ":kt")
             +default-hypothesis-bitemporal-clock-domain+
             kt "handoff-redemption-test" 'observed)))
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

(def (%valid-receipt verdict
                     (receipt-id "rec-001")
                     executor-role: (executor-role 'signed-attestation)
                     cedar-decision: (cedar-decision 'permit)
                     ticket-digest: (ticket-digest #f)
                     envelope-digest: (envelope-digest #f)
                     winning-hypothesis-id: (winning-hypothesis-id #f)
                     target-branch-id: (target-branch-id #f)
                     attestation-id: (attestation-id #f)
                     clock-domain: (clock-domain +default-hypothesis-bitemporal-clock-domain+)
                     execution-time: (execution-time 250)
                     outcome: (outcome 'succeeded)
                     summary: (summary "Rotated ingress cert pin cleanly"))
  (make-external-execution-receipt
   receipt-id
   (or ticket-digest (.ref verdict 'verdict-digest))
   (or envelope-digest (.ref verdict 'bound-envelope-digest))
   (or winning-hypothesis-id (.ref verdict 'bound-winning-hypothesis-id))
   (or target-branch-id (.ref verdict 'bound-target-branch-id))
   (or attestation-id (.ref verdict 'bound-attestation-id))
   "marlin-executor-01"
   executor-role: executor-role
   cedar-decision: cedar-decision
   cedar-policy-digest: "sha256:cedar-permit-001"
   clock-domain: clock-domain
   execution-time: execution-time
   outcome: outcome
   signature-ref: "sig:ed25519:marlin-01"
   summary: summary))

(def hypothesis-handoff-redemption-test
  (test-suite "hypothesis-handoff-redemption (Lean 4 Slice 85 / Stage 26)"

    (test-case "Fresh redemption, exact idempotent replay, and conflicting duplicate anti-replay"
      (let-values (((nodes seals hyps branches verdict) (%converged-fixture)))
        (let* ((rec1 (%valid-receipt verdict "rec-001" execution-time: 250))
               (res1 (redeem-handoff-ticket '() verdict rec1 approval-time: 200)))
          (check (ticket-redemption-result? res1) => #t)
          (check (.ref res1 'status) => 'redeemed)
          (check (.ref res1 'rejection-reasons) => '())
          (check (.ref res1 'changed?) => #t)
          (check (.ref res1 'ledger-before-count) => 0)
          (check (.ref res1 'ledger-after-count) => 1)
          (check (.ref res1 'non-authoritative?) => #t)
          (check (.ref res1 'follow-up-action-authorized?) => #f)
          (check (.ref res1 'retroactive-hypothesis-authenticated?) => #f)
          (check (.ref res1 'runtime-executed?) => #f)
          ;; Exact idempotent retry with identical receipt
          (let* ((ledger1 (.ref res1 'ledger-after))
                 (res-idem (redeem-handoff-ticket ledger1 verdict rec1 approval-time: 200)))
            (check (ticket-redemption-result? res-idem) => #t)
            (check (.ref res-idem 'status) => 'idempotent-replay)
            (check (.ref res-idem 'changed?) => #f)
            (check (.ref res-idem 'ledger-before-count) => 1)
            (check (.ref res-idem 'ledger-after-count) => 1)
            (check (.ref (.ref res-idem 'redeemed-entry) 'receipt-id) => "rec-001"))
          ;; Conflicting replay on same ticketDigest with different receiptDigest fails closed
          (let* ((ledger1 (.ref res1 'ledger-after))
                 (rec-forged (%valid-receipt verdict "rec-002-replay" execution-time: 260))
                 (res-replay (redeem-handoff-ticket ledger1 verdict rec-forged approval-time: 200)))
            (check (ticket-redemption-result? res-replay) => #t)
            (check (.ref res-replay 'status) => 'rejected)
            (check (.ref res-replay 'changed?) => #f)
            (check (.ref res-replay 'ledger-after-count) => 1)
            (check (.ref res-replay 'redeemed-entry) => #f)
            (check (if (memq 'duplicate-ticket-replay (.ref res-replay 'rejection-reasons)) #t #f) => #t)))))

    (test-case "All adversarial redemption boundary guards fail closed with zero ledger mutation"
      (let-values (((nodes seals hyps branches verdict) (%converged-fixture)))
        (let ((rejected-verdict
               (.o (:: @ ExternalHandoffVerdict.)
                   (status := 'rejected)
                   (rejection-reasons := '(cedar-not-permitted))
                   (bound-envelope-digest := "")
                   (bound-winning-hypothesis-id := "")
                   (bound-target-branch-id := "")
                   (bound-attestation-id := "")
                   (bound-clock-domain := +default-hypothesis-bitemporal-clock-domain+)
                   (verdict-digest := "sha256:ticket-rejected"))))
          ;; 1. Non-ready verdict
          (let ((r (redeem-handoff-ticket '() rejected-verdict
                     (%valid-receipt verdict "rec-nr" ticket-digest: "sha256:ticket-rejected")
                     approval-time: 200)))
            (check (.ref r 'status) => 'rejected)
            (check (if (memq 'verdict-not-handoff-ready (.ref r 'rejection-reasons)) #t #f) => #t))
          ;; 2. Ticket digest mismatch
          (let ((r (redeem-handoff-ticket '() verdict
                     (%valid-receipt verdict "rec-td" ticket-digest: "sha256:wrong-ticket")
                     approval-time: 200)))
            (check (.ref r 'status) => 'rejected)
            (check (if (memq 'ticket-digest-mismatch (.ref r 'rejection-reasons)) #t #f) => #t))
          ;; 3. Peer observed-fact role rejected (< signed-attestation rank 3)
          (let ((r (redeem-handoff-ticket '() verdict
                     (%valid-receipt verdict "rec-peer" executor-role: 'observed-fact)
                     approval-time: 200)))
            (check (.ref r 'status) => 'rejected)
            (check (if (memq 'below-signed-attestation-floor (.ref r 'rejection-reasons)) #t #f) => #t))
          ;; 4. Cedar non-permit rejected
          (let ((r (redeem-handoff-ticket '() verdict
                     (%valid-receipt verdict "rec-deny" cedar-decision: 'deny)
                     approval-time: 200)))
            (check (.ref r 'status) => 'rejected)
            (check (if (memq 'cedar-not-permitted (.ref r 'rejection-reasons)) #t #f) => #t))
          ;; 5. Envelope digest mismatch
          (let ((r (redeem-handoff-ticket '() verdict
                     (%valid-receipt verdict "rec-env" envelope-digest: "sha256:wrong-env")
                     approval-time: 200)))
            (check (.ref r 'status) => 'rejected)
            (check (if (memq 'envelope-digest-mismatch (.ref r 'rejection-reasons)) #t #f) => #t))
          ;; 6. Winning hypothesis mismatch
          (let ((r (redeem-handoff-ticket '() verdict
                     (%valid-receipt verdict "rec-win" winning-hypothesis-id: "H-jwks-drift")
                     approval-time: 200)))
            (check (.ref r 'status) => 'rejected)
            (check (if (memq 'winning-hypothesis-mismatch (.ref r 'rejection-reasons)) #t #f) => #t))
          ;; 7. Target branch mismatch
          (let ((r (redeem-handoff-ticket '() verdict
                     (%valid-receipt verdict "rec-br" target-branch-id: "B-other")
                     approval-time: 200)))
            (check (.ref r 'status) => 'rejected)
            (check (if (memq 'target-branch-mismatch (.ref r 'rejection-reasons)) #t #f) => #t))
          ;; 8. Attestation mismatch
          (let ((r (redeem-handoff-ticket '() verdict
                     (%valid-receipt verdict "rec-att" attestation-id: "att-forged")
                     approval-time: 200)))
            (check (.ref r 'status) => 'rejected)
            (check (if (memq 'attestation-id-mismatch (.ref r 'rejection-reasons)) #t #f) => #t))
          ;; 9. Clock domain mismatch
          (let ((r (redeem-handoff-ticket '() verdict
                     (%valid-receipt verdict "rec-clk" clock-domain: "foreign-clock")
                     approval-time: 200)))
            (check (.ref r 'status) => 'rejected)
            (check (if (memq 'clock-domain-mismatch (.ref r 'rejection-reasons)) #t #f) => #t))
          ;; 10. Non-monotone execution time (< approval-time)
          (let ((r (redeem-handoff-ticket '() verdict
                     (%valid-receipt verdict "rec-time" execution-time: 150)
                     approval-time: 200)))
            (check (.ref r 'status) => 'rejected)
            (check (if (memq 'non-monotone-execution-time (.ref r 'rejection-reasons)) #t #f) => #t)))))

    (test-case "Post-execution verification closure: verified-stable, heuristic invariance, and fail-closed regression reopen"
      (let-values (((nodes seals hyps branches verdict) (%converged-fixture 0 10 9 99 4 50))
                   ((nodes-p seals-p hyps-p branches-p verdict-p) (%converged-fixture 99 0 0 100 77 1)))
        (let* ((rec-ok (%valid-receipt verdict "rec-ok" execution-time: 250 outcome: 'succeeded))
               (red-ok (redeem-handoff-ticket '() verdict rec-ok approval-time: 200))
               (clos-ok
                (build-post-execution-verification-closure
                 (.ref verdict 'bound-envelope-digest) nodes hyps branches '() red-ok
                 evidence-seals: seals verification-time: 300 zone1-digest: "sha256:zone1-fixed"))
               (clos-perturbed
                (build-post-execution-verification-closure
                 (.ref verdict-p 'bound-envelope-digest) nodes-p hyps-p branches-p '() red-ok
                 evidence-seals: seals-p verification-time: 300 zone1-digest: "sha256:zone1-fixed")))
          ;; Verified stable, non-collapsing, Zone-1 preserved, heuristic-invariant, non-authoritative
          (check (post-execution-verification-closure? clos-ok) => #t)
          (check (.ref clos-ok 'status) => 'verified-stable)
          (check (.ref clos-ok 'reopen-reasons) => '())
          (check (.ref clos-ok 'post-surviving-hypothesis-ids) => '("H-cert-pin"))
          (check (.ref clos-ok 'competing-hypothesis-count) => 3)
          (check (.ref clos-ok 'open-question-count) => 3)
          (check (.ref clos-ok 'post-verification-zone1-digest) => "sha256:zone1-fixed")
          (check (.ref clos-ok 'closure-digest) => (.ref clos-perturbed 'closure-digest))
          (check (.ref clos-ok 'non-authoritative?) => #t)
          (check (.ref clos-ok 'follow-up-auto-authorized?) => #f)
          (check (.ref clos-ok 'retroactive-hypothesis-authenticated?) => #f)
          (check (.ref clos-ok 'wal-mutated?) => #f)
          ;; Failed external execution forces regression-reopen-required
          (let* ((rec-fail (%valid-receipt verdict "rec-fail" execution-time: 250 outcome: 'rolled-back))
                 (red-fail (redeem-handoff-ticket '() verdict rec-fail approval-time: 200))
                 (clos-fail
                  (build-post-execution-verification-closure
                   (.ref verdict 'bound-envelope-digest) nodes hyps branches '() red-fail
                   evidence-seals: seals verification-time: 300 zone1-digest: "sha256:zone1-fixed")))
            (check (.ref clos-fail 'status) => 'regression-reopen-required)
            (check (if (memq 'execution-not-succeeded (.ref clos-fail 'reopen-reasons)) #t #f) => #t))
          ;; Non-monotone verification time (< execution-time) forces reopen
          (let ((clos-time
                 (build-post-execution-verification-closure
                  (.ref verdict 'bound-envelope-digest) nodes hyps branches '() red-ok
                  evidence-seals: seals verification-time: 240 zone1-digest: "sha256:zone1-fixed")))
            (check (.ref clos-time 'status) => 'regression-reopen-required)
            (check (if (memq 'non-monotone-verification-time (.ref clos-time 'reopen-reasons)) #t #f) => #t))
          ;; Post-execution bitemporal retraction of ev-1 invalidates winning hypothesis -> reopen!
          (let* ((retract-ev1
                  (agentic-ai-lab-bitemporal-mutation
                   "mut-post-retract-ev1" "ev-1" (%mk-axes "mut-ev1" 90 260)))
                 (clos-contra
                  (build-post-execution-verification-closure
                   (.ref verdict 'bound-envelope-digest) nodes hyps branches (list retract-ev1) red-ok
                   evidence-seals: seals verification-time: 300 zone1-digest: "sha256:zone1-fixed")))
            (check (.ref clos-contra 'status) => 'regression-reopen-required)
            (check (if (memq 'winning-hypothesis-contradicted (.ref clos-contra 'reopen-reasons)) #t #f) => #t)
            (check (.ref clos-contra 'competing-hypothesis-count) => 3))
          ;; Post-execution retraction of ev-elim-2 resurrects H-jwks-drift -> reopen!
          (let* ((retract-elim2
                  (agentic-ai-lab-bitemporal-mutation
                   "mut-post-retract-elim2" "ev-elim-2" (%mk-axes "mut-elim2" 90 260)))
                 (clos-resurrect
                  (build-post-execution-verification-closure
                   (.ref verdict 'bound-envelope-digest) nodes hyps branches (list retract-elim2) red-ok
                   evidence-seals: seals verification-time: 300 zone1-digest: "sha256:zone1-fixed")))
            (check (.ref clos-resurrect 'status) => 'regression-reopen-required)
            (check (if (memq 'competing-hypothesis-resurrected (.ref clos-resurrect 'reopen-reasons)) #t #f) => #t)
            (check (.ref clos-resurrect 'post-surviving-hypothesis-ids) => '("H-cert-pin" "H-jwks-drift")))
          ;; Unresolved post-execution conflict -> reopen!
          (let ((clos-conf
                 (build-post-execution-verification-closure
                  (.ref verdict 'bound-envelope-digest) nodes hyps branches '() red-ok
                  evidence-seals: seals verification-time: 300
                  has-unresolved-post-conflict?: #t)))
            (check (.ref clos-conf 'status) => 'regression-reopen-required)
            (check (if (memq 'unresolved-post-execution-conflict (.ref clos-conf 'reopen-reasons)) #t #f) => #t))
          ;; Missing redemption -> awaiting-redemption
          (let ((clos-wait
                 (build-post-execution-verification-closure
                  (.ref verdict 'bound-envelope-digest) nodes hyps branches '() #f
                  evidence-seals: seals verification-time: 300)))
            (check (.ref clos-wait 'status) => 'awaiting-redemption)
            (check (.ref clos-wait 'reopen-reasons) => '(redemption-not-completed)))
          ;; POO true incremental inheritance: refine extends json-alist and catches tampered authority
          (let* ((extended ((.ref clos-ok 'refine)
                            (.o (json-alist (sup) (cons (cons "post_audit_tag" "sre-ok") (sup))))))
                 (ext-tbl (object->json-table extended))
                 (tampered ((.ref clos-ok 'refine) (.o follow-up-auto-authorized?: #t))))
            (check (hash-ref ext-tbl "post_audit_tag" #f) => "sre-ok")
            (check (hash-ref ext-tbl "status" #f) => "verified-stable")
            (check (.ref tampered 'non-authoritative?) => #f)
            (check (post-execution-verification-closure? tampered) => #f)))))))
