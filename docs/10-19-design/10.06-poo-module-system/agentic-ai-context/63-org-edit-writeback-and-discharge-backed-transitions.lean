/-
SPDX-FileCopyrightText: 2026 tao3k team and Contributors
SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

Slice 63: Parser-Verified Org-Edit Writeback, Owned-Document Write Boundary,
Discharge-Backed TODO->DONE Transition Law, and Idempotent Frontier Convergence.

Formalizes the closed-loop writeback invariants enforced by:
  - `modules/graph-engine/org-context-compiler.ss` (`audit-agent-org-mutation-downgrades`)
  - `modules/graph-engine/org-context-writeback.ss` (`apply-governed-org-edits`,
    `project-frontier-to-org-edits`, `org-writeback-receipt->marlin-handoff`)
  - `modules/graph-engine/synthesis-oracle.ss` (`make-typed-org-context-patch`)
  - `modules/ai-agentic-context/funs-subtree-mediation.ss` (inline `:org-contract` check)

Proves:
  1. Owned-Document Write Boundary: writeback targeting `entryDoc` NEVER mutates
     any imported upstream document `otherDoc ≠ entryDoc`.
  2. Discharge-Backed TODO->DONE Transition Law: a proposer whose authority is
     strictly below an obligation's `minTrustRole` CANNOT forge a `todo -> done`
     transition unless the obligation is genuinely discharged in the solved
     ASCENT frontier (backed by endorsed, non-retracted, rank-qualified evidence).
  3. Idempotent Frontier Writeback Convergence: projecting a fixed solved
     frontier onto the entry document's owned obligations is idempotent on
     repeated application and strictly preserves authority floors and required
     evidence sets.
-/

namespace OrgEditWritebackAndTransitions

-- ============================================================================
-- Section 1: Owned-Document Write Boundary
-- ============================================================================

structure DocSnapshot where
  docId : Nat
  contentHash : Nat
  deriving DecidableEq, Repr

/-- Apply a writeback patch strictly to `targetDocId`, leaving every imported
    upstream document byte-for-byte identical. -/
def applyOwnedWriteback
    (targetDocId : Nat)
    (nextHash : Nat)
    (workspace : List DocSnapshot) : List DocSnapshot :=
  workspace.map (fun d =>
    if d.docId == targetDocId then { d with contentHash := nextHash } else d)

theorem writeback_preserves_imported_documents
    (targetDocId nextHash : Nat)
    (workspace : List DocSnapshot)
    (d : DocSnapshot)
    (hin : d ∈ workspace)
    (hne : d.docId ≠ targetDocId) :
    d ∈ applyOwnedWriteback targetDocId nextHash workspace := by
  unfold applyOwnedWriteback
  rw [List.mem_map]
  refine ⟨d, hin, ?_⟩
  have hbeq : (d.docId == targetDocId) = false := beq_false_of_ne hne
  simp [hbeq]

theorem writeback_updates_only_target_doc
    (targetDocId nextHash : Nat)
    (workspace : List DocSnapshot)
    (d' : DocSnapshot)
    (hin' : d' ∈ applyOwnedWriteback targetDocId nextHash workspace)
    (hne : d'.docId ≠ targetDocId) :
    d' ∈ workspace := by
  unfold applyOwnedWriteback at hin'
  rw [List.mem_map] at hin'
  rcases hin' with ⟨d, hdin, heq⟩
  by_cases h : d.docId = targetDocId
  · have hbeq : (d.docId == targetDocId) = true := beq_iff_eq.mpr h
    simp [hbeq] at heq
    subst heq
    exact absurd h hne
  · have hbeq : (d.docId == targetDocId) = false := beq_false_of_ne h
    simp [hbeq] at heq
    subst heq
    exact hdin

-- ============================================================================
-- Section 2: Discharge-Backed TODO -> DONE Transition Law
-- ============================================================================

inductive AuthorityRole where
  | untrustedData
  | modelProposal
  | observedFact
  | userIntent
  | systemPolicy
  deriving DecidableEq, Repr

def authorityRank : AuthorityRole → Nat
  | .untrustedData => 0
  | .modelProposal => 1
  | .observedFact  => 2
  | .userIntent    => 3
  | .systemPolicy  => 4

inductive TodoState where
  | settled
  | todo
  | blocked
  | done
  deriving DecidableEq, Repr

structure EvidenceWitness where
  endorsed : Bool
  retracted : Bool
  originTier : AuthorityRole
  deriving DecidableEq, Repr

def witnessDischarges (minRole : AuthorityRole) (w : EvidenceWitness) : Bool :=
  w.endorsed && !w.retracted && decide (authorityRank minRole ≤ authorityRank w.originTier)

/-- A `todo -> done` transition on a protected obligation
    (`authorityRank proposer < authorityRank minRole`) is admitted ONLY when
    the obligation is genuinely discharged (`discharged = true`). -/
def admitTodoTransition
    (proposer : AuthorityRole)
    (minRole : AuthorityRole)
    (beforeTodo afterTodo : TodoState)
    (discharged : Bool) : Bool :=
  if decide (authorityRank proposer < authorityRank minRole) then
    if afterTodo == .done && beforeTodo != .done then
      discharged
    else
      true
  else
    true

theorem model_proposal_cannot_forge_done_without_discharge
    (minRole : AuthorityRole)
    (hprot : authorityRank .modelProposal < authorityRank minRole)
    (beforeTodo : TodoState)
    (hnotdone : beforeTodo ≠ .done) :
    admitTodoTransition .modelProposal minRole beforeTodo .done false = false := by
  unfold admitTodoTransition
  have hbn : (beforeTodo != .done) = true := by
    simp [bne_iff_ne, hnotdone]
  simp [hprot, hbn]

theorem observed_fact_cannot_forge_done_on_user_intent_gate
    (beforeTodo : TodoState)
    (hnotdone : beforeTodo ≠ .done) :
    admitTodoTransition .observedFact .userIntent beforeTodo .done false = false := by
  unfold admitTodoTransition
  have hlt : authorityRank .observedFact < authorityRank .userIntent := by
    decide
  have hbn : (beforeTodo != .done) = true := by
    simp [bne_iff_ne, hnotdone]
  simp [hlt, hbn]

theorem admitted_protected_done_requires_qualified_witness
    (proposer minRole : AuthorityRole)
    (hprot : authorityRank proposer < authorityRank minRole)
    (beforeTodo : TodoState)
    (hnotdone : beforeTodo ≠ .done)
    (w : EvidenceWitness)
    (hadmit : admitTodoTransition proposer minRole beforeTodo .done (witnessDischarges minRole w) = true) :
    w.endorsed = true ∧ w.retracted = false ∧ authorityRank minRole ≤ authorityRank w.originTier := by
  unfold admitTodoTransition at hadmit
  have hbn : (beforeTodo != .done) = true := by
    simp [bne_iff_ne, hnotdone]
  simp [hprot, hbn] at hadmit
  unfold witnessDischarges at hadmit
  simp [Bool.and_eq_true] at hadmit
  exact ⟨hadmit.1.1, hadmit.1.2, hadmit.2⟩

-- ============================================================================
-- Section 3: Idempotent Frontier Writeback Convergence
-- ============================================================================

structure EntryObligationNode where
  obId : Nat
  ownedByEntry : Bool
  minTrustRole : AuthorityRole
  requiredEvidence : List Nat
  todoState : TodoState
  deriving DecidableEq, Repr

/-- Pure frontier-to-Org state projection on one obligation headline:
    - Imported (non-owned) nodes stay untouched.
    - Owned discharged nodes move to `.done`.
    - Owned human-blocked nodes move to `.blocked`.
    - All other nodes preserve their current state. -/
def projectNodeFromFrontier
    (isDischarged : Nat → Bool)
    (isBlocked : Nat → Bool)
    (n : EntryObligationNode) : EntryObligationNode :=
  if !n.ownedByEntry then n
  else if isDischarged n.obId then { n with todoState := .done }
  else if isBlocked n.obId then { n with todoState := .blocked }
  else n

def projectFrontierWriteback
    (isDischarged isBlocked : Nat → Bool)
    (nodes : List EntryObligationNode) : List EntryObligationNode :=
  nodes.map (projectNodeFromFrontier isDischarged isBlocked)

theorem frontier_writeback_node_idempotent
    (isDischarged isBlocked : Nat → Bool)
    (n : EntryObligationNode) :
    projectNodeFromFrontier isDischarged isBlocked
      (projectNodeFromFrontier isDischarged isBlocked n) =
    projectNodeFromFrontier isDischarged isBlocked n := by
  unfold projectNodeFromFrontier
  cases hown : n.ownedByEntry
  · simp [hown]
  · cases hdis : isDischarged n.obId
    · cases hblk : isBlocked n.obId <;> simp [hown, hdis, hblk]
    · simp [hdis]

theorem frontier_writeback_idempotent
    (isDischarged isBlocked : Nat → Bool)
    (nodes : List EntryObligationNode) :
    projectFrontierWriteback isDischarged isBlocked
      (projectFrontierWriteback isDischarged isBlocked nodes) =
    projectFrontierWriteback isDischarged isBlocked nodes := by
  unfold projectFrontierWriteback
  rw [List.map_map]
  apply List.map_congr_left
  intro n _
  exact frontier_writeback_node_idempotent isDischarged isBlocked n

theorem frontier_writeback_preserves_authority_and_requirements
    (isDischarged isBlocked : Nat → Bool)
    (n : EntryObligationNode) :
    let n' := projectNodeFromFrontier isDischarged isBlocked n
    n'.obId = n.obId ∧
    n'.ownedByEntry = n.ownedByEntry ∧
    n'.minTrustRole = n.minTrustRole ∧
    n'.requiredEvidence = n.requiredEvidence := by
  unfold projectNodeFromFrontier
  cases hown : n.ownedByEntry
  · simp [hown]
  · cases hdis : isDischarged n.obId
    · cases hblk : isBlocked n.obId <;> simp [hown]
    · simp

end OrgEditWritebackAndTransitions
