;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Declarative Yuanxu Build role for `modules/temporal-causality/impact`.
(import (only-in :clan/poo/object .def .o))

(.def Build
  defbuild-script:
  (.o spec: '("types"
        "func"
        "refresh-funs"
        "refresh-objects"
        "refresh-types"
        "scope-funs"
        "scope-objects"
        "scope-types"
        "objects"
        "interface")))
