;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Declarative Yuanxu Build role for `modules/proof`.
(import (only-in :clan/poo/object .def .o))

(.def Build
  defbuild-script:
  (.o spec: '("types"
        "config"
        "func"
        "projections/authorized-effect-evidence"
        "projections/composition-facts"
        "projections/generated/proof-case-vector-v1"
        "projections/proof-case-projection"
        "projections/proof-case-vector"
        "projections/proof-fact-wire"
        "projections/proof-ffi-bridge"
        "projections/proof-gate-bundle"
        "projections/proof-gate-decision"
        "projections/proof-gate-receipts"
        "objects"
        "interface")))
