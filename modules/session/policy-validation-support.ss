;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;;
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Boundary: shared pure helpers for session policy validation.

(import (only-in :std/list/list fold)
        (only-in :clan/poo/object .ref)
        :tao3k/agentic-ai-lab/modules/session/objects
        :tao3k/agentic-ai-lab/modules/session/policy-syntax
        :tao3k/agentic-ai-lab/modules/session/receipt-syntax)

(export agentic-ai-lab-session-validation-slot
        agentic-ai-lab-session-validation-alist-ref
        agentic-ai-lab-session-validation-row-ref
        agentic-ai-lab-session-policy-validation-field-rows
        agentic-ai-lab-session-validation-member?
        agentic-ai-lab-session-validation-reverse-onto
        agentic-ai-lab-session-validation-granted?
        agentic-ai-lab-session-validation-partition/rev
        agentic-ai-lab-session-validation-partition
        agentic-ai-lab-session-validation-partition-accepted
        agentic-ai-lab-session-validation-partition-rejected
        agentic-ai-lab-session-validation-partition/with-context/rev
        agentic-ai-lab-session-validation-partition/with-context
        agentic-ai-lab-session-reverse-onto
        agentic-ai-lab-session-policy-tool-attempt
        agentic-ai-lab-session-policy-tool-attempt?
        agentic-ai-lab-session-policy-tool-attempt-id
        agentic-ai-lab-session-policy-tool-attempt-trigger-ref
        agentic-ai-lab-session-policy-tool-attempt-tool-ref
        agentic-ai-lab-session-policy-tool-attempt-action
        agentic-ai-lab-session-policy-tool-attempt-resource-ref
        agentic-ai-lab-session-policy-tool-attempt-principal-ref
        agentic-ai-lab-session-policy-diagnostic
        agentic-ai-lab-session-policy-slot-value
        agentic-ai-lab-session-policy-nested-slot
        agentic-ai-lab-session-policy-context-allowed
        agentic-ai-lab-session-policy-history-allowed
        agentic-ai-lab-session-policy-channel-allowed
        agentic-ai-lab-session-policy-communication-targets
        agentic-ai-lab-session-policy-resource-capabilities
        agentic-ai-lab-session-policy-resource-accounting-owner
        agentic-ai-lab-session-policy-resource-grants
        agentic-ai-lab-session-policy-isolation-mode
        agentic-ai-lab-session-policy-isolation-sibling-context
        agentic-ai-lab-session-policy-isolation-parent-write
        agentic-ai-lab-session-policy-isolation-peer-communication
        agentic-ai-lab-session-policy-sandbox-profile-ref
        agentic-ai-lab-session-policy-sandbox-inheritance-mode
        agentic-ai-lab-session-policy-sandbox-sharing-mode
        agentic-ai-lab-session-policy-sibling-context-allowed?
        agentic-ai-lab-session-policy-denied-sibling-context-refs
        agentic-ai-lab-session-resource-grant-accounted?
        agentic-ai-lab-session-resource-policy-accounted?
        agentic-ai-lab-session-policy-partition-refs)

(def (agentic-ai-lab-session-validation-slot policy (key : :symbol) default)
  (with-catch
   (lambda (_failure) default)
   (lambda ()
     (.ref policy key))))

(def (agentic-ai-lab-session-validation-alist-ref (row : :list) (key : :symbol) default)
  (agentic-ai-lab-session-alist-ref row key default))

(def (agentic-ai-lab-session-validation-row-ref row (key : :symbol) default)
  (if (list? row)
    (agentic-ai-lab-session-validation-alist-ref row key default)
    (agentic-ai-lab-session-validation-slot row key default)))

;;; Boundary: callers construct explicit field pairs; this helper preserves
;;; their order without adding a second syntax layer over ordinary values.
;; : (-> (List (Pair Symbol Object)) (List (Pair Symbol Object)))
(def (agentic-ai-lab-session-policy-validation-field-rows . rows)
  rows)

(def (agentic-ai-lab-session-validation-member? value (vals : :list)) => :boolean
  (if (member value vals) #t #f))

(def (agentic-ai-lab-session-validation-reverse-onto (vals : :list) (tail : :list))
  (if (null? vals)
    tail
    (agentic-ai-lab-session-validation-reverse-onto
     (cdr vals)
     (cons (car vals) tail))))

(def (agentic-ai-lab-session-validation-granted? value (vals : :list)) => :boolean
  (if (or (agentic-ai-lab-session-validation-member? value vals)
          (agentic-ai-lab-session-validation-member? '* vals))
    #t
    #f))

(def (agentic-ai-lab-session-validation-partition/rev (predicate : :procedure)
                                                   (vals : :list)
                                                   (accepted-rev : :list)
                                                   (rejected-rev : :list))
  (cond
   ((null? vals) (list accepted-rev rejected-rev))
   ((predicate (car vals))
    (agentic-ai-lab-session-validation-partition/rev
     predicate
     (cdr vals)
     (cons (car vals) accepted-rev)
     rejected-rev))
   (else
    (agentic-ai-lab-session-validation-partition/rev
     predicate
     (cdr vals)
     accepted-rev
     (cons (car vals) rejected-rev)))))

(def (agentic-ai-lab-session-validation-partition (predicate : :procedure) (vals : :list)) => :list
  (let* ((partition
          (agentic-ai-lab-session-validation-partition/rev
           predicate
           vals
           '()
           '()))
         (accepted-values-rev (car partition))
         (rejected-values-rev (cadr partition)))
    (list (reverse accepted-values-rev)
          (reverse rejected-values-rev))))

;;; Partition selectors centralize the internal two-list protocol so receipt
;;; assembly does not repeat shape dispatch for every policy family.
(def (agentic-ai-lab-session-validation-partition-accepted (partition : :list))
  (car partition))

(def (agentic-ai-lab-session-validation-partition-rejected (partition : :list))
  (cadr partition))

(def (agentic-ai-lab-session-validation-partition/with-context/rev (predicate : :procedure)
                                                                context
                                                                (vals : :list)
                                                                (accepted-rev : :list)
                                                                (rejected-rev : :list))
  (cond
   ((null? vals) (list accepted-rev rejected-rev))
   ((predicate context (car vals))
    (agentic-ai-lab-session-validation-partition/with-context/rev
     predicate
     context
     (cdr vals)
     (cons (car vals) accepted-rev)
     rejected-rev))
   (else
    (agentic-ai-lab-session-validation-partition/with-context/rev
     predicate
     context
     (cdr vals)
     accepted-rev
     (cons (car vals) rejected-rev)))))

(def (agentic-ai-lab-session-validation-partition/with-context (predicate : :procedure) context (vals : :list)) => :list
  (let* ((partition
          (agentic-ai-lab-session-validation-partition/with-context/rev
           predicate
           context
           vals
           '()
           '()))
         (accepted-values-rev (car partition))
         (rejected-values-rev (cadr partition)))
    (list (reverse accepted-values-rev)
          (reverse rejected-values-rev))))

(def (agentic-ai-lab-session-reverse-onto (vals : :list) (tail : :list))
  (foldl cons tail vals))

;; : (-> Symbol Symbol Symbol Symbol Symbol Symbol [Alist] PooSessionToolAttempt)
(def (agentic-ai-lab-session-policy-tool-attempt attempt-id
                                          trigger-ref
                                          tool-ref
                                          action
                                          resource-ref
                                          principal-ref
                                          . maybe-metadata)
  (agentic-ai-lab-session-require "session policy attempt id must be a symbol"
                            (symbol? attempt-id)
                            attempt-id)
  (agentic-ai-lab-session-require "session policy attempt trigger must be a symbol"
                            (symbol? trigger-ref)
                            trigger-ref)
  (agentic-ai-lab-session-require "session policy attempt tool must be a symbol"
                            (symbol? tool-ref)
                            tool-ref)
  (agentic-ai-lab-session-require "session policy attempt action must be a symbol"
                            (symbol? action)
                            action)
  (agentic-ai-lab-session-require "session policy attempt resource must be a symbol"
                            (symbol? resource-ref)
                            resource-ref)
  (agentic-ai-lab-session-require "session policy attempt principal must be a symbol"
                            (symbol? principal-ref)
                            principal-ref)
  (agentic-ai-lab-session-policy-validation-field-rows
   (cons 'kind 'agentic-ai-lab.session.policy.tool-attempt)
   (cons 'schema 'agentic-ai-lab.modules.session.policy.tool-attempt.v1)
   (cons 'attempt-id attempt-id)
   (cons 'trigger-ref trigger-ref)
   (cons 'tool-ref tool-ref)
   (cons 'action action)
   (cons 'resource-ref resource-ref)
   (cons 'principal-ref principal-ref)
   (cons 'metadata (if (null? maybe-metadata)
                     '()
                     (car maybe-metadata)))
   (cons 'runtime-executed #f)))

(def (agentic-ai-lab-session-policy-tool-attempt? value) => :boolean
  (if (and (list? value)
           (eq? (agentic-ai-lab-session-validation-alist-ref value 'kind #f)
                'agentic-ai-lab.session.policy.tool-attempt))
    #t
    #f))

(def (agentic-ai-lab-session-policy-tool-attempt-id (attempt : :list))
  (agentic-ai-lab-session-validation-alist-ref attempt 'attempt-id #f))

(def (agentic-ai-lab-session-policy-tool-attempt-trigger-ref (attempt : :list))
  (agentic-ai-lab-session-validation-alist-ref attempt 'trigger-ref #f))

(def (agentic-ai-lab-session-policy-tool-attempt-tool-ref (attempt : :list))
  (agentic-ai-lab-session-validation-alist-ref attempt 'tool-ref #f))

(def (agentic-ai-lab-session-policy-tool-attempt-action (attempt : :list))
  (agentic-ai-lab-session-validation-alist-ref attempt 'action #f))

(def (agentic-ai-lab-session-policy-tool-attempt-resource-ref (attempt : :list))
  (agentic-ai-lab-session-validation-alist-ref attempt 'resource-ref #f))

(def (agentic-ai-lab-session-policy-tool-attempt-principal-ref (attempt : :list))
  (agentic-ai-lab-session-validation-alist-ref attempt 'principal-ref #f))

(def (agentic-ai-lab-session-policy-diagnostic (code : :symbol) (scope-ref : :symbol) detail)
  (agentic-ai-lab-session-policy-validation-field-rows
   (cons 'kind 'agentic-ai-lab.session.policy.diagnostic)
   (cons 'schema 'agentic-ai-lab.modules.session.policy.diagnostic.v1)
   (cons 'code code)
   (cons 'scope-ref scope-ref)
   (cons 'detail detail)
   (cons 'severity 'error)
   (cons 'runtime-executed #f)))

(def (agentic-ai-lab-session-policy-slot-value policy (key : :symbol) default)
  (agentic-ai-lab-session-validation-slot policy key default))

(def (agentic-ai-lab-session-policy-nested-slot policy (key : :symbol) default)
  (let (slots (agentic-ai-lab-session-validation-slot policy 'policy-slots '()))
    (agentic-ai-lab-session-validation-alist-ref slots key default)))

;; : (-> PooSessionPolicy [Symbol])
(def (agentic-ai-lab-session-policy-context-allowed policy)
  (agentic-ai-lab-session-policy-nested-slot policy 'allowed-session-refs '()))

;; : (-> PooSessionPolicy [Symbol])
(def (agentic-ai-lab-session-policy-history-allowed policy)
  (agentic-ai-lab-session-policy-nested-slot policy 'allowed-records '()))

;; : (-> PooSessionPolicy [Symbol])
(def (agentic-ai-lab-session-policy-channel-allowed policy)
  (agentic-ai-lab-session-policy-nested-slot policy 'channel-refs '()))

;; : (-> PooSessionPolicy [Symbol])
(def (agentic-ai-lab-session-policy-communication-targets policy)
  (agentic-ai-lab-session-policy-nested-slot policy 'target-session-refs '()))

;; : (-> PooSessionPolicy [Symbol])
(def (agentic-ai-lab-session-policy-resource-capabilities policy)
  (agentic-ai-lab-session-policy-nested-slot policy 'capability-refs '()))

;; : (-> PooSessionPolicy Object)
(def (agentic-ai-lab-session-policy-resource-accounting-owner policy)
  (agentic-ai-lab-session-policy-nested-slot policy 'accounting-owner #f))

;; : (-> PooSessionPolicy [Alist])
(def (agentic-ai-lab-session-policy-resource-grants policy)
  (agentic-ai-lab-session-policy-slot-value policy 'resource-grants '()))

;; : (-> PooSessionPolicy Symbol)
(def (agentic-ai-lab-session-policy-isolation-mode policy)
  (agentic-ai-lab-session-policy-nested-slot policy 'mode #f))

;; : (-> PooSessionPolicy Symbol)
(def (agentic-ai-lab-session-policy-isolation-sibling-context policy)
  (agentic-ai-lab-session-policy-nested-slot policy 'sibling-context 'denied))

;; : (-> PooSessionPolicy Symbol)
(def (agentic-ai-lab-session-policy-isolation-parent-write policy)
  (agentic-ai-lab-session-policy-nested-slot policy 'parent-write 'denied))

;; : (-> PooSessionPolicy Symbol)
(def (agentic-ai-lab-session-policy-isolation-peer-communication policy)
  (agentic-ai-lab-session-policy-nested-slot policy 'peer-communication 'denied))

;; : (-> PooSessionPolicy Symbol)
(def (agentic-ai-lab-session-policy-sandbox-profile-ref policy)
  (agentic-ai-lab-session-policy-nested-slot policy 'profile-ref #f))

;; : (-> PooSessionPolicy Symbol)
(def (agentic-ai-lab-session-policy-sandbox-inheritance-mode policy)
  (agentic-ai-lab-session-policy-nested-slot policy 'inheritance-mode #f))

;; : (-> PooSessionPolicy Symbol)
(def (agentic-ai-lab-session-policy-sandbox-sharing-mode policy)
  (agentic-ai-lab-session-policy-nested-slot policy 'sharing-mode #f))

(def (agentic-ai-lab-session-policy-sibling-context-allowed? isolation-policy) => :boolean
  (let (sibling-context
        (agentic-ai-lab-session-policy-isolation-sibling-context isolation-policy))
    (if (or (eq? sibling-context 'allow)
            (eq? sibling-context 'allowed)
            (eq? sibling-context 'read)
            (eq? sibling-context 'shared)
            (eq? sibling-context '*))
      #t
      #f)))

(def (agentic-ai-lab-session-policy-denied-sibling-context-refs (requested-refs : :list)
                                                           (sibling-refs : :list)
                                                           isolation-policy)
  (cond
   ((agentic-ai-lab-session-policy-sibling-context-allowed? isolation-policy) '())
   ((null? requested-refs) '())
   ((agentic-ai-lab-session-validation-member? (car requested-refs) sibling-refs)
    (cons (car requested-refs)
          (agentic-ai-lab-session-policy-denied-sibling-context-refs
           (cdr requested-refs)
           sibling-refs
           isolation-policy)))
   (else
    (agentic-ai-lab-session-policy-denied-sibling-context-refs
     (cdr requested-refs)
     sibling-refs
     isolation-policy))))

(def (agentic-ai-lab-session-resource-grant-accounted? grant) => :boolean
  (let (payload (if (and (pair? grant) (list? (cdr grant)))
                  (cdr grant)
                  grant))
    (if (and (list? payload) (assoc 'accounting payload))
      #t
      #f)))

(def (agentic-ai-lab-session-resource-policy-accounted? policy) => :boolean
  (let (resource-grants (agentic-ai-lab-session-policy-resource-grants policy))
    (if (or (null? resource-grants)
            (symbol? (agentic-ai-lab-session-policy-resource-accounting-owner policy))
            (agentic-ai-lab-session-every?
             agentic-ai-lab-session-resource-grant-accounted?
             resource-grants))
      #t
      #f)))

(def (agentic-ai-lab-session-policy-partition-refs (requested : :list) (allowed : :list)) => :list
  (agentic-ai-lab-session-validation-partition
   (lambda (value)
     (agentic-ai-lab-session-validation-granted? value allowed))
   requested))
