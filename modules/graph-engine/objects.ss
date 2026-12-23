;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Boundary: 100% pure GraphEngine POO prototypes and export bundle across DAG,
;;; Convergent Tree, Relational Obligation Graph, Pure Marlin Journal Handoff,
;;; Governed Context Bridge, and Cyclic Feedback Subgraphs.
;;; ZERO SQLite or filesystem imports.

(import (only-in :clan/poo/object .def .o)
        "obligation-graph.ss"
        "ascent-reconciler.ss"
        "dag-frontier-scheduler.ss"
        "synthesis-oracle.ss"
        "durable-event-bridge.ss"
        "delegation-fence.ss"
        "convergent-tree.ss"
        "journal-handoff.ss"
        "org-temporal-gql-context.ss"
        "org-context-compiler.ss"
        "org-context-writeback.ss"
        "org-fleet-coordinator.ss"
        "org-context-session.ss"
        "org-hypothesis-turn-packet.ss"
        "governed-context-bridge.ss"
        "cyclic-subgraph.ss"
        "epistemic-metrics.ss"
        "epistemic-graph-loop.ss"
        "epistemic-stratum-context.ss"
        "task-actor.ss"
        "marlin-handoff.ss"
        "atomic-effect-orchestrator.ss"
        "unified-effect-driver.ss"
        "fleet-orchestrator.ss")

(export GraphEngineExports.)

;;; Idiomatic POO constant-slot export bundle (`(slot)` / `(slot := expr)`).
(.def GraphEngineExports.
  (library := 'tao3k/agentic-ai-lab/modules/graph-engine/interface)
  (obligation-graph := ObligationGraph.)
  (frontier-plan := FunflowFrontierPlan.)
  (context-trunk := ContextTrunk.)
  (task-actor := TaskActor.)
  (steering-message := SteeringMessage.)
  (task-actor-index := TaskActorIndex.)
  (marlin-dispatch := MarlinDispatchEnvelope.)
  (marlin-receipt := MarlinExecutionReceipt.)
  (reconcile-frontier := ascent-reconcile-frontier)
  (plan-funflow-c4-frontier)
  (reconcile-to-fixed-point)
  (reconcile-event-stream)
  (work-snapshot->obligation-graph)
  (attenuate-delegation-envelope)
  (admit-delegated-execution-fence)
  (make-context-trunk)
  (spawn-trunk-branch)
  (execute-branch-funflow-dag)
  (absorb-branch-contribution)
  (converge-trunk-to-apex)
  (plan-trunk-journal-handoff)
  (project-recovered-trunk-receipt)
  (make-graph-cedar-handoff)
  (admit-graph-nono-sandbox)
  (org-compiled-context-graph := OrgCompiledContextGraph.)
  (org-gql-result := GraphOrgGqlResult.)
  (make-org-bitemporal-axes)
  (make-org-bitemporal-mutation)
  (assess-org-bitemporal-cone)
  (assess-org-headline-temporal-schedule)
  (graph-org-gql-query)
  (graph-org-gql-result->wire-alist)
  (org-structural-impact-result := GraphOrgStructuralImpactResult.)
  (graph-org-structural-impact)
  (graph-org-structural-impact->wire-alist)
  (org-temporal-replay-result := GraphOrgTemporalReplayResult.)
  (graph-org-temporal-lens-replay)
  (graph-org-temporal-replay->wire-alist)
  (org-temporal-fork-result := GraphOrgTemporalForkResult.)
  (graph-org-temporal-what-if-fork)
  (graph-org-temporal-fork->wire-alist)
  (org-temporal-compare-result := GraphOrgTemporalCompareResult.)
  (graph-org-temporal-compare-generations)
  (graph-org-temporal-compare->wire-alist)
  (fused-reconcile-disclosure := FusedReconcileDisclosure.)
  (agent-org-admission-receipt := AgentOrgAdmissionReceipt.)
  (org-writeback-receipt := OrgWritebackReceipt.)
  (org-context->obligation-graph)
  (fused-ascent-reconcile-and-disclose)
  (admit-agent-org-document)
  (admit-agent-org-mutation)
  (apply-governed-org-edits)
  (project-frontier-to-org-edits)
  (org-writeback-receipt->marlin-handoff)
  (make-typed-org-context-patch)
  (org-worktree-writeback-proposal := OrgWorktreeWritebackProposal.)
  (org-fleet-conflict-report := OrgFleetConflictReport.)
  (org-fleet-rebase-receipt := OrgFleetRebaseReceipt.)
  (org-upstream-invalidation-report := OrgUpstreamInvalidationReport.)
  (compute-org-document-digest)
  (make-org-worktree-writeback-proposal)
  (extract-org-anchor-hierarchy)
  (extract-org-active-leases)
  (analyze-concurrent-org-writebacks)
  (reconcile-concurrent-org-writebacks)
  (propagate-upstream-org-change)
  (can-archive-org-governed-actor?)
  (governed-durable-org-claim-writeback)
  (governed-durable-org-handover-writeback)
  (org-context-session := OrgContextSession.)
  (org-context-session?)
  (open-org-context-session)
  (org-context-session-with-evidence)
  (org-context-session-with-signals)
  (org-context-session-apply-edits)
  (org-context-session-project-frontier)
  (org-context-session->wire-alist)
  (org-context-session->json-string)
  (zone2-hypothesis-card := Zone2HypothesisCard.)
  (zone2-hypothesis-card?)
  (two-zone-hypothesis-turn-packet := TwoZoneHypothesisTurnPacket.)
  (two-zone-hypothesis-turn-packet?)
  (build-two-zone-hypothesis-turn-packet)
  (make-governed-context-trunk)
  (make-org-driven-governed-trunk)
  (governed-trunk->marlin-capsule-vector := governed-trunk-bundle->marlin-capsule-vector)
  (condense-graph-sccs)
  (execute-unified-graph)
  (epistemic-loop-policy := EpistemicLoopPolicy.)
  (epistemic-halt-verdict := EpistemicHaltVerdict.)
  (epistemic-loop-state := EpistemicLoopState.)
  (epistemic-loop-receipt := EpistemicLoopReceipt.)
  (epistemic-bound := EpistemicBound.)
  (roofline-bound := RooflineBound.)
  (shannon-channel-bound := ShannonChannelBound.)
  (ceiling-assessment := CeilingAssessment.)
  (epistemic-metric-snapshot := EpistemicMetricSnapshot.)
  (make-epistemic-loop-policy)
  (epistemic-loop-policy?)
  (make-epistemic-loop-state)
  (epistemic-loop-state?)
  (make-epistemic-bound)
  (make-roofline-bound)
  (make-shannon-channel-bound)
  (make-tail-stability-bound)
  (make-resource-envelope-bound)
  (assess-epistemic-ceilings)
  (evaluate-n-bound-circuit-breaker)
  (epistemic-snapshot-dominates?)
  (make-epistemic-metric-snapshot)
  (epistemic-metric-snapshot?)
  (metric-snapshot->ceiling-alist)
  (lyapunov-strictly-improved?)
  (lyapunov-relative-gain)
  (evaluate-epistemic-loop-halt)
  (run-epistemic-graph-loop!)
  (reopen-epistemic-graph-loop)
  (epistemic-loop-reopen-on-contract-tightening)
  (epistemic-loop-reopen-on-circuit-breaker)
  (make-epistemic-goal-org-document)
  (make-multi-obligation-goal-org-document)
  (make-epistemic-context-turn-packet)
  (epistemic-loop-record-perturbation-impact)
  (format-org-babel-block)
  (make-stratum-org-section-spec)
  (compile-stratum-org-document)
  (compile-stratum-org-turn-packet)
  ;; Structured layered abstraction namespaces (aligned with `Std.Decoding` style):
  (bounds := (.o custom: make-epistemic-bound
                 roofline: make-roofline-bound
                 shannon: make-shannon-channel-bound
                 tail-stability: make-tail-stability-bound
                 resource-envelope: make-resource-envelope-bound
                 assess: assess-epistemic-ceilings
                 circuit-breaker: evaluate-n-bound-circuit-breaker))
  (metrics := (.o snapshot: make-epistemic-metric-snapshot
                  assess-ceilings: assess-epistemic-ceilings
                  ->alist: metric-snapshot->ceiling-alist))
  (loop := (.o policy: make-epistemic-loop-policy
               state: make-epistemic-loop-state
               metrics: make-epistemic-metric-snapshot
               assess-ceilings: assess-epistemic-ceilings
               circuit-breaker: evaluate-n-bound-circuit-breaker
               evaluate-halt: evaluate-epistemic-loop-halt
               run!: run-epistemic-graph-loop!
               reopen: reopen-epistemic-graph-loop
               reopen-on-contract-tightening: epistemic-loop-reopen-on-contract-tightening
               reopen-on-circuit-breaker: epistemic-loop-reopen-on-circuit-breaker
               perturbation-impact: epistemic-loop-record-perturbation-impact))
  (context := (.o goal-org-document: make-epistemic-goal-org-document
                  multi-obligation-org-document: make-multi-obligation-goal-org-document
                  babel-block: format-org-babel-block
                  stratum-section-spec: make-stratum-org-section-spec
                  compile-stratum-document: compile-stratum-org-document
                  compile-stratum-turn-packet: compile-stratum-org-turn-packet
                  turn-packet: make-epistemic-context-turn-packet
                  open-session: open-org-context-session
                  with-evidence: org-context-session-with-evidence
                  session->turn-packet: org-context-session->turn-packet
                  session->json: org-context-session->json-string
                  gql-query: graph-org-gql-query
                  structural-impact: graph-org-structural-impact))
  (temporal := (.o bitemporal-axes: make-org-bitemporal-axes
                   bitemporal-mutation: make-org-bitemporal-mutation
                   assess-cone: assess-org-bitemporal-cone
                   replay: graph-org-temporal-lens-replay
                   what-if-fork: graph-org-temporal-what-if-fork
                   compare-generations: graph-org-temporal-compare-generations))
  (scc := (.o node-spec: make-graph-node-spec
              cycle-contract: make-cycle-termination-contract
              condense: condense-graph-sccs
              execute: execute-unified-graph))
  (make-task-actor)
  (make-open-focus-actor)
  (promote-focus->task-actor)
  (make-steering-message)
  (steer-task-actor)
  (complete-anchored-branch)
  (can-continue-trunk-at-join?)
  (make-task-actor-index)
  (admit-task-actor-scope-access)
  (settle-task-actor)
  (enter-task-actor-detour)
  (exit-task-actor-detour)
  (lookup-task-actor-by-id)
  (project-task-actors->workbench-tabs)
  (validate-marlin-dispatch := validate-graph-marlin-dispatch)
  (make-marlin-dispatch := make-graph-marlin-dispatch)
  (marlin-dispatch->alist := graph-marlin-dispatch->alist)
  (marlin-dispatch->c-abi-vector := graph-marlin-dispatch->c-abi-vector)
  (make-marlin-receipt := make-marlin-execution-receipt)
  (reconcile-marlin-receipt := reconcile-marlin-execution-receipt)
  (make-cas-hit-receipt)
  (make-cas-miss-receipt)
  (make-cas-stored-receipt)
  (make-llm-completed-receipt)
  (make-sandbox-exited-receipt)
  (make-effect-error-receipt)
  (compute-funflow-cas-key)
  (plan-funflow-step-effects)
  (reconcile-funflow-step-receipts)
  (make-competing-hypothesis)
  (make-hypothesis-branch-proposal)
  (plan-competing-hypothesis-frontier)
  (reconcile-competing-hypothesis-matrix)
  (make-unified-driver-state)
  (drive-graph-actor-step)
  (run-unified-driver-to-quiescence)
  (project-driver-state->workbench-projection)
  (make-graph-fleet-state)
  (fleet-spawn-sibling-from-detour)
  (fleet-apply-bitemporal-event)
  (fleet-propose-hypothesis-branch)
  (fleet-propagate-shared-defeater)
  (fleet-peek-archived-actor)
  (fleet-unpeek-archived-actor)
  (fleet-reopen-archived-actor)
  (fleet-export-audit-capsule)
  (step-graph-fleet)
  (run-graph-fleet-to-quiescence)
  (fleet->inert-snapshot)
  (inert-snapshot->fleet)
  (fleet->wire-string)
  (wire-string->fleet)
  (plan-fleet-cas-checkpoint)
  (restore-fleet-from-cas-receipt)
  (project-fleet->workbench-projection))
