;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;;
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Public custom-task module interface; all internal roles close through this file.

(import (only-in :clan/poo/object .def .o)
        "types.ss" "objects.ss" "func.ss" "config.ss")
(export CustomTask
        (import: "types.ss")
        (import: "objects.ss")
        (import: "func.ss")
        (import: "config.ss"))

(.def CustomTask
  identity: 'custom-task
  tags: '(task workflow)
  core: (.o scope-contract: CustomTaskScope
            exports: (.o library: 'tao3k/agentic-ai-lab/modules/custom-task/interface
                         descriptor: custom-task-family-descriptor
                         task-family-registry: make-custom-task-family-registry
                         enable-strategy: custom-enable-strategy
                         enabled-strategy: make-custom-enabled-strategy
                         run-config: make-custom-run-config
                         repeat-task: make-custom-repeat-task
                         operation: task-custom-operation
                         payload: task-custom-payload
                         repeat?: task-custom-repeat?
                         repeat-flow: custom-repeat-flow))
  features: (.o))
