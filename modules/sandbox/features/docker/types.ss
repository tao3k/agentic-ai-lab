;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;;
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Boundary: Yuanxu Feature contract for `(sandbox +docker)`.

(import (only-in :clan/poo/object .ref .slot? object?)
        (only-in :clan/poo/type define-type Type.))

(export DockerSandboxScope
        SandboxDockerFeatureContract)

(define-type (DockerSandboxScope @ Type.)
  identity: 'sandbox/docker-scope
  .element?: (lambda (value)
               (and (object? value)
                    (.slot? value 'library)
                    (eq? (.ref value 'library)
                         'tao3k/agentic-ai-lab/modules/sandbox/features/docker/interface))))

(define-type (SandboxDockerFeatureContract @ Type.)
  identity: 'sandbox/docker-feature
  .element?: (lambda (scope)
               (and (object? scope)
                    (.slot? scope 'docker)
                    (object? (.ref scope 'docker))
                    (eq? (.ref (.ref scope 'docker) 'backend) 'docker))))
