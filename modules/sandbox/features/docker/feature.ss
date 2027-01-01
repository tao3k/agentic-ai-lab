;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;;
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Boundary: Yuanxu Feature refinement object for `(sandbox +docker)`.

(import (only-in :clan/poo/object .o object?)
        "objects.ss"
        "config.ss"
        "profile-interface.ss")

(export SandboxDockerExports
        EnableSandboxDocker)

(def SandboxDockerExports
  (.o (backend := 'docker)
      (library := 'tao3k/agentic-ai-lab/modules/sandbox/features/docker/interface)
      (profile-config := agentic-ai-lab-docker-sandbox-profile-config)
      (profile-prototype := docker-sandbox-profile)
      (profile-object := agentic-ai-lab-docker-sandbox-profile-object)
      (capability-registry := agentic-ai-lab-docker-sandbox-backend-capability-registry)
      (module-bundles := agentic-ai-lab-docker-sandbox-module-bundles)))

(def (EnableSandboxDocker (inherited :~ object?))
  (.o (:: self inherited)
      (docker := SandboxDockerExports)))
