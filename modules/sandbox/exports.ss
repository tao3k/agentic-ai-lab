;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;;
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Boundary: published core Sandbox scope object validated against SandboxScope.

(import (only-in :clan/poo/object .o)
        "objects.ss"
        "config.ss"
        "profile-core.ss")

(export SandboxExports.)

(def SandboxExports.
  (.o (library := 'tao3k/agentic-ai-lab/modules/sandbox/interface)
      (profile-prototype := SandboxProfile.)
      (profiles-prototype := SandboxProfiles.)
      (default-profiles := agentic-ai-lab-default-sandbox-profiles)
      (core-profile-object := agentic-ai-lab-sandbox-core-profile-object)))
