;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;;
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Boundary: CubeSandbox kernel module selection configuration values.
;;; Invariant: functions live in func.ss; quotation macros live in syntax.ss.

(import :tao3k/agentic-ai-lab/modules/sandbox/features/cube/objects
        :tao3k/yuanxu/module-system/selection/objects
        "func.ss"
        "syntax.ss")

(export agentic-ai-lab-cubeSandbox-module-bundles
        (import: "func.ss")
        (import: "syntax.ss"))

(def agentic-ai-lab-cubeSandbox-module-bundles
  (list
   (list
    (yuanxu-user-module-selection
     'sandbox 'cubeSandbox
     (list '+cube '+doctor
           (cons ':backend-capability-registry
                 agentic-ai-lab-cubeSandbox-backend-capability-registry))))))
