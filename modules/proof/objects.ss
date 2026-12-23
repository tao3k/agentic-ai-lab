;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;;
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Boundary: POO Proof module prototype and specialization helper.
;;; Invariant: pure constructors and indexing functions live in `func.ss`.
(import (only-in :clan/poo/object .def .o)
        (only-in :clan/poo/type validate)
        "types.ss"
        "func.ss")

(export AgenticAILabProofModule.
        agentic-ai-lab-proof-module)

(.def AgenticAILabProofModule.
  kind: +agentic-ai-lab-proof-module-kind+
  identity: "tao3k/agentic-ai-lab/modules/proof"
  required-slots: '(artifacts receipts refinements)
  optional-slots:
  '(documentation presentation-metadata reference-implementation)
  providers: (.o)
  .admit-assurance: agentic-ai-lab-proof-assurance)

(def (agentic-ai-lab-proof-module identity-value provider-values)
  (validate
   AgenticAILabProofModule
   (.o (:: @ AgenticAILabProofModule.)
       identity: identity-value
       providers: provider-values)))
