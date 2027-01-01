;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Declarative Yuanxu Build role for `modules/session`.
(import (only-in :clan/poo/object .def .o))

(.def Build
  defbuild-script:
  (.o spec: '("types"
        "agent"
        "agent-param"
        "communication"
        "config-policy-syntax"
        "config-session-runtime"
        "config-session-syntax-agent-node"
        "config-session-syntax-communication"
        "config-session-syntax-core"
        "config-session-syntax-materialization"
        "config-session-syntax-selector"
        "descriptor"
        "funs-identity"
        "lifecycle-gate"
        "materialization"
        "objects-attempt"
        "funs-attempt"
        "func"
        "objects-core"
        "objects-graph"
        "objects-handoff"
        "policy-core"
        "policy-families"
        "policy-permissions"
        "policy-syntax"
        "policy-tool-grant"
        "policy-validation-catalog"
        "policy-validation-communication"
        "policy-validation-receipt-core"
        "policy-validation-receipt-projection"
        "policy-validation-support"
        "presentation"
        "receipt-projection"
        "receipt-syntax"
        "registry"
        "runtime-context-recovery"
        "selector"
        "syntax"
        "config"
        "transform"
        "transform-support/memory-intent"
        "objects"
        "interface")))
