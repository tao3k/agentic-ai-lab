;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Declarative Yuanxu Build role for `modules/d2`.
(import (only-in :clan/poo/object .def .o))

(.def Build
  defbuild-script:
  (.o spec: '("types"
        "config"
        "ascent"
        "ascent-composition"
        "ascent-explanation"
        "ascent-inspection"
        "ascent-review"
        "ascent-authoring"
        "ascent-scene"
        "ascent-teaching"
        "profiles/context-evolution"
        "func"
        "objects"
        "interface")))
