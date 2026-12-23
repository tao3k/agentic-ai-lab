/-
  SPDX-FileCopyrightText: 2026 tao3k team and Contributors
  SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

  Formal Calculus for C4-Linear KV Block Buffering, Indexed ISO GQL Pushdown
  & Binding Partitioning, and No-Rerank Structural Dominance
  (`packages/proofs/lean-poo/EpistemicLoop/ContextKvGqlNoRerank.lean`).

  Zero-Mathlib Lean 4 (v4.34.0 Core/Std only).
-/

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

end AgenticAILab.GraphEngine.EpistemicLoopAndCeilings
