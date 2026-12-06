;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;;
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Boundary: nono sandbox kernel module selection configuration values.
;;; Invariant: functions live in func.ss; quotation macros live in syntax.ss.

(import :tao3k/agentic-ai-lab/modules/sandbox/features/nono/objects
        :tao3k/yuanxu/module-system/selection/objects
        "func.ss"
        "syntax.ss")

(export agentic-ai-lab-nono-sandbox-module-bundles
        +agentic-ai-lab-nono-sandbox-default-binding+
        (import: "func.ss")
        (import: "syntax.ss"))

(def agentic-ai-lab-nono-sandbox-module-bundles
  (list
   (list
    (yuanxu-user-module-selection
     'sandbox 'nono-sandbox
     (list '+nono '+ffi '+doctor
           (cons ':backend-capability-registry
                 agentic-ai-lab-nono-sandbox-backend-capability-registry))))))

(def +agentic-ai-lab-nono-sandbox-default-binding+ 'ffi)
