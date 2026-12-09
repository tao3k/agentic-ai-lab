;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;;
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Public model-core module interface; all internal roles close through this file.

(import (only-in :clan/poo/object .def .o)
        "types.ss" "objects.ss" "func.ss" "syntax.ss" "config.ss")
(export ModelCore
        (import: "types.ss")
        (import: "objects.ss")
        (import: "func.ss")
        (import: "syntax.ss")
        (import: "config.ss"))

(.def ModelCore
  identity: 'model-core
  tags: '(model policy)
  core: (.o scope-contract: ModelCoreScope
            exports: (.o library: 'tao3k/agentic-ai-lab/modules/model-core/interface
                         fast-text-model: agentic-ai-lab-model-core-fast-text-model
                         tool-json-model: agentic-ai-lab-model-core-tool-json-model
                         default-catalog: agentic-ai-lab-model-core-default-catalog
                         default-selection-policy: agentic-ai-lab-model-core-default-selection-policy
                         catalog-find: agentic-ai-lab-model-catalog-find
                         supports-capability?: agentic-ai-lab-model-supports-capability?
                         supports-capabilities?: agentic-ai-lab-model-supports-capabilities?
                         select: agentic-ai-lab-model-select))
  features: (.o))
