;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;;
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Boundary: explicit filesystem loader for exported `.cedar` policy artifacts.
;;; Invariant: keeps pure `func.ss` free of filesystem I/O.
(import (only-in :std/misc/ports read-all-as-string)
        (only-in :tao3k/agentic-ai-lab/modules/authorization/providers/cedar/values
                 agentic-ai-lab-cedar-policy))

(export agentic-ai-lab-cedar-policy-file)

(def (agentic-ai-lab-cedar-policy-file identity path)
  (unless (and (string? path)
               (>= (string-length path) 6)
               (string=? (substring path (- (string-length path) 6)
                                    (string-length path))
                         ".cedar"))
    (error "Cedar policy file must be an exported .cedar artifact" path))
  (agentic-ai-lab-cedar-policy
   identity
   (call-with-input-file path read-all-as-string)))
