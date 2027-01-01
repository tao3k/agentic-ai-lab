;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Declarative Yuanxu Build role for `modules/services/opentofu`.
(import (only-in :clan/poo/object .def .o))

(.def Build
  defbuild-script:
  (.o spec: '("config"
        "aws-hash"
        "contracts"
        "types"
        "collections"
        "cty"
        "execution"
        "source"
        "func"
        "objects"
        "package-build"
        "interface")))
