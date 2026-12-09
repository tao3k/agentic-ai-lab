;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;;
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Public governor module interface; all internal roles close through this file.

(import (only-in :clan/poo/object .def .o)
        (only-in :tao3k/agentic-ai-lab/modules/loop-engine/control/governor-core
                 loop-governor-role
                 loop-governor-prototype
                 loop-governor-node-prototype
                 make-loop-governor
                 make-loop-governor-agent-node
                 make-loop-governor-human-node
                 loop-governor-node?)
        "types.ss" "objects.ss" "func.ss" "config.ss")
(export Governor
        (import: "types.ss")
        (import: "objects.ss")
        (import: "func.ss")
        (import: "config.ss"))

(.def Governor
  identity: 'governor
  tags: '(governor control)
  core: (.o scope-contract: GovernorScope
            exports: (.o library: 'tao3k/agentic-ai-lab/modules/governor/interface
                         bundles: agentic-ai-lab-loop-governor-module-bundles
                         role: loop-governor-role
                         prototype: loop-governor-prototype
                         node-prototype: loop-governor-node-prototype
                         make: make-loop-governor
                         agent-node: make-loop-governor-agent-node
                         human-node: make-loop-governor-human-node
                         node?: loop-governor-node?))
  features: (.o))
