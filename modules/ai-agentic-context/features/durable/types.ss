;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Boundary: Feature contract type for `(ai-agentic-context +durable)`.

(import (only-in :clan/poo/object .ref .slot? object?)
        (only-in :clan/poo/type Type. define-type))

(export ContextDurableFeatureContract)

(define-type (ContextDurableFeatureContract @ Type.)
  identity: 'ai-agentic-context/durable-feature
  .element?: (lambda (scope)
    (and (object? scope)
         (.slot? scope 'durable)
         (object? (.ref scope 'durable)))))
