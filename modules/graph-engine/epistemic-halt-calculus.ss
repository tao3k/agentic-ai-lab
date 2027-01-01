;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Formal Epistemic Halt Decision Calculus (`modules/graph-engine/epistemic-halt-calculus.ss`).
;;;
;;; Domain-agnostic mathematical stopping & decision-lattice module aligned 1-to-1
;;; with `EpistemicGraphLoopAndCeilings.lean` (Attacks 11–15 & Theorems 15–19):
;;;   1. `assess-physical-target-infeasibility` — Entropy-Floor Reachable-Tier
;;;      Roofline x Compute-Ridge x Shannon target-infeasibility certificate with
;;;      conservative boost margin `alpha >= 1.0` (Theorem 15).
;;;   2. `update-monotone-lyapunov-history`, `telescoping-lyapunov-window-gain`,
;;;      `telescoping-lyapunov-plateau?` — Monotone-envelope telescoping window
;;;      Lyapunov contraction stopping with feasibility-recovery reset (Theorem 16).
;;;   3. `voi-frontier-dominated?` — Cost-aware Value-of-Information frontier
;;;      dominance stopping strictly subordinate to zero-cost deterministic moves.
;;;   4. `decide-epistemic-halt-lattice` — Total, deterministic 14-branch Halt-
;;;      Decision Priority Lattice enforcing Governance > Discharged > Cycle/Stutter
;;;      > Theoretical-Ceiling > Target-Infeasible > Lyapunov-Plateau > Blocked >
;;;      Zero-Cost-Det > VOI-Dominated > Quiescent > Safety-Fuse > Synthesis (Theorem 17).
;;;
;;; Pure Typed Gerbil Scheme: ZERO SQLite, ZERO disk I/O, ZERO `eval`, ZERO C/FFI.

(import (only-in :clan/poo/object .def .o .ref .slot? object?))

(export TargetInfeasibilityCertificate.
        target-infeasibility-certificate?
        lyapunov-strictly-improved?
        lyapunov-relative-gain
        reachable-tier-bandwidth
        assess-physical-target-infeasibility
        assess-causal-factor-cone-infeasibility
        update-monotone-lyapunov-history
        telescoping-lyapunov-window-gain
        telescoping-lyapunov-plateau?
        assess-calibrated-frontier-voi
        voi-frontier-dominated?
        decide-epistemic-halt-lattice)

(def (%ehc-opt-ref obj key default)
  (using (key : :symbol)
    (if (and (object? obj) (.slot? obj key))
      (.ref obj key)
      default)))

(.def TargetInfeasibilityCertificate.
  kind: 'agentic-ai-lab.graph-engine.target-infeasibility-certificate.v1
  authorizes-effect?: #f)

(def (target-infeasibility-certificate? x) => :boolean
  (if (and (object? x)
           (eq? (%ehc-opt-ref x 'kind #f)
                'agentic-ai-lab.graph-engine.target-infeasibility-certificate.v1))
    #t #f))

;; Strict well-founded lexicographic Lyapunov comparison:
;; `(lat', mem'+launches') < (lat, mem+launches)` with floating tolerance 1e-9.
(def (lyapunov-strictly-improved? prev-pair next-pair) => :boolean
  (if (and (pair? prev-pair) (pair? next-pair)
           (real? (car prev-pair)) (real? (car next-pair))
           (real? (cdr prev-pair)) (real? (cdr next-pair)))
    (let ((p1 (exact->inexact (car prev-pair)))
          (n1 (exact->inexact (car next-pair)))
          (p2 (exact->inexact (cdr prev-pair)))
          (n2 (exact->inexact (cdr next-pair))))
      (if (or (< n1 (- p1 1e-9))
              (and (<= n1 (+ p1 1e-9)) (< n2 (- p2 1e-9))))
        #t #f))
    #f))

;; Pareto-monotone relative Lyapunov improvement ratio (`HaltDecisionCalculus.lean` Thm 25):
;; whenever primary latency is non-regressing (`n1 <= p1 + 1e-9`), takes
;; `max((p1 - n1) / p1, (p2 - n2) / p2)` so simultaneous latency + memory/launch
;; compression NEVER loses secondary structural progress when `n1 < p1`!
(def (lyapunov-relative-gain prev-pair next-pair)
  (if (and (pair? prev-pair) (pair? next-pair)
           (real? (car prev-pair)) (real? (car next-pair))
           (real? (cdr prev-pair)) (real? (cdr next-pair)))
    (let ((p1 (exact->inexact (car prev-pair)))
          (n1 (exact->inexact (car next-pair)))
          (p2 (exact->inexact (cdr prev-pair)))
          (n2 (exact->inexact (cdr next-pair))))
      (if (<= n1 (+ p1 1e-9))
        (let ((g1 (if (and (> p1 1e-9) (< n1 (- p1 1e-9))) (/ (- p1 n1) p1) 0.0))
              (g2 (if (and (> p2 1e-9) (< n2 (- p2 1e-9))) (/ (- p2 n2) p2) 0.0)))
          (max g1 g2))
        0.0))
    0.0))

;;; Reachable peak memory-tier bandwidth (GB/s) evaluated at `bytes`
;;; (`EpistemicGraphLoopAndCeilings.lean` Theorem 15a):
;;; monotone non-increasing in working-set size so evaluating at `entropy-floor-bytes`
;;; is a universally sound upper bound over all valid schedules (`cand-bytes >= H_min`).
(def (reachable-tier-bandwidth bytes cache-capacity-bytes peak-dram-bw-gb-s peak-l2-bw-gb-s)
  (let* ((b      (max 0.0 (exact->inexact bytes)))
         (cap    (if (and (real? cache-capacity-bytes) (> cache-capacity-bytes 0))
                   (exact->inexact cache-capacity-bytes)
                   0.0))
         (pk-d   (max 1e-6 (exact->inexact peak-dram-bw-gb-s)))
         (pk-l2  (max pk-d (if (real? peak-l2-bw-gb-s)
                             (exact->inexact peak-l2-bw-gb-s)
                             (* 3.0 pk-d)))))
    (if (and (> cap 0.0) (> b 0.0) (<= b cap))
      (values pk-l2 'l2-cache-super-dram)
      (values pk-d  'dram-memory-bound))))

;;; Entropy-Floor Reachable-Tier Physical x Shannon Target-Infeasibility Assessor
;;; (`EpistemicGraphLoopAndCeilings.lean` Attacks 11a-11b & Theorem 15):
;;; Computes universally conservative upper bounds `(U_speedup, U_g_shannon, U_sigma)`
;;; at `entropy-floor-bytes` with silicon boost safety factor `boost-factor >= 1.0`.
(def (assess-physical-target-infeasibility
      baseline-latency-us: (baseline-latency-us 0.0)
      entropy-floor-bytes: (entropy-floor-bytes 0)
      logical-unfused-bytes: (logical-unfused-bytes #f)
      flops: (flops 0)
      peak-dram-bw-gb-s: (peak-dram-bw-gb-s 150.0)
      peak-l2-bw-gb-s: (peak-l2-bw-gb-s #f)
      cache-capacity-bytes: (cache-capacity-bytes #f)
      peak-tflops: (peak-tflops 10.0)
      boost-factor: (boost-factor 1.08)
      target-speedup: (target-speedup #f)
      target-roofline-pct: (target-roofline-pct #f)
      target-shannon-gain: (target-shannon-gain #f)
      target-super-roofline-mult: (target-super-roofline-mult #f))
  (let* ((base-us (max 0.0 (exact->inexact baseline-latency-us)))
         (h-min   (max 0.0 (exact->inexact entropy-floor-bytes)))
         (unf-b   (max h-min (if (and (real? logical-unfused-bytes) (> logical-unfused-bytes 0))
                               (exact->inexact logical-unfused-bytes)
                               h-min)))
         (fl-val  (max 0.0 (exact->inexact flops)))
         (pk-dram (max 1e-6 (exact->inexact peak-dram-bw-gb-s)))
         (pk-tf   (max 1e-6 (exact->inexact peak-tflops)))
         (alpha   (max 1.0 (exact->inexact boost-factor))))
    (let-values (((reach-bw reach-tier)
                  (reachable-tier-bandwidth h-min cache-capacity-bytes pk-dram peak-l2-bw-gb-s)))
      (let* ((eff-bw     (* alpha reach-bw))
             (eff-tf     (* alpha pk-tf))
             (t-mem-min  (if (> h-min 0.0) (/ h-min (* eff-bw 1000.0)) 0.0))
             (t-comp-min (if (> fl-val 0.0) (/ fl-val (* eff-tf 1.0e6)) 0.0))
             (t-min-us   (max t-mem-min t-comp-min))
             (bind-wall  (cond
                          ((and (> t-comp-min 0.0) (>= t-comp-min t-mem-min)) 'compute-ridge)
                          (else reach-tier)))
             (u-speedup  (if (and (> base-us 0.0) (> t-min-us 1e-9))
                           (/ base-us t-min-us)
                           +inf.0))
             (u-g-shan   (if (> h-min 0.0)
                           (max 1.0 (/ unf-b h-min))
                           +inf.0))
             (u-sigma    (if (finite? u-g-shan)
                           (* u-g-shan (/ eff-bw pk-dram))
                           +inf.0))
             ;; Disjunctive SLA guard (`EfficiencyCeilingHaltingSafety.lean` Attack 18a & Thm 27):
             ;; `target-speedup` cannot refute an OR-obligation when `target-roofline-pct <= 100`
             ;; provides an achievable alternative discharge branch!
             (roof-alt?  (and (real? target-roofline-pct)
                              (> (exact->inexact target-roofline-pct) 0.0)
                              (<= (exact->inexact target-roofline-pct) 100.0)))
             (sp-inf?    (and (not roof-alt?)
                              (real? target-speedup)
                              (> (exact->inexact target-speedup) 0.0)
                              (> base-us 0.0)
                              (> t-min-us 1e-9)
                              (> (exact->inexact target-speedup) u-speedup)))
             (sh-inf?    (and (real? target-shannon-gain)
                              (> (exact->inexact target-shannon-gain) 0.0)
                              (> h-min 0.0)
                              (> (exact->inexact target-shannon-gain) u-g-shan)))
             (sg-inf?    (and (real? target-super-roofline-mult)
                              (> (exact->inexact target-super-roofline-mult) 0.0)
                              (> h-min 0.0)
                              (> (exact->inexact target-super-roofline-mult) u-sigma)))
             (inf?       (or sp-inf? sh-inf? sg-inf?))
             (reason     (cond
                          (sp-inf? 'speedup-exceeds-entropy-floor-roofline)
                          (sh-inf? 'shannon-gain-exceeds-entropy-floor)
                          (sg-inf? 'super-roofline-exceeds-entropy-floor)
                          (else    'target-physically-feasible))))
        (.o (:: @ TargetInfeasibilityCertificate.)
            (infeasible? := inf?)
            (reason := reason)
            (binding-physical-wall := bind-wall)
            (reachable-tier := reach-tier)
            (reachable-tier-bw-gb-s := reach-bw)
            (boost-factor := alpha)
            (min-achievable-latency-us := t-min-us)
            (speedup-upper-bound := u-speedup)
            (shannon-gain-upper-bound := u-g-shan)
            (super-roofline-upper-bound := u-sigma)
            (speedup-infeasible? := sp-inf?)
            (shannon-gain-infeasible? := sh-inf?)
            (super-roofline-infeasible? := sg-inf?))))))

;;; Dynamic Shannon-Guarded Causal Factor-Cone Target-Infeasibility Assessor
;;; (`EpistemicLoop/FactorConeAndBudget.lean` Attack 15a & Theorem 19):
;;; Computes `U_causal = sp_inc * (100 / eta_shan) * rem_non_shannon_mult * boost_factor`
;;; so synergistic Shannon compression leaps (`eta_shan < 100%`) are NEVER falsely
;;; pruned while saturated-Shannon compute/SFU ceilings (like Softmax) halt in 3-4 turns!
(def (assess-causal-factor-cone-infeasibility
      incumbent-speedup: (incumbent-speedup 0.0)
      shannon-efficiency-pct: (shannon-efficiency-pct 100.0)
      remaining-non-shannon-mult: (remaining-non-shannon-mult 1.0)
      boost-factor: (boost-factor 1.08)
      target-speedup: (target-speedup #f)
      target-roofline-pct: (target-roofline-pct #f))
  (let* ((sp-inc   (max 0.0 (exact->inexact incumbent-speedup)))
         (eta-pct  (max 5.0 (min 100.0 (exact->inexact shannon-efficiency-pct))))
         (m-shan   (/ 100.0 eta-pct))
         (rem-m    (max 1.0 (exact->inexact remaining-non-shannon-mult)))
         (alpha    (max 1.0 (exact->inexact boost-factor)))
         (u-causal (if (> sp-inc 0.0) (* sp-inc m-shan rem-m alpha) +inf.0))
         (roof-alt? (and (real? target-roofline-pct)
                         (> (exact->inexact target-roofline-pct) 0.0)
                         (<= (exact->inexact target-roofline-pct) 100.0)))
         (inf?     (and (not roof-alt?)
                        (real? target-speedup)
                        (> (exact->inexact target-speedup) 0.0)
                        (> sp-inc 0.0)
                        (> (exact->inexact target-speedup) u-causal))))
    (.o (:: @ TargetInfeasibilityCertificate.)
        (infeasible? := inf?)
        (causal-cone? := #t)
        (reason := (if inf? 'causal-factor-cone-target-infeasible 'causal-cone-feasible))
        (binding-physical-wall := 'causal-factor-cone)
        (boost-factor := alpha)
        (speedup-upper-bound := u-causal)
        (shannon-remaining-mult := m-shan)
        (non-shannon-remaining-mult := rem-m)
        (speedup-infeasible? := inf?)
        (shannon-gain-infeasible? := #f)
        (super-roofline-infeasible? := #f))))

(def (%ehc-coerce-lyap-pair x)
  (cond
   ((and (pair? x) (real? (car x)) (real? (cdr x)))
    (cons (exact->inexact (car x)) (exact->inexact (cdr x))))
   ((real? x)
    (cons (exact->inexact x) 0.0))
   (else (cons 0.0 0.0))))

;;; Maintain bounded monotone best-so-far lexicographic Lyapunov history
;;; `[(L*_t . M*_t), (L*_{t-1} . M*_{t-1}), ...]` (`EpistemicGraphLoopAndCeilings.lean`
;;; Attack 12b & Theorem 16): resets cleanly to `(list next-pair)` on
;;; `feasibility-recovery?` so latency increases from inadmissible->admissible repair
;;; NEVER trigger false telescoping halts, and preserves lexicographic tie-breakers!
(def (update-monotone-lyapunov-history
      history
      next-measure
      max-len: (max-len 16)
      feasibility-recovery?: (feas-rec? #f))
  (using ((history : :list)
          (max-len : :fixnum)
          (feas-rec? : :boolean))
    (let ((val (%ehc-coerce-lyap-pair next-measure))
          (cap (max 2 max-len)))
      (let ((raw (cond
                  ((or feas-rec? (null? history)) (list val))
                  (else
                   (let* ((prev-best (%ehc-coerce-lyap-pair (car history)))
                          (cur-best  (cond
                                      ((<= (car prev-best) 0.0) val)
                                      ((and (> (car val) 0.0)
                                            (lyapunov-strictly-improved? prev-best val))
                                       val)
                                      (else prev-best))))
                     (cons cur-best history))))))
        (let take ((xs raw) (k cap) (acc '()))
          (if (or (null? xs) (<= k 0))
            (reverse acc)
            (take (cdr xs) (- k 1) (cons (car xs) acc))))))))

;;; Compute cumulative lexicographic relative gain over window `W`.
;;; Returns `#f` when fewer than `W + 1` admissible history points exist.
(def (telescoping-lyapunov-window-gain history window-len)
  (using ((history : :list)
          (window-len : :fixnum))
    (if (or (<= window-len 0) (< (length history) (+ window-len 1)))
      #f
      (let ((end-pair   (%ehc-coerce-lyap-pair (car history)))
            (start-pair (%ehc-coerce-lyap-pair (list-ref history window-len))))
        (lyapunov-relative-gain start-pair end-pair)))))

;;; Telescoping Monotone-Envelope Lyapunov Plateau predicate (Theorem 16):
;;; Fires iff at least `W` admissible steps elapsed AND cumulative relative gain over
;;; window `W` is strictly below `min-window-gain` (default `max(gain-eps, 0.5 * W * gain-eps)`).
(def (telescoping-lyapunov-plateau?
      history
      window-len
      gain-epsilon
      min-window-gain-override: (min-gain-override #f)) => :boolean
  (using ((history : :list)
          (window-len : :fixnum))
    (let ((cum-gain (telescoping-lyapunov-window-gain history window-len)))
      (if (not (real? cum-gain))
        #f
        (let* ((g-eps  (max 0.0 (exact->inexact gain-epsilon)))
               (thresh (if (real? min-gain-override)
                         (max 0.0 (min 0.95 (exact->inexact min-gain-override)))
                         (min 0.95 (max g-eps (* 0.5 (exact->inexact window-len) g-eps))))))
          (if (< cum-gain thresh) #t #f))))))

;;; Calibrated Physical x Causal-Cone Upper-Bound Frontier VOI (`HaltDecisionCalculus.lean` Thm 25):
;;; Returns a sound `[0.0, 1.0]` upper bound on maximum fractional improvement achievable by
;;; any remaining frontier move:
;;;   - `1.0` when incumbent is inadmissible or non-latency SLAs remain open (never prunes recovery),
;;;   - `0.0` when frontier is empty and admissible/non-latency gates are satisfied,
;;;   - `min(physical-headroom, causal-cone-headroom)` clamped to `[0.0, 1.0]` otherwise.
(def (assess-calibrated-frontier-voi
      all-admissible?: (all-adm? #t)
      non-latency-slas-met?: (non-lat-met? #t)
      frontier-empty?: (f-empty? #f)
      physical-headroom: (phys-hr 1.0)
      causal-cone-headroom: (cone-hr 1.0))
  (cond
   ((or (not all-adm?) (not non-lat-met?)) 1.0)
   (f-empty? 0.0)
   (else
    (let ((ph (if (and (real? phys-hr) (finite? phys-hr))
                (max 0.0 (min 1.0 (exact->inexact phys-hr)))
                1.0))
          (ch (if (and (real? cone-hr) (finite? cone-hr))
                (max 0.0 (min 1.0 (exact->inexact cone-hr)))
                1.0)))
      (min ph ch)))))

;;; Cost-Aware Value-of-Information (VOI) Frontier Dominance predicate (Theorem 17):
;;; Fires ONLY when enabled (`real? voi-gain-threshold > 0`) AND best remaining
;;; frontier move upper-bound gain does not exceed the LLM oracle cost threshold.
(def (voi-frontier-dominated? max-frontier-voi voi-gain-threshold) => :boolean
  (if (and (real? voi-gain-threshold)
           (> (exact->inexact voi-gain-threshold) 0.0)
           (real? max-frontier-voi)
           (<= (exact->inexact max-frontier-voi) (exact->inexact voi-gain-threshold)))
    #t #f))

;;; Total, Deterministic 14-Branch Epistemic Halt-Decision Priority Lattice
;;; (`EpistemicGraphLoopAndCeilings.lean` Attack 13 & Theorem 17):
;;; Returns `(values should-halt? decision reason)`.
(def (decide-epistemic-halt-lattice
      gov-ok?: (gov-ok? #t)
      goals-discharged?: (goals-discharged? #f)
      strict-cycle?: (strict-cycle? #f)
      stutter-halted?: (stutter-halted? #f)
      ep-steps: (ep-steps 0)
      min-basin-steps: (min-basin-steps 0)
      safety-fuse-cap: (safety-fuse-cap 64)
      all-admissible?: (all-admissible? #t)
      ceiling-saturated?: (ceiling-saturated? #f)
      eff-headroom: (eff-headroom 1.0)
      headroom-epsilon: (headroom-epsilon 0.02)
      plateau-streak: (plateau-streak 0)
      plateau-window: (plateau-window 2)
      open-plateau-window: (open-plateau-window 4)
      telescoping-tight-stalled?: (tele-tight? #f)
      telescoping-open-stalled?: (tele-open? #f)
      target-infeasible?: (target-infeasible? #f)
      causal-cone-infeasible?: (causal-cone-inf? #f)
      infeasibility-mode: (infeasibility-mode 'after-basin)
      det-ready?: (det-ready? #f)
      det-fail-streak: (det-fail-streak 0)
      max-det-non-improving: (max-det-non-improving 1)
      det-consecutive: (det-consecutive 0)
      max-det-consecutive: (max-det-consecutive 3)
      has-holes?: (has-holes? #f)
      voi-dominated?: (voi-dominated? #f)
      frontier-quiescent?: (frontier-quiescent? #f)
      has-blocked-on-human?: (has-blocked-on-human? #f))
  (let* ((basin-ok?      (>= ep-steps min-basin-steps))
         (basin-entered? (> ep-steps plateau-streak))
         (zero-hr?       (<= (exact->inexact eff-headroom) (exact->inexact headroom-epsilon)))
         (tight-plat?    (or (>= plateau-streak plateau-window) tele-tight?))
         (open-plat?     (or (>= plateau-streak open-plateau-window) tele-open?))
         (inf-enabled?   (not (eq? infeasibility-mode 'disabled)))
         (inf-active?    (and target-infeasible? inf-enabled?))
         (cone-active?   (and causal-cone-inf? inf-enabled?))
         (inf-imm?       (and inf-active? (eq? infeasibility-mode 'immediate)))
         (cone-halt?     (and cone-active? basin-ok? basin-entered? (>= plateau-streak 1)))
         (inf-basin?     (or cone-halt?
                             (and inf-active? basin-ok?
                                  (or (and (or basin-entered? zero-hr?) tight-plat?)
                                      open-plat?
                                      voi-dominated?))))
         (det-consec-ok? (or (<= max-det-consecutive 0)
                             (< det-consecutive max-det-consecutive)))
         (det-ok?        (and det-ready? (< ep-steps safety-fuse-cap)
                              (or (not has-holes?)
                                  (and (< det-fail-streak max-det-non-improving)
                                       det-consec-ok?)))))
    (cond
     ;; 1. Governance / Cedar veto ALWAYS dominates everything (Theorem 17a)
     ((not gov-ok?)
      (values #t 'blocked-on-governance 'governance-or-cedar-revoked))
     ;; 2. Goal obligation discharge ALWAYS dominates ceiling/infeasibility/plateau/fuse (Theorem 17b)
     (goals-discharged?
      (values #t 'obligation-discharged 'all-goal-obligations-verified))
     ;; 3. Strict non-trivial cycle A -> B -> A halts immediately (Theorem 9a)
     (strict-cycle?
      (values #t 'cycle-oscillation-detected 'state-digest-cycle-detected))
     ;; 4. Bounded stutter A -> A halts at >= max-stutter (Theorem 9b)
     (stutter-halted?
      (values #t 'cycle-oscillation-detected 'repeated-stutter-no-progress))
     ;; 5. Theoretical ceiling saturation strictly precedes infeasibility & det dispatch (Theorems 4a, 7a, 17d)
     ((and basin-ok? all-admissible? ceiling-saturated?)
      (values #t 'theoretical-ceiling-verified 'all-epistemic-bounds-saturated))
     ;; 6. Admissibility-guarded physical x Shannon & dynamic causal factor-cone infeasibility (Theorems 15, 17c, 19)
     ((and all-admissible? (or inf-imm? inf-basin?))
      (values #t 'target-infeasible-verified
              (if (and cone-halt? (not inf-imm?))
                'causal-factor-cone-target-infeasible
                'physical-shannon-target-infeasible)))
     ;; 7. Headroom-stratified & telescoping monotone-envelope Lyapunov plateau (Theorems 6, 11, 16)
     ((and basin-ok? all-admissible? zero-hr? tight-plat?)
      (values #t 'lyapunov-plateau-verified
              (if (>= plateau-streak plateau-window)
                'zero-headroom-lyapunov-plateau
                'telescoping-window-lyapunov-plateau)))
     ((and basin-ok? all-admissible? (not zero-hr?) open-plat?)
      (values #t 'lyapunov-plateau-verified
              (if (>= plateau-streak open-plateau-window)
                'open-headroom-basin-plateau
                'telescoping-window-lyapunov-plateau)))
     ;; 8. Inadmissible incumbent unrecoverable after full open-headroom window (Theorem 6)
     ((and basin-ok? (not all-admissible?) open-plat?)
      (values #t 'blocked-on-human 'inadmissible-incumbent-unrecoverable))
     ;; 9. Zero-cost deterministic fast-path strictly precedes LLM-cost VOI pruning (Theorem 17e)
     (det-ok?
      (values #f 'continue-deterministic 'ready-deterministic-frontier))
     ;; 10. Cost-aware VOI frontier dominance (prunes negative-net-VOI LLM calls, admissibility-guarded)
     ((and basin-ok? all-admissible? voi-dominated?)
      (values #t 'voi-frontier-dominated 'net-voi-non-positive-for-oracle))
     ;; 11. ASCENT Kleene frontier quiescence
     (frontier-quiescent?
      (if has-blocked-on-human?
        (values #t 'blocked-on-human 'obligations-blocked-or-exhausted)
        (values #t 'frontier-quiescent-fixed-point 'ascent-kleene-fixed-point)))
     ;; 12. Epoch-scoped safety fuse strict last resort (Theorem 17f)
     ((>= ep-steps safety-fuse-cap)
      (values #t 'safety-fuse-tripped 'runaway-safety-fuse-reached))
     ;; 13. Synthesis oracle dispatch
     (has-holes?
      (values #f 'continue-synthesis
              (cond
               ((and det-ready? (not det-consec-ok?))
                'deterministic-subbasin-yield-to-oracle)
               (det-ready?
                'deterministic-non-improving-handoff-to-oracle)
               (else
                'open-synthesis-hole-requires-oracle))))
     ;; 14. Closed-world quiescence fallback
     (else
      (values #t 'frontier-quiescent-fixed-point 'no-actionable-frontier)))))
