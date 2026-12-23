;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;;
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Boundary: model-core field-row quotation macro.

(export agentic-ai-lab-model-field-rows)

;; agentic-ai-lab-model-field-rows
;;   : (-> FieldRow... Alist)
(defrules agentic-ai-lab-model-field-rows ()
  ((_ (field value) ...)
   (list (cons 'field value) ...)))
