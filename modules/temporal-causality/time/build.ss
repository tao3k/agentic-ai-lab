;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Declarative Yuanxu Build role for `modules/temporal-causality/time`.
(import (only-in :clan/poo/object .def .o))

(.def Build
  defbuild-script:
  (.o spec: '("types"
        "func"
        "bitemporal-cone"
        "uncertainty-funs"
        "uncertainty-objects"
        "uncertainty-types"
        "watermark-funs"
        "watermark-objects"
        "watermark-types"
        "objects"
        "interface")))
