;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Pure POO Counterfactual Read-Discriminator What-If Fork Simulation &
;;; Multi-Investigator Concurrent Observation / Evidence Re-Seal Conflict
;;; Governance tests (Lean 4 Slice 81).

(import :std/test
        (only-in :clan/poo/object .ref)
        (only-in :tao3k/agentic-ai-lab/modules/temporal-causality/time/objects
                 agentic-ai-lab-temporal-instant
                 agentic-ai-lab-temporal-axes)
        (only-in :tao3k/agentic-ai-lab/modules/temporal-causality/time/bitemporal-cone
                 agentic-ai-lab-bitemporal-mutation)
        (only-in :tao3k/agentic-ai-lab/modules/evidence-assessment/hypothesis-branch-matrix
                 make-evidence-lineage-node
                 make-competing-hypothesis-spec
                 make-hypothesis-branch-proposal-spec)
        (only-in :tao3k/agentic-ai-lab/modules/evidence-assessment/hypothesis-journal-projection
                 +default-hypothesis-bitemporal-clock-domain+
                 make-evidence-bitemporal-seal)
        (only-in :tao3k/agentic-ai-lab/modules/evidence-assessment/hypothesis-observation-reseal
                 make-discriminator-observation
                 make-evidence-reseal)
        (only-in :tao3k/agentic-ai-lab/modules/evidence-assessment/hypothesis-counterfactual-fork
                 concurrent-observation-conflict?
                 concurrent-reseal-conflict?
                 concurrent-reconciliation-report?
                 counterfactual-outcome-projection?
                 counterfactual-discriminator-fork-result?
                 observations-conflict?
                 reseals-compatible?
                 merge-compatible-evidence-reseals
                 audit-and-reconcile-concurrent-observations-and-reseals
                 simulate-read-discriminator-counterfactual-fork
                 rank-counterfactual-read-discriminators))

(export hypothesis-counterfactual-fork-test)

(def (make-fixture-evidence)
  (list
   (make-evidence-lineage-node "ev-net" strong?: #t fresh?: #t retracted?: #f)
   (make-evidence-lineage-node "ev-proc" strong?: #t fresh?: #t retracted?: #f)
   (make-evidence-lineage-node "ev-auth" strong?: #t fresh?: #t retracted?: #f)))

(def (make-fixture-seals)
  (list
   (make-evidence-bitemporal-seal "ev-net" subject-identity: "subj-net"
                                  sealed-valid-time: 10 sealed-knowledge-time: 10)
   (make-evidence-bitemporal-seal "ev-proc" subject-identity: "subj-proc"
                                  sealed-valid-time: 10 sealed-knowledge-time: 10)
   (make-evidence-bitemporal-seal "ev-auth" subject-identity: "subj-auth"
                                  sealed-valid-time: 10 sealed-knowledge-time: 10)))

(def (make-fixture-hypotheses (m1 0) (f1 99) (m2 50) (f2 5) (m3 12) (f3 42))
  (list
   (make-competing-hypothesis-spec
    "H1" "Credential replay over TLS"
    supporting-evidence-ids: '("ev-net")
    open-questions: '("Q1")
    missing-claim-count: m1
    model-fit-score: f1)
   (make-competing-hypothesis-spec
    "H2" "Local privilege escalation via helper"
    supporting-evidence-ids: '("ev-proc")
    open-questions: '("Q2")
    missing-claim-count: m2
    model-fit-score: f2)
   (make-competing-hypothesis-spec
    "H3" "Token leak from CI runner"
    supporting-evidence-ids: '("ev-auth")
    open-questions: '("Q3")
    missing-claim-count: m3
    model-fit-score: f3)))

(def (make-fixture-branches)
  (list
   (make-hypothesis-branch-proposal-spec
    "B-split"
    "Inspect TLS session resumption cache"
    proposer: "investigator"
    branch-kind: 'read-discriminator
    evidence-refs: '("ev-net")
    predicted-observations: '(("H1" . "cache-hit")
                              ("H2" . "cache-miss")
                              ("H3" . "cache-miss"))
    cell-impacts: '(("H1" . benign-observation)
                    ("H2" . benign-observation)
                    ("H3" . benign-observation)))
   (make-hypothesis-branch-proposal-spec
    "B-3way"
    "Inspect audit token provenance header"
    proposer: "investigator"
    branch-kind: 'read-discriminator
    evidence-refs: '("ev-auth")
    predicted-observations: '(("H1" . "origin-edge")
                              ("H2" . "origin-host")
                              ("H3" . "origin-ci"))
    cell-impacts: '(("H1" . benign-observation)
                    ("H2" . benign-observation)
                    ("H3" . benign-observation)))
   (make-hypothesis-branch-proposal-spec
    "B-remediate"
    "Revoke all active session keys immediately"
    proposer: "agent"
    branch-kind: 'destructive-remediation
    evidence-refs: '("ev-auth")
    predicted-observations: '(("H1" . "revoked")
                              ("H2" . "revoked")
                              ("H3" . "revoked"))
    cell-impacts: '(("H1" . destructive-under-alternative)
                    ("H2" . destructive-under-alternative)
                    ("H3" . destructive-under-alternative)))))

(def hypothesis-counterfactual-fork-test
  (test-suite "hypothesis-counterfactual-fork"
    (test-case "destructive counterfactual fork is rejected fail-closed"
      (check-exception
       (simulate-read-discriminator-counterfactual-fork
        (make-fixture-evidence) '() (make-fixture-hypotheses) (make-fixture-branches)
        "B-remediate"
        query-valid-time: 20 query-knowledge-time: 20
        evidence-seals: (make-fixture-seals))
       true))

    (test-case "minimax counterfactual fork preserves competing hypotheses and never mutates WAL"
      (let* ((ev (make-fixture-evidence))
             (seals (make-fixture-seals))
             (hyps (make-fixture-hypotheses))
             (branches (make-fixture-branches))
             (fork-split
              (simulate-read-discriminator-counterfactual-fork
               ev '() hyps branches "B-split"
               query-valid-time: 20 query-knowledge-time: 20
               evidence-seals: seals
               branch-costs: '(("B-split" . 1) ("B-3way" . 3))))
             (fork-3way
              (simulate-read-discriminator-counterfactual-fork
               ev '() hyps branches "B-3way"
               query-valid-time: 20 query-knowledge-time: 20
               evidence-seals: seals
               branch-costs: '(("B-split" . 1) ("B-3way" . 3))))
             (ranked
              (rank-counterfactual-read-discriminators
               ev '() hyps branches
               query-valid-time: 20 query-knowledge-time: 20
               evidence-seals: seals
               branch-costs: '(("B-split" . 1) ("B-3way" . 3)))))
        ;; POO contract & non-authority checks
        (check (counterfactual-discriminator-fork-result? fork-split) => #t)
        (check (counterfactual-discriminator-fork-result? fork-3way) => #t)
        (check (.ref fork-split 'wal-mutated?) => #f)
        (check (.ref fork-split 'replay-scope) => 'hypothetical)
        (check (.ref fork-split 'favored-path-collapsed?) => #f)
        (check (.ref fork-split 'action-authorized?) => #f)
        (check (.ref fork-split 'grants-tool-execution?) => #f)
        (check (.ref fork-split 'authorizes-effect?) => #f)
        ;; B-split: "cache-hit" -> {H1} survives; "cache-miss" -> {H2, H3} BOTH survive!
        (check (.ref fork-split 'initial-surviving-count) => 3)
        (check (.ref fork-split 'worst-case-remaining-surviving) => 2)
        (check (.ref fork-split 'best-case-remaining-surviving) => 1)
        (check (.ref fork-split 'guaranteed-eliminated-count) => 1)
        (let ((projs (.ref fork-split 'outcome-projections)))
          (check (length projs) => 2)
          (for-each
           (lambda (p)
             (check (counterfactual-outcome-projection? p) => #t)
             (check (.ref p 'wal-mutated?) => #f)
             (check (.ref p 'action-authorized?) => #f))
           projs)
          ;; Sorted candidate outcomes: "cache-hit" then "cache-miss"
          (let ((p-hit (car projs))
                (p-miss (cadr projs)))
            (check (.ref p-hit 'simulated-outcome) => "cache-hit")
            (check (.ref p-hit 'surviving-hypothesis-ids) => '("H1"))
            (check (.ref p-hit 'eliminated-hypothesis-ids) => '("H2" "H3"))
            (check (.ref p-miss 'simulated-outcome) => "cache-miss")
            (check (.ref p-miss 'surviving-hypothesis-ids) => '("H2" "H3"))
            (check (.ref p-miss 'eliminated-hypothesis-ids) => '("H1"))))
        ;; B-3way: EVERY outcome eliminates 2 and leaves 1
        (check (.ref fork-3way 'worst-case-remaining-surviving) => 1)
        (check (.ref fork-3way 'best-case-remaining-surviving) => 1)
        (check (.ref fork-3way 'guaranteed-eliminated-count) => 2)
        ;; Minimax ranking puts B-3way ahead of B-split and excludes B-remediate
        (check (map (lambda (f) (.ref f 'branch-id)) ranked) => '("B-3way" "B-split"))))

    (test-case "counterfactual fork and minimax ranking are invariant to missing-claim and model-fit heuristics"
      (let* ((ev (make-fixture-evidence))
             (seals (make-fixture-seals))
             (branches (make-fixture-branches))
             (r1 (rank-counterfactual-read-discriminators
                  ev '() (make-fixture-hypotheses 0 99 50 5 12 42) branches
                  query-valid-time: 20 query-knowledge-time: 20
                  evidence-seals: seals))
             (r2 (rank-counterfactual-read-discriminators
                  ev '() (make-fixture-hypotheses 999 1 0 9999 777 0) branches
                  query-valid-time: 20 query-knowledge-time: 20
                  evidence-seals: seals)))
        (check (map (lambda (f) (.ref f 'branch-id)) r1)
               => (map (lambda (f) (.ref f 'branch-id)) r2))
        (check (map (lambda (f) (.ref f 'semantic-digest)) r1)
               => (map (lambda (f) (.ref f 'semantic-digest)) r2))))

    (test-case "multi-investigator conflicting observations are symmetrically quarantined fail-closed"
      (let* ((obs-a (make-discriminator-observation
                     "obs-inv-a" "B-split" "ev-obs-a" "cache-hit"
                     proposer-role: 'observed-fact
                     observed-valid-time: 20 observed-knowledge-time: 21))
             (obs-b (make-discriminator-observation
                     "obs-inv-b" "B-split" "ev-obs-b" "cache-miss"
                     proposer-role: 'observed-fact
                     observed-valid-time: 20 observed-knowledge-time: 22))
             (obs-clean (make-discriminator-observation
                         "obs-inv-c" "B-3way" "ev-obs-c" "origin-edge"
                         proposer-role: 'observed-fact
                         observed-valid-time: 20 observed-knowledge-time: 23))
             (rep1 (audit-and-reconcile-concurrent-observations-and-reseals
                    (list obs-a obs-b obs-clean) '()))
             (rep2 (audit-and-reconcile-concurrent-observations-and-reseals
                    (list obs-clean obs-b obs-a) '())))
        ;; Symmetry and irreflexivity
        (check (observations-conflict? obs-a obs-b) => #t)
        (check (observations-conflict? obs-b obs-a) => #t)
        (check (observations-conflict? obs-a obs-a) => #f)
        (check (observations-conflict? obs-a obs-clean) => #f)
        ;; Commutative order-independent report
        (check (concurrent-reconciliation-report? rep1) => #t)
        (check (.ref rep1 'semantic-digest) => (.ref rep2 'semantic-digest))
        (check (.ref rep1 'conflict-free?) => #f)
        (check (.ref rep1 'silent-conflict-overwritten?) => #f)
        (check (.ref rep1 'quarantined-observation-ids) => '("obs-inv-a" "obs-inv-b"))
        (check (map (lambda (o) (.ref o 'observation-id)) (.ref rep1 'admitted-observations))
               => '("obs-inv-c"))
        (check (length (.ref rep1 'observation-conflicts)) => 1)
        (check (concurrent-observation-conflict? (car (.ref rep1 'observation-conflicts))) => #t)))

    (test-case "compatible concurrent reseals merge commutatively via pointwise max and clear WAL staleness"
      (let* ((r1 (make-evidence-reseal
                  "rs-1" "ev-net" subject-identity: "subj-net"
                  resealed-valid-time: 20 resealed-knowledge-time: 30
                  proposer-role: 'observed-fact))
             (r2 (make-evidence-reseal
                  "rs-2" "ev-net" subject-identity: "subj-net"
                  resealed-valid-time: 25 resealed-knowledge-time: 24
                  proposer-role: 'signed-attestation))
             (r-bad-subj (make-evidence-reseal
                          "rs-bad" "ev-proc" subject-identity: "subj-wrong"
                          resealed-valid-time: 25 resealed-knowledge-time: 25
                          proposer-role: 'observed-fact))
             (r-proc (make-evidence-reseal
                      "rs-proc" "ev-proc" subject-identity: "subj-proc"
                      resealed-valid-time: 25 resealed-knowledge-time: 25
                      proposer-role: 'observed-fact))
             (m12 (merge-compatible-evidence-reseals r1 r2))
             (m21 (merge-compatible-evidence-reseals r2 r1)))
        (check (reseals-compatible? r1 r2) => #t)
        (check (reseals-compatible? r-proc r-bad-subj) => #f)
        (check (merge-compatible-evidence-reseals r-proc r-bad-subj) => #f)
        ;; Commutative pointwise-max merge
        (check (.ref m12 'reseal-id) => (.ref m21 'reseal-id))
        (check (.ref m12 'resealed-valid-time) => 25)
        (check (.ref m12 'resealed-knowledge-time) => 30)
        (check (.ref m12 'proposer-role) => 'signed-attestation)
        ;; Incompatible concurrent reseals quarantined fail-closed
        (let ((rep (audit-and-reconcile-concurrent-observations-and-reseals
                    '() (list r1 r2 r-proc r-bad-subj))))
          (check (.ref rep 'conflict-free?) => #f)
          (check (.ref rep 'quarantined-reseal-ids) => '("rs-bad" "rs-proc"))
          (check (length (.ref rep 'reseal-conflicts)) => 1)
          (check (concurrent-reseal-conflict? (car (.ref rep 'reseal-conflicts))) => #t)
          (check (map (lambda (r) (.ref r 'evidence-id)) (.ref rep 'merged-reseals))
                 => '("ev-net")))
        ;; Merged reseal heals prior WAL invalidation on subj-net during counterfactual fork
        (let* ((ev-inst (agentic-ai-lab-temporal-instant
                         "mut-net-1:vt" +default-hypothesis-bitemporal-clock-domain+ 15 "test:journal" 'observed))
               (ig-inst (agentic-ai-lab-temporal-instant
                         "mut-net-1:kt" +default-hypothesis-bitemporal-clock-domain+ 22 "test:journal" 'observed))
               (mut (agentic-ai-lab-bitemporal-mutation
                     "mut-net-1" "subj-net"
                     (agentic-ai-lab-temporal-axes "mut-net-1" ev-inst ig-inst #f)))
               (fork-dirty
                (simulate-read-discriminator-counterfactual-fork
                 (make-fixture-evidence) (list mut) (make-fixture-hypotheses) (make-fixture-branches)
                 "B-split"
                 query-valid-time: 30 query-knowledge-time: 30
                 evidence-seals: (make-fixture-seals)))
               (fork-healed
                (simulate-read-discriminator-counterfactual-fork
                 (make-fixture-evidence) (list mut) (make-fixture-hypotheses) (make-fixture-branches)
                 "B-split"
                 reseals: (list r1 r2)
                 query-valid-time: 30 query-knowledge-time: 30
                 evidence-seals: (make-fixture-seals))))
          ;; Before merged reseal, H1 is lineage-invalidated -> only {H2, H3} surviving
          (check (.ref fork-dirty 'initial-surviving-hypothesis-ids) => '("H2" "H3"))
          ;; After commutative pointwise-max merge (vt=25, kt=30 >= mut vt=15, kt=22), H1 is healed!
          (check (.ref fork-healed 'initial-surviving-hypothesis-ids) => '("H1" "H2" "H3")))))))
