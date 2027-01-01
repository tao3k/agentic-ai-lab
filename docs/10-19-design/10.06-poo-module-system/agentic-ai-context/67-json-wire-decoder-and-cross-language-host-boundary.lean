-- SPDX-FileCopyrightText: 2026 tao3k team and Contributors
-- SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

import «66-org-context-session-fleet-workspace-host»

/-!
# Slice 67: Fail-Closed JSON Wire Decoder, Host Exit-Code Homomorphism &
#           Cross-Language Client Non-Escalation Boundary

Formal kernel backing Stage 8:
  - `modules/graph-engine/features/sqlite-turso/org-workspace-host.ss`
    (JSON decoding for `project-and-commit`, `apply-edits`, `claim`, `handover`,
     `fleet-rebase` & POSIX exit code homomorphism in `org-workspace-host-cli-main`)
  - `packages/python-runtime/src/agentic_ai_lab_runtime/_org_context_host.py`
    (typed thin Python client `OrgContextWorkspaceClient` enforcing zero-authority
     wire validation and Fail-Closed rejection on non-zero exit or tampered flags)

Proves three cross-language boundary laws:
  1. **Fail-Closed JSON Role & Edit-Batch Decoding**:
     Unknown trust roles NEVER silently default to any authority tier; a single
     malformed or unknown edit op rejects the ENTIRE batch (zero partial apply).
  2. **Host Exit-Code Homomorphism & Client Non-Escalation**:
     Rejected host verdicts ALWAYS exit non-zero (`2`); a client consumer
     unconditionally rejects ANY wire payload claiming `actionAuthorized = true`.
  3. **End-to-End Cross-Language Delegation Safety (Slices 66 + 67)**:
     If EITHER JSON wire decoding fails OR ANY Slice 66 persistent workspace guard
     fails, BOTH SQLite WAL and on-disk workspace bytes remain bit-for-bit invariant
     AND the CLI exits with status `2` (`≠ 0`).
-/

namespace JsonWireCrossLanguageHostBoundary

open OrgContextSessionFleetHost

/-! ## Section 1: Fail-Closed JSON Trust-Role & Edit-Op Batch Decoder -/

inductive DecodedTrustRole where
  | modelProposal
  | observedFact
  | userIntent
  deriving DecidableEq, Repr

def decodeTrustRole (raw : String) : Option DecodedTrustRole :=
  if raw == "model-proposal" then some .modelProposal
  else if raw == "observed-fact" then some .observedFact
  else if raw == "user-intent" then some .userIntent
  else none

theorem unknown_trust_role_never_decodes
    (raw : String)
    (h1 : raw ≠ "model-proposal")
    (h2 : raw ≠ "observed-fact")
    (h3 : raw ≠ "user-intent") :
    decodeTrustRole raw = none := by
  simp [decodeTrustRole, h1, h2, h3]

inductive DecodedEditKind where
  | setTodo
  | upsertProperties
  | deleteProperties
  | setCheckbox
  | appendSection
  deriving DecidableEq, Repr

def decodeEditKind (raw : String) : Option DecodedEditKind :=
  if raw == "set-todo" then some .setTodo
  else if raw == "upsert-properties" then some .upsertProperties
  else if raw == "delete-properties" then some .deleteProperties
  else if raw == "set-checkbox" then some .setCheckbox
  else if raw == "append-section" then some .appendSection
  else none

def decodeEditBatch : List String → Option (List DecodedEditKind)
  | [] => some []
  | op :: rest =>
      match decodeEditKind op, decodeEditBatch rest with
      | some k, some ks => some (k :: ks)
      | _, _ => none

theorem malformed_op_rejects_entire_edit_batch
    (rawOps : List String) (badOp : String)
    (hMem : badOp ∈ rawOps)
    (hBad : decodeEditKind badOp = none) :
    decodeEditBatch rawOps = none := by
  induction rawOps with
  | nil =>
      cases hMem
  | cons hd tl ih =>
      simp only [decodeEditBatch]
      cases hMem with
      | head =>
          simp [hBad]
      | tail _ hTl =>
          have hRest : decodeEditBatch tl = none := ih hTl
          cases decodeEditKind hd <;> simp [hRest]

/-! ## Section 2: Host Exit-Code Homomorphism & Client Non-Escalation -/

def emitHostExitCode (ok : Bool) : Nat :=
  if ok then 0 else 2

theorem rejected_verdict_always_nonzero_exit :
    emitHostExitCode false ≠ 0 := by
  decide

theorem zero_exit_implies_host_ok (ok : Bool)
    (hZero : emitHostExitCode ok = 0) :
    ok = true := by
  cases ok
  · simp [emitHostExitCode] at hZero
  · rfl

structure HostWireResponse where
  exitCode : Nat
  ok : Bool
  actionAuthorized : Bool
  deriving DecidableEq, Repr

inductive ClientWireError where
  | authorityEscalationBlocked
  | inconsistentExitCode
  deriving DecidableEq, Repr

def validateClientWireResponse (resp : HostWireResponse) : Except ClientWireError Bool :=
  if resp.actionAuthorized then
    .error .authorityEscalationBlocked
  else if resp.ok && resp.exitCode != 0 then
    .error .inconsistentExitCode
  else if !resp.ok && resp.exitCode == 0 then
    .error .inconsistentExitCode
  else
    .ok resp.ok

theorem client_blocks_any_action_authorized_claim
    (resp : HostWireResponse)
    (hEsc : resp.actionAuthorized = true) :
    validateClientWireResponse resp = .error .authorityEscalationBlocked := by
  simp [validateClientWireResponse, hEsc]

theorem client_ok_true_guarantees_inert_and_zero_exit
    (resp : HostWireResponse)
    (hVal : validateClientWireResponse resp = .ok true) :
    resp.actionAuthorized = false ∧ resp.ok = true ∧ resp.exitCode = 0 := by
  unfold validateClientWireResponse at hVal
  by_cases hAuth : resp.actionAuthorized = true
  · simp [hAuth] at hVal
  · simp only [hAuth, Bool.false_eq_true, ↓reduceIte] at hVal
    have hAuthF : resp.actionAuthorized = false := by
      cases h : resp.actionAuthorized <;> simp_all
    cases hOk : resp.ok with
    | false =>
        by_cases hExit : resp.exitCode = 0 <;> simp [hOk, hExit] at hVal
    | true =>
        by_cases hExit : resp.exitCode = 0
        · exact ⟨hAuthF, rfl, hExit⟩
        · simp [hOk, hExit] at hVal

/-! ## Section 3: Cross-Language Delegation Safety (Slices 66 + 67) -/

def executeCrossLanguageMutation
    (st : PersistentWorkspaceState)
    (rawRole : String)
    (rawOps : List String)
    (guards : FleetCommitGuards)
    (mergedAfterDigest : Digest) :
    Nat × Bool × PersistentWorkspaceState :=
  match decodeTrustRole rawRole, decodeEditBatch rawOps with
  | some _, some _ =>
      let res := commitFleetBatch st guards mergedAfterDigest
      (emitHostExitCode res.1, res.1, res.2)
  | _, _ =>
      (emitHostExitCode false, false, st)

theorem cross_language_decode_failure_preserves_wal_and_disk_with_exit_2
    (st : PersistentWorkspaceState)
    (rawRole : String)
    (rawOps : List String)
    (guards : FleetCommitGuards)
    (mergedAfterDigest : Digest)
    (hFail : decodeTrustRole rawRole = none ∨ decodeEditBatch rawOps = none) :
    executeCrossLanguageMutation st rawRole rawOps guards mergedAfterDigest =
      (2, false, st) := by
  unfold executeCrossLanguageMutation
  rcases hFail with hRole | hBatch
  · simp [hRole, emitHostExitCode]
  · cases decodeTrustRole rawRole <;> simp [hBatch, emitHostExitCode]

theorem cross_language_guard_failure_preserves_wal_and_disk_with_exit_2
    (st : PersistentWorkspaceState)
    (rawRole : String)
    (rawOps : List String)
    (guards : FleetCommitGuards)
    (mergedAfterDigest : Digest)
    (hFail :
      guards.allPairsAnchorDisjoint = false ∨
      guards.zeroForeignLeaseViolations = false ∨
      guards.importDigestFresh = false ∨
      guards.allContractsAdmitted = false ∨
      guards.casBeforeDigestMatches = false ∨
      guards.pathConfinedNoSymlink = false) :
    executeCrossLanguageMutation st rawRole rawOps guards mergedAfterDigest =
      (2, false, st) := by
  unfold executeCrossLanguageMutation
  have hCommit := fleet_guard_failure_preserves_wal_and_disk st guards mergedAfterDigest hFail
  cases hR : decodeTrustRole rawRole <;> cases hB : decodeEditBatch rawOps <;>
    simp [hCommit, emitHostExitCode]

end JsonWireCrossLanguageHostBoundary
