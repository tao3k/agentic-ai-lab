;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;;
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Boundary: Yuanxu Feature refinement object for `(sandbox +nono)`.

(import (only-in :clan/poo/object .o object?)
        "objects.ss"
        "config.ss"
        "profile-interface.ss"
        "adapter.ss")

(export SandboxNonoExports
        EnableSandboxNono)

(def SandboxNonoExports
  (.o (backend := 'nono)
      (library := 'tao3k/agentic-ai-lab/modules/sandbox/features/nono/interface)
      (profile-config := agentic-ai-lab-nono-sandbox-profile-config)
      (profile-derive-config := agentic-ai-lab-nono-sandbox-profile-derive-config)
      (profile-prototype := nono-sandbox-profile)
      (profile-object := agentic-ai-lab-nono-sandbox-profile-object)
      (capability-registry := agentic-ai-lab-nono-sandbox-backend-capability-registry)
      (module-bundles := agentic-ai-lab-nono-sandbox-module-bundles)
      (make-profile := make-nono-agent-sandbox-profile)
      (make-profile-descriptor := make-nono-agent-sandbox-profile-descriptor)))

(def (EnableSandboxNono (inherited :~ object?))
  (.o (:: self inherited)
      (nono := SandboxNonoExports)))
