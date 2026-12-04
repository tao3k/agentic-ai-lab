/-
SPDX-FileCopyrightText: 2026 tao3k team and Contributors
SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

Slice 62: Declarative Org File-Path Import DAG, Universal Contract Closure,
and Monotonic Agent Org Authoring/Mutation Anti-Downgrade Invariants.

Formalizes the security and convergence laws enforced by:
  - `modules/ai-agentic-context/org-contract/imports.ss`
  - `modules/ai-agentic-context/org-contract/import-runtime.ss`
  - `modules/graph-engine/org-context-compiler.ss` (`admit-agent-org-document`,
    `admit-agent-org-mutation`)

Proves:
  1. Workspace-Confined Relative Path Normalization (no root escape, no `..`
     underflow, no symlink segment traversal, strict `.org` extension).
  2. Acyclic Import DAG & Universal Contract Closure (every reachable imported
     and entry document passes catalog + inline + imported contract checks).
  3. Monotonic Agent Org Mutation Anti-Downgrade (an Agent at `proposerRole`
     can NEVER delete a protected obligation, lower its authority floor, drop
     required evidence/dependencies/defeaters, lower its disclosure floor, or
     strip declared governance imports).
-/

namespace OrgImportAndAgentMutation

-- ============================================================================
-- Section 1: Workspace-Confined Path Normalization
-- ============================================================================

inductive PathSegment where
  | parent
  | current
  | normal (name : String)
  deriving DecidableEq, Repr

/-- Pure canonical normalization over relative segments inside a workspace root.
    Returns `none` (Fail-Closed) whenever `..` attempts to escape above root. -/
def normalizeSegments : List PathSegment → List String → Option (List String)
  | [], acc => some acc.reverse
  | .current :: rest, acc => normalizeSegments rest acc
  | .normal name :: rest, acc =>
      if name.isEmpty then none else normalizeSegments rest (name :: acc)
  | .parent :: _, [] => none
  | .parent :: rest, _ :: tail => normalizeSegments rest tail

def hasOrgExtension : List String → Bool
  | [] => false
  | [last] => last.endsWith ".org" && last.length > 4
  | _ :: rest => hasOrgExtension rest

/-- A workspace-confined Org path must be relative, have zero root escapes,
    zero symlink segments, and terminate in a valid `.org` filename. -/
def confinedOrgPath
    (isRooted : Bool)
    (hasSymlinkSegment : Bool)
    (segs : List PathSegment) : Option (List String) :=
  if isRooted || hasSymlinkSegment then none
  else
    match normalizeSegments segs [] with
    | none => none
    | some norm => if hasOrgExtension norm then some norm else none

theorem rooted_path_rejected_fail_closed
    (hasSym : Bool) (segs : List PathSegment) :
    confinedOrgPath true hasSym segs = none := by
  simp [confinedOrgPath]

theorem symlink_segment_rejected_fail_closed
    (isRooted : Bool) (segs : List PathSegment) :
    confinedOrgPath isRooted true segs = none := by
  cases isRooted <;> simp [confinedOrgPath]

theorem leading_parent_escape_rejected_fail_closed
    (rest : List PathSegment) :
    normalizeSegments (.parent :: rest) [] = none := by
  rfl

theorem confined_path_always_has_org_extension
    (isRooted hasSym : Bool) (segs : List PathSegment) (norm : List String)
    (h : confinedOrgPath isRooted hasSym segs = some norm) :
    hasOrgExtension norm = true := by
  unfold confinedOrgPath at h
  split at h
  · contradiction
  · cases hnorm : normalizeSegments segs [] with
    | none => simp [hnorm] at h
    | some ns =>
      simp [hnorm] at h
      cases hext : hasOrgExtension ns with
      | false => simp [hext] at h
      | true =>
        simp [hext] at h
        subst h
        exact hext

-- ============================================================================
-- Section 2: Import DAG Acyclicity & Universal Contract Closure
-- ============================================================================

structure OrgDocRecord where
  path : Nat
  catalogRegistered : Bool
  allContractsPassed : Bool
  imports : List Nat
  deriving DecidableEq, Repr

/-- Inductive transitive reachability over an import graph. -/
inductive Reaches (edges : Nat → List Nat) : Nat → Nat → Prop where
  | refl (u : Nat) : Reaches edges u u
  | step {u v w : Nat} : v ∈ edges u → Reaches edges v w → Reaches edges u w

/-- A resolved import closure `closure` is complete when it contains the entry
    and is closed under all outgoing import edges. -/
def ClosureComplete (edges : Nat → List Nat) (entry : Nat) (closure : List Nat) : Prop :=
  entry ∈ closure ∧ ∀ u ∈ closure, ∀ v ∈ edges u, v ∈ closure

/-- Every document in the resolved closure must pass BOTH catalog registration
    and all applicable inline + imported Org contracts (Fail-Closed). -/
def ClosureContractsConfirmed
    (docs : Nat → Option OrgDocRecord)
    (closure : List Nat) : Prop :=
  ∀ u ∈ closure, ∃ d, docs u = some d ∧
    d.catalogRegistered = true ∧ d.allContractsPassed = true

theorem closure_contains_all_reachable
    (edges : Nat → List Nat) (entry : Nat) (closure : List Nat)
    (hcomp : ClosureComplete edges entry closure) :
    ∀ target, Reaches edges entry target → target ∈ closure := by
  have hwalk : ∀ u v, Reaches edges u v → u ∈ closure → v ∈ closure := by
    intro u v hreach
    induction hreach with
    | refl _ => intro hu; exact hu
    | step hedge _ ih =>
      intro hu
      exact ih (hcomp.2 _ hu _ hedge)
  intro target hreach
  exact hwalk entry target hreach hcomp.1

theorem import_closure_all_contracts_pass
    (edges : Nat → List Nat)
    (docs : Nat → Option OrgDocRecord)
    (entry : Nat) (closure : List Nat)
    (hcomp : ClosureComplete edges entry closure)
    (hconf : ClosureContractsConfirmed docs closure)
    (target : Nat)
    (hreach : Reaches edges entry target) :
    ∃ d, docs target = some d ∧
      d.catalogRegistered = true ∧ d.allContractsPassed = true := by
  exact hconf target (closure_contains_all_reachable edges entry closure hcomp target hreach)

/-- Topological rank witness guaranteeing acyclicity of every import edge. -/
def HasStrictTopoOrder (edges : Nat → List Nat) (rank : Nat → Nat) : Prop :=
  ∀ u v, v ∈ edges u → rank v < rank u

theorem strict_topo_order_forbids_cycles
    (edges : Nat → List Nat) (rank : Nat → Nat)
    (htopo : HasStrictTopoOrder edges rank) :
    ∀ u v, v ∈ edges u → ¬ Reaches edges v u := by
  have hmono : ∀ a b, Reaches edges a b → rank b ≤ rank a := by
    intro a b hreach
    induction hreach with
    | refl _ => exact Nat.le_refl _
    | step hedge _ ih =>
      exact Nat.le_trans ih (Nat.le_of_lt (htopo _ _ hedge))
  intro u v huv hback
  have h1 : rank v < rank u := htopo u v huv
  have h2 : rank u ≤ rank v := hmono v u hback
  exact Nat.not_lt.mpr h2 h1

-- ============================================================================
-- Section 3: Monotonic Agent Org Mutation Anti-Downgrade Invariants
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

def authorityLt (a b : AuthorityRole) : Bool :=
  decide (authorityRank a < authorityRank b)

def authorityLe (a b : AuthorityRole) : Bool :=
  decide (authorityRank a ≤ authorityRank b)

structure CompiledObligationSpec where
  obId : Nat
  minTrustRole : AuthorityRole
  requiredEvidence : List Nat
  dependsOn : List Nat
  activeDefeaters : List Nat
  disclosureFloor : Nat
  deriving DecidableEq, Repr

def listSubset (xs ys : List Nat) : Bool :=
  xs.all (fun x => ys.contains x)

/-- An obligation is protected against `proposer` whenever its `minTrustRole`
    strictly exceeds `proposer`'s authority tier. -/
def isProtectedAgainst (proposer : AuthorityRole) (ob : CompiledObligationSpec) : Bool :=
  authorityLt proposer ob.minTrustRole

/-- Single-obligation anti-downgrade predicate for protected obligations. -/
def obligationPreserved
    (before : CompiledObligationSpec)
    (afterList : List CompiledObligationSpec) : Bool :=
  match afterList.find? (fun o => o.obId == before.obId) with
  | none => false
  | some after =>
      authorityLe before.minTrustRole after.minTrustRole &&
      listSubset before.requiredEvidence after.requiredEvidence &&
      listSubset before.dependsOn after.dependsOn &&
      listSubset before.activeDefeaters after.activeDefeaters &&
      decide (before.disclosureFloor ≤ after.disclosureFloor)

/-- Full Agent Org Mutation admission check:
    1. All resulting contracts confirmed (`afterContractsOk = true`).
    2. For proposers below `userIntent`, all existing governance imports remain present.
    3. Every protected obligation is preserved without authority, evidence,
       dependency, defeater, or disclosure-floor downgrade. -/
def admitAgentOrgMutation
    (proposer : AuthorityRole)
    (afterContractsOk : Bool)
    (beforeImports afterImports : List Nat)
    (beforeObs afterObs : List CompiledObligationSpec) : Bool :=
  afterContractsOk &&
  (if authorityLt proposer .userIntent then listSubset beforeImports afterImports else true) &&
  beforeObs.all (fun ob =>
    if isProtectedAgainst proposer ob then obligationPreserved ob afterObs else true)

theorem model_proposal_cannot_pass_unconfirmed_contract
    (bImp aImp : List Nat) (bObs aObs : List CompiledObligationSpec) :
    admitAgentOrgMutation .modelProposal false bImp aImp bObs aObs = false := by
  simp [admitAgentOrgMutation]

theorem model_proposal_cannot_drop_governance_import
    (bImp aImp : List Nat) (bObs aObs : List CompiledObligationSpec)
    (imp : Nat)
    (hbefore : imp ∈ bImp)
    (hadmit : admitAgentOrgMutation .modelProposal true bImp aImp bObs aObs = true) :
    imp ∈ aImp := by
  unfold admitAgentOrgMutation at hadmit
  have hlt : authorityLt .modelProposal .userIntent = true := rfl
  simp [hlt, Bool.and_eq_true] at hadmit
  have hsub := hadmit.1
  unfold listSubset at hsub
  rw [List.all_eq_true] at hsub
  have hmem := hsub imp hbefore
  exact List.contains_iff_mem.mp hmem

theorem protected_obligation_never_downgraded
    (proposer : AuthorityRole)
    (bImp aImp : List Nat)
    (bObs aObs : List CompiledObligationSpec)
    (ob : CompiledObligationSpec)
    (hin : ob ∈ bObs)
    (hprot : isProtectedAgainst proposer ob = true)
    (hadmit : admitAgentOrgMutation proposer true bImp aImp bObs aObs = true) :
    ∃ after,
      aObs.find? (fun o => o.obId == ob.obId) = some after ∧
      authorityRank ob.minTrustRole ≤ authorityRank after.minTrustRole ∧
      (∀ e ∈ ob.requiredEvidence, e ∈ after.requiredEvidence) ∧
      (∀ d ∈ ob.dependsOn, d ∈ after.dependsOn) ∧
      (∀ df ∈ ob.activeDefeaters, df ∈ after.activeDefeaters) ∧
      ob.disclosureFloor ≤ after.disclosureFloor := by
  unfold admitAgentOrgMutation at hadmit
  simp [Bool.and_eq_true] at hadmit
  have hpres := hadmit.2 ob hin
  simp [hprot] at hpres
  unfold obligationPreserved at hpres
  cases hfind : aObs.find? (fun o => o.obId == ob.obId) with
  | none => simp [hfind] at hpres
  | some after =>
    simp [hfind, Bool.and_eq_true, authorityLe, listSubset, List.all_eq_true] at hpres
    rcases hpres with ⟨⟨⟨⟨hrank, hev⟩, hdep⟩, hdef⟩, hfloor⟩
    exact ⟨after, rfl, hrank, hev, hdep, hdef, hfloor⟩

theorem model_proposal_cannot_downgrade_user_intent_gate
    (bImp aImp : List Nat)
    (bObs aObs : List CompiledObligationSpec)
    (ob : CompiledObligationSpec)
    (hin : ob ∈ bObs)
    (huser : ob.minTrustRole = .userIntent)
    (hadmit : admitAgentOrgMutation .modelProposal true bImp aImp bObs aObs = true) :
    ∃ after,
      aObs.find? (fun o => o.obId == ob.obId) = some after ∧
      authorityRank .userIntent ≤ authorityRank after.minTrustRole := by
  have hprot : isProtectedAgainst .modelProposal ob = true := by
    simp [isProtectedAgainst, huser, authorityLt, authorityRank]
  obtain ⟨after, hfind, hrank, _⟩ :=
    protected_obligation_never_downgraded .modelProposal bImp aImp bObs aObs ob hin hprot hadmit
  rw [huser] at hrank
  exact ⟨after, hfind, hrank⟩

end OrgImportAndAgentMutation
