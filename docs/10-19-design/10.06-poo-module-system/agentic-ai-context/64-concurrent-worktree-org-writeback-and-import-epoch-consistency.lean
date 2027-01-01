-- SPDX-FileCopyrightText: 2026 tao3k team and Contributors
-- SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

/-!
# Slice 64: Concurrent Worktree Org Writeback, Disjoint-Anchor Rebase & Import-DAG Epoch Consistency

Formal kernel backing Stage 4 (`org-fleet-coordinator.ss` + `marlin-handoff.ss`):
  - `modules/graph-engine/org-fleet-coordinator.ss`
  - `modules/graph-engine/marlin-handoff.ss`

Proves three load-bearing multi-actor distributed governance laws:
  1. **Fencing-Epoch, Active Lease & Cross-File Import-DAG Epoch Consistency**:
     Detached actors, stale fencing epochs, worktree mismatches, stale base
     document digests, stale upstream `OrgImportGraph.` digests, and active
     foreign anchor leases are all rejected Fail-Closed.
  2. **Structural Disjoint-Anchor Rebase & Commutativity Algebra**:
     Concurrent writebacks touching overlapping anchors (identical `:ID:` or
     parent/descendant subtree containment) are rejected Fail-Closed (ZERO
     silent last-write-wins), while disjoint anchor batches strictly commute
     (`applyBatch (applyBatch doc b1) b2 = applyBatch (applyBatch doc b2) b1`)
     and preserve any per-anchor Slice 62/63 monotonic governance invariant.
  3. **Fleet Archive Gate & Selective Upstream Policy Invalidation**:
     Unresolved Org writeback conflicts, active defeaters, blocker detours, or
     stale import digests block actor archive; upstream policy edits invalidate
     ONLY actors whose transitive `OrgImportGraph.` imports the changed file,
     preserving independent actors untouched.
-/

namespace ConcurrentWorktreeOrgWriteback

abbrev ActorId := String
abbrev WorktreeId := String
abbrev DocId := String
abbrev AnchorId := String
abbrev Digest := String

/-! ## Section 1: Fencing-Epoch, Active Lease & Cross-File Import-DAG Consistency -/

structure LeaseEntry where
  anchorId : AnchorId
  ownerActor : ActorId
  ownerWorktree : WorktreeId
  heartbeat : Nat
  ttl : Nat
  deriving DecidableEq, Repr

def LeaseEntry.isActive (now : Nat) (l : LeaseEntry) : Bool :=
  decide (now < l.heartbeat + l.ttl)

structure WritebackClaim where
  actorId : ActorId
  worktree : WorktreeId
  fencingEpoch : Nat
  docId : DocId
  baseDocDigest : Digest
  baseImportDigest : Digest
  targetAnchors : List AnchorId
  deriving DecidableEq, Repr

structure LiveRegistry where
  liveActorEpoch : ActorId → Nat
  liveActorWorktree : ActorId → WorktreeId
  liveActorDetached : ActorId → Bool
  liveDocDigest : DocId → Digest
  liveImportDigest : DocId → Digest
  overlaps : DocId → AnchorId → AnchorId → Bool
  leases : DocId → List LeaseEntry
  now : Nat

inductive ConcurrentDenialReason where
  | detachedActor
  | staleFencingEpoch
  | worktreeMismatch
  | staleBaseDocDigest
  | staleImportGraphDigest
  | anchorLeaseConflict
  | concurrentAnchorOverlap
  deriving DecidableEq, Repr

def hasLeaseConflict (reg : LiveRegistry) (c : WritebackClaim) : Bool :=
  (reg.leases c.docId).any fun l =>
    l.isActive reg.now &&
    (l.ownerActor != c.actorId) &&
    c.targetAnchors.any (fun t => reg.overlaps c.docId t l.anchorId)

def admitSingleWorktreeClaim (reg : LiveRegistry) (c : WritebackClaim) :
    Except ConcurrentDenialReason WritebackClaim :=
  if reg.liveActorDetached c.actorId then
    .error .detachedActor
  else if c.fencingEpoch != reg.liveActorEpoch c.actorId then
    .error .staleFencingEpoch
  else if c.worktree != reg.liveActorWorktree c.actorId then
    .error .worktreeMismatch
  else if c.baseDocDigest != reg.liveDocDigest c.docId then
    .error .staleBaseDocDigest
  else if c.baseImportDigest != reg.liveImportDigest c.docId then
    .error .staleImportGraphDigest
  else if hasLeaseConflict reg c then
    .error .anchorLeaseConflict
  else
    .ok c

theorem detached_actor_cannot_writeback
    (reg : LiveRegistry) (c : WritebackClaim)
    (hDet : reg.liveActorDetached c.actorId = true) :
    admitSingleWorktreeClaim reg c = .error .detachedActor := by
  simp [admitSingleWorktreeClaim, hDet]

theorem stale_fencing_epoch_rejected
    (reg : LiveRegistry) (c : WritebackClaim)
    (hNotDet : reg.liveActorDetached c.actorId = false)
    (hStale : c.fencingEpoch ≠ reg.liveActorEpoch c.actorId) :
    admitSingleWorktreeClaim reg c = .error .staleFencingEpoch := by
  have hBne : (c.fencingEpoch != reg.liveActorEpoch c.actorId) = true := by
    simp [hStale]
  simp [admitSingleWorktreeClaim, hNotDet, hBne]

theorem stale_import_dag_digest_rejected
    (reg : LiveRegistry) (c : WritebackClaim)
    (hNotDet : reg.liveActorDetached c.actorId = false)
    (hEpoch : c.fencingEpoch = reg.liveActorEpoch c.actorId)
    (hWt : c.worktree = reg.liveActorWorktree c.actorId)
    (hDoc : c.baseDocDigest = reg.liveDocDigest c.docId)
    (hStaleImport : c.baseImportDigest ≠ reg.liveImportDigest c.docId) :
    admitSingleWorktreeClaim reg c = .error .staleImportGraphDigest := by
  have hImpBne : (c.baseImportDigest != reg.liveImportDigest c.docId) = true := by
    simp [hStaleImport]
  simp [admitSingleWorktreeClaim, hNotDet, hEpoch, hWt, hDoc, hImpBne]

theorem active_foreign_lease_rejected
    (reg : LiveRegistry) (c : WritebackClaim)
    (hNotDet : reg.liveActorDetached c.actorId = false)
    (hEpoch : c.fencingEpoch = reg.liveActorEpoch c.actorId)
    (hWt : c.worktree = reg.liveActorWorktree c.actorId)
    (hDoc : c.baseDocDigest = reg.liveDocDigest c.docId)
    (hImp : c.baseImportDigest = reg.liveImportDigest c.docId)
    (l : LeaseEntry) (hlMem : l ∈ reg.leases c.docId)
    (hlAct : l.isActive reg.now = true)
    (hlForeign : l.ownerActor ≠ c.actorId)
    (t : AnchorId) (htMem : t ∈ c.targetAnchors)
    (hOv : reg.overlaps c.docId t l.anchorId = true) :
    admitSingleWorktreeClaim reg c = .error .anchorLeaseConflict := by
  have hTargetAny : c.targetAnchors.any (fun a => reg.overlaps c.docId a l.anchorId) = true :=
    List.any_eq_true.mpr ⟨t, htMem, hOv⟩
  have hForeignBne : (l.ownerActor != c.actorId) = true := by
    simp [hlForeign]
  have hConflict : hasLeaseConflict reg c = true := by
    unfold hasLeaseConflict
    refine List.any_eq_true.mpr ⟨l, hlMem, ?_⟩
    simp [hlAct, hForeignBne, hTargetAny]
  simp [admitSingleWorktreeClaim, hNotDet, hEpoch, hWt, hDoc, hImp, hConflict]

/-! ## Section 2: Structural Disjoint-Anchor Rebase & Commutativity Algebra -/

abbrev AnchorMap (α : Type) := AnchorId → α

structure AnchorUpdate (α : Type) where
  anchorId : AnchorId
  nextVal : α
  deriving DecidableEq, Repr

def applyAnchorUpdate {α : Type} (doc : AnchorMap α) (u : AnchorUpdate α) : AnchorMap α :=
  fun id => if id = u.anchorId then u.nextVal else doc id

def applyAnchorBatch {α : Type} (doc : AnchorMap α) (batch : List (AnchorUpdate α)) : AnchorMap α :=
  batch.foldl applyAnchorUpdate doc

private theorem applyAnchorBatch_cons {α : Type} (doc : AnchorMap α) (u : AnchorUpdate α)
    (us : List (AnchorUpdate α)) :
    applyAnchorBatch doc (u :: us) = applyAnchorBatch (applyAnchorUpdate doc u) us :=
  rfl

def batchesDisjoint {α : Type} (b1 b2 : List (AnchorUpdate α)) : Prop :=
  ∀ u1 ∈ b1, ∀ u2 ∈ b2, u1.anchorId ≠ u2.anchorId

def claimsOverlap (ov : AnchorId → AnchorId → Bool) (t1 t2 : List AnchorId) : Bool :=
  t1.any (fun a => t2.any (fun b => ov a b))

def admitConcurrentPair (ov : AnchorId → AnchorId → Bool) (t1 t2 : List AnchorId) :
    Except ConcurrentDenialReason Unit :=
  if claimsOverlap ov t1 t2 then
    .error .concurrentAnchorOverlap
  else
    .ok ()

theorem overlapping_concurrent_writebacks_rejected
    (ov : AnchorId → AnchorId → Bool) (t1 t2 : List AnchorId)
    (a : AnchorId) (ha : a ∈ t1) (b : AnchorId) (hb : b ∈ t2)
    (hOv : ov a b = true) :
    admitConcurrentPair ov t1 t2 = .error .concurrentAnchorOverlap := by
  have hInner : t2.any (fun y => ov a y) = true :=
    List.any_eq_true.mpr ⟨b, hb, hOv⟩
  have hOuter : claimsOverlap ov t1 t2 = true :=
    List.any_eq_true.mpr ⟨a, ha, hInner⟩
  simp [admitConcurrentPair, hOuter]

theorem disjoint_single_updates_commute {α : Type}
    (doc : AnchorMap α) (u1 u2 : AnchorUpdate α)
    (hNeq : u1.anchorId ≠ u2.anchorId) :
    applyAnchorUpdate (applyAnchorUpdate doc u1) u2 =
    applyAnchorUpdate (applyAnchorUpdate doc u2) u1 := by
  funext id
  unfold applyAnchorUpdate
  by_cases h2 : id = u2.anchorId
  · subst h2
    have h1 : u2.anchorId ≠ u1.anchorId := Ne.symm hNeq
    simp [h1]
  · by_cases h1 : id = u1.anchorId
    · subst h1
      simp [h2]
    · simp [h1, h2]

theorem applyAnchorUpdate_commutes_with_batch {α : Type}
    (u : AnchorUpdate α) (b : List (AnchorUpdate α))
    (hDisj : ∀ w ∈ b, u.anchorId ≠ w.anchorId) :
    ∀ doc : AnchorMap α,
      applyAnchorBatch (applyAnchorUpdate doc u) b =
      applyAnchorUpdate (applyAnchorBatch doc b) u := by
  induction b with
  | nil =>
      intro doc
      rfl
  | cons w ws ih =>
      intro doc
      have hw : u.anchorId ≠ w.anchorId := hDisj w (by simp)
      have hws : ∀ z ∈ ws, u.anchorId ≠ z.anchorId := fun z hz => hDisj z (by simp [hz])
      simp only [applyAnchorBatch, List.foldl_cons]
      rw [disjoint_single_updates_commute doc u w hw]
      exact ih hws (applyAnchorUpdate doc w)

theorem disjoint_anchor_batches_commute {α : Type}
    (b1 b2 : List (AnchorUpdate α))
    (hDisj : batchesDisjoint b1 b2) :
    ∀ doc : AnchorMap α,
      applyAnchorBatch (applyAnchorBatch doc b1) b2 =
      applyAnchorBatch (applyAnchorBatch doc b2) b1 := by
  induction b1 with
  | nil =>
      intro doc
      rfl
  | cons u us ih =>
      intro doc
      have hu : ∀ w ∈ b2, u.anchorId ≠ w.anchorId := fun w hw => hDisj u (by simp) w hw
      have hus : batchesDisjoint us b2 := fun x hx w hw => hDisj x (by simp [hx]) w hw
      rw [applyAnchorBatch_cons, applyAnchorBatch_cons]
      rw [ih hus (applyAnchorUpdate doc u)]
      rw [applyAnchorUpdate_commutes_with_batch u b2 hu doc]

theorem applyAnchorBatch_untouched {α : Type}
    (b : List (AnchorUpdate α)) (id : AnchorId)
    (hNotIn : ∀ u ∈ b, id ≠ u.anchorId) :
    ∀ doc : AnchorMap α, applyAnchorBatch doc b id = doc id := by
  induction b with
  | nil =>
      intro doc
      rfl
  | cons u us ih =>
      intro doc
      have hu : id ≠ u.anchorId := hNotIn u (by simp)
      have hus : ∀ w ∈ us, id ≠ w.anchorId := fun w hw => hNotIn w (by simp [hw])
      rw [applyAnchorBatch_cons]
      rw [ih hus (applyAnchorUpdate doc u)]
      simp [applyAnchorUpdate, hu]

theorem disjoint_rebase_preserves_governance_predicate {α : Type}
    (P : AnchorId → α → α → Prop)
    (doc : AnchorMap α)
    (b1 b2 : List (AnchorUpdate α))
    (hDisj : batchesDisjoint b1 b2)
    (hGov1 : ∀ id, P id (doc id) (applyAnchorBatch doc b1 id))
    (hGov2 : ∀ id, P id (doc id) (applyAnchorBatch doc b2 id)) :
    ∀ id, P id (doc id) (applyAnchorBatch (applyAnchorBatch doc b1) b2 id) := by
  intro id
  by_cases hIn2 : ∃ u2 ∈ b2, id = u2.anchorId
  · rcases hIn2 with ⟨u2, hu2Mem, rfl⟩
    have hNotIn1 : ∀ u1 ∈ b1, u2.anchorId ≠ u1.anchorId := fun u1 hu1 =>
      Ne.symm (hDisj u1 hu1 u2 hu2Mem)
    rw [disjoint_anchor_batches_commute b1 b2 hDisj doc]
    rw [applyAnchorBatch_untouched b1 u2.anchorId hNotIn1 (applyAnchorBatch doc b2)]
    exact hGov2 u2.anchorId
  · have hNotIn2 : ∀ u2 ∈ b2, id ≠ u2.anchorId := fun u2 hu2 hEq => hIn2 ⟨u2, hu2, hEq⟩
    rw [applyAnchorBatch_untouched b2 id hNotIn2 (applyAnchorBatch doc b1)]
    exact hGov1 id

/-! ## Section 3: Fleet Archive Gate & Selective Upstream Policy Invalidation -/

structure OrgFleetActorState where
  actorId : ActorId
  importPaths : List DocId
  pendingConflictCount : Nat
  activeDefeaterCount : Nat
  blockerDetourActive : Bool
  importDigestCurrent : Bool
  deriving DecidableEq, Repr

def canArchiveOrgActor (st : OrgFleetActorState) : Bool :=
  (st.pendingConflictCount == 0) &&
  (st.activeDefeaterCount == 0) &&
  !st.blockerDetourActive &&
  st.importDigestCurrent

def actorInvalidatedByUpstream (st : OrgFleetActorState) (updatedPaths : List DocId) : Bool :=
  st.importPaths.any (fun p => updatedPaths.contains p)

theorem pending_conflict_blocks_fleet_archive
    (st : OrgFleetActorState)
    (hConf : st.pendingConflictCount > 0) :
    canArchiveOrgActor st = false := by
  have hNe : (st.pendingConflictCount == 0) = false := by
    simp [Nat.ne_of_gt hConf]
  simp [canArchiveOrgActor, hNe]

theorem active_defeater_or_stale_import_blocks_fleet_archive
    (st : OrgFleetActorState)
    (hBlock : st.activeDefeaterCount > 0 ∨ st.blockerDetourActive = true ∨ st.importDigestCurrent = false) :
    canArchiveOrgActor st = false := by
  rcases hBlock with hDef | hDet | hStale
  · have hNe : (st.activeDefeaterCount == 0) = false := by
      simp [Nat.ne_of_gt hDef]
    simp [canArchiveOrgActor, hNe]
  · simp [canArchiveOrgActor, hDet]
  · simp [canArchiveOrgActor, hStale]

theorem upstream_policy_change_invalidates_dependent_actor
    (st : OrgFleetActorState) (updatedPaths : List DocId)
    (p : DocId) (hpImp : p ∈ st.importPaths) (hpUpd : p ∈ updatedPaths) :
    actorInvalidatedByUpstream st updatedPaths = true := by
  unfold actorInvalidatedByUpstream
  refine List.any_eq_true.mpr ⟨p, hpImp, ?_⟩
  exact List.contains_iff_mem.mpr hpUpd

theorem upstream_policy_change_preserves_independent_actor
    (st : OrgFleetActorState) (updatedPaths : List DocId)
    (hIndep : ∀ p ∈ st.importPaths, p ∉ updatedPaths) :
    actorInvalidatedByUpstream st updatedPaths = false := by
  unfold actorInvalidatedByUpstream
  rw [List.any_eq_false]
  intro p hpImp
  have hNotMem : p ∉ updatedPaths := hIndep p hpImp
  intro hCont
  exact hNotMem (List.contains_iff_mem.mp hCont)

end ConcurrentWorktreeOrgWriteback
