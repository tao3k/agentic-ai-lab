;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Boundary: thin re-export of the shared single-pass O(N) Org native-event AST
;;; kernel (`org-contract/doc-ast.ss`) for `(ai-agentic-context +document)`.

(import (only-in "../../org-contract/doc-ast.ss"
                 parse-org-native-events
                 utf8-slice-bytes
                 org-native-events->context-indices))

(export parse-org-native-events
        utf8-slice-bytes
        org-native-events->context-indices)
