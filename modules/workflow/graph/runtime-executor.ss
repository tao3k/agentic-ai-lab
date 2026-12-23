;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;;
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Boundary: pure graph runtime receipts for proof-backed UI cases.
;;; Invariant: this executor records graph semantics; it never calls tools/models.

(import (only-in :clan/poo/object .o .ref object? object<-alist)
        :tao3k/yuanxu/graph/types-core)

(export agentic-ai-lab-graph-runtime-receipt-record +agentic-ai-lab-graph-branch-choice-kind+
        +agentic-ai-lab-graph-runtime-policy-kind+
        +agentic-ai-lab-graph-runtime-receipt-kind+
        agentic-ai-lab-graph-runtime-lean-fact-keys
        agentic-ai-lab-graph-branch-choice
        agentic-ai-lab-graph-branch-choice?
        agentic-ai-lab-graph-runtime-policy
        agentic-ai-lab-graph-runtime-policy?
        agentic-ai-lab-graph-runtime-receipt?
        agentic-ai-lab-graph-runtime-receipt-ref
        agentic-ai-lab-graph-runtime-execute
        agentic-ai-lab-graph-runtime-receipt->lean-facts
        agentic-ai-lab-graph-runtime-receipt->lean-module
        agentic-ai-lab-graph-runtime-lean-fact-contract-complete?)

;; : Symbol
(def +agentic-ai-lab-graph-branch-choice-kind+
  'agentic-ai-lab.graph.branch-choice.v1)

;; : Symbol
(def +agentic-ai-lab-graph-runtime-policy-kind+
  'agentic-ai-lab.graph.runtime-policy.v1)

;; : Symbol
(def +agentic-ai-lab-graph-runtime-receipt-kind+
  'agentic-ai-lab.graph.runtime-receipt.v1)

(defstruct agentic-ai-lab-graph-runtime-receipt-record
  (kind
   schema
   graph-id
   policy-name
   entry-id
   finish-id
   trace
   fuel-before
   fuel-after
   current-id
   finished
   loop-fuel-contained
   handoff-reached
   sandbox-scope-contained
   tool-permissions-contained
   checkpoint-persisted
   human-approval-required
   human-approved
   human-approval-sound
   subagents-parented
   diagnostics
   runtime-executed)
  transparent: #t
  final: #t)

(def (agentic-ai-lab-graph-runtime-receipt-ref receipt (key : :symbol))
  (if (agentic-ai-lab-graph-runtime-receipt-record? receipt)
    (using ((receipt :- agentic-ai-lab-graph-runtime-receipt-record))
      (case key
        ((kind) receipt.kind)
        ((schema) receipt.schema)
        ((graph-id) receipt.graph-id)
        ((policy-name) receipt.policy-name)
        ((entry-id) receipt.entry-id)
        ((finish-id) receipt.finish-id)
        ((trace) receipt.trace)
        ((fuel-before) receipt.fuel-before)
        ((fuel-after) receipt.fuel-after)
        ((current-id) receipt.current-id)
        ((finished) receipt.finished)
        ((loop-fuel-contained) receipt.loop-fuel-contained)
        ((handoff-reached) receipt.handoff-reached)
        ((sandbox-scope-contained) receipt.sandbox-scope-contained)
        ((tool-permissions-contained) receipt.tool-permissions-contained)
        ((checkpoint-persisted) receipt.checkpoint-persisted)
        ((human-approval-required) receipt.human-approval-required)
        ((human-approved) receipt.human-approved)
        ((human-approval-sound) receipt.human-approval-sound)
        ((subagents-parented) receipt.subagents-parented)
        ((diagnostics) receipt.diagnostics)
        ((runtime-executed) receipt.runtime-executed)
        (else #f)))
    (.ref receipt key)))

;; : [Symbol]
(def agentic-ai-lab-graph-runtime-lean-fact-keys
  '(graph.runtime/executed
    graph.runtime/finished
    graph.runtime/loop-fuel-contained
    graph.runtime/handoff-reached
    graph.runtime/sandbox-scope-contained
    graph.runtime/tool-permissions-contained
    graph.runtime/checkpoint-persisted
    graph.runtime/human-approval-sound
    graph.runtime/subagents-parented
    graph.runtime/diagnostics-empty
    graph.runtime/reusable-production-case))

(def (agentic-ai-lab-graph-branch-choice from to)
  (let ((from-value from)
        (to-value to))
    (.o (kind +agentic-ai-lab-graph-branch-choice-kind+)
        (from from-value)
        (to to-value))))

(def (agentic-ai-lab-graph-branch-choice? value) => :boolean
  (if (and (object? value)
           (eq? (.ref value 'kind)
                +agentic-ai-lab-graph-branch-choice-kind+))
    #t
    #f))

(def (agentic-ai-lab-graph-runtime-policy (name : :symbol)
                                    entry-id
                                    finish-id
                                    (branch-choices : :list)
                                    (fuel : :fixnum)
                                    (sandbox-scope-contained? : :boolean)
                                    (tool-permissions-contained? : :boolean)
                                    (checkpoint-persisted? : :boolean)
                                    (human-approval-required? : :boolean)
                                    (human-approved? : :boolean)
                                    (subagents-parented? : :boolean)
                                    (handoff-required? : :boolean))
  (let ((name-value name)
        (entry-id-value entry-id)
        (finish-id-value finish-id)
        (branch-choices-value branch-choices)
        (fuel-value fuel)
        (sandbox-scope-contained-value sandbox-scope-contained?)
        (tool-permissions-contained-value tool-permissions-contained?)
        (checkpoint-persisted-value checkpoint-persisted?)
        (human-approval-required-value human-approval-required?)
        (human-approved-value human-approved?)
        (subagents-parented-value subagents-parented?)
        (handoff-required-value handoff-required?))
    (object<-alist
     (list
      (cons 'kind +agentic-ai-lab-graph-runtime-policy-kind+)
      (cons 'name name-value)
      (cons 'entry-id entry-id-value)
      (cons 'finish-id finish-id-value)
      (cons 'branch-choices branch-choices-value)
      (cons 'fuel fuel-value)
      (cons 'sandbox-scope-contained sandbox-scope-contained-value)
      (cons 'tool-permissions-contained tool-permissions-contained-value)
      (cons 'checkpoint-persisted checkpoint-persisted-value)
      (cons 'human-approval-required human-approval-required-value)
      (cons 'human-approved human-approved-value)
      (cons 'subagents-parented subagents-parented-value)
      (cons 'handoff-required handoff-required-value)))))

(def (agentic-ai-lab-graph-runtime-policy? value) => :boolean
  (if (and (object? value)
           (eq? (.ref value 'kind)
                +agentic-ai-lab-graph-runtime-policy-kind+))
    #t
    #f))

(def (agentic-ai-lab-graph-runtime-receipt? value) => :boolean
  (if (or (agentic-ai-lab-graph-runtime-receipt-record? value)
          (and (object? value)
               (eq? (.ref value 'kind)
                    +agentic-ai-lab-graph-runtime-receipt-kind+)))
    #t
    #f))

(def (agentic-ai-lab-graph-runtime-execute graph-value (policy :~ object?))
  (let* ((fuel (.ref policy 'fuel))
         (max-steps (+ 1 (* (+ fuel 1)
                            (+ 1 (length (yuanxu-graph-edges graph-value)))))))
    (runtime-walk graph-value
                  policy
                  (.ref policy 'entry-id)
                  (.ref policy 'branch-choices)
                  fuel
                  (list (.ref policy 'entry-id))
                  0
                  max-steps
                  '())))

(def (runtime-walk graph-value policy current-id branch-choices fuel trace-rev step-count max-steps diagnostics-rev)
  (using ((policy :~ object?) (branch-choices :- :list) (fuel : :fixnum) (trace-rev :- :list) (step-count : :fixnum) (max-steps : :fixnum) (diagnostics-rev :- :list))
    (cond
   ((> step-count max-steps)
    (runtime-receipt graph-value
                     policy
                     (reverse trace-rev)
                     fuel
                     current-id
                     #f
                     (reverse
                      (cons (cons 'max-steps-exceeded max-steps)
                            diagnostics-rev))))
   ((equal? current-id (.ref policy 'finish-id))
    (runtime-receipt graph-value
                     policy
                     (reverse trace-rev)
                     fuel
                     current-id
                     #t
                     (reverse diagnostics-rev)))
   (else
    (let* ((selection
            (runtime-select-edge current-id
                                 (yuanxu-graph-edges graph-value)
                                 branch-choices))
           (edge (car selection))
           (branch-choices* (cadr selection))
           (diagnostic (caddr selection)))
      (cond
       (diagnostic
        (runtime-receipt graph-value
                         policy
                         (reverse trace-rev)
                         fuel
                         current-id
                         #f
                         (reverse (cons diagnostic diagnostics-rev))))
       ((and (runtime-loop-edge? edge)
             (= fuel 0))
        (runtime-receipt graph-value
                         policy
                         (reverse trace-rev)
                         fuel
                         current-id
                         #f
                         (reverse
                          (cons (cons 'fuel-exhausted current-id)
                                diagnostics-rev))))
       (else
        (let* ((next-id (yuanxu-graph-edge-to edge))
               (fuel* (if (runtime-loop-edge? edge)
                        (- fuel 1)
                        fuel)))
          (runtime-walk graph-value
                        policy
                        next-id
                        branch-choices*
                        fuel*
                        (cons next-id trace-rev)
                        (+ step-count 1)
                        max-steps
                        diagnostics-rev)))))))))

(def (runtime-select-edge current-id edges branch-choices)
  (using ((edges : :list) (branch-choices : :list))
    (let* ((outgoing (runtime-outgoing-edges current-id edges))
         (choice-result
          (runtime-next-branch-choice current-id branch-choices))
         (choice (car choice-result))
         (branch-choices* (cadr choice-result)))
    (cond
     ((null? outgoing)
      (list #f branch-choices (cons 'dead-end current-id)))
     (choice
      (let ((edge (runtime-edge-to (agentic-ai-lab-graph-branch-choice-to choice)
                                   outgoing)))
        (if edge
          (list edge branch-choices* #f)
          (list #f branch-choices*
                (cons 'missing-branch-target
                      (agentic-ai-lab-graph-branch-choice-to choice))))))
     ((runtime-has-conditional-edge? outgoing)
      (list #f branch-choices (cons 'missing-branch-choice current-id)))
     (else
      (list (car outgoing) branch-choices #f))))))

(def (runtime-receipt graph-value policy trace fuel-after current-id finished? diagnostics)
  (using ((policy :~ object?) (trace : :list) (fuel-after : :fixnum) (finished? : :boolean) (diagnostics : :list))
    (let* ((handoff-reached?
          (if (and finished?
                   (or (not (.ref policy 'handoff-required))
                       (equal? current-id (.ref policy 'finish-id))))
            #t
            #f))
         (human-approval-sound?
          (if (or (not (.ref policy 'human-approval-required))
                  (.ref policy 'human-approved))
            #t
            #f))
         (loop-fuel-contained?
          (>= fuel-after 0))
         (diagnostics*
          (runtime-final-diagnostics diagnostics
                                     policy
                                     handoff-reached?
                                     human-approval-sound?)))
    (let ((graph-id-value (yuanxu-graph-id graph-value))
          (policy-name-value (.ref policy 'name))
          (entry-id-value (.ref policy 'entry-id))
          (finish-id-value (.ref policy 'finish-id))
          (trace-value trace)
          (fuel-before-value (.ref policy 'fuel))
          (fuel-after-value fuel-after)
          (current-id-value current-id)
          (finished-value finished?)
          (loop-fuel-contained-value loop-fuel-contained?)
          (handoff-reached-value handoff-reached?)
          (sandbox-scope-contained-value
           (.ref policy 'sandbox-scope-contained))
          (tool-permissions-contained-value
           (.ref policy 'tool-permissions-contained))
          (checkpoint-persisted-value
           (.ref policy 'checkpoint-persisted))
          (human-approval-required-value
           (.ref policy 'human-approval-required))
          (human-approved-value (.ref policy 'human-approved))
          (human-approval-sound-value human-approval-sound?)
          (subagents-parented-value (.ref policy 'subagents-parented))
          (diagnostics-value diagnostics*))
      (make-agentic-ai-lab-graph-runtime-receipt-record
       +agentic-ai-lab-graph-runtime-receipt-kind+
       'agentic-ai-lab.graph.runtime-receipt.v1
       graph-id-value
       policy-name-value
       entry-id-value
       finish-id-value
       trace-value
       fuel-before-value
       fuel-after-value
       current-id-value
       finished-value
       loop-fuel-contained-value
       handoff-reached-value
       sandbox-scope-contained-value
       tool-permissions-contained-value
       checkpoint-persisted-value
       human-approval-required-value
       human-approved-value
       human-approval-sound-value
       subagents-parented-value
       diagnostics-value
       #t)))))

(def (runtime-diagnostic-prepend diagnostics ok? code policy-name)
  (using ((diagnostics : :list) (code : :symbol))
    (if ok?
    diagnostics
    (cons (cons code policy-name) diagnostics))))

(def (runtime-final-diagnostics diagnostics policy handoff-reached? human-approval-sound?)
  (using ((diagnostics : :list) (policy :~ object?) (handoff-reached? : :boolean) (human-approval-sound? : :boolean))
    (let* ((policy-name (.ref policy 'name))
         (diagnostics
          (runtime-diagnostic-prepend
           diagnostics
           (.ref policy 'sandbox-scope-contained)
           'sandbox-scope-not-contained
           policy-name))
         (diagnostics
          (runtime-diagnostic-prepend
           diagnostics
           (.ref policy 'tool-permissions-contained)
           'tool-permissions-not-contained
           policy-name))
         (diagnostics
          (runtime-diagnostic-prepend
           diagnostics
           (.ref policy 'checkpoint-persisted)
           'checkpoint-not-persisted
           policy-name))
         (diagnostics
          (runtime-diagnostic-prepend
           diagnostics
           human-approval-sound?
           'human-approval-missing
           policy-name))
         (diagnostics
          (runtime-diagnostic-prepend
           diagnostics
           (.ref policy 'subagents-parented)
           'subagents-not-parented
           policy-name))
         (diagnostics
          (runtime-diagnostic-prepend
           diagnostics
           handoff-reached?
           'handoff-not-reached
           policy-name)))
    diagnostics)))

(def (agentic-ai-lab-graph-runtime-receipt->lean-facts receipt) => :list
  (let* ((receipt-ref
          (lambda (key)
            (agentic-ai-lab-graph-runtime-receipt-ref receipt key)))
         (diagnostics-empty? (null? (receipt-ref 'diagnostics)))
         (reusable-production-case?
          (and (receipt-ref 'runtime-executed)
               (receipt-ref 'finished)
               (receipt-ref 'loop-fuel-contained)
               (receipt-ref 'handoff-reached)
               (receipt-ref 'sandbox-scope-contained)
               (receipt-ref 'tool-permissions-contained)
               (receipt-ref 'checkpoint-persisted)
               (receipt-ref 'human-approval-sound)
               (receipt-ref 'subagents-parented)
               diagnostics-empty?)))
    (list
     (cons 'graph.runtime/executed (receipt-ref 'runtime-executed))
     (cons 'graph.runtime/finished (receipt-ref 'finished))
     (cons 'graph.runtime/loop-fuel-contained
           (receipt-ref 'loop-fuel-contained))
     (cons 'graph.runtime/handoff-reached
           (receipt-ref 'handoff-reached))
     (cons 'graph.runtime/sandbox-scope-contained
           (receipt-ref 'sandbox-scope-contained))
     (cons 'graph.runtime/tool-permissions-contained
           (receipt-ref 'tool-permissions-contained))
     (cons 'graph.runtime/checkpoint-persisted
           (receipt-ref 'checkpoint-persisted))
     (cons 'graph.runtime/human-approval-sound
           (receipt-ref 'human-approval-sound))
     (cons 'graph.runtime/subagents-parented
           (receipt-ref 'subagents-parented))
     (cons 'graph.runtime/diagnostics-empty diagnostics-empty?)
     (cons 'graph.runtime/reusable-production-case
           reusable-production-case?))))

(def (agentic-ai-lab-graph-runtime-lean-fact-contract-complete? (facts : :list)) => :boolean
  (if (and (andmap (lambda (key)
                     (and (assq key facts) #t))
                   agentic-ai-lab-graph-runtime-lean-fact-keys)
           (andmap (lambda (fact)
                     (and (pair? fact)
                          (memq (car fact)
                                agentic-ai-lab-graph-runtime-lean-fact-keys)
                          #t))
                   facts))
    #t
    #f))

(def (agentic-ai-lab-graph-runtime-receipt->lean-module receipt
                                                  . maybe-namespace)
  (let* ((namespace (if (null? maybe-namespace)
                     "AgenticAILabProof.Generated.LangChainLangGraphRuntime"
                     (car maybe-namespace)))
         (facts (agentic-ai-lab-graph-runtime-receipt->lean-facts receipt)))
    (string-append
     "import AgenticAILabProof.PooC4.LangChainLangGraph\n\n"
     "namespace " namespace "\n\n"
     "open AgenticAILabProof.PooC4.LangChainLangGraph\n\n"
     "def generatedRuntimeFactRows : List (String × Bool) :=\n"
     (runtime-lean-fact-rows-source facts)
     "\n\n"
     "def generatedProductionRuntimeFacts : ProductionRuntimeFacts where\n"
     "  runtimeExecuted := "
     (runtime-lean-prop (runtime-lean-fact facts 'graph.runtime/executed))
     "\n"
     "  finished := "
     (runtime-lean-prop (runtime-lean-fact facts 'graph.runtime/finished))
     "\n"
     "  loopFuelContained := "
     (runtime-lean-prop
      (runtime-lean-fact facts 'graph.runtime/loop-fuel-contained))
     "\n"
     "  handoffReached := "
     (runtime-lean-prop
      (runtime-lean-fact facts 'graph.runtime/handoff-reached))
     "\n"
     "  sandboxScopeContained := "
     (runtime-lean-prop
      (runtime-lean-fact facts 'graph.runtime/sandbox-scope-contained))
     "\n"
     "  toolPermissionsContained := "
     (runtime-lean-prop
      (runtime-lean-fact facts 'graph.runtime/tool-permissions-contained))
     "\n"
     "  checkpointPersisted := "
     (runtime-lean-prop
      (runtime-lean-fact facts 'graph.runtime/checkpoint-persisted))
     "\n"
     "  humanApprovalSound := "
     (runtime-lean-prop
      (runtime-lean-fact facts 'graph.runtime/human-approval-sound))
     "\n"
     "  subagentsParented := "
     (runtime-lean-prop
      (runtime-lean-fact facts 'graph.runtime/subagents-parented))
     "\n"
     "  diagnosticsEmpty := "
     (runtime-lean-prop
      (runtime-lean-fact facts 'graph.runtime/diagnostics-empty))
     "\n\n"
     "theorem generatedProductionRuntimeReusable :\n"
     "    ReusableProductionRuntime generatedProductionRuntimeFacts := by\n"
     "  repeat constructor\n\n"
     "theorem generatedProductionRuntimeCheckpointAndHumanGate :\n"
     "    generatedProductionRuntimeFacts.checkpointPersisted /\\\n"
     "      generatedProductionRuntimeFacts.humanApprovalSound :=\n"
     "  production_runtime_has_checkpoint_and_human_gate\n"
     "    generatedProductionRuntimeReusable\n\n"
     "theorem generatedProductionRuntimeScopeAndToolContainment :\n"
     "    generatedProductionRuntimeFacts.sandboxScopeContained /\\\n"
     "      generatedProductionRuntimeFacts.toolPermissionsContained :=\n"
     "  production_runtime_has_scope_and_tool_containment\n"
     "    generatedProductionRuntimeReusable\n\n"
     "end " namespace "\n")))

(def (runtime-lean-fact facts key)
  (using ((facts : :list) (key : :symbol))
    (let ((cell (assq key facts)))
    (if (and cell (cdr cell)) #t #f))))

(def (runtime-lean-prop value)
  (using (value : :boolean)
    (if value "True" "False")))

(def (runtime-lean-bool value)
  (using (value : :boolean)
    (if value "true" "false")))

(def (runtime-lean-fact-rows-source facts)
  (using (facts : :list)
    (runtime-lean-fact-rows-source-loop
   agentic-ai-lab-graph-runtime-lean-fact-keys
   facts
   #t)))

(def (runtime-lean-fact-rows-source-loop keys facts first?)
  (using ((keys : :list) (facts : :list) (first? : :boolean))
    (cond
   ((null? keys) "  []")
   (else
    (string-append
     "  "
     (if first? "[" ",")
     " (\""
     (symbol->string (car keys))
     "\", "
     (runtime-lean-bool (runtime-lean-fact facts (car keys)))
     ")"
     (runtime-lean-fact-rows-source-tail (cdr keys) facts))))))

(def (runtime-lean-fact-rows-source-tail keys facts)
  (using ((keys : :list) (facts : :list))
    (cond
   ((null? keys) "\n  ]")
   (else
    (string-append
     "\n"
     (runtime-lean-fact-rows-source-loop keys facts #f))))))

(def (agentic-ai-lab-graph-branch-choice-to choice)
  (using (choice :~ object?)
    (.ref choice 'to)))

(def (runtime-outgoing-edges current-id edges)
  (using (edges :- :list)
    (cond
   ((null? edges) '())
   ((equal? current-id (yuanxu-graph-edge-from (car edges)))
    (cons (car edges)
          (runtime-outgoing-edges current-id (cdr edges))))
   (else
    (runtime-outgoing-edges current-id (cdr edges))))))

(def (runtime-edge-to target-id edges)
  (using (edges :- :list)
    (cond
   ((null? edges) #f)
   ((equal? target-id (yuanxu-graph-edge-to (car edges)))
    (car edges))
   (else
    (runtime-edge-to target-id (cdr edges))))))

(def (runtime-loop-edge? edge) => :boolean
  (if (memq (yuanxu-graph-edge-kind edge)
            '(loop back-edge retry self-loop))
    #t
    #f))

(def (runtime-conditional-edge? edge) => :boolean
  (if (memq (yuanxu-graph-edge-kind edge)
            '(conditional branch router))
    #t
    #f))

(def (runtime-has-conditional-edge? edges)
  (using (edges :- :list)
    (cond
   ((null? edges) #f)
   ((runtime-conditional-edge? (car edges)) #t)
   (else
    (runtime-has-conditional-edge? (cdr edges))))))

(def (runtime-next-branch-choice current-id branch-choices)
  (using (branch-choices : :list)
    (runtime-next-branch-choice/rev current-id branch-choices '())))

(def (runtime-next-branch-choice/rev current-id branch-choices prefix-rev)
  (using ((branch-choices :- :list) (prefix-rev :- :list))
    (cond
   ((null? branch-choices)
    (list #f (reverse prefix-rev)))
   ((equal? current-id (.ref (car branch-choices) 'from))
    (list (car branch-choices)
          (append (reverse prefix-rev) (cdr branch-choices))))
   (else
    (runtime-next-branch-choice/rev current-id
                                    (cdr branch-choices)
                                    (cons (car branch-choices)
                                          prefix-rev))))))
