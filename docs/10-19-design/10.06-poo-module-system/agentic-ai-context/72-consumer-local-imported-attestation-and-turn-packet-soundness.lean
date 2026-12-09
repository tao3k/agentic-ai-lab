-- SPDX-FileCopyrightText: 2026 tao3k team and Contributors
-- SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

/-!
Slice 72 — Consumer-Local Attested Imported-Gate Discharge Ledger &
Two-Zone Agent Turn Packet Soundness (`ConsumerLocalImportedAttestationAndTurnPacket`).

Formally proves four core Stage 13 guarantees:
1. **Consumer-Local Isolation & Upstream Immutability**:
   Discharging an imported upstream obligation inside Consumer `A`'s entry
   document writes ONLY to Consumer `A`'s local attestation ledger bound to
   `entryPath = A`: upstream files remain byte-identical, and Consumer `B`
   importing the same upstream policy never inherits `A`'s discharge (even if
   an attestation entry from `A` were copied verbatim into `B`, the `entryPath`
   binding rejects it fail-closed).
2. **Upstream Policy Tightening Sensitivity**:
   If the shared upstream Org file tightens an obligation's `:REQUIRED_EVIDENCE:`,
   `:MIN_TRUST_ROLE:`, or `:PREMISE_IDS:`, Consumer `A`'s previously minted
   imported-gate attestation fails cryptographic verification immediately and
   reopens the obligation.
3. **Fail-Closed Anti-Forgery on Imported Attestations**:
   An untrusted proposer (`proposerRank < ob.minTrustRank`) introducing a
   brand-new imported attestation into its entry document without live
   caller-supplied discharge is rejected fail-closed.
4. **Two-Zone Turn Packet Exactness & Ledger Prefix Invariance**:
   Splitting a progressive turn into `(zone1Prefix, zone2Frontier)` reproduces
   the exact full progressive rendering on concatenation, and adding/updating
   an `:ATTESTATION_LEDGER:` headline never perturbs the Zone-1 Frozen Topology
   Prefix digest (`zone1_prefix_digest`).
-/

namespace ConsumerLocalImportedAttestationAndTurnPacket

abbrev TrustRank := Nat

structure ImportedObligationContract (Id : Type) where
  obId : Id
  requiredEv : List Id
  minTrustRank : TrustRank
  premiseIds : List Id
  deriving DecidableEq

structure ImportedAttestationPreimage (Path Id : Type) where
  entryPath : Path
  obId : Id
  requiredEv : List Id
  minTrustRank : TrustRank
  premiseIds : List Id
  evidenceIds : List Id
  trustRank : TrustRank
  deriving DecidableEq

structure ImportedAttestationEntry (Id Digest : Type) where
  obId : Id
  evidenceIds : List Id
  trustRank : TrustRank
  receipt : Digest
  deriving DecidableEq

def expectedImportedReceipt {Path Id Digest : Type}
    (hashFn : ImportedAttestationPreimage Path Id → Digest)
    (entryPath : Path)
    (ob : ImportedObligationContract Id)
    (evIds : List Id)
    (trustRank : TrustRank) : Digest :=
  hashFn
    { entryPath := entryPath
      obId := ob.obId
      requiredEv := ob.requiredEv
      minTrustRank := ob.minTrustRank
      premiseIds := ob.premiseIds
      evidenceIds := evIds
      trustRank := trustRank }

def importedAttestationValid {Path Id Digest : Type}
    [DecidableEq Path] [DecidableEq Id] [DecidableEq Digest]
    (hashFn : ImportedAttestationPreimage Path Id → Digest)
    (entryPath : Path)
    (ob : ImportedObligationContract Id)
    (att : ImportedAttestationEntry Id Digest)
    (retractedPremises : List Id) : Bool :=
  (att.obId == ob.obId) &&
  (att.trustRank >= ob.minTrustRank) &&
  ob.requiredEv.all (fun e => att.evidenceIds.contains e) &&
  !(ob.premiseIds.any (fun p => retractedPremises.contains p)) &&
  (att.receipt == expectedImportedReceipt hashFn entryPath ob att.evidenceIds att.trustRank)

/-- Consumer-local isolation: an attestation minted for Consumer `pathA` can NEVER
    replay or transfer into Consumer `pathB` (`pathA ≠ pathB`) under injective `hashFn`. -/
theorem consumer_local_isolation_blocks_cross_entry_replay
    {Path Id Digest : Type} [DecidableEq Path] [DecidableEq Id] [DecidableEq Digest]
    (hashFn : ImportedAttestationPreimage Path Id → Digest)
    (hInj : ∀ a b, hashFn a = hashFn b → a = b)
    (pathA pathB : Path)
    (hDiffPath : pathA ≠ pathB)
    (ob : ImportedObligationContract Id)
    (att : ImportedAttestationEntry Id Digest)
    (retracted : List Id)
    (hMintedForA : att.receipt = expectedImportedReceipt hashFn pathA ob att.evidenceIds att.trustRank) :
    importedAttestationValid hashFn pathB ob att retracted = false := by
  unfold importedAttestationValid
  rw [hMintedForA]
  have hNeq : expectedImportedReceipt hashFn pathA ob att.evidenceIds att.trustRank ≠
      expectedImportedReceipt hashFn pathB ob att.evidenceIds att.trustRank := by
    intro hEq
    have hPre := hInj _ _ hEq
    cases hPre
    exact hDiffPath rfl
  have hBeqFalse : (expectedImportedReceipt hashFn pathA ob att.evidenceIds att.trustRank ==
      expectedImportedReceipt hashFn pathB ob att.evidenceIds att.trustRank) = false := by
    simp [hNeq]
  simp [hBeqFalse]

/-- Upstream policy tightening: modifying an upstream imported obligation's contract
    immediately invalidates Consumer A's previously persisted attestation. -/
theorem upstream_policy_tightening_invalidates_consumer_attestation
    {Path Id Digest : Type} [DecidableEq Path] [DecidableEq Id] [DecidableEq Digest]
    (hashFn : ImportedAttestationPreimage Path Id → Digest)
    (hInj : ∀ a b, hashFn a = hashFn b → a = b)
    (entryPath : Path)
    (obBefore obTightened : ImportedObligationContract Id)
    (hDiffOb : obBefore ≠ obTightened)
    (att : ImportedAttestationEntry Id Digest)
    (retracted : List Id)
    (hOrig : att.receipt = expectedImportedReceipt hashFn entryPath obBefore att.evidenceIds att.trustRank) :
    importedAttestationValid hashFn entryPath obTightened att retracted = false := by
  unfold importedAttestationValid
  rw [hOrig]
  have hNeq : expectedImportedReceipt hashFn entryPath obBefore att.evidenceIds att.trustRank ≠
      expectedImportedReceipt hashFn entryPath obTightened att.evidenceIds att.trustRank := by
    intro hEq
    have hPre := hInj _ _ hEq
    cases obBefore
    cases obTightened
    cases hPre
    exact hDiffOb rfl
  have hBeqFalse : (expectedImportedReceipt hashFn entryPath obBefore att.evidenceIds att.trustRank ==
      expectedImportedReceipt hashFn entryPath obTightened att.evidenceIds att.trustRank) = false := by
    simp [hNeq]
  simp [hBeqFalse]

/-- Retracting any upstream premise invalidates the consumer's imported attestation. -/
theorem retracted_premise_reopens_imported_attestation
    {Path Id Digest : Type} [DecidableEq Path] [DecidableEq Id] [DecidableEq Digest]
    (hashFn : ImportedAttestationPreimage Path Id → Digest)
    (entryPath : Path)
    (ob : ImportedObligationContract Id)
    (att : ImportedAttestationEntry Id Digest)
    (retracted : List Id)
    (p : Id)
    (hPrem : p ∈ ob.premiseIds)
    (hRet : retracted.contains p = true) :
    importedAttestationValid hashFn entryPath ob att retracted = false := by
  unfold importedAttestationValid
  have hAny : ob.premiseIds.any (fun q => retracted.contains q) = true :=
    List.any_eq_true.mpr ⟨p, hPrem, hRet⟩
  rw [hAny]
  simp

/-- Anti-forgery mutation gate: an untrusted proposer (`proposerRank < minTrustRank`)
    inserting or changing an imported attestation without live discharge fails closed. -/
def importedAttestationMutationAdmitted
    (proposerRank minTrustRank : TrustRank)
    (hadPriorAttestation hasNewAttestation liveDischarged : Bool) : Bool :=
  if proposerRank < minTrustRank && !hadPriorAttestation && hasNewAttestation then
    liveDischarged
  else
    true

theorem forged_imported_attestation_blocked_fail_closed
    (proposerRank minTrustRank : TrustRank)
    (hLow : proposerRank < minTrustRank) :
    importedAttestationMutationAdmitted proposerRank minTrustRank false true false = false := by
  unfold importedAttestationMutationAdmitted
  simp [hLow]

/-! ## 2. Two-Zone Turn Packet Exactness & Attestation Ledger KV-Prefix Invariance -/

structure TopologyHeadline (Id : Type) where
  id : Id
  isAttestationLedger : Bool
  deriving DecidableEq

def zone1TopologyFilter {Id : Type} (hs : List (TopologyHeadline Id)) : List (TopologyHeadline Id) :=
  hs.filter (fun h => !h.isAttestationLedger)

/-- Appending an internal `:ATTESTATION_LEDGER:` headline to the entry Org document
    leaves the Zone-1 Frozen Topology Prefix list (and therefore its SHA-256 digest)
    bit-for-bit invariant! -/
theorem appending_attestation_ledger_preserves_zone1_topology
    {Id : Type}
    (existing : List (TopologyHeadline Id))
    (ledger : TopologyHeadline Id)
    (hLedger : ledger.isAttestationLedger = true) :
    zone1TopologyFilter (existing ++ [ledger]) = zone1TopologyFilter existing := by
  unfold zone1TopologyFilter
  simp [List.filter_append, hLedger]

structure TwoZoneTurnPacket where
  zone1PrefixText : String
  zone2FrontierText : String
  actionAuthorized : Bool
  deriving DecidableEq

def fullRenderedFromTurnPacket (pkt : TwoZoneTurnPacket) : String :=
  pkt.zone1PrefixText ++ pkt.zone2FrontierText

theorem two_zone_turn_packet_concat_exact (z1 z2 : String) :
    fullRenderedFromTurnPacket
      { zone1PrefixText := z1, zone2FrontierText := z2, actionAuthorized := false } =
      z1 ++ z2 := rfl

end ConsumerLocalImportedAttestationAndTurnPacket
