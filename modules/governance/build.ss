;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Declarative Yuanxu Build role for `modules/governance`.
(import (only-in :clan/poo/object .def .o))

(.def Build
  defbuild-script:
  (.o spec: '("types"
        "config"
        "func"
        "evidence/batched-merkle"
        "policy/ai-security-executable-refinement"
        "policy/authorized-effect-token"
        "policy/higher-order-rules"
        "policy/protocol-person-promotion"
        "policy/recovery-decision"
        "policy/strict-mediation"
        "objects"
        "interface")))
