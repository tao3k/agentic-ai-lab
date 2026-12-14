;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Competing-Hypotheses Multi-Branch Security Inference & Transitive
;;; Evidence-Lineage Soundness Suite (Lean 4 Slice 77 / Stage 18).

(import :std/test
        (only-in :clan/poo/object .o .ref)
        (only-in :std/list/list every find)
        (only-in :tao3k/agentic-ai-lab/modules/evidence-assessment/hypothesis-branch-matrix
                 HypothesisBranchMatrixPolicy.
                 DefaultHypothesisBranchMatrixPolicy
                 make-evidence-lineage-node
                 make-competing-hypothesis-spec
                 make-hypothesis-branch-proposal-spec
                 hypothesis-branch-matrix-result?
                 evaluate-competing-hypothesis-matrix))

(export hypothesis-branch-matrix-test)

(def (find-verdict res bid)
  (find (lambda (v) (equal? (.ref v 'branch-id) bid))
        (.ref res 'branch-verdicts)))

(def (find-hyp res hid)
  (find (lambda (h) (equal? (.ref h 'hypothesis-id) hid))
        (.ref res 'hypotheses)))

(def (make-base-nodes (retract-root? #f))
  (list
   (make-evidence-lineage-node "ev-root" retracted?: retract-root? strong?: #t fresh?: #t)
   (make-evidence-lineage-node "ev-mid" premise-ids: '("ev-root") strong?: #t fresh?: #t)
   (make-evidence-lineage-node "ev-leaf" premise-ids: '("ev-mid") strong?: #t fresh?: #t)
   (make-evidence-lineage-node "ev-indep" strong?: #t fresh?: #t)
   (make-evidence-lineage-node "ev-weak-contra" strong?: #f fresh?: #t)
   (make-evidence-lineage-node "ev-strong-contra" strong?: #t fresh?: #t)))

(def (make-base-hypotheses (missing-a 0) (fit-a 10) (missing-b 0) (fit-b 10))
  (list
   (make-competing-hypothesis-spec
    "H1-compromised-key"
    "Signing key exfiltrated from CI runner"
    supporting-evidence-ids: '("ev-leaf")
    contradicting-evidence-ids: '("ev-weak-contra")
    open-questions: '("Was KMS audit log rotated?")
    missing-claim-count: missing-a
    model-fit-score: fit-a)
   (make-competing-hypothesis-spec
    "H2-misconfigured-policy"
    "Deployment policy drifted during release"
    supporting-evidence-ids: '("ev-indep")
    contradicting-evidence-ids: '()
    open-questions: '("Which PR changed IAM role?")
    missing-claim-count: missing-b
    model-fit-score: fit-b)
   (make-competing-hypothesis-spec
    "H3-refuted-insider"
    "Manual console override by operator"
    supporting-evidence-ids: '("ev-indep")
    contradicting-evidence-ids: '("ev-strong-contra")
    open-questions: '("Confirm MFA session token")
    missing-claim-count: 9
    model-fit-score: 99)))

(def (make-base-branches)
  (list
   (make-hypothesis-branch-proposal-spec
    "B1-read-kms-log"
    "Inspect immutable KMS signature log"
    proposer: "investigator-alice"
    branch-kind: 'read-discriminator
    evidence-refs: '("ev-indep")
    predicted-observations: '(("H1-compromised-key" . "foreign-ip-sign")
                              ("H2-misconfigured-policy" . "ci-ip-sign")
                              ("H3-refuted-insider" . "console-ip-sign"))
    cell-impacts: '(("H1-compromised-key" . benign-observation)
                    ("H2-misconfigured-policy" . benign-observation)
                    ("H3-refuted-insider" . benign-observation)))
   (make-hypothesis-branch-proposal-spec
    "B2-revoke-prod-key"
    "Revoke production signing key immediately"
    proposer: "agent-responder"
    branch-kind: 'destructive-remediation
    evidence-refs: '("ev-indep")
    predicted-observations: '(("H1-compromised-key" . "stops-attacker")
                              ("H2-misconfigured-policy" . "breaks-ci-deploy")
                              ("H3-refuted-insider" . "no-effect"))
    cell-impacts: '(("H1-compromised-key" . benign-observation)
                    ("H2-misconfigured-policy" . destructive-under-alternative)
                    ("H3-refuted-insider" . benign-observation)))
   (make-hypothesis-branch-proposal-spec
    "B3-safe-quarantine"
    "Isolate staging shadow replica without touching prod"
    proposer: "agent-responder"
    branch-kind: 'destructive-remediation
    evidence-refs: '("ev-indep")
    predicted-observations: '(("H1-compromised-key" . "replica-isolated")
                              ("H2-misconfigured-policy" . "replica-isolated")
                              ("H3-refuted-insider" . "replica-isolated"))
    cell-impacts: '(("H1-compromised-key" . benign-observation)
                    ("H2-misconfigured-policy" . benign-observation)
                    ("H3-refuted-insider" . destructive-under-alternative)))))

(def hypothesis-branch-matrix-test
  (test-suite "hypothesis-branch-matrix"
    (test-case "total B x H evaluation, weak vs strong contradiction, heuristic invariance, and non-authority"
      (let* ((nodes (make-base-nodes #f))
             (hyps1 (make-base-hypotheses 0 10 0 10))
             (hyps2 (make-base-hypotheses 42 999 7 1))
             (branches (make-base-branches))
             (pol-non-exh DefaultHypothesisBranchMatrixPolicy)
             (pol-exh (.o (:: @ HypothesisBranchMatrixPolicy.) (claims-exhaustive? := #t)))
             (r1 (evaluate-competing-hypothesis-matrix nodes hyps1 branches policy: pol-exh))
             (r2 (evaluate-competing-hypothesis-matrix nodes hyps2 branches policy: pol-exh))
             (r-non-exh (evaluate-competing-hypothesis-matrix nodes hyps1 branches policy: pol-non-exh)))
        (check (hypothesis-branch-matrix-result? r1) => #t)
        ;; Exact |B| * |H| = 3 * 3 = 9 cells (zero favored-path pruning)
        (check (.ref r1 'hypothesis-count) => 3)
        (check (.ref r1 'branch-count) => 3)
        (check (.ref r1 'cell-count) => 9)
        ;; Weak contra does NOT refute H1; strong contra refutes H3 with witness
        (check (.ref r1 'surviving-hypothesis-ids)
               => '("H1-compromised-key" "H2-misconfigured-policy"))
        (check (.ref r1 'contradicted-hypothesis-ids)
               => '("H3-refuted-insider"))
        (check (.ref r1 'lineage-invalidated-hypothesis-ids) => '())
        (check (.ref (find-hyp r1 "H1-compromised-key") 'strong-contradiction-witnesses) => '())
        (check (.ref (find-hyp r1 "H3-refuted-insider") 'strong-contradiction-witnesses)
               => '("ev-strong-contra"))
        ;; B1 discriminates surviving pair H1 <> H2
        (let ((v1 (find-verdict r1 "B1-read-kms-log"))
              (v2 (find-verdict r1 "B2-revoke-prod-key"))
              (v3 (find-verdict r1 "B3-safe-quarantine"))
              (v3-non-exh (find-verdict r-non-exh "B3-safe-quarantine")))
          (check (.ref v1 'discriminates-surviving-pair?) => #t)
          (check (.ref v1 'discriminating-pairs) => '("H1-compromised-key<>H2-misconfigured-policy"))
          (check (.ref v1 'safe-for-all-surviving?) => #t)
          ;; B2 is destructive under surviving H2 -> blocked even when exhaustive!
          (check (.ref v2 'safe-for-all-surviving?) => #f)
          (check (.ref v2 'unsafe-surviving-hypotheses) => '("H2-misconfigured-policy"))
          (check (.ref v2 'destructive-admissible?) => #f)
          ;; B3 is benign under all surviving hypotheses (H3 was refuted with strong witness)
          (check (.ref v3 'safe-for-all-surviving?) => #t)
          (check (.ref v3 'destructive-admissible?) => #t)
          ;; Non-exhaustive policy blocks B3 via omitted-alternatives guard!
          (check (.ref v3-non-exh 'omission-blocked?) => #t)
          (check (.ref v3-non-exh 'destructive-admissible?) => #f))
        ;; Strict heuristic invariance against missing-claim-count & model-fit-score
        (check (.ref r1 'semantic-digest) => (.ref r2 'semantic-digest))
        ;; Unconditional zero authority on result, every cell, and every branch verdict
        (check (.ref r1 'authenticates-evidence?) => #f)
        (check (.ref r1 'establishes-attribution?) => #f)
        (check (.ref r1 'grants-tool-execution?) => #f)
        (check (.ref r1 'authorizes-effect?) => #f)
        (check (.ref r1 'runtime-executed?) => #f)
        (check (every (lambda (c)
                        (and (not (.ref c 'authenticates-evidence?))
                             (not (.ref c 'establishes-attribution?))
                             (not (.ref c 'grants-tool-execution?))
                             (not (.ref c 'authorizes-effect?))))
                      (.ref r1 'cells))
               => #t)
        (check (every (lambda (bv)
                        (and (not (.ref bv 'authenticates-evidence?))
                             (not (.ref bv 'establishes-attribution?))
                             (not (.ref bv 'grants-tool-execution?))
                             (not (.ref bv 'authorizes-effect?))))
                      (.ref r1 'branch-verdicts))
               => #t)))

    (test-case "N-hop transitive evidence-lineage retraction isolates independent lineages and blocks destructive branches"
      (let* ((nodes (make-base-nodes #t))
             (hyps (make-base-hypotheses))
             (branches (make-base-branches))
             (pol-exh (.o (:: @ HypothesisBranchMatrixPolicy.) (claims-exhaustive? := #t)))
             (r (evaluate-competing-hypothesis-matrix nodes hyps branches policy: pol-exh)))
        ;; ev-root retracted -> ev-mid -> ev-leaf ALL invalidated transitively!
        (check (.ref r 'invalidated-evidence-ids) => '("ev-leaf" "ev-mid" "ev-root"))
        ;; H1 depends on ev-leaf -> lineage-invalidated; H2 (ev-indep) stays surviving!
        (check (.ref r 'lineage-invalidated-hypothesis-ids) => '("H1-compromised-key"))
        (check (.ref r 'surviving-hypothesis-ids) => '("H2-misconfigured-policy"))
        (check (.ref (find-hyp r "H1-compromised-key") 'stale-lineage-refs) => '("ev-leaf"))
        (check (.ref (find-hyp r "H2-misconfigured-policy") 'stale-lineage-refs) => '())
        ;; All 3 hypotheses still preserved in full 3 x 3 matrix
        (check (.ref r 'cell-count) => 9)
        ;; B3 destructive branch now blocked by lineage-blocked?
        (let ((v3 (find-verdict r "B3-safe-quarantine")))
          (check (.ref v3 'lineage-blocked?) => #t)
          (check (.ref v3 'destructive-admissible?) => #f))))

    (test-case "bounded branch cap and duplicate IDs fail closed"
      (let* ((nodes (make-base-nodes #f))
             (hyps (make-base-hypotheses))
             (branches (make-base-branches))
             (pol-cap (.o (:: @ HypothesisBranchMatrixPolicy.) (max-branches := 2))))
        (check-exception
         (evaluate-competing-hypothesis-matrix nodes hyps branches policy: pol-cap)
         true)
        (check-exception
         (evaluate-competing-hypothesis-matrix nodes hyps (list (car branches) (car branches)))
         true)))))
