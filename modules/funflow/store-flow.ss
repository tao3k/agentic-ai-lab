;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;;
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later
;;; Construct typed Store requests without selecting a runner or adapter.
(import (only-in "control-plane/signatures.ss" Fun String)
        (only-in "control-plane/runtime-protocol.ss" AdapterResult)
        (only-in "control-plane/task.ss" make-task)
        (only-in "control-plane/flow.ss" task-flow))
(export make-store-task store-flow put-dir-flow get-dir-flow)

(def (make-store-task (name : :symbol) (operation : :symbol) payload signature)
  (make-task name 'store (list 'store operation payload) signature #f))

(def (store-flow (name : :symbol) (operation : :symbol) payload signature)
  (task-flow name (make-store-task name operation payload signature)))

(def (store-directory-payload task-name operation)
  (using ((task-name : :symbol) (operation : :symbol))
    (list (cons 'store-task task-name)
        (cons 'content-kind 'directory)
        (cons 'operation operation))))

;;; Funflow exposes putDirFlow as the user-facing directory-to-CAS-item arrow.
;;; The Scheme side keeps this as request data for the runtime adapter.
(def (put-dir-flow (name : :symbol))
  (store-flow
   name
   'put
   (store-directory-payload 'put-dir 'put)
   (Fun AdapterResult <- String)))

;;; Funflow exposes getDirFlow as the user-facing CAS-item-to-directory arrow.
;;; The Scheme side only declares the adapter request and flow contracts.
(def (get-dir-flow (name : :symbol))
  (store-flow
   name
   'get
   (store-directory-payload 'get-dir 'get)
   (Fun AdapterResult <- String)))
