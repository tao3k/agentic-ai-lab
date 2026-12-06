;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Package-scoped O(k) compile-time short cross-module importer for Agentic AI Lab.
;;; Expands strictly into exact Gerbil `(import ...)` clauses touching only the
;;; explicitly named modules under `:tao3k/agentic-ai-lab/modules`.
(import (only-in :tao3k/yuanxu/lang use-modules define-module-importer))
(export use-modules define-module-importer use-lab-modules)

(define-module-importer use-lab-modules :tao3k/agentic-ai-lab/modules)
