;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Epistemic Graph Loop Verification (`epistemic-graph-loop.ss`):
;;; Demonstrates single-import `(prefix-in .../graph-engine/interface ge.)` usage
;;; and verifies ALL 5 mathematical halting & selective re-opening theorems:
;;;   1. `'obligation-discharged` halts immediately with 0 wasted oracle turns
;;;   2. Deterministic-First Precedence executes det tasks with 0 LLM oracle calls
;;;   3. `'lyapunov-plateau-verified` halts on verified zero-headroom plateau
;;;   4. `'cycle-oscillation-detected` halts immediately on repeated state digest
;;;   5. `reopen-epistemic-graph-loop` wakes up selectively on bitemporal `cone-dirty?`
;;;      and remains quiescent on clean cones!

(import :std/test
        (only-in :clan/poo/object .ref)
        (only-in :tao3k/agentic-ai-lab/modules/graph-engine/epistemic-metrics
                 make-epistemic-bound assess-epistemic-ceilings)
        (only-in :tao3k/agentic-ai-lab/modules/graph-engine/epistemic-graph-loop
                 run-epistemic-graph-loop!)
        (prefix-in :tao3k/agentic-ai-lab/modules/graph-engine/interface ge.))

(export graph-engine-epistemic-graph-loop-test)

(def (make-test-graph discharged? det-ready? hole-open? cut)
  (let ((evs (if discharged?
               (list (ge.make-evidence-fact "ev-verified" '((ok . #t))
                                            origin-tier: 'observed-fact endorsed?: #t))
               '()))
        (tasks (if det-ready?
                 (list (ge.make-deterministic-task-node
                        "det-eval-1" "goal-opt" "ev-verified" 'det-eval-flow '()
                        effect-class: 'pure-cas))
                 '()))
        (holes (if hole-open?
                 (list (ge.make-synthesis-hole
                        "hole-propose" "goal-opt"
                        description: "propose next operator config"))
                 '())))
    (ge.make-obligation-graph
     "opt-graph"
     obligations: (list (ge.make-obligation
                         "goal-opt"
                         title: "Reach certified operator optimum"
                         required-evidence-ids: '("ev-verified")
                         min-trust-role: 'observed-fact))
     evidence: evs
     det-tasks: tasks
     synthesis-holes: holes
     cut: cut)))

(def graph-engine-epistemic-graph-loop-test
  (test-suite "GraphEngine Epistemic Graph Loop (Unified Prefix Interface)"

    (test-case "1. Deterministic-First executes ready det task (0 LLM calls) then halts on obligation-discharged"
      (let* ((g0     (make-test-graph #f #t #t 1))
             (st0    (ge.make-epistemic-loop-state
                      g0 payload: '((lat . 1000.0))
                      lyapunov-measure: '(1000.0 . 100)
                      max-remaining-headroom: 0.8
                      frontier-remaining-count: 4))
             (policy (ge.make-epistemic-loop-policy
                      goal-obligation-ids: '("goal-opt")
                      headroom-epsilon: 0.02
                      plateau-window: 2))
             (rcpt   (ge.run-epistemic-graph-loop!
                      st0 policy
                      det-step-fn: (lambda (st _f)
                                     (ge.make-epistemic-loop-state
                                      (make-test-graph #t #f #f 2)
                                      payload: '((lat . 120.0))
                                      lyapunov-measure: '(120.0 . 50)
                                      max-remaining-headroom: 0.0
                                      frontier-remaining-count: 3))
                      synth-step-fn: (lambda (_st _f)
                                       (error "Oracle MUST NOT be called when det task is ready!")))))
        (check (.ref rcpt 'converged?) => #t)
        (check (.ref rcpt 'halt-decision) => 'obligation-discharged)
        (check (.ref rcpt 'deterministic-steps) => 1)
        (check (.ref rcpt 'oracle-steps) => 0)
        (check (.ref rcpt 'total-steps) => 1)))

    (test-case "2. Verified zero-headroom Lyapunov plateau halts scientifically without exhausting fuse"
      (let* ((g0     (make-test-graph #f #f #t 1))
             (st0    (ge.make-epistemic-loop-state
                      g0 payload: '((iter . 0))
                      lyapunov-measure: '(385.0 . 64)
                      max-remaining-headroom: 0.01
                      frontier-remaining-count: 10))
             (policy (ge.make-epistemic-loop-policy
                      goal-obligation-ids: '("goal-opt")
                      headroom-epsilon: 0.02
                      plateau-window: 2
                      safety-fuse-cap: 50))
             (rcpt   (ge.run-epistemic-graph-loop!
                      st0 policy
                      state-digest-fn: (lambda (s) (list 'step (.ref s 'steps-executed)))
                      synth-step-fn: (lambda (st _f)
                                       ;; No Lyapunov drop & headroom stays <= epsilon
                                       (ge.make-epistemic-loop-state
                                        (.ref st 'obligation-graph)
                                        payload: (list (cons 'iter (+ 1 (.ref st 'steps-executed))))
                                        lyapunov-measure: '(385.0 . 64)
                                        max-remaining-headroom: 0.01
                                        frontier-remaining-count: 9)))))
        (check (.ref rcpt 'converged?) => #t)
        (check (.ref rcpt 'halt-decision) => 'lyapunov-plateau-verified)
        (check (.ref rcpt 'oracle-steps) => 2)
        (check (< (.ref rcpt 'total-steps) 50) => #t)))

    (test-case "3. State-digest oscillation (A -> B -> A) halts fail-closed immediately"
      (let* ((g0     (make-test-graph #f #f #t 1))
             (st0    (ge.make-epistemic-loop-state
                      g0 payload: 'A
                      lyapunov-measure: '(500.0 . 10)
                      max-remaining-headroom: 0.5
                      frontier-remaining-count: 8))
             (policy (ge.make-epistemic-loop-policy
                      goal-obligation-ids: '("goal-opt")
                      safety-fuse-cap: 20))
             (rcpt   (ge.run-epistemic-graph-loop!
                      st0 policy
                      state-digest-fn: (lambda (s) (.ref s 'payload))
                      synth-step-fn: (lambda (st _f)
                                       (ge.make-epistemic-loop-state
                                        (.ref st 'obligation-graph)
                                        payload: (if (eq? (.ref st 'payload) 'A) 'B 'A)
                                        lyapunov-measure: '(500.0 . 10)
                                        max-remaining-headroom: 0.5
                                        frontier-remaining-count: 8)))))
        (check (.ref rcpt 'converged?) => #f)
        (check (.ref rcpt 'halt-decision) => 'cycle-oscillation-detected)
        (check (<= (.ref rcpt 'total-steps) 2) => #t)))

    (test-case "4. Bitemporal causal-cone dirtiness selectively reopens discharged loop while clean cone stays quiescent"
      (let* ((g-done (make-test-graph #t #f #t 1))
             (st-done (ge.make-epistemic-loop-state
                       g-done payload: 'champion-176kib
                       lyapunov-measure: '(120.62 . 8)
                       max-remaining-headroom: 0.0
                       frontier-remaining-count: 0))
             ;; Clean cone: mutation on unrelated subject -> MUST NOT reopen!
             (m-clean (ge.make-org-bitemporal-mutation "m1" "unrelated-module" 10 10))
             ;; Dirty cone: hardware UB cap tightened on `ascend-ub-cap` -> MUST reopen!
             (m-dirty (ge.make-org-bitemporal-mutation "m2" "ascend-ub-cap" 20 20)))
        (let-values (((reop-clean? st-c _cone-c)
                      (ge.reopen-epistemic-graph-loop
                       st-done "cone-ascend" '("ascend-ub-cap") 5 5 25 25 (list m-clean))))
          (check reop-clean? => #f)
          (check (.ref st-c 'perturbation-epoch) => 0))
        (let-values (((reop-dirty? st-d _cone-d)
                      (ge.reopen-epistemic-graph-loop
                       st-done "cone-ascend" '("ascend-ub-cap") 5 5 25 25 (list m-dirty)
                       retracted-evidence-ids: '("ev-verified")
                       new-headroom: 0.9
                       new-frontier-count: 6)))
          (check reop-dirty? => #t)
          (check (.ref st-d 'perturbation-epoch) => 1)
          (check (.ref st-d 'reopen-count) => 1)
          (let ((ver (ge.evaluate-epistemic-loop-halt
                      st-d (ge.make-epistemic-loop-policy goal-obligation-ids: '("goal-opt")))))
            ;; Previously discharged obligation is now UNSATISFIED due to retracted evidence -> reopens!
            (check (.ref ver 'should-halt?) => #f)
            (check (.ref ver 'decision) => 'continue-synthesis)))))

    (test-case "5. Library OrgContextSession Two-Zone KV-Prefix Turn Packet & Temporal-Causality Structural Impact"
      (let* ((org-doc (ge.make-epistemic-goal-org-document
                       "doc-opt-case"
                       "Goal Operator Convergence"
                       "goal-opt"
                       "ev-verified"
                       "Reach certified Pareto-optimal kernel under hardware SRAM ceiling."))
             (ev1     (ge.make-evidence-fact "ev-verified" '((lat . 120.6))
                                             origin-tier: 'observed-fact endorsed?: #t)))
        (let-values (((_s1 pkt1)
                      (ge.make-epistemic-context-turn-packet "opt-case.org" org-doc cut: 1))
                     ((_s2 pkt2)
                      (ge.make-epistemic-context-turn-packet
                       "opt-case.org" org-doc evidence: (list ev1) cut: 2)))
          ;; Zone-1 KV-prefix digest is strictly bit-for-bit invariant across evidence turns!
          (check (string? (.ref pkt1 'zone1-prefix-digest)) => #t)
          (check (equal? (.ref pkt1 'zone1-prefix-digest)
                         (.ref pkt2 'zone1-prefix-digest)) => #t))
        ;; Structural impact analysis via `temporal-causality` propagates `ub-cap -> n-tile -> ev-verified`!
        (let* ((g-done  (make-test-graph #t #f #t 1))
               (st-done (ge.make-epistemic-loop-state g-done payload: 'champ-176k))
               (m-dirty (ge.make-org-bitemporal-mutation "m-ub" "ascend-ub-cap" 20 20)))
          (let-values (((reop? st2 impact _cone)
                        (ge.epistemic-loop-record-perturbation-impact
                         st-done
                         "cone-ascend-impact"
                         '("ascend-ub-cap" "tile-n128" "ev-verified")
                         '(("tile-n128" "ascend-ub-cap" depends-on)
                           ("ev-verified" "tile-n128" depends-on))
                         '("ascend-ub-cap")
                         5 5 25 25 (list m-dirty)
                         new-headroom: 0.9 new-frontier-count: 4)))
            (check reop? => #t)
            (check (and (member "ev-verified" (.ref impact 'affected-node-ids)) #t) => #t)
            ;; `ev-verified` was AUTOMATICALLY retracted via transitive structural impact!
            (let ((ver (ge.evaluate-epistemic-loop-halt
                        st2 (ge.make-epistemic-loop-policy goal-obligation-ids: '("goal-opt")))))
              (check (.ref ver 'should-halt?) => #f)
              (check (.ref ver 'decision) => 'continue-synthesis))))))

    (test-case "6. 4-Obligation Dependency DAG forbids premature partial halt until ALL obligations discharge"
      (let* ((mk-g (lambda (ev-ids cut)
                     (ge.make-obligation-graph
                      "multi-ob-dag"
                      obligations:
                      (list (ge.make-obligation "ob-parity" required-evidence-ids: '("ev-parity"))
                            (ge.make-obligation "ob-sram" required-evidence-ids: '("ev-sram"))
                            (ge.make-obligation "ob-hbm" required-evidence-ids: '("ev-hbm")
                                                depends-on: '("ob-parity" "ob-sram"))
                            (ge.make-obligation "ob-apex" required-evidence-ids: '("ev-sla")
                                                depends-on: '("ob-hbm")))
                      evidence: (map (lambda (id)
                                       (ge.make-evidence-fact id '((ok . #t))
                                                              origin-tier: 'observed-fact endorsed?: #t))
                                     ev-ids)
                      synthesis-holes: (list (ge.make-synthesis-hole "h1" "ob-apex" description: "next"))
                      cut: cut)))
             ;; Start with 3/4 obligations satisfied (missing `ev-hbm`!)
             (st0  (ge.make-epistemic-loop-state
                    (mk-g '("ev-parity" "ev-sram" "ev-sla") 1)
                    payload: 0 lyapunov-measure: '(120.66 . 14)
                    max-remaining-headroom: 0.4 frontier-remaining-count: 5))
             (pol  (ge.make-epistemic-loop-policy
                    goal-obligation-ids: '("ob-parity" "ob-sram" "ob-hbm" "ob-apex")
                    plateau-window: 3 safety-fuse-cap: 20))
             ;; Multi-obligation Orgize AST document also builds cleanly with Zone-1 invariance
             (org4 (ge.make-multi-obligation-goal-org-document
                    "doc-4ob" "4-Obligation Kernel SLA"
                    '(("ob-parity" "0-ULP Parity" "ev-parity" () "IEEE-754 clean")
                      ("ob-sram" "SRAM Cap" "ev-sram" () "5-pool bounded")
                      ("ob-hbm" "HBM Compression" "ev-hbm" ("ob-parity" "ob-sram") "Cut HBM >= 40%")
                      ("ob-apex" "Roofline SLA" "ev-sla" ("ob-hbm") "Discharge apex")))))
        (let-values (((_os pkt) (ge.make-epistemic-context-turn-packet "multi-ob.org" org4 cut: 1)))
          (check (string? (.ref pkt 'zone1-prefix-digest)) => #t))
        ;; Step 0 MUST NOT halt on 3/4 partial discharge!
        (let ((v0 (ge.evaluate-epistemic-loop-halt st0 pol)))
          (check (.ref v0 'should-halt?) => #f)
          (check (.ref v0 'decision) => 'continue-synthesis))
        ;; Once step 1 supplies `ev-hbm` (4/4 discharged), halts immediately!
        (let ((rcpt (ge.run-epistemic-graph-loop!
                     st0 pol
                     state-digest-fn: (lambda (s) (list 's (.ref s 'payload)))
                     synth-step-fn: (lambda (st _f)
                                      (ge.make-epistemic-loop-state
                                       (mk-g '("ev-parity" "ev-sram" "ev-hbm" "ev-sla") 2)
                                       payload: 1 lyapunov-measure: '(120.62 . 7)
                                       max-remaining-headroom: 0.0 frontier-remaining-count: 4)))))
          (check (.ref rcpt 'converged?) => #t)
          (check (.ref rcpt 'halt-decision) => 'obligation-discharged)
          (check (.ref rcpt 'oracle-steps) => 1))))

    (test-case "7. Unreachable SLA target climbs to true physical basin then halts via lyapunov-plateau-verified"
      (let* ((g0   (make-test-graph #f #f #t 1))
             (st0  (ge.make-epistemic-loop-state
                    g0 payload: 0 lyapunov-measure: '(1000.0 . 100)
                    max-remaining-headroom: 0.6 frontier-remaining-count: 10))
             ;; Unreachable goal: never discharges `ev-verified`, headroom stays 0.35!
             (pol  (ge.make-epistemic-loop-policy
                    goal-obligation-ids: '("goal-opt")
                    headroom-epsilon: 0.02
                    gain-epsilon: 0.01
                    min-basin-steps: 2
                    plateau-window: 2
                    safety-fuse-cap: 50))
             (lats '#(500.0 385.0 384.5 384.4 384.4 384.4 384.4))
             (rcpt (ge.run-epistemic-graph-loop!
                    st0 pol
                    state-digest-fn: (lambda (s) (list 'step (.ref s 'payload)))
                    synth-step-fn: (lambda (st _f)
                                     (let* ((k (+ 1 (.ref st 'payload)))
                                            (l (vector-ref lats (min (- k 1) 6))))
                                       (ge.make-epistemic-loop-state
                                        g0 payload: k lyapunov-measure: (cons l 64)
                                        max-remaining-headroom: 0.35 frontier-remaining-count: 8))))))
        (check (.ref rcpt 'converged?) => #t)
        (check (.ref rcpt 'halt-decision) => 'lyapunov-plateau-verified)
        ;; Climbed 1000 -> 500 -> 385, then halted scientifically on 2*plateau-window=4 plateau (6 steps << 50 fuse!)
        (check (<= (car (.ref (.ref rcpt 'final-state) 'lyapunov-measure)) 385.0) => #t)
        (check (< (.ref rcpt 'total-steps) 10) => #t)))

    (test-case "8. Composable N-Bound Metric Calculus (Roofline, Shannon, Custom 3rd Bound & Rate-Distortion Veto)"
      ;; 8a. Metal 3 Shannon-compressed arena + custom 3rd Energy bound (proves open N-bound composition!)
      (let* ((energy-b (ge.make-epistemic-bound 'thermal-energy bound-kind: 'energy
                                                utilization-pct: 94.0 headroom-eps: 0.10
                                                recommended-action: 'reduce-power))
             (s-super  (ge.make-epistemic-metric-snapshot
                        p50-us: 130.0 p95-us: 132.0 p99-us: 135.0
                        speedup-vs-base: 6.5
                        memory-bytes: 16777216
                        logical-unfused-bytes: 117440512
                        entropy-floor-bytes: 16777216
                        bits-per-elem: 8.0 logical-bits-per-elem: 32.0
                        flops: 67108864
                        peak-dram-bw-gb-s: 150.0 peak-l2-bw-gb-s: 450.0 peak-tflops: 10.0
                        max-abs-err: 0.008 distortion-budget: 0.02 nan-inf-count: 0
                        extra-bounds: (list energy-b))))
        (check (.ref s-super 'all-bounds-admissible?) => #t)
        (check (.ref s-super 'tail-stability-admissible?) => #t)
        (check (.ref s-super 'super-roofline-achieved?) => #t)
        ;; 4 composable bounds: Roofline + Shannon + TailStability + custom Energy!
        (check (length (.ref s-super 'bounds)) => 4)
        (check (> (.ref s-super 'shannon-compression-gain) 6.5) => #t)
        (check (> (.ref s-super 'shannon-super-roofline-mult) 5.5) => #t)
        (check (> (.ref s-super 'effective-semantic-bw-gb-s) 800.0) => #t)
        (check (eq? (.ref s-super 'roofline-tier) 'dram-memory-bound) => #t))
      ;; 8b. Compute-Ridge partition: high FLOPs / low compressed physical bytes shifts into `compute-ridge`!
      (let ((s-comp (ge.make-epistemic-metric-snapshot
                     p50-us: 120.62 memory-bytes: 7340032
                     logical-unfused-bytes: 18874368 entropy-floor-bytes: 6500000
                     bits-per-elem: 2.0 logical-bits-per-elem: 16.0
                     flops: 4294967296
                     peak-dram-bw-gb-s: 1600.0 peak-l2-bw-gb-s: 6400.0 peak-tflops: 400.0)))
        (check (eq? (.ref s-comp 'roofline-tier) 'compute-ridge) => #t)
        (check (> (.ref s-comp 'arithmetic-intensity) (.ref s-comp 'hardware-ridge-point)) => #t)
        (check (> (.ref s-comp 'shannon-coding-gain) 7.5) => #t))
      ;; 8c. Rate-Distortion fail-closed veto: high distortion rejects even with huge compression!
      (let ((s-bad (ge.make-epistemic-metric-snapshot
                    p50-us: 80.0 memory-bytes: 8388608 logical-unfused-bytes: 117440512
                    entropy-floor-bytes: 8388608 peak-dram-bw-gb-s: 150.0
                    max-abs-err: 0.25 distortion-budget: 0.02 nan-inf-count: 0)))
        (check (.ref s-bad 'rate-distortion-admissible?) => #f)
        (check (.ref s-bad 'all-bounds-admissible?) => #f)
        (check (eq? (.ref s-bad 'recommended-action) 'reject-inadmissible) => #t)
        (check (.ref s-bad 'super-roofline-achieved?) => #f))
      ;; 8d. Tail-Stability fail-closed veto: even when Roofline + Shannon saturate,
      ;; noisy tail jitter (`p99/p50 = 1.625 > 1.50`) vetoes ceiling halt!
      (let ((s-jitter (ge.make-epistemic-metric-snapshot
                       p50-us: 80.0 p95-us: 118.0 p99-us: 130.0
                       memory-bytes: 16793600
                       logical-unfused-bytes: 117456896
                       entropy-floor-bytes: 16793600
                       bits-per-elem: 8.0 logical-bits-per-elem: 32.0
                       peak-dram-bw-gb-s: 180.0
                       max-abs-err: 0.05 distortion-budget: 0.12 nan-inf-count: 0
                       max-tail-jitter-ratio: 1.50 target-tail-jitter-ratio: 1.15)))
        (check (.ref s-jitter 'rate-distortion-admissible?) => #t)
        (check (.ref s-jitter 'tail-stability-admissible?) => #f)
        (check (.ref s-jitter 'all-bounds-admissible?) => #f)
        (check (eq? (.ref s-jitter 'binding-bound-id) 'tail-stability) => #t)
        (check (eq? (.ref s-jitter 'recommended-action) 'reject-inadmissible) => #t)))

    (test-case "9. Composable N-Bound Halting Soundness: Open Bound Forbids Halt; All Saturated Halts"
      ;; 9a. Physical DRAM 96% saturated (`h_roof=0.04 <= 0.10`), BUT Shannon bound headroom = 0.75!
      (let* ((g0     (make-test-graph #f #f #t 1))
             (s-wall (ge.make-epistemic-metric-snapshot
                      p50-us: 465.0 memory-bytes: 67108864
                      logical-unfused-bytes: 117440512 entropy-floor-bytes: 16777216
                      bits-per-elem: 32.0 logical-bits-per-elem: 32.0
                      peak-dram-bw-gb-s: 150.0 max-abs-err: 1e-5 distortion-budget: 0.02))
             (s-sat  (ge.make-epistemic-metric-snapshot
                      p50-us: 115.0 memory-bytes: 16777216
                      logical-unfused-bytes: 117440512 entropy-floor-bytes: 16777216
                      bits-per-elem: 8.0 logical-bits-per-elem: 32.0
                      peak-dram-bw-gb-s: 150.0 max-abs-err: 0.005 distortion-budget: 0.02))
             (st0    (ge.make-epistemic-loop-state
                      g0 payload: 'dram-wall
                      lyapunov-measure: '(465.0 . 67108864)
                      max-remaining-headroom: 0.01 ;; low heuristic headroom!
                      plateau-streak: 2
                      frontier-remaining-count: 6
                      metric-snapshot: s-wall))
             (pol    (ge.make-epistemic-loop-policy
                      goal-obligation-ids: '("goal-opt")
                      headroom-epsilon: 0.05 plateau-window: 2
                      ceiling-headroom-eps: 0.10)))
        ;; Even with plateau-streak=2 & heuristic headroom=0.01, MUST NOT halt while Shannon bound is open!
        (check (eq? (.ref s-wall 'binding-bound-id) 'shannon-channel) => #t)
        (check (eq? (.ref s-wall 'recommended-action) 'activate-shannon-compression) => #t)
        (let ((v0 (ge.evaluate-epistemic-loop-halt st0 pol)))
          (check (.ref v0 'should-halt?) => #f)
          (check (.ref v0 'decision) => 'continue-synthesis))
        ;; Once ALL registered theoretical bounds saturate, halts cleanly with `theoretical-ceiling-verified`!
        (let ((rcpt (ge.run-epistemic-graph-loop!
                     st0 pol
                     state-digest-fn: (lambda (s) (.ref s 'payload))
                     synth-step-fn: (lambda (st _f)
                                      (ge.make-epistemic-loop-state
                                       g0 payload: 'ceiling-saturated
                                       lyapunov-measure: '(115.0 . 16777216)
                                       max-remaining-headroom: 0.0
                                       frontier-remaining-count: 4
                                       metric-snapshot: s-sat)))))
          (check (.ref rcpt 'converged?) => #t)
          (check (.ref rcpt 'halt-decision) => 'theoretical-ceiling-verified)
          (check (.ref rcpt 'oracle-steps) => 1))))

    (test-case "10. Domain-Agnostic N-Bound Circuit-Breaker & Self-Healing Re-Opening"
      (let* ((g0     (make-test-graph #t #f #f 1))
             (s-ok   (ge.make-epistemic-metric-snapshot
                      p50-us: 100.0 p99-us: 108.0 memory-bytes: 16793600
                      logical-unfused-bytes: 117456896 entropy-floor-bytes: 16793600
                      bits-per-elem: 8.0 logical-bits-per-elem: 32.0
                      peak-dram-bw-gb-s: 180.0 max-abs-err: 0.05 distortion-budget: 0.12
                      max-tail-jitter-ratio: 1.50))
             (s-jit  (ge.make-epistemic-metric-snapshot
                      p50-us: 100.0 p99-us: 195.0 memory-bytes: 16793600
                      logical-unfused-bytes: 117456896 entropy-floor-bytes: 16793600
                      bits-per-elem: 8.0 logical-bits-per-elem: 32.0
                      peak-dram-bw-gb-s: 180.0 max-abs-err: 0.05 distortion-budget: 0.12
                      max-tail-jitter-ratio: 1.50))
             (s-rd   (ge.make-epistemic-metric-snapshot
                      p50-us: 100.0 p99-us: 105.0 memory-bytes: 16793600
                      logical-unfused-bytes: 117456896 entropy-floor-bytes: 16793600
                      bits-per-elem: 4.5 logical-bits-per-elem: 32.0
                      peak-dram-bw-gb-s: 180.0 max-abs-err: 0.54 distortion-budget: 0.02
                      max-tail-jitter-ratio: 1.50))
             (st0    (ge.make-epistemic-loop-state g0 payload: 'v1 metric-snapshot: s-ok)))
        ;; Healthy N-bound snapshot does not trip circuit breaker
        (let ((b-sat  (make-epistemic-bound 'thermal utilization-pct: 95.0 headroom-eps: 0.10))
              (b-open (make-epistemic-bound 'thermal utilization-pct: 50.0 headroom-eps: 0.10)))
          (check (eq? make-epistemic-bound ge.make-epistemic-bound) => #t)
          (check (eq? run-epistemic-graph-loop! ge.run-epistemic-graph-loop!) => #t)
          (check (.ref b-sat 'saturated?) => #t)
          (check (.ref b-open 'saturated?) => #f)
          (check (.ref (assess-epistemic-ceilings (list b-sat)) 'all-saturated?) => #t)
          (check (.ref (assess-epistemic-ceilings (list b-sat b-open)) 'all-saturated?) => #f))
        (let-values (((trip? rsn bid _a) (ge.evaluate-n-bound-circuit-breaker s-ok)))
          (check trip? => #f)
          (check (eq? rsn 'healthy) => #t))
        ;; Tail-Stability jitter breach trips with exact bound attribution
        (let-values (((trip? rsn bid _a) (ge.evaluate-n-bound-circuit-breaker s-jit)))
          (check trip? => #t)
          (check (eq? rsn 'runtime-tail-jitter-breach) => #t)
          (check (eq? bid 'tail-stability) => #t))
        ;; Rate-Distortion breach trips with exact bound attribution
        (let-values (((trip? rsn bid _a) (ge.evaluate-n-bound-circuit-breaker s-rd)))
          (check trip? => #t)
          (check (eq? rsn 'runtime-rate-distortion-breach) => #t)
          (check (eq? bid 'shannon-channel) => #t))
        ;; Contract-tightening & circuit-breaker re-open forward tightened snapshots cleanly
        (let-values (((reop1? st1 _imp1 _c1)
                      (ge.epistemic-loop-reopen-on-contract-tightening
                       st0 "cone-rd" "rate-distortion-contract" 10 20
                       new-payload: 'v2-tight new-graph: (make-test-graph #f #f #t 2)
                       new-metric-snapshot: s-rd)))
          (check reop1? => #t)
          (check (.ref st1 'reopen-count) => 1)
          (check (.ref (.ref st1 'metric-snapshot) 'rate-distortion-admissible?) => #f)
          (let-values (((reop2? st2 _imp2 _c2)
                        (ge.epistemic-loop-reopen-on-circuit-breaker
                         st1 "cone-cb" 20 30
                         new-payload: 'v3-heal new-graph: (make-test-graph #f #f #t 3)
                         new-metric-snapshot: s-jit)))
            (check reop2? => #t)
            (check (.ref st2 'reopen-count) => 2)
            (check (.ref (.ref st2 'metric-snapshot) 'tail-stability-admissible?) => #f)))))))
