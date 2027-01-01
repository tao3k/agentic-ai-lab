;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;;
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Public docker module interface; all internal roles close through this file.

(import (only-in :clan/poo/object .def .o)
        "types.ss" "objects.ss" "func.ss" "config.ss")
(export Docker
        (import: "types.ss")
        (import: "objects.ss")
        (import: "func.ss")
        (import: "config.ss"))

(.def Docker
  identity: 'docker
  tags: '(docker container)
  core: (.o scope-contract: DockerScope
            exports: (.o library: 'tao3k/agentic-ai-lab/modules/docker/interface
                         descriptor: docker-task-family-descriptor
                         task-family-registry: make-docker-task-family-registry
                         enable-strategy: docker-enable-strategy
                         enabled-strategy: make-docker-enabled-strategy
                         enabled-adapter: make-docker-enabled-adapter
                         run-config: make-docker-run-config
                         empty-input: make-empty-docker-task-input
                         merge-input: docker-task-input-merge
                         input->request: docker-task-input->request
                         task: make-docker-task
                         flow: docker-flow))
  features: (.o))
