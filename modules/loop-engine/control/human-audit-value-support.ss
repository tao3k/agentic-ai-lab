;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;;
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Boundary: pure value-shape predicates shared by human-audit validation.

(export loop-human-audit-alist-ref
        loop-human-audit-member?
        loop-human-audit-alist?
        loop-human-audit-list-of?
        loop-human-audit-state-fact-list?
        loop-human-audit-governor-contract?)

;;; Boundary: loop human audit alist ref is the policy-visible edge for loop
;;; behavior, keeping validation, lookup, or projection responsibilities
;;; centralized for callers.
(def (loop-human-audit-alist-ref (alist : :list) (key : :symbol) default)
  (cond
   ((assoc key alist) => cdr)
   (else default)))

;; | LoopHumanAuditDecisionCandidate = Symbol
(def (loop-human-audit-member? value (vals : :list)) => :boolean
  (cond
   ((null? vals) #f)
   ((equal? value (car vals)) #t)
   (else
    (loop-human-audit-member? value (cdr vals)))))

;; loop-human-audit-alist?
;;   | doc m%
;;       Recognize proper alist values used by audit review projections.
;;       # Examples
;;       (loop-human-audit-alist? '((mode . review-loop)))
;;       # Result
;;       #t for proper association lists.
;;     %
(def (loop-human-audit-alist? value) => :boolean
  (if (and (list? value) (andmap pair? value)) #t #f))

;; loop-human-audit-list-of?
;;   | doc m%
;;       Recognize proper human-audit lists whose elements satisfy a predicate.
;;       # Examples
;;       (loop-human-audit-list-of? symbol? '(pending approved))
;;       # Result
;;       #t when every element satisfies the supplied predicate.
;;     %
(def (loop-human-audit-list-of? (predicate : :procedure) vals) => :boolean
  (if (and (list? vals) (andmap predicate vals)) #t #f))

(def (loop-human-audit-state-fact-list? value) => :boolean
  (loop-human-audit-list-of? loop-human-audit-alist? value))

(def (loop-human-audit-governor-contract? value) => :boolean
  (if (or (not value)
          (loop-human-audit-alist? value))
    #t #f))
