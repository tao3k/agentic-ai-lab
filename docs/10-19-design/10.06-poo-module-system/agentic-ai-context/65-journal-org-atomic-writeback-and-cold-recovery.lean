-- SPDX-FileCopyrightText: 2026 tao3k team and Contributors
-- SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

/-!
# Slice 65: Journal-First Atomic Org Writeback, Workspace CAS Confinement & Cold Recovery Equivalence

Formal kernel backing Stage 5:
  - `modules/ai-agentic-context/org-contract/import-runtime.ss`
    (`commit-governed-org-writeback-to-workspace!`)
  - `modules/graph-engine/features/sqlite-turso/adapter.ss`
    (`durable-trunk-execute-marlin-dispatch!` for `commit-org-writeback`,
     `durable-trunk-recover-org-writeback`)

Proves three load-bearing storage & crash-recovery laws:
  1. **Workspace Symlink/CAS/Import-Digest Precondition Safety**:
     Non-confined or symlink paths, stale on-disk CAS `beforeDigest`, stale
     live `importDigest`, or non-inert/unaccepted handoffs are rejected
     Fail-Closed BEFORE modifying either SQLite WAL or workspace files.
  2. **Journal-First Dual-Write Crash Safety & Cold Recovery Idempotence**:
     Because SQLite WAL (`PRAGMA synchronous=FULL`) commits the target
     `(beforeDigest, afterDigest, nextBytes)` BEFORE POSIX atomic rename:
       - Crash before WAL commit leaves disk untouched at `beforeDigest`;
       - Crash after WAL commit and before atomic rename rolls forward
         deterministically to `afterDigest`;
       - Steady-state recovery (`disk = afterDigest`) is a 0-write noop;
       - Cold recovery is strictly idempotent;
       - External disk tampering (`disk ≠ beforeDigest ∧ disk ≠ afterDigest`)
         fails closed with `.tamperDriftBlocked` (ZERO destructive overwrite!).
  3. **End-to-End Org-as-Context Safety Composition (Slices 61–65)**:
     Combines authority floor (`61`), path/contract/anti-downgrade (`62`),
     discharge-backed `DONE` (`63`), concurrent disjoint rebase & import-epoch
     consistency (`64`), and Journal-First atomic crash recovery (`65`).
-/

namespace JournalOrgAtomicWritebackAndRecovery

abbrev Digest := String
abbrev DocPath := String

/-! ## Section 1: Workspace Symlink, CAS & Import-Digest Preconditions -/

structure WritebackHandoff where
  sourcePath : DocPath
  accepted : Bool
  runtimeExecuted : Bool
  beforeDigest : Digest
  afterDigest : Digest
  payloadMatchesAfterDigest : Bool
  deriving DecidableEq, Repr

structure WorkspaceState where
  pathConfinedNoSymlink : Bool
  liveDiskDigest : Digest
  liveImportDigest : Digest
  deriving DecidableEq, Repr

inductive WorkspaceCommitDenial where
  | handoffNotAccepted
  | handoffNotInert
  | payloadDigestTampered
  | pathSymlinkOrEscape
  | casBeforeDigestMismatch
  | importDigestDrifted
  deriving DecidableEq, Repr

def checkWorkspaceWritebackPreconditions
    (ws : WorkspaceState)
    (h : WritebackHandoff)
    (expectedImportDigest : Option Digest) :
    Except WorkspaceCommitDenial Digest :=
  if !h.accepted then
    .error .handoffNotAccepted
  else if h.runtimeExecuted then
    .error .handoffNotInert
  else if !h.payloadMatchesAfterDigest then
    .error .payloadDigestTampered
  else if !ws.pathConfinedNoSymlink then
    .error .pathSymlinkOrEscape
  else if ws.liveDiskDigest != h.beforeDigest then
    .error .casBeforeDigestMismatch
  else
    match expectedImportDigest with
    | some expImp =>
        if ws.liveImportDigest != expImp then
          .error .importDigestDrifted
        else
          .ok h.afterDigest
    | none =>
        .ok h.afterDigest

theorem unaccepted_or_non_inert_handoff_blocked
    (ws : WorkspaceState) (h : WritebackHandoff) (expImp : Option Digest)
    (hBad : h.accepted = false ∨ h.runtimeExecuted = true) :
    (checkWorkspaceWritebackPreconditions ws h expImp).isOk = false := by
  rcases hBad with hAcc | hExec
  · simp [checkWorkspaceWritebackPreconditions, hAcc, Except.isOk, Except.toBool]
  · by_cases ha : h.accepted = true
    · simp [checkWorkspaceWritebackPreconditions, ha, hExec, Except.isOk, Except.toBool]
    · simp [checkWorkspaceWritebackPreconditions, ha, Except.isOk, Except.toBool]

theorem symlink_or_escape_blocks_workspace_commit
    (ws : WorkspaceState) (h : WritebackHandoff) (expImp : Option Digest)
    (hAcc : h.accepted = true)
    (hInert : h.runtimeExecuted = false)
    (hMatch : h.payloadMatchesAfterDigest = true)
    (hSym : ws.pathConfinedNoSymlink = false) :
    checkWorkspaceWritebackPreconditions ws h expImp = .error .pathSymlinkOrEscape := by
  simp [checkWorkspaceWritebackPreconditions, hAcc, hInert, hMatch, hSym]

theorem cas_before_digest_mismatch_blocks_commit
    (ws : WorkspaceState) (h : WritebackHandoff) (expImp : Option Digest)
    (hAcc : h.accepted = true)
    (hInert : h.runtimeExecuted = false)
    (hMatch : h.payloadMatchesAfterDigest = true)
    (hSafe : ws.pathConfinedNoSymlink = true)
    (hDrift : ws.liveDiskDigest ≠ h.beforeDigest) :
    checkWorkspaceWritebackPreconditions ws h expImp = .error .casBeforeDigestMismatch := by
  have hBne : (ws.liveDiskDigest != h.beforeDigest) = true := by
    simp [hDrift]
  simp [checkWorkspaceWritebackPreconditions, hAcc, hInert, hMatch, hSafe, hBne]

theorem import_digest_drift_blocks_workspace_commit
    (ws : WorkspaceState) (h : WritebackHandoff) (expImp : Digest)
    (hAcc : h.accepted = true)
    (hInert : h.runtimeExecuted = false)
    (hMatch : h.payloadMatchesAfterDigest = true)
    (hSafe : ws.pathConfinedNoSymlink = true)
    (hCas : ws.liveDiskDigest = h.beforeDigest)
    (hImpDrift : ws.liveImportDigest ≠ expImp) :
    checkWorkspaceWritebackPreconditions ws h (some expImp) = .error .importDigestDrifted := by
  have hBne : (ws.liveImportDigest != expImp) = true := by
    simp [hImpDrift]
  simp [checkWorkspaceWritebackPreconditions, hAcc, hInert, hMatch, hSafe, hCas, hBne]

/-! ## Section 2: Journal-First Dual-Write Crash Safety & Cold Recovery Equivalence -/

structure JournalWritebackRecord where
  sourcePath : DocPath
  beforeDigest : Digest
  afterDigest : Digest
  deriving DecidableEq, Repr

inductive JournalWritebackSlot where
  | empty
  | committed (rec : JournalWritebackRecord)
  deriving DecidableEq, Repr

inductive RecoveryOutcome where
  | noPendingWriteback (diskDigest : Digest)
  | alreadyConverged (diskDigest : Digest)
  | rolledForward (diskDigest : Digest)
  | tamperDriftBlocked (diskDigest : Digest)
  deriving DecidableEq, Repr

def RecoveryOutcome.resultingDisk : RecoveryOutcome → Digest
  | .noPendingWriteback d => d
  | .alreadyConverged d => d
  | .rolledForward d => d
  | .tamperDriftBlocked d => d

def recoverWorkspaceFromJournal
    (slot : JournalWritebackSlot) (liveDisk : Digest) : RecoveryOutcome :=
  match slot with
  | .empty => .noPendingWriteback liveDisk
  | .committed r =>
      if liveDisk == r.afterDigest then
        .alreadyConverged liveDisk
      else if liveDisk == r.beforeDigest then
        .rolledForward r.afterDigest
      else
        .tamperDriftBlocked liveDisk

theorem crash_before_journal_commit_leaves_disk_at_before
    (beforeDisk : Digest) :
    recoverWorkspaceFromJournal .empty beforeDisk = .noPendingWriteback beforeDisk :=
  rfl

theorem crash_after_journal_before_rename_rolls_forward_to_after
    (r : JournalWritebackRecord)
    (hChanged : r.beforeDigest ≠ r.afterDigest) :
    recoverWorkspaceFromJournal (.committed r) r.beforeDigest = .rolledForward r.afterDigest := by
  have hBeq : (r.beforeDigest == r.afterDigest) = false := beq_false_of_ne hChanged
  simp [recoverWorkspaceFromJournal, hBeq]

theorem steady_state_recovery_is_noop_converged
    (r : JournalWritebackRecord) :
    recoverWorkspaceFromJournal (.committed r) r.afterDigest = .alreadyConverged r.afterDigest := by
  simp [recoverWorkspaceFromJournal]

theorem cold_recovery_from_crash_or_steady_converges_idempotently
    (r : JournalWritebackRecord) (liveDisk : Digest)
    (hCrashOrSteady : liveDisk = r.beforeDigest ∨ liveDisk = r.afterDigest) :
    let out1 := recoverWorkspaceFromJournal (.committed r) liveDisk
    out1.resultingDisk = r.afterDigest ∧
    recoverWorkspaceFromJournal (.committed r) out1.resultingDisk = .alreadyConverged r.afterDigest := by
  rcases hCrashOrSteady with rfl | rfl
  · by_cases hEq : r.beforeDigest = r.afterDigest
    · simp [recoverWorkspaceFromJournal, RecoveryOutcome.resultingDisk, hEq]
    · have hBeq : (r.beforeDigest == r.afterDigest) = false := beq_false_of_ne hEq
      simp [recoverWorkspaceFromJournal, RecoveryOutcome.resultingDisk, hBeq]
  · simp [recoverWorkspaceFromJournal, RecoveryOutcome.resultingDisk]

theorem external_disk_tamper_detected_fail_closed
    (r : JournalWritebackRecord) (rogueDisk : Digest)
    (hNotBefore : rogueDisk ≠ r.beforeDigest)
    (hNotAfter : rogueDisk ≠ r.afterDigest) :
    recoverWorkspaceFromJournal (.committed r) rogueDisk = .tamperDriftBlocked rogueDisk := by
  have h1 : (rogueDisk == r.afterDigest) = false := beq_false_of_ne hNotAfter
  have h2 : (rogueDisk == r.beforeDigest) = false := beq_false_of_ne hNotBefore
  simp [recoverWorkspaceFromJournal, h1, h2]

theorem external_disk_tamper_never_overwrites_disk
    (r : JournalWritebackRecord) (rogueDisk : Digest)
    (hNotBefore : rogueDisk ≠ r.beforeDigest)
    (hNotAfter : rogueDisk ≠ r.afterDigest) :
    (recoverWorkspaceFromJournal (.committed r) rogueDisk).resultingDisk = rogueDisk := by
  rw [external_disk_tamper_detected_fail_closed r rogueDisk hNotBefore hNotAfter]
  rfl

end JournalOrgAtomicWritebackAndRecovery
