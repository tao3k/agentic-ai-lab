;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Declarative Yuanxu Build role for `modules/loop-engine`.
(import (only-in :clan/poo/object .def .o))

(.def Build
  defbuild-script:
  (.o spec: '("prototypes"
        "contract"
        "control/descriptor"
        "control/governor-core-slot-rows"
        "control/governor-policy-sets"
        "control/human-audit-value-support"
        "control/spec-evolution"
        "control/strategy"
        "control/governor-core"
        "control/governor-policy"
        "control/governor-marlin"
        "control/human-audit"
        "intent-utils"
        "kind-contract"
        "policy-extension-contract"
        "policy-extension-receipt"
        "policy-extension"
        "proof-abi"
        "row-utils"
        "func"
        "object-rows"
        "policy-rows"
        "runtime-vocabulary"
        "sandbox-handoff"
        "core"
        "result-contract"
        "types"
        "runtime-agent-values"
        "runtime-base"
        "runtime-capability"
        "session-agent-graph"
        "runtime-agent-profile-harness"
        "runtime-agent-session"
        "runtime-agent"
        "runtime-intent-receipts"
        "runtime-intent-snapshot"
        "runtime-intent-request"
        "runtime-intent-manifest"
        "runtime-intent-handoff"
        "runtime-projection"
        "syntax"
        "config"
        "presentation"
        "objects"
        "interface")))
