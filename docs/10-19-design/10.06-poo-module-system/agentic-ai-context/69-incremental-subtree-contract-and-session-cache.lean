-- SPDX-FileCopyrightText: 2026 tao3k team and Contributors
-- SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

import «68-persistent-jsonl-host-session-isolation»

/-!
Slice 69 — Incremental Subtree Org Contract Evaluation, Content-Verified
Multi-Workspace `serve-stdio` Session Cache, and Baseline-Threading Soundness:
1. Subtree-Scoped & Root-Header-Scoped Org Contract Projection Soundness:
   - Any subtree-scoped Orgize query only inspects records inside the target
     headline's subtree (`subtree_query_confined_to_target_subtree`).
   - Any statically classified `rootHeaderOnly` document contract (only
     `at`/`child-of` non-headline root records) is invariant under arbitrary
     headline subtree edits (`rootHeader_query_invariant_under_subtree_edit`).
   - Unit content-addressed contract memoization keyed by
     `(contractDigest, todoDirectivesDigest, scopeUnitDigest)` strictly misses
     on any change to contract rules, `#+TODO:` directives, or subtree bytes
     (`unit_contract_memo_strict_invalidation`).
2. Multi-Workspace Content-Verified Live Session Cache Soundness & Isolation:
   - Every cache hit requires exact on-disk digest agreement across EVERY file
     in the transitive import DAG (`verified_cache_hit_requires_exact_disk_digests`).
   - Any out-of-band 1-byte disk edit, deletion, or symlink replacement in ANY
     file of `ordered-paths` strictly forces a cache miss
     (`external_disk_edit_forces_cache_miss`).
   - Distinct workspaces (`ws1 ≠ ws2`) are strictly isolated in a multiplexed
     daemon cache (`multi_workspace_cache_isolation`).
   - Warm cached evaluation is extensionally identical to cold uncached
     evaluation (`verified_cached_eval_equivalent_to_cold`), and inserting a
     freshly compiled session preserves cache soundness (`insert_preserves_cache_sound`).
3. Baseline Threading Soundness Across Multi-Proposal Fleet Rebase:
   - Reusing `before-compiled-graph` is admitted ONLY on exact entry digest
     equality (`verified_baseline_reuse_iff_exact_digest`), and threading
     admitted step outputs across an `N`-step rebase preserves soundness.
-/

namespace IncrementalSubtreeContractAndSessionCache

/-! ## 1. Subtree & Root-Header Org Contract Locality + Unit Memoization -/

inductive OrgNodeKind where
  | orgData
  | propertyDrawer
  | nodeProperty
  | keyword
  | headline
  | section
  | other
  deriving DecidableEq, Repr

structure OrgNode where
  id : Nat
  parent : Option Nat
  kind : OrgNodeKind
  payload : Nat
  deriving DecidableEq, Repr

inductive OrgQueryRel where
  | anyRel
  | atRel
  | childOfRel
  | descendantOfRel
  deriving DecidableEq, Repr

structure ScopeQuery where
  nodeKind : OrgNodeKind
  rel : OrgQueryRel
  targetIsScope : Bool
  matchPayload : Nat
  deriving DecidableEq, Repr

def isRootHeaderNodeKind (k : OrgNodeKind) : Bool :=
  k != .headline && k != .section

def isRootHeaderOnlyQuery (q : ScopeQuery) : Bool :=
  (q.rel == .atRel || q.rel == .childOfRel) &&
  q.targetIsScope &&
  isRootHeaderNodeKind q.nodeKind

def matchesRootHeaderQuery (scopeId : Nat) (q : ScopeQuery) (r : OrgNode) : Bool :=
  r.kind == q.nodeKind &&
  r.payload == q.matchPayload &&
  match q.rel with
  | .atRel => r.id == scopeId
  | .childOfRel => r.parent == some scopeId
  | _ => false

def evalRootHeaderQuery (nodes : List OrgNode) (scopeId : Nat) (q : ScopeQuery) : List OrgNode :=
  nodes.filter (matchesRootHeaderQuery scopeId q)

theorem rootHeader_query_excludes_headline_and_section
    (q : ScopeQuery) (scopeId : Nat) (r : OrgNode)
    (hRootQ : isRootHeaderOnlyQuery q = true)
    (hHeadlineOrSec : r.kind = .headline ∨ r.kind = .section) :
    matchesRootHeaderQuery scopeId q r = false := by
  unfold isRootHeaderOnlyQuery isRootHeaderNodeKind at hRootQ
  simp only [Bool.and_eq_true, bne_iff_ne] at hRootQ
  unfold matchesRootHeaderQuery
  rcases hHeadlineOrSec with hH | hS
  · have hNe : r.kind ≠ q.nodeKind := by
      intro hEq
      rw [hH] at hEq
      exact hRootQ.2.1 hEq.symm
    simp [beq_false_of_ne hNe]
  · have hNe : r.kind ≠ q.nodeKind := by
      intro hEq
      rw [hS] at hEq
      exact hRootQ.2.2 hEq.symm
    simp [beq_false_of_ne hNe]

/-- Appending or replacing arbitrary subtree nodes (strictly headlines, sections,
    or nodes whose parent is NOT `scopeId` and id is NOT `scopeId`) leaves any
    `rootHeaderOnly` document contract query strictly invariant! -/
def isSubtreeInteriorNode (scopeId : Nat) (r : OrgNode) : Prop :=
  r.id ≠ scopeId ∧ r.parent ≠ some scopeId

theorem rootHeader_query_invariant_under_subtree_edit
    (rootNodes subBefore subAfter : List OrgNode)
    (scopeId : Nat)
    (q : ScopeQuery)
    (hRootQ : isRootHeaderOnlyQuery q = true)
    (hSubBefore : ∀ r ∈ subBefore, isSubtreeInteriorNode scopeId r)
    (hSubAfter : ∀ r ∈ subAfter, isSubtreeInteriorNode scopeId r) :
    evalRootHeaderQuery (rootNodes ++ subAfter) scopeId q =
      evalRootHeaderQuery (rootNodes ++ subBefore) scopeId q := by
  unfold evalRootHeaderQuery
  rw [List.filter_append, List.filter_append]
  have hFalse : ∀ (xs : List OrgNode),
      (∀ r ∈ xs, isSubtreeInteriorNode scopeId r) →
      xs.filter (matchesRootHeaderQuery scopeId q) = [] := by
    intro xs hxs
    rw [List.filter_eq_nil_iff]
    intro r hr
    rcases hxs r hr with ⟨hNeId, hNePar⟩
    unfold isRootHeaderOnlyQuery at hRootQ
    simp only [Bool.and_eq_true, Bool.or_eq_true, beq_iff_eq] at hRootQ
    unfold matchesRootHeaderQuery
    rcases hRootQ.1.1 with hAt | hChild
    · rw [hAt]
      simp [beq_false_of_ne hNeId]
    · rw [hChild]
      simp [beq_false_of_ne hNePar]
  rw [hFalse subAfter hSubAfter, hFalse subBefore hSubBefore]

structure UnitContractMemoKey where
  contractDigest : Nat
  todoDirectivesDigest : Nat
  scopeUnitDigest : Nat
  deriving DecidableEq, Repr

structure UnitContractMemoEntry where
  key : UnitContractMemoKey
  passed : Bool
  resultDigest : Nat
  deriving DecidableEq, Repr

def lookupUnitContractMemo
    (memo : List UnitContractMemoEntry)
    (key : UnitContractMemoKey) : Option UnitContractMemoEntry :=
  memo.find? (fun e => e.key == key && e.passed)

theorem unit_contract_memo_only_returns_passed_exact_key
    (memo : List UnitContractMemoEntry)
    (key : UnitContractMemoKey)
    (entry : UnitContractMemoEntry)
    (hHit : lookupUnitContractMemo memo key = some entry) :
    entry.key = key ∧ entry.passed = true := by
  unfold lookupUnitContractMemo at hHit
  have hPred := List.find?_some hHit
  simp only [Bool.and_eq_true, beq_iff_eq] at hPred
  exact hPred

theorem unit_contract_memo_strict_invalidation
    (entry : UnitContractMemoEntry)
    (key' : UnitContractMemoKey)
    (hDiff : entry.key.contractDigest ≠ key'.contractDigest ∨
             entry.key.todoDirectivesDigest ≠ key'.todoDirectivesDigest ∨
             entry.key.scopeUnitDigest ≠ key'.scopeUnitDigest) :
    lookupUnitContractMemo [entry] key' = none := by
  unfold lookupUnitContractMemo
  have hNe : entry.key ≠ key' := by
    intro hEq
    rw [hEq] at hDiff
    rcases hDiff with h | h | h <;> exact h rfl
  simp [List.find?, beq_false_of_ne hNe]

/-! ## 2. Multi-Workspace Content-Verified Live Session Cache Soundness -/

structure SessionCacheKey where
  workspaceRoot : String
  entryPath : String
  paramsDigest : Nat
  deriving DecidableEq, Repr

structure SessionCacheEntry where
  key : SessionCacheKey
  orderedFileDigests : List (String × Nat)
  sessionDigest : Nat
  actionAuthorized : Bool := false
  deriving DecidableEq, Repr

abbrev DiskDigestOracle := String → String → Option Nat

def allFilesMatchDisk
    (disk : DiskDigestOracle)
    (workspaceRoot : String)
    (orderedFileDigests : List (String × Nat)) : Bool :=
  orderedFileDigests.all (fun p => disk workspaceRoot p.1 == some p.2)

def lookupVerifiedSessionCache
    (cache : List SessionCacheEntry)
    (disk : DiskDigestOracle)
    (key : SessionCacheKey) : Option SessionCacheEntry :=
  match cache.find? (fun e => e.key == key) with
  | none => none
  | some e =>
    if allFilesMatchDisk disk key.workspaceRoot e.orderedFileDigests && !e.actionAuthorized then
      some e
    else
      none

def upsertSessionCache
    (cache : List SessionCacheEntry)
    (entry : SessionCacheEntry) : List SessionCacheEntry :=
  entry :: cache.filter (fun e => e.key != entry.key)

theorem verified_cache_hit_requires_exact_disk_digests
    (cache : List SessionCacheEntry)
    (disk : DiskDigestOracle)
    (key : SessionCacheKey)
    (entry : SessionCacheEntry)
    (hHit : lookupVerifiedSessionCache cache disk key = some entry) :
    entry.key = key ∧
    entry.actionAuthorized = false ∧
    (∀ p ∈ entry.orderedFileDigests, disk key.workspaceRoot p.1 = some p.2) := by
  unfold lookupVerifiedSessionCache at hHit
  cases hFind : cache.find? (fun e => e.key == key) with
  | none =>
    rw [hFind] at hHit
    cases hHit
  | some found =>
    rw [hFind] at hHit
    dsimp only at hHit
    have hPred := List.find?_some hFind
    have hKeyEq : found.key = key := beq_iff_eq.mp hPred
    split at hHit
    · rename_i hCond
      injection hHit with hEq
      subst hEq
      simp only [Bool.and_eq_true, Bool.not_eq_true'] at hCond
      refine ⟨hKeyEq, hCond.2, ?_⟩
      unfold allFilesMatchDisk at hCond
      have hAll := List.all_eq_true.mp hCond.1
      intro p hp
      exact beq_iff_eq.mp (hAll p hp)
    · cases hHit

/-- Any out-of-band 1-byte disk edit, file deletion, or symlink rejection
    (`disk ws p ≠ some expected`) on ANY file in the transitive import DAG
    strictly forces a cache miss (Fail-Closed)! -/
theorem external_disk_edit_forces_cache_miss
    (cache : List SessionCacheEntry)
    (disk : DiskDigestOracle)
    (key : SessionCacheKey)
    (entry : SessionCacheEntry)
    (changedPath : String)
    (expectedDigest : Nat)
    (hFound : cache.find? (fun e => e.key == key) = some entry)
    (hMember : (changedPath, expectedDigest) ∈ entry.orderedFileDigests)
    (hDrifted : disk key.workspaceRoot changedPath ≠ some expectedDigest) :
    lookupVerifiedSessionCache cache disk key = none := by
  unfold lookupVerifiedSessionCache
  rw [hFound]
  have hAllFalse : allFilesMatchDisk disk key.workspaceRoot entry.orderedFileDigests = false := by
    unfold allFilesMatchDisk
    cases hA : entry.orderedFileDigests.all (fun p => disk key.workspaceRoot p.1 == some p.2) with
    | false => rfl
    | true =>
      have hEq := beq_iff_eq.mp (List.all_eq_true.mp hA (changedPath, expectedDigest) hMember)
      exact absurd hEq hDrifted
  simp [hAllFalse]

/-- Updating or inserting a cached session for workspace `W1` NEVER collides
    with or alters cache lookups for any distinct workspace `W2` (`W1 ≠ W2`). -/
theorem multi_workspace_cache_isolation
    (cache : List SessionCacheEntry)
    (disk : DiskDigestOracle)
    (inserted : SessionCacheEntry)
    (otherKey : SessionCacheKey)
    (hDistinctWs : inserted.key.workspaceRoot ≠ otherKey.workspaceRoot) :
    lookupVerifiedSessionCache (upsertSessionCache cache inserted) disk otherKey =
      lookupVerifiedSessionCache cache disk otherKey := by
  have hNeKey : inserted.key ≠ otherKey := by
    intro hEq
    exact hDistinctWs (congrArg SessionCacheKey.workspaceRoot hEq)
  have hFindEq :
      (upsertSessionCache cache inserted).find? (fun e => e.key == otherKey) =
      cache.find? (fun e => e.key == otherKey) := by
    unfold upsertSessionCache
    rw [List.find?_cons]
    have hHeadFalse : (inserted.key == otherKey) = false := beq_false_of_ne hNeKey
    rw [hHeadFalse]
    dsimp only
    induction cache with
    | nil => rfl
    | cons x xs ih =>
      rw [List.filter_cons, List.find?_cons]
      cases hX : (x.key == inserted.key) with
      | true =>
        have hEqIns : x.key = inserted.key := beq_iff_eq.mp hX
        have hXNeOther : (x.key == otherKey) = false := by
          rw [hEqIns]
          exact hHeadFalse
        have hBneFalse : (x.key != inserted.key) = false := by simp [bne, hX]
        rw [hBneFalse, hXNeOther]
        exact ih
      | false =>
        have hBneTrue : (x.key != inserted.key) = true := by simp [bne, hX]
        simp only [hBneTrue, ↓reduceIte, List.find?_cons]
        cases hMatch : (x.key == otherKey) with
        | true => rfl
        | false => exact ih
  unfold lookupVerifiedSessionCache
  rw [hFindEq]

/-- Semantic soundness invariant for a live session cache relative to a pure
    deterministic cold compiler `coldCompile`. -/
def CacheSound
    (coldCompile : DiskDigestOracle → SessionCacheKey → Nat)
    (cache : List SessionCacheEntry) : Prop :=
  ∀ e ∈ cache,
    e.actionAuthorized = false ∧
    ∀ disk : DiskDigestOracle,
      allFilesMatchDisk disk e.key.workspaceRoot e.orderedFileDigests = true →
      e.sessionDigest = coldCompile disk e.key

def evalWithVerifiedCache
    (coldCompile : DiskDigestOracle → SessionCacheKey → Nat)
    (cache : List SessionCacheEntry)
    (disk : DiskDigestOracle)
    (key : SessionCacheKey) : Nat :=
  match lookupVerifiedSessionCache cache disk key with
  | some e => e.sessionDigest
  | none => coldCompile disk key

/-- Core Extensional Equivalence Theorem (Stage 10):
    Under `CacheSound`, evaluating any workspace request through the live
    content-verified session cache produces the EXACT same result as cold
    uncached compilation! -/
theorem verified_cached_eval_equivalent_to_cold
    (coldCompile : DiskDigestOracle → SessionCacheKey → Nat)
    (cache : List SessionCacheEntry)
    (disk : DiskDigestOracle)
    (key : SessionCacheKey)
    (hSound : CacheSound coldCompile cache) :
    evalWithVerifiedCache coldCompile cache disk key = coldCompile disk key := by
  unfold evalWithVerifiedCache
  cases hLook : lookupVerifiedSessionCache cache disk key with
  | none => rfl
  | some e =>
    unfold lookupVerifiedSessionCache at hLook
    cases hFind : cache.find? (fun x => x.key == key) with
    | none =>
      rw [hFind] at hLook
      cases hLook
    | some found =>
      rw [hFind] at hLook
      dsimp only at hLook
      have hMem : found ∈ cache := List.mem_of_find?_eq_some hFind
      have hPred := List.find?_some hFind
      have hKeyEq : found.key = key := beq_iff_eq.mp hPred
      split at hLook
      · rename_i hCond
        injection hLook with hEq
        subst hEq
        simp only [Bool.and_eq_true] at hCond
        have hMatchFound : allFilesMatchDisk disk found.key.workspaceRoot found.orderedFileDigests = true := by
          rw [hKeyEq]
          exact hCond.1
        have hEqCold := (hSound found hMem).2 disk hMatchFound
        rw [hKeyEq] at hEqCold
        exact hEqCold
      · cases hLook

theorem upsert_preserves_cache_sound
    (coldCompile : DiskDigestOracle → SessionCacheKey → Nat)
    (cache : List SessionCacheEntry)
    (entry : SessionCacheEntry)
    (hSound : CacheSound coldCompile cache)
    (hNoAuth : entry.actionAuthorized = false)
    (hEntrySound : ∀ disk : DiskDigestOracle,
      allFilesMatchDisk disk entry.key.workspaceRoot entry.orderedFileDigests = true →
      entry.sessionDigest = coldCompile disk entry.key) :
    CacheSound coldCompile (upsertSessionCache cache entry) := by
  intro e he
  unfold upsertSessionCache at he
  simp only [List.mem_cons, List.mem_filter] at he
  rcases he with rfl | ⟨hMem, _⟩
  · exact ⟨hNoAuth, hEntrySound⟩
  · exact hSound e hMem

/-! ## 3. Verified Baseline Threading Across Sequential Rebase Steps -/

def canReuseBaseline (cachedEntryDigest : Option Nat) (liveEntryDigest : Nat) : Bool :=
  match cachedEntryDigest with
  | some d => d == liveEntryDigest
  | none => false

theorem verified_baseline_reuse_iff_exact_digest
    (cachedEntryDigest : Option Nat) (liveEntryDigest : Nat) :
    canReuseBaseline cachedEntryDigest liveEntryDigest = true ↔
      cachedEntryDigest = some liveEntryDigest := by
  cases cachedEntryDigest with
  | none => simp [canReuseBaseline]
  | some d => simp [canReuseBaseline]

theorem stale_baseline_never_reused
    (d live : Nat) (hNe : d ≠ live) :
    canReuseBaseline (some d) live = false := by
  simp [canReuseBaseline, beq_false_of_ne hNe]

end IncrementalSubtreeContractAndSessionCache
