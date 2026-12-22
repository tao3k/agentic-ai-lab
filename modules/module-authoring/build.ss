;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Declarative Yuanxu Build role for `modules/module-authoring`.
(import (only-in :clan/poo/object .def .o))

(.def Build
  defbuild-script:
  (.o spec: '("types"
        "module-config-syntax"
        "config"
        "module-descriptor"
        "module-interface"
        "module-option-projection"
        "module-source-collection"
        "func"
        "semantic-module"
        "source-policy"
        "source-registry"
        "objects"
        "interface")))
