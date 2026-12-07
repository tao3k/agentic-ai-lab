;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Unit tests for Pure POO Adaptive Multi-Step Decision Tree Cursor
;;; Advancement & Fail-Closed Bitemporal Drift / Unexpected-Outcome / Conflict
;;; Re-Planning Engine (`modules/evidence-assessment/hypothesis-tree-cursor.ss`,
;;; Lean 4 Slice 83 / Stage 24).

(import :std/test
        (only-in :clan/poo/object .ref)
        (only-in :tao3k/agentic-ai-lab/modules/temporal-causality/time/objects
                 agentic-ai-lab-temporal-instant
                 agentic-ai-lab-temporal-axes)
        (only-in :tao3k/agentic-ai-lab/modules/temporal-causality/time/bitemporal-cone
                 agentic-ai-lab-bitemporal-mutation)
        :tao3k/agentic-ai-lab/modules/evidence-assessment/interface)

(export hypothesis-tree-cursor-test)

(def (%mk-axes id vt kt)
  (let ((ev (agentic-ai-lab-temporal-instant
             (string-append id ":vt")
             +default-hypothesis-bitemporal-clock-domain+
             vt "tree-cursor-test" 'observed))
        (ig (agentic-ai-lab-temporal-instant
             (string-append id ":kt")
             +default-hypothesis-bitemporal-clock-domain+
             kt "tree-cursor-test" 'observed)))
    (agentic-ai-lab-temporal-axes id ev ig #f)))

(def (%base-fixture)
  (let* ((e1 (make-evidence-lineage-node "ev-1"
                                         strong?: #t
                                         fresh?: #t
                                         retracted?: #f))
         (e2 (make-evidence-lineage-node "ev-2"
                                         strong?: #t
                                         fresh?: #t
                                         retracted?: #f))
         (e3 (make-evidence-lineage-node "ev-3"
                                         strong?: #t
                                         fresh?: #t
                                         retracted?: #f))
         (s1 (make-evidence-bitemporal-seal "ev-1"
                                            subject-identity: "ev-1"
                                            sealed-valid-time: 100
                                            sealed-knowledge-time: 100))
         (s2 (make-evidence-bitemporal-seal "ev-2"
                                            subject-identity: "ev-2"
                                            sealed-valid-time: 100
                                            sealed-knowledge-time: 100))
         (s3 (make-evidence-bitemporal-seal "ev-3"
                                            subject-identity: "ev-3"
                                            sealed-valid-time: 100
                                            sealed-knowledge-time: 100))
         (h1 (make-competing-hypothesis-spec
              "hyp-1" "Spoofed proxy JWT"
              supporting-evidence-ids: '("ev-1")
              missing-claim-count: 1
              model-fit-score: 99))
         (h2 (make-competing-hypothesis-spec
              "hyp-2" "Stale JWKS key rotation"
              supporting-evidence-ids: '("ev-2")
              missing-claim-count: 7
              model-fit-score: 12))
         (h3 (make-competing-hypothesis-spec
              "hyp-3" "Connection pool saturation"
              supporting-evidence-ids: '("ev-3")
              missing-claim-count: 3
              model-fit-score: 45))
         ;; Read-discriminator 1 partitions {h1, h2} vs {h3}
         (b1 (make-hypothesis-branch-proposal-spec
              "br-1-tls"
              "Check TLS SNI / proxy hop header"
              proposer: "investigator"
              branch-kind: 'read-discriminator
              evidence-refs: '("ev-1")
              predicted-observations: '(("hyp-1" . "proxy-hop")
                                        ("hyp-2" . "proxy-hop")
                                        ("hyp-3" . "direct-db"))
              cell-impacts: '(("hyp-1" . benign-observation)
                              ("hyp-2" . benign-observation)
                              ("hyp-3" . benign-observation))))
         ;; Read-discriminator 2 partitions {h1} vs {h2} (depth-2 follow-up)
         (b2 (make-hypothesis-branch-proposal-spec
              "br-2-jwks"
              "Verify JWKS kid cache digest"
              proposer: "investigator"
              branch-kind: 'read-discriminator
              evidence-refs: '("ev-2")
              predicted-observations: '(("hyp-1" . "kid-forged")
                                        ("hyp-2" . "kid-rotated")
                                        ("hyp-3" . "kid-rotated"))
              cell-impacts: '(("hyp-1" . benign-observation)
                              ("hyp-2" . benign-observation)
                              ("hyp-3" . benign-observation))))
         ;; Destructive branch that would eliminate in 1 step — MUST ALWAYS BE EXCLUDED!
         (b-destr (make-hypothesis-branch-proposal-spec
                   "br-destr-flush"
                   "Force flush auth keys and reboot"
                   proposer: "investigator"
                   branch-kind: 'destructive-remediation
                   evidence-refs: '("ev-1")
                   predicted-observations: '(("hyp-1" . "out-1")
                                             ("hyp-2" . "out-2")
                                             ("hyp-3" . "out-3"))
                   cell-impacts: '(("hyp-1" . destructive-under-alternative)
                                   ("hyp-2" . destructive-under-alternative)
                                   ("hyp-3" . destructive-under-alternative)))))
    (values (list h1 h2 h3)
            (list b1 b2 b-destr)
            (list e1 e2 e3)
            (list s1 s2 s3))))

(def hypothesis-tree-cursor-test
  (test-suite "hypothesis-tree-cursor (Lean 4 Slice 83 / Stage 24)"
    (test-case "Fast-path O(depth) cursor walk strictly decreases depth and converges non-authoritatively"
      (let-values (((hyps branches nodes seals) (%base-fixture)))
        (let* ((plan (plan-bounded-read-discriminator-tree
                      hypotheses: hyps
                      branches: branches
                      evidence-nodes: nodes
                      evidence-seals: seals
                      query-valid-time: 120
                      query-knowledge-time: 120
                      branch-costs: '(("br-1-tls" . 1) ("br-2-jwks" . 2))
                      max-depth: 2))
               ;; Turn 0: zero new observations -> on-track at depth 2
               (c0 (advance-bounded-decision-tree-cursor
                    prior-plan: plan
                    hypotheses: hyps
                    branches: branches
                    evidence-nodes: nodes
                    evidence-seals: seals
                    query-valid-time: 120
                    query-knowledge-time: 120
                    branch-costs: '(("br-1-tls" . 1) ("br-2-jwks" . 2))))
               ;; Turn 1: observe root branch -> proxy-hop -> strictly decreases depth (2 -> 1)
               (o1 (make-discriminator-observation
                    "obs-1" "br-1-tls" "ev-obs-1" "proxy-hop"
                    proposer-role: 'observed-fact
                    observed-valid-time: 121
                    observed-knowledge-time: 121
                    requested-strong-witness?: #t))
               (c1 (advance-bounded-decision-tree-cursor
                    prior-plan: plan
                    hypotheses: hyps
                    branches: branches
                    evidence-nodes: nodes
                    evidence-seals: seals
                    query-valid-time: 125
                    query-knowledge-time: 125
                    observations: (list o1)
                    branch-costs: '(("br-1-tls" . 1) ("br-2-jwks" . 2))))
               ;; Turn 2: observe follow-up branch -> kid-forged -> converges to single hyp-1
               (o2 (make-discriminator-observation
                    "obs-2" "br-2-jwks" "ev-obs-2" "kid-forged"
                    proposer-role: 'observed-fact
                    observed-valid-time: 122
                    observed-knowledge-time: 122
                    requested-strong-witness?: #t))
               (c2 (advance-bounded-decision-tree-cursor
                    prior-plan: plan
                    hypotheses: hyps
                    branches: branches
                    evidence-nodes: nodes
                    evidence-seals: seals
                    query-valid-time: 125
                    query-knowledge-time: 125
                    observations: (list o1 o2)
                    branch-costs: '(("br-1-tls" . 1) ("br-2-jwks" . 2)))))
          (check (decision-tree-cursor-result? c0) => #t)
          (check (.ref c0 'status) => 'on-track)
          (check (.ref c0 'fast-path-hit?) => #t)
          (check (.ref c0 'replan-executed?) => #f)
          (check (.ref c0 'remaining-depth) => 2)
          (check (.ref c0 'recommended-next-branch-id) => "br-1-tls")

          (check (decision-tree-cursor-result? c1) => #t)
          (check (.ref c1 'status) => 'on-track)
          (check (.ref c1 'fast-path-hit?) => #t)
          (check (.ref c1 'replan-executed?) => #f)
          (check (.ref c1 'walked-step-count) => 1)
          (check (fx< (.ref c1 'remaining-depth) (.ref c1 'prior-tree-depth)) => #t)
          (check (.ref c1 'remaining-depth) => 1)
          (check (.ref c1 'recommended-next-branch-id) => "br-2-jwks")
          (check (.ref c1 'remaining-surviving-hypothesis-ids) => '("hyp-1" "hyp-2"))
          (check (.ref c1 'excluded-destructive-branch-ids) => '("br-destr-flush"))

          (check (decision-tree-cursor-result? c2) => #t)
          (check (.ref c2 'status) => 'converged)
          (check (.ref c2 'fast-path-hit?) => #t)
          (check (.ref c2 'replan-executed?) => #f)
          (check (.ref c2 'walked-step-count) => 2)
          (check (.ref c2 'remaining-depth) => 0)
          (check (.ref c2 'recommended-next-branch-id) => "")
          (check (.ref c2 'remaining-surviving-hypothesis-ids) => '("hyp-1"))
          (check (.ref c2 'remaining-surviving-count) => 1)
          ;; Unconditional non-authority EVEN when converged to unique surviving hypothesis!
          (check (.ref c2 'wal-mutated?) => #f)
          (check (.ref c2 'favored-path-collapsed?) => #f)
          (check (.ref c2 'action-authorized?) => #f)
          (check (.ref c2 'destructive-auto-authorized?) => #f)
          (check (.ref c2 'grants-tool-execution?) => #f)
          (check (.ref c2 'authorizes-effect?) => #f)
          (check (.ref c2 'all-nodes-read-discriminators?) => #t))))

    (test-case "Unexpected outcome & branch mismatch trigger fail-closed replan-required"
      (let-values (((hyps branches nodes seals) (%base-fixture)))
        (let* ((plan (plan-bounded-read-discriminator-tree
                      hypotheses: hyps
                      branches: branches
                      evidence-nodes: nodes
                      evidence-seals: seals
                      query-valid-time: 120
                      query-knowledge-time: 120
                      branch-costs: '(("br-1-tls" . 1) ("br-2-jwks" . 2))
                      max-depth: 2))
               (obs-unexpected
                (make-discriminator-observation
                 "obs-unmodeled" "br-1-tls" "ev-obs-unm" "unmodeled-anomaly"
                 proposer-role: 'observed-fact
                 observed-valid-time: 121
                 observed-knowledge-time: 121
                 requested-strong-witness?: #t))
               (res-unexp
                (advance-bounded-decision-tree-cursor
                 prior-plan: plan
                 hypotheses: hyps
                 branches: branches
                 evidence-nodes: nodes
                 evidence-seals: seals
                 query-valid-time: 125
                 query-knowledge-time: 125
                 observations: (list obs-unexpected)
                 branch-costs: '(("br-1-tls" . 1) ("br-2-jwks" . 2))))
               (obs-wrong-branch
                (make-discriminator-observation
                 "obs-wrong-br" "br-2-jwks" "ev-obs-wrong" "kid-forged"
                 proposer-role: 'observed-fact
                 observed-valid-time: 121
                 observed-knowledge-time: 121
                 requested-strong-witness?: #t))
               (res-wrong
                (advance-bounded-decision-tree-cursor
                 prior-plan: plan
                 hypotheses: hyps
                 branches: branches
                 evidence-nodes: nodes
                 evidence-seals: seals
                 query-valid-time: 125
                 query-knowledge-time: 125
                 observations: (list obs-wrong-branch)
                 branch-costs: '(("br-1-tls" . 1) ("br-2-jwks" . 2)))))
          (check (decision-tree-cursor-result? res-unexp) => #t)
          (check (.ref res-unexp 'status) => 'replan-required)
          (check (.ref res-unexp 'fast-path-hit?) => #f)
          (check (.ref res-unexp 'replan-executed?) => #t)
          (check (if (memq 'unexpected-outcome (.ref res-unexp 'replan-reasons)) #t #f) => #t)
          (check (bounded-decision-tree-plan? (.ref res-unexp 'replanned-plan)) => #t)
          (check (.ref res-unexp 'all-nodes-read-discriminators?) => #t)
          (check (.ref res-unexp 'action-authorized?) => #f)

          (check (decision-tree-cursor-result? res-wrong) => #t)
          (check (.ref res-wrong 'status) => 'replan-required)
          (check (if (memq 'unexpected-outcome (.ref res-wrong 'replan-reasons)) #t #f) => #t)
          (check (.ref res-wrong 'replan-executed?) => #t))))

    (test-case "Unresolved peer conflict, bitemporal lineage drift, & stale plan digest trigger fail-closed replan"
      (let-values (((hyps branches nodes seals) (%base-fixture)))
        (let* ((plan (plan-bounded-read-discriminator-tree
                      hypotheses: hyps
                      branches: branches
                      evidence-nodes: nodes
                      evidence-seals: seals
                      query-valid-time: 120
                      query-knowledge-time: 120
                      branch-costs: '(("br-1-tls" . 1) ("br-2-jwks" . 2))
                      max-depth: 2))
               ;; 1. Unresolved conflict between two peer observed-fact observations
               (o-a (make-discriminator-observation
                     "obs-a" "br-1-tls" "ev-obs-a" "proxy-hop"
                     proposer-role: 'observed-fact
                     observed-valid-time: 121
                     observed-knowledge-time: 121
                     requested-strong-witness?: #t))
               (o-b (make-discriminator-observation
                     "obs-b" "br-1-tls" "ev-obs-b" "direct-db"
                     proposer-role: 'observed-fact
                     observed-valid-time: 121
                     observed-knowledge-time: 121
                     requested-strong-witness?: #t))
               (res-conf
                (advance-bounded-decision-tree-cursor
                 prior-plan: plan
                 hypotheses: hyps
                 branches: branches
                 evidence-nodes: nodes
                 evidence-seals: seals
                 query-valid-time: 125
                 query-knowledge-time: 125
                 observations: (list o-a o-b)
                 branch-costs: '(("br-1-tls" . 1) ("br-2-jwks" . 2))))
               ;; 2. Bitemporal lineage drift: WAL mutation reopens ev-1 (retroactive valid-time 95, kt 115)
               (mut-reopen
                (agentic-ai-lab-bitemporal-mutation
                 "mut-reopen-ev1"
                 "ev-1"
                 (%mk-axes "mut-reopen-ev1" 95 115)))
               (res-drift
                (advance-bounded-decision-tree-cursor
                 prior-plan: plan
                 hypotheses: hyps
                 branches: branches
                 evidence-nodes: nodes
                 evidence-seals: seals
                 journal-mutations: (list mut-reopen)
                 query-valid-time: 125
                 query-knowledge-time: 125
                 prior-invalidated-evidence-ids: '()
                 branch-costs: '(("br-1-tls" . 1) ("br-2-jwks" . 2))))
               ;; 3. Stale plan digest
               (res-stale
                (advance-bounded-decision-tree-cursor
                 prior-plan: plan
                 hypotheses: hyps
                 branches: branches
                 evidence-nodes: nodes
                 evidence-seals: seals
                 query-valid-time: 125
                 query-knowledge-time: 125
                 expected-prior-plan-digest: "sha256:stale-plan-digest-mismatch"
                 branch-costs: '(("br-1-tls" . 1) ("br-2-jwks" . 2)))))
          (check (.ref res-conf 'status) => 'replan-required)
          (check (if (memq 'unresolved-conflict (.ref res-conf 'replan-reasons)) #t #f) => #t)
          (check (.ref res-conf 'fast-path-hit?) => #f)
          (check (.ref res-conf 'replan-executed?) => #t)
          (check (.ref res-conf 'all-nodes-read-discriminators?) => #t)

          (check (.ref res-drift 'status) => 'replan-required)
          (check (if (memq 'bitemporal-lineage-drift (.ref res-drift 'replan-reasons)) #t #f) => #t)
          (check (.ref res-drift 'live-invalidated-evidence-ids) => '("ev-1"))
          (check (.ref res-drift 'replan-executed?) => #t)
          ;; Live replan reflects hyp-1 lineage-invalidated -> only hyp-2 & hyp-3 survive!
          (check (.ref res-drift 'remaining-surviving-hypothesis-ids) => '("hyp-2" "hyp-3"))
          (check (.ref res-drift 'all-nodes-read-discriminators?) => #t)

          (check (.ref res-stale 'status) => 'replan-required)
          (check (if (memq 'stale-plan-digest (.ref res-stale 'replan-reasons)) #t #f) => #t)
          (check (.ref res-stale 'replan-executed?) => #t))))

    (test-case "Heuristic invariance under extreme missing-claim-count & model-fit-score perturbations"
      (let-values (((hyps branches nodes seals) (%base-fixture)))
        (let* ((perturbed
                (list (make-competing-hypothesis-spec
                       "hyp-1" "Spoofed proxy JWT"
                       supporting-evidence-ids: '("ev-1")
                       missing-claim-count: 999 model-fit-score: 0)
                      (make-competing-hypothesis-spec
                       "hyp-2" "Stale JWKS key rotation"
                       supporting-evidence-ids: '("ev-2")
                       missing-claim-count: 0 model-fit-score: 100)
                      (make-competing-hypothesis-spec
                       "hyp-3" "Connection pool saturation"
                       supporting-evidence-ids: '("ev-3")
                       missing-claim-count: 500 model-fit-score: 1)))
               (plan-a (plan-bounded-read-discriminator-tree
                        hypotheses: hyps branches: branches
                        evidence-nodes: nodes evidence-seals: seals
                        query-valid-time: 120 query-knowledge-time: 120
                        branch-costs: '(("br-1-tls" . 1) ("br-2-jwks" . 2))
                        max-depth: 2))
               (plan-b (plan-bounded-read-discriminator-tree
                        hypotheses: perturbed branches: branches
                        evidence-nodes: nodes evidence-seals: seals
                        query-valid-time: 120 query-knowledge-time: 120
                        branch-costs: '(("br-1-tls" . 1) ("br-2-jwks" . 2))
                        max-depth: 2))
               (o1 (make-discriminator-observation
                    "obs-1" "br-1-tls" "ev-obs-h1" "proxy-hop"
                    proposer-role: 'observed-fact
                    observed-valid-time: 121 observed-knowledge-time: 121
                    requested-strong-witness?: #t))
               (cur-a (advance-bounded-decision-tree-cursor
                       prior-plan: plan-a hypotheses: hyps branches: branches
                       evidence-nodes: nodes evidence-seals: seals
                       query-valid-time: 125 query-knowledge-time: 125
                       observations: (list o1)
                       branch-costs: '(("br-1-tls" . 1) ("br-2-jwks" . 2))))
               (cur-b (advance-bounded-decision-tree-cursor
                       prior-plan: plan-b hypotheses: perturbed branches: branches
                       evidence-nodes: nodes evidence-seals: seals
                       query-valid-time: 125 query-knowledge-time: 125
                       observations: (list o1)
                       branch-costs: '(("br-1-tls" . 1) ("br-2-jwks" . 2)))))
          (check (.ref cur-a 'semantic-digest) => (.ref cur-b 'semantic-digest))
          (check (.ref cur-a 'recommended-next-branch-id)
                 => (.ref cur-b 'recommended-next-branch-id))
          (check (.ref cur-a 'remaining-surviving-hypothesis-ids)
                 => (.ref cur-b 'remaining-surviving-hypothesis-ids)))))))
