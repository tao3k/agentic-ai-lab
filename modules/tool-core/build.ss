;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Declarative Yuanxu Build role for `modules/tool-core`.
(import (only-in :clan/poo/object .def .o))

(.def Build
  defbuild-script:
  (.o spec: '("types"
        "func"
        "calling-control"
        "objects-builtin"
        "objects-catalog"
        "objects-handoff"
        "objects-policy-refs"
        "objects-receipt"
        "objects-spec"
        "objects-support"
        "objects-validation"
        "syntax"
        "config"
        "objects"
        "interface")))
