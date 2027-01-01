;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;;
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Public text module interface; all internal roles close through this file.

(import (only-in :clan/poo/object .def .o)
        "types.ss" "objects.ss" "func.ss" "config.ss")
(export Text
        (import: "types.ss")
        (import: "objects.ss")
        (import: "func.ss")
        (import: "config.ss"))

(.def Text
  identity: 'text
  tags: '(text utilities)
  core: (.o scope-contract: TextScope
            exports: (.o library: 'tao3k/agentic-ai-lab/modules/text/interface
                         descriptor: text-task-family-descriptor
                         task-family-registry: make-text-task-family-registry
                         enable-strategy: text-enable-strategy
                         enabled-strategy: make-text-enabled-strategy
                         run-config: make-text-run-config
                         words: text->words
                         counts: word-counts
                         count-ref: word-count-ref
                         sort-counts-desc: sort-word-counts-desc
                         format-counts: format-word-counts
                         summary: word-count-summary
                         word-count-task: make-word-count-task))
  features: (.o))
