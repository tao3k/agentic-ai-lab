;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;;
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Boundary: loop-engine runtime agent row/list projection helpers.
;;; Invariant: helpers are pure datum transforms over already-materialized
;;; receipt rows; they do not realize runtime sessions or tool calls.

(import (only-in :std/list/list delete-duplicates/hash)
        "core.ss")

(export agentic-ai-lab-loop-engine-runtime-agent-field-values
        agentic-ai-lab-loop-engine-runtime-agent-flat-field-values
        agentic-ai-lab-loop-engine-runtime-agent-unique)

;;; Field projection preserves row order for receipt comparison.
(def (agentic-ai-lab-loop-engine-runtime-agent-field-values (rows : :list) (key : :symbol))
  (map (lambda (row)
         (agentic-ai-lab-user-loop-engine-intent-ref row key #f))
       rows))

;;; Flat field projection preserves row and in-row order without building
;;; intermediate nested rows.
(def (agentic-ai-lab-loop-engine-runtime-agent-flat-field-values (rows : :list) (key : :symbol))
  (reverse
   (foldl (lambda (row vals)
            (let (value
                  (agentic-ai-lab-user-loop-engine-intent-ref row key #f))
              (cond
               ((not value) vals)
               ((list? value) (foldl cons vals value))
               (else (cons value vals)))))
          '()
          rows)))

;;; Uniqueness keeps the first visible declaration for topology diagnostics.
(def (agentic-ai-lab-loop-engine-runtime-agent-unique (vals : :list))
  (delete-duplicates/hash vals from-end?: #t))
