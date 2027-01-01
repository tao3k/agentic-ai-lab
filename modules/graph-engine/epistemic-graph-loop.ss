;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Epistemic & Evidence-Driven Graph Loop Engine (`modules/graph-engine/epistemic-graph-loop.ss`).
;;; Built atop `obligation-graph.ss`, `ascent-reconciler.ss`, `cyclic-subgraph.ss`,
;;; `epistemic-metrics.ss`, `org-temporal-gql-context.ss`, and `org-context-session.ss`.
;;; Scientific Halting & Re-Opening Calculus:
;;;   1. `'obligation-discharged` | `'theoretical-ceiling-verified`
;;;   2. `'frontier-quiescent-fixed-point` | `'lyapunov-plateau-verified` (admissibility-guarded)
;;;   3. `'cycle-oscillation-detected` (strict non-trivial cycle + bounded stutter tolerance)
;;;   4. `'blocked-on-governance` | `'blocked-on-human` | `'safety-fuse-tripped`
;;;   5. `reopen-epistemic-graph-loop` (bitemporal causal-cone selective wake-up)
;;; Bounded deterministic-first dispatch yields immediately to synthesis oracle on non-improvement.
;;; Pure Typed Gerbil Scheme: ZERO SQLite, ZERO disk I/O, ZERO `eval`, ZERO C/FFI.

(import (only-in :clan/poo/object .def .o .ref .slot? object?)
        (only-in :std/list/list every find)
        (only-in :orgize/languages/org/modules/org-edit/func
                 make-org-section-spec)
        (only-in :tao3k/yuanxu/graph/types-core
                 yuanxu-graph yuanxu-graph-node yuanxu-graph-edge)
        (only-in :tao3k/agentic-ai-lab/modules/ai-agentic-context/funs-scope
                 agentic-ai-lab-ai-agentic-context-digest)
        (only-in :tao3k/agentic-ai-lab/modules/ai-agentic-context/org-contract/syntax
                 org-document-from-specs)
        (only-in :tao3k/agentic-ai-lab/modules/temporal-causality/func
                 agentic-ai-lab-structural-impact-analyze)
        "obligation-graph.ss"
        "ascent-reconciler.ss"
        "cyclic-subgraph.ss"
        "epistemic-metrics.ss"
        "epistemic-halt-calculus.ss"
        "org-temporal-gql-context.ss"
        "org-context-session.ss")

(export (import: "epistemic-metrics.ss")
        (import: "epistemic-halt-calculus.ss")
        EpistemicLoopPolicy.
        EpistemicHaltVerdict.
        EpistemicLoopState.
        EpistemicLoopReceipt.
        make-epistemic-loop-policy
        epistemic-loop-policy?
        make-epistemic-loop-state
        epistemic-loop-state?
        evaluate-epistemic-loop-halt
        run-epistemic-graph-loop!
        reopen-epistemic-graph-loop
        make-epistemic-goal-org-document
        make-multi-obligation-goal-org-document
        make-epistemic-context-turn-packet
        epistemic-loop-record-perturbation-impact
        epistemic-loop-reopen-on-contract-tightening
        epistemic-loop-reopen-on-circuit-breaker)

(def digest agentic-ai-lab-ai-agentic-context-digest)

(def (opt-ref obj key default)
  (using (key : :symbol)
    (if (and (object? obj) (.slot? obj key))
      (.ref obj key)
      default)))

(.def EpistemicLoopPolicy.
  kind: 'agentic-ai-lab.graph-engine.epistemic-loop-policy.v1
  authorizes-effect?: #f)

(.def EpistemicHaltVerdict.
  kind: 'agentic-ai-lab.graph-engine.epistemic-halt-verdict.v1
  authorizes-effect?: #f)

(.def EpistemicLoopState.
  kind: 'agentic-ai-lab.graph-engine.epistemic-loop-state.v1
  authorizes-effect?: #f)

(.def EpistemicLoopReceipt.
  kind: 'agentic-ai-lab.graph-engine.epistemic-loop-receipt.v1
  authorizes-effect?: #f)

(def (epistemic-loop-policy? x) => :boolean
  (if (and (object? x)
           (eq? (opt-ref x 'kind #f) 'agentic-ai-lab.graph-engine.epistemic-loop-policy.v1))
    #t #f))

(def (epistemic-loop-state? x) => :boolean
  (if (and (object? x)
           (eq? (opt-ref x 'kind #f) 'agentic-ai-lab.graph-engine.epistemic-loop-state.v1))
    #t #f))

(def (make-epistemic-loop-policy
      goal-obligation-ids: (goal-obligation-ids '())
      headroom-epsilon: (headroom-epsilon 0.02)
      gain-epsilon: (gain-epsilon 0.005)
      min-basin-steps: (min-basin-steps 0)
      plateau-window: (plateau-window 2)
      open-headroom-plateau-window: (open-headroom-plateau-window #f)
      safety-fuse-cap: (safety-fuse-cap 64)
      max-det-non-improving: (max-det-non-improving 1)
      max-det-consecutive: (max-det-consecutive 3)
      max-stutter-steps: (max-stutter-steps 2)
      ceiling-headroom-eps: (ceiling-headroom-eps #f)
      enable-ceiling-halt?: (enable-ceiling-halt? #t)
      infeasibility-mode: (infeasibility-mode 'after-basin)
      infeasibility-boost-factor: (infeasibility-boost-factor 1.08)
      telescoping-min-window-gain: (telescoping-min-window-gain #f)
      voi-gain-threshold: (voi-gain-threshold #f))
  (using ((goal-obligation-ids : :list)
          (min-basin-steps : :fixnum)
          (plateau-window : :fixnum)
          (safety-fuse-cap : :fixnum)
          (max-det-non-improving : :fixnum)
          (max-det-consecutive : :fixnum)
          (max-stutter-steps : :fixnum)
          (enable-ceiling-halt? : :boolean)
          (infeasibility-mode : :symbol))
    (.o (:: @ EpistemicLoopPolicy.)
        (goal-obligation-ids)
        (headroom-epsilon := (exact->inexact headroom-epsilon))
        (gain-epsilon := (exact->inexact gain-epsilon))
        (min-basin-steps := (max 0 min-basin-steps))
        (plateau-window := (max 1 plateau-window))
        (open-headroom-plateau-window
         := (max (max 1 plateau-window)
                 (if (fixnum? open-headroom-plateau-window)
                   open-headroom-plateau-window
                   (* 2 (max 1 plateau-window)))))
        (safety-fuse-cap := (max 1 safety-fuse-cap))
        (max-det-non-improving := (max 1 max-det-non-improving))
        (max-det-consecutive := (max 0 max-det-consecutive))
        (max-stutter-steps := (max 1 max-stutter-steps))
        (ceiling-headroom-eps := (if (real? ceiling-headroom-eps)
                                   (exact->inexact ceiling-headroom-eps)
                                   #f))
        (enable-ceiling-halt?)
        (infeasibility-mode)
        (infeasibility-boost-factor := (max 1.0 (exact->inexact infeasibility-boost-factor)))
        (telescoping-min-window-gain := (if (real? telescoping-min-window-gain)
                                          (exact->inexact telescoping-min-window-gain)
                                          #f))
        (voi-gain-threshold := (if (real? voi-gain-threshold)
                                 (exact->inexact voi-gain-threshold)
                                 #f)))))

(def (make-epistemic-loop-state
      obligation-graph
      payload: (payload #f)
      lyapunov-measure: (lyapunov-measure '(0.0 . 0))
      lyapunov-history: (lyapunov-history #f)
      max-remaining-headroom: (max-remaining-headroom 1.0)
      frontier-remaining-count: (frontier-remaining-count 1)
      max-frontier-voi: (max-frontier-voi 1.0)
      plateau-streak: (plateau-streak 0)
      det-non-improving-streak: (det-non-improving-streak 0)
      det-consecutive-steps: (det-consecutive-steps 0)
      stutter-streak: (stutter-streak 0)
      visited-digests: (visited-digests '())
      steps-executed: (steps-executed 0)
      epoch-steps-executed: (epoch-steps-executed #f)
      deterministic-steps: (deterministic-steps 0)
      oracle-steps: (oracle-steps 0)
      perturbation-epoch: (perturbation-epoch 0)
      reopen-count: (reopen-count 0)
      last-halt-verdict: (last-halt-verdict #f)
      metric-snapshot: (metric-snapshot #f)
      target-infeasibility: (target-infeasibility #f)
      causal-cone-infeasibility: (causal-cone-infeasibility #f)
      epistemic-boundary-cut?: (epistemic-boundary-cut? #f))
  (using ((obligation-graph :~ obligation-graph?)
          (frontier-remaining-count : :fixnum)
          (plateau-streak : :fixnum)
          (det-non-improving-streak : :fixnum)
          (det-consecutive-steps : :fixnum)
          (stutter-streak : :fixnum)
          (visited-digests : :list)
          (steps-executed : :fixnum)
          (deterministic-steps : :fixnum)
          (oracle-steps : :fixnum)
          (perturbation-epoch : :fixnum)
          (reopen-count : :fixnum))
    (let ((init-hist (cond
                      ((and (list? lyapunov-history) (pair? lyapunov-history)) lyapunov-history)
                      ((and (pair? lyapunov-measure) (real? (car lyapunov-measure))
                            (> (exact->inexact (car lyapunov-measure)) 0.0))
                       (list lyapunov-measure))
                      (else '()))))
      (.o (:: @ EpistemicLoopState.)
          (obligation-graph)
          (payload)
          (lyapunov-measure)
          (lyapunov-history := init-hist)
          (max-remaining-headroom := (exact->inexact max-remaining-headroom))
          (frontier-remaining-count)
          (max-frontier-voi := (exact->inexact max-frontier-voi))
          (plateau-streak) (det-non-improving-streak) (det-consecutive-steps) (stutter-streak)
          (visited-digests) (steps-executed)
          (epoch-steps-executed := (if (fixnum? epoch-steps-executed) epoch-steps-executed steps-executed))
          (deterministic-steps) (oracle-steps) (perturbation-epoch) (reopen-count)
          (last-halt-verdict) (metric-snapshot) (target-infeasibility) (causal-cone-infeasibility)
          (epistemic-boundary-cut? := (and epistemic-boundary-cut? #t))))))

(def (count-goals-discharged goal-ids discharged-obs)
  (let ((disch-ids (map (lambda (o) (.ref o 'obligation-id)) discharged-obs)))
    (let lp ((gs goal-ids) (k 0))
      (if (null? gs) k (lp (cdr gs) (if (member (car gs) disch-ids) (+ k 1) k))))))

(def (all-goals-discharged? goal-ids discharged-obs) => :boolean
  (and (pair? goal-ids)
       (= (count-goals-discharged goal-ids discharged-obs) (length goal-ids))))

(def (make-halt-verdict should-halt? decision reason ascent-frontier state-digest)
  (.o (:: @ EpistemicHaltVerdict.)
      (should-halt?) (decision) (reason) (ascent-frontier) (state-digest)))

(def (default-loop-state-digest state)
  (let* ((g (.ref state 'obligation-graph))
         (ev-ids (map (lambda (e) (.ref e 'evidence-id))
                      (obligation-graph-live-evidence g))))
    (digest (list 'epistemic-loop-state.v1
                  (.ref state 'perturbation-epoch)
                  (.ref g 'cut)
                  ev-ids
                  (.ref state 'lyapunov-measure)
                  (.ref state 'frontier-remaining-count)))))

;;; Evaluate the 5-State Scientific Halting Calculus via REAL `gerbil-ascent`
;;; fixed-point reconciliation (`ascent-reconcile-frontier`).
(def (evaluate-epistemic-loop-halt
      state
      policy
      state-digest-fn: (state-digest-fn default-loop-state-digest)
      cedar-grant-live?: (cedar-grant-live? #t))
  (using ((state :~ epistemic-loop-state?)
          (policy :~ epistemic-loop-policy?)
          (state-digest-fn : :procedure)
          (cedar-grant-live? : :boolean))
    (let* ((graph    (.ref state 'obligation-graph))
           (frontier (ascent-reconcile-frontier graph))
           (sd       (state-digest-fn state))
           (visited  (.ref state 'visited-digests))
           (gov-ok?  (and cedar-grant-live? (.ref frontier 'governance-healthy?)))
           (goals    (.ref policy 'goal-obligation-ids))
           (disch    (.ref frontier 'discharged-obligations))
           (blocked  (.ref frontier 'blocked-on-human-obligations))
           (det-ts   (.ref frontier 'ready-deterministic-tasks))
           (holes    (let ((rh (.ref frontier 'ready-synthesis-holes)))
                       (if (pair? rh) rh (opt-ref graph 'synthesis-holes '()))))
           (f-rem    (.ref state 'frontier-remaining-count))
           (h-rem    (.ref state 'max-remaining-headroom))
           (h-eps    (.ref policy 'headroom-epsilon))
           (min-b    (opt-ref policy 'min-basin-steps 0))
           (p-streak (.ref state 'plateau-streak))
           (p-win    (.ref policy 'plateau-window))
           (open-pw  (opt-ref policy 'open-headroom-plateau-window (* 2 p-win)))
           (det-fail (opt-ref state 'det-non-improving-streak 0))
           (max-df   (opt-ref policy 'max-det-non-improving 1))
           (s-streak (opt-ref state 'stutter-streak 0))
           (max-st   (opt-ref policy 'max-stutter-steps 2))
           (steps    (.ref state 'steps-executed))
           (ep-steps (opt-ref state 'epoch-steps-executed steps))
           (fuse     (.ref policy 'safety-fuse-cap))
           (msnap    (opt-ref state 'metric-snapshot #f))
           (ceil-on? (opt-ref policy 'enable-ceiling-halt? #t))
           (ceil-eps (opt-ref policy 'ceiling-headroom-eps #f))
           (ceil-as  (and ceil-on? (epistemic-metric-snapshot? msnap)
                          (assess-epistemic-ceilings
                           msnap
                           headroom-eps-override: ceil-eps)))
           ;; Ceiling-Toggle-Independent Admissibility Guard (Theorem 24):
           ;; Disabling ceiling-saturation halting (`enable-ceiling-halt?: #f`) MUST NOT
           ;; bypass physical/RD/tail/resource admissibility on plateau/infeasibility/VOI!
           (all-adm? (cond
                      (ceil-as (.ref ceil-as 'all-admissible?))
                      ((epistemic-metric-snapshot? msnap)
                       (opt-ref msnap 'all-bounds-admissible? #t))
                      (else #t)))
           (eff-h    (if ceil-as
                       (max h-rem (.ref ceil-as 'max-remaining-headroom))
                       h-rem))
           (g-eps    (opt-ref policy 'gain-epsilon 0.005))
           (l-hist   (opt-ref state 'lyapunov-history '()))
           (tele-ov  (opt-ref policy 'telescoping-min-window-gain #f))
           (tele-t?  (telescoping-lyapunov-plateau? l-hist p-win g-eps min-window-gain-override: tele-ov))
           (tele-o?  (telescoping-lyapunov-plateau? l-hist open-pw g-eps min-window-gain-override: tele-ov))
           (inf-cert (opt-ref state 'target-infeasibility #f))
           (inf?     (and (target-infeasibility-certificate? inf-cert) (eq? (.ref inf-cert 'infeasible?) #t)))
           (cone-c   (opt-ref state 'causal-cone-infeasibility #f))
           (cone?    (and (target-infeasibility-certificate? cone-c) (eq? (.ref cone-c 'infeasible?) #t)))
           (inf-mode (opt-ref policy 'infeasibility-mode 'after-basin))
           (voi-dom? (voi-frontier-dominated? (opt-ref state 'max-frontier-voi 1.0) (opt-ref policy 'voi-gain-threshold #f))))
      (let-values (((halt? dec rsn)
                    (decide-epistemic-halt-lattice
                     gov-ok?: gov-ok? goals-discharged?: (all-goals-discharged? goals disch)
                     strict-cycle?: (and (pair? visited) (and (member sd (cdr visited)) #t))
                     stutter-halted?: (and (pair? visited) (equal? sd (car visited)) (>= s-streak max-st))
                     ep-steps: ep-steps min-basin-steps: min-b safety-fuse-cap: fuse
                     all-admissible?: all-adm?
                     ceiling-saturated?: (and ceil-as (eq? (.ref ceil-as 'recommended-action) 'halt-theoretical-ceiling))
                     eff-headroom: eff-h headroom-epsilon: h-eps
                     plateau-streak: p-streak plateau-window: p-win open-plateau-window: open-pw
                     telescoping-tight-stalled?: tele-t? telescoping-open-stalled?: tele-o?
                     target-infeasible?: inf? causal-cone-infeasible?: cone? infeasibility-mode: inf-mode
                     det-ready?: (pair? det-ts) det-fail-streak: det-fail max-det-non-improving: max-df
                     det-consecutive: (opt-ref state 'det-consecutive-steps 0)
                     max-det-consecutive: (opt-ref policy 'max-det-consecutive 3)
                     has-holes?: (pair? holes) voi-dominated?: voi-dom?
                     frontier-quiescent?: (or (.ref frontier 'quiescent?) (<= f-rem 0))
                     has-blocked-on-human?: (pair? blocked))))
        (make-halt-verdict halt? dec rsn frontier sd)))))

(def (default-evolution-scc-nodes)
  (list
   (make-graph-node-spec "epistemic-init" depends-on: '())
   (make-graph-node-spec "epistemic-reconcile" depends-on: '("epistemic-init" "epistemic-step"))
   (make-graph-node-spec "epistemic-step" depends-on: '("epistemic-reconcile"))
   (make-graph-node-spec "epistemic-seal" depends-on: '("epistemic-step"))))

;;; Execute an Epistemic Graph Loop over a Tarjan SCC Condensation DAG!
;;;   - `det-step-fn`:   (lambda (state frontier) -> next-state)  [0 LLM calls]
;;;   - `synth-step-fn`: (lambda (state frontier) -> next-state)  [LLM oracle over InferenceContext]
;;;   - `post-seal-fn`:  optional acyclic post-SCC finalizer (lambda (state receipt-info) -> payload)
(def (run-epistemic-graph-loop!
      initial-state
      policy
      det-step-fn: (det-step-fn (lambda (st _f) st))
      synth-step-fn: (synth-step-fn (lambda (st _f) st))
      state-digest-fn: (state-digest-fn default-loop-state-digest)
      post-seal-fn: (post-seal-fn #f)
      scc-nodes: (scc-nodes (default-evolution-scc-nodes))
      cedar-grant-live?: (cedar-grant-live? #t))
  (using ((initial-state :~ epistemic-loop-state?)
          (policy :~ epistemic-loop-policy?)
          (det-step-fn : :procedure)
          (synth-step-fn : :procedure)
          (state-digest-fn : :procedure)
          (scc-nodes : :list)
          (cedar-grant-live? : :boolean))
    (let* ((sccs (condense-graph-sccs scc-nodes))
           (has-cyclic? (and (find (lambda (s) (.ref s 'cyclic?)) sccs) #t)))
      (let lp ((cur initial-state) (trace-rev '()))
        (let* ((ver      (evaluate-epistemic-loop-halt
                          cur policy
                          state-digest-fn: state-digest-fn
                          cedar-grant-live?: cedar-grant-live?))
               (dec      (.ref ver 'decision))
               (rsn      (.ref ver 'reason))
               (frontier (.ref ver 'ascent-frontier))
               (sd       (.ref ver 'state-digest))
               (entry    (list (cons 'step (.ref cur 'steps-executed))
                               (cons 'decision dec)
                               (cons 'reason rsn)
                               (cons 'lyapunov (.ref cur 'lyapunov-measure))
                               (cons 'headroom (.ref cur 'max-remaining-headroom))
                               (cons 'frontier-remaining (.ref cur 'frontier-remaining-count))
                               (cons 'plateau-streak (.ref cur 'plateau-streak))
                               (cons 'ascent-mode (.ref frontier 'frontier-mode)))))
          (if (.ref ver 'should-halt?)
            (let* ((conv? (and (member dec '(obligation-discharged
                                             theoretical-ceiling-verified
                                             target-infeasible-verified
                                             frontier-quiescent-fixed-point
                                             lyapunov-plateau-verified
                                             voi-frontier-dominated))
                               #t))
                   (fin-st (make-epistemic-loop-state
                            (.ref cur 'obligation-graph)
                            payload: (if (and conv? (procedure? post-seal-fn))
                                       (post-seal-fn cur dec)
                                       (.ref cur 'payload))
                            lyapunov-measure: (.ref cur 'lyapunov-measure)
                            lyapunov-history: (opt-ref cur 'lyapunov-history '())
                            max-remaining-headroom: (.ref cur 'max-remaining-headroom)
                            frontier-remaining-count: (.ref cur 'frontier-remaining-count)
                            max-frontier-voi: (opt-ref cur 'max-frontier-voi 1.0)
                            plateau-streak: (.ref cur 'plateau-streak)
                            det-non-improving-streak: (opt-ref cur 'det-non-improving-streak 0)
                            det-consecutive-steps: (opt-ref cur 'det-consecutive-steps 0)
                            stutter-streak: (opt-ref cur 'stutter-streak 0)
                            visited-digests: (.ref cur 'visited-digests)
                            steps-executed: (.ref cur 'steps-executed)
                            epoch-steps-executed: (opt-ref cur 'epoch-steps-executed (.ref cur 'steps-executed))
                            deterministic-steps: (.ref cur 'deterministic-steps)
                            oracle-steps: (.ref cur 'oracle-steps)
                            perturbation-epoch: (.ref cur 'perturbation-epoch)
                            reopen-count: (.ref cur 'reopen-count)
                            last-halt-verdict: ver
                            metric-snapshot: (opt-ref cur 'metric-snapshot #f)
                            target-infeasibility: (opt-ref cur 'target-infeasibility #f)
                            causal-cone-infeasibility: (opt-ref cur 'causal-cone-infeasibility #f))))
              (.o (:: @ EpistemicLoopReceipt.)
                  (converged? := conv?)
                  (halt-decision := dec)
                  (halt-reason := rsn)
                  (total-steps := (.ref cur 'steps-executed))
                  (deterministic-steps := (.ref cur 'deterministic-steps))
                  (oracle-steps := (.ref cur 'oracle-steps))
                  (condensation-sccs := sccs)
                  (cyclic-scc-governed? := has-cyclic?)
                  (final-state := fin-st)
                  (final-verdict := ver)
                  (reopen-count := (.ref cur 'reopen-count))
                  (trace := (reverse (cons entry trace-rev)))))
            (let* ((is-det?  (eq? dec 'continue-deterministic))
                   (raw-nxt  (if is-det?
                               (det-step-fn cur frontier)
                               (synth-step-fn cur frontier)))
                   (gain     (lyapunov-relative-gain
                              (.ref cur 'lyapunov-measure)
                              (.ref raw-nxt 'lyapunov-measure)))
                   (g-eps    (opt-ref policy 'gain-epsilon 0.005))
                   (prev-ms  (opt-ref cur 'metric-snapshot #f))
                   (next-ms  (opt-ref raw-nxt 'metric-snapshot #f))
                   (feas-rec? (and (epistemic-metric-snapshot? prev-ms)
                                   (epistemic-metric-snapshot? next-ms)
                                   (not (opt-ref prev-ms 'all-bounds-admissible? #t))
                                   (opt-ref next-ms 'all-bounds-admissible? #t)))
                   (impr?    (or feas-rec?
                                 (and (lyapunov-strictly-improved?
                                       (.ref cur 'lyapunov-measure)
                                       (.ref raw-nxt 'lyapunov-measure))
                                      (>= gain g-eps))))
                   (prev-v   (.ref cur 'visited-digests))
                   (stutter? (and (pair? prev-v) (equal? sd (car prev-v))))
                   (nxt-lyap (.ref raw-nxt 'lyapunov-measure))
                   (hist-cap (+ 2 (max (opt-ref policy 'open-headroom-plateau-window 4)
                                       (.ref policy 'plateau-window))))
                   (bcut?    (and is-det? (opt-ref raw-nxt 'epistemic-boundary-cut? #f)))
                   ;; Informative boundary cuts shrink the feasible constraint lattice
                   ;; without stalling Lyapunov convergence (Theorem 21); hold plateau
                   ;; history & streak unchanged while strictly advancing det-consecutive
                   ;; and epoch-steps for bounded anti-starvation and termination.
                   (nxt-hist (if (and bcut? (not impr?))
                               (opt-ref cur 'lyapunov-history '())
                               (update-monotone-lyapunov-history
                                (opt-ref cur 'lyapunov-history '())
                                nxt-lyap
                                max-len: hist-cap
                                feasibility-recovery?: feas-rec?)))
                   (nxt-st   (make-epistemic-loop-state
                              (.ref raw-nxt 'obligation-graph)
                              payload: (.ref raw-nxt 'payload)
                              lyapunov-measure: nxt-lyap
                              lyapunov-history: nxt-hist
                              max-remaining-headroom: (.ref raw-nxt 'max-remaining-headroom)
                              frontier-remaining-count: (.ref raw-nxt 'frontier-remaining-count)
                              max-frontier-voi: (opt-ref raw-nxt 'max-frontier-voi 1.0)
                              plateau-streak: (cond (impr? 0)
                                                    (bcut? (.ref cur 'plateau-streak))
                                                    (else (+ (.ref cur 'plateau-streak) 1)))
                              det-non-improving-streak: (if (or impr? (not is-det?) bcut?) 0 (+ (opt-ref cur 'det-non-improving-streak 0) 1))
                              det-consecutive-steps: (if is-det? (+ (opt-ref cur 'det-consecutive-steps 0) 1) 0)
                              stutter-streak: (if (and stutter? (not bcut?)) (+ (opt-ref cur 'stutter-streak 0) 1) 0)
                              visited-digests: (if stutter? prev-v (cons sd prev-v))
                              steps-executed: (+ (.ref cur 'steps-executed) 1)
                              epoch-steps-executed: (+ (opt-ref cur 'epoch-steps-executed (.ref cur 'steps-executed)) 1)
                              deterministic-steps: (+ (.ref cur 'deterministic-steps) (if is-det? 1 0))
                              oracle-steps: (+ (.ref cur 'oracle-steps) (if is-det? 0 1))
                              perturbation-epoch: (.ref raw-nxt 'perturbation-epoch)
                              reopen-count: (.ref raw-nxt 'reopen-count)
                              last-halt-verdict: ver
                              metric-snapshot: (opt-ref raw-nxt 'metric-snapshot #f)
                              target-infeasibility: (or (opt-ref raw-nxt 'target-infeasibility #f) (opt-ref cur 'target-infeasibility #f))
                              causal-cone-infeasibility: (opt-ref raw-nxt 'causal-cone-infeasibility #f))))
              (lp nxt-st (cons entry trace-rev)))))))))

;;; Selective Non-Monotonic Wake-Up on Bitemporal Causal-Cone Perturbation:
;;; Uses `assess-org-bitemporal-cone` (`org-temporal-gql-context.ss`) +
;;; `obligation-graph-apply-event` (`obligation-graph.ss`) to decide whether an
;;; external mutation (e.g. hardware SRAM constraint tightening or runtime
;;; circuit-breaker anomaly) dirties the causal cone and MUST reopen the SCC!
;;; Returns `(values reopened? next-state cone-assessment)`.
(def (reopen-epistemic-graph-loop
      prev-state
      cone-id
      dependency-subjects
      sealed-valid-time
      sealed-knowledge-time
      query-valid-time
      query-knowledge-time
      mutations
      retracted-evidence-ids: (retracted-evidence-ids '())
      new-payload: (new-payload #f)
      new-graph: (new-graph #f)
      new-headroom: (new-headroom 1.0)
      new-frontier-count: (new-frontier-count 1)
      new-lyapunov: (new-lyapunov #f)
      new-metric-snapshot: (new-metric-snapshot #f))
  (using ((prev-state :~ epistemic-loop-state?)
          (dependency-subjects : :list)
          (mutations : :list)
          (retracted-evidence-ids : :list)
          (new-frontier-count : :fixnum))
    (let* ((cone   (assess-org-bitemporal-cone
                    cone-id dependency-subjects
                    sealed-valid-time sealed-knowledge-time
                    query-valid-time query-knowledge-time
                    mutations))
           (dirty? (or (eq? (opt-ref cone 'cone-dirty? #f) #t)
                       (pair? retracted-evidence-ids))))
      (if (not dirty?)
        (values #f prev-state cone)
        (let* ((base-g  (or new-graph (.ref prev-state 'obligation-graph)))
               (next-g  (let lp ((ids retracted-evidence-ids) (g base-g))
                          (if (null? ids)
                            g
                            (lp (cdr ids)
                                (obligation-graph-apply-event
                                 g
                                 (.o (event-kind := 'premise-retracted)
                                     (premise-id := (car ids))))))))
               (next-ep (+ (.ref prev-state 'perturbation-epoch) 1))
               (reopened
                (make-epistemic-loop-state
                 next-g
                 payload: (if new-payload new-payload (.ref prev-state 'payload))
                 lyapunov-measure: (or new-lyapunov (.ref prev-state 'lyapunov-measure))
                 lyapunov-history: '()
                 max-remaining-headroom: new-headroom
                 frontier-remaining-count: new-frontier-count
                 plateau-streak: 0
                 det-non-improving-streak: 0
                 stutter-streak: 0
                 visited-digests: '()
                 steps-executed: (.ref prev-state 'steps-executed)
                 epoch-steps-executed: 0
                 deterministic-steps: (.ref prev-state 'deterministic-steps)
                 oracle-steps: (.ref prev-state 'oracle-steps)
                 perturbation-epoch: next-ep
                 reopen-count: (+ (.ref prev-state 'reopen-count) 1)
                 last-halt-verdict: #f
                 metric-snapshot: (or new-metric-snapshot (opt-ref prev-state 'metric-snapshot #f))
                 target-infeasibility: #f)))
          (values #t reopened cone))))))

;;; ---------------------------------------------------------------------------
;;; Library-Grade Context System & Temporal Causality Integration:
;;;   1. `make-epistemic-context-turn-packet`: projects any Org-mode context +
;;;      live `EvidenceFact`s + bitemporal mutations directly through
;;;      `OrgContextSession.` (`org-context-session.ss`) into a Two-Zone
;;;      KV-Prefix-Stable Turn Packet (`zone1-prefix-digest`, `zone2-frontier-text`,
;;;      `bitemporal-cone-digest`, `cone-dirty?`, `causal-trajectory`).
;;;   2. `epistemic-loop-record-perturbation-impact`: combines `temporal-causality`'s
;;;      `agentic-ai-lab-structural-impact-analyze` (exact transitive blast-radius
;;;      witnesses over a Yuanxu dependency graph) with `reopen-epistemic-graph-loop`
;;;      (bitemporal causal-cone dirtiness + selective evidence retraction).
;;; ---------------------------------------------------------------------------

;; Pure Orgize AST construction via `org-document-from-specs` + `make-org-section-spec`
;; (ZERO hand-concatenated Org headings or `:PROPERTIES:` drawers!).
(def (make-epistemic-goal-org-document
      doc-id
      title
      obligation-id
      required-evidence-id
      body-text
      project-id: (project-id "agentic-ai-lab")
      contract-id: (contract-id "context.governance.rules.v1")
      contract-revision: (contract-revision 1)
      min-trust-role: (min-trust-role 'observed-fact)
      disclosure-floor: (disclosure-floor 2))
  (using ((doc-id : :string)
          (title : :string)
          (obligation-id : :string)
          (required-evidence-id : :string)
          (body-text : :string)
          (project-id : :string)
          (contract-id : :string)
          (contract-revision : :fixnum)
          (min-trust-role : :symbol)
          (disclosure-floor : :fixnum))
    (org-document-from-specs
     title
     (list
      (make-org-section-spec
       1 title
       todo: "TODO"
       properties: (list (cons "ID" obligation-id)
                         (cons "OBLIGATION_KIND" "gate")
                         (cons "REQUIRED_EVIDENCE" required-evidence-id)
                         (cons "MIN_TRUST_ROLE" (symbol->string min-trust-role))
                         (cons "DISCLOSURE_FLOOR" (number->string disclosure-floor)))
       body: body-text))
     root-properties: (list (cons "ID" doc-id)
                            (cons "CONTRACT_ID" contract-id)
                            (cons "CONTRACT_REVISION" (number->string contract-revision))
                            (cons "PROJECT_ID" project-id)))))

;; Pure Orgize AST construction for a multi-obligation dependency DAG document!
;; Each entry in `obligation-specs` is `(list ob-id title req-ev-id depends-on-ids body-text)`.
(def (make-multi-obligation-goal-org-document
      doc-id
      title
      obligation-specs
      project-id: (project-id "agentic-ai-lab")
      contract-id: (contract-id "context.governance.rules.v1")
      contract-revision: (contract-revision 1)
      min-trust-role: (min-trust-role 'observed-fact)
      disclosure-floor: (disclosure-floor 2))
  (using ((doc-id : :string)
          (title : :string)
          (obligation-specs : :list)
          (project-id : :string)
          (contract-id : :string)
          (contract-revision : :fixnum)
          (min-trust-role : :symbol)
          (disclosure-floor : :fixnum))
    (let ((sections
           (map (lambda (os)
                  (let* ((oid   (car os))
                         (otit  (cadr os))
                         (rev   (caddr os))
                         (deps  (cadddr os))
                         (btxt  (car (cddddr os)))
                         (dep-s (let lp ((xs deps) (acc ""))
                                  (cond ((null? xs) acc)
                                        ((string=? acc "") (lp (cdr xs) (car xs)))
                                        (else (lp (cdr xs) (string-append acc ", " (car xs)))))))
                         (props (append
                                 (list (cons "ID" oid)
                                       (cons "OBLIGATION_KIND" "gate")
                                       (cons "REQUIRED_EVIDENCE" rev)
                                       (cons "MIN_TRUST_ROLE" (symbol->string min-trust-role))
                                       (cons "DISCLOSURE_FLOOR" (number->string disclosure-floor)))
                                 (if (> (string-length dep-s) 0)
                                   (list (cons "DEPENDS_ON" dep-s))
                                   '()))))
                    (make-org-section-spec
                     1 otit todo: "TODO" properties: props body: btxt)))
                obligation-specs)))
      (org-document-from-specs
       title sections
       root-properties: (list (cons "ID" doc-id)
                              (cons "CONTRACT_ID" contract-id)
                              (cons "CONTRACT_REVISION" (number->string contract-revision))
                              (cons "PROJECT_ID" project-id))))))

(def (make-epistemic-context-turn-packet
      entry-path
      entry-org-text
      evidence: (evidence '())
      bitemporal-mutations: (bitemporal-mutations '())
      cut: (cut 1)
      generation: (generation 1)
      query-valid-time: (query-valid-time #f)
      query-knowledge-time: (query-knowledge-time #f))
  (using ((entry-path : :string)
          (entry-org-text : :string)
          (evidence : :list)
          (bitemporal-mutations : :list)
          (cut : :fixnum)
          (generation : :fixnum))
    (let* ((sess (open-org-context-session
                  entry-path
                  entry-org-text: entry-org-text
                  evidence: evidence
                  bitemporal-mutations: bitemporal-mutations
                  cut: cut
                  generation: generation
                  query-valid-time: query-valid-time
                  query-knowledge-time: query-knowledge-time))
           (pkt  (org-context-session->turn-packet sess)))
      (values sess pkt))))

(def (epistemic-loop-record-perturbation-impact
      prev-state
      cone-id
      dependency-node-ids
      dependency-edges
      changed-node-ids
      sealed-valid-time
      sealed-knowledge-time
      query-valid-time
      query-knowledge-time
      mutations
      retracted-evidence-ids: (retracted-evidence-ids '())
      new-payload: (new-payload #f)
      new-graph: (new-graph #f)
      new-headroom: (new-headroom 1.0)
      new-frontier-count: (new-frontier-count 1)
      new-lyapunov: (new-lyapunov #f)
      new-metric-snapshot: (new-metric-snapshot #f))
  (using ((prev-state :~ epistemic-loop-state?)
          (cone-id : :string)
          (dependency-node-ids : :list)
          (dependency-edges : :list)
          (changed-node-ids : :list)
          (mutations : :list)
          (retracted-evidence-ids : :list)
          (new-frontier-count : :fixnum))
    (let* ((nodes  (map (lambda (nid) (yuanxu-graph-node nid 'epistemic-subject))
                        dependency-node-ids))
           (edges  (map (lambda (e)
                          (yuanxu-graph-edge (car e) (cadr e) (caddr e)))
                        dependency-edges))
           (yg     (yuanxu-graph cone-id nodes edges))
           (impact (agentic-ai-lab-structural-impact-analyze
                    yg changed-node-ids '(depends-on constrains invalidates) 'dependents #t))
           (affected-ids (.ref impact 'affected-node-ids))
           (all-retract
            (let lp ((xs affected-ids) (acc retracted-evidence-ids))
              (if (null? xs)
                acc
                (let ((id (car xs)))
                  (lp (cdr xs)
                      (if (and (string? id)
                               (string-prefix? "ev-" id)
                               (not (member id acc)))
                        (cons id acc)
                        acc)))))))
      (let-values (((reop? next-st cone)
                    (reopen-epistemic-graph-loop
                     prev-state cone-id dependency-node-ids
                     sealed-valid-time sealed-knowledge-time
                     query-valid-time query-knowledge-time
                     mutations
                     retracted-evidence-ids: all-retract
                     new-payload: new-payload
                     new-graph: new-graph
                     new-headroom: new-headroom
                     new-frontier-count: new-frontier-count
                     new-lyapunov: new-lyapunov
                     new-metric-snapshot: new-metric-snapshot)))
        (values reop? next-st impact cone)))))

;;; Domain-agnostic Bitemporal Contract-Tightening Re-Opening (`Lean` Thm 7):
;;; Builds the canonical contract-tightening causal cone and selectively reopens
;;; the Epistemic Graph Loop while carrying the tightened N-bound metric snapshot.
(def (epistemic-loop-reopen-on-contract-tightening
      prev-state
      cone-id
      contract-subject
      sealed-valid-time
      query-valid-time
      dependency-subjects: (dependency-subjects '("rate-distortion-contract" "tail-stability-contract"))
      retracted-evidence-ids: (retracted-evidence-ids '("ev-goal-certified"))
      new-payload: (new-payload #f)
      new-graph: (new-graph #f)
      new-headroom: (new-headroom 1.0)
      new-frontier-count: (new-frontier-count 1)
      new-lyapunov: (new-lyapunov #f)
      new-metric-snapshot: (new-metric-snapshot #f))
  (let* ((base-subs (if (member contract-subject dependency-subjects)
                      dependency-subjects
                      (cons contract-subject dependency-subjects)))
         (all-subs  (if (member "ev-goal-certified" base-subs)
                      base-subs
                      (append base-subs '("ev-goal-certified"))))
         (edges     (map (lambda (s) (list "ev-goal-certified" s 'depends-on)) base-subs))
         (mut       (make-org-bitemporal-mutation
                     (string-append "mut:" contract-subject ":" (number->string query-valid-time))
                     contract-subject query-valid-time query-valid-time)))
    (epistemic-loop-record-perturbation-impact
     prev-state cone-id all-subs edges (list contract-subject)
     sealed-valid-time sealed-valid-time query-valid-time query-valid-time
     (list mut)
     retracted-evidence-ids: retracted-evidence-ids
     new-payload: new-payload
     new-graph: new-graph
     new-headroom: new-headroom
     new-frontier-count: new-frontier-count
     new-lyapunov: new-lyapunov
     new-metric-snapshot: new-metric-snapshot)))

;;; Domain-agnostic Runtime Circuit-Breaker Self-Healing Re-Opening (`Lean` Thm 8):
;;; Emits the canonical `("runtime-circuit-breaker" -> "active-champion" -> "ev-goal-certified")`
;;; bitemporal perturbation cone and carries the refreshed N-bound metric snapshot.
(def (epistemic-loop-reopen-on-circuit-breaker
      prev-state
      cone-id
      sealed-valid-time
      query-valid-time
      retracted-evidence-ids: (retracted-evidence-ids '("ev-goal-certified"))
      new-payload: (new-payload #f)
      new-graph: (new-graph #f)
      new-headroom: (new-headroom 1.0)
      new-frontier-count: (new-frontier-count 1)
      new-lyapunov: (new-lyapunov #f)
      new-metric-snapshot: (new-metric-snapshot #f))
  (let ((mut (make-org-bitemporal-mutation
              (string-append "mut:circuit-breaker:" (number->string query-valid-time))
              "runtime-circuit-breaker" query-valid-time query-valid-time)))
    (epistemic-loop-record-perturbation-impact
     prev-state cone-id
     '("runtime-circuit-breaker" "active-champion" "ev-goal-certified")
     '(("active-champion" "runtime-circuit-breaker" depends-on)
       ("ev-goal-certified" "active-champion" depends-on))
     '("runtime-circuit-breaker")
     sealed-valid-time sealed-valid-time query-valid-time query-valid-time
     (list mut)
     retracted-evidence-ids: retracted-evidence-ids
     new-payload: new-payload
     new-graph: new-graph
     new-headroom: new-headroom
     new-frontier-count: new-frontier-count
     new-lyapunov: new-lyapunov
     new-metric-snapshot: new-metric-snapshot)))
