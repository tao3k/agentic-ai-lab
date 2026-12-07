;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;;
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Boundary: user-facing agent sandbox profile declarations.
;;; Invariant: profiles are inert data until a runtime bridge consumes them.

(import (only-in "func.ss"
                 agentic-ai-lab-sandbox-profile-names
                 agenticAiLabSandboxProfilesPresentation)
        :tao3k/agentic-ai-lab/modules/sandbox/profile
        :tao3k/agentic-ai-lab/modules/sandbox/profile-contract
        :tao3k/agentic-ai-lab/modules/sandbox/config-form-support)

(export agentic-ai-lab-sandbox-profile-kind
        AgenticAILabSandboxProfileContract
        agentic-ai-lab-sandbox-profile-contract-admitted?
        agentic-ai-lab-sandbox-profile-type-contract->alist
        agentic-ai-lab-require-sandbox-profile-contract!
        agentic-ai-lab-sandbox-profiles-presentation-kind
        agentic-ai-lab-sandbox-profile-config
        agentic-ai-lab-default-sandbox-profiles
        agentic-ai-lab-default-sandbox-profile-names
        agentic-ai-lab-default-sandbox-profile-presentation)

;;; Built-in sandbox profiles are upstream defaults, not user init content. A
;;; downstream project can select or override them later without owning backend
;;; policy recipes in its root configuration file.
;; : PooSandboxProfileList
;; | PooSandboxProfileList = [PooSandboxProfile]
(def agentic-ai-lab-default-sandbox-profiles
  (list
   (agentic-ai-lab-sandbox-profile-config
    'agent/nono
    '((backend nono)
      (network deny-by-default)
      (capabilities process-run filesystem-read filesystem-write tmpdir)
      (resources (filesystem
                  (scope . project-workspace)
                  (paths
                   ((role . project-workspace)
                    (source . ".")
                    (project-marker . "gerbil.pkg")
                    (mode . read-write)))
                  (access . read-write))
                 (cpu . 2)
                 (memory . "4Gi")
                 (timeout-ms . 300000))
      (metadata (intent . coding-agent) (risk . high-demand))))
   (agentic-ai-lab-sandbox-profile-config
    'agent/cube
    '((backend cube cube-local)
      (network allowlisted "github.com" "crates.io")
      (capabilities process-run filesystem-read cache-mount)
      (resources (filesystem
                  (scope . snapshot)
                  (snapshot . clone)
                  (access . read-only))
                 (cpu . 4)
                 (memory . "8Gi")
                 (timeout-ms . 600000))
      (metadata (intent . ci-agent) (risk . hermetic))))
   (agentic-ai-lab-sandbox-profile-config
    'agent/docker
    '((backend docker docker-local)
      (network allowlisted "ghcr.io" "docker.io")
      (capabilities process-run filesystem-read filesystem-write tmpdir)
      (resources (filesystem
                  (scope . volume)
                  (materialized-by . runtime)
                  (mounts . runtime)
                  (access . read-write))
                 (cpu . 2)
                 (memory . "4Gi")
                 (timeout-ms . 300000))
      (metadata (intent . container-agent) (risk . image-runtime))))))

(def agentic-ai-lab-default-sandbox-profile-names
  (agentic-ai-lab-sandbox-profile-names agentic-ai-lab-default-sandbox-profiles))

;;; Default profile presentation is a stable upstream receipt for downstream
;;; user interfaces that should not duplicate nono/cube policy recipes.
;; : (-> Unit POOObject)
(def agentic-ai-lab-default-sandbox-profile-presentation
  (cut agenticAiLabSandboxProfilesPresentation agentic-ai-lab-default-sandbox-profiles))
