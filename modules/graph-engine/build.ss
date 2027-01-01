;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Declarative Yuanxu Build role for `modules/graph-engine`.
(import (only-in :clan/poo/object .def .o))

(.def Build
  defbuild-script:
  (.o spec:
      '("types"
        "atomic-effect-orchestrator"
        "cyclic-subgraph"
        "delegation-fence"
        "epistemic-metrics"
        "epistemic-halt-calculus"
        "epistemic-turn-observer"
        "obligation-graph"
        "ascent-reconciler"
        "dag-frontier-scheduler"
        "durable-event-bridge"
        "org-temporal-gql-context"
        "org-context-attestation"
        "org-context-compiler-core"
        "org-context-admission"
        "org-context-compiler"
        "org-context-writeback"
        "synthesis-oracle"
        "convergent-tree"
        "governed-context-bridge"
        "journal-handoff"
        "task-actor"
        "marlin-handoff"
        "org-fleet-leases"
        "org-fleet-coordinator"
        "org-context-session"
        "epistemic-graph-loop"
        "epistemic-stratum-context"
        "org-hypothesis-turn-packet"
        "unified-effect-driver"
        "fleet-orchestrator"
        "func"
        "objects"
        "interface")))
