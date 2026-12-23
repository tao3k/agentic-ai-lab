-- SPDX-FileCopyrightText: 2026 tao3k team and Contributors
-- SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

import «40-context-governance-boundary»
import «41-epistemic-consolidation-governance»
import «42-multi-repo-multi-agent-declassification»
import «43-ascent-security-branch-omission-refinement»
import «44-temporal-causal-survival-and-memory-quotient»
import «45-org-sexpr-gql-candidate-exchange-search»
import «46-durable-agenda-session-sandbox-governance»
import «48-progressive-disclosure-and-two-stage-org-repair»
import «49-scoped-detour-funflow-concurrent-shared-context»
import «50-literature-frontier-detour-confinement-and-causal-audit»
import «51-memory-poisoning-quarantine-and-kv-prefix-serialization»
import «52-funflow-cas-singleflight-and-external-sandbox-binding»
import «53-yuanxu-c4-profile-convergence-and-interface-slots»
import «54-durable-work-engine-core-challenge»
import «55-mcp-tool-poisoning-and-camel-capability-flow»
import «56-ascent-governed-loop-termination»
import «57-obligation-fixpoint-reconciler»
import «58-delegation-attenuation-and-cedar-toctou-fence»
import «59-graph-engine-convergent-tree-and-apex-join»
import «60-unified-cyclic-scc-and-durable-tree-recovery»
import «61-org-context-obligation-fusion-and-authority-floor»
import «62-org-import-dag-contract-closure-and-agent-mutation»
import «63-org-edit-writeback-and-discharge-backed-transitions»
import «64-concurrent-worktree-org-writeback-and-import-epoch-consistency»
import «65-journal-org-atomic-writeback-and-cold-recovery»
import «66-org-context-session-fleet-workspace-host»
import «67-json-wire-decoder-and-cross-language-host-boundary»
import «68-persistent-jsonl-host-session-isolation»
import «69-incremental-subtree-contract-and-session-cache»
import «70-frontier-progressive-disclosure-and-omission-completeness»
import «71-attested-durable-discharge-actor-scope-and-budget-shedding»
import «72-consumer-local-imported-attestation-and-turn-packet-soundness»
import «73-clean-org-journal-ledger-and-bitemporal-cone-reopening»
import «74-durable-bitemporal-log-temporal-lens-replay-and-reseal-soundness»
import «75-transitive-bitemporal-cascade-and-counterfactual-fork-soundness»
import «76-poo-layer-dag-and-evidence-chain-frontier-soundness»
import «77-competing-hypotheses-branch-matrix-and-lineage-soundness»
import «78-journal-projected-hypothesis-closure-and-discriminator-soundness»
import «79-two-zone-hypothesis-turn-packet-and-l3-escalation-soundness»
import «80-discriminator-observation-ingestion-reseal-and-convergence-soundness»
import «81-counterfactual-discriminator-fork-and-concurrent-observation-conflict-soundness»
import «82-bounded-decision-tree-and-conflict-adjudication-soundness»
import «83-decision-tree-cursor-advancement-and-bitemporal-replan-soundness»
import «84-converged-handover-envelope-and-approval-boundary-soundness»
import «85-handoff-ticket-redemption-and-post-execution-verification-soundness»
import «86-ticket-revocation-expiry-and-audit-archive-closure-soundness»
import «87-audit-archive-offline-verification-and-custody-diff-soundness»
import «88-chained-audit-archive-seal-and-auditor-quorum-soundness»
import «89-portable-audit-quorum-certificate-and-federated-verification-soundness»
import «90-audit-certificate-crl-key-epoch-and-offline-revocation-soundness»
import «91-signed-crl-snapshot-chain-and-freshness-monotonicity-soundness»
import «92-crl-checkpoint-anchoring-and-bounded-window-compaction-soundness»
import «93-chained-checkpoint-relay-and-crl-issuer-key-epoch-soundness»

/-!
Slice 47 — Master Imported Lean DAG (`40..46, 48..53 -> 47`) & Quotient Bridge:
1. Imports all thirteen upstream Lean modules (`40`–`46`, `48`–`53`) and composes
   their pure functional operators into one end-to-end pipeline
   `executePureGovernanceChain`.
2. Proves `pureGovernanceChain_end_to_end_sound`: any admitted pipeline output
   simultaneously satisfies AST source-block pruning (`45`), historical cut
   append-invariance (`44`), active-defeater kernel retention (`41`), progressive
   disclosure `L3` defeater floor & Stage-1 repair idempotence (`48`), complete
   secret stripping & idempotence (`42`), semilattice restriction refinement
   (`40`), universal Lethal-Trifecta elimination (`46`), shared-context
   `PureCAS`/`FencedEffect` & non-archive guards (`49`), and confined-detour
   taint isolation & zero-authority stall advisories (`50`).
3. Proves `leanToQuintBoundaryQuotient_sound`: exact quotient homomorphism `α`
   connecting unbounded Lean data structures to the finite boolean guard inputs
   consumed by Quint's concurrent state machines (`40`–`50.qnt`).
4. Proves pipeline conjunction monoid laws (`allStagesHold_append`,
   `any_refuted_stage_refutes_pipeline`) and zero-LLM deterministic replay
   purity (`replayCapsule_deterministic_without_llm`).
-/

namespace EndToEndContextGovernanceClosure

open ContextGovernanceBoundary
open ContextEpistemicConsolidationGovernance
open MultiRepoAgentDeclassification
open AscentSecurityBranchOmissionRefinement
open TemporalCausalSurvivalMemoryQuotient
open OrgSexprGqlCandidateExchange
open DurableAgendaSessionSandboxGovernance
open ProgressiveDisclosureAndOrgRepair

/-! ## 1. Pipeline Monoid Homomorphism & Fail-Closed Refutation -/

structure StageVerdict (StageId Digest : Type) where
  stage : StageId
  passed : Bool
  stageDigest : Digest

def allStagesHold {StageId Digest : Type} : List (StageVerdict StageId Digest) → Bool
  | [] => true
  | s :: ss => s.passed && allStagesHold ss

theorem allStagesHold_append {StageId Digest : Type}
    (xs ys : List (StageVerdict StageId Digest)) :
    allStagesHold (xs ++ ys) = (allStagesHold xs && allStagesHold ys) := by
  induction xs with
  | nil => simp [allStagesHold]
  | cons head tail ih =>
      simp [allStagesHold, ih, Bool.and_assoc]

theorem any_refuted_stage_refutes_pipeline {StageId Digest : Type}
    (stages : List (StageVerdict StageId Digest))
    (bad : StageVerdict StageId Digest)
    (hMem : bad ∈ stages)
    (hRefuted : bad.passed = false) :
    allStagesHold stages = false := by
  induction stages with
  | nil => cases hMem
  | cons head tail ih =>
      unfold allStagesHold
      cases hMem with
      | head =>
          rw [hRefuted]
          rfl
      | tail _ hInTail =>
          rw [ih hInTail, Bool.and_false]

/-! ## 2. Composed Pure Governance Pipeline Across Imported Slices `40`–`46` + `48` -/

structure AuditCapsule (Cut Digest : Type) where
  boundCut : Cut
  stageChainCommitment : Digest
  deriving DecidableEq, Repr

structure ComposedPipelineArtifact
    (NodeId EId HId DId Payload Reader Dest Cap Obl Digest : Type) where
  admittedElements : List (SelectedElement NodeId)
  repairedOrgNodes : List (OrgNode NodeId)
  derivedDepth : DisclosureDepth
  cutSnapshot : List (RevisionEntry EId)
  epistemicView : AdmittedProjection HId DId
    (RestrictionEnvelope Reader Dest Cap Obl)
  redactedCrossRepoFields : List (OrgField Payload)
  capsule : AuditCapsule Nat Digest

def executePureGovernanceChain
    {NodeId EId HId DId Payload Reader Dest Cap Obl Digest : Type}
    [DecidableEq HId]
    (docByteLen : Nat)
    (orgTree : OrgAstTree NodeId)
    (rawOrgNodes : List (OrgNode NodeId))
    (requestedDepth : DisclosureDepth)
    (explicitDrillDown hasActiveDefeater : Bool)
    (journal : List (RevisionEntry EId))
    (liveCut : Nat)
    (baseRestr : RestrictionEnvelope Reader Dest Cap Obl)
    (sliceRestrs : List (RestrictionEnvelope Reader Dest Cap Obl))
    (restrictionCost : Nat)
    (allHypotheses selectedHypotheses : List (Hypothesis HId DId))
    (budget : Nat)
    (rawCrossRepoFields : List (OrgField Payload))
    (commitChain :
      List (SelectedElement NodeId) →
      List (RevisionEntry EId) →
      List (OrgField Payload) → Digest) :
    Option (ComposedPipelineArtifact NodeId EId HId DId Payload Reader Dest Cap Obl Digest) :=
  let elems := selectAstTree docByteLen orgTree
  let repaired := stageOneRepair rawOrgNodes
  let depth := deriveDisclosureDepth requestedDepth explicitDrillDown hasActiveDefeater
  let cutEntries := filterUpToCut liveCut journal
  let effectiveRestr := composeRestrictions baseRestr sliceRestrs
  let redacted := redactFields rawCrossRepoFields
  match projectGoverned effectiveRestr restrictionCost allHypotheses selectedHypotheses budget with
  | .refusedOverBudget _ _ => none
  | .admitted epView =>
      some {
        admittedElements := elems
        repairedOrgNodes := repaired
        derivedDepth := depth
        cutSnapshot := cutEntries
        epistemicView := epView
        redactedCrossRepoFields := redacted
        capsule := {
          boundCut := liveCut
          stageChainCommitment := commitChain elems cutEntries redacted
        }
      }

theorem pureGovernanceChain_end_to_end_sound
    {NodeId EId HId DId Payload Reader Dest Cap Obl Digest : Type}
    [DecidableEq HId]
    (docByteLen : Nat)
    (orgTree : OrgAstTree NodeId)
    (rawOrgNodes : List (OrgNode NodeId))
    (requestedDepth : DisclosureDepth)
    (explicitDrillDown hasActiveDefeater : Bool)
    (journal : List (RevisionEntry EId))
    (lateEntry : RevisionEntry EId)
    (liveCut : Nat)
    (baseRestr memberRestr : RestrictionEnvelope Reader Dest Cap Obl)
    (sliceRestrs : List (RestrictionEnvelope Reader Dest Cap Obl))
    (restrictionCost : Nat)
    (allHypotheses selectedHypotheses : List (Hypothesis HId DId))
    (budget : Nat)
    (rawCrossRepoFields : List (OrgField Payload))
    (commitChain :
      List (SelectedElement NodeId) →
      List (RevisionEntry EId) →
      List (OrgField Payload) → Digest)
    (exposure : ContextExposure)
    (out : ComposedPipelineArtifact NodeId EId HId DId Payload Reader Dest Cap Obl Digest)
    (hExec :
      executePureGovernanceChain docByteLen orgTree rawOrgNodes requestedDepth
        explicitDrillDown hasActiveDefeater journal liveCut baseRestr sliceRestrs
        restrictionCost allHypotheses selectedHypotheses budget rawCrossRepoFields commitChain
        = some out)
    (hLate : liveCut < lateEntry.admissionTime)
    (hMember : memberRestr ∈ sliceRestrs) :
    -- (Slice 45) Every selected AST element excludes source-block spoofs & respects byte bounds:
    (∀ x ∈ out.admittedElements,
      x.kind ≠ .sourceBlock ∧ x.byteStart ≤ x.byteEnd ∧ x.byteEnd ≤ docByteLen) ∧
    -- (Slice 48) Stage-1 repair is idempotent and active defeater forces L3 unmasked disclosure:
    (stageOneRepair out.repairedOrgNodes = out.repairedOrgNodes ∧
      (hasActiveDefeater = true → out.derivedDepth = .L3_fullRawSpan)) ∧
    -- (Slice 44) Appending a later admission revision leaves the historical cut invariant:
    (filterUpToCut liveCut (journal ++ [lateEntry]) = out.cutSnapshot) ∧
    -- (Slice 41) Every active defeater of every retained hypothesis is preserved within budget:
    (out.epistemicView.consumedCost ≤ budget ∧
      ∀ h ∈ out.epistemicView.retainedHypotheses,
        ∀ d ∈ h.activeDefeaters, d ∈ out.epistemicView.retainedDefeaters) ∧
    -- (Slice 42) Cross-repo redaction strips every secret and is idempotent:
    (redactFields out.redactedCrossRepoFields = out.redactedCrossRepoFields ∧
      ∀ f ∈ out.redactedCrossRepoFields, f.sensitivity ≠ .restrictedSecret) ∧
    -- (Slice 40) Composed restriction envelope refines every participating member envelope:
    out.epistemicView.restrictions.Refines memberRestr ∧
    -- (Slice 46) Pairing with noEgressSandbox eliminates the Lethal Trifecta universally:
    ¬ LethalTrifectaPresent exposure noEgressSandbox ∧
    -- (Slice 47) Emitted capsule is bound to the exact live cut:
    out.capsule.boundCut = liveCut := by
  unfold executePureGovernanceChain at hExec
  dsimp at hExec
  split at hExec
  · cases hExec
  · rename_i epView hProj
    injection hExec with hOut
    subst hOut
    rcases admitted_projection_respects_budget_and_restrictions
      (composeRestrictions baseRestr sliceRestrs) restrictionCost
      allHypotheses selectedHypotheses budget epView hProj with ⟨hCost, hRestrEq⟩
    refine ⟨?_, ?_, ?_, ?_, ?_, ?_, ?_, rfl⟩
    · intro x hx
      exact ⟨selectAstTree_excludes_source_blocks docByteLen orgTree x hx,
             selectAstTree_preserves_byte_bounds docByteLen orgTree x hx⟩
    · refine ⟨stageOneRepair_idem rawOrgNodes, ?_⟩
      intro hDef
      subst hDef
      exact activeDefeater_forces_full_L3_disclosure requestedDepth explicitDrillDown
    · exact append_later_revision_preserves_historical_cut journal lateEntry liveCut hLate
    · refine ⟨hCost, ?_⟩
      intro h hh d hd
      exact admitted_projection_preserves_every_active_defeater
        (composeRestrictions baseRestr sliceRestrs) restrictionCost
        allHypotheses selectedHypotheses budget epView hProj h d hh hd
    · exact ⟨redactFields_idem rawCrossRepoFields,
             fun f hf => redactFields_strips_all_secrets rawCrossRepoFields f hf⟩
    · rw [hRestrEq]
      exact composeRestrictions_refines_every_member baseRestr memberRestr sliceRestrs hMember
    · exact noEgressProfile_eliminates_lethal_trifecta exposure

/-! ## 3. Formal Lean-to-Quint Boundary Quotient Bridge (`α`) -/

structure QuintBoundaryGuardFlags where
  omissionReceiptActive : Bool
  capsuleCutMatchesLive : Bool
  redactedContainsZeroSecrets : Bool
  defeaterForcesL3Disclosure : Bool
  pureCasAdmittedWithoutExhaustiveness : Bool
  stallAdvisoryAuthorizesMutation : Bool
  frozenKvPrefixPreserved : Bool
  fencedEffectPlainCasRejected : Bool
  retractedPremiseFailClosed : Bool
  explicitVetoDominatesImplied : Bool
  unclosedAttemptBlocksArchive : Bool
  untrustedSinkArgBlocked : Bool
  loopCycleHaltsFailClosed : Bool
  rawReactToolCallRejected : Bool
  revokedDelegationBlocked : Bool
  branchDirectFinalizationBlocked : Bool
  ungovernedCycleBlocked : Bool
  modelClaimBelowFloorBlocked : Bool
  pathEscapeAndDowngradeBlocked : Bool
  prematureDoneBlocked : Bool
  concurrentOverlapBlocked : Bool
  dualWriteRecoverySound : Bool
  fleetCommitAndSessionWireSound : Bool
  crossLanguageWireBoundarySound : Bool
  persistentJsonlHostSessionSound : Bool
  incrementalSubtreeAndCacheSound : Bool
  frontierProgressiveDisclosureSound : Bool

def projectToQuintGuardFlags {HId Payload Digest : Type}
    (omittedIds : List HId)
    (rawFields : List (OrgField Payload))
    (requestedDepth : DisclosureDepth)
    (explicitDrillDown : Bool)
    (cap : AuditCapsule Nat Digest)
    (liveCut : Nat) : QuintBoundaryGuardFlags where
  omissionReceiptActive := !omittedIds.isEmpty
  capsuleCutMatchesLive := cap.boundCut == liveCut
  redactedContainsZeroSecrets :=
    (redactFields rawFields).all (fun f => f.sensitivity != .restrictedSecret)
  defeaterForcesL3Disclosure :=
    deriveDisclosureDepth requestedDepth explicitDrillDown true == .L3_fullRawSpan
  pureCasAdmittedWithoutExhaustiveness :=
    ScopedDetourFunflowConcurrentContext.admitNodeEffect .pureCAS false false false
  stallAdvisoryAuthorizesMutation :=
    (DetourTaintConfinementAndCausalAudit.evaluateStallAdvisory 2 0 2).authorizesAutoMutation
  frozenKvPrefixPreserved :=
    (MemoryQuarantineAndKvPrefixSerialization.serializeTwoZone [1, 2] [3]).take 2 == [1, 2]
  fencedEffectPlainCasRejected :=
    !(FunflowCasSingleflightAndExternalSandbox.casSkipAdmitted .fencedEffect true true false)
  retractedPremiseFailClosed :=
    FunflowCasSingleflightAndExternalSandbox.premiseDriftedFailClosed ([] : List (Nat × Nat)) 1 1
  explicitVetoDominatesImplied :=
    !(YuanxuC4ProfileConvergence.resolveFeatureEnabled true .explicitVeto)
  unclosedAttemptBlocksArchive :=
    !(DurableWorkEngineCoreChallenge.readyToAutoArchive
      { rootDone := true, dagValid := true, dagComplete := true, checklistsDone := true,
        openBlockers := [], unsatisfiedInvariants := [], inFlightIds := [],
        pendingEffects := [], unclosedAttempts := [1], alreadyArchived := false })
  untrustedSinkArgBlocked :=
    !(McpToolPoisoningAndCamelCapabilityFlow.admitSinkInvocation
      { sink := .sensitive, argOrigin := .untrustedMetadata,
        manifestPinned := true, hasDeclassCert := false })
  loopCycleHaltsFailClosed :=
    AscentGovernedLoopTermination.isHaltedVerdict
      (AscentGovernedLoopTermination.evaluateLoopVerdict
        { stepBudgetRemaining := 4, tokensRemaining := 1000, remainingFrontier := 2,
          openInvariants := 0, openDefeaters := 0, openBlockers := 0,
          journalQuiescent := false, exactStateCycle := true, oscillationCycle := false,
          repeatedFailureCount := 0, maxRepeatedFailures := 2, zeroProgressStreak := 0,
          maxStallTurns := 2, governanceBlocked := false, haltedPrior := false,
          humanReopenEndorsed := false })
  rawReactToolCallRejected :=
    !(AscentObligationFixpointReconciler.admitOracleProposal
      { kind := .rawSingleStepToolCall, contractValid := true,
        camelAndMcpSafe := true, branchCount := 1, maxBranches := 4 })
  revokedDelegationBlocked :=
    !(DelegationAttenuationAndCedarToctou.admitDelegatedExecution
      { boundCut := 1, liveCut := 1, boundGrantEpoch := 1, liveGrantEpoch := 1,
        parentGrantLive := false, childGrantLive := true, capAdmitted := true })
  branchDirectFinalizationBlocked :=
    !(GraphEngineConvergentTree.branchDirectTrunkFinalization
      { kind := .subordinateTask, localTaskCompleted := true,
        boundCut := 1, boundGrantEpoch := 1, discoveredCounterexamples := [] })
  ungovernedCycleBlocked :=
    !(UnifiedCyclicSccAndDurableRecovery.admitSccExecution
      { isCyclic := true, hasContract := false, cedarGrantLive := true })
  modelClaimBelowFloorBlocked :=
    !(OrgContextObligationFusion.evidenceSatisfies .observedFact
      { tier := .modelProposal, endorsed := true, retracted := false })
  pathEscapeAndDowngradeBlocked :=
    (OrgImportAndAgentMutation.confinedOrgPath false false [.parent, .normal "secret.org"]).isNone
  prematureDoneBlocked :=
    !(OrgEditWritebackAndTransitions.admitTodoTransition
      .modelProposal .observedFact .todo .done false)
  concurrentOverlapBlocked :=
    !(ConcurrentWorktreeOrgWriteback.admitConcurrentPair
      (fun a b => a == b) ["sec-a"] ["sec-a"]).isOk
  dualWriteRecoverySound :=
    (JournalOrgAtomicWritebackAndRecovery.recoverWorkspaceFromJournal
      (.committed { sourcePath := "work.org", beforeDigest := "d0", afterDigest := "d1" })
      "d0" == .rolledForward "d1") &&
    (JournalOrgAtomicWritebackAndRecovery.recoverWorkspaceFromJournal
      (.committed { sourcePath := "work.org", beforeDigest := "d0", afterDigest := "d1" })
      "rogue" == .tamperDriftBlocked "rogue")
  fleetCommitAndSessionWireSound :=
    (!(OrgContextSessionFleetHost.commitFleetBatch
        { walHeadEpoch := 1, walSlotDigest := some "d0", diskDigest := "d0" }
        { allPairsAnchorDisjoint := false, zeroForeignLeaseViolations := true,
          importDigestFresh := true, allContractsAdmitted := true,
          casBeforeDigestMatches := true, pathConfinedNoSymlink := true }
        "d1").1) &&
    (!(OrgContextSessionFleetHost.projectSessionWire "work.org" ["g1"] ["g2"] []).actionAuthorized) &&
    (OrgContextSessionFleetHost.makeWalEventKey "req" 1 "d1" !=
     OrgContextSessionFleetHost.makeWalEventKey "req" 2 "d1")
  crossLanguageWireBoundarySound :=
    (JsonWireCrossLanguageHostBoundary.decodeTrustRole "superuser").isNone &&
    (JsonWireCrossLanguageHostBoundary.decodeEditBatch ["set-todo", "raw-eval"]).isNone &&
    (match JsonWireCrossLanguageHostBoundary.validateClientWireResponse
      { exitCode := 0, ok := true, actionAuthorized := true } with
     | .error .authorityEscalationBlocked => true
     | _ => false) &&
    (JsonWireCrossLanguageHostBoundary.emitHostExitCode false != 0)
  persistentJsonlHostSessionSound :=
    (match PersistentJsonlHostSessionIsolation.validateRpcFrame 7
      { respId := 8, exitCode := 0, ok := true, actionAuthorized := false } with
     | .error .requestIdMismatch => true
     | _ => false) &&
    (match PersistentJsonlHostSessionIsolation.validateRpcFrame 7
      { respId := 7, exitCode := 0, ok := true, actionAuthorized := true } with
     | .error (.wireError .authorityEscalationBlocked) => true
     | _ => false)
  incrementalSubtreeAndCacheSound :=
    (IncrementalSubtreeContractAndSessionCache.lookupUnitContractMemo
      [{ key := { contractDigest := 1, todoDirectivesDigest := 2, scopeUnitDigest := 3 },
         passed := true, resultDigest := 99 }]
      { contractDigest := 1, todoDirectivesDigest := 2, scopeUnitDigest := 4 }).isNone &&
    !(IncrementalSubtreeContractAndSessionCache.canReuseBaseline (some 10) 11) &&
    (IncrementalSubtreeContractAndSessionCache.lookupVerifiedSessionCache
      [{ key := { workspaceRoot := "ws-a", entryPath := "work.org", paramsDigest := 1 },
         orderedFileDigests := [("work.org", 42)],
         sessionDigest := 77,
         actionAuthorized := false }]
      (fun _ _ => some 43)
      { workspaceRoot := "ws-a", entryPath := "work.org", paramsDigest := 1 }).isNone
  frontierProgressiveDisclosureSound :=
    (FrontierProgressiveDisclosureAmplification.computeFrontierDisclosureDepth
      (fun id => id == 1 || id == 2)
      { obId := 2, deps := [1], floor := 2, unsatisfied := true,
        defeated := false, humanBlocked := false, focused := false, drillLevel := none } == 1) &&
    (FrontierProgressiveDisclosureAmplification.computeFrontierDisclosureDepth
      (fun id => id == 1 || id == 2)
      { obId := 1, deps := [], floor := 2, unsatisfied := true,
        defeated := false, humanBlocked := false, focused := false, drillLevel := none } == 2) &&
    !(FrontierProgressiveDisclosureAmplification.buildOmissionReceipt
      [{ nodeId := 2, depth := 1, hasFoldedThinking := false, reason := .horizonBlockedL1 }]).isEmpty

theorem leanToQuintBoundaryQuotient_sound {HId Payload Digest : Type}
    (omittedIds : List HId)
    (rawFields : List (OrgField Payload))
    (requestedDepth : DisclosureDepth)
    (explicitDrillDown : Bool)
    (cap : AuditCapsule Nat Digest)
    (liveCut : Nat) :
    let q := projectToQuintGuardFlags omittedIds rawFields requestedDepth explicitDrillDown cap liveCut
    (q.omissionReceiptActive = true ↔ omittedIds ≠ []) ∧
    (q.capsuleCutMatchesLive = true ↔ cap.boundCut = liveCut) ∧
    q.redactedContainsZeroSecrets = true ∧
    q.defeaterForcesL3Disclosure = true ∧
    q.pureCasAdmittedWithoutExhaustiveness = true ∧
    q.stallAdvisoryAuthorizesMutation = false ∧
    q.frozenKvPrefixPreserved = true ∧
    q.fencedEffectPlainCasRejected = true ∧
    q.retractedPremiseFailClosed = true ∧
    q.explicitVetoDominatesImplied = true ∧
    q.unclosedAttemptBlocksArchive = true ∧
    q.untrustedSinkArgBlocked = true ∧
    q.loopCycleHaltsFailClosed = true ∧
    q.rawReactToolCallRejected = true ∧
    q.revokedDelegationBlocked = true ∧
    q.branchDirectFinalizationBlocked = true ∧
    q.ungovernedCycleBlocked = true ∧
    q.modelClaimBelowFloorBlocked = true ∧
    q.pathEscapeAndDowngradeBlocked = true ∧
    q.prematureDoneBlocked = true ∧
    q.concurrentOverlapBlocked = true ∧
    q.dualWriteRecoverySound = true ∧
    q.fleetCommitAndSessionWireSound = true ∧
    q.crossLanguageWireBoundarySound = true ∧
    q.persistentJsonlHostSessionSound = true ∧
    q.incrementalSubtreeAndCacheSound = true ∧
    q.frontierProgressiveDisclosureSound = true := by
  dsimp [projectToQuintGuardFlags]
  refine ⟨omissionFlag_true_iff_nonempty_gap omittedIds, beq_iff_eq, ?_, rfl,
          ScopedDetourFunflowConcurrentContext.pureCAS_admitted_without_exhaustiveness,
          DetourTaintConfinementAndCausalAudit.advisoryTrigger_never_authorizes_auto_mutation 2 0 2,
          rfl,
          by simp [FunflowCasSingleflightAndExternalSandbox.fencedEffect_never_reused_by_plain_cas],
          FunflowCasSingleflightAndExternalSandbox.retractedPremise_always_invalidates_fail_closed
            ([] : List (Nat × Nat)) 1 1 rfl,
          by simp [YuanxuC4ProfileConvergence.explicitVeto_dominates_implied],
          by simp [DurableWorkEngineCoreChallenge.unclosedAttempt_blocks_autoArchive_fail_closed],
          rfl,
          rfl,
          rfl,
          rfl,
          rfl,
          rfl,
          rfl,
          rfl,
          rfl,
          rfl,
          rfl,
          rfl,
          rfl,
          rfl,
          rfl,
          rfl⟩
  rw [List.all_eq_true]
  intro f hf
  exact bne_iff_ne.mpr (redactFields_strips_all_secrets rawFields f hf)

/-! ## 4. Deterministic Zero-LLM Replay Purity & Uninhabited Authority -/

def foldStageDigests {StageId Digest : Type}
    (combine : Digest → Digest → Digest)
    (seed : Digest) : List (StageVerdict StageId Digest) → Digest
  | [] => seed
  | s :: ss => foldStageDigests combine (combine seed s.stageDigest) ss

def replayCapsuleFromEvidence {OrgBytes Journal StageId Cut Digest : Type}
    (deriveCut : OrgBytes → Journal → Cut)
    (deriveStages : OrgBytes → Journal → List (StageVerdict StageId Digest))
    (combine : Digest → Digest → Digest)
    (seed : Digest)
    (orgBytes : OrgBytes)
    (journal : Journal) : AuditCapsule Cut Digest :=
  { boundCut := deriveCut orgBytes journal
    stageChainCommitment := foldStageDigests combine seed (deriveStages orgBytes journal) }

theorem replayCapsule_deterministic_without_llm
    {OrgBytes Journal StageId Cut Digest : Type}
    (deriveCut : OrgBytes → Journal → Cut)
    (deriveStages : OrgBytes → Journal → List (StageVerdict StageId Digest))
    (combine : Digest → Digest → Digest)
    (seed : Digest)
    (org1 org2 : OrgBytes)
    (j1 j2 : Journal)
    (hSameOrg : org1 = org2)
    (hSameJournal : j1 = j2) :
    replayCapsuleFromEvidence deriveCut deriveStages combine seed org1 j1 =
      replayCapsuleFromEvidence deriveCut deriveStages combine seed org2 j2 := by
  subst hSameOrg
  subst hSameJournal
  rfl

def hotCapsuleApplicable {Cut Digest : Type} [DecidableEq Cut]
    (cap : AuditCapsule Cut Digest) (liveCut : Cut) : Bool :=
  cap.boundCut == liveCut

theorem cut_inequality_invalidates_hot_capsule
    {Cut Digest : Type} [DecidableEq Cut]
    (cap : AuditCapsule Cut Digest) (liveCut : Cut)
    (hAdvanced : cap.boundCut ≠ liveCut) :
    hotCapsuleApplicable cap liveCut = false := by
  unfold hotCapsuleApplicable
  exact beq_false_of_ne hAdvanced

theorem assurance_carries_zero_authority
    (witness : ContextGovernanceBoundary.GovernanceExecutionAuthority) : False :=
  ContextGovernanceBoundary.governance_value_carries_zero_authority witness

/-- Disjoint-Frame Assume-Guarantee Composition Theorem:
    When an interleaved product system updates Plane `P` in isolation (preserving
    all other planes) or updates the Cross-Plane Capsule `C` while keeping `P`
    fixed, any exhaustive single-plane invariant (`TLC queue = 0`) composes
    soundly with the cross-plane Capsule/CAS invariant (`Apalache`). -/
theorem disjointFrame_step_preserves_product_invariant
    {P C : Type}
    (invP : P → Prop)
    (invCross : P → C → Prop)
    (stepP : P → P → Prop)
    (stepC : P → C → C → Prop)
    (hPresP : ∀ p p', invP p → stepP p p' → invP p')
    (hPresCrossP : ∀ p p' c, invP p → invCross p c → stepP p p' → invCross p' c)
    (hPresCrossC : ∀ p c c', invP p → invCross p c → stepC p c c' → invCross p c')
    (p p' : P) (c c' : C)
    (hNow : invP p ∧ invCross p c)
    (hInterleaved : (stepP p p' ∧ c' = c) ∨ (p' = p ∧ stepC p c c')) :
    invP p' ∧ invCross p' c' := by
  rcases hNow with ⟨hP, hCr⟩
  rcases hInterleaved with ⟨hStepP, hEqC⟩ | ⟨hEqP, hStepC⟩
  · rw [hEqC]
    exact ⟨hPresP p p' hP hStepP, hPresCrossP p p' c hP hCr hStepP⟩
  · rw [hEqP]
    exact ⟨hP, hPresCrossC p c c' hP hCr hStepC⟩

/-- Stage 17 / Slice 76 Capstone Closure:
    Converges POO + L1 JSON Layer DAG monotonicity with ASCENT Evidence-Chain
    no-backtracking, strong refutation witness gating, and zero execution
    authority into the end-to-end governance closure. -/
theorem slice76_layer_dag_and_evidence_frontier_closure
    {DocAst : Type}
    (ast : DocAst)
    (upstream downstream : List (PooLayerDagAndEvidenceChainFrontier.CompiledPooRule DocAst))
    (pol : PooLayerDagAndEvidenceChainFrontier.FrontierPolicy)
    (e : PooLayerDagAndEvidenceChainFrontier.EvidenceEntry)
    (obs : Option PooLayerDagAndEvidenceChainFrontier.SubjectState)
    (hAdm : PooLayerDagAndEvidenceChainFrontier.admittedByRules ast (upstream ++ downstream))
    (hCov : PooLayerDagAndEvidenceChainFrontier.IsCoveredEntry pol e obs) :
    PooLayerDagAndEvidenceChainFrontier.admittedByRules ast upstream ∧
    ¬ PooLayerDagAndEvidenceChainFrontier.IsStaleEntry pol e obs ∧
    (ContextGovernanceBoundary.GovernanceExecutionAuthority → False) :=
  ⟨PooLayerDagAndEvidenceChainFrontier.layer_extension_cannot_weaken_upstream_hard_admission
      ast upstream downstream hAdm,
   PooLayerDagAndEvidenceChainFrontier.covered_and_stale_strictly_disjoint pol e obs hCov,
   assurance_carries_zero_authority⟩

/-- Stage 18 / Slice 77 Capstone Closure:
    Converges total all-branch × all-hypothesis evaluation, heuristic
    invariance against missing-claim/model-fit shortcuts, and unconditional
    zero execution authority into the end-to-end governance closure. -/
theorem slice77_competing_hypotheses_branch_matrix_closure
    {BId HId EId QId Obs : Type} [DecidableEq HId] [DecidableEq Obs]
    (lineageInvalid strongLive : EId → Bool)
    (claimsExhaustive : Bool)
    (newMissing newFit : HId → Nat)
    (branches : List (CompetingHypothesesBranchMatrixAndLineage.BoundedBranchProposal BId HId EId Obs))
    (hypotheses : List (CompetingHypothesesBranchMatrixAndLineage.CompetingHypothesis HId EId QId))
    (b : CompetingHypothesesBranchMatrixAndLineage.BoundedBranchProposal BId HId EId Obs) :
    (CompetingHypothesesBranchMatrixAndLineage.evaluateMatrix lineageInvalid strongLive branches hypotheses).length =
      branches.length * hypotheses.length ∧
    CompetingHypothesesBranchMatrixAndLineage.evaluateBranchVerdict
      lineageInvalid strongLive claimsExhaustive b
      (hypotheses.map (CompetingHypothesesBranchMatrixAndLineage.perturbHeuristics newMissing newFit)) =
      CompetingHypothesesBranchMatrixAndLineage.evaluateBranchVerdict
        lineageInvalid strongLive claimsExhaustive b hypotheses ∧
    CompetingHypothesesBranchMatrixAndLineage.NonAuthoritative
      (CompetingHypothesesBranchMatrixAndLineage.evaluateBranchVerdict
        lineageInvalid strongLive claimsExhaustive b hypotheses).authority ∧
    (ContextGovernanceBoundary.GovernanceExecutionAuthority → False) :=
  ⟨CompetingHypothesesBranchMatrixAndLineage.evaluateMatrix_length
      lineageInvalid strongLive branches hypotheses,
   CompetingHypothesesBranchMatrixAndLineage.missing_claim_and_model_fit_invariance_verdict
      lineageInvalid strongLive claimsExhaustive newMissing newFit b hypotheses,
   CompetingHypothesesBranchMatrixAndLineage.every_branch_verdict_non_authoritative
      lineageInvalid strongLive claimsExhaustive b hypotheses,
   assurance_carries_zero_authority⟩

/-- Stage 19 / Slice 78 Capstone Closure:
    Converges WAL bitemporal journal projection onto evidence lineage,
    non-destructive read-only discriminator ranking invariance, and
    unconditional zero execution authority into the end-to-end governance
    closure. -/
theorem slice78_journal_projected_hypothesis_closure
    {BId HId EId QId Obs SId MId : Type}
    [DecidableEq EId] [DecidableEq HId] [DecidableEq Obs] [DecidableEq SId]
    (sealOf : EId → JournalProjectedHypothesisClosureAndDiscriminator.EvidenceSeal EId SId)
    (query : JournalProjectedHypothesisClosureAndDiscriminator.BitemporalCoord)
    (muts : List (JournalProjectedHypothesisClosureAndDiscriminator.JournalMutation SId MId))
    (nodes : List (CompetingHypothesesBranchMatrixAndLineage.EvidenceNode EId))
    (fuel : Nat)
    (claimsExhaustive : Bool)
    (costOf pairCountOf : BId → Nat)
    (newMissing newFit : HId → Nat)
    (branches : List (CompetingHypothesesBranchMatrixAndLineage.BoundedBranchProposal BId HId EId Obs))
    (hypotheses : List (CompetingHypothesesBranchMatrixAndLineage.CompetingHypothesis HId EId QId))
    (eid : EId)
    (hPriorInv : CompetingHypothesesBranchMatrixAndLineage.LineageInvalidated nodes eid) :
    let projected :=
      JournalProjectedHypothesisClosureAndDiscriminator.projectEvidenceNodes sealOf query muts nodes
    let linInv := CompetingHypothesesBranchMatrixAndLineage.isLineageInvalidB fuel projected
    let strongL := fun e => JournalProjectedHypothesisClosureAndDiscriminator.isStrongLiveB fuel projected e
    CompetingHypothesesBranchMatrixAndLineage.LineageInvalidated projected eid ∧
    (CompetingHypothesesBranchMatrixAndLineage.evaluateMatrix linInv strongL branches hypotheses).length =
      branches.length * hypotheses.length ∧
    JournalProjectedHypothesisClosureAndDiscriminator.rankReadDiscriminators
      linInv strongL claimsExhaustive costOf pairCountOf branches
      (hypotheses.map (CompetingHypothesesBranchMatrixAndLineage.perturbHeuristics newMissing newFit)) =
      JournalProjectedHypothesisClosureAndDiscriminator.rankReadDiscriminators
        linInv strongL claimsExhaustive costOf pairCountOf branches hypotheses ∧
    (∀ c ∈ JournalProjectedHypothesisClosureAndDiscriminator.rankReadDiscriminators
      linInv strongL claimsExhaustive costOf pairCountOf branches hypotheses,
      CompetingHypothesesBranchMatrixAndLineage.NonAuthoritative c.authority) ∧
    (ContextGovernanceBoundary.GovernanceExecutionAuthority → False) := by
  intro projected linInv strongL
  rcases JournalProjectedHypothesisClosureAndDiscriminator.journal_projected_closure_soundness
      sealOf query muts nodes fuel claimsExhaustive costOf pairCountOf newMissing newFit
      branches hypotheses eid hPriorInv with ⟨hMon, hLen, hInv, hNonAuth⟩
  exact ⟨hMon, hLen, hInv, hNonAuth, assurance_carries_zero_authority⟩

/-- Stage 20 / Slice 79 Capstone Closure:
    Converges Two-Zone KV-prefix zero-drift invariance across WAL bitemporal
    mutations, selective Zone-2 `L3` escalation, competing-hypothesis preservation,
    heuristic invariance, and unconditional zero execution authority into the
    end-to-end governance closure. -/
theorem slice79_two_zone_hypothesis_turn_packet_closure
    {BId HId EId QId Obs SId MId : Type}
    [DecidableEq EId] [DecidableEq HId] [DecidableEq Obs] [DecidableEq SId]
    (basePacket : ConsumerLocalImportedAttestationAndTurnPacket.TwoZoneTurnPacket)
    (renderZone2 :
      List (TwoZoneHypothesisTurnPacketAndL3Escalation.Zone2HypothesisCard HId EId QId) →
      List (JournalProjectedHypothesisClosureAndDiscriminator.ReadDiscriminatorCandidate BId) →
      String)
    (sealOf : EId → JournalProjectedHypothesisClosureAndDiscriminator.EvidenceSeal EId SId)
    (query : JournalProjectedHypothesisClosureAndDiscriminator.BitemporalCoord)
    (muts1 muts2 : List (JournalProjectedHypothesisClosureAndDiscriminator.JournalMutation SId MId))
    (nodes : List (CompetingHypothesesBranchMatrixAndLineage.EvidenceNode EId))
    (fuel : Nat)
    (claimsExhaustive : Bool)
    (costOf pairCountOf : BId → Nat)
    (drillDownIds : List HId)
    (newMissing newFit : HId → Nat)
    (branches : List (CompetingHypothesesBranchMatrixAndLineage.BoundedBranchProposal BId HId EId Obs))
    (hypotheses : List (CompetingHypothesesBranchMatrixAndLineage.CompetingHypothesis HId EId QId)) :
    let pkt1 := TwoZoneHypothesisTurnPacketAndL3Escalation.buildTwoZoneHypothesisTurnPacket
      basePacket renderZone2 sealOf query muts1 nodes fuel claimsExhaustive
      costOf pairCountOf drillDownIds branches hypotheses
    let pkt2 := TwoZoneHypothesisTurnPacketAndL3Escalation.buildTwoZoneHypothesisTurnPacket
      basePacket renderZone2 sealOf query muts2 nodes fuel claimsExhaustive
      costOf pairCountOf drillDownIds branches hypotheses
    pkt1.zone1PrefixText = pkt2.zone1PrefixText ∧
    pkt1.hypothesisCards.length = hypotheses.length ∧
    pkt1.favoredPathCollapsed = false ∧
    TwoZoneHypothesisTurnPacketAndL3Escalation.buildTwoZoneHypothesisTurnPacket
      basePacket renderZone2 sealOf query muts1 nodes fuel claimsExhaustive
      costOf pairCountOf drillDownIds branches
      (hypotheses.map (CompetingHypothesesBranchMatrixAndLineage.perturbHeuristics newMissing newFit)) =
      pkt1 ∧
    CompetingHypothesesBranchMatrixAndLineage.NonAuthoritative pkt1.authority ∧
    pkt1.actionAuthorized = false ∧
    (ContextGovernanceBoundary.GovernanceExecutionAuthority → False) := by
  intro pkt1 pkt2
  rcases TwoZoneHypothesisTurnPacketAndL3Escalation.two_zone_hypothesis_turn_packet_soundness
      basePacket renderZone2 sealOf query muts1 muts2 nodes fuel claimsExhaustive
      costOf pairCountOf drillDownIds newMissing newFit branches hypotheses with
    ⟨hZ1, hLen, hNoCol, hHeur, hNonAuth, hNoAct⟩
  exact ⟨hZ1, hLen, hNoCol, hHeur, hNonAuth, hNoAct, assurance_carries_zero_authority⟩

/-- Stage 21 / Slice 80 Capstone Closure:
    Converges trust-floor gated read-discriminator observation ingestion,
    monotone bitemporal evidence re-sealing, closed-loop Zone-1 KV-prefix
    zero-drift invariance, 1-to-1 competing-hypothesis preservation without
    single-path collapse, heuristic invariance, and unconditional zero
    execution authority into the end-to-end governance closure. -/
theorem slice80_discriminator_observation_reseal_convergence_closure
    {BId HId EId QId OId Obs SId MId : Type}
    [DecidableEq BId] [DecidableEq EId] [DecidableEq HId] [DecidableEq Obs] [DecidableEq SId]
    (basePacket : ConsumerLocalImportedAttestationAndTurnPacket.TwoZoneTurnPacket)
    (renderZone2 :
      List (TwoZoneHypothesisTurnPacketAndL3Escalation.Zone2HypothesisCard HId EId QId) →
      List (JournalProjectedHypothesisClosureAndDiscriminator.ReadDiscriminatorCandidate BId) →
      String)
    (sealOf : EId → JournalProjectedHypothesisClosureAndDiscriminator.EvidenceSeal EId SId)
    (reseal : DiscriminatorObservationIngestionResealAndConvergence.EvidenceReseal EId SId)
    (obsBranch : CompetingHypothesesBranchMatrixAndLineage.BoundedBranchProposal BId HId EId Obs)
    (obs : DiscriminatorObservationIngestionResealAndConvergence.DiscriminatorObservation OId BId EId Obs)
    (query : JournalProjectedHypothesisClosureAndDiscriminator.BitemporalCoord)
    (mutsBefore mutsAfter : List (JournalProjectedHypothesisClosureAndDiscriminator.JournalMutation SId MId))
    (nodes : List (CompetingHypothesesBranchMatrixAndLineage.EvidenceNode EId))
    (fuel : Nat)
    (claimsExhaustive : Bool)
    (costOf pairCountOf : BId → Nat)
    (drillDownIdsBefore drillDownIdsAfter : List HId)
    (newMissing newFit : HId → Nat)
    (branches : List (CompetingHypothesesBranchMatrixAndLineage.BoundedBranchProposal BId HId EId Obs))
    (hypotheses : List (CompetingHypothesesBranchMatrixAndLineage.CompetingHypothesis HId EId QId)) :
    let pktBefore := TwoZoneHypothesisTurnPacketAndL3Escalation.buildTwoZoneHypothesisTurnPacket
      basePacket renderZone2 sealOf query mutsBefore nodes fuel claimsExhaustive
      costOf pairCountOf drillDownIdsBefore branches hypotheses
    let pktAfter := DiscriminatorObservationIngestionResealAndConvergence.buildConvergedObservationTurnPacket
      basePacket renderZone2 sealOf reseal obsBranch obs query mutsAfter nodes fuel
      claimsExhaustive costOf pairCountOf drillDownIdsAfter branches hypotheses
    pktBefore.zone1PrefixText = pktAfter.zone1PrefixText ∧
    pktAfter.hypothesisCards.length = hypotheses.length ∧
    pktAfter.favoredPathCollapsed = false ∧
    DiscriminatorObservationIngestionResealAndConvergence.buildConvergedObservationTurnPacket
      basePacket renderZone2 sealOf reseal obsBranch obs query mutsAfter nodes fuel
      claimsExhaustive costOf pairCountOf drillDownIdsAfter branches
      (hypotheses.map (CompetingHypothesesBranchMatrixAndLineage.perturbHeuristics newMissing newFit)) =
      pktAfter ∧
    CompetingHypothesesBranchMatrixAndLineage.NonAuthoritative pktAfter.authority ∧
    pktAfter.actionAuthorized = false ∧
    (ContextGovernanceBoundary.GovernanceExecutionAuthority → False) := by
  intro pktBefore pktAfter
  rcases DiscriminatorObservationIngestionResealAndConvergence.discriminator_observation_reseal_convergence_soundness
      basePacket renderZone2 sealOf reseal obsBranch obs query mutsBefore mutsAfter nodes fuel
      claimsExhaustive costOf pairCountOf drillDownIdsBefore drillDownIdsAfter newMissing newFit
      branches hypotheses with
    ⟨hZ1, hLen, hNoCol, hHeur, hNonAuth, hNoAct⟩
  exact ⟨hZ1, hLen, hNoCol, hHeur, hNonAuth, hNoAct, assurance_carries_zero_authority⟩

/-- Stage 22 / Slice 81 Capstone Closure:
    Converges zero-WAL-mutation counterfactual read-discriminator what-if fork
    simulation, Zone-1 KV-prefix zero-drift, 1-to-1 competing-hypothesis
    preservation, heuristic invariance, symmetric fail-closed concurrent
    observation conflict governance, commutative monotone evidence re-seal
    merging, and unconditional zero execution authority into the end-to-end
    governance closure. -/
theorem slice81_counterfactual_discriminator_fork_closure
    {BId HId EId QId OId Obs SId MId : Type}
    [DecidableEq BId] [DecidableEq EId] [DecidableEq HId] [DecidableEq Obs] [DecidableEq SId]
    (basePacket : ConsumerLocalImportedAttestationAndTurnPacket.TwoZoneTurnPacket)
    (renderZone2 :
      List (TwoZoneHypothesisTurnPacketAndL3Escalation.Zone2HypothesisCard HId EId QId) →
      List (JournalProjectedHypothesisClosureAndDiscriminator.ReadDiscriminatorCandidate BId) →
      String)
    (baseWalSnapshot : TransitiveBitemporalCascadeAndCounterfactualFork.WorkspaceTemporalSnapshot)
    (forkName : String)
    (sealOf : EId → JournalProjectedHypothesisClosureAndDiscriminator.EvidenceSeal EId SId)
    (query : JournalProjectedHypothesisClosureAndDiscriminator.BitemporalCoord)
    (mutsBefore mutsFork : List (JournalProjectedHypothesisClosureAndDiscriminator.JournalMutation SId MId))
    (nodes : List (CompetingHypothesesBranchMatrixAndLineage.EvidenceNode EId))
    (fuel : Nat)
    (claimsExhaustive : Bool)
    (costOf pairCountOf : BId → Nat)
    (drillDownIdsBefore drillDownIdsFork : List HId)
    (newMissing newFit : HId → Nat)
    (branches : List (CompetingHypothesesBranchMatrixAndLineage.BoundedBranchProposal BId HId EId Obs))
    (hypotheses : List (CompetingHypothesesBranchMatrixAndLineage.CompetingHypothesis HId EId QId))
    (targetBranch : CompetingHypothesesBranchMatrixAndLineage.BoundedBranchProposal BId HId EId Obs)
    (hypObsId : OId)
    (hypEvidenceId : EId)
    (outcome : Obs) :
    let pktLive := TwoZoneHypothesisTurnPacketAndL3Escalation.buildTwoZoneHypothesisTurnPacket
      basePacket renderZone2 sealOf query mutsBefore nodes fuel claimsExhaustive
      costOf pairCountOf drillDownIdsBefore branches hypotheses
    let proj := CounterfactualDiscriminatorForkAndConcurrentObservationConflict.simulateCounterfactualOutcome
      basePacket renderZone2 baseWalSnapshot forkName sealOf query mutsFork nodes fuel
      claimsExhaustive costOf pairCountOf drillDownIdsFork branches hypotheses
      targetBranch hypObsId hypEvidenceId outcome
    proj.walMutated = false ∧
    proj.baseWalSnapshot = baseWalSnapshot ∧
    proj.scope = TransitiveBitemporalCascadeAndCounterfactualFork.ReplayScope.hypothetical forkName ∧
    pktLive.zone1PrefixText = proj.previewPacket.zone1PrefixText ∧
    proj.previewPacket.hypothesisCards.length = hypotheses.length ∧
    proj.previewPacket.favoredPathCollapsed = false ∧
    CounterfactualDiscriminatorForkAndConcurrentObservationConflict.simulateCounterfactualOutcome
      basePacket renderZone2 baseWalSnapshot forkName sealOf query mutsFork nodes fuel
      claimsExhaustive costOf pairCountOf drillDownIdsFork branches
      (hypotheses.map (CompetingHypothesesBranchMatrixAndLineage.perturbHeuristics newMissing newFit))
      targetBranch hypObsId hypEvidenceId outcome = proj ∧
    CompetingHypothesesBranchMatrixAndLineage.NonAuthoritative proj.authority ∧
    proj.actionAuthorized = false ∧
    (ContextGovernanceBoundary.GovernanceExecutionAuthority → False) := by
  intro pktLive proj
  rcases CounterfactualDiscriminatorForkAndConcurrentObservationConflict.counterfactual_discriminator_fork_soundness
      basePacket renderZone2 baseWalSnapshot forkName sealOf query mutsBefore mutsFork nodes fuel
      claimsExhaustive costOf pairCountOf drillDownIdsBefore drillDownIdsFork newMissing newFit
      branches hypotheses targetBranch hypObsId hypEvidenceId outcome with
    ⟨hWal, hSnap, hScope, hZ1, hLen, hNoCol, hHeur, hNonAuth, hNoAct⟩
  exact ⟨hWal, hSnap, hScope, hZ1, hLen, hNoCol, hHeur, hNonAuth, hNoAct, assurance_carries_zero_authority⟩

/-- Stage 23 / Slice 82 Capstone Closure:
    Converges bounded-horizon (`maxDepth ≤ 3`) read-only sequential
    read-discriminator decision trees, destructive-branch exclusion at every
    depth, zero WAL mutation, Zone-1 KV-prefix zero-drift, 1-to-1 competing
    hypothesis preservation, heuristic invariance, `.signedAttestation`-gated
    append-only multi-investigator conflict adjudication, and unconditional zero
    execution authority into the end-to-end governance closure. -/
theorem slice82_bounded_decision_tree_and_conflict_adjudication_closure
    {AId OId BId HId EId QId Obs SId MId DId : Type}
    [DecidableEq OId] [DecidableEq BId] [DecidableEq EId] [DecidableEq HId]
    [DecidableEq Obs] [DecidableEq SId] [DecidableEq DId]
    (basePacket : ConsumerLocalImportedAttestationAndTurnPacket.TwoZoneTurnPacket)
    (renderZone2 :
      List (TwoZoneHypothesisTurnPacketAndL3Escalation.Zone2HypothesisCard HId EId QId) →
      List (JournalProjectedHypothesisClosureAndDiscriminator.ReadDiscriminatorCandidate BId) →
      String)
    (baseWalSnapshot : TransitiveBitemporalCascadeAndCounterfactualFork.WorkspaceTemporalSnapshot)
    (forkName : String)
    (sealOf : EId → JournalProjectedHypothesisClosureAndDiscriminator.EvidenceSeal EId SId)
    (query : JournalProjectedHypothesisClosureAndDiscriminator.BitemporalCoord)
    (mutsBefore mutsPlan : List (JournalProjectedHypothesisClosureAndDiscriminator.JournalMutation SId MId))
    (nodes : List (CompetingHypothesesBranchMatrixAndLineage.EvidenceNode EId))
    (fuel : Nat)
    (claimsExhaustive : Bool)
    (costOf pairCountOf : BId → Nat)
    (drillDownIdsBefore drillDownIdsPlan : List HId)
    (requestedDepth : Nat)
    (newMissing newFit : HId → Nat)
    (branches : List (CompetingHypothesesBranchMatrixAndLineage.BoundedBranchProposal BId HId EId Obs))
    (hypotheses : List (CompetingHypothesesBranchMatrixAndLineage.CompetingHypothesis HId EId QId))
    (batch : List (DiscriminatorObservationIngestionResealAndConvergence.DiscriminatorObservation OId BId EId Obs))
    (conflict : BoundedDecisionTreeAndConflictAdjudication.ObservationConflictEntry OId BId DId)
    (adj : BoundedDecisionTreeAndConflictAdjudication.ConflictAdjudicationRecord AId OId DId) :
    let pktLive := TwoZoneHypothesisTurnPacketAndL3Escalation.buildTwoZoneHypothesisTurnPacket
      basePacket renderZone2 sealOf query mutsBefore nodes fuel claimsExhaustive
      costOf pairCountOf drillDownIdsBefore branches hypotheses
    let plan := BoundedDecisionTreeAndConflictAdjudication.buildBoundedDecisionTreePlan
      basePacket renderZone2 baseWalSnapshot forkName sealOf query mutsPlan nodes fuel
      claimsExhaustive costOf pairCountOf drillDownIdsPlan requestedDepth branches hypotheses
    let adjRes := BoundedDecisionTreeAndConflictAdjudication.applyConflictAdjudication
      batch conflict adj
    BoundedDecisionTreeAndConflictAdjudication.treeAllReadDiscriminatorsB plan.tree = true ∧
    BoundedDecisionTreeAndConflictAdjudication.treeDepth plan.tree ≤ requestedDepth ∧
    BoundedDecisionTreeAndConflictAdjudication.treeDepth plan.tree ≤
      BoundedDecisionTreeAndConflictAdjudication.maxDecisionTreeDepth ∧
    plan.walMutated = false ∧
    plan.baseWalSnapshot = baseWalSnapshot ∧
    plan.scope = TransitiveBitemporalCascadeAndCounterfactualFork.ReplayScope.hypothetical forkName ∧
    pktLive.zone1PrefixText = plan.previewPacket.zone1PrefixText ∧
    plan.previewPacket.hypothesisCards.length = hypotheses.length ∧
    plan.previewPacket.favoredPathCollapsed = false ∧
    BoundedDecisionTreeAndConflictAdjudication.buildBoundedDecisionTreePlan
      basePacket renderZone2 baseWalSnapshot forkName sealOf query mutsPlan nodes fuel
      claimsExhaustive costOf pairCountOf drillDownIdsPlan requestedDepth branches
      (hypotheses.map (CompetingHypothesesBranchMatrixAndLineage.perturbHeuristics newMissing newFit)) = plan ∧
    CompetingHypothesesBranchMatrixAndLineage.NonAuthoritative plan.authority ∧
    plan.actionAuthorized = false ∧
    adjRes.rawObservations = batch ∧
    CompetingHypothesesBranchMatrixAndLineage.NonAuthoritative adjRes.authority ∧
    adjRes.actionAuthorized = false ∧
    (ContextGovernanceBoundary.GovernanceExecutionAuthority → False) := by
  intro pktLive plan adjRes
  rcases BoundedDecisionTreeAndConflictAdjudication.bounded_decision_tree_and_conflict_adjudication_soundness
      basePacket renderZone2 baseWalSnapshot forkName sealOf query mutsBefore mutsPlan nodes fuel
      claimsExhaustive costOf pairCountOf drillDownIdsBefore drillDownIdsPlan requestedDepth
      newMissing newFit branches hypotheses batch conflict adj with
    ⟨hAllRead, hDepthReq, hDepthCap, hWal, hSnap, hScope, hZ1, hLen, hNoCol, hHeur,
     hPlanNonAuth, hPlanNoAct, hRaw, hAdjNonAuth, hAdjNoAct⟩
  exact ⟨hAllRead, hDepthReq, hDepthCap, hWal, hSnap, hScope, hZ1, hLen, hNoCol, hHeur,
         hPlanNonAuth, hPlanNoAct, hRaw, hAdjNonAuth, hAdjNoAct, assurance_carries_zero_authority⟩

/-- Stage 24 / Slice 83 Capstone Closure:
    Converges adaptive bounded-horizon read-discriminator decision-tree cursor
    advancement (`O(depth)` fast-path subtree walk with strict depth decrease),
    fail-closed re-planning on unexpected outcome / unresolved conflict /
    bitemporal lineage drift / stale plan digest, zero WAL mutation, Zone-1
    KV-prefix zero-drift, 1-to-1 competing hypothesis preservation, heuristic
    invariance, and unconditional zero execution authority (even when converged
    to a single surviving hypothesis) into the end-to-end governance closure. -/
theorem slice83_decision_tree_cursor_and_bitemporal_replan_closure
    {BId HId EId QId Obs SId MId : Type}
    [DecidableEq BId] [DecidableEq EId] [DecidableEq HId] [DecidableEq Obs] [DecidableEq SId]
    (basePacket : ConsumerLocalImportedAttestationAndTurnPacket.TwoZoneTurnPacket)
    (renderZone2 :
      List (TwoZoneHypothesisTurnPacketAndL3Escalation.Zone2HypothesisCard HId EId QId) →
      List (JournalProjectedHypothesisClosureAndDiscriminator.ReadDiscriminatorCandidate BId) →
      String)
    (baseWalSnapshot : TransitiveBitemporalCascadeAndCounterfactualFork.WorkspaceTemporalSnapshot)
    (forkName : String)
    (sealOf : EId → JournalProjectedHypothesisClosureAndDiscriminator.EvidenceSeal EId SId)
    (query : JournalProjectedHypothesisClosureAndDiscriminator.BitemporalCoord)
    (mutsBefore mutsPrior mutsLive :
      List (JournalProjectedHypothesisClosureAndDiscriminator.JournalMutation SId MId))
    (nodes : List (CompetingHypothesesBranchMatrixAndLineage.EvidenceNode EId))
    (fuel : Nat)
    (claimsExhaustive : Bool)
    (costOf pairCountOf : BId → Nat)
    (drillDownIdsBefore drillDownIdsLive : List HId)
    (requestedDepth : Nat)
    (newMissing newFit : HId → Nat)
    (branches : List (CompetingHypothesesBranchMatrixAndLineage.BoundedBranchProposal BId HId EId Obs))
    (hypotheses : List (CompetingHypothesesBranchMatrixAndLineage.CompetingHypothesis HId EId QId))
    (admittedSteps : List (BId × Obs))
    (hasUnresolvedConflict stalePlanDigest : Bool) :
    let pktBefore := TwoZoneHypothesisTurnPacketAndL3Escalation.buildTwoZoneHypothesisTurnPacket
      basePacket renderZone2 sealOf query mutsBefore nodes fuel claimsExhaustive
      costOf pairCountOf drillDownIdsBefore branches hypotheses
    let cur := DecisionTreeCursorAdvancementAndBitemporalReplan.buildAdaptiveDecisionTreeCursor
      basePacket renderZone2 baseWalSnapshot forkName sealOf query mutsPrior mutsLive nodes fuel
      claimsExhaustive costOf pairCountOf drillDownIdsLive requestedDepth branches hypotheses
      admittedSteps hasUnresolvedConflict stalePlanDigest
    BoundedDecisionTreeAndConflictAdjudication.treeAllReadDiscriminatorsB cur.activeTree = true ∧
    BoundedDecisionTreeAndConflictAdjudication.treeDepth cur.activeTree ≤ requestedDepth ∧
    BoundedDecisionTreeAndConflictAdjudication.treeDepth cur.activeTree ≤
      BoundedDecisionTreeAndConflictAdjudication.maxDecisionTreeDepth ∧
    (cur.fastPathHit = true → 0 < cur.walkedStepCount →
      BoundedDecisionTreeAndConflictAdjudication.treeDepth cur.activeTree <
      BoundedDecisionTreeAndConflictAdjudication.treeDepth cur.priorTree) ∧
    cur.walMutated = false ∧
    cur.baseWalSnapshot = baseWalSnapshot ∧
    cur.scope = TransitiveBitemporalCascadeAndCounterfactualFork.ReplayScope.hypothetical forkName ∧
    pktBefore.zone1PrefixText = cur.previewPacket.zone1PrefixText ∧
    cur.previewPacket.hypothesisCards.length = hypotheses.length ∧
    cur.previewPacket.favoredPathCollapsed = false ∧
    DecisionTreeCursorAdvancementAndBitemporalReplan.buildAdaptiveDecisionTreeCursor
      basePacket renderZone2 baseWalSnapshot forkName sealOf query mutsPrior mutsLive nodes fuel
      claimsExhaustive costOf pairCountOf drillDownIdsLive requestedDepth branches
      (hypotheses.map (CompetingHypothesesBranchMatrixAndLineage.perturbHeuristics newMissing newFit))
      admittedSteps hasUnresolvedConflict stalePlanDigest = cur ∧
    CompetingHypothesesBranchMatrixAndLineage.NonAuthoritative cur.authority ∧
    cur.actionAuthorized = false ∧
    cur.destructiveAutoAuthorized = false ∧
    (ContextGovernanceBoundary.GovernanceExecutionAuthority → False) := by
  intro pktBefore cur
  rcases DecisionTreeCursorAdvancementAndBitemporalReplan.decision_tree_cursor_and_bitemporal_replan_soundness
      basePacket renderZone2 baseWalSnapshot forkName sealOf query mutsBefore mutsPrior mutsLive
      nodes fuel claimsExhaustive costOf pairCountOf drillDownIdsBefore drillDownIdsLive
      requestedDepth newMissing newFit branches hypotheses admittedSteps
      hasUnresolvedConflict stalePlanDigest with
    ⟨hAllRead, hDepthReq, hDepthCap, hStrict, hWal, hSnap, hScope, hZ1, hLen, hNoCol,
     hHeur, hNonAuth, hNoAct, hNoDestr⟩
  exact ⟨hAllRead, hDepthReq, hDepthCap, hStrict, hWal, hSnap, hScope, hZ1, hLen, hNoCol,
         hHeur, hNonAuth, hNoAct, hNoDestr, assurance_carries_zero_authority⟩

/-- Stage 25 / Slice 84 Capstone Closure:
    Converges read-only converged investigation handover envelope sealing
    (1-to-1 competing-hypothesis preservation, Zone-1 KV-prefix zero-drift,
    heuristic invariance, strictly unexecuted candidate remediation proposals,
    unconditional non-authority) and the 8-guard fail-closed external
    signed-attestation / Cedar approval gate (with bitemporal TOCTOU fence and
    unconditional zero WAL mutation / zero inference-layer execution authority)
    into the end-to-end governance closure. -/
theorem slice84_converged_handover_envelope_and_approval_boundary_closure
    {AId BId HId EId QId Obs SId MId DId : Type}
    [DecidableEq BId] [DecidableEq EId] [DecidableEq HId]
    [DecidableEq Obs] [DecidableEq SId] [DecidableEq DId]
    (basePacket : ConsumerLocalImportedAttestationAndTurnPacket.TwoZoneTurnPacket)
    (renderZone2 :
      List (TwoZoneHypothesisTurnPacketAndL3Escalation.Zone2HypothesisCard HId EId QId) →
      List (JournalProjectedHypothesisClosureAndDiscriminator.ReadDiscriminatorCandidate BId) →
      String)
    (baseWalSnapshot : TransitiveBitemporalCascadeAndCounterfactualFork.WorkspaceTemporalSnapshot)
    (forkName : String)
    (envelopeDigest : DId)
    (sealOf : EId → JournalProjectedHypothesisClosureAndDiscriminator.EvidenceSeal EId SId)
    (query : JournalProjectedHypothesisClosureAndDiscriminator.BitemporalCoord)
    (mutsBefore mutsPrior mutsLive :
      List (JournalProjectedHypothesisClosureAndDiscriminator.JournalMutation SId MId))
    (nodes : List (CompetingHypothesesBranchMatrixAndLineage.EvidenceNode EId))
    (fuel : Nat)
    (claimsExhaustive : Bool)
    (costOf pairCountOf : BId → Nat)
    (drillDownIdsBefore drillDownIdsLive : List HId)
    (requestedDepth : Nat)
    (newMissing newFit : HId → Nat)
    (branches : List (CompetingHypothesesBranchMatrixAndLineage.BoundedBranchProposal BId HId EId Obs))
    (hypotheses : List (CompetingHypothesesBranchMatrixAndLineage.CompetingHypothesis HId EId QId))
    (admittedSteps : List (BId × Obs))
    (hasUnresolvedConflict stalePlanDigest : Bool)
    (liveLineageSignatureAtApproval : List Bool)
    (liveUnresolvedConflictAtApproval : Bool)
    (att : ConvergedHandoverEnvelopeAndApprovalBoundary.HandoverApprovalAttestation AId BId DId) :
    let pktBefore := TwoZoneHypothesisTurnPacketAndL3Escalation.buildTwoZoneHypothesisTurnPacket
      basePacket renderZone2 sealOf query mutsBefore nodes fuel claimsExhaustive
      costOf pairCountOf drillDownIdsBefore branches hypotheses
    let env := ConvergedHandoverEnvelopeAndApprovalBoundary.buildConvergedHandoverEnvelope
      basePacket renderZone2 baseWalSnapshot forkName envelopeDigest sealOf query
      mutsPrior mutsLive nodes fuel claimsExhaustive costOf pairCountOf drillDownIdsLive
      requestedDepth branches hypotheses admittedSteps hasUnresolvedConflict stalePlanDigest
    let verdict := ConvergedHandoverEnvelopeAndApprovalBoundary.evaluateHandoverApprovalGate
      env liveLineageSignatureAtApproval liveUnresolvedConflictAtApproval att
    env.previewPacket.hypothesisCards.length = hypotheses.length ∧
    env.previewPacket.favoredPathCollapsed = false ∧
    env.competingHypothesisCount = hypotheses.length ∧
    pktBefore.zone1PrefixText = env.previewPacket.zone1PrefixText ∧
    ConvergedHandoverEnvelopeAndApprovalBoundary.buildConvergedHandoverEnvelope
      basePacket renderZone2 baseWalSnapshot forkName envelopeDigest sealOf query
      mutsPrior mutsLive nodes fuel claimsExhaustive costOf pairCountOf drillDownIdsLive
      requestedDepth branches
      (hypotheses.map (CompetingHypothesesBranchMatrixAndLineage.perturbHeuristics newMissing newFit))
      admittedSteps hasUnresolvedConflict stalePlanDigest = env ∧
    (∀ p ∈ env.candidateProposals,
      p.branchKind = CompetingHypothesesBranchMatrixAndLineage.BranchKind.destructiveRemediation ∧
      p.candidateProposalOnly = true ∧
      p.actionAuthorized = false ∧
      p.runtimeExecuted = false) ∧
    CompetingHypothesesBranchMatrixAndLineage.NonAuthoritative env.authority ∧
    env.actionAuthorized = false ∧
    env.runtimeExecuted = false ∧
    env.walMutated = false ∧
    env.baseWalSnapshot = baseWalSnapshot ∧
    env.scope = TransitiveBitemporalCascadeAndCounterfactualFork.ReplayScope.hypothetical forkName ∧
    verdict.walMutated = false ∧
    verdict.baseWalSnapshot = baseWalSnapshot ∧
    verdict.scope = TransitiveBitemporalCascadeAndCounterfactualFork.ReplayScope.hypothetical forkName ∧
    CompetingHypothesesBranchMatrixAndLineage.NonAuthoritative verdict.inferenceAuthority ∧
    verdict.inferenceLayerAuthorized = false ∧
    verdict.runtimeExecuted = false ∧
    (ContextGovernanceBoundary.GovernanceExecutionAuthority → False) := by
  intro pktBefore env verdict
  rcases ConvergedHandoverEnvelopeAndApprovalBoundary.converged_handover_envelope_and_approval_boundary_soundness
      basePacket renderZone2 baseWalSnapshot forkName envelopeDigest sealOf query
      mutsBefore mutsPrior mutsLive nodes fuel claimsExhaustive costOf pairCountOf
      drillDownIdsBefore drillDownIdsLive requestedDepth newMissing newFit branches hypotheses
      admittedSteps hasUnresolvedConflict stalePlanDigest liveLineageSignatureAtApproval
      liveUnresolvedConflictAtApproval att with
    ⟨hLen, hNoCol, hCompCnt, hZ1, hHeur, hCand, hEnvNonAuth, hEnvNoAct, hEnvNoExec,
     hEnvWal, hEnvSnap, hEnvScope, hVerWal, hVerSnap, hVerScope, hVerNonAuth,
     hVerNoInfAuth, hVerNoExec⟩
  exact ⟨hLen, hNoCol, hCompCnt, hZ1, hHeur, hCand, hEnvNonAuth, hEnvNoAct, hEnvNoExec,
         hEnvWal, hEnvSnap, hEnvScope, hVerWal, hVerSnap, hVerScope, hVerNonAuth,
         hVerNoInfAuth, hVerNoExec, assurance_carries_zero_authority⟩

/-- Stage 26 / Slice 85 Capstone Closure:
    Converges one-shot replay-proof external handoff ticket redemption
    (append-only monotonic ledger, idempotent retry, signed-attestation &
    Cedar permit floor, exact binding & monotone execution time, unconditional
    zero follow-up authority) and post-execution non-collapsing bitemporal
    verification closure (1-to-1 competing-hypothesis preservation, Zone-1
    KV-prefix zero-drift, heuristic invariance, fail-closed regression reopen,
    zero WAL mutation, zero follow-up authority) into the end-to-end governance
    closure. -/
theorem slice85_handoff_ticket_redemption_and_post_execution_verification_closure
    {RId AId BId HId EId QId Obs SId MId DId : Type}
    [DecidableEq AId] [DecidableEq BId] [DecidableEq EId] [DecidableEq HId]
    [DecidableEq Obs] [DecidableEq SId] [DecidableEq DId]
    (basePacket : ConsumerLocalImportedAttestationAndTurnPacket.TwoZoneTurnPacket)
    (renderZone2 :
      List (TwoZoneHypothesisTurnPacketAndL3Escalation.Zone2HypothesisCard HId EId QId) →
      List (JournalProjectedHypothesisClosureAndDiscriminator.ReadDiscriminatorCandidate BId) →
      String)
    (baseWalSnapshot : TransitiveBitemporalCascadeAndCounterfactualFork.WorkspaceTemporalSnapshot)
    (forkName : String)
    (envelopeDigest : DId)
    (sealOf : EId → JournalProjectedHypothesisClosureAndDiscriminator.EvidenceSeal EId SId)
    (queryBefore queryVerify : JournalProjectedHypothesisClosureAndDiscriminator.BitemporalCoord)
    (mutsBefore mutsVerify :
      List (JournalProjectedHypothesisClosureAndDiscriminator.JournalMutation SId MId))
    (nodes : List (CompetingHypothesesBranchMatrixAndLineage.EvidenceNode EId))
    (fuel : Nat)
    (claimsExhaustive : Bool)
    (costOf pairCountOf : BId → Nat)
    (drillDownIdsBefore drillDownIdsVerify : List HId)
    (newMissing newFit : HId → Nat)
    (branches : List (CompetingHypothesesBranchMatrixAndLineage.BoundedBranchProposal BId HId EId Obs))
    (hypotheses : List (CompetingHypothesesBranchMatrixAndLineage.CompetingHypothesis HId EId QId))
    (ledger :
      List (HandoffTicketRedemptionAndPostExecutionVerification.RedemptionLedgerEntry RId AId HId BId DId))
    (verdict : ConvergedHandoverEnvelopeAndApprovalBoundary.ExternalHandoffVerdict AId HId BId DId)
    (sealedClockDomain approvalTime verificationTime : Nat)
    (receipt :
      HandoffTicketRedemptionAndPostExecutionVerification.ExternalExecutionReceipt RId AId HId BId DId)
    (hasUnresolvedPostConflict : Bool) :
    let pktBefore := TwoZoneHypothesisTurnPacketAndL3Escalation.buildTwoZoneHypothesisTurnPacket
      basePacket renderZone2 sealOf queryBefore mutsBefore nodes fuel claimsExhaustive
      costOf pairCountOf drillDownIdsBefore branches hypotheses
    let redemption := HandoffTicketRedemptionAndPostExecutionVerification.redeemHandoffTicket
      ledger verdict sealedClockDomain approvalTime receipt
    let closure := HandoffTicketRedemptionAndPostExecutionVerification.buildPostExecutionVerificationClosure
      basePacket renderZone2 baseWalSnapshot forkName envelopeDigest sealOf queryVerify mutsVerify
      nodes fuel claimsExhaustive costOf pairCountOf drillDownIdsVerify branches hypotheses
      redemption verificationTime hasUnresolvedPostConflict
    (∀ e ∈ ledger, e ∈ redemption.ledgerAfter) ∧
    ledger.length ≤ redemption.ledgerAfter.length ∧
    CompetingHypothesesBranchMatrixAndLineage.NonAuthoritative redemption.inferenceAuthority ∧
    redemption.followUpActionAuthorized = false ∧
    redemption.retroactiveHypothesisAuthenticated = false ∧
    redemption.runtimeExecuted = false ∧
    closure.postVerificationPacket.hypothesisCards.length = hypotheses.length ∧
    closure.postVerificationPacket.favoredPathCollapsed = false ∧
    closure.competingHypothesisCount = hypotheses.length ∧
    pktBefore.zone1PrefixText = closure.postVerificationPacket.zone1PrefixText ∧
    HandoffTicketRedemptionAndPostExecutionVerification.buildPostExecutionVerificationClosure
      basePacket renderZone2 baseWalSnapshot forkName envelopeDigest sealOf queryVerify mutsVerify
      nodes fuel claimsExhaustive costOf pairCountOf drillDownIdsVerify branches
      (hypotheses.map (CompetingHypothesesBranchMatrixAndLineage.perturbHeuristics newMissing newFit))
      redemption verificationTime hasUnresolvedPostConflict = closure ∧
    CompetingHypothesesBranchMatrixAndLineage.NonAuthoritative closure.authority ∧
    closure.actionAuthorized = false ∧
    closure.followUpAutoAuthorized = false ∧
    closure.retroactiveHypothesisAuthenticated = false ∧
    closure.runtimeExecuted = false ∧
    closure.walMutated = false ∧
    closure.baseWalSnapshot = baseWalSnapshot ∧
    closure.scope = TransitiveBitemporalCascadeAndCounterfactualFork.ReplayScope.hypothetical forkName ∧
    (ContextGovernanceBoundary.GovernanceExecutionAuthority → False) := by
  intro pktBefore redemption closure
  rcases HandoffTicketRedemptionAndPostExecutionVerification.handoff_ticket_redemption_and_post_execution_verification_soundness
      basePacket renderZone2 baseWalSnapshot forkName envelopeDigest sealOf queryBefore queryVerify
      mutsBefore mutsVerify nodes fuel claimsExhaustive costOf pairCountOf drillDownIdsBefore
      drillDownIdsVerify newMissing newFit branches hypotheses ledger verdict sealedClockDomain
      approvalTime verificationTime receipt hasUnresolvedPostConflict with
    ⟨hMonoMem, hMonoLen, hRedNonAuth, hRedNoFollow, hRedNoRetro, hRedNoExec,
     hLen, hNoCol, hCompCnt, hZ1, hHeur,
     hClosNonAuth, hClosNoAct, hClosNoFollow, hClosNoRetro, hClosNoExec,
     hClosWal, hClosSnap, hClosScope⟩
  exact ⟨hMonoMem, hMonoLen, hRedNonAuth, hRedNoFollow, hRedNoRetro, hRedNoExec,
         hLen, hNoCol, hCompCnt, hZ1, hHeur,
         hClosNonAuth, hClosNoAct, hClosNoFollow, hClosNoRetro, hClosNoExec,
         hClosWal, hClosSnap, hClosScope, assurance_carries_zero_authority⟩

/-- Stage 27 / Slice 86 Capstone Closure:
    Converges signed-attestation handoff ticket revocation (append-only,
    non-retroactive, replay-safe), TTL expiry & revocation fenced redemption,
    and immutable cross-session investigation audit archive closure into the
    end-to-end context governance assurance closure. -/
theorem slice86_ticket_revocation_expiry_and_audit_archive_closure
    {RevId RId AId BId HId EId QId Obs SId MId DId : Type}
    [DecidableEq AId] [DecidableEq BId] [DecidableEq EId] [DecidableEq HId]
    [DecidableEq Obs] [DecidableEq SId] [DecidableEq DId]
    (basePacket : ConsumerLocalImportedAttestationAndTurnPacket.TwoZoneTurnPacket)
    (renderZone2 :
      List (TwoZoneHypothesisTurnPacketAndL3Escalation.Zone2HypothesisCard HId EId QId) →
      List (JournalProjectedHypothesisClosureAndDiscriminator.ReadDiscriminatorCandidate BId) →
      String)
    (baseWalSnapshot : TransitiveBitemporalCascadeAndCounterfactualFork.WorkspaceTemporalSnapshot)
    (forkName : String)
    (envelopeDigest : DId)
    (verdict : ConvergedHandoverEnvelopeAndApprovalBoundary.ExternalHandoffVerdict AId HId BId DId)
    (sealedTicketDigest : DId)
    (sealedClockDomain approvalTime expiresAt auditTime verificationTime : Nat)
    (revocations :
      List (TicketRevocationExpiryAndAuditArchiveClosure.TicketRevocationLedgerEntry RevId DId))
    (redemptions :
      List (HandoffTicketRedemptionAndPostExecutionVerification.RedemptionLedgerEntry RId AId HId BId DId))
    (revReq :
      TicketRevocationExpiryAndAuditArchiveClosure.TicketRevocationRequest RevId DId)
    (receipt :
      HandoffTicketRedemptionAndPostExecutionVerification.ExternalExecutionReceipt RId AId HId BId DId)
    (sealOf : EId → JournalProjectedHypothesisClosureAndDiscriminator.EvidenceSeal EId SId)
    (queryBefore queryVerify : JournalProjectedHypothesisClosureAndDiscriminator.BitemporalCoord)
    (mutsBefore mutsVerify :
      List (JournalProjectedHypothesisClosureAndDiscriminator.JournalMutation SId MId))
    (nodes : List (CompetingHypothesesBranchMatrixAndLineage.EvidenceNode EId))
    (fuel : Nat)
    (claimsExhaustive : Bool)
    (costOf pairCountOf : BId → Nat)
    (drillDownIdsBefore drillDownIdsVerify : List HId)
    (newMissing newFit : HId → Nat)
    (branches : List (CompetingHypothesesBranchMatrixAndLineage.BoundedBranchProposal BId HId EId Obs))
    (hypotheses : List (CompetingHypothesesBranchMatrixAndLineage.CompetingHypothesis HId EId QId))
    (hasUnresolvedPostConflict : Bool) :
    let pktBefore := TwoZoneHypothesisTurnPacketAndL3Escalation.buildTwoZoneHypothesisTurnPacket
      basePacket renderZone2 sealOf queryBefore mutsBefore nodes fuel claimsExhaustive
      costOf pairCountOf drillDownIdsBefore branches hypotheses
    let revRes := TicketRevocationExpiryAndAuditArchiveClosure.recordTicketRevocation
      revocations redemptions verdict sealedTicketDigest sealedClockDomain approvalTime revReq
    let fenced := TicketRevocationExpiryAndAuditArchiveClosure.redeemHandoffTicketFenced
      revRes.revocationLedgerAfter redemptions verdict sealedClockDomain approvalTime expiresAt
      receipt
    let redemption := HandoffTicketRedemptionAndPostExecutionVerification.redeemHandoffTicket
      redemptions verdict sealedClockDomain approvalTime receipt
    let archive := TicketRevocationExpiryAndAuditArchiveClosure.buildInvestigationAuditArchiveBundle
      basePacket renderZone2 baseWalSnapshot forkName envelopeDigest verdict.status
      (some sealedTicketDigest) approvalTime expiresAt auditTime revRes.revocationLedgerAfter
      fenced.ledgerAfter sealOf queryVerify mutsVerify nodes fuel claimsExhaustive costOf
      pairCountOf drillDownIdsVerify branches hypotheses redemption verificationTime
      hasUnresolvedPostConflict
    (∀ e ∈ revocations, e ∈ revRes.revocationLedgerAfter) ∧
    revocations.length ≤ revRes.revocationLedgerAfter.length ∧
    revRes.redemptionLedgerSnapshot = redemptions ∧
    CompetingHypothesesBranchMatrixAndLineage.NonAuthoritative revRes.inferenceAuthority ∧
    revRes.followUpActionAuthorized = false ∧
    revRes.priorRedemptionErased = false ∧
    revRes.runtimeExecuted = false ∧
    (∀ e ∈ redemptions, e ∈ fenced.ledgerAfter) ∧
    redemptions.length ≤ fenced.ledgerAfter.length ∧
    CompetingHypothesesBranchMatrixAndLineage.NonAuthoritative fenced.inferenceAuthority ∧
    fenced.followUpActionAuthorized = false ∧
    fenced.retroactiveHypothesisAuthenticated = false ∧
    fenced.runtimeExecuted = false ∧
    archive.postVerificationPacket.hypothesisCards.length = hypotheses.length ∧
    archive.postVerificationPacket.favoredPathCollapsed = false ∧
    archive.competingHypothesisCount = hypotheses.length ∧
    pktBefore.zone1PrefixText = archive.zone1PrefixText ∧
    TicketRevocationExpiryAndAuditArchiveClosure.buildInvestigationAuditArchiveBundle
      basePacket renderZone2 baseWalSnapshot forkName envelopeDigest verdict.status
      (some sealedTicketDigest) approvalTime expiresAt auditTime revRes.revocationLedgerAfter
      fenced.ledgerAfter sealOf queryVerify mutsVerify nodes fuel claimsExhaustive costOf
      pairCountOf drillDownIdsVerify branches
      (hypotheses.map (CompetingHypothesesBranchMatrixAndLineage.perturbHeuristics newMissing newFit))
      redemption verificationTime hasUnresolvedPostConflict = archive ∧
    CompetingHypothesesBranchMatrixAndLineage.NonAuthoritative archive.authority ∧
    archive.actionAuthorized = false ∧
    archive.followUpAutoAuthorized = false ∧
    archive.retroactiveHypothesisAuthenticated = false ∧
    archive.runtimeExecuted = false ∧
    archive.walMutated = false ∧
    archive.baseWalSnapshot = baseWalSnapshot ∧
    archive.scope = TransitiveBitemporalCascadeAndCounterfactualFork.ReplayScope.hypothetical forkName ∧
    (ContextGovernanceBoundary.GovernanceExecutionAuthority → False) := by
  intro pktBefore revRes fenced redemption archive
  rcases TicketRevocationExpiryAndAuditArchiveClosure.ticket_revocation_expiry_and_audit_archive_closure_soundness
      basePacket renderZone2 baseWalSnapshot forkName envelopeDigest verdict sealedTicketDigest
      sealedClockDomain approvalTime expiresAt auditTime verificationTime revocations redemptions
      revReq receipt sealOf queryBefore queryVerify mutsBefore mutsVerify nodes fuel
      claimsExhaustive costOf pairCountOf drillDownIdsBefore drillDownIdsVerify newMissing newFit
      branches hypotheses hasUnresolvedPostConflict with
    ⟨hRevMem, hRevLen, hRevSnap, hRevNonAuth, hRevNoFollow, hRevNoErase, hRevNoExec,
     hFenMem, hFenLen, hFenNonAuth, hFenNoFollow, hFenNoRetro, hFenNoExec,
     hLen, hNoCol, hCompCnt, hZ1, hHeur,
     hArchNonAuth, hArchNoAct, hArchNoFollow, hArchNoRetro, hArchNoExec,
     hArchWal, hArchSnap, hArchScope⟩
  exact ⟨hRevMem, hRevLen, hRevSnap, hRevNonAuth, hRevNoFollow, hRevNoErase, hRevNoExec,
         hFenMem, hFenLen, hFenNonAuth, hFenNoFollow, hFenNoRetro, hFenNoExec,
         hLen, hNoCol, hCompCnt, hZ1, hHeur,
         hArchNonAuth, hArchNoAct, hArchNoFollow, hArchNoRetro, hArchNoExec,
         hArchWal, hArchSnap, hArchScope, assurance_carries_zero_authority⟩

/-- Stage 28 / Slice 87 Capstone Closure:
    Converges offline deterministic cross-session audit archive verification
    (completeness, soundness, tamper rejection, heuristic invariance) and
    cross-session multi-archive custody diff (reflexive replay, Zone-1
    zero-drift, monotone ledger counters, zero authority) into the end-to-end
    context governance assurance closure. -/
theorem slice87_audit_archive_offline_verification_and_custody_diff_closure
    {RevId RId AId BId HId EId QId Obs SId MId DId : Type}
    [DecidableEq BId] [DecidableEq EId] [DecidableEq HId] [DecidableEq Obs]
    [DecidableEq SId] [DecidableEq DId]
    (digestOf :
      TicketRevocationExpiryAndAuditArchiveClosure.InvestigationAuditArchiveBundle HId EId QId BId DId →
      DId)
    (basePacket : ConsumerLocalImportedAttestationAndTurnPacket.TwoZoneTurnPacket)
    (renderZone2 :
      List (TwoZoneHypothesisTurnPacketAndL3Escalation.Zone2HypothesisCard HId EId QId) →
      List (JournalProjectedHypothesisClosureAndDiscriminator.ReadDiscriminatorCandidate BId) →
      String)
    (baseWalSnapshot : TransitiveBitemporalCascadeAndCounterfactualFork.WorkspaceTemporalSnapshot)
    (forkName : String)
    (envelopeDigest : DId)
    (verdictStatus : ConvergedHandoverEnvelopeAndApprovalBoundary.ExternalHandoffStatus)
    (ticketDigest : Option DId)
    (approvalTime expiresAt auditTime : Nat)
    (revocations :
      List (TicketRevocationExpiryAndAuditArchiveClosure.TicketRevocationLedgerEntry RevId DId))
    (redemptions :
      List (HandoffTicketRedemptionAndPostExecutionVerification.RedemptionLedgerEntry RId AId HId BId DId))
    (sealOf : EId → JournalProjectedHypothesisClosureAndDiscriminator.EvidenceSeal EId SId)
    (queryVerify : JournalProjectedHypothesisClosureAndDiscriminator.BitemporalCoord)
    (mutsVerify :
      List (JournalProjectedHypothesisClosureAndDiscriminator.JournalMutation SId MId))
    (nodes : List (CompetingHypothesesBranchMatrixAndLineage.EvidenceNode EId))
    (fuel : Nat)
    (claimsExhaustive : Bool)
    (costOf pairCountOf : BId → Nat)
    (drillDownIdsVerify : List HId)
    (newMissing newFit : HId → Nat)
    (branches : List (CompetingHypothesesBranchMatrixAndLineage.BoundedBranchProposal BId HId EId Obs))
    (hypotheses : List (CompetingHypothesesBranchMatrixAndLineage.CompetingHypothesis HId EId QId))
    (redemption :
      HandoffTicketRedemptionAndPostExecutionVerification.TicketRedemptionResult RId AId HId BId DId)
    (verificationTime : Nat)
    (hasUnresolvedPostConflict : Bool) :
    let archive := TicketRevocationExpiryAndAuditArchiveClosure.buildInvestigationAuditArchiveBundle
      basePacket renderZone2 baseWalSnapshot forkName envelopeDigest verdictStatus ticketDigest
      approvalTime expiresAt auditTime revocations redemptions sealOf queryVerify mutsVerify
      nodes fuel claimsExhaustive costOf pairCountOf drillDownIdsVerify branches hypotheses
      redemption verificationTime hasUnresolvedPostConflict
    let surface := AuditArchiveOfflineVerificationAndCustodyDiff.projectArchiveToClaimedSurface
      digestOf archive
    let report := AuditArchiveOfflineVerificationAndCustodyDiff.verifyInvestigationAuditArchive
      digestOf archive surface
    let diff := AuditArchiveOfflineVerificationAndCustodyDiff.diffInvestigationAuditArchives
      surface surface
    report.status = .verifiedAuthentic ∧
    report.tamperReasons = [] ∧
    report.zone1ZeroDrift = true ∧
    report.competingHypothesesPreserved = true ∧
    report.zeroAuthorityVerified = true ∧
    AuditArchiveOfflineVerificationAndCustodyDiff.verifyInvestigationAuditArchive digestOf
      (TicketRevocationExpiryAndAuditArchiveClosure.buildInvestigationAuditArchiveBundle
        basePacket renderZone2 baseWalSnapshot forkName envelopeDigest verdictStatus ticketDigest
        approvalTime expiresAt auditTime revocations redemptions sealOf queryVerify mutsVerify
        nodes fuel claimsExhaustive costOf pairCountOf drillDownIdsVerify branches
        (hypotheses.map (CompetingHypothesesBranchMatrixAndLineage.perturbHeuristics newMissing newFit))
        redemption verificationTime hasUnresolvedPostConflict)
      surface = report ∧
    CompetingHypothesesBranchMatrixAndLineage.NonAuthoritative report.authority ∧
    report.actionAuthorized = false ∧
    report.followUpAutoAuthorized = false ∧
    report.retroactiveHypothesisAuthenticated = false ∧
    report.runtimeExecuted = false ∧
    report.walMutated = false ∧
    diff.diffKind = .identicalReplay ∧
    diff.divergenceReasons = [] ∧
    diff.zone1ZeroDrift = true ∧
    diff.monotoneLedgerCounters = true ∧
    diff.redemptionDelta = 0 ∧
    diff.revocationDelta = 0 ∧
    CompetingHypothesesBranchMatrixAndLineage.NonAuthoritative diff.authority ∧
    diff.actionAuthorized = false ∧
    diff.followUpAutoAuthorized = false ∧
    diff.retroactiveHypothesisAuthenticated = false ∧
    diff.runtimeExecuted = false ∧
    diff.walMutated = false ∧
    (ContextGovernanceBoundary.GovernanceExecutionAuthority → False) := by
  intro archive surface report diff
  rcases AuditArchiveOfflineVerificationAndCustodyDiff.audit_archive_offline_verification_and_custody_diff_soundness
      digestOf basePacket renderZone2 baseWalSnapshot forkName envelopeDigest verdictStatus
      ticketDigest approvalTime expiresAt auditTime revocations redemptions sealOf queryVerify
      mutsVerify nodes fuel claimsExhaustive costOf pairCountOf drillDownIdsVerify newMissing
      newFit branches hypotheses redemption verificationTime hasUnresolvedPostConflict with
    ⟨hSt, hReas, hZ1, hComp, hZero, hHeur,
     hRepNA, hRepAct, hRepFol, hRepRet, hRepEx, hRepWal,
     hDiffK, hDiffR, hDiffZ1, hDiffMono, hRedD, hRevD,
     hDiffNA, hDiffAct, hDiffFol, hDiffRet, hDiffEx, hDiffWal⟩
  exact ⟨hSt, hReas, hZ1, hComp, hZero, hHeur,
         hRepNA, hRepAct, hRepFol, hRepRet, hRepEx, hRepWal,
         hDiffK, hDiffR, hDiffZ1, hDiffMono, hRedD, hRevD,
         hDiffNA, hDiffAct, hDiffFol, hDiffRet, hDiffEx, hDiffWal,
         assurance_carries_zero_authority⟩

/-- Stage 29 / Slice 88 Capstone Closure:
    Converges hash-chained cross-session audit archive sealing (genesis
    completeness, inductive chain validity, idempotent head replay, fail-closed
    tamper/fork/rollback rejection) and multi-auditor independent attestation
    quorum (`.signedAttestation` floor, Sybil resistance, 2-of-2 completeness,
    conflict & authority-escalation fail-closed rejection, unconditional zero
    authority) into the end-to-end context governance assurance closure. -/
theorem slice88_chained_audit_archive_seal_and_auditor_quorum_closure
    {SId AttId AudId RevId RId AId BId HId EId QId Obs SId0 MId DId : Type}
    [DecidableEq AudId] [DecidableEq BId] [DecidableEq EId] [DecidableEq HId]
    [DecidableEq Obs] [DecidableEq SId0] [DecidableEq DId]
    (digestOf :
      TicketRevocationExpiryAndAuditArchiveClosure.InvestigationAuditArchiveBundle HId EId QId BId DId →
      DId)
    (sealDigestOf :
      Option DId →
      AuditArchiveOfflineVerificationAndCustodyDiff.ClaimedAuditArchiveSurface DId →
      DId)
    (basePacket : ConsumerLocalImportedAttestationAndTurnPacket.TwoZoneTurnPacket)
    (renderZone2 :
      List (TwoZoneHypothesisTurnPacketAndL3Escalation.Zone2HypothesisCard HId EId QId) →
      List (JournalProjectedHypothesisClosureAndDiscriminator.ReadDiscriminatorCandidate BId) →
      String)
    (baseWalSnapshot : TransitiveBitemporalCascadeAndCounterfactualFork.WorkspaceTemporalSnapshot)
    (forkName : String)
    (envelopeDigest : DId)
    (verdictStatus : ConvergedHandoverEnvelopeAndApprovalBoundary.ExternalHandoffStatus)
    (ticketDigest : Option DId)
    (approvalTime expiresAt auditTime : Nat)
    (revocations :
      List (TicketRevocationExpiryAndAuditArchiveClosure.TicketRevocationLedgerEntry RevId DId))
    (redemptions :
      List (HandoffTicketRedemptionAndPostExecutionVerification.RedemptionLedgerEntry RId AId HId BId DId))
    (sealOf : EId → JournalProjectedHypothesisClosureAndDiscriminator.EvidenceSeal EId SId0)
    (queryVerify : JournalProjectedHypothesisClosureAndDiscriminator.BitemporalCoord)
    (mutsVerify :
      List (JournalProjectedHypothesisClosureAndDiscriminator.JournalMutation SId0 MId))
    (nodes : List (CompetingHypothesesBranchMatrixAndLineage.EvidenceNode EId))
    (fuel : Nat)
    (claimsExhaustive : Bool)
    (costOf pairCountOf : BId → Nat)
    (drillDownIdsVerify : List HId)
    (branches : List (CompetingHypothesesBranchMatrixAndLineage.BoundedBranchProposal BId HId EId Obs))
    (hypotheses : List (CompetingHypothesesBranchMatrixAndLineage.CompetingHypothesis HId EId QId))
    (redemption :
      HandoffTicketRedemptionAndPostExecutionVerification.TicketRedemptionResult RId AId HId BId DId)
    (verificationTime : Nat)
    (hasUnresolvedPostConflict : Bool)
    (sealId : SId)
    (sealedAt : Nat)
    (targetClockDomain : String)
    (attId1 attId2 : AttId)
    (aud1 aud2 : AudId)
    (signedAt1 signedAt2 : Nat)
    (hDistinctAud : aud1 ≠ aud2) :
    let archive := TicketRevocationExpiryAndAuditArchiveClosure.buildInvestigationAuditArchiveBundle
      basePacket renderZone2 baseWalSnapshot forkName envelopeDigest verdictStatus ticketDigest
      approvalTime expiresAt auditTime revocations redemptions sealOf queryVerify mutsVerify
      nodes fuel claimsExhaustive costOf pairCountOf drillDownIdsVerify branches hypotheses
      redemption verificationTime hasUnresolvedPostConflict
    let surface := AuditArchiveOfflineVerificationAndCustodyDiff.projectArchiveToClaimedSurface
      digestOf archive
    let report := AuditArchiveOfflineVerificationAndCustodyDiff.verifyInvestigationAuditArchive
      digestOf archive surface
    let sealRes := ChainedAuditArchiveSealAndAuditorQuorum.appendAuditArchiveSeal
      sealDigestOf
      ([] : List (ChainedAuditArchiveSealAndAuditorQuorum.AuditArchiveSealEntry SId DId))
      sealId none report surface sealedAt
    let entry : ChainedAuditArchiveSealAndAuditorQuorum.AuditArchiveSealEntry SId DId :=
      { sealId := sealId
        seqIndex := 0
        prevSealDigest := none
        sealDigest := sealDigestOf none surface
        surface := surface
        custodyTransition := none
        sealedAt := sealedAt
        authority := CompetingHypothesesBranchMatrixAndLineage.zeroAuthorityReceipt }
    let a1 : ChainedAuditArchiveSealAndAuditorQuorum.IndependentAuditorAttestation AttId AudId DId :=
      { attestationId := attId1
        auditorId := aud1
        auditorRole := .signedAttestation
        verifiedSealDigest := entry.sealDigest
        verifiedArchiveDigest := surface.claimedArchiveDigest
        verifiedEnvelopeDigest := surface.envelopeDigest
        clockDomain := targetClockDomain
        signedAt := signedAt1 }
    let a2 : ChainedAuditArchiveSealAndAuditorQuorum.IndependentAuditorAttestation AttId AudId DId :=
      { attestationId := attId2
        auditorId := aud2
        auditorRole := .signedAttestation
        verifiedSealDigest := entry.sealDigest
        verifiedArchiveDigest := surface.claimedArchiveDigest
        verifiedEnvelopeDigest := surface.envelopeDigest
        clockDomain := targetClockDomain
        signedAt := signedAt2 }
    let quorum := ChainedAuditArchiveSealAndAuditorQuorum.evaluateAuditorQuorum
      entry targetClockDomain 2 [a1, a2]
    let sybil := ChainedAuditArchiveSealAndAuditorQuorum.evaluateAuditorQuorum
      entry targetClockDomain 2 [a1, a1]
    sealRes.status = .sealedAppended ∧
    sealRes.rejectReasons = [] ∧
    sealRes.ledgerAfterCount = 1 ∧
    ChainedAuditArchiveSealAndAuditorQuorum.verifyAuditSealChain sealDigestOf sealRes.ledger = true ∧
    CompetingHypothesesBranchMatrixAndLineage.NonAuthoritative sealRes.authority ∧
    sealRes.actionAuthorized = false ∧
    sealRes.followUpAutoAuthorized = false ∧
    sealRes.retroactiveHypothesisAuthenticated = false ∧
    sealRes.runtimeExecuted = false ∧
    sealRes.walMutated = false ∧
    quorum.status = .quorumReached ∧
    quorum.distinctValidAuditorCount = 2 ∧
    quorum.hardRejectReasons = [] ∧
    sybil.status ≠ .quorumReached ∧
    CompetingHypothesesBranchMatrixAndLineage.NonAuthoritative quorum.authority ∧
    quorum.actionAuthorized = false ∧
    quorum.followUpAutoAuthorized = false ∧
    quorum.retroactiveHypothesisAuthenticated = false ∧
    quorum.runtimeExecuted = false ∧
    quorum.walMutated = false ∧
    (ContextGovernanceBoundary.GovernanceExecutionAuthority → False) := by
  intro archive surface report sealRes entry a1 a2 quorum sybil
  rcases ChainedAuditArchiveSealAndAuditorQuorum.chained_audit_archive_seal_and_auditor_quorum_soundness
      digestOf sealDigestOf basePacket renderZone2 baseWalSnapshot forkName envelopeDigest
      verdictStatus ticketDigest approvalTime expiresAt auditTime revocations redemptions
      sealOf queryVerify mutsVerify nodes fuel claimsExhaustive costOf pairCountOf
      drillDownIdsVerify branches hypotheses redemption verificationTime
      hasUnresolvedPostConflict sealId sealedAt targetClockDomain attId1 attId2 aud1 aud2
      signedAt1 signedAt2 hDistinctAud with
    ⟨hSSt, hSReas, hSCnt, hSChain, hSNA, hSAct, hSFol, hSRet, hSEx, hSWal,
     hQSt, hQCnt, hQReas, hSyb, hQNA, hQAct, hQFol, hQRet, hQEx, hQWal⟩
  exact ⟨hSSt, hSReas, hSCnt, hSChain, hSNA, hSAct, hSFol, hSRet, hSEx, hSWal,
         hQSt, hQCnt, hQReas, hSyb, hQNA, hQAct, hQFol, hQRet, hQEx, hQWal,
         assurance_carries_zero_authority⟩

/-- Stage 30 / Slice 89 Capstone Closure:
    Converges portable cross-workspace audit quorum certificate export, zero-WAL
    offline certificate verification (digest, chain, target membership,
    recomputed quorum, tamper & forgery fail-closed rejection), and federated
    multi-workspace portfolio verification (poisoned certificate, clock-domain
    drift, duplicate workspace conflict fail-closed rejection, unconditional
    zero authority) into the end-to-end context governance assurance closure. -/
theorem slice89_portable_audit_quorum_certificate_and_federated_verification_closure
    {CId WId SId AttId AudId RevId RId AId BId HId EId QId Obs SId0 MId DId : Type}
    [DecidableEq WId] [DecidableEq AudId] [DecidableEq BId] [DecidableEq EId]
    [DecidableEq HId] [DecidableEq Obs] [DecidableEq SId0] [DecidableEq DId]
    (digestOf :
      TicketRevocationExpiryAndAuditArchiveClosure.InvestigationAuditArchiveBundle HId EId QId BId DId →
      DId)
    (sealDigestOf :
      Option DId →
      AuditArchiveOfflineVerificationAndCustodyDiff.ClaimedAuditArchiveSurface DId →
      DId)
    (certDigestOf :
      WId → DId → String → Nat →
      List (ChainedAuditArchiveSealAndAuditorQuorum.AuditArchiveSealEntry SId DId) →
      List (ChainedAuditArchiveSealAndAuditorQuorum.IndependentAuditorAttestation AttId AudId DId) →
      DId)
    (basePacket : ConsumerLocalImportedAttestationAndTurnPacket.TwoZoneTurnPacket)
    (renderZone2 :
      List (TwoZoneHypothesisTurnPacketAndL3Escalation.Zone2HypothesisCard HId EId QId) →
      List (JournalProjectedHypothesisClosureAndDiscriminator.ReadDiscriminatorCandidate BId) →
      String)
    (baseWalSnapshot : TransitiveBitemporalCascadeAndCounterfactualFork.WorkspaceTemporalSnapshot)
    (forkName : String)
    (envelopeDigest : DId)
    (verdictStatus : ConvergedHandoverEnvelopeAndApprovalBoundary.ExternalHandoffStatus)
    (ticketDigest : Option DId)
    (approvalTime expiresAt auditTime : Nat)
    (revocations :
      List (TicketRevocationExpiryAndAuditArchiveClosure.TicketRevocationLedgerEntry RevId DId))
    (redemptions :
      List (HandoffTicketRedemptionAndPostExecutionVerification.RedemptionLedgerEntry RId AId HId BId DId))
    (sealOf : EId → JournalProjectedHypothesisClosureAndDiscriminator.EvidenceSeal EId SId0)
    (queryVerify : JournalProjectedHypothesisClosureAndDiscriminator.BitemporalCoord)
    (mutsVerify :
      List (JournalProjectedHypothesisClosureAndDiscriminator.JournalMutation SId0 MId))
    (nodes : List (CompetingHypothesesBranchMatrixAndLineage.EvidenceNode EId))
    (fuel : Nat)
    (claimsExhaustive : Bool)
    (costOf pairCountOf : BId → Nat)
    (drillDownIdsVerify : List HId)
    (branches : List (CompetingHypothesesBranchMatrixAndLineage.BoundedBranchProposal BId HId EId Obs))
    (hypotheses : List (CompetingHypothesesBranchMatrixAndLineage.CompetingHypothesis HId EId QId))
    (redemption :
      HandoffTicketRedemptionAndPostExecutionVerification.TicketRedemptionResult RId AId HId BId DId)
    (verificationTime : Nat)
    (hasUnresolvedPostConflict : Bool)
    (sealId : SId)
    (sealedAt : Nat)
    (targetClockDomain : String)
    (attId1 attId2 : AttId)
    (aud1 aud2 : AudId)
    (signedAt1 signedAt2 : Nat)
    (certId1 certId2 : CId)
    (ws1 ws2 : WId)
    (exportedAt : Nat)
    (forgedDigest : DId)
    (hDistinctAud : aud1 ≠ aud2)
    (hDistinctWs : ws1 ≠ ws2)
    (hForgedNe :
      let archive := TicketRevocationExpiryAndAuditArchiveClosure.buildInvestigationAuditArchiveBundle
        basePacket renderZone2 baseWalSnapshot forkName envelopeDigest verdictStatus ticketDigest
        approvalTime expiresAt auditTime revocations redemptions sealOf queryVerify mutsVerify
        nodes fuel claimsExhaustive costOf pairCountOf drillDownIdsVerify branches hypotheses
        redemption verificationTime hasUnresolvedPostConflict
      let surface := AuditArchiveOfflineVerificationAndCustodyDiff.projectArchiveToClaimedSurface
        digestOf archive
      let entry : ChainedAuditArchiveSealAndAuditorQuorum.AuditArchiveSealEntry SId DId :=
        { sealId := sealId
          seqIndex := 0
          prevSealDigest := none
          sealDigest := sealDigestOf none surface
          surface := surface
          custodyTransition := none
          sealedAt := sealedAt
          authority := CompetingHypothesesBranchMatrixAndLineage.zeroAuthorityReceipt }
      let a1 : ChainedAuditArchiveSealAndAuditorQuorum.IndependentAuditorAttestation AttId AudId DId :=
        { attestationId := attId1
          auditorId := aud1
          auditorRole := .signedAttestation
          verifiedSealDigest := entry.sealDigest
          verifiedArchiveDigest := surface.claimedArchiveDigest
          verifiedEnvelopeDigest := surface.envelopeDigest
          clockDomain := targetClockDomain
          signedAt := signedAt1 }
      let a2 : ChainedAuditArchiveSealAndAuditorQuorum.IndependentAuditorAttestation AttId AudId DId :=
        { attestationId := attId2
          auditorId := aud2
          auditorRole := .signedAttestation
          verifiedSealDigest := entry.sealDigest
          verifiedArchiveDigest := surface.claimedArchiveDigest
          verifiedEnvelopeDigest := surface.envelopeDigest
          clockDomain := targetClockDomain
          signedAt := signedAt2 }
      forgedDigest ≠
        certDigestOf ws1 entry.sealDigest targetClockDomain 2 [entry] [a1, a2]) :
    let archive := TicketRevocationExpiryAndAuditArchiveClosure.buildInvestigationAuditArchiveBundle
      basePacket renderZone2 baseWalSnapshot forkName envelopeDigest verdictStatus ticketDigest
      approvalTime expiresAt auditTime revocations redemptions sealOf queryVerify mutsVerify
      nodes fuel claimsExhaustive costOf pairCountOf drillDownIdsVerify branches hypotheses
      redemption verificationTime hasUnresolvedPostConflict
    let surface := AuditArchiveOfflineVerificationAndCustodyDiff.projectArchiveToClaimedSurface
      digestOf archive
    let entry : ChainedAuditArchiveSealAndAuditorQuorum.AuditArchiveSealEntry SId DId :=
      { sealId := sealId
        seqIndex := 0
        prevSealDigest := none
        sealDigest := sealDigestOf none surface
        surface := surface
        custodyTransition := none
        sealedAt := sealedAt
        authority := CompetingHypothesesBranchMatrixAndLineage.zeroAuthorityReceipt }
    let a1 : ChainedAuditArchiveSealAndAuditorQuorum.IndependentAuditorAttestation AttId AudId DId :=
      { attestationId := attId1
        auditorId := aud1
        auditorRole := .signedAttestation
        verifiedSealDigest := entry.sealDigest
        verifiedArchiveDigest := surface.claimedArchiveDigest
        verifiedEnvelopeDigest := surface.envelopeDigest
        clockDomain := targetClockDomain
        signedAt := signedAt1 }
    let a2 : ChainedAuditArchiveSealAndAuditorQuorum.IndependentAuditorAttestation AttId AudId DId :=
      { attestationId := attId2
        auditorId := aud2
        auditorRole := .signedAttestation
        verifiedSealDigest := entry.sealDigest
        verifiedArchiveDigest := surface.claimedArchiveDigest
        verifiedEnvelopeDigest := surface.envelopeDigest
        clockDomain := targetClockDomain
        signedAt := signedAt2 }
    let cert1 :=
      PortableAuditQuorumCertificateAndFederatedVerification.exportAuditQuorumCertificate
        sealDigestOf certDigestOf certId1 ws1 entry.sealDigest targetClockDomain 2
        [entry] [a1, a2] exportedAt
    let cert2 :=
      PortableAuditQuorumCertificateAndFederatedVerification.exportAuditQuorumCertificate
        sealDigestOf certDigestOf certId2 ws2 entry.sealDigest targetClockDomain 2
        [entry] [a1, a2] exportedAt
    let rep1 :=
      PortableAuditQuorumCertificateAndFederatedVerification.verifyAuditQuorumCertificateOffline
        sealDigestOf certDigestOf cert1
    let forgedCert := { cert1 with claimedCertificateDigest := forgedDigest }
    let forgedRep :=
      PortableAuditQuorumCertificateAndFederatedVerification.verifyAuditQuorumCertificateOffline
        sealDigestOf certDigestOf forgedCert
    let portOk :=
      PortableAuditQuorumCertificateAndFederatedVerification.evaluateFederatedAuditPortfolio
        sealDigestOf certDigestOf targetClockDomain [cert1, cert2]
    let portBad :=
      PortableAuditQuorumCertificateAndFederatedVerification.evaluateFederatedAuditPortfolio
        sealDigestOf certDigestOf targetClockDomain [forgedCert, cert2]
    rep1.status = .certificateValid ∧
    rep1.violations = [] ∧
    rep1.recomputedChainValid = true ∧
    rep1.recomputedQuorumStatus = .quorumReached ∧
    forgedRep.status = .certificateInvalid ∧
    PortableAuditQuorumCertificateAndFederatedVerification.AuditCertificateViolationReason.certificateDigestMismatch ∈ forgedRep.violations ∧
    portOk.status = .allCertificatesVerified ∧
    portOk.verifiedCertificateCount = 2 ∧
    portOk.failedCertificateCount = 0 ∧
    portBad.status = .portfolioRejected ∧
    PortableAuditQuorumCertificateAndFederatedVerification.FederatedPortfolioViolation.certificateVerificationFailed ∈ portBad.violations ∧
    CompetingHypothesesBranchMatrixAndLineage.NonAuthoritative rep1.authority ∧
    rep1.actionAuthorized = false ∧
    rep1.followUpAutoAuthorized = false ∧
    rep1.retroactiveHypothesisAuthenticated = false ∧
    rep1.runtimeExecuted = false ∧
    rep1.walMutated = false ∧
    CompetingHypothesesBranchMatrixAndLineage.NonAuthoritative portOk.authority ∧
    portOk.actionAuthorized = false ∧
    portOk.followUpAutoAuthorized = false ∧
    portOk.retroactiveHypothesisAuthenticated = false ∧
    portOk.runtimeExecuted = false ∧
    portOk.walMutated = false ∧
    (ContextGovernanceBoundary.GovernanceExecutionAuthority → False) := by
  intro archive surface entry a1 a2 cert1 cert2 rep1 forgedCert forgedRep portOk portBad
  rcases PortableAuditQuorumCertificateAndFederatedVerification.portable_audit_quorum_certificate_and_federated_verification_soundness
      digestOf sealDigestOf certDigestOf basePacket renderZone2 baseWalSnapshot forkName
      envelopeDigest verdictStatus ticketDigest approvalTime expiresAt auditTime revocations
      redemptions sealOf queryVerify mutsVerify nodes fuel claimsExhaustive costOf pairCountOf
      drillDownIdsVerify branches hypotheses redemption verificationTime
      hasUnresolvedPostConflict sealId sealedAt targetClockDomain attId1 attId2 aud1 aud2
      signedAt1 signedAt2 certId1 certId2 ws1 ws2 exportedAt forgedDigest
      hDistinctAud hDistinctWs hForgedNe with
    ⟨hRSt, hRV, hRC, hRQ, hFSt, hFV, hPSt, hPV, hPF, hPBSt, hPBV,
     hRNA, hRAct, hRFol, hRRet, hREx, hRWal,
     hPNA, hPAct, hPFol, hPRet, hPEx, hPWal⟩
  exact ⟨hRSt, hRV, hRC, hRQ, hFSt, hFV, hPSt, hPV, hPF, hPBSt, hPBV,
         hRNA, hRAct, hRFol, hRRet, hREx, hRWal,
         hPNA, hPAct, hPFol, hPRet, hPEx, hPWal,
         assurance_carries_zero_authority⟩

/-- Capstone Slice 90 closure: cross-workspace audit certificate revocation
    list (CRL), auditor key-rotation epoch fence, and zero-WAL offline
    revocation-aware certificate & federated portfolio verification composed
    with unconditional zero execution authority. -/
theorem slice90_audit_certificate_crl_key_epoch_and_offline_revocation_closure
    {HId EId QId BId Obs SId0 MId RId AId RevId0 SId AttId AudId CId WId RevId DId : Type}
    [DecidableEq HId] [DecidableEq EId] [DecidableEq BId] [DecidableEq Obs]
    [DecidableEq SId0] [DecidableEq AudId] [DecidableEq CId] [DecidableEq WId] [DecidableEq DId]
    (digestOf :
      TicketRevocationExpiryAndAuditArchiveClosure.InvestigationAuditArchiveBundle HId EId QId BId DId → DId)
    (sealDigestOf :
      Option DId → AuditArchiveOfflineVerificationAndCustodyDiff.ClaimedAuditArchiveSurface DId → DId)
    (certDigestOf :
      WId → DId → String → Nat →
      List (ChainedAuditArchiveSealAndAuditorQuorum.AuditArchiveSealEntry SId DId) →
      List (ChainedAuditArchiveSealAndAuditorQuorum.IndependentAuditorAttestation AttId AudId DId) → DId)
    (basePacket : ConsumerLocalImportedAttestationAndTurnPacket.TwoZoneTurnPacket)
    (renderZone2 :
      List (TwoZoneHypothesisTurnPacketAndL3Escalation.Zone2HypothesisCard HId EId QId) →
      List (JournalProjectedHypothesisClosureAndDiscriminator.ReadDiscriminatorCandidate BId) → String)
    (baseWalSnapshot : TransitiveBitemporalCascadeAndCounterfactualFork.WorkspaceTemporalSnapshot)
    (forkName : String)
    (envelopeDigest : DId)
    (verdictStatus : ConvergedHandoverEnvelopeAndApprovalBoundary.ExternalHandoffStatus)
    (ticketDigest : Option DId)
    (approvalTime expiresAt auditTime : Nat)
    (revocations0 : List (TicketRevocationExpiryAndAuditArchiveClosure.TicketRevocationLedgerEntry RevId0 DId))
    (redemptions : List (HandoffTicketRedemptionAndPostExecutionVerification.RedemptionLedgerEntry RId AId HId BId DId))
    (sealOf : EId → JournalProjectedHypothesisClosureAndDiscriminator.EvidenceSeal EId SId0)
    (queryVerify : JournalProjectedHypothesisClosureAndDiscriminator.BitemporalCoord)
    (mutsVerify : List (JournalProjectedHypothesisClosureAndDiscriminator.JournalMutation SId0 MId))
    (nodes : List (CompetingHypothesesBranchMatrixAndLineage.EvidenceNode EId))
    (fuel : Nat)
    (claimsExhaustive : Bool)
    (costOf pairCountOf : BId → Nat)
    (drillDownIdsVerify : List HId)
    (branches : List (CompetingHypothesesBranchMatrixAndLineage.BoundedBranchProposal BId HId EId Obs))
    (hypotheses : List (CompetingHypothesesBranchMatrixAndLineage.CompetingHypothesis HId EId QId))
    (redemption : HandoffTicketRedemptionAndPostExecutionVerification.TicketRedemptionResult RId AId HId BId DId)
    (verificationTime : Nat)
    (hasUnresolvedPostConflict : Bool)
    (sealId : SId)
    (sealedAt : Nat)
    (targetClockDomain : String)
    (attId1 attId2 : AttId)
    (aud1 aud2 : AudId)
    (signedAt1 signedAt2 : Nat)
    (certId1 certId2 : CId)
    (ws1 ws2 : WId)
    (exportedAt : Nat)
    (forgedDigest : DId)
    (policyId : String)
    (evaluationTime validFrom1 validUntil1 validFrom2 validUntil2 : Nat)
    (spoofRevId signedRevId : RevId)
    (revokedAt : Nat)
    (hDistinctAud : aud1 ≠ aud2)
    (hDistinctWs : ws1 ≠ ws2)
    (hForgedNe :
      let archive := TicketRevocationExpiryAndAuditArchiveClosure.buildInvestigationAuditArchiveBundle
        basePacket renderZone2 baseWalSnapshot forkName envelopeDigest verdictStatus ticketDigest
        approvalTime expiresAt auditTime revocations0 redemptions sealOf queryVerify mutsVerify
        nodes fuel claimsExhaustive costOf pairCountOf drillDownIdsVerify branches hypotheses
        redemption verificationTime hasUnresolvedPostConflict
      let surface := AuditArchiveOfflineVerificationAndCustodyDiff.projectArchiveToClaimedSurface digestOf archive
      let entry : ChainedAuditArchiveSealAndAuditorQuorum.AuditArchiveSealEntry SId DId :=
        { sealId := sealId
          seqIndex := 0
          prevSealDigest := none
          sealDigest := sealDigestOf none surface
          surface := surface
          custodyTransition := none
          sealedAt := sealedAt
          authority := CompetingHypothesesBranchMatrixAndLineage.zeroAuthorityReceipt }
      let a1 : ChainedAuditArchiveSealAndAuditorQuorum.IndependentAuditorAttestation AttId AudId DId :=
        { attestationId := attId1
          auditorId := aud1
          auditorRole := .signedAttestation
          verifiedSealDigest := entry.sealDigest
          verifiedArchiveDigest := surface.claimedArchiveDigest
          verifiedEnvelopeDigest := surface.envelopeDigest
          clockDomain := targetClockDomain
          signedAt := signedAt1 }
      let a2 : ChainedAuditArchiveSealAndAuditorQuorum.IndependentAuditorAttestation AttId AudId DId :=
        { attestationId := attId2
          auditorId := aud2
          auditorRole := .signedAttestation
          verifiedSealDigest := entry.sealDigest
          verifiedArchiveDigest := surface.claimedArchiveDigest
          verifiedEnvelopeDigest := surface.envelopeDigest
          clockDomain := targetClockDomain
          signedAt := signedAt2 }
      forgedDigest ≠
        certDigestOf ws1 entry.sealDigest targetClockDomain 2 [entry] [a1, a2])
    (hWin1 : validFrom1 ≤ signedAt1 ∧ signedAt1 ≤ validUntil1)
    (hWin2 : validFrom2 ≤ signedAt2 ∧ signedAt2 ≤ validUntil2) :
    let archive := TicketRevocationExpiryAndAuditArchiveClosure.buildInvestigationAuditArchiveBundle
      basePacket renderZone2 baseWalSnapshot forkName envelopeDigest verdictStatus ticketDigest
      approvalTime expiresAt auditTime revocations0 redemptions sealOf queryVerify mutsVerify
      nodes fuel claimsExhaustive costOf pairCountOf drillDownIdsVerify branches hypotheses
      redemption verificationTime hasUnresolvedPostConflict
    let surface := AuditArchiveOfflineVerificationAndCustodyDiff.projectArchiveToClaimedSurface digestOf archive
    let entry : ChainedAuditArchiveSealAndAuditorQuorum.AuditArchiveSealEntry SId DId :=
      { sealId := sealId
        seqIndex := 0
        prevSealDigest := none
        sealDigest := sealDigestOf none surface
        surface := surface
        custodyTransition := none
        sealedAt := sealedAt
        authority := CompetingHypothesesBranchMatrixAndLineage.zeroAuthorityReceipt }
    let a1 : ChainedAuditArchiveSealAndAuditorQuorum.IndependentAuditorAttestation AttId AudId DId :=
      { attestationId := attId1
        auditorId := aud1
        auditorRole := .signedAttestation
        verifiedSealDigest := entry.sealDigest
        verifiedArchiveDigest := surface.claimedArchiveDigest
        verifiedEnvelopeDigest := surface.envelopeDigest
        clockDomain := targetClockDomain
        signedAt := signedAt1 }
    let a2 : ChainedAuditArchiveSealAndAuditorQuorum.IndependentAuditorAttestation AttId AudId DId :=
      { attestationId := attId2
        auditorId := aud2
        auditorRole := .signedAttestation
        verifiedSealDigest := entry.sealDigest
        verifiedArchiveDigest := surface.claimedArchiveDigest
        verifiedEnvelopeDigest := surface.envelopeDigest
        clockDomain := targetClockDomain
        signedAt := signedAt2 }
    let cert1 := PortableAuditQuorumCertificateAndFederatedVerification.exportAuditQuorumCertificate
      sealDigestOf certDigestOf certId1 ws1 entry.sealDigest targetClockDomain 2
      [entry] [a1, a2] exportedAt
    let cert2 := PortableAuditQuorumCertificateAndFederatedVerification.exportAuditQuorumCertificate
      sealDigestOf certDigestOf certId2 ws2 entry.sealDigest targetClockDomain 2
      [entry] [a1, a2] exportedAt
    let k1 : AuditCertificateCrlKeyEpochAndOfflineRevocation.AuditorKeyEpochEntry AudId :=
      { auditorId := aud1, keyEpoch := 1, status := .active
        validFrom := validFrom1, validUntil := validUntil1 }
    let k2 : AuditCertificateCrlKeyEpochAndOfflineRevocation.AuditorKeyEpochEntry AudId :=
      { auditorId := aud2, keyEpoch := 1, status := .rotatedOut
        validFrom := validFrom2, validUntil := validUntil2 }
    let spoofRev : AuditCertificateCrlKeyEpochAndOfflineRevocation.CertificateRevocationEntry RevId CId DId :=
      { revocationId := spoofRevId
        revokerRole := .modelProposal
        targetCertificateId := certId1
        targetCertificateDigest := cert1.claimedCertificateDigest
        revokedAt := revokedAt }
    let signedRev : AuditCertificateCrlKeyEpochAndOfflineRevocation.CertificateRevocationEntry RevId CId DId :=
      { revocationId := signedRevId
        revokerRole := .signedAttestation
        targetCertificateId := certId1
        targetCertificateDigest := cert1.claimedCertificateDigest
        revokedAt := revokedAt }
    let cleanPolicy : AuditCertificateCrlKeyEpochAndOfflineRevocation.AuditRevocationPolicyBundle RevId CId AudId DId :=
      { policyId := policyId
        policyClockDomain := targetClockDomain
        evaluationTime := evaluationTime
        keyEpochs := [k1, k2]
        revocations := [spoofRev] }
    let revokedPolicy : AuditCertificateCrlKeyEpochAndOfflineRevocation.AuditRevocationPolicyBundle RevId CId AudId DId :=
      { cleanPolicy with revocations := [signedRev] }
    let compPolicy : AuditCertificateCrlKeyEpochAndOfflineRevocation.AuditRevocationPolicyBundle RevId CId AudId DId :=
      { cleanPolicy with keyEpochs := [{ k1 with status := .compromisedRevoked }, k2] }
    let repClean := AuditCertificateCrlKeyEpochAndOfflineRevocation.verifyAuditCertificateAgainstCrl
      sealDigestOf certDigestOf cleanPolicy cert1
    let repRevoked := AuditCertificateCrlKeyEpochAndOfflineRevocation.verifyAuditCertificateAgainstCrl
      sealDigestOf certDigestOf revokedPolicy cert1
    let repComp := AuditCertificateCrlKeyEpochAndOfflineRevocation.verifyAuditCertificateAgainstCrl
      sealDigestOf certDigestOf compPolicy cert1
    let portClean := AuditCertificateCrlKeyEpochAndOfflineRevocation.evaluateFederatedPortfolioAgainstCrl
      sealDigestOf certDigestOf targetClockDomain cleanPolicy [cert1, cert2]
    let portRevoked := AuditCertificateCrlKeyEpochAndOfflineRevocation.evaluateFederatedPortfolioAgainstCrl
      sealDigestOf certDigestOf targetClockDomain revokedPolicy [cert1, cert2]
    repClean.status = .validUnrevoked ∧
    repClean.violations = [] ∧
    repClean.postCrlQuorumStatus = .quorumReached ∧
    repRevoked.status = .revokedOrInvalid ∧
    AuditCertificateCrlKeyEpochAndOfflineRevocation.RevocationAwareCertificateViolation.certificateExplicitlyRevoked ∈ repRevoked.violations ∧
    repComp.status = .revokedOrInvalid ∧
    AuditCertificateCrlKeyEpochAndOfflineRevocation.RevocationAwareCertificateViolation.effectiveQuorumBelowThresholdAfterCrl ∈ repComp.violations ∧
    portClean.status = .allCertificatesValidUnrevoked ∧
    portClean.verifiedUnrevokedCount = 2 ∧
    portClean.revokedOrInvalidCount = 0 ∧
    portRevoked.status = .portfolioRejectedByCrl ∧
    AuditCertificateCrlKeyEpochAndOfflineRevocation.RevocationAwarePortfolioViolation.certificateRevokedOrCrlInvalid ∈ portRevoked.violations ∧
    CompetingHypothesesBranchMatrixAndLineage.NonAuthoritative repClean.authority ∧
    repClean.actionAuthorized = false ∧
    repClean.followUpAutoAuthorized = false ∧
    repClean.retroactiveHypothesisAuthenticated = false ∧
    repClean.runtimeExecuted = false ∧
    repClean.walMutated = false ∧
    CompetingHypothesesBranchMatrixAndLineage.NonAuthoritative portClean.authority ∧
    portClean.actionAuthorized = false ∧
    portClean.followUpAutoAuthorized = false ∧
    portClean.retroactiveHypothesisAuthenticated = false ∧
    portClean.runtimeExecuted = false ∧
    portClean.walMutated = false ∧
    (ContextGovernanceBoundary.GovernanceExecutionAuthority → False) := by
  intro archive surface entry a1 a2 cert1 cert2 k1 k2 spoofRev signedRev
    cleanPolicy revokedPolicy compPolicy repClean repRevoked repComp portClean portRevoked
  rcases AuditCertificateCrlKeyEpochAndOfflineRevocation.audit_certificate_crl_key_epoch_and_offline_revocation_soundness
      digestOf sealDigestOf certDigestOf basePacket renderZone2 baseWalSnapshot forkName
      envelopeDigest verdictStatus ticketDigest approvalTime expiresAt auditTime revocations0
      redemptions sealOf queryVerify mutsVerify nodes fuel claimsExhaustive costOf pairCountOf
      drillDownIdsVerify branches hypotheses redemption verificationTime
      hasUnresolvedPostConflict sealId sealedAt targetClockDomain attId1 attId2 aud1 aud2
      signedAt1 signedAt2 certId1 certId2 ws1 ws2 exportedAt forgedDigest policyId
      evaluationTime validFrom1 validUntil1 validFrom2 validUntil2 spoofRevId signedRevId
      revokedAt hDistinctAud hDistinctWs hForgedNe hWin1 hWin2 with
    ⟨hCSt, hCV, hCQ, hRSt, hRV, hKSt, hKV, hPSt, hPV, hPF, hPBSt, hPBV,
     hCNA, hCAct, hCFol, hCRet, hCEx, hCWal,
     hPNA, hPAct, hPFol, hPRet, hPEx, hPWal⟩
  exact ⟨hCSt, hCV, hCQ, hRSt, hRV, hKSt, hKV, hPSt, hPV, hPF, hPBSt, hPBV,
         hCNA, hCAct, hCFol, hCRet, hCEx, hCWal,
         hPNA, hPAct, hPFol, hPRet, hPEx, hPWal,
         assurance_carries_zero_authority⟩

/-- Capstone Slice 91 closure: hash-chained monotonic CRL snapshots, signed CRL
    issuer quorum, anti-rollback sequence floor & freshness window fence for
    zero-WAL offline verification composed with unconditional zero execution
    authority. -/
theorem slice91_signed_crl_snapshot_chain_and_freshness_monotonicity_closure
    {HId EId QId BId Obs SId0 MId RId AId RevId0 SId AttId AudId CId WId RevId
      SnapId IssAttId IssId DId : Type}
    [DecidableEq HId] [DecidableEq EId] [DecidableEq BId] [DecidableEq Obs]
    [DecidableEq SId0] [DecidableEq AudId] [DecidableEq CId] [DecidableEq WId]
    [DecidableEq RevId] [DecidableEq IssId] [DecidableEq DId]
    (digestOf :
      TicketRevocationExpiryAndAuditArchiveClosure.InvestigationAuditArchiveBundle HId EId QId BId DId → DId)
    (sealDigestOf :
      Option DId → AuditArchiveOfflineVerificationAndCustodyDiff.ClaimedAuditArchiveSurface DId → DId)
    (certDigestOf :
      WId → DId → String → Nat →
      List (ChainedAuditArchiveSealAndAuditorQuorum.AuditArchiveSealEntry SId DId) →
      List (ChainedAuditArchiveSealAndAuditorQuorum.IndependentAuditorAttestation AttId AudId DId) → DId)
    (crlDigestOf :
      Option DId → Nat → Nat →
      AuditCertificateCrlKeyEpochAndOfflineRevocation.AuditRevocationPolicyBundle RevId CId AudId DId → DId)
    (basePacket : ConsumerLocalImportedAttestationAndTurnPacket.TwoZoneTurnPacket)
    (renderZone2 :
      List (TwoZoneHypothesisTurnPacketAndL3Escalation.Zone2HypothesisCard HId EId QId) →
      List (JournalProjectedHypothesisClosureAndDiscriminator.ReadDiscriminatorCandidate BId) → String)
    (baseWalSnapshot : TransitiveBitemporalCascadeAndCounterfactualFork.WorkspaceTemporalSnapshot)
    (forkName : String)
    (envelopeDigest : DId)
    (verdictStatus : ConvergedHandoverEnvelopeAndApprovalBoundary.ExternalHandoffStatus)
    (ticketDigest : Option DId)
    (approvalTime expiresAt auditTime : Nat)
    (revocations0 : List (TicketRevocationExpiryAndAuditArchiveClosure.TicketRevocationLedgerEntry RevId0 DId))
    (redemptions : List (HandoffTicketRedemptionAndPostExecutionVerification.RedemptionLedgerEntry RId AId HId BId DId))
    (sealOf : EId → JournalProjectedHypothesisClosureAndDiscriminator.EvidenceSeal EId SId0)
    (queryVerify : JournalProjectedHypothesisClosureAndDiscriminator.BitemporalCoord)
    (mutsVerify : List (JournalProjectedHypothesisClosureAndDiscriminator.JournalMutation SId0 MId))
    (nodes : List (CompetingHypothesesBranchMatrixAndLineage.EvidenceNode EId))
    (fuel : Nat)
    (claimsExhaustive : Bool)
    (costOf pairCountOf : BId → Nat)
    (drillDownIdsVerify : List HId)
    (branches : List (CompetingHypothesesBranchMatrixAndLineage.BoundedBranchProposal BId HId EId Obs))
    (hypotheses : List (CompetingHypothesesBranchMatrixAndLineage.CompetingHypothesis HId EId QId))
    (redemption : HandoffTicketRedemptionAndPostExecutionVerification.TicketRedemptionResult RId AId HId BId DId)
    (verificationTime : Nat)
    (hasUnresolvedPostConflict : Bool)
    (sealId : SId)
    (sealedAt : Nat)
    (targetClockDomain : String)
    (attId1 attId2 : AttId)
    (aud1 aud2 : AudId)
    (signedAt1 signedAt2 : Nat)
    (certId1 certId2 : CId)
    (ws1 ws2 : WId)
    (exportedAt : Nat)
    (forgedDigest : DId)
    (policyId : String)
    (evaluationTime validFrom1 validUntil1 validFrom2 validUntil2 : Nat)
    (spoofRevId signedRevId : RevId)
    (revokedAt : Nat)
    (snapId0 snapId1 : SnapId)
    (pub0 pub1 verifierNow maxCrlAge : Nat)
    (issAttId1 issAttId2 : IssAttId)
    (iss1 iss2 : IssId)
    (issSignedAt1 issSignedAt2 : Nat)
    (hDistinctAud : aud1 ≠ aud2)
    (hDistinctWs : ws1 ≠ ws2)
    (hDistinctIss : iss1 ≠ iss2)
    (hForgedNe :
      let archive := TicketRevocationExpiryAndAuditArchiveClosure.buildInvestigationAuditArchiveBundle
        basePacket renderZone2 baseWalSnapshot forkName envelopeDigest verdictStatus ticketDigest
        approvalTime expiresAt auditTime revocations0 redemptions sealOf queryVerify mutsVerify
        nodes fuel claimsExhaustive costOf pairCountOf drillDownIdsVerify branches hypotheses
        redemption verificationTime hasUnresolvedPostConflict
      let surface := AuditArchiveOfflineVerificationAndCustodyDiff.projectArchiveToClaimedSurface digestOf archive
      let entry : ChainedAuditArchiveSealAndAuditorQuorum.AuditArchiveSealEntry SId DId :=
        { sealId := sealId, seqIndex := 0, prevSealDigest := none
          sealDigest := sealDigestOf none surface, surface := surface
          custodyTransition := none, sealedAt := sealedAt
          authority := CompetingHypothesesBranchMatrixAndLineage.zeroAuthorityReceipt }
      let a1 : ChainedAuditArchiveSealAndAuditorQuorum.IndependentAuditorAttestation AttId AudId DId :=
        { attestationId := attId1, auditorId := aud1, auditorRole := .signedAttestation
          verifiedSealDigest := entry.sealDigest
          verifiedArchiveDigest := surface.claimedArchiveDigest
          verifiedEnvelopeDigest := surface.envelopeDigest
          clockDomain := targetClockDomain, signedAt := signedAt1 }
      let a2 : ChainedAuditArchiveSealAndAuditorQuorum.IndependentAuditorAttestation AttId AudId DId :=
        { attestationId := attId2, auditorId := aud2, auditorRole := .signedAttestation
          verifiedSealDigest := entry.sealDigest
          verifiedArchiveDigest := surface.claimedArchiveDigest
          verifiedEnvelopeDigest := surface.envelopeDigest
          clockDomain := targetClockDomain, signedAt := signedAt2 }
      forgedDigest ≠
        certDigestOf ws1 entry.sealDigest targetClockDomain 2 [entry] [a1, a2])
    (hWin1 : validFrom1 ≤ signedAt1 ∧ signedAt1 ≤ validUntil1)
    (hWin2 : validFrom2 ≤ signedAt2 ∧ signedAt2 ≤ validUntil2)
    (hPubOrder : pub0 ≤ pub1)
    (hPubEval : pub1 ≤ evaluationTime)
    (hNotFuture : pub1 ≤ verifierNow)
    (hFresh : verifierNow - pub1 ≤ maxCrlAge)
    (hIssTime1 : pub1 ≤ issSignedAt1)
    (hIssTime2 : pub1 ≤ issSignedAt2) :
    let archive := TicketRevocationExpiryAndAuditArchiveClosure.buildInvestigationAuditArchiveBundle
      basePacket renderZone2 baseWalSnapshot forkName envelopeDigest verdictStatus ticketDigest
      approvalTime expiresAt auditTime revocations0 redemptions sealOf queryVerify mutsVerify
      nodes fuel claimsExhaustive costOf pairCountOf drillDownIdsVerify branches hypotheses
      redemption verificationTime hasUnresolvedPostConflict
    let surface := AuditArchiveOfflineVerificationAndCustodyDiff.projectArchiveToClaimedSurface digestOf archive
    let entry : ChainedAuditArchiveSealAndAuditorQuorum.AuditArchiveSealEntry SId DId :=
      { sealId := sealId, seqIndex := 0, prevSealDigest := none
        sealDigest := sealDigestOf none surface, surface := surface
        custodyTransition := none, sealedAt := sealedAt
        authority := CompetingHypothesesBranchMatrixAndLineage.zeroAuthorityReceipt }
    let a1 : ChainedAuditArchiveSealAndAuditorQuorum.IndependentAuditorAttestation AttId AudId DId :=
      { attestationId := attId1, auditorId := aud1, auditorRole := .signedAttestation
        verifiedSealDigest := entry.sealDigest
        verifiedArchiveDigest := surface.claimedArchiveDigest
        verifiedEnvelopeDigest := surface.envelopeDigest
        clockDomain := targetClockDomain, signedAt := signedAt1 }
    let a2 : ChainedAuditArchiveSealAndAuditorQuorum.IndependentAuditorAttestation AttId AudId DId :=
      { attestationId := attId2, auditorId := aud2, auditorRole := .signedAttestation
        verifiedSealDigest := entry.sealDigest
        verifiedArchiveDigest := surface.claimedArchiveDigest
        verifiedEnvelopeDigest := surface.envelopeDigest
        clockDomain := targetClockDomain, signedAt := signedAt2 }
    let cert1 := PortableAuditQuorumCertificateAndFederatedVerification.exportAuditQuorumCertificate
      sealDigestOf certDigestOf certId1 ws1 entry.sealDigest targetClockDomain 2
      [entry] [a1, a2] exportedAt
    let cert2 := PortableAuditQuorumCertificateAndFederatedVerification.exportAuditQuorumCertificate
      sealDigestOf certDigestOf certId2 ws2 entry.sealDigest targetClockDomain 2
      [entry] [a1, a2] exportedAt
    let k1 : AuditCertificateCrlKeyEpochAndOfflineRevocation.AuditorKeyEpochEntry AudId :=
      { auditorId := aud1, keyEpoch := 1, status := .active
        validFrom := validFrom1, validUntil := validUntil1 }
    let k2 : AuditCertificateCrlKeyEpochAndOfflineRevocation.AuditorKeyEpochEntry AudId :=
      { auditorId := aud2, keyEpoch := 1, status := .rotatedOut
        validFrom := validFrom2, validUntil := validUntil2 }
    let spoofRev : AuditCertificateCrlKeyEpochAndOfflineRevocation.CertificateRevocationEntry RevId CId DId :=
      { revocationId := spoofRevId, revokerRole := .modelProposal
        targetCertificateId := certId1
        targetCertificateDigest := cert1.claimedCertificateDigest
        revokedAt := revokedAt }
    let signedRev : AuditCertificateCrlKeyEpochAndOfflineRevocation.CertificateRevocationEntry RevId CId DId :=
      { revocationId := signedRevId, revokerRole := .signedAttestation
        targetCertificateId := certId1
        targetCertificateDigest := cert1.claimedCertificateDigest
        revokedAt := revokedAt }
    let cleanPolicy : AuditCertificateCrlKeyEpochAndOfflineRevocation.AuditRevocationPolicyBundle RevId CId AudId DId :=
      { policyId := policyId, policyClockDomain := targetClockDomain
        evaluationTime := evaluationTime, keyEpochs := [k1, k2], revocations := [spoofRev] }
    let revokedPolicy : AuditCertificateCrlKeyEpochAndOfflineRevocation.AuditRevocationPolicyBundle RevId CId AudId DId :=
      { cleanPolicy with revocations := [signedRev] }
    let s0 : SignedCrlSnapshotChainAndFreshnessMonotonicity.CrlSnapshotEntry SnapId RevId CId AudId DId :=
      { snapshotId := snapId0, crlSeqIndex := 0, prevSnapshotDigest := none
        snapshotDigest := crlDigestOf none 0 pub0 cleanPolicy
        publishedAt := pub0, policy := cleanPolicy }
    let s1 : SignedCrlSnapshotChainAndFreshnessMonotonicity.CrlSnapshotEntry SnapId RevId CId AudId DId :=
      { snapshotId := snapId1, crlSeqIndex := 1, prevSnapshotDigest := some s0.snapshotDigest
        snapshotDigest := crlDigestOf (some s0.snapshotDigest) 1 pub1 cleanPolicy
        publishedAt := pub1, policy := cleanPolicy }
    let sRev0 : SignedCrlSnapshotChainAndFreshnessMonotonicity.CrlSnapshotEntry SnapId RevId CId AudId DId :=
      { snapshotId := snapId0, crlSeqIndex := 0, prevSnapshotDigest := none
        snapshotDigest := crlDigestOf none 0 pub0 revokedPolicy
        publishedAt := pub0, policy := revokedPolicy }
    let sErased1 : SignedCrlSnapshotChainAndFreshnessMonotonicity.CrlSnapshotEntry SnapId RevId CId AudId DId :=
      { snapshotId := snapId1, crlSeqIndex := 1, prevSnapshotDigest := some sRev0.snapshotDigest
        snapshotDigest := crlDigestOf (some sRev0.snapshotDigest) 1 pub1 cleanPolicy
        publishedAt := pub1, policy := cleanPolicy }
    let ia1 : SignedCrlSnapshotChainAndFreshnessMonotonicity.CrlIssuerAttestation IssAttId IssId DId :=
      { attestationId := issAttId1, issuerId := iss1, issuerRole := .signedAttestation
        signedSnapshotDigest := s1.snapshotDigest, clockDomain := targetClockDomain
        signedAt := issSignedAt1 }
    let ia2 : SignedCrlSnapshotChainAndFreshnessMonotonicity.CrlIssuerAttestation IssAttId IssId DId :=
      { attestationId := issAttId2, issuerId := iss2, issuerRole := .signedAttestation
        signedSnapshotDigest := s1.snapshotDigest, clockDomain := targetClockDomain
        signedAt := issSignedAt2 }
    let fpFresh : SignedCrlSnapshotChainAndFreshnessMonotonicity.CrlFreshnessPolicy :=
      { targetClockDomain := targetClockDomain, verifierNow := verifierNow
        maxCrlAge := maxCrlAge, minCrlSeqIndex := 1, requiredIssuerQuorum := 2 }
    let fpStale : SignedCrlSnapshotChainAndFreshnessMonotonicity.CrlFreshnessPolicy :=
      { fpFresh with verifierNow := pub1 + maxCrlAge + 1 }
    let fpRollback : SignedCrlSnapshotChainAndFreshnessMonotonicity.CrlFreshnessPolicy :=
      { fpFresh with minCrlSeqIndex := 2 }
    let repOk := SignedCrlSnapshotChainAndFreshnessMonotonicity.verifyAuditCertificateWithCrlChain
      sealDigestOf certDigestOf crlDigestOf fpFresh [s0, s1] [ia1, ia2] cert1
    let repStale := SignedCrlSnapshotChainAndFreshnessMonotonicity.verifyAuditCertificateWithCrlChain
      sealDigestOf certDigestOf crlDigestOf fpStale [s0, s1] [ia1, ia2] cert1
    let repRollback := SignedCrlSnapshotChainAndFreshnessMonotonicity.verifyAuditCertificateWithCrlChain
      sealDigestOf certDigestOf crlDigestOf fpRollback [s0, s1] [ia1, ia2] cert1
    let repUnrev := SignedCrlSnapshotChainAndFreshnessMonotonicity.verifyAuditCertificateWithCrlChain
      sealDigestOf certDigestOf crlDigestOf fpFresh [sRev0, sErased1] [ia1, ia2] cert1
    let portOk := SignedCrlSnapshotChainAndFreshnessMonotonicity.evaluateFederatedPortfolioWithCrlChain
      sealDigestOf certDigestOf crlDigestOf fpFresh [s0, s1] [ia1, ia2] [cert1, cert2]
    repOk.status = .validFreshUnrevoked ∧
    repOk.violations = [] ∧
    repOk.crlChainValid = true ∧
    repOk.issuerQuorumReached = true ∧
    repStale.status = .rejectedByCrlChainOrFreshness ∧
    SignedCrlSnapshotChainAndFreshnessMonotonicity.CrlChainFreshnessViolation.crlSnapshotStale ∈ repStale.violations ∧
    repRollback.status = .rejectedByCrlChainOrFreshness ∧
    SignedCrlSnapshotChainAndFreshnessMonotonicity.CrlChainFreshnessViolation.crlSequenceRollbackDetected ∈ repRollback.violations ∧
    repUnrev.status = .rejectedByCrlChainOrFreshness ∧
    SignedCrlSnapshotChainAndFreshnessMonotonicity.CrlChainFreshnessViolation.invalidCrlSnapshotChain ∈ repUnrev.violations ∧
    portOk.status = .allCertificatesFreshValidUnrevoked ∧
    portOk.verifiedUnrevokedCount = 2 ∧
    portOk.revokedOrInvalidCount = 0 ∧
    CompetingHypothesesBranchMatrixAndLineage.NonAuthoritative repOk.authority ∧
    repOk.actionAuthorized = false ∧
    repOk.followUpAutoAuthorized = false ∧
    repOk.retroactiveHypothesisAuthenticated = false ∧
    repOk.runtimeExecuted = false ∧
    repOk.walMutated = false ∧
    CompetingHypothesesBranchMatrixAndLineage.NonAuthoritative portOk.authority ∧
    portOk.actionAuthorized = false ∧
    portOk.followUpAutoAuthorized = false ∧
    portOk.retroactiveHypothesisAuthenticated = false ∧
    portOk.runtimeExecuted = false ∧
    portOk.walMutated = false ∧
    (ContextGovernanceBoundary.GovernanceExecutionAuthority → False) := by
  intro archive surface entry a1 a2 cert1 cert2 k1 k2 spoofRev signedRev
    cleanPolicy revokedPolicy s0 s1 sRev0 sErased1 ia1 ia2
    fpFresh fpStale fpRollback repOk repStale repRollback repUnrev portOk
  rcases SignedCrlSnapshotChainAndFreshnessMonotonicity.signed_crl_snapshot_chain_and_freshness_monotonicity_soundness
      digestOf sealDigestOf certDigestOf crlDigestOf basePacket renderZone2 baseWalSnapshot forkName
      envelopeDigest verdictStatus ticketDigest approvalTime expiresAt auditTime revocations0
      redemptions sealOf queryVerify mutsVerify nodes fuel claimsExhaustive costOf pairCountOf
      drillDownIdsVerify branches hypotheses redemption verificationTime
      hasUnresolvedPostConflict sealId sealedAt targetClockDomain attId1 attId2 aud1 aud2
      signedAt1 signedAt2 certId1 certId2 ws1 ws2 exportedAt forgedDigest policyId
      evaluationTime validFrom1 validUntil1 validFrom2 validUntil2 spoofRevId signedRevId
      revokedAt snapId0 snapId1 pub0 pub1 verifierNow maxCrlAge issAttId1 issAttId2
      iss1 iss2 issSignedAt1 issSignedAt2
      hDistinctAud hDistinctWs hDistinctIss hForgedNe hWin1 hWin2
      hPubOrder hPubEval hNotFuture hFresh hIssTime1 hIssTime2 with
    ⟨hSt, hV, hCh, hQ, hSSt, hSV, hRSt, hRV, hUSt, hUV, hPSt, hPV, hPF,
     hRNA, hRAct, hRFol, hRRet, hREx, hRWal,
     hPNA, hPAct, hPFol, hPRet, hPEx, hPWal⟩
  exact ⟨hSt, hV, hCh, hQ, hSSt, hSV, hRSt, hRV, hUSt, hUV, hPSt, hPV, hPF,
         hRNA, hRAct, hRFol, hRRet, hREx, hRWal,
         hPNA, hPAct, hPFol, hPRet, hPEx, hPWal,
         assurance_carries_zero_authority⟩

/-- Capstone Slice 92 closure: CRL checkpoint anchoring & bounded-window
    snapshot compaction (`O(window)` zero-WAL verification with transitive
    revocation & compromise monotonicity) preserves zero governance authority. -/
theorem slice92_crl_checkpoint_anchoring_and_bounded_window_compaction_closure
    {HId EId QId BId Obs SId0 MId RId AId RevId0 SId AttId AudId CId WId RevId
      SnapId CpId IssAttId IssId DId : Type}
    [DecidableEq HId] [DecidableEq EId] [DecidableEq BId] [DecidableEq Obs]
    [DecidableEq SId0] [DecidableEq AudId] [DecidableEq CId] [DecidableEq WId]
    [DecidableEq RevId] [DecidableEq IssId] [DecidableEq DId]
    (digestOf : TicketRevocationExpiryAndAuditArchiveClosure.InvestigationAuditArchiveBundle HId EId QId BId DId → DId)
    (sealDigestOf :
      Option DId → AuditArchiveOfflineVerificationAndCustodyDiff.ClaimedAuditArchiveSurface DId → DId)
    (certDigestOf :
      WId → DId → String → Nat →
      List (ChainedAuditArchiveSealAndAuditorQuorum.AuditArchiveSealEntry SId DId) →
      List (ChainedAuditArchiveSealAndAuditorQuorum.IndependentAuditorAttestation AttId AudId DId) → DId)
    (crlDigestOf :
      Option DId → Nat → Nat →
      AuditCertificateCrlKeyEpochAndOfflineRevocation.AuditRevocationPolicyBundle RevId CId AudId DId → DId)
    (checkpointDigestOf :
      Nat → DId → Nat →
      AuditCertificateCrlKeyEpochAndOfflineRevocation.AuditRevocationPolicyBundle RevId CId AudId DId → DId)
    (basePacket : ConsumerLocalImportedAttestationAndTurnPacket.TwoZoneTurnPacket)
    (renderZone2 :
      List (TwoZoneHypothesisTurnPacketAndL3Escalation.Zone2HypothesisCard HId EId QId) →
      List (JournalProjectedHypothesisClosureAndDiscriminator.ReadDiscriminatorCandidate BId) → String)
    (baseWalSnapshot : TransitiveBitemporalCascadeAndCounterfactualFork.WorkspaceTemporalSnapshot)
    (forkName : String)
    (envelopeDigest : DId)
    (verdictStatus : ConvergedHandoverEnvelopeAndApprovalBoundary.ExternalHandoffStatus)
    (ticketDigest : Option DId)
    (approvalTime expiresAt auditTime : Nat)
    (revocations0 : List (TicketRevocationExpiryAndAuditArchiveClosure.TicketRevocationLedgerEntry RevId0 DId))
    (redemptions : List (HandoffTicketRedemptionAndPostExecutionVerification.RedemptionLedgerEntry RId AId HId BId DId))
    (sealOf : EId → JournalProjectedHypothesisClosureAndDiscriminator.EvidenceSeal EId SId0)
    (queryVerify : JournalProjectedHypothesisClosureAndDiscriminator.BitemporalCoord)
    (mutsVerify : List (JournalProjectedHypothesisClosureAndDiscriminator.JournalMutation SId0 MId))
    (nodes : List (CompetingHypothesesBranchMatrixAndLineage.EvidenceNode EId))
    (fuel : Nat)
    (claimsExhaustive : Bool)
    (costOf pairCountOf : BId → Nat)
    (drillDownIdsVerify : List HId)
    (branches : List (CompetingHypothesesBranchMatrixAndLineage.BoundedBranchProposal BId HId EId Obs))
    (hypotheses : List (CompetingHypothesesBranchMatrixAndLineage.CompetingHypothesis HId EId QId))
    (redemption : HandoffTicketRedemptionAndPostExecutionVerification.TicketRedemptionResult RId AId HId BId DId)
    (verificationTime : Nat)
    (hasUnresolvedPostConflict : Bool)
    (sealId : SId) (sealedAt : Nat) (targetClockDomain : String)
    (attId1 attId2 : AttId) (aud1 aud2 : AudId) (signedAt1 signedAt2 : Nat)
    (certId1 certId2 : CId) (ws1 ws2 : WId) (exportedAt : Nat)
    (forgedCertDigest forgedCpDigest : DId)
    (policyId : String) (evaluationTime : Nat)
    (validFrom1 validUntil1 validFrom2 validUntil2 : Nat)
    (spoofRevId signedRevId : RevId) (revokedAt : Nat)
    (snapId0 snapId1 snapId2 : SnapId) (cpId : CpId)
    (pub0 pub1 pub2 verifierNow maxCrlAge : Nat)
    (cpAttId1 cpAttId2 headAttId1 headAttId2 : IssAttId)
    (iss1 iss2 : IssId)
    (cpSignedAt1 cpSignedAt2 headSignedAt1 headSignedAt2 : Nat)
    (hDistinctAud : aud1 ≠ aud2)
    (hDistinctWs : ws1 ≠ ws2)
    (hDistinctIss : iss1 ≠ iss2)
    (hForgedCertNe :
      let archive := TicketRevocationExpiryAndAuditArchiveClosure.buildInvestigationAuditArchiveBundle
        basePacket renderZone2 baseWalSnapshot forkName envelopeDigest verdictStatus ticketDigest
        approvalTime expiresAt auditTime revocations0 redemptions sealOf queryVerify mutsVerify
        nodes fuel claimsExhaustive costOf pairCountOf drillDownIdsVerify branches hypotheses
        redemption verificationTime hasUnresolvedPostConflict
      let surface := AuditArchiveOfflineVerificationAndCustodyDiff.projectArchiveToClaimedSurface digestOf archive
      let entry : ChainedAuditArchiveSealAndAuditorQuorum.AuditArchiveSealEntry SId DId :=
        { sealId := sealId, seqIndex := 0, prevSealDigest := none
          sealDigest := sealDigestOf none surface, surface := surface
          custodyTransition := none, sealedAt := sealedAt
          authority := CompetingHypothesesBranchMatrixAndLineage.zeroAuthorityReceipt }
      let a1 : ChainedAuditArchiveSealAndAuditorQuorum.IndependentAuditorAttestation AttId AudId DId :=
        { attestationId := attId1, auditorId := aud1, auditorRole := .signedAttestation
          verifiedSealDigest := entry.sealDigest
          verifiedArchiveDigest := surface.claimedArchiveDigest
          verifiedEnvelopeDigest := surface.envelopeDigest
          clockDomain := targetClockDomain, signedAt := signedAt1 }
      let a2 : ChainedAuditArchiveSealAndAuditorQuorum.IndependentAuditorAttestation AttId AudId DId :=
        { attestationId := attId2, auditorId := aud2, auditorRole := .signedAttestation
          verifiedSealDigest := entry.sealDigest
          verifiedArchiveDigest := surface.claimedArchiveDigest
          verifiedEnvelopeDigest := surface.envelopeDigest
          clockDomain := targetClockDomain, signedAt := signedAt2 }
      forgedCertDigest ≠
        certDigestOf ws1 entry.sealDigest targetClockDomain 2 [entry] [a1, a2])
    (hForgedCpNe :
      let archive := TicketRevocationExpiryAndAuditArchiveClosure.buildInvestigationAuditArchiveBundle
        basePacket renderZone2 baseWalSnapshot forkName envelopeDigest verdictStatus ticketDigest
        approvalTime expiresAt auditTime revocations0 redemptions sealOf queryVerify mutsVerify
        nodes fuel claimsExhaustive costOf pairCountOf drillDownIdsVerify branches hypotheses
        redemption verificationTime hasUnresolvedPostConflict
      let surface := AuditArchiveOfflineVerificationAndCustodyDiff.projectArchiveToClaimedSurface digestOf archive
      let entry : ChainedAuditArchiveSealAndAuditorQuorum.AuditArchiveSealEntry SId DId :=
        { sealId := sealId, seqIndex := 0, prevSealDigest := none
          sealDigest := sealDigestOf none surface, surface := surface
          custodyTransition := none, sealedAt := sealedAt
          authority := CompetingHypothesesBranchMatrixAndLineage.zeroAuthorityReceipt }
      let a1 : ChainedAuditArchiveSealAndAuditorQuorum.IndependentAuditorAttestation AttId AudId DId :=
        { attestationId := attId1, auditorId := aud1, auditorRole := .signedAttestation
          verifiedSealDigest := entry.sealDigest
          verifiedArchiveDigest := surface.claimedArchiveDigest
          verifiedEnvelopeDigest := surface.envelopeDigest
          clockDomain := targetClockDomain, signedAt := signedAt1 }
      let a2 : ChainedAuditArchiveSealAndAuditorQuorum.IndependentAuditorAttestation AttId AudId DId :=
        { attestationId := attId2, auditorId := aud2, auditorRole := .signedAttestation
          verifiedSealDigest := entry.sealDigest
          verifiedArchiveDigest := surface.claimedArchiveDigest
          verifiedEnvelopeDigest := surface.envelopeDigest
          clockDomain := targetClockDomain, signedAt := signedAt2 }
      let cert1 := PortableAuditQuorumCertificateAndFederatedVerification.exportAuditQuorumCertificate
        sealDigestOf certDigestOf certId1 ws1 entry.sealDigest targetClockDomain 2
        [entry] [a1, a2] exportedAt
      let k1 : AuditCertificateCrlKeyEpochAndOfflineRevocation.AuditorKeyEpochEntry AudId :=
        { auditorId := aud1, keyEpoch := 1, status := .active
          validFrom := validFrom1, validUntil := validUntil1 }
      let k2 : AuditCertificateCrlKeyEpochAndOfflineRevocation.AuditorKeyEpochEntry AudId :=
        { auditorId := aud2, keyEpoch := 1, status := .rotatedOut
          validFrom := validFrom2, validUntil := validUntil2 }
      let spoofRev : AuditCertificateCrlKeyEpochAndOfflineRevocation.CertificateRevocationEntry RevId CId DId :=
        { revocationId := spoofRevId, revokerRole := .modelProposal
          targetCertificateId := certId1
          targetCertificateDigest := cert1.claimedCertificateDigest
          revokedAt := revokedAt }
      let cleanPolicy : AuditCertificateCrlKeyEpochAndOfflineRevocation.AuditRevocationPolicyBundle RevId CId AudId DId :=
        { policyId := policyId, policyClockDomain := targetClockDomain
          evaluationTime := evaluationTime, keyEpochs := [k1, k2], revocations := [spoofRev] }
      let d0 := crlDigestOf none 0 pub0 cleanPolicy
      let d1 := crlDigestOf (some d0) 1 pub1 cleanPolicy
      forgedCpDigest ≠ checkpointDigestOf 1 d1 pub1 cleanPolicy)
    (hWin1 : validFrom1 ≤ signedAt1 ∧ signedAt1 ≤ validUntil1)
    (hWin2 : validFrom2 ≤ signedAt2 ∧ signedAt2 ≤ validUntil2)
    (hPub01 : pub0 ≤ pub1)
    (hPub12 : pub1 ≤ pub2)
    (hPub2Eval : pub2 ≤ evaluationTime)
    (hNotFuture : pub2 ≤ verifierNow)
    (hFresh : verifierNow - pub2 ≤ maxCrlAge)
    (hCpTime1 : pub1 ≤ cpSignedAt1)
    (hCpTime2 : pub1 ≤ cpSignedAt2)
    (hHeadTime1 : pub2 ≤ headSignedAt1)
    (hHeadTime2 : pub2 ≤ headSignedAt2) :
    let archive := TicketRevocationExpiryAndAuditArchiveClosure.buildInvestigationAuditArchiveBundle
      basePacket renderZone2 baseWalSnapshot forkName envelopeDigest verdictStatus ticketDigest
      approvalTime expiresAt auditTime revocations0 redemptions sealOf queryVerify mutsVerify
      nodes fuel claimsExhaustive costOf pairCountOf drillDownIdsVerify branches hypotheses
      redemption verificationTime hasUnresolvedPostConflict
    let surface := AuditArchiveOfflineVerificationAndCustodyDiff.projectArchiveToClaimedSurface digestOf archive
    let entry : ChainedAuditArchiveSealAndAuditorQuorum.AuditArchiveSealEntry SId DId :=
      { sealId := sealId, seqIndex := 0, prevSealDigest := none
        sealDigest := sealDigestOf none surface, surface := surface
        custodyTransition := none, sealedAt := sealedAt
        authority := CompetingHypothesesBranchMatrixAndLineage.zeroAuthorityReceipt }
    let a1 : ChainedAuditArchiveSealAndAuditorQuorum.IndependentAuditorAttestation AttId AudId DId :=
      { attestationId := attId1, auditorId := aud1, auditorRole := .signedAttestation
        verifiedSealDigest := entry.sealDigest
        verifiedArchiveDigest := surface.claimedArchiveDigest
        verifiedEnvelopeDigest := surface.envelopeDigest
        clockDomain := targetClockDomain, signedAt := signedAt1 }
    let a2 : ChainedAuditArchiveSealAndAuditorQuorum.IndependentAuditorAttestation AttId AudId DId :=
      { attestationId := attId2, auditorId := aud2, auditorRole := .signedAttestation
        verifiedSealDigest := entry.sealDigest
        verifiedArchiveDigest := surface.claimedArchiveDigest
        verifiedEnvelopeDigest := surface.envelopeDigest
        clockDomain := targetClockDomain, signedAt := signedAt2 }
    let cert1 := PortableAuditQuorumCertificateAndFederatedVerification.exportAuditQuorumCertificate
      sealDigestOf certDigestOf certId1 ws1 entry.sealDigest targetClockDomain 2
      [entry] [a1, a2] exportedAt
    let cert2 := PortableAuditQuorumCertificateAndFederatedVerification.exportAuditQuorumCertificate
      sealDigestOf certDigestOf certId2 ws2 entry.sealDigest targetClockDomain 2
      [entry] [a1, a2] exportedAt
    let k1 : AuditCertificateCrlKeyEpochAndOfflineRevocation.AuditorKeyEpochEntry AudId :=
      { auditorId := aud1, keyEpoch := 1, status := .active
        validFrom := validFrom1, validUntil := validUntil1 }
    let k2 : AuditCertificateCrlKeyEpochAndOfflineRevocation.AuditorKeyEpochEntry AudId :=
      { auditorId := aud2, keyEpoch := 1, status := .rotatedOut
        validFrom := validFrom2, validUntil := validUntil2 }
    let spoofRev : AuditCertificateCrlKeyEpochAndOfflineRevocation.CertificateRevocationEntry RevId CId DId :=
      { revocationId := spoofRevId, revokerRole := .modelProposal
        targetCertificateId := certId1
        targetCertificateDigest := cert1.claimedCertificateDigest
        revokedAt := revokedAt }
    let signedRev : AuditCertificateCrlKeyEpochAndOfflineRevocation.CertificateRevocationEntry RevId CId DId :=
      { revocationId := signedRevId, revokerRole := .signedAttestation
        targetCertificateId := certId1
        targetCertificateDigest := cert1.claimedCertificateDigest
        revokedAt := revokedAt }
    let cleanPolicy : AuditCertificateCrlKeyEpochAndOfflineRevocation.AuditRevocationPolicyBundle RevId CId AudId DId :=
      { policyId := policyId, policyClockDomain := targetClockDomain
        evaluationTime := evaluationTime, keyEpochs := [k1, k2], revocations := [spoofRev] }
    let revokedPolicy : AuditCertificateCrlKeyEpochAndOfflineRevocation.AuditRevocationPolicyBundle RevId CId AudId DId :=
      { cleanPolicy with revocations := [signedRev] }
    let s0 : SignedCrlSnapshotChainAndFreshnessMonotonicity.CrlSnapshotEntry SnapId RevId CId AudId DId :=
      { snapshotId := snapId0, crlSeqIndex := 0, prevSnapshotDigest := none
        snapshotDigest := crlDigestOf none 0 pub0 cleanPolicy
        publishedAt := pub0, policy := cleanPolicy }
    let s1 : SignedCrlSnapshotChainAndFreshnessMonotonicity.CrlSnapshotEntry SnapId RevId CId AudId DId :=
      { snapshotId := snapId1, crlSeqIndex := 1, prevSnapshotDigest := some s0.snapshotDigest
        snapshotDigest := crlDigestOf (some s0.snapshotDigest) 1 pub1 cleanPolicy
        publishedAt := pub1, policy := cleanPolicy }
    let s2 : SignedCrlSnapshotChainAndFreshnessMonotonicity.CrlSnapshotEntry SnapId RevId CId AudId DId :=
      { snapshotId := snapId2, crlSeqIndex := 2, prevSnapshotDigest := some s1.snapshotDigest
        snapshotDigest := crlDigestOf (some s1.snapshotDigest) 2 pub2 cleanPolicy
        publishedAt := pub2, policy := cleanPolicy }
    let cp1 := CrlCheckpointAnchoringAndBoundedWindowCompaction.createCrlCheckpointAnchor checkpointDigestOf cpId s1
    let cp1Forged := { cp1 with checkpointDigest := forgedCpDigest }
    let sRev1 : SignedCrlSnapshotChainAndFreshnessMonotonicity.CrlSnapshotEntry SnapId RevId CId AudId DId :=
      { snapshotId := snapId1, crlSeqIndex := 1, prevSnapshotDigest := some s0.snapshotDigest
        snapshotDigest := crlDigestOf (some s0.snapshotDigest) 1 pub1 revokedPolicy
        publishedAt := pub1, policy := revokedPolicy }
    let cpRev1 := CrlCheckpointAnchoringAndBoundedWindowCompaction.createCrlCheckpointAnchor checkpointDigestOf cpId sRev1
    let sErased2 : SignedCrlSnapshotChainAndFreshnessMonotonicity.CrlSnapshotEntry SnapId RevId CId AudId DId :=
      { snapshotId := snapId2, crlSeqIndex := 2, prevSnapshotDigest := some sRev1.snapshotDigest
        snapshotDigest := crlDigestOf (some sRev1.snapshotDigest) 2 pub2 cleanPolicy
        publishedAt := pub2, policy := cleanPolicy }
    let cpAtt1 : SignedCrlSnapshotChainAndFreshnessMonotonicity.CrlIssuerAttestation IssAttId IssId DId :=
      { attestationId := cpAttId1, issuerId := iss1, issuerRole := .signedAttestation
        signedSnapshotDigest := cp1.checkpointDigest, clockDomain := targetClockDomain
        signedAt := cpSignedAt1 }
    let cpAtt2 : SignedCrlSnapshotChainAndFreshnessMonotonicity.CrlIssuerAttestation IssAttId IssId DId :=
      { attestationId := cpAttId2, issuerId := iss2, issuerRole := .signedAttestation
        signedSnapshotDigest := cp1.checkpointDigest, clockDomain := targetClockDomain
        signedAt := cpSignedAt2 }
    let headAtt1 : SignedCrlSnapshotChainAndFreshnessMonotonicity.CrlIssuerAttestation IssAttId IssId DId :=
      { attestationId := headAttId1, issuerId := iss1, issuerRole := .signedAttestation
        signedSnapshotDigest := s2.snapshotDigest, clockDomain := targetClockDomain
        signedAt := headSignedAt1 }
    let headAtt2 : SignedCrlSnapshotChainAndFreshnessMonotonicity.CrlIssuerAttestation IssAttId IssId DId :=
      { attestationId := headAttId2, issuerId := iss2, issuerRole := .signedAttestation
        signedSnapshotDigest := s2.snapshotDigest, clockDomain := targetClockDomain
        signedAt := headSignedAt2 }
    let fpFresh : SignedCrlSnapshotChainAndFreshnessMonotonicity.CrlFreshnessPolicy :=
      { targetClockDomain := targetClockDomain, verifierNow := verifierNow
        maxCrlAge := maxCrlAge, minCrlSeqIndex := 2, requiredIssuerQuorum := 2 }
    let cpPolOk : CrlCheckpointAnchoringAndBoundedWindowCompaction.CrlCompactionPolicy :=
      { freshness := fpFresh, requiredCheckpointQuorum := 2, maxSuffixWindowLength := 1 }
    let cpPolTight : CrlCheckpointAnchoringAndBoundedWindowCompaction.CrlCompactionPolicy :=
      { cpPolOk with maxSuffixWindowLength := 0 }
    let repOk := CrlCheckpointAnchoringAndBoundedWindowCompaction.verifyAuditCertificateWithCompactedCrl
      sealDigestOf certDigestOf crlDigestOf checkpointDigestOf
      cpPolOk cp1 [cpAtt1, cpAtt2] [s2] [headAtt1, headAtt2] cert1
    let repForged := CrlCheckpointAnchoringAndBoundedWindowCompaction.verifyAuditCertificateWithCompactedCrl
      sealDigestOf certDigestOf crlDigestOf checkpointDigestOf
      cpPolOk cp1Forged [cpAtt1, cpAtt2] [s2] [headAtt1, headAtt2] cert1
    let repOver := CrlCheckpointAnchoringAndBoundedWindowCompaction.verifyAuditCertificateWithCompactedCrl
      sealDigestOf certDigestOf crlDigestOf checkpointDigestOf
      cpPolTight cp1 [cpAtt1, cpAtt2] [s2] [headAtt1, headAtt2] cert1
    let repLowCpQ := CrlCheckpointAnchoringAndBoundedWindowCompaction.verifyAuditCertificateWithCompactedCrl
      sealDigestOf certDigestOf crlDigestOf checkpointDigestOf
      cpPolOk cp1 [cpAtt1] [s2] [headAtt1, headAtt2] cert1
    let repUnrev := CrlCheckpointAnchoringAndBoundedWindowCompaction.verifyAuditCertificateWithCompactedCrl
      sealDigestOf certDigestOf crlDigestOf checkpointDigestOf
      cpPolOk cpRev1 [cpAtt1, cpAtt2] [sErased2] [headAtt1, headAtt2] cert1
    let portOk := CrlCheckpointAnchoringAndBoundedWindowCompaction.evaluateFederatedPortfolioWithCompactedCrl
      sealDigestOf certDigestOf crlDigestOf checkpointDigestOf
      cpPolOk cp1 [cpAtt1, cpAtt2] [s2] [headAtt1, headAtt2] [cert1, cert2]
    CrlCheckpointAnchoringAndBoundedWindowCompaction.verifyCompactedCrlWindow crlDigestOf checkpointDigestOf cp1 [s2] 1 = true ∧
    repOk.status = .validCompactedFreshUnrevoked ∧
    repOk.violations = [] ∧
    repForged.status = .rejectedByCompactedCrlOrFreshness ∧
    repOver.status = .rejectedByCompactedCrlOrFreshness ∧
    repLowCpQ.status = .rejectedByCompactedCrlOrFreshness ∧
    repUnrev.status = .rejectedByCompactedCrlOrFreshness ∧
    portOk.status = .allCertificatesCompactedFreshValidUnrevoked ∧
    portOk.verifiedUnrevokedCount = 2 ∧
    portOk.revokedOrInvalidCount = 0 ∧
    CompetingHypothesesBranchMatrixAndLineage.NonAuthoritative repOk.authority ∧
    repOk.walMutated = false ∧
    CompetingHypothesesBranchMatrixAndLineage.NonAuthoritative portOk.authority ∧
    portOk.walMutated = false ∧
    (ContextGovernanceBoundary.GovernanceExecutionAuthority → False) := by
  intro archive surface entry a1 a2 cert1 cert2 k1 k2 spoofRev signedRev
    cleanPolicy revokedPolicy s0 s1 s2 cp1 cp1Forged sRev1 cpRev1 sErased2
    cpAtt1 cpAtt2 headAtt1 headAtt2 fpFresh cpPolOk cpPolTight
    repOk repForged repOver repLowCpQ repUnrev portOk
  rcases CrlCheckpointAnchoringAndBoundedWindowCompaction.crl_checkpoint_anchoring_and_bounded_window_compaction_soundness
      digestOf sealDigestOf certDigestOf crlDigestOf checkpointDigestOf basePacket renderZone2
      baseWalSnapshot forkName envelopeDigest verdictStatus ticketDigest approvalTime expiresAt
      auditTime revocations0 redemptions sealOf queryVerify mutsVerify nodes fuel
      claimsExhaustive costOf pairCountOf drillDownIdsVerify branches hypotheses redemption
      verificationTime hasUnresolvedPostConflict sealId sealedAt targetClockDomain attId1 attId2
      aud1 aud2 signedAt1 signedAt2 certId1 certId2 ws1 ws2 exportedAt forgedCertDigest
      forgedCpDigest policyId evaluationTime validFrom1 validUntil1 validFrom2 validUntil2
      spoofRevId signedRevId revokedAt snapId0 snapId1 snapId2 cpId pub0 pub1 pub2 verifierNow
      maxCrlAge cpAttId1 cpAttId2 headAttId1 headAttId2 iss1 iss2 cpSignedAt1 cpSignedAt2
      headSignedAt1 headSignedAt2 hDistinctAud hDistinctWs hDistinctIss hForgedCertNe hForgedCpNe
      hWin1 hWin2 hPub01 hPub12 hPub2Eval hNotFuture hFresh hCpTime1 hCpTime2 hHeadTime1 hHeadTime2 with
    ⟨hWin, hSt, hV, _, _, _, _, _, hFSt, _, hOSt, _, hLSt, _, hUSt, _, hPSt, hPV, hPF,
     hRNA, _, _, _, _, hRWal, hPNA, _, _, _, _, hPWal⟩
  exact ⟨hWin, hSt, hV, hFSt, hOSt, hLSt, hUSt, hPSt, hPV, hPF,
         hRNA, hRWal, hPNA, hPWal, assurance_carries_zero_authority⟩

/-- Capstone Slice 93 closure: multi-epoch chained checkpoint relay and
    CRL-issuer key-rotation epoch fence compose cleanly with Capstone 47's
    zero-authority invariant. -/
theorem slice93_chained_checkpoint_relay_and_crl_issuer_key_epoch_closure
    {HId EId QId BId Obs SId0 MId RId AId RevId0 SId AttId AudId CId WId RevId
      SnapId CpId RelayId IssAttId IssId DId : Type}
    [DecidableEq HId] [DecidableEq EId] [DecidableEq BId] [DecidableEq Obs]
    [DecidableEq SId0] [DecidableEq AudId] [DecidableEq CId] [DecidableEq WId]
    [DecidableEq RevId] [DecidableEq IssId] [DecidableEq DId]
    (digestOf : TicketRevocationExpiryAndAuditArchiveClosure.InvestigationAuditArchiveBundle HId EId QId BId DId → DId)
    (sealDigestOf : Option DId → AuditArchiveOfflineVerificationAndCustodyDiff.ClaimedAuditArchiveSurface DId → DId)
    (certDigestOf :
      WId → DId → String → Nat →
      List (ChainedAuditArchiveSealAndAuditorQuorum.AuditArchiveSealEntry SId DId) →
      List (ChainedAuditArchiveSealAndAuditorQuorum.IndependentAuditorAttestation AttId AudId DId) → DId)
    (crlDigestOf :
      Option DId → Nat → Nat →
      AuditCertificateCrlKeyEpochAndOfflineRevocation.AuditRevocationPolicyBundle RevId CId AudId DId → DId)
    (checkpointDigestOf :
      Nat → DId → Nat →
      AuditCertificateCrlKeyEpochAndOfflineRevocation.AuditRevocationPolicyBundle RevId CId AudId DId → DId)
    (relayDigestOf : DId → DId → Nat → DId)
    (basePacket : ConsumerLocalImportedAttestationAndTurnPacket.TwoZoneTurnPacket)
    (renderZone2 : List (TwoZoneHypothesisTurnPacketAndL3Escalation.Zone2HypothesisCard HId EId QId) →
      List (JournalProjectedHypothesisClosureAndDiscriminator.ReadDiscriminatorCandidate BId) → String)
    (baseWalSnapshot : TransitiveBitemporalCascadeAndCounterfactualFork.WorkspaceTemporalSnapshot)
    (forkName : String)
    (envelopeDigest : DId)
    (verdictStatus : ConvergedHandoverEnvelopeAndApprovalBoundary.ExternalHandoffStatus)
    (ticketDigest : Option DId)
    (approvalTime expiresAt auditTime : Nat)
    (revocations0 : List (TicketRevocationExpiryAndAuditArchiveClosure.TicketRevocationLedgerEntry RevId0 DId))
    (redemptions : List (HandoffTicketRedemptionAndPostExecutionVerification.RedemptionLedgerEntry RId AId HId BId DId))
    (sealOf : EId → JournalProjectedHypothesisClosureAndDiscriminator.EvidenceSeal EId SId0)
    (queryVerify : JournalProjectedHypothesisClosureAndDiscriminator.BitemporalCoord)
    (mutsVerify : List (JournalProjectedHypothesisClosureAndDiscriminator.JournalMutation SId0 MId))
    (nodes : List (CompetingHypothesesBranchMatrixAndLineage.EvidenceNode EId))
    (fuel : Nat)
    (claimsExhaustive : Bool)
    (costOf pairCountOf : BId → Nat)
    (drillDownIdsVerify : List HId)
    (branches : List (CompetingHypothesesBranchMatrixAndLineage.BoundedBranchProposal BId HId EId Obs))
    (hypotheses : List (CompetingHypothesesBranchMatrixAndLineage.CompetingHypothesis HId EId QId))
    (redemption : HandoffTicketRedemptionAndPostExecutionVerification.TicketRedemptionResult RId AId HId BId DId)
    (verificationTime : Nat)
    (hasUnresolvedPostConflict : Bool)
    (sealId : SId) (sealedAt : Nat) (targetClockDomain : String)
    (attId1 attId2 : AttId) (aud1 aud2 : AudId) (signedAt1 signedAt2 : Nat)
    (certId1 certId2 : CId) (ws1 ws2 : WId) (exportedAt : Nat)
    (forgedCertDigest : DId)
    (policyId : String) (evaluationTime : Nat)
    (validFrom1 validUntil1 validFrom2 validUntil2 : Nat)
    (spoofRevId signedRevId : RevId) (revokedAt : Nat)
    (snapId0 snapId1 snapId2 : SnapId) (cpId0 cpId1 : CpId) (relayId1 : RelayId)
    (pub0 pub1 pub2 verifierNow maxCrlAge : Nat)
    (anchorAttId1 anchorAttId2 relayAttId1 relayAttId2 headAttId1 headAttId2 : IssAttId)
    (iss1 iss2 iss3 iss4 : IssId)
    (ep1From ep1Until ep2From ep2Until : Nat)
    (anchorSignedAt1 anchorSignedAt2 relaySignedAt1 relaySignedAt2 headSignedAt1 headSignedAt2 outOfWindowSignedAt : Nat)
    (hDistinctAud : aud1 ≠ aud2)
    (hDistinctWs : ws1 ≠ ws2)
    (hDistinctEp1 : iss1 ≠ iss2)
    (hDistinctEp2 : iss3 ≠ iss4)
    (hIss3NeIss1 : iss3 ≠ iss1)
    (hIss3NeIss2 : iss3 ≠ iss2)
    (hForgedCertNe :
      let archive := TicketRevocationExpiryAndAuditArchiveClosure.buildInvestigationAuditArchiveBundle
        basePacket renderZone2 baseWalSnapshot forkName envelopeDigest verdictStatus ticketDigest
        approvalTime expiresAt auditTime revocations0 redemptions sealOf queryVerify mutsVerify
        nodes fuel claimsExhaustive costOf pairCountOf drillDownIdsVerify branches hypotheses
        redemption verificationTime hasUnresolvedPostConflict
      let surface := AuditArchiveOfflineVerificationAndCustodyDiff.projectArchiveToClaimedSurface digestOf archive
      let entry : ChainedAuditArchiveSealAndAuditorQuorum.AuditArchiveSealEntry SId DId :=
        { sealId := sealId, seqIndex := 0, prevSealDigest := none
          sealDigest := sealDigestOf none surface, surface := surface
          custodyTransition := none, sealedAt := sealedAt
          authority := CompetingHypothesesBranchMatrixAndLineage.zeroAuthorityReceipt }
      let a1 : ChainedAuditArchiveSealAndAuditorQuorum.IndependentAuditorAttestation AttId AudId DId :=
        { attestationId := attId1, auditorId := aud1, auditorRole := .signedAttestation
          verifiedSealDigest := entry.sealDigest
          verifiedArchiveDigest := surface.claimedArchiveDigest
          verifiedEnvelopeDigest := surface.envelopeDigest
          clockDomain := targetClockDomain, signedAt := signedAt1 }
      let a2 : ChainedAuditArchiveSealAndAuditorQuorum.IndependentAuditorAttestation AttId AudId DId :=
        { attestationId := attId2, auditorId := aud2, auditorRole := .signedAttestation
          verifiedSealDigest := entry.sealDigest
          verifiedArchiveDigest := surface.claimedArchiveDigest
          verifiedEnvelopeDigest := surface.envelopeDigest
          clockDomain := targetClockDomain, signedAt := signedAt2 }
      forgedCertDigest ≠
        certDigestOf ws1 entry.sealDigest targetClockDomain 2 [entry] [a1, a2])
    (hWin1 : validFrom1 ≤ signedAt1 ∧ signedAt1 ≤ validUntil1)
    (hWin2 : validFrom2 ≤ signedAt2 ∧ signedAt2 ≤ validUntil2)
    (hPub01 : pub0 ≤ pub1)
    (hPub12 : pub1 ≤ pub2)
    (hPub2Eval : pub2 ≤ evaluationTime)
    (hNotFuture : pub2 ≤ verifierNow)
    (hFresh : verifierNow - pub2 ≤ maxCrlAge)
    (hAnchorTime1 : pub0 ≤ anchorSignedAt1 ∧ ep1From ≤ anchorSignedAt1 ∧ anchorSignedAt1 ≤ ep1Until)
    (hAnchorTime2 : pub0 ≤ anchorSignedAt2 ∧ ep1From ≤ anchorSignedAt2 ∧ anchorSignedAt2 ≤ ep1Until)
    (hRelayTime1 : pub1 ≤ relaySignedAt1 ∧ ep2From ≤ relaySignedAt1 ∧ relaySignedAt1 ≤ ep2Until)
    (hRelayTime2 : pub1 ≤ relaySignedAt2 ∧ ep2From ≤ relaySignedAt2 ∧ relaySignedAt2 ≤ ep2Until)
    (hHeadTime1 : pub2 ≤ headSignedAt1 ∧ ep2From ≤ headSignedAt1 ∧ headSignedAt1 ≤ ep2Until)
    (hHeadTime2 : pub2 ≤ headSignedAt2 ∧ ep2From ≤ headSignedAt2 ∧ headSignedAt2 ≤ ep2Until)
    (hOutOfWin : ep2Until < outOfWindowSignedAt) :
    let archive := TicketRevocationExpiryAndAuditArchiveClosure.buildInvestigationAuditArchiveBundle
      basePacket renderZone2 baseWalSnapshot forkName envelopeDigest verdictStatus ticketDigest
      approvalTime expiresAt auditTime revocations0 redemptions sealOf queryVerify mutsVerify
      nodes fuel claimsExhaustive costOf pairCountOf drillDownIdsVerify branches hypotheses
      redemption verificationTime hasUnresolvedPostConflict
    let surface := AuditArchiveOfflineVerificationAndCustodyDiff.projectArchiveToClaimedSurface digestOf archive
    let entry : ChainedAuditArchiveSealAndAuditorQuorum.AuditArchiveSealEntry SId DId :=
      { sealId := sealId, seqIndex := 0, prevSealDigest := none
        sealDigest := sealDigestOf none surface, surface := surface
        custodyTransition := none, sealedAt := sealedAt
        authority := CompetingHypothesesBranchMatrixAndLineage.zeroAuthorityReceipt }
    let a1 : ChainedAuditArchiveSealAndAuditorQuorum.IndependentAuditorAttestation AttId AudId DId :=
      { attestationId := attId1, auditorId := aud1, auditorRole := .signedAttestation
        verifiedSealDigest := entry.sealDigest
        verifiedArchiveDigest := surface.claimedArchiveDigest
        verifiedEnvelopeDigest := surface.envelopeDigest
        clockDomain := targetClockDomain, signedAt := signedAt1 }
    let a2 : ChainedAuditArchiveSealAndAuditorQuorum.IndependentAuditorAttestation AttId AudId DId :=
      { attestationId := attId2, auditorId := aud2, auditorRole := .signedAttestation
        verifiedSealDigest := entry.sealDigest
        verifiedArchiveDigest := surface.claimedArchiveDigest
        verifiedEnvelopeDigest := surface.envelopeDigest
        clockDomain := targetClockDomain, signedAt := signedAt2 }
    let cert1 := PortableAuditQuorumCertificateAndFederatedVerification.exportAuditQuorumCertificate
      sealDigestOf certDigestOf certId1 ws1 entry.sealDigest targetClockDomain 2
      [entry] [a1, a2] exportedAt
    let cert2 := PortableAuditQuorumCertificateAndFederatedVerification.exportAuditQuorumCertificate
      sealDigestOf certDigestOf certId2 ws2 entry.sealDigest targetClockDomain 2
      [entry] [a1, a2] exportedAt
    let k1 : AuditCertificateCrlKeyEpochAndOfflineRevocation.AuditorKeyEpochEntry AudId :=
      { auditorId := aud1, keyEpoch := 1, status := .active
        validFrom := validFrom1, validUntil := validUntil1 }
    let k2 : AuditCertificateCrlKeyEpochAndOfflineRevocation.AuditorKeyEpochEntry AudId :=
      { auditorId := aud2, keyEpoch := 1, status := .rotatedOut
        validFrom := validFrom2, validUntil := validUntil2 }
    let spoofRev : AuditCertificateCrlKeyEpochAndOfflineRevocation.CertificateRevocationEntry RevId CId DId :=
      { revocationId := spoofRevId, revokerRole := .modelProposal
        targetCertificateId := certId1
        targetCertificateDigest := cert1.claimedCertificateDigest
        revokedAt := revokedAt }
    let signedRev : AuditCertificateCrlKeyEpochAndOfflineRevocation.CertificateRevocationEntry RevId CId DId :=
      { revocationId := signedRevId, revokerRole := .signedAttestation
        targetCertificateId := certId1
        targetCertificateDigest := cert1.claimedCertificateDigest
        revokedAt := revokedAt }
    let cleanPolicy : AuditCertificateCrlKeyEpochAndOfflineRevocation.AuditRevocationPolicyBundle RevId CId AudId DId :=
      { policyId := policyId, policyClockDomain := targetClockDomain
        evaluationTime := evaluationTime, keyEpochs := [k1, k2], revocations := [spoofRev] }
    let revokedPolicy : AuditCertificateCrlKeyEpochAndOfflineRevocation.AuditRevocationPolicyBundle RevId CId AudId DId :=
      { cleanPolicy with revocations := [signedRev] }
    let s0 : SignedCrlSnapshotChainAndFreshnessMonotonicity.CrlSnapshotEntry SnapId RevId CId AudId DId :=
      { snapshotId := snapId0, crlSeqIndex := 0, prevSnapshotDigest := none
        snapshotDigest := crlDigestOf none 0 pub0 cleanPolicy
        publishedAt := pub0, policy := cleanPolicy }
    let s1 : SignedCrlSnapshotChainAndFreshnessMonotonicity.CrlSnapshotEntry SnapId RevId CId AudId DId :=
      { snapshotId := snapId1, crlSeqIndex := 1, prevSnapshotDigest := some s0.snapshotDigest
        snapshotDigest := crlDigestOf (some s0.snapshotDigest) 1 pub1 cleanPolicy
        publishedAt := pub1, policy := cleanPolicy }
    let s2 : SignedCrlSnapshotChainAndFreshnessMonotonicity.CrlSnapshotEntry SnapId RevId CId AudId DId :=
      { snapshotId := snapId2, crlSeqIndex := 2, prevSnapshotDigest := some s1.snapshotDigest
        snapshotDigest := crlDigestOf (some s1.snapshotDigest) 2 pub2 cleanPolicy
        publishedAt := pub2, policy := cleanPolicy }
    let cp0 := CrlCheckpointAnchoringAndBoundedWindowCompaction.createCrlCheckpointAnchor checkpointDigestOf cpId0 s0
    let cp1 := CrlCheckpointAnchoringAndBoundedWindowCompaction.createCrlCheckpointAnchor checkpointDigestOf cpId1 s1
    let sRev0 : SignedCrlSnapshotChainAndFreshnessMonotonicity.CrlSnapshotEntry SnapId RevId CId AudId DId :=
      { snapshotId := snapId0, crlSeqIndex := 0, prevSnapshotDigest := none
        snapshotDigest := crlDigestOf none 0 pub0 revokedPolicy
        publishedAt := pub0, policy := revokedPolicy }
    let cpRev0 := CrlCheckpointAnchoringAndBoundedWindowCompaction.createCrlCheckpointAnchor checkpointDigestOf cpId0 sRev0
    let issK1 : ChainedCheckpointRelayAndCrlIssuerKeyEpoch.CrlIssuerKeyEpochEntry IssId :=
      { issuerId := iss1, keyEpoch := 1, status := .rotatedOut, validFrom := ep1From, validUntil := ep1Until }
    let issK2 : ChainedCheckpointRelayAndCrlIssuerKeyEpoch.CrlIssuerKeyEpochEntry IssId :=
      { issuerId := iss2, keyEpoch := 1, status := .rotatedOut, validFrom := ep1From, validUntil := ep1Until }
    let issK3 : ChainedCheckpointRelayAndCrlIssuerKeyEpoch.CrlIssuerKeyEpochEntry IssId :=
      { issuerId := iss3, keyEpoch := 2, status := .active, validFrom := ep2From, validUntil := ep2Until }
    let issK4 : ChainedCheckpointRelayAndCrlIssuerKeyEpoch.CrlIssuerKeyEpochEntry IssId :=
      { issuerId := iss4, keyEpoch := 2, status := .active, validFrom := ep2From, validUntil := ep2Until }
    let issK3Comp : ChainedCheckpointRelayAndCrlIssuerKeyEpoch.CrlIssuerKeyEpochEntry IssId :=
      { issK3 with status := .compromisedRevoked }
    let keyEpochsOk := [issK1, issK2, issK3, issK4]
    let keyEpochsComp := [issK1, issK2, issK3Comp, issK4]
    let anchorAtt1 : SignedCrlSnapshotChainAndFreshnessMonotonicity.CrlIssuerAttestation IssAttId IssId DId :=
      { attestationId := anchorAttId1, issuerId := iss1, issuerRole := .signedAttestation
        signedSnapshotDigest := cp0.checkpointDigest, clockDomain := targetClockDomain
        signedAt := anchorSignedAt1 }
    let anchorAtt2 : SignedCrlSnapshotChainAndFreshnessMonotonicity.CrlIssuerAttestation IssAttId IssId DId :=
      { attestationId := anchorAttId2, issuerId := iss2, issuerRole := .signedAttestation
        signedSnapshotDigest := cp0.checkpointDigest, clockDomain := targetClockDomain
        signedAt := anchorSignedAt2 }
    let relayDigest1 := relayDigestOf cp0.checkpointDigest cp1.checkpointDigest cp1.anchorSeqIndex
    let relayAtt1 : SignedCrlSnapshotChainAndFreshnessMonotonicity.CrlIssuerAttestation IssAttId IssId DId :=
      { attestationId := relayAttId1, issuerId := iss3, issuerRole := .signedAttestation
        signedSnapshotDigest := relayDigest1, clockDomain := targetClockDomain
        signedAt := relaySignedAt1 }
    let relayAtt2 : SignedCrlSnapshotChainAndFreshnessMonotonicity.CrlIssuerAttestation IssAttId IssId DId :=
      { attestationId := relayAttId2, issuerId := iss4, issuerRole := .signedAttestation
        signedSnapshotDigest := relayDigest1, clockDomain := targetClockDomain
        signedAt := relaySignedAt2 }
    let relayAttOutOfWin : SignedCrlSnapshotChainAndFreshnessMonotonicity.CrlIssuerAttestation IssAttId IssId DId :=
      { relayAtt1 with signedAt := outOfWindowSignedAt }
    let link1 := ChainedCheckpointRelayAndCrlIssuerKeyEpoch.createCrlCheckpointRelayLink relayDigestOf relayId1 cp0 cp1 [relayAtt1, relayAtt2]
    let linkOutOfWin := ChainedCheckpointRelayAndCrlIssuerKeyEpoch.createCrlCheckpointRelayLink relayDigestOf relayId1 cp0 cp1 [relayAttOutOfWin, relayAtt2]
    let linkUnrev := ChainedCheckpointRelayAndCrlIssuerKeyEpoch.createCrlCheckpointRelayLink relayDigestOf relayId1 cpRev0 cp1 [relayAtt1, relayAtt2]
    let headAtt1 : SignedCrlSnapshotChainAndFreshnessMonotonicity.CrlIssuerAttestation IssAttId IssId DId :=
      { attestationId := headAttId1, issuerId := iss3, issuerRole := .signedAttestation
        signedSnapshotDigest := s2.snapshotDigest, clockDomain := targetClockDomain
        signedAt := headSignedAt1 }
    let headAtt2 : SignedCrlSnapshotChainAndFreshnessMonotonicity.CrlIssuerAttestation IssAttId IssId DId :=
      { attestationId := headAttId2, issuerId := iss4, issuerRole := .signedAttestation
        signedSnapshotDigest := s2.snapshotDigest, clockDomain := targetClockDomain
        signedAt := headSignedAt2 }
    let fpFresh : SignedCrlSnapshotChainAndFreshnessMonotonicity.CrlFreshnessPolicy :=
      { targetClockDomain := targetClockDomain, verifierNow := verifierNow
        maxCrlAge := maxCrlAge, minCrlSeqIndex := 2, requiredIssuerQuorum := 2 }
    let cpPolOk : CrlCheckpointAnchoringAndBoundedWindowCompaction.CrlCompactionPolicy :=
      { freshness := fpFresh, requiredCheckpointQuorum := 2, maxSuffixWindowLength := 1 }
    let rpOk : ChainedCheckpointRelayAndCrlIssuerKeyEpoch.CrlRelayPolicy :=
      { compaction := cpPolOk, requiredRelayQuorum := 2, maxRelayHops := 1 }
    let rpTightHops : ChainedCheckpointRelayAndCrlIssuerKeyEpoch.CrlRelayPolicy :=
      { rpOk with maxRelayHops := 0 }
    let repOk := ChainedCheckpointRelayAndCrlIssuerKeyEpoch.verifyAuditCertificateWithCheckpointRelay
      sealDigestOf certDigestOf crlDigestOf checkpointDigestOf relayDigestOf
      rpOk keyEpochsOk cp0 [anchorAtt1, anchorAtt2] [link1] [s2] [headAtt1, headAtt2] cert1
    let repCompIss := ChainedCheckpointRelayAndCrlIssuerKeyEpoch.verifyAuditCertificateWithCheckpointRelay
      sealDigestOf certDigestOf crlDigestOf checkpointDigestOf relayDigestOf
      rpOk keyEpochsComp cp0 [anchorAtt1, anchorAtt2] [link1] [s2] [headAtt1, headAtt2] cert1
    let repOutOfWin := ChainedCheckpointRelayAndCrlIssuerKeyEpoch.verifyAuditCertificateWithCheckpointRelay
      sealDigestOf certDigestOf crlDigestOf checkpointDigestOf relayDigestOf
      rpOk keyEpochsOk cp0 [anchorAtt1, anchorAtt2] [linkOutOfWin] [s2] [headAtt1, headAtt2] cert1
    let repOverHops := ChainedCheckpointRelayAndCrlIssuerKeyEpoch.verifyAuditCertificateWithCheckpointRelay
      sealDigestOf certDigestOf crlDigestOf checkpointDigestOf relayDigestOf
      rpTightHops keyEpochsOk cp0 [anchorAtt1, anchorAtt2] [link1] [s2] [headAtt1, headAtt2] cert1
    let repUnrev := ChainedCheckpointRelayAndCrlIssuerKeyEpoch.verifyAuditCertificateWithCheckpointRelay
      sealDigestOf certDigestOf crlDigestOf checkpointDigestOf relayDigestOf
      rpOk keyEpochsOk cpRev0 [anchorAtt1, anchorAtt2] [linkUnrev] [s2] [headAtt1, headAtt2] cert1
    let portOk := ChainedCheckpointRelayAndCrlIssuerKeyEpoch.evaluateFederatedPortfolioWithCheckpointRelay
      sealDigestOf certDigestOf crlDigestOf checkpointDigestOf relayDigestOf
      rpOk keyEpochsOk cp0 [anchorAtt1, anchorAtt2] [link1] [s2] [headAtt1, headAtt2] [cert1, cert2]
    repOk.status = .validRelayFreshUnrevoked ∧
    repOk.violations = [] ∧
    repCompIss.status = .rejectedByRelayCrlOrKeyEpoch ∧
    repOutOfWin.status = .rejectedByRelayCrlOrKeyEpoch ∧
    repOverHops.status = .rejectedByRelayCrlOrKeyEpoch ∧
    repUnrev.status = .rejectedByRelayCrlOrKeyEpoch ∧
    portOk.status = .allCertificatesRelayFreshValidUnrevoked ∧
    portOk.verifiedUnrevokedCount = 2 ∧
    portOk.revokedOrInvalidCount = 0 ∧
    CompetingHypothesesBranchMatrixAndLineage.NonAuthoritative repOk.authority ∧
    repOk.walMutated = false ∧
    CompetingHypothesesBranchMatrixAndLineage.NonAuthoritative portOk.authority ∧
    portOk.walMutated = false ∧
    (ContextGovernanceBoundary.GovernanceExecutionAuthority → False) := by
  intro archive surface entry a1 a2 cert1 cert2 k1 k2 spoofRev signedRev
    cleanPolicy revokedPolicy s0 s1 s2 cp0 cp1 sRev0 cpRev0
    issK1 issK2 issK3 issK4 issK3Comp keyEpochsOk keyEpochsComp
    anchorAtt1 anchorAtt2 relayDigest1 relayAtt1 relayAtt2 relayAttOutOfWin
    link1 linkOutOfWin linkUnrev headAtt1 headAtt2 fpFresh cpPolOk rpOk rpTightHops
    repOk repCompIss repOutOfWin repOverHops repUnrev portOk
  rcases ChainedCheckpointRelayAndCrlIssuerKeyEpoch.chained_checkpoint_relay_and_crl_issuer_key_epoch_soundness
      digestOf sealDigestOf certDigestOf crlDigestOf checkpointDigestOf relayDigestOf
      basePacket renderZone2 baseWalSnapshot forkName envelopeDigest verdictStatus
      ticketDigest approvalTime expiresAt auditTime revocations0 redemptions
      sealOf queryVerify mutsVerify nodes fuel claimsExhaustive costOf pairCountOf
      drillDownIdsVerify branches hypotheses redemption verificationTime
      hasUnresolvedPostConflict sealId sealedAt targetClockDomain attId1 attId2 aud1 aud2
      signedAt1 signedAt2 certId1 certId2 ws1 ws2 exportedAt forgedCertDigest policyId
      evaluationTime validFrom1 validUntil1 validFrom2 validUntil2 spoofRevId signedRevId
      revokedAt snapId0 snapId1 snapId2 cpId0 cpId1 relayId1 pub0 pub1 pub2 verifierNow
      maxCrlAge anchorAttId1 anchorAttId2 relayAttId1 relayAttId2 headAttId1 headAttId2
      iss1 iss2 iss3 iss4 ep1From ep1Until ep2From ep2Until
      anchorSignedAt1 anchorSignedAt2 relaySignedAt1 relaySignedAt2 headSignedAt1 headSignedAt2
      outOfWindowSignedAt
      hDistinctAud hDistinctWs hDistinctEp1 hDistinctEp2 hIss3NeIss1 hIss3NeIss2
      hForgedCertNe hWin1 hWin2 hPub01 hPub12 hPub2Eval hNotFuture hFresh
      hAnchorTime1 hAnchorTime2 hRelayTime1 hRelayTime2 hHeadTime1 hHeadTime2 hOutOfWin with
    ⟨hSt, hV, _, _, _, _, _, hCSt, _, hOSt, _, hHSt, _, hUSt, _, hPSt, hPV, hPF,
     hRNA, _, _, _, _, hRWal, hPNA, _, _, _, _, hPWal⟩
  exact ⟨hSt, hV, hCSt, hOSt, hHSt, hUSt, hPSt, hPV, hPF,
         hRNA, hRWal, hPNA, hPWal, assurance_carries_zero_authority⟩

end EndToEndContextGovernanceClosure
