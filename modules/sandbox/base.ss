;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;;
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Boundary: acyclic base facade for core sandbox types, objects, functions,
;;; configuration, and policy-support used by profile-support and interface.ss.

(import "types.ss"
        "objects.ss"
        "func.ss"
        "syntax.ss"
        "config.ss"
        "profile-validation.ss"
        "policy-support/projection-syntax.ss"
        "policy-support/policy.ss")

(export (import: "types.ss")
        (import: "objects.ss")
        (import: "func.ss")
        (import: "syntax.ss")
        (import: "config.ss")
        (import: "profile-validation.ss")
        (import: "policy-support/projection-syntax.ss")
        (import: "policy-support/policy.ss"))
