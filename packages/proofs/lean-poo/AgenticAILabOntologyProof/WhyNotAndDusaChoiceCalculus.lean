/-
  SPDX-FileCopyrightText: 2026 tao3k team and Contributors
  SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

  Formal Calculus for Native `gerbil-ascent` In-Round Semilattices, Dusa
  Finite-Choice (`closed` / `open` / Empty-Offer `()`), and Proof-Carrying
  Why-Not Nonmembership Certificates
  (`packages/proofs/lean-poo/AgenticAILabOntologyProof/WhyNotAndDusaChoiceCalculus.lean`).

  Zero-Mathlib Lean 4 (v4.34.0 Core/Std only, `0 sorryAx`, `0 native_decide`).
-/

namespace AgenticAILabOntologyProof.WhyNotAndDusaChoiceCalculus

-- =============================================================================
-- 1. In-Round Monotone Semilattice Frontier (`lattice ... max` / `lattice ... min`)
-- =============================================================================

def latticeMax (a b : Nat) : Nat := if a ≤ b then b else a

private theorem latticeMax_assoc (a b c : Nat) :
    latticeMax (latticeMax a b) c = latticeMax a (latticeMax b c) := by
  unfold latticeMax
  by_cases h1 : a ≤ b <;> by_cases h2 : b ≤ c <;> by_cases h3 : a ≤ c <;> simp [h1, h2, h3] <;> omega

private theorem le_latticeMax_left (a b : Nat) : a ≤ latticeMax a b := by
  unfold latticeMax; by_cases h : a ≤ b <;> simp [h] <;> omega

private theorem le_latticeMax_right (a b : Nat) : b ≤ latticeMax a b := by
  unfold latticeMax; by_cases h : a ≤ b <;> simp [h] <;> omega

private theorem latticeMax_le {a b c : Nat} (ha : a ≤ c) (hb : b ≤ c) :
    latticeMax a b ≤ c := by
  unfold latticeMax; by_cases h : a ≤ b <;> simp [h, ha, hb]

theorem foldl_max_init (a : Nat) (xs : List Nat) :
    xs.foldl latticeMax a = latticeMax a (xs.foldl latticeMax 0) := by
  induction xs generalizing a with
  | nil => simp [latticeMax]
  | cons x rest ih =>
    have h0 : latticeMax 0 x = x := by simp [latticeMax]
    simp only [List.foldl_cons, h0]
    rw [ih (latticeMax a x), ih x]
    exact latticeMax_assoc a x (rest.foldl latticeMax 0)

theorem mem_le_foldl_max {x : Nat} {xs : List Nat} (hMem : x ∈ xs) :
    x ≤ xs.foldl latticeMax 0 := by
  induction xs with
  | nil => cases hMem
  | cons y rest ih =>
    have h0 : latticeMax 0 y = y := by simp [latticeMax]
    simp only [List.foldl_cons, h0]
    rw [foldl_max_init y rest]
    cases List.mem_cons.mp hMem with
    | inl hEq => subst hEq; exact le_latticeMax_left _ _
    | inr hTail => exact Nat.le_trans (ih hTail) (le_latticeMax_right _ _)

theorem foldl_max_le_of_forall_le {xs : List Nat} {bound : Nat}
    (hAll : ∀ x ∈ xs, x ≤ bound) :
    xs.foldl latticeMax 0 ≤ bound := by
  induction xs with
  | nil => simp
  | cons y rest ih =>
    have h0 : latticeMax 0 y = y := by simp [latticeMax]
    simp only [List.foldl_cons, h0]
    rw [foldl_max_init y rest]
    exact latticeMax_le
      (hAll y (List.mem_cons_self ..))
      (ih (fun z hz => hAll z (List.mem_cons_of_mem y hz)))

/-- Semilattice Arrival-Order Invariance: `gerbil-ascent` `(lattice latest_ts ... max)`
    converges in a single pass to the exact same fixed point regardless of tuple
    arrival permutation or duplicate redelivery (`xs` vs `ys` with equal support). -/
theorem semilattice_max_arrival_order_invariant
    (xs ys : List Nat)
    (hSameSupport : ∀ z : Nat, z ∈ xs ↔ z ∈ ys) :
    xs.foldl latticeMax 0 = ys.foldl latticeMax 0 := by
  have h1 : xs.foldl latticeMax 0 ≤ ys.foldl latticeMax 0 :=
    foldl_max_le_of_forall_le (fun z hz => mem_le_foldl_max ((hSameSupport z).mp hz))
  have h2 : ys.foldl latticeMax 0 ≤ xs.foldl latticeMax 0 :=
    foldl_max_le_of_forall_le (fun z hz => mem_le_foldl_max ((hSameSupport z).mpr hz))
  omega

-- =============================================================================
-- 2. Native Dusa Finite-Choice Semantics (`closed`, `open`, Empty-Offer `()`)
-- =============================================================================

/-- Native `gerbil-ascent` (`scheme-choice.ss`) choice rule forms:
    - `(rule (closed (attr k) (v1 ... vn)) premises ...)` (`offers = []` is empty-offer veto!)
    - `(rule (open   (attr k) v)           premises ...)` -/
inductive DusaChoiceRule where
  | closed (attr : Nat) (offers : List Nat) (premises : List (Nat × Nat))
  | openChoice (attr : Nat) (offer : Nat) (premises : List (Nat × Nat))
  deriving DecidableEq, Repr

abbrev World := List (Nat × Nat)

def worldLookup (w : World) (attr : Nat) : Option Nat :=
  match w.find? (fun p => p.1 == attr) with
  | some p => some p.2
  | none   => none

def functionalWorld : World → Bool
  | [] => true
  | (k, _) :: rest =>
    !(rest.any (fun p => p.1 == k)) && functionalWorld rest

def premisesHold (w : World) (ps : List (Nat × Nat)) : Bool :=
  ps.all (fun p => worldLookup w p.1 == some p.2)

def satisfiesChoiceRule (w : World) : DusaChoiceRule → Bool
  | .closed attr offers ps =>
    if premisesHold w ps then
      match worldLookup w attr with
      | some v => offers.contains v
      | none   => false
    else
      true
  | .openChoice attr _ ps =>
    if premisesHold w ps then
      (worldLookup w attr).isSome
    else
      true

def satisfiesAllChoiceRules (w : World) (rules : List DusaChoiceRule) : Bool :=
  rules.all (satisfiesChoiceRule w)

/-- Well-foundedness check (`oracle-test.ss`): every assignment `(k, v)` in `w`
    must be justified by a sequence of rules firing on strictly smaller predecessor
    sub-worlds, forbidding self-supporting cycles. -/
def ruleJustifiesFact (prior : World) (fact : Nat × Nat) : DusaChoiceRule → Bool
  | .closed attr offers ps =>
    (attr == fact.1) && offers.contains fact.2 && premisesHold prior ps
  | .openChoice attr offer ps =>
    (attr == fact.1) && (offer == fact.2) && premisesHold prior ps

def foundedBySteps (rules : List DusaChoiceRule) : Nat → World → Bool
  | 0, w => w.isEmpty
  | n + 1, w =>
    w.isEmpty ||
    w.any (fun fact =>
      let prior := w.filter (fun row => row != fact)
      rules.any (ruleJustifiesFact prior fact) && foundedBySteps rules n prior)

def validDusaWorld (rules : List DusaChoiceRule) (w : World) : Bool :=
  functionalWorld w &&
  satisfiesAllChoiceRules w rules &&
  foundedBySteps rules w.length w

/-- Theorem W1 (Dusa Closed Multi-Offer Intersection Forces Unique Singleton):
    If `r1 = closed attr offers1 ps1` and `r2 = closed attr offers2 ps2` both fire
    in a valid world `w`, and `offers1 ∩ offers2 = {vStar}`, then `worldLookup w attr = some vStar`! -/
theorem dusa_closed_intersection_forces_unique_value
    (rules : List DusaChoiceRule) (w : World)
    (attr vStar : Nat) (offers1 offers2 : List Nat)
    (ps1 ps2 : List (Nat × Nat))
    (hValid : validDusaWorld rules w = true)
    (hMem1 : DusaChoiceRule.closed attr offers1 ps1 ∈ rules)
    (hMem2 : DusaChoiceRule.closed attr offers2 ps2 ∈ rules)
    (hFire1 : premisesHold w ps1 = true)
    (hFire2 : premisesHold w ps2 = true)
    (hUniqueInter : ∀ v : Nat, (offers1.contains v = true ∧ offers2.contains v = true) → v = vStar) :
    worldLookup w attr = some vStar := by
  unfold validDusaWorld satisfiesAllChoiceRules at hValid
  simp only [Bool.and_eq_true, List.all_eq_true] at hValid
  rcases hValid with ⟨⟨_, hAll⟩, _⟩
  have hSat1 := hAll _ hMem1
  have hSat2 := hAll _ hMem2
  simp only [satisfiesChoiceRule, hFire1, hFire2, ↓reduceIte] at hSat1 hSat2
  cases hLook : worldLookup w attr with
  | none => simp [hLook] at hSat1
  | some v =>
    simp only [hLook] at hSat1 hSat2
    have hvEq : v = vStar := hUniqueInter v ⟨hSat1, hSat2⟩
    subst hvEq
    rfl

/-- Theorem W2 (Dusa Empty-Offer `closed ... ()` Integrity Refutation):
    Whenever an empty-offer integrity rule `(rule (closed (attr k) ()) premises)`
    is in `rules` and its `premises` hold in `w`, `w` is unconditionally rejected!
    This provides deterministic pruning of tombstoned slots and `Gotcha` failure traps. -/
theorem dusa_empty_offer_eliminates_all_triggering_worlds
    (rules : List DusaChoiceRule) (w : World)
    (attr : Nat) (ps : List (Nat × Nat))
    (hMem : DusaChoiceRule.closed attr [] ps ∈ rules)
    (hFire : premisesHold w ps = true) :
    validDusaWorld rules w = false := by
  cases hV : validDusaWorld rules w with
  | false => rfl
  | true =>
    unfold validDusaWorld satisfiesAllChoiceRules at hV
    simp only [Bool.and_eq_true, List.all_eq_true] at hV
    have hSat := hV.1.2 _ hMem
    simp only [satisfiesChoiceRule, hFire, ↓reduceIte] at hSat
    cases hLook : worldLookup w attr <;> simp [hLook] at hSat

/-- Theorem W3 (Unfounded Circular Self-Support Rejection, matching `oracle-test.ss`):
    Mutual cycle `(closed 0 [0] [(1,1)])` and `(closed 1 [1] [(0,0)])` admits `[]`
    and strictly rejects the self-justifying mirage `[(0,0), (1,1)]`. -/
def cyclicMirageProgram : List DusaChoiceRule :=
  [ .closed 0 [0] [(1, 1)], .closed 1 [1] [(0, 0)] ]

theorem dusa_unfounded_cycle_rejected_and_empty_admitted :
    validDusaWorld cyclicMirageProgram [] = true ∧
    validDusaWorld cyclicMirageProgram [(0, 0), (1, 1)] = false := by
  decide

/-- Theorem W4 (`open` Competing-World Preservation -> Wave-2 `closed` Collapse):
    Two `open` workflow hypotheses `(0 ↦ 101)` and `(0 ↦ 202)` BOTH survive at Wave 1;
    appending Wave-2 unfolded `closed` witness `[202]` prunes `101` and keeps `202`. -/
def wave1OpenProgram : List DusaChoiceRule :=
  [ .openChoice 0 101 [], .openChoice 0 202 [] ]

def wave2CollapsedProgram : List DusaChoiceRule :=
  wave1OpenProgram ++ [ .closed 0 [202] [] ]

theorem dusa_open_competition_and_wave2_collapse_sound :
    validDusaWorld wave1OpenProgram [(0, 101)] = true ∧
    validDusaWorld wave1OpenProgram [(0, 202)] = true ∧
    validDusaWorld wave2CollapsedProgram [(0, 101)] = false ∧
    validDusaWorld wave2CollapsedProgram [(0, 202)] = true := by
  decide

-- =============================================================================
-- 3. Proof-Carrying Why-Not Nonmembership & Closed-AST Trichotomy
-- =============================================================================

structure AstScopeSnapshot where
  scopeId     : String
  isClosedAst : Bool
  children    : List String
  deriving DecidableEq, Repr

/-- Positive membership witness inside `snap`. -/
structure PositiveAstProof (snap : AstScopeSnapshot) (target : String) : Prop where
  mem : target ∈ snap.children

/-- Certified Why-Not Nonmembership Proof (`candidate-positive-nonmembership`):
    requires BOTH a verified closed AST scope AND universal absence across all children. -/
structure WhyNotAstProof (snap : AstScopeSnapshot) (target : String) : Prop where
  scopeClosed : snap.isClosedAst = true
  absentAll   : ∀ c ∈ snap.children, c ≠ target

inductive CertifiedAstVerdict (snap : AstScopeSnapshot) (target : String) where
  | verifiedPresent (hPos : target ∈ snap.children)
  | refutedWhyNot   (hClosed : snap.isClosedAst = true) (hAbs : ∀ c ∈ snap.children, c ≠ target)
  | ungroundedOpen  (hOpen : snap.isClosedAst = false) (hNotYetVisible : target ∉ snap.children)

/-- Decision procedure producing a kernel-certified proof term for every AST premise! -/
def evaluateCertifiedAstPremise (snap : AstScopeSnapshot) (target : String) :
    CertifiedAstVerdict snap target :=
  if hMem : target ∈ snap.children then
    .verifiedPresent hMem
  else
    match hCl : snap.isClosedAst with
    | true =>
      .refutedWhyNot hCl (fun _c hc hEq => hMem (hEq ▸ hc))
    | false =>
      .ungroundedOpen hCl hMem

/-- Theorem W5: Positive Proof and Why-Not Nonmembership Proof are strictly disjoint. -/
theorem whynot_and_positive_proof_mutually_exclusive
    {snap : AstScopeSnapshot} {target : String}
    (hPos : PositiveAstProof snap target)
    (hWhyNot : WhyNotAstProof snap target) : False :=
  hWhyNot.absentAll target hPos.mem rfl

/-- Theorem W6: Open/folded L0-L1 scopes NEVER emit a false Why-Not refutation. -/
theorem open_folded_scope_never_falsely_refuted
    {snap : AstScopeSnapshot} (hOpen : snap.isClosedAst = false) (target : String) :
    ¬ WhyNotAstProof snap target := by
  intro hWn
  have hCl := hWn.scopeClosed
  rw [hOpen] at hCl
  cases hCl

/-- Theorem W7: Over any `:gerbil-parser` closed AST scope, `evaluateCertifiedAstPremise`
    is decidably complete (never ungrounded; every premise is proved present or refuted). -/
theorem closed_ast_scope_complete_dichotomy
    (snap : AstScopeSnapshot) (hClosed : snap.isClosedAst = true) (target : String) :
    PositiveAstProof snap target ∨ WhyNotAstProof snap target := by
  cases evaluateCertifiedAstPremise snap target with
  | verifiedPresent hMem => exact Or.inl ⟨hMem⟩
  | refutedWhyNot hCl hAbs => exact Or.inr ⟨hCl, hAbs⟩
  | ungroundedOpen hOp _ => rw [hClosed] at hOp; cases hOp

end AgenticAILabOntologyProof.WhyNotAndDusaChoiceCalculus
