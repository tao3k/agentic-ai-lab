;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;;
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Boundary: Yuanxu Feature refinement object for `(sandbox +cube)`.

(import (only-in :clan/poo/object .o object?)
        "objects.ss"
        "config.ss"
        "profile-interface.ss"
        "adapter.ss")

(export SandboxCubeExports
        EnableSandboxCube)

(def SandboxCubeExports
  (.o (backend := 'cube)
      (library := 'tao3k/agentic-ai-lab/modules/sandbox/features/cube/interface)
      (profile-config := agentic-ai-lab-cubeSandbox-profile-config)
      (profile-prototype := cubeSandbox-profile)
      (profile-object := agentic-ai-lab-cubeSandbox-profile-object)
      (capability-registry := agentic-ai-lab-cubeSandbox-backend-capability-registry)
      (module-bundles := agentic-ai-lab-cubeSandbox-module-bundles)
      (make-profile := make-cube-agent-sandbox-profile)
      (make-profile-descriptor := make-cube-agent-sandbox-profile-descriptor)))

(def (EnableSandboxCube (inherited :~ object?))
  (.o (:: self inherited)
      (cube := SandboxCubeExports)))
