;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;;
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Shared indexing algorithms for semantic models.

(import (only-in :std/list/list delete-duplicates/hash))

(export agentic-ai-lab-semantic-index-by agentic-ai-lab-semantic-subset?
        agentic-ai-lab-semantic-unique-count
        agentic-ai-lab-semantic-adjacent-duplicate-identities)

;; Keep the leftmost value so indexing preserves prior duplicate resolution.
(def (agentic-ai-lab-semantic-index-by (identity-of : :procedure) (vals : :list))
  (let (index (make-hash-table))
    (for-each
     (lambda (value)
       (let (identity (identity-of value))
         (unless (hash-key? index identity)
           (hash-put! index identity value))))
     vals)
    index))

(def (agentic-ai-lab-semantic-subset? (child : :list) (parent : :list)) => :boolean
  (let (parent-index (make-hash-table))
    (for-each (lambda (value) (hash-put! parent-index value #t)) parent)
    (if (andmap (lambda (value) (hash-key? parent-index value)) child) #t #f)))

(def (agentic-ai-lab-semantic-unique-count (vals : :list)) => :fixnum
  (length (delete-duplicates/hash vals)))

;; The caller supplies sorted values. Empty and singleton collections are
;; valid; each adjacent duplicate preserves the former diagnostic cardinality.
(def (agentic-ai-lab-semantic-adjacent-duplicate-identities (identity-of : :procedure) (vals : :list))
  (let loop ((rest vals) (present? #f) (previous #f) (duplicates-rev '()))
    (if (null? rest)
      (reverse duplicates-rev)
      (let (identity (identity-of (car rest)))
        (loop (cdr rest) #t identity
              (if (and present? (equal? previous identity))
                (cons identity duplicates-rev)
                duplicates-rev))))))
