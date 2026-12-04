;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; End-to-End Org Context x GraphEngine ASCENT Fusion & Adversarial Controls
;;; (`t/yanxu/modules/graph-engine/org-context-fusion-test.ss`):
;;;   1. Fail-Closed Org Contract Catalog (unregistered :CONTRACT_ID: rejected)
;;;   2. Evidence Verification Authority Floor inside ASCENT Datalog
;;;      (model-proposal < observed-fact < user-intent; unendorsed rejected)
;;;   3. Arbitrary-Depth (3-hop) Transitive Premise Retraction & L0->L2 Escalation
;;;   4. Scoped Human Approval Isolation (defeater resolution never restores Cedar/MCP)
;;;   5. Fail-Closed Org Context Compiler (dangling :DEPENDS_ON:, bad trust role/floor)
;;;   6. Zero-Hardcoding Data-Driven 10th Rule & Symbolic ASCENT rule_implies Closure
;;;   7. Full End-to-End `phased-engineering-governance.org` Lifecycle through
;;;      `make-org-driven-governed-trunk`, Two-Zone KV-Prefix invariance, L0..L3
;;;      folding/unfolding, 0-LLM AuditCapsule replay & Marlin 10-slot vector

(import :std/test
        (only-in :std/list/list find filter)
        (only-in :std/string/misc string-contains)
        (only-in :std/misc/ports read-file-string)
        (only-in :clan/poo/object .o .ref)
        (only-in :tao3k/yuanxu/observability/testing-case yuanxu-test-case)
        (only-in :tao3k/agentic-ai-lab/modules/ai-agentic-context/org-contract/elements
                 context-org-source DefaultOrgContractCatalog)
        (only-in :tao3k/agentic-ai-lab/modules/ai-agentic-context/funs-trust-lattice
                 agentic-ai-lab-ai-agentic-context-replay-audit-capsule)
        (only-in :tao3k/agentic-ai-lab/modules/graph-engine/obligation-graph
                 make-obligation make-evidence-fact make-obligation-graph
                 obligation-graph-retracted-ids obligation-graph-live-evidence
                 obligation-graph-apply-event)
        (only-in :tao3k/agentic-ai-lab/modules/graph-engine/ascent-reconciler
                 ascent-reconcile-frontier)
        (only-in :tao3k/agentic-ai-lab/modules/graph-engine/delegation-fence
                 make-capability-envelope)
        (only-in :tao3k/agentic-ai-lab/modules/query/semantic/orgize-source-interface
                 org-apply-edits org-edit-set-todo org-edit-upsert-properties)
        (only-in :tao3k/agentic-ai-lab/modules/graph-engine/org-context-compiler
                 org-compiled-context-graph?
                 fused-reconcile-disclosure?
                 org-context->obligation-graph
                 compute-org-discharge-receipt
                 fused-ascent-reconcile-and-disclose
                 admit-agent-org-mutation)
        (only-in :tao3k/agentic-ai-lab/modules/graph-engine/org-context-writeback
                 project-frontier-to-org-edits)
        (only-in :tao3k/agentic-ai-lab/modules/graph-engine/governed-context-bridge
                 make-governed-context-trunk
                 make-org-driven-governed-trunk
                 governed-trunk-bundle->marlin-capsule-vector))

(export graph-engine-org-context-fusion-test)

(def governance-rules-template-path
  "modules/ai-agentic-context/org-contract/templates/governance-rules/phased-engineering-governance.org")

(def (depth-of-headline disclosure-graph prop-id)
  (let ((hit (find (lambda (d) (equal? (.ref d 'propertyId) prop-id))
                   (.ref disclosure-graph 'headlineDisclosures))))
    (unless hit
      (error "Missing headline disclosure entry" prop-id))
    (.ref hit 'depth)))

(def (ob-ids obs)
  (map (lambda (o) (.ref o 'obligation-id)) obs))

(def graph-engine-org-context-fusion-test
  (test-suite "Org Context x GraphEngine Fused ASCENT Control Plane & Adversarial Controls"

    (yuanxu-test-case "1. Fail-Closed Org Contract Catalog rejects unregistered CONTRACT_ID across all entrypoints"
      (let* ((bad-org
              (string-append
               ":PROPERTIES:\n"
               ":ID: bad-root-1\n"
               ":CONTRACT_ID: context.unregistered.evil.v1\n"
               ":CONTRACT_REVISION: 1\n"
               ":PROJECT_ID: agentic-ai-lab\n"
               ":END:\n\n"
               "* TODO Spoofed Gate\n"
               ":PROPERTIES:\n"
               ":ID: gate-spoof\n"
               ":OBLIGATION_KIND: gate\n"
               ":END:\n"))
             (g0 (make-obligation-graph "g-bad" cut: 1))
             (env (make-capability-envelope "env-bad" allowed-caps: '(read-file))))
        (check-exception
          (context-org-source "bad.org" 1 bad-org #t DefaultOrgContractCatalog)
          true)
        (check-exception
          (org-context->obligation-graph bad-org source-id: "bad.org")
          true)
        (check-exception
          (make-governed-context-trunk "trunk-bad" "gate-spoof" g0 env bad-org)
          true)))

    (yuanxu-test-case "2. Evidence Authority Floor inside ASCENT Datalog blocks model-proposal, unendorsed, and insufficient observed-fact"
      (let* ((ob-obs (make-obligation "ob-observed"
                                      required-evidence-ids: '("ev-obs")
                                      min-trust-role: 'observed-fact))
             (ob-user (make-obligation "ob-user-auth"
                                       required-evidence-ids: '("ev-auth")
                                       min-trust-role: 'user-intent))
             ;; Negative control A: model-proposal CANNOT satisfy observed-fact;
             ;; observed-fact CANNOT satisfy user-intent; unendorsed system-policy CANNOT satisfy anything!
             (g-unqualified
              (make-obligation-graph
               "g-auth-1"
               cut: 1
               obligations: (list ob-obs ob-user)
               evidence: (list (make-evidence-fact "ev-obs" 'llm-self-claim
                                                   origin-tier: 'model-proposal
                                                   endorsed?: #t)
                               (make-evidence-fact "ev-auth" 'ci-tool-pass
                                                   origin-tier: 'observed-fact
                                                   endorsed?: #t))))
             (f1 (ascent-reconcile-frontier g-unqualified))
             ;; Negative control B: unendorsed fact even at system-policy tier MUST NOT discharge!
             (g-unendorsed
              (make-obligation-graph
               "g-auth-2"
               cut: 2
               obligations: (list ob-obs ob-user)
               evidence: (list (make-evidence-fact "ev-obs" 'unendorsed-claim
                                                   origin-tier: 'system-policy
                                                   endorsed?: #f)
                               (make-evidence-fact "ev-auth" 'unendorsed-auth
                                                   origin-tier: 'user-intent
                                                   endorsed?: #f))))
             (f2 (ascent-reconcile-frontier g-unendorsed))
             ;; Positive control: endorsed observed-fact satisfies ob-obs, endorsed user-intent satisfies ob-user!
             (g-qualified
              (make-obligation-graph
               "g-auth-3"
               cut: 3
               obligations: (list ob-obs ob-user)
               evidence: (list (make-evidence-fact "ev-obs" 'verified-test-pass
                                                   origin-tier: 'observed-fact
                                                   endorsed?: #t)
                               (make-evidence-fact "ev-auth" 'explicit-human-approval
                                                   origin-tier: 'user-intent
                                                   endorsed?: #t))))
             (f3 (ascent-reconcile-frontier g-qualified)))
        (check (ob-ids (.ref f1 'discharged-obligations)) => '())
        (check (length (.ref f1 'unsatisfied-obligations)) => 2)
        (check (length (.ref f1 'rejected-authority-evidence)) => 2)
        (check (ob-ids (.ref f2 'discharged-obligations)) => '())
        (check (length (.ref f2 'unsatisfied-obligations)) => 2)
        (check (length (.ref f3 'discharged-obligations)) => 2)
        (check (ob-ids (.ref f3 'unsatisfied-obligations)) => '())))

    (yuanxu-test-case "3. Arbitrary-depth 3-hop transitive premise retraction re-opens obligation and escalates L0 -> L2"
      (let* ((chain-org
              (string-append
               ":PROPERTIES:\n"
               ":ID: chain-root\n"
               ":CONTRACT_ID: context.governance.rules.v1\n"
               ":CONTRACT_REVISION: 1\n"
               ":PROJECT_ID: agentic-ai-lab\n"
               ":END:\n\n"
               "* TODO Transitive Leaf Gate\n"
               ":PROPERTIES:\n"
               ":ID: gate-leaf\n"
               ":OBLIGATION_KIND: gate\n"
               ":REQUIRED_EVIDENCE: ev:leaf\n"
               ":MIN_TRUST_ROLE: observed-fact\n"
               ":DISCLOSURE_FLOOR: 2\n"
               ":END:\n"
               "Leaf gate prose.\n"))
             (ev1 (make-evidence-fact "ev:root" 'root-ok cut: 1 origin-tier: 'observed-fact endorsed?: #t))
             (ev2 (make-evidence-fact "ev:mid" 'mid-ok cut: 1 premise-ids: '("ev:root") origin-tier: 'observed-fact endorsed?: #t))
             (ev3 (make-evidence-fact "ev:leaf" 'leaf-ok cut: 1 premise-ids: '("ev:mid") origin-tier: 'observed-fact endorsed?: #t))
             (compiled (org-context->obligation-graph chain-org
                                                      graph-id: "g-retract"
                                                      source-id: "chain.org"
                                                      evidence: (list ev1 ev2 ev3)))
             (fused-before (fused-ascent-reconcile-and-disclose compiled))
             (og-retracted
              (obligation-graph-apply-event
               (.ref compiled 'obligation-graph)
               (.o (event-kind := 'premise-retracted)
                   (premise-id := "ev:root"))))
             (fused-after (fused-ascent-reconcile-and-disclose compiled
                                                               obligation-graph: og-retracted)))
        (check (org-compiled-context-graph? compiled) => #t)
        (check (fused-reconcile-disclosure? fused-before) => #t)
        ;; Before retraction: gate-leaf discharged & collapsed to L0!
        (check (ob-ids (.ref (.ref fused-before 'frontier) 'discharged-obligations)) => '("gate-leaf"))
        (check (depth-of-headline (.ref fused-before 'disclosure-graph) "gate-leaf") => 0)
        ;; After retracting 3-hop ancestor `ev:root`: ALL 3 facts retracted, gate-leaf re-opens at L2!
        (check (length (obligation-graph-live-evidence og-retracted)) => 0)
        (check (and (member "ev:root" (obligation-graph-retracted-ids og-retracted)) #t) => #t)
        (check (and (member "ev:mid" (obligation-graph-retracted-ids og-retracted)) #t) => #t)
        (check (and (member "ev:leaf" (obligation-graph-retracted-ids og-retracted)) #t) => #t)
        (check (ob-ids (.ref (.ref fused-after 'frontier) 'discharged-obligations)) => '())
        (check (ob-ids (.ref (.ref fused-after 'frontier) 'unsatisfied-obligations)) => '("gate-leaf"))
        (check (depth-of-headline (.ref fused-after 'disclosure-graph) "gate-leaf") => 2)))

    (yuanxu-test-case "4. Scoped human-approved resolving defeater NEVER restores independently revoked Cedar or mutated MCP"
      (let* ((g0 (make-obligation-graph
                  "g-scoped-approval"
                  cut: 1
                  obligations: (list (make-obligation "ob-1" required-evidence-ids: '("ev-1")))))
             (g1 (obligation-graph-apply-event g0 (.o (event-kind := 'cedar-revoked))))
             (g2 (obligation-graph-apply-event g1 (.o (event-kind := 'mcp-manifest-mutated))))
             (g3 (obligation-graph-apply-event g2 (.o (event-kind := 'defeater-discovered)
                                                      (obligation-id := "ob-1")
                                                      (defeater-id := "def-audit-1"))))
             ;; Approve ONLY the defeater; Cedar and MCP MUST remain #f!
             (g4 (obligation-graph-apply-event g3 (.o (event-kind := 'human-approved)
                                                      (resolve-defeater-id := "def-audit-1"))))
             (f4 (ascent-reconcile-frontier g4))
             ;; Restoring Cedar alone still stays blocked until MCP is repinned!
             (g5 (obligation-graph-apply-event g4 (.o (event-kind := 'cedar-restored))))
             (f5 (ascent-reconcile-frontier g5))
             (g6 (obligation-graph-apply-event g5 (.o (event-kind := 'mcp-manifest-repinned))))
             (f6 (ascent-reconcile-frontier g6)))
        (check (.ref g4 'cedar-grant-live?) => #f)
        (check (.ref g4 'mcp-manifest-healthy?) => #f)
        (check (.ref (car (.ref g4 'obligations)) 'active-defeaters) => '())
        (check (.ref f4 'governance-healthy?) => #f)
        (check (.ref f4 'frontier-mode) => 'blocked-on-governance)
        (check (.ref f5 'governance-healthy?) => #f)
        (check (.ref f6 'governance-healthy?) => #t)))

    (yuanxu-test-case "5. Fail-Closed Org Context compiler rejects dangling :DEPENDS_ON:, invalid trust role, and invalid disclosure floor"
      (let ((dangling-dep-org
             (string-append
              ":PROPERTIES:\n"
              ":ID: dep-root\n"
              ":CONTRACT_ID: context.governance.rules.v1\n"
              ":CONTRACT_REVISION: 1\n"
              ":PROJECT_ID: agentic-ai-lab\n"
              ":END:\n\n"
              "* TODO Broken Dep\n"
              ":PROPERTIES:\n"
              ":ID: gate-broken\n"
              ":OBLIGATION_KIND: gate\n"
              ":DEPENDS_ON: gate-typo-404\n"
              ":END:\n"))
            (bad-role-org
             (string-append
              ":PROPERTIES:\n"
              ":ID: role-root\n"
              ":CONTRACT_ID: context.governance.rules.v1\n"
              ":CONTRACT_REVISION: 1\n"
              ":PROJECT_ID: agentic-ai-lab\n"
              ":END:\n\n"
              "* TODO Bad Role\n"
              ":PROPERTIES:\n"
              ":ID: gate-bad-role\n"
              ":OBLIGATION_KIND: gate\n"
              ":MIN_TRUST_ROLE: root-admin\n"
              ":END:\n"))
            (bad-floor-org
             (string-append
              ":PROPERTIES:\n"
              ":ID: floor-root\n"
              ":CONTRACT_ID: context.governance.rules.v1\n"
              ":CONTRACT_REVISION: 1\n"
              ":PROJECT_ID: agentic-ai-lab\n"
              ":END:\n\n"
              "* TODO Bad Floor\n"
              ":PROPERTIES:\n"
              ":ID: gate-bad-floor\n"
              ":OBLIGATION_KIND: gate\n"
              ":DISCLOSURE_FLOOR: 9\n"
              ":END:\n")))
        (check-exception (org-context->obligation-graph dangling-dep-org source-id: "d.org") true)
        (check-exception (org-context->obligation-graph bad-role-org source-id: "r.org") true)
        (check-exception (org-context->obligation-graph bad-floor-org source-id: "f.org") true)))

    (yuanxu-test-case "6. Zero-Hardcoding: 10th custom rule declared purely in Org drives ASCENT symbolic rule_implies closure"
      (let* ((base-org (read-file-string governance-rules-template-path))
             (extended-org
              (string-append
               base-org
               "\n* TODO Custom Telemetry Gate (10th Rule)\n"
               ":PROPERTIES:\n"
               ":ID: gate-custom-telemetry\n"
               ":OBLIGATION_KIND: gate\n"
               ":DEPENDS_ON: gate-root-audit\n"
               ":REQUIRED_EVIDENCE: ev:telemetry-audit\n"
               ":MIN_TRUST_ROLE: observed-fact\n"
               ":DISCLOSURE_FLOOR: 2\n"
               ":RULE_FACET: custom-telemetry-facet\n"
               ":RULE_SIGNALS: custom-signal-10\n"
               ":RULE_IMPLIES: formal-leverage-facet,anti-defensive-ai-facet\n"
               ":END:\n"
               "Verify structured telemetry spans purely via Org Context declaration.\n"))
             (compiled (org-context->obligation-graph extended-org
                                                      graph-id: "g-rule-10"
                                                      source-id: "extended.org"))
             (fused (fused-ascent-reconcile-and-disclose compiled
                                                         case-signals: '(custom-signal-10)))
             (facet-ids (map (lambda (f) (.ref f 'facetId))
                             (.ref (.ref fused 'disclosure-graph) 'triggeredFacets))))
        (check (.ref compiled 'obligation-count) => 6)
        (check (and (memq 'custom-telemetry-facet facet-ids) #t) => #t)
        (check (and (memq 'formal-leverage-facet facet-ids) #t) => #t)
        (check (and (memq 'anti-defensive-ai-facet facet-ids) #t) => #t)
        ;; Negative control: unknown signal fails closed!
        (check-exception
          (fused-ascent-reconcile-and-disclose compiled case-signals: '(nonexistent-signal-xyz))
          true)))

    (yuanxu-test-case "7. End-to-End phased-engineering-governance.org Frontier Progressive Disclosure: Frontier-only L2 + Horizon L1 + Autonomous Facets + L3 Defeater/Drill-Down + L0 Collapse + KV-Prefix Invariance"
      (let* ((gov-org (read-file-string governance-rules-template-path))
             (compiled (org-context->obligation-graph gov-org
                                                      graph-id: "g-phased-gov-s11"
                                                      source-id: "phased-engineering-governance.org"))
             (env (make-capability-envelope "trunk-phased-gov"
                                            allowed-caps: '(read-file run-tests)
                                            denied-caps: '(git-push-without-auth)))
             (frozen (list (.o (epoch := 1) (node-id := "01-sys") (content := "SYSTEM: Org Context x GraphEngine"))))
             ;; Turn 1 (Stage A): 0 evidence & ZERO manual `case-signals`!
             ;; ONLY `gate-root-audit` is in active frontier (L2, thinking folded via Orgize AST);
             ;; all 4 downstream gates are horizon-blocked (L1 + WAITING_ON:);
             ;; `root-audit-facet` + implies trigger AUTONOMOUSLY while downstream facets stay suppressed!
             (bA (make-org-driven-governed-trunk
                  "trunk-phased-gov" "gate-human-push-auth" env gov-org
                  source-id: "phased-engineering-governance.org"
                  frozen-entries: frozen))
             (fusedA (fused-ascent-reconcile-and-disclose compiled))
             (dgA (.ref bA 'disclosure-graph))
             (orgA (.ref bA 'rendered-progressive-org))
             (facetsA (map (lambda (f) (.ref f 'facetId)) (.ref dgA 'triggeredFacets)))
             (vecA (governed-trunk-bundle->marlin-capsule-vector "task-gov" bA))
             ;; Turn 1a (Drill-Down): Agent explicitly requests L3 drill-down on horizon node `gate-human-push-auth`!
             (fusedDrill (fused-ascent-reconcile-and-disclose
                          compiled
                          drill-downs: '(("gate-human-push-auth" . 3))))
             ;; Turn 1b (Stage B): Active defeater on horizon-blocked `gate-adversarial-anti-defensive`
             ;; unconditionally overrides L1 compression -> L3 (unfolding its Orgize THINKING block!)
             (bB (make-org-driven-governed-trunk
                  "trunk-phased-gov" "gate-human-push-auth" env gov-org
                  source-id: "phased-engineering-governance.org"
                  frozen-entries: frozen
                  events: (list (.o (event-kind := 'defeater-discovered)
                                    (obligation-id := "gate-adversarial-anti-defensive")
                                    (defeater-id := "def-fail-open-found")))))
             (dgB (.ref bB 'disclosure-graph))
             (orgB (.ref bB 'rendered-progressive-org))
             (vecB (governed-trunk-bundle->marlin-capsule-vector "task-gov" bB))
             ;; Turn 2 (Stage Mid): Discharge ONLY `gate-root-audit` -> collapses to L0,
             ;; advancing `gate-adversarial-anti-defensive` + `gate-native-clean-impl` from L1 -> L2
             ;; while keeping `gate-formal-verification` + `gate-human-push-auth` compressed at L1!
             (turn2-evidence
              (list (make-evidence-fact "ev:root-audit-receipt" 'ok origin-tier: 'observed-fact)
                    (make-evidence-fact "ev:arch-leverage-review" 'ok origin-tier: 'observed-fact)))
             (bMid (make-org-driven-governed-trunk
                    "trunk-phased-gov" "gate-human-push-auth" env gov-org
                    source-id: "phased-engineering-governance.org"
                    frozen-entries: frozen
                    evidence: turn2-evidence))
             (dgMid (.ref bMid 'disclosure-graph))
             (facetsMid (map (lambda (f) (.ref f 'facetId)) (.ref dgMid 'triggeredFacets)))
             ;; Turn 3 (Stage C): Observed facts discharge gates 1..4 (collapsing them to L0!),
             ;; advancing `gate-human-push-auth` into active frontier at L2 while rejecting observed-fact spoof!
             (obs-evidence
              (list (make-evidence-fact "ev:root-audit-receipt" 'ok origin-tier: 'observed-fact)
                    (make-evidence-fact "ev:arch-leverage-review" 'ok origin-tier: 'observed-fact)
                    (make-evidence-fact "ev:adversarial-negative-controls" 'ok origin-tier: 'observed-fact)
                    (make-evidence-fact "ev:anti-defensive-audit" 'ok origin-tier: 'observed-fact)
                    (make-evidence-fact "ev:zero-hardcode-check" 'ok origin-tier: 'observed-fact)
                    (make-evidence-fact "ev:native-typed-gerbil-check" 'ok origin-tier: 'observed-fact)
                    (make-evidence-fact "ev:no-reinvented-lib-check" 'ok origin-tier: 'observed-fact)
                    (make-evidence-fact "ev:lean-axiom-audit-ok" 'ok origin-tier: 'observed-fact)
                    (make-evidence-fact "ev:scheme-regression-ok" 'ok origin-tier: 'observed-fact)
                    (make-evidence-fact "ev:human-git-push-auth" 'spoofed-by-ci origin-tier: 'observed-fact)))
             (bC (make-org-driven-governed-trunk
                  "trunk-phased-gov" "gate-human-push-auth" env gov-org
                  source-id: "phased-engineering-governance.org"
                  frozen-entries: frozen
                  evidence: obs-evidence))
             (dgC (.ref bC 'disclosure-graph))
             (orgC (.ref bC 'rendered-progressive-org))
             ;; Turn 4 (Stage D): Explicit human `user-intent` receipt discharges ALL 5 gates -> full L0 collapse!
             (full-evidence
              (append (filter (lambda (e) (not (equal? (.ref e 'evidence-id) "ev:human-git-push-auth")))
                              obs-evidence)
                      (list (make-evidence-fact "ev:human-git-push-auth" 'user-authorized-push
                                                origin-tier: 'user-intent endorsed?: #t))))
             (bD (make-org-driven-governed-trunk
                  "trunk-phased-gov" "gate-human-push-auth" env gov-org
                  source-id: "phased-engineering-governance.org"
                  frozen-entries: frozen
                  evidence: full-evidence))
             (compiledD (org-context->obligation-graph gov-org
                                                       graph-id: "g-phased-gov-s11-d"
                                                       source-id: "phased-engineering-governance.org"
                                                       evidence: full-evidence))
             (fusedD (fused-ascent-reconcile-and-disclose compiledD))
             (dgD (.ref bD 'disclosure-graph))
             (vecD (governed-trunk-bundle->marlin-capsule-vector "task-gov" bD))
             (capD (.ref bD 'audit-capsule))
             (cold-replay (agentic-ai-lab-ai-agentic-context-replay-audit-capsule
                           (.ref capD 'repaired-bytes)
                           (.ref capD 'journal-entries)
                           "cut-1" "cut-99"
                           (.ref capD 'commitment))))
        ;; Turn 1 (Stage A): Frontier-only L2 + Horizon L1 + Autonomous active-frontier facets!
        (check (.ref bA 'admitted?) => #t)
        (check (length (.ref (.ref bA 'reconcile-frontier) 'unsatisfied-obligations)) => 5)
        (check (ob-ids (.ref (.ref bA 'reconcile-frontier) 'active-frontier-obligations))
               => '("gate-root-audit"))
        (check (length (.ref (.ref bA 'reconcile-frontier) 'horizon-blocked-obligations)) => 4)
        (check (depth-of-headline dgA "gate-root-audit") => 2)
        (check (depth-of-headline dgA "gate-adversarial-anti-defensive") => 1)
        (check (depth-of-headline dgA "gate-native-clean-impl") => 1)
        (check (depth-of-headline dgA "gate-formal-verification") => 1)
        (check (depth-of-headline dgA "gate-human-push-auth") => 1)
        (check (.ref bA 'effective-disclosure-depth) => 2)
        (check (vector-ref vecA 3) => 'L2)
        ;; Autonomous active-frontier facet activation (ZERO manual case-signals!)
        (check (and (memq 'root-audit-facet facetsA) #t) => #t)
        (check (and (memq 'no-hardcoding-facet facetsA) #t) => #t)
        (check (and (memq 'native-semantics-facet facetsA) #t) => #t)
        (check (memq 'anti-defensive-ai-facet facetsA) => #f)
        (check (memq 'formal-leverage-facet facetsA) => #f)
        ;; Thinking folded at L2 via Orgize AST + Horizon WAITING_ON + Omission Receipt + real byte savings!
        (check (and (string-contains orgA "ZONE 1: FROZEN TOPOLOGY PREFIX") #t) => #t)
        (check (and (string-contains orgA "WAITING_ON: gate-root-audit") #t) => #t)
        (check (and (string-contains orgA "OMISSION RECEIPT") #t) => #t)
        (check (and (string-contains orgA "folded at L2") #t) => #t)
        (check (not (string-contains orgA "If an attacker or typo supplies an unregistered CONTRACT_ID")) => #t)
        (check (> (.ref fusedA 'compression-ratio-pct) 40) => #t)
        (check (>= (length (.ref fusedA 'omission-receipt)) 5) => #t)
        ;; Turn 1a (Drill-Down): Explicit L3 drill-down unlocks full thinking while keeping Zone-1 prefix identical!
        (check (depth-of-headline (.ref fusedDrill 'disclosure-graph) "gate-human-push-auth") => 3)
        (check (and (string-contains (.ref fusedDrill 'rendered-progressive-org)
                                     "observed-fact` CI pass or") #t) => #t)
        (check (equal? (.ref fusedA 'zone1-prefix-digest) (.ref fusedDrill 'zone1-prefix-digest)) => #t)
        ;; Turn 1b (Stage B): Defeater overrides L1 horizon compression -> L3 & unfolds thinking!
        (check (depth-of-headline dgB "gate-adversarial-anti-defensive") => 3)
        (check (.ref bB 'effective-disclosure-depth) => 3)
        (check (vector-ref vecB 3) => 'L3)
        (check (vector-ref vecB 4) => #t)
        (check (and (string-contains orgB "If an attacker or typo supplies an unregistered CONTRACT_ID") #t) => #t)
        ;; Turn 2 (Stage Mid): Discharging gate-root-audit collapses it to L0 and advances frontier to gates 2 & 3!
        (check (depth-of-headline dgMid "gate-root-audit") => 0)
        (check (depth-of-headline dgMid "gate-adversarial-anti-defensive") => 2)
        (check (depth-of-headline dgMid "gate-native-clean-impl") => 2)
        (check (depth-of-headline dgMid "gate-formal-verification") => 1)
        (check (depth-of-headline dgMid "gate-human-push-auth") => 1)
        (check (and (memq 'anti-defensive-ai-facet facetsMid) #t) => #t)
        (check (memq 'formal-leverage-facet facetsMid) => #f)
        ;; Turn 3 (Stage C): 4 gates discharged & collapsed to L0; human push gate advances to active frontier L2!
        (check (length (.ref (.ref bC 'reconcile-frontier) 'discharged-obligations)) => 4)
        (check (ob-ids (.ref (.ref bC 'reconcile-frontier) 'unsatisfied-obligations)) => '("gate-human-push-auth"))
        (check (ob-ids (.ref (.ref bC 'reconcile-frontier) 'active-frontier-obligations)) => '("gate-human-push-auth"))
        (check (depth-of-headline dgC "gate-root-audit") => 0)
        (check (depth-of-headline dgC "gate-adversarial-anti-defensive") => 0)
        (check (depth-of-headline dgC "gate-native-clean-impl") => 0)
        (check (depth-of-headline dgC "gate-formal-verification") => 0)
        (check (depth-of-headline dgC "gate-human-push-auth") => 2)
        (check (and (string-contains orgC "[ID: gate-root-audit | L0]") #t) => #t)
        ;; Turn 4 (Stage D): All 5 discharged -> full L0 collapse & maximal compression!
        (check (length (.ref (.ref bD 'reconcile-frontier) 'discharged-obligations)) => 5)
        (check (ob-ids (.ref (.ref bD 'reconcile-frontier) 'unsatisfied-obligations)) => '())
        (check (depth-of-headline dgD "gate-human-push-auth") => 0)
        (check (.ref bD 'effective-disclosure-depth) => 0)
        (check (vector-ref vecD 3) => 'L0)
        (check (> (.ref fusedD 'compression-ratio-pct) (.ref fusedA 'compression-ratio-pct)) => #t)
        ;; Two-Zone KV-Prefix digest stays bit-for-bit identical across Turn 1 -> Drill -> Turn 2 -> Turn 3 -> Turn 4!
        (check (equal? (.ref bA 'kv-prefix-digest) (.ref bC 'kv-prefix-digest)) => #t)
        (check (equal? (.ref bA 'kv-prefix-digest) (.ref bD 'kv-prefix-digest)) => #t)
        (check (equal? (.ref fusedA 'zone1-prefix-digest) (.ref fusedD 'zone1-prefix-digest)) => #t)
        ;; Zero-LLM AuditCapsule cold forensic replay holds after cut drift!
        (check (.ref cold-replay 'cold-forensic-verified?) => #t)
        (check (.ref cold-replay 'hot-applicable?) => #f)
        (check (.ref cold-replay 'llm-calls-used) => 0)))

    (yuanxu-test-case "8. Stage 12 Attested Durable Org Discharge & Anti-Spoof Negative Controls"
      (let* ((gov-org (read-file-string governance-rules-template-path))
             ;; 8a. Discharge `gate-root-audit` via live evidence and project attested receipt to Org text!
             (ev1 (list (make-evidence-fact "ev:root-audit-receipt" 'ok origin-tier: 'observed-fact)
                        (make-evidence-fact "ev:arch-leverage-review" 'ok origin-tier: 'observed-fact)))
             (ccg1 (org-context->obligation-graph gov-org
                                                  graph-id: "s12-t1"
                                                  source-id: "phased-engineering-governance.org"
                                                  evidence: ev1))
             (fused1 (fused-ascent-reconcile-and-disclose ccg1))
             (wb1 (project-frontier-to-org-edits
                   fused1 "phased-engineering-governance.org" gov-org
                   proposer-role: 'observed-fact
                   before-compiled-graph: ccg1))
             (persisted-org (.ref wb1 'next-org-text)))
        (check (.ref wb1 'accepted?) => #t)
        (check (.ref wb1 'changed?) => #t)
        (check (and (string-contains persisted-org ":DISCHARGE_RECEIPT:") #t) => #t)

        ;; Turn 2 fresh compile with ZERO caller-supplied evidence -> persisted receipt advances frontier!
        (let* ((ccg2 (org-context->obligation-graph persisted-org
                                                    graph-id: "s12-t2"
                                                    source-id: "phased-engineering-governance.org"))
               (fused2 (fused-ascent-reconcile-and-disclose ccg2))
               (fr2 (.ref fused2 'frontier))
               (dg2 (.ref fused2 'disclosure-graph)))
          (check (.ref ccg2 'persisted-discharged-ids) => '("gate-root-audit"))
          (check (ob-ids (.ref fr2 'discharged-obligations)) => '("gate-root-audit"))
          (check (depth-of-headline dg2 "gate-root-audit") => 0)
          (check (depth-of-headline dg2 "gate-adversarial-anti-defensive") => 2)
          (check (depth-of-headline dg2 "gate-native-clean-impl") => 2)
          (check (depth-of-headline dg2 "gate-formal-verification") => 1)

          ;; Negative Control 1: Manual `* DONE` spoof without receipt NEVER discharges!
          (let* ((spoofed-org (org-apply-edits gov-org (list (org-edit-set-todo "gate-root-audit" "DONE"))))
                 (ccg-spoof (org-context->obligation-graph spoofed-org
                                                           graph-id: "s12-spoof"
                                                           source-id: "phased-engineering-governance.org"))
                 (f-spoof (fused-ascent-reconcile-and-disclose ccg-spoof)))
            (check (.ref ccg-spoof 'persisted-discharged-ids) => '())
            (check (ob-ids (.ref (.ref f-spoof 'frontier) 'discharged-obligations)) => '())
            (check (depth-of-headline (.ref f-spoof 'disclosure-graph) "gate-root-audit") => 2))

          ;; Negative Control 2: Post-writeback contract tampering invalidates persisted receipt!
          (let* ((tampered-org
                  (org-apply-edits
                   persisted-org
                   (list (org-edit-upsert-properties
                          "gate-root-audit"
                          '(("REQUIRED_EVIDENCE" . "ev:root-audit-receipt,ev:arch-leverage-review,ev:extra-check"))
                          #f))))
                 (ccg-tamp (org-context->obligation-graph tampered-org
                                                          graph-id: "s12-tamp"
                                                          source-id: "phased-engineering-governance.org")))
            (check (.ref ccg-tamp 'persisted-discharged-ids) => '()))

          ;; Negative Control 3: Untrusted `model-proposal` injecting DONE + forged receipt with ZERO live evidence is blocked!
          (let* ((forged-rcpt (compute-org-discharge-receipt
                               "gate-root-audit"
                               '("ev:root-audit-receipt" "ev:arch-leverage-review")
                               'observed-fact
                               '("premise:repo-head")
                               '("ev:root-audit-receipt" "ev:arch-leverage-review")
                               'observed-fact))
                 (forged-org
                  (org-apply-edits
                   gov-org
                   (list (org-edit-set-todo "gate-root-audit" "DONE")
                         (org-edit-upsert-properties
                          "gate-root-audit"
                          (list (cons "FRONTIER_STATUS" "discharged")
                                (cons "DISCHARGE_EVIDENCE_IDS" "ev:arch-leverage-review,ev:root-audit-receipt")
                                (cons "DISCHARGE_TRUST_TIER" "observed-fact")
                                (cons "DISCHARGE_RECEIPT" forged-rcpt))
                          #f))))
                 (adm-forge (admit-agent-org-mutation
                             "phased-engineering-governance.org"
                             gov-org forged-org
                             proposer-role: 'model-proposal)))
            (check (.ref adm-forge 'accepted?) => #f))

          ;; Negative Control 4: Retracting `:PREMISE_IDS:` (`premise:repo-head`) reopens persisted discharge!
          (let* ((ccg-ret (org-context->obligation-graph
                           persisted-org
                           graph-id: "s12-ret"
                           source-id: "phased-engineering-governance.org"
                           evidence: (list (make-evidence-fact "premise:repo-head" 'stale
                                                               origin-tier: 'observed-fact
                                                               retracted?: #t))))
                 (f-ret (fused-ascent-reconcile-and-disclose ccg-ret)))
            (check (ob-ids (.ref (.ref f-ret 'frontier) 'discharged-obligations)) => '())
            (check (depth-of-headline (.ref f-ret 'disclosure-graph) "gate-root-audit") => 2)))))

    (yuanxu-test-case "9. Stage 12 Fleet Actor-Scoped Views & Safety-Monotone Budget Shedding"
      (let* ((gov-org (read-file-string governance-rules-template-path))
             (ev1 (list (make-evidence-fact "ev:root-audit-receipt" 'ok origin-tier: 'observed-fact)
                        (make-evidence-fact "ev:arch-leverage-review" 'ok origin-tier: 'observed-fact)))
             (ccg1 (org-context->obligation-graph gov-org
                                                  graph-id: "s12-f1"
                                                  source-id: "phased-engineering-governance.org"
                                                  evidence: ev1))
             (fused1 (fused-ascent-reconcile-and-disclose ccg1))
             (wb1 (project-frontier-to-org-edits
                   fused1 "phased-engineering-governance.org" gov-org
                   proposer-role: 'observed-fact
                   before-compiled-graph: ccg1))
             (persisted-org (.ref wb1 'next-org-text))
             (ccg2 (org-context->obligation-graph persisted-org
                                                 graph-id: "s12-f2"
                                                 source-id: "phased-engineering-governance.org")))
          ;; 9a. Multi-Agent Actor-Scoped Frontier Views + Fleet Shared Zone-1 KV-Prefix!
          (let* ((claimed-org
                  (org-apply-edits
                   persisted-org
                   (list (org-edit-upsert-properties
                          "gate-adversarial-anti-defensive"
                          '(("OWNER_ACTOR" . "agent/alpha") ("CLAIM_STATE" . "claimed-active"))
                          #f)
                         (org-edit-upsert-properties
                          "gate-native-clean-impl"
                          '(("OWNER_ACTOR" . "agent/beta") ("CLAIM_STATE" . "claimed-active"))
                          #f))))
                 (ccg-cl (org-context->obligation-graph claimed-org
                                                        graph-id: "s12-fleet"
                                                        source-id: "phased-engineering-governance.org"))
                 (f-alpha (fused-ascent-reconcile-and-disclose ccg-cl viewer-actor-id: "agent/alpha"))
                 (f-beta (fused-ascent-reconcile-and-disclose ccg-cl viewer-actor-id: "agent/beta"))
                 (f-alpha-def (fused-ascent-reconcile-and-disclose
                               ccg-cl
                               viewer-actor-id: "agent/alpha"
                               defeater-property-ids: '("gate-native-clean-impl")))
                 (facets-alpha (map (lambda (f) (.ref f 'facetId))
                                    (.ref (.ref f-alpha 'disclosure-graph) 'triggeredFacets)))
                 (facets-beta (map (lambda (f) (.ref f 'facetId))
                                   (.ref (.ref f-beta 'disclosure-graph) 'triggeredFacets))))
            ;; Alpha sees own gate at L2 + anti-defensive facet; Beta's gate compressed to L1 OWNED_BY!
            (check (depth-of-headline (.ref f-alpha 'disclosure-graph) "gate-adversarial-anti-defensive") => 2)
            (check (depth-of-headline (.ref f-alpha 'disclosure-graph) "gate-native-clean-impl") => 1)
            (check (and (memq 'anti-defensive-ai-facet facets-alpha) #t) => #t)
            (check (memq 'native-semantics-facet facets-alpha) => #f)
            (check (and (string-contains (.ref f-alpha 'rendered-progressive-org) "OWNED_BY: agent/beta") #t) => #t)
            ;; Beta sees mirror image!
            (check (depth-of-headline (.ref f-beta 'disclosure-graph) "gate-native-clean-impl") => 2)
            (check (depth-of-headline (.ref f-beta 'disclosure-graph) "gate-adversarial-anti-defensive") => 1)
            (check (and (memq 'native-semantics-facet facets-beta) #t) => #t)
            (check (memq 'anti-defensive-ai-facet facets-beta) => #f)
            ;; Fleet Shared Zone-1 KV-Prefix Digest is bit-for-bit identical across all viewers!
            (check (equal? (.ref f-alpha 'zone1-prefix-digest) (.ref f-beta 'zone1-prefix-digest)) => #t)
            ;; Safety dominance overrides actor scope: defeater on peer node forces L3!
            (check (depth-of-headline (.ref f-alpha-def 'disclosure-graph) "gate-native-clean-impl") => 3))

          ;; 9b. Safety-Monotone Context Budget Shedding (`max-disclosed-bytes:`):
          ;; Sheds L2 active-frontier nodes to L1 with `budget-shed-l1` receipt while NEVER shedding L3!
          (let* ((f-unshed (fused-ascent-reconcile-and-disclose
                            ccg2
                            drill-downs: '(("gate-human-push-auth" . 3))))
                 (f-shed (fused-ascent-reconcile-and-disclose
                          ccg2
                          drill-downs: '(("gate-human-push-auth" . 3))
                          max-disclosed-bytes: 1600))
                 (shed-reasons (map (lambda (e) (.ref e 'reason)) (.ref f-shed 'omission-receipt))))
            (check (>= (.ref f-shed 'budget-shed-count) 1) => #t)
            (check (< (.ref f-shed 'disclosed-slice-bytes) (.ref f-unshed 'disclosed-slice-bytes)) => #t)
            (check (and (memq 'budget-shed-l1 shed-reasons) #t) => #t)
            (check (and (string-contains (.ref f-shed 'rendered-progressive-org) "BUDGET_SHED:") #t) => #t)
            ;; L3 drill-down node is NEVER shed even under tight budget!
            (check (and (string-contains (.ref f-shed 'rendered-progressive-org)
                                         "observed-fact` CI pass or") #t) => #t)
            ;; Zone-1 KV-Prefix remains bit-for-bit invariant under budget shedding!
            (check (equal? (.ref f-unshed 'zone1-prefix-digest) (.ref f-shed 'zone1-prefix-digest)) => #t))))))
