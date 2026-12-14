;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;;
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Boundary: pure nono sandbox binding and profile-derivation functions.
;;; Invariant: runtime FFI execution stays in ffi.ss; these helpers emit inert POO data.

(import :tao3k/agentic-ai-lab/modules/sandbox/features/nono/backend-objects
        (only-in :tao3k/agentic-ai-lab/modules/sandbox/profile-support/resolve
                 agentic-ai-lab-sandbox-profile-object-config
                 agentic-ai-lab-sandbox-profile-object-derive)
        :tao3k/yuanxu/utilities/final-projection-syntax)

(export agentic-ai-lab-nono-sandbox-binding-config
        agentic-ai-lab-nono-sandbox-config-flags
        agentic-ai-lab-nono-sandbox-profile-config
        agentic-ai-lab-nono-sandbox-profile-derive-config)

(def (agentic-ai-lab-nono-sandbox-binding-config (binding-value : :symbol)) => :symbol
  binding-value)

;; : (-> Symbol [PooSandboxProfile] [UserModuleFlagEntry])
(def (agentic-ai-lab-nono-sandbox-config-flags binding-value profiles . maybe-user-config)
  (if (null? maybe-user-config)
    (yuanxu-product-field-rows
     (:binding (agentic-ai-lab-nono-sandbox-binding-config binding-value))
     (:backend-capability-registry
      agentic-ai-lab-nono-sandbox-backend-capability-registry)
     (:config profiles))
    (yuanxu-product-field-rows
     (:binding (agentic-ai-lab-nono-sandbox-binding-config binding-value))
     (:backend-capability-registry
      agentic-ai-lab-nono-sandbox-backend-capability-registry)
     (:config profiles)
     (:user-config (car maybe-user-config)))))

(def (agentic-ai-lab-nono-sandbox-profile-config name-value (forms : :list))
  (agentic-ai-lab-sandbox-profile-object-config
   agentic-ai-lab-nono-sandbox-profile-object
   'nono
   name-value
   forms))

(def (agentic-ai-lab-nono-sandbox-profile-derive-config parent-profile
                                                      name-value
                                                      (forms : :list)
                                                      (options : :list))
  (agentic-ai-lab-sandbox-profile-object-derive
   agentic-ai-lab-nono-sandbox-profile-object
   parent-profile
   name-value
   forms
   options))
