;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;;
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Boundary: loop-engine configuration facade for existing config consumers.
;;; Invariant: interface.ss is the sole public module entrypoint; macro syntax
;;; lives in syntax.ss.

(import "syntax.ss"
        "core.ss"
        "policy-extension.ss"
        "runtime.ss"
        "runtime-projection.ss")

(export (import: "syntax.ss")
        (import: "core.ss")
        (import: "policy-extension.ss")
        (import: "runtime.ss")
        (import: "runtime-projection.ss"))
