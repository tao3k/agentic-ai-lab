;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;;
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Boundary: Context Memory Feature validation syntax.

(import :tao3k/agentic-ai-lab/modules/ai-agentic-context/features/memory/objects)

(export memory-catalog-validation)

(defrules memory-catalog-validation (metadata)
  ((_ validation-id catalog
      (intent ...)
      (metadata metadata-entry ...))
   (agentic-ai-lab-memory-policy-catalog-validation-receipt
    'validation-id
    catalog
    (list intent ...)
    '(metadata-entry ...)))
  ((_ validation-id catalog
      (intent ...))
   (agentic-ai-lab-memory-policy-catalog-validation-receipt
    'validation-id
    catalog
    (list intent ...))))
