;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Boundary: CustomTask Yuanxu module scope and struct types.
(import (only-in :clan/poo/object .ref .slot? object?)
        (only-in :clan/poo/type define-type Type.))
(export CustomTaskScope
        custom-repeat-spec
        make-custom-repeat-spec
        custom-repeat-spec?
        custom-repeat-spec-text
        custom-repeat-spec-count)

(define-type (CustomTaskScope @ Type.)
  identity: 'custom-task/scope
  .element?: (lambda (value)
               (and (object? value)
                    (.slot? value 'library)
                    (eq? (.ref value 'library) 'tao3k/agentic-ai-lab/modules/custom-task/interface))))

(defstruct custom-repeat-spec
  (text
   count)
  transparent: #t
  final: #t)
