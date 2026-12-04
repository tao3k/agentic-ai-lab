;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;;
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Boundary: Yuanxu Feature contract for `(sandbox +nono)`.

(import (only-in :clan/poo/object .ref .slot? object?)
        (only-in :clan/poo/type Type. define-type))

(export NonoSandboxScope
        SandboxNonoFeatureContract)

(define-type (NonoSandboxScope @ Type.)
  identity: 'sandbox/nono-scope
  .element?: (lambda (scope)
               (and (object? scope)
                    (.slot? scope 'profile-config)
                    (procedure? (.ref scope 'profile-config)))))

(define-type (SandboxNonoFeatureContract @ Type.)
  identity: 'sandbox/nono-feature
  .element?: (lambda (scope)
               (and (object? scope)
                    (.slot? scope 'nono)
                    (object? (.ref scope 'nono))
                    (.slot? (.ref scope 'nono) 'profile-config)
                    (procedure? (.ref (.ref scope 'nono) 'profile-config)))))
