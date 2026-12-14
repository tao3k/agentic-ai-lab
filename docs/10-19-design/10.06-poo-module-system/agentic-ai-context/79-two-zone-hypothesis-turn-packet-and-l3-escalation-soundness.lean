-- SPDX-FileCopyrightText: 2026 tao3k team and Contributors
-- SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

import «72-consumer-local-imported-attestation-and-turn-packet-soundness»
import «78-journal-projected-hypothesis-closure-and-discriminator-soundness»

/-!
Slice 79 — Two-Zone KV-Prefix-Stable Hypothesis Turn Packet & Selective Zone-2 L3 Escalation
(`TwoZoneHypothesisTurnPacketAndL3Escalation`).

Formally proves the Stage 20 / Direction B invariants connecting Slice 72's
Two-Zone KV-Prefix-Stable `TwoZoneTurnPacket` with Slice 78's SQLite WAL
journal-projected competing-hypothesis closure and read-only discriminator ranking:

1. **Zone-1 KV-Prefix Zero-Drift Invariance**:
   Appending or updating WAL bitemporal mutations, reopening evidence lineages,
   escalating invalidated hypotheses to Zone-2 `L3`, drilling down hypotheses, or
   recomputing read-only discriminators leaves `zone1PrefixText` (and therefore
   its cryptographic SHA-256 digest `zone1_prefix_digest`) **bit-for-bit identical**
   to the frozen topology prefix of the base `TwoZoneTurnPacket`.
2. **Selective Zone-2 `L3` Escalation & Closed-Subgraph Isolation**:
   - When an in-cone WAL mutation invalidates a sealed evidence node supporting
     hypothesis `h` (directly or transitively), `h` deterministically escalates
     to Zone-2 `L3` with its stale lineage evidence refs surfaced and is NEVER
     omitted (`omittedAtL1 = false`).
   - Conversely, a clean surviving hypothesis whose support subgraph is closed
     and disjoint from foreign WAL mutations (and not contradicted or explicitly
     drilled) stays compact at Zone-2 `L1` (`staleSupportRefs = []`,
     `omittedAtL1 = true`) with an exact omission receipt for lossless drill-down.
3. **Competing-Hypothesis Preservation & Omission Exactness**:
   Every competing hypothesis is preserved 1-to-1 as a Zone-2 card (never
   collapsed to a single favored attack path), and `omittedHypothesisIds` matches
   the exact set of `L1`-folded hypotheses.
4. **Zone-2 Read-Discriminator Purity, Heuristic Invariance & Zero Authority**:
   Zone 2 surfaces ONLY clean, safe, discriminating `.readDiscriminator` branches
   (never `.destructiveRemediation`), is bit-for-bit invariant under
   `missingClaimCount` and `modelFitScore` perturbations across all hypotheses,
   and carries unconditional zero execution authority (`NonAuthoritative`,
   `actionAuthorized = false`).
-/

namespace TwoZoneHypothesisTurnPacketAndL3Escalation

open ConsumerLocalImportedAttestationAndTurnPacket
open CompetingHypothesesBranchMatrixAndLineage
open JournalProjectedHypothesisClosureAndDiscriminator

/-! ## Part 1: Selective Zone-2 Hypothesis Disclosure Levels & Cards -/

inductive HypothesisDisclosureLevel where
  | L1  -- Compact surviving summary + lossless omission receipt
  | L2  -- Contested / open contradictions without stale lineage
  | L3  -- Full lineage-invalidation / defeater escalation or explicit drill-down
  deriving DecidableEq, Repr

/-- Deterministic progressive disclosure level for a competing hypothesis in Zone 2.
    Depends ONLY on lineage invalidation, contradictions, and explicit caller
    drill-down — NEVER on `missingClaimCount` or `modelFitScore`. -/
def hypothesisDisclosureLevel {HId EId QId : Type} [DecidableEq HId]
    (lineageInvalid : EId → Bool)
    (drillDownIds : List HId)
    (h : CompetingHypothesis HId EId QId) : HypothesisDisclosureLevel :=
  if h.supportRefs.any lineageInvalid || drillDownIds.contains h.id then
    .L3
  else if !h.contradictionRefs.isEmpty then
    .L2
  else
    .L1

structure Zone2HypothesisCard (HId EId QId : Type) where
  hypothesisId : HId
  disclosureLevel : HypothesisDisclosureLevel
  staleSupportRefs : List EId
  surfacedContradictionRefs : List EId
  surfacedQuestionIds : List QId
  omittedAtL1 : Bool
  authority : NonAuthorityReceipt
  deriving DecidableEq

/-- Projects one competing hypothesis into a bounded Zone-2 card.
    - At `L1`: omits contradiction/question prose behind an exact omission receipt.
    - At `L2`: surfaces contradictions and open questions.
    - At `L3`: surfaces stale lineage support refs, contradictions, and open questions. -/
def projectHypothesisCard {HId EId QId : Type} [DecidableEq HId]
    (lineageInvalid : EId → Bool)
    (drillDownIds : List HId)
    (h : CompetingHypothesis HId EId QId) : Zone2HypothesisCard HId EId QId :=
  let lvl := hypothesisDisclosureLevel lineageInvalid drillDownIds h
  let stale := h.supportRefs.filter lineageInvalid
  match lvl with
  | .L1 =>
    { hypothesisId := h.id
      disclosureLevel := .L1
      staleSupportRefs := []
      surfacedContradictionRefs := []
      surfacedQuestionIds := []
      omittedAtL1 := true
      authority := zeroAuthorityReceipt }
  | .L2 =>
    { hypothesisId := h.id
      disclosureLevel := .L2
      staleSupportRefs := []
      surfacedContradictionRefs := h.contradictionRefs
      surfacedQuestionIds := h.openQuestions
      omittedAtL1 := false
      authority := zeroAuthorityReceipt }
  | .L3 =>
    { hypothesisId := h.id
      disclosureLevel := .L3
      staleSupportRefs := stale
      surfacedContradictionRefs := h.contradictionRefs
      surfacedQuestionIds := h.openQuestions
      omittedAtL1 := false
      authority := zeroAuthorityReceipt }

structure TwoZoneHypothesisTurnPacket (HId EId QId BId : Type) where
  zone1PrefixText : String
  zone2BaseFrontierText : String
  zone2HypothesisText : String
  hypothesisCards : List (Zone2HypothesisCard HId EId QId)
  omittedHypothesisIds : List HId
  readDiscriminators : List (ReadDiscriminatorCandidate BId)
  favoredPathCollapsed : Bool
  authority : NonAuthorityReceipt
  actionAuthorized : Bool
  deriving DecidableEq

/-- Pure two-zone packet composer:
    - Zone 1 (`zone1PrefixText`) is inherited verbatim from `basePacket` with ZERO
      dependence on WAL mutations, evidence seals, hypotheses, drill-downs, or branches.
    - Zone 2 carries the selective `L1`/`L2`/`L3` hypothesis cards, exact `L1` omission
      receipt, and clean ranked read-only discriminators. -/
def buildTwoZoneHypothesisTurnPacket
    {BId HId EId QId Obs SId MId : Type}
    [DecidableEq EId] [DecidableEq HId] [DecidableEq Obs] [DecidableEq SId]
    (basePacket : TwoZoneTurnPacket)
    (renderZone2 : List (Zone2HypothesisCard HId EId QId) →
      List (ReadDiscriminatorCandidate BId) → String)
    (sealOf : EId → EvidenceSeal EId SId)
    (query : BitemporalCoord)
    (muts : List (JournalMutation SId MId))
    (nodes : List (EvidenceNode EId))
    (fuel : Nat)
    (claimsExhaustive : Bool)
    (costOf pairCountOf : BId → Nat)
    (drillDownIds : List HId)
    (branches : List (BoundedBranchProposal BId HId EId Obs))
    (hypotheses : List (CompetingHypothesis HId EId QId)) :
    TwoZoneHypothesisTurnPacket HId EId QId BId :=
  let projected := projectEvidenceNodes sealOf query muts nodes
  let linInv := isLineageInvalidB fuel projected
  let strongL := fun e => isStrongLiveB fuel projected e
  let cards := hypotheses.map (projectHypothesisCard linInv drillDownIds)
  let omitted := cards.filterMap (fun c => if c.omittedAtL1 then some c.hypothesisId else none)
  let disc := rankReadDiscriminators linInv strongL claimsExhaustive costOf pairCountOf branches hypotheses
  { zone1PrefixText := basePacket.zone1PrefixText
    zone2BaseFrontierText := basePacket.zone2FrontierText
    zone2HypothesisText := renderZone2 cards disc
    hypothesisCards := cards
    omittedHypothesisIds := omitted
    readDiscriminators := disc
    favoredPathCollapsed := false
    authority := zeroAuthorityReceipt
    actionAuthorized := false }

/-! ## Part 2: Zone-1 KV-Prefix Zero-Drift Invariance -/

/-- Zone-1 KV-Prefix Zero-Drift Invariance:
    Any change to WAL mutations, bitemporal query coordinates, evidence nodes,
    drill-down selections, competing hypotheses, or branch proposals leaves
    `zone1PrefixText` bit-for-bit identical to `basePacket.zone1PrefixText`. -/
theorem hypothesis_turn_packet_preserves_zone1_kv_prefix
    {BId HId EId QId Obs SId MId : Type}
    [DecidableEq EId] [DecidableEq HId] [DecidableEq Obs] [DecidableEq SId]
    (basePacket : TwoZoneTurnPacket)
    (renderZone2 : List (Zone2HypothesisCard HId EId QId) →
      List (ReadDiscriminatorCandidate BId) → String)
    (sealOf1 sealOf2 : EId → EvidenceSeal EId SId)
    (q1 q2 : BitemporalCoord)
    (muts1 muts2 : List (JournalMutation SId MId))
    (nodes1 nodes2 : List (EvidenceNode EId))
    (fuel1 fuel2 : Nat)
    (ce1 ce2 : Bool)
    (cost1 cost2 pair1 pair2 : BId → Nat)
    (drill1 drill2 : List HId)
    (branches1 branches2 : List (BoundedBranchProposal BId HId EId Obs))
    (hyps1 hyps2 : List (CompetingHypothesis HId EId QId)) :
    (buildTwoZoneHypothesisTurnPacket basePacket renderZone2 sealOf1 q1 muts1 nodes1
      fuel1 ce1 cost1 pair1 drill1 branches1 hyps1).zone1PrefixText =
    (buildTwoZoneHypothesisTurnPacket basePacket renderZone2 sealOf2 q2 muts2 nodes2
      fuel2 ce2 cost2 pair2 drill2 branches2 hyps2).zone1PrefixText := rfl

/-! ## Part 3: Selective Zone-2 L3 Escalation & Closed-Subgraph Isolation -/

/-- When any supporting evidence node of hypothesis `h` is lineage-invalid,
    `h` deterministically escalates to Zone-2 `L3`, is NOT omitted at `L1`,
    and surfaces that invalid evidence ID in `staleSupportRefs`. -/
theorem invalidated_support_escalates_hypothesis_to_L3
    {HId EId QId : Type} [DecidableEq HId]
    (lineageInvalid : EId → Bool)
    (drillDownIds : List HId)
    (h : CompetingHypothesis HId EId QId)
    (eid : EId)
    (hSup : eid ∈ h.supportRefs)
    (hInv : lineageInvalid eid = true) :
    let card := projectHypothesisCard lineageInvalid drillDownIds h
    card.disclosureLevel = .L3 ∧
    card.omittedAtL1 = false ∧
    eid ∈ card.staleSupportRefs := by
  intro card
  have hAny : h.supportRefs.any lineageInvalid = true :=
    List.any_eq_true.mpr ⟨eid, hSup, hInv⟩
  have hLvl : hypothesisDisclosureLevel lineageInvalid drillDownIds h = .L3 := by
    unfold hypothesisDisclosureLevel
    simp [hAny]
  have hMemFilter : eid ∈ h.supportRefs.filter lineageInvalid :=
    List.mem_filter.mpr ⟨hSup, hInv⟩
  show (projectHypothesisCard lineageInvalid drillDownIds h).disclosureLevel = .L3 ∧
       (projectHypothesisCard lineageInvalid drillDownIds h).omittedAtL1 = false ∧
       eid ∈ (projectHypothesisCard lineageInvalid drillDownIds h).staleSupportRefs
  unfold projectHypothesisCard
  simp [hLvl, hMemFilter]

/-- Directly connects an in-cone WAL bitemporal mutation to Zone-2 `L3` escalation:
    if a WAL mutation lies in the bitemporal cone of sealed evidence `eid` (which
    is a live node in `nodes` supporting hypothesis `h`), then with `fuel + 1`
    the projected Zone-2 card for `h` escalates to `.L3` and surfaces `eid`. -/
theorem in_cone_wal_mutation_escalates_hypothesis_to_L3
    {HId EId QId SId MId : Type}
    [DecidableEq EId] [DecidableEq HId] [DecidableEq SId]
    (sealOf : EId → EvidenceSeal EId SId)
    (query : BitemporalCoord)
    (muts : List (JournalMutation SId MId))
    (nodes : List (EvidenceNode EId))
    (fuel : Nat)
    (drillDownIds : List HId)
    (h : CompetingHypothesis HId EId QId)
    (eid : EId)
    (node : EvidenceNode EId)
    (m : JournalMutation SId MId)
    (hSup : eid ∈ h.supportRefs)
    (hLookup : lookupEvidence nodes eid = some node)
    (hMemMut : m ∈ muts)
    (hSubj : m.subject = (sealOf eid).subject)
    (hCone : mutationInvalidatesConeB (sealOf eid).sealed query m.coord = true) :
    let projected := projectEvidenceNodes sealOf query muts nodes
    let linInv := isLineageInvalidB (fuel + 1) projected
    let card := projectHypothesisCard linInv drillDownIds h
    card.disclosureLevel = .L3 ∧
    card.omittedAtL1 = false ∧
    eid ∈ card.staleSupportRefs := by
  intro projected linInv card
  have hDirty : evidenceConeDirtyB sealOf query muts eid = true :=
    in_cone_mutation_dirties_evidence sealOf query muts eid m hMemMut hSubj hCone
  have hProjLookup :
      lookupEvidence projected eid = some (projectEvidenceNode sealOf query muts node) := by
    rw [lookupEvidence_projectEvidenceNodes, hLookup]
    rfl
  have hNodeId : node.id = eid := lookupEvidence_id_eq nodes eid node hLookup
  have hDirTrue : isDirectlyInvalidB projected eid = true := by
    unfold isDirectlyInvalidB
    rw [hProjLookup]
    unfold projectEvidenceNode
    simp [hNodeId, hDirty]
  have hLinTrue : linInv eid = true := by
    unfold linInv isLineageInvalidB
    simp [hDirTrue]
  exact invalidated_support_escalates_hypothesis_to_L3 linInv drillDownIds h eid hSup hLinTrue

/-- Helper: in a premise-closed subgraph whose nodes are all untouched by `muts`,
    `isLineageInvalidB` agrees before and after journal projection. -/
theorem closed_subgraph_preserves_isLineageInvalidB
    {EId SId MId : Type} [DecidableEq EId] [DecidableEq SId]
    (sealOf : EId → EvidenceSeal EId SId)
    (query : BitemporalCoord)
    (muts : List (JournalMutation SId MId))
    (nodes : List (EvidenceNode EId))
    (sub : EId → Prop)
    (hClosed : ∀ e node d, sub e → lookupEvidence nodes e = some node → d ∈ node.premises → sub d)
    (hClean : ∀ e, sub e → evidenceConeDirtyB sealOf query muts e = false) :
    ∀ fuel e, sub e →
      isLineageInvalidB fuel (projectEvidenceNodes sealOf query muts nodes) e =
      isLineageInvalidB fuel nodes e := by
  have hDirEq : ∀ e, sub e →
      isDirectlyInvalidB (projectEvidenceNodes sealOf query muts nodes) e =
      isDirectlyInvalidB nodes e := by
    intro e hSub
    unfold isDirectlyInvalidB
    rw [lookupEvidence_projectEvidenceNodes]
    cases hLk : lookupEvidence nodes e with
    | none => rfl
    | some node =>
      have hNodeId : node.id = e := lookupEvidence_id_eq nodes e node hLk
      have hDirtyFalse : evidenceConeDirtyB sealOf query muts node.id = false := by
        rw [hNodeId]
        exact hClean e hSub
      simp [projectEvidenceNode, hDirtyFalse]
  intro fuel
  induction fuel with
  | zero =>
    intro e hSub
    exact hDirEq e hSub
  | succ k ih =>
    intro e hSub
    unfold isLineageInvalidB
    rw [hDirEq e hSub]
    cases isDirectlyInvalidB nodes e with
    | true => rfl
    | false =>
      simp only [Bool.false_eq_true, ↓reduceIte]
      rw [lookupEvidence_projectEvidenceNodes]
      cases hLk : lookupEvidence nodes e with
      | none => rfl
      | some node =>
        simp only [Option.map_some, projectEvidenceNode_premises]
        apply Bool.eq_iff_iff.mpr
        simp only [List.any_eq_true]
        constructor
        · rintro ⟨d, hDep, hTrue⟩
          exact ⟨d, hDep, by rw [← ih d (hClosed e node d hSub hLk hDep)]; exact hTrue⟩
        · rintro ⟨d, hDep, hTrue⟩
          exact ⟨d, hDep, by rw [ih d (hClosed e node d hSub hLk hDep)]; exact hTrue⟩

/-- Selective Zone-2 Isolation:
    A clean surviving hypothesis (no contradictions, not explicitly drilled)
    whose support subgraph is premise-closed and untouched by foreign WAL mutations
    remains compact at Zone-2 `L1` (`staleSupportRefs = []`, `omittedAtL1 = true`)
    even while foreign WAL mutations escalate another hypothesis to `L3`. -/
theorem disjoint_clean_hypothesis_stays_L1_under_foreign_wal_mutations
    {HId EId QId SId MId : Type}
    [DecidableEq EId] [DecidableEq HId] [DecidableEq SId]
    (sealOf : EId → EvidenceSeal EId SId)
    (query : BitemporalCoord)
    (muts : List (JournalMutation SId MId))
    (nodes : List (EvidenceNode EId))
    (fuel : Nat)
    (drillDownIds : List HId)
    (h : CompetingHypothesis HId EId QId)
    (sub : EId → Prop)
    (hClosed : ∀ e node d, sub e → lookupEvidence nodes e = some node → d ∈ node.premises → sub d)
    (hClean : ∀ e, sub e → evidenceConeDirtyB sealOf query muts e = false)
    (hSupInSub : ∀ e ∈ h.supportRefs, sub e)
    (hInitiallyValid : ∀ e ∈ h.supportRefs, isLineageInvalidB fuel nodes e = false)
    (hNoContra : h.contradictionRefs = [])
    (hNotDrilled : drillDownIds.contains h.id = false) :
    let projected := projectEvidenceNodes sealOf query muts nodes
    let linInv := isLineageInvalidB fuel projected
    let card := projectHypothesisCard linInv drillDownIds h
    card.disclosureLevel = .L1 ∧
    card.omittedAtL1 = true ∧
    card.staleSupportRefs = [] := by
  intro projected linInv card
  have hAnyFalse : h.supportRefs.any linInv = false := by
    apply List.any_eq_false.mpr
    intro e hMem
    have hEq := closed_subgraph_preserves_isLineageInvalidB
      sealOf query muts nodes sub hClosed hClean fuel e (hSupInSub e hMem)
    have hFalse : linInv e = false := by
      simpa [linInv, projected, hEq] using hInitiallyValid e hMem
    simp [hFalse]
  have hLvl : hypothesisDisclosureLevel linInv drillDownIds h = .L1 := by
    unfold hypothesisDisclosureLevel
    rw [hAnyFalse, hNotDrilled, hNoContra]
    rfl
  show (projectHypothesisCard linInv drillDownIds h).disclosureLevel = .L1 ∧
       (projectHypothesisCard linInv drillDownIds h).omittedAtL1 = true ∧
       (projectHypothesisCard linInv drillDownIds h).staleSupportRefs = []
  unfold projectHypothesisCard
  simp [hLvl]

/-! ## Part 4: Competing-Hypothesis Preservation, Omission Exactness & Heuristic Invariance -/

theorem every_competing_hypothesis_preserved_in_zone2
    {BId HId EId QId Obs SId MId : Type}
    [DecidableEq EId] [DecidableEq HId] [DecidableEq Obs] [DecidableEq SId]
    (basePacket : TwoZoneTurnPacket)
    (renderZone2 : List (Zone2HypothesisCard HId EId QId) →
      List (ReadDiscriminatorCandidate BId) → String)
    (sealOf : EId → EvidenceSeal EId SId)
    (query : BitemporalCoord)
    (muts : List (JournalMutation SId MId))
    (nodes : List (EvidenceNode EId))
    (fuel : Nat)
    (claimsExhaustive : Bool)
    (costOf pairCountOf : BId → Nat)
    (drillDownIds : List HId)
    (branches : List (BoundedBranchProposal BId HId EId Obs))
    (hypotheses : List (CompetingHypothesis HId EId QId)) :
    let pkt := buildTwoZoneHypothesisTurnPacket basePacket renderZone2 sealOf query muts nodes
      fuel claimsExhaustive costOf pairCountOf drillDownIds branches hypotheses
    pkt.hypothesisCards.length = hypotheses.length ∧
    pkt.hypothesisCards.map (·.hypothesisId) = hypotheses.map (·.id) ∧
    pkt.favoredPathCollapsed = false := by
  intro pkt
  refine ⟨by simp [pkt, buildTwoZoneHypothesisTurnPacket], ?_, rfl⟩
  simp only [pkt, buildTwoZoneHypothesisTurnPacket, List.map_map]
  apply List.map_congr_left
  intro h _
  dsimp only [Function.comp_apply]
  unfold projectHypothesisCard
  cases hypothesisDisclosureLevel
      (isLineageInvalidB fuel (projectEvidenceNodes sealOf query muts nodes))
      drillDownIds h <;> rfl

/-- Exactness of the Zone-2 hypothesis omission receipt:
    an ID appears in `omittedHypothesisIds` if and only if its projected card
    was folded at `L1` (`omittedAtL1 = true`). -/
theorem omission_receipt_exact_for_L1_cards
    {BId HId EId QId Obs SId MId : Type}
    [DecidableEq EId] [DecidableEq HId] [DecidableEq Obs] [DecidableEq SId]
    (basePacket : TwoZoneTurnPacket)
    (renderZone2 : List (Zone2HypothesisCard HId EId QId) →
      List (ReadDiscriminatorCandidate BId) → String)
    (sealOf : EId → EvidenceSeal EId SId)
    (query : BitemporalCoord)
    (muts : List (JournalMutation SId MId))
    (nodes : List (EvidenceNode EId))
    (fuel : Nat)
    (claimsExhaustive : Bool)
    (costOf pairCountOf : BId → Nat)
    (drillDownIds : List HId)
    (branches : List (BoundedBranchProposal BId HId EId Obs))
    (hypotheses : List (CompetingHypothesis HId EId QId))
    (hid : HId) :
    let pkt := buildTwoZoneHypothesisTurnPacket basePacket renderZone2 sealOf query muts nodes
      fuel claimsExhaustive costOf pairCountOf drillDownIds branches hypotheses
    hid ∈ pkt.omittedHypothesisIds ↔
      ∃ c ∈ pkt.hypothesisCards, c.hypothesisId = hid ∧ c.omittedAtL1 = true := by
  intro pkt
  simp only [pkt, buildTwoZoneHypothesisTurnPacket, List.mem_filterMap]
  constructor
  · rintro ⟨c, hcMem, hcSome⟩
    by_cases hOm : c.omittedAtL1 = true
    · simp only [hOm, ↓reduceIte, Option.some.injEq] at hcSome
      exact ⟨c, hcMem, hcSome, hOm⟩
    · simp [hOm] at hcSome
  · rintro ⟨c, hcMem, hcId, hcOm⟩
    exact ⟨c, hcMem, by simp [hcOm, hcId]⟩

theorem projectHypothesisCard_heuristic_invariance
    {HId EId QId : Type} [DecidableEq HId]
    (lineageInvalid : EId → Bool)
    (drillDownIds : List HId)
    (newMissing newFit : HId → Nat)
    (h : CompetingHypothesis HId EId QId) :
    projectHypothesisCard lineageInvalid drillDownIds
      (perturbHeuristics newMissing newFit h) =
    projectHypothesisCard lineageInvalid drillDownIds h := by
  unfold projectHypothesisCard hypothesisDisclosureLevel perturbHeuristics
  rfl

/-- Heuristic Invariance for the entire Two-Zone Hypothesis Turn Packet:
    Perturbing `missingClaimCount` and `modelFitScore` across every competing
    hypothesis yields the **bit-for-bit identical** `TwoZoneHypothesisTurnPacket`
    (Zone 1 prefix, Zone 2 text, cards, omission receipt, and read discriminators). -/
theorem zone2_hypothesis_turn_packet_heuristic_invariance
    {BId HId EId QId Obs SId MId : Type}
    [DecidableEq EId] [DecidableEq HId] [DecidableEq Obs] [DecidableEq SId]
    (basePacket : TwoZoneTurnPacket)
    (renderZone2 : List (Zone2HypothesisCard HId EId QId) →
      List (ReadDiscriminatorCandidate BId) → String)
    (sealOf : EId → EvidenceSeal EId SId)
    (query : BitemporalCoord)
    (muts : List (JournalMutation SId MId))
    (nodes : List (EvidenceNode EId))
    (fuel : Nat)
    (claimsExhaustive : Bool)
    (costOf pairCountOf : BId → Nat)
    (drillDownIds : List HId)
    (newMissing newFit : HId → Nat)
    (branches : List (BoundedBranchProposal BId HId EId Obs))
    (hypotheses : List (CompetingHypothesis HId EId QId)) :
    buildTwoZoneHypothesisTurnPacket basePacket renderZone2 sealOf query muts nodes
      fuel claimsExhaustive costOf pairCountOf drillDownIds branches
      (hypotheses.map (perturbHeuristics newMissing newFit)) =
    buildTwoZoneHypothesisTurnPacket basePacket renderZone2 sealOf query muts nodes
      fuel claimsExhaustive costOf pairCountOf drillDownIds branches hypotheses := by
  unfold buildTwoZoneHypothesisTurnPacket
  have hCards :
      (hypotheses.map (perturbHeuristics newMissing newFit)).map
        (projectHypothesisCard
          (isLineageInvalidB fuel (projectEvidenceNodes sealOf query muts nodes))
          drillDownIds) =
      hypotheses.map
        (projectHypothesisCard
          (isLineageInvalidB fuel (projectEvidenceNodes sealOf query muts nodes))
          drillDownIds) := by
    rw [List.map_map]
    apply List.map_congr_left
    intro h _
    exact projectHypothesisCard_heuristic_invariance _ _ newMissing newFit h
  have hDisc := read_discriminator_ranking_heuristic_invariance
    (isLineageInvalidB fuel (projectEvidenceNodes sealOf query muts nodes))
    (fun e => isStrongLiveB fuel (projectEvidenceNodes sealOf query muts nodes) e)
    claimsExhaustive costOf pairCountOf newMissing newFit branches hypotheses
  simp only [hCards, hDisc]

/-! ## Part 5: Unconditional Non-Authority & Master Composed Soundness -/

theorem two_zone_hypothesis_turn_packet_non_authoritative
    {BId HId EId QId Obs SId MId : Type}
    [DecidableEq EId] [DecidableEq HId] [DecidableEq Obs] [DecidableEq SId]
    (basePacket : TwoZoneTurnPacket)
    (renderZone2 : List (Zone2HypothesisCard HId EId QId) →
      List (ReadDiscriminatorCandidate BId) → String)
    (sealOf : EId → EvidenceSeal EId SId)
    (query : BitemporalCoord)
    (muts : List (JournalMutation SId MId))
    (nodes : List (EvidenceNode EId))
    (fuel : Nat)
    (claimsExhaustive : Bool)
    (costOf pairCountOf : BId → Nat)
    (drillDownIds : List HId)
    (branches : List (BoundedBranchProposal BId HId EId Obs))
    (hypotheses : List (CompetingHypothesis HId EId QId)) :
    let pkt := buildTwoZoneHypothesisTurnPacket basePacket renderZone2 sealOf query muts nodes
      fuel claimsExhaustive costOf pairCountOf drillDownIds branches hypotheses
    NonAuthoritative pkt.authority ∧
    pkt.actionAuthorized = false ∧
    (∀ c ∈ pkt.hypothesisCards, NonAuthoritative c.authority) ∧
    (∀ d ∈ pkt.readDiscriminators, NonAuthoritative d.authority) := by
  intro pkt
  refine ⟨zeroAuthorityReceipt_nonAuthoritative, rfl, ?_, ?_⟩
  · intro c hcMem
    simp only [pkt, buildTwoZoneHypothesisTurnPacket, List.mem_map] at hcMem
    rcases hcMem with ⟨h, _, rfl⟩
    unfold projectHypothesisCard
    cases hypothesisDisclosureLevel
        (isLineageInvalidB fuel (projectEvidenceNodes sealOf query muts nodes))
        drillDownIds h <;> exact zeroAuthorityReceipt_nonAuthoritative
  · intro d hdMem
    exact every_ranked_read_discriminator_non_authoritative
      (isLineageInvalidB fuel (projectEvidenceNodes sealOf query muts nodes))
      (fun e => isStrongLiveB fuel (projectEvidenceNodes sealOf query muts nodes) e)
      claimsExhaustive costOf pairCountOf branches hypotheses d hdMem

/-- Master Stage 20 / Slice 79 Soundness Theorem:
    Jointly proves Zone-1 KV-prefix zero-drift invariance, 1-to-1 competing-hypothesis
    preservation, heuristic invariance, and unconditional zero execution authority. -/
theorem two_zone_hypothesis_turn_packet_soundness
    {BId HId EId QId Obs SId MId : Type}
    [DecidableEq EId] [DecidableEq HId] [DecidableEq Obs] [DecidableEq SId]
    (basePacket : TwoZoneTurnPacket)
    (renderZone2 : List (Zone2HypothesisCard HId EId QId) →
      List (ReadDiscriminatorCandidate BId) → String)
    (sealOf : EId → EvidenceSeal EId SId)
    (query : BitemporalCoord)
    (muts1 muts2 : List (JournalMutation SId MId))
    (nodes : List (EvidenceNode EId))
    (fuel : Nat)
    (claimsExhaustive : Bool)
    (costOf pairCountOf : BId → Nat)
    (drillDownIds : List HId)
    (newMissing newFit : HId → Nat)
    (branches : List (BoundedBranchProposal BId HId EId Obs))
    (hypotheses : List (CompetingHypothesis HId EId QId)) :
    let pkt1 := buildTwoZoneHypothesisTurnPacket basePacket renderZone2 sealOf query muts1 nodes
      fuel claimsExhaustive costOf pairCountOf drillDownIds branches hypotheses
    let pkt2 := buildTwoZoneHypothesisTurnPacket basePacket renderZone2 sealOf query muts2 nodes
      fuel claimsExhaustive costOf pairCountOf drillDownIds branches hypotheses
    pkt1.zone1PrefixText = pkt2.zone1PrefixText ∧
    pkt1.hypothesisCards.length = hypotheses.length ∧
    pkt1.favoredPathCollapsed = false ∧
    buildTwoZoneHypothesisTurnPacket basePacket renderZone2 sealOf query muts1 nodes
      fuel claimsExhaustive costOf pairCountOf drillDownIds branches
      (hypotheses.map (perturbHeuristics newMissing newFit)) = pkt1 ∧
    NonAuthoritative pkt1.authority ∧
    pkt1.actionAuthorized = false := by
  intro pkt1 pkt2
  rcases every_competing_hypothesis_preserved_in_zone2
      basePacket renderZone2 sealOf query muts1 nodes fuel claimsExhaustive
      costOf pairCountOf drillDownIds branches hypotheses with ⟨hLen, _, hNoCollapse⟩
  rcases two_zone_hypothesis_turn_packet_non_authoritative
      basePacket renderZone2 sealOf query muts1 nodes fuel claimsExhaustive
      costOf pairCountOf drillDownIds branches hypotheses with ⟨hNonAuth, hNoAct, _, _⟩
  exact ⟨rfl, hLen, hNoCollapse,
         zone2_hypothesis_turn_packet_heuristic_invariance
           basePacket renderZone2 sealOf query muts1 nodes fuel claimsExhaustive
           costOf pairCountOf drillDownIds newMissing newFit branches hypotheses,
         hNonAuth, hNoAct⟩

end TwoZoneHypothesisTurnPacketAndL3Escalation
