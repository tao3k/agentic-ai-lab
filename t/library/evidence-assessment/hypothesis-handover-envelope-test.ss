;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Unit tests for Pure POO Converged Investigation Handover Envelope &
;;; External Signed-Attestation / Cedar Approval Boundary
;;; (`modules/evidence-assessment/hypothesis-handover-envelope.ss`,
;;;  Lean 4 Slice 84 / Stage 25).

(import :std/test
        (only-in :clan/poo/object .o .ref)
        (only-in :tao3k/agentic-ai-lab/modules/temporal-causality/time/objects
                 agentic-ai-lab-temporal-instant
                 agentic-ai-lab-temporal-axes)
        (only-in :tao3k/agentic-ai-lab/modules/temporal-causality/time/bitemporal-cone
                 agentic-ai-lab-bitemporal-mutation)
        :tao3k/agentic-ai-lab/modules/evidence-assessment/interface)

(export hypothesis-handover-envelope-test)

(def (%mk-axes id vt kt)
  (let ((ev (agentic-ai-lab-temporal-instant
             (string-append id ":vt")
             +default-hypothesis-bitemporal-clock-domain+
             vt "handover-envelope-test" 'observed))
        (ig (agentic-ai-lab-temporal-instant
             (string-append id ":kt")
             +default-hypothesis-bitemporal-clock-domain+
             kt "handover-envelope-test" 'observed)))
    (agentic-ai-lab-temporal-axes id ev ig #f)))

(def (%base-fixture (missing-h1 0) (fit-h1 10) (missing-h2 9) (fit-h2 99)
                    (missing-h3 4) (fit-h3 50))
  (let* ((e1 (make-evidence-lineage-node "ev-1" strong?: #t fresh?: #t retracted?: #f))
         (e2 (make-evidence-lineage-node "ev-2" strong?: #t fresh?: #t retracted?: #f))
         (e3 (make-evidence-lineage-node "ev-3" strong?: #t fresh?: #t retracted?: #f))
         (s1 (make-evidence-bitemporal-seal "ev-1" subject-identity: "ev-1"
                                            sealed-valid-time: 100 sealed-knowledge-time: 100))
         (s2 (make-evidence-bitemporal-seal "ev-2" subject-identity: "ev-2"
                                            sealed-valid-time: 100 sealed-knowledge-time: 100))
         (s3 (make-evidence-bitemporal-seal "ev-3" subject-identity: "ev-3"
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
              open-questions: '("Q-jwks-ttl")
              missing-claim-count: missing-h2
              model-fit-score: fit-h2))
         (h3 (make-competing-hypothesis-spec
              "H-mtls-revoked" "Client mTLS leaf revoked by intermediate CA"
              supporting-evidence-ids: '("ev-3")
              open-questions: '("Q-crl-sync")
              missing-claim-count: missing-h3
              model-fit-score: fit-h3))
         (b-tls (make-hypothesis-branch-proposal-spec
                 "br-1-tls" "Inspect ingress TLS SAN read-only"
                 branch-kind: 'read-discriminator
                 evidence-refs: '("ev-1")
                 predicted-observations: '(("H-cert-pin" . "san-mismatch")
                                           ("H-jwks-drift" . "san-ok")
                                           ("H-mtls-revoked" . "san-ok"))))
         (b-jwks (make-hypothesis-branch-proposal-spec
                  "br-2-jwks" "Inspect auth proxy JWKS kid read-only"
                  branch-kind: 'read-discriminator
                  evidence-refs: '("ev-2")
                  predicted-observations: '(("H-cert-pin" . "kid-ok")
                                            ("H-jwks-drift" . "kid-stale")
                                            ("H-mtls-revoked" . "kid-ok"))))
         (b-rotate (make-hypothesis-branch-proposal-spec
                    "br-9-rotate-cert" "Rotate ingress TLS certificate pin"
                    branch-kind: 'destructive-remediation
                    evidence-refs: '("ev-1")
                    predicted-observations: '(("H-cert-pin" . "recovered")
                                              ("H-jwks-drift" . "broken")
                                              ("H-mtls-revoked" . "broken"))
                    cell-impacts: '(("H-cert-pin" . benign-observation)
                                    ("H-jwks-drift" . destructive-under-alternative)
                                    ("H-mtls-revoked" . destructive-under-alternative))))
         (b-flush (make-hypothesis-branch-proposal-spec
                   "br-9-flush-jwks" "Flush auth proxy JWKS cache"
                   branch-kind: 'destructive-remediation
                   evidence-refs: '("ev-2")
                   predicted-observations: '(("H-cert-pin" . "broken")
                                             ("H-jwks-drift" . "recovered")
                                             ("H-mtls-revoked" . "broken"))
                   cell-impacts: '(("H-cert-pin" . destructive-under-alternative)
                                   ("H-jwks-drift" . benign-observation)
                                   ("H-mtls-revoked" . destructive-under-alternative)))))
    (values (list h1 h2 h3)
            (list b-tls b-jwks b-rotate b-flush)
            (list e1 e2 e3)
            (list s1 s2 s3))))

(def hypothesis-handover-envelope-test
  (test-suite "hypothesis-handover-envelope-test"

    (test-case "converged cursor seals ready-for-approval envelope preserving all hypotheses & non-authority"
      (let-values (((hyps branches nodes seals) (%base-fixture)))
        (let* ((plan (plan-bounded-read-discriminator-tree
                      hypotheses: hyps branches: branches
                      evidence-nodes: nodes evidence-seals: seals
                      journal-mutations: '()
                      query-valid-time: 100 query-knowledge-time: 100
                      max-depth: 2))
               (obs1 (make-discriminator-observation
                      "obs-1" "br-1-tls" "ev-1" "san-ok"
                      proposer-role: 'observed-fact
                      observed-valid-time: 100 observed-knowledge-time: 101))
               (obs2 (make-discriminator-observation
                      "obs-2" "br-2-jwks" "ev-2" "kid-stale"
                      proposer-role: 'observed-fact
                      observed-valid-time: 100 observed-knowledge-time: 102))
               (cur-on-track (advance-bounded-decision-tree-cursor
                              prior-plan: plan hypotheses: hyps branches: branches
                              evidence-nodes: nodes evidence-seals: seals
                              journal-mutations: '()
                              query-valid-time: 100 query-knowledge-time: 101
                              observations: (list obs1)))
               (cur-conv (advance-bounded-decision-tree-cursor
                          prior-plan: plan hypotheses: hyps branches: branches
                          evidence-nodes: nodes evidence-seals: seals
                          journal-mutations: '()
                          query-valid-time: 100 query-knowledge-time: 102
                          observations: (list obs1 obs2)))
               (env-not-ready (build-converged-handover-envelope
                               cursor-result: cur-on-track
                               hypotheses: hyps branches: branches
                               evidence-nodes: nodes evidence-seals: seals
                               journal-mutations: '()
                               query-valid-time: 100 query-knowledge-time: 101))
               (env (build-converged-handover-envelope
                     cursor-result: cur-conv
                     hypotheses: hyps branches: branches
                     evidence-nodes: nodes evidence-seals: seals
                     journal-mutations: '()
                     query-valid-time: 100 query-knowledge-time: 102)))
          ;; Unconverged cursor fails closed
          (check (investigation-handover-envelope? env-not-ready) => #t)
          (check (.ref env-not-ready 'status) => 'not-converged)
          (check (.ref env-not-ready 'winning-hypothesis-id) => "")
          (check (if (memq 'cursor-not-converged (.ref env-not-ready 'not-ready-reasons)) #t #f) => #t)
          (check (if (memq 'surviving-not-unique (.ref env-not-ready 'not-ready-reasons)) #t #f) => #t)
          ;; Converged cursor seals ready-for-approval envelope
          (check (investigation-handover-envelope? env) => #t)
          (check (.ref env 'status) => 'ready-for-approval)
          (check (.ref env 'not-ready-reasons) => '())
          (check (.ref env 'winning-hypothesis-id) => "H-jwks-drift")
          (check (.ref env 'surviving-hypothesis-ids) => '("H-jwks-drift"))
          (check (.ref env 'competing-hypothesis-count) => 3)
          (check (length (.ref env 'competing-hypothesis-summaries)) => 3)
          (check (.ref env 'open-question-count) => 3)
          (check (length (.ref env 'candidate-proposals)) => 2)
          (check (map (lambda (p) (.ref p 'branch-id)) (.ref env 'candidate-proposals))
                 => '("br-9-flush-jwks" "br-9-rotate-cert"))
          ;; Strict non-authority & zero execution
          (check (.ref env 'favored-path-collapsed?) => #f)
          (check (.ref env 'wal-mutated?) => #f)
          (check (.ref env 'authenticates-evidence?) => #f)
          (check (.ref env 'establishes-attribution?) => #f)
          (check (.ref env 'grants-tool-execution?) => #f)
          (check (.ref env 'authorizes-effect?) => #f)
          (check (.ref env 'runtime-executed?) => #f)
          (check (.ref env 'action-authorized?) => #f)
          (check (.ref env 'destructive-auto-authorized?) => #f))))

    (test-case "handover envelope is bit-for-bit invariant to heuristic scores"
      (let-values (((hyps1 branches1 nodes1 seals1) (%base-fixture 0 10 9 99 4 50))
                   ((hyps2 branches2 nodes2 seals2) (%base-fixture 77 1 0 3 88 2)))
        (let* ((obs1 (make-discriminator-observation
                      "obs-1" "br-1-tls" "ev-1" "san-ok"
                      proposer-role: 'observed-fact
                      observed-valid-time: 100 observed-knowledge-time: 101))
               (obs2 (make-discriminator-observation
                      "obs-2" "br-2-jwks" "ev-2" "kid-stale"
                      proposer-role: 'observed-fact
                      observed-valid-time: 100 observed-knowledge-time: 102))
               (plan1 (plan-bounded-read-discriminator-tree
                       hypotheses: hyps1 branches: branches1
                       evidence-nodes: nodes1 evidence-seals: seals1
                       journal-mutations: '()
                       query-valid-time: 100 query-knowledge-time: 100 max-depth: 2))
               (plan2 (plan-bounded-read-discriminator-tree
                       hypotheses: hyps2 branches: branches2
                       evidence-nodes: nodes2 evidence-seals: seals2
                       journal-mutations: '()
                       query-valid-time: 100 query-knowledge-time: 100 max-depth: 2))
               (cur1 (advance-bounded-decision-tree-cursor
                      prior-plan: plan1 hypotheses: hyps1 branches: branches1
                      evidence-nodes: nodes1 evidence-seals: seals1
                      journal-mutations: '()
                      query-valid-time: 100 query-knowledge-time: 102
                      observations: (list obs1 obs2)))
               (cur2 (advance-bounded-decision-tree-cursor
                      prior-plan: plan2 hypotheses: hyps2 branches: branches2
                      evidence-nodes: nodes2 evidence-seals: seals2
                      journal-mutations: '()
                      query-valid-time: 100 query-knowledge-time: 102
                      observations: (list obs1 obs2)))
               (env1 (build-converged-handover-envelope
                      cursor-result: cur1 hypotheses: hyps1 branches: branches1
                      evidence-nodes: nodes1 evidence-seals: seals1
                      journal-mutations: '()
                      query-valid-time: 100 query-knowledge-time: 102))
               (env2 (build-converged-handover-envelope
                      cursor-result: cur2 hypotheses: hyps2 branches: branches2
                      evidence-nodes: nodes2 evidence-seals: seals2
                      journal-mutations: '()
                      query-valid-time: 100 query-knowledge-time: 102)))
          (check (.ref env1 'envelope-digest) => (.ref env2 'envelope-digest))
          (check (.ref env1 'winning-hypothesis-id) => (.ref env2 'winning-hypothesis-id))
          (check (.ref env1 'surviving-hypothesis-ids) => (.ref env2 'surviving-hypothesis-ids)))))

    (test-case "approval gate admits only signed-attestation + Cedar permit + exact binding, never executes"
      (let-values (((hyps branches nodes seals) (%base-fixture)))
        (let* ((plan (plan-bounded-read-discriminator-tree
                      hypotheses: hyps branches: branches
                      evidence-nodes: nodes evidence-seals: seals
                      journal-mutations: '()
                      query-valid-time: 100 query-knowledge-time: 100 max-depth: 2))
               (obs1 (make-discriminator-observation
                      "obs-1" "br-1-tls" "ev-1" "san-ok"
                      proposer-role: 'observed-fact
                      observed-valid-time: 100 observed-knowledge-time: 101))
               (obs2 (make-discriminator-observation
                      "obs-2" "br-2-jwks" "ev-2" "kid-stale"
                      proposer-role: 'observed-fact
                      observed-valid-time: 100 observed-knowledge-time: 102))
               (cur-conv (advance-bounded-decision-tree-cursor
                          prior-plan: plan hypotheses: hyps branches: branches
                          evidence-nodes: nodes evidence-seals: seals
                          journal-mutations: '()
                          query-valid-time: 100 query-knowledge-time: 102
                          observations: (list obs1 obs2)))
               (env (build-converged-handover-envelope
                     cursor-result: cur-conv hypotheses: hyps branches: branches
                     evidence-nodes: nodes evidence-seals: seals
                     journal-mutations: '()
                     query-valid-time: 100 query-knowledge-time: 102))
               (env-dig (.ref env 'envelope-digest))
               (valid-att (make-handover-approval-attestation
                           "att-1" env-dig "br-9-flush-jwks" "sec-lead@example.org"
                           approver-role: 'signed-attestation
                           cedar-decision: 'permit
                           cedar-policy-digest: "sha256:cedar-policy-ok"
                           signature-ref: "sig:ed25519:deadbeef"
                           rationale: "Approved JWKS cache flush under change ticket CHG-42"))
               (verdict (evaluate-handover-approval-gate
                         envelope: env attestation: valid-att
                         evidence-nodes: nodes evidence-seals: seals
                         journal-mutations: '()
                         query-valid-time: 100 query-knowledge-time: 102)))
          (check (external-handoff-verdict? verdict) => #t)
          (check (.ref verdict 'status) => 'handoff-ready)
          (check (.ref verdict 'rejection-reasons) => '())
          (check (.ref verdict 'bound-envelope-digest) => env-dig)
          (check (.ref verdict 'bound-winning-hypothesis-id) => "H-jwks-drift")
          (check (.ref verdict 'bound-target-branch-id) => "br-9-flush-jwks")
          (check (.ref verdict 'bound-attestation-id) => "att-1")
          (check (.ref verdict 'toctou-lineage-match?) => #t)
          ;; Unconditional non-execution & zero WAL mutation even on handoff-ready!
          (check (.ref verdict 'wal-mutated?) => #f)
          (check (.ref verdict 'inference-layer-authorized?) => #f)
          (check (.ref verdict 'runtime-executed?) => #f)
          (check (.ref verdict 'authenticates-evidence?) => #f)
          (check (.ref verdict 'establishes-attribution?) => #f)
          (check (.ref verdict 'grants-tool-execution?) => #f)
          (check (.ref verdict 'authorizes-effect?) => #f))))

    (test-case "approval gate rejects all 8 adversarial / negative boundary violations fail-closed"
      (let-values (((hyps branches nodes seals) (%base-fixture)))
        (let* ((plan (plan-bounded-read-discriminator-tree
                      hypotheses: hyps branches: branches
                      evidence-nodes: nodes evidence-seals: seals
                      journal-mutations: '()
                      query-valid-time: 100 query-knowledge-time: 100 max-depth: 2))
               (obs1 (make-discriminator-observation
                      "obs-1" "br-1-tls" "ev-1" "san-ok"
                      proposer-role: 'observed-fact
                      observed-valid-time: 100 observed-knowledge-time: 101))
               (obs2 (make-discriminator-observation
                      "obs-2" "br-2-jwks" "ev-2" "kid-stale"
                      proposer-role: 'observed-fact
                      observed-valid-time: 100 observed-knowledge-time: 102))
               (cur-on-track (advance-bounded-decision-tree-cursor
                              prior-plan: plan hypotheses: hyps branches: branches
                              evidence-nodes: nodes evidence-seals: seals
                              journal-mutations: '()
                              query-valid-time: 100 query-knowledge-time: 101
                              observations: (list obs1)))
               (cur-conv (advance-bounded-decision-tree-cursor
                          prior-plan: plan hypotheses: hyps branches: branches
                          evidence-nodes: nodes evidence-seals: seals
                          journal-mutations: '()
                          query-valid-time: 100 query-knowledge-time: 102
                          observations: (list obs1 obs2)))
               (env-unready (build-converged-handover-envelope
                             cursor-result: cur-on-track hypotheses: hyps branches: branches
                             evidence-nodes: nodes evidence-seals: seals
                             journal-mutations: '()
                             query-valid-time: 100 query-knowledge-time: 101))
               (env (build-converged-handover-envelope
                     cursor-result: cur-conv hypotheses: hyps branches: branches
                     evidence-nodes: nodes evidence-seals: seals
                     journal-mutations: '()
                     query-valid-time: 100 query-knowledge-time: 102))
               (env-dig (.ref env 'envelope-digest))
               (base-att (lambda (dig: (dig env-dig) bid: (bid "br-9-flush-jwks")
                                       role: (role 'signed-attestation) cedar: (cedar 'permit)
                                       cd: (cd +default-hypothesis-bitemporal-clock-domain+))
                           (make-handover-approval-attestation
                            "att-neg" dig bid "approver@example.org"
                            approver-role: role cedar-decision: cedar
                            clock-domain: cd))))
          ;; 1. Unready envelope
          (let ((v (evaluate-handover-approval-gate
                    envelope: env-unready
                    attestation: (base-att dig: (.ref env-unready 'envelope-digest))
                    evidence-nodes: nodes evidence-seals: seals
                    journal-mutations: '()
                    query-valid-time: 100 query-knowledge-time: 101)))
            (check (.ref v 'status) => 'rejected)
            (check (if (memq 'envelope-not-ready (.ref v 'rejection-reasons)) #t #f) => #t))
          ;; 2. Unresolved conflict
          (let ((v (evaluate-handover-approval-gate
                    envelope: env attestation: (base-att)
                    evidence-nodes: nodes evidence-seals: seals
                    journal-mutations: '()
                    query-valid-time: 100 query-knowledge-time: 102
                    live-unresolved-conflict?: #t)))
            (check (.ref v 'status) => 'rejected)
            (check (if (memq 'unresolved-conflict (.ref v 'rejection-reasons)) #t #f) => #t))
          ;; 3. Bitemporal TOCTOU drift between envelope seal and approval check
          (let* ((late-mut (agentic-ai-lab-bitemporal-mutation
                            "mut-toctou-1" "ev-2" (%mk-axes "mut-toctou-1" 90 105)))
                 (v (evaluate-handover-approval-gate
                     envelope: env attestation: (base-att)
                     evidence-nodes: nodes evidence-seals: seals
                     journal-mutations: (list late-mut)
                     query-valid-time: 100 query-knowledge-time: 110)))
            (check (.ref v 'status) => 'rejected)
            (check (.ref v 'toctou-lineage-match?) => #f)
            (check (if (memq 'bitemporal-toctou-drift (.ref v 'rejection-reasons)) #t #f) => #t))
          ;; 4. Below signed-attestation trust floor (model-proposal, operator-draft, peer observed-fact)
          (for-each
           (lambda (low-role)
             (let ((v (evaluate-handover-approval-gate
                       envelope: env attestation: (base-att role: low-role)
                       evidence-nodes: nodes evidence-seals: seals
                       journal-mutations: '()
                       query-valid-time: 100 query-knowledge-time: 102)))
               (check (.ref v 'status) => 'rejected)
               (check (if (memq 'below-signed-attestation-floor (.ref v 'rejection-reasons)) #t #f)
                      => #t)))
           '(model-proposal operator-draft observed-fact))
          ;; 5. Tampered envelope digest
          (let ((v (evaluate-handover-approval-gate
                    envelope: env attestation: (base-att dig: "sha256:tampered-digest")
                    evidence-nodes: nodes evidence-seals: seals
                    journal-mutations: '()
                    query-valid-time: 100 query-knowledge-time: 102)))
            (check (.ref v 'status) => 'rejected)
            (check (if (memq 'envelope-digest-mismatch (.ref v 'rejection-reasons)) #t #f) => #t))
          ;; 6. Non-candidate target branch (read-discriminator or unknown)
          (let ((v (evaluate-handover-approval-gate
                    envelope: env attestation: (base-att bid: "br-1-tls")
                    evidence-nodes: nodes evidence-seals: seals
                    journal-mutations: '()
                    query-valid-time: 100 query-knowledge-time: 102)))
            (check (.ref v 'status) => 'rejected)
            (check (if (memq 'target-branch-not-candidate (.ref v 'rejection-reasons)) #t #f) => #t))
          ;; 7. Clock-domain mismatch
          (let ((v (evaluate-handover-approval-gate
                    envelope: env attestation: (base-att cd: "foreign-clock-domain")
                    evidence-nodes: nodes evidence-seals: seals
                    journal-mutations: '()
                    query-valid-time: 100 query-knowledge-time: 102)))
            (check (.ref v 'status) => 'rejected)
            (check (if (memq 'clock-domain-mismatch (.ref v 'rejection-reasons)) #t #f) => #t))
          ;; 8. Cedar deny / absent
          (for-each
           (lambda (bad-cedar)
             (let ((v (evaluate-handover-approval-gate
                       envelope: env attestation: (base-att cedar: bad-cedar)
                       evidence-nodes: nodes evidence-seals: seals
                       journal-mutations: '()
                       query-valid-time: 100 query-knowledge-time: 102)))
               (check (.ref v 'status) => 'rejected)
               (check (if (memq 'cedar-not-permitted (.ref v 'rejection-reasons)) #t #f) => #t)))
           '(deny absent)))))

    (test-case "true POO incremental inheritance propagates receiver-aware non-authoritative? and object->json-table"
      (let-values (((hyps branches nodes seals) (%base-fixture)))
        (let* ((plan (plan-bounded-read-discriminator-tree
                      hypotheses: hyps branches: branches
                      evidence-nodes: nodes evidence-seals: seals
                      journal-mutations: '()
                      query-valid-time: 100 query-knowledge-time: 100 max-depth: 2))
               (obs1 (make-discriminator-observation
                      "obs-1" "br-1-tls" "ev-1" "san-ok"
                      proposer-role: 'observed-fact
                      observed-valid-time: 100 observed-knowledge-time: 101))
               (obs2 (make-discriminator-observation
                      "obs-2" "br-2-jwks" "ev-2" "kid-stale"
                      proposer-role: 'observed-fact
                      observed-valid-time: 100 observed-knowledge-time: 102))
               (cur (advance-bounded-decision-tree-cursor
                     prior-plan: plan hypotheses: hyps branches: branches
                     evidence-nodes: nodes evidence-seals: seals
                     journal-mutations: '()
                     query-valid-time: 100 query-knowledge-time: 102
                     observations: (list obs1 obs2)))
               (env (build-converged-handover-envelope
                     cursor-result: cur hypotheses: hyps branches: branches
                     evidence-nodes: nodes evidence-seals: seals
                     journal-mutations: '()
                     query-valid-time: 100 query-knowledge-time: 102))
               ;; Incremental POO refinement preserving all sibling slots and late-bound JSON projection
               (annotated ((.ref env 'refine)
                           (.o (:: self)
                               (json-alist (sup)
                                 (append (sup) (list (cons "audit_channel" "marlin-review")))))))
               ;; Adversarial POO override attempting authority escalation -> caught by inherited non-authoritative?
               (tampered ((.ref env 'refine) (.o action-authorized?: #t)))
               (jtbl (object->json-table annotated)))
          (check (.ref env 'non-authoritative?) => #t)
          (check (investigation-handover-envelope? annotated) => #t)
          (check (hash-ref jtbl "audit_channel") => "marlin-review")
          (check (hash-ref jtbl "winning_hypothesis_id") => "H-jwks-drift")
          (check (hash-ref jtbl "action_authorized") => #f)
          (check (.ref tampered 'non-authoritative?) => #f)
          (check (investigation-handover-envelope? tampered) => #f))))))
