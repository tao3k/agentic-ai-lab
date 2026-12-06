;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;;
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Boundary: public facade for Context Memory Feature store specs and catalog receipts.
;;; Invariant: prototypes live in objects.ss, functions in func.ss, macros in syntax.ss.

(import :tao3k/yuanxu/module-system/selection/objects
        :tao3k/agentic-ai-lab/modules/ai-agentic-context/features/memory/objects
        :tao3k/agentic-ai-lab/modules/session/durable-policy
        "func.ss"
        "syntax.ss")

(export (import: :tao3k/agentic-ai-lab/modules/ai-agentic-context/features/memory/objects)
        (import: :tao3k/agentic-ai-lab/modules/session/durable-policy)
        (import: "func.ss")
        (import: "syntax.ss")
        agentic-ai-lab-ai-agentic-context-memory-module-bundles)

;; : [[PooUserModuleSelection]]
(def agentic-ai-lab-ai-agentic-context-memory-module-bundles
  (list
   (yuanxu-user-module-bundle
    (agentic ai-agentic-context +memory +catalog +typed-receipts +runtime-manifest))))
