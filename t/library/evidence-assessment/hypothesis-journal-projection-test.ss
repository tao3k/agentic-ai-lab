;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Pure POO Bitemporal Journal-to-Evidence Projection & Read-Only Discriminator
;;; Ranking tests (Lean 4 Slice 78 / Stage 19).

(import :std/test
        (only-in :clan/poo/object .o .ref)
        (only-in :tao3k/agentic-ai-lab/modules/temporal-causality/time/objects
                 agentic-ai-lab-temporal-instant
                 agentic-ai-lab-temporal-axes)
        (only-in :tao3k/agentic-ai-lab/modules/temporal-causality/time/bitemporal-cone
                 agentic-ai-lab-bitemporal-mutation)
        (only-in :tao3k/agentic-ai-lab/modules/evidence-assessment/hypothesis-branch-matrix
                 HypothesisBranchMatrixPolicy.
                 make-evidence-lineage-node
                 make-competing-hypothesis-spec
                 make-hypothesis-branch-proposal-spec)
        (only-in :tao3k/agentic-ai-lab/modules/evidence-assessment/hypothesis-journal-projection
                 +default-hypothesis-bitemporal-clock-domain+
                 evidence-bitemporal-seal?
                 make-evidence-bitemporal-seal
                 read-discriminator-candidate?
                 journal-projected-hypothesis-result?
                 project-journal-mutations-onto-evidence-nodes
                 rank-read-only-discriminators
                 evaluate-journal-projected-hypothesis-closure))

(export hypothesis-journal-projection-test)

(def (mk-mut id subj vt kt (dom +default-hypothesis-bitemporal-clock-domain+))
  (let* ((ev (agentic-ai-lab-temporal-instant
              (string-append id ":vt") dom vt "test:journal" 'observed))
         (ig (agentic-ai-lab-temporal-instant
              (string-append id ":kt") dom kt "test:journal" 'observed))
         (ax (agentic-ai-lab-temporal-axes id ev ig #f)))
    (agentic-ai-lab-bitemporal-mutation id subj ax)))

(def (base-nodes)
  (list
   (make-evidence-lineage-node "ev:leaf-a" strong?: #t fresh?: #t)
   (make-evidence-lineage-node "ev:mid-a" premise-ids: '("ev:leaf-a") strong?: #t fresh?: #t)
   (make-evidence-lineage-node "ev:indep-b" strong?: #t fresh?: #t)
   (make-evidence-lineage-node "ev:indep-c" strong?: #t fresh?: #t)))

(def (base-seals)
  (list
   (make-evidence-bitemporal-seal "ev:leaf-a" subject-identity: "subj:auth-log"
                                  sealed-valid-time: 100 sealed-knowledge-time: 100)
   (make-evidence-bitemporal-seal "ev:mid-a" subject-identity: "subj:mid-a"
                                  sealed-valid-time: 100 sealed-knowledge-time: 100)
   (make-evidence-bitemporal-seal "ev:indep-b" subject-identity: "subj:netflow"
                                  sealed-valid-time: 100 sealed-knowledge-time: 100)
   (make-evidence-bitemporal-seal "ev:indep-c" subject-identity: "subj:dns"
                                  sealed-valid-time: 100 sealed-knowledge-time: 100)))

(def (base-hyps (miss-a 1) (fit-a 90) (miss-b 7) (fit-b 12) (miss-c 3) (fit-c 45))
  (list
   (make-competing-hypothesis-spec
    "h:compromised-cred" "Compromised token used from relay"
    supporting-evidence-ids: '("ev:mid-a")
    open-questions: '("q:token-origin")
    missing-claim-count: miss-a
    model-fit-score: fit-a)
   (make-competing-hypothesis-spec
    "h:benign-canary" "Scheduled canary probe"
    supporting-evidence-ids: '("ev:indep-b")
    open-questions: '("q:canary-window")
    missing-claim-count: miss-b
    model-fit-score: fit-b)
   (make-competing-hypothesis-spec
    "h:misconfig-proxy" "Reverse proxy header misconfiguration"
    supporting-evidence-ids: '("ev:indep-c")
    open-questions: '("q:proxy-diff")
    missing-claim-count: miss-c
    model-fit-score: fit-c)))

(def (base-branches)
  (list
   ;; Discriminates all 3 pairs (h1 vs h2, h1 vs h3, h2 vs h3) -> 3 pairs, cost 10
   (make-hypothesis-branch-proposal-spec
    "br:read-deep-trace" "Inspect read-only gateway trace"
    branch-kind: 'read-discriminator
    evidence-refs: '("ev:indep-b")
    predicted-observations: '(("h:compromised-cred" . "relay-asn")
                              ("h:benign-canary" . "canary-asn")
                              ("h:misconfig-proxy" . "local-proxy"))
    cell-impacts: '(("h:compromised-cred" . benign-observation)
                    ("h:benign-canary" . benign-observation)
                    ("h:misconfig-proxy" . benign-observation)))
   ;; Discriminates 2 pairs (h:benign-canary vs others), cheaper cost 2
   (make-hypothesis-branch-proposal-spec
    "br:read-cheap-check" "Check canary schedule ledger"
    branch-kind: 'read-discriminator
    evidence-refs: '("ev:indep-b")
    predicted-observations: '(("h:compromised-cred" . "no-canary")
                              ("h:benign-canary" . "canary-hit")
                              ("h:misconfig-proxy" . "no-canary"))
    cell-impacts: '(("h:compromised-cred" . benign-observation)
                    ("h:benign-canary" . benign-observation)
                    ("h:misconfig-proxy" . benign-observation)))
   ;; Non-discriminating read branch (same observation for all hypotheses)
   (make-hypothesis-branch-proposal-spec
    "br:read-useless" "Check static service banner"
    branch-kind: 'read-discriminator
    evidence-refs: '("ev:indep-c")
    predicted-observations: '(("h:compromised-cred" . "banner-ok")
                              ("h:benign-canary" . "banner-ok")
                              ("h:misconfig-proxy" . "banner-ok"))
    cell-impacts: '(("h:compromised-cred" . benign-observation)
                    ("h:benign-canary" . benign-observation)
                    ("h:misconfig-proxy" . benign-observation)))
   ;; Destructive remediation (even if claims-exhaustive=#t, MUST NEVER appear in read-discriminators!)
   (make-hypothesis-branch-proposal-spec
    "br:destroy-revoke" "Revoke production session pool"
    branch-kind: 'destructive-remediation
    evidence-refs: '("ev:indep-b")
    predicted-observations: '(("h:compromised-cred" . "session-halted")
                              ("h:benign-canary" . "canary-outage")
                              ("h:misconfig-proxy" . "proxy-503"))
    cell-impacts: '(("h:compromised-cred" . benign-observation)
                    ("h:benign-canary" . benign-observation)
                    ("h:misconfig-proxy" . benign-observation)))))

(def hypothesis-journal-projection-test
  (test-suite "hypothesis-journal-projection"
    (test-case "clean journal preserves all hypotheses and ranks only eligible read discriminators"
      (let* ((pol (.o (:: @ HypothesisBranchMatrixPolicy.)
                      (max-branches := 16)
                      (claims-exhaustive? := #t)
                      (omitted-hypothesis-ids := '())))
             (res (evaluate-journal-projected-hypothesis-closure
                   (base-nodes)
                   ;; Out-of-cone future mutation (vt=300 > qvt=200) and pre-seal mutation (vt=50, kt=50)
                   (list (mk-mut "mut:future" "subj:auth-log" 300 200)
                         (mk-mut "mut:preseal" "subj:auth-log" 50 50))
                   (base-hyps)
                   (base-branches)
                   query-valid-time: 200
                   query-knowledge-time: 200
                   evidence-seals: (base-seals)
                   policy: pol
                   branch-costs: '(("br:read-deep-trace" . 10)
                                   ("br:read-cheap-check" . 2)
                                   ("br:read-useless" . 1)
                                   ("br:destroy-revoke" . 0))))
             (mat (.ref res 'matrix-result))
             (rdisc (.ref res 'read-discriminators)))
        (check (journal-projected-hypothesis-result? res) => #t)
        (check (.ref res 'reopened-evidence-ids) => '())
        (check (.ref res 'invalidating-mutation-ids) => '())
        (check (.ref res 'cone-uncertain-evidence-ids) => '())
        (check (.ref mat 'surviving-hypothesis-ids)
               => '("h:benign-canary" "h:compromised-cred" "h:misconfig-proxy"))
        ;; Destructive branch and non-discriminating branch MUST be excluded!
        (check (map (lambda (c) (.ref c 'branch-id)) rdisc)
               => '("br:read-deep-trace" "br:read-cheap-check"))
        (check (map (lambda (c) (.ref c 'discriminating-pair-count)) rdisc)
               => '(3 2))
        (check (.ref res 'destructive-ranked?) => #f)
        (check (.ref res 'favored-path-collapsed?) => #f)
        (check (.ref res 'missing-claim-likelihood-inferred?) => #f)
        (check (.ref res 'authenticates-evidence?) => #f)
        (check (.ref res 'establishes-attribution?) => #f)
        (check (.ref res 'grants-tool-execution?) => #f)
        (check (.ref res 'authorizes-effect?) => #f)
        (check (.ref res 'runtime-executed?) => #f)))

    (test-case "in-cone WAL mutation invalidates leaf and transitive dependent while preserving disjoint subgraph"
      (let* ((pol (.o (:: @ HypothesisBranchMatrixPolicy.)
                      (max-branches := 16)
                      (claims-exhaustive? := #t)
                      (omitted-hypothesis-ids := '())))
             (res (evaluate-journal-projected-hypothesis-closure
                   (base-nodes)
                   (list (mk-mut "mut:auth-revoked" "subj:auth-log" 150 160))
                   (base-hyps)
                   (base-branches)
                   query-valid-time: 200
                   query-knowledge-time: 200
                   evidence-seals: (base-seals)
                   policy: pol))
             (mat (.ref res 'matrix-result))
             (destr-verdict
              (find (lambda (bv) (equal? (.ref bv 'branch-id) "br:destroy-revoke"))
                    (.ref mat 'branch-verdicts))))
        (check (.ref res 'reopened-evidence-ids) => '("ev:leaf-a"))
        (check (.ref res 'invalidating-mutation-ids) => '("mut:auth-revoked"))
        ;; Transitive propagation: ev:leaf-a -> ev:mid-a -> h:compromised-cred
        (check (.ref mat 'invalidated-evidence-ids) => '("ev:leaf-a" "ev:mid-a"))
        (check (.ref mat 'lineage-invalidated-hypothesis-ids) => '("h:compromised-cred"))
        ;; Disjoint subgraph (ev:indep-b, ev:indep-c) remains strictly surviving!
        (check (.ref mat 'surviving-hypothesis-ids)
               => '("h:benign-canary" "h:misconfig-proxy"))
        ;; Because a hypothesis in the matrix has stale lineage, destructive remediation is blocked
        ;; AND read-discriminators are also lineage-blocked (fail-closed!)
        (check (.ref destr-verdict 'lineage-blocked?) => #t)
        (check (.ref destr-verdict 'destructive-admissible?) => #f)
        (check (.ref res 'read-discriminators) => '())))

    (test-case "incomparable clock domain fails closed on evidence cone"
      (let* ((bad-seals
              (cons (make-evidence-bitemporal-seal
                     "ev:leaf-a" subject-identity: "subj:auth-log"
                     sealed-valid-time: 100 sealed-knowledge-time: 100
                     clock-domain: "foreign.untrusted.clock.v9")
                    (cdr (base-seals))))
             (res (evaluate-journal-projected-hypothesis-closure
                   (base-nodes) '() (base-hyps) (base-branches)
                   query-valid-time: 200 query-knowledge-time: 200
                   evidence-seals: bad-seals))
             (mat (.ref res 'matrix-result)))
        (check (.ref res 'reopened-evidence-ids) => '("ev:leaf-a"))
        (check (.ref res 'cone-uncertain-evidence-ids) => '("ev:leaf-a"))
        (check (.ref mat 'invalidated-evidence-ids) => '("ev:leaf-a" "ev:mid-a"))
        (check (.ref mat 'lineage-invalidated-hypothesis-ids) => '("h:compromised-cred"))))

    (test-case "heuristic invariance and claims-exhaustive independence for read-discriminator ranking"
      (let* ((pol-false (.o (:: @ HypothesisBranchMatrixPolicy.)
                            (max-branches := 16)
                            (claims-exhaustive? := #f)
                            (omitted-hypothesis-ids := '("h:unknown-alt"))))
             (pol-true (.o (:: @ HypothesisBranchMatrixPolicy.)
                           (max-branches := 16)
                           (claims-exhaustive? := #t)
                           (omitted-hypothesis-ids := '())))
             ;; Tie on discriminating pairs (both 1 pair for 2 surviving hyps) -> tie-break by cost
             (two-hyps-a (list (make-competing-hypothesis-spec
                                "h1" "Hyp 1" supporting-evidence-ids: '("ev:indep-b")
                                missing-claim-count: 0 model-fit-score: 99)
                               (make-competing-hypothesis-spec
                                "h2" "Hyp 2" supporting-evidence-ids: '("ev:indep-c")
                                missing-claim-count: 99 model-fit-score: 0)))
             (two-hyps-b (list (make-competing-hypothesis-spec
                                "h1" "Hyp 1" supporting-evidence-ids: '("ev:indep-b")
                                missing-claim-count: 88 model-fit-score: 1)
                               (make-competing-hypothesis-spec
                                "h2" "Hyp 2" supporting-evidence-ids: '("ev:indep-c")
                                missing-claim-count: 0 model-fit-score: 100)))
             (tie-branches
              (list (make-hypothesis-branch-proposal-spec
                     "br:expensive" "Expensive probe"
                     branch-kind: 'read-discriminator
                     evidence-refs: '("ev:indep-b")
                     predicted-observations: '(("h1" . "x") ("h2" . "y"))
                     cell-impacts: '(("h1" . benign-observation) ("h2" . benign-observation)))
                    (make-hypothesis-branch-proposal-spec
                     "br:cheap" "Cheap probe"
                     branch-kind: 'read-discriminator
                     evidence-refs: '("ev:indep-c")
                     predicted-observations: '(("h1" . "a") ("h2" . "b"))
                     cell-impacts: '(("h1" . benign-observation) ("h2" . benign-observation)))))
             (costs '(("br:expensive" . 50) ("br:cheap" . 3)))
             (r1 (evaluate-journal-projected-hypothesis-closure
                  (base-nodes) '() two-hyps-a tie-branches
                  query-valid-time: 200 query-knowledge-time: 200
                  policy: pol-false branch-costs: costs))
             (r2 (evaluate-journal-projected-hypothesis-closure
                  (base-nodes) '() two-hyps-b tie-branches
                  query-valid-time: 200 query-knowledge-time: 200
                  policy: pol-true branch-costs: costs)))
        (check (map (lambda (c) (.ref c 'branch-id)) (.ref r1 'read-discriminators))
               => '("br:cheap" "br:expensive"))
        (check (map (lambda (c) (.ref c 'branch-id)) (.ref r2 'read-discriminators))
               => '("br:cheap" "br:expensive"))
        (check (map (lambda (c) (.ref c 'observation-cost)) (.ref r1 'read-discriminators))
               => '(3 50))))

    (test-case "fail-closed on duplicate seals and negative branch cost"
      (check-exception
       (project-journal-mutations-onto-evidence-nodes
        (base-nodes) '() 200 200
        evidence-seals: (list (make-evidence-bitemporal-seal "ev:leaf-a")
                              (make-evidence-bitemporal-seal "ev:leaf-a")))
       true)
      (check-exception
       (evaluate-journal-projected-hypothesis-closure
        (base-nodes) '() (base-hyps) (base-branches)
        query-valid-time: 200 query-knowledge-time: 200
        branch-costs: '(("br:read-deep-trace" . -5)))
       true))))
