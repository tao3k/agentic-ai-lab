;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Declarative Yuanxu Build role for `modules/query`.
(import (only-in :clan/poo/object .def .o))

(.def Build
  defbuild-script:
  (.o spec: '("types"
        "prototypes"
        "config"
        "func"
        "semantic/funcs"
        "gql"
        "languages"
        "contracts"
        "rust-ir"
        "scheme-graph"
        "scheme-select"
        "orgize-source"
        "semantic/boundary-namespace"
        "semantic/context-restriction"
        "semantic/org-native-scan"
        "org-agenda"
        "semantic/org-native-projection-scan"
        "semantic/organization-bundle"
        "semantic/organization-bundle-kernel"
        "semantic/organization-bundle-shadow"
        "semantic/orgize-interface"
        "objects"
        "interface")))
