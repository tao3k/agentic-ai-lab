/-
  SPDX-FileCopyrightText: 2026 tao3k team and Contributors
  SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

  Umbrella Code-Contract Module for Epistemic Graph-Loop & Theoretical Ceiling
  Safety Proofs (`packages/proofs/lean-poo/EpistemicGraphLoopAndCeilings.lean`).
  Modularized into three cohesive submodules (< 560 LOC each):
    - `EpistemicLoop.CeilingBounds`        (Theorems 1-6, 8, 12, 14)
    - `EpistemicLoop.HaltingAndStutter`    (Theorems 7, 9, 10, 11, 13)
    - `EpistemicLoop.HaltDecisionCalculus` (Theorems 15-17, 24-25)
    - `EpistemicLoop.FactorConeAndBudget`  (Theorems 18-23)
    - `EpistemicLoop.ContextKvGqlNoRerank` (Theorems 26-30)
-/
import LeanPoo.Object.CodeContractSyntax
import LeanPoo.Verification.AlgorithmicRefutation
import LiveRefutationReceipts
import EpistemicLoop.CeilingBounds
import EpistemicLoop.HaltingAndStutter
import EpistemicLoop.HaltDecisionCalculus
import EpistemicLoop.FactorConeAndBudget
import EpistemicLoop.ContextKvGqlNoRerank

namespace AgenticAILab.GraphEngine.EpistemicLoopAndCeilings

open LeanPoo.Object.CodeContractSyntax in
open AgenticAILab.LiveRefutationReceipts in
bind_code_contract epistemicLoopCodeContract
  entry: epistemicGraphLoopAndCeilingsEntry
  proves: [
    inadmissible_bound_vetoes_ceiling_halt,
    composable_bounds_forbid_premature_ceiling_halt,
    bitemporal_contract_tightening_invalidates_ceiling_sound,
    n_bound_circuit_breaker_trips_iff_inadmissible,
    naive_latency_only_promotion_traps_inadmissible_refuted,
    feasibility_first_dominance_strict_and_trap_free,
    unguarded_plateau_converges_on_inadmissible_refuted,
    admissibility_guarded_plateau_never_converges_inadmissible,
    naive_unbounded_det_first_starves_oracle_refuted,
    bounded_det_first_handoff_starvation_free_and_zero_oracle_when_improving,
    three_bound_controller_admits_fourth_bound_overflow_refuted,
    open_n_bound_extension_monotone_soundness,
    naive_stutter_as_cycle_aborts_on_single_transient_fault_refuted,
    naive_ignore_stutter_admits_livelock_refuted,
    bounded_stutter_and_strict_cycle_soundness,
    naive_cumulative_step_fuse_kills_reopened_epoch_refuted,
    epoch_scoped_fuse_and_basin_reopen_soundness,
    naive_headroom_blind_plateau_falsely_certifies_zero_headroom_refuted,
    headroom_stratified_plateau_soundness,
    naive_roofline_bw_cliff_violates_monotonicity_refuted,
    naive_bw_gated_cache_cliff_violates_monotonicity_refuted,
    working_set_gated_roofline_monotone_and_dram_saturation_soundness,
    naive_single_window_tail_discharge_slips_borderline_jitter_refuted,
    ambiguity_band_two_window_tail_discharge_soundness,
    understated_cache_capacity_false_dram_saturation_refuted,
    calibrated_slc_roofline_monotone_and_cache_headroom_soundness,
    naive_current_bytes_infeasibility_falsely_refutes_shannon_target_refuted,
    naive_current_tier_infeasibility_misses_cache_promotion_refuted,
    entropy_floor_target_infeasibility_universally_sound,
    naive_single_step_streak_livelocks_under_bounded_noise_refuted,
    naive_telescoping_without_feasibility_reset_falsely_halts_after_repair_refuted,
    telescoping_lyapunov_window_stopping_and_compound_climb_soundness,
    naive_voi_before_det_blocks_zero_cost_deterministic_move_refuted,
    total_halt_decision_priority_lattice_soundness,
    unbounded_consecutive_det_starves_oracle_refuted,
    bounded_det_consecutive_yield_starvation_free_and_zero_llm_preserved,
    naive_synergy_blind_factor_cone_falsely_refutes_shannon_leap_refuted,
    causal_factor_cone_infeasibility_universally_sound,
    causal_cone_halts_on_first_plateau_never_mid_ascent,
    stall_blind_rd_cut_blocks_det_backoff_refuted,
    boundary_cut_aware_det_backoff_sound_and_starvation_free,
    boundary_cut_poisons_lyapunov_plateau_refuted,
    boundary_cut_plateau_preserving_update_sound_and_terminating,
    jitter_only_two_window_slips_borderline_throughput_sla_refuted,
    unified_multi_metric_two_window_discharge_sound,
    naive_stutter_counter_misclassifies_informative_boundary_cuts_refuted,
    boundary_cut_stutter_immunity_and_termination_sound,
    naive_ceiling_toggle_drops_admissibility_guard_refuted,
    ceiling_toggle_independent_admissibility_guard_sound,
    naive_lex_relative_gain_non_monotonic_paradox_refuted,
    pareto_monotone_lyapunov_gain_and_calibrated_voi_sound,
    naive_monolithic_kv_loses_all_prefix_on_tail_edit_refuted,
    c4_kv_block_buffer_append_and_surgical_excision_sound,
    naive_late_bound_gql_rejects_small_conjunction_refuted,
    indexed_gql_pushdown_and_bound_sound,
    score_based_rerank_leaks_and_thrashes_kv_refuted,
    no_rerank_structural_dominance_sound,
    naive_first_clause_pushdown_scans_full_corpus_refuted,
    cardinality_ordered_inverted_index_pushdown_sound,
    unkeyed_plan_cache_serves_stale_revision_refuted,
    revision_keyed_plan_cache_referential_transparency_sound,
    unclamped_cached_tokens_negative_cost_exploit_refuted,
    clamped_kv_marginal_cost_monotone_and_positive_sound,
    unfiltered_edge_scan_wasted_work_witness,
    indexed_outgoing_adj_exact_equivalence_sound
  ]

end AgenticAILab.GraphEngine.EpistemicLoopAndCeilings
