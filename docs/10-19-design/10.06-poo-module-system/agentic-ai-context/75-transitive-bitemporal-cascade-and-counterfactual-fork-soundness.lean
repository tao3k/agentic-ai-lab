-- SPDX-FileCopyrightText: 2026 tao3k team and Contributors
-- SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

import «74-durable-bitemporal-log-temporal-lens-replay-and-reseal-soundness»

/-!
Slice 75 — Transitive Bitemporal Causal-Cone Cascade, Root-Focused Progressive
Disclosure, Counterfactual `temporal-fork` Immutability & Generation
`temporal-compare` Delta Exactness (`Stage 16`):
1. Proves that transitive `:AFTER:` / `DEPENDS_ON` reachability invalidates
   EVERY downstream persisted discharge at arbitrary depth (`1-hop`, `2-hop`,
   `N-hop`), eliminating multi-hop silent stale discharges.
2. Proves that unrelated branches not reaching any dirty root remain cleanly
   discharged and collapsed at `L0`.
3. Proves Root-Focused Progressive Disclosure: directly hit roots expand to `L3`
   while cascade-only downstream nodes remain compact at `L1` (`1 < 3`),
   preventing deep-DAG context-window explosion without sacrificing soundness.
4. Proves that counterfactual `:gerbil-ascent/temporal/lens` `temporal-fork`
   evaluates strictly in `hypothetical` scope and leaves base WAL journal and
   `.org` content bit-for-bit unchanged.
5. Proves exactness and soundness of `temporal-compare` row deltas across
   verified generations `g1 < g2`.
-/

namespace TransitiveBitemporalCascadeAndCounterfactualFork

open DurableBitemporalLogAndTemporalLensReplay

/-! ## 1. Transitive Dependency Closure & Root vs Cascade Invalidation -/

/-- Transitive dependency relation `DependsOnTrans edges child ancestor`:
    `child` directly or transitively depends on `ancestor` through `:AFTER:` /
    `DEPENDS_ON` edges `(c, a)`. -/
inductive DependsOnTrans (edges : List (Nat × Nat)) : Nat → Nat → Prop where
  | direct {c a : Nat} : (c, a) ∈ edges → DependsOnTrans edges c a
  | step {c m a : Nat} : (c, m) ∈ edges → DependsOnTrans edges m a → DependsOnTrans edges c a

theorem dependsOnTrans_trans {edges : List (Nat × Nat)} {a b c : Nat}
    (hab : DependsOnTrans edges a b)
    (hbc : DependsOnTrans edges b c) :
    DependsOnTrans edges a c := by
  induction hab with
  | direct h => exact DependsOnTrans.step h hbc
  | step h _ ih => exact DependsOnTrans.step h (ih hbc)

/-- An obligation `o` is a cascade-invalidated downstream node iff it is NOT
    itself a direct root-invalidated node, yet transitively depends on some
    root-invalidated ancestor `r`. -/
def CascadeInvalidated (edges : List (Nat × Nat)) (roots : Nat → Prop) (o : Nat) : Prop :=
  ¬ roots o ∧ ∃ r : Nat, roots r ∧ DependsOnTrans edges o r

/-- Effective bitemporal invalidation is the exact union of direct root hits
    and arbitrary-depth transitive cascade hits. -/
def EffectivelyInvalidated (edges : List (Nat × Nat)) (roots : Nat → Prop) (o : Nat) : Prop :=
  roots o ∨ CascadeInvalidated edges roots o

/-- An attested persisted obligation survives iff it is NOT effectively invalidated. -/
def SurvivesCascade (edges : List (Nat × Nat)) (roots : Nat → Prop)
    (persisted : Nat → Prop) (o : Nat) : Prop :=
  persisted o ∧ ¬ EffectivelyInvalidated edges roots o

/-- Arbitrary-depth transitive soundness: any obligation transitively depending
    on a dirty root `r` is ALWAYS effectively invalidated and NEVER survives as
    a stale persisted discharge (closes 2-hop / N-hop soundness gap). -/
theorem transitive_cascade_invalidates_arbitrary_depth_downstream
    (edges : List (Nat × Nat)) (roots persisted : Nat → Prop)
    (downstream root : Nat)
    (hRoot : roots root)
    (hReach : DependsOnTrans edges downstream root) :
    EffectivelyInvalidated edges roots downstream ∧
    ¬ SurvivesCascade edges roots persisted downstream := by
  have hEff : EffectivelyInvalidated edges roots downstream := by
    by_cases hDir : roots downstream
    · exact Or.inl hDir
    · exact Or.inr ⟨hDir, root, hRoot, hReach⟩
  exact ⟨hEff, fun hSurv => hSurv.2 hEff⟩

/-- Two-hop explicit corollary (`human-push -> impl-verify -> root-audit`). -/
theorem two_hop_downstream_invalidated_when_root_dirty
    (edges : List (Nat × Nat)) (roots persisted : Nat → Prop)
    (root mid leaf : Nat)
    (hRoot : roots root)
    (h1 : (leaf, mid) ∈ edges)
    (h2 : (mid, root) ∈ edges) :
    ¬ SurvivesCascade edges roots persisted leaf := by
  have hReach : DependsOnTrans edges leaf root :=
    DependsOnTrans.step h1 (DependsOnTrans.direct h2)
  exact (transitive_cascade_invalidates_arbitrary_depth_downstream
          edges roots persisted leaf root hRoot hReach).2

/-- Unrelated branch immunity: an already-persisted obligation that is neither
    directly hit nor transitively dependent on any dirty root stays cleanly
    discharged. -/
theorem unrelated_branch_unaffected_by_cascade
    (edges : List (Nat × Nat)) (roots persisted : Nat → Prop)
    (branch : Nat)
    (hPers : persisted branch)
    (hNotRoot : ¬ roots branch)
    (hNoDep : ∀ r : Nat, roots r → ¬ DependsOnTrans edges branch r) :
    SurvivesCascade edges roots persisted branch := by
  refine ⟨hPers, ?_⟩
  intro hEff
  cases hEff with
  | inl hr => exact hNotRoot hr
  | inr hc =>
      rcases hc with ⟨_, r, hr, hdep⟩
      exact hNoDep r hr hdep

/-! ## 2. Root-Focused Progressive Disclosure (No Deep-DAG L3 Explosion) -/

/-- Decidable root-focused disclosure depth assignment:
    - `3` (`L3`): directly mutated causal root (`isRoot = true`)
    - `1` (`L1`): cascade-stale downstream stub (`isRoot = false ∧ isCascade = true`)
    - `0` (`L0`): cleanly persisted unaffected node (`isPersisted = true`)
    - `2` (`L2`): ordinary active frontier node -/
def rootFocusedDepth (isRoot isCascade isPersisted : Bool) : Nat :=
  if isRoot then 3
  else if isCascade then 1
  else if isPersisted then 0
  else 2

/-- Root-cause reopened node escalates to `L3` while cascade-only downstream
    nodes stay compact at `L1` (`1 < 3`), strictly preventing L3 context
    explosion across deep DAGs. -/
theorem root_focused_disclosure_prevents_l3_cascade_explosion
    (pRoot pDown : Bool) :
    rootFocusedDepth true false pRoot = 3 ∧
    rootFocusedDepth false true pDown = 1 ∧
    rootFocusedDepth false true pDown < rootFocusedDepth true false pRoot := by
  simp [rootFocusedDepth]

/-- Unaffected persisted nodes stay collapsed at `L0`. -/
theorem unaffected_persisted_stays_l0 :
    rootFocusedDepth false false true = 0 := by
  rfl

/-! ## 3. Counterfactual `temporal-fork` Immutability & Scope Isolation -/

inductive ReplayScope where
  | suppliedSnapshot
  | hypothetical (forkName : String)
  deriving DecidableEq, Repr

structure WorkspaceTemporalSnapshot where
  orgBytesDigest : Nat
  walEvents : List (CausalLogEvent Nat)
  deriving DecidableEq, Repr

structure CounterfactualForkResult where
  scope : ReplayScope
  baseSnapshot : WorkspaceTemporalSnapshot
  hypotheticalEvents : List (CausalLogEvent Nat)
  actionAuthorized : Bool
  deriving DecidableEq, Repr

def runCounterfactualFork
    (snap : WorkspaceTemporalSnapshot)
    (forkName : String)
    (extraEvents : List (CausalLogEvent Nat)) : CounterfactualForkResult :=
  { scope := ReplayScope.hypothetical forkName
    baseSnapshot := snap
    hypotheticalEvents := snap.walEvents ++ extraEvents
    actionAuthorized := false }

/-- Counterfactual `temporal-fork` NEVER mutates base `.org` bytes or base WAL
    events, executes strictly in `hypothetical` scope, and never grants
    execution authority (`actionAuthorized = false`). -/
theorem counterfactual_fork_preserves_base_journal_immutability
    (snap : WorkspaceTemporalSnapshot)
    (forkName : String)
    (extraEvents : List (CausalLogEvent Nat)) :
    let res := runCounterfactualFork snap forkName extraEvents
    res.baseSnapshot = snap ∧
    res.scope = ReplayScope.hypothetical forkName ∧
    res.actionAuthorized = false := by
  simp [runCounterfactualFork]

/-! ## 4. Verified Generation `temporal-compare` Delta Exactness -/

abbrev CausalRow := Nat × Nat

structure GenerationCompareDelta where
  generationBefore : Nat
  generationAfter : Nat
  addedRows : List CausalRow
  removedRows : List CausalRow
  deriving DecidableEq, Repr

def computeGenerationDelta
    (genBefore genAfter : Nat)
    (rowsBefore rowsAfter : List CausalRow) : GenerationCompareDelta :=
  { generationBefore := genBefore
    generationAfter := genAfter
    addedRows := rowsAfter.filter (fun r => !rowsBefore.contains r)
    removedRows := rowsBefore.filter (fun r => !rowsAfter.contains r) }

/-- Exactness of `temporal-compare` added rows: a row is reported in `addedRows`
    iff it belongs to `rowsAfter` and did not belong to `rowsBefore`. -/
theorem generation_compare_added_exact
    (g1 g2 : Nat) (beforeRows afterRows : List CausalRow) (r : CausalRow) :
    r ∈ (computeGenerationDelta g1 g2 beforeRows afterRows).addedRows ↔
    (r ∈ afterRows ∧ r ∉ beforeRows) := by
  simp [computeGenerationDelta, List.mem_filter]

/-- Exactness of `temporal-compare` removed rows: a row is reported in
    `removedRows` iff it belonged to `rowsBefore` and no longer belongs to
    `rowsAfter`. -/
theorem generation_compare_removed_exact
    (g1 g2 : Nat) (beforeRows afterRows : List CausalRow) (r : CausalRow) :
    r ∈ (computeGenerationDelta g1 g2 beforeRows afterRows).removedRows ↔
    (r ∈ beforeRows ∧ r ∉ afterRows) := by
  simp [computeGenerationDelta, List.mem_filter]

/-- Monotonicity under append-only WAL growth: when `beforeRows ⊆ afterRows`,
    `removedRows` is empty and every genuinely new row appears in `addedRows`. -/
theorem generation_compare_append_only_has_zero_removals
    (g1 g2 : Nat) (beforeRows afterRows : List CausalRow)
    (hSub : ∀ r : CausalRow, r ∈ beforeRows → r ∈ afterRows) :
    (computeGenerationDelta g1 g2 beforeRows afterRows).removedRows = [] := by
  rw [List.eq_nil_iff_forall_not_mem]
  intro r hMem
  rw [generation_compare_removed_exact] at hMem
  exact hMem.2 (hSub r hMem.1)

end TransitiveBitemporalCascadeAndCounterfactualFork
