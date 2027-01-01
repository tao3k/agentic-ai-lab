;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Pure POO Bounded-Horizon Sequential Read-Discriminator Decision Tree &
;;; Trust-Floor Gated Multi-Investigator Conflict Adjudication tests
;;; (Lean 4 Slice 82).

(import :std/test
        (only-in :clan/poo/object .ref)
        (only-in :tao3k/agentic-ai-lab/modules/evidence-assessment/hypothesis-branch-matrix
                 make-evidence-lineage-node
                 make-competing-hypothesis-spec
                 make-hypothesis-branch-proposal-spec)
        (only-in :tao3k/agentic-ai-lab/modules/evidence-assessment/hypothesis-journal-projection
                 +default-hypothesis-bitemporal-clock-domain+
                 make-evidence-bitemporal-seal)
        (only-in :tao3k/agentic-ai-lab/modules/evidence-assessment/hypothesis-observation-reseal
                 make-discriminator-observation)
        (only-in :tao3k/agentic-ai-lab/modules/evidence-assessment/hypothesis-counterfactual-fork
                 audit-and-reconcile-concurrent-observations-and-reseals)
        (only-in :tao3k/agentic-ai-lab/modules/evidence-assessment/hypothesis-decision-tree
                 +max-decision-tree-depth+
                 +conflict-adjudication-trust-floor+
                 adjudicator-role-eligible?
                 conflict-adjudication-spec?
                 make-conflict-adjudication
                 validate-conflict-adjudication
                 adjudicated-reconciliation-report?
                 reconcile-observations-with-adjudications
                 bounded-decision-tree-node?
                 bounded-decision-tree-plan?
                 decision-tree-all-read-discriminators?
                 plan-bounded-read-discriminator-tree))

(export hypothesis-decision-tree-test)

(def (make-fixture-evidence)
  (list
   (make-evidence-lineage-node "ev-1" strong?: #t fresh?: #t retracted?: #f)
   (make-evidence-lineage-node "ev-2" strong?: #t fresh?: #t retracted?: #f)))

(def (make-fixture-seals)
  (list
   (make-evidence-bitemporal-seal "ev-1" subject-identity: "subj-1"
                                  sealed-valid-time: 10 sealed-knowledge-time: 10)
   (make-evidence-bitemporal-seal "ev-2" subject-identity: "subj-2"
                                  sealed-valid-time: 10 sealed-knowledge-time: 10)))

(def (make-four-hypotheses (m1 0) (f1 95) (m2 10) (f2 10) (m3 20) (f3 5) (m4 99) (f4 1))
  (list
   (make-competing-hypothesis-spec
    "H1" "East odd lateral movement"
    supporting-evidence-ids: '("ev-1")
    open-questions: '("Q-east-odd")
    missing-claim-count: m1
    model-fit-score: f1)
   (make-competing-hypothesis-spec
    "H2" "East even token replay"
    supporting-evidence-ids: '("ev-1")
    open-questions: '("Q-east-even")
    missing-claim-count: m2
    model-fit-score: f2)
   (make-competing-hypothesis-spec
    "H3" "West odd kernel hook"
    supporting-evidence-ids: '("ev-2")
    open-questions: '("Q-west-odd")
    missing-claim-count: m3
    model-fit-score: f3)
   (make-competing-hypothesis-spec
    "H4" "West even supply-chain artifact"
    supporting-evidence-ids: '("ev-2")
    open-questions: '("Q-west-even")
    missing-claim-count: m4
    model-fit-score: f4)))

(def (make-fixture-branches)
  (list
   (make-hypothesis-branch-proposal-spec
    "B-coarse" "Inspect east/west ingress telemetry"
    proposer: "investigator"
    branch-kind: 'read-discriminator
    evidence-refs: '("ev-1")
    predicted-observations: '(("H1" . "east") ("H2" . "east") ("H3" . "west") ("H4" . "west"))
    cell-impacts: '(("H1" . benign-observation)
                    ("H2" . benign-observation)
                    ("H3" . benign-observation)
                    ("H4" . benign-observation)))
   (make-hypothesis-branch-proposal-spec
    "B-fine" "Inspect odd/even process audit ring"
    proposer: "investigator"
    branch-kind: 'read-discriminator
    evidence-refs: '("ev-2")
    predicted-observations: '(("H1" . "odd") ("H2" . "even") ("H3" . "odd") ("H4" . "even"))
    cell-impacts: '(("H1" . benign-observation)
                    ("H2" . benign-observation)
                    ("H3" . benign-observation)
                    ("H4" . benign-observation)))
   (make-hypothesis-branch-proposal-spec
    "B-nuke" "Destructive live memory wipe & host quarantine"
    proposer: "agent"
    branch-kind: 'destructive-remediation
    evidence-refs: '("ev-1")
    predicted-observations: '(("H1" . "s1") ("H2" . "s2") ("H3" . "s3") ("H4" . "s4"))
    cell-impacts: '(("H1" . destructive-under-alternative)
                    ("H2" . destructive-under-alternative)
                    ("H3" . destructive-under-alternative)
                    ("H4" . destructive-under-alternative)))))

(def hypothesis-decision-tree-test
  (test-suite "Bounded-horizon read-discriminator decision tree and conflict adjudication (Slice 82)"

    (test-case "bounded decision tree excludes destructive branches, enforces depth cap, and improves monotonically"
      (let* ((hyps (make-four-hypotheses))
             (branches (make-fixture-branches))
             (ev (make-fixture-evidence))
             (seals (make-fixture-seals))
             (costs '(("B-coarse" . 2) ("B-fine" . 3) ("B-nuke" . 1)))
             (plan-d1 (plan-bounded-read-discriminator-tree
                       hypotheses: hyps
                       branches: branches
                       evidence-nodes: ev
                       evidence-seals: seals
                       query-valid-time: 10
                       query-knowledge-time: 10
                       branch-costs: costs
                       max-depth: 1))
             (plan-d2 (plan-bounded-read-discriminator-tree
                       hypotheses: hyps
                       branches: branches
                       evidence-nodes: ev
                       evidence-seals: seals
                       query-valid-time: 10
                       query-knowledge-time: 10
                       branch-costs: costs
                       max-depth: 2))
             (plan-d99 (plan-bounded-read-discriminator-tree
                        hypotheses: hyps
                        branches: branches
                        evidence-nodes: ev
                        evidence-seals: seals
                        query-valid-time: 10
                        query-knowledge-time: 10
                        branch-costs: costs
                        max-depth: 99)))
        ;; Type & zero-authority & WAL purity checks
        (check (bounded-decision-tree-plan? plan-d1) => #t)
        (check (bounded-decision-tree-plan? plan-d2) => #t)
        (check (bounded-decision-tree-plan? plan-d99) => #t)
        (check (.ref plan-d1 'wal-mutated?) => #f)
        (check (.ref plan-d1 'replay-scope) => 'hypothetical)
        (check (.ref plan-d1 'favored-path-collapsed?) => #f)
        (check (.ref plan-d1 'missing-claim-likelihood-inferred?) => #f)
        (check (.ref plan-d1 'action-authorized?) => #f)
        (check (.ref plan-d1 'grants-tool-execution?) => #f)
        (check (.ref plan-d1 'authorizes-effect?) => #f)
        ;; Destructive branch B-nuke is strictly excluded at EVERY depth
        (check (.ref plan-d1 'all-nodes-read-discriminators?) => #t)
        (check (.ref plan-d2 'all-nodes-read-discriminators?) => #t)
        (check (.ref plan-d99 'all-nodes-read-discriminators?) => #t)
        (check (decision-tree-all-read-discriminators? (.ref plan-d2 'root-node)) => #t)
        (check (.ref plan-d2 'excluded-destructive-branch-ids) => '("B-nuke"))
        ;; Depth 1: cheapest read-discriminator B-coarse splits 4 -> 2 worst-case
        (check (.ref plan-d1 'initial-surviving-count) => 4)
        (check (.ref plan-d1 'tree-depth) => 1)
        (check (.ref plan-d1 'worst-case-remaining-surviving) => 2)
        (check (.ref plan-d1 'guaranteed-eliminated-count) => 2)
        (check (.ref plan-d1 'recommended-first-branch-id) => "B-coarse")
        (check (.ref plan-d1 'worst-case-total-cost) => 2)
        ;; Depth 2: sequential B-coarse -> B-fine isolates 4 -> 1 worst-case (monotone!)
        (check (.ref plan-d2 'tree-depth) => 2)
        (check (.ref plan-d2 'worst-case-remaining-surviving) => 1)
        (check (.ref plan-d2 'guaranteed-eliminated-count) => 3)
        (check (.ref plan-d2 'worst-case-total-cost) => 5)
        (check (< (.ref plan-d2 'worst-case-remaining-surviving)
                  (.ref plan-d1 'worst-case-remaining-surviving)) => #t)
        ;; Depth cap: requested 99 is capped at +max-decision-tree-depth+ (3)
        (check (.ref plan-d99 'effective-max-depth) => +max-decision-tree-depth+)
        (check (<= (.ref plan-d99 'tree-depth) +max-decision-tree-depth+) => #t)
        (check (.ref plan-d99 'worst-case-remaining-surviving) => 1)))

    (test-case "bounded decision tree is bit-for-bit invariant to missing-claim-count and model-fit-score"
      (let* ((hyps-a (make-four-hypotheses 0 99 10 20 30 5 40 1))
             (hyps-b (make-four-hypotheses 9999 1 0 99999 777 888 2 50000))
             (branches (make-fixture-branches))
             (ev (make-fixture-evidence))
             (seals (make-fixture-seals))
             (costs '(("B-coarse" . 2) ("B-fine" . 3) ("B-nuke" . 1)))
             (plan-a (plan-bounded-read-discriminator-tree
                      hypotheses: hyps-a branches: branches
                      evidence-nodes: ev evidence-seals: seals
                      query-valid-time: 10 query-knowledge-time: 10
                      branch-costs: costs max-depth: 2))
             (plan-b (plan-bounded-read-discriminator-tree
                      hypotheses: hyps-b branches: branches
                      evidence-nodes: ev evidence-seals: seals
                      query-valid-time: 10 query-knowledge-time: 10
                      branch-costs: costs max-depth: 2)))
        (check (.ref plan-a 'semantic-digest) => (.ref plan-b 'semantic-digest))
        (check (.ref plan-a 'recommended-first-branch-id) => (.ref plan-b 'recommended-first-branch-id))
        (check (.ref plan-a 'worst-case-remaining-surviving) => (.ref plan-b 'worst-case-remaining-surviving))
        (check (.ref plan-a 'worst-case-total-cost) => (.ref plan-b 'worst-case-total-cost))))

    (test-case "trust-floor gated conflict adjudication fails closed below signed-attestation and converges cleanly when attested"
      (let* ((hyps (make-four-hypotheses))
             (branches (make-fixture-branches))
             (ev (make-fixture-evidence))
             (seals (make-fixture-seals))
             (obs-a (make-discriminator-observation
                     "obs-a" "B-coarse" "ev-obs-a" "east"
                     branch-kind: 'read-discriminator
                     proposer-role: 'observed-fact
                     observed-valid-time: 10
                     observed-knowledge-time: 10
                     requested-strong-witness?: #t))
             (obs-b (make-discriminator-observation
                     "obs-b" "B-coarse" "ev-obs-b" "west"
                     branch-kind: 'read-discriminator
                     proposer-role: 'observed-fact
                     observed-valid-time: 10
                     observed-knowledge-time: 10
                     requested-strong-witness?: #t))
             (raw-obs (list obs-a obs-b))
             (base-report (audit-and-reconcile-concurrent-observations-and-reseals raw-obs '()))
             (conflicts (.ref base-report 'observation-conflicts))
             (conflict-digest (.ref (car conflicts) 'digest)))
        ;; Trust floor predicate checks
        (check (adjudicator-role-eligible? 'model-proposal) => #f)
        (check (adjudicator-role-eligible? 'operator-draft) => #f)
        (check (adjudicator-role-eligible? 'observed-fact) => #f)
        (check (adjudicator-role-eligible? 'signed-attestation) => #t)
        (check (length conflicts) => 1)
        ;; Fail-closed rejections: model-proposal, operator-draft, peer observed-fact,
        ;; wrong conflict digest, wrong clock domain, unknown winning observation id
        (for-each
         (lambda (bad-role)
           (check-exception
            (validate-conflict-adjudication
             (make-conflict-adjudication
              adjudication-id: "adj-low"
              conflict-digest: conflict-digest
              adjudicator-role: bad-role
              decision: 'select-observation
              winning-observation-id: "obs-a"
              adjudicated-valid-time: 11
              adjudicated-knowledge-time: 11)
             conflicts)
            error?))
         '(model-proposal operator-draft observed-fact))
        (check-exception
         (validate-conflict-adjudication
          (make-conflict-adjudication
           adjudication-id: "adj-bad-digest"
           conflict-digest: "sha256:0000deadbeef"
           adjudicator-role: 'signed-attestation
           decision: 'select-observation
           winning-observation-id: "obs-a")
          conflicts)
         error?)
        (check-exception
         (validate-conflict-adjudication
          (make-conflict-adjudication
           adjudication-id: "adj-bad-clock"
           conflict-digest: conflict-digest
           adjudicator-role: 'signed-attestation
           decision: 'select-observation
           winning-observation-id: "obs-a"
           clock-domain: "other-clock")
          conflicts)
         error?)
        (check-exception
         (validate-conflict-adjudication
          (make-conflict-adjudication
           adjudication-id: "adj-unknown-win"
           conflict-digest: conflict-digest
           adjudicator-role: 'signed-attestation
           decision: 'select-observation
           winning-observation-id: "obs-nonexistent")
          conflicts)
         error?)
        ;; Unadjudicated baseline: both quarantined, all 4 hypotheses still surviving
        (let ((unadj-plan (plan-bounded-read-discriminator-tree
                           hypotheses: hyps branches: branches
                           evidence-nodes: ev evidence-seals: seals
                           query-valid-time: 10 query-knowledge-time: 10
                           observations: raw-obs max-depth: 1)))
          (check (.ref unadj-plan 'initial-surviving-count) => 4)
          (check (.ref (.ref unadj-plan 'adjudicated-reconciliation-report) 'conflict-free?) => #f))
        ;; Signed-attestation mark-inconclusive: preserves raw history, keeps both quarantined, all 4 survive
        (let* ((inc-adj (make-conflict-adjudication
                         adjudication-id: "adj-inc"
                         conflict-digest: conflict-digest
                         adjudicator-role: 'signed-attestation
                         decision: 'mark-inconclusive
                         adjudicated-valid-time: 11
                         adjudicated-knowledge-time: 11
                         rationale: "Both sensors had overlapping clock jitter"))
               (inc-rep (reconcile-observations-with-adjudications raw-obs '() (list inc-adj)))
               (inc-plan (plan-bounded-read-discriminator-tree
                          hypotheses: hyps branches: branches
                          evidence-nodes: ev evidence-seals: seals
                          query-valid-time: 10 query-knowledge-time: 10
                          observations: raw-obs adjudications: (list inc-adj)
                          max-depth: 1)))
          (check (conflict-adjudication-spec? inc-adj) => #t)
          (check (adjudicated-reconciliation-report? inc-rep) => #t)
          (check (length (.ref inc-rep 'raw-observations)) => 2)
          (check (length (.ref inc-rep 'admitted-observations)) => 0)
          (check (.ref inc-rep 'inconclusive-conflict-digests) => (list conflict-digest))
          (check (.ref inc-plan 'initial-surviving-count) => 4)
          (check (.ref inc-rep 'action-authorized?) => #f))
        ;; Signed-attestation select-observation ("obs-a"): preserves BOTH raw observations,
        ;; supersedes "obs-b", admits ONLY "obs-a", eliminates H3/H4 -> surviving=("H1" "H2"),
        ;; and depth-1 tree picks "B-fine" to isolate down to worst-case=1!
        (let* ((sel-adj (make-conflict-adjudication
                         adjudication-id: "adj-win-a"
                         conflict-digest: conflict-digest
                         adjudicator-role: 'signed-attestation
                         decision: 'select-observation
                         winning-observation-id: "obs-a"
                         adjudicated-valid-time: 12
                         adjudicated-knowledge-time: 12
                         rationale: "Hardware TPM log corroborates obs-a"))
               (sel-rep (reconcile-observations-with-adjudications raw-obs '() (list sel-adj)))
               (sel-plan (plan-bounded-read-discriminator-tree
                          hypotheses: hyps branches: branches
                          evidence-nodes: ev evidence-seals: seals
                          query-valid-time: 12 query-knowledge-time: 12
                          observations: raw-obs adjudications: (list sel-adj)
                          max-depth: 1)))
          (check (adjudicated-reconciliation-report? sel-rep) => #t)
          (check (length (.ref sel-rep 'raw-observations)) => 2)
          (check (map (lambda (o) (.ref o 'observation-id))
                      (.ref sel-rep 'admitted-observations)) => '("obs-a"))
          (check (.ref sel-rep 'superseded-observation-ids) => '("obs-b"))
          (check (.ref sel-rep 'quarantined-observation-ids) => '())
          (check (.ref sel-rep 'conflict-free?) => #t)
          (check (.ref sel-plan 'initial-surviving-hypothesis-ids) => '("H1" "H2"))
          (check (.ref sel-plan 'initial-surviving-count) => 2)
          (check (.ref sel-plan 'recommended-first-branch-id) => "B-fine")
          (check (.ref sel-plan 'worst-case-remaining-surviving) => 1)
          (check (.ref sel-plan 'guaranteed-eliminated-count) => 1)
          (check (.ref sel-plan 'wal-mutated?) => #f)
          (check (.ref sel-plan 'action-authorized?) => #f))))))
