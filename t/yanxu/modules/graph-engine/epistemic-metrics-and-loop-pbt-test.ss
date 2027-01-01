;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later
;;;
;;; Focused Pure PBT & Source-Mutation Oracle for `epistemic-metrics.ss` and
;;; `epistemic-graph-loop.ss` (bound via `t/conformance/suites/graph-engine/
;;; epistemic-graph-loop-and-ceilings.json` to `EpistemicGraphLoopAndCeilings.lean`).

(import :std/test
        (only-in :clan/poo/object .ref)
        :tao3k/agentic-ai-lab/modules/graph-engine/obligation-graph
        :tao3k/agentic-ai-lab/modules/graph-engine/epistemic-metrics
        :tao3k/agentic-ai-lab/modules/graph-engine/epistemic-graph-loop
        :tao3k/agentic-ai-lab/modules/graph-engine/epistemic-stratum-context)

(export epistemic-metrics-and-loop-pbt-test)

(def (mk-graph discharged? det-ready? hole-open? cut)
  (make-obligation-graph
   "pbt-opt-graph"
   obligations: (list (make-obligation "goal-opt" required-evidence-ids: '("ev-ok")))
   evidence: (if discharged?
               (list (make-evidence-fact "ev-ok" '((ok . #t)) origin-tier: 'observed-fact endorsed?: #t))
               '())
   det-tasks: (if det-ready?
                (list (make-deterministic-task-node "d1" "goal-opt" "ev-ok" 'eval '() effect-class: 'pure-cas))
                '())
   synthesis-holes: (if hole-open?
                      (list (make-synthesis-hole "h1" "goal-opt" description: "next"))
                      '())
   cut: cut))

(def epistemic-metrics-and-loop-pbt-test
  (test-suite "Epistemic Metrics & Graph Loop Pure PBT Oracle"

    (test-case "1. Composable N-Bound saturation, veto, and circuit-breaker attribution"
      (let* ((b-sat  (make-epistemic-bound 'thermal utilization-pct: 95.0 headroom-eps: 0.10))
             (b-open (make-epistemic-bound 'thermal utilization-pct: 50.0 headroom-eps: 0.10))
             (b-bad  (make-epistemic-bound 'thermal admissible?: #f utilization-pct: 99.0 headroom-eps: 0.10))
             (a-sat  (assess-epistemic-ceilings (list b-sat)))
             (a-open (assess-epistemic-ceilings (list b-sat b-open)))
             (a-bad  (assess-epistemic-ceilings (list b-sat b-bad))))
        (check (.ref b-sat 'saturated?) => #t)
        (check (.ref b-open 'saturated?) => #f)
        (check (.ref a-sat 'all-saturated?) => #t)
        (check (.ref a-sat 'recommended-action) => 'halt-theoretical-ceiling)
        (check (.ref a-open 'all-saturated?) => #f)
        (check (not (eq? (.ref a-open 'recommended-action) 'halt-theoretical-ceiling)) => #t)
        (check (.ref a-bad 'all-admissible?) => #f)
        (check (.ref a-bad 'recommended-action) => 'reject-inadmissible))
      (let ((s-ok  (make-epistemic-metric-snapshot
                    p50-us: 100.0 p99-us: 108.0 memory-bytes: 16793600
                    logical-unfused-bytes: 117456896 entropy-floor-bytes: 16793600
                    bits-per-elem: 8.0 logical-bits-per-elem: 32.0
                    peak-dram-bw-gb-s: 180.0 max-abs-err: 0.05 distortion-budget: 0.12
                    max-tail-jitter-ratio: 1.50))
            (s-jit (make-epistemic-metric-snapshot
                    p50-us: 100.0 p99-us: 195.0 memory-bytes: 16793600
                    logical-unfused-bytes: 117456896 entropy-floor-bytes: 16793600
                    bits-per-elem: 8.0 logical-bits-per-elem: 32.0
                    peak-dram-bw-gb-s: 180.0 max-abs-err: 0.05 distortion-budget: 0.12
                    max-tail-jitter-ratio: 1.50))
            (s-rd  (make-epistemic-metric-snapshot
                    p50-us: 100.0 p99-us: 105.0 memory-bytes: 16793600
                    logical-unfused-bytes: 117456896 entropy-floor-bytes: 16793600
                    bits-per-elem: 4.5 logical-bits-per-elem: 32.0
                    peak-dram-bw-gb-s: 180.0 max-abs-err: 0.54 distortion-budget: 0.02
                    max-tail-jitter-ratio: 1.50)))
        (let-values (((t0 r0 _b0 _a0) (evaluate-n-bound-circuit-breaker s-ok))
                     ((t1 r1 b1  _a1) (evaluate-n-bound-circuit-breaker s-jit))
                     ((t2 r2 b2  _a2) (evaluate-n-bound-circuit-breaker s-rd)))
          (check t0 => #f)
          (check r0 => 'healthy)
          (check t1 => #t)
          (check r1 => 'runtime-tail-jitter-breach)
          (check b1 => 'tail-stability)
          (check t2 => #t)
          (check r2 => 'runtime-rate-distortion-breach)
          (check b2 => 'shannon-channel))))

    (test-case "2. Lexicographic Lyapunov strict decrease, gain-epsilon plateau & ceiling halt"
      (let* ((g-open (mk-graph #f #f #t 1))
             (pol    (make-epistemic-loop-policy
                      goal-obligation-ids: '("goal-opt")
                      headroom-epsilon: 0.05 gain-epsilon: 0.05
                      min-basin-steps: 1 plateau-window: 2 safety-fuse-cap: 12))
             ;; Tie on primary latency (100.0 == 100.0), strict improvement on secondary memory (500 -> 300)
             (st0    (make-epistemic-loop-state
                      g-open payload: 0 lyapunov-measure: '(100.0 . 500)
                      max-remaining-headroom: 0.01 frontier-remaining-count: 4))
             (rcpt   (run-epistemic-graph-loop!
                      st0 pol
                      state-digest-fn: (lambda (s) (.ref s 'payload))
                      synth-step-fn:
                      (lambda (st _f)
                        (let ((k (.ref st 'payload)))
                          (cond
                            ((= k 0)
                             (make-epistemic-loop-state
                              g-open payload: 1 lyapunov-measure: '(100.0 . 300)
                              max-remaining-headroom: 0.01 frontier-remaining-count: 4))
                            ((= k 1)
                             (make-epistemic-loop-state
                              g-open payload: 2 lyapunov-measure: '(100.0 . 100)
                              max-remaining-headroom: 0.01 frontier-remaining-count: 3))
                            ((= k 2)
                             (make-epistemic-loop-state
                              g-open payload: 3 lyapunov-measure: '(70.0 . 100)
                              max-remaining-headroom: 0.01 frontier-remaining-count: 2))
                            (else
                             (make-epistemic-loop-state
                              g-open payload: (+ k 1) lyapunov-measure: '(70.0 . 100)
                              max-remaining-headroom: 0.01 frontier-remaining-count: 1))))))))
        ;; Steps 0->1->2 improve secondary tie-breaker (resetting streak twice), step 2->3 achieves
        ;; 30% primary gain >= 5%, then steps 3->4->5 plateau cleanly at 70.0!
        (check (.ref rcpt 'converged?) => #t)
        (check (.ref rcpt 'halt-decision) => 'lyapunov-plateau-verified)
        (check (.ref rcpt 'oracle-steps) => 5)))

    (test-case "3. Bitemporal contract-tightening & circuit-breaker re-opening"
      (let* ((g-done (mk-graph #t #f #f 1))
             (g-open (mk-graph #f #f #t 2))
             (s-ok   (make-epistemic-metric-snapshot p50-us: 100.0 p99-us: 105.0 memory-bytes: 16793600
                                                     logical-unfused-bytes: 117456896 entropy-floor-bytes: 16793600
                                                     peak-dram-bw-gb-s: 180.0 max-abs-err: 0.05 distortion-budget: 0.12))
             (s-rd   (make-epistemic-metric-snapshot p50-us: 100.0 p99-us: 105.0 memory-bytes: 16793600
                                                     logical-unfused-bytes: 117456896 entropy-floor-bytes: 16793600
                                                     peak-dram-bw-gb-s: 180.0 max-abs-err: 0.54 distortion-budget: 0.02))
             (st0    (make-epistemic-loop-state g-done payload: 'v1 metric-snapshot: s-ok)))
        (let-values (((r1 st1 _i1 _c1)
                      (epistemic-loop-reopen-on-contract-tightening
                       st0 "cone-rd" "rate-distortion-contract" 10 20
                       new-payload: 'v2 new-graph: g-open new-metric-snapshot: s-rd)))
          (check r1 => #t)
          (check (.ref st1 'reopen-count) => 1)
          (check (.ref (.ref st1 'metric-snapshot) 'rate-distortion-admissible?) => #f)
          (let-values (((r2 st2 _i2 _c2)
                        (epistemic-loop-reopen-on-circuit-breaker
                         st1 "cone-cb" 20 30
                         new-payload: 'v3 new-graph: g-open new-metric-snapshot: s-ok)))
            (check r2 => #t)
            (check (.ref st2 'reopen-count) => 2)))))

    (test-case "4. Multi-stratum Org-AST compiler & Zone-1 prefix invariance"
      (let* ((s0 (make-stratum-org-section-spec
                  1 "Domain Anchor" "DOM:0"
                  stratum: 0 c4-rank: 0 priority: "A"
                  tags: '("stratum0") witness-digest: "dig0"
                  extra-properties: '(("DOMAIN" . "test"))
                  body: (format-org-babel-block "gql" "MATCH (n) RETURN n")))
             (s1 (make-stratum-org-section-spec
                  1 "Trial Delta" "TR:1"
                  stratum: 1 c4-rank: 1 todo: "DONE"
                  depends-on: '("DOM:0") supersedes: '("TR:0") invalidates: '("TAB:0")
                  witness-digest: "dig1"
                  body: "Verified trial body.")))
        (check-exception (make-stratum-org-section-spec 1 "Bad" "B:1" stratum: 3) true)
        (check-exception (make-stratum-org-section-spec 1 "Bad" "B:2" c4-rank: -1) true)
        (let-values (((doc1 _sess1 pkt1)
                      (compile-stratum-org-turn-packet
                       "stratum-test.org" "Stratum Doc" (list s0 s1)
                       root-properties: '(("ID" . "DOC:1")
                                          ("CONTRACT_ID" . "context.governance.rules.v1")
                                          ("CONTRACT_REVISION" . "1")
                                          ("PROJECT_ID" . "lab-pbt"))
                       cut: 1 generation: 1))
                     ((doc2 _sess2 pkt2)
                      (compile-stratum-org-turn-packet
                       "stratum-test.org" "Stratum Doc" (list s0 s1)
                       root-properties: '(("ID" . "DOC:1")
                                          ("CONTRACT_ID" . "context.governance.rules.v1")
                                          ("CONTRACT_REVISION" . "1")
                                          ("PROJECT_ID" . "lab-pbt"))
                       cut: 2 generation: 2)))
          (check (not (not (string-contains doc1 ":EMUU_STRATUM: 0"))) => #t)
          (check (not (not (string-contains doc1 ":SUPERSEDES: TR:0"))) => #t)
          (check (not (not (string-contains doc1 ":INVALIDATES: TAB:0"))) => #t)
          (check (not (not (string-contains doc1 "#+BEGIN_SRC gql"))) => #t)
          (check (equal? (.ref pkt1 'zone1-prefix-digest)
                         (.ref pkt2 'zone1-prefix-digest)) => #t))))
    (test-case "Feasibility-first Pareto dominance & admissibility-guarded plateau (Thms 5-6)"
      (let* ((adm-slow (make-epistemic-metric-snapshot
                        p50-us: 188.0 p95-us: 210.0 p99-us: 220.0
                        memory-bytes: 32000000 launch-count: 1
                        max-abs-err: 0.01 distortion-budget: 0.15
                        max-tail-jitter-ratio: 1.50))
             (bad-fast (make-epistemic-metric-snapshot
                        p50-us: 108.0 p95-us: 190.0 p99-us: 210.0
                        memory-bytes: 16000000 launch-count: 1
                        max-abs-err: 0.05 distortion-budget: 0.15
                        max-tail-jitter-ratio: 1.50))
             (adm-fast (make-epistemic-metric-snapshot
                        p50-us: 115.0 p95-us: 119.0 p99-us: 121.0
                        memory-bytes: 16000000 launch-count: 1
                        max-abs-err: 0.05 distortion-budget: 0.15
                        max-tail-jitter-ratio: 1.50)))
        ;; Attack 1 refuted: fast inadmissible spike CANNOT poison admissible incumbent!
        (let-values (((dom1? rsn1) (epistemic-snapshot-dominates? bad-fast adm-slow)))
          (check dom1? => #f)
          (check rsn1 => 'inadmissible-vetoed))
        ;; Theorem 5(b): admissible candidate ALWAYS escapes inadmissible incumbent!
        (let-values (((dom2? rsn2) (epistemic-snapshot-dominates? adm-fast bad-fast))
                     ((dom3? rsn3) (epistemic-snapshot-dominates? adm-slow bad-fast)))
          (check dom2? => #t)
          (check rsn2 => 'feasibility-recovery)
          (check dom3? => #t)
          (check rsn3 => 'feasibility-recovery))
        ;; Theorem 5(c-d): strict irreflexivity & asymmetry inside admissible basin
        (let-values (((self? _r3) (epistemic-snapshot-dominates? adm-fast adm-fast))
                     ((fwd?  r4)  (epistemic-snapshot-dominates? adm-fast adm-slow))
                     ((rev?  _r5) (epistemic-snapshot-dominates? adm-slow adm-fast)))
          (check self? => #f)
          (check fwd? => #t)
          (check r4 => 'latency-speedup)
          (check rev? => #f))
        ;; Attack 2 refuted & Theorem 6: stuck inadmissible state NEVER claims `lyapunov-plateau-verified`!
        (let* ((pol (make-epistemic-loop-policy
                     goal-obligation-ids: '("ob-goal")
                     min-basin-steps: 1 plateau-window: 2
                     enable-ceiling-halt?: #t))
               (g   (make-obligation-graph "g-inadm-plateau"
                     obligations: (list (make-obligation "ob-goal" required-evidence-ids: '("ev-goal")))
                     evidence: '()
                     synthesis-holes: (list (make-synthesis-hole "h1" "ob-goal"))
                     cut: 4))
               (st  (make-epistemic-loop-state g
                     lyapunov-measure: '(108.0 . 16000001)
                     max-remaining-headroom: 0.01
                     frontier-remaining-count: 3
                     plateau-streak: 4
                     steps-executed: 4
                     metric-snapshot: bad-fast))
               (ver (evaluate-epistemic-loop-halt st pol)))
          (check (.ref ver 'should-halt?) => #t)
          (check (.ref ver 'decision) => 'blocked-on-human)
          (check (.ref ver 'reason) => 'inadmissible-incumbent-unrecoverable))))

    (test-case "6. Bounded Deterministic-First Oracle Handoff (Thm 7) & 4th ResourceEnvelopeBound Veto (Thm 8)"
      (let* ((pol (make-epistemic-loop-policy
                   goal-obligation-ids: '("ob-goal")
                   min-basin-steps: 0 plateau-window: 2
                   max-det-non-improving: 1
                   enable-ceiling-halt?: #t))
             (g   (make-obligation-graph "g-bounded-det"
                   obligations: (list (make-obligation "ob-goal" required-evidence-ids: '("ev-goal")))
                   evidence: '()
                   det-tasks: (list (make-deterministic-task-node
                                     "det-1" "ob-goal" "ev-goal" 'attr-composite '((k . 1))))
                   synthesis-holes: (list (make-synthesis-hole "h-oracle" "ob-goal"))
                   cut: 1))
             (st0 (make-epistemic-loop-state g
                   lyapunov-measure: '(100.0 . 100)
                   frontier-remaining-count: 4
                   det-non-improving-streak: 0))
             (v0  (evaluate-epistemic-loop-halt st0 pol))
             (st1 (make-epistemic-loop-state g
                   lyapunov-measure: '(100.0 . 100)
                   frontier-remaining-count: 4
                   det-non-improving-streak: 1))
             (v1  (evaluate-epistemic-loop-halt st1 pol)))
        (check (.ref v0 'decision) => 'continue-deterministic)
        (check (.ref v1 'decision) => 'continue-synthesis)
        (check (.ref v1 'reason) => 'deterministic-non-improving-handoff-to-oracle)
        (let* ((rcpt (run-epistemic-graph-loop!
                      st0 pol
                      det-step-fn: (lambda (s _f)
                                     (make-epistemic-loop-state
                                      (make-obligation-graph "g-bounded-det"
                                        obligations: (list (make-obligation "ob-goal" required-evidence-ids: '("ev-goal")))
                                        evidence: '()
                                        det-tasks: (list (make-deterministic-task-node
                                                          "det-2" "ob-goal" "ev-goal" 'attr-composite '((k . 2))))
                                        synthesis-holes: (list (make-synthesis-hole "h-oracle" "ob-goal"))
                                        cut: 2)
                                      lyapunov-measure: '(100.0 . 100)
                                      frontier-remaining-count: 3))
                      synth-step-fn: (lambda (s _f)
                                       (make-epistemic-loop-state
                                        (make-obligation-graph "g-bounded-det"
                                          obligations: (list (make-obligation "ob-goal" required-evidence-ids: '("ev-goal")))
                                          evidence: (list (make-evidence-fact "ev-goal" '((ok . #t)) cut: 3 endorsed?: #t))
                                          cut: 3)
                                        lyapunov-measure: '(40.0 . 50)
                                        frontier-remaining-count: 0)))))
          (check (.ref rcpt 'halt-decision) => 'obligation-discharged)
          (check (.ref rcpt 'deterministic-steps) => 1)
          (check (.ref rcpt 'oracle-steps) => 1)))
      (let* ((b4-bad  (make-resource-envelope-bound
                       working-set-bytes: 134217728
                       max-working-set-bytes: 67108864
                       pipe-bubble-pct: 4.0))
             (b4-ok   (make-resource-envelope-bound
                       working-set-bytes: 8388608
                       max-working-set-bytes: 67108864
                       target-working-set-bytes: 8388608
                       pipe-bubble-pct: 4.0))
             (snap4-bad (make-epistemic-metric-snapshot
                         p50-us: 100.0 p99-us: 105.0
                         achieved-gb-s: 146.0 peak-dram-bw-gb-s: 150.0
                         memory-bytes: 16777216 logical-unfused-bytes: 16777216
                         entropy-floor-bytes: 16777216
                         max-abs-err: 0.0 distortion-budget: 1.0e-3
                         extra-bounds: (list b4-bad)))
             (snap4-ok  (make-epistemic-metric-snapshot
                         p50-us: 100.0 p99-us: 105.0
                         achieved-gb-s: 146.0 peak-dram-bw-gb-s: 150.0
                         memory-bytes: 16777216 logical-unfused-bytes: 16777216
                         entropy-floor-bytes: 16777216
                         max-abs-err: 0.0 distortion-budget: 1.0e-3
                         extra-bounds: (list b4-ok))))
        (check (length (.ref snap4-bad 'bounds)) => 4)
        (check (.ref snap4-bad 'all-bounds-admissible?) => #f)
        (check (.ref snap4-bad 'binding-bound-id) => 'resource-envelope)
        (check (.ref snap4-bad 'recommended-action) => 'reject-inadmissible)
        (let-values (((tripped? reason bind-id _a) (evaluate-n-bound-circuit-breaker snap4-bad)))
          (check tripped? => #t)
          (check reason => 'runtime-resource-envelope-breach)
          (check bind-id => 'resource-envelope))
        (check (length (.ref snap4-ok 'bounds)) => 4)
        (check (.ref snap4-ok 'all-bounds-admissible?) => #t)
        (check (.ref snap4-ok 'recommended-action) => 'halt-theoretical-ceiling))
      ;; 6c. Mutation-hardening witnesses:
      ;;     (1) `make-epistemic-bound` `saturated?` polarity (`<= hr eps`),
      ;;     (2) `epistemic-snapshot-dominates?` `pareto-structural-collapse` launch guard (`<= c-lch i-lch`),
      ;;     (3) `make-stratum-org-section-spec` `witness-digest` projection (`WITNESS_DIGEST`).
      (let* ((b-sat   (make-epistemic-bound 'b-sat utilization-pct: 95.0 headroom-eps: 0.10))
             (b-unsat (make-epistemic-bound 'b-unsat utilization-pct: 50.0 headroom-eps: 0.10))
             (s-base  (make-epistemic-metric-snapshot p50-us: 100.0 p99-us: 105.0 memory-bytes: 32000000 launch-count: 2))
             (s-col   (make-epistemic-metric-snapshot p50-us: 100.0 p99-us: 105.0 memory-bytes: 16000000 launch-count: 1))
             (s-lreg  (make-epistemic-metric-snapshot p50-us: 100.0 p99-us: 105.0 memory-bytes: 16000000 launch-count: 4))
             (sec     (make-stratum-org-section-spec 1 "S0" "SEC:0" stratum: 0 witness-digest: "deadbeef" body: "ok")))
        (check (.ref b-sat 'saturated?) => #t)
        (check (.ref b-unsat 'saturated?) => #f)
        (let-values (((d-col? r-col) (epistemic-snapshot-dominates? s-col s-base))
                     ((d-reg? _rreg) (epistemic-snapshot-dominates? s-lreg s-base)))
          (check d-col? => #t)
          (check r-col => 'pareto-structural-collapse)
          (check d-reg? => #f))
        (check (assoc "WITNESS_DIGEST" (.ref sec 'properties)) => '("WITNESS_DIGEST" . "deadbeef"))))

    (test-case "7. Bounded Stutter Tolerance & Strict Non-Trivial Cycle Soundness (Thm 9)"
      (let* ((pol (make-epistemic-loop-policy
                   goal-obligation-ids: '("ob-goal")
                   min-basin-steps: 0 plateau-window: 4
                   max-stutter-steps: 2
                   safety-fuse-cap: 12))
             (g-open (make-obligation-graph "g-stutter"
                       obligations: (list (make-obligation "ob-goal" required-evidence-ids: '("ev-goal")))
                       evidence: '()
                       synthesis-holes: (list (make-synthesis-hole "h1" "ob-goal"))
                       cut: 1))
             (g-done (make-obligation-graph "g-stutter"
                       obligations: (list (make-obligation "ob-goal" required-evidence-ids: '("ev-goal")))
                       evidence: (list (make-evidence-fact "ev-goal" '((ok . #t)) cut: 4 endorsed?: #t))
                       cut: 4))
             ;; 7a. Single transient stutter (A -> A -> B(done)) MUST survive and converge!
             (st-rec (make-epistemic-loop-state g-open
                       payload: 'state-A
                       lyapunov-measure: '(100.0 . 10)
                       frontier-remaining-count: 3))
             (rcpt-rec (run-epistemic-graph-loop!
                        st-rec pol
                        state-digest-fn: (lambda (s) (.ref s 'payload))
                        synth-step-fn: (lambda (s _f)
                                         (if (= (.ref s 'steps-executed) 0)
                                           ;; Transient fault: state digest stays 'state-A (1st stutter)
                                           (make-epistemic-loop-state g-open
                                             payload: 'state-A
                                             lyapunov-measure: '(100.0 . 10)
                                             frontier-remaining-count: 3)
                                           ;; Recovery on next step -> 'state-B & obligation discharged!
                                           (make-epistemic-loop-state g-done
                                             payload: 'state-B
                                             lyapunov-measure: '(50.0 . 5)
                                             frontier-remaining-count: 0)))))
             ;; 7b. Exhausted consecutive stutter (A -> A -> A -> A) MUST halt at max-stutter=2!
             (rcpt-liv (run-epistemic-graph-loop!
                        st-rec pol
                        state-digest-fn: (lambda (s) (.ref s 'payload))
                        synth-step-fn: (lambda (_s _f)
                                         (make-epistemic-loop-state g-open
                                           payload: 'state-A
                                           lyapunov-measure: '(100.0 . 10)
                                           frontier-remaining-count: 3))))
             ;; 7c. True non-trivial cycle (A -> B -> A) MUST halt IMMEDIATELY as state-digest-cycle-detected!
             (rcpt-cyc (run-epistemic-graph-loop!
                        st-rec pol
                        state-digest-fn: (lambda (s) (.ref s 'payload))
                        synth-step-fn: (lambda (s _f)
                                         (let ((nxt (if (eq? (.ref s 'payload) 'state-A) 'state-B 'state-A)))
                                           (make-epistemic-loop-state g-open
                                             payload: nxt
                                             lyapunov-measure: '(100.0 . 10)
                                             frontier-remaining-count: 3))))))
        (check (.ref rcpt-rec 'halt-decision) => 'obligation-discharged)
        (check (.ref rcpt-rec 'oracle-steps) => 2)
        (check (.ref rcpt-liv 'halt-decision) => 'cycle-oscillation-detected)
        (check (.ref rcpt-liv 'halt-reason) => 'repeated-stutter-no-progress)
        (check (.ref rcpt-liv 'oracle-steps) => 3)
        (check (.ref rcpt-cyc 'halt-decision) => 'cycle-oscillation-detected)
        (check (.ref rcpt-cyc 'halt-reason) => 'state-digest-cycle-detected)
        (check (.ref rcpt-cyc 'oracle-steps) => 2)))

    (test-case "8. Epoch-Scoped Safety Fuse & Basin Reset on Reopen (Thm 10 — Fixes Live S7 Reopen DOA)"
      (let* ((pol (make-epistemic-loop-policy
                   goal-obligation-ids: '("ob-goal")
                   min-basin-steps: 1 plateau-window: 2
                   safety-fuse-cap: 4))
             (g-open (make-obligation-graph "g-reopen-fuse"
                       obligations: (list (make-obligation "ob-goal" required-evidence-ids: '("ev-goal")))
                       evidence: '()
                       synthesis-holes: (list (make-synthesis-hole "h1" "ob-goal"))
                       cut: 10))
             (g-done (make-obligation-graph "g-reopen-fuse"
                       obligations: (list (make-obligation "ob-goal" required-evidence-ids: '("ev-goal")))
                       evidence: (list (make-evidence-fact "ev-goal" '((ok . #t)) cut: 11 endorsed?: #t))
                       cut: 11))
             ;; Prior Epoch 0 ran 10 cumulative steps (> safety-fuse-cap=4)!
             (prev-st (make-epistemic-loop-state g-open
                        payload: 'ep0
                        steps-executed: 10
                        oracle-steps: 5
                        deterministic-steps: 5)))
        (let-values (((reop? st1 _cone)
                      (reopen-epistemic-graph-loop
                       prev-st "cone-s7" '("subj-1") 100 100 110 110 '()
                       retracted-evidence-ids: '("ev-goal")
                       new-graph: g-open new-frontier-count: 3)))
          (check reop? => #t)
          (check (.ref st1 'steps-executed) => 10)
          (check (.ref st1 'epoch-steps-executed) => 0)
          ;; Must NOT trip DOA safety-fuse-tripped at 0 epoch steps!
          (let ((rcpt (run-epistemic-graph-loop!
                       st1 pol
                       state-digest-fn: (lambda (s) (.ref s 'payload))
                       synth-step-fn: (lambda (_s _f)
                                        (make-epistemic-loop-state g-done
                                          payload: 'ep1-done
                                          lyapunov-measure: '(40.0 . 10)
                                          frontier-remaining-count: 0)))))
            (check (.ref rcpt 'halt-decision) => 'obligation-discharged)
            (check (.ref rcpt 'total-steps) => 11)
            (check (.ref (.ref rcpt 'final-state) 'epoch-steps-executed) => 1)))))

    (test-case "9. Headroom-Stratified Plateau Soundness (Attack 7 / Thm 11 — Fixes Live S1 Premature Halt)"
      (let* ((pol (make-epistemic-loop-policy
                   goal-obligation-ids: '("ob-goal")
                   headroom-epsilon: 0.02
                   min-basin-steps: 1
                   plateau-window: 2
                   open-headroom-plateau-window: 6
                   safety-fuse-cap: 16))
             (g-open (make-obligation-graph "g-headroom-plateau"
                       obligations: (list (make-obligation "ob-goal" required-evidence-ids: '("ev-goal")))
                       evidence: '()
                       synthesis-holes: (list (make-synthesis-hole "h1" "ob-goal"))
                       cut: 1))
             ;; 9a. Live S1 witness: open headroom (0.286 > 0.02), streak=4 (< open-pw=6) MUST continue!
             (st-open-4 (make-epistemic-loop-state g-open
                          payload: 's1-open-4
                          max-remaining-headroom: 0.286
                          plateau-streak: 4
                          steps-executed: 6
                          epoch-steps-executed: 6
                          frontier-remaining-count: 5))
             ;; 9b. Open headroom exhausted at streak=6 (>= open-pw=6) halts with `open-headroom-basin-plateau`!
             (st-open-6 (make-epistemic-loop-state g-open
                          payload: 's1-open-6
                          max-remaining-headroom: 0.286
                          plateau-streak: 6
                          steps-executed: 8
                          epoch-steps-executed: 8
                          frontier-remaining-count: 5))
             ;; 9c. True zero headroom (0.01 <= 0.02) at streak=2 (>= p-win=2) halts with `zero-headroom-lyapunov-plateau`!
             (st-zero-2 (make-epistemic-loop-state g-open
                          payload: 's1-zero-2
                          max-remaining-headroom: 0.01
                          plateau-streak: 2
                          steps-executed: 3
                          epoch-steps-executed: 3
                          frontier-remaining-count: 5))
             (v-open-4 (evaluate-epistemic-loop-halt st-open-4 pol))
             (v-open-6 (evaluate-epistemic-loop-halt st-open-6 pol))
             (v-zero-2 (evaluate-epistemic-loop-halt st-zero-2 pol)))
        (check (.ref v-open-4 'should-halt?) => #f)
        (check (.ref v-open-4 'decision) => 'continue-synthesis)
        (check (.ref v-open-6 'should-halt?) => #t)
        (check (.ref v-open-6 'decision) => 'lyapunov-plateau-verified)
        (check (.ref v-open-6 'reason) => 'open-headroom-basin-plateau)
        (check (.ref v-zero-2 'should-halt?) => #t)
        (check (.ref v-zero-2 'decision) => 'lyapunov-plateau-verified)
        (check (.ref v-zero-2 'reason) => 'zero-headroom-lyapunov-plateau)))

    (test-case "10. Working-Set-Gated Monotone Hierarchical Roofline (Attacks 8a/8b / Thm 12 — Fixes Live S4 Cliff)"
      ;; 10a. Streaming DRAM working set (67.1 MiB > 4 MiB cache cap):
      ;;      149 GB/s -> 99.33%, 154.42 GB/s -> 100.0% (monotone, zero downward cliff!).
      (let* ((b-s4-low  (make-roofline-bound
                         physical-bytes: 67125248 achieved-gb-s: 149.0 flops: 58720256
                         peak-dram-bw-gb-s: 150.0 peak-l2-bw-gb-s: 450.0
                         cache-capacity-bytes: 4194304 peak-tflops: 10.0 headroom-eps: 0.10))
             (b-s4-high (make-roofline-bound
                         physical-bytes: 67125248 achieved-gb-s: 154.42 flops: 58720256
                         peak-dram-bw-gb-s: 150.0 peak-l2-bw-gb-s: 450.0
                         cache-capacity-bytes: 4194304 peak-tflops: 10.0 headroom-eps: 0.10))
             ;; 10b. Cache-resident working set (2 MiB <= 4 MiB cache cap):
             ;;      monotone across 149 -> 154.42 GB/s against peak-l2 (450 GB/s), zero cliff!
             (b-l2-low  (make-roofline-bound
                         physical-bytes: 2097152 achieved-gb-s: 149.0 flops: 1048576
                         peak-dram-bw-gb-s: 150.0 peak-l2-bw-gb-s: 450.0
                         cache-capacity-bytes: 4194304 peak-tflops: 10.0 headroom-eps: 0.10))
             (b-l2-high (make-roofline-bound
                         physical-bytes: 2097152 achieved-gb-s: 154.42 flops: 1048576
                         peak-dram-bw-gb-s: 150.0 peak-l2-bw-gb-s: 450.0
                         cache-capacity-bytes: 4194304 peak-tflops: 10.0 headroom-eps: 0.10))
             ;; 10c. Snapshot propagation of `cache-capacity-bytes:` preserves monotonicity & saturation!
             (snap-s4   (make-epistemic-metric-snapshot
                         p50-us: 434.7 p99-us: 450.0 memory-bytes: 67125248
                         achieved-gb-s: 154.42 flops: 58720256
                         logical-unfused-bytes: 117456896 entropy-floor-bytes: 67125248
                         peak-dram-bw-gb-s: 150.0 peak-l2-bw-gb-s: 450.0
                         cache-capacity-bytes: 4194304 peak-tflops: 10.0)))
        (check (.ref b-s4-low 'roofline-tier) => 'dram-memory-bound)
        (check (.ref b-s4-high 'roofline-tier) => 'dram-memory-bound)
        (check (<= (.ref b-s4-low 'utilization-pct) (.ref b-s4-high 'utilization-pct)) => #t)
        (check (>= (.ref b-s4-high 'utilization-pct) 99.99) => #t)
        (check (.ref b-s4-high 'saturated?) => #t)
        (check (.ref b-l2-low 'roofline-tier) => 'l2-cache-super-dram)
        (check (.ref b-l2-high 'roofline-tier) => 'l2-cache-super-dram)
        (check (< (.ref b-l2-low 'utilization-pct) (.ref b-l2-high 'utilization-pct)) => #t)
        (check (.ref snap-s4 'roofline-tier) => 'dram-memory-bound)
        (check (>= (.ref snap-s4 'hierarchical-roofline-pct) 99.99) => #t)
        (check (.ref (.ref snap-s4 'ceiling-assessment) 'all-saturated?) => #t)))

    (test-case "11. Ambiguity-Band Two-Window Tail-Jitter Discharge (Attack 9 / Thm 13 — Fixes Live S7)"
      ;; Floor for max-jr=1.50 is 1.0 + 0.65 * 0.50 = 1.325
      (check (< (abs (- (tail-jitter-ambiguity-band-floor 1.50) 1.325)) 1e-9) => #t)
      (check (tail-jitter-ambiguity-band-floor 1.00) => 1.0)
      ;; Calm schedule (1.12x <= 1.325x): NOT in ambiguity band, fast-path accepts on Window 1 alone!
      (check (tail-jitter-in-ambiguity-band? 1.12 1.50) => #f)
      (check (tail-jitter-two-window-admissible? 1.12 9.99 1.50) => #t)
      ;; Borderline counterexample (1.42x in (1.325x, 1.50x] -> Window 2 1.53x > 1.50x): VETOED!
      (check (tail-jitter-in-ambiguity-band? 1.42 1.50) => #t)
      (check (tail-jitter-two-window-admissible? 1.42 1.53 1.50) => #f)
      ;; Genuine borderline schedule surviving BOTH windows (1.42x -> 1.44x <= 1.50x): ADMITTED!
      (check (tail-jitter-two-window-admissible? 1.42 1.44 1.50) => #t)
      ;; Hard Window-1 failure (1.60x > 1.50x): rejected immediately regardless of Window 2!
      (check (tail-jitter-in-ambiguity-band? 1.60 1.50) => #f)
      (check (tail-jitter-two-window-admissible? 1.60 1.05 1.50) => #f))

    (test-case "12. Calibrated On-Chip SLC Cache-Capacity Roofline & Miscalibration Detection (Attack 10 / Thm 14)"
      ;; Softmax L2/SLC witness: 8 MiB working set sustaining 224 GB/s (DRAM peak 150, L2/SLC 450).
      (let* ((b-under (make-roofline-bound
                       latency-us: 37.44 physical-bytes: 8388608 achieved-gb-s: 224.05
                       flops: 5242880 peak-dram-bw-gb-s: 150.0 peak-l2-bw-gb-s: 450.0
                       cache-capacity-bytes: 4194304 peak-tflops: 10.0 headroom-eps: 0.10))
             (b-cal   (make-roofline-bound
                       latency-us: 37.44 physical-bytes: 8388608 achieved-gb-s: 224.05
                       flops: 5242880 peak-dram-bw-gb-s: 150.0 peak-l2-bw-gb-s: 450.0
                       cache-capacity-bytes: 16777216 peak-tflops: 10.0 headroom-eps: 0.10))
             (b-cal2  (make-roofline-bound
                       latency-us: 25.0 physical-bytes: 8388608 achieved-gb-s: 335.5
                       flops: 5242880 peak-dram-bw-gb-s: 150.0 peak-l2-bw-gb-s: 450.0
                       cache-capacity-bytes: 16777216 peak-tflops: 10.0 headroom-eps: 0.10)))
        ;; Understated 4 MiB cache cap triggers miscalibration diagnostic!
        (check (.ref b-under 'roofline-tier) => 'dram-memory-bound)
        (check (roofline-cache-capacity-inconsistent? (.ref b-under 'roofline-tier) 224.05 150.0) => #t)
        ;; Calibrated 16 MiB SLC cap classifies l2-cache-super-dram (~49.8%), exposes headroom, preserves monotonicity!
        (check (.ref b-cal 'roofline-tier) => 'l2-cache-super-dram)
        (check (.ref b-cal 'saturated?) => #f)
        (check (< (.ref b-cal 'utilization-pct) 55.0) => #t)
        (check (roofline-cache-capacity-inconsistent? (.ref b-cal 'roofline-tier) 224.05 150.0) => #f)
        (check (< (.ref b-cal 'utilization-pct) (.ref b-cal2 'utilization-pct)) => #t)))

    (test-case "13. Entropy-Floor Reachable-Tier Physical Target Infeasibility (Attacks 11a/11b / Thm 15)"
      ;; 13a. Live S2 Softmax (166us, H_min=8MiB <= 16MiB, peak_l2=450GB/s, boost=1.08, target=10x) -> INFEASIBLE!
      ;; 13b. Live S1 Phase-1 FP32 (738us, H_min=16.8MiB, peak_dram=180GB/s, target=7.0x) -> FEASIBLE!
      ;; 13c. Cache-promotion workload (H_min=8MiB <= 16MiB, base=200us, target=8.0x) -> FEASIBLE via L2 tier!
      ;; 13d. Disjunctive OR-SLA (target-speedup=10x OR target-roofline-pct=85%) -> FEASIBLE!
      (let ((c-s2 (assess-physical-target-infeasibility
                   baseline-latency-us: 166.0 entropy-floor-bytes: 8388608
                   logical-unfused-bytes: 8388608 flops: 5242880
                   peak-dram-bw-gb-s: 150.0 peak-l2-bw-gb-s: 450.0
                   cache-capacity-bytes: 16777216 peak-tflops: 10.0
                   boost-factor: 1.08 target-speedup: 10.0))
            (c-s1 (assess-physical-target-infeasibility
                   baseline-latency-us: 738.0 entropy-floor-bytes: 16793600
                   logical-unfused-bytes: 117456896 flops: 58720256
                   peak-dram-bw-gb-s: 180.0 peak-l2-bw-gb-s: 450.0
                   cache-capacity-bytes: 4194304 peak-tflops: 10.0
                   boost-factor: 1.08 target-speedup: 7.0
                   target-shannon-gain: 6.0 target-super-roofline-mult: 5.5))
            (c-cp (assess-physical-target-infeasibility
                   baseline-latency-us: 200.0 entropy-floor-bytes: 8388608
                   logical-unfused-bytes: 33554432 flops: 5242880
                   peak-dram-bw-gb-s: 150.0 peak-l2-bw-gb-s: 450.0
                   cache-capacity-bytes: 16777216 peak-tflops: 10.0
                   boost-factor: 1.08 target-speedup: 8.0))
            (c-or (assess-physical-target-infeasibility
                   baseline-latency-us: 166.0 entropy-floor-bytes: 8388608
                   logical-unfused-bytes: 8388608 flops: 5242880
                   peak-dram-bw-gb-s: 150.0 peak-l2-bw-gb-s: 450.0
                   cache-capacity-bytes: 16777216 peak-tflops: 10.0
                   boost-factor: 1.08 target-speedup: 10.0 target-roofline-pct: 85.0)))
        (check (target-infeasibility-certificate? c-s2) => #t)
        (check (.ref c-s2 'infeasible?) => #t)
        (check (.ref c-s2 'reachable-tier) => 'l2-cache-super-dram)
        (check (< (.ref c-s2 'speedup-upper-bound) 10.0) => #t)
        (check (.ref c-s1 'infeasible?) => #f)
        (check (> (.ref c-s1 'speedup-upper-bound) 7.0) => #t)
        (check (.ref c-cp 'infeasible?) => #f)
        (check (.ref c-cp 'reachable-tier) => 'l2-cache-super-dram)
        (check (.ref c-or 'infeasible?) => #f)))

    (test-case "14. Telescoping Monotone-Envelope Lyapunov Window Stopping (Attacks 12a/12b / Thm 16)"
      ;; 14a. Noisy converged basin (185 -> 185 -> 185 -> 185 -> 183 = 1.08% < 2.0% over W=4) halts cleanly!
      (let* ((h0 (update-monotone-lyapunov-history '() 185.0))
             (h1 (update-monotone-lyapunov-history h0 185.0))
             (h2 (update-monotone-lyapunov-history h1 185.0))
             (h3 (update-monotone-lyapunov-history h2 185.0))
             (h4 (update-monotone-lyapunov-history h3 183.0))
             ;; 14b. Genuine steady compound climb (-2%/step over W=4 -> ~7.8% >= 2.0%) MUST NOT halt!
             (c4 (foldl (lambda (v acc) (update-monotone-lyapunov-history acc v))
                        '() '(185.0 181.3 177.7 174.1 170.6)))
             ;; 14c. Feasibility-recovery reset (inadmissible 136.8 -> admissible 177.6) resets history to len 1!
             (r1 (update-monotone-lyapunov-history h4 177.6 feasibility-recovery?: #t)))
        (check (telescoping-lyapunov-plateau? h4 4 0.01) => #t)
        (check (telescoping-lyapunov-plateau? c4 4 0.01) => #f)
        (check (length r1) => 1)
        (check (telescoping-lyapunov-plateau? r1 2 0.01) => #f)))

    (test-case "15. Total Halt-Decision Priority Lattice & Cost-Aware VOI Dominance (Attack 13 / Thm 17)"
      ;; 15a. Zero-cost deterministic move beats LLM-cost VOI pruning!
      (let-values (((h1 d1 _r1)
                    (decide-epistemic-halt-lattice
                     ep-steps: 2 min-basin-steps: 1 all-admissible?: #t
                     det-ready?: #t det-fail-streak: 0 max-det-non-improving: 1
                     has-holes?: #t voi-dominated?: #t)))
        (check h1 => #f)
        (check d1 => 'continue-deterministic))
      ;; 15b. When no det move is ready and VOI <= threshold on admissible state -> voi-frontier-dominated!
      (let-values (((h2 d2 _r2)
                    (decide-epistemic-halt-lattice
                     ep-steps: 2 min-basin-steps: 1 all-admissible?: #t
                     det-ready?: #f has-holes?: #t voi-dominated?: #t)))
        (check h2 => #t)
        (check d2 => 'voi-frontier-dominated))
      ;; 15c. Ceiling saturation strictly beats target infeasibility (S4)!
      (let-values (((h3 d3 _r3)
                    (decide-epistemic-halt-lattice
                     ep-steps: 1 min-basin-steps: 1 all-admissible?: #t
                     ceiling-saturated?: #t target-infeasible?: #t infeasibility-mode: 'immediate)))
        (check h3 => #t)
        (check d3 => 'theoretical-ceiling-verified))
      ;; 15d. Inadmissible incumbent NEVER halts target-infeasible-verified or voi-frontier-dominated!
      (let-values (((h4 d4 _r4)
                    (decide-epistemic-halt-lattice
                     ep-steps: 2 min-basin-steps: 1 all-admissible?: #f
                     target-infeasible?: #t infeasibility-mode: 'immediate
                     voi-dominated?: #t has-holes?: #t)))
        (check h4 => #f)
        (check d4 => 'continue-synthesis))
      ;; 15e. End-to-end loop with immediate infeasibility halts in 0 oracle steps on admissible state!
      (let* ((g-open (make-obligation-graph "g-inf"
                       obligations: (list (make-obligation "ob-goal" required-evidence-ids: '("ev-goal")))
                       evidence: '()
                       synthesis-holes: (list (make-synthesis-hole "h1" "ob-goal"))
                       cut: 1))
             (cert   (assess-physical-target-infeasibility
                      baseline-latency-us: 166.0 entropy-floor-bytes: 8388608
                      peak-dram-bw-gb-s: 150.0 peak-l2-bw-gb-s: 450.0
                      cache-capacity-bytes: 16777216 boost-factor: 1.08 target-speedup: 10.0))
             (pol    (make-epistemic-loop-policy
                      goal-obligation-ids: '("ob-goal")
                      infeasibility-mode: 'immediate))
             (st0    (make-epistemic-loop-state g-open
                      lyapunov-measure: '(166.0 . 1)
                      frontier-remaining-count: 5
                      target-infeasibility: cert))
             (rcpt   (run-epistemic-graph-loop! st0 pol)))
        (check (.ref rcpt 'converged?) => #t)
        (check (.ref rcpt 'halt-decision) => 'target-infeasible-verified)
        (check (.ref rcpt 'oracle-steps) => 0)))

    (test-case "16. Bounded Consecutive Det Sub-Basin Yield (Attack 14 / Thm 18)"
      ;; 16a. Live S1 witness: det-consecutive=3 >= max-det-consecutive=3 with open synthesis hole
      ;; MUST yield cleanly to synthesis oracle (even when det-fail-streak=0 from micro-polish)!
      (let-values (((h1 d1 r1)
                    (decide-epistemic-halt-lattice
                     ep-steps: 6 safety-fuse-cap: 12 all-admissible?: #t
                     det-ready?: #t det-fail-streak: 0 max-det-non-improving: 1
                     det-consecutive: 3 max-det-consecutive: 3 has-holes?: #t)))
        (check h1 => #f)
        (check d1 => 'continue-synthesis)
        (check r1 => 'deterministic-subbasin-yield-to-oracle))
      ;; 16b. Live S3 / S6B zero-LLM witness: det-consecutive=2 < 3 STILL dispatches deterministic!
      (let-values (((h2 d2 _r2)
                    (decide-epistemic-halt-lattice
                     ep-steps: 2 safety-fuse-cap: 12 all-admissible?: #t
                     det-ready?: #t det-fail-streak: 0 max-det-non-improving: 1
                     det-consecutive: 2 max-det-consecutive: 3 has-holes?: #t)))
        (check h2 => #f)
        (check d2 => 'continue-deterministic))
      ;; 16c. End-to-end loop: 3 improving det micro-steps MUST yield step 4 to oracle (not fuse)!
      (let* ((pol (make-epistemic-loop-policy
                   goal-obligation-ids: '("ob-goal")
                   max-det-non-improving: 1 max-det-consecutive: 3
                   plateau-window: 4 open-headroom-plateau-window: 8
                   safety-fuse-cap: 10))
             (g-open (make-obligation-graph "g-det-yield"
                       obligations: (list (make-obligation "ob-goal" required-evidence-ids: '("ev-goal")))
                       evidence: '()
                       det-tasks: (list (make-deterministic-task-node "d1" "ob-goal" "ev-goal" 'micro '()))
                       synthesis-holes: (list (make-synthesis-hole "h1" "ob-goal"))
                       cut: 1))
             (g-done (make-obligation-graph "g-det-yield"
                       obligations: (list (make-obligation "ob-goal" required-evidence-ids: '("ev-goal")))
                       evidence: (list (make-evidence-fact "ev-goal" '((ok . #t)) cut: 5 endorsed?: #t))
                       cut: 5))
             (st0 (make-epistemic-loop-state g-open
                    payload: 200.0 lyapunov-measure: '(200.0 . 10)
                    max-remaining-headroom: 0.50 frontier-remaining-count: 5))
             (rcpt (run-epistemic-graph-loop!
                    st0 pol
                    state-digest-fn: (lambda (s) (.ref s 'payload))
                    det-step-fn: (lambda (s _f)
                                   (let ((lat (- (.ref s 'payload) 3.0)))
                                     (make-epistemic-loop-state g-open
                                       payload: lat lyapunov-measure: (cons lat 10)
                                       max-remaining-headroom: 0.50 frontier-remaining-count: 5)))
                    synth-step-fn: (lambda (_s _f)
                                     (make-epistemic-loop-state g-done
                                       payload: 92.0 lyapunov-measure: '(92.0 . 4)
                                       max-remaining-headroom: 0.0 frontier-remaining-count: 0)))))
        (check (.ref rcpt 'halt-decision) => 'obligation-discharged)
        (check (.ref rcpt 'deterministic-steps) => 3)
        (check (.ref rcpt 'oracle-steps) => 1)))

    (test-case "17. Dynamic Shannon-Guarded Causal Factor-Cone Infeasibility (Attack 15 / Thm 19)"
      ;; 17a. Live S1 fp16-packed (4.64x, eta_shan=50%, rem=1.35x, target=7.0x):
      ;; U_causal = 4.64 * 2.0 * 1.35 * 1.08 = 13.53x > 7.0x -> MUST NOT falsely refute!
      (let ((c-s1 (assess-causal-factor-cone-infeasibility
                   incumbent-speedup: 4.64 shannon-efficiency-pct: 50.0
                   remaining-non-shannon-mult: 1.35 boost-factor: 1.08 target-speedup: 7.0))
            ;; 17b. Live S2 Softmax (3.46x, eta_shan=100%, rem=1.82x, target=10.0x):
            ;; U_causal = 3.46 * 1.0 * 1.82 * 1.08 = 6.80x << 10.0x -> CERTIFIED INFEASIBLE!
            (c-s2 (assess-causal-factor-cone-infeasibility
                   incumbent-speedup: 3.46 shannon-efficiency-pct: 100.0
                   remaining-non-shannon-mult: 1.82 boost-factor: 1.08 target-speedup: 10.0))
            ;; 17c. Disjunctive OR-SLA (target-roofline-pct=90 <= 100) NEVER falsely refutes!
            (c-or (assess-causal-factor-cone-infeasibility
                   incumbent-speedup: 3.46 shannon-efficiency-pct: 100.0
                   remaining-non-shannon-mult: 1.82 boost-factor: 1.08
                   target-speedup: 10.0 target-roofline-pct: 90.0)))
        (check (.ref c-s1 'infeasible?) => #f)
        (check (> (.ref c-s1 'speedup-upper-bound) 13.0) => #t)
        (check (.ref c-s2 'infeasible?) => #t)
        (check (< (.ref c-s2 'speedup-upper-bound) 7.0) => #t)
        (check (.ref c-or 'infeasible?) => #f))
      ;; 17d. Causal-cone infeasibility NEVER halts mid-ascent (plateau=0), halts on first plateau (plateau=1)!
      (let-values (((h0 d0 _r0)
                    (decide-epistemic-halt-lattice
                     ep-steps: 3 min-basin-steps: 2 all-admissible?: #t
                     plateau-streak: 0 causal-cone-infeasible?: #t has-holes?: #t))
                   ((h1 d1 r1)
                    (decide-epistemic-halt-lattice
                     ep-steps: 4 min-basin-steps: 2 all-admissible?: #t
                     plateau-streak: 1 causal-cone-infeasible?: #t has-holes?: #t)))
        (check h0 => #f)
        (check d0 => 'continue-synthesis)
        (check h1 => #t)
        (check d1 => 'target-infeasible-verified)
        (check r1 => 'causal-factor-cone-target-infeasible)))

    (test-case "18. Informative Epistemic Boundary-Cut Exemption & Anti-Starvation (Attack 16 / Thm 20)"
      ;; 18a. Step 1 deterministic RD boundary cut (`epistemic-boundary-cut?: #t`) MUST NOT
      ;; trip `det-non-improving-streak`, allowing Step 2 deterministic backoff with 0 LLM calls!
      (let* ((pol (make-epistemic-loop-policy
                   goal-obligation-ids: '("ob-goal")
                   max-det-non-improving: 1 max-det-consecutive: 3
                   plateau-window: 4 open-headroom-plateau-window: 8
                   safety-fuse-cap: 10))
             (g-open (make-obligation-graph "g-bcut"
                       obligations: (list (make-obligation "ob-goal" required-evidence-ids: '("ev-goal")))
                       evidence: '()
                       det-tasks: (list (make-deterministic-task-node "d1" "ob-goal" "ev-goal" 'rd '()))
                       synthesis-holes: (list (make-synthesis-hole "h1" "ob-goal"))
                       cut: 1))
             (g-done (make-obligation-graph "g-bcut"
                       obligations: (list (make-obligation "ob-goal" required-evidence-ids: '("ev-goal")))
                       evidence: (list (make-evidence-fact "ev-goal" '((ok . #t)) cut: 2 endorsed?: #t))
                       cut: 2))
             (st0 (make-epistemic-loop-state g-open
                    payload: 0 lyapunov-measure: '(450.0 . 10)
                    max-remaining-headroom: 0.75 frontier-remaining-count: 5))
             (rcpt (run-epistemic-graph-loop!
                    st0 pol
                    state-digest-fn: (lambda (s) (.ref s 'payload))
                    det-step-fn: (lambda (s _f)
                                   (let ((n (.ref s 'payload)))
                                     (if (= n 0)
                                       ;; Step 1: informative RD boundary cut (latency unchanged, domain shrunk)
                                       (make-epistemic-loop-state g-open
                                         payload: 1 lyapunov-measure: '(450.0 . 10)
                                         max-remaining-headroom: 0.75 frontier-remaining-count: 4
                                         epistemic-boundary-cut?: #t)
                                       ;; Step 2: backoff succeeds immediately!
                                       (make-epistemic-loop-state g-done
                                         payload: 2 lyapunov-measure: '(108.0 . 4)
                                         max-remaining-headroom: 0.0 frontier-remaining-count: 0))))
                    synth-step-fn: (lambda (s _f) s))))
        (check (.ref rcpt 'halt-decision) => 'obligation-discharged)
        (check (.ref rcpt 'deterministic-steps) => 2)
        (check (.ref rcpt 'oracle-steps) => 0))
      ;; 18b. Anti-starvation: 3 consecutive boundary cuts MUST STILL yield at max-det-consecutive=3!
      (let* ((pol (make-epistemic-loop-policy
                   goal-obligation-ids: '("ob-goal")
                   max-det-non-improving: 1 max-det-consecutive: 3
                   plateau-window: 6 open-headroom-plateau-window: 8
                   safety-fuse-cap: 10))
             (g-open (make-obligation-graph "g-bcut-starve"
                       obligations: (list (make-obligation "ob-goal" required-evidence-ids: '("ev-goal")))
                       evidence: '()
                       det-tasks: (list (make-deterministic-task-node "d1" "ob-goal" "ev-goal" 'rd '()))
                       synthesis-holes: (list (make-synthesis-hole "h1" "ob-goal"))
                       cut: 1))
             (g-done (make-obligation-graph "g-bcut-starve"
                       obligations: (list (make-obligation "ob-goal" required-evidence-ids: '("ev-goal")))
                       evidence: (list (make-evidence-fact "ev-goal" '((ok . #t)) cut: 4 endorsed?: #t))
                       cut: 4))
             (st0 (make-epistemic-loop-state g-open
                    payload: 0 lyapunov-measure: '(450.0 . 10)
                    max-remaining-headroom: 0.75 frontier-remaining-count: 5))
             (rcpt (run-epistemic-graph-loop!
                    st0 pol
                    state-digest-fn: (lambda (s) (.ref s 'payload))
                    det-step-fn: (lambda (s _f)
                                   (make-epistemic-loop-state g-open
                                     payload: (+ (.ref s 'payload) 1) lyapunov-measure: '(450.0 . 10)
                                     max-remaining-headroom: 0.75 frontier-remaining-count: 4
                                     epistemic-boundary-cut?: #t))
                    synth-step-fn: (lambda (_s _f)
                                     (make-epistemic-loop-state g-done
                                       payload: 99 lyapunov-measure: '(108.0 . 4)
                                       max-remaining-headroom: 0.0 frontier-remaining-count: 0)))))
        (check (.ref rcpt 'halt-decision) => 'obligation-discharged)
        (check (.ref rcpt 'deterministic-steps) => 3)
        (check (.ref rcpt 'oracle-steps) => 1)))

    (test-case "19. Informative Boundary-Cut Plateau Preservation (Attack 17 / Thm 21)"
      ;; 19a. Two consecutive informative RD boundary cuts under tight `plateau-window: 2`
      ;; MUST NOT trigger premature `lyapunov-plateau-verified`, allowing Step 3 (`fp16`)
      ;; to discharge with 0 LLM calls!
      (let* ((pol (make-epistemic-loop-policy
                   goal-obligation-ids: '("ob-goal")
                   max-det-non-improving: 1 max-det-consecutive: 4
                   min-basin-steps: 1 plateau-window: 2 open-headroom-plateau-window: 2
                   headroom-epsilon: 0.05 safety-fuse-cap: 10))
             (g-open (make-obligation-graph "g-bcut-plat"
                       obligations: (list (make-obligation "ob-goal" required-evidence-ids: '("ev-goal")))
                       evidence: '()
                       det-tasks: (list (make-deterministic-task-node "d1" "ob-goal" "ev-goal" 'rd '()))
                       synthesis-holes: (list (make-synthesis-hole "h1" "ob-goal"))
                       cut: 1))
             (g-done (make-obligation-graph "g-bcut-plat"
                       obligations: (list (make-obligation "ob-goal" required-evidence-ids: '("ev-goal")))
                       evidence: (list (make-evidence-fact "ev-goal" '((ok . #t)) cut: 4 endorsed?: #t))
                       cut: 4))
             (st0 (make-epistemic-loop-state g-open
                    payload: 0 lyapunov-measure: '(450.0 . 10)
                    max-remaining-headroom: 0.01 frontier-remaining-count: 5))
             (rcpt (run-epistemic-graph-loop!
                    st0 pol
                    state-digest-fn: (lambda (s) (.ref s 'payload))
                    det-step-fn: (lambda (s _f)
                                   (let ((n (.ref s 'payload)))
                                     (if (< n 2)
                                       (make-epistemic-loop-state g-open
                                         payload: (+ n 1) lyapunov-measure: '(450.0 . 10)
                                         max-remaining-headroom: 0.01 frontier-remaining-count: (- 4 n)
                                         epistemic-boundary-cut?: #t)
                                       (make-epistemic-loop-state g-done
                                         payload: 3 lyapunov-measure: '(180.0 . 6)
                                         max-remaining-headroom: 0.0 frontier-remaining-count: 0))))
                    synth-step-fn: (lambda (s _f) s))))
        (check (.ref rcpt 'halt-decision) => 'obligation-discharged)
        (check (.ref rcpt 'deterministic-steps) => 3)
        (check (.ref rcpt 'oracle-steps) => 0))
      ;; 19b. Genuine non-cut stalls (bcut=#f) STILL halt cleanly at `plateau-window: 2`!
      (let* ((pol (make-epistemic-loop-policy
                   goal-obligation-ids: '("ob-goal")
                   max-det-non-improving: 1 max-det-consecutive: 4
                   min-basin-steps: 1 plateau-window: 2 open-headroom-plateau-window: 2
                   headroom-epsilon: 0.05 safety-fuse-cap: 10))
             (g-open (make-obligation-graph "g-noncut-plat"
                       obligations: (list (make-obligation "ob-goal" required-evidence-ids: '("ev-goal")))
                       evidence: '()
                       synthesis-holes: (list (make-synthesis-hole "h1" "ob-goal"))
                       cut: 1))
             (st0 (make-epistemic-loop-state g-open
                    payload: 0 lyapunov-measure: '(450.0 . 10)
                    max-remaining-headroom: 0.01 frontier-remaining-count: 5))
             (rcpt (run-epistemic-graph-loop!
                    st0 pol
                    state-digest-fn: (lambda (s) (.ref s 'payload))
                    synth-step-fn: (lambda (s _f)
                                     (make-epistemic-loop-state g-open
                                       payload: (+ (.ref s 'payload) 1) lyapunov-measure: '(450.0 . 10)
                                       max-remaining-headroom: 0.01 frontier-remaining-count: 4)))))
        (check (.ref rcpt 'halt-decision) => 'lyapunov-plateau-verified)
        (check (.ref rcpt 'total-steps) => 2)))

    (test-case "20. Unified Multi-Metric Ambiguity-Band Two-Window SLA Discharge (Lab Thm 22)"
      ;; Borderline speedup (`7.05x >= 7.0x`, `+0.7% < +8%`) with calm jitter (`1.20x <= 1.325x`)
      ;; MUST trigger Window 2 and REJECT when Window 2 regresses to `6.52x < 7.0x`!
      (check (sla-margin-in-ambiguity-band? 7.05 7.0) => #t)
      (check (sla-margin-in-ambiguity-band? 8.00 7.0) => #f)
      (check (multi-metric-ambiguity-band-triggered?
               jr1: 1.20 max-jr: 1.50 sp1: 7.05 target-speedup: 7.0
               sigma1: 5.53 target-super-roofline-mult: 5.5) => #t)
      (check (multi-metric-two-window-admissible?
               jr1: 1.20 jr2: 1.22 max-jr: 1.50
               sp1: 7.05 sp2: 6.52 target-speedup: 7.0
               sigma1: 5.53 sigma2: 5.11 target-super-roofline-mult: 5.5) => #f)
      ;; Clear-margin schedule (`8.00x >= 7.56x`, `6.20x >= 5.94x`, calm jitter `1.15x <= 1.325x`)
      ;; skips Window 2 (`multi-metric-ambiguity-band-triggered? = #f`)!
      (check (multi-metric-ambiguity-band-triggered?
               jr1: 1.15 max-jr: 1.50 sp1: 8.00 target-speedup: 7.0
               sigma1: 6.20 target-super-roofline-mult: 5.5) => #f)
      (check (multi-metric-two-window-admissible?
               jr1: 1.15 jr2: 1.18 max-jr: 1.50
               sp1: 8.00 sp2: 7.90 target-speedup: 7.0
               sigma1: 6.20 sigma2: 6.10 target-super-roofline-mult: 5.5) => #t))

    (test-case "21. Boundary-Cut Stutter Immunity & Bounded Termination Soundness (Lab Thm 23)"
      ;; 2 consecutive informative boundary cuts with an invariant state digest under
      ;; `max-stutter-steps: 2` MUST NOT trip `'cycle-oscillation-detected`, reaching
      ;; `'obligation-discharged` on step 3 with 0 LLM calls!
      (let* ((pol (make-epistemic-loop-policy
                   goal-obligation-ids: '("ob-goal")
                   max-det-non-improving: 1 max-det-consecutive: 4
                   max-stutter-steps: 2 min-basin-steps: 0
                   plateau-window: 2 open-headroom-plateau-window: 4
                   safety-fuse-cap: 8))
             (g-open (make-obligation-graph "g-bcut-stutter"
                       obligations: (list (make-obligation "ob-goal" required-evidence-ids: '("ev-goal")))
                       evidence: '()
                       det-tasks: (list (make-deterministic-task-node "d1" "ob-goal" "ev-goal" 'rd-backoff '()))
                       synthesis-holes: (list (make-synthesis-hole "h1" "ob-goal"))
                       cut: 1))
             (g-done (make-obligation-graph "g-bcut-stutter"
                       obligations: (list (make-obligation "ob-goal" required-evidence-ids: '("ev-goal")))
                       evidence: (list (make-evidence-fact "ev-goal" '((ok . #t)) cut: 2 endorsed?: #t))
                       cut: 2))
             (st0 (make-epistemic-loop-state g-open
                    payload: 0 lyapunov-measure: '(450.0 . 10)
                    max-remaining-headroom: 0.75 frontier-remaining-count: 12))
             (rcpt-bcut (run-epistemic-graph-loop!
                          st0 pol
                          state-digest-fn: (lambda (_s) 'capped-frontier-digest)
                          det-step-fn: (lambda (s _f)
                                         (let ((k (+ (.ref s 'payload) 1)))
                                           (if (< k 3)
                                             (make-epistemic-loop-state g-open
                                               payload: k lyapunov-measure: '(450.0 . 10)
                                               max-remaining-headroom: 0.75 frontier-remaining-count: 12
                                               epistemic-boundary-cut?: #t)
                                             (make-epistemic-loop-state g-done
                                               payload: k lyapunov-measure: '(170.0 . 4)
                                               max-remaining-headroom: 0.0 frontier-remaining-count: 0))))
                          synth-step-fn: (lambda (s _f) s)))
             ;; Non-boundary-cut identical digest stutters STILL halt cleanly at max-stutter=2!
             (rcpt-stut (run-epistemic-graph-loop!
                          st0 pol
                          state-digest-fn: (lambda (_s) 'capped-frontier-digest)
                          det-step-fn: (lambda (s _f)
                                         (make-epistemic-loop-state g-open
                                           payload: (+ (.ref s 'payload) 1) lyapunov-measure: '(450.0 . 10)
                                           max-remaining-headroom: 0.75 frontier-remaining-count: 12))
                          synth-step-fn: (lambda (s _f)
                                           (make-epistemic-loop-state g-open
                                             payload: (+ (.ref s 'payload) 1) lyapunov-measure: '(450.0 . 10)
                                             max-remaining-headroom: 0.75 frontier-remaining-count: 12)))))
        (check (.ref rcpt-bcut 'halt-decision) => 'obligation-discharged)
        (check (.ref rcpt-bcut 'deterministic-steps) => 3)
        (check (.ref rcpt-bcut 'oracle-steps) => 0)
        (check (.ref rcpt-stut 'halt-decision) => 'cycle-oscillation-detected)
        (check (.ref rcpt-stut 'halt-reason) => 'repeated-stutter-no-progress)))

    (test-case "22. Ceiling-Toggle-Independent Admissibility Guard Soundness (Lab Thm 24)"
      ;; When `enable-ceiling-halt?: #f`, an inadmissible `metric-snapshot` (RD + tail-jitter
      ;; violation -> `all-bounds-admissible? = #f`) MUST NOT falsely converge to
      ;; `'lyapunov-plateau-verified`, `'target-infeasible-verified`, or `'voi-frontier-dominated`!
      ;; On an unrecoverable open-headroom plateau it MUST escalate to `'blocked-on-human`!
      (let* ((bad-snap (make-epistemic-metric-snapshot
                        p50-us: 50.0 p95-us: 80.0 p99-us: 80.0
                        speedup-vs-base: 2.0 achieved-gb-s: 120.0
                        memory-bytes: 1000000 logical-unfused-bytes: 1000000 entropy-floor-bytes: 1000000
                        max-abs-err: 0.50 distortion-budget: 0.01
                        max-tail-jitter-ratio: 1.15 target-tail-jitter-ratio: 1.05
                        peak-dram-bw-gb-s: 200.0))
             (inf-cert (assess-physical-target-infeasibility
                        baseline-latency-us: 100.0 entropy-floor-bytes: 1000000
                        logical-unfused-bytes: 1000000 flops: 1000000
                        peak-dram-bw-gb-s: 200.0 boost-factor: 1.08 target-speedup: 100.0))
             (g   (make-obligation-graph "g-toggle-adm"
                    obligations: (list (make-obligation "ob-1" required-evidence-ids: '("ev-1")))
                    evidence: '()
                    synthesis-holes: (list (make-synthesis-hole "h1" "ob-1"))
                    cut: 1))
             (st  (make-epistemic-loop-state g
                    lyapunov-measure: '(50.0 . 1000000)
                    max-remaining-headroom: 0.5
                    frontier-remaining-count: 1
                    max-frontier-voi: 0.001
                    plateau-streak: 4
                    steps-executed: 4
                    epoch-steps-executed: 4
                    metric-snapshot: bad-snap
                    target-infeasibility: inf-cert))
             (pol (make-epistemic-loop-policy
                   goal-obligation-ids: '("ob-1")
                   enable-ceiling-halt?: #f
                   infeasibility-mode: 'immediate
                   voi-gain-threshold: 0.05
                   plateau-window: 2
                   open-headroom-plateau-window: 4))
             (ver (evaluate-epistemic-loop-halt st pol)))
        (check (.ref bad-snap 'all-bounds-admissible?) => #f)
        (check (.ref inf-cert 'infeasible?) => #t)
        (check (.ref ver 'decision) => 'blocked-on-human)
        (check (.ref ver 'reason) => 'inadmissible-incumbent-unrecoverable)
        ;; Admissible snapshot with `enable-ceiling-halt?: #f` still halts cleanly!
        (let* ((ok-snap (make-epistemic-metric-snapshot
                         p50-us: 50.0 p95-us: 52.0 p99-us: 52.0
                         speedup-vs-base: 2.0 achieved-gb-s: 120.0
                         memory-bytes: 1000000 logical-unfused-bytes: 1000000 entropy-floor-bytes: 1000000
                         max-abs-err: 0.001 distortion-budget: 0.01
                         max-tail-jitter-ratio: 1.15 target-tail-jitter-ratio: 1.05
                         peak-dram-bw-gb-s: 200.0))
               (st-ok   (make-epistemic-loop-state g
                          lyapunov-measure: '(50.0 . 1000000)
                          max-remaining-headroom: 0.5
                          frontier-remaining-count: 1
                          plateau-streak: 4 steps-executed: 4 epoch-steps-executed: 4
                          metric-snapshot: ok-snap))
               (pol-ok  (make-epistemic-loop-policy
                         goal-obligation-ids: '("ob-1")
                         enable-ceiling-halt?: #f
                         plateau-window: 2 open-headroom-plateau-window: 4))
               (ver-ok  (evaluate-epistemic-loop-halt st-ok pol-ok)))
          (check (.ref ok-snap 'all-bounds-admissible?) => #t)
          (check (.ref ver-ok 'decision) => 'lyapunov-plateau-verified))))

    (test-case "23. Pareto-Monotone Lyapunov Gain & Calibrated Upper-Bound VOI (Lab Thm 25)"
      ;; 23a. Simultaneous latency (-0.2%) + 50% structural/memory collapse MUST preserve
      ;;      50% Pareto gain (strictly eliminating the lexicographic non-monotonicity paradox!).
      (let ((g-tie  (lyapunov-relative-gain '(50.0 . 67108866) '(50.0 . 33554433)))
            (g-fast (lyapunov-relative-gain '(50.0 . 67108866) '(49.9 . 33554433)))
            (g-lat  (lyapunov-relative-gain '(50.0 . 67108866) '(25.0 . 67108866)))
            (g-reg  (lyapunov-relative-gain '(50.0 . 67108866) '(51.0 . 33554433))))
        (check (>= g-tie 0.499) => #t)
        (check (>= g-fast g-tie) => #t)
        (check (>= g-fast 0.499) => #t)
        (check (>= g-lat 0.499) => #t)
        (check (= g-reg 0.0) => #t))
      ;; 23b. Calibrated frontier VOI respects admissibility + open non-latency SLAs and
      ;;      tightly bounds admissible non-empty frontiers by `min(phys-hr, cone-hr)`.
      (check (assess-calibrated-frontier-voi
              all-admissible?: #f non-latency-slas-met?: #t frontier-empty?: #f
              physical-headroom: 0.005 causal-cone-headroom: 0.005) => 1.0)
      (check (assess-calibrated-frontier-voi
              all-admissible?: #t non-latency-slas-met?: #f frontier-empty?: #f
              physical-headroom: 0.005 causal-cone-headroom: 0.005) => 1.0)
      (check (assess-calibrated-frontier-voi
              all-admissible?: #t non-latency-slas-met?: #t frontier-empty?: #t
              physical-headroom: 0.80 causal-cone-headroom: 0.80) => 0.0)
      (check (assess-calibrated-frontier-voi
              all-admissible?: #t non-latency-slas-met?: #t frontier-empty?: #f
              physical-headroom: 0.005 causal-cone-headroom: 0.40) => 0.005)
      (check (voi-frontier-dominated?
              (assess-calibrated-frontier-voi
               all-admissible?: #t non-latency-slas-met?: #t frontier-empty?: #f
               physical-headroom: 0.005 causal-cone-headroom: 0.40)
              0.02) => #t))))
