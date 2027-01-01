;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Context `+ontology` Feature POO export bundle (`LeanPoo`-verified Native
;;; `:gerbil-ascent` Semilattices, Dusa Finite-Choice, Why-Not Proofs & `OrgTable` `:var`).

(import (only-in :clan/poo/object .o)
        "../../org-table-spec.ss"
        "types.ss"
        "func.ss"
        "ast-grammar-parser.ss"
        "ascent-ontology-dsl.ss"
        "ascent-ontology-compiler.ss"
        "ascent-ontology-choice.ss")

(export (import: "../../org-table-spec.ss")
        (import: "types.ss")
        (import: "func.ss")
        (import: "ast-grammar-parser.ss")
        (import: "ascent-ontology-dsl.ss")
        (import: "ascent-ontology-compiler.ss")
        (import: "ascent-ontology-choice.ss")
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
      ascent-stratified-semilattice-engine?: #t
      dusa-finite-choice-engine?: #t
      whynot-nonmembership-proof-engine?: #t
      org-table-relational-view-native?: #t
      make-default-contract: make-default-context-ontology-contract
      extend-contract: context-ontology-contract-extend
      parse-org-contract: parse-org-context-ontology-contract
      parse-org-ast-projection-rules: parse-org-ast-ontology-projection-rules
      lookup-law: lookup-ontology-law
      make-base-ascent-spec: make-base-ascent-ontology-spec
      compose-ascent-spec: ascent-ontology-spec-compose
      compile-sexprs-to-ascent-spec: compile-ontology-sexprs-to-spec
      parse-org-ascent-spec: parse-org-ascent-ontology-spec
      ascent-spec->sexprs: ascent-ontology-spec->sexprs
      render-ascent-babel-block: render-ascent-ontology-spec-babel-block
      resolve-cardinality: ascent-ontology-resolve-cardinality
      resolve-edge-role: ascent-ontology-resolve-edge-role
      compile-ascent-program: compile-ascent-ontology-program
      evaluate-ascent-closure: evaluate-ascent-ontology-closure
      solve-finite-choice: solve-ascent-ontology-finite-choice
      proofs->org-table-spec: ontology-proofs->org-table-spec
      format-proofs-org-table: format-ontology-proofs-org-table
      make-org-table-spec: make-org-table-spec
      format-org-table: format-org-table
      upsert-babel-table-results: upsert-org-babel-table-results
      quarantine-dynamic-grammar: quarantine-org-dynamic-grammar
      parse-stream-to-ast: parse-stream-to-ontology-ast
      ast->closed-scope-facts: ontology-ast->closed-scope-facts
      ast-between-siblings: ontology-ast-between-siblings
      ast-verify-closed-world: ontology-ast-verify-closed-world-children
      valid-algebraic-role?: context-ontology-valid-algebraic-role?
      role-plane: context-ontology-role-plane
      resolve-node-role: context-ontology-resolve-node-role
      resolve-node-props: context-ontology-resolve-node-props
      resolve-cascade-value: context-ontology-resolve-cascade-value))

(def EnableContextOntology
  (make-context-ontology-refinement ContextOntologyExports))
