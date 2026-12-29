;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Context `+ontology` Feature POO export bundle (`Theorems 135-136`).

(import (only-in :clan/poo/object .o)
        "types.ss"
        "func.ss"
        "ast-grammar-parser.ss")

(export (import: "types.ss")
        (import: "func.ss")
        (import: "ast-grammar-parser.ss")
        ContextOntologyExports
        EnableContextOntology)

(def ContextOntologyExports
  (.o bind-these: #f
      feature-name: 'ontology
      open-world-node-labels?: #t
      contract-bound-edge-roles?: #t
      model-extensible-at-runtime?: #t
      parametric-equivariant?: #t
      gerbil-parser-ast-owned?: #t
      make-default-contract: make-default-context-ontology-contract
      extend-contract: context-ontology-contract-extend
      parse-org-contract: parse-org-context-ontology-contract
      parse-org-ast-projection-rules: parse-org-ast-ontology-projection-rules
      quarantine-dynamic-grammar: quarantine-org-dynamic-grammar
      parse-stream-to-ast: parse-stream-to-ontology-ast
      ast-between-siblings: ontology-ast-between-siblings
      ast-verify-closed-world: ontology-ast-verify-closed-world-children
      valid-algebraic-role?: context-ontology-valid-algebraic-role?
      role-plane: context-ontology-role-plane
      resolve-node-role: context-ontology-resolve-node-role
      resolve-edge-role: context-ontology-resolve-edge-role
      resolve-node-props: context-ontology-resolve-node-props
      resolve-cascade-value: context-ontology-resolve-cascade-value))

(def EnableContextOntology
  (make-context-ontology-refinement ContextOntologyExports))
