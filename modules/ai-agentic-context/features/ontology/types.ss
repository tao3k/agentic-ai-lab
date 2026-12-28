;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Boundary: Feature contract & core Open-Ontology struct types for
;;; `(ai-agentic-context +ontology)` (`Theorems 135-136`).

(import (only-in :clan/poo/object .ref .slot? object?)
        (only-in :clan/poo/type Type. define-type))

(export
  ContextOntologyFeatureContract
  (struct-out context-ontology-contract))

(declare (block) (standard-bindings) (extended-bindings))

(define-type (ContextOntologyFeatureContract @ Type.)
  identity: 'ai-agentic-context/ontology-feature
  .element?: (lambda (scope)
    (and (object? scope)
         (.slot? scope 'ontology)
         (object? (.ref scope 'ontology)))))

;;; Open-Ontology Algebraic-Role Contract (`Theorems 135-136`):
;;;   Maps arbitrary domain/language node & edge labels onto pure algebraic
;;;   roles (`assert` | `quote` for nodes; `propagate` | `invalidate` | `ignore`
;;;   with direction `forward` | `reverse` for edges). Any unregistered node
;;;   label defaults to Open-World `assert`.
(defstruct context-ontology-contract
  ((node-roles         : :t)     ;; hash-table: downcase(label) -> 'assert | 'quote
   (edge-roles         : :t)     ;; hash-table: upcase(label)   -> (role . dir)
   (id-prop-keys       : :list)  ;; preferred identity property slot names (+ open positional fallback)
   (val-prop-keys      : :list)  ;; preferred value property slot names (+ open positional fallback)
   (quote-prop-keys    : :list)  ;; preferred verbatim quote property slot names
   (cascade-prop-keys  : :list)  ;; preferred causal replacement property slot names
   (custom-label-count : :fixnum))
  transparent: #t
  final: #t)
