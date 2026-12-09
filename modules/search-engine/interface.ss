;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;;
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

(import (only-in :clan/poo/object .def .o)
        "types.ss" "objects.ss" "func.ss" "config.ss" "attempt.ss" "engine.ss")
(export SearchEngine
        (import: "types.ss")
        (import: "objects.ss")
        (import: "func.ss")
        (import: "config.ss") (import: "attempt.ss") (import: "engine.ss"))

(.def SearchEngine
  identity: 'search-engine
  tags: '(search engine)
  core: (.o scope-contract: SearchEngineScope
            exports: (.o library: 'tao3k/agentic-ai-lab/modules/search-engine/interface
                         stage: agentic-ai-lab-search-stage
                         chain: agentic-ai-lab-search-chain
                         parallel: agentic-ai-lab-search-parallel
                         merge: agentic-ai-lab-search-merge
                         strategy: agentic-ai-lab-search-strategy
                         factor-observation: agentic-ai-lab-search-factor-observation
                         stage?: agentic-ai-lab-search-stage?
                         composition?: agentic-ai-lab-search-composition?
                         strategy?: agentic-ai-lab-search-strategy?
                         node-flow: agentic-ai-lab-search-node-flow
                         engine: agentic-ai-lab-search-engine
                         frontier: agentic-ai-lab-search-engine-frontier
                         evidence: agentic-ai-lab-search-engine-evidence))
  features: (.o))
