/-
  SPDX-FileCopyrightText: 2026 tao3k team and Contributors
  SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

  Constructive Kernel-Verified Counterexamples Against Sub-Optimal Ontology Paths
  (`packages/proofs/lean-poo/AgenticAILabOntologyProof/CompetingPathsRefutation.lean`).

  Powered by `LeanPoo.Verification.AlgorithmicRefutation` (`0 sorryAx`, `0 native_decide`).
  Constructively refutes four competing Ontology architectures:
    - Path A: Palantir-style closed CRUD noun/link tables & unstratified link flags
    - Path B: Pure deterministic/positive Datalog without Dusa `closed`/`open`/`()`
    - Path C: Blind open-world Negation-as-Failure without Closed-AST Why-Not scope
    - Path D: Additive scalar soft-scoring / reranking (`argmax` & linear weights)
-/
import LeanPoo.Verification.AlgorithmicRefutation

namespace AgenticAILabOntologyProof.CompetingPathsRefutation

open LeanPoo.Verification

-- =============================================================================
-- 1. Path A Refutation: Palantir Closed CRUD Schema vs. Relational Role Views
-- =============================================================================

inductive AlgebraicRole where
  | assertRole | quoteRole | subsumesRole | aliasesRole
  | transitionsRole | contrastsRole | propagateRole | invalidateRole
  deriving DecidableEq, Repr

structure RoleFact where
  label : String
  role  : AlgebraicRole
  deriving DecidableEq, Repr

/-- Palantir-style closed schema: resolves ONLY pre-compiled static dictionary entries,
    ignoring runtime/multilingual `role_binding` tuples in the open world. -/
def palantirClosedResolve (staticDict : List RoleFact) (lbl : String) : Option AlgebraicRole :=
  match staticDict.find? (fun rf => rf.label == lbl) with
  | some rf => some rf.role
  | none    => none

/-- Native `gerbil-ascent` `relational-finite-view`: `role_binding` is an ordinary
    first-class relation inside the world snapshot itself. -/
def relationalViewResolve : List RoleFact → String → Option AlgebraicRole
  | [], _ => none
  | rf :: rest, lbl =>
    if rf.label == lbl then some rf.role else relationalViewResolve rest lbl

def relabelRoleFacts (pi : String → String) (facts : List RoleFact) : List RoleFact :=
  facts.map fun rf => { rf with label := pi rf.label }

/-- Positive Equivariance Theorem: `relational-finite-view` commutes identically
    with EVERY injective multilingual or custom-domain symbol bijection `pi`. -/
theorem relationalView_open_world_bijective_equivariant
    (pi : String → String)
    (hInj : ∀ a b : String, pi a = pi b → a = b)
    (facts : List RoleFact) (lbl : String) :
    relationalViewResolve (relabelRoleFacts pi facts) (pi lbl) =
      relationalViewResolve facts lbl := by
  induction facts with
  | nil => rfl
  | cons rf rest ih =>
    simp only [relabelRoleFacts, List.map_cons, relationalViewResolve]
    by_cases hEq : rf.label = lbl
    · subst hEq
      simp
    · have hNePi : (pi rf.label == pi lbl) = false := by
        cases hB : (pi rf.label == pi lbl)
        · rfl
        · exact absurd (hInj _ _ (eq_of_beq hB)) hEq
      have hNeRaw : (rf.label == lbl) = false := by
        cases hR : (rf.label == lbl)
        · rfl
        · exact absurd (eq_of_beq hR) hEq
      simp only [hNePi, hNeRaw]
      exact ih

def staticEnglishPalantirSchema : List RoleFact :=
  [{ label := "DEPENDS_ON", role := .invalidateRole },
   { label := "CASCADES_TO", role := .propagateRole }]

def runtimeEvolvedDomainWorld : List RoleFact :=
  staticEnglishPalantirSchema ++
  [{ label := "RESTRICTED_BY_JURISDICTION", role := .invalidateRole },
   { label := "MIGRATES_TO", role := .propagateRole }]

/-- Counterexample A1 (LeanPoo `refuteOptimization`): Palantir's closed noun/link
    schema fails on runtime open-world domain relations (`"RESTRICTED_BY_JURISDICTION"`, `"MIGRATES_TO"`). -/
theorem palantir_closed_schema_breaks_open_world_refuted :
    ¬ (∀ lbl : String,
        (relationalViewResolve runtimeEvolvedDomainWorld lbl ==
         palantirClosedResolve staticEnglishPalantirSchema lbl) = true) := by
  refine refuteOptimization_disproves
    ["DEPENDS_ON", "RESTRICTED_BY_JURISDICTION", "MIGRATES_TO"]
    (relationalViewResolve runtimeEvolvedDomainWorld)
    (palantirClosedResolve staticEnglishPalantirSchema)
    (fun _ a b => a == b)
    "RESTRICTED_BY_JURISDICTION"
    rfl

/-- Bitemporal 2-hop edge scenario testing passive `transitive := true` link flags
    vs. stratified bitemporal causal-cone DReD (`rule_ts ≤ mut_ts` & determined parent). -/
structure CascadeProbe where
  rootMutTs          : Nat
  hop1HasReplacement : Bool
  hop2RuleTs         : Nat
  deriving DecidableEq, Repr

/-- Passive link-flag traversal ignores `rule_ts ≤ mut_ts` and intermediate `UNCERTAIN`. -/
def passiveTransitiveLinkFires (p : CascadeProbe) : Bool :=
  decide (p.rootMutTs > 0) && decide (p.hop2RuleTs > 0)

/-- Stratified `gerbil-ascent` bitemporal causal-cone DReD fires hop-2 iff
    hop-1 is deterministically valued AND `hop2RuleTs ≤ rootMutTs`. -/
def stratifiedBitemporalDredFires (p : CascadeProbe) : Bool :=
  p.hop1HasReplacement && decide (p.hop2RuleTs ≤ p.rootMutTs)

/-- Counterexample A2: Passive transitive link flags leak BOTH spurious cascades
    across `UNCERTAIN` intermediates (`hop1HasReplacement = false`) AND retroactive
    cascades from future rules (`hop2RuleTs > rootMutTs`). -/
theorem palantir_passive_link_flags_leak_spurious_cascade_refuted :
    ¬ (∀ p : CascadeProbe,
        (stratifiedBitemporalDredFires p == passiveTransitiveLinkFires p) = true) := by
  refine refuteOptimization_disproves
    [ { rootMutTs := 5, hop1HasReplacement := false, hop2RuleTs := 4 }
    , { rootMutTs := 2, hop1HasReplacement := true,  hop2RuleTs := 4 } ]
    stratifiedBitemporalDredFires
    passiveTransitiveLinkFires
    (fun _ a b => a == b)
    { rootMutTs := 5, hop1HasReplacement := false, hop2RuleTs := 4 }
    rfl

-- =============================================================================
-- 2. Path B Refutation: Pure Deterministic/Positive Datalog Without Dusa Choice
-- =============================================================================

structure TwoWaveDisambiguation where
  wave1OpenCandidates : List Nat
  wave2ClosedAllow    : List Nat
  deriving DecidableEq, Repr

/-- Greedy deterministic selector picks `head?` at Wave 1 before Wave-2 unfold. -/
def greedySingleModelSelect (q : TwoWaveDisambiguation) : List Nat :=
  match q.wave1OpenCandidates.head? with
  | some c => if q.wave2ClosedAllow.contains c then [c] else []
  | none   => []

/-- Dusa `open` preserves all competing Wave-1 worlds and intersects Wave-2 `closed`. -/
def dusaOpenThenClosedSelect (q : TwoWaveDisambiguation) : List Nat :=
  q.wave1OpenCandidates.filter (fun c => q.wave2ClosedAllow.contains c)

/-- Counterexample B1: Greedy deterministic Datalog collapses `open` competition
    (`[101, 202] -> 101`) prematurely and loses the true surviving workflow `202`! -/
theorem pure_datalog_greedy_collapses_open_competition_refuted :
    ¬ (∀ q : TwoWaveDisambiguation,
        (dusaOpenThenClosedSelect q == greedySingleModelSelect q) = true) := by
  refine refuteOptimization_disproves
    [{ wave1OpenCandidates := [101, 202], wave2ClosedAllow := [202] }]
    dusaOpenThenClosedSelect
    greedySingleModelSelect
    (fun _ a b => a == b)
    { wave1OpenCandidates := [101, 202], wave2ClosedAllow := [202] }
    rfl

/-- Universal Impossibility B2: NO purely positive monotone rule operator `T`
    (`I ⊆ J → T(I) ⊆ T(J)`) can ever prune/retract a parametric `Gotcha` trap action
    `trapAct` when an empirical failure witness `failFact` is added to `baseFacts`! -/
theorem pure_positive_monotone_rules_cannot_prune_gotcha_trap
    {Fact Act : Type}
    (T : List Fact → List Act)
    (hMono : ∀ I J : List Fact, (∀ x ∈ I, x ∈ J) → ∀ a ∈ T I, a ∈ T J)
    (baseFacts : List Fact) (failFact : Fact) (trapAct : Act)
    (hPrior : trapAct ∈ T baseFacts) :
    trapAct ∈ T (failFact :: baseFacts) := by
  apply hMono baseFacts (failFact :: baseFacts)
  · intro x hx
    exact List.mem_cons_of_mem failFact hx
  · exact hPrior

-- =============================================================================
-- 3. Path C Refutation: Blind NAF vs. Closed-AST Why-Not Nonmembership
-- =============================================================================

inductive PremiseCheckResult where
  | present
  | refutedFalsePremise
  | ungroundedNeedsGqlUnfold
  deriving DecidableEq, Repr

structure AstProbe where
  scopeClosed   : Bool
  visibleLeaves : List String
  queriedCtrl   : String
  deriving DecidableEq, Repr

/-- Blind NAF treats absence from currently visible L1 tokens as global falsity. -/
def blindNafCheck (p : AstProbe) : PremiseCheckResult :=
  if p.visibleLeaves.contains p.queriedCtrl then .present else .refutedFalsePremise

/-- Closed-World Why-Not checks `scopeClosed`: unclosed L0/L1 scopes trigger GQL unfold! -/
def closedScopeWhyNotCheck (p : AstProbe) : PremiseCheckResult :=
  if p.visibleLeaves.contains p.queriedCtrl then
    .present
  else if p.scopeClosed then
    .refutedFalsePremise
  else
    .ungroundedNeedsGqlUnfold

/-- Counterexample C1: On a folded L1 trajectory step (`scopeClosed = false`),
    blind NAF falsely refutes `"500 GB [add $300.00]"` instead of unfolding L2! -/
theorem blind_naf_conflates_folded_scope_with_false_premise_refuted :
    ¬ (∀ p : AstProbe, (closedScopeWhyNotCheck p == blindNafCheck p) = true) := by
  refine refuteOptimization_disproves
    [{ scopeClosed := false, visibleLeaves := ["Quantity"], queriedCtrl := "500 GB" }]
    closedScopeWhyNotCheck
    blindNafCheck
    (fun _ a b => a == b)
    { scopeClosed := false, visibleLeaves := ["Quantity"], queriedCtrl := "500 GB" }
    rfl

-- =============================================================================
-- 4. Path D Impossibility: Additive Soft-Scoring Cannot Express Dusa Choice
-- =============================================================================

/-- Argmax over any total score function on a non-empty candidate list ALWAYS returns
    `some c`, so it can NEVER detect an unsatisfiable disjoint Dusa `closed` conflict
    `closed [a] ∩ closed [c] = ∅` (`none`). -/
def argmaxCandidate (score : Nat → Int) : List Nat → Option Nat
  | []      => none
  | c :: cs =>
    match argmaxCandidate score cs with
    | none      => some c
    | some best => if score c ≥ score best then some c else some best

theorem argmax_scorer_blind_to_disjoint_closed_conflict
    (score : Nat → Int) (c : Nat) (cs : List Nat) :
    argmaxCandidate score (c :: cs) ≠ none := by
  unfold argmaxCandidate
  cases argmaxCandidate score cs with
  | none => simp
  | some best =>
    by_cases h : score c ≥ score best <;> simp [h]

/-- Universal Linear Impossibility D2: Dusa `open` + two empty-offer `closed ... ()`
    mutual-exclusion rules over `(x, y) ∈ {0,1}²` admit EXACTLY the coupled models
    `{(0,1), (1,0)}` (`XOR`). NO additive per-variable scorer `w_x(x) + w_y(y) ≥ τ`
    can represent this surviving world set for ANY weights `wx0 wx1 wy0 wy1 τ : Int`! -/
theorem no_additive_scorer_represents_dusa_coupled_empty_offer_worlds
    (wx0 wx1 wy0 wy1 tau : Int) :
    ¬ ((wx0 + wy1 ≥ tau ∧ wx1 + wy0 ≥ tau) ∧
       (wx0 + wy0 < tau ∧ wx1 + wy1 < tau)) := by
  omega

end AgenticAILabOntologyProof.CompetingPathsRefutation
