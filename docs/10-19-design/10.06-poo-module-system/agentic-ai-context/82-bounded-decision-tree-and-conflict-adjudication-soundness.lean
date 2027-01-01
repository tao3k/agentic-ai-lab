-- SPDX-FileCopyrightText: 2026 tao3k team and Contributors
-- SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

import «81-counterfactual-discriminator-fork-and-concurrent-observation-conflict-soundness»

/-!
Slice 82 — Bounded-Horizon Sequential Read-Discriminator Decision Tree &
Trust-Floor Gated Multi-Investigator Conflict Adjudication Ceremony
(`BoundedDecisionTreeAndConflictAdjudication`).

Formally proves the Stage 23 invariants extending Slice 81:

1. **Bounded-Horizon Sequential Read-Discriminator Decision Tree (`maxDepth ≤ 3`)**:
   - Recursively explores adaptive multi-step sequences of `.readDiscriminator`
     branches up to a capped horizon `min requestedDepth 3`, selecting at each
     node the minimax-optimal read-discriminator minimizing
     `(worstCaseRemainingSurviving, worstCaseTotalCost)`.
   - Strictly excludes `.destructiveRemediation` at EVERY depth
     (`bounded_tree_excludes_all_destructive_branches`).
   - Strictly respects the bounded depth cap (`bounded_tree_depth_le_budget`,
     `bounded_tree_depth_le_cap`).
   - Runs strictly read-only in `ReplayScope.hypothetical forkName` with zero
     WAL mutation (`bounded_decision_tree_never_mutates_wal`), bit-for-bit
     Zone-1 KV-Prefix zero-drift (`bounded_decision_tree_zone1_zero_drift`),
     1-to-1 competing-hypothesis preservation without single-path collapse
     (`bounded_decision_tree_preserves_all_competing_hypotheses`), bit-for-bit
     heuristic invariance against `missingClaimCount` / `modelFitScore`
     (`bounded_decision_tree_heuristic_invariance`), and unconditional zero
     execution authority (`bounded_decision_tree_unconditional_non_authority`).
   - Guarantees minimax worst-case surviving upper bound (`≤ surviving.length`)
     and strict worst-case reduction whenever a strict `.readDiscriminator`
     separates at least two surviving hypotheses
     (`bounded_tree_strict_discriminator_reduces_worst_case`).
2. **Trust-Floor Gated Multi-Investigator Conflict Adjudication Ceremony**:
   - Requires `proposerRank ≥ adjudicationTrustFloor` (`3 = .signedAttestation`)
     to adjudicate a quarantined conflict between peer `.observedFact`
     investigators; `.modelProposal` (rank 0), `.operatorDraft` (rank 1), and
     even a peer `.observedFact` (rank 2) are rejected fail-closed
     (`adjudication_rejects_model_proposal`,
      `adjudication_rejects_operator_draft`,
      `adjudication_rejects_peer_observed_fact`).
   - Rejects conflict digest mismatches, clock-domain mismatches, and unknown
     winning observation IDs fail-closed
     (`adjudication_rejects_conflict_digest_mismatch`,
      `adjudication_rejects_clock_domain_mismatch`,
      `adjudication_rejects_unknown_winning_observation`).
   - Preserves append-only raw observation history verbatim (never deletes
     either conflicting WAL observation:
     `adjudication_preserves_raw_observation_history`), keeps both quarantined
     on rejection or `.markInconclusive`, excludes the losing observation from
     the effective batch on `.selectObservation`, and carries unconditional zero
     execution authority (`adjudication_carries_zero_execution_authority`).
-/

namespace BoundedDecisionTreeAndConflictAdjudication

open TransitiveBitemporalCascadeAndCounterfactualFork
open ConsumerLocalImportedAttestationAndTurnPacket
open CompetingHypothesesBranchMatrixAndLineage
open JournalProjectedHypothesisClosureAndDiscriminator
open TwoZoneHypothesisTurnPacketAndL3Escalation
open DiscriminatorObservationIngestionResealAndConvergence
open CounterfactualDiscriminatorForkAndConcurrentObservationConflict

/-! ## Part 1: Bounded-Horizon Sequential Read-Discriminator Decision Tree -/

/-- Hard safety cap on sequential counterfactual read-discriminator horizon. -/
def maxDecisionTreeDepth : Nat := 3

/-- Pure read-only adaptive decision tree over `.readDiscriminator` branches. -/
inductive ReadDecisionTree (BId Obs : Type) where
  | leaf (remainingSurviving : Nat) (cumulativeCost : Nat)
  | branch
      (branchId : BId)
      (branchKind : BranchKind)
      (stepCost : Nat)
      (children : List (Obs × ReadDecisionTree BId Obs))

mutual
  def treeDepth {BId Obs : Type} : ReadDecisionTree BId Obs → Nat
    | .leaf _ _ => 0
    | .branch _ _ _ children => 1 + childrenMaxDepth children

  def childrenMaxDepth {BId Obs : Type} : List (Obs × ReadDecisionTree BId Obs) → Nat
    | [] => 0
    | (_, t) :: rest => max (treeDepth t) (childrenMaxDepth rest)
end

mutual
  def treeAllReadDiscriminatorsB {BId Obs : Type} : ReadDecisionTree BId Obs → Bool
    | .leaf _ _ => true
    | .branch _ kind _ children =>
        (kind == BranchKind.readDiscriminator) && childrenAllReadDiscriminatorsB children

  def childrenAllReadDiscriminatorsB {BId Obs : Type} :
      List (Obs × ReadDecisionTree BId Obs) → Bool
    | [] => true
    | (_, t) :: rest => treeAllReadDiscriminatorsB t && childrenAllReadDiscriminatorsB rest
end

mutual
  def treeWorstCaseRemaining {BId Obs : Type} : ReadDecisionTree BId Obs → Nat
    | .leaf rem _ => rem
    | .branch _ _ _ children => childrenMaxRemaining children

  def childrenMaxRemaining {BId Obs : Type} : List (Obs × ReadDecisionTree BId Obs) → Nat
    | [] => 0
    | (_, t) :: rest => max (treeWorstCaseRemaining t) (childrenMaxRemaining rest)
end

mutual
  def treeWorstCaseCost {BId Obs : Type} : ReadDecisionTree BId Obs → Nat
    | .leaf _ cost => cost
    | .branch _ _ stepCost children =>
        match children with
        | [] => stepCost
        | _ => childrenMaxCost children

  def childrenMaxCost {BId Obs : Type} : List (Obs × ReadDecisionTree BId Obs) → Nat
    | [] => 0
    | (_, t) :: rest => max (treeWorstCaseCost t) (childrenMaxCost rest)
end

/-- Lexicographic minimax tree comparison: prefers strictly fewer worst-case
    remaining surviving hypotheses, breaking ties by lower worst-case total cost. -/
def treeBetterB {BId Obs : Type} (cand current : ReadDecisionTree BId Obs) : Bool :=
  let rC := treeWorstCaseRemaining cand
  let rCur := treeWorstCaseRemaining current
  if rC < rCur then true
  else if rC == rCur then decide (treeWorstCaseCost cand < treeWorstCaseCost current)
  else false

/-- Filter surviving hypotheses consistent with simulated outcome `v` of branch `b`. -/
def filterConsistentHypotheses {BId HId EId QId Obs : Type} [DecidableEq Obs]
    (b : BoundedBranchProposal BId HId EId Obs)
    (v : Obs)
    (surviving : List (CompetingHypothesis HId EId QId)) :
    List (CompetingHypothesis HId EId QId) :=
  surviving.filter (fun h => b.predict h.id == v)

/-- Deduplicated list of distinct outcomes predicted by surviving hypotheses for `b`. -/
def distinctPredictedOutcomes {BId HId EId QId Obs : Type} [DecidableEq Obs]
    (b : BoundedBranchProposal BId HId EId Obs)
    (surviving : List (CompetingHypothesis HId EId QId)) : List Obs :=
  (surviving.map (fun h => b.predict h.id)).eraseDups

theorem filterConsistentHypotheses_length_le {BId HId EId QId Obs : Type} [DecidableEq Obs]
    (b : BoundedBranchProposal BId HId EId Obs)
    (v : Obs)
    (surviving : List (CompetingHypothesis HId EId QId)) :
    (filterConsistentHypotheses b v surviving).length ≤ surviving.length :=
  List.length_filter_le _ _

theorem filterConsistentHypotheses_perturbHeuristics {BId HId EId QId Obs : Type} [DecidableEq Obs]
    (b : BoundedBranchProposal BId HId EId Obs)
    (v : Obs)
    (newMissing newFit : HId → Nat)
    (surviving : List (CompetingHypothesis HId EId QId)) :
    filterConsistentHypotheses b v (surviving.map (perturbHeuristics newMissing newFit)) =
    (filterConsistentHypotheses b v surviving).map (perturbHeuristics newMissing newFit) := by
  unfold filterConsistentHypotheses
  induction surviving with
  | nil => rfl
  | cons h hs ih =>
      simp only [List.map_cons, List.filter_cons]
      have hId : (perturbHeuristics newMissing newFit h).id = h.id := rfl
      rw [hId]
      by_cases hMatch : (b.predict h.id == v) = true
      · simp [hMatch, ih]
      · simp [hMatch, ih]

theorem distinctPredictedOutcomes_perturbHeuristics {BId HId EId QId Obs : Type} [DecidableEq Obs]
    (b : BoundedBranchProposal BId HId EId Obs)
    (newMissing newFit : HId → Nat)
    (surviving : List (CompetingHypothesis HId EId QId)) :
    distinctPredictedOutcomes b (surviving.map (perturbHeuristics newMissing newFit)) =
    distinctPredictedOutcomes b surviving := by
  unfold distinctPredictedOutcomes
  have hMap : (surviving.map (perturbHeuristics newMissing newFit)).map (fun h => b.predict h.id) =
      surviving.map (fun h => b.predict h.id) := by
    induction surviving with
    | nil => rfl
    | cons h hs ih =>
        simp only [List.map_cons]
        exact congrArg (List.cons (b.predict h.id)) ih
  rw [hMap]

/-- Strict discriminator splits surviving hypotheses: for every outcome `v`, at
    least one surviving hypothesis disagrees with `v`, so the consistent subset
    has strictly fewer hypotheses. -/
theorem filterConsistentHypotheses_strict_lt_of_discriminator
    {BId HId EId QId Obs : Type} [DecidableEq Obs]
    (b : BoundedBranchProposal BId HId EId Obs)
    (v : Obs)
    (surviving : List (CompetingHypothesis HId EId QId))
    (h1 h2 : CompetingHypothesis HId EId QId)
    (hMem1 : h1 ∈ surviving)
    (hMem2 : h2 ∈ surviving)
    (hSep : b.predict h1.id ≠ b.predict h2.id) :
    (filterConsistentHypotheses b v surviving).length < surviving.length := by
  unfold filterConsistentHypotheses
  have hEx : ∃ h ∈ surviving, (b.predict h.id == v) = false := by
    by_cases h1Eq : b.predict h1.id = v
    · have h2Ne : b.predict h2.id ≠ v := by
        intro h2Eq
        exact hSep (h1Eq.trans h2Eq.symm)
      exact ⟨h2, hMem2, beq_false_of_ne h2Ne⟩
    · exact ⟨h1, hMem1, beq_false_of_ne h1Eq⟩
  rcases hEx with ⟨hBad, hBadMem, hBadFalse⟩
  have hHelper : ∀ (xs : List (CompetingHypothesis HId EId QId)),
      hBad ∈ xs → (xs.filter (fun h => b.predict h.id == v)).length < xs.length := by
    intro xs
    induction xs with
    | nil => intro h; cases h
    | cons x rest ih =>
        intro hIn
        simp only [List.filter_cons, List.length_cons]
        cases hIn with
        | head =>
            simp only [hBadFalse, Bool.false_eq_true, ↓reduceIte]
            exact Nat.lt_succ_of_le (List.length_filter_le _ _)
        | tail _ hTail =>
            have hLt := ih hTail
            by_cases hx : (b.predict x.id == v) = true
            · simp only [hx, ↓reduceIte, List.length_cons]
              exact Nat.succ_lt_succ hLt
            · simp only [hx]
              exact Nat.lt_trans hLt (Nat.lt_succ_self _)
  exact hHelper surviving hBadMem

/-- Select the minimax-optimal tree from candidate trees, starting from `base`. -/
def selectBestTree {BId Obs : Type}
    (base : ReadDecisionTree BId Obs)
    (cands : List (ReadDecisionTree BId Obs)) : ReadDecisionTree BId Obs :=
  cands.foldl (fun best cand => if treeBetterB cand best then cand else best) base

theorem selectBestTree_preserves_prop {BId Obs : Type}
    (P : ReadDecisionTree BId Obs → Prop)
    (base : ReadDecisionTree BId Obs)
    (cands : List (ReadDecisionTree BId Obs))
    (hBase : P base)
    (hCands : ∀ t ∈ cands, P t) :
    P (selectBestTree base cands) := by
  unfold selectBestTree
  induction cands generalizing base with
  | nil => exact hBase
  | cons c cs ih =>
      simp only [List.foldl_cons]
      have hc : P c := hCands c (List.Mem.head cs)
      have hRest : ∀ t ∈ cs, P t := fun t ht => hCands t (List.Mem.tail c ht)
      by_cases hBet : treeBetterB c base = true
      · simp only [hBet, ↓reduceIte]
        exact ih c hc hRest
      · simp only [hBet, Bool.false_eq_true, ↓reduceIte]
        exact ih base hBase hRest

theorem selectBestTree_worstCase_le_base {BId Obs : Type}
    (base : ReadDecisionTree BId Obs)
    (cands : List (ReadDecisionTree BId Obs)) :
    treeWorstCaseRemaining (selectBestTree base cands) ≤ treeWorstCaseRemaining base := by
  unfold selectBestTree
  induction cands generalizing base with
  | nil => exact Nat.le_refl _
  | cons c cs ih =>
      simp only [List.foldl_cons]
      by_cases hBet : treeBetterB c base = true
      · simp only [hBet, ↓reduceIte]
        have hLe : treeWorstCaseRemaining c ≤ treeWorstCaseRemaining base := by
          unfold treeBetterB at hBet
          by_cases hLt : treeWorstCaseRemaining c < treeWorstCaseRemaining base
          · exact Nat.le_of_lt hLt
          · simp only [hLt, ↓reduceIte] at hBet
            by_cases hEq : (treeWorstCaseRemaining c == treeWorstCaseRemaining base) = true
            · exact Nat.le_of_eq (beq_iff_eq.mp hEq)
            · simp [hEq] at hBet
        exact Nat.le_trans (ih c) hLe
      · simp only [hBet, Bool.false_eq_true, ↓reduceIte]
        exact ih base

theorem selectBestTree_worstCase_le_mem {BId Obs : Type}
    (base : ReadDecisionTree BId Obs)
    (cands : List (ReadDecisionTree BId Obs))
    (t : ReadDecisionTree BId Obs)
    (hMem : t ∈ cands) :
    treeWorstCaseRemaining (selectBestTree base cands) ≤ treeWorstCaseRemaining t := by
  unfold selectBestTree
  induction cands generalizing base with
  | nil => cases hMem
  | cons c cs ih =>
      simp only [List.foldl_cons]
      cases hMem with
      | head =>
          by_cases hBet : treeBetterB t base = true
          · simp only [hBet, ↓reduceIte]
            exact selectBestTree_worstCase_le_base t cs
          · simp only [hBet, Bool.false_eq_true, ↓reduceIte]
            have hBaseLe : treeWorstCaseRemaining base ≤ treeWorstCaseRemaining t := by
              unfold treeBetterB at hBet
              by_cases hLt : treeWorstCaseRemaining t < treeWorstCaseRemaining base
              · simp [hLt] at hBet
              · exact Nat.le_of_not_lt hLt
            exact Nat.le_trans (selectBestTree_worstCase_le_base base cs) hBaseLe
      | tail _ hTail =>
          by_cases hBet : treeBetterB c base = true
          · simp only [hBet, ↓reduceIte]
            exact ih c hTail
          · simp only [hBet, Bool.false_eq_true, ↓reduceIte]
            exact ih base hTail

/-- Bounded-horizon minimax sequential read-discriminator decision tree builder.
    - Strictly filters `candidates` to `.readDiscriminator` at every depth.
    - Removes a chosen branch from remaining candidates along its subtrees so no
      branch is repeated along a path.
    - Never mutates WAL or collapses competing hypotheses. -/
def buildBoundedDecisionTree
    {BId HId EId QId Obs : Type} [DecidableEq BId] [DecidableEq Obs]
    (costOf : BId → Nat) :
    Nat →
    List (BoundedBranchProposal BId HId EId Obs) →
    List (CompetingHypothesis HId EId QId) →
    Nat →
    ReadDecisionTree BId Obs
  | 0, _, surviving, accumCost =>
      .leaf surviving.length accumCost
  | fuel + 1, candidates, surviving, accumCost =>
      let baseLeaf := ReadDecisionTree.leaf surviving.length accumCost
      if surviving.length ≤ 1 then
        baseLeaf
      else
        let readOnly := candidates.filter (fun b => b.branchKind == BranchKind.readDiscriminator)
        let candidateTrees := readOnly.map (fun b =>
          let nextCost := accumCost + costOf b.id
          let remainingCands := readOnly.filter (fun c => c.id != b.id)
          let outcomes := distinctPredictedOutcomes b surviving
          let children := outcomes.map (fun v =>
            let nextSurv := filterConsistentHypotheses b v surviving
            (v, buildBoundedDecisionTree costOf fuel remainingCands nextSurv nextCost))
          ReadDecisionTree.branch b.id b.branchKind (costOf b.id) children)
        selectBestTree baseLeaf candidateTrees

/-- Top-level bounded decision tree entry point enforcing `min requestedDepth 3`. -/
def planBoundedReadDiscriminatorTree
    {BId HId EId QId Obs : Type} [DecidableEq BId] [DecidableEq Obs]
    (requestedDepth : Nat)
    (costOf : BId → Nat)
    (candidates : List (BoundedBranchProposal BId HId EId Obs))
    (surviving : List (CompetingHypothesis HId EId QId)) :
    ReadDecisionTree BId Obs :=
  buildBoundedDecisionTree costOf (min requestedDepth maxDecisionTreeDepth) candidates surviving 0

theorem childrenAllReadDiscriminatorsB_of_forall {BId Obs : Type}
    (children : List (Obs × ReadDecisionTree BId Obs))
    (hAll : ∀ p ∈ children, treeAllReadDiscriminatorsB p.2 = true) :
    childrenAllReadDiscriminatorsB children = true := by
  induction children with
  | nil => rfl
  | cons p ps ih =>
      rcases p with ⟨v, t⟩
      simp only [childrenAllReadDiscriminatorsB, Bool.and_eq_true]
      exact ⟨hAll (v, t) (List.Mem.head ps),
             ih (fun q hq => hAll q (List.Mem.tail (v, t) hq))⟩

theorem childrenMaxDepth_le_of_forall {BId Obs : Type}
    (bound : Nat)
    (children : List (Obs × ReadDecisionTree BId Obs))
    (hAll : ∀ p ∈ children, treeDepth p.2 ≤ bound) :
    childrenMaxDepth children ≤ bound := by
  induction children with
  | nil => exact Nat.zero_le bound
  | cons p ps ih =>
      rcases p with ⟨v, t⟩
      simp only [childrenMaxDepth]
      exact Nat.max_le.mpr ⟨hAll (v, t) (List.Mem.head ps),
                            ih (fun q hq => hAll q (List.Mem.tail (v, t) hq))⟩

theorem childrenMaxRemaining_le_of_forall {BId Obs : Type}
    (bound : Nat)
    (children : List (Obs × ReadDecisionTree BId Obs))
    (hAll : ∀ p ∈ children, treeWorstCaseRemaining p.2 ≤ bound) :
    childrenMaxRemaining children ≤ bound := by
  induction children with
  | nil => exact Nat.zero_le bound
  | cons p ps ih =>
      rcases p with ⟨v, t⟩
      simp only [childrenMaxRemaining]
      exact Nat.max_le.mpr ⟨hAll (v, t) (List.Mem.head ps),
                            ih (fun q hq => hAll q (List.Mem.tail (v, t) hq))⟩

/-- Every branch node in a built bounded decision tree is strictly a
    `.readDiscriminator` (zero `.destructiveRemediation` nodes at any depth). -/
theorem buildBoundedDecisionTree_all_read_discriminators
    {BId HId EId QId Obs : Type} [DecidableEq BId] [DecidableEq Obs]
    (costOf : BId → Nat)
    (fuel : Nat)
    (candidates : List (BoundedBranchProposal BId HId EId Obs))
    (surviving : List (CompetingHypothesis HId EId QId))
    (accumCost : Nat) :
    treeAllReadDiscriminatorsB
      (buildBoundedDecisionTree costOf fuel candidates surviving accumCost) = true := by
  induction fuel generalizing candidates surviving accumCost with
  | zero => rfl
  | succ d ih =>
      unfold buildBoundedDecisionTree
      dsimp only
      split
      · rfl
      · apply selectBestTree_preserves_prop (fun t => treeAllReadDiscriminatorsB t = true)
        · rfl
        · intro t ht
          rw [List.mem_map] at ht
          rcases ht with ⟨b, hbMem, rfl⟩
          rw [List.mem_filter] at hbMem
          simp only [treeAllReadDiscriminatorsB, Bool.and_eq_true]
          refine ⟨hbMem.2, ?_⟩
          apply childrenAllReadDiscriminatorsB_of_forall
          intro p hp
          rw [List.mem_map] at hp
          rcases hp with ⟨v, _, rfl⟩
          exact ih _ _ _

theorem planBoundedReadDiscriminatorTree_excludes_all_destructive_branches
    {BId HId EId QId Obs : Type} [DecidableEq BId] [DecidableEq Obs]
    (requestedDepth : Nat)
    (costOf : BId → Nat)
    (candidates : List (BoundedBranchProposal BId HId EId Obs))
    (surviving : List (CompetingHypothesis HId EId QId)) :
    treeAllReadDiscriminatorsB
      (planBoundedReadDiscriminatorTree requestedDepth costOf candidates surviving) = true :=
  buildBoundedDecisionTree_all_read_discriminators costOf _ candidates surviving 0

/-- Tree depth never exceeds the fuel budget. -/
theorem buildBoundedDecisionTree_depth_le
    {BId HId EId QId Obs : Type} [DecidableEq BId] [DecidableEq Obs]
    (costOf : BId → Nat)
    (fuel : Nat)
    (candidates : List (BoundedBranchProposal BId HId EId Obs))
    (surviving : List (CompetingHypothesis HId EId QId))
    (accumCost : Nat) :
    treeDepth (buildBoundedDecisionTree costOf fuel candidates surviving accumCost) ≤ fuel := by
  induction fuel generalizing candidates surviving accumCost with
  | zero => exact Nat.le_refl 0
  | succ d ih =>
      unfold buildBoundedDecisionTree
      dsimp only
      split
      · exact Nat.zero_le (d + 1)
      · apply selectBestTree_preserves_prop (fun t => treeDepth t ≤ d + 1)
        · exact Nat.zero_le (d + 1)
        · intro t ht
          rw [List.mem_map] at ht
          rcases ht with ⟨b, _, rfl⟩
          simp only [treeDepth]
          have hChild :
              childrenMaxDepth
                ((distinctPredictedOutcomes b surviving).map (fun v =>
                  (v, buildBoundedDecisionTree costOf d
                        ((candidates.filter (fun b => b.branchKind == BranchKind.readDiscriminator)).filter
                          (fun c => c.id != b.id))
                        (filterConsistentHypotheses b v surviving)
                        (accumCost + costOf b.id)))) ≤ d := by
            apply childrenMaxDepth_le_of_forall
            intro p hp
            rw [List.mem_map] at hp
            rcases hp with ⟨v, _, rfl⟩
            exact ih _ _ _
          omega

theorem planBoundedReadDiscriminatorTree_depth_le_budget
    {BId HId EId QId Obs : Type} [DecidableEq BId] [DecidableEq Obs]
    (requestedDepth : Nat)
    (costOf : BId → Nat)
    (candidates : List (BoundedBranchProposal BId HId EId Obs))
    (surviving : List (CompetingHypothesis HId EId QId)) :
    treeDepth (planBoundedReadDiscriminatorTree requestedDepth costOf candidates surviving) ≤
      requestedDepth ∧
    treeDepth (planBoundedReadDiscriminatorTree requestedDepth costOf candidates surviving) ≤
      maxDecisionTreeDepth := by
  have hLe := buildBoundedDecisionTree_depth_le costOf
    (min requestedDepth maxDecisionTreeDepth) candidates surviving 0
  exact ⟨Nat.le_trans hLe (Nat.min_le_left _ _), Nat.le_trans hLe (Nat.min_le_right _ _)⟩

/-- Worst-case remaining surviving hypotheses never exceeds the initial surviving count. -/
theorem buildBoundedDecisionTree_worstCase_le_initial
    {BId HId EId QId Obs : Type} [DecidableEq BId] [DecidableEq Obs]
    (costOf : BId → Nat)
    (fuel : Nat)
    (candidates : List (BoundedBranchProposal BId HId EId Obs))
    (surviving : List (CompetingHypothesis HId EId QId))
    (accumCost : Nat) :
    treeWorstCaseRemaining
      (buildBoundedDecisionTree costOf fuel candidates surviving accumCost) ≤
    surviving.length := by
  cases fuel with
  | zero => exact Nat.le_refl _
  | succ d =>
      unfold buildBoundedDecisionTree
      dsimp only
      split
      · exact Nat.le_refl _
      · exact selectBestTree_worstCase_le_base (.leaf surviving.length accumCost) _

/-- If at least one `.readDiscriminator` branch strictly separates two surviving
    hypotheses (`b.predict h1.id ≠ b.predict h2.id`) and `fuel ≥ 1`, then the
    planned bounded decision tree strictly reduces worst-case surviving count. -/
theorem buildBoundedDecisionTree_strict_discriminator_reduces_worst_case
    {BId HId EId QId Obs : Type} [DecidableEq BId] [DecidableEq Obs]
    (costOf : BId → Nat)
    (d : Nat)
    (candidates : List (BoundedBranchProposal BId HId EId Obs))
    (surviving : List (CompetingHypothesis HId EId QId))
    (accumCost : Nat)
    (b : BoundedBranchProposal BId HId EId Obs)
    (hbMem : b ∈ candidates)
    (hbRead : b.branchKind = BranchKind.readDiscriminator)
    (h1 h2 : CompetingHypothesis HId EId QId)
    (hMem1 : h1 ∈ surviving)
    (hMem2 : h2 ∈ surviving)
    (hSep : b.predict h1.id ≠ b.predict h2.id) :
    treeWorstCaseRemaining
      (buildBoundedDecisionTree costOf (d + 1) candidates surviving accumCost) <
    surviving.length := by
  have hGt1 : ¬ (surviving.length ≤ 1) := by
    have hNe : h1 ≠ h2 := by
      intro hEq
      subst hEq
      exact hSep rfl
    cases surviving with
    | nil => cases hMem1
    | cons x rest =>
        cases rest with
        | nil =>
            simp only [List.mem_singleton] at hMem1 hMem2
            exact absurd (hMem1.trans hMem2.symm) hNe
        | cons y ys =>
            simp only [List.length_cons]
            omega
  unfold buildBoundedDecisionTree
  dsimp only
  simp only [hGt1, ↓reduceIte]
  let readOnly := candidates.filter (fun c => c.branchKind == BranchKind.readDiscriminator)
  have hbInRead : b ∈ readOnly := by
    rw [List.mem_filter]
    exact ⟨hbMem, by simp [hbRead]⟩
  let bTree :=
    ReadDecisionTree.branch b.id b.branchKind (costOf b.id)
      ((distinctPredictedOutcomes b surviving).map (fun v =>
        let nextSurv := filterConsistentHypotheses b v surviving
        (v, buildBoundedDecisionTree costOf d
              (readOnly.filter (fun c => c.id != b.id)) nextSurv (accumCost + costOf b.id))))
  have hbTreeMem : bTree ∈ readOnly.map (fun b' =>
      let nextCost := accumCost + costOf b'.id
      let remainingCands := readOnly.filter (fun c => c.id != b'.id)
      let outcomes := distinctPredictedOutcomes b' surviving
      let children := outcomes.map (fun v =>
        let nextSurv := filterConsistentHypotheses b' v surviving
        (v, buildBoundedDecisionTree costOf d remainingCands nextSurv nextCost))
      ReadDecisionTree.branch b'.id b'.branchKind (costOf b'.id) children) := by
    rw [List.mem_map]
    exact ⟨b, hbInRead, rfl⟩
  have hSelLe := selectBestTree_worstCase_le_mem (.leaf surviving.length accumCost) _ bTree hbTreeMem
  have hBTreeLt : treeWorstCaseRemaining bTree ≤ surviving.length - 1 := by
    simp only [bTree, treeWorstCaseRemaining]
    apply childrenMaxRemaining_le_of_forall
    intro p hp
    rw [List.mem_map] at hp
    rcases hp with ⟨v, _, rfl⟩
    dsimp only
    have hSubLe := buildBoundedDecisionTree_worstCase_le_initial costOf d
      (readOnly.filter (fun c => c.id != b.id))
      (filterConsistentHypotheses b v surviving)
      (accumCost + costOf b.id)
    have hStrict := filterConsistentHypotheses_strict_lt_of_discriminator
      b v surviving h1 h2 hMem1 hMem2 hSep
    omega
  have hPos : 0 < surviving.length := by omega
  dsimp only [readOnly] at hSelLe
  omega

/-- Bit-for-bit heuristic invariance of the bounded decision tree builder:
    perturbing `missingClaimCount` and `modelFitScore` yields the exact same
    decision tree at every depth. -/
theorem buildBoundedDecisionTree_heuristic_invariance
    {BId HId EId QId Obs : Type} [DecidableEq BId] [DecidableEq Obs]
    (costOf : BId → Nat)
    (newMissing newFit : HId → Nat)
    (fuel : Nat)
    (candidates : List (BoundedBranchProposal BId HId EId Obs))
    (surviving : List (CompetingHypothesis HId EId QId))
    (accumCost : Nat) :
    buildBoundedDecisionTree costOf fuel candidates
      (surviving.map (perturbHeuristics newMissing newFit)) accumCost =
    buildBoundedDecisionTree costOf fuel candidates surviving accumCost := by
  induction fuel generalizing candidates surviving accumCost with
  | zero =>
      simp [buildBoundedDecisionTree]
  | succ d ih =>
      unfold buildBoundedDecisionTree
      simp only [List.length_map]
      split
      · rfl
      · congr 1
        apply List.map_congr_left
        intro b _
        congr 1
        rw [distinctPredictedOutcomes_perturbHeuristics]
        apply List.map_congr_left
        intro v _
        rw [filterConsistentHypotheses_perturbHeuristics]
        rw [ih]

theorem planBoundedReadDiscriminatorTree_heuristic_invariance
    {BId HId EId QId Obs : Type} [DecidableEq BId] [DecidableEq Obs]
    (requestedDepth : Nat)
    (costOf : BId → Nat)
    (newMissing newFit : HId → Nat)
    (candidates : List (BoundedBranchProposal BId HId EId Obs))
    (surviving : List (CompetingHypothesis HId EId QId)) :
    planBoundedReadDiscriminatorTree requestedDepth costOf candidates
      (surviving.map (perturbHeuristics newMissing newFit)) =
    planBoundedReadDiscriminatorTree requestedDepth costOf candidates surviving :=
  buildBoundedDecisionTree_heuristic_invariance costOf newMissing newFit _ candidates surviving 0

/-- Full read-only bounded-horizon decision tree plan coupled with its Zone-1
    KV-prefix-stable preview TurnPacket and WAL isolation receipt. -/
structure BoundedDecisionTreePlan (HId EId QId BId Obs : Type) where
  baseWalSnapshot : WorkspaceTemporalSnapshot
  scope : ReplayScope
  walMutated : Bool
  maxDepthBudget : Nat
  tree : ReadDecisionTree BId Obs
  worstCaseRemainingSurviving : Nat
  worstCaseTotalCost : Nat
  previewPacket : TwoZoneHypothesisTurnPacket HId EId QId BId
  authority : NonAuthorityReceipt
  actionAuthorized : Bool

def buildBoundedDecisionTreePlan
    {BId HId EId QId Obs SId MId : Type}
    [DecidableEq BId] [DecidableEq EId] [DecidableEq HId] [DecidableEq Obs] [DecidableEq SId]
    (basePacket : TwoZoneTurnPacket)
    (renderZone2 : List (Zone2HypothesisCard HId EId QId) →
      List (ReadDiscriminatorCandidate BId) → String)
    (baseWalSnapshot : WorkspaceTemporalSnapshot)
    (forkName : String)
    (sealOf : EId → EvidenceSeal EId SId)
    (query : BitemporalCoord)
    (muts : List (JournalMutation SId MId))
    (nodes : List (EvidenceNode EId))
    (fuel : Nat)
    (claimsExhaustive : Bool)
    (costOf pairCountOf : BId → Nat)
    (drillDownIds : List HId)
    (requestedDepth : Nat)
    (branches : List (BoundedBranchProposal BId HId EId Obs))
    (hypotheses : List (CompetingHypothesis HId EId QId)) :
    BoundedDecisionTreePlan HId EId QId BId Obs :=
  let pkt := buildTwoZoneHypothesisTurnPacket basePacket renderZone2 sealOf query muts nodes fuel
    claimsExhaustive costOf pairCountOf drillDownIds branches hypotheses
  let projected := projectEvidenceNodes sealOf query muts nodes
  let linInv := isLineageInvalidB fuel projected
  let strongL := fun e => isStrongLiveB fuel projected e
  let surviving := hypotheses.filter (fun h => hypothesisStatusOf linInv strongL h == .surviving)
  let t := planBoundedReadDiscriminatorTree requestedDepth costOf branches surviving
  { baseWalSnapshot := baseWalSnapshot
    scope := ReplayScope.hypothetical forkName
    walMutated := false
    maxDepthBudget := min requestedDepth maxDecisionTreeDepth
    tree := t
    worstCaseRemainingSurviving := treeWorstCaseRemaining t
    worstCaseTotalCost := treeWorstCaseCost t
    previewPacket := pkt
    authority := zeroAuthorityReceipt
    actionAuthorized := false }

theorem bounded_decision_tree_plan_never_mutates_wal
    {BId HId EId QId Obs SId MId : Type}
    [DecidableEq BId] [DecidableEq EId] [DecidableEq HId] [DecidableEq Obs] [DecidableEq SId]
    (basePacket : TwoZoneTurnPacket)
    (renderZone2 : List (Zone2HypothesisCard HId EId QId) →
      List (ReadDiscriminatorCandidate BId) → String)
    (baseWalSnapshot : WorkspaceTemporalSnapshot)
    (forkName : String)
    (sealOf : EId → EvidenceSeal EId SId)
    (query : BitemporalCoord)
    (muts : List (JournalMutation SId MId))
    (nodes : List (EvidenceNode EId))
    (fuel : Nat)
    (claimsExhaustive : Bool)
    (costOf pairCountOf : BId → Nat)
    (drillDownIds : List HId)
    (requestedDepth : Nat)
    (branches : List (BoundedBranchProposal BId HId EId Obs))
    (hypotheses : List (CompetingHypothesis HId EId QId)) :
    let plan := buildBoundedDecisionTreePlan basePacket renderZone2 baseWalSnapshot forkName
      sealOf query muts nodes fuel claimsExhaustive costOf pairCountOf drillDownIds
      requestedDepth branches hypotheses
    plan.walMutated = false ∧
    plan.baseWalSnapshot = baseWalSnapshot ∧
    plan.scope = ReplayScope.hypothetical forkName :=
  ⟨rfl, rfl, rfl⟩

theorem bounded_decision_tree_plan_zone1_zero_drift
    {BId HId EId QId Obs SId MId : Type}
    [DecidableEq BId] [DecidableEq EId] [DecidableEq HId] [DecidableEq Obs] [DecidableEq SId]
    (basePacket : TwoZoneTurnPacket)
    (renderZone2 : List (Zone2HypothesisCard HId EId QId) →
      List (ReadDiscriminatorCandidate BId) → String)
    (baseWalSnapshot : WorkspaceTemporalSnapshot)
    (forkName : String)
    (sealOf : EId → EvidenceSeal EId SId)
    (query : BitemporalCoord)
    (mutsBefore mutsPlan : List (JournalMutation SId MId))
    (nodes : List (EvidenceNode EId))
    (fuel : Nat)
    (claimsExhaustive : Bool)
    (costOf pairCountOf : BId → Nat)
    (drillDownIdsBefore drillDownIdsPlan : List HId)
    (requestedDepth : Nat)
    (branches : List (BoundedBranchProposal BId HId EId Obs))
    (hypotheses : List (CompetingHypothesis HId EId QId)) :
    (buildTwoZoneHypothesisTurnPacket basePacket renderZone2 sealOf query mutsBefore nodes fuel
      claimsExhaustive costOf pairCountOf drillDownIdsBefore branches hypotheses).zone1PrefixText =
    (buildBoundedDecisionTreePlan basePacket renderZone2 baseWalSnapshot forkName
      sealOf query mutsPlan nodes fuel claimsExhaustive costOf pairCountOf drillDownIdsPlan
      requestedDepth branches hypotheses).previewPacket.zone1PrefixText :=
  rfl

theorem bounded_decision_tree_plan_preserves_all_competing_hypotheses
    {BId HId EId QId Obs SId MId : Type}
    [DecidableEq BId] [DecidableEq EId] [DecidableEq HId] [DecidableEq Obs] [DecidableEq SId]
    (basePacket : TwoZoneTurnPacket)
    (renderZone2 : List (Zone2HypothesisCard HId EId QId) →
      List (ReadDiscriminatorCandidate BId) → String)
    (baseWalSnapshot : WorkspaceTemporalSnapshot)
    (forkName : String)
    (sealOf : EId → EvidenceSeal EId SId)
    (query : BitemporalCoord)
    (muts : List (JournalMutation SId MId))
    (nodes : List (EvidenceNode EId))
    (fuel : Nat)
    (claimsExhaustive : Bool)
    (costOf pairCountOf : BId → Nat)
    (drillDownIds : List HId)
    (requestedDepth : Nat)
    (branches : List (BoundedBranchProposal BId HId EId Obs))
    (hypotheses : List (CompetingHypothesis HId EId QId)) :
    let plan := buildBoundedDecisionTreePlan basePacket renderZone2 baseWalSnapshot forkName
      sealOf query muts nodes fuel claimsExhaustive costOf pairCountOf drillDownIds
      requestedDepth branches hypotheses
    plan.previewPacket.hypothesisCards.length = hypotheses.length ∧
    plan.previewPacket.favoredPathCollapsed = false := by
  unfold buildBoundedDecisionTreePlan
  exact ⟨(every_competing_hypothesis_preserved_in_zone2 basePacket renderZone2 sealOf query
          muts nodes fuel claimsExhaustive costOf pairCountOf drillDownIds branches hypotheses).1,
         rfl⟩

theorem bounded_decision_tree_plan_heuristic_invariance
    {BId HId EId QId Obs SId MId : Type}
    [DecidableEq BId] [DecidableEq EId] [DecidableEq HId] [DecidableEq Obs] [DecidableEq SId]
    (basePacket : TwoZoneTurnPacket)
    (renderZone2 : List (Zone2HypothesisCard HId EId QId) →
      List (ReadDiscriminatorCandidate BId) → String)
    (baseWalSnapshot : WorkspaceTemporalSnapshot)
    (forkName : String)
    (sealOf : EId → EvidenceSeal EId SId)
    (query : BitemporalCoord)
    (muts : List (JournalMutation SId MId))
    (nodes : List (EvidenceNode EId))
    (fuel : Nat)
    (claimsExhaustive : Bool)
    (costOf pairCountOf : BId → Nat)
    (drillDownIds : List HId)
    (requestedDepth : Nat)
    (newMissing newFit : HId → Nat)
    (branches : List (BoundedBranchProposal BId HId EId Obs))
    (hypotheses : List (CompetingHypothesis HId EId QId)) :
    buildBoundedDecisionTreePlan basePacket renderZone2 baseWalSnapshot forkName
      sealOf query muts nodes fuel claimsExhaustive costOf pairCountOf drillDownIds
      requestedDepth branches (hypotheses.map (perturbHeuristics newMissing newFit)) =
    buildBoundedDecisionTreePlan basePacket renderZone2 baseWalSnapshot forkName
      sealOf query muts nodes fuel claimsExhaustive costOf pairCountOf drillDownIds
      requestedDepth branches hypotheses := by
  unfold buildBoundedDecisionTreePlan
  have hPkt :
      buildTwoZoneHypothesisTurnPacket basePacket renderZone2 sealOf query muts nodes fuel
        claimsExhaustive costOf pairCountOf drillDownIds branches
        (hypotheses.map (perturbHeuristics newMissing newFit)) =
      buildTwoZoneHypothesisTurnPacket basePacket renderZone2 sealOf query muts nodes fuel
        claimsExhaustive costOf pairCountOf drillDownIds branches hypotheses :=
    zone2_hypothesis_turn_packet_heuristic_invariance basePacket renderZone2 sealOf query
      muts nodes fuel claimsExhaustive costOf pairCountOf drillDownIds newMissing newFit
      branches hypotheses
  let projected := projectEvidenceNodes sealOf query muts nodes
  let linInv := isLineageInvalidB fuel projected
  let strongL := fun e => isStrongLiveB fuel projected e
  have hSurv :
      (hypotheses.map (perturbHeuristics newMissing newFit)).filter
        (fun h => hypothesisStatusOf linInv strongL h == .surviving) =
      (hypotheses.filter
        (fun h => hypothesisStatusOf linInv strongL h == .surviving)).map
        (perturbHeuristics newMissing newFit) := by
    clear hPkt
    induction hypotheses with
    | nil => rfl
    | cons h hs ih =>
        simp only [List.map_cons, List.filter_cons]
        have hStat :
            hypothesisStatusOf linInv strongL (perturbHeuristics newMissing newFit h) =
            hypothesisStatusOf linInv strongL h := rfl
        rw [hStat]
        by_cases hMatch : (hypothesisStatusOf linInv strongL h == .surviving) = true
        · simp [hMatch, ih]
        · simp [hMatch, ih]
  have hTree :
      planBoundedReadDiscriminatorTree requestedDepth costOf branches
        ((hypotheses.map (perturbHeuristics newMissing newFit)).filter
          (fun h => hypothesisStatusOf linInv strongL h == .surviving)) =
      planBoundedReadDiscriminatorTree requestedDepth costOf branches
        (hypotheses.filter
          (fun h => hypothesisStatusOf linInv strongL h == .surviving)) := by
    rw [hSurv]
    exact planBoundedReadDiscriminatorTree_heuristic_invariance requestedDepth costOf
      newMissing newFit branches _
  dsimp only
  rw [hPkt, hTree]

/-! ## Part 2: Trust-Floor Gated Multi-Investigator Conflict Adjudication Ceremony -/

/-- Strictly higher trust floor required to adjudicate a conflict between two
    peer `.observedFact` (rank 2) investigators: only `.signedAttestation`
    (rank 3) is admissible. -/
def adjudicationTrustFloor : Nat := 3

inductive AdjudicationDecision (OId : Type) where
  | selectObservation (winningObservationId : OId)
  | markInconclusive
  deriving DecidableEq, Repr

structure ObservationConflictEntry (OId BId DId : Type) where
  conflictDigest : DId
  branchId : BId
  observationIdA : OId
  observationIdB : OId
  clockDomain : Nat
  validTime : Nat
  deriving DecidableEq

structure ConflictAdjudicationRecord (AId OId DId : Type) where
  adjudicationId : AId
  conflictDigest : DId
  adjudicatorRole : ObservationProposerRole
  decision : AdjudicationDecision OId
  coord : BitemporalCoord
  authority : NonAuthorityReceipt := zeroAuthorityReceipt
  deriving DecidableEq

/-- Fail-closed gate for accepting a conflict adjudication record:
    1. `proposerRank adjudicatorRole ≥ 3` (`.signedAttestation` ONLY).
    2. Exact `conflictDigest` match against the quarantined conflict.
    3. Exact `clockDomain` match.
    4. If `.selectObservation winId`, `winId` must be one of the two conflicting
       observation IDs (`observationIdA` or `observationIdB`). -/
def adjudicationAdmissibleB {AId OId BId DId : Type} [DecidableEq OId] [DecidableEq DId]
    (conflict : ObservationConflictEntry OId BId DId)
    (adj : ConflictAdjudicationRecord AId OId DId) : Bool :=
  decide (adjudicationTrustFloor ≤ proposerRank adj.adjudicatorRole) &&
  (adj.conflictDigest == conflict.conflictDigest) &&
  (adj.coord.clockDomain == conflict.clockDomain) &&
  match adj.decision with
  | .markInconclusive => true
  | .selectObservation winId =>
      (winId == conflict.observationIdA) || (winId == conflict.observationIdB)

theorem adjudication_rejects_model_proposal {AId OId BId DId : Type}
    [DecidableEq OId] [DecidableEq DId]
    (conflict : ObservationConflictEntry OId BId DId)
    (adj : ConflictAdjudicationRecord AId OId DId)
    (hRole : adj.adjudicatorRole = .modelProposal) :
    adjudicationAdmissibleB conflict adj = false := by
  simp [adjudicationAdmissibleB, adjudicationTrustFloor, proposerRank, hRole]

theorem adjudication_rejects_operator_draft {AId OId BId DId : Type}
    [DecidableEq OId] [DecidableEq DId]
    (conflict : ObservationConflictEntry OId BId DId)
    (adj : ConflictAdjudicationRecord AId OId DId)
    (hRole : adj.adjudicatorRole = .operatorDraft) :
    adjudicationAdmissibleB conflict adj = false := by
  simp [adjudicationAdmissibleB, adjudicationTrustFloor, proposerRank, hRole]

theorem adjudication_rejects_peer_observed_fact {AId OId BId DId : Type}
    [DecidableEq OId] [DecidableEq DId]
    (conflict : ObservationConflictEntry OId BId DId)
    (adj : ConflictAdjudicationRecord AId OId DId)
    (hRole : adj.adjudicatorRole = .observedFact) :
    adjudicationAdmissibleB conflict adj = false := by
  simp [adjudicationAdmissibleB, adjudicationTrustFloor, proposerRank, hRole]

theorem adjudication_rejects_conflict_digest_mismatch {AId OId BId DId : Type}
    [DecidableEq OId] [DecidableEq DId]
    (conflict : ObservationConflictEntry OId BId DId)
    (adj : ConflictAdjudicationRecord AId OId DId)
    (hNe : adj.conflictDigest ≠ conflict.conflictDigest) :
    adjudicationAdmissibleB conflict adj = false := by
  simp [adjudicationAdmissibleB, beq_false_of_ne hNe]

theorem adjudication_rejects_clock_domain_mismatch {AId OId BId DId : Type}
    [DecidableEq OId] [DecidableEq DId]
    (conflict : ObservationConflictEntry OId BId DId)
    (adj : ConflictAdjudicationRecord AId OId DId)
    (hNe : adj.coord.clockDomain ≠ conflict.clockDomain) :
    adjudicationAdmissibleB conflict adj = false := by
  simp [adjudicationAdmissibleB, beq_false_of_ne hNe]

theorem adjudication_rejects_unknown_winning_observation {AId OId BId DId : Type}
    [DecidableEq OId] [DecidableEq DId]
    (conflict : ObservationConflictEntry OId BId DId)
    (adj : ConflictAdjudicationRecord AId OId DId)
    (winId : OId)
    (hDec : adj.decision = .selectObservation winId)
    (hNeA : winId ≠ conflict.observationIdA)
    (hNeB : winId ≠ conflict.observationIdB) :
    adjudicationAdmissibleB conflict adj = false := by
  simp [adjudicationAdmissibleB, hDec, beq_false_of_ne hNeA, beq_false_of_ne hNeB]

/-- Result of applying a single conflict adjudication ceremony to a raw WAL
    observation batch. `rawObservations` is strictly preserved append-only. -/
structure AdjudicatedObservationBatch (OId BId EId Obs : Type) where
  rawObservations : List (DiscriminatorObservation OId BId EId Obs)
  effectiveObservations : List (DiscriminatorObservation OId BId EId Obs)
  supersededObservationIds : List OId
  quarantinedObservationIds : List OId
  accepted : Bool
  authority : NonAuthorityReceipt
  actionAuthorized : Bool

def applyConflictAdjudication
    {AId OId BId EId Obs DId : Type}
    [DecidableEq OId] [DecidableEq BId] [DecidableEq Obs] [DecidableEq DId]
    (batch : List (DiscriminatorObservation OId BId EId Obs))
    (conflict : ObservationConflictEntry OId BId DId)
    (adj : ConflictAdjudicationRecord AId OId DId) :
    AdjudicatedObservationBatch OId BId EId Obs :=
  let baseAdmitted := admitNonConflictingObservations batch
  if adjudicationAdmissibleB conflict adj then
    match adj.decision with
    | .markInconclusive =>
        { rawObservations := batch
          effectiveObservations := baseAdmitted
          supersededObservationIds := []
          quarantinedObservationIds := [conflict.observationIdA, conflict.observationIdB]
          accepted := true
          authority := zeroAuthorityReceipt
          actionAuthorized := false }
    | .selectObservation winId =>
        let loseId :=
          if winId == conflict.observationIdA then conflict.observationIdB
          else conflict.observationIdA
        let winnerObs := batch.filter (fun o => o.observationId == winId)
        { rawObservations := batch
          effectiveObservations := baseAdmitted ++ winnerObs
          supersededObservationIds := [loseId]
          quarantinedObservationIds := []
          accepted := true
          authority := zeroAuthorityReceipt
          actionAuthorized := false }
  else
    { rawObservations := batch
      effectiveObservations := baseAdmitted
      supersededObservationIds := []
      quarantinedObservationIds := [conflict.observationIdA, conflict.observationIdB]
      accepted := false
      authority := zeroAuthorityReceipt
      actionAuthorized := false }

/-- Append-only WAL immutability: conflict adjudication NEVER deletes or alters
    any raw observation record from the underlying WAL batch. -/
theorem adjudication_preserves_raw_observation_history
    {AId OId BId EId Obs DId : Type}
    [DecidableEq OId] [DecidableEq BId] [DecidableEq Obs] [DecidableEq DId]
    (batch : List (DiscriminatorObservation OId BId EId Obs))
    (conflict : ObservationConflictEntry OId BId DId)
    (adj : ConflictAdjudicationRecord AId OId DId) :
    (applyConflictAdjudication batch conflict adj).rawObservations = batch := by
  unfold applyConflictAdjudication
  split
  · cases adj.decision <;> rfl
  · rfl

theorem rejected_adjudication_keeps_conflict_quarantined
    {AId OId BId EId Obs DId : Type}
    [DecidableEq OId] [DecidableEq BId] [DecidableEq Obs] [DecidableEq DId]
    (batch : List (DiscriminatorObservation OId BId EId Obs))
    (conflict : ObservationConflictEntry OId BId DId)
    (adj : ConflictAdjudicationRecord AId OId DId)
    (hRej : adjudicationAdmissibleB conflict adj = false) :
    (applyConflictAdjudication batch conflict adj).accepted = false ∧
    (applyConflictAdjudication batch conflict adj).effectiveObservations =
      admitNonConflictingObservations batch := by
  simp [applyConflictAdjudication, hRej]

theorem inconclusive_adjudication_keeps_conflict_quarantined
    {AId OId BId EId Obs DId : Type}
    [DecidableEq OId] [DecidableEq BId] [DecidableEq Obs] [DecidableEq DId]
    (batch : List (DiscriminatorObservation OId BId EId Obs))
    (conflict : ObservationConflictEntry OId BId DId)
    (adj : ConflictAdjudicationRecord AId OId DId)
    (hInc : adj.decision = .markInconclusive) :
    (applyConflictAdjudication batch conflict adj).effectiveObservations =
      admitNonConflictingObservations batch := by
  unfold applyConflictAdjudication
  split
  · simp [hInc]
  · rfl

/-- When `.selectObservation winId` resolves a conflict between `o1` and `o2`, the
    superseded losing observation is excluded from `effectiveObservations` while
    remaining preserved verbatim in `rawObservations`. -/
theorem selected_adjudication_excludes_superseded_loser_but_preserves_raw
    {AId OId BId EId Obs DId : Type}
    [DecidableEq OId] [DecidableEq BId] [DecidableEq Obs] [DecidableEq DId]
    (batch : List (DiscriminatorObservation OId BId EId Obs))
    (conflict : ObservationConflictEntry OId BId DId)
    (adj : ConflictAdjudicationRecord AId OId DId)
    (winId : OId)
    (oWin oLose : DiscriminatorObservation OId BId EId Obs)
    (hMemWin : oWin ∈ batch)
    (hMemLose : oLose ∈ batch)
    (hConf : observationConflictB oWin oLose = true)
    (hDec : adj.decision = .selectObservation winId)
    (hLoseNeWin : oLose.observationId ≠ winId) :
    let res := applyConflictAdjudication batch conflict adj
    oLose ∉ res.effectiveObservations ∧ oLose ∈ res.rawObservations := by
  intro res
  have hRaw : oLose ∈ res.rawObservations := by
    rw [adjudication_preserves_raw_observation_history]
    exact hMemLose
  have hNotBase : oLose ∉ admitNonConflictingObservations batch :=
    (conflicting_observations_never_silently_collapsed batch oWin oLose hMemWin hMemLose hConf).2
  refine ⟨?_, hRaw⟩
  unfold res applyConflictAdjudication
  split
  · simp only [hDec]
    intro hIn
    rw [List.mem_append] at hIn
    cases hIn with
    | inl hBase => exact hNotBase hBase
    | inr hWin =>
        rw [List.mem_filter] at hWin
        have hEq : oLose.observationId = winId := beq_iff_eq.mp hWin.2
        exact hLoseNeWin hEq
  · exact hNotBase

theorem adjudication_carries_zero_execution_authority
    {AId OId BId EId Obs DId : Type}
    [DecidableEq OId] [DecidableEq BId] [DecidableEq Obs] [DecidableEq DId]
    (batch : List (DiscriminatorObservation OId BId EId Obs))
    (conflict : ObservationConflictEntry OId BId DId)
    (adj : ConflictAdjudicationRecord AId OId DId) :
    let res := applyConflictAdjudication batch conflict adj
    NonAuthoritative res.authority ∧ res.actionAuthorized = false := by
  unfold applyConflictAdjudication
  split
  · cases adj.decision <;> exact ⟨zeroAuthorityReceipt_nonAuthoritative, rfl⟩
  · exact ⟨zeroAuthorityReceipt_nonAuthoritative, rfl⟩

/-! ## Part 3: Master Stage 23 / Slice 82 Soundness Theorem -/

/-- Master Stage 23 / Slice 82 Soundness Theorem:
    Jointly proves across bounded-horizon sequential read-discriminator decision
    trees and trust-floor gated multi-investigator conflict adjudication:
    1. Zero `.destructiveRemediation` branches at every tree depth.
    2. Depth strictly bounded by `min requestedDepth 3`.
    3. Zero WAL mutation (`walMutated = false`, `baseWalSnapshot = snap`,
       `scope = .hypothetical forkName`).
    4. Bit-for-bit Zone-1 KV-Prefix zero-drift invariance.
    5. 1-to-1 competing-hypothesis preservation without single-path collapse.
    6. Bit-for-bit heuristic invariance against `missingClaimCount` / `modelFitScore`.
    7. Unconditional zero execution authority across both planning and adjudication.
    8. Append-only raw WAL observation history immutability under adjudication. -/
theorem bounded_decision_tree_and_conflict_adjudication_soundness
    {AId OId BId HId EId QId Obs SId MId DId : Type}
    [DecidableEq OId] [DecidableEq BId] [DecidableEq EId] [DecidableEq HId]
    [DecidableEq Obs] [DecidableEq SId] [DecidableEq DId]
    (basePacket : TwoZoneTurnPacket)
    (renderZone2 : List (Zone2HypothesisCard HId EId QId) →
      List (ReadDiscriminatorCandidate BId) → String)
    (baseWalSnapshot : WorkspaceTemporalSnapshot)
    (forkName : String)
    (sealOf : EId → EvidenceSeal EId SId)
    (query : BitemporalCoord)
    (mutsBefore mutsPlan : List (JournalMutation SId MId))
    (nodes : List (EvidenceNode EId))
    (fuel : Nat)
    (claimsExhaustive : Bool)
    (costOf pairCountOf : BId → Nat)
    (drillDownIdsBefore drillDownIdsPlan : List HId)
    (requestedDepth : Nat)
    (newMissing newFit : HId → Nat)
    (branches : List (BoundedBranchProposal BId HId EId Obs))
    (hypotheses : List (CompetingHypothesis HId EId QId))
    (batch : List (DiscriminatorObservation OId BId EId Obs))
    (conflict : ObservationConflictEntry OId BId DId)
    (adj : ConflictAdjudicationRecord AId OId DId) :
    let pktLive := buildTwoZoneHypothesisTurnPacket basePacket renderZone2 sealOf query
      mutsBefore nodes fuel claimsExhaustive costOf pairCountOf drillDownIdsBefore
      branches hypotheses
    let plan := buildBoundedDecisionTreePlan basePacket renderZone2 baseWalSnapshot forkName
      sealOf query mutsPlan nodes fuel claimsExhaustive costOf pairCountOf drillDownIdsPlan
      requestedDepth branches hypotheses
    let adjRes := applyConflictAdjudication batch conflict adj
    treeAllReadDiscriminatorsB plan.tree = true ∧
    treeDepth plan.tree ≤ requestedDepth ∧
    treeDepth plan.tree ≤ maxDecisionTreeDepth ∧
    plan.walMutated = false ∧
    plan.baseWalSnapshot = baseWalSnapshot ∧
    plan.scope = ReplayScope.hypothetical forkName ∧
    pktLive.zone1PrefixText = plan.previewPacket.zone1PrefixText ∧
    plan.previewPacket.hypothesisCards.length = hypotheses.length ∧
    plan.previewPacket.favoredPathCollapsed = false ∧
    buildBoundedDecisionTreePlan basePacket renderZone2 baseWalSnapshot forkName
      sealOf query mutsPlan nodes fuel claimsExhaustive costOf pairCountOf drillDownIdsPlan
      requestedDepth branches (hypotheses.map (perturbHeuristics newMissing newFit)) = plan ∧
    NonAuthoritative plan.authority ∧
    plan.actionAuthorized = false ∧
    adjRes.rawObservations = batch ∧
    NonAuthoritative adjRes.authority ∧
    adjRes.actionAuthorized = false := by
  intro pktLive plan adjRes
  have hAllRead : treeAllReadDiscriminatorsB plan.tree = true :=
    planBoundedReadDiscriminatorTree_excludes_all_destructive_branches _ _ _ _
  let projectedPlan := projectEvidenceNodes sealOf query mutsPlan nodes
  rcases planBoundedReadDiscriminatorTree_depth_le_budget requestedDepth costOf branches
      (hypotheses.filter (fun h =>
        hypothesisStatusOf (isLineageInvalidB fuel projectedPlan)
          (fun e => isStrongLiveB fuel projectedPlan e) h == .surviving)) with
    ⟨hDepthReq, hDepthCap⟩
  rcases bounded_decision_tree_plan_never_mutates_wal basePacket renderZone2 baseWalSnapshot
      forkName sealOf query mutsPlan nodes fuel claimsExhaustive costOf pairCountOf
      drillDownIdsPlan requestedDepth branches hypotheses with
    ⟨hWal, hSnap, hScope⟩
  rcases bounded_decision_tree_plan_preserves_all_competing_hypotheses basePacket renderZone2
      baseWalSnapshot forkName sealOf query mutsPlan nodes fuel claimsExhaustive costOf
      pairCountOf drillDownIdsPlan requestedDepth branches hypotheses with
    ⟨hLen, hNoCol⟩
  have hHeur := bounded_decision_tree_plan_heuristic_invariance basePacket renderZone2
      baseWalSnapshot forkName sealOf query mutsPlan nodes fuel claimsExhaustive costOf
      pairCountOf drillDownIdsPlan requestedDepth newMissing newFit branches hypotheses
  have hRaw := adjudication_preserves_raw_observation_history batch conflict adj
  rcases adjudication_carries_zero_execution_authority batch conflict adj with
    ⟨hAdjNonAuth, hAdjNoAct⟩
  exact ⟨hAllRead, hDepthReq, hDepthCap, hWal, hSnap, hScope, rfl, hLen, hNoCol, hHeur,
         zeroAuthorityReceipt_nonAuthoritative, rfl, hRaw, hAdjNonAuth, hAdjNoAct⟩

end BoundedDecisionTreeAndConflictAdjudication
