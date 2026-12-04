;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;;
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Canonical Sandbox Yuanxu module interface.
;;; Unifies core sandbox profiles, resource contracts, requests, policies, and
;;; Marlin handoff; backend implementations (+nono, +docker, +cube) and
;;; declarative fan-out (+fanout) compose as Yuanxu Features under ./features/.

(import (only-in :clan/poo/object .def .o)
        "base.ss"
        "profile-core.ss"
        "core-objects.ss"
        "exports.ss")

(export Sandbox
        (import: "base.ss")
        (import: "profile-core.ss")
        (import: "core-objects.ss")
        (import: "exports.ss"))

(.def Sandbox
  identity: 'sandbox
  tags: '(sandbox isolation agent policy)
  core: (.o (scope-contract := SandboxScope)
            (exports := SandboxExports.))
  features: '(nono docker cube fanout))
