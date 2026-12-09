;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;;
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

(import (only-in :clan/poo/object .def .o)
        "types.ss" "objects.ss" "gql.ss" "func.ss" "contracts.ss"
        "scheme-select.ss" "scheme-graph.ss" "orgize-source.ss"
        "results/interface.ss"
        "config.ss")
(export Query
        (import: "types.ss")
        (import: "objects.ss")
        (import: "gql.ss")
        (import: "func.ss")
        (import: "contracts.ss")
        (import: "scheme-select.ss")
        (import: "scheme-graph.ss")
        (import: "orgize-source.ss")
        (import: "results/interface.ss")
        (import: "config.ss"))

(.def Query
  identity: 'query
  tags: '(query gql)
  core: (.o scope-contract: QueryScope
            exports: (.o library: 'tao3k/agentic-ai-lab/modules/query/interface
                         Module.: AgenticAILabQueryModule.
                         gql-program?: agentic-ai-lab-gql-query-program?
                         element-space: agentic-ai-lab-query-element-space
                         result-contract: agentic-ai-lab-query-result-contract
                         provider: agentic-ai-lab-query-provider
                         execution-candidate: agentic-ai-lab-query-execution-candidate
                         source-receipt: agentic-ai-lab-source-query-receipt
                         admit: agentic-ai-lab-query-admit))
  features: (.o))
