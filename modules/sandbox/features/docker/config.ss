;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;;
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Boundary: Docker sandbox kernel module selection configuration values.
;;; Invariant: functions live in func.ss; quotation macros live in syntax.ss.

(import :tao3k/agentic-ai-lab/modules/sandbox/features/docker/objects
        :tao3k/yuanxu/module-system/selection/objects
        "func.ss"
        "syntax.ss")

(export agentic-ai-lab-docker-sandbox-module-bundles
        (import: "func.ss")
        (import: "syntax.ss"))

(def agentic-ai-lab-docker-sandbox-module-bundles
  (list
   (list
    (yuanxu-user-module-selection
     'sandbox 'docker-sandbox
     (list '+docker '+doctor
           (cons ':backend-capability-registry
                 agentic-ai-lab-docker-sandbox-backend-capability-registry))))))
