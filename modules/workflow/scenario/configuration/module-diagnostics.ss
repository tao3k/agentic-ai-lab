;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;;
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Boundary: non-mutating module diagnostics within Observability.
;;; Invariant: diagnostics never change activation behavior.

(import (only-in :std/list/list append-map)
        :tao3k/agentic-ai-lab/modules/funflow/control-plane/task
        :tao3k/agentic-ai-lab/modules/funflow/control-plane/flow
        :tao3k/agentic-ai-lab/modules/module-authoring/module-descriptor
        (only-in :tao3k/yuanxu/utilities/functional
                 yuanxu-stable-duplicates)
        (rename-in :tao3k/yuanxu/module-system/observability/diagnostics
          (make-yuanxu-module-diagnostic make-agentic-ai-lab-module-diagnostic)
          (make-yuanxu-module-doctor-report make-agentic-ai-lab-module-doctor-report))
        :tao3k/yuanxu/utilities/final-projection-syntax)

(export yuanxu-module-diagnostic-prototype
        make-agentic-ai-lab-module-diagnostic
        yuanxu-module-diagnostic?
        yuanxu-module-diagnostic-severity
        yuanxu-module-diagnostic-code
        yuanxu-module-diagnostic-target
        yuanxu-module-diagnostic-detail
        agentic-ai-lab-module-diagnostic->alist
        agentic-ai-lab-module-diagnostics
        yuanxu-module-diagnostics-status
        yuanxu-module-doctor-report-prototype
        make-agentic-ai-lab-module-doctor-report
        yuanxu-module-doctor-report?
        yuanxu-module-doctor-report-modules
        yuanxu-module-doctor-report-status
        yuanxu-module-doctor-report-diagnostics
        agentic-ai-lab-module-doctor
        agentic-ai-lab-module-doctor/closed
        yuanxu-module-doctor-ok?
        agentic-ai-lab-module-doctor-report->alist)

;; : (-> PooModuleDiagnostic Alist)
(defpoo-final-projection
  agentic-ai-lab-module-diagnostic->alist (diagnostic)
  (bindings ())
  (fields ((severity (yuanxu-module-diagnostic-severity diagnostic))
           (code (yuanxu-module-diagnostic-code diagnostic))
           (target (yuanxu-module-diagnostic-target diagnostic))
           (detail (yuanxu-module-diagnostic-detail diagnostic)))))

;;; Boundary: duplicate computation preserves first duplicate owner order.
;;; Intent: doctor remains responsive when downstream overlays repeat template option keys.
(def (agentic-ai-lab-module-duplicate-symbols vals)
  (using (vals : :list)
    (yuanxu-stable-duplicates vals)))

;;; Boundary: task diagnostic projection ignores task payloads.
(def (agentic-ai-lab-module-task-family-names/rev tasks names-rev)
  (using ((tasks :- :list) (names-rev :- :list))
    (if (null? tasks)
    names-rev
    (agentic-ai-lab-module-task-family-names/rev
     (cdr tasks)
     (cons (task-family-name (car tasks)) names-rev)))))

(def (agentic-ai-lab-module-task-family-names modules)
  (using (modules : :list)
    (reverse
   (agentic-ai-lab-module-task-family-names/rev
    (agentic-ai-lab-module-all-task-descriptors modules)
    '()))))

;;; Boundary: flow diagnostic projection ignores flow payloads.
(def (agentic-ai-lab-module-flow-declaration-kinds/rev flows kinds-rev)
  (using ((flows :- :list) (kinds-rev :- :list))
    (if (null? flows)
    kinds-rev
    (agentic-ai-lab-module-flow-declaration-kinds/rev
     (cdr flows)
     (cons (flow-declaration-kind (car flows)) kinds-rev)))))

(def (agentic-ai-lab-module-flow-declaration-kinds modules)
  (using (modules : :list)
    (reverse
   (agentic-ai-lab-module-flow-declaration-kinds/rev
    (agentic-ai-lab-module-all-flow-descriptors modules)
    '()))))

;;; Boundary: option diagnostic projection ignores option values.
(def (agentic-ai-lab-module-all-option-keys modules)
  (using (modules : :list)
    (append-map agentic-ai-lab-module-option-names modules)))

;;; Boundary: duplicate detail shape is shared across task/flow/option diagnostics.
(def (agentic-ai-lab-module-duplicate-detail/rev key duplicates details-rev)
  (using ((key : :symbol) (duplicates :- :list) (details-rev :- :list))
    (if (null? duplicates)
    details-rev
    (agentic-ai-lab-module-duplicate-detail/rev
     key
     (cdr duplicates)
     (cons (list (cons key (car duplicates))) details-rev)))))

(def (agentic-ai-lab-module-duplicate-detail key duplicates)
  (using ((key : :symbol) (duplicates : :list))
    (reverse (agentic-ai-lab-module-duplicate-detail/rev key duplicates '()))))

;;; Boundary: empty details suppress diagnostics instead of emitting noise.
(def (agentic-ai-lab-module-diagnostic-if-present severity code target detail)
  (using ((severity : :symbol) (code : :symbol) (target : :symbol) (detail : :list))
    (if (null? detail)
    '()
    (list (make-agentic-ai-lab-module-diagnostic severity code target detail)))))

;;; Boundary: missing import diagnostics reuse activation validation facts.
(def (agentic-ai-lab-module-missing-import-diagnostics modules)
  (using (modules : :list)
    (agentic-ai-lab-module-diagnostic-if-present
   'error
   'missing-module-imports
   'imports
   (agentic-ai-lab-module-missing-imports/closed modules))))

;;; Boundary: duplicate task names remain warnings in this slice.
(def (agentic-ai-lab-module-duplicate-task-diagnostics modules)
  (using (modules : :list)
    (agentic-ai-lab-module-diagnostic-if-present
   'warning
   'duplicate-task-family
   'task-registry
   (agentic-ai-lab-module-duplicate-detail
    'task-family
    (agentic-ai-lab-module-duplicate-symbols
     (agentic-ai-lab-module-task-family-names modules))))))

;;; Boundary: duplicate flow kinds remain warnings in this slice.
(def (agentic-ai-lab-module-duplicate-flow-diagnostics modules)
  (using (modules : :list)
    (agentic-ai-lab-module-diagnostic-if-present
   'warning
   'duplicate-flow-declaration
   'flow-registry
   (agentic-ai-lab-module-duplicate-detail
    'flow-kind
    (agentic-ai-lab-module-duplicate-symbols
     (agentic-ai-lab-module-flow-declaration-kinds modules))))))

;;; Boundary: duplicate option keys remain warnings in this slice.
(def (agentic-ai-lab-module-duplicate-option-diagnostics modules)
  (using (modules : :list)
    (agentic-ai-lab-module-diagnostic-if-present
   'warning
   'duplicate-module-option
   'options
   (agentic-ai-lab-module-duplicate-detail
    'option
    (agentic-ai-lab-module-duplicate-symbols
     (agentic-ai-lab-module-all-option-keys modules))))))

;;; Boundary: empty modules are visible as diagnostics, not activation blockers.
(def (agentic-ai-lab-module-empty-contribution? module) => :boolean
  (if (and (null? (agentic-ai-lab-module-task-descriptors module))
           (null? (agentic-ai-lab-module-flow-descriptors module)))
    #t
    #f))

;;; Boundary: empty-contribution remains warning-only until loader semantics exist.
(def (agentic-ai-lab-module-empty-contribution-detail modules)
  (using (modules :- :list)
    (cond
   ((null? modules) '())
   ((agentic-ai-lab-module-empty-contribution? (car modules))
    (cons (list (cons 'module (agentic-ai-lab-module-name (car modules))))
          (agentic-ai-lab-module-empty-contribution-detail (cdr modules))))
   (else
    (agentic-ai-lab-module-empty-contribution-detail (cdr modules))))))

;;; Boundary: empty contribution diagnostics are warning-only.
(def (agentic-ai-lab-module-empty-contribution-diagnostics modules)
  (using (modules : :list)
    (agentic-ai-lab-module-diagnostic-if-present
   'warning
   'empty-module-contribution
   'module
   (agentic-ai-lab-module-empty-contribution-detail modules))))

;;; Boundary: doctor runs over closure so inline imports are visible.
(def (agentic-ai-lab-module-diagnostics (modules : :list))
  (agentic-ai-lab-module-diagnostics/closed (agentic-ai-lab-module-closure modules)))

(def (agentic-ai-lab-module-diagnostics/closed closed-modules)
  (using (closed-modules : :list)
    (append (agentic-ai-lab-module-missing-import-diagnostics closed-modules)
          (agentic-ai-lab-module-duplicate-task-diagnostics closed-modules)
          (agentic-ai-lab-module-duplicate-flow-diagnostics closed-modules)
          (agentic-ai-lab-module-duplicate-option-diagnostics closed-modules)
          (agentic-ai-lab-module-empty-contribution-diagnostics closed-modules))))

;;; Boundary: doctor reports summarize closure health without activation.
(def (agentic-ai-lab-module-doctor (modules : :list))
  (agentic-ai-lab-module-doctor/closed (agentic-ai-lab-module-closure modules)))

(def (agentic-ai-lab-module-doctor/closed (closed-modules : :list))
  (let (diagnostics (agentic-ai-lab-module-diagnostics/closed closed-modules))
    (make-agentic-ai-lab-module-doctor-report
     (agentic-ai-lab-module-names closed-modules)
     (yuanxu-module-diagnostics-status diagnostics)
     diagnostics)))

;;; Boundary: alist conversion is reserved for CLI/agent presentation edges.
;; : (-> PooModuleDoctorReport Alist)
(defpoo-final-projection
  agentic-ai-lab-module-doctor-report->alist (report)
  (bindings ((diagnostics
              (map agentic-ai-lab-module-diagnostic->alist
                   (yuanxu-module-doctor-report-diagnostics report)))))
  (fields ((modules (yuanxu-module-doctor-report-modules report))
           (status (yuanxu-module-doctor-report-status report))
           (diagnostics diagnostics))))
