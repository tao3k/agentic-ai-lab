;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Context `+ontology` Feature POO export bundle (`Theorems 135-136`).

(import (only-in :clan/poo/object .o)
        "types.ss"
        "func.ss")

(export (import: "types.ss")
        (import: "func.ss")
        ContextOntologyExports
        EnableContextOntology)

(def ContextOntologyExports
  (.o bind-these: #f
      feature-name: 'ontology
      open-world-node-labels?: #t
      contract-bound-edge-roles?: #t
      model-extensible-at-runtime?: #t
      parametric-equivariant?: #t
      make-default-contract: make-default-context-ontology-contract
      extend-contract: context-ontology-contract-extend
      parse-org-contract: parse-org-context-ontology-contract
      resolve-node-role: context-ontology-resolve-node-role
      resolve-edge-role: context-ontology-resolve-edge-role
      resolve-node-props: context-ontology-resolve-node-props
      resolve-cascade-value: context-ontology-resolve-cascade-value))

(def EnableContextOntology
  (make-context-ontology-refinement ContextOntologyExports))
