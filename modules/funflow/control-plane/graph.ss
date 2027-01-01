;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;;
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Boundary: planning produces inspectable control-plane artifacts.
;;; Invariant: execution stays in the runner/runtime-adapter layer.

(import :tao3k/agentic-ai-lab/modules/funflow/control-plane/projection-syntax
        :tao3k/agentic-ai-lab/modules/funflow/control-plane/flow
        :tao3k/agentic-ai-lab/modules/funflow/control-plane/task)

(export plan-node execution-plan make-plan-node
        plan-node?
        plan-node-id
        plan-node-ordinal
        plan-node-step
        plan-node-kind
        plan-node-name
        plan-node-dependencies
        flow-dag-receipt-kind
        +flow-dag-runtime-manifest-schema+
        make-execution-plan
        execution-plan?
        execution-plan-flow-name
        execution-plan-nodes
        execution-plan-input-contract
        execution-plan-output-contract
        flow->linear-plan
        execution-plan-node-ids
        execution-plan-dependency-edges
        execution-plan-root-nodes
        execution-plan-terminal-nodes
        execution-plan-root-node-ids
        execution-plan-terminal-node-ids
        execution-plan-ready-nodes
        execution-plan-ready-node-ids
        plan-node-root?
        plan-node-depends-on?
        plan-node-ready?
        plan-node->dag-entry
        execution-plan->dag-receipt
        flow->dag-receipt
        execution-plan->dag-runtime-manifest
        flow->dag-runtime-manifest
        plan-empty?
        plan-node-count)

;;; A node keeps both the original step and normalized metadata; dependencies
;;; expose a DAG-ready plan without moving execution into Scheme.
;; : (-> Symbol Nat Step Symbol Symbol [Symbol] PlanNode)
(defstruct plan-node
  (id
   ordinal
   step
   kind
   name
   dependencies)
  id: tao3k/agentic-ai-lab/modules/funflow/control-plane/graph#plan-node::t
  transparent: #t
  final: #t)

;;; The plan mirrors the flow boundary contracts while exposing a flat node
;;; stream for strategy selection and audit receipts.
;; : (-> Symbol [PlanNode] Contract Contract ExecutionPlan)
(defstruct execution-plan
  (flow-name
   nodes
   input-contract
   output-contract)
  id: tao3k/agentic-ai-lab/modules/funflow/control-plane/graph#execution-plan::t
  transparent: #t
  final: #t)

;;; DAG receipts are report-only graph projections. They are not run receipts,
;;; and they must not imply scheduling, adapter submission, or state writes.
;; : (-> Unit FlowDagReceiptKind)
(def flow-dag-receipt-kind
  "yuanxu.core.flow-dag-receipt.v1")

;;; Boundary: runtime manifest schema is discovery metadata only.
;;; Intent: Marlin can discover DAG receipt shape without guessing entrypoints.
;; : (-> Unit FlowDagRuntimeManifestSchema)
(def +flow-dag-runtime-manifest-schema+
  'yuanxu.core.flow-dag-runtime-manifest.v1)

(def (flow->linear-plan (flow :~ flow?)) => execution-plan
  (make-execution-plan (flow-name flow)
                       (steps->plan-nodes (flow-name flow) (flow-steps flow))
                       (flow-input-contract flow)
                       (flow-output-contract flow)))

;;; Ordinals and predecessor pairs are data, not loop state: together they
;;; preserve order while exposing dependency edges for later schedulers.
(def (steps->plan-nodes flow-name steps)
  (using ((flow-name : :symbol) (steps : :list))
    (let ((lowered (lower-steps flow-name steps '() 0)))
    (car lowered))))

;;; Boundary: step name is the policy-visible edge for core behavior, keeping
;;; validation, lookup, or projection responsibilities centralized for callers.
;;; Boundary: step kind is the policy-visible edge for core behavior, keeping
;;; validation, lookup, or projection responsibilities centralized for callers.
(def (step->plan-node flow-name ordinal step dependencies)
  (using ((flow-name : :symbol) (ordinal : :fixnum) (dependencies : :list))
    (let* ((kind (step-kind step))
         (name (step-name step))
         (id (plan-node-id-for flow-name ordinal step)))
    (make-plan-node id ordinal step kind name dependencies))))

;;; Intent: lower declarations into a topologically sorted node stream.
;;; The returned triple is nodes, current terminal ids, and the next ordinal;
;;; branch lowering uses the terminal ids to create fan-out and join edges.
(def (lower-steps flow-name steps previous-terminal-ids ordinal)
  (using ((flow-name : :symbol) (steps :- :list) (previous-terminal-ids :- :list) (ordinal : :fixnum))
    (if (null? steps)
    (list '() previous-terminal-ids ordinal)
    (let* ((lowered-step (lower-step flow-name
                                     (car steps)
                                     previous-terminal-ids
                                     ordinal))
           (step-nodes (car lowered-step))
           (step-terminals (cadr lowered-step))
           (next-ordinal (caddr lowered-step))
           (lowered-rest (lower-steps flow-name
                                      (cdr steps)
                                      step-terminals
                                      next-ordinal)))
      (list (append step-nodes (car lowered-rest))
            (cadr lowered-rest)
            (caddr lowered-rest))))))

;;; Boundary: lower step is the policy-visible edge for core behavior, keeping
;;; validation, lookup, or projection responsibilities centralized for callers.
(def (lower-step flow-name step previous-terminal-ids ordinal)
  (using ((flow-name : :symbol) (previous-terminal-ids : :list) (ordinal : :fixnum))
    (if (branch-step? step)
    (lower-branch-step flow-name step previous-terminal-ids ordinal)
    (lower-linear-step flow-name step previous-terminal-ids ordinal))))

;;; A normal step becomes one node; branch-specific fan-out is handled by
;;; lower-branch-step so the linear case keeps the old node id shape.
(def (lower-linear-step flow-name step previous-terminal-ids ordinal)
  (using ((flow-name : :symbol) (previous-terminal-ids : :list) (ordinal : :fixnum))
    (let ((node (step->plan-node flow-name ordinal step previous-terminal-ids)))
    (list (list node)
          (list (plan-node-id node))
          (fx+ ordinal 1)))))

;;; Branch lowering creates two parallel flow nodes with the same prerequisites
;;; and one join node that depends on both branch results.
(def (lower-branch-step flow-name branch previous-terminal-ids ordinal)
  (using ((flow-name : :symbol) (branch :~ branch-step?) (previous-terminal-ids : :list) (ordinal : :fixnum))
    (let* ((left-flow (branch-step-left branch))
         (right-flow (branch-step-right branch))
         (left-node (branch-arm-node flow-name
                                     ordinal
                                     'branch-left
                                     left-flow
                                     previous-terminal-ids))
         (right-node (branch-arm-node flow-name
                                      (fx+ ordinal 1)
                                      'branch-right
                                      right-flow
                                      previous-terminal-ids))
         (join-node (make-plan-node (branch-join-node-id flow-name
                                                         (fx+ ordinal 2)
                                                         branch)
                                    (fx+ ordinal 2)
                                    branch
                                    'branch
                                    (branch-step-name branch)
                                    (list (plan-node-id left-node)
                                          (plan-node-id right-node)))))
    (list (list left-node right-node join-node)
          (list (plan-node-id join-node))
          (fx+ ordinal 3)))))

(def (branch-arm-node plan-flow-name ordinal kind flow dependencies)
  (using ((plan-flow-name : :symbol) (ordinal : :fixnum) (kind : :symbol) (flow :~ flow?) (dependencies : :list))
    (make-plan-node (list 'node plan-flow-name ordinal kind (flow-name flow))
                  ordinal
                  flow
                  kind
                  (flow-name flow)
                  dependencies)))

(def (branch-join-node-id plan-flow-name ordinal branch)
  (using ((plan-flow-name : :symbol) (ordinal : :fixnum) (branch :~ branch-step?))
    (list 'node plan-flow-name ordinal 'branch (branch-step-name branch))))

(def (plan-node-id-for flow-name ordinal step)
  (using ((flow-name : :symbol) (ordinal : :fixnum))
    (list 'node flow-name ordinal (step-kind step) (step-name step))))

;;; Graph inspection is deliberately read-only: strategies and receipts can
;;; reason about topology without smuggling scheduling behavior into planning.
(def (plan-nodes->ids/rev nodes ids-rev)
  (using ((nodes :- :list) (ids-rev :- :list))
    (if (null? nodes)
    ids-rev
    (plan-nodes->ids/rev
     (cdr nodes)
     (cons (plan-node-id (car nodes)) ids-rev)))))

(def (plan-nodes->ids nodes)
  (using (nodes : :list)
    (reverse (plan-nodes->ids/rev nodes '()))))

(def (execution-plan-node-ids (plan : execution-plan)) => :list
  (using (plan :- execution-plan)
    (plan-nodes->ids (execution-plan-nodes plan))))

;;; Edges are emitted as prerequisite -> dependent pairs, matching the order a
;;; scheduler or Rust adapter needs for readiness and receipt correlation.
(def (execution-plan-dependency-edges (plan : execution-plan)) => :list
  (using (plan :- execution-plan)
    (nodes->dependency-edges (execution-plan-nodes plan))))

;;; Root and terminal frontiers give later DAG schedulers stable boundary
;;; facts while the current runner continues to execute the linear node stream.
(def (execution-plan-root-nodes (plan : execution-plan)) => :list
  (using (plan :- execution-plan)
    (select-plan-nodes plan-node-root? (execution-plan-nodes plan))))

;;; Root ids are a compact receipt field for consumers that only need DAG
;;; frontier facts, not the full plan-node payload.
(def (execution-plan-root-node-ids (plan : execution-plan)) => :list
  (plan-nodes->ids (execution-plan-root-nodes plan)))

;;; Intent: compute the sink frontier by filtering plan nodes against the
;;; dependency-edge table.
;;; The one-argument predicate receives each candidate node and checks whether
;;; its id appears as a prerequisite endpoint.
;;; Keeping this as a frontier selection preserves DAG shape without mixing
;;; edge discovery and terminal-node policy in one manual loop.
(def (execution-plan-terminal-nodes (plan : execution-plan)) => :list
  (using (plan :- execution-plan)
    (let ((edges (execution-plan-dependency-edges plan)))
      (select-plan-nodes
       (lambda (node)
         (not (id-has-dependent? (plan-node-id node) edges)))
       (execution-plan-nodes plan)))))

;;; Terminal ids identify the sink frontier for handoff receipts and future
;;; schedulers without implying that Scheme will execute those sinks.
(def (execution-plan-terminal-node-ids (plan : execution-plan)) => :list
  (plan-nodes->ids (execution-plan-terminal-nodes plan)))

;;; Intent: compute the runnable frontier from completed node ids without
;;; changing the plan's original node order.
;;; The one-argument predicate tests each candidate node against a completed-id
;;; set, so future schedulers can choose from ready nodes without re-parsing
;;; flow steps or task internals.
(def (execution-plan-ready-nodes (plan : execution-plan) (completed-node-ids : :list)) => :list
  (using (plan :- execution-plan)
    (select-plan-nodes
     (lambda (node)
       (plan-node-ready? node completed-node-ids))
     (execution-plan-nodes plan))))

;;; Intent: expose a lightweight frontier shape for strategy receipts and
;;; adapter requests that do not need the full plan-node payload.
(def (execution-plan-ready-node-ids (plan : execution-plan) (completed-node-ids : :list)) => :list
  (plan-nodes->ids (execution-plan-ready-nodes plan completed-node-ids)))

;;; Dependency predicates stay at the node/id level so tests and adapters can
;;; audit graph shape without depending on task internals.
(def (plan-node-root? (node : plan-node)) => :boolean
  (using (node :- plan-node)
    (null? (plan-node-dependencies node))))

;;; Dependency checks compare normalized node ids instead of step names, so
;;; nested flows and repeated task names remain unambiguous to adapters.
(def (plan-node-depends-on? (node : plan-node) dependency-id) => :boolean
  (using (node :- plan-node)
    (id-member? dependency-id (plan-node-dependencies node))))

;;; Readiness has two independent guards: the node itself must not already be
;;; complete, and every declared dependency must be present in the completed
;;; id set.
(def (plan-node-ready? (node : plan-node) (completed-node-ids : :list)) => :boolean
  (using (node :- plan-node)
    (if (and (not (id-member? (plan-node-id node) completed-node-ids))
             (ids-subset? (plan-node-dependencies node) completed-node-ids))
      #t #f)))

;;; Edge expansion is factored from the public API to keep future non-linear
;;; plan constructors responsible only for node dependencies, not edge shape.
(def (nodes->dependency-edges nodes)
  (using (nodes :- :list)
    (if (null? nodes)
    '()
    (append (node->dependency-edges (car nodes))
            (nodes->dependency-edges (cdr nodes))))))

;;; Intent: project each dependency id into a prerequisite-to-dependent edge
;;; owned by this node while keeping dependency order stable.
(def (dependency-ids->edges/rev dependency-ids dependent-id edges-rev)
  (using ((dependency-ids :- :list) (edges-rev :- :list))
    (if (null? dependency-ids)
    edges-rev
    (dependency-ids->edges/rev
     (cdr dependency-ids)
     dependent-id
     (cons (list (car dependency-ids) dependent-id) edges-rev)))))

(def (node->dependency-edges node)
  (using (node : plan-node)
    (using (node :- plan-node)
    (reverse
     (dependency-ids->edges/rev
      (plan-node-dependencies node)
      (plan-node-id node)
      '())))))

;;; Node entries are the per-node part of the strategy-facing DAG receipt.
;;; They intentionally omit the raw step payload so external consumers inspect
;;; topology without receiving executable Scheme procedures or task internals.
;; : (-> PlanNode Alist)
(defpoo-core-receipt-projection
  plan-node->dag-entry (node)
  (bindings ())
  (fields ((id (plan-node-id node))
           (ordinal (plan-node-ordinal node))
           (kind (plan-node-kind node))
           (name (plan-node-name node))
           (dependencies (plan-node-dependencies node)))))

(def (plan-nodes->dag-entries/rev nodes entries-rev)
  (using ((nodes :- :list) (entries-rev :- :list))
    (if (null? nodes)
    entries-rev
    (plan-nodes->dag-entries/rev
     (cdr nodes)
     (cons (plan-node->dag-entry (car nodes)) entries-rev)))))

(def (plan-nodes->dag-entries nodes)
  (using (nodes : :list)
    (reverse (plan-nodes->dag-entries/rev nodes '()))))

;;; The DAG receipt is a durable planning projection for Marlin and strategy
;;; code. It reports graph shape only; runtime execution remains behind runner
;;; and adapter layers.
;; : (-> ExecutionPlan Alist)
(defpoo-core-receipt-projection
  execution-plan->dag-receipt (plan)
  (bindings ())
  (fields ((kind flow-dag-receipt-kind)
           (flow (execution-plan-flow-name plan))
           (input-contract (type-description (execution-plan-input-contract plan)))
           (output-contract (type-description (execution-plan-output-contract plan)))
           (node-count (plan-node-count plan))
           (nodes (plan-nodes->dag-entries (execution-plan-nodes plan)))
           (node-ids (execution-plan-node-ids plan))
           (dependency-edges (execution-plan-dependency-edges plan))
           (root-node-ids (execution-plan-root-node-ids plan))
           (terminal-node-ids (execution-plan-terminal-node-ids plan))
           (strategy-facing #t)
           (report-only #t)
           (descriptor-realized? #f)
           (runtime-executed #f))))

;;; Flow projection is the ergonomic entrypoint for functional-kernel arrows:
;;; callers hand it a declaration and receive graph evidence, not execution.
(def (flow->dag-receipt (flow :~ flow?))
  (execution-plan->dag-receipt (flow->linear-plan flow)))

;;; Runtime manifest projection is the discovery surface for Marlin-facing
;;; consumers. It wraps the report-only DAG receipt and names the Scheme
;;; entrypoints, but it never schedules nodes or submits adapter requests.
;; : (-> ExecutionPlan RequestId Alist)
(defpoo-core-receipt-projection
  execution-plan->dag-runtime-manifest* (plan request-id)
  (bindings ((receipt (execution-plan->dag-receipt plan))))
  (fields ((schema +flow-dag-runtime-manifest-schema+)
           (kind 'flow-dag-runtime-manifest)
           (bridge 'runtime-manifest)
           (producer 'yuanxu)
           (consumer 'marlin-agent-core)
           (operation 'inspect-flow-dag)
           (request-id request-id)
           (flow (execution-plan-flow-name plan))
           (receipt-schema flow-dag-receipt-kind)
           (dag-receipt receipt)
           (node-count (plan-node-count plan))
           (node-ids (execution-plan-node-ids plan))
           (dependency-edges (execution-plan-dependency-edges plan))
           (root-node-ids (execution-plan-root-node-ids plan))
           (terminal-node-ids (execution-plan-terminal-node-ids plan))
           (entrypoints
            '((flow . flow->dag-runtime-manifest)
              (execution-plan . execution-plan->dag-runtime-manifest)
              (receipt . flow->dag-receipt)))
           (runtime-boundary
            '((local-execution . validation-only)
              (production-execution . marlin-agent-core)))
           (control-owner 'gerbil)
           (execution-owner 'marlin-agent-core)
           (report-only #t)
           (descriptor-realized? #f)
           (runtime-executed #f))))

(def (execution-plan->dag-runtime-manifest plan . maybe-request-id)
  (using (plan : execution-plan)
    (execution-plan->dag-runtime-manifest*
     plan
     (if (null? maybe-request-id)
       #f
       (car maybe-request-id)))))

;;; Flow projection is the public ergonomic discovery entrypoint. It lowers the
;;; flow to a plan first so Marlin receives the same manifest shape whether the
;;; caller starts from a flow declaration or an already planned graph.
(def (flow->dag-runtime-manifest flow . maybe-request-id)
  (let ((plan (flow->linear-plan flow)))
    (if (null? maybe-request-id)
      (execution-plan->dag-runtime-manifest plan)
      (execution-plan->dag-runtime-manifest plan (car maybe-request-id)))))

;;; Boundary: select plan nodes is the policy-visible edge for core behavior,
;;; keeping validation, lookup, or projection responsibilities centralized for
;;; callers.
(def (select-plan-nodes predicate nodes)
  (using ((predicate : :procedure) (nodes :- :list))
    (cond
   ((null? nodes) '())
   ((predicate (car nodes))
    (cons (car nodes)
          (select-plan-nodes predicate (cdr nodes))))
   (else
    (select-plan-nodes predicate (cdr nodes))))))

;;; Boundary: id has dependent predicate is the policy-visible edge for core
;;; behavior, keeping validation, lookup, or projection responsibilities
;;; centralized for callers.
(def (id-has-dependent? id edges)
  (using (edges :- :list)
    (cond
   ((null? edges) #f)
   ((equal? id (car (car edges))) #t)
   (else (id-has-dependent? id (cdr edges))))))

;;; Boundary: id member predicate is the policy-visible edge for core behavior,
;;; keeping validation, lookup, or projection responsibilities centralized for
;;; callers.
(def (id-member? id ids)
  (using (ids :- :list)
    (cond
   ((null? ids) #f)
   ((equal? id (car ids)) #t)
   (else (id-member? id (cdr ids))))))

;;; Boundary: ids subset predicate is the policy-visible edge for core
;;; behavior, keeping validation, lookup, or projection responsibilities
;;; centralized for callers.
(def (ids-subset? candidate-ids available-ids)
  (using ((candidate-ids :- :list) (available-ids :- :list))
    (cond
   ((null? candidate-ids) #t)
   ((id-member? (car candidate-ids) available-ids)
    (ids-subset? (cdr candidate-ids) available-ids))
   (else #f))))

;;; Boundary: step kind is the policy-visible edge for core behavior, keeping
;;; validation, lookup, or projection responsibilities centralized for callers.
(def (step-kind step)
  (cond
   ((task? step) (task-kind step))
   ((flow? step) 'flow)
   ((branch-step? step) 'branch)
   ((try-step? step) 'try)
   ((kleisli-step? step) 'kleisli)
   (else (error "flow step is neither task nor flow" step))))

;;; Boundary: step name is the policy-visible edge for core behavior, keeping
;;; validation, lookup, or projection responsibilities centralized for callers.
(def (step-name step)
  (cond
   ((task? step) (task-name step))
   ((flow? step) (flow-name step))
   ((branch-step? step) (branch-step-name step))
   ((try-step? step) (try-step-name step))
   ((kleisli-step? step) (kleisli-step-name step))
   (else (error "flow step is neither task nor flow" step))))

(def (plan-empty? (plan : execution-plan)) => :boolean
  (using (plan :- execution-plan)
    (null? (execution-plan-nodes plan))))

(def (plan-node-count (plan : execution-plan)) => :fixnum
  (using (plan :- execution-plan)
    (length (execution-plan-nodes plan))))
