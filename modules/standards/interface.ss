;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;;
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Public domain-neutral Standards core module interface.
(import (only-in :clan/poo/object .def .o)
        "types.ss" "objects.ss" "func.ss" "loader.ss" "contracts.ss" "config.ss")
(export Standards
        (import: "types.ss")
        (import: "objects.ss")
        (import: "func.ss")
        (import: "loader.ss")
        (import: "contracts.ss")
        (import: "config.ss"))

(.def Standards
  identity: 'standards
  tags: '(standards policy)
  core: (.o scope-contract: StandardsScope
            exports: (.o library: 'tao3k/agentic-ai-lab/modules/standards/interface
                         Module.: AgenticAILabStandardsModule.
                         module: agentic-ai-lab-standards-module
                         default-budget: agentic-ai-lab-standard-default-budget
                         empty-catalog: agentic-ai-lab-standard-empty-catalog
                         digest: agentic-ai-lab-standard-digest
                         find-edition: agentic-ai-lab-standard-catalog-find-edition
                         find-artifact: agentic-ai-lab-standard-catalog-find-artifact
                         observe: agentic-ai-lab-standard-catalog-observe
                         resolve: agentic-ai-lab-standard-resolve
                         compose-profiles: agentic-ai-lab-standard-compose-profiles))
  features: (.o))
