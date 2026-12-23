;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;;
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Boundary: pure Docker sandbox profile-config and derivation functions.

(import :tao3k/agentic-ai-lab/modules/sandbox/features/docker/backend-objects
        (only-in :tao3k/agentic-ai-lab/modules/sandbox/profile-support/resolve
                 agentic-ai-lab-sandbox-profile-object-config
                 agentic-ai-lab-sandbox-profile-object-derive)
        :tao3k/yuanxu/utilities/final-projection-syntax)

(export agentic-ai-lab-docker-sandbox-config-flags
        agentic-ai-lab-docker-sandbox-profile-config
        agentic-ai-lab-docker-sandbox-profile-derive-config)

(def (agentic-ai-lab-docker-sandbox-config-flags profiles . maybe-user-config)
  (if (null? maybe-user-config)
    (yuanxu-product-field-rows
     (:backend-capability-registry
      agentic-ai-lab-docker-sandbox-backend-capability-registry)
     (:config profiles))
    (yuanxu-product-field-rows
     (:backend-capability-registry
      agentic-ai-lab-docker-sandbox-backend-capability-registry)
     (:config profiles)
     (:user-config (car maybe-user-config)))))

(def (agentic-ai-lab-docker-sandbox-profile-config (name-value : :symbol) (forms : :list))
  (agentic-ai-lab-sandbox-profile-object-config
   agentic-ai-lab-docker-sandbox-profile-object
   'docker
   name-value
   forms))

(def (agentic-ai-lab-docker-sandbox-profile-derive-config parent-profile
                                                          (name-value : :symbol)
                                                          (forms : :list)
                                                          (options : :list))
  (agentic-ai-lab-sandbox-profile-object-derive
   agentic-ai-lab-docker-sandbox-profile-object
   parent-profile
   name-value
   forms
   options))
