;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Boundary: pure GitOps working-copy provider selection functions.
(import (only-in :clan/poo/object .get .ref .slot?)
        (only-in :std/list/list find))

(export gitops-provider-available?
        gitops-default-working-copy-provider)

(def (gitops-provider-available? availability (provider : :symbol)) => :boolean
  (if (and (.slot? availability provider)
           (eq? (.ref availability provider) #t))
    #t #f))

(def (gitops-default-working-copy-provider policy availability)
  (def allowed (.get policy allowed))
  (def preferred (.get policy preferred))
  (def (available? provider)
    (using (provider : :symbol)
      (gitops-provider-available? availability provider)))
  (if (and (memq preferred allowed) (available? preferred))
    preferred
    (find available? allowed)))
