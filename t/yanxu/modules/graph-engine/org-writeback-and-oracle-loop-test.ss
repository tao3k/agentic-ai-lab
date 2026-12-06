;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Stage 3 Comprehensive Verification Suite:
;;; Parser-Verified Org-Edit Writeback, Slice 63 Discharge-Backed `TODO -> DONE`
;;; Gate, Idempotent Frontier Projection, Live Fused-Disclosure SynthesisOracle
;;; Loop, and Multi-File GovernanceHost Enrollment
;;; (`t/yanxu/modules/graph-engine/org-writeback-and-oracle-loop-test.ss`).

(import :std/test
        (only-in :std/list/list find)
        (only-in :std/string/misc string-contains)
        (only-in :clan/poo/object .o .ref)
        (only-in :tao3k/yuanxu/observability/testing-case yuanxu-test-case)
        (only-in :tao3k/agentic-ai-lab/modules/query/semantic/orgize-source-interface
                 make-org-section-spec
                 org-edit-set-todo
                 org-edit-delete-properties
                 org-edit-set-checkbox
                 org-edit-append-section)
        (only-in :tao3k/agentic-ai-lab/modules/ai-agentic-context/objects
                 AiAgenticContextSubtreeProposal.)
        (only-in :tao3k/agentic-ai-lab/modules/ai-agentic-context/org-contract/layers
                 org-context-layer-graph?
                 make-org-context-layer
                 extend-org-context-layer
                 make-memory-org-source-resolver
                 resolve-org-context-layers)
        (only-in :tao3k/agentic-ai-lab/modules/ai-agentic-context/funs-subtree-mediation
                 agentic-ai-lab-ai-agentic-context-org-subtree-digest)
        (only-in :tao3k/agentic-ai-lab/modules/ai-agentic-context/query-provider
                 context-query-host
                 context-query-current-source)
        (only-in :tao3k/agentic-ai-lab/modules/ai-agentic-context/governance-host
                 context-governance-host
                 context-governance-enroll-layer-graph!
                 context-governance-resolve-source
                 context-governance-source-resolver
                 context-governance-issue-token
                 context-governance-commit-subtree!)
        (only-in :tao3k/agentic-ai-lab/modules/graph-engine/obligation-graph
                 make-evidence-fact
                 make-synthesis-hole
                 obligation-graph-with-evidence)
        (only-in :tao3k/agentic-ai-lab/modules/graph-engine/org-context-compiler
                 org-context->obligation-graph
                 fused-ascent-reconcile-and-disclose)
        (only-in :tao3k/agentic-ai-lab/modules/graph-engine/org-context-writeback
                 org-writeback-receipt?
                 apply-governed-org-edits
                 project-frontier-to-org-edits
                 org-writeback-receipt->marlin-handoff)
        (only-in :tao3k/agentic-ai-lab/modules/graph-engine/synthesis-oracle
                 make-typed-org-context-patch
                 admit-synthesis-proposal
                 reconcile-to-fixed-point))

(export graph-engine-org-writeback-and-oracle-loop-test)

(def (rejected? thunk)
  (with-catch (lambda (_) #t) (lambda () (thunk) #f)))

(def stage3-contract-file-org
  (string-append
   ":PROPERTIES:\n"
   ":ID: stage3-policy-root\n"
   ":CONTRACT_ID: context.governance.rules.v1\n"
   ":CONTRACT_REVISION: 1\n"
   ":PROJECT_ID: agentic-ai-lab\n"
   ":END:\n"
   "#+title: Stage 3 Delivery Contract Policy\n\n"
   "* Document Contract: Require TASK_OWNER\n"
   ":PROPERTIES:\n"
   ":ID: s3-contract-doc-owner\n"
   ":CONTRACT_ID: contract.s3-task-owner.v1\n"
   ":CONTRACT_SCOPE: document\n"
   ":END:\n"
   "#+begin_src scheme :org-contract\n"
   "(assert-org-element \"s3.require-owner\" error\n"
   "  (bindings\n"
   "   (bind file-properties (org-elements property-drawer (child-of scope))))\n"
   "  (org-elements node-property (child-of file-properties)\n"
   "                (property key \"TASK_OWNER\"))\n"
   "  (expect exactly 1)\n"
   "  (message \"Delivery Org document must declare root :TASK_OWNER:\")\n"
   "  (fix \"Add :TASK_OWNER: to the root :PROPERTIES: drawer\"))\n"
   "#+end_src\n\n"
   "* Subtree Contract: Require REQUIRED_EVIDENCE\n"
   ":PROPERTIES:\n"
   ":ID: s3-contract-sub-ev\n"
   ":CONTRACT_ID: contract.s3-verified-deliverable.v1\n"
   ":CONTRACT_SCOPE: subtree\n"
   ":END:\n"
   "#+begin_src scheme :org-contract\n"
   "(assert-org-element \"s3.deliverable-evidence\" error\n"
   "  (bindings\n"
   "   (bind sec-props (org-elements property-drawer (child-of scope))))\n"
   "  (org-elements node-property (child-of sec-props)\n"
   "                (property key \"REQUIRED_EVIDENCE\"))\n"
   "  (expect exactly 1)\n"
   "  (message \"Verified deliverable must declare :REQUIRED_EVIDENCE:\")\n"
   "  (fix \"Preserve :REQUIRED_EVIDENCE: on every governed deliverable\"))\n"
   "#+end_src\n"))

(def upstream-audit-org
  (string-append
   ":PROPERTIES:\n"
   ":ID: upstream-audit-root\n"
   ":CONTRACT_ID: context.governance.rules.v1\n"
   ":CONTRACT_REVISION: 1\n"
   ":PROJECT_ID: agentic-ai-lab\n"
   ":END:\n"
   "#+title: Shared Upstream Security Gate\n\n"
   "* TODO Upstream Security Audit\n"
   ":PROPERTIES:\n"
   ":ID: gate-upstream-audit\n"
   ":OBLIGATION_KIND: gate\n"
   ":REQUIRED_EVIDENCE: ev:upstream-sec\n"
   ":MIN_TRUST_ROLE: observed-fact\n"
   ":DISCLOSURE_FLOOR: 2\n"
   ":END:\n"
   "Shared immutable upstream gate imported by feature work documents.\n"))

(def release-gates-org
  (string-append
   ":PROPERTIES:\n"
   ":ID: release-gates-root\n"
   ":CONTRACT_ID: context.governance.rules.v1\n"
   ":CONTRACT_REVISION: 1\n"
   ":PROJECT_ID: agentic-ai-lab\n"
   ":TASK_OWNER: agent/release-bot\n"
   ":END:\n"
   "#+title: Release Verification Gates\n\n"
   "* TODO Automated Test Suite Gate\n"
   ":PROPERTIES:\n"
   ":ID: gate-tests\n"
   ":CONTRACT_REF: contract.s3-verified-deliverable.v1\n"
   ":OBLIGATION_KIND: gate\n"
   ":REQUIRED_EVIDENCE: ev:tests-ok\n"
   ":MIN_TRUST_ROLE: observed-fact\n"
   ":DISCLOSURE_FLOOR: 2\n"
   ":END:\n"
   "- [ ] Run full regression matrix\n\n"
   "* TODO Human Release Sign-Off\n"
   ":PROPERTIES:\n"
   ":ID: gate-human-signoff\n"
   ":CONTRACT_REF: contract.s3-verified-deliverable.v1\n"
   ":OBLIGATION_KIND: gate\n"
   ":REQUIRED_EVIDENCE: ev:human-ok\n"
   ":MIN_TRUST_ROLE: user-intent\n"
   ":DISCLOSURE_FLOOR: 3\n"
   ":END:\n"
   "Requires explicit user-intent approval before marking DONE.\n"))

(def feature-delivery-org
  (string-append
   ":PROPERTIES:\n"
   ":ID: feature-delivery-root\n"
   ":CONTRACT_ID: context.governance.rules.v1\n"
   ":CONTRACT_REVISION: 1\n"
   ":PROJECT_ID: agentic-ai-lab\n"
   ":TASK_OWNER: agent/feature-worker\n"
   ":END:\n"
   "#+title: Feature Delivery Work Graph\n\n"
   "* TODO Ship Verified Feature\n"
   ":PROPERTIES:\n"
   ":ID: gate-feature-ship\n"
   ":CONTRACT_REF: contract.s3-verified-deliverable.v1\n"
   ":OBLIGATION_KIND: gate\n"
   ":DEPENDS_ON: gate-upstream-audit\n"
   ":REQUIRED_EVIDENCE: ev:feature-tests\n"
   ":MIN_TRUST_ROLE: observed-fact\n"
   ":DISCLOSURE_FLOOR: 2\n"
   ":END:\n"
   "Feature ship gate depending on imported upstream security audit.\n\n"
   "* TODO Blocked Production Cutover\n"
   ":PROPERTIES:\n"
   ":ID: gate-blocked-release\n"
   ":CONTRACT_REF: contract.s3-verified-deliverable.v1\n"
   ":OBLIGATION_KIND: gate\n"
   ":REQUIRED_EVIDENCE: ev:cutover-ready\n"
   ":ACTIVE_DEFEATERS: def:memory-leak\n"
   ":MIN_TRUST_ROLE: user-intent\n"
   ":DISCLOSURE_FLOOR: 3\n"
   ":END:\n"
   "Blocked on human review due to active memory-leak defeater.\n"))

(def oracle-loop-org
  (string-append
   ":PROPERTIES:\n"
   ":ID: oracle-loop-root\n"
   ":CONTRACT_ID: context.governance.rules.v1\n"
   ":CONTRACT_REVISION: 1\n"
   ":PROJECT_ID: agentic-ai-lab\n"
   ":TASK_OWNER: agent/oracle-worker\n"
   ":END:\n"
   "#+title: Live SynthesisOracle Org Context\n\n"
   "* TODO Architecture Synthesis Gate\n"
   ":PROPERTIES:\n"
   ":ID: gate-synthesis\n"
   ":CONTRACT_REF: contract.s3-verified-deliverable.v1\n"
   ":OBLIGATION_KIND: gate\n"
   ":REQUIRED_EVIDENCE: ev:arch-spec\n"
   ":MIN_TRUST_ROLE: observed-fact\n"
   ":DISCLOSURE_FLOOR: 2\n"
   ":END:\n"
   "Primary synthesis target focused for the stateless leaf oracle.\n\n"
   "* TODO Unrelated Background Note\n"
   ":PROPERTIES:\n"
   ":ID: gate-unrelated\n"
   ":CONTRACT_REF: contract.s3-verified-deliverable.v1\n"
   ":OBLIGATION_KIND: gate\n"
   ":REQUIRED_EVIDENCE: ev:bg-check\n"
   ":MIN_TRUST_ROLE: observed-fact\n"
   ":DISCLOSURE_FLOOR: 1\n"
   ":END:\n"
   "UNRELATED-BODY-MARKER should remain folded away at L1.\n\n"
   "* TODO Concurrency Safety Gate\n"
   ":PROPERTIES:\n"
   ":ID: gate-defeated\n"
   ":CONTRACT_REF: contract.s3-verified-deliverable.v1\n"
   ":OBLIGATION_KIND: gate\n"
   ":REQUIRED_EVIDENCE: ev:race-proof\n"
   ":ACTIVE_DEFEATERS: def:race-condition\n"
   ":MIN_TRUST_ROLE: user-intent\n"
   ":DISCLOSURE_FLOOR: 1\n"
   ":END:\n"
   "DEFEATER-UNMASKED-DETAIL must unfold to L3 automatically when defeater is active.\n"))

(def stage3-policy-layer
  (make-org-context-layer "policies/task-contract" role: 'policy source-path: "policies/task-contract.org"))

(def release-gates-layer
  (extend-org-context-layer stage3-policy-layer "release-gates" source-path: "release-gates.org"))

(def feature-delivery-layer
  (make-org-context-layer
   "work/feature-delivery"
   source-path: "work/feature-delivery.org"
   extends: (list stage3-policy-layer
                  (make-org-context-layer "shared/upstream-gate" source-path: "shared/upstream-gate.org"))))

(def oracle-loop-layer
  (extend-org-context-layer stage3-policy-layer "oracle-loop" source-path: "oracle-loop.org"))

(def graph-engine-org-writeback-and-oracle-loop-test
  (test-suite "Stage 3: Governed Org-Edit Writeback, Slice 63 DONE Gate & Live Oracle Loop"

    (yuanxu-test-case "1. Slice 63 Discharge-Backed TODO -> DONE gate blocks premature forgery and admits qualified discharge"
      (let* ((resolver (make-memory-org-source-resolver
                        (list (cons "policies/task-contract.org" stage3-contract-file-org)
                              (cons "release-gates.org" release-gates-org))))
             ;; 1a. model-proposal forging DONE on gate-tests with ZERO evidence -> blocked
             (wb-no-ev (apply-governed-org-edits
                        "release-gates.org"
                        release-gates-org
                        (list (org-edit-set-todo "gate-tests" "DONE"))
                        source-resolver: resolver
                        context-layer: release-gates-layer
                        proposer-role: 'model-proposal))
             ;; 1b. model-proposal forging DONE with only model-proposal-tier evidence -> STILL blocked!
             (wb-weak-ev (apply-governed-org-edits
                          "release-gates.org"
                          release-gates-org
                          (list (org-edit-set-todo "gate-tests" "DONE"))
                          source-resolver: resolver
                          context-layer: release-gates-layer
                          proposer-role: 'model-proposal
                          evidence: (list (make-evidence-fact
                                           "ev:tests-ok" "self-claim"
                                           origin-tier: 'model-proposal
                                           endorsed?: #t))))
             ;; 1c. observed-fact trying DONE on user-intent gate with only observed-fact evidence -> blocked!
             (wb-obs-on-user (apply-governed-org-edits
                              "release-gates.org"
                              release-gates-org
                              (list (org-edit-set-todo "gate-human-signoff" "DONE"))
                              source-resolver: resolver
                              context-layer: release-gates-layer
                              proposer-role: 'observed-fact
                              evidence: (list (make-evidence-fact
                                               "ev:human-ok" "ci-bot-claim"
                                               origin-tier: 'observed-fact
                                               endorsed?: #t))))
             ;; 1d. Qualified observed-fact evidence discharges gate-tests -> DONE admitted!
             (wb-ok-tests (apply-governed-org-edits
                           "release-gates.org"
                           release-gates-org
                           (list (org-edit-set-todo "gate-tests" "DONE"))
                           source-resolver: resolver
                           context-layer: release-gates-layer
                           proposer-role: 'model-proposal
                           evidence: (list (make-evidence-fact
                                            "ev:tests-ok" "ci-green"
                                            origin-tier: 'observed-fact
                                            endorsed?: #t))))
             ;; 1e. Qualified user-intent evidence discharges gate-human-signoff -> DONE admitted!
             (wb-ok-human (apply-governed-org-edits
                           "release-gates.org"
                           release-gates-org
                           (list (org-edit-set-todo "gate-human-signoff" "DONE"))
                           source-resolver: resolver
                           context-layer: release-gates-layer
                           proposer-role: 'observed-fact
                           evidence: (list (make-evidence-fact
                                            "ev:human-ok" "human-approved"
                                            origin-tier: 'user-intent
                                            endorsed?: #t)))))
        (check (org-writeback-receipt? wb-no-ev) => #t)
        (check (.ref wb-no-ev 'accepted?) => #f)
        (check (.ref wb-no-ev 'changed?) => #f)
        (check (.ref wb-no-ev 'reason) => 'premature-done-transition-blocked)
        (check (.ref wb-no-ev 'next-org-text) => #f)

        (check (.ref wb-weak-ev 'accepted?) => #f)
        (check (.ref wb-weak-ev 'reason) => 'premature-done-transition-blocked)

        (check (.ref wb-obs-on-user 'accepted?) => #f)
        (check (.ref wb-obs-on-user 'reason) => 'premature-done-transition-blocked)

        (check (org-writeback-receipt? wb-ok-tests) => #t)
        (check (.ref wb-ok-tests 'accepted?) => #t)
        (check (.ref wb-ok-tests 'changed?) => #t)
        (check (.ref wb-ok-tests 'reason) => 'org-writeback-admitted)
        (check (and (string-contains (.ref wb-ok-tests 'next-org-text) "* DONE Automated Test Suite Gate") #t) => #t)

        (check (.ref wb-ok-human 'accepted?) => #t)
        (check (.ref wb-ok-human 'changed?) => #t)
        (check (and (string-contains (.ref wb-ok-human 'next-org-text) "* DONE Human Release Sign-Off") #t) => #t)))

    (yuanxu-test-case "2. Official Orgize org-edit writeback enforces contracts and rejects non-op or property-stripping edits"
      (let* ((resolver (make-memory-org-source-resolver
                        (list (cons "policies/task-contract.org" stage3-contract-file-org)
                              (cons "release-gates.org" release-gates-org))))
             (new-subgate (make-org-section-spec
                           1 "Canary Telemetry Verification"
                           todo: "TODO"
                           properties: '(("ID" . "gate-canary")
                                         ("CONTRACT_REF" . "contract.s3-verified-deliverable.v1")
                                         ("OBLIGATION_KIND" . "gate")
                                         ("REQUIRED_EVIDENCE" . "ev:canary-ok")
                                         ("MIN_TRUST_ROLE" . "observed-fact")
                                         ("DISCLOSURE_FLOOR" . "2"))
                           body: "Verify p99 latency under canary load."))
             ;; 2a. Valid append-section + checkbox update -> admitted!
             (wb-valid (apply-governed-org-edits
                        "release-gates.org"
                        release-gates-org
                        (list (org-edit-set-checkbox "gate-tests" 0 #t)
                              (org-edit-append-section new-subgate))
                        source-resolver: resolver
                        context-layer: release-gates-layer
                        proposer-role: 'model-proposal))
             ;; 2b. Delete required :REQUIRED_EVIDENCE: property -> Fail-Closed!
             (wb-del-ev (apply-governed-org-edits
                         "release-gates.org"
                         release-gates-org
                         (list (org-edit-delete-properties "gate-tests" '("REQUIRED_EVIDENCE")))
                         source-resolver: resolver
                         context-layer: release-gates-layer
                         proposer-role: 'model-proposal))
             ;; 2c. Non-org-edit-op? rejected Fail-Closed!
             (wb-bad-op (apply-governed-org-edits
                         "release-gates.org"
                         release-gates-org
                         (list '(forged-raw-edit "gate-tests"))
                         source-resolver: resolver
                         context-layer: release-gates-layer
                         proposer-role: 'model-proposal)))
        (check (.ref wb-valid 'accepted?) => #t)
        (check (.ref wb-valid 'changed?) => #t)
        (check (.ref wb-valid 'edit-count) => 2)
        (check (and (string-contains (.ref wb-valid 'next-org-text) "- [X] Run full regression matrix") #t) => #t)
        (check (and (string-contains (.ref wb-valid 'next-org-text) ":ID: gate-canary") #t) => #t)
        (check (.ref wb-valid 'handoff-required?) => #t)
        (check (.ref wb-valid 'runtime-executed?) => #f)

        (check (.ref wb-del-ev 'accepted?) => #f)
        (check (.ref wb-del-ev 'next-org-text) => #f)

        (check (.ref wb-bad-op 'accepted?) => #f)
        (check (.ref wb-bad-op 'reason) => 'invalid-org-edit-op)))

    (yuanxu-test-case "3. Idempotent frontier writeback respects owned-document boundary and projects Marlin C-ABI handoff"
      (let* ((resolver (make-memory-org-source-resolver
                        (list (cons "policies/task-contract.org" stage3-contract-file-org)
                              (cons "shared/upstream-gate.org" upstream-audit-org)
                              (cons "work/feature-delivery.org" feature-delivery-org))))
             (ev-list (list (make-evidence-fact "ev:upstream-sec" "sec-pass" origin-tier: 'observed-fact endorsed?: #t)
                            (make-evidence-fact "ev:feature-tests" "unit-pass" origin-tier: 'observed-fact endorsed?: #t)))
             (compiled1 (org-context->obligation-graph
                         feature-delivery-layer
                         graph-id: "s3-feature"
                         source-id: "work/feature-delivery.org"
                         source-resolver: resolver
                         cut: 3
                         evidence: ev-list))
             (fused1 (fused-ascent-reconcile-and-disclose compiled1))
             (wb1 (project-frontier-to-org-edits
                   fused1
                   "work/feature-delivery.org"
                   feature-delivery-org
                   source-resolver: resolver
                   context-layer: feature-delivery-layer
                   proposer-role: 'observed-fact))
             (next-txt (.ref wb1 'next-org-text))
             (handoff (org-writeback-receipt->marlin-handoff wb1))
             (vec (.ref handoff 'c-abi-vector))
             ;; Second pass on already-updated document MUST converge with 0 edits (Slice 63 Section 3)!
             (resolver2 (make-memory-org-source-resolver
                         (list (cons "policies/task-contract.org" stage3-contract-file-org)
                               (cons "shared/upstream-gate.org" upstream-audit-org)
                               (cons "work/feature-delivery.org" next-txt))))
             (compiled2 (org-context->obligation-graph
                         feature-delivery-layer
                         graph-id: "s3-feature-2"
                         source-id: "work/feature-delivery.org"
                         source-resolver: resolver2
                         cut: 3
                         evidence: ev-list))
             (fused2 (fused-ascent-reconcile-and-disclose compiled2))
             (wb2 (project-frontier-to-org-edits
                   fused2
                   "work/feature-delivery.org"
                   next-txt
                   source-resolver: resolver2
                   context-layer: feature-delivery-layer
                   proposer-role: 'observed-fact)))
        (check (org-writeback-receipt? wb1) => #t)
        (check (.ref wb1 'accepted?) => #t)
        (check (.ref wb1 'changed?) => #t)
        (check (.ref wb1 'source-path) => "work/feature-delivery.org")
        ;; Entry-owned discharged gate marked DONE + stamped
        (check (and (string-contains next-txt "* DONE Ship Verified Feature") #t) => #t)
        (check (and (string-contains next-txt ":DISCHARGED_AT_CUT: cut-3") #t) => #t)
        (check (and (string-contains next-txt ":FRONTIER_STATUS: discharged") #t) => #t)
        ;; Entry-owned defeated gate keeps native Org TODO keyword + stamped blocked properties
        (check (and (string-contains next-txt "* TODO Blocked Production Cutover") #t) => #t)
        (check (and (string-contains next-txt ":BLOCKED_AT_CUT: cut-3") #t) => #t)
        (check (and (string-contains next-txt ":FRONTIER_STATUS: blocked-on-human") #t) => #t)
        ;; Owned-document boundary: imported upstream gate NEVER mutated into entry text!
        (check (not (string-contains next-txt "Upstream Security Audit")) => #t)
        (check (equal? (resolver "shared/upstream-gate.org") upstream-audit-org) => #t)
        ;; Idempotent second pass: 0 edits, unchanged!
        (check (.ref wb2 'accepted?) => #t)
        (check (.ref wb2 'changed?) => #f)
        (check (.ref wb2 'edit-count) => 0)
        (check (.ref wb2 'reason) => 'org-writeback-noop-converged)
        (check (.ref wb2 'next-org-text) => next-txt)
        ;; Pure Marlin handoff contract
        (check (.ref handoff 'handoff-required?) => #t)
        (check (.ref handoff 'runtime-executed?) => #f)
        (check (.ref handoff 'action-authorized?) => #f)
        (check (vector-length vec) => 8)
        (check (vector-ref vec 0) => "work/feature-delivery.org")
        (check (vector-ref vec 1) => #t)
        (check (vector-ref vec 7) => next-txt)))

    (yuanxu-test-case "4. Closed-loop reconcile-to-fixed-point feeds live fused L0..L3 disclosure and gates typed-org-context-patch"
      (let* ((resolver (make-memory-org-source-resolver
                        (list (cons "policies/task-contract.org" stage3-contract-file-org)
                              (cons "oracle-loop.org" oracle-loop-org))))
             (hole (make-synthesis-hole
                    "hole-arch-plan"
                    "gate-synthesis"
                    description: "Synthesize verification sub-gate for architecture spec"))
             (compiled (org-context->obligation-graph
                        oracle-loop-layer
                        graph-id: "s3-oracle-loop"
                        source-id: "oracle-loop.org"
                        source-resolver: resolver
                        synthesis-holes: (list hole)))
             (g0 (.ref compiled 'obligation-graph))
             (ctx-spec (.o (source-path := "oracle-loop.org")
                           (org-text := oracle-loop-org)
                           (source-resolver := resolver)
                           (context-layer := oracle-loop-layer)
                           (compiled-context-graph := compiled)))
             (seen-disclosed-org #f)
             (seen-disclosure-graph #f)
             ;; Positive oracle: inspects real L0..L3 progressive Org and appends a compliant sub-gate
             (good-oracle
              (lambda (_hole assembly _hyps)
                (set! seen-disclosed-org (.ref assembly 'disclosed-org-text))
                (set! seen-disclosure-graph (.ref assembly 'disclosure-graph))
                (make-typed-org-context-patch
                 "oracle-loop.org"
                 oracle-loop-org
                 (list (org-edit-append-section
                        (make-org-section-spec
                         1 "Oracle Synthesized Proof Gate"
                         todo: "TODO"
                         properties: '(("ID" . "gate-added-by-oracle")
                                       ("CONTRACT_REF" . "contract.s3-verified-deliverable.v1")
                                       ("OBLIGATION_KIND" . "gate")
                                       ("REQUIRED_EVIDENCE" . "ev:oracle-proof")
                                       ("MIN_TRUST_ROLE" . "observed-fact")
                                       ("DISCLOSURE_FLOOR" . "2"))
                         body: "Synthesized verification sub-gate.")))
                 source-resolver: resolver
                 context-layer: oracle-loop-layer
                 proposer-role: 'model-proposal)))
             (rep-ok (reconcile-to-fixed-point g0 oracle-fn: good-oracle context-spec: ctx-spec))
             (final-obs (map (lambda (o) (.ref o 'obligation-id))
                             (.ref (.ref rep-ok 'graph) 'obligations)))
             (wb-ok (.ref rep-ok 'latest-org-writeback-receipt))
             ;; Negative Control A: Oracle tries self-escalation to `system-policy` -> blocked!
             (escalating-oracle
              (lambda (_hole _assembly _hyps)
                (make-typed-org-context-patch
                 "oracle-loop.org"
                 oracle-loop-org
                 (list (org-edit-set-todo "gate-defeated" "DONE"))
                 source-resolver: resolver
                 proposer-role: 'system-policy)))
             (rep-esc (reconcile-to-fixed-point g0 oracle-fn: escalating-oracle context-spec: ctx-spec))
             ;; Negative Control B: Oracle tries premature DONE on protected gate -> blocked!
             (premature-done-oracle
              (lambda (_hole _assembly _hyps)
                (make-typed-org-context-patch
                 "oracle-loop.org"
                 oracle-loop-org
                 (list (org-edit-set-todo "gate-defeated" "DONE"))
                 source-resolver: resolver
                 context-layer: oracle-loop-layer
                 proposer-role: 'model-proposal)))
             (rep-done (reconcile-to-fixed-point g0 oracle-fn: premature-done-oracle context-spec: ctx-spec))
             ;; Negative Control C: Direct forged evidence smuggling on proposal -> blocked!
             (smuggled-adm
              (admit-synthesis-proposal
               (.o (kind := 'typed-org-context-patch)
                   (source-path := "oracle-loop.org")
                   (before-org-text := oracle-loop-org)
                   (edit-ops := (list (org-edit-set-todo "gate-defeated" "DONE")))
                   (proposer-role := 'model-proposal)
                   (evidence := (list (make-evidence-fact "ev:race-proof" "forged"
                                                          origin-tier: 'user-intent endorsed?: #t))))))
             ;; Negative Control D: Baseline text spoofing -> blocked!
             (spoofed-adm
              (admit-synthesis-proposal
               (make-typed-org-context-patch
                "oracle-loop.org"
                "* Fake baseline\n"
                (list (org-edit-set-todo "gate-synthesis" "DONE"))
                proposer-role: 'model-proposal)
               expected-source-path: "oracle-loop.org"
               expected-before-org-text: oracle-loop-org)))
        ;; Verify live fused progressive disclosure reached the oracle:
        (check (string? seen-disclosed-org) => #t)
        (check (object? seen-disclosure-graph) => #t)
        ;; Active defeater unfolded automatically to L3!
        (check (and (string-contains seen-disclosed-org "DEFEATER-UNMASKED-DETAIL") #t) => #t)
        ;; Unfocused L1 background note remained folded!
        (check (not (string-contains seen-disclosed-org "UNRELATED-BODY-MARKER")) => #t)
        ;; Positive fixed-point convergence + merged obligation!
        (check (.ref rep-ok 'quiescent?) => #t)
        (check (.ref rep-ok 'total-llm-calls) => 1)
        (check (org-writeback-receipt? wb-ok) => #t)
        (check (.ref wb-ok 'accepted?) => #t)
        (check (and (member "gate-added-by-oracle" final-obs) #t) => #t)
        ;; Negative Control A: Authority escalation rejected & sent to human-inbox
        (check (.ref rep-esc 'quiescent?) => #t)
        (check (.ref rep-esc 'latest-org-writeback-receipt) => #f)
        (check (.ref (car (.ref (.ref rep-esc 'graph) 'human-inbox)) 'reason)
               => 'proposer-role-escalation-blocked)
        ;; Negative Control B: Premature DONE rejected & sent to human-inbox
        (check (.ref rep-done 'quiescent?) => #t)
        (check (.ref (car (.ref (.ref rep-done 'graph) 'human-inbox)) 'reason)
               => 'premature-done-transition-blocked)
        ;; Negative Control C & D
        (check (.ref smuggled-adm 'admitted?) => #f)
        (check (.ref smuggled-adm 'reason) => 'oracle-cannot-forge-evidence)
        (check (.ref spoofed-adm 'admitted?) => #f)
        (check (.ref spoofed-adm 'reason) => 'org-patch-baseline-mismatch)))

    (yuanxu-test-case "5. Multi-file governance-host enrolls OrgImportGraph and subtree-commit rejects inline :org-contract violations"
      (let* ((hosted-rules-org
              (string-append
               ":PROPERTIES:\n"
               ":ID: hosted-rules-root\n"
               ":CONTRACT_ID: context.governance.rules.v1\n"
               ":CONTRACT_REVISION: 1\n"
               ":PROJECT_ID: agentic-ai-lab\n"
               ":END:\n"
               "#+title: Hosted Rules\n"))
             (hosted-work-org
              (string-append
               ":PROPERTIES:\n"
               ":ID: hosted-work-root\n"
               ":CONTRACT_ID: context.governance.work.v1\n"
               ":CONTRACT_REVISION: 1\n"
               ":PROJECT_ID: agentic-ai-lab\n"
               ":END:\n"
               "#+title: Hosted Work Document\n\n"
               "* Inline Checklist Contract\n"
               ":PROPERTIES:\n"
               ":ID: hosted-inline-contract\n"
               ":CONTRACT_ID: contract.hosted-checklist.v1\n"
               ":CONTRACT_SCOPE: document\n"
               ":END:\n"
               "#+begin_src scheme :org-contract\n"
               "(assert-org-element \"hosted.require-list\" error\n"
               "  (bindings)\n"
               "  (org-elements plain-list (descendant-of scope))\n"
               "  (expect at-least 1)\n"
               "  (message \"Hosted work document must keep at least one Org list\")\n"
               "  (fix \"Keep at least one list item in the implementation section\"))\n"
               "#+end_src\n\n"
               "* Implementation Subtree\n"
               ":PROPERTIES:\n"
               ":ID: sec-impl\n"
               ":CUSTOM_ID: sec-impl\n"
               ":ARCH_COMPONENT: stage3-runtime\n"
               ":AGENT_ID: agent/impl-01\n"
               ":TASK_ID: task/impl-stage3\n"
               ":END:\n"
               "- [ ] Initial governed checklist item\n"))
             (resolver (make-memory-org-source-resolver
                        (list (cons "policies/hosted-rules.org" hosted-rules-org)
                              (cons "work/hosted-work.org" hosted-work-org))))
             (hosted-layer (make-org-context-layer
                            "work/hosted-work"
                            source-path: "work/hosted-work.org"
                            extends: (list (make-org-context-layer "policies/hosted-rules" source-path: "policies/hosted-rules.org"))))
             (ig (resolve-org-context-layers hosted-layer resolver))
             (qhost (context-query-host))
             (ghost (context-governance-host qhost "s3-host-seed" "sha256:s3-policy-v1"))
             (enrolled (context-governance-enroll-layer-graph! ghost ig))
             (live-resolver (context-governance-source-resolver ghost))
             (before-commit-text (live-resolver "work/hosted-work.org"))
             (work-cut1 (context-query-current-source qhost "work/hosted-work.org"))
             (dig1 (agentic-ai-lab-ai-agentic-context-org-subtree-digest work-cut1 "sec-impl"))
             ;; Bad body removes the only plain-list -> violates inline :org-contract!
             (bad-prop (.o (:: @ AiAgenticContextSubtreeProposal.)
                           (source-id := "work/hosted-work.org")
                           (base-generation := 1)
                           (target-property-id := "sec-impl")
                           (agent-id := "agent/impl-01")
                           (task-id := "task/impl-stage3")
                           (session-id := "sess-s3-bad")
                           (expected-subtree-digest := dig1)
                           (replacement-body := "Plain paragraph with zero list items.\n")
                           (nonce := "s3-nonce-bad")
                           (lease-id := "lease-s3-1")))
             (tok-bad (context-governance-issue-token ghost bad-prop 10 100))
             (res-bad (context-governance-commit-subtree! ghost bad-prop (.ref tok-bad 'token) 15))
             (gen-after-bad (.ref (context-query-current-source qhost "work/hosted-work.org") 'generation))
             ;; Good body preserves plain-list -> committed to generation 2!
             (good-prop (.o (:: @ AiAgenticContextSubtreeProposal.)
                            (source-id := "work/hosted-work.org")
                            (base-generation := 1)
                            (target-property-id := "sec-impl")
                            (agent-id := "agent/impl-01")
                            (task-id := "task/impl-stage3")
                            (session-id := "sess-s3-good")
                            (expected-subtree-digest := dig1)
                            (replacement-body := "- [X] Completed governed checklist item\n")
                            (nonce := "s3-nonce-good")
                            (lease-id := "lease-s3-1")))
             (tok-good (context-governance-issue-token ghost good-prop 20 100))
             (res-good (context-governance-commit-subtree! ghost good-prop (.ref tok-good 'token) 25)))
        (check (org-context-layer-graph? ig) => #t)
        (check (length enrolled) => 2)
        (check (context-governance-resolve-source ghost "policies/hosted-rules.org") => hosted-rules-org)
        (check before-commit-text => hosted-work-org)
        ;; Workspace escape rejected Fail-Closed by live resolver!
        (check (rejected? (lambda () (live-resolver "../etc/passwd.org"))) => #t)
        ;; Inline :org-contract violation blocked without advancing generation!
        (check (.ref tok-bad 'accepted?) => #t)
        (check (.ref res-bad 'accepted?) => #f)
        (check (.ref res-bad 'reason) => 'inline-org-contract-violated)
        (check gen-after-bad => 1)
        ;; Compliant edit commits cleanly to generation 2 and live resolver reflects it immediately!
        (check (.ref tok-good 'accepted?) => #t)
        (check (.ref res-good 'accepted?) => #t)
        (check (.ref res-good 'committed-generation) => 2)
        (check (.ref (context-query-current-source qhost "work/hosted-work.org") 'generation) => 2)
        (check (and (string-contains (live-resolver "work/hosted-work.org")
                                     "- [X] Completed governed checklist item")
                    #t)
               => #t)))))
