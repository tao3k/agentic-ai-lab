;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;;
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Boundary: orthogonal POO capabilities for qualification object families.

(export +agentic-ai-lab-versioned-capability-slots+
        +agentic-ai-lab-revision-bound-capability-slots+
        +agentic-ai-lab-owner-bound-capability-slots+
        +agentic-ai-lab-evidence-bound-capability-slots+
        +agentic-ai-lab-decision-state-capability-slots+
        agentic-ai-lab-versioned-capability-prototype
        agentic-ai-lab-revision-bound-capability-prototype
        agentic-ai-lab-owner-bound-capability-prototype
        agentic-ai-lab-evidence-bound-capability-prototype
        agentic-ai-lab-decision-state-capability-prototype
        agentic-ai-lab-versioned-capability
        agentic-ai-lab-revision-bound-capability
        agentic-ai-lab-owner-bound-capability
        agentic-ai-lab-evidence-bound-capability
        agentic-ai-lab-decision-state-capability
        agentic-ai-lab-versioned-capability-valid?
        agentic-ai-lab-revision-bound-capability-valid?
        agentic-ai-lab-owner-bound-capability-valid?
        agentic-ai-lab-evidence-bound-capability-valid?
        agentic-ai-lab-decision-state-capability-valid?
        agentic-ai-lab-qualification-capabilities-valid?
        agentic-ai-lab-qualification-capability-composition-diagnostics
        agentic-ai-lab-qualification-capability-composition-assert!)

(import (only-in :clan/poo/object .ref .slot? object?)
        :tao3k/yuanxu/object/role-syntax
        (only-in :std/list/list fold fold-right))

(def +agentic-ai-lab-versioned-capability-slots+ '(schema-id schema-version))
(def +agentic-ai-lab-revision-bound-capability-slots+ '(source-revision))
(def +agentic-ai-lab-owner-bound-capability-slots+ '(owner-artifacts))
(def +agentic-ai-lab-evidence-bound-capability-slots+
  '(symbol-receipt version-receipt legacy-guards external-blocker))
(def +agentic-ai-lab-decision-state-capability-slots+
  '(decision-required? abi-v1-frozen? deletion-authorized? ready?))

(def agentic-ai-lab-versioned-capability-prototype
  (poo-core-role-object
   (slots ((qualification/versioned? #t)
           (schema-id #f)
           (schema-version #f)))
   (supers)))

(def agentic-ai-lab-revision-bound-capability-prototype
  (poo-core-role-object
   (slots ((qualification/revision-bound? #t)
           (source-revision #f)))
   (supers)))

(def agentic-ai-lab-owner-bound-capability-prototype
  (poo-core-role-object
   (slots ((qualification/owner-bound? #t)
           (owner-artifacts '())))
   (supers)))

(def agentic-ai-lab-evidence-bound-capability-prototype
  (poo-core-role-object
   (slots ((qualification/evidence-bound? #t)
           (symbol-receipt #f)
           (version-receipt #f)
           (legacy-guards '())
           (external-blocker #f)))
   (supers)))

(def agentic-ai-lab-decision-state-capability-prototype
  (poo-core-role-object
   (slots ((qualification/decision-state? #t)
           (decision-required? #t)
           (abi-v1-frozen? #f)
           (deletion-authorized? #f)
           (ready? #f)))
   (supers)))

(def (agentic-ai-lab-versioned-capability schema-id-value schema-version-value)
  (poo-core-role-object
   (slots ((schema-id schema-id-value)
           (schema-version schema-version-value)))
   (supers agentic-ai-lab-versioned-capability-prototype)))

(def (agentic-ai-lab-revision-bound-capability source-revision-value)
  (poo-core-role-object
   (slots ((source-revision source-revision-value)))
   (supers agentic-ai-lab-revision-bound-capability-prototype)))

(def (agentic-ai-lab-owner-bound-capability owner-artifacts-value)
  (poo-core-role-object
   (slots ((owner-artifacts owner-artifacts-value)))
   (supers agentic-ai-lab-owner-bound-capability-prototype)))

(def (agentic-ai-lab-evidence-bound-capability symbol-receipt-value
                                         version-receipt-value
                                         legacy-guards-value
                                         external-blocker-value)
  (poo-core-role-object
   (slots ((symbol-receipt symbol-receipt-value)
           (version-receipt version-receipt-value)
           (legacy-guards legacy-guards-value)
           (external-blocker external-blocker-value)))
   (supers agentic-ai-lab-evidence-bound-capability-prototype)))

(def (agentic-ai-lab-decision-state-capability decision-required-value?
                                         abi-v1-frozen-value?
                                         deletion-authorized-value?
                                         ready-value?)
  (poo-core-role-object
   (slots ((decision-required? decision-required-value?)
           (abi-v1-frozen? abi-v1-frozen-value?)
           (deletion-authorized? deletion-authorized-value?)
           (ready? ready-value?)))
   (supers agentic-ai-lab-decision-state-capability-prototype)))

(def (qualification-capability-slot/default value (slot : :symbol) default)
  (if (and (object? value) (.slot? value slot))
    (.ref value slot)
    default))

(def (agentic-ai-lab-versioned-capability-valid? value) => :boolean
  (if (and (qualification-capability-slot/default
            value 'qualification/versioned? #f)
           (let ((schema-id
                  (qualification-capability-slot/default value 'schema-id #f))
                 (schema-version
                  (qualification-capability-slot/default value 'schema-version #f)))
             (and (or (symbol? schema-id) (string? schema-id))
                  (exact-integer? schema-version)
                  (> schema-version 0))))
    #t
    #f))

(def (agentic-ai-lab-revision-bound-capability-valid? value) => :boolean
  (if (and (qualification-capability-slot/default
            value 'qualification/revision-bound? #f)
           (let (revision
                 (qualification-capability-slot/default
                  value 'source-revision #f))
             (and (string? revision) (> (string-length revision) 0))))
    #t
    #f))

(def (agentic-ai-lab-owner-bound-capability-valid? value) => :boolean
  (if (and (qualification-capability-slot/default
            value 'qualification/owner-bound? #f)
           (let (owners
                 (qualification-capability-slot/default
                  value 'owner-artifacts #f))
             (and (list? owners) (pair? owners))))
    #t
    #f))

(def (agentic-ai-lab-evidence-bound-capability-valid? value) => :boolean
  (if (and (qualification-capability-slot/default
            value 'qualification/evidence-bound? #f)
           (qualification-capability-slot/default value 'symbol-receipt #f)
           (qualification-capability-slot/default value 'version-receipt #f)
           (list? (qualification-capability-slot/default
                   value 'legacy-guards #f))
           (qualification-capability-slot/default value 'external-blocker #f))
    #t
    #f))

(def (agentic-ai-lab-decision-state-capability-valid? value) => :boolean
  (if (and (qualification-capability-slot/default
            value 'qualification/decision-state? #f)
           (boolean? (qualification-capability-slot/default
                      value 'decision-required? 'missing))
           (boolean? (qualification-capability-slot/default
                      value 'abi-v1-frozen? 'missing))
           (boolean? (qualification-capability-slot/default
                      value 'deletion-authorized? 'missing))
           (boolean? (qualification-capability-slot/default
                      value 'ready? 'missing)))
    #t
    #f))

(def (agentic-ai-lab-qualification-capabilities-valid? value (validators : :list)) => :boolean
  (if (andmap (lambda (validator) (validator value)) validators)
    #t
    #f))

(def (agentic-ai-lab-qualification-capability-composition-diagnostics (descriptors : :list))
  (let loop ((rest descriptors) (ids '()) (owned '()) (diagnostics '()))
    (if (null? rest)
        (reverse diagnostics)
        (let* ((descriptor (car rest))
               (id (car descriptor))
               (slots (cdr descriptor))
               (duplicate-id? (memq id ids))
               (collisions
                (filter (lambda (slot) (memq slot owned)) slots))
               (diagnostics
                (fold-right
                 (lambda (slot out)
                   (cons (list 'slot-owner-conflict slot) out))
                 diagnostics
                 collisions))
               (diagnostics
                (if duplicate-id?
                  (cons (list 'duplicate-capability id) diagnostics)
                  diagnostics)))
          (loop (cdr rest)
                (cons id ids)
                (fold cons owned slots)
                diagnostics)))))

(def (agentic-ai-lab-qualification-capability-composition-assert! (descriptors : :list)) => :boolean
  (let (diagnostics
        (agentic-ai-lab-qualification-capability-composition-diagnostics descriptors))
    (unless (null? diagnostics)
      (error "invalid qualification capability composition" diagnostics))
    #t))
