;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Public GraphEngine module interface (Unified single-import Yuanxu facade).
;;; Consumers can import via `(prefix-in :tao3k/agentic-ai-lab/modules/graph-engine/interface ge.)`
;;; or consume `(.get GraphEngine core exports)` uniformly without deep submodule imports.
;;; Real Turso/SQLite WAL execution lives in optional Feature `+sqlite-turso`.

(import (only-in :clan/poo/object .def .o)
        "types.ss"
        "objects.ss"
        "func.ss"
        "obligation-graph.ss"
        "dag-frontier-scheduler.ss"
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
        "epistemic-halt-calculus.ss"
        "epistemic-graph-loop.ss"
        "epistemic-stratum-context.ss"
        "task-actor.ss"
        "marlin-handoff.ss"
        "atomic-effect-orchestrator.ss"
        "unified-effect-driver.ss"
        "fleet-orchestrator.ss")
(export GraphEngine
        (import: "types.ss")
        (import: "objects.ss")
        (import: "func.ss")
        (import: "obligation-graph.ss")
        (import: "dag-frontier-scheduler.ss")
        (import: "delegation-fence.ss")
        (import: "convergent-tree.ss")
        (import: "journal-handoff.ss")
        (import: "org-temporal-gql-context.ss")
        (import: "org-context-compiler.ss")
        (import: "org-context-writeback.ss")
        (import: "org-fleet-coordinator.ss")
        (import: "org-context-session.ss")
        (import: "org-hypothesis-turn-packet.ss")
        (import: "governed-context-bridge.ss")
        (import: "cyclic-subgraph.ss")
        (import: "epistemic-metrics.ss")
        (import: "epistemic-halt-calculus.ss")
        (import: "epistemic-graph-loop.ss")
        (import: "epistemic-stratum-context.ss")
        (import: "task-actor.ss")
        (import: "marlin-handoff.ss")
        (import: "atomic-effect-orchestrator.ss")
        (import: "unified-effect-driver.ss")
        (import: "fleet-orchestrator.ss"))

(.def GraphEngine
  identity: 'graph-engine
  tags: '(graph-engine
          control
          ascent-reconciler
          funflow-dag
          convergent-tree
          cyclic-scc
          epistemic-graph-loop)
  core: (.o (scope-contract := GraphEngineScope)
            (exports := GraphEngineExports.))
  features: '(sqlite-turso))
