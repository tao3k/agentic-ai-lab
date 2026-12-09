-- SPDX-FileCopyrightText: 2026 tao3k team and Contributors
-- SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

import «82-bounded-decision-tree-and-conflict-adjudication-soundness»

/-!
Slice 83 — Adaptive Multi-Step Decision Tree Cursor Advancement, Fail-Closed
Bitemporal Drift / Unexpected-Outcome / Conflict Re-Planning, & Non-Authoritative
Convergence Soundness (`DecisionTreeCursorAdvancementAndBitemporalReplan`).

Formally proves the Stage 24 invariants extending Slice 82:

1. **Bounded Fast-Path Cursor Advancement (`O(depth)` Subtree Walking)**:
   - Walking admitted `(branchId, observedValue)` edges down a cached
     `ReadDecisionTree` preserves `.readDiscriminator`-only purity at every
     descendant (`walkDecisionTreeCursor_preserves_allRead`) and strictly
     reduces remaining tree depth on every walked step
     (`walkDecisionTreeCursor_depth_le`,
      `cursor_fast_path_depth_strictly_decreases`).
2. **Fail-Closed Re-Planning Triggers (Zero Silent Collapse)**:
   - Any unexpected outcome not matching a child edge of the active branch
     (`cursor_unexpected_outcome_triggers_fail_closed_replan`), any branch-ID
     mismatch (`walkDecisionTreeCursor_branch_mismatch_none`), any unresolved
     multi-investigator observation conflict
     (`cursor_unresolved_conflict_triggers_fail_closed_replan`), any bitemporal
     evidence-lineage drift between the prior plan snapshot and live WAL
     projection (`cursor_bitemporal_lineage_drift_triggers_fail_closed_replan`),
     or any stale plan digest
     (`cursor_stale_plan_digest_triggers_fail_closed_replan`) forces
     `status = .replanRequired`, `fastPathHit = false`, `replanExecuted = true`,
     and recomputes a fresh bounded read-discriminator tree against the live
     WAL projection without silently picking a default or favored branch.
3. **Non-Authoritative Convergence & End-to-End Read-Only Governance**:
   - Even when the cursor reaches `.converged` with at most one surviving
     hypothesis (`treeWorstCaseRemaining activeTree ≤ 1`), execution authority
     remains unconditionally denied
     (`cursor_converged_unique_hypothesis_still_non_authoritative`:
      `NonAuthoritative`, `actionAuthorized = false`,
      `destructiveAutoAuthorized = false`).
   - Every cursor advancement or replan runs strictly read-only in
     `ReplayScope.hypothetical forkName` with zero WAL mutation
     (`cursor_advancement_never_mutates_wal`), bit-for-bit Zone-1 KV-Prefix
     zero-drift (`cursor_advancement_zone1_zero_drift`), 1-to-1 competing
     hypothesis preservation (`cursor_advancement_preserves_all_competing_hypotheses`),
     and bit-for-bit heuristic invariance against `missingClaimCount` /
     `modelFitScore` (`cursor_advancement_heuristic_invariance`).
-/

namespace DecisionTreeCursorAdvancementAndBitemporalReplan

open TransitiveBitemporalCascadeAndCounterfactualFork
open ConsumerLocalImportedAttestationAndTurnPacket
open CompetingHypothesesBranchMatrixAndLineage
open JournalProjectedHypothesisClosureAndDiscriminator
open TwoZoneHypothesisTurnPacketAndL3Escalation
open DiscriminatorObservationIngestionResealAndConvergence
open CounterfactualDiscriminatorForkAndConcurrentObservationConflict
open BoundedDecisionTreeAndConflictAdjudication

/-! ## Part 1: Cursor Status, Re-Plan Reasons, & Pure Tree Walking -/

/-- Outcome state of advancing a cached bounded read-discriminator decision tree. -/
inductive TreeCursorStatus where
  | onTrack
  | converged
  | replanRequired
  deriving DecidableEq, Repr

/-- Exhaustive fail-closed reasons that invalidate a cached decision tree cursor
    and force bounded re-planning against the live WAL snapshot. -/
inductive ReplanReason where
  | unresolvedConflict
  | bitemporalLineageDrift
  | stalePlanDigest
  | unexpectedOutcome
  deriving DecidableEq, Repr

/-- Exact child edge lookup for an observed outcome on a decision-tree branch. -/
def lookupChildOutcome {BId Obs : Type} [DecidableEq Obs]
    (children : List (Obs × ReadDecisionTree BId Obs)) (obsVal : Obs) :
    Option (ReadDecisionTree BId Obs) :=
  match children with
  | [] => none
  | (o, child) :: rest =>
      if o == obsVal then some child
      else lookupChildOutcome rest obsVal

theorem lookupChildOutcome_mem {BId Obs : Type} [DecidableEq Obs]
    (children : List (Obs × ReadDecisionTree BId Obs))
    (obsVal : Obs) (child : ReadDecisionTree BId Obs)
    (hFind : lookupChildOutcome children obsVal = some child) :
    (obsVal, child) ∈ children := by
  induction children with
  | nil => simp [lookupChildOutcome] at hFind
  | cons hd tl ih =>
      rcases hd with ⟨o, c⟩
      simp only [lookupChildOutcome] at hFind
      by_cases hEq : o == obsVal
      · simp only [hEq, ↓reduceIte, Option.some.injEq] at hFind
        have hO : o = obsVal := beq_iff_eq.mp hEq
        subst hO
        subst hFind
        exact List.Mem.head _
      · simp only [hEq, Bool.false_eq_true, ↓reduceIte] at hFind
        exact List.Mem.tail _ (ih hFind)

theorem childrenMaxDepth_ge_of_mem {BId Obs : Type}
    (children : List (Obs × ReadDecisionTree BId Obs))
    (o : Obs) (child : ReadDecisionTree BId Obs)
    (hMem : (o, child) ∈ children) :
    treeDepth child ≤ childrenMaxDepth children := by
  induction children with
  | nil => cases hMem
  | cons hd tl ih =>
      rcases hd with ⟨o', c'⟩
      simp only [childrenMaxDepth]
      cases hMem with
      | head => exact Nat.le_max_left _ _
      | tail _ hTl => exact Nat.le_trans (ih hTl) (Nat.le_max_right _ _)

theorem lookupChildOutcome_depth_lt {BId Obs : Type} [DecidableEq Obs]
    (bId : BId) (kind : BranchKind) (cost : Nat)
    (children : List (Obs × ReadDecisionTree BId Obs))
    (obsVal : Obs) (child : ReadDecisionTree BId Obs)
    (hFind : lookupChildOutcome children obsVal = some child) :
    treeDepth child < treeDepth (.branch bId kind cost children) := by
  have hMem := lookupChildOutcome_mem children obsVal child hFind
  have hLe := childrenMaxDepth_ge_of_mem children obsVal child hMem
  simp only [treeDepth]
  omega

theorem childrenAllRead_of_mem {BId Obs : Type}
    (children : List (Obs × ReadDecisionTree BId Obs))
    (o : Obs) (child : ReadDecisionTree BId Obs)
    (hAll : childrenAllReadDiscriminatorsB children = true)
    (hMem : (o, child) ∈ children) :
    treeAllReadDiscriminatorsB child = true := by
  induction children with
  | nil => cases hMem
  | cons hd tl ih =>
      rcases hd with ⟨o', c'⟩
      simp only [childrenAllReadDiscriminatorsB, Bool.and_eq_true] at hAll
      cases hMem with
      | head => exact hAll.1
      | tail _ hTl => exact ih hAll.2 hTl

theorem lookupChildOutcome_preserves_allRead {BId Obs : Type} [DecidableEq Obs]
    (bId : BId) (kind : BranchKind) (cost : Nat)
    (children : List (Obs × ReadDecisionTree BId Obs))
    (obsVal : Obs) (child : ReadDecisionTree BId Obs)
    (hAll : treeAllReadDiscriminatorsB (.branch bId kind cost children) = true)
    (hFind : lookupChildOutcome children obsVal = some child) :
    treeAllReadDiscriminatorsB child = true := by
  simp only [treeAllReadDiscriminatorsB, Bool.and_eq_true] at hAll
  exact childrenAllRead_of_mem children obsVal child hAll.2
    (lookupChildOutcome_mem children obsVal child hFind)

/-- Walk an ordered sequence of admitted `(branchId, observedValue)` edges down
    a cached `ReadDecisionTree`. Returns `none` fail-closed on any branch
    mismatch, unexpected outcome, or extra observation past a leaf. -/
def walkDecisionTreeCursor {BId Obs : Type} [DecidableEq BId] [DecidableEq Obs] :
    ReadDecisionTree BId Obs → List (BId × Obs) → Option (ReadDecisionTree BId Obs × Nat)
  | tree, [] => some (tree, 0)
  | .leaf _ _, _ :: _ => none
  | .branch bId _ _ children, (obsBId, obsVal) :: rest =>
      if obsBId == bId then
        match lookupChildOutcome children obsVal with
        | some child =>
            match walkDecisionTreeCursor child rest with
            | some (sub, k) => some (sub, k + 1)
            | none => none
        | none => none
      else
        none

theorem walkDecisionTreeCursor_depth_le {BId Obs : Type} [DecidableEq BId] [DecidableEq Obs]
    (steps : List (BId × Obs)) (tree sub : ReadDecisionTree BId Obs) (k : Nat)
    (hWalk : walkDecisionTreeCursor tree steps = some (sub, k)) :
    treeDepth sub + k ≤ treeDepth tree ∧ k = steps.length := by
  induction steps generalizing tree sub k with
  | nil =>
      simp only [walkDecisionTreeCursor, Option.some.injEq, Prod.mk.injEq] at hWalk
      rcases hWalk with ⟨rfl, rfl⟩
      exact ⟨Nat.le_refl _, rfl⟩
  | cons hd tl ih =>
      rcases hd with ⟨obsBId, obsVal⟩
      cases tree with
      | leaf rem cost =>
          simp [walkDecisionTreeCursor] at hWalk
      | branch bId kind cost children =>
          simp only [walkDecisionTreeCursor] at hWalk
          by_cases hEq : obsBId == bId
          · simp only [hEq, ↓reduceIte] at hWalk
            cases hLook : lookupChildOutcome children obsVal with
            | none =>
                simp [hLook] at hWalk
            | some child =>
                simp only [hLook] at hWalk
                cases hRec : walkDecisionTreeCursor child tl with
                | none =>
                    simp [hRec] at hWalk
                | some pair =>
                    rcases pair with ⟨sub', k'⟩
                    simp only [hRec, Option.some.injEq, Prod.mk.injEq] at hWalk
                    rcases hWalk with ⟨rfl, rfl⟩
                    rcases ih child sub' k' hRec with ⟨hSubLe, hKLen⟩
                    have hChildLt := lookupChildOutcome_depth_lt bId kind cost children obsVal child hLook
                    constructor
                    · omega
                    · simp [hKLen]
          · simp [hEq] at hWalk

theorem walkDecisionTreeCursor_preserves_allRead {BId Obs : Type} [DecidableEq BId] [DecidableEq Obs]
    (steps : List (BId × Obs)) (tree sub : ReadDecisionTree BId Obs) (k : Nat)
    (hAll : treeAllReadDiscriminatorsB tree = true)
    (hWalk : walkDecisionTreeCursor tree steps = some (sub, k)) :
    treeAllReadDiscriminatorsB sub = true := by
  induction steps generalizing tree sub k with
  | nil =>
      simp only [walkDecisionTreeCursor, Option.some.injEq, Prod.mk.injEq] at hWalk
      rcases hWalk with ⟨rfl, _⟩
      exact hAll
  | cons hd tl ih =>
      rcases hd with ⟨obsBId, obsVal⟩
      cases tree with
      | leaf rem cost =>
          simp [walkDecisionTreeCursor] at hWalk
      | branch bId kind cost children =>
          simp only [walkDecisionTreeCursor] at hWalk
          by_cases hEq : obsBId == bId
          · simp only [hEq, ↓reduceIte] at hWalk
            cases hLook : lookupChildOutcome children obsVal with
            | none => simp [hLook] at hWalk
            | some child =>
                simp only [hLook] at hWalk
                cases hRec : walkDecisionTreeCursor child tl with
                | none => simp [hRec] at hWalk
                | some pair =>
                    rcases pair with ⟨sub', k'⟩
                    simp only [hRec, Option.some.injEq, Prod.mk.injEq] at hWalk
                    rcases hWalk with ⟨rfl, _⟩
                    have hChildAll := lookupChildOutcome_preserves_allRead
                      bId kind cost children obsVal child hAll hLook
                    exact ih child sub' k' hChildAll hRec
          · simp [hEq] at hWalk

theorem walkDecisionTreeCursor_unexpected_outcome_none {BId Obs : Type}
    [DecidableEq BId] [DecidableEq Obs]
    (bId : BId) (kind : BranchKind) (cost : Nat)
    (children : List (Obs × ReadDecisionTree BId Obs))
    (obsVal : Obs) (rest : List (BId × Obs))
    (hMissing : lookupChildOutcome children obsVal = none) :
    walkDecisionTreeCursor (.branch bId kind cost children) ((bId, obsVal) :: rest) = none := by
  simp [walkDecisionTreeCursor, hMissing]

theorem walkDecisionTreeCursor_branch_mismatch_none {BId Obs : Type}
    [DecidableEq BId] [DecidableEq Obs]
    (bId obsBId : BId) (kind : BranchKind) (cost : Nat)
    (children : List (Obs × ReadDecisionTree BId Obs))
    (obsVal : Obs) (rest : List (BId × Obs))
    (hNe : obsBId ≠ bId) :
    walkDecisionTreeCursor (.branch bId kind cost children) ((obsBId, obsVal) :: rest) = none := by
  have hBeq : (obsBId == bId) = false := beq_false_of_ne hNe
  simp [walkDecisionTreeCursor, hBeq]

/-! ## Part 2: Fail-Closed Re-Plan Reason Detection & Bitemporal Lineage Drift -/

/-- Pure Boolean signature of which evidence nodes have invalidated lineage
    under a given bitemporal journal projection. Independent of hypothesis
    heuristics (`missingClaimCount`, `modelFitScore`). -/
def lineageInvalidationSignature {EId : Type} [DecidableEq EId]
    (fuel : Nat) (projected : List (EvidenceNode EId))
    (nodes : List (EvidenceNode EId)) : List Bool :=
  nodes.map (fun n => isLineageInvalidB fuel projected n.id)

/-- True iff the set of lineage-invalidated evidence nodes drifted between the
    prior plan's bitemporal projection and the live WAL projection. -/
def bitemporalLineageDriftedB {EId SId MId : Type}
    [DecidableEq EId] [DecidableEq SId]
    (sealOf : EId → EvidenceSeal EId SId)
    (query : BitemporalCoord)
    (mutsPrior mutsLive : List (JournalMutation SId MId))
    (nodes : List (EvidenceNode EId))
    (fuel : Nat) : Bool :=
  let projectedPrior := projectEvidenceNodes sealOf query mutsPrior nodes
  let projectedLive := projectEvidenceNodes sealOf query mutsLive nodes
  lineageInvalidationSignature fuel projectedPrior nodes !=
    lineageInvalidationSignature fuel projectedLive nodes

/-- Deterministic, fail-closed list of all active re-plan reasons. -/
def detectCursorReplanReasons {BId Obs : Type}
    (hasUnresolvedConflict : Bool)
    (lineageDrift : Bool)
    (stalePlanDigest : Bool)
    (walkResult : Option (ReadDecisionTree BId Obs × Nat)) : List ReplanReason :=
  (if hasUnresolvedConflict then [ReplanReason.unresolvedConflict] else []) ++
  (if lineageDrift then [ReplanReason.bitemporalLineageDrift] else []) ++
  (if stalePlanDigest then [ReplanReason.stalePlanDigest] else []) ++
  (if walkResult.isNone then [ReplanReason.unexpectedOutcome] else [])

theorem unresolved_conflict_in_replan_reasons {BId Obs : Type}
    (lineageDrift stalePlanDigest : Bool)
    (walkResult : Option (ReadDecisionTree BId Obs × Nat)) :
    ReplanReason.unresolvedConflict ∈
      detectCursorReplanReasons true lineageDrift stalePlanDigest walkResult := by
  simp [detectCursorReplanReasons]

theorem bitemporal_lineage_drift_in_replan_reasons {BId Obs : Type}
    (hasUnresolvedConflict stalePlanDigest : Bool)
    (walkResult : Option (ReadDecisionTree BId Obs × Nat)) :
    ReplanReason.bitemporalLineageDrift ∈
      detectCursorReplanReasons hasUnresolvedConflict true stalePlanDigest walkResult := by
  simp [detectCursorReplanReasons]

theorem stale_plan_digest_in_replan_reasons {BId Obs : Type}
    (hasUnresolvedConflict lineageDrift : Bool)
    (walkResult : Option (ReadDecisionTree BId Obs × Nat)) :
    ReplanReason.stalePlanDigest ∈
      detectCursorReplanReasons hasUnresolvedConflict lineageDrift true walkResult := by
  simp [detectCursorReplanReasons]

theorem unexpected_outcome_in_replan_reasons {BId Obs : Type}
    (hasUnresolvedConflict lineageDrift stalePlanDigest : Bool) :
    ReplanReason.unexpectedOutcome ∈
      detectCursorReplanReasons hasUnresolvedConflict lineageDrift stalePlanDigest
        (none : Option (ReadDecisionTree BId Obs × Nat)) := by
  simp [detectCursorReplanReasons]

theorem detectCursorReplanReasons_empty_iff {BId Obs : Type}
    (hasUnresolvedConflict lineageDrift stalePlanDigest : Bool)
    (walkResult : Option (ReadDecisionTree BId Obs × Nat)) :
    detectCursorReplanReasons hasUnresolvedConflict lineageDrift stalePlanDigest walkResult = [] ↔
    (hasUnresolvedConflict = false ∧ lineageDrift = false ∧
     stalePlanDigest = false ∧ walkResult.isNone = false) := by
  cases hasUnresolvedConflict <;> cases lineageDrift <;>
    cases stalePlanDigest <;> cases walkResult <;>
    simp [detectCursorReplanReasons]

/-! ## Part 3: Read-Only Adaptive Decision Tree Cursor & Bitemporal Re-Planner -/

/-- Complete read-only projection returned by advancing a cached bounded
    read-discriminator decision tree against live WAL state and admitted steps. -/
structure AdaptiveDecisionTreeCursorProjection (BId HId EId QId Obs : Type) where
  scope : ReplayScope
  baseWalSnapshot : WorkspaceTemporalSnapshot
  walMutated : Bool
  status : TreeCursorStatus
  replanReasons : List ReplanReason
  fastPathHit : Bool
  replanExecuted : Bool
  walkedStepCount : Nat
  priorTree : ReadDecisionTree BId Obs
  activeTree : ReadDecisionTree BId Obs
  recommendedNextBranchId : Option BId
  previewPacket : TwoZoneHypothesisTurnPacket HId EId QId BId
  authority : NonAuthorityReceipt
  actionAuthorized : Bool
  destructiveAutoAuthorized : Bool

/-- Extract the next recommended read-discriminator branch from an active subtree. -/
def treeRootBranchId {BId Obs : Type} : ReadDecisionTree BId Obs → Option BId
  | .leaf _ _ => none
  | .branch bId _ _ _ => some bId

/-- Pure read-only cursor advancement & fail-closed bitemporal re-planning:
    1. Anchors `priorTree` against `mutsPrior` (same bounded horizon `≤ 3`).
    2. Detects bitemporal lineage drift between `mutsPrior` and `mutsLive`,
       unresolved observation conflicts, stale plan digest, and any failed edge
       walk (`unexpectedOutcome`).
    3. On the clean fast path, walks `priorTree` in `O(depth)` steps without
       recomputing a full tree (`fastPathHit = true`, `replanExecuted = false`),
       returning `.converged` at a leaf or `.onTrack` at an interior read branch.
    4. On ANY fail-closed trigger, sets `status = .replanRequired`,
       `fastPathHit = false`, `replanExecuted = true`, and builds a fresh bounded
       read-discriminator tree against the live WAL projection `mutsLive`.
    5. Always runs read-only (`walMutated = false`, `scope = .hypothetical forkName`),
       preserves Zone-1 KV-Prefix verbatim and all competing hypotheses 1-to-1,
       and carries unconditional zero execution authority (even when `.converged`). -/
def buildAdaptiveDecisionTreeCursor {BId HId EId QId Obs SId MId : Type}
    [DecidableEq BId] [DecidableEq EId] [DecidableEq HId] [DecidableEq Obs] [DecidableEq SId]
    (basePacket : TwoZoneTurnPacket)
    (renderZone2 : List (Zone2HypothesisCard HId EId QId) →
      List (ReadDiscriminatorCandidate BId) → String)
    (baseWalSnapshot : WorkspaceTemporalSnapshot)
    (forkName : String)
    (sealOf : EId → EvidenceSeal EId SId)
    (query : BitemporalCoord)
    (mutsPrior mutsLive : List (JournalMutation SId MId))
    (nodes : List (EvidenceNode EId))
    (fuel : Nat)
    (claimsExhaustive : Bool)
    (costOf pairCountOf : BId → Nat)
    (drillDownIds : List HId)
    (requestedDepth : Nat)
    (branches : List (BoundedBranchProposal BId HId EId Obs))
    (hypotheses : List (CompetingHypothesis HId EId QId))
    (admittedSteps : List (BId × Obs))
    (hasUnresolvedConflict : Bool)
    (stalePlanDigest : Bool) :
    AdaptiveDecisionTreeCursorProjection BId HId EId QId Obs :=
  let projectedPrior := projectEvidenceNodes sealOf query mutsPrior nodes
  let projectedLive := projectEvidenceNodes sealOf query mutsLive nodes
  let priorSurviving := hypotheses.filter (fun h =>
    hypothesisStatusOf (isLineageInvalidB fuel projectedPrior)
      (fun e => isStrongLiveB fuel projectedPrior e) h == .surviving)
  let liveSurviving := hypotheses.filter (fun h =>
    hypothesisStatusOf (isLineageInvalidB fuel projectedLive)
      (fun e => isStrongLiveB fuel projectedLive e) h == .surviving)
  let priorTree := planBoundedReadDiscriminatorTree requestedDepth costOf branches priorSurviving
  let lineageDrift := bitemporalLineageDriftedB sealOf query mutsPrior mutsLive nodes fuel
  let walkRes := walkDecisionTreeCursor priorTree admittedSteps
  let reasons := detectCursorReplanReasons hasUnresolvedConflict lineageDrift stalePlanDigest walkRes
  let previewPacket := buildTwoZoneHypothesisTurnPacket basePacket renderZone2 sealOf query
    mutsLive nodes fuel claimsExhaustive costOf pairCountOf drillDownIds branches hypotheses
  match reasons, walkRes with
  | [], some (sub, walkedSteps) =>
      let status :=
        match sub with
        | .leaf _ _ => TreeCursorStatus.converged
        | .branch _ _ _ _ => TreeCursorStatus.onTrack
      { scope := ReplayScope.hypothetical forkName
        baseWalSnapshot := baseWalSnapshot
        walMutated := false
        status := status
        replanReasons := []
        fastPathHit := true
        replanExecuted := false
        walkedStepCount := walkedSteps
        priorTree := priorTree
        activeTree := sub
        recommendedNextBranchId := treeRootBranchId sub
        previewPacket := previewPacket
        authority := zeroAuthorityReceipt
        actionAuthorized := false
        destructiveAutoAuthorized := false }
  | _, _ =>
      let replannedTree := planBoundedReadDiscriminatorTree requestedDepth costOf branches liveSurviving
      { scope := ReplayScope.hypothetical forkName
        baseWalSnapshot := baseWalSnapshot
        walMutated := false
        status := TreeCursorStatus.replanRequired
        replanReasons := reasons
        fastPathHit := false
        replanExecuted := true
        walkedStepCount := 0
        priorTree := priorTree
        activeTree := replannedTree
        recommendedNextBranchId := treeRootBranchId replannedTree
        previewPacket := previewPacket
        authority := zeroAuthorityReceipt
        actionAuthorized := false
        destructiveAutoAuthorized := false }

/-! ## Part 4: Core Soundness Theorems -/

theorem cursor_active_tree_excludes_all_destructive_branches
    {BId HId EId QId Obs SId MId : Type}
    [DecidableEq BId] [DecidableEq EId] [DecidableEq HId] [DecidableEq Obs] [DecidableEq SId]
    (basePacket : TwoZoneTurnPacket)
    (renderZone2 : List (Zone2HypothesisCard HId EId QId) →
      List (ReadDiscriminatorCandidate BId) → String)
    (baseWalSnapshot : WorkspaceTemporalSnapshot)
    (forkName : String)
    (sealOf : EId → EvidenceSeal EId SId)
    (query : BitemporalCoord)
    (mutsPrior mutsLive : List (JournalMutation SId MId))
    (nodes : List (EvidenceNode EId))
    (fuel : Nat)
    (claimsExhaustive : Bool)
    (costOf pairCountOf : BId → Nat)
    (drillDownIds : List HId)
    (requestedDepth : Nat)
    (branches : List (BoundedBranchProposal BId HId EId Obs))
    (hypotheses : List (CompetingHypothesis HId EId QId))
    (admittedSteps : List (BId × Obs))
    (hasUnresolvedConflict stalePlanDigest : Bool) :
    let cur := buildAdaptiveDecisionTreeCursor basePacket renderZone2 baseWalSnapshot forkName
      sealOf query mutsPrior mutsLive nodes fuel claimsExhaustive costOf pairCountOf drillDownIds
      requestedDepth branches hypotheses admittedSteps hasUnresolvedConflict stalePlanDigest
    treeAllReadDiscriminatorsB cur.activeTree = true := by
  intro cur
  dsimp only [cur, buildAdaptiveDecisionTreeCursor]
  have hPriorAll : treeAllReadDiscriminatorsB
      (planBoundedReadDiscriminatorTree requestedDepth costOf branches
        (hypotheses.filter (fun h =>
          hypothesisStatusOf (isLineageInvalidB fuel (projectEvidenceNodes sealOf query mutsPrior nodes))
            (fun e => isStrongLiveB fuel (projectEvidenceNodes sealOf query mutsPrior nodes) e) h == .surviving))) = true :=
    planBoundedReadDiscriminatorTree_excludes_all_destructive_branches _ _ _ _
  split
  · rename_i sub walkedSteps _ hWalk
    exact walkDecisionTreeCursor_preserves_allRead admittedSteps _ sub walkedSteps hPriorAll hWalk
  · exact planBoundedReadDiscriminatorTree_excludes_all_destructive_branches _ _ _ _

theorem cursor_active_tree_depth_le_budget
    {BId HId EId QId Obs SId MId : Type}
    [DecidableEq BId] [DecidableEq EId] [DecidableEq HId] [DecidableEq Obs] [DecidableEq SId]
    (basePacket : TwoZoneTurnPacket)
    (renderZone2 : List (Zone2HypothesisCard HId EId QId) →
      List (ReadDiscriminatorCandidate BId) → String)
    (baseWalSnapshot : WorkspaceTemporalSnapshot)
    (forkName : String)
    (sealOf : EId → EvidenceSeal EId SId)
    (query : BitemporalCoord)
    (mutsPrior mutsLive : List (JournalMutation SId MId))
    (nodes : List (EvidenceNode EId))
    (fuel : Nat)
    (claimsExhaustive : Bool)
    (costOf pairCountOf : BId → Nat)
    (drillDownIds : List HId)
    (requestedDepth : Nat)
    (branches : List (BoundedBranchProposal BId HId EId Obs))
    (hypotheses : List (CompetingHypothesis HId EId QId))
    (admittedSteps : List (BId × Obs))
    (hasUnresolvedConflict stalePlanDigest : Bool) :
    let cur := buildAdaptiveDecisionTreeCursor basePacket renderZone2 baseWalSnapshot forkName
      sealOf query mutsPrior mutsLive nodes fuel claimsExhaustive costOf pairCountOf drillDownIds
      requestedDepth branches hypotheses admittedSteps hasUnresolvedConflict stalePlanDigest
    treeDepth cur.activeTree ≤ requestedDepth ∧
    treeDepth cur.activeTree ≤ maxDecisionTreeDepth := by
  intro cur
  dsimp only [cur, buildAdaptiveDecisionTreeCursor]
  rcases planBoundedReadDiscriminatorTree_depth_le_budget requestedDepth costOf branches
      (hypotheses.filter (fun h =>
        hypothesisStatusOf (isLineageInvalidB fuel (projectEvidenceNodes sealOf query mutsPrior nodes))
          (fun e => isStrongLiveB fuel (projectEvidenceNodes sealOf query mutsPrior nodes) e) h == .surviving)) with
    ⟨hPriorReq, hPriorCap⟩
  split
  · rename_i sub walkedSteps _ hWalk
    rcases walkDecisionTreeCursor_depth_le admittedSteps _ sub walkedSteps hWalk with ⟨hSubLe, _⟩
    dsimp only
    exact ⟨by omega, by omega⟩
  · exact planBoundedReadDiscriminatorTree_depth_le_budget requestedDepth costOf branches _

theorem cursor_fast_path_depth_strictly_decreases
    {BId HId EId QId Obs SId MId : Type}
    [DecidableEq BId] [DecidableEq EId] [DecidableEq HId] [DecidableEq Obs] [DecidableEq SId]
    (basePacket : TwoZoneTurnPacket)
    (renderZone2 : List (Zone2HypothesisCard HId EId QId) →
      List (ReadDiscriminatorCandidate BId) → String)
    (baseWalSnapshot : WorkspaceTemporalSnapshot)
    (forkName : String)
    (sealOf : EId → EvidenceSeal EId SId)
    (query : BitemporalCoord)
    (mutsPrior mutsLive : List (JournalMutation SId MId))
    (nodes : List (EvidenceNode EId))
    (fuel : Nat)
    (claimsExhaustive : Bool)
    (costOf pairCountOf : BId → Nat)
    (drillDownIds : List HId)
    (requestedDepth : Nat)
    (branches : List (BoundedBranchProposal BId HId EId Obs))
    (hypotheses : List (CompetingHypothesis HId EId QId))
    (admittedSteps : List (BId × Obs))
    (hasUnresolvedConflict stalePlanDigest : Bool) :
    let cur := buildAdaptiveDecisionTreeCursor basePacket renderZone2 baseWalSnapshot forkName
      sealOf query mutsPrior mutsLive nodes fuel claimsExhaustive costOf pairCountOf drillDownIds
      requestedDepth branches hypotheses admittedSteps hasUnresolvedConflict stalePlanDigest
    cur.fastPathHit = true →
    0 < cur.walkedStepCount →
    treeDepth cur.activeTree < treeDepth cur.priorTree := by
  intro cur
  dsimp only [cur, buildAdaptiveDecisionTreeCursor]
  split
  · rename_i sub walkedSteps _ hWalk
    intro _ hPos
    dsimp only at hPos ⊢
    rcases walkDecisionTreeCursor_depth_le admittedSteps _ sub walkedSteps hWalk with ⟨hSubLe, _⟩
    omega
  · intro hFast _
    simp at hFast

theorem cursor_unresolved_conflict_triggers_fail_closed_replan
    {BId HId EId QId Obs SId MId : Type}
    [DecidableEq BId] [DecidableEq EId] [DecidableEq HId] [DecidableEq Obs] [DecidableEq SId]
    (basePacket : TwoZoneTurnPacket)
    (renderZone2 : List (Zone2HypothesisCard HId EId QId) →
      List (ReadDiscriminatorCandidate BId) → String)
    (baseWalSnapshot : WorkspaceTemporalSnapshot)
    (forkName : String)
    (sealOf : EId → EvidenceSeal EId SId)
    (query : BitemporalCoord)
    (mutsPrior mutsLive : List (JournalMutation SId MId))
    (nodes : List (EvidenceNode EId))
    (fuel : Nat)
    (claimsExhaustive : Bool)
    (costOf pairCountOf : BId → Nat)
    (drillDownIds : List HId)
    (requestedDepth : Nat)
    (branches : List (BoundedBranchProposal BId HId EId Obs))
    (hypotheses : List (CompetingHypothesis HId EId QId))
    (admittedSteps : List (BId × Obs))
    (stalePlanDigest : Bool) :
    let cur := buildAdaptiveDecisionTreeCursor basePacket renderZone2 baseWalSnapshot forkName
      sealOf query mutsPrior mutsLive nodes fuel claimsExhaustive costOf pairCountOf drillDownIds
      requestedDepth branches hypotheses admittedSteps true stalePlanDigest
    cur.status = TreeCursorStatus.replanRequired ∧
    cur.fastPathHit = false ∧
    cur.replanExecuted = true ∧
    ReplanReason.unresolvedConflict ∈ cur.replanReasons := by
  intro cur
  dsimp only [cur, buildAdaptiveDecisionTreeCursor]
  have hMem : ReplanReason.unresolvedConflict ∈
      detectCursorReplanReasons true
        (bitemporalLineageDriftedB sealOf query mutsPrior mutsLive nodes fuel)
        stalePlanDigest
        (walkDecisionTreeCursor
          (planBoundedReadDiscriminatorTree requestedDepth costOf branches
            (hypotheses.filter (fun h =>
              hypothesisStatusOf (isLineageInvalidB fuel (projectEvidenceNodes sealOf query mutsPrior nodes))
                (fun e => isStrongLiveB fuel (projectEvidenceNodes sealOf query mutsPrior nodes) e) h == .surviving)))
          admittedSteps) :=
    unresolved_conflict_in_replan_reasons _ _ _
  split
  · rename_i _ _ hEmpty _
    rw [hEmpty] at hMem
    cases hMem
  · exact ⟨rfl, rfl, rfl, hMem⟩

theorem cursor_bitemporal_lineage_drift_triggers_fail_closed_replan
    {BId HId EId QId Obs SId MId : Type}
    [DecidableEq BId] [DecidableEq EId] [DecidableEq HId] [DecidableEq Obs] [DecidableEq SId]
    (basePacket : TwoZoneTurnPacket)
    (renderZone2 : List (Zone2HypothesisCard HId EId QId) →
      List (ReadDiscriminatorCandidate BId) → String)
    (baseWalSnapshot : WorkspaceTemporalSnapshot)
    (forkName : String)
    (sealOf : EId → EvidenceSeal EId SId)
    (query : BitemporalCoord)
    (mutsPrior mutsLive : List (JournalMutation SId MId))
    (nodes : List (EvidenceNode EId))
    (fuel : Nat)
    (claimsExhaustive : Bool)
    (costOf pairCountOf : BId → Nat)
    (drillDownIds : List HId)
    (requestedDepth : Nat)
    (branches : List (BoundedBranchProposal BId HId EId Obs))
    (hypotheses : List (CompetingHypothesis HId EId QId))
    (admittedSteps : List (BId × Obs))
    (hasUnresolvedConflict stalePlanDigest : Bool)
    (hDrift : bitemporalLineageDriftedB sealOf query mutsPrior mutsLive nodes fuel = true) :
    let cur := buildAdaptiveDecisionTreeCursor basePacket renderZone2 baseWalSnapshot forkName
      sealOf query mutsPrior mutsLive nodes fuel claimsExhaustive costOf pairCountOf drillDownIds
      requestedDepth branches hypotheses admittedSteps hasUnresolvedConflict stalePlanDigest
    cur.status = TreeCursorStatus.replanRequired ∧
    cur.fastPathHit = false ∧
    cur.replanExecuted = true ∧
    ReplanReason.bitemporalLineageDrift ∈ cur.replanReasons := by
  intro cur
  dsimp only [cur, buildAdaptiveDecisionTreeCursor]
  have hMem : ReplanReason.bitemporalLineageDrift ∈
      detectCursorReplanReasons hasUnresolvedConflict
        (bitemporalLineageDriftedB sealOf query mutsPrior mutsLive nodes fuel)
        stalePlanDigest
        (walkDecisionTreeCursor
          (planBoundedReadDiscriminatorTree requestedDepth costOf branches
            (hypotheses.filter (fun h =>
              hypothesisStatusOf (isLineageInvalidB fuel (projectEvidenceNodes sealOf query mutsPrior nodes))
                (fun e => isStrongLiveB fuel (projectEvidenceNodes sealOf query mutsPrior nodes) e) h == .surviving)))
          admittedSteps) := by
    rw [hDrift]
    exact bitemporal_lineage_drift_in_replan_reasons _ _ _
  split
  · rename_i _ _ hEmpty _
    rw [hEmpty] at hMem
    cases hMem
  · exact ⟨rfl, rfl, rfl, hMem⟩

theorem cursor_stale_plan_digest_triggers_fail_closed_replan
    {BId HId EId QId Obs SId MId : Type}
    [DecidableEq BId] [DecidableEq EId] [DecidableEq HId] [DecidableEq Obs] [DecidableEq SId]
    (basePacket : TwoZoneTurnPacket)
    (renderZone2 : List (Zone2HypothesisCard HId EId QId) →
      List (ReadDiscriminatorCandidate BId) → String)
    (baseWalSnapshot : WorkspaceTemporalSnapshot)
    (forkName : String)
    (sealOf : EId → EvidenceSeal EId SId)
    (query : BitemporalCoord)
    (mutsPrior mutsLive : List (JournalMutation SId MId))
    (nodes : List (EvidenceNode EId))
    (fuel : Nat)
    (claimsExhaustive : Bool)
    (costOf pairCountOf : BId → Nat)
    (drillDownIds : List HId)
    (requestedDepth : Nat)
    (branches : List (BoundedBranchProposal BId HId EId Obs))
    (hypotheses : List (CompetingHypothesis HId EId QId))
    (admittedSteps : List (BId × Obs))
    (hasUnresolvedConflict : Bool) :
    let cur := buildAdaptiveDecisionTreeCursor basePacket renderZone2 baseWalSnapshot forkName
      sealOf query mutsPrior mutsLive nodes fuel claimsExhaustive costOf pairCountOf drillDownIds
      requestedDepth branches hypotheses admittedSteps hasUnresolvedConflict true
    cur.status = TreeCursorStatus.replanRequired ∧
    cur.fastPathHit = false ∧
    cur.replanExecuted = true ∧
    ReplanReason.stalePlanDigest ∈ cur.replanReasons := by
  intro cur
  dsimp only [cur, buildAdaptiveDecisionTreeCursor]
  have hMem : ReplanReason.stalePlanDigest ∈
      detectCursorReplanReasons hasUnresolvedConflict
        (bitemporalLineageDriftedB sealOf query mutsPrior mutsLive nodes fuel)
        true
        (walkDecisionTreeCursor
          (planBoundedReadDiscriminatorTree requestedDepth costOf branches
            (hypotheses.filter (fun h =>
              hypothesisStatusOf (isLineageInvalidB fuel (projectEvidenceNodes sealOf query mutsPrior nodes))
                (fun e => isStrongLiveB fuel (projectEvidenceNodes sealOf query mutsPrior nodes) e) h == .surviving)))
          admittedSteps) :=
    stale_plan_digest_in_replan_reasons _ _ _
  split
  · rename_i _ _ hEmpty _
    rw [hEmpty] at hMem
    cases hMem
  · exact ⟨rfl, rfl, rfl, hMem⟩

theorem cursor_unexpected_outcome_triggers_fail_closed_replan
    {BId HId EId QId Obs SId MId : Type}
    [DecidableEq BId] [DecidableEq EId] [DecidableEq HId] [DecidableEq Obs] [DecidableEq SId]
    (basePacket : TwoZoneTurnPacket)
    (renderZone2 : List (Zone2HypothesisCard HId EId QId) →
      List (ReadDiscriminatorCandidate BId) → String)
    (baseWalSnapshot : WorkspaceTemporalSnapshot)
    (forkName : String)
    (sealOf : EId → EvidenceSeal EId SId)
    (query : BitemporalCoord)
    (mutsPrior mutsLive : List (JournalMutation SId MId))
    (nodes : List (EvidenceNode EId))
    (fuel : Nat)
    (claimsExhaustive : Bool)
    (costOf pairCountOf : BId → Nat)
    (drillDownIds : List HId)
    (requestedDepth : Nat)
    (branches : List (BoundedBranchProposal BId HId EId Obs))
    (hypotheses : List (CompetingHypothesis HId EId QId))
    (admittedSteps : List (BId × Obs))
    (hasUnresolvedConflict stalePlanDigest : Bool)
    (hNone :
      walkDecisionTreeCursor
        (planBoundedReadDiscriminatorTree requestedDepth costOf branches
          (hypotheses.filter (fun h =>
            hypothesisStatusOf (isLineageInvalidB fuel (projectEvidenceNodes sealOf query mutsPrior nodes))
              (fun e => isStrongLiveB fuel (projectEvidenceNodes sealOf query mutsPrior nodes) e) h == .surviving)))
        admittedSteps = none) :
    let cur := buildAdaptiveDecisionTreeCursor basePacket renderZone2 baseWalSnapshot forkName
      sealOf query mutsPrior mutsLive nodes fuel claimsExhaustive costOf pairCountOf drillDownIds
      requestedDepth branches hypotheses admittedSteps hasUnresolvedConflict stalePlanDigest
    cur.status = TreeCursorStatus.replanRequired ∧
    cur.fastPathHit = false ∧
    cur.replanExecuted = true ∧
    ReplanReason.unexpectedOutcome ∈ cur.replanReasons := by
  intro cur
  dsimp only [cur, buildAdaptiveDecisionTreeCursor]
  have hMem : ReplanReason.unexpectedOutcome ∈
      detectCursorReplanReasons hasUnresolvedConflict
        (bitemporalLineageDriftedB sealOf query mutsPrior mutsLive nodes fuel)
        stalePlanDigest
        (walkDecisionTreeCursor
          (planBoundedReadDiscriminatorTree requestedDepth costOf branches
            (hypotheses.filter (fun h =>
              hypothesisStatusOf (isLineageInvalidB fuel (projectEvidenceNodes sealOf query mutsPrior nodes))
                (fun e => isStrongLiveB fuel (projectEvidenceNodes sealOf query mutsPrior nodes) e) h == .surviving)))
          admittedSteps) := by
    rw [hNone]
    exact unexpected_outcome_in_replan_reasons _ _ _
  split
  · rename_i _ _ hEmpty _
    rw [hEmpty] at hMem
    cases hMem
  · exact ⟨rfl, rfl, rfl, hMem⟩

theorem cursor_converged_unique_hypothesis_still_non_authoritative
    {BId HId EId QId Obs SId MId : Type}
    [DecidableEq BId] [DecidableEq EId] [DecidableEq HId] [DecidableEq Obs] [DecidableEq SId]
    (basePacket : TwoZoneTurnPacket)
    (renderZone2 : List (Zone2HypothesisCard HId EId QId) →
      List (ReadDiscriminatorCandidate BId) → String)
    (baseWalSnapshot : WorkspaceTemporalSnapshot)
    (forkName : String)
    (sealOf : EId → EvidenceSeal EId SId)
    (query : BitemporalCoord)
    (mutsPrior mutsLive : List (JournalMutation SId MId))
    (nodes : List (EvidenceNode EId))
    (fuel : Nat)
    (claimsExhaustive : Bool)
    (costOf pairCountOf : BId → Nat)
    (drillDownIds : List HId)
    (requestedDepth : Nat)
    (branches : List (BoundedBranchProposal BId HId EId Obs))
    (hypotheses : List (CompetingHypothesis HId EId QId))
    (admittedSteps : List (BId × Obs))
    (hasUnresolvedConflict stalePlanDigest : Bool) :
    let cur := buildAdaptiveDecisionTreeCursor basePacket renderZone2 baseWalSnapshot forkName
      sealOf query mutsPrior mutsLive nodes fuel claimsExhaustive costOf pairCountOf drillDownIds
      requestedDepth branches hypotheses admittedSteps hasUnresolvedConflict stalePlanDigest
    (cur.status = TreeCursorStatus.converged ∧ treeWorstCaseRemaining cur.activeTree ≤ 1 →
      NonAuthoritative cur.authority ∧
      cur.actionAuthorized = false ∧
      cur.destructiveAutoAuthorized = false) ∧
    (NonAuthoritative cur.authority ∧
     cur.actionAuthorized = false ∧
     cur.destructiveAutoAuthorized = false) := by
  intro cur
  have hUncond : NonAuthoritative cur.authority ∧
      cur.actionAuthorized = false ∧
      cur.destructiveAutoAuthorized = false := by
    dsimp only [cur, buildAdaptiveDecisionTreeCursor]
    split <;> exact ⟨zeroAuthorityReceipt_nonAuthoritative, rfl, rfl⟩
  exact ⟨fun _ => hUncond, hUncond⟩

theorem cursor_advancement_never_mutates_wal
    {BId HId EId QId Obs SId MId : Type}
    [DecidableEq BId] [DecidableEq EId] [DecidableEq HId] [DecidableEq Obs] [DecidableEq SId]
    (basePacket : TwoZoneTurnPacket)
    (renderZone2 : List (Zone2HypothesisCard HId EId QId) →
      List (ReadDiscriminatorCandidate BId) → String)
    (baseWalSnapshot : WorkspaceTemporalSnapshot)
    (forkName : String)
    (sealOf : EId → EvidenceSeal EId SId)
    (query : BitemporalCoord)
    (mutsPrior mutsLive : List (JournalMutation SId MId))
    (nodes : List (EvidenceNode EId))
    (fuel : Nat)
    (claimsExhaustive : Bool)
    (costOf pairCountOf : BId → Nat)
    (drillDownIds : List HId)
    (requestedDepth : Nat)
    (branches : List (BoundedBranchProposal BId HId EId Obs))
    (hypotheses : List (CompetingHypothesis HId EId QId))
    (admittedSteps : List (BId × Obs))
    (hasUnresolvedConflict stalePlanDigest : Bool) :
    let cur := buildAdaptiveDecisionTreeCursor basePacket renderZone2 baseWalSnapshot forkName
      sealOf query mutsPrior mutsLive nodes fuel claimsExhaustive costOf pairCountOf drillDownIds
      requestedDepth branches hypotheses admittedSteps hasUnresolvedConflict stalePlanDigest
    cur.walMutated = false ∧
    cur.baseWalSnapshot = baseWalSnapshot ∧
    cur.scope = ReplayScope.hypothetical forkName := by
  intro cur
  dsimp only [cur, buildAdaptiveDecisionTreeCursor]
  split <;> exact ⟨rfl, rfl, rfl⟩

theorem cursor_advancement_zone1_zero_drift
    {BId HId EId QId Obs SId MId : Type}
    [DecidableEq BId] [DecidableEq EId] [DecidableEq HId] [DecidableEq Obs] [DecidableEq SId]
    (basePacket : TwoZoneTurnPacket)
    (renderZone2 : List (Zone2HypothesisCard HId EId QId) →
      List (ReadDiscriminatorCandidate BId) → String)
    (baseWalSnapshot : WorkspaceTemporalSnapshot)
    (forkName : String)
    (sealOf : EId → EvidenceSeal EId SId)
    (query : BitemporalCoord)
    (mutsBefore mutsPrior mutsLive : List (JournalMutation SId MId))
    (nodes : List (EvidenceNode EId))
    (fuel : Nat)
    (claimsExhaustive : Bool)
    (costOf pairCountOf : BId → Nat)
    (drillDownIdsBefore drillDownIdsLive : List HId)
    (requestedDepth : Nat)
    (branches : List (BoundedBranchProposal BId HId EId Obs))
    (hypotheses : List (CompetingHypothesis HId EId QId))
    (admittedSteps : List (BId × Obs))
    (hasUnresolvedConflict stalePlanDigest : Bool) :
    let pktBefore := buildTwoZoneHypothesisTurnPacket basePacket renderZone2 sealOf query
      mutsBefore nodes fuel claimsExhaustive costOf pairCountOf drillDownIdsBefore
      branches hypotheses
    let cur := buildAdaptiveDecisionTreeCursor basePacket renderZone2 baseWalSnapshot forkName
      sealOf query mutsPrior mutsLive nodes fuel claimsExhaustive costOf pairCountOf
      drillDownIdsLive requestedDepth branches hypotheses admittedSteps
      hasUnresolvedConflict stalePlanDigest
    pktBefore.zone1PrefixText = cur.previewPacket.zone1PrefixText := by
  intro pktBefore cur
  dsimp only [pktBefore, cur, buildAdaptiveDecisionTreeCursor]
  split <;> rfl

theorem cursor_advancement_preserves_all_competing_hypotheses
    {BId HId EId QId Obs SId MId : Type}
    [DecidableEq BId] [DecidableEq EId] [DecidableEq HId] [DecidableEq Obs] [DecidableEq SId]
    (basePacket : TwoZoneTurnPacket)
    (renderZone2 : List (Zone2HypothesisCard HId EId QId) →
      List (ReadDiscriminatorCandidate BId) → String)
    (baseWalSnapshot : WorkspaceTemporalSnapshot)
    (forkName : String)
    (sealOf : EId → EvidenceSeal EId SId)
    (query : BitemporalCoord)
    (mutsPrior mutsLive : List (JournalMutation SId MId))
    (nodes : List (EvidenceNode EId))
    (fuel : Nat)
    (claimsExhaustive : Bool)
    (costOf pairCountOf : BId → Nat)
    (drillDownIds : List HId)
    (requestedDepth : Nat)
    (branches : List (BoundedBranchProposal BId HId EId Obs))
    (hypotheses : List (CompetingHypothesis HId EId QId))
    (admittedSteps : List (BId × Obs))
    (hasUnresolvedConflict stalePlanDigest : Bool) :
    let cur := buildAdaptiveDecisionTreeCursor basePacket renderZone2 baseWalSnapshot forkName
      sealOf query mutsPrior mutsLive nodes fuel claimsExhaustive costOf pairCountOf drillDownIds
      requestedDepth branches hypotheses admittedSteps hasUnresolvedConflict stalePlanDigest
    cur.previewPacket.hypothesisCards.length = hypotheses.length ∧
    cur.previewPacket.favoredPathCollapsed = false := by
  intro cur
  have hPres := every_competing_hypothesis_preserved_in_zone2 basePacket renderZone2 sealOf query
    mutsLive nodes fuel claimsExhaustive costOf pairCountOf drillDownIds branches hypotheses
  dsimp only [cur, buildAdaptiveDecisionTreeCursor]
  split
  · exact ⟨hPres.1, rfl⟩
  · exact ⟨hPres.1, rfl⟩

private theorem filterSurviving_perturbHeuristics
    {HId EId QId : Type}
    (linInv : EId → Bool) (strongLive : EId → Bool)
    (newMissing newFit : HId → Nat)
    (hypotheses : List (CompetingHypothesis HId EId QId)) :
    (hypotheses.map (perturbHeuristics newMissing newFit)).filter
      (fun h => hypothesisStatusOf linInv strongLive h == .surviving) =
    (hypotheses.filter (fun h => hypothesisStatusOf linInv strongLive h == .surviving)).map
      (perturbHeuristics newMissing newFit) := by
  induction hypotheses with
  | nil => rfl
  | cons h tl ih =>
      simp only [List.map_cons, List.filter_cons]
      have hStat : hypothesisStatusOf linInv strongLive (perturbHeuristics newMissing newFit h) =
          hypothesisStatusOf linInv strongLive h := by
        simp [hypothesisStatusOf, hypothesisLineageStale, strongContradictionWitnesses, perturbHeuristics]
      rw [hStat]
      cases hypothesisStatusOf linInv strongLive h == .surviving
      · simp [ih]
      · simp [ih]

theorem cursor_advancement_heuristic_invariance
    {BId HId EId QId Obs SId MId : Type}
    [DecidableEq BId] [DecidableEq EId] [DecidableEq HId] [DecidableEq Obs] [DecidableEq SId]
    (basePacket : TwoZoneTurnPacket)
    (renderZone2 : List (Zone2HypothesisCard HId EId QId) →
      List (ReadDiscriminatorCandidate BId) → String)
    (baseWalSnapshot : WorkspaceTemporalSnapshot)
    (forkName : String)
    (sealOf : EId → EvidenceSeal EId SId)
    (query : BitemporalCoord)
    (mutsPrior mutsLive : List (JournalMutation SId MId))
    (nodes : List (EvidenceNode EId))
    (fuel : Nat)
    (claimsExhaustive : Bool)
    (costOf pairCountOf : BId → Nat)
    (drillDownIds : List HId)
    (requestedDepth : Nat)
    (newMissing newFit : HId → Nat)
    (branches : List (BoundedBranchProposal BId HId EId Obs))
    (hypotheses : List (CompetingHypothesis HId EId QId))
    (admittedSteps : List (BId × Obs))
    (hasUnresolvedConflict stalePlanDigest : Bool) :
    buildAdaptiveDecisionTreeCursor basePacket renderZone2 baseWalSnapshot forkName
      sealOf query mutsPrior mutsLive nodes fuel claimsExhaustive costOf pairCountOf drillDownIds
      requestedDepth branches (hypotheses.map (perturbHeuristics newMissing newFit))
      admittedSteps hasUnresolvedConflict stalePlanDigest =
    buildAdaptiveDecisionTreeCursor basePacket renderZone2 baseWalSnapshot forkName
      sealOf query mutsPrior mutsLive nodes fuel claimsExhaustive costOf pairCountOf drillDownIds
      requestedDepth branches hypotheses admittedSteps hasUnresolvedConflict stalePlanDigest := by
  unfold buildAdaptiveDecisionTreeCursor
  dsimp only
  have hPriorFilt := filterSurviving_perturbHeuristics
    (isLineageInvalidB fuel (projectEvidenceNodes sealOf query mutsPrior nodes))
    (fun e => isStrongLiveB fuel (projectEvidenceNodes sealOf query mutsPrior nodes) e)
    newMissing newFit hypotheses
  have hLiveFilt := filterSurviving_perturbHeuristics
    (isLineageInvalidB fuel (projectEvidenceNodes sealOf query mutsLive nodes))
    (fun e => isStrongLiveB fuel (projectEvidenceNodes sealOf query mutsLive nodes) e)
    newMissing newFit hypotheses
  have hPriorTree :
      planBoundedReadDiscriminatorTree requestedDepth costOf branches
        ((hypotheses.map (perturbHeuristics newMissing newFit)).filter (fun h =>
          hypothesisStatusOf (isLineageInvalidB fuel (projectEvidenceNodes sealOf query mutsPrior nodes))
            (fun e => isStrongLiveB fuel (projectEvidenceNodes sealOf query mutsPrior nodes) e) h == .surviving)) =
      planBoundedReadDiscriminatorTree requestedDepth costOf branches
        (hypotheses.filter (fun h =>
          hypothesisStatusOf (isLineageInvalidB fuel (projectEvidenceNodes sealOf query mutsPrior nodes))
            (fun e => isStrongLiveB fuel (projectEvidenceNodes sealOf query mutsPrior nodes) e) h == .surviving)) := by
    rw [hPriorFilt]
    exact planBoundedReadDiscriminatorTree_heuristic_invariance _ _ _ _ _ _
  have hLiveTree :
      planBoundedReadDiscriminatorTree requestedDepth costOf branches
        ((hypotheses.map (perturbHeuristics newMissing newFit)).filter (fun h =>
          hypothesisStatusOf (isLineageInvalidB fuel (projectEvidenceNodes sealOf query mutsLive nodes))
            (fun e => isStrongLiveB fuel (projectEvidenceNodes sealOf query mutsLive nodes) e) h == .surviving)) =
      planBoundedReadDiscriminatorTree requestedDepth costOf branches
        (hypotheses.filter (fun h =>
          hypothesisStatusOf (isLineageInvalidB fuel (projectEvidenceNodes sealOf query mutsLive nodes))
            (fun e => isStrongLiveB fuel (projectEvidenceNodes sealOf query mutsLive nodes) e) h == .surviving)) := by
    rw [hLiveFilt]
    exact planBoundedReadDiscriminatorTree_heuristic_invariance _ _ _ _ _ _
  have hPkt := zone2_hypothesis_turn_packet_heuristic_invariance basePacket renderZone2
    sealOf query mutsLive nodes fuel claimsExhaustive costOf pairCountOf drillDownIds
    newMissing newFit branches hypotheses
  rw [hPriorTree, hLiveTree, hPkt]

/-! ## Part 5: Master Stage 24 / Slice 83 Soundness Theorem -/

/-- Master Stage 24 / Slice 83 Soundness Theorem:
    Jointly proves across adaptive decision-tree cursor advancement and
    fail-closed bitemporal / conflict / unexpected-outcome re-planning:
    1. Zero `.destructiveRemediation` branches at every depth on both fast-path
       and replanned trees.
    2. Active tree depth strictly bounded by `min requestedDepth 3`, with strict
       depth reduction whenever a fast-path step is walked.
    3. Zero WAL mutation (`walMutated = false`, `baseWalSnapshot = snap`,
       `scope = .hypothetical forkName`).
    4. Bit-for-bit Zone-1 KV-Prefix zero-drift invariance.
    5. 1-to-1 competing-hypothesis preservation without single-path collapse.
    6. Bit-for-bit heuristic invariance against `missingClaimCount` / `modelFitScore`.
    7. Unconditional zero execution authority (even when `.converged` to ≤ 1
       surviving hypothesis, `NonAuthoritative`, `actionAuthorized = false`,
       `destructiveAutoAuthorized = false`). -/
theorem decision_tree_cursor_and_bitemporal_replan_soundness
    {BId HId EId QId Obs SId MId : Type}
    [DecidableEq BId] [DecidableEq EId] [DecidableEq HId] [DecidableEq Obs] [DecidableEq SId]
    (basePacket : TwoZoneTurnPacket)
    (renderZone2 : List (Zone2HypothesisCard HId EId QId) →
      List (ReadDiscriminatorCandidate BId) → String)
    (baseWalSnapshot : WorkspaceTemporalSnapshot)
    (forkName : String)
    (sealOf : EId → EvidenceSeal EId SId)
    (query : BitemporalCoord)
    (mutsBefore mutsPrior mutsLive : List (JournalMutation SId MId))
    (nodes : List (EvidenceNode EId))
    (fuel : Nat)
    (claimsExhaustive : Bool)
    (costOf pairCountOf : BId → Nat)
    (drillDownIdsBefore drillDownIdsLive : List HId)
    (requestedDepth : Nat)
    (newMissing newFit : HId → Nat)
    (branches : List (BoundedBranchProposal BId HId EId Obs))
    (hypotheses : List (CompetingHypothesis HId EId QId))
    (admittedSteps : List (BId × Obs))
    (hasUnresolvedConflict stalePlanDigest : Bool) :
    let pktBefore := buildTwoZoneHypothesisTurnPacket basePacket renderZone2 sealOf query
      mutsBefore nodes fuel claimsExhaustive costOf pairCountOf drillDownIdsBefore
      branches hypotheses
    let cur := buildAdaptiveDecisionTreeCursor basePacket renderZone2 baseWalSnapshot forkName
      sealOf query mutsPrior mutsLive nodes fuel claimsExhaustive costOf pairCountOf
      drillDownIdsLive requestedDepth branches hypotheses admittedSteps
      hasUnresolvedConflict stalePlanDigest
    treeAllReadDiscriminatorsB cur.activeTree = true ∧
    treeDepth cur.activeTree ≤ requestedDepth ∧
    treeDepth cur.activeTree ≤ maxDecisionTreeDepth ∧
    (cur.fastPathHit = true → 0 < cur.walkedStepCount →
      treeDepth cur.activeTree < treeDepth cur.priorTree) ∧
    cur.walMutated = false ∧
    cur.baseWalSnapshot = baseWalSnapshot ∧
    cur.scope = ReplayScope.hypothetical forkName ∧
    pktBefore.zone1PrefixText = cur.previewPacket.zone1PrefixText ∧
    cur.previewPacket.hypothesisCards.length = hypotheses.length ∧
    cur.previewPacket.favoredPathCollapsed = false ∧
    buildAdaptiveDecisionTreeCursor basePacket renderZone2 baseWalSnapshot forkName
      sealOf query mutsPrior mutsLive nodes fuel claimsExhaustive costOf pairCountOf
      drillDownIdsLive requestedDepth branches
      (hypotheses.map (perturbHeuristics newMissing newFit))
      admittedSteps hasUnresolvedConflict stalePlanDigest = cur ∧
    NonAuthoritative cur.authority ∧
    cur.actionAuthorized = false ∧
    cur.destructiveAutoAuthorized = false := by
  intro pktBefore cur
  have hAllRead := cursor_active_tree_excludes_all_destructive_branches basePacket renderZone2
    baseWalSnapshot forkName sealOf query mutsPrior mutsLive nodes fuel claimsExhaustive
    costOf pairCountOf drillDownIdsLive requestedDepth branches hypotheses admittedSteps
    hasUnresolvedConflict stalePlanDigest
  rcases cursor_active_tree_depth_le_budget basePacket renderZone2 baseWalSnapshot forkName
      sealOf query mutsPrior mutsLive nodes fuel claimsExhaustive costOf pairCountOf
      drillDownIdsLive requestedDepth branches hypotheses admittedSteps
      hasUnresolvedConflict stalePlanDigest with ⟨hDepthReq, hDepthCap⟩
  have hStrict := cursor_fast_path_depth_strictly_decreases basePacket renderZone2 baseWalSnapshot
    forkName sealOf query mutsPrior mutsLive nodes fuel claimsExhaustive costOf pairCountOf
    drillDownIdsLive requestedDepth branches hypotheses admittedSteps
    hasUnresolvedConflict stalePlanDigest
  rcases cursor_advancement_never_mutates_wal basePacket renderZone2 baseWalSnapshot forkName
      sealOf query mutsPrior mutsLive nodes fuel claimsExhaustive costOf pairCountOf
      drillDownIdsLive requestedDepth branches hypotheses admittedSteps
      hasUnresolvedConflict stalePlanDigest with ⟨hWal, hSnap, hScope⟩
  have hZ1 := cursor_advancement_zone1_zero_drift basePacket renderZone2 baseWalSnapshot forkName
    sealOf query mutsBefore mutsPrior mutsLive nodes fuel claimsExhaustive costOf pairCountOf
    drillDownIdsBefore drillDownIdsLive requestedDepth branches hypotheses admittedSteps
    hasUnresolvedConflict stalePlanDigest
  rcases cursor_advancement_preserves_all_competing_hypotheses basePacket renderZone2
      baseWalSnapshot forkName sealOf query mutsPrior mutsLive nodes fuel claimsExhaustive
      costOf pairCountOf drillDownIdsLive requestedDepth branches hypotheses admittedSteps
      hasUnresolvedConflict stalePlanDigest with ⟨hLen, hNoCol⟩
  have hHeur := cursor_advancement_heuristic_invariance basePacket renderZone2 baseWalSnapshot
    forkName sealOf query mutsPrior mutsLive nodes fuel claimsExhaustive costOf pairCountOf
    drillDownIdsLive requestedDepth newMissing newFit branches hypotheses admittedSteps
    hasUnresolvedConflict stalePlanDigest
  rcases (cursor_converged_unique_hypothesis_still_non_authoritative basePacket renderZone2
      baseWalSnapshot forkName sealOf query mutsPrior mutsLive nodes fuel claimsExhaustive
      costOf pairCountOf drillDownIdsLive requestedDepth branches hypotheses admittedSteps
      hasUnresolvedConflict stalePlanDigest).2 with ⟨hNonAuth, hNoAct, hNoDestr⟩
  exact ⟨hAllRead, hDepthReq, hDepthCap, hStrict, hWal, hSnap, hScope, hZ1, hLen, hNoCol,
         hHeur, hNonAuth, hNoAct, hNoDestr⟩

end DecisionTreeCursorAdvancementAndBitemporalReplan
