;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Boundary: Feature contract & core Open-Ontology struct types for
;;; `(ai-agentic-context +ontology)` (`Theorems 135-136`).

(import (only-in :clan/poo/object .ref .slot? object?)
        (only-in :clan/poo/type Type. define-type))

(export
  ContextOntologyFeatureContract
  +context-ontology-eight-roles+
  (struct-out context-ontology-contract)
  (struct-out ast-ontology-projection-rule)
  (struct-out ontology-byte-span)
  (struct-out dynamic-grammar-quarantine-receipt)
  (struct-out ontology-ast-node)
  (struct-out ontology-ast-edge)
  (struct-out ontology-ast-projection))

(declare (block) (standard-bindings) (extended-bindings))

(def +context-ontology-eight-roles+
  '(assert quote subsumes aliases transitions contrasts propagate invalidate))

(define-type (ContextOntologyFeatureContract @ Type.)
  identity: 'ai-agentic-context/ontology-feature
  .element?: (lambda (scope)
    (and (object? scope)
         (.slot? scope 'ontology)
         (object? (.ref scope 'ontology)))))

;;; Open-Ontology 8-Role 3-Plane Algebraic Contract (`Theorems 135-136, 164b`):
;;;   Maps arbitrary open-world domain/language node & edge labels onto the 8
;;;   universal algebraic roles across Semantic (`assert | quote | subsumes | aliases`),
;;;   Kinetic (`transitions`), and Dynamic (`contrasts | propagate | invalidate`)
;;;   planes. Any unregistered node label defaults to Open-World `assert`.
(defstruct context-ontology-contract
  ((node-roles         : :t)     ;; hash-table: downcase(label) -> algebraic node role
   (edge-roles         : :t)     ;; hash-table: upcase(label)   -> (role . dir)
   (id-prop-keys       : :list)  ;; preferred identity property slot names (+ open positional fallback)
   (val-prop-keys      : :list)  ;; preferred value property slot names (+ open positional fallback)
   (quote-prop-keys    : :list)  ;; preferred verbatim quote property slot names
   (cascade-prop-keys  : :list)  ;; preferred causal replacement property slot names
   (custom-label-count : :fixnum))
  transparent: #t
  final: #t)

;;; Declarative CST/AST-to-Open-Ontology Homomorphism Rule (`Theorem 164a-d`):
;;;   Lifts `:gerbil-parser` syntax kinds (`DropdownControl`, `OptionItem`,
;;;   `Toolbar`, `StackTraceBlock`, `FuncDef`, etc.) onto the 8-role Open-Ontology
;;;   with optional sibling-ordinal preservation and atomic verbatim span protection.
(defstruct ast-ontology-projection-rule
  ((syntax-kind             : :string)
   (algebraic-role          : :symbol)
   (plane                   : :symbol)
   (parent-kind             : :string)
   (preserve-sibling-order? : :boolean)
   (atomic-verbatim?        : :boolean)
   (id-slot                 : :string)
   (value-slot              : :string))
  transparent: #t
  final: #t)

;;; Engine-agnostic UTF-8 contiguous byte span emitted by `(ai-agentic-context +ontology)`.
(defstruct ontology-byte-span
  ((span-id    : :string)
   (kind       : :symbol)
   (byte-start : :fixnum)
   (byte-end   : :fixnum))
  transparent: #t
  final: #t)

;;; 4-Gate Static Grammar Quarantine Receipt (`Theorem 164a`, owned by `agentic-ai-lab`).
(defstruct dynamic-grammar-quarantine-receipt
  ((admitted?                : :boolean)
   (grammar-name             : :symbol)
   (grammar-dialect          : :symbol)
   (grammar-source           : :string)
   (gate1-meta-grammar-ok?   : :boolean)
   (gate2-lossless-bytes-ok? : :boolean)
   (gate3-bpe-seam-ok?       : :boolean)
   (gate4-ontology-roles-ok? : :boolean)
   (split-bytes-fn           : :t)
   (projection-rules         : :list)
   (ontology-contract        : :t)
   (diagnostics              : :list))
  transparent: #t
  final: #t)

;;; Engine-agnostic AST-to-Ontology Node & Edge emitted downward to inference/workflow consumers.
(defstruct ontology-ast-node
  ((node-id          : :string)
   (syntax-kind      : :string)
   (algebraic-role   : :symbol)
   (plane            : :symbol)
   (parent-id        : :t)
   (sibling-ordinal  : :fixnum)
   (label            : :string)
   (value            : :string)
   (atomic-verbatim? : :boolean)
   (byte-start       : :fixnum)
   (byte-end         : :fixnum)
   (verbatim-slice   : :string)
   (child-ids        : :list))
  transparent: #t
  final: #t)

(defstruct ontology-ast-edge
  ((source-id      : :string)
   (target-id      : :string)
   (edge-kind      : :symbol)   ;; 'ast-child | 'next-sibling | 'ontology-link
   (algebraic-role : :symbol))  ;; one of `+context-ontology-eight-roles+`
  transparent: #t
  final: #t)

(defstruct ontology-ast-projection
  ((stream-id          : :string)
   (nodes              : :list)
   (node-by-id         : :t)
   (edges              : :list)
   (byte-spans         : :list)
   (total-bytes        : :fixnum)
   (lossless-verified? : :boolean))
  transparent: #t
  final: #t)
