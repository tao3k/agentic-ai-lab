;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;;
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Boundary: thin quotation macros for legacy agent sandbox profile recipes.
;;; Invariant: macros expand only to inert POO profile data via config-form-support.

(import :tao3k/agentic-ai-lab/modules/sandbox/config-form-support)

(export agentic-ai-lab-sandbox-profile
        agentic-ai-lab-sandbox-profiles)

;; agentic-ai-lab-sandbox-profile
;;   : (-> Symbol SandboxProfileForm... PooSandboxProfile)
;;   | contract: expands one profile row into inert POO data only
(defrules agentic-ai-lab-sandbox-profile ()
  ((_ name form ...)
   (agentic-ai-lab-sandbox-profile-config 'name '(form ...))))

;; agentic-ai-lab-sandbox-profiles
;;   : (-> SandboxProfileRow... [PooSandboxProfile])
;;   | contract: preserves declaration order for agent/tool presentation
(defrules agentic-ai-lab-sandbox-profiles ()
  ((_)
   '())
  ((_ (name form ...) profile-clause ...)
   (cons (agentic-ai-lab-sandbox-profile name form ...)
         (agentic-ai-lab-sandbox-profiles profile-clause ...))))
