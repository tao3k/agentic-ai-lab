;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Structured Multi-Turn Epistemic & KV Buffer Telemetry Observer
;;; (`modules/graph-engine/epistemic-turn-observer.ss`).
;;;
;;; Pure functional POO observation & aggregation layer for observing full
;;; multi-turn trajectories across `GraphEngine` loops and production LLM
;;; runtimes: prompt/cached/completion tokens, physical KV hit ratio, C4
;;; block-level KV reuse & surgical evictions, GQL relational query latency,
;;; DReD retractions, Lyapunov progression, calibrated VOI, and halting state.

(import (only-in :clan/poo/object .def .o .ref .slot? object?)
        (only-in :std/string/misc string-join))

(export EpistemicTurnObservation.
        EpistemicTurnTrajectorySummary.
        make-epistemic-turn-observation
        epistemic-turn-observation?
        epistemic-effective-turn-cost
        epistemic-kv-aware-continue?
        epistemic-summarize-turn-trajectory
        format-epistemic-turn-trajectory-table)

(.def EpistemicTurnObservation.
  (kind := 'agentic-ai-lab.graph-engine.epistemic-turn-observation.v1)
  (authorizes-effect? := #f))

(.def EpistemicTurnTrajectorySummary.
  (kind := 'agentic-ai-lab.graph-engine.epistemic-turn-trajectory-summary.v1)
  (authorizes-effect? := #f))

(def (opt-ref obj key default)
  (if (and (object? obj) (.slot? obj key))
    (.ref obj key)
    default))

(def (epistemic-turn-observation? x) => :boolean
  (if (and (object? x)
           (eq? (opt-ref x 'kind #f) 'agentic-ai-lab.graph-engine.epistemic-turn-observation.v1))
    #t #f))

(def (fmt2 x)
  (let ((v (exact->inexact x)))
    (if (not (finite? v))
      "NaN"
      (let* ((s (inexact->exact (round (* v 100.0))))
             (a (abs s))
             (w (quotient a 100))
             (f (remainder a 100)))
        (string-append (if (< s 0) "-" "")
                       (number->string w) "."
                       (if (< f 10) "0" "")
                       (number->string f))))))

;;; Physical KV-Aware Marginal Turn Cost (Theorem 31):
;;; Clamps `cached-tokens` to `[0, prompt-tokens]` so negative-cost underflow is
;;; impossible (`cost >= base-cost > 0`), and strictly reduces marginal prefill
;;; cost as physical KV reuse rises.
(def (epistemic-effective-turn-cost
      prompt-tokens
      cached-tokens
      completion-tokens
      base-cost: (base-cost 1.0)
      prefill-unit-cost: (prefill-unit-cost 0.001)
      decode-unit-cost: (decode-unit-cost 0.004))
  (let* ((pt       (max 0 prompt-tokens))
         (ct       (min pt (max 0 cached-tokens)))
         (uncached (- pt ct))
         (gt       (max 0 completion-tokens))
         (b        (max 1e-6 (exact->inexact base-cost)))
         (wp       (max 0.0 (exact->inexact prefill-unit-cost)))
         (wg       (max 0.0 (exact->inexact decode-unit-cost))))
    (+ b (* wp (exact->inexact uncached)) (* wg (exact->inexact gt)))))

;;; KV-aware marginal VOI continuation predicate: continue only when calibrated
;;; Value-of-Information strictly exceeds the clamped KV-adjusted marginal turn cost.
(def (epistemic-kv-aware-continue?
      calibrated-voi
      prompt-tokens
      cached-tokens
      completion-tokens
      base-cost: (base-cost 1.0)
      prefill-unit-cost: (prefill-unit-cost 0.001)
      decode-unit-cost: (decode-unit-cost 0.004))
  (> (exact->inexact calibrated-voi)
     (epistemic-effective-turn-cost
       prompt-tokens cached-tokens completion-tokens
       base-cost: base-cost
       prefill-unit-cost: prefill-unit-cost
       decode-unit-cost: decode-unit-cost)))

(def (make-epistemic-turn-observation
      turn-index
      step-kind: (step-kind 'oracle)
      epoch: (epoch 0)
      prompt-chars: (prompt-chars 0)
      message-count: (message-count 0)
      prompt-tokens: (prompt-tokens 0)
      cached-tokens: (cached-tokens 0)
      completion-tokens: (completion-tokens 0)
      c4-total-blocks: (c4-total-blocks 0)
      c4-hit-blocks: (c4-hit-blocks 0)
      c4-evicted-blocks: (c4-evicted-blocks 0)
      c4-hit-ratio: (c4-hit-ratio 0.0)
      gql-query-us: (gql-query-us 0)
      gql-matched-count: (gql-matched-count 0)
      dred-retracted-count: (dred-retracted-count 0)
      lyapunov-us: (lyapunov-us 0.0)
      frontier-remaining: (frontier-remaining 0)
      calibrated-voi: (calibrated-voi 0.0)
      wall-ms: (wall-ms 0.0)
      promoted?: (promoted? #f)
      halt-decision: (halt-decision 'continue))
  (let* ((pt   (max 0 prompt-tokens))
         (ct   (min pt (max 0 cached-tokens)))
         (ut   (- pt ct))
         (gt   (max 0 completion-tokens))
         (kvr  (if (> pt 0) (/ (exact->inexact ct) (exact->inexact pt)) 0.0))
         (effc (epistemic-effective-turn-cost pt ct gt)))
    (.o (:: @ EpistemicTurnObservation.)
        (turn-index := (max 0 turn-index))
        (step-kind)
        (epoch := (max 0 epoch))
        (prompt-chars := (max 0 prompt-chars))
        (message-count := (max 0 message-count))
        (prompt-tokens := pt)
        (cached-tokens := ct)
        (uncached-prompt-tokens := ut)
        (completion-tokens := gt)
        (kv-hit-ratio := kvr)
        (effective-turn-cost := effc)
        (c4-total-blocks := (max 0 c4-total-blocks))
        (c4-hit-blocks := (max 0 c4-hit-blocks))
        (c4-evicted-blocks := (max 0 c4-evicted-blocks))
        (c4-hit-ratio := (max 0.0 (min 1.0 (exact->inexact c4-hit-ratio))))
        (gql-query-us := (max 0 gql-query-us))
        (gql-matched-count := (max 0 gql-matched-count))
        (dred-retracted-count := (max 0 dred-retracted-count))
        (lyapunov-us := (exact->inexact lyapunov-us))
        (frontier-remaining := (max 0 frontier-remaining))
        (calibrated-voi := (exact->inexact calibrated-voi))
        (wall-ms := (max 0.0 (exact->inexact wall-ms)))
        (promoted? := (and promoted? #t))
        (halt-decision))))

(def (epistemic-summarize-turn-trajectory observations)
  (let* ((n       (length observations))
         (llm-n   0)
         (det-n   0)
         (prom-n  0)
         (sum-pt  0)
         (sum-ct  0)
         (sum-gen 0)
         (sum-c4r 0.0)
         (c4-obs  0)
         (sum-gql 0)
         (max-gql 0)
         (max-drd 0)
         (sum-ms  0.0))
    (for-each
     (lambda (ob)
       (let ((sk (.ref ob 'step-kind))
             (pt (.ref ob 'prompt-tokens))
             (ct (.ref ob 'cached-tokens))
             (gt (.ref ob 'completion-tokens))
             (c4b (.ref ob 'c4-total-blocks))
             (c4r (.ref ob 'c4-hit-ratio))
             (gq (.ref ob 'gql-query-us))
             (dr (.ref ob 'dred-retracted-count))
             (wm (.ref ob 'wall-ms)))
         (if (eq? sk 'deterministic)
           (set! det-n (+ det-n 1))
           (set! llm-n (+ llm-n 1)))
         (when (.ref ob 'promoted?) (set! prom-n (+ prom-n 1)))
         (set! sum-pt (+ sum-pt pt))
         (set! sum-ct (+ sum-ct ct))
         (set! sum-gen (+ sum-gen gt))
         (when (> c4b 0)
           (set! sum-c4r (+ sum-c4r c4r))
           (set! c4-obs (+ c4-obs 1)))
         (set! sum-gql (+ sum-gql gq))
         (when (> gq max-gql) (set! max-gql gq))
         (when (> dr max-drd) (set! max-drd dr))
         (set! sum-ms (+ sum-ms wm))))
     observations)
    (let ((overall-kv (if (> sum-pt 0) (/ (exact->inexact sum-ct) (exact->inexact sum-pt)) 0.0))
          (mean-c4    (if (> c4-obs 0) (/ sum-c4r (exact->inexact c4-obs)) 0.0))
          (mean-gql   (if (> n 0) (/ (exact->inexact sum-gql) (exact->inexact n)) 0.0)))
      (.o (:: @ EpistemicTurnTrajectorySummary.)
          (total-turns := n)
          (oracle-turns := llm-n)
          (deterministic-turns := det-n)
          (promotions := prom-n)
          (total-prompt-tokens := sum-pt)
          (total-cached-tokens := sum-ct)
          (total-uncached-tokens := (- sum-pt sum-ct))
          (total-completion-tokens := sum-gen)
          (overall-kv-hit-ratio := overall-kv)
          (mean-effective-turn-cost
           := (if (> n 0)
                (/ (apply + (map (lambda (ob) (opt-ref ob 'effective-turn-cost 1.0)) observations))
                   (exact->inexact n))
                0.0))
          (mean-c4-block-hit-ratio := mean-c4)
          (mean-gql-query-us := mean-gql)
          (max-gql-query-us := max-gql)
          (max-dred-retracted := max-drd)
          (total-wall-ms := sum-ms)))))

(def (format-epistemic-turn-trajectory-table label observations)
  (let* ((sum (epistemic-summarize-turn-trajectory observations))
         (hdr (string-append "[TURN-OBS:" label "] turns=" (number->string (.ref sum 'total-turns))
                             " (llm=" (number->string (.ref sum 'oracle-turns))
                             ", det=" (number->string (.ref sum 'deterministic-turns)) ")"
                             " | kv_hit=" (fmt2 (* 100.0 (.ref sum 'overall-kv-hit-ratio))) "%"
                             " (" (number->string (.ref sum 'total-cached-tokens)) "/"
                             (number->string (.ref sum 'total-prompt-tokens)) " tok)"
                             " | c4_blk_hit=" (fmt2 (* 100.0 (.ref sum 'mean-c4-block-hit-ratio))) "%"
                             " | gql_avg=" (fmt2 (.ref sum 'mean-gql-query-us)) "us"
                             " | wall=" (fmt2 (.ref sum 'total-wall-ms)) "ms"))
         (rows
          (map (lambda (ob)
                 (string-append
                  "  [T" (number->string (.ref ob 'turn-index))
                  " " (symbol->string (.ref ob 'step-kind))
                  " ep=" (number->string (.ref ob 'epoch)) "]"
                  " msgs=" (number->string (.ref ob 'message-count))
                  " chars=" (number->string (.ref ob 'prompt-chars))
                  " tok=" (number->string (.ref ob 'cached-tokens)) "/" (number->string (.ref ob 'prompt-tokens))
                  " (" (fmt2 (* 100.0 (.ref ob 'kv-hit-ratio))) "%)"
                  " c4=" (number->string (.ref ob 'c4-hit-blocks)) "/" (number->string (.ref ob 'c4-total-blocks))
                  "(-" (number->string (.ref ob 'c4-evicted-blocks)) ")"
                  " gql=" (number->string (.ref ob 'gql-query-us)) "us(n=" (number->string (.ref ob 'gql-matched-count)) ")"
                  " dred=" (number->string (.ref ob 'dred-retracted-count))
                  " lat=" (fmt2 (.ref ob 'lyapunov-us)) "us"
                  " voi=" (fmt2 (.ref ob 'calibrated-voi))
                  " prom=" (if (.ref ob 'promoted?) "T" "F")
                  " ms=" (fmt2 (.ref ob 'wall-ms))))
               observations)))
    (string-join (cons hdr rows) "\n")))
