;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;;
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Boundary: sandbox profile catalog extraction for module-system projections.
;;; Invariant: catalog helpers read user module selections but never resolve runtimes.

(import (only-in :tao3k/agentic-ai-lab/modules/sandbox/func
                 agentic-ai-lab-sandbox-profile?)
        (only-in :tao3k/agentic-ai-lab/modules/sandbox/config
                 agentic-ai-lab-default-sandbox-profiles)
        :tao3k/yuanxu/module-system/selection/objects)

(export agentic-ai-lab-user-module-selection-sandbox-profiles
        agentic-ai-lab-sandbox-profile-catalog-defaults
        agentic-ai-lab-user-config-sandbox-profile-catalog)

;;; Catalog defaults are owned by this facade so inlined catalog helpers do not
;;; leak imported agent-sandbox/config identifiers into callers.
;; : [PooSandboxProfile]
(def agentic-ai-lab-sandbox-profile-catalog-defaults
  agentic-ai-lab-default-sandbox-profiles)

;;; Config rows may mix profile objects with other declarations. Filtering keeps
;;; only validated POO sandbox profiles for downstream runtime handoff catalogs.
(def (agentic-ai-lab-user-module-selection-sandbox-profiles/filter (vals : :list)) => :list
  (cond
   ((null? vals) '())
   ((agentic-ai-lab-sandbox-profile? (car vals))
    (cons (car vals)
          (agentic-ai-lab-user-module-selection-sandbox-profiles/filter
           (cdr vals))))
   (else
    (agentic-ai-lab-user-module-selection-sandbox-profiles/filter (cdr vals)))))

;;; Boundary: user module selection sandbox profiles is the policy-visible edge
;;; for sandbox, module-system behavior, keeping validation, lookup, or
;;; projection responsibilities centralized for callers.
(def (agentic-ai-lab-user-module-selection-sandbox-profiles selection) => :list
  (let (entry (yuanxu-user-module-selection-flag-entry selection ':config))
    (if (and entry (pair? entry))
      (agentic-ai-lab-user-module-selection-sandbox-profiles/filter (cdr entry))
      '())))

;;; Boundary: user config sandbox profile catalog add is the policy-visible
;;; edge for sandbox, module-system behavior, keeping validation, lookup, or
;;; projection responsibilities centralized for callers.
(def (agentic-ai-lab-user-config-sandbox-profile-catalog/add selected-modules)
  (using (selected-modules :- :list)
    (cond
   ((null? selected-modules) '())
   (else
    (append
     (agentic-ai-lab-user-module-selection-sandbox-profiles (car selected-modules))
     (agentic-ai-lab-user-config-sandbox-profile-catalog/add
      (cdr selected-modules)))))))

;;; The catalog includes selected module config first, then upstream defaults.
;;; This lets project/session profiles override names while keeping built-ins
;;; available for simple loop-engine profile refs.
(def (agentic-ai-lab-user-config-sandbox-profile-catalog (selected-modules : :list))
  (append (agentic-ai-lab-user-config-sandbox-profile-catalog/add selected-modules)
          agentic-ai-lab-sandbox-profile-catalog-defaults))
