;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Boundary: Docker Yuanxu module scope and task input/receipt struct types.
(import (only-in :clan/poo/object .cc .ref .slot? object?)
        (only-in :clan/poo/type define-type Type.))
(export DockerScope
        docker-task-input
        make-docker-task-input
        DockerTaskInput
        docker-task-input?
        docker-task-input-input-bindings
        docker-task-input-args-vals
        docker-task-input-receipt
        make-docker-task-input-receipt
        docker-task-input-receipt?
        docker-task-input-receipt-schema
        docker-task-input-receipt-flow
        docker-task-input-receipt-image
        docker-task-input-receipt-command
        docker-task-input-receipt-args
        docker-task-input-receipt-input-bindings
        docker-task-input-receipt-args-vals
        docker-task-input-receipt-output-policy
        docker-task-input-receipt-runtime-executed)

(define-type (DockerScope @ Type.)
  identity: 'docker/scope
  .element?: (lambda (value)
               (and (object? value)
                    (.slot? value 'library)
                    (eq? (.ref value 'library) 'tao3k/agentic-ai-lab/modules/docker/interface))))

;;; Docker task input mirrors Funflow's DockerTaskInput: inputBindings plus
;;; placeholder argument values. It is input data to the flow, not task config.
(defstruct docker-task-input
  (input-bindings
   args-vals)
  transparent: #t
  final: #t)

(def DockerTaskInput (.cc Type. sexp: 'DockerTaskInput '.element? docker-task-input?))

;;; Report-only evidence for the Docker input/config boundary. It does not mean
;;; a container ran, an image was pulled, or a CAS output was written.
(defstruct docker-task-input-receipt
  (schema
   flow
   image
   command
   args
   input-bindings
   args-vals
   output-policy
   runtime-executed)
  transparent: #t
  final: #t)
