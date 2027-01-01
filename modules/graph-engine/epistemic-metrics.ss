;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Composable Theoretical Ceiling & Epistemic Metric Calculus
;;; (`modules/graph-engine/epistemic-metrics.ss`).
;;;
;;; Domain-agnostic, open N-bound POO ceiling engine for `GraphEngine` Epistemic
;;; Graph Loops, formally aligned 1-to-1 with `EfficiencyCeilingHaltingSafety.lean`
;;; (Theorems 1-5):
;;;   - `EpistemicBound.`: open POO prototype for ANY theoretical ceiling
;;;     (Roofline, Shannon Information-Theory, Energy/Thermal, Queueing, Stability,
;;;     or caller-supplied domain bounds) with uniform slots:
;;;     `bound-id`, `bound-kind`, `admissible?`, `utilization-pct`, `headroom`,
;;;     `headroom-eps`, `saturated?`, `recommended-action`, `metrics`.
;;;   - Built-in composable bound constructors:
;;;       1. `make-roofline-bound`        — 3-tier Hierarchical Roofline
;;;          (`compute-ridge` / `l2-cache-super-dram` / `dram-memory-bound`).
;;;       2. `make-shannon-channel-bound` — Shannon Source-Channel Rate-Distortion
;;;          (`G_code`, `G_arena`, `G_shannon`, `BW_eff`, `sigma_shannon`, `eta_shannon`).
;;;       3. `make-epistemic-bound`       — Open constructor for ANY additional
;;;          custom theoretical bound (energy, latency SLA, memory, etc.)!
;;;   - `assess-epistemic-ceilings`: composes ANY list of N `EpistemicBound.`
;;;     objects via fail-closed admissibility (`every admissible?`) and `max`
;;;     remaining headroom across ALL bounds — halts with
;;;     `'halt-theoretical-ceiling` ONLY when ALL N bounds are simultaneously
;;;     admissible and saturated!
;;;
;;; Pure Typed Gerbil Scheme: ZERO SQLite, ZERO disk I/O, ZERO `eval`, ZERO C/FFI.

(import (only-in :clan/poo/object .def .o .ref .slot? object?))

(export EpistemicBound.
        RooflineBound.
        ShannonChannelBound.
        TailStabilityBound.
        ResourceEnvelopeBound.
        CeilingAssessment.
        EpistemicMetricSnapshot.
        epistemic-bound?
        ceiling-assessment?
        epistemic-metric-snapshot?
        make-epistemic-bound
        make-roofline-bound
        make-shannon-channel-bound
        make-tail-stability-bound
        make-resource-envelope-bound
        tail-jitter-ambiguity-band-floor
        tail-jitter-in-ambiguity-band?
        tail-jitter-two-window-admissible?
        sla-margin-in-ambiguity-band?
        multi-metric-ambiguity-band-triggered?
        multi-metric-two-window-admissible?
        roofline-cache-capacity-inconsistent?
        assess-epistemic-ceilings
        evaluate-n-bound-circuit-breaker
        epistemic-snapshot-dominates?
        make-epistemic-metric-snapshot
        metric-snapshot->ceiling-alist)

(def (%em-opt-ref obj key default)
  (using (key : :symbol)
    (if (and (object? obj) (.slot? obj key))
      (.ref obj key)
      default)))

(def (%em-clamp01 x)
  (let ((v (exact->inexact x)))
    (cond ((< v 0.0) 0.0)
          ((> v 1.0) 1.0)
          (else v))))

(.def EpistemicBound.
  kind: 'agentic-ai-lab.graph-engine.epistemic-bound.v1
  authorizes-effect?: #f)

(.def (RooflineBound. self [EpistemicBound.])
  bound-kind: 'roofline)

(.def (ShannonChannelBound. self [EpistemicBound.])
  bound-kind: 'shannon-channel)

(.def (TailStabilityBound. self [EpistemicBound.])
  bound-kind: 'tail-stability)

(.def (ResourceEnvelopeBound. self [EpistemicBound.])
  bound-kind: 'resource-envelope)

(.def CeilingAssessment.
  kind: 'agentic-ai-lab.graph-engine.ceiling-assessment.v1
  authorizes-effect?: #f)

(.def EpistemicMetricSnapshot.
  kind: 'agentic-ai-lab.graph-engine.epistemic-metric-snapshot.v2
  authorizes-effect?: #f)

(def (epistemic-bound? x) => :boolean
  (if (and (object? x)
           (eq? (%em-opt-ref x 'kind #f) 'agentic-ai-lab.graph-engine.epistemic-bound.v1))
    #t #f))

(def (ceiling-assessment? x) => :boolean
  (if (and (object? x)
           (eq? (%em-opt-ref x 'kind #f) 'agentic-ai-lab.graph-engine.ceiling-assessment.v1))
    #t #f))

(def (epistemic-metric-snapshot? x) => :boolean
  (if (and (object? x)
           (memq (%em-opt-ref x 'kind #f)
                 '(agentic-ai-lab.graph-engine.epistemic-metric-snapshot.v2
                   agentic-ai-lab.graph-engine.epistemic-metric-snapshot.v1)))
    #t #f))

;;; Open constructor for ANY custom theoretical bound (Energy, Queueing, Stability, etc.).
(def (make-epistemic-bound
      bound-id
      bound-kind: (bound-kind 'custom)
      admissible?: (admissible? #t)
      utilization-pct: (utilization-pct 0.0)
      headroom: (headroom #f)
      headroom-eps: (headroom-eps 0.10)
      recommended-action: (recommended-action 'optimize-bound)
      metrics: (metrics '()))
  (using ((bound-id : :symbol)
          (bound-kind : :symbol)
          (admissible? : :boolean)
          (recommended-action : :symbol)
          (metrics : :list))
    (let* ((util (max 0.0 (min 100.0 (exact->inexact utilization-pct))))
           (hr   (if (real? headroom)
                   (%em-clamp01 headroom)
                   (%em-clamp01 (- 1.0 (/ util 100.0)))))
           (eps  (%em-clamp01 headroom-eps))
           (sat? (and admissible? (<= hr eps))))
      (.o (:: @ EpistemicBound.)
          (bound-id)
          (bound-kind)
          (admissible?)
          (utilization-pct := util)
          (headroom := hr)
          (headroom-eps := eps)
          (saturated? := sat?)
          (recommended-action)
          (metrics)))))

;;; Built-in POO bound #1: Working-Set-Gated Monotone 3-tier Hierarchical Roofline
;;; (`compute-ridge` / `l2-cache-super-dram` / `dram-memory-bound`, Theorem 12).
;;; Tier depends ONLY on `(flops, physical-bytes, cache-capacity-bytes)`, never on
;;; achieved `phys-bw`, guaranteeing universal monotonicity with zero cliffs!
(def (make-roofline-bound
      latency-us: (latency-us 0.0)
      physical-bytes: (physical-bytes 0)
      achieved-gb-s: (achieved-gb-s 0.0)
      flops: (flops 0)
      peak-dram-bw-gb-s: (peak-dram-bw-gb-s 150.0)
      peak-l2-bw-gb-s: (peak-l2-bw-gb-s #f)
      cache-capacity-bytes: (cache-capacity-bytes #f)
      peak-tflops: (peak-tflops 10.0)
      headroom-eps: (headroom-eps 0.10))
  (let* ((lat     (exact->inexact latency-us))
         (phys-b  (max 0 physical-bytes))
         (pk-dram (max 1e-6 (exact->inexact peak-dram-bw-gb-s)))
         (pk-l2   (max pk-dram (if (real? peak-l2-bw-gb-s)
                                 (exact->inexact peak-l2-bw-gb-s)
                                 (* 3.0 pk-dram))))
         (cap-b   (if (and (real? cache-capacity-bytes) (> cache-capacity-bytes 0))
                    (exact->inexact cache-capacity-bytes)
                    0.0))
         (pk-tf   (max 1e-6 (exact->inexact peak-tflops)))
         (phys-bw (let ((ach (exact->inexact achieved-gb-s)))
                    (if (> ach 0.0)
                      ach
                      (if (and (> lat 1e-6) (> phys-b 0))
                        (/ (exact->inexact phys-b) (* lat 1000.0))
                        0.0))))
         (fl-val  (max 0.0 (exact->inexact flops)))
         (ai      (if (> phys-b 0) (/ fl-val (exact->inexact phys-b)) 0.0))
         (ridge   (/ (* pk-tf 1000.0) pk-dram))
         (ach-tf  (if (and (> lat 1e-6) (> fl-val 0.0))
                    (/ fl-val (* lat 1.0e6))
                    0.0))
         (tier    (cond
                   ((and (> fl-val 0.0) (>= ai ridge))                     'compute-ridge)
                   ((and (> cap-b 0.0) (> phys-b 0) (<= (exact->inexact phys-b) cap-b))
                    'l2-cache-super-dram)
                   (else                                                   'dram-memory-bound)))
         (hier-pct
          (min 100.0
               (case tier
                 ((compute-ridge)       (* 100.0 (/ ach-tf pk-tf)))
                 ((l2-cache-super-dram) (* 100.0 (/ phys-bw pk-l2)))
                 (else                  (* 100.0 (/ phys-bw pk-dram))))))
         (hr      (%em-clamp01 (- 1.0 (/ hier-pct 100.0))))
         (eps     (%em-clamp01 headroom-eps))
         (action  (case tier
                    ((compute-ridge)       'optimize-compute-roofline)
                    ((l2-cache-super-dram) 'optimize-cache-roofline)
                    (else                  'optimize-physical-roofline))))
    (.o (:: @ RooflineBound.)
        (bound-id := 'hierarchical-roofline)
        (admissible? := #t)
        (utilization-pct := hier-pct)
        (headroom := hr)
        (headroom-eps := eps)
        (saturated? := (<= hr eps))
        (recommended-action := action)
        (roofline-tier := tier)
        (cache-capacity-bytes := cap-b)
        (arithmetic-intensity := ai)
        (hardware-ridge-point := ridge)
        (achieved-tflops := ach-tf)
        (achieved-gb-s := phys-bw)
        (metrics := (list (cons 'roofline-tier tier)
                          (cons 'cache-capacity-bytes cap-b)
                          (cons 'arithmetic-intensity ai)
                          (cons 'hardware-ridge-point ridge)
                          (cons 'achieved-tflops ach-tf)
                          (cons 'hierarchical-roofline-pct hier-pct))))))

;;; Built-in POO bound #2: Shannon Source-Channel Rate-Distortion Bound.
(def (make-shannon-channel-bound
      physical-bytes: (physical-bytes 0)
      logical-unfused-bytes: (logical-unfused-bytes #f)
      entropy-floor-bytes: (entropy-floor-bytes #f)
      achieved-gb-s: (achieved-gb-s 0.0)
      peak-dram-bw-gb-s: (peak-dram-bw-gb-s 150.0)
      bits-per-elem: (bits-per-elem 32.0)
      logical-bits-per-elem: (logical-bits-per-elem 32.0)
      max-abs-err: (max-abs-err 0.0)
      distortion-budget: (distortion-budget 1.0e-3)
      nan-inf-count: (nan-inf-count 0)
      headroom-eps: (headroom-eps 0.10))
  (let* ((phys-b  (max 0 physical-bytes))
         (unf-b   (max phys-b (if (real? logical-unfused-bytes)
                                logical-unfused-bytes
                                phys-b)))
         (h-min   (let ((raw (if (real? entropy-floor-bytes)
                               entropy-floor-bytes
                               phys-b)))
                    (max 0 (min phys-b raw))))
         (pk-dram (max 1e-6 (exact->inexact peak-dram-bw-gb-s)))
         (phys-bw (exact->inexact achieved-gb-s))
         (b-eff   (max 1.0 (exact->inexact bits-per-elem)))
         (b-ref   (max b-eff (exact->inexact logical-bits-per-elem)))
         (g-code  (/ b-ref b-eff))
         (g-shan  (if (> phys-b 0)
                    (max 1.0 (/ (exact->inexact unf-b) (exact->inexact phys-b)))
                    1.0))
         (g-arena (max 1.0 (/ g-shan g-code)))
         (bw-eff  (* g-shan phys-bw))
         (sigma   (/ bw-eff pk-dram))
         (eta-sh  (if (> phys-b 0)
                    (min 100.0 (* 100.0 (/ (exact->inexact h-min) (exact->inexact phys-b))))
                    100.0))
         (h-shan  (if (> phys-b 0)
                    (%em-clamp01 (/ (exact->inexact (- phys-b h-min)) (exact->inexact phys-b)))
                    0.0))
         (err-v   (exact->inexact max-abs-err))
         (rd-bud  (exact->inexact distortion-budget))
         (rd-ok?  (and (= nan-inf-count 0) (finite? err-v) (<= err-v rd-bud)))
         (eps     (%em-clamp01 headroom-eps))
         (sat?    (and rd-ok? (<= h-shan eps))))
    (.o (:: @ ShannonChannelBound.)
        (bound-id := 'shannon-channel)
        (admissible? := rd-ok?)
        (utilization-pct := eta-sh)
        (headroom := h-shan)
        (headroom-eps := eps)
        (saturated? := sat?)
        (recommended-action := (if rd-ok? 'activate-shannon-compression 'reject-rate-distortion))
        (shannon-coding-gain := g-code)
        (shannon-arena-gain := g-arena)
        (shannon-compression-gain := g-shan)
        (effective-semantic-bw-gb-s := bw-eff)
        (shannon-super-roofline-mult := sigma)
        (super-roofline-achieved? := (and rd-ok? (> sigma 1.0)))
        (metrics := (list (cons 'shannon-coding-gain g-code)
                          (cons 'shannon-arena-gain g-arena)
                          (cons 'shannon-compression-gain g-shan)
                          (cons 'effective-semantic-bw-gb-s bw-eff)
                          (cons 'shannon-super-roofline-mult sigma)
                          (cons 'shannon-channel-efficiency-pct eta-sh))))))

;;; Built-in POO bound #3: Tail-Latency / Queueing Stability Bound.
;;; Guards against noisy-tail regressions (`p99 / p50 > max-jitter-ratio`) even
;;; when median latency `p50` saturates both Roofline and Shannon ceilings!
(def (make-tail-stability-bound
      p50-us: (p50-us 0.0)
      p99-us: (p99-us 0.0)
      max-jitter-ratio: (max-jitter-ratio 1.50)
      target-jitter-ratio: (target-jitter-ratio 1.15)
      headroom-eps: (headroom-eps 0.10))
  (let* ((p50    (exact->inexact p50-us))
         (p99-in (exact->inexact p99-us))
         (p99    (if (> p99-in 0.0) (max p50 p99-in) p50))
         (jr     (if (> p50 1e-6) (max 1.0 (/ p99 p50)) 1.0))
         (t-jr   (max 1.0 (exact->inexact target-jitter-ratio)))
         (m-jr   (max (+ t-jr 1e-3) (exact->inexact max-jitter-ratio)))
         (adm?   (<= jr m-jr))
         (excess (max 0.0 (- jr t-jr)))
         (budget (max 1e-6 (- m-jr t-jr)))
         (hr     (if adm? (%em-clamp01 (/ excess budget)) 1.0))
         (util   (* 100.0 (- 1.0 hr)))
         (eps    (%em-clamp01 headroom-eps))
         (sat?   (and adm? (<= hr eps))))
    (.o (:: @ TailStabilityBound.)
        (bound-id := 'tail-stability)
        (admissible? := adm?)
        (utilization-pct := util)
        (headroom := hr)
        (headroom-eps := eps)
        (saturated? := sat?)
        (recommended-action := (if adm? 'stabilize-tail-latency 'reject-tail-jitter))
        (tail-jitter-ratio := jr)
        (max-jitter-ratio := m-jr)
        (target-jitter-ratio := t-jr)
        (metrics := (list (cons 'tail-jitter-ratio jr)
                          (cons 'tail-stability-pct util)
                          (cons 'max-jitter-ratio m-jr)
                          (cons 'target-jitter-ratio t-jr))))))

;;; Built-in POO bound #4: On-Chip Memory / Working-Set & Pipeline Resource
;;; Envelope Bound (`EpistemicGraphLoopAndCeilings.lean` Theorem 8 &
;;; `EfficiencyCeilingHaltingSafety.lean` Theorem 13).
;;; Proves open N>=4 bound composition with zero changes to `assess-epistemic-ceilings`!
(def (make-resource-envelope-bound
      working-set-bytes: (working-set-bytes 0)
      max-working-set-bytes: (max-working-set-bytes 67108864)
      target-working-set-bytes: (target-working-set-bytes 8388608)
      pipe-bubble-pct: (pipe-bubble-pct 0.0)
      max-pipe-bubble-pct: (max-pipe-bubble-pct 25.0)
      target-pipe-bubble-pct: (target-pipe-bubble-pct 5.0)
      headroom-eps: (headroom-eps 0.10))
  (let* ((ws      (max 0.0 (exact->inexact working-set-bytes)))
         (t-ws    (max 1.0 (exact->inexact target-working-set-bytes)))
         (m-ws    (max (+ t-ws 1.0) (exact->inexact max-working-set-bytes)))
         (bub     (max 0.0 (exact->inexact pipe-bubble-pct)))
         (t-bub   (max 0.0 (exact->inexact target-pipe-bubble-pct)))
         (m-bub   (max (+ t-bub 1e-3) (exact->inexact max-pipe-bubble-pct)))
         (adm?    (and (finite? ws) (finite? bub) (<= ws m-ws) (<= bub m-bub)))
         (ws-hr   (if (<= ws m-ws)
                    (%em-clamp01 (/ (max 0.0 (- ws t-ws)) (max 1.0 (- m-ws t-ws))))
                    1.0))
         (bub-hr  (if (<= bub m-bub)
                    (%em-clamp01 (/ (max 0.0 (- bub t-bub)) (max 1e-6 (- m-bub t-bub))))
                    1.0))
         (hr      (if adm? (max ws-hr bub-hr) 1.0))
         (util    (* 100.0 (- 1.0 hr)))
         (eps     (%em-clamp01 headroom-eps))
         (sat?    (and adm? (<= hr eps))))
    (.o (:: @ ResourceEnvelopeBound.)
        (bound-id := 'resource-envelope)
        (admissible? := adm?)
        (utilization-pct := util)
        (headroom := hr)
        (headroom-eps := eps)
        (saturated? := sat?)
        (recommended-action := (if adm? 'compact-resource-envelope 'reject-resource-envelope-overflow))
        (working-set-bytes := ws)
        (max-working-set-bytes := m-ws)
        (pipe-bubble-pct := bub)
        (max-pipe-bubble-pct := m-bub)
        (metrics := (list (cons 'working-set-bytes ws)
                          (cons 'max-working-set-bytes m-ws)
                          (cons 'pipe-bubble-pct bub)
                          (cons 'max-pipe-bubble-pct m-bub)
                          (cons 'resource-envelope-pct util))))))

;;; Open N-Bound Ceiling Assessor (`EfficiencyCeilingHaltingSafety.lean` Thms 4 & 5):
;;; Composes ANY list of N `EpistemicBound.` objects (Roofline, Shannon, Energy,
;;; Queueing, etc.) uniformly!
(def (assess-epistemic-ceilings
      bounds-or-snap
      headroom-eps-override: (eps-override #f))
  (let* ((bounds (cond
                  ((epistemic-metric-snapshot? bounds-or-snap)
                   (%em-opt-ref bounds-or-snap 'bounds '()))
                  ((list? bounds-or-snap) bounds-or-snap)
                  (else '())))
         (valid-bs (let lp ((xs bounds) (acc '()))
                     (cond ((null? xs) (reverse acc))
                           ((epistemic-bound? (car xs)) (lp (cdr xs) (cons (car xs) acc)))
                           (else (lp (cdr xs) acc)))))
         (all-adm? (let lp ((xs valid-bs))
                     (cond ((null? xs) #t)
                           ((not (%em-opt-ref (car xs) 'admissible? #t)) #f)
                           (else (lp (cdr xs))))))
         (inadm-b  (let lp ((xs valid-bs))
                     (cond ((null? xs) #f)
                           ((not (%em-opt-ref (car xs) 'admissible? #t)) (car xs))
                           (else (lp (cdr xs))))))
         (bound-sat? (lambda (b)
                       (let ((hr  (exact->inexact (%em-opt-ref b 'headroom 1.0)))
                             (eps (exact->inexact (if (real? eps-override)
                                                    eps-override
                                                    (%em-opt-ref b 'headroom-eps 0.10)))))
                         (and (%em-opt-ref b 'admissible? #t) (<= hr eps)))))
         (all-sat? (and (pair? valid-bs)
                        all-adm?
                        (let lp ((xs valid-bs))
                          (cond ((null? xs) #t)
                                ((not (bound-sat? (car xs))) #f)
                                (else (lp (cdr xs)))))))
         (max-hr   (let lp ((xs valid-bs) (m 0.0))
                     (if (null? xs) m
                       (lp (cdr xs) (max m (exact->inexact (%em-opt-ref (car xs) 'headroom 0.0)))))))
         ;; Highest-headroom unsaturated bound guides the next optimization step!
         (binding  (let lp ((xs valid-bs) (best #f) (best-h -1.0))
                     (if (null? xs)
                       best
                       (let* ((b (car xs))
                              (h (exact->inexact (%em-opt-ref b 'headroom 0.0))))
                         (if (and (not (bound-sat? b)) (> h best-h))
                           (lp (cdr xs) b h)
                           (lp (cdr xs) best best-h))))))
         (action   (cond
                    ((not all-adm?) 'reject-inadmissible)
                    (all-sat?       'halt-theoretical-ceiling)
                    (binding        (%em-opt-ref binding 'recommended-action 'optimize-bound))
                    (else           'continue-optimize)))
         (binding-id (cond
                      (inadm-b (%em-opt-ref inadm-b 'bound-id 'inadmissible))
                      (binding (%em-opt-ref binding 'bound-id 'none))
                      (else 'all-saturated))))
    (.o (:: @ CeilingAssessment.)
        (bounds := valid-bs)
        (bound-count := (length valid-bs))
        (all-admissible? := all-adm?)
        (all-saturated? := all-sat?)
        (ceiling-verified? := all-sat?)
        (max-remaining-headroom := max-hr)
        (binding-bound := (or inadm-b binding))
        (binding-bound-id := binding-id)
        (recommended-action := action))))

;;; Domain-agnostic N-Bound Runtime Telemetry Circuit-Breaker Evaluator
;;; (`EfficiencyCeilingHaltingSafety.lean` Theorem 8):
;;; Evaluates any N composable `EpistemicBound.` objects (Roofline, Shannon
;;; Rate-Distortion, Tail-Stability, or any 4th+ custom bound) and fail-closed
;;; trips whenever ANY bound is inadmissible, returning
;;; `(values tripped? reason binding-bound-id assessment)`.
(def (evaluate-n-bound-circuit-breaker bounds-or-snap)
  (let* ((assess   (assess-epistemic-ceilings bounds-or-snap))
         (all-adm? (.ref assess 'all-admissible?))
         (bind-id  (.ref assess 'binding-bound-id))
         (reason   (if all-adm?
                     'healthy
                     (case bind-id
                       ((shannon-channel) 'runtime-rate-distortion-breach)
                       ((tail-stability)  'runtime-tail-jitter-breach)
                       ((resource-envelope) 'runtime-resource-envelope-breach)
                       ((hierarchical-roofline) 'runtime-roofline-regression)
                       (else 'runtime-bound-inadmissible)))))
    (values (not all-adm?) reason bind-id assess)))

(def (%em-admissible-bound-count snap)
  (let lp ((bs (%em-opt-ref snap 'bounds '())) (k 0))
    (if (null? bs)
      k
      (lp (cdr bs)
          (if (%em-opt-ref (car bs) 'admissible? #t) (+ k 1) k)))))

;;; Feasibility-First Composable Pareto Dominance (`EpistemicGraphLoopAndCeilings.lean`
;;; Theorem 5 & `EfficiencyCeilingHaltingSafety.lean` Theorem 9):
;;; Strictly orders candidate vs incumbent `EpistemicMetricSnapshot.` across ANY N
;;; composable `EpistemicBound.` objects:
;;;   1. All-admissible STRICTLY dominates inadmissible (`'feasibility-recovery`),
;;;   2. Inadmissible is STRICTLY forbidden from replacing admissible (`'inadmissible-vetoed`),
;;;   3. Among two inadmissible snapshots, strictly prefers more admissible bounds,
;;;      then strictly faster `p50-us` (`'inadmissible-bound-repair`),
;;;   4. Among two admissible snapshots, applies strict Pareto dominance on
;;;      `(p50-us, memory-bytes, launch-count)`.
;;; Returns `(values dominates? reason)`.
(def (epistemic-snapshot-dominates?
      cand-snap
      inc-snap
      min-improvement-ratio: (min-imp 1.0))
  (using ((cand-snap :~ epistemic-metric-snapshot?)
          (inc-snap :~ epistemic-metric-snapshot?))
    (let* ((c-adm?  (and (%em-opt-ref cand-snap 'all-bounds-admissible? #t) #t))
           (i-adm?  (and (%em-opt-ref inc-snap  'all-bounds-admissible? #t) #t))
           (c-p50   (exact->inexact (%em-opt-ref cand-snap 'p50-us 0.0)))
           (i-p50   (exact->inexact (%em-opt-ref inc-snap  'p50-us 0.0)))
           (c-mem   (%em-opt-ref cand-snap 'memory-bytes 0))
           (i-mem   (%em-opt-ref inc-snap  'memory-bytes 0))
           (c-lch   (%em-opt-ref cand-snap 'launch-count 1))
           (i-lch   (%em-opt-ref inc-snap  'launch-count 1))
           (m-imp   (max 1.0 (exact->inexact min-imp))))
      (cond
       ((and c-adm? (not i-adm?))
        (values #t 'feasibility-recovery))
       ((and i-adm? (not c-adm?))
        (values #f 'inadmissible-vetoed))
       ((and (not c-adm?) (not i-adm?))
        (let ((c-cnt (%em-admissible-bound-count cand-snap))
              (i-cnt (%em-admissible-bound-count inc-snap)))
          (cond
           ((> c-cnt i-cnt) (values #t 'inadmissible-bound-repair))
           ((< c-cnt i-cnt) (values #f 'inadmissible-vetoed))
           ((and (> c-p50 0.0) (< c-p50 (- i-p50 1e-9)))
            (values #t 'inadmissible-bound-repair))
           (else (values #f 'not-dominated)))))
       ((and (> c-p50 0.0)
             (< c-p50 (- i-p50 1e-9))
             (<= (* c-p50 m-imp) (+ i-p50 1e-9)))
        (values #t 'latency-speedup))
       ((and (> c-p50 0.0)
             (<= c-p50 (+ i-p50 1e-9))
             (<= c-mem i-mem)
             (<= c-lch i-lch)
             (or (< c-mem i-mem) (< c-lch i-lch)))
        (values #t 'pareto-structural-collapse))
       (else (values #f 'not-dominated))))))

;;; Construct an extensible `EpistemicMetricSnapshot.` carrying N composable
;;; `EpistemicBound.` objects (Roofline + Shannon + any caller `extra-bounds:`).
(def (make-epistemic-metric-snapshot
      p50-us: (p50-us 0.0)
      p95-us: (p95-us 0.0)
      p99-us: (p99-us 0.0)
      speedup-vs-base: (speedup-vs-base 1.0)
      achieved-gb-s: (achieved-gb-s 0.0)
      roofline-util-pct: (roofline-util-pct 0.0)
      memory-bytes: (memory-bytes 0)
      hbm-reduction-pct: (hbm-reduction-pct 0.0)
      launch-count: (launch-count 1)
      sram-util-pct: (sram-util-pct 0.0)
      max-abs-err: (max-abs-err 0.0)
      nan-inf-count: (nan-inf-count 0)
      pipe-bubble-pct: (pipe-bubble-pct 0.0)
      sfu-op-count: (sfu-op-count 0)
      reg-reread-count: (reg-reread-count 0)
      discharged-obligations: (discharged-obligations 0)
      total-obligations: (total-obligations 0)
      ;; Composable theoretical bound inputs (open via `extra-bounds:`):
      flops: (flops 0)
      logical-unfused-bytes: (logical-unfused-bytes #f)
      entropy-floor-bytes: (entropy-floor-bytes #f)
      bits-per-elem: (bits-per-elem 32.0)
      logical-bits-per-elem: (logical-bits-per-elem 32.0)
      peak-dram-bw-gb-s: (peak-dram-bw-gb-s 150.0)
      peak-l2-bw-gb-s: (peak-l2-bw-gb-s #f)
      cache-capacity-bytes: (cache-capacity-bytes #f)
      peak-tflops: (peak-tflops 10.0)
      distortion-budget: (distortion-budget 1.0e-3)
      max-tail-jitter-ratio: (max-tail-jitter-ratio 1.50)
      target-tail-jitter-ratio: (target-tail-jitter-ratio 1.15)
      ceiling-headroom-eps: (ceiling-headroom-eps 0.10)
      extra-bounds: (extra-bounds '()))
  (let* ((p50    (exact->inexact p50-us))
         (p95    (exact->inexact p95-us))
         (p99-raw (exact->inexact p99-us))
         (p99    (if (> p99-raw 0.0) (max p50 p99-raw) p50))
         (tail-r (if (> p50 1e-6) (/ p99 p50) 1.0))
         (rf-b   (make-roofline-bound
                  latency-us: p50 physical-bytes: memory-bytes
                  achieved-gb-s: achieved-gb-s flops: flops
                  peak-dram-bw-gb-s: peak-dram-bw-gb-s
                  peak-l2-bw-gb-s: peak-l2-bw-gb-s
                  cache-capacity-bytes: cache-capacity-bytes
                  peak-tflops: peak-tflops
                  headroom-eps: ceiling-headroom-eps))
         (phys-bw (.ref rf-b 'achieved-gb-s))
         (sh-b   (make-shannon-channel-bound
                  physical-bytes: memory-bytes
                  logical-unfused-bytes: logical-unfused-bytes
                  entropy-floor-bytes: entropy-floor-bytes
                  achieved-gb-s: phys-bw
                  peak-dram-bw-gb-s: peak-dram-bw-gb-s
                  bits-per-elem: bits-per-elem
                  logical-bits-per-elem: logical-bits-per-elem
                  max-abs-err: max-abs-err
                  distortion-budget: distortion-budget
                  nan-inf-count: nan-inf-count
                  headroom-eps: ceiling-headroom-eps))
         (ts-b   (make-tail-stability-bound
                  p50-us: p50 p99-us: p99
                  max-jitter-ratio: max-tail-jitter-ratio
                  target-jitter-ratio: target-tail-jitter-ratio
                  headroom-eps: ceiling-headroom-eps))
         (bounds (append (list rf-b sh-b ts-b) extra-bounds))
         (assess (assess-epistemic-ceilings bounds))
         (pk-dram (max 1e-6 (exact->inexact peak-dram-bw-gb-s)))
         (dram-pct (if (> (exact->inexact roofline-util-pct) 0.0)
                     (exact->inexact roofline-util-pct)
                     (* 100.0 (/ phys-bw pk-dram)))))
    (.o (:: @ EpistemicMetricSnapshot.)
        (p50-us := p50)
        (p95-us := p95)
        (p99-us := p99)
        (tail-jitter-ratio := tail-r)
        (speedup-vs-base := (exact->inexact speedup-vs-base))
        (achieved-gb-s := phys-bw)
        (roofline-util-pct := dram-pct)
        (memory-bytes)
        (hbm-reduction-pct := (exact->inexact hbm-reduction-pct))
        (launch-count)
        (sram-util-pct := (exact->inexact sram-util-pct))
        (max-abs-err := (exact->inexact max-abs-err))
        (nan-inf-count)
        (pipe-bubble-pct := (exact->inexact pipe-bubble-pct))
        (sfu-op-count)
        (reg-reread-count)
        (discharged-obligations)
        (total-obligations)
        ;; Open composable bounds & unified ceiling assessment:
        (bounds)
        (roofline-bound := rf-b)
        (shannon-bound := sh-b)
        (tail-stability-bound := ts-b)
        (ceiling-assessment := assess)
        (max-ceiling-headroom := (.ref assess 'max-remaining-headroom))
        (binding-bound-id := (.ref assess 'binding-bound-id))
        (recommended-action := (.ref assess 'recommended-action))
        (all-bounds-admissible? := (.ref assess 'all-admissible?))
        ;; Direct convenience projections from Roofline, Shannon & Tail-Stability bounds:
        (roofline-tier := (.ref rf-b 'roofline-tier))
        (arithmetic-intensity := (.ref rf-b 'arithmetic-intensity))
        (hardware-ridge-point := (.ref rf-b 'hardware-ridge-point))
        (achieved-tflops := (.ref rf-b 'achieved-tflops))
        (hierarchical-roofline-pct := (.ref rf-b 'utilization-pct))
        (roofline-headroom := (.ref rf-b 'headroom))
        (shannon-coding-gain := (.ref sh-b 'shannon-coding-gain))
        (shannon-arena-gain := (.ref sh-b 'shannon-arena-gain))
        (shannon-compression-gain := (.ref sh-b 'shannon-compression-gain))
        (effective-semantic-bw-gb-s := (.ref sh-b 'effective-semantic-bw-gb-s))
        (shannon-super-roofline-mult := (.ref sh-b 'shannon-super-roofline-mult))
        (shannon-channel-efficiency-pct := (.ref sh-b 'utilization-pct))
        (shannon-headroom := (.ref sh-b 'headroom))
        (rate-distortion-admissible? := (.ref sh-b 'admissible?))
        (super-roofline-achieved? := (.ref sh-b 'super-roofline-achieved?))
        (tail-stability-pct := (.ref ts-b 'utilization-pct))
        (tail-stability-headroom := (.ref ts-b 'headroom))
        (tail-stability-admissible? := (.ref ts-b 'admissible?)))))

(def (metric-snapshot->ceiling-alist snap)
  (using ((snap :~ epistemic-metric-snapshot?))
    (list (cons 'p50-us (.ref snap 'p50-us))
          (cons 'p99-us (.ref snap 'p99-us))
          (cons 'tail-jitter-ratio (.ref snap 'tail-jitter-ratio))
          (cons 'tail-stability-pct (.ref snap 'tail-stability-pct))
          (cons 'tail-stability-admissible? (.ref snap 'tail-stability-admissible?))
          (cons 'speedup-vs-base (.ref snap 'speedup-vs-base))
          (cons 'roofline-tier (.ref snap 'roofline-tier))
          (cons 'arithmetic-intensity (.ref snap 'arithmetic-intensity))
          (cons 'hardware-ridge-point (.ref snap 'hardware-ridge-point))
          (cons 'achieved-tflops (.ref snap 'achieved-tflops))
          (cons 'achieved-gb-s (.ref snap 'achieved-gb-s))
          (cons 'hierarchical-roofline-pct (.ref snap 'hierarchical-roofline-pct))
          (cons 'roofline-headroom (.ref snap 'roofline-headroom))
          (cons 'shannon-coding-gain (.ref snap 'shannon-coding-gain))
          (cons 'shannon-arena-gain (.ref snap 'shannon-arena-gain))
          (cons 'shannon-compression-gain (.ref snap 'shannon-compression-gain))
          (cons 'effective-semantic-bw-gb-s (.ref snap 'effective-semantic-bw-gb-s))
          (cons 'shannon-super-roofline-mult (.ref snap 'shannon-super-roofline-mult))
          (cons 'shannon-channel-efficiency-pct (.ref snap 'shannon-channel-efficiency-pct))
          (cons 'shannon-headroom (.ref snap 'shannon-headroom))
          (cons 'bound-count (length (.ref snap 'bounds)))
          (cons 'max-ceiling-headroom (.ref snap 'max-ceiling-headroom))
          (cons 'binding-bound-id (.ref snap 'binding-bound-id))
          (cons 'recommended-action (.ref snap 'recommended-action))
          (cons 'all-bounds-admissible? (.ref snap 'all-bounds-admissible?)))))

;;; Ambiguity-Band Two-Window Tail-Jitter Discharge (`EpistemicGraphLoopAndCeilings.lean`
;;; Attack 9 & Theorem 13):
;;;   - `tail-jitter-ambiguity-band-floor(max-jr) = 1.0 + 0.65 * max(0.0, max-jr - 1.0)`
;;;     (for `max-jr = 1.50`, floor is `1.325x`: calm schedules pay ZERO second-window
;;;      overhead, while borderline schedules in `(1.325x, 1.50x]` must survive Window 2!).
(def (tail-jitter-ambiguity-band-floor max-jitter-ratio)
  (let ((lim (exact->inexact max-jitter-ratio)))
    (if (<= lim 1.0)
      1.0
      (+ 1.0 (* 0.65 (- lim 1.0))))))

(def (tail-jitter-in-ambiguity-band? jitter-ratio max-jitter-ratio)
  (let* ((jr  (exact->inexact jitter-ratio))
         (lim (exact->inexact max-jitter-ratio))
         (flr (tail-jitter-ambiguity-band-floor lim)))
    (and (<= jr lim) (> jr flr))))

(def (tail-jitter-two-window-admissible? w1-jitter-ratio w2-jitter-ratio max-jitter-ratio)
  (let ((jr1 (exact->inexact w1-jitter-ratio))
        (jr2 (exact->inexact w2-jitter-ratio))
        (lim (exact->inexact max-jitter-ratio)))
    (cond
      ((> jr1 lim) #f)
      ((tail-jitter-in-ambiguity-band? jr1 lim) (<= jr2 lim))
      (else #t))))

;;; Unified Multi-Metric Ambiguity-Band Two-Window SLA Discharge
;;; (`EpistemicLoop/FactorConeAndBudget.lean` Attack 18 & Theorem 22):
;;;   - Lower-bound SLA (`speedup`, `super-roofline`, `hierarchical-roofline`) lies in
;;;     its ambiguity band iff `target <= val < target * (1 + margin-ratio)` (default +8%).
;;;   - Window 2 is triggered whenever ANY active apex SLA lies in its ambiguity band;
;;;     clear-margin schedules pay ZERO second-window overhead.
(def (sla-margin-in-ambiguity-band? val target margin-ratio: (margin-ratio 0.08)) => :boolean
  (if (and (real? val) (real? target) (> (exact->inexact target) 0.0))
    (let ((v (exact->inexact val))
          (t (exact->inexact target))
          (m (max 0.0 (exact->inexact margin-ratio))))
      (and (>= v t) (< v (* t (+ 1.0 m)))))
    #f))

(def (multi-metric-ambiguity-band-triggered?
       jr1: (jr1 #f) max-jr: (max-jr #f)
       sp1: (sp1 #f) target-speedup: (target-speedup #f)
       sigma1: (sigma1 #f) target-super-roofline-mult: (target-super-rf #f)
       hier1: (hier1 #f) target-roofline-pct: (target-roofline-pct #f)
       sla-margin: (sla-margin 0.08)) => :boolean
  (or (and (real? jr1) (real? max-jr) (tail-jitter-in-ambiguity-band? jr1 max-jr))
      (sla-margin-in-ambiguity-band? sp1 target-speedup margin-ratio: sla-margin)
      (sla-margin-in-ambiguity-band? sigma1 target-super-rf margin-ratio: sla-margin)
      (sla-margin-in-ambiguity-band? hier1 target-roofline-pct margin-ratio: sla-margin)))

(def (multi-metric-two-window-admissible?
       jr1: (jr1 #f) jr2: (jr2 #f) max-jr: (max-jr #f)
       sp1: (sp1 #f) sp2: (sp2 #f) target-speedup: (target-speedup #f)
       sigma1: (sigma1 #f) sigma2: (sigma2 #f) target-super-roofline-mult: (target-super-rf #f)
       hier1: (hier1 #f) hier2: (hier2 #f) target-roofline-pct: (target-roofline-pct #f)
       sla-margin: (sla-margin 0.08)) => :boolean
  (let ((w-ok? (lambda (jr sp sg rf)
                 (and (or (not (real? max-jr)) (and (real? jr) (<= (exact->inexact jr) (exact->inexact max-jr))))
                      (or (not (real? target-speedup)) (and (real? sp) (>= (exact->inexact sp) (exact->inexact target-speedup))))
                      (or (not (real? target-super-rf)) (and (real? sg) (>= (exact->inexact sg) (exact->inexact target-super-rf))))
                      (or (not (real? target-roofline-pct)) (and (real? rf) (>= (exact->inexact rf) (exact->inexact target-roofline-pct))))))))
    (and (w-ok? jr1 sp1 sigma1 hier1)
         (or (not (multi-metric-ambiguity-band-triggered?
                   jr1: jr1 max-jr: max-jr
                   sp1: sp1 target-speedup: target-speedup
                   sigma1: sigma1 target-super-roofline-mult: target-super-rf
                   hier1: hier1 target-roofline-pct: target-roofline-pct
                   sla-margin: sla-margin))
             (w-ok? jr2 sp2 sigma2 hier2)))))

;;; Empirical On-Chip Cache-Capacity Calibration Diagnostic (`EpistemicGraphLoopAndCeilings.lean`
;;; Attack 10 & Theorem 14): flags understated `cache-capacity-bytes` when a DRAM-classified
;;; operator sustains `> 1.15x` peak DRAM bandwidth without breaking Roofline monotonicity!
(def (roofline-cache-capacity-inconsistent? roofline-tier achieved-gb-s peak-dram-bw-gb-s)
  (let ((ach (exact->inexact achieved-gb-s))
        (pk  (exact->inexact peak-dram-bw-gb-s)))
    (and (eq? roofline-tier 'dram-memory-bound)
         (> pk 0.0)
         (> ach (* 1.15 pk)))))
