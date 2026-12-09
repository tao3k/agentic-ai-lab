;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;;
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Public engine-neutral Proof core interface.
(import (only-in :clan/poo/object .def .o)
        "types.ss" "objects.ss" "func.ss" "config.ss")
(export Proof
        (import: "types.ss")
        (import: "objects.ss")
        (import: "func.ss")
        (import: "config.ss"))

(.def Proof
  identity: 'proof
  tags: '(proof verification)
  core: (.o scope-contract: ProofScope
            exports: (.o library: 'tao3k/agentic-ai-lab/modules/proof/interface
                         Module.: AgenticAILabProofModule.
                         module: agentic-ai-lab-proof-module
                         artifact: agentic-ai-lab-proof-artifact
                         receipt: agentic-ai-lab-proof-receipt
                         impact-binding: agentic-ai-lab-proof-impact-binding
                         refinement-binding: agentic-ai-lab-proof-refinement-binding
                         digest: agentic-ai-lab-proof-digest
                         refinement-current?: agentic-ai-lab-proof-refinement-current?
                         assurance: agentic-ai-lab-proof-assurance))
  features: (.o))
