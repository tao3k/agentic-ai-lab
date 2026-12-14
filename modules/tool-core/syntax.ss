;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;;
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Boundary: tool-core module-owned configuration syntax.

(import (only-in :tao3k/agentic-ai-lab/modules/workflow/scenario/configuration/selection-policy
                 agentic-ai-lab-module-configs)
        "func.ss")

(export agentic-ai-lab-tool-configs)

(defsyntax (agentic-ai-lab-tool-configs stx)
  (syntax-case stx ()
    ((_ config-form ...)
     (syntax
      (agentic-ai-lab-module-configs
       tool-core
       agentic-ai-lab-tool-core-poo-config-flags
       (quoted :config config-form ...)
       config-form ...)))))
