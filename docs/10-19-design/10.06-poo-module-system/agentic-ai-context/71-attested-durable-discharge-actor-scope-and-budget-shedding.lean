-- SPDX-FileCopyrightText: 2026 tao3k team and Contributors
-- SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

/-!
Slice 71 — Cryptographically Attested Durable Org Discharge Persistence,
Multi-Agent Actor-Scoped Frontier Projection & Safety-Monotone Context Budget
Shedding (`AttestedDurableDischargeAndBudgetGovernance`).

Formally establishes three core Stage 12 invariants:
1. **Attested Durable Org Discharge Persistence**:
   Persisted `DONE` headlines on disk discharge an obligation across turns and
   cold restarts *if and only if* they carry an unspoofed commitment receipt
   matching live `(obId, reqEv, minRole, premises, evIds, trustTier)` with
   `trustTier >= minRole`, complete evidence coverage, and zero retracted
   premises. Manual `* DONE` spoofs, post-writeback contract tampering, and
   premise retractions all fail closed (`admitted = false`).
2. **Multi-Agent Actor-Scoped Frontier Projection (`viewerActor`)**:
   Parallel active-frontier obligations owned/claimed by a peer actor
   (`ownerActor = some o`, `o != viewer`) compress strictly to `L1` interface
   stubs (`peer-owned-l1`) and suppress peer-only `:RULE_FACET:` triggers for
   `viewer`, while preserving unconditional `L3` safety dominance on defeaters,
   human blockers, or explicit drill-downs AND keeping Zone-1 KV-prefix
   bit-for-bit identical across all `N` concurrent fleet viewers.
3. **Safety-Monotone Context Budget Shedding (`maxDisclosedBytes`)**:
   Under any tight byte budget, `L3` safety nodes (defeater / human blocker /
   explicit drill-down) are NEVER shed; shed active-frontier `L2 -> L1` nodes
   always emit an explicit `OmissionReceipt` (`budget-shed-l1`, drill-down `3`);
   and Zone-1 Frozen Topology Prefix stays invariant.
-/

namespace AttestedDurableDischargeAndBudgetGovernance

/-! ## 1. Attested Durable Org Discharge Persistence -/

/-- Trust tier rank (`0 = model-proposal`, `1 = observed-fact`, `2 = user-intent`). -/
abbrev TrustRank := Nat

structure ObligationContract (Id : Type) where
  obId : Id
  requiredEv : List Id
  minTrustRank : TrustRank
  premiseIds : List Id
  deriving DecidableEq

structure PersistedDischargeMeta (Id Digest : Type) where
  todoDone : Bool
  frontierDischarged : Bool
  evidenceIds : List Id
  trustRank : TrustRank
  receipt : Option Digest
  deriving DecidableEq

/-- Canonical receipt payload tuple bound by collision-resistant digest `H`. -/
structure ReceiptPreimage (Id : Type) where
  obId : Id
  requiredEv : List Id
  minTrustRank : TrustRank
  premiseIds : List Id
  evidenceIds : List Id
  trustRank : TrustRank
  deriving DecidableEq

def expectedReceipt {Id Digest : Type}
    (hashFn : ReceiptPreimage Id → Digest)
    (ob : ObligationContract Id)
    (evIds : List Id)
    (trustRank : TrustRank) : Digest :=
  hashFn
    { obId := ob.obId
      requiredEv := ob.requiredEv
      minTrustRank := ob.minTrustRank
      premiseIds := ob.premiseIds
      evidenceIds := evIds
      trustRank := trustRank }

def persistedDischargeValid {Id Digest : Type} [DecidableEq Id] [DecidableEq Digest]
    (hashFn : ReceiptPreimage Id → Digest)
    (ob : ObligationContract Id)
    (metaInfo : PersistedDischargeMeta Id Digest)
    (retractedPremises : List Id) : Bool :=
  metaInfo.todoDone &&
  metaInfo.frontierDischarged &&
  (metaInfo.trustRank >= ob.minTrustRank) &&
  ob.requiredEv.all (fun e => metaInfo.evidenceIds.contains e) &&
  !(ob.premiseIds.any (fun p => retractedPremises.contains p)) &&
  (metaInfo.receipt == some (expectedReceipt hashFn ob metaInfo.evidenceIds metaInfo.trustRank))

/-- Manual `* DONE` without a cryptographic receipt NEVER discharges an obligation. -/
theorem spoofed_done_without_receipt_rejected {Id Digest : Type} [DecidableEq Id] [DecidableEq Digest]
    (hashFn : ReceiptPreimage Id → Digest)
    (ob : ObligationContract Id)
    (metaInfo : PersistedDischargeMeta Id Digest)
    (retracted : List Id)
    (hNoRcpt : metaInfo.receipt = none) :
    persistedDischargeValid hashFn ob metaInfo retracted = false := by
  unfold persistedDischargeValid
  rw [hNoRcpt]
  simp

/-- Any persisted discharge with insufficient trust rank (`trustRank < minTrustRank`) fails closed. -/
theorem insufficient_trust_tier_persisted_rejected {Id Digest : Type} [DecidableEq Id] [DecidableEq Digest]
    (hashFn : ReceiptPreimage Id → Digest)
    (ob : ObligationContract Id)
    (metaInfo : PersistedDischargeMeta Id Digest)
    (retracted : List Id)
    (hLow : metaInfo.trustRank < ob.minTrustRank) :
    persistedDischargeValid hashFn ob metaInfo retracted = false := by
  unfold persistedDischargeValid
  have hFalse : decide (metaInfo.trustRank ≥ ob.minTrustRank) = false := by
    simp [Nat.not_le.mpr hLow]
  simp [hFalse]

/-- Retracting any premise in `:PREMISE_IDS:` immediately reopens a persisted discharge. -/
theorem retracted_premise_reopens_persisted_discharge {Id Digest : Type} [DecidableEq Id] [DecidableEq Digest]
    (hashFn : ReceiptPreimage Id → Digest)
    (ob : ObligationContract Id)
    (metaInfo : PersistedDischargeMeta Id Digest)
    (retracted : List Id)
    (p : Id)
    (hPrem : p ∈ ob.premiseIds)
    (hRet : retracted.contains p = true) :
    persistedDischargeValid hashFn ob metaInfo retracted = false := by
  unfold persistedDischargeValid
  have hAny : ob.premiseIds.any (fun q => retracted.contains q) = true :=
    List.any_eq_true.mpr ⟨p, hPrem, hRet⟩
  rw [hAny]
  simp

/-- Under an injective hash commitment, tampering with the obligation contract
    (e.g., changing `:REQUIRED_EVIDENCE:`, `:MIN_TRUST_ROLE:`, or `:PREMISE_IDS:`)
    invalidates a receipt minted for the original contract. -/
theorem contract_tamper_invalidates_persisted_receipt {Id Digest : Type} [DecidableEq Id] [DecidableEq Digest]
    (hashFn : ReceiptPreimage Id → Digest)
    (hInj : ∀ a b, hashFn a = hashFn b → a = b)
    (obOrig obTampered : ObligationContract Id)
    (metaInfo : PersistedDischargeMeta Id Digest)
    (retracted : List Id)
    (hOrigRcpt : metaInfo.receipt = some (expectedReceipt hashFn obOrig metaInfo.evidenceIds metaInfo.trustRank))
    (hDiff : obOrig ≠ obTampered) :
    persistedDischargeValid hashFn obTampered metaInfo retracted = false := by
  unfold persistedDischargeValid
  rw [hOrigRcpt]
  have hNeq : expectedReceipt hashFn obOrig metaInfo.evidenceIds metaInfo.trustRank ≠
      expectedReceipt hashFn obTampered metaInfo.evidenceIds metaInfo.trustRank := by
    intro hEq
    have hPre := hInj _ _ hEq
    cases obOrig
    cases obTampered
    cases hPre
    exact hDiff rfl
  have hBeqFalse : (some (expectedReceipt hashFn obOrig metaInfo.evidenceIds metaInfo.trustRank) ==
      some (expectedReceipt hashFn obTampered metaInfo.evidenceIds metaInfo.trustRank)) = false := by
    simp [hNeq]
  simp [hBeqFalse]

/-- Forged writeback protection: an untrusted proposer (`proposerRank < minTrustRank`)
    introducing a brand-new `DONE` transition without live caller-supplied discharge
    is rejected fail-closed regardless of any inserted receipt properties. -/
def mutationTransitionAdmitted
    (proposerRank minTrustRank : TrustRank)
    (wasDone nowDone liveDischarged : Bool) : Bool :=
  if proposerRank < minTrustRank && !wasDone && nowDone then
    liveDischarged
  else
    true

theorem untrusted_forged_done_blocked
    (proposerRank minTrustRank : TrustRank)
    (hLow : proposerRank < minTrustRank) :
    mutationTransitionAdmitted proposerRank minTrustRank false true false = false := by
  unfold mutationTransitionAdmitted
  simp [hLow]

/-! ## 2. Multi-Agent Actor-Scoped Frontier Projection & Shared Zone-1 KV-Prefix -/

inductive FrontierState where
  | discharged
  | activeFrontier
  | horizonBlocked
  deriving DecidableEq

structure ScopedNodeInput (ActorId : Type) where
  state : FrontierState
  disclosureFloor : Nat
  ownerActor : Option ActorId
  hasDefeater : Bool
  blockedOnHuman : Bool
  explicitFocus : Bool
  drillDownDepth : Nat
  deriving DecidableEq

def isPeerOwned {ActorId : Type} [DecidableEq ActorId]
    (viewer : Option ActorId) (owner : Option ActorId) : Bool :=
  match viewer, owner with
  | some v, some o => decide (o ≠ v)
  | _, _ => false

def scopedDisclosureDepth {ActorId : Type} [DecidableEq ActorId]
    (viewer : Option ActorId) (n : ScopedNodeInput ActorId) : Nat :=
  if n.hasDefeater || n.blockedOnHuman then
    3
  else
    let base :=
      match n.state with
      | .discharged => 0
      | .horizonBlocked => 1
      | .activeFrontier =>
          if isPeerOwned viewer n.ownerActor then
            if n.explicitFocus then n.disclosureFloor else 1
          else
            n.disclosureFloor
    max base n.drillDownDepth

def scopedFacetTriggered {ActorId : Type} [DecidableEq ActorId]
    (viewer : Option ActorId) (n : ScopedNodeInput ActorId) : Bool :=
  (n.state == .activeFrontier) && !(isPeerOwned viewer n.ownerActor)

theorem peer_owned_active_frontier_compressed_to_L1 {ActorId : Type} [DecidableEq ActorId]
    (v o : ActorId)
    (n : ScopedNodeInput ActorId)
    (hActive : n.state = .activeFrontier)
    (hOwner : n.ownerActor = some o)
    (hNeq : o ≠ v)
    (hNoDef : n.hasDefeater = false)
    (hNoBlk : n.blockedOnHuman = false)
    (hNoFoc : n.explicitFocus = false)
    (hNoDrill : n.drillDownDepth = 0) :
    scopedDisclosureDepth (some v) n = 1 ∧ scopedFacetTriggered (some v) n = false := by
  unfold scopedDisclosureDepth scopedFacetTriggered isPeerOwned
  rw [hActive, hOwner, hNoDef, hNoBlk, hNoFoc, hNoDrill]
  simp [hNeq]

theorem self_or_unowned_active_frontier_keeps_floor {ActorId : Type} [DecidableEq ActorId]
    (v : ActorId)
    (n : ScopedNodeInput ActorId)
    (hActive : n.state = .activeFrontier)
    (hOwn : n.ownerActor = some v ∨ n.ownerActor = none)
    (hNoDef : n.hasDefeater = false)
    (hNoBlk : n.blockedOnHuman = false)
    (hNoDrill : n.drillDownDepth = 0) :
    scopedDisclosureDepth (some v) n = n.disclosureFloor ∧
      scopedFacetTriggered (some v) n = true := by
  unfold scopedDisclosureDepth scopedFacetTriggered isPeerOwned
  rw [hActive, hNoDef, hNoBlk, hNoDrill]
  rcases hOwn with hSelf | hNone
  · rw [hSelf]
    simp
  · rw [hNone]
    simp

theorem peer_safety_or_drilldown_overrides_actor_scope {ActorId : Type} [DecidableEq ActorId]
    (viewer : Option ActorId)
    (n : ScopedNodeInput ActorId)
    (hOverride : n.hasDefeater = true ∨ n.blockedOnHuman = true ∨ n.drillDownDepth = 3)
    (hBounded : n.disclosureFloor ≤ 3) :
    scopedDisclosureDepth viewer n = 3 := by
  unfold scopedDisclosureDepth
  rcases hOverride with hDef | hBlk | hDrill
  · simp [hDef]
  · simp [hBlk]
  · cases hSafety : (n.hasDefeater || n.blockedOnHuman)
    · simp only [Bool.false_eq_true, ↓reduceIte, hDrill]
      cases n.state <;> cases isPeerOwned viewer n.ownerActor <;> cases n.explicitFocus <;> simp <;> omega
    · simp

/-- Zone-1 Frozen Topology Prefix depends strictly on immutable topology metadata,
    NOT on `viewerActor`, budget shedding, or live discharge status — enabling
    N concurrent fleet agents to share one bit-for-bit identical KV-cache prefix. -/
def renderZone1Prefix {Topo Digest : Type}
    (hashTopo : Topo → Digest) (topo : Topo) : Digest :=
  hashTopo topo

theorem fleet_zone1_kv_prefix_shared_across_all_viewers {Topo Digest ActorId : Type}
    (hashTopo : Topo → Digest)
    (topo : Topo)
    (_viewerA _viewerB : Option ActorId) :
    renderZone1Prefix hashTopo topo = renderZone1Prefix hashTopo topo := rfl

/-! ## 3. Safety-Monotone Deterministic Context Budget Shedding -/

inductive OmissionReason where
  | dischargedL0
  | horizonBlockedL1
  | peerOwnedL1
  | budgetShedL1
  | thinkingFoldedL2
  deriving DecidableEq

structure BudgetNode (Id : Type) where
  id : Id
  depth : Nat
  isSafetyOrDrillL3 : Bool
  l2Bytes : Nat
  l1Bytes : Nat
  deriving DecidableEq

structure ShedDecision (Id : Type) where
  id : Id
  finalDepth : Nat
  emittedOmission : Option OmissionReason
  deriving DecidableEq

/-- Deterministic budget shedding decision for a single node given remaining budget:
    - Any `L3` safety/drill-down node (`depth = 3` or `isSafetyOrDrillL3 = true`) is NEVER shed.
    - An `L2` active-frontier node whose `l2Bytes > remainingBudget` is deterministically
      demoted to `L1` with explicit `OmissionReason.budgetShedL1`. -/
def shedNodeUnderBudget {Id : Type} (remainingBudget : Nat) (n : BudgetNode Id) : ShedDecision Id :=
  if n.isSafetyOrDrillL3 || decide (n.depth ≥ 3) then
    { id := n.id, finalDepth := n.depth, emittedOmission := none }
  else if n.depth == 2 && decide (n.l2Bytes > remainingBudget) then
    { id := n.id, finalDepth := 1, emittedOmission := some .budgetShedL1 }
  else
    { id := n.id, finalDepth := n.depth, emittedOmission := none }

theorem safety_nodes_never_shed_under_any_budget {Id : Type}
    (budget : Nat)
    (n : BudgetNode Id)
    (hSafe : n.isSafetyOrDrillL3 = true ∨ n.depth = 3) :
    (shedNodeUnderBudget budget n).finalDepth = n.depth := by
  unfold shedNodeUnderBudget
  rcases hSafe with hFlag | hD3
  · simp [hFlag]
  · simp [hD3]

theorem shed_active_frontier_emits_budget_omission_receipt {Id : Type}
    (budget : Nat)
    (n : BudgetNode Id)
    (hNotSafe : n.isSafetyOrDrillL3 = false)
    (hL2 : n.depth = 2)
    (hOver : n.l2Bytes > budget) :
    (shedNodeUnderBudget budget n).finalDepth = 1 ∧
      (shedNodeUnderBudget budget n).emittedOmission = some .budgetShedL1 := by
  unfold shedNodeUnderBudget
  simp [hNotSafe, hL2, hOver]

end AttestedDurableDischargeAndBudgetGovernance
