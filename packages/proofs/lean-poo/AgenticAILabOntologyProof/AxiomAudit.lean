/-
  SPDX-FileCopyrightText: 2026 tao3k team and Contributors
  SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

  Compile-Time Lean Kernel Axiom & Non-Vacuity Auditor for `AgenticAILabOntologyProof`
  (`packages/proofs/lean-poo/AgenticAILabOntologyProof/AxiomAudit.lean`).

  Verifies at elaboration time (`run_cmd`) that:
    1. Every multi-path counterexample refutation, semilattice invariance theorem,
       Dusa `closed`/`open`/`()` choice theorem, Why-Not nonmembership theorem,
       `LeanPoo.Prototype.C3` Diamond-DAG theorem, and Pareto-Optimality theorem is
       present in the kernel environment;
    2. `LeanPoo.Verification` and `LeanPoo.C4` are actively linked;
    3. ZERO declaration depends on `sorryAx`, `Lean.ofReduceBool` (`native_decide`),
       or any non-standard axiom.
-/
import AgenticAILabOntologyProof.CompetingPathsRefutation
import AgenticAILabOntologyProof.WhyNotAndDusaChoiceCalculus
import AgenticAILabOntologyProof.FragmentLawsAndParetoOptimality
import Lean.Util.CollectAxioms
import Lean.Elab.Command

open Lean Elab Command

run_cmd do
  let environment ← getEnv
  let allowed := #[`propext, `Classical.choice, `Quot.sound]
  for required in #[
      `AgenticAILabOntologyProof.CompetingPathsRefutation.relationalView_open_world_bijective_equivariant,
      `AgenticAILabOntologyProof.CompetingPathsRefutation.palantir_closed_schema_breaks_open_world_refuted,
      `AgenticAILabOntologyProof.CompetingPathsRefutation.palantir_passive_link_flags_leak_spurious_cascade_refuted,
      `AgenticAILabOntologyProof.CompetingPathsRefutation.pure_datalog_greedy_collapses_open_competition_refuted,
      `AgenticAILabOntologyProof.CompetingPathsRefutation.pure_positive_monotone_rules_cannot_prune_gotcha_trap,
      `AgenticAILabOntologyProof.CompetingPathsRefutation.blind_naf_conflates_folded_scope_with_false_premise_refuted,
      `AgenticAILabOntologyProof.CompetingPathsRefutation.argmax_scorer_blind_to_disjoint_closed_conflict,
      `AgenticAILabOntologyProof.CompetingPathsRefutation.no_additive_scorer_represents_dusa_coupled_empty_offer_worlds,
      `AgenticAILabOntologyProof.WhyNotAndDusaChoiceCalculus.semilattice_max_arrival_order_invariant,
      `AgenticAILabOntologyProof.WhyNotAndDusaChoiceCalculus.dusa_closed_intersection_forces_unique_value,
      `AgenticAILabOntologyProof.WhyNotAndDusaChoiceCalculus.dusa_empty_offer_eliminates_all_triggering_worlds,
      `AgenticAILabOntologyProof.WhyNotAndDusaChoiceCalculus.dusa_unfounded_cycle_rejected_and_empty_admitted,
      `AgenticAILabOntologyProof.WhyNotAndDusaChoiceCalculus.dusa_open_competition_and_wave2_collapse_sound,
      `AgenticAILabOntologyProof.WhyNotAndDusaChoiceCalculus.whynot_and_positive_proof_mutually_exclusive,
      `AgenticAILabOntologyProof.WhyNotAndDusaChoiceCalculus.open_folded_scope_never_falsely_refuted,
      `AgenticAILabOntologyProof.WhyNotAndDusaChoiceCalculus.closed_ast_scope_complete_dichotomy,
      `AgenticAILabOntologyProof.FragmentLawsAndParetoOptimality.gensym_law_fragments_private_handles_disjoint,
      `AgenticAILabOntologyProof.FragmentLawsAndParetoOptimality.ontology_c4_child_overrides_first,
      `AgenticAILabOntologyProof.FragmentLawsAndParetoOptimality.ontology_c4_no_duplicate_fragments,
      `AgenticAILabOntologyProof.FragmentLawsAndParetoOptimality.ontology_c4_ancestry_sound,
      `AgenticAILabOntologyProof.FragmentLawsAndParetoOptimality.ontology_diamond_c3_preserves_precedence,
      `AgenticAILabOntologyProof.FragmentLawsAndParetoOptimality.native_ascent_dusa_whynot_full_score_and_gap,
      `AgenticAILabOntologyProof.FragmentLawsAndParetoOptimality.native_ascent_dusa_whynot_strictly_dominates_all_alternatives,
      `AgenticAILabOntologyProof.FragmentLawsAndParetoOptimality.native_ascent_dusa_whynot_unique_pareto_optimum] do
    unless environment.contains required do
      throwError "Required Ontology theorem was not loaded: {required}"
  let mut ontCount : Nat := 0
  let mut pooCount : Nat := 0
  for (name, _) in environment.constants.toList do
    if (`AgenticAILabOntologyProof).isPrefixOf name ||
       (`LeanPoo.Verification).isPrefixOf name ||
       (`LeanPoo.C4).isPrefixOf name then
      if (`AgenticAILabOntologyProof).isPrefixOf name then
        ontCount := ontCount + 1
      else
        pooCount := pooCount + 1
      for axiomName in (← collectAxioms name) do
        unless allowed.contains axiomName do
          throwError "{name} depends on disallowed axiom {axiomName}"
  if pooCount = 0 then
    throwError "LeanPoo Verification / C4 certificates were not loaded"
  logInfo m!"ONTOLOGY-LEANPOO-AXIOM-AUDIT-OK: {ontCount} ontology declarations + {pooCount} LeanPoo kernel certificates; 0 sorryAx, 0 native_decide"
