;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;;
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Canonical Sandbox Yuanxu module interface.
;;; Unifies core sandbox profiles, resource contracts, requests, policies, and
;;; Marlin handoff; backend implementations (+nono, +docker, +cube) and
;;; declarative fan-out (+fanout) compose as Yuanxu Features under ./features/.

(import (only-in :clan/poo/object .def .o)
        "types.ss"
        "objects.ss"
        "func.ss"
        "config.ss"
        "profile-validation.ss"
        "resource-contract.ss"
        "policy-support/projection-syntax.ss"
        "policy-support/policy-core.ss"
        "policy-support/policy-backend-capability.ss"
        "policy-support/policy-backend-validation.ss"
        "policy-support/policy-profile-core.ss"
        "policy-support/policy-profile-validation.ss"
        "profile-support/prototype.ss"
        "profile-support/authoring.ss"
        "profile-support/derivation.ss"
        "profile-support/resolve.ss"
        "core-objects.ss"
        "exports.ss")

(export Sandbox
        (import: "types.ss")
        (import: "objects.ss")
        (import: "func.ss")
        (import: "config.ss")
        (import: "profile-validation.ss")
        (import: "resource-contract.ss")
        (import: "policy-support/projection-syntax.ss")
        (import: "policy-support/policy-core.ss")
        (import: "policy-support/policy-backend-capability.ss")
        (import: "policy-support/policy-backend-validation.ss")
        (import: "policy-support/policy-profile-core.ss")
        (import: "policy-support/policy-profile-validation.ss")
        (import: "profile-support/prototype.ss")
        (import: "profile-support/authoring.ss")
        (import: "profile-support/derivation.ss")
        (import: "profile-support/resolve.ss")
        (import: "core-objects.ss")
        (import: "exports.ss"))

(.def Sandbox
  identity: 'sandbox
  tags: '(sandbox isolation agent policy)
  core: (.o (scope-contract := SandboxScope)
            (exports := SandboxExports.))
  features: '(nono docker cube fanout))
