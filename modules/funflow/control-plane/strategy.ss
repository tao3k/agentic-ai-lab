;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;;
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Boundary: strategies choose planning policy, not runtime execution.
;;; Invariant: heavy execution remains in runner/runtime-adapter code.

(import (only-in :clan/poo/object .o .cc .ref .slot? object?)
        :tao3k/agentic-ai-lab/modules/funflow/control-plane/projection-syntax
        :tao3k/agentic-ai-lab/modules/funflow/control-plane/flow
        :tao3k/agentic-ai-lab/modules/funflow/control-plane/failure
        :tao3k/agentic-ai-lab/modules/funflow/control-plane/graph
        :tao3k/agentic-ai-lab/modules/funflow/control-plane/task)

(export StrategyContract
        make-strategy
        strategy?
        strategy-name
        strategy-capabilities
        strategy-cache-policy
        strategy-failure-policy
        strategy-planner
        make-local-eager-strategy
        make-cached-local-eager-strategy
        strategy-plan
        strategy-planner-for-flow-in
        strategy-planner-for-flow
        strategy-can-select-frontier?
        strategy-ready-frontier
        strategy-ready-frontier-ids
        strategy-admit-ready-frontier-ids
        strategy-can-run-locally-in
        strategy-can-run-locally?
        strategy-cache-decision)

;;; The planner slot is the only executable policy hook; other fields are
;;; declarative metadata used for task and graph-frontier capability checks.
;; : (-> Symbol [Symbol] Symbol Symbol Planner Strategy)
(def ExecutionPlanContract (.cc Type. sexp: 'ExecutionPlan '.element? execution-plan?))
(def StrategyContract
  (Record strategy?: (list (Exactly #t)) name: (list Symbol)
          capabilities: (list (List Symbol)) cache-policy: (list Symbol) failure-policy: (list Symbol)
          planner: (list (Fun ExecutionPlanContract <- FlowContract))))
(def (make-strategy name capabilities cache-policy failure-policy planner)
  (validate StrategyContract
    (.o bind-these: #f strategy?: #t name capabilities cache-policy
        failure-policy planner)))
(def (strategy? value) => :boolean
  (if (and (object? value) (.slot? value 'strategy?) (.ref value 'strategy?))
    #t #f))
(def (strategy-name value) (.ref value 'name))
(def (strategy-capabilities value) (.ref value 'capabilities))
(def (strategy-cache-policy value) (.ref value 'cache-policy))
(def (strategy-failure-policy value) (.ref value 'failure-policy))
(def (strategy-planner value) (.ref value 'planner))

;;; The default strategy mirrors Funflow's eager local path while still lowering
;;; to an inspectable plan before any runner touches execution.
(def (make-local-eager-strategy)
  (make-strategy 'local-eager
                 '(pure scheme external branch graph-frontier)
                 'no-cache
                 'fail-fast
                 default-linear-plan))

;;; Cached eager execution records cache intent in receipts but leaves durable
;;; cache materialization to the runtime adapter/Rust boundary.
(def (make-cached-local-eager-strategy)
  (make-strategy 'cached-local-eager
                 '(pure scheme external branch graph-frontier)
                 'cache-output
                 'fail-fast
                 default-linear-plan))

(def (default-linear-plan flow)
  (flow->linear-plan flow))

(def (strategy-plan strategy flow)
  ((strategy-planner-for-flow (validate StrategyContract strategy) flow) flow))

;;; Flow descriptors declare the planner policy; strategies bind supported
;;; descriptor planner names to concrete plan functions.
;; : (-> Strategy Symbol Alist)
(defpoo-core-receipt-projection
  strategy-unsupported-flow-planner-detail (strategy planner)
  (bindings ())
  (fields ((strategy (strategy-name strategy))
           (planner planner))))

(def (strategy-planner-for-flow-in (strategy :~ strategy?) registry flow)
  (let ((planner (flow-declaration-planner
                  (flow-declaration-descriptor-in registry flow))))
    (cond
     ((eq? planner 'linear-dag) (strategy-planner strategy))
     (else
      (raise-control-plane-failure
       'strategy
       'unsupported-flow-planner
       "strategy does not support flow planner"
       (strategy-unsupported-flow-planner-detail strategy planner))))))

(def (strategy-planner-for-flow (strategy :~ strategy?) flow)
  (strategy-planner-for-flow-in strategy default-flow-declaration-registry flow))

;;; Frontier support is capability-gated so later strategies can opt out of
;;; graph scheduling without changing the execution-plan data model.
(def (strategy-can-select-frontier? (strategy :~ strategy?)) => :boolean
  (if (memq 'graph-frontier (strategy-capabilities strategy)) #t #f))

;;; Strategy owns the policy decision to expose a ready frontier; plan owns the
;;; pure graph predicate that computes it.
;; : (-> Strategy Alist)
(defpoo-core-receipt-projection
  strategy-unsupported-frontier-detail (strategy)
  (bindings ())
  (fields ((strategy (strategy-name strategy)))))

(def (strategy-ready-frontier (strategy :~ strategy?)
                              (plan :~ execution-plan?)
                              (completed-node-ids : :list))
  (if (strategy-can-select-frontier? strategy)
    (execution-plan-ready-nodes plan completed-node-ids)
    (raise-control-plane-failure
     'strategy
     'unsupported-frontier
     "strategy cannot select graph frontier"
     (strategy-unsupported-frontier-detail strategy))))

;;; The id projection is the stable receipt/adapter surface for frontier
;;; evidence when callers do not need plan-node payloads.
(def (strategy-ready-frontier-ids (strategy :~ strategy?)
                                  (plan :~ execution-plan?)
                                  (completed-node-ids : :list))
  (if (strategy-can-select-frontier? strategy)
    (execution-plan-ready-node-ids plan completed-node-ids)
    (raise-control-plane-failure
     'strategy
     'unsupported-frontier
     "strategy cannot select graph frontier"
     (strategy-unsupported-frontier-detail strategy))))

;;; Incremental runners may already own the pure frontier calculation.  The
;;; strategy still admits the capability and preserves the same typed failure.
(def (strategy-admit-ready-frontier-ids (strategy :~ strategy?) (frontier-ids : :list))
  (if (strategy-can-select-frontier? strategy)
    frontier-ids
    (raise-control-plane-failure
     'strategy
     'unsupported-frontier
     "strategy cannot select graph frontier"
     (strategy-unsupported-frontier-detail strategy))))

(def (strategy-can-run-locally-in (strategy :~ strategy?) registry task) => :boolean
  (if (and (memq (task-capability-in registry task) (strategy-capabilities strategy))
           (task-local?-in registry task))
    #t #f))

(def (strategy-can-run-locally? (strategy :~ strategy?) task) => :boolean
  (strategy-can-run-locally-in strategy default-task-family-registry task))

;;; Cache decisions are evidence values, not storage actions; runners copy them
;;; into receipts so adapters can later materialize the policy.
(def (strategy-cache-decision (strategy :~ strategy?) task input output) => :list
  (let ((policy (strategy-cache-policy strategy)))
    (cond
     ((eq? policy 'no-cache)
      (list 'cache-bypass (task-name task) (task-kind task)))
     ((eq? policy 'cache-output)
      (list 'cache-miss (task-name task) (task-kind task) input output))
     (else
      (list 'cache-policy policy (task-name task) (task-kind task) input output)))))
