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
        "proof-abi.ss"
        "runtime-base.ss"
        "runtime-capability.ss"
        "runtime-agent.ss"
        "runtime-intent-receipts.ss"
        "runtime-intent-snapshot.ss"
        "runtime-intent-request.ss"
        "runtime-intent-manifest.ss"
        "runtime-intent-handoff.ss"
        "runtime-projection.ss"
        "result-contract.ss")

(export (import: "syntax.ss")
        (import: "core.ss")
        (import: "policy-extension.ss")
        (import: "proof-abi.ss")
        (import: "runtime-base.ss")
        (import: "runtime-capability.ss")
        (import: "runtime-agent.ss")
        (import: "runtime-intent-receipts.ss")
        (import: "runtime-intent-snapshot.ss")
        (import: "runtime-intent-request.ss")
        (import: "runtime-intent-manifest.ss")
        (import: "runtime-intent-handoff.ss")
        (import: "runtime-projection.ss")
        (import: "result-contract.ss"))
