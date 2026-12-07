;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;;
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Boundary: audit-friendly downstream agent sandbox profile declarations.
;;; Invariant: imported by tests as an independent module; it does not execute.

(import :clan/poo/object
        (only-in :tao3k/agentic-ai-lab/modules/sandbox/profile-support/prototype
                 agentic-ai-lab-sandbox-profile-prototypes)
        :tao3k/agentic-ai-lab/modules/sandbox/profile-interface
        :tao3k/agentic-ai-lab/modules/sandbox/features/nono/config
        :tao3k/agentic-ai-lab/modules/sandbox/features/nono/profile-interface
        :tao3k/agentic-ai-lab/modules/workflow/scenario/configuration/selection-policy)

(export agentic-ai-lab-custom-module-agent-sandbox-audit-module)

(def agentic-ai-lab-custom-module-agent-sandbox-audit-module
  (let ((audit-base-capabilities
       '(process-run filesystem-read filesystem-write tmpdir))
      (audit-branch-capabilities
       '(process-run filesystem-read tmpdir cache-mount))
      (cache-capabilities
       '(cache-mount))
      (audit-base-metadata
       '((intent . agent-audit-base)
         (scope . custom-module)
         (split . project)))
      (audit-session-metadata
       '((intent . agent-audit-session)
         (split . session)))
      (audit-branch-metadata
       '((intent . agent-audit-branch)
         (scope . custom-module)
         (split . branch)))
      (audit-session-name 'agent/audit-session)
      (audit-base-name 'agent/audit-base)
      (audit-branch-name 'agent/audit-branch)
      (session-scope 'session)
      (branch-scope 'branch))
  (let ()
    (.def (agent/audit-base @ nono-sandbox-profile
                            network capabilities resources metadata)
      network: (deny-network)
      capabilities: audit-base-capabilities
      resources: =>.+ readwrite-project-workspace-resources
      metadata: => (lambda (super-metadata)
                     (append super-metadata audit-base-metadata)))
    (.def (agent/audit-session @ agent/audit-base
                               network capabilities resources metadata)
      network: (allowlisted-network "github.com")
      capabilities: => (lambda (super-capabilities)
                         (append super-capabilities cache-capabilities))
      resources: =>.+ runtime-volume-resources
      (metadata (super-metadata)
        (profile-derivation-metadata
         (super-metadata)
         audit-session-name
         audit-base-name
         session-scope
         "agent-session"
         audit-session-metadata)))
    (.def (agent/audit-branch @ agent/audit-session
                              network capabilities resources metadata)
      network: (deny-network)
      capabilities: audit-branch-capabilities
      resources: =>.+ readonly-project-workspace-resources
      (metadata (super-metadata)
        (profile-derivation-metadata
         (super-metadata)
         audit-branch-name
         audit-session-name
         branch-scope
         "feature/agent-sandbox-audit"
         audit-branch-metadata)))
    (agentic-ai-lab-product-use-module 'nono-sandbox
      (agentic-ai-lab-nono-sandbox-config-flags 'ffi (agentic-ai-lab-sandbox-profile-prototypes (agent/audit-base agent/audit-base) (agent/audit-session agent/audit-session) (agent/audit-branch agent/audit-branch))
        '((binding ffi)
(.def (agent/audit-base @ nono-sandbox-profile
                            network capabilities resources metadata)
      network: (deny-network)
      capabilities: audit-base-capabilities
      resources: =>.+ readwrite-project-workspace-resources
      metadata: => (lambda (super-metadata)
                     (append super-metadata audit-base-metadata)))
(.def (agent/audit-session @ agent/audit-base
                               network capabilities resources metadata)
      network: (allowlisted-network "github.com")
      capabilities: => (lambda (super-capabilities)
                         (append super-capabilities cache-capabilities))
      resources: =>.+ runtime-volume-resources
      (metadata (super-metadata)
        (profile-derivation-metadata
         (super-metadata)
         audit-session-name
         audit-base-name
         session-scope
         "agent-session"
         audit-session-metadata)))
(.def (agent/audit-branch @ agent/audit-session
                              network capabilities resources metadata)
      network: (deny-network)
      capabilities: audit-branch-capabilities
      resources: =>.+ readonly-project-workspace-resources
      (metadata (super-metadata)
        (profile-derivation-metadata
         (super-metadata)
         audit-branch-name
         audit-session-name
         branch-scope
         "feature/agent-sandbox-audit"
         audit-branch-metadata)))))))))
