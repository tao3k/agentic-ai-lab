;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;;
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Boundary: inert authorization Provider executor class.
;;; Invariant: pure constructors live in `func.ss`; execution is external.
(import (only-in :clan/poo/mop clos-class))

(export AuthorizationCapabilityContractExecutor)

;;; Provider packages specialize this executor class and publish their methods
;;; through a bundle.  The core owns no Provider-name branch.
(def AuthorizationCapabilityContractExecutor
  (clos-class 'authorization/capability-contract-executor))
