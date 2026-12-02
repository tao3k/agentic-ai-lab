;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;;
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Boundary: Session-owned durable policy POO capability objects.
;;; Memory and Sandbox consume this inert resume/identity contract downstream;
;;; importing Session never acquires a Context, Memory store, or journal.
;;; Invariant: this layer validates and projects durable intent only; Rust or
;;; Marlin owns fact logs, checkpoints, indexes, leases, replay, and repair.

(import (only-in :clan/poo/object .o .ref .slot? object? object<-alist)
        :tao3k/yuanxu/utilities/final-projection-syntax)

(export agentic-ai-lab-durable-policy-diagnostic-record +agentic-ai-lab-durable-policy-kind+
        +agentic-ai-lab-durable-policy-schema+
        +agentic-ai-lab-durable-policy-diagnostic-schema+
        +agentic-ai-lab-durable-policy-receipt-schema+
        +yuanxu-durable-action-classes+
        +agentic-ai-lab-durable-repair-modes+
        make-agentic-ai-lab-durable-policy-receipt
        agentic-ai-lab-durable-policy-receipt?
        agentic-ai-lab-durable-policy-receipt-policy-id
        agentic-ai-lab-durable-policy-receipt-project-id
        agentic-ai-lab-durable-policy-receipt-root-session-id
        agentic-ai-lab-durable-policy-receipt-session-id
        agentic-ai-lab-durable-policy-receipt-parent-session-id
        agentic-ai-lab-durable-policy-receipt-loop-run-id
        agentic-ai-lab-durable-policy-receipt-checkpoint-policy-ref
        agentic-ai-lab-durable-policy-receipt-journal-policy-ref
        agentic-ai-lab-durable-policy-receipt-index-policy-ref
        agentic-ai-lab-durable-policy-receipt-resume-policy-ref
        agentic-ai-lab-durable-policy-receipt-repair-policy-ref
        agentic-ai-lab-durable-policy-receipt-journal-owner
        agentic-ai-lab-durable-policy-receipt-checkpoint-store
        agentic-ai-lab-durable-policy-receipt-resume-identity
        agentic-ai-lab-durable-policy-receipt-repair-mode
        agentic-ai-lab-durable-policy-receipt-action-classes
        agentic-ai-lab-durable-policy-receipt-runtime-owner
        agentic-ai-lab-durable-policy-receipt-valid?
        agentic-ai-lab-durable-policy-receipt-diagnostics
        agentic-ai-lab-durable-policy-receipt-metadata
        agentic-ai-lab-durable-policy
        agentic-ai-lab-durable-policy/default
        agentic-ai-lab-durable-policy?
        agentic-ai-lab-durable-policy-name
        agentic-ai-lab-durable-policy-scope-ref
        agentic-ai-lab-durable-policy-diagnostic
        agentic-ai-lab-durable-policy-diagnostic?
        agentic-ai-lab-durable-policy-diagnostic->alist
        agentic-ai-lab-durable-policy-diagnostics
        agentic-ai-lab-durable-policy-valid?
        agentic-ai-lab-durable-policy->receipt
        agentic-ai-lab-durable-policies->receipts
        agentic-ai-lab-durable-policy-receipt->alist
        agentic-ai-lab-durable-policy-receipts->alists)

;; : PooDurablePolicyKind
(def +agentic-ai-lab-durable-policy-kind+
  'agentic-ai-lab.durable.policy)

;; : PooDurablePolicySchemaId
(def +agentic-ai-lab-durable-policy-schema+
  'agentic-ai-lab.module-system.durable-policy.v1)

;; : PooDurablePolicyDiagnosticSchemaId
(def +agentic-ai-lab-durable-policy-diagnostic-schema+
  'agentic-ai-lab.module-system.durable-policy.diagnostic.v1)

;; : PooDurablePolicyReceiptSchemaId
(def +agentic-ai-lab-durable-policy-receipt-schema+
  'agentic-ai-lab.module-system.durable-policy.receipt.v1)

;; : [PooDurableActionClass]
;; This is Session's accepted policy vocabulary, not a dependency on a selected
;; Funflow Module's private implementation. Core's installed library need not
;; publish that Module to construct an inert Session intent.
(def +yuanxu-durable-action-classes+
  '(replayable idempotent compensatable terminal manual))

;; : [PooDurableRepairMode]
(def +agentic-ai-lab-durable-repair-modes+
  '(fail-closed retry rebuild compensate quarantine manual))

;; agentic-ai-lab-durable-policy-diagnostic-record
;;   : PooDurablePolicyDiagnosticRecordStruct
;;   | doc m%
;;       Durable policy diagnostics use fixed records internally and alists at
;;       the public receipt boundary.
;;     %
(defstruct agentic-ai-lab-durable-policy-diagnostic-record
  (kind schema code phase slot severity payload recoverable?)
  transparent: #t
  final: #t)

(def (agentic-ai-lab-durable-option (options : :list) (key : :symbol) default-value)
  (let (entry (assoc key options))
    (if entry (cdr entry) default-value)))

(def (agentic-ai-lab-durable-reverse-onto (vals : :list) (tail : :list)) => :list
  (if (null? vals)
    tail
    (agentic-ai-lab-durable-reverse-onto
     (cdr vals)
     (cons (car vals) tail))))

(def (agentic-ai-lab-durable-require (message : :string) condition value)
  (if condition
    value
    (error message value)))

(def (agentic-ai-lab-durable-every? (predicate : :procedure) (vals : :list)) => :boolean
  (cond
   ((null? vals) #t)
   ((predicate (car vals))
    (agentic-ai-lab-durable-every? predicate (cdr vals)))
   (else #f)))

(def (agentic-ai-lab-durable-member? value (vals : :list)) => :boolean
  (if (member value vals) #t #f))

(def (agentic-ai-lab-durable-symbol-list? vals) => :boolean
  (if (and (list? vals)
           (agentic-ai-lab-durable-every? symbol? vals))
    #t #f))

(def (agentic-ai-lab-durable-slot object (key : :symbol) default-value)
  (if (and (object? object) (.slot? object key))
    (.ref object key)
    default-value))

(def (agentic-ai-lab-durable-identity-ref (identity : :list) (key : :symbol) default-value)
  (let (entry (assoc key identity))
    (if entry (cdr entry) default-value)))

;;; Diagnostics are fixed internal records; callers use
;;; `agentic-ai-lab-durable-policy-diagnostic->alist` at the ABI boundary.
(def (agentic-ai-lab-durable-policy-diagnostic (code : :symbol) (slot : :symbol) (severity : :symbol) (payload : :list))
  => agentic-ai-lab-durable-policy-diagnostic-record
  (make-agentic-ai-lab-durable-policy-diagnostic-record
   +agentic-ai-lab-durable-policy-diagnostic-schema+
   +agentic-ai-lab-durable-policy-diagnostic-schema+
   code
   'durable-policy
   slot
   severity
   payload
   (agentic-ai-lab-durable-identity-ref payload 'recoverable? #t)))

(def (agentic-ai-lab-durable-policy-diagnostic? value) => :boolean
  (if (agentic-ai-lab-durable-policy-diagnostic-record? value) #t #f))

(def (agentic-ai-lab-durable-policy-diagnostic->alist
      (diagnostic : agentic-ai-lab-durable-policy-diagnostic-record)) => :list
  (using ((diagnostic :- agentic-ai-lab-durable-policy-diagnostic-record))
    (list (cons 'kind diagnostic.kind)
          (cons 'schema diagnostic.schema)
          (cons 'code diagnostic.code)
          (cons 'phase diagnostic.phase)
          (cons 'slot diagnostic.slot)
          (cons 'severity diagnostic.severity)
          (cons 'payload diagnostic.payload)
          (cons 'recoverable? diagnostic.recoverable?))))

;; : (-> [PooDurablePolicyDiagnostic] [PooDurablePolicyDiagnosticRow])
(defpoo-final-projection-batch
  agentic-ai-lab-durable-policy-diagnostic-alists (diagnostics)
  (projector agentic-ai-lab-durable-policy-diagnostic->alist)
  (error-message "durable policy diagnostic projection requires a list"))

;; agentic-ai-lab-durable-policy
;;   : (-> PooDurablePolicyName PooDurableScopeRef [PooDurablePolicyOptionRow] PooDurablePolicy)
;;   | doc m%
;;       Durable policy construction is the single normalization point for
;;       policy identity, handoff refs, repair defaults, and runtime ownership.
;;       The returned value remains a POO object until the explicit
;;       receipt projection boundary.
;;
;;       # Examples
;;
;;       ```scheme
;;       (agentic-ai-lab-durable-policy 'durable/ci 'session/build
;;         '((repair-mode . retry)))
;;       ;; => POO durable policy object
;;       ```
;;     %
(def (agentic-ai-lab-durable-policy policy-name scope-ref . maybe-options)
  (agentic-ai-lab-durable-require "durable policy name must be a symbol"
                            (symbol? policy-name)
                            policy-name)
  (agentic-ai-lab-durable-require "durable policy scope ref must be a symbol"
                            (symbol? scope-ref)
                            scope-ref)
  (let* ((options (if (null? maybe-options) '() (car maybe-options)))
         (policy-name-value policy-name)
         (scope-ref-value scope-ref)
         (checkpoint-policy-ref-value
          (agentic-ai-lab-durable-option options
                                   'checkpoint-policy-ref
                                   'checkpoint/default))
         (journal-policy-ref-value
          (agentic-ai-lab-durable-option options
                                   'journal-policy-ref
                                   'journal/default))
         (index-policy-ref-value
          (agentic-ai-lab-durable-option options
                                   'index-policy-ref
                                   'index/default))
         (resume-policy-ref-value
          (agentic-ai-lab-durable-option options
                                   'resume-policy-ref
                                   'resume/default))
         (repair-policy-ref-value
          (agentic-ai-lab-durable-option options
                                   'repair-policy-ref
                                   'repair/fail-closed))
         (journal-owner-value
          (agentic-ai-lab-durable-option options 'journal-owner 'runtime/fact-log))
         (checkpoint-store-value
          (agentic-ai-lab-durable-option options
                                   'checkpoint-store
                                   'runtime/checkpoint-store))
         (resume-identity-value
          (agentic-ai-lab-durable-option options 'resume-identity 'session-id))
         (repair-mode-value
          (agentic-ai-lab-durable-option options 'repair-mode 'fail-closed))
         (action-classes-value
          (agentic-ai-lab-durable-option options
                                   'action-classes
                                   +yuanxu-durable-action-classes+))
         (runtime-owner-value
          (agentic-ai-lab-durable-option options
                                   'runtime-owner
                                   "marlin-agent-core"))
         (metadata-value
          (agentic-ai-lab-durable-option options 'metadata '())))
    (object<-alist
     (list
      (cons 'durable-kind +agentic-ai-lab-durable-policy-kind+)
      (cons 'durable-schema +agentic-ai-lab-durable-policy-schema+)
      (cons 'durable-policy-name policy-name-value)
      (cons 'durable-scope-ref scope-ref-value)
      (cons 'checkpoint-policy-ref checkpoint-policy-ref-value)
      (cons 'journal-policy-ref journal-policy-ref-value)
      (cons 'index-policy-ref index-policy-ref-value)
      (cons 'resume-policy-ref resume-policy-ref-value)
      (cons 'repair-policy-ref repair-policy-ref-value)
      (cons 'journal-owner journal-owner-value)
      (cons 'checkpoint-store checkpoint-store-value)
      (cons 'resume-identity resume-identity-value)
      (cons 'repair-mode repair-mode-value)
      (cons 'action-classes action-classes-value)
      (cons 'runtime-owner runtime-owner-value)
      (cons 'durable-metadata metadata-value)
      (cons 'durable-runtime-executed #f)))))

;; : PooDurablePolicy
(def agentic-ai-lab-durable-policy/default
  (agentic-ai-lab-durable-policy
   'durable/default
   'objects.shared.durable
   '((metadata . ((scope . shared)
                  (runtime-executed . #f))))))

(def (agentic-ai-lab-durable-policy? value) => :boolean
  (if (and (object? value)
           (.slot? value 'durable-kind)
           (eq? (.ref value 'durable-kind)
                +agentic-ai-lab-durable-policy-kind+))
    #t #f))

;; : (-> PooDurablePolicy PooDurablePolicyName)
(def (agentic-ai-lab-durable-policy-name policy)
  (agentic-ai-lab-durable-slot policy 'durable-policy-name #f))

;; : (-> PooDurablePolicy PooDurableScopeRef)
(def (agentic-ai-lab-durable-policy-scope-ref policy)
  (agentic-ai-lab-durable-slot policy 'durable-scope-ref #f))

(def (agentic-ai-lab-durable-policy-required-symbol-diagnostics policy
                                                           (slot : :symbol)
                                                           (code : :symbol)
                                                           value) => :list
  (cond
   ((not value)
    (list
     (agentic-ai-lab-durable-policy-diagnostic
      code
      slot
      'error
      (list (cons 'policy (agentic-ai-lab-durable-policy-name policy))
            (cons 'expected 'symbol)
            (cons 'recoverable? #t)))))
   ((symbol? value) '())
   (else
    (list
     (agentic-ai-lab-durable-policy-diagnostic
      code
      slot
      'error
      (list (cons 'policy (agentic-ai-lab-durable-policy-name policy))
            (cons 'value value)
            (cons 'expected 'symbol)
            (cons 'recoverable? #t)))))))

(def (agentic-ai-lab-durable-policy-action-class-diagnostics policy) => :list
  (let (action-classes
        (agentic-ai-lab-durable-slot policy 'action-classes #f))
    (cond
     ((not (agentic-ai-lab-durable-symbol-list? action-classes))
      (list
       (agentic-ai-lab-durable-policy-diagnostic
        'invalid-action-classes
        'action-classes
        'error
        (list (cons 'policy (agentic-ai-lab-durable-policy-name policy))
              (cons 'value action-classes)
              (cons 'expected 'symbol-list)
              (cons 'allowed +yuanxu-durable-action-classes+)
              (cons 'recoverable? #t)))))
     ((agentic-ai-lab-durable-every?
       (lambda (action-class)
         (agentic-ai-lab-durable-member?
          action-class
          +yuanxu-durable-action-classes+))
       action-classes)
      '())
     (else
      (list
       (agentic-ai-lab-durable-policy-diagnostic
        'unsupported-action-class
        'action-classes
        'error
        (list (cons 'policy (agentic-ai-lab-durable-policy-name policy))
              (cons 'value action-classes)
              (cons 'allowed +yuanxu-durable-action-classes+)
              (cons 'recoverable? #t))))))))

(def (agentic-ai-lab-durable-policy-repair-mode-diagnostics policy) => :list
  (let (repair-mode (agentic-ai-lab-durable-slot policy 'repair-mode #f))
    (cond
     ((not repair-mode)
      (list
       (agentic-ai-lab-durable-policy-diagnostic
        'missing-repair-mode
        'repair-mode
        'error
        (list (cons 'policy (agentic-ai-lab-durable-policy-name policy))
              (cons 'allowed +agentic-ai-lab-durable-repair-modes+)
              (cons 'recoverable? #t)))))
     ((agentic-ai-lab-durable-member? repair-mode +agentic-ai-lab-durable-repair-modes+)
      '())
     (else
      (list
       (agentic-ai-lab-durable-policy-diagnostic
        'unsupported-repair-mode
        'repair-mode
        'error
        (list (cons 'policy (agentic-ai-lab-durable-policy-name policy))
              (cons 'value repair-mode)
              (cons 'allowed +agentic-ai-lab-durable-repair-modes+)
              (cons 'recoverable? #t))))))))

(def (agentic-ai-lab-durable-policy-runtime-owner-diagnostics policy) => :list
  (let (runtime-owner (agentic-ai-lab-durable-slot policy 'runtime-owner #f))
    (if (string? runtime-owner)
      '()
      (list
       (agentic-ai-lab-durable-policy-diagnostic
        'invalid-runtime-owner
        'runtime-owner
        'error
        (list (cons 'policy (agentic-ai-lab-durable-policy-name policy))
              (cons 'value runtime-owner)
              (cons 'expected 'string)
              (cons 'recoverable? #t)))))))

;;; Effective durable validation accumulates all diagnostics before projection
;;; so callers get a complete repair report instead of a fail-fast exception.
;; : (-> PooDurablePolicy [PooDurablePolicyDiagnostic])
(def (agentic-ai-lab-durable-policy-diagnostics policy)
  (if (agentic-ai-lab-durable-policy? policy)
    (let* ((diagnostics-rev
            (agentic-ai-lab-durable-reverse-onto
             (agentic-ai-lab-durable-policy-required-symbol-diagnostics
              policy
              'durable-policy-name
              'missing-durable-policy-name
              (agentic-ai-lab-durable-slot policy 'durable-policy-name #f))
             '()))
           (diagnostics-rev
            (agentic-ai-lab-durable-reverse-onto
             (agentic-ai-lab-durable-policy-required-symbol-diagnostics
              policy
              'durable-scope-ref
              'missing-durable-scope-ref
              (agentic-ai-lab-durable-slot policy 'durable-scope-ref #f))
             diagnostics-rev))
           (diagnostics-rev
            (agentic-ai-lab-durable-reverse-onto
             (agentic-ai-lab-durable-policy-required-symbol-diagnostics
              policy
              'journal-owner
              'missing-journal-owner
              (agentic-ai-lab-durable-slot policy 'journal-owner #f))
             diagnostics-rev))
           (diagnostics-rev
            (agentic-ai-lab-durable-reverse-onto
             (agentic-ai-lab-durable-policy-required-symbol-diagnostics
              policy
              'checkpoint-store
              'missing-checkpoint-store
              (agentic-ai-lab-durable-slot policy 'checkpoint-store #f))
             diagnostics-rev))
           (diagnostics-rev
            (agentic-ai-lab-durable-reverse-onto
             (agentic-ai-lab-durable-policy-required-symbol-diagnostics
              policy
              'resume-identity
              'missing-resume-identity
              (agentic-ai-lab-durable-slot policy 'resume-identity #f))
             diagnostics-rev))
           (diagnostics-rev
            (agentic-ai-lab-durable-reverse-onto
             (agentic-ai-lab-durable-policy-repair-mode-diagnostics policy)
             diagnostics-rev))
           (diagnostics-rev
            (agentic-ai-lab-durable-reverse-onto
             (agentic-ai-lab-durable-policy-action-class-diagnostics policy)
             diagnostics-rev))
           (diagnostics-rev
            (agentic-ai-lab-durable-reverse-onto
             (agentic-ai-lab-durable-policy-runtime-owner-diagnostics policy)
             diagnostics-rev)))
      (reverse diagnostics-rev))
    (list
     (agentic-ai-lab-durable-policy-diagnostic
      'invalid-durable-policy
      'durable-policy
      'error
      (list (cons 'value policy)
            (cons 'recoverable? #t))))))

(def (agentic-ai-lab-durable-policy-valid? policy) => :boolean
  (null? (agentic-ai-lab-durable-policy-diagnostics policy)))

;;; Durable policy receipts are fixed records until projected at the external
;;; ABI boundary.
(defstruct agentic-ai-lab-durable-policy-receipt
  (policy-id
   project-id
   root-session-id
   session-id
   parent-session-id
   loop-run-id
   checkpoint-policy-ref
   journal-policy-ref
   index-policy-ref
   resume-policy-ref
   repair-policy-ref
   journal-owner
   checkpoint-store
   resume-identity
   repair-mode
   action-classes
   runtime-owner
   valid?
   diagnostics
   metadata)
  transparent: #t
  final: #t)

;; : (-> PooDurablePolicy [PooDurableIdentityRow] PooDurablePolicyReceipt)
(def (agentic-ai-lab-durable-policy->receipt policy . maybe-identity)
  (agentic-ai-lab-durable-require "durable policy receipt requires a durable policy"
                            (agentic-ai-lab-durable-policy? policy)
                            policy)
  (let* ((identity (if (null? maybe-identity) '() (car maybe-identity)))
         (diagnostics
          (agentic-ai-lab-durable-policy-diagnostics policy))
         (valid? (null? diagnostics)))
    (make-agentic-ai-lab-durable-policy-receipt
     (agentic-ai-lab-durable-policy-name policy)
     (agentic-ai-lab-durable-identity-ref identity 'project-id #f)
     (agentic-ai-lab-durable-identity-ref identity 'root-session-id #f)
     (agentic-ai-lab-durable-identity-ref identity 'session-id #f)
     (agentic-ai-lab-durable-identity-ref identity 'parent-session-id #f)
     (agentic-ai-lab-durable-identity-ref identity 'loop-run-id #f)
     (agentic-ai-lab-durable-slot policy 'checkpoint-policy-ref #f)
     (agentic-ai-lab-durable-slot policy 'journal-policy-ref #f)
     (agentic-ai-lab-durable-slot policy 'index-policy-ref #f)
     (agentic-ai-lab-durable-slot policy 'resume-policy-ref #f)
     (agentic-ai-lab-durable-slot policy 'repair-policy-ref #f)
     (agentic-ai-lab-durable-slot policy 'journal-owner #f)
     (agentic-ai-lab-durable-slot policy 'checkpoint-store #f)
     (agentic-ai-lab-durable-slot policy 'resume-identity #f)
     (agentic-ai-lab-durable-slot policy 'repair-mode #f)
     (agentic-ai-lab-durable-slot policy 'action-classes '())
     (agentic-ai-lab-durable-slot policy 'runtime-owner #f)
     valid?
     (agentic-ai-lab-durable-policy-diagnostic-alists diagnostics)
     (agentic-ai-lab-durable-slot policy 'durable-metadata '()))))

;; : (-> [PooDurablePolicy] [PooDurablePolicyReceipt])
(def (agentic-ai-lab-durable-policies->receipts policies)
  (if (list? policies)
    (map agentic-ai-lab-durable-policy->receipt policies)
    (error "durable policy batch projection requires a list" policies)))

;; : (-> PooDurablePolicyReceipt PooDurablePolicyReceiptRow)
(defpoo-final-projection
  agentic-ai-lab-durable-policy-receipt->alist (receipt)
  (bindings ((diagnostics
              (agentic-ai-lab-durable-policy-receipt-diagnostics receipt))))
  (fields ((kind 'agentic-ai-lab.durable.policy-receipt)
           (schema +agentic-ai-lab-durable-policy-receipt-schema+)
           (policy-id (agentic-ai-lab-durable-policy-receipt-policy-id receipt))
           (project-id (agentic-ai-lab-durable-policy-receipt-project-id receipt))
           (root-session-id
            (agentic-ai-lab-durable-policy-receipt-root-session-id receipt))
           (session-id (agentic-ai-lab-durable-policy-receipt-session-id receipt))
           (parent-session-id
            (agentic-ai-lab-durable-policy-receipt-parent-session-id receipt))
           (loop-run-id (agentic-ai-lab-durable-policy-receipt-loop-run-id receipt))
           (checkpoint-policy-ref
            (agentic-ai-lab-durable-policy-receipt-checkpoint-policy-ref receipt))
           (journal-policy-ref
            (agentic-ai-lab-durable-policy-receipt-journal-policy-ref receipt))
           (index-policy-ref
            (agentic-ai-lab-durable-policy-receipt-index-policy-ref receipt))
           (resume-policy-ref
            (agentic-ai-lab-durable-policy-receipt-resume-policy-ref receipt))
           (repair-policy-ref
            (agentic-ai-lab-durable-policy-receipt-repair-policy-ref receipt))
           (journal-owner
            (agentic-ai-lab-durable-policy-receipt-journal-owner receipt))
           (checkpoint-store
            (agentic-ai-lab-durable-policy-receipt-checkpoint-store receipt))
           (resume-identity
            (agentic-ai-lab-durable-policy-receipt-resume-identity receipt))
           (repair-mode
            (agentic-ai-lab-durable-policy-receipt-repair-mode receipt))
           (action-classes
            (agentic-ai-lab-durable-policy-receipt-action-classes receipt))
           (runtime-owner
            (agentic-ai-lab-durable-policy-receipt-runtime-owner receipt))
           (valid? (agentic-ai-lab-durable-policy-receipt-valid? receipt))
           (diagnostics diagnostics)
           (diagnostic-count (length diagnostics))
           (metadata (agentic-ai-lab-durable-policy-receipt-metadata receipt))
           (runtime-executed #f))))

;; : (-> [PooDurablePolicyReceipt] [PooDurablePolicyReceiptRow])
(defpoo-final-projection-batch
  agentic-ai-lab-durable-policy-receipts->alists (receipts)
  (projector agentic-ai-lab-durable-policy-receipt->alist)
  (error-message "durable policy receipt serialization requires a list"))
