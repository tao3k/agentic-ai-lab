;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;;
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Boundary: pure functional closure freeze, monotonic capability attenuation,
;;; MOP `.defgeneric`/`.defmethod` schedule-mode dispatch, SharedContext
;;; epoch/taint admission, and typed Marlin admission projection for
;;; `(sandbox +fanout)` (RFC 40.186).
;;; Invariant: POO `.new/checked` validates shape contracts; pure functions and
;;; MOP methods enforce semantic safety invariants; zero OS execution or JSON.

(import (only-in :clan/poo/object .call .cc .o .ref object?)
        (only-in :clan/poo/mop .defgeneric .defmethod .new/checked)
        (only-in :clan/poo/type validate)
        (only-in :std/crypto/digest sha256)
        (only-in :std/encoding/hex hex-encode)
        (only-in :tao3k/agentic-ai-lab/modules/funflow/control-plane/failure
                 raise-control-plane-failure)
        "types.ss")

(export +sandbox-fanout-admission-schema+
        +sandbox-barrier-writeback-schema+
        sandbox-scope-rank
        sandbox-network-restrictiveness
        sandbox-disclosure-rank
        sandbox-closure-lethal-trifecta-safe?
        sandbox-closure-compute-digest
        sandbox-closure-validation-errors
        sandbox-closure-freeze-value
        sandbox-closure-freeze
        sandbox-closure-derive
        sandbox-attenuation-errors
        sandbox-derive-attenuated-profile
        sandbox-fanout-schedule-errors
        sandbox-fanout-plan-errors
        sandbox-fanout-plan-validate
        sandbox-fanout-validate
        sandbox-fanout-admit
        sandbox-fanout-receipt-admitted?
        sandbox-fanout-estimate-token-savings
        sandbox-fanout->marlin-admission-envelope)

(def +sandbox-fanout-admission-schema+
  'agentic-ai-lab.agent-sandbox-fanout-admission.v1)

(def +sandbox-barrier-writeback-schema+
  'agentic-ai-lab.agent-sandbox-barrier-writeback.v1)

(def (nonempty-string? value)
  (and (string? value) (> (string-length value) 0)))

(def (positive-int? value)
  (and (exact-integer? value) (> value 0)))

(def (nonneg-int? value)
  (and (exact-integer? value) (>= value 0)))

(def (all-unique? xs)
  (let loop ((rem xs))
    (cond
      ((null? rem) #t)
      ((member (car rem) (cdr rem)) #f)
      (else (loop (cdr rem))))))

(def (join-strings xs sep)
  (if (null? xs)
    ""
    (foldl (lambda (item acc) (string-append acc sep item))
           (car xs)
           (cdr xs))))

(def (sandbox-scope-rank level)
  (case level
    ((scratch-only) 0)
    ((readonly-closure) 1)
    ((project-workspace) 2)
    ((host-unrestricted) 3)
    (else #f)))

(def (sandbox-network-restrictiveness mode)
  (case mode
    ((blocked) 2)
    ((proxy-only) 1)
    ((allow-all) 0)
    (else #f)))

(def (sandbox-disclosure-rank level)
  (case level
    ((l0-digest) 0)
    ((l1-summary) 1)
    ((l2-structured) 2)
    ((l3-defeater) 3)
    ((l4-raw) 4)
    (else #f)))

;;; Receiver dispatchers & slot-backed MOP generic.
(def (sandbox-closure-freeze closure)
  (.call closure .freeze))

(.defgeneric (sandbox-closure-derive closure scenario)
  slot: .derive)

(def (sandbox-fanout-validate plan)
  (.call plan .validate))

(def (sandbox-fanout-admit plan)
  (.call plan .admit))

;;; CLOS multi-method dispatch by schedule mode (`parallel-matrix` vs `serialized-pinned`).
(.defgeneric sandbox-fanout-schedule-errors (schedule-mode plan))

(.defmethod (sandbox-fanout-schedule-errors (mode (eql 'parallel-matrix)) plan)
  (let ((max-concurrency (.ref plan 'max-concurrency))
        (max-process-budget (.ref plan 'max-process-budget)))
    (cond
      ((not (positive-int? max-concurrency))
       (list '((field . max-concurrency) (code . invalid-max-concurrency))))
      ((not (positive-int? max-process-budget))
       (list '((field . max-process-budget) (code . invalid-max-process-budget))))
      ((> max-concurrency max-process-budget)
       (list '((field . max-concurrency) (code . exceeds-max-process-budget))))
      (else '()))))

(.defmethod (sandbox-fanout-schedule-errors (mode (eql 'serialized-pinned)) plan)
  (let ((errors '())
        (max-concurrency (.ref plan 'max-concurrency))
        (max-process-budget (.ref plan 'max-process-budget))
        (scenarios (.ref plan 'scenarios)))
    (def (add-err! field code)
      (set! errors (cons (list (cons 'field field) (cons 'code code)) errors)))
    (unless (positive-int? max-process-budget)
      (add-err! 'max-process-budget 'invalid-max-process-budget))
    (cond
      ((not (positive-int? max-concurrency))
       (add-err! 'max-concurrency 'invalid-max-concurrency))
      ((not (= max-concurrency 1))
       (add-err! 'max-concurrency 'serialized-pinned-requires-concurrency-1)))
    (when (list? scenarios)
      (for-each
       (lambda (scenario)
         (let ((core (and (object? scenario) (.ref scenario 'cpu-pin-core))))
           (unless (nonneg-int? core)
             (add-err! 'cpu-pin-core 'serialized-pinned-requires-cpu-pin-core))))
       scenarios))
    (reverse errors)))

(.defmethod (sandbox-fanout-schedule-errors _mode _plan)
  (list '((field . schedule-mode) (code . invalid-schedule-mode))))

(def (sandbox-closure-lethal-trifecta-safe? closure)
  (let ((private? (.ref closure 'private-data-present?))
        (untrusted? (.ref closure 'untrusted-input-present?))
        (egress? (or (.ref closure 'external-egress-enabled?)
                     (not (eq? (.ref closure 'network-mode) 'blocked)))))
    (not (and private? untrusted? egress?))))

(def (sandbox-closure-compute-digest closure)
  (let* ((inputs (list-sort string<? (filter nonempty-string? (.ref closure 'readonly-inputs))))
         (payload
          (join-strings
           (list
            "nono-closure-v1"
            (join-strings inputs ",")
            (symbol->string (.ref closure 'scope-level))
            (symbol->string (.ref closure 'network-mode))
            (if (.ref closure 'private-data-present?) "priv=1" "priv=0")
            (if (.ref closure 'untrusted-input-present?) "untrust=1" "untrust=0")
            (if (.ref closure 'external-egress-enabled?) "egress=1" "egress=0")
            (number->string (.ref closure 'cpu-budget))
            (number->string (.ref closure 'memory-mb-budget))
            (number->string (.ref closure 'timeout-ms))
            (number->string (.ref closure 'acl-epoch))
            (.ref closure 'kv-prefix-digest))
           "|")))
    (string-append "sha256:" (hex-encode (sha256 (string->bytes payload))))))

(def (sandbox-closure-validation-errors closure)
  (if (not (object? closure))
    (list '((field . closure) (code . not-poo-object)))
    (let ((errors '()))
      (def (add-err! field code)
        (set! errors (cons (list (cons 'field field) (cons 'code code)) errors)))
      (let ((inputs (.ref closure 'readonly-inputs)))
        (unless (and (list? inputs) (pair? inputs) (andmap nonempty-string? inputs))
          (add-err! 'readonly-inputs 'empty-or-invalid-readonly-inputs)))
      (unless (sandbox-scope-rank (.ref closure 'scope-level))
        (add-err! 'scope-level 'invalid-scope-level))
      (unless (sandbox-network-restrictiveness (.ref closure 'network-mode))
        (add-err! 'network-mode 'invalid-network-mode))
      (unless (and (boolean? (.ref closure 'private-data-present?))
                   (boolean? (.ref closure 'untrusted-input-present?))
                   (boolean? (.ref closure 'external-egress-enabled?)))
        (add-err! 'lethal-trifecta 'non-boolean-trifecta-flag))
      (when (and (boolean? (.ref closure 'private-data-present?))
                 (boolean? (.ref closure 'untrusted-input-present?))
                 (boolean? (.ref closure 'external-egress-enabled?))
                 (not (sandbox-closure-lethal-trifecta-safe? closure)))
        (add-err! 'lethal-trifecta 'lethal-trifecta-violation))
      (unless (positive-int? (.ref closure 'cpu-budget))
        (add-err! 'cpu-budget 'invalid-cpu-budget))
      (unless (positive-int? (.ref closure 'memory-mb-budget))
        (add-err! 'memory-mb-budget 'invalid-memory-mb-budget))
      (unless (positive-int? (.ref closure 'timeout-ms))
        (add-err! 'timeout-ms 'invalid-timeout-ms))
      (unless (nonneg-int? (.ref closure 'acl-epoch))
        (add-err! 'acl-epoch 'invalid-acl-epoch))
      (unless (nonempty-string? (.ref closure 'kv-prefix-digest))
        (add-err! 'kv-prefix-digest 'missing-kv-prefix-digest))
      (reverse errors))))

(def (sandbox-closure-freeze-value closure)
  (let ((errors (sandbox-closure-validation-errors closure)))
    (if (pair? errors)
      (raise-control-plane-failure
       'sandbox
       (if (ormap (lambda (e) (eq? (cdr (assq 'code e)) 'lethal-trifecta-violation)) errors)
         'lethal-trifecta-violation
         'invalid-sandbox-closure)
       "sandbox closure failed freeze admission"
       (list (cons 'errors errors)))
      (let* ((readonly-inputs (list-sort string<? (.ref closure 'readonly-inputs)))
             (closure-digest (sandbox-closure-compute-digest closure))
             (frozen (.cc closure
                          readonly-inputs: readonly-inputs
                          closure-digest: closure-digest
                          frozen?: #t)))
        (validate SandboxClosureContract frozen)
        frozen))))

(def (sandbox-attenuation-errors parent-closure scenario)
  (cond
    ((not (object? parent-closure))
     (list '((field . closure) (code . not-poo-object))))
    ((not (object? scenario))
     (list '((field . scenario) (code . not-poo-object))))
    (else
     (let ((errors '()))
       (def (add-err! field code)
         (set! errors (cons (list (cons 'field field) (cons 'code code)) errors)))
       (unless (eq? (.ref parent-closure 'frozen?) #t)
         (add-err! 'closure 'closure-not-frozen))
       (unless (sandbox-closure-lethal-trifecta-safe? parent-closure)
         (add-err! 'closure 'lethal-trifecta-violation))
       (unless (nonempty-string? (.ref scenario 'worker-id))
         (add-err! 'worker-id 'invalid-worker-id))
       (unless (nonempty-string? (.ref scenario 'scratch-dir))
         (add-err! 'scratch-dir 'missing-scratch-dir))
       (let ((parent-rank (sandbox-scope-rank (.ref parent-closure 'scope-level)))
             (child-rank (sandbox-scope-rank (.ref scenario 'requested-scope-level))))
         (cond
           ((not (and parent-rank child-rank))
            (add-err! 'requested-scope-level 'invalid-scope-level))
           ((> child-rank parent-rank)
            (add-err! 'requested-scope-level 'scope-escalation-denied))))
       (let ((parent-net (sandbox-network-restrictiveness (.ref parent-closure 'network-mode)))
             (child-net (sandbox-network-restrictiveness (.ref scenario 'requested-network-mode))))
         (cond
           ((not (and parent-net child-net))
            (add-err! 'requested-network-mode 'invalid-network-mode))
           ((< child-net parent-net)
            (add-err! 'requested-network-mode 'network-escalation-denied))))
       (when (and (.ref parent-closure 'private-data-present?)
                  (.ref parent-closure 'untrusted-input-present?)
                  (not (eq? (.ref scenario 'requested-network-mode) 'blocked)))
         (add-err! 'requested-network-mode 'lethal-trifecta-violation))
       (let ((p-cpu (.ref parent-closure 'cpu-budget))
             (c-cpu (.ref scenario 'requested-cpu-budget)))
         (if (not (and (positive-int? p-cpu) (positive-int? c-cpu)))
           (add-err! 'requested-cpu-budget 'invalid-cpu-budget)
           (when (> c-cpu p-cpu)
             (add-err! 'requested-cpu-budget 'cpu-budget-escalation-denied))))
       (let ((p-mem (.ref parent-closure 'memory-mb-budget))
             (c-mem (.ref scenario 'requested-memory-mb)))
         (if (not (and (positive-int? p-mem) (positive-int? c-mem)))
           (add-err! 'requested-memory-mb 'invalid-memory-mb-budget)
           (when (> c-mem p-mem)
             (add-err! 'requested-memory-mb 'memory-budget-escalation-denied))))
       (let ((p-timeout (.ref parent-closure 'timeout-ms))
             (c-timeout (.ref scenario 'requested-timeout-ms)))
         (if (not (and (positive-int? p-timeout) (positive-int? c-timeout)))
           (add-err! 'requested-timeout-ms 'invalid-timeout-ms)
           (when (> c-timeout p-timeout)
             (add-err! 'requested-timeout-ms 'timeout-escalation-denied))))
       (reverse errors)))))

(def (sandbox-derive-attenuated-profile parent-closure scenario)
  (let ((errors (sandbox-attenuation-errors parent-closure scenario)))
    (if (pair? errors)
      (raise-control-plane-failure
       'sandbox
       'capability-attenuation-violation
       "child subagent profile attempted to widen parent sandbox capabilities"
       (list (cons 'worker-id (if (object? scenario) (.ref scenario 'worker-id) #f))
             (cons 'errors errors)))
      (.new/checked AttenuatedChildProfileContract
        (worker-id := (.ref scenario 'worker-id))
        (parent-closure-digest := (.ref parent-closure 'closure-digest))
        (scope-level := (.ref scenario 'requested-scope-level))
        (network-mode := (.ref scenario 'requested-network-mode))
        (scratch-dir := (.ref scenario 'scratch-dir))
        (cpu-budget := (.ref scenario 'requested-cpu-budget))
        (memory-mb-budget := (.ref scenario 'requested-memory-mb))
        (timeout-ms := (.ref scenario 'requested-timeout-ms))
        (capabilities := (.ref scenario 'requested-capabilities))
        (attenuation-verified? := #t)))))

(def (sandbox-fanout-plan-errors plan)
  (if (not (object? plan))
    (list '((field . plan) (code . not-poo-object)))
    (let ((errors '())
          (closure (.ref plan 'closure))
          (schedule-mode (.ref plan 'schedule-mode))
          (scenarios (.ref plan 'scenarios))
          (shared-context (.ref plan 'shared-context))
          (barrier (.ref plan 'barrier-writeback)))
      (def (add-err! field code)
        (set! errors (cons (list (cons 'field field) (cons 'code code)) errors)))
      (unless (nonempty-string? (.ref plan 'plan-id))
        (add-err! 'plan-id 'invalid-plan-id))
      (for-each (lambda (e) (set! errors (cons e errors)))
                (sandbox-closure-validation-errors closure))
      (when (and (object? closure) (not (eq? (.ref closure 'frozen?) #t)))
        (add-err! 'closure 'closure-not-frozen))
      (for-each (lambda (e) (set! errors (cons e errors)))
                (sandbox-fanout-schedule-errors schedule-mode plan))
      (if (not (and (list? scenarios) (pair? scenarios)))
        (add-err! 'scenarios 'empty-or-invalid-scenarios)
        (let ((worker-ids (map (lambda (s) (if (object? s) (.ref s 'worker-id) #f)) scenarios))
              (scratch-dirs (map (lambda (s) (if (object? s) (.ref s 'scratch-dir) #f)) scenarios)))
          (unless (all-unique? worker-ids)
            (add-err! 'scenarios 'duplicate-worker-id))
          (unless (all-unique? scratch-dirs)
            (add-err! 'scenarios 'shared-scratch-dir-forbidden))
          (for-each
           (lambda (scenario)
             (for-each (lambda (e) (set! errors (cons e errors)))
                       (sandbox-attenuation-errors closure scenario)))
           scenarios)))
      (if (not (object? shared-context))
        (add-err! 'shared-context 'not-poo-object)
        (begin
          (unless (nonempty-string? (.ref shared-context 'session-id))
            (add-err! 'shared-context 'missing-session-id))
          (unless (nonneg-int? (.ref shared-context 'base-context-cut))
            (add-err! 'shared-context 'invalid-base-context-cut))
          (when (and (object? closure)
                     (not (equal? (.ref shared-context 'kv-prefix-digest)
                                  (.ref closure 'kv-prefix-digest))))
            (add-err! 'shared-context 'kv-prefix-digest-mismatch))
          (when (and (object? closure)
                     (not (equal? (.ref shared-context 'acl-epoch)
                                  (.ref closure 'acl-epoch))))
            (add-err! 'shared-context 'acl-epoch-mismatch))
          (unless (sandbox-disclosure-rank (.ref shared-context 'disclosure-floor))
            (add-err! 'shared-context 'invalid-disclosure-floor))
          (unless (eq? (.ref shared-context 'taint-check-required?) #t)
            (add-err! 'shared-context 'taint-check-must-be-enabled))))
      (if (not (object? barrier))
        (add-err! 'barrier-writeback 'not-poo-object)
        (begin
          (unless (eq? (.ref barrier 'atomic-commit?) #t)
            (add-err! 'barrier-writeback 'barrier-must-be-atomic))
          (when (and (object? shared-context)
                     (nonneg-int? (.ref shared-context 'base-context-cut))
                     (not (equal? (.ref barrier 'next-context-cut)
                                  (+ (.ref shared-context 'base-context-cut) 1))))
            (add-err! 'barrier-writeback 'next-context-cut-must-increment-by-1))
          (let ((fail-rank (sandbox-disclosure-rank (.ref barrier 'min-disclosure-on-failure))))
            (unless (and fail-rank (>= fail-rank (sandbox-disclosure-rank 'l3-defeater)))
              (add-err! 'barrier-writeback 'failure-disclosure-below-l3-defeater)))
          (when (and (list? scenarios) (pair? scenarios))
            (let ((expected (.ref barrier 'expected-worker-ids))
                  (actual (map (lambda (s) (if (object? s) (.ref s 'worker-id) #f)) scenarios)))
              (unless (equal? expected actual)
                (add-err! 'barrier-writeback 'expected-worker-ids-mismatch))))))
      (reverse errors))))

(def (sandbox-fanout-plan-validate plan)
  (let ((errors (sandbox-fanout-plan-errors plan)))
    (if (pair? errors)
      (raise-control-plane-failure
       'sandbox
       'invalid-sandbox-fanout-plan
       "sandbox fan-out plan failed invariant validation"
       (list (cons 'errors errors)))
      (begin
        (validate FanoutPlanContract plan)
        plan))))

(def (sandbox-fanout-receipt-admitted? binding barrier receipt)
  (and (object? binding)
       (object? barrier)
       (object? receipt)
       (and (member (.ref receipt 'worker-id) (.ref barrier 'expected-worker-ids)) #t)
       (equal? (.ref receipt 'acl-epoch) (.ref binding 'acl-epoch))
       (not (.ref receipt 'tainted?))
       (let* ((failed? (not (eq? (.ref receipt 'status) 'passed)))
              (required-floor (if failed?
                                (.ref barrier 'min-disclosure-on-failure)
                                (.ref binding 'disclosure-floor)))
              (actual-rank (sandbox-disclosure-rank (.ref receipt 'disclosure-level)))
              (floor-rank (sandbox-disclosure-rank required-floor)))
         (and actual-rank floor-rank (>= actual-rank floor-rank)))))

(def (sandbox-fanout-estimate-token-savings worker-count base-prefix-tokens delta-tokens-per-worker)
  (let* ((naive-input-tokens (* worker-count base-prefix-tokens))
         (shared-input-tokens (+ base-prefix-tokens (* worker-count delta-tokens-per-worker)))
         (tokens-saved (max 0 (- naive-input-tokens shared-input-tokens)))
         (linear-savings-ratio
          (if (> naive-input-tokens 0)
            (/ (exact->inexact tokens-saved) (exact->inexact naive-input-tokens))
            0.0)))
    (.o worker-count
        base-prefix-tokens
        delta-tokens-per-worker
        naive-input-tokens
        shared-input-tokens
        tokens-saved
        linear-savings-ratio)))

(def (sandbox-fanout->marlin-admission-envelope plan)
  (let* ((valid-plan (sandbox-fanout-plan-validate plan))
         (closure (.ref valid-plan 'closure))
         (shared-context (.ref valid-plan 'shared-context))
         (barrier (.ref valid-plan 'barrier-writeback))
         (workers
          (map (lambda (scenario)
                 (let ((attenuated (sandbox-derive-attenuated-profile closure scenario)))
                   (.o (scenario-id := (.ref scenario 'scenario-id))
                       (worker-id := (.ref attenuated 'worker-id))
                       (command := (.ref scenario 'command))
                       (args := (.ref scenario 'args))
                       (scratch-dir := (.ref attenuated 'scratch-dir))
                       (scope-level := (.ref attenuated 'scope-level))
                       (network-mode := (.ref attenuated 'network-mode))
                       (cpu-budget := (.ref attenuated 'cpu-budget))
                       (memory-mb-budget := (.ref attenuated 'memory-mb-budget))
                       (timeout-ms := (.ref attenuated 'timeout-ms))
                       (capabilities := (.ref attenuated 'capabilities))
                       (cpu-pin-core := (.ref scenario 'cpu-pin-core))
                       (attenuation-verified? := #t))))
               (.ref valid-plan 'scenarios))))
    (.o (schema := +sandbox-fanout-admission-schema+)
        (plan-id := (.ref valid-plan 'plan-id))
        (closure-digest := (.ref closure 'closure-digest))
        (readonly-inputs := (.ref closure 'readonly-inputs))
        (schedule-mode := (.ref valid-plan 'schedule-mode))
        (max-concurrency := (.ref valid-plan 'max-concurrency))
        (max-process-budget := (.ref valid-plan 'max-process-budget))
        (session-id := (.ref shared-context 'session-id))
        (base-context-cut := (.ref shared-context 'base-context-cut))
        (next-context-cut := (.ref barrier 'next-context-cut))
        (kv-prefix-digest := (.ref shared-context 'kv-prefix-digest))
        (acl-epoch := (.ref shared-context 'acl-epoch))
        (disclosure-floor := (.ref shared-context 'disclosure-floor))
        (min-disclosure-on-failure := (.ref barrier 'min-disclosure-on-failure))
        (atomic-commit? := (.ref barrier 'atomic-commit?))
        workers)))
