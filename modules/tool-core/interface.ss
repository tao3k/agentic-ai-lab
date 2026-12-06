;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;;
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Public tool-core module interface; all internal roles close through this file.

(import (only-in :clan/poo/object .def .o)
        "types.ss" "objects.ss" "func.ss" "syntax.ss" "config.ss")
(export ToolCore
        (import: "types.ss")
        (import: "objects.ss")
        (import: "func.ss")
        (import: "syntax.ss")
        (import: "config.ss"))

(.def ToolCore
  identity: 'tool-core
  tags: '(tool policy)
  core: (.o scope-contract: ToolCoreScope
            exports: (.o library: 'tao3k/agentic-ai-lab/modules/tool-core/interface
                         bundles: agentic-ai-lab-tool-core-module-bundles
                         validate-catalog: tool-catalog-validation
                         validation-row: tool-catalog-validation-row
                         poo-spec?: agentic-ai-lab-tool-core-poo-spec?
                         poo-catalog?: agentic-ai-lab-tool-core-poo-catalog?
                         poo-spec->tool-spec: agentic-ai-lab-tool-core-poo-spec->tool-spec
                         poo-catalog->catalog: agentic-ai-lab-tool-core-poo-catalog->catalog
                         poo-config-flags: agentic-ai-lab-tool-core-poo-config-flags))
  features: (.o))
