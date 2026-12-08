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
import «47-end-to-end-context-governance-assurance-closure»
import Lean.Util.CollectAxioms
import Lean.Elab.Command

open Lean Elab Command

run_cmd do
  let environment ← getEnv
  let allowed := #[`propext, `Classical.choice, `Quot.sound]
  let prefixes := #[
    `ContextGovernanceBoundary,
    `ContextEpistemicConsolidationGovernance,
    `MultiRepoAgentDeclassification,
    `AscentSecurityBranchOmissionRefinement,
    `TemporalCausalSurvivalMemoryQuotient,
    `OrgSexprGqlCandidateExchange,
    `DurableAgendaSessionSandboxGovernance,
    `ProgressiveDisclosureAndOrgRepair,
    `ScopedDetourFunflowConcurrentContext,
    `DetourTaintConfinementAndCausalAudit,
    `MemoryQuarantineAndKvPrefixSerialization,
    `FunflowCasSingleflightAndExternalSandbox,
    `YuanxuC4ProfileConvergence,
    `DurableWorkEngineCoreChallenge,
    `McpToolPoisoningAndCamelCapabilityFlow,
    `AscentGovernedLoopTermination,
    `AscentObligationFixpointReconciler,
    `DelegationAttenuationAndCedarToctou,
    `GraphEngineConvergentTree,
    `UnifiedCyclicSccAndDurableRecovery,
    `OrgContextObligationFusion,
    `OrgImportAndAgentMutation,
    `OrgEditWritebackAndTransitions,
    `ConcurrentWorktreeOrgWriteback,
    `JournalOrgAtomicWritebackAndRecovery,
    `OrgContextSessionFleetHost,
    `JsonWireCrossLanguageHostBoundary,
    `PersistentJsonlHostSessionIsolation,
    `IncrementalSubtreeContractAndSessionCache,
    `FrontierProgressiveDisclosureAmplification,
    `AttestedDurableDischargeAndBudgetGovernance,
    `ConsumerLocalImportedAttestationAndTurnPacket,
    `CleanOrgJournalLedgerAndBitemporalCone,
    `DurableBitemporalLogAndTemporalLensReplay,
    `TransitiveBitemporalCascadeAndCounterfactualFork,
    `PooLayerDagAndEvidenceChainFrontier,
    `CompetingHypothesesBranchMatrixAndLineage,
    `JournalProjectedHypothesisClosureAndDiscriminator,
    `TwoZoneHypothesisTurnPacketAndL3Escalation,
    `DiscriminatorObservationIngestionResealAndConvergence,
    `CounterfactualDiscriminatorForkAndConcurrentObservationConflict,
    `BoundedDecisionTreeAndConflictAdjudication,
    `DecisionTreeCursorAdvancementAndBitemporalReplan,
    `ConvergedHandoverEnvelopeAndApprovalBoundary,
    `HandoffTicketRedemptionAndPostExecutionVerification,
    `TicketRevocationExpiryAndAuditArchiveClosure,
    `AuditArchiveOfflineVerificationAndCustodyDiff,
    `ChainedAuditArchiveSealAndAuditorQuorum,
    `PortableAuditQuorumCertificateAndFederatedVerification,
    `AuditCertificateCrlKeyEpochAndOfflineRevocation,
    `SignedCrlSnapshotChainAndFreshnessMonotonicity,
    `CrlCheckpointAnchoringAndBoundedWindowCompaction,
    `ChainedCheckpointRelayAndCrlIssuerKeyEpoch,
    `EndToEndContextGovernanceClosure
  ]
  let mut declCount : Nat := 0
  for (name, _) in environment.constants.toList do
    if prefixes.any (fun p => p.isPrefixOf name) then
      declCount := declCount + 1
      for axiomName in (← collectAxioms name) do
        unless allowed.contains axiomName do
          throwError "{name} depends on disallowed axiom {axiomName}"
  if declCount == 0 then
    throwError "Context Governance declarations were not loaded"
  logInfo m!"CONTEXT-GOVERNANCE-LAKE-AXIOM-AUDIT-OK: {declCount} declarations across {prefixes.size} namespaces"
