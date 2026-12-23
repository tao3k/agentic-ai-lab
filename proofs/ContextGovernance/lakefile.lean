-- SPDX-FileCopyrightText: 2026 tao3k team and Contributors
-- SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

import Lake
open Lake DSL

package «agentic-ai-lab-context-governance-proofs» where
  version := v!"0.1.0"
  moreLeanArgs := #["-DautoImplicit=false", "-DwarningAsError=true"]

@[default_target]
lean_lib ContextGovernanceChain where
  srcDir := "../../docs/10-19-design/10.06-poo-module-system/agentic-ai-context"
  roots := #[
    `«40-context-governance-boundary»,
    `«41-epistemic-consolidation-governance»,
    `«42-multi-repo-multi-agent-declassification»,
    `«43-ascent-security-branch-omission-refinement»,
    `«44-temporal-causal-survival-and-memory-quotient»,
    `«45-org-sexpr-gql-candidate-exchange-search»,
    `«46-durable-agenda-session-sandbox-governance»,
    `«48-progressive-disclosure-and-two-stage-org-repair»,
    `«49-scoped-detour-funflow-concurrent-shared-context»,
    `«50-literature-frontier-detour-confinement-and-causal-audit»,
    `«51-memory-poisoning-quarantine-and-kv-prefix-serialization»,
    `«52-funflow-cas-singleflight-and-external-sandbox-binding»,
    `«53-yuanxu-c4-profile-convergence-and-interface-slots»,
    `«54-durable-work-engine-core-challenge»,
    `«55-mcp-tool-poisoning-and-camel-capability-flow»,
    `«56-ascent-governed-loop-termination»,
    `«57-obligation-fixpoint-reconciler»,
    `«58-delegation-attenuation-and-cedar-toctou-fence»,
    `«59-graph-engine-convergent-tree-and-apex-join»,
    `«60-unified-cyclic-scc-and-durable-tree-recovery»,
    `«61-org-context-obligation-fusion-and-authority-floor»,
    `«62-org-import-dag-contract-closure-and-agent-mutation»,
    `«63-org-edit-writeback-and-discharge-backed-transitions»,
    `«64-concurrent-worktree-org-writeback-and-import-epoch-consistency»,
    `«65-journal-org-atomic-writeback-and-cold-recovery»,
    `«66-org-context-session-fleet-workspace-host»,
    `«67-json-wire-decoder-and-cross-language-host-boundary»,
    `«68-persistent-jsonl-host-session-isolation»,
    `«69-incremental-subtree-contract-and-session-cache»,
    `«70-frontier-progressive-disclosure-and-omission-completeness»,
    `«71-attested-durable-discharge-actor-scope-and-budget-shedding»,
    `«72-consumer-local-imported-attestation-and-turn-packet-soundness»,
    `«73-clean-org-journal-ledger-and-bitemporal-cone-reopening»,
    `«74-durable-bitemporal-log-temporal-lens-replay-and-reseal-soundness»,
    `«75-transitive-bitemporal-cascade-and-counterfactual-fork-soundness»,
    `«76-poo-layer-dag-and-evidence-chain-frontier-soundness»,
    `«77-competing-hypotheses-branch-matrix-and-lineage-soundness»,
    `«78-journal-projected-hypothesis-closure-and-discriminator-soundness»,
    `«79-two-zone-hypothesis-turn-packet-and-l3-escalation-soundness»,
    `«80-discriminator-observation-ingestion-reseal-and-convergence-soundness»,
    `«81-counterfactual-discriminator-fork-and-concurrent-observation-conflict-soundness»,
    `«82-bounded-decision-tree-and-conflict-adjudication-soundness»,
    `«83-decision-tree-cursor-advancement-and-bitemporal-replan-soundness»,
    `«84-converged-handover-envelope-and-approval-boundary-soundness»,
    `«85-handoff-ticket-redemption-and-post-execution-verification-soundness»,
    `«86-ticket-revocation-expiry-and-audit-archive-closure-soundness»,
    `«87-audit-archive-offline-verification-and-custody-diff-soundness»,
    `«88-chained-audit-archive-seal-and-auditor-quorum-soundness»,
    `«89-portable-audit-quorum-certificate-and-federated-verification-soundness»,
    `«90-audit-certificate-crl-key-epoch-and-offline-revocation-soundness»,
    `«91-signed-crl-snapshot-chain-and-freshness-monotonicity-soundness»,
    `«92-crl-checkpoint-anchoring-and-bounded-window-compaction-soundness»,
    `«93-chained-checkpoint-relay-and-crl-issuer-key-epoch-soundness»,
    `«47-end-to-end-context-governance-assurance-closure»
  ]
