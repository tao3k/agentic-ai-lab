;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;;
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Boundary: public facade for tool-core specs and catalog receipts.
;;; Invariant: prototypes live in objects.ss, functions in func.ss, macros in syntax.ss.

(import :tao3k/yuanxu/module-system/selection/objects
        :tao3k/agentic-ai-lab/modules/tool-core/objects
        "func.ss"
        "syntax.ss")

(export (import: :tao3k/agentic-ai-lab/modules/tool-core/objects)
        (import: "func.ss")
        (import: "syntax.ss")
        agentic-ai-lab-tool-core-module-bundles)

;; : [[PooUserModuleSelection]]
(def agentic-ai-lab-tool-core-module-bundles
  (list
   (yuanxu-user-module-bundle
    (session tool-core +catalog +typed-receipts +runtime-manifest))))
