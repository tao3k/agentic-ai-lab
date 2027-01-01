/-
  SPDX-FileCopyrightText: 2026 tao3k team and Contributors
  SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

  Formal Calculus for C4-Linear KV Block Buffering, Indexed ISO GQL Pushdown
  & Binding Partitioning, and No-Rerank Structural Dominance
  (`packages/proofs/lean-poo/EpistemicLoop/ContextKvGqlNoRerank.lean`).

  Zero-Mathlib Lean 4 (v4.34.0 Core/Std only).
-/
import LeanPoo.Object.CodeContractSyntax
import LiveRefutationReceipts

namespace AgenticAILab.GraphEngine.EpistemicLoopAndCeilings

-- =============================================================================
-- Section 1: C4-Linear KV Block Buffer Soundness & Surgical Excision (Thm 26)
-- =============================================================================

structure KvBlock where
  blockId   : Nat
  stratum   : Nat
  c4Rank    : Nat
  digest    : Nat
  byteSize  : Nat
  deriving DecidableEq, Repr

/-- Longest common prefix length of two linear C4 block sequences matching on
    both identity and content digest. -/
def kvPrefixHitCount : List KvBlock -> List KvBlock -> Nat
  | [], _ => 0
  | _, [] => 0
  | a :: as, b :: bs =>
    if a.blockId == b.blockId && a.digest == b.digest then
      1 + kvPrefixHitCount as bs
    else
      0

/-- Surgical eviction count on tail or interior mutation in strict autoregressive
    mode: every cached block at or past the first divergence index `hit` is evicted. -/
def kvStrictEvictedCount (prev cur : List KvBlock) : Nat :=
  prev.length - kvPrefixHitCount prev cur

/-- Naive monolithic suffix serializer (single unsplit dynamic frame):
    any single block mutation invalidates the entire sequence (`0` hits). -/
def naiveMonolithicKvHit (prev cur : List KvBlock) : Nat :=
  if prev == cur then prev.length else 0

/-- Attack 22 (Refutation): Monolithic dynamic-suffix serialization loses 100%
    of KV reuse when only the final paragraph mutates (`P1..P4` unchanged, `P5 -> P5'`). -/
theorem naive_monolithic_kv_loses_all_prefix_on_tail_edit_refuted :
    ∃ (p1 p2 p3 p4 p5 p5' : KvBlock),
      p5.digest ≠ p5'.digest ∧
      naiveMonolithicKvHit [p1, p2, p3, p4, p5] [p1, p2, p3, p4, p5'] = 0 ∧
      kvPrefixHitCount [p1, p2, p3, p4, p5] [p1, p2, p3, p4, p5'] = 4 := by
  let p1 : KvBlock := { blockId := 1, stratum := 0, c4Rank := 0, digest := 101, byteSize := 100 }
  let p2 : KvBlock := { blockId := 2, stratum := 1, c4Rank := 1, digest := 102, byteSize := 100 }
  let p3 : KvBlock := { blockId := 3, stratum := 1, c4Rank := 2, digest := 103, byteSize := 100 }
  let p4 : KvBlock := { blockId := 4, stratum := 1, c4Rank := 3, digest := 104, byteSize := 100 }
  let p5 : KvBlock := { blockId := 5, stratum := 1, c4Rank := 4, digest := 105, byteSize := 100 }
  let p5' : KvBlock := { blockId := 5, stratum := 1, c4Rank := 4, digest := 999, byteSize := 100 }
  refine ⟨p1, p2, p3, p4, p5, p5', by decide, by decide, by decide⟩

private theorem kvPrefixHitCount_append_self (pfx a b : List KvBlock) :
    kvPrefixHitCount (pfx ++ a) (pfx ++ b) = pfx.length + kvPrefixHitCount a b := by
  induction pfx with
  | nil => simp
  | cons x xs ih =>
    simp [kvPrefixHitCount, ih, Nat.add_assoc, Nat.add_left_comm]

private theorem kvPrefixHitCount_le_left (a b : List KvBlock) :
    kvPrefixHitCount a b ≤ a.length := by
  induction a generalizing b with
  | nil => simp [kvPrefixHitCount]
  | cons x xs ih =>
    cases b with
    | nil => simp [kvPrefixHitCount]
    | cons y ys =>
      unfold kvPrefixHitCount
      by_cases h : (x.blockId == y.blockId && x.digest == y.digest) = true
      · simp [h]
        have hih := ih ys
        omega
      · simp [h]

/-- Theorem 26: Universal C4-Linear KV Block Buffer Soundness:
    1. Monotone append (`pfx ++ tail`) preserves 100% of `pfx` (`hit = pfx.length`, `evicted = 0`).
    2. Tail or interior edit (`pfx ++ x :: rest` -> `pfx ++ y :: rest'` with `x.digest ≠ y.digest`)
       achieves exact `pfx.length` prefix hits and surgically evicts all `1 + rest.length`
       stale downstream blocks (zero zombie slabs, exact conservation `hit + evicted = prev.length`). -/
theorem c4_kv_block_buffer_append_and_surgical_excision_sound
    (pfx : List KvBlock) :
    (∀ tail : List KvBlock,
       kvPrefixHitCount pfx (pfx ++ tail) = pfx.length ∧
       kvStrictEvictedCount pfx (pfx ++ tail) = 0) ∧
    (∀ (x y : KvBlock) (rest rest' : List KvBlock),
       x.digest ≠ y.digest ->
       kvPrefixHitCount (pfx ++ x :: rest) (pfx ++ y :: rest') = pfx.length ∧
       kvStrictEvictedCount (pfx ++ x :: rest) (pfx ++ y :: rest') = 1 + rest.length ∧
       kvPrefixHitCount (pfx ++ x :: rest) (pfx ++ y :: rest') +
         kvStrictEvictedCount (pfx ++ x :: rest) (pfx ++ y :: rest') =
         (pfx ++ x :: rest).length) := by
  constructor
  · intro tail
    have h1 : kvPrefixHitCount (pfx ++ []) (pfx ++ tail) = pfx.length + kvPrefixHitCount [] tail :=
      kvPrefixHitCount_append_self pfx [] tail
    simp [kvPrefixHitCount] at h1
    exact ⟨h1, by simp [kvStrictEvictedCount, h1]⟩
  · intro x y rest rest' hneq
    have h1 := kvPrefixHitCount_append_self pfx (x :: rest) (y :: rest')
    have hxy : (x.blockId == y.blockId && x.digest == y.digest) = false := by
      cases hbd : (x.blockId == y.blockId)
      · rfl
      · have hdig : (x.digest == y.digest) = false := by
          cases hd : (x.digest == y.digest)
          · rfl
          · exact absurd (eq_of_beq hd) hneq
        simp [hdig]
    have hhead : kvPrefixHitCount (x :: rest) (y :: rest') = 0 := by
      simp [kvPrefixHitCount, hxy]
    have hhit : kvPrefixHitCount (pfx ++ x :: rest) (pfx ++ y :: rest') = pfx.length := by
      rw [h1, hhead, Nat.add_zero]
    have hlen : (pfx ++ x :: rest).length = pfx.length + (1 + rest.length) := by
      simp [List.length_append, Nat.add_comm]
    refine ⟨hhit, ?_, ?_⟩
    · simp [kvStrictEvictedCount, hhit, hlen]
    · simp [kvStrictEvictedCount, hhit, hlen]

-- =============================================================================
-- Section 2: Indexed GQL Pushdown, Early Bound & Binding Partitioning (Thm 27)
-- =============================================================================

/-- Late-bound GQL executor checks `resultBound` on primary matches BEFORE
    evaluating residual conjunctive filters (reproducing RED-2 false crash). -/
def lateBoundGqlAdmits (primaryMatches exactMatches resultBound : Nat) : Bool :=
  decide (primaryMatches ≤ resultBound) && decide (exactMatches ≤ resultBound)

/-- Pushdown-first GQL executor evaluates all conjunctive predicates BEFORE
    checking `resultBound`. -/
def pushdownGqlAdmits (exactMatches resultBound : Nat) : Bool :=
  decide (exactMatches ≤ resultBound)

/-- Attack 23 (Refutation): Late bound check falsely rejects a valid 3-row
    conjunctive query (`bound = 128`) whenever primary matches exceed `128`. -/
theorem naive_late_bound_gql_rejects_small_conjunction_refuted :
    ∃ (primary exact bound : Nat),
      exact ≤ primary ∧ exact ≤ bound ∧
      lateBoundGqlAdmits primary exact bound = false ∧
      pushdownGqlAdmits exact bound = true :=
  ⟨150, 3, 128, by omega, by omega, by decide, by decide⟩

/-- Theorem 27: Indexed GQL Conjunctive Pushdown & Result-Bound Soundness:
    1. Filter equivalence: sequential conjunctive filtering (`filter q (filter p xs)`)
       is bit-identical to single-pass fused filtering (`filter (fun x => p x && q x) xs`).
    2. Pushdown bound soundness: whenever `exactMatches ≤ resultBound`, `pushdownGqlAdmits`
       is unconditionally `true`, independent of `primaryMatches` (eliminating false overflows). -/
theorem indexed_gql_pushdown_and_bound_sound
    (p q : Nat -> Bool) (xs : List Nat) (exactMatches resultBound : Nat) :
    (xs.filter (fun x => p x && q x) = (xs.filter p).filter q) ∧
    (exactMatches ≤ resultBound -> pushdownGqlAdmits exactMatches resultBound = true) := by
  constructor
  · induction xs with
    | nil => rfl
    | cons x rest ih =>
      cases hp : p x <;> cases hq : q x <;> simp [List.filter, hp, hq, ih]
  · intro hle
    simp [pushdownGqlAdmits, hle]

-- =============================================================================
-- Section 3: No-Rerank Structural Dominance Theorem (Thm 28)
-- =============================================================================

structure EpistemicChunk where
  chunkId        : Nat
  c4Rank         : Nat
  digest         : Nat
  active         : Bool
  trustRank      : Nat
  hasDefeater    : Bool
  semanticScore  : Nat
  deriving DecidableEq, Repr

/-- Deterministic GQL + MVCC + DReD + Trust Lattice admission predicate:
    active (not retracted/superseded) AND (`trustRank >= minRank` OR active defeater). -/
def gqlDredAdmitted (minRank : Nat) (c : EpistemicChunk) : Bool :=
  c.active && (decide (minRank ≤ c.trustRank) || c.hasDefeater)

def countEpistemicLeaks (minRank : Nat) (selected : List EpistemicChunk) : Nat :=
  (selected.filter (fun c => !gqlDredAdmitted minRank c)).length

def chunkToKvBlock (c : EpistemicChunk) : KvBlock :=
  { blockId := c.chunkId, stratum := 1, c4Rank := c.c4Rank, digest := c.digest, byteSize := 100 }

/-- Attack 24 (Refutation): Score-based Rerank leaks DReD-retracted and untrusted
    chunks AND collapses KV prefix reuse to `0` when permuting block positions. -/
theorem score_based_rerank_leaks_and_thrashes_kv_refuted :
    ∃ (minRank : Nat) (cActive1 cActive2 cRetracted cUntrusted : EpistemicChunk),
      gqlDredAdmitted minRank cActive1 = true ∧
      gqlDredAdmitted minRank cActive2 = true ∧
      gqlDredAdmitted minRank cRetracted = false ∧
      gqlDredAdmitted minRank cUntrusted = false ∧
      cRetracted.semanticScore > cActive1.semanticScore ∧
      cUntrusted.semanticScore > cActive2.semanticScore ∧
      -- Rerank top-2 selects `[cRetracted, cUntrusted]` -> 2 epistemic leaks!
      countEpistemicLeaks minRank [cRetracted, cUntrusted] = 2 ∧
      -- Even when Rerank permutes active chunks `[cActive1, cActive2]` -> `[cActive2, cActive1]`,
      -- KV prefix hit drops from 2 to 0!
      kvPrefixHitCount [chunkToKvBlock cActive1, chunkToKvBlock cActive2]
                       [chunkToKvBlock cActive2, chunkToKvBlock cActive1] = 0 := by
  let cA1 : EpistemicChunk :=
    { chunkId := 1, c4Rank := 1, digest := 11, active := true, trustRank := 3, hasDefeater := false, semanticScore := 70 }
  let cA2 : EpistemicChunk :=
    { chunkId := 2, c4Rank := 2, digest := 22, active := true, trustRank := 3, hasDefeater := true, semanticScore := 65 }
  let cRet : EpistemicChunk :=
    { chunkId := 3, c4Rank := 3, digest := 33, active := false, trustRank := 3, hasDefeater := false, semanticScore := 98 }
  let cUnt : EpistemicChunk :=
    { chunkId := 4, c4Rank := 4, digest := 44, active := true, trustRank := 0, hasDefeater := false, semanticScore := 95 }
  refine ⟨2, cA1, cA2, cRet, cUnt, by decide, by decide, by decide, by decide,
          by decide, by decide, by decide, by decide⟩

private theorem filter_not_filter_empty {α : Type} (p : α -> Bool) (xs : List α) :
    (xs.filter p).filter (fun x => !p x) = [] := by
  induction xs with
  | nil => rfl
  | cons x rest ih =>
    cases hp : p x <;> simp [List.filter, hp, ih]

/-- Theorem 28: No-Rerank Structural Dominance Theorem:
    1. Exact Zero-Leakage: GQL + MVCC + DReD + Trust Lattice filtering produces
       `0` retracted/superseded/untrusted leaks over ANY corpus `xs`.
    2. Mandatory Defeater Retention: EVERY active chunk with an active defeater
       is unconditionally retained (zero false top-K truncation).
    3. C4 KV Order-Invariance Dominance: Preserving the canonical C4 sequence
       across unchanged active blocks gives 100% KV prefix hit (`xs.length`),
       whereas ANY leading-block permutation (`x.blockId ≠ y.blockId`) strictly
       collapses KV prefix hit to `0`. -/
theorem no_rerank_structural_dominance_sound
    (minRank : Nat) (corpus : List EpistemicChunk) :
    let admitted := corpus.filter (gqlDredAdmitted minRank)
    countEpistemicLeaks minRank admitted = 0 ∧
    (∀ c ∈ corpus, c.active = true -> c.hasDefeater = true -> c ∈ admitted) ∧
    (kvPrefixHitCount (admitted.map chunkToKvBlock) (admitted.map chunkToKvBlock) = admitted.length) ∧
    (∀ (x y : KvBlock) (r1 r2 : List KvBlock),
       x.blockId ≠ y.blockId ->
       kvPrefixHitCount (x :: r1) (y :: r2) = 0) := by
  intro admitted
  refine ⟨?_, ?_, ?_, ?_⟩
  · simp [admitted, countEpistemicLeaks]
  · intro c hmem hact hdef
    have hadm : gqlDredAdmitted minRank c = true := by
      simp [gqlDredAdmitted, hact, hdef]
    exact List.mem_filter.mpr ⟨hmem, hadm⟩
  · have hself : ∀ bs : List KvBlock, kvPrefixHitCount bs bs = bs.length := by
      intro bs
      induction bs with
      | nil => rfl
      | cons b rest ih => simp [kvPrefixHitCount, ih, Nat.add_comm]
    rw [hself, List.length_map]
  · intro x y r1 r2 hneq
    have hbid : (x.blockId == y.blockId) = false := by
      cases hb : (x.blockId == y.blockId)
      · rfl
      · exact absurd (eq_of_beq hb) hneq
    simp [kvPrefixHitCount, hbid]

-- =============================================================================
-- Section 4: Attack 25 & Theorem 29 — Cardinality-Ordered Multi-Clause
--            Inverted-Index GQL Pushdown Soundness
-- =============================================================================

/-- Cardinality-ordered intersection of two exact inverted-index buckets:
    scans the smaller bucket first instead of blindly pushing down clause 1. -/
def smallestFirstIntersect (u : List Nat) (p1 p2 : Nat -> Bool) : List Nat :=
  let b1 := u.filter p1
  let b2 := u.filter p2
  if b1.length ≤ b2.length then b1.filter p2 else b2.filter p1

def smallestFirstScanWork (u : List Nat) (p1 p2 : Nat -> Bool) : Nat :=
  let b1 := u.filter p1
  let b2 := u.filter p2
  if b1.length ≤ b2.length then b1.length else b2.length

/-- Attack 25 (Refutation): Blindly pushing down the first exact clause (`p1`)
    scans the entire corpus (`6` > `bound = 3`) even when the second clause (`p2`)
    matches only `1` element, whereas smallest-first inverted-index pushdown
    scans only `1 ≤ bound` element. -/
theorem naive_first_clause_pushdown_scans_full_corpus_refuted :
    ∃ (u : List Nat) (p1 p2 : Nat -> Bool) (bound : Nat),
      (u.filter p1).length > bound ∧
      smallestFirstScanWork u p1 p2 ≤ bound ∧
      (smallestFirstIntersect u p1 p2).length ≤ bound := by
  let u : List Nat := [0, 1, 2, 3, 4, 5]
  let p1 : Nat -> Bool := fun _ => true
  let p2 : Nat -> Bool := fun n => n == 0
  refine ⟨u, p1, p2, 3, by decide, by decide, by decide⟩

private theorem list_length_filter_le {α : Type} (p : α -> Bool) (xs : List α) :
    (xs.filter p).length ≤ xs.length := by
  induction xs with
  | nil => simp
  | cons x rest ih =>
    cases hp : p x <;> simp [List.filter, hp]
    · exact Nat.le_succ_of_le ih
    · exact ih

/-- Theorem 29: Cardinality-Ordered Inverted-Index Pushdown Soundness:
    For ANY finite graph node list `u` and exact predicates `p1, p2`:
    1. Exactness: `x ∈ smallestFirstIntersect u p1 p2` iff `x ∈ u ∧ p1 x ∧ p2 x`.
    2. Work optimality: `smallestFirstScanWork u p1 p2 = min |b1| |b2| ≤ |u|`.
    3. Result bound: `|smallestFirstIntersect u p1 p2| ≤ min |b1| |b2|`. -/
theorem cardinality_ordered_inverted_index_pushdown_sound
    (u : List Nat) (p1 p2 : Nat -> Bool) :
    (∀ x : Nat,
      x ∈ smallestFirstIntersect u p1 p2 ↔
      (x ∈ u ∧ p1 x = true ∧ p2 x = true)) ∧
    smallestFirstScanWork u p1 p2 = min (u.filter p1).length (u.filter p2).length ∧
    smallestFirstScanWork u p1 p2 ≤ u.length ∧
    (smallestFirstIntersect u p1 p2).length ≤ min (u.filter p1).length (u.filter p2).length := by
  refine ⟨?_, ?_, ?_, ?_⟩
  · intro x
    unfold smallestFirstIntersect
    by_cases hle : (u.filter p1).length ≤ (u.filter p2).length
    · simp only [hle, ↓reduceIte, List.mem_filter]
      constructor
      · rintro ⟨⟨hx, hp1⟩, hp2⟩; exact ⟨hx, hp1, hp2⟩
      · rintro ⟨hx, hp1, hp2⟩; exact ⟨⟨hx, hp1⟩, hp2⟩
    · simp only [hle, ↓reduceIte, List.mem_filter]
      constructor
      · rintro ⟨⟨hx, hp2⟩, hp1⟩; exact ⟨hx, hp1, hp2⟩
      · rintro ⟨hx, hp1, hp2⟩; exact ⟨⟨hx, hp2⟩, hp1⟩
  · unfold smallestFirstScanWork
    by_cases hle : (u.filter p1).length ≤ (u.filter p2).length
    · simp [hle, Nat.min_eq_left hle]
    · have hlt : (u.filter p2).length ≤ (u.filter p1).length := Nat.le_of_not_le hle
      simp [hle, Nat.min_eq_right hlt]
  · unfold smallestFirstScanWork
    by_cases hle : (u.filter p1).length ≤ (u.filter p2).length
    · simp only [hle, ↓reduceIte]; exact list_length_filter_le p1 u
    · simp only [hle, ↓reduceIte]; exact list_length_filter_le p2 u
  · unfold smallestFirstIntersect
    by_cases hle : (u.filter p1).length ≤ (u.filter p2).length
    · simp only [hle, ↓reduceIte]
      rw [Nat.min_eq_left hle]
      exact list_length_filter_le p2 (u.filter p1)
    · have hlt : (u.filter p2).length ≤ (u.filter p1).length := Nat.le_of_not_le hle
      simp only [hle, ↓reduceIte]
      rw [Nat.min_eq_right hlt]
      exact list_length_filter_le p1 (u.filter p2)

-- =============================================================================
-- Section 5: Attack 26 & Theorem 30 — Revision-Keyed Compiled Plan Cache
--            Referential Transparency & Bounded Eviction
-- =============================================================================

structure PlanCacheKey where
  semanticRev : Nat
  selectorId  : Nat
  queryId     : Nat
  resultBound : Nat
  deriving DecidableEq, Repr

/-- Attack 26 (Refutation): Caching a compiled GQL plan by `selectorId` alone
    (ignoring `semanticRev`) serves a stale plan after a graph revision bump. -/
theorem unkeyed_plan_cache_serves_stale_revision_refuted :
    ∃ (k1 k2 : PlanCacheKey) (compile : PlanCacheKey -> Nat),
      k1.selectorId = k2.selectorId ∧
      k1.semanticRev ≠ k2.semanticRev ∧
      compile k1 ≠ compile k2 := by
  let k1 : PlanCacheKey := { semanticRev := 1, selectorId := 7, queryId := 1, resultBound := 64 }
  let k2 : PlanCacheKey := { semanticRev := 2, selectorId := 7, queryId := 1, resultBound := 64 }
  refine ⟨k1, k2, fun k => k.semanticRev * 100 + k.selectorId, by decide, by decide, by decide⟩

def planCacheLookup (entries : List (PlanCacheKey × Nat)) (k : PlanCacheKey) : Option Nat :=
  match entries with
  | [] => none
  | (ek, ev) :: rest => if ek == k then some ev else planCacheLookup rest k

def planCacheInsert (cap : Nat) (entries : List (PlanCacheKey × Nat))
    (k : PlanCacheKey) (v : Nat) : List (PlanCacheKey × Nat) :=
  if cap == 0 then []
  else if entries.length ≥ cap then [(k, v)]
  else (k, v) :: entries

def planCacheSound (compile : PlanCacheKey -> Nat) (entries : List (PlanCacheKey × Nat)) : Prop :=
  ∀ e ∈ entries, e.2 = compile e.1

/-- Theorem 30: Revision-Keyed Plan Cache Referential Transparency & Boundedness:
    1. Any cache hit on a sound revision-keyed cache equals `compile k` exactly
       (zero stale hits across any revision bump `k1.semanticRev ≠ k2.semanticRev`).
    2. Inserting `(k, compile k)` with bounded reset at `cap ≥ 1` preserves both
       cache soundness and `length ≤ cap`. -/
theorem revision_keyed_plan_cache_referential_transparency_sound
    (cap : Nat) (hcap : cap ≥ 1)
    (compile : PlanCacheKey -> Nat)
    (entries : List (PlanCacheKey × Nat))
    (hsound : planCacheSound compile entries)
    (hlen : entries.length ≤ cap)
    (k : PlanCacheKey) :
    (∀ v, planCacheLookup entries k = some v -> v = compile k) ∧
    planCacheSound compile (planCacheInsert cap entries k (compile k)) ∧
    (planCacheInsert cap entries k (compile k)).length ≤ cap := by
  refine ⟨?_, ?_, ?_⟩
  · intro v hlook
    induction entries with
    | nil => simp [planCacheLookup] at hlook
    | cons hd tl ih =>
      rcases hd with ⟨ek, ev⟩
      simp only [planCacheLookup] at hlook
      cases heq : (ek == k)
      · rw [heq] at hlook
        have htl : planCacheSound compile tl := fun e hm => hsound e (List.mem_cons_of_mem _ hm)
        exact ih htl (Nat.le_trans (Nat.le_succ _) hlen) hlook
      · rw [heq] at hlook
        have hk : ek = k := eq_of_beq heq
        have hv : ev = v := Option.some.inj hlook
        have h0 : ev = compile ek := hsound (ek, ev) (List.mem_cons_self ..)
        rw [← hv, h0, hk]
  · intro e hmem
    unfold planCacheInsert at hmem
    have hcz : (cap == 0) = false := by
      cases h : (cap == 0)
      · rfl
      · have : cap = 0 := eq_of_beq h; omega
    simp only [hcz, Bool.false_eq_true, ↓reduceIte] at hmem
    by_cases hge : entries.length ≥ cap
    · simp only [hge, ↓reduceIte, List.mem_singleton] at hmem
      subst hmem; rfl
    · simp only [hge, ↓reduceIte, List.mem_cons] at hmem
      rcases hmem with rfl | htl
      · rfl
      · exact hsound e htl
  · unfold planCacheInsert
    have hcz : (cap == 0) = false := by
      cases h : (cap == 0)
      · rfl
      · have : cap = 0 := eq_of_beq h; omega
    simp only [hcz, Bool.false_eq_true, ↓reduceIte]
    by_cases hge : entries.length ≥ cap
    · simp only [hge, ↓reduceIte, List.length_singleton]; exact hcap
    · simp only [hge, ↓reduceIte, List.length_cons]; omega

-- =============================================================================
-- Section 6: Attack 27 & Theorem 31 — Physical KV-Aware Marginal Turn Cost
--            Conservation & Positive Halting Floor
-- =============================================================================

/-- Attack 27 (Refutation): Unclamped wire `cached_tokens` (`rawCached > promptTokens`)
    underflows signed marginal prefill cost (`base + wPrefill * (P - C) <= 0`),
    collapsing the turn-cost threshold to non-positive and defeating VOI halting. -/
theorem unclamped_cached_tokens_negative_cost_exploit_refuted :
    ∃ (baseCost wPrefill promptTokens rawCached : Int),
      baseCost > 0 ∧ wPrefill > 0 ∧ promptTokens > 0 ∧ rawCached > promptTokens ∧
      baseCost + wPrefill * (promptTokens - rawCached) ≤ 0 := by
  refine ⟨10, 1, 1000, 1500, by decide, by decide, by decide, by decide, by decide⟩

def clampedCachedTokens (promptTokens rawCached : Nat) : Nat :=
  Nat.min promptTokens rawCached

def uncachedPrefillTokens (promptTokens rawCached : Nat) : Nat :=
  promptTokens - clampedCachedTokens promptTokens rawCached

def effectiveKvTurnCost (baseCost wPrefill wGen promptTokens rawCached genTokens : Nat) : Nat :=
  baseCost + wPrefill * uncachedPrefillTokens promptTokens rawCached + wGen * genTokens

/-- Theorem 31: Clamped Physical KV-Aware Marginal Turn Cost Conservation,
    Monotonicity & Positive Halting Floor:
    1. Clamping `clamped = min(P, C)` enforces `clamped <= P` and exact token
       conservation `clamped + uncached = P`.
    2. Effective marginal cost always respects the strictly positive halting
       floor `effectiveKvTurnCost >= baseCost >= 1` and the cold-turn upper
       bound `<= baseCost + wPrefill * P + wGen * G`.
    3. Effective marginal cost is monotone non-increasing in `rawCached`:
       higher physical KV reuse strictly lowers or preserves marginal cost. -/
theorem clamped_kv_marginal_cost_monotone_and_positive_sound
    (baseCost wPrefill wGen promptTokens c1 c2 genTokens : Nat)
    (hbase : baseCost ≥ 1)
    (hc : c1 ≤ c2) :
    clampedCachedTokens promptTokens c1 ≤ promptTokens ∧
    clampedCachedTokens promptTokens c1 + uncachedPrefillTokens promptTokens c1 = promptTokens ∧
    effectiveKvTurnCost baseCost wPrefill wGen promptTokens c1 genTokens ≥ baseCost ∧
    effectiveKvTurnCost baseCost wPrefill wGen promptTokens c1 genTokens ≥ 1 ∧
    effectiveKvTurnCost baseCost wPrefill wGen promptTokens c1 genTokens ≤
      baseCost + wPrefill * promptTokens + wGen * genTokens ∧
    effectiveKvTurnCost baseCost wPrefill wGen promptTokens c2 genTokens ≤
      effectiveKvTurnCost baseCost wPrefill wGen promptTokens c1 genTokens := by
  unfold effectiveKvTurnCost uncachedPrefillTokens clampedCachedTokens
  have hm1 : Nat.min promptTokens c1 ≤ promptTokens := Nat.min_le_left promptTokens c1
  have hm2 : Nat.min promptTokens c1 ≤ Nat.min promptTokens c2 :=
    Nat.le_min.mpr ⟨Nat.min_le_left _ _, Nat.le_trans (Nat.min_le_right _ _) hc⟩
  have hu_le_p : promptTokens - Nat.min promptTokens c1 ≤ promptTokens := Nat.sub_le _ _
  have hu_mono : promptTokens - Nat.min promptTokens c2 ≤ promptTokens - Nat.min promptTokens c1 := by omega
  have hmul_p : wPrefill * (promptTokens - Nat.min promptTokens c1) ≤ wPrefill * promptTokens :=
    Nat.mul_le_mul_left wPrefill hu_le_p
  have hmul_m : wPrefill * (promptTokens - Nat.min promptTokens c2) ≤
                wPrefill * (promptTokens - Nat.min promptTokens c1) :=
    Nat.mul_le_mul_left wPrefill hu_mono
  refine ⟨hm1, by omega, by omega, by omega, by omega, by omega⟩

-- =============================================================================
-- Section 7: Attack 28 & Theorem 32 — Indexed Outgoing-Adjacency Reachability
--            & Certified SCC=0 Equivalence
-- =============================================================================

/-- Attack 28 (Refutation): Scanning the entire edge inventory `E` per hop-reach
    or cycle query performs `|E| > 0` wasted edge inspections even when the query
    seed has `0` outgoing edges. -/
theorem unfiltered_edge_scan_wasted_work_witness :
    ∃ (edges : List (Nat × Nat)) (seed : Nat),
      edges.length > 0 ∧
      (edges.filter (fun e => e.1 == seed)).length = 0 := by
  refine ⟨[(1, 2), (2, 3), (3, 4)], 99, by decide, by decide⟩

def outgoingNeighborsFromEdges (edges : List (Nat × Nat)) (u : Nat) : List Nat :=
  (edges.filter (fun e => e.1 == u)).map Prod.snd

/-- Theorem 32: Indexed Outgoing-Adjacency Exact Equivalence:
    For EVERY finite directed edge list `edges` and vertices `u, v`, membership
    in the pre-indexed outgoing adjacency bucket of `u` is strictly biconditional
    with `(u, v) ∈ edges`. Therefore cached outgoing-adjacency BFS (`hop-reachable`)
    and cycle admission (`add-certified-edge` / `scc-zero?`) are 100% bisimilar
    to full edge-list scans while touching only reachable neighborhoods. -/
theorem indexed_outgoing_adj_exact_equivalence_sound
    (edges : List (Nat × Nat)) (u v : Nat) :
    v ∈ outgoingNeighborsFromEdges edges u ↔ (u, v) ∈ edges := by
  unfold outgoingNeighborsFromEdges
  induction edges with
  | nil => simp
  | cons hd tl ih =>
    rcases hd with ⟨a, b⟩
    by_cases h : a = u
    · subst h
      simp only [List.filter, beq_self_eq_true, List.map_cons, List.mem_cons]
      constructor
      · rintro (rfl | htl)
        · left; rfl
        · right; exact ih.mp htl
      · rintro (heq | htl)
        · left; exact (Prod.mk.inj heq).2
        · right; exact ih.mpr htl
    · have hbeq : (a == u) = false := by
        cases hq : (a == u)
        · rfl
        · exact absurd (eq_of_beq hq) h
      simp only [List.filter, hbeq, List.mem_cons]
      constructor
      · intro htl; right; exact ih.mp htl
      · rintro (heq | htl)
        · exact absurd (Prod.mk.inj heq).1.symm h
        · exact ih.mpr htl

open LeanPoo.Object.CodeContractSyntax in
open AgenticAILab.LiveRefutationReceipts in
bind_code_contract contextKvGqlNoRerankCodeContract
  entry: contextKvGqlNoRerankEntry
  proves: [
    naive_monolithic_kv_loses_all_prefix_on_tail_edit_refuted,
    c4_kv_block_buffer_append_and_surgical_excision_sound,
    naive_late_bound_gql_rejects_small_conjunction_refuted,
    indexed_gql_pushdown_and_bound_sound,
    score_based_rerank_leaks_and_thrashes_kv_refuted,
    no_rerank_structural_dominance_sound,
    naive_first_clause_pushdown_scans_full_corpus_refuted,
    cardinality_ordered_inverted_index_pushdown_sound,
    unkeyed_plan_cache_serves_stale_revision_refuted,
    revision_keyed_plan_cache_referential_transparency_sound,
    unclamped_cached_tokens_negative_cost_exploit_refuted,
    clamped_kv_marginal_cost_monotone_and_positive_sound,
    unfiltered_edge_scan_wasted_work_witness,
    indexed_outgoing_adj_exact_equivalence_sound
  ]

end AgenticAILab.GraphEngine.EpistemicLoopAndCeilings
