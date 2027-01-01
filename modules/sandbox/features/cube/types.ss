;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;;
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Boundary: Yuanxu Feature contract for `(sandbox +cube)`.

(import (only-in :clan/poo/object .ref .slot? object?)
        (only-in :clan/poo/type define-type Type.))

(export CubeSandboxScope
        SandboxCubeFeatureContract)

(define-type (CubeSandboxScope @ Type.)
  identity: 'sandbox/cube-scope
  .element?: (lambda (value)
               (and (object? value)
                    (.slot? value 'library)
                    (eq? (.ref value 'library)
                         'tao3k/agentic-ai-lab/modules/sandbox/features/cube/interface))))

(define-type (SandboxCubeFeatureContract @ Type.)
  identity: 'sandbox/cube-feature
  .element?: (lambda (scope)
               (and (object? scope)
                    (.slot? scope 'cube)
                    (object? (.ref scope 'cube))
                    (eq? (.ref (.ref scope 'cube) 'backend) 'cube))))
