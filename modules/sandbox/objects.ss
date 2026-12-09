;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;;
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Boundary: public inert sandbox profile, request, and resource objects.

(import "profile-data.ss"
        "profile-validation.ss"
        "profile-descriptor.ss"
        "profile-projection.ss"
        "request-field.ss"
        "request-validation.ss"
        "request-builder.ss"
        "request-macro.ss"
        "request-accessor.ss"
        "resource.ss"
        (only-in :clan/poo/object .def .get .ref)
        (only-in "types.ss" agentic-ai-lab-sandbox-profile-kind SandboxProfilesScopeContract)
        (only-in "func.ss" normalize-sandbox-profile agenticAiLabSandboxProfilesPresentation)
        (only-in "config-projection.ss" sandbox-config-profile-list))
(export (import: "profile-data.ss")
        (import: "profile-validation.ss")
        (import: "profile-descriptor.ss")
        (import: "profile-projection.ss")
        (import: "request-field.ss")
        (import: "request-validation.ss")
        (import: "request-builder.ss")
        (import: "request-macro.ss")
        (import: "request-accessor.ss")
        (import: "resource.ss"))
;; Reusable business defaults. A Profile's Config overrides these ordinary
;; slots; it never selects another parser or module loading mechanism.
(.def SandboxProfile.
  kind: agentic-ai-lab-sandbox-profile-kind
  name: 'default
  backend-kind: 'nono
  backend-ref: 'nono
  network-policy: '(deny-by-default)
  capabilities: '(process filesystem tmpdir)
  resource-policy: '()
  metadata: '((declared-by . module-config) (runtime-executed . #f)))

(.def (SandboxProfiles. @ (.get SandboxProfilesScopeContract proto) config profiles)
  ;; A typed config is admitted and projected here; a plain list passes through.
  profiles: (map (lambda (value) (normalize-sandbox-profile SandboxProfile. value))
                 (sandbox-config-profile-list config))
  preview: (agenticAiLabSandboxProfilesPresentation profiles))
(export SandboxProfile. SandboxProfiles.)
