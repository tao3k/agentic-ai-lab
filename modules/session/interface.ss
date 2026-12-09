;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;;
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Public session module interface; all internal roles close through this file.

(import (only-in :clan/poo/object .def .o)
        "types.ss"
        "objects.ss"
        "func.ss"
        "syntax.ss"
        "config.ss"
        "lifecycle-gate.ss")
(export Session
        (import: "types.ss")
        (import: "objects.ss")
        (import: "func.ss")
        (import: "syntax.ss")
        (import: "config.ss")
        (import: "lifecycle-gate.ss"))

(.def Session
  identity: 'session
  tags: '(session runtime)
  core: (.o scope-contract: SessionScope
            exports: (.o library: 'tao3k/agentic-ai-lab/modules/session/interface
                         bundles: agentic-ai-lab-session-module-bundles
                         config: session-config
                         config?: agentic-ai-lab-session-poo-config?
                         config->rows: agentic-ai-lab-session-poo-config->rows
                         chunk: agentic-ai-lab-session-chunk
                         lineage: agentic-ai-lab-session-lineage
                         placement: agentic-ai-lab-session-placement
                         value: agentic-ai-lab-session-value
                         session?: agentic-ai-lab-session?
                         lifecycle-receipt: agentic-ai-lab-agent-lifecycle-receipt
                         lifecycle-gate: agentic-ai-lab-agent-lifecycle-gate
                         lifecycle-gate->lean-facts: agentic-ai-lab-agent-lifecycle-gate->lean-facts))
  features: (.o))
