-- SPDX-FileCopyrightText: 2026 tao3k team and Contributors
-- SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

import «48-progressive-disclosure-and-two-stage-org-repair»

/-!
  Slice 61: Org-Context / ObligationGraph Fusion, Evidence Authority Floor,
  Transitive Premise Retraction, Fail-Closed Contract Resolution &
  Scoped Human Approval Isolation.

  Proves the core algebraic and structural invariants governing the fused
  `ai-agentic-context` × `graph-engine` × `gerbil-ascent` control plane:
  1. Evidence Verification Authority Floor:
     `untrustedData < modelProposal < observedFact < userIntent < systemPolicy`.
     - LLM self-claims (`modelProposal`) can NEVER discharge deterministic tool
       obligations (`observedFact`) or human authorization gates (`userIntent`).
     - Tool observations (`observedFact`) can NEVER discharge explicit human
       authorization obligations (`userIntent`).
     - Unendorsed or retracted facts NEVER discharge any obligation.
  2. Arbitrary-Depth Transitive Premise Retraction:
     Retraction propagates inductively across chains of arbitrary depth and is
     monotone in the set of retracted seeds.
  3. Fail-Closed Org Contract Resolution:
     Unregistered or misspelled `CONTRACT_ID` values return `none` and NEVER
     fall back silently to a permissive base schema.
  4. Scoped Human Approval Isolation:
     Resolving an obligation defeater NEVER silently flips an independently
     revoked Cedar grant or mutated MCP manifest back to healthy.
  5. Fused ASCENT Reconcile × Progressive Disclosure Join-Semilattice:
     - Unsatisfied obligations enforce at least their declared disclosure floor.
     - Blocked-on-human or defeated obligations unconditionally force `L3`.
     - Discharged, unfocused obligations collapse automatically to `L0` skeleton.
  6. Zero-Hardcoding Data-Driven Rule Implication Closure:
     Implication closure over arbitrary data-provided `(from, to)` edges is
     monotone and reflexive-transitive.
-/

namespace OrgContextObligationFusion

open ProgressiveDisclosureAndOrgRepair

-- ===========================================================================
-- 1. Evidence Verification Authority Floor
-- ===========================================================================

inductive EvidenceTier where
  | untrustedData
  | modelProposal
  | observedFact
  | userIntent
  | systemPolicy
  deriving DecidableEq, Repr

def EvidenceTier.rank : EvidenceTier → Nat
  | .untrustedData => 0
  | .modelProposal => 1
  | .observedFact => 2
  | .userIntent => 3
  | .systemPolicy => 4

structure EvidenceRecord where
  tier : EvidenceTier
  endorsed : Bool
  retracted : Bool
  deriving DecidableEq, Repr

def evidenceSatisfies (required : EvidenceTier) (ev : EvidenceRecord) : Bool :=
  ev.endorsed && !ev.retracted && decide (required.rank ≤ ev.tier.rank)

theorem modelProposal_cannot_discharge_observedFact (ev : EvidenceRecord)
    (hTier : ev.tier = .modelProposal) :
    evidenceSatisfies .observedFact ev = false := by
  unfold evidenceSatisfies
  rw [hTier]
  cases ev.endorsed <;> cases ev.retracted <;> rfl

theorem modelProposal_cannot_discharge_userIntent (ev : EvidenceRecord)
    (hTier : ev.tier = .modelProposal) :
    evidenceSatisfies .userIntent ev = false := by
  unfold evidenceSatisfies
  rw [hTier]
  cases ev.endorsed <;> cases ev.retracted <;> rfl

theorem observedFact_cannot_discharge_userIntent (ev : EvidenceRecord)
    (hTier : ev.tier = .observedFact) :
    evidenceSatisfies .userIntent ev = false := by
  unfold evidenceSatisfies
  rw [hTier]
  cases ev.endorsed <;> cases ev.retracted <;> rfl

theorem unendorsed_evidence_never_discharges (required : EvidenceTier) (ev : EvidenceRecord)
    (hUnendorsed : ev.endorsed = false) :
    evidenceSatisfies required ev = false := by
  unfold evidenceSatisfies
  rw [hUnendorsed]
  rfl

theorem retracted_evidence_never_discharges (required : EvidenceTier) (ev : EvidenceRecord)
    (hRetracted : ev.retracted = true) :
    evidenceSatisfies required ev = false := by
  unfold evidenceSatisfies
  rw [hRetracted]
  cases ev.endorsed <;> rfl

theorem authority_floor_sound (required : EvidenceTier) (ev : EvidenceRecord)
    (hSat : evidenceSatisfies required ev = true) :
    ev.endorsed = true ∧ ev.retracted = false ∧ required.rank ≤ ev.tier.rank := by
  unfold evidenceSatisfies at hSat
  cases hEnd : ev.endorsed with
  | false => simp [hEnd] at hSat
  | true =>
      cases hRet : ev.retracted with
      | true => simp [hEnd, hRet] at hSat
      | false =>
          simp [hEnd, hRet] at hSat
          exact ⟨rfl, rfl, hSat⟩

-- ===========================================================================
-- 2. Arbitrary-Depth Transitive Premise Retraction
-- ===========================================================================

inductive DependsChain {EId : Type} (dependsOn : EId → EId → Prop) : EId → EId → Prop where
  | refl (e : EId) : DependsChain dependsOn e e
  | step {a b c : EId} : dependsOn a b → DependsChain dependsOn b c → DependsChain dependsOn a c

inductive TransitivelyRetracted {EId : Type}
    (direct : EId → Prop) (dependsOn : EId → EId → Prop) : EId → Prop where
  | direct {e : EId} : direct e → TransitivelyRetracted direct dependsOn e
  | viaPremise {e p : EId} :
      dependsOn e p →
      TransitivelyRetracted direct dependsOn p →
      TransitivelyRetracted direct dependsOn e

theorem retraction_propagates_arbitrarily_deep {EId : Type}
    (direct : EId → Prop) (dependsOn : EId → EId → Prop)
    {e p : EId}
    (hChain : DependsChain dependsOn e p)
    (hRet : TransitivelyRetracted direct dependsOn p) :
    TransitivelyRetracted direct dependsOn e := by
  induction hChain with
  | refl _ => exact hRet
  | step hEdge _ ih => exact .viaPremise hEdge (ih hRet)

theorem retraction_monotone_in_seeds {EId : Type}
    (direct1 direct2 : EId → Prop) (dependsOn : EId → EId → Prop)
    (hSub : ∀ x, direct1 x → direct2 x)
    {e : EId}
    (hRet : TransitivelyRetracted direct1 dependsOn e) :
    TransitivelyRetracted direct2 dependsOn e := by
  induction hRet with
  | direct h => exact .direct (hSub _ h)
  | viaPremise hEdge _ ih => exact .viaPremise hEdge ih

-- ===========================================================================
-- 3. Fail-Closed Org Contract Catalog Resolution
-- ===========================================================================

def resolveSchemaStrict {Key SchemaId : Type} [DecidableEq Key]
    (catalog : List (Key × SchemaId)) (cid : Key) : Option SchemaId :=
  match catalog with
  | [] => none
  | (k, s) :: rest => if k == cid then some s else resolveSchemaStrict rest cid

theorem unregistered_contract_rejected_fail_closed
    {Key SchemaId : Type} [DecidableEq Key]
    (catalog : List (Key × SchemaId)) (cid : Key)
    (hAbsent : ∀ entry ∈ catalog, entry.1 ≠ cid) :
    resolveSchemaStrict catalog cid = none := by
  induction catalog with
  | nil => rfl
  | cons head tail ih =>
      unfold resolveSchemaStrict
      have hNe : head.1 ≠ cid := hAbsent head (List.Mem.head tail)
      have hBeq : (head.1 == cid) = false := beq_false_of_ne hNe
      rw [hBeq]
      exact ih (fun e he => hAbsent e (List.Mem.tail head he))

-- ===========================================================================
-- 4. Scoped Human Approval Isolation
-- ===========================================================================

structure GovernanceHealth (DId : Type) where
  cedarGrantLive : Bool
  mcpManifestHealthy : Bool
  activeDefeaters : List DId
  deriving DecidableEq, Repr

def applyScopedHumanApproval {DId : Type} [DecidableEq DId]
    (h : GovernanceHealth DId)
    (resolveDefeater : Option DId)
    (restoreCedar : Bool)
    (restoreMcp : Bool) : GovernanceHealth DId :=
  { cedarGrantLive := h.cedarGrantLive || restoreCedar
    mcpManifestHealthy := h.mcpManifestHealthy || restoreMcp
    activeDefeaters :=
      match resolveDefeater with
      | none => h.activeDefeaters
      | some d => h.activeDefeaters.filter (fun x => x != d) }

theorem resolving_defeater_never_restores_revoked_cedar
    {DId : Type} [DecidableEq DId]
    (h : GovernanceHealth DId) (d : DId) (restoreMcp : Bool)
    (hRevoked : h.cedarGrantLive = false) :
    (applyScopedHumanApproval h (some d) false restoreMcp).cedarGrantLive = false := by
  simp [applyScopedHumanApproval, hRevoked]

theorem resolving_defeater_never_restores_mutated_mcp
    {DId : Type} [DecidableEq DId]
    (h : GovernanceHealth DId) (d : DId) (restoreCedar : Bool)
    (hMutated : h.mcpManifestHealthy = false) :
    (applyScopedHumanApproval h (some d) restoreCedar false).mcpManifestHealthy = false := by
  simp [applyScopedHumanApproval, hMutated]

-- ===========================================================================
-- 5. Fused ASCENT Reconcile × Progressive Disclosure Semilattice
-- ===========================================================================

structure ObligationNodeState where
  unsatisfied : Bool
  blockedOnHuman : Bool
  hasDefeater : Bool
  declaredFloor : DisclosureDepth
  explicitFocus : Option DisclosureDepth
  explicitDrillDown : Option DisclosureDepth
  deriving DecidableEq, Repr

def optDepth (od : Option DisclosureDepth) : DisclosureDepth :=
  match od with
  | none => .L0_skeleton
  | some d => d

def fusedDisclosureDepth (st : ObligationNodeState) : DisclosureDepth :=
  let base := DisclosureDepth.L0_skeleton
  let d1 := if st.unsatisfied then maxDepth base st.declaredFloor else base
  let d2 := if st.blockedOnHuman || st.hasDefeater then maxDepth d1 .L3_fullRawSpan else d1
  let d3 := maxDepth d2 (optDepth st.explicitFocus)
  maxDepth d3 (optDepth st.explicitDrillDown)

theorem maxDepth_le_left (a b : DisclosureDepth) : a.rank ≤ (maxDepth a b).rank := by
  cases a <;> cases b <;> decide

theorem maxDepth_le_right (a b : DisclosureDepth) : b.rank ≤ (maxDepth a b).rank := by
  cases a <;> cases b <;> decide

theorem maxDepth_L3_right (a : DisclosureDepth) :
    maxDepth a .L3_fullRawSpan = .L3_fullRawSpan := by
  cases a <;> rfl

theorem maxDepth_L3_left (a : DisclosureDepth) :
    maxDepth .L3_fullRawSpan a = .L3_fullRawSpan := by
  cases a <;> rfl

theorem unsatisfied_obligation_respects_declared_floor (st : ObligationNodeState)
    (hUnsat : st.unsatisfied = true) :
    st.declaredFloor.rank ≤ (fusedDisclosureDepth st).rank := by
  unfold fusedDisclosureDepth
  simp only [hUnsat, ite_true]
  have h0 : st.declaredFloor.rank ≤ (maxDepth .L0_skeleton st.declaredFloor).rank :=
    maxDepth_le_right .L0_skeleton st.declaredFloor
  have h1 : (maxDepth .L0_skeleton st.declaredFloor).rank ≤
      (if st.blockedOnHuman || st.hasDefeater then
         maxDepth (maxDepth .L0_skeleton st.declaredFloor) .L3_fullRawSpan
       else maxDepth .L0_skeleton st.declaredFloor).rank := by
    cases (st.blockedOnHuman || st.hasDefeater)
    · exact Nat.le_refl _
    · exact maxDepth_le_left _ _
  have h2 := maxDepth_le_left
    (if st.blockedOnHuman || st.hasDefeater then
       maxDepth (maxDepth .L0_skeleton st.declaredFloor) .L3_fullRawSpan
     else maxDepth .L0_skeleton st.declaredFloor)
    (optDepth st.explicitFocus)
  have h3 := maxDepth_le_left
    (maxDepth
      (if st.blockedOnHuman || st.hasDefeater then
         maxDepth (maxDepth .L0_skeleton st.declaredFloor) .L3_fullRawSpan
       else maxDepth .L0_skeleton st.declaredFloor)
      (optDepth st.explicitFocus))
    (optDepth st.explicitDrillDown)
  exact Nat.le_trans h0 (Nat.le_trans h1 (Nat.le_trans h2 h3))

theorem blocked_or_defeated_obligation_forces_L3 (st : ObligationNodeState)
    (hBlocked : st.blockedOnHuman = true ∨ st.hasDefeater = true) :
    fusedDisclosureDepth st = .L3_fullRawSpan := by
  unfold fusedDisclosureDepth
  have hOr : (st.blockedOnHuman || st.hasDefeater) = true := by
    rcases hBlocked with hb | hd
    · simp [hb]
    · simp [hd]
  simp only [hOr, ite_true, maxDepth_L3_right, maxDepth_L3_left]

theorem discharged_unfocused_obligation_collapses_to_L0 (st : ObligationNodeState)
    (hDisch : st.unsatisfied = false)
    (hNotBlocked : st.blockedOnHuman = false)
    (hNoDef : st.hasDefeater = false)
    (hNoFocus : st.explicitFocus = none)
    (hNoDrill : st.explicitDrillDown = none) :
    fusedDisclosureDepth st = .L0_skeleton := by
  simp [fusedDisclosureDepth, optDepth, maxDepth, hDisch, hNotBlocked, hNoDef, hNoFocus, hNoDrill]

-- ===========================================================================
-- 6. Zero-Hardcoding Data-Driven Rule Implication Closure
-- ===========================================================================

inductive RuleDerived {RuleId : Type}
    (seed : RuleId → Prop) (impliesEdge : RuleId → RuleId → Prop) : RuleId → Prop where
  | base {r : RuleId} : seed r → RuleDerived seed impliesEdge r
  | step {a b : RuleId} :
      RuleDerived seed impliesEdge a →
      impliesEdge a b →
      RuleDerived seed impliesEdge b

theorem dataDriven_ruleImplies_monotone {RuleId : Type}
    (seed1 seed2 : RuleId → Prop) (edges1 edges2 : RuleId → RuleId → Prop)
    (hSeeds : ∀ r, seed1 r → seed2 r)
    (hEdges : ∀ a b, edges1 a b → edges2 a b)
    {r : RuleId}
    (hDer : RuleDerived seed1 edges1 r) :
    RuleDerived seed2 edges2 r := by
  induction hDer with
  | base hs => exact .base (hSeeds _ hs)
  | step _ hEdge ih => exact .step ih (hEdges _ _ hEdge)

end OrgContextObligationFusion
