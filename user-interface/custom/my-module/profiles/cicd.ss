;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;;
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Boundary: CI/CD downstream sandbox profile declarations.
;;; Invariant: standalone module; it does not execute workflows.

(import :clan/poo/object
        (only-in :tao3k/agentic-ai-lab/modules/sandbox/profile-support/prototype
                 agentic-ai-lab-sandbox-profile-prototypes)
        :tao3k/agentic-ai-lab/modules/sandbox/profile-interface
        :tao3k/agentic-ai-lab/modules/sandbox/features/nono/config
        :tao3k/agentic-ai-lab/modules/sandbox/features/nono/profile-interface
        :tao3k/agentic-ai-lab/modules/workflow/scenario/configuration/selection-policy)

(export agentic-ai-lab-custom-my-module-cicd-module)

(def agentic-ai-lab-custom-my-module-cicd-module
  (let ((check-capabilities
       '(process-run filesystem-read tmpdir))
      (build-capabilities
       '(process-run filesystem-read filesystem-write tmpdir cache-mount))
      (check-metadata
       '((intent . ci-check)
         (scope . cicd)
         (stage . check)))
      (build-metadata
       '((intent . ci-build)
         (scope . cicd)
         (stage . build)
         (artifacts . export)))
      (release-metadata
       '((intent . cd-release)
         (scope . cicd)
         (stage . release)
         (manual-gate . required)))
      (promote-metadata
       '((intent . artifact-promote)
         (scope . cicd)
         (stage . promote)
         (artifacts . consume))))
  (let ()
    (.def (ci/check @ nono-sandbox-profile)
      network: (deny-network)
      capabilities: check-capabilities
      resources: =>.+ readonly-project-workspace-resources
      metadata: => (lambda (super-metadata)
                     (append super-metadata check-metadata)))
    (.def (ci/build @ ci/check)
      network: (allowlisted-network "github.com" "crates.io")
      capabilities: build-capabilities
      resources: =>.+ readwrite-project-workspace-resources
      metadata: => (lambda (super-metadata)
                     (append super-metadata build-metadata)))
    (.def (cd/release @ ci/build)
      network: (allowlisted-network "github.com" "ghcr.io")
      resources: =>.+ readwrite-project-workspace-resources
      metadata: => (lambda (super-metadata)
                     (append super-metadata release-metadata)))
    (.def (cicd/artifact-promote @ ci/build)
      network: (allowlisted-network "artifact-store.internal" "github.com")
      resources: =>.+ readwrite-project-workspace-resources
      metadata: => (lambda (super-metadata)
                     (append super-metadata promote-metadata)))
    (agentic-ai-lab-product-use-module 'nono-sandbox
      (agentic-ai-lab-nono-sandbox-config-flags 'ffi (agentic-ai-lab-sandbox-profile-prototypes (ci/check ci/check) (ci/build ci/build) (cd/release cd/release) (cicd/artifact-promote cicd/artifact-promote))
        '((binding ffi)
(.def (ci/check @ nono-sandbox-profile)
      network: (deny-network)
      capabilities: check-capabilities
      resources: =>.+ readonly-project-workspace-resources
      metadata: => (lambda (super-metadata)
                     (append super-metadata check-metadata)))
(.def (ci/build @ ci/check)
      network: (allowlisted-network "github.com" "crates.io")
      capabilities: build-capabilities
      resources: =>.+ readwrite-project-workspace-resources
      metadata: => (lambda (super-metadata)
                     (append super-metadata build-metadata)))
(.def (cd/release @ ci/build)
      network: (allowlisted-network "github.com" "ghcr.io")
      resources: =>.+ readwrite-project-workspace-resources
      metadata: => (lambda (super-metadata)
                     (append super-metadata release-metadata)))
(.def (cicd/artifact-promote @ ci/build)
      network: (allowlisted-network "artifact-store.internal" "github.com")
      resources: =>.+ readwrite-project-workspace-resources
      metadata: => (lambda (super-metadata)
                     (append super-metadata promote-metadata)))))))))
