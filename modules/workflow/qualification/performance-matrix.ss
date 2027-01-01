;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;;
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Boundary: verifies existing benchmark receipts against the performance matrix.
;;; Invariant: qualification never synthesizes or substitutes measurements.

(export agentic-ai-lab-performance-matrix-verify)

(import :gerbil/core
        (only-in :clan/poo/object object<-alist object?)
        (only-in :tao3k/yuanxu/utilities/functional
                 yuanxu-set-subset?))

(def +runtime-batches+ '(1 8 32 128 1024))
(def +runtime-payloads+ '(0 1024 65536 1048576))
(def +runtime-dispositions+
  '(allow deny success runtime-failure timeout cancel indeterminate))

(def (receipt-lines (path : :string))
  (call-with-input-file
   path
   (lambda (port)
     (let loop ((lines '()))
       (let (line (read-line port))
         (if (eof-object? line) (reverse lines)
             (loop (cons line lines))))))))

(def (line-field (line : :string))
  (let (separator (string-index line #\=))
    (and separator
         (cons (substring line 0 separator)
               (substring line (+ separator 1) (string-length line))))))

(def (receipt-flush-current (current : :list) (blocks : :list))
  (if (pair? current)
    (cons (reverse current) blocks)
    blocks))

(def (receipt-block-step (line : :string) (state : :pair))
  (let ((current (car state))
        (blocks (cdr state)))
    (if (string=? line "--")
      (cons '() (receipt-flush-current current blocks))
      (let (field (line-field line))
        (cons (if field (cons field current) current) blocks)))))

(def (receipt-blocks (lines : :list))
  (let* ((state (foldl receipt-block-step (cons '() '()) lines))
         (current (car state))
         (blocks (cdr state)))
    (reverse (receipt-flush-current current blocks))))

(def (block-ref (block : :list) (key : :string))
  (let (entry (assoc key block))
    (and entry (cdr entry))))

(def (runtime-block-signature (block : :list)) => :list
  (list (string->number (block-ref block "batch"))
        (string->number (block-ref block "payload-bytes"))
        (string->symbol (block-ref block "disposition"))))

(def (expected-runtime-signatures)
  (apply append
         (map (lambda (batch)
                (apply append
                       (map (lambda (payload)
                              (map (lambda (disposition)
                                     (list batch payload disposition))
                                   +runtime-dispositions+))
                            +runtime-payloads+)))
              +runtime-batches+)))

(def (proof-profile-row? (line : :string) (profile : :symbol) (batch : :fixnum)) => :boolean
  (if (string-prefix? (string-append (symbol->string profile) ","
                                     (number->string batch) ",")
                      line)
    #t
    #f))

(def (proof-profile-complete? (lines : :list)) => :boolean
  (if (andmap
       (lambda (profile)
         (andmap (lambda (batch)
                   (ormap (lambda (line) (proof-profile-row? line profile batch))
                          lines))
                 +runtime-batches+))
       '(strict batched))
    #t
    #f))

(def (line-present? (lines : :list) (expected : :string)) => :boolean
  (if (member expected lines) #t #f))

(def (agentic-ai-lab-performance-matrix-verify (runtime-path : :string)
                                               (runtime-proof-path : :string)
                                               (python-proof-path : :string))
  (let* ((runtime-lines (receipt-lines runtime-path))
         (runtime-blocks-value (receipt-blocks runtime-lines))
         (observed (map runtime-block-signature runtime-blocks-value))
         (expected (expected-runtime-signatures))
         (runtime-proof-lines (receipt-lines runtime-proof-path))
         (python-lines (receipt-lines python-proof-path))
         (diagnostics '()))
    (def (reject! code observed-value)
      (using (code : :symbol)
        (set! diagnostics
            (cons (list (cons 'code code) (cons 'observed observed-value))
                  diagnostics))))
    (unless (and (= (length runtime-blocks-value) 140)
                 (yuanxu-set-subset? expected observed))
      (reject! 'incomplete-runtime-cartesian-matrix
               (length runtime-blocks-value)))
    (unless (and (line-present? runtime-lines
                                "lookup-complexity=O(log-n-plus-k)")
                 (line-present? runtime-lines "abi-v1-frozen=false"))
      (reject! 'invalid-runtime-performance-contract runtime-path))
    (unless (and (proof-profile-complete? runtime-proof-lines)
                 (line-present? runtime-proof-lines "threshold-status=baseline-only")
                 (line-present? runtime-proof-lines "allocations-per-item=0")
                 (line-present? runtime-proof-lines "crossings-per-item=3"))
      (reject! 'invalid-runtime-proof-baseline runtime-proof-path))
    (unless (and (proof-profile-complete? python-lines)
                 (line-present? python-lines "threshold-status=baseline-only")
                 (line-present? python-lines
                                "crossings-per-item-steady=3")
                 (line-present? python-lines
                                "caller-output-allocations-per-item=0"))
      (reject! 'invalid-python-proof-baseline python-proof-path))
    (object<-alist
     (list (cons 'kind 'agentic-ai-lab.performance-matrix-verification.v1)
           (cons 'accepted? (null? diagnostics))
           (cons 'runtime-block-count (length runtime-blocks-value))
           (cons 'batch-sizes +runtime-batches+)
           (cons 'payload-bytes +runtime-payloads+)
           (cons 'dispositions +runtime-dispositions+)
           (cons 'proof-profiles '(strict batched))
           (cons 'threshold-status 'baseline-only)
           (cons 'unsupported-dimensions
                 '((restore . no-runtime-benchmark-owner)
                   (absolute-latency-budget . insufficient-host-series)))
           (cons 'diagnostics (reverse diagnostics))))))
