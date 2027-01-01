;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Declarative Yuanxu Build role for `modules/durable`.
(import (only-in :clan/poo/object .def .o))

(.def Build
  defbuild-script:
  (.o spec: '("types"
        "agenda"
        "policy"
        "work/contracts"
        "work/claims-engine"
        "work/scheduler"
        "work/entities"
        "work/detour-engine"
        "work"
        "func"
        "workspace-recovery-host"
        "objects"
        "config"
        "interface")))
