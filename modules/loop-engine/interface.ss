;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;;
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Public loop-engine module interface (legacy control facade; the unified
;;; Graph/DAG/Tree/ASCENT runtime lives in `modules/graph-engine/interface.ss`).

(import (only-in :clan/poo/object .def .o)
        "types.ss" "objects.ss" "func.ss" "syntax.ss" "config.ss"
        (only-in "control/descriptor.ss" loop-agent-role)
        (only-in "control/strategy.ss" loop-strategy-plan?)
        (only-in "control/governor-core.ss" loop-governor-role))
(export LoopEngine
        (import: "types.ss")
        (import: "objects.ss")
        (import: "func.ss")
        (import: "syntax.ss")
        (import: "config.ss"))

(.def LoopEngine
  identity: 'loop-engine
  tags: '(loop-engine control)
  core: (.o scope-contract: LoopEngineScope
            exports: (.o library: 'tao3k/agentic-ai-lab/modules/loop-engine/interface
                         agent-role: loop-agent-role
                         strategy-plan?: loop-strategy-plan?
                         governor-role: loop-governor-role
                         prototypes: (.o use-case: loop-engine-use-case
                                         governor: loop-engine-governor
                                         agent-judges: loop-engine-agent-judges
                                         human-audit: loop-engine-human-audit
                                         schedule: loop-engine-schedule
                                         state: loop-engine-state
                                         sandbox: loop-engine-sandbox
                                         budget: loop-engine-budget
                                         result: loop-engine-result
                                         observability: loop-engine-observability
                                         runtime: loop-engine-runtime
                                         profile: loop-engine-profile)))
  features: (.o))
