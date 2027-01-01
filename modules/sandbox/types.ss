;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;;
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Boundary: canonical Sandbox Yuanxu module scope contracts and types.

(import "profile-contract.ss"
        "config-contract.ss"
        (only-in :clan/poo/object .cc .ref .slot? object?)
        (only-in :clan/poo/type define-type Type. Record List))

(export SandboxScope
        SandboxProfilesScopeContract
        (import: "profile-contract.ss")
        (import: "config-contract.ss"))

(define-type (SandboxScope @ Type.)
  identity: 'sandbox/scope
  .element?: (lambda (value)
               (and (object? value)
                    (.slot? value 'library)
                    (eq? (.ref value 'library) 'tao3k/agentic-ai-lab/modules/sandbox/interface))))

;; A Profile module publishes validated business values through the ordinary
;; module protocol. This is a scope contract, not a Profile loader.
(def SandboxProfilesScopeContract
  (.cc (Record profiles: (list (List AgenticAILabSandboxProfileContract)))
       identity: 'sandbox/profiles-scope))
