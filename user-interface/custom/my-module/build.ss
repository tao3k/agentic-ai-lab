;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Declarative Yuanxu Build role for `user-interface/custom/my-module`.
(import (only-in :clan/poo/object .def .o))

(.def Build
  defbuild-script:
  (.o spec: '("types"
        "config"
        "func"
        "cases/cicd"
        "cases/cicd-owner"
        "cases/durable-artifact"
        "cases/durable-operation-bridge"
        "cases/durable-owner"
        "cases/durable-recovery"
        "cases/durable-runtime-store-handoff"
        "cases/durable-runtime-store-operations"
        "cases/funflow-cicd"
        "cases/loop-engine"
        "cases/loop-engine-owner"
        "cases/memory-core"
        "cases/poo-introspection"
        "cases/runtime-owner"
        "cases/sandbox-durable"
        "cases/session"
        "cases/session-agent-graph"
        "cases/session-agent-param"
        "cases/session-communication"
        "cases/session-materialization"
        "cases/session-memory-durable"
        "cases/session-owner"
        "cases/session-policy"
        "cases/session-registry"
        "cases/session-selector"
        "cases/session-transform"
        "cases/tool-core"
        "profiles/agent-sandbox-audit"
        "profiles/all"
        "profiles/cicd"
        "profiles/loops"
        "profiles/object-extension"
        "profiles/session"
        "profiles/task"
        "objects"
        "interface")))
