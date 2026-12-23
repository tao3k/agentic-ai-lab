-- SPDX-FileCopyrightText: 2026 tao3k team and Contributors
-- SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

/-!
Slice 73 — Clean Natural-Language Org, Externalized SQLite Journal Ledger,
Soft/Hard Org Contract Severity, and Bitemporal Causal-Cone Re-Opening
(`73-clean-org-journal-ledger-and-bitemporal-cone-reopening.lean`).

Proves the Stage 14 Org-First Convergence invariants inside `graph-engine`:
1. **Clean Org Purity (`journal_ledger_keeps_org_text_pure`)**:
   Persisting local and imported discharge attestations strictly into the
   external SQLite WAL Journal leaves every `.org` file completely free of
   machine hash receipts and imported-ledger sections.
2. **External Journal Anti-Spoof & Isolation (`external_journal_spoof_rejected`,
   `external_journal_cross_entry_replay_blocked`)**:
   Flipping `* TODO` to `* DONE` in `.org` without a matching entry-bound,
   contract-bound Journal attestation fails closed, and copying a sibling
   entry's attestation never discharges another consumer entry.
3. **Bitemporal Causal-Cone Precision Re-Opening
   (`bitemporal_clean_cone_stays_collapsed`,
    `bitemporal_dirty_or_incomparable_cone_reopens_to_L3`)**:
   Using `valid-time × knowledge-time` causal cones:
   - Unrelated mutations (or mutations strictly outside the cone) leave
     completed obligations safely collapsed at `L0`;
   - Any dirty OR incomparable/unknown bitemporal cone invalidates the sealed
     discharge Fail-Closed and escalates the affected obligation to `L3`.
4. **Native Org `SCHEDULED` / `DEADLINE` Temporal Applicability
   (`scheduled_future_folds_to_L1`, `overdue_deadline_escalates_to_L3`)**:
   Future `SCHEDULED` tasks fold to `L1` (`temporally_deferred`) instead of
   polluting the active frontier, whereas overdue `DEADLINE` obligations
   unconditionally escalate to `L3`.
5. **Soft Advisory vs Hard Boundary Org Contracts
   (`soft_advisory_contract_never_blocks_admission`,
    `hard_error_contract_blocks_fail_closed`)**:
   `warning`/`advisory` Org Contract assertions surface non-blocking guidance
   to preserve divergent model reasoning while `error` assertions enforce
   Fail-Closed boundaries.
-/

namespace CleanOrgJournalLedgerAndBitemporalCone

/-! ## 1. Externalized Journal Ledger & Clean Org Purity -/

inductive LedgerMode where
  | journal
  | inline
  deriving DecidableEq, Repr

structure OrgTextPurity where
  hasMachineReceiptProps : Bool
  hasImportedLedgerSection : Bool
  deriving DecidableEq, Repr

def cleanOrgPurity (mode : LedgerMode) : OrgTextPurity :=
  match mode with
  | .journal => { hasMachineReceiptProps := false, hasImportedLedgerSection := false }
  | .inline  => { hasMachineReceiptProps := true,  hasImportedLedgerSection := true }

theorem journal_ledger_keeps_org_text_pure :
    (cleanOrgPurity .journal).hasMachineReceiptProps = false ∧
    (cleanOrgPurity .journal).hasImportedLedgerSection = false := by
  exact ⟨rfl, rfl⟩

/-! ## 2. External Journal Attestation Verification & Bitemporal Axes -/

structure BitemporalAxes where
  validTime : Nat
  knowledgeTime : Nat
  clockDomain : Nat
  deriving DecidableEq, Repr

structure BitemporalMutation (Subj : Type) where
  subject : Subj
  axes : BitemporalAxes
  deriving DecidableEq, Repr

def bitemporalAxesComparable (a b : BitemporalAxes) : Bool :=
  a.clockDomain == b.clockDomain

def mutationInvalidatesSince
    (sealed query : BitemporalAxes)
    (mutAxes : BitemporalAxes) : Bool :=
  if !(bitemporalAxesComparable sealed query &&
       bitemporalAxesComparable sealed mutAxes &&
       bitemporalAxesComparable query mutAxes) then
    true  -- Fail-Closed on incomparable clock domains!
  else
    decide (mutAxes.validTime ≤ query.validTime) &&
    decide (mutAxes.knowledgeTime ≤ query.knowledgeTime) &&
    (decide (sealed.validTime < mutAxes.validTime) ||
     decide (sealed.knowledgeTime < mutAxes.knowledgeTime))

def bitemporalConeDirty {Subj : Type} [DecidableEq Subj]
    (depSubjects : List Subj)
    (sealed query : BitemporalAxes)
    (mutations : List (BitemporalMutation Subj)) : Bool :=
  mutations.any (fun m =>
    depSubjects.contains m.subject &&
    mutationInvalidatesSince sealed query m.axes)

structure JournalAttestation (Entry ObId Digest Subj : Type) where
  entryPath : Entry
  obId : ObId
  contractFingerprint : Digest
  trustRank : Nat
  sealedAxes : BitemporalAxes
  depSubjects : List Subj
  deriving DecidableEq, Repr

def journalAttestationValid {Entry ObId Digest Subj : Type}
    [DecidableEq Entry] [DecidableEq ObId] [DecidableEq Digest] [DecidableEq Subj]
    (entry : Entry)
    (obId : ObId)
    (liveFingerprint : Digest)
    (minTrustRank : Nat)
    (queryAxes : BitemporalAxes)
    (mutations : List (BitemporalMutation Subj))
    (journal : List (JournalAttestation Entry ObId Digest Subj)) : Bool :=
  journal.any (fun a =>
    a.entryPath == entry &&
    a.obId == obId &&
    a.contractFingerprint == liveFingerprint &&
    decide (minTrustRank ≤ a.trustRank) &&
    !(bitemporalConeDirty a.depSubjects a.sealedAxes queryAxes mutations))

theorem external_journal_spoof_rejected {Entry ObId Digest Subj : Type}
    [DecidableEq Entry] [DecidableEq ObId] [DecidableEq Digest] [DecidableEq Subj]
    (entry : Entry) (obId : ObId) (liveFp : Digest) (minRank : Nat)
    (qAxes : BitemporalAxes) (muts : List (BitemporalMutation Subj)) :
    journalAttestationValid entry obId liveFp minRank qAxes muts [] = false := by
  rfl

theorem external_journal_cross_entry_replay_blocked {Entry ObId Digest Subj : Type}
    [DecidableEq Entry] [DecidableEq ObId] [DecidableEq Digest] [DecidableEq Subj]
    (a : JournalAttestation Entry ObId Digest Subj)
    (otherEntry : Entry) (liveFp : Digest) (minRank : Nat)
    (qAxes : BitemporalAxes) (muts : List (BitemporalMutation Subj))
    (hDiff : a.entryPath ≠ otherEntry) :
    journalAttestationValid otherEntry a.obId liveFp minRank qAxes muts [a] = false := by
  have hNeq : (a.entryPath == otherEntry) = false := beq_false_of_ne hDiff
  simp [journalAttestationValid, hNeq]

theorem external_journal_contract_tamper_invalidated {Entry ObId Digest Subj : Type}
    [DecidableEq Entry] [DecidableEq ObId] [DecidableEq Digest] [DecidableEq Subj]
    (a : JournalAttestation Entry ObId Digest Subj)
    (tightenedFp : Digest) (minRank : Nat)
    (qAxes : BitemporalAxes) (muts : List (BitemporalMutation Subj))
    (hDiff : a.contractFingerprint ≠ tightenedFp) :
    journalAttestationValid a.entryPath a.obId tightenedFp minRank qAxes muts [a] = false := by
  have hNeq : (a.contractFingerprint == tightenedFp) = false := beq_false_of_ne hDiff
  simp [journalAttestationValid, hNeq]

/-! ## 3. Bitemporal Causal-Cone Disclosure & Temporal Schedule Laws -/

inductive TemporalScheduleStatus where
  | active
  | deferredFuture
  | overdueDeadline
  deriving DecidableEq, Repr

def classifyScheduleStatus
    (nowValidTime : Nat)
    (scheduledEpoch : Option Nat)
    (deadlineEpoch : Option Nat) : TemporalScheduleStatus :=
  match deadlineEpoch with
  | some dl =>
      if dl < nowValidTime then .overdueDeadline
      else
        match scheduledEpoch with
        | some sc => if nowValidTime < sc then .deferredFuture else .active
        | none => .active
  | none =>
      match scheduledEpoch with
      | some sc => if nowValidTime < sc then .deferredFuture else .active
      | none => .active

def effectiveDisclosureDepth
    (dischargedByJournal : Bool)
    (coneDirty : Bool)
    (hasDefeaterOrHumanBlock : Bool)
    (depsSatisfied : Bool)
    (sched : TemporalScheduleStatus) : Nat :=
  if coneDirty || hasDefeaterOrHumanBlock then 3
  else if dischargedByJournal then 0
  else
    match sched with
    | .overdueDeadline => 3
    | .deferredFuture => 1
    | .active => if depsSatisfied then 2 else 1

theorem bitemporal_clean_cone_stays_collapsed
    (depsSatisfied : Bool) (sched : TemporalScheduleStatus) :
    effectiveDisclosureDepth true false false depsSatisfied sched = 0 := by
  simp [effectiveDisclosureDepth]

theorem bitemporal_dirty_cone_reopens_to_L3
    (discharged depsSatisfied : Bool) (sched : TemporalScheduleStatus) :
    effectiveDisclosureDepth discharged true false depsSatisfied sched = 3 := by
  simp [effectiveDisclosureDepth]

theorem incomparable_clock_domain_marks_cone_dirty {Subj : Type} [DecidableEq Subj]
    (depSubjects : List Subj)
    (sealed query : BitemporalAxes)
    (m : BitemporalMutation Subj)
    (hInDeps : depSubjects.contains m.subject = true)
    (hIncomp : sealed.clockDomain ≠ m.axes.clockDomain) :
    bitemporalConeDirty depSubjects sealed query [m] = true := by
  have hCmp : bitemporalAxesComparable sealed m.axes = false := by
    simp [bitemporalAxesComparable, beq_false_of_ne hIncomp]
  unfold bitemporalConeDirty
  simp only [List.any_cons, List.any_nil, Bool.or_false]
  rw [hInDeps]
  simp [mutationInvalidatesSince, hCmp]

theorem unrelated_mutation_preserves_clean_cone {Subj : Type} [DecidableEq Subj]
    (depSubjects : List Subj)
    (sealed query : BitemporalAxes)
    (m : BitemporalMutation Subj)
    (hNotInDeps : depSubjects.contains m.subject = false) :
    bitemporalConeDirty depSubjects sealed query [m] = false := by
  unfold bitemporalConeDirty
  simp only [List.any_cons, List.any_nil, Bool.or_false]
  rw [hNotInDeps]
  rfl

theorem scheduled_future_folds_to_L1
    (nowValidTime sc : Nat) (hFuture : nowValidTime < sc) :
    effectiveDisclosureDepth false false false true
      (classifyScheduleStatus nowValidTime (some sc) none) = 1 := by
  simp [classifyScheduleStatus, effectiveDisclosureDepth, hFuture]

theorem overdue_deadline_escalates_to_L3
    (nowValidTime dl : Nat) (sc : Option Nat) (depsSatisfied : Bool)
    (hOverdue : dl < nowValidTime) :
    effectiveDisclosureDepth false false false depsSatisfied
      (classifyScheduleStatus nowValidTime sc (some dl)) = 3 := by
  simp [classifyScheduleStatus, effectiveDisclosureDepth, hOverdue]

/-! ## 4. Soft Advisory vs Hard Boundary Org Contract Severity -/

inductive ContractSeverity where
  | error
  | warning
  | info
  deriving DecidableEq, Repr

structure ContractEvalOutcome where
  severity : ContractSeverity
  passed : Bool
  deriving DecidableEq, Repr

def contractBlocksAdmission (outcomes : List ContractEvalOutcome) : Bool :=
  outcomes.any (fun o => !o.passed && (o.severity == .error))

theorem soft_advisory_contract_never_blocks_admission
    (outcomes : List ContractEvalOutcome)
    (hNoHardFailure : ∀ o ∈ outcomes, o.severity = .error → o.passed = true) :
    contractBlocksAdmission outcomes = false := by
  induction outcomes with
  | nil => rfl
  | cons hd tl ih =>
      unfold contractBlocksAdmission
      simp only [List.any_cons]
      have hHead : ((!hd.passed) && (hd.severity == .error)) = false := by
        cases hSev : hd.severity with
        | warning => simp
        | info => simp
        | error =>
            have hPass := hNoHardFailure hd (List.Mem.head tl) hSev
            simp [hPass]
      have hTail : contractBlocksAdmission tl = false :=
        ih (fun o hMem hErr => hNoHardFailure o (List.Mem.tail hd hMem) hErr)
      rw [hHead]
      simpa [contractBlocksAdmission] using hTail

theorem hard_error_contract_blocks_fail_closed
    (outcomes : List ContractEvalOutcome)
    (bad : ContractEvalOutcome)
    (hMem : bad ∈ outcomes)
    (hSev : bad.severity = .error)
    (hFail : bad.passed = false) :
    contractBlocksAdmission outcomes = true := by
  unfold contractBlocksAdmission
  rw [List.any_eq_true]
  exact ⟨bad, hMem, by simp [hSev, hFail]⟩

end CleanOrgJournalLedgerAndBitemporalCone
