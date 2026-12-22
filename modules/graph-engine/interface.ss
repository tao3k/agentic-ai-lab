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
        "func.ss")
(export GraphEngine
        (import: "types.ss")
        (import: "objects.ss")
        (import: "func.ss"))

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
