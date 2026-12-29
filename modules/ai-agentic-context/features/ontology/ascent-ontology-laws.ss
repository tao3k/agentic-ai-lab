;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Hygienic `defontology-law` Algebraic Fragment Combinators (`LeanPoo`-certified
;;; `gensym_law_fragments_private_handles_disjoint` & `WhyNotAndDusaChoiceCalculus.lean`):
;;;   Each law expands via `syntax-case` into a `gensym`-isolated `:gerbil-ascent`
;;;   `relational-fragment` composable via `relational-compose`.

(import (only-in :gerbil-ascent/program/api relational-fragment))

(export
  (struct-out ascent-ontology-law)
  *registered-ontology-laws*
  register-ontology-law!
  lookup-ontology-law
  defontology-law
  equivalence-closure
  bitemporal-functional-spine
  causal-cone-dred
  closed-world-ast-whynot)

(declare (block) (standard-bindings) (extended-bindings))

(defstruct ascent-ontology-law
  ((name         : :symbol)
   (import-specs : :list)
   (export-specs : :list)
   (builder      : :procedure))
  transparent: #t final: #t)

(def *registered-ontology-laws* (make-hash-table-eq))

(def (register-ontology-law! (law : ascent-ontology-law))
  (hash-put! *registered-ontology-laws* (ascent-ontology-law-name law) law)
  law)

(def (lookup-ontology-law (name : :symbol))
  (hash-ref *registered-ontology-laws* name #f))

(defsyntax (defontology-law stx)
  (syntax-case stx (imports exports)
    ((_ (law-name (imports (in-h in-ar) ...) (exports (out-h out-ar) ...))
        fragment-expr)
     (identifier? (syntax law-name))
     (syntax
       (def law-name
         (register-ontology-law!
           (make-ascent-ontology-law
             'law-name
             (list (cons 'in-h in-ar) ...)
             (list (cons 'out-h out-ar) ...)
             (lambda (in-h ...) fragment-expr))))))))

(defontology-law (equivalence-closure
                   (imports (alias_edge 2) (entity_seed 1))
                   (exports (canon_entity 2)))
  (relational-fragment
    (import (alias_edge alias_edge) (entity_seed entity_seed))
    (source)
    (private (eqv_node (x)) (eqv_step (a b)) (eqv_reach (a b)))
    (export (canon_entity eqv_reach))
    (rule (eqv_node ?x) (entity_seed ?x))
    (rule (eqv_node ?x) (alias_edge ?x ?_))
    (rule (eqv_node ?y) (alias_edge ?_ ?y))
    (rule (eqv_step ?a ?b) (alias_edge ?a ?b))
    (rule (eqv_step ?b ?a) (alias_edge ?a ?b))
    (rule (eqv_reach ?x ?x) (eqv_node ?x))
    (rule (eqv_reach ?a ?c) (eqv_reach ?a ?b) (eqv_step ?b ?c))))

(defontology-law (bitemporal-functional-spine
                   (imports (obs 3) (invalidated 1) (tombstoned 1))
                   (exports (base_active 2)))
  (relational-fragment
    (import (obs obs) (invalidated invalidated) (tombstoned tombstoned))
    (source)
    (private (latest_ts (ent ts)) (base_active (ent val)))
    (export (base_active base_active))
    (rule (latest_ts ?e ?mts) (obs ?e ?_ ?_) (reduce ?mts (max ?t) (obs ?e ?_ ?t)))
    (rule (base_active ?e ?v)
          (obs ?e ?v ?mts) (latest_ts ?e ?mts)
          (not (invalidated ?e)) (not (tombstoned ?e)))))

(defontology-law (causal-cone-dred
                   (imports (dep_edge 3) (cond_rule 4) (root_mut 2) (tombstoned 1))
                   (exports (cascaded_val 2) (uncertain_by 2) (invalidated 1)))
  (relational-fragment
    (import (dep_edge dep_edge) (cond_rule cond_rule)
            (root_mut root_mut) (tombstoned tombstoned))
    (source)
    (private (dep_reach (u d)) (affected_by (d r)) (invalidated (d))
             (det_mut (e ts)) (fire_cand (e nv rts)) (max_rts (e rts))
             (cascaded_val (e nv)) (has_casc (e)) (uncertain_by (e r)))
    (export (cascaded_val cascaded_val) (uncertain_by uncertain_by) (invalidated invalidated))
    (rule (dep_reach ?a ?b) (dep_edge ?a ?b ?_))
    (rule (dep_reach ?a ?c) (dep_reach ?a ?b) (dep_edge ?b ?c ?_))
    (rule (affected_by ?d ?r)
          (root_mut ?r ?mts) (compute ?mn (+ ?mts 1))
          (dep_edge ?r ?d ?dts) (where (< ?dts ?mn)))
    (rule (affected_by ?d ?r) (affected_by ?m ?r) (dep_edge ?m ?d ?_))
    (rule (affected_by ?d ?r) (tombstoned ?r) (dep_reach ?r ?d))
    (rule (invalidated ?d) (affected_by ?d ?_))
    (rule (det_mut ?r ?mts) (root_mut ?r ?mts) (not (tombstoned ?r)))
    (rule (det_mut ?r ?mts) (tombstoned ?r) (root_mut ?r ?mts) (dep_edge ?r ?_ ?_))
    (rule (fire_cand ?e ?nv ?rts)
          (det_mut ?tr ?mts) (compute ?mn (+ ?mts 1))
          (cond_rule ?tr ?e ?nv ?rts) (where (< ?rts ?mn)) (not (tombstoned ?e)))
    (rule (det_mut ?e ?mts)
          (det_mut ?tr ?mts) (compute ?mn (+ ?mts 1))
          (cond_rule ?tr ?e ?_ ?rts) (where (< ?rts ?mn)) (not (tombstoned ?e)))
    (rule (max_rts ?e ?mr) (fire_cand ?e ?_ ?_) (reduce ?mr (max ?t) (fire_cand ?e ?_ ?t)))
    (rule (cascaded_val ?e ?nv) (fire_cand ?e ?nv ?mr) (max_rts ?e ?mr))
    (rule (has_casc ?e) (cascaded_val ?e ?_))
    (rule (uncertain_by ?e ?r) (affected_by ?e ?r) (not (has_casc ?e)) (not (tombstoned ?e)))))

(defontology-law (closed-world-ast-whynot
                   (imports (closed_scope 1) (ast_child 2) (required_premise 2))
                   (exports (premise_present 2) (premise_whynot 2) (premise_unfold 2)))
  (relational-fragment
    (import (closed_scope closed_scope) (ast_child ast_child) (required_premise required_premise))
    (source)
    (private (premise_present (sc lbl)) (premise_whynot (sc lbl)) (premise_unfold (sc lbl)))
    (export (premise_present premise_present)
            (premise_whynot premise_whynot)
            (premise_unfold premise_unfold))
    (rule (premise_present ?sc ?lbl) (required_premise ?sc ?lbl) (ast_child ?sc ?lbl))
    (rule (premise_whynot  ?sc ?lbl) (required_premise ?sc ?lbl) (closed_scope ?sc) (not (ast_child ?sc ?lbl)))
    (rule (premise_unfold  ?sc ?lbl) (required_premise ?sc ?lbl) (not (closed_scope ?sc)) (not (ast_child ?sc ?lbl)))))
