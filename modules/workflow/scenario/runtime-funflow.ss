;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;;
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Boundary: runtime-facing projection for user-interface module fragments.
;;; Invariant: runtime adapters load user fragments through the same
;;; `use-module` surface; module-specific projection remains behind this
;;; Funflow module boundary.

(import (only-in :clan/poo/object .all-slots .ref .slot? object? object<-alist)
        (only-in :tao3k/yuanxu/module-system/selection/objects
                 yuanxu-user-module-selection-flags
                 yuanxu-user-module-selection-key)
        (only-in :clan/poo/type element?)
        (only-in :tao3k/agentic-ai-lab/modules/funflow/scenario Scenario)
        (only-in :tao3k/agentic-ai-lab/modules/funflow/graph-projection
                 funflow-plan
                 yuanxu-funflow-plan->runtime-projection))

(export agentic-ai-lab-runtime-load-projection
        agentic-ai-lab-runtime-load-write!)

(def (agentic-ai-lab-runtime-load-flag-ref flags key)
  (using ((flags :- :list) (key : :symbol))
    (cond
   ((null? flags) #f)
   ((and (pair? (car flags))
         (eq? (caar flags) key))
    (cdar flags))
   (else
    (agentic-ai-lab-runtime-load-flag-ref (cdr flags) key)))))

(def (agentic-ai-lab-runtime-load-first-selection selections)
  (if (pair? selections)
    (car selections)
    (error "runtime load expected use-module selection list" selections)))

(def (agentic-ai-lab-runtime-load-composition? value) => :boolean
  (if (and (object? value)
           (.slot? value 'kind)
           (element? Scenario value))
    #t
    #f))

(def (agentic-ai-lab-runtime-load-funflow-profile? profile) => :boolean
  (if (and (object? profile)
           (.slot? profile 'module)
           (eq? (.ref profile 'module) 'funflow))
    #t
    #f))

(def (agentic-ai-lab-runtime-load-has-funflow-profile? profiles)
  (using (profiles :- :list)
    (cond
   ((null? profiles) #f)
   ((agentic-ai-lab-runtime-load-funflow-profile? (car profiles)) #t)
   (else
    (agentic-ai-lab-runtime-load-has-funflow-profile? (cdr profiles))))))

(def (agentic-ai-lab-runtime-load-stage-step-names stage)
  (if (and (object? stage) (.slot? stage 'steps))
    (.all-slots (.ref stage 'steps))
    '()))

(def (agentic-ai-lab-runtime-load-composition-step-names stage-space)
  (using (stage-space :~ object?)
    (apply append
         (map (lambda (stage-name)
                (agentic-ai-lab-runtime-load-stage-step-names
                 (.ref stage-space stage-name)))
              (.all-slots stage-space)))))

(def (agentic-ai-lab-runtime-load-node-row node)
  (using (node : :symbol)
    (list (cons 'name node)
        (cons 'kind 'funflow-step)
        (cons 'runtime-executed #f))))

(def (agentic-ai-lab-runtime-load-node-rows nodes)
  (using (nodes :- :list)
    (cond
   ((null? nodes) '())
   (else
    (cons (agentic-ai-lab-runtime-load-node-row (car nodes))
          (agentic-ai-lab-runtime-load-node-rows (cdr nodes)))))))

(def (agentic-ai-lab-runtime-load-edge-row edge)
  (if (and (pair? edge)
           (pair? (cdr edge))
           (null? (cddr edge))
           (symbol? (car edge))
           (symbol? (cadr edge)))
    (list (cons 'kind 'agentic-ai-lab.funflow.dag-edge)
          (cons 'from (car edge))
          (cons 'to (cadr edge))
          (cons 'runtime-executed #f))
    (error "runtime load expected edge payload shaped as (from to)" edge)))

(def (agentic-ai-lab-runtime-load-edge-rows edges)
  (using (edges :- :list)
    (cond
   ((null? edges) '())
   (else
    (cons (agentic-ai-lab-runtime-load-edge-row (car edges))
          (agentic-ai-lab-runtime-load-edge-rows (cdr edges)))))))

(def (agentic-ai-lab-runtime-load-stage-edge-rows stage)
  (if (and (object? stage) (.slot? stage 'edges))
    (agentic-ai-lab-runtime-load-edge-rows
     (map (lambda (edge-name) (.ref (.ref stage 'edges) edge-name))
          (.all-slots (.ref stage 'edges))))
    '()))

(def (agentic-ai-lab-runtime-load-composition-edge-rows stage-space)
  (using (stage-space :~ object?)
    (apply append
         (map (lambda (stage-name)
                (agentic-ai-lab-runtime-load-stage-edge-rows
                 (.ref stage-space stage-name)))
              (.all-slots stage-space)))))

(def (agentic-ai-lab-runtime-load-source-map-row composition-name stage-name step-name)
  (using ((composition-name : :symbol) (stage-name : :symbol) (step-name : :symbol))
    (list (cons 'stage step-name)
        (cons 'source 'user-composition-funflow)
        (cons 'path
              (list 'user-composition 'funflow composition-name stage-name step-name)))))

(def (agentic-ai-lab-runtime-load-source-map-stage-rows composition-name stage-name nodes)
  (using ((composition-name : :symbol) (stage-name : :symbol) (nodes :- :list))
    (cond
   ((null? nodes) '())
   (else
    (cons (agentic-ai-lab-runtime-load-source-map-row
           composition-name
           stage-name
           (car nodes))
          (agentic-ai-lab-runtime-load-source-map-stage-rows
           composition-name
           stage-name
           (cdr nodes)))))))

(def (agentic-ai-lab-runtime-load-stage-source-map-rows composition stage-name stage)
  (using ((composition :~ object?) (stage-name : :symbol))
    (agentic-ai-lab-runtime-load-source-map-stage-rows
   (.ref composition 'name)
   stage-name
   (agentic-ai-lab-runtime-load-stage-step-names stage))))

(def (agentic-ai-lab-runtime-load-composition-source-map-rows composition stage-space)
  (using ((composition :~ object?) (stage-space :~ object?))
    (apply append
         (map (lambda (stage-name)
                (agentic-ai-lab-runtime-load-stage-source-map-rows
                 composition stage-name (.ref stage-space stage-name)))
              (.all-slots stage-space)))))

(def (agentic-ai-lab-runtime-load-composition->funflow-plan composition)
  (using (composition :~ object?)
    (let* ((profiles (.ref composition 'profiles))
         (_funflow-profile
          (if (agentic-ai-lab-runtime-load-has-funflow-profile? profiles)
            #t
            (error "runtime load expected a composed funflow profile"
                   profiles)))
         (stages (.ref composition 'stages))
         (nodes (agentic-ai-lab-runtime-load-composition-step-names stages))
         (edge-rows (agentic-ai-lab-runtime-load-composition-edge-rows stages))
         (source-map
          (agentic-ai-lab-runtime-load-composition-source-map-rows composition
                                                            stages)))
    (object<-alist
     (list
      (cons 'kind (.ref funflow-plan 'kind))
      (cons 'schema 'yuanxu.modules.funflow.plan.v1)
      (cons 'name (.ref composition 'name))
      (cons 'version 1)
      (cons 'origin 'user-composition-funflow)
      (cons 'normalized-flow (.ref composition 'name))
      (cons 'node-table
            (list->vector (agentic-ai-lab-runtime-load-node-rows nodes)))
      (cons 'edge-table (list->vector edge-rows))
      (cons 'policy-table
            (vector
             (list (cons 'policy-family 'funflow)
                   (cons 'profiles
                         (map (lambda (profile) (.ref profile 'name))
                              profiles)))))
      (cons 'effect-table '#())
      (cons 'runtime-contract 'yuanxu.anyio.v1)
      (cons 'source-map source-map)
      (cons 'diagnostics '())
      (cons 'valid? #t)
      (cons 'runtime-owner "python-anyio")
      (cons 'runtime-executed #f))))))

(def (agentic-ai-lab-runtime-load-composition-projection composition)
  (using (composition :~ object?)
    (yuanxu-funflow-plan->runtime-projection
   (agentic-ai-lab-runtime-load-composition->funflow-plan composition))))

(def (agentic-ai-lab-runtime-load-selection-projection selections)
  (let* ((selection (agentic-ai-lab-runtime-load-first-selection selections))
         (key (yuanxu-user-module-selection-key selection))
         (flags (yuanxu-user-module-selection-flags selection))
         (funflow-plan (agentic-ai-lab-runtime-load-flag-ref flags ':funflow-plan)))
    (cond
     (funflow-plan
      (yuanxu-funflow-plan->runtime-projection funflow-plan))
     (else
      (error "runtime load does not have a projection for module" key)))))

(def (agentic-ai-lab-runtime-load-projection value)
  (cond
   ((agentic-ai-lab-runtime-load-composition? value)
    (agentic-ai-lab-runtime-load-composition-projection value))
   (else
    (agentic-ai-lab-runtime-load-selection-projection value))))

(def (agentic-ai-lab-runtime-load-write! selections)
  (write (agentic-ai-lab-runtime-load-projection selections))
  (newline))
