;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Boundary: POO prototypes, Memory Feature refinement, and the runtime
;;; `ContextOperations` surface for `ai-agentic-context`.
;;; Invariant: configuration defaults live in `config.ss`, pure functions in
;;; `func.ss`/`funs-*.ss`, and inert base prototypes in `prototypes.ss`.

(import (only-in :clan/poo/object .o)
        (only-in "funs-features.ss" ContextCoreProfile context-profile-from-feature-ids)
        "types.ss"
        "prototypes.ss"
        "funs-scope.ss"
        "funs-org-properties.ss"
        "funs-governance-graph.ss"
        "funs-org-elements-gql.ss"
        "funs-org-elements-edit.ss"
        "funs-org-progressive-rules.ss"
        "funs-subtree-mediation.ss"
        "funs-trust-lattice.ss"
        "funs-epistemic-consolidation.ss"
        "funs-kv-buffer.ss"
        "funs-assembly-pipeline.ss"
        "org-contract/elements.ss"
        "org-contract/layers.ss"
        "org-contract/epistemic-memory-templates.ss")

(export (import: "prototypes.ss")
        ContextCoreProfile
        EnableMemory
        ContextOperations)

(def (EnableMemory scope)
  (.o (:: self scope)
    profile: (context-profile-from-feature-ids '(ai-agentic-context/core ai-agentic-context/memory))))

(def ContextOperations
  (.o admit-scope: agentic-ai-lab-ai-agentic-context-scope-admit
      admission-type: AiAgenticContextAdmissionType
      scope-prototype: AiAgenticContextScope.
      scope-shape?: agentic-ai-lab-ai-agentic-context-scope-shape?
      org-source: context-org-source
      org-document: context-org-document
      org-context-layer-prototype: OrgContextLayer.
      (org-context-layer?)
      (make-org-context-layer)
      (extend-org-context-layer)
      (org-context-layer<-json)
      (org-context-layer-from-json-string)
      org-context-layer-graph-prototype: OrgContextLayerGraph.
      (org-context-layer-graph?)
      (normalize-confined-org-path)
      (evaluate-org-document-rules)
      (make-memory-org-source-resolver)
      (resolve-org-context-layers)
      epistemic-memory-template-catalog: EpistemicMemoryTemplateCatalog.
      (epistemic-memory-base-contract-org)
      (epistemic-memory-seed-template-org)
      (epistemic-memory-ingest-template-org)
      (make-epistemic-memory-base-layers)
      (make-epistemic-memory-diamond-dag-layers)
      (extend-epistemic-memory-template-layer)
      org-contract-schema-prototype: OrgContractSchema.
      org-contract-catalog: DefaultOrgContractCatalog
      contract-schema-resolver: resolve-org-contract-schema
      org-properties: agentic-ai-lab-ai-agentic-context-org-properties
      org-property-disjoint?: agentic-ai-lab-ai-agentic-context-org-property-disjoint?
      org-property-contains?: agentic-ai-lab-ai-agentic-context-org-property-contains?
      governance-graph: agentic-ai-lab-ai-agentic-context-governance-graph
      topology-entries: agentic-ai-lab-ai-agentic-context-topology-entries
      agent-affinities: agentic-ai-lab-ai-agentic-context-agent-affinities
      governance-conflicts: agentic-ai-lab-ai-agentic-context-governance-conflicts
      org-element-graph: agentic-ai-lab-ai-agentic-context-org-element-graph
      org-element->gql-query: agentic-ai-lab-ai-agentic-context-org-element->gql-query
      org-elements-select: agentic-ai-lab-ai-agentic-context-org-elements-select
      org-graph-hop-reachable: agentic-ai-lab-ai-agentic-context-org-graph-hop-reachable
      org-graph-scc-zero?: agentic-ai-lab-ai-agentic-context-org-graph-scc-zero?
      org-graph-add-certified-edge: agentic-ai-lab-ai-agentic-context-org-graph-add-certified-edge
      ready-task-slices: agentic-ai-lab-ai-agentic-context-ready-task-slices
      babel-upsert-results: agentic-ai-lab-ai-agentic-context-babel-upsert-results
      checklist-set: agentic-ai-lab-ai-agentic-context-checklist-set
      headline-set-todo: agentic-ai-lab-ai-agentic-context-headline-set-todo
      fission-subtree: agentic-ai-lab-ai-agentic-context-fission-subtree
      org-facet-spec-prototype: AiAgenticContextOrgFacetSpec.
      default-org-facet-specs: DefaultOrgFacetSpecs
      (make-org-facet-spec)
      (make-progressive-disclosure-bundle)
      (extract-disclosure-graph-from-solution)
      progressive-rule-config-prototype: AiAgenticContextProgressiveRuleConfig.
      parse-rule-overrides: agentic-ai-lab-ai-agentic-context-parse-rule-overrides
      ascent-disclosure-graph: agentic-ai-lab-ai-agentic-context-ascent-disclosure-graph
      render-progressive-org: agentic-ai-lab-ai-agentic-context-render-progressive-org
      ast-auto-repair: agentic-ai-lab-ai-agentic-context-ast-auto-repair
      repair-org: agentic-ai-lab-ai-agentic-context-repair-org
      endorse-org-trigger-proposal: agentic-ai-lab-ai-agentic-context-endorse-org-trigger-proposal
      subtree-proposal-prototype: AiAgenticContextSubtreeProposal.
      org-subtree-digest: agentic-ai-lab-ai-agentic-context-org-subtree-digest
      subtree-mediation-init: agentic-ai-lab-ai-agentic-context-subtree-mediation-init
      subtree-issue-token: agentic-ai-lab-ai-agentic-context-subtree-issue-token
      subtree-commit: agentic-ai-lab-ai-agentic-context-subtree-commit
      endorsement-receipt: agentic-ai-lab-ai-agentic-context-endorsement-receipt
      admit-trust-promotion: agentic-ai-lab-ai-agentic-context-admit-trust-promotion
      restriction-envelope: agentic-ai-lab-ai-agentic-context-restriction-envelope
      restriction-meet: agentic-ai-lab-ai-agentic-context-restriction-meet
      handoff-assess: agentic-ai-lab-ai-agentic-context-handoff-assess
      kv-prefix-admit: agentic-ai-lab-ai-agentic-context-kv-prefix-admit
      kv-structural-admit: agentic-ai-lab-ai-agentic-context-kv-structural-admit
      declassification-cert: agentic-ai-lab-ai-agentic-context-declassification-cert
      admit-declassification: agentic-ai-lab-ai-agentic-context-admit-declassification
      project-epistemic: agentic-ai-lab-ai-agentic-context-project-epistemic
      admit-security-branch: agentic-ai-lab-ai-agentic-context-admit-security-branch
      admit-consolidation: agentic-ai-lab-ai-agentic-context-admit-consolidation
      quotient-survives?: agentic-ai-lab-ai-agentic-context-quotient-survives?
      join-provider-receipts: agentic-ai-lab-ai-agentic-context-join-provider-receipts
      memory-candidate: agentic-ai-lab-ai-agentic-context-memory-candidate
      admit-memory-promotion: agentic-ai-lab-ai-agentic-context-admit-memory-promotion
      recall-memories: agentic-ai-lab-ai-agentic-context-recall-memories
      serialize-two-zone-prompt: agentic-ai-lab-ai-agentic-context-serialize-two-zone-prompt
      admit-confined-detour-return: agentic-ai-lab-ai-agentic-context-admit-confined-detour-return
      causal-counterfactual-audit: agentic-ai-lab-ai-agentic-context-causal-counterfactual-audit
      evaluate-stall-advisory: agentic-ai-lab-ai-agentic-context-evaluate-stall-advisory
      verify-tool-schema-pin: agentic-ai-lab-ai-agentic-context-verify-tool-schema-pin
      admit-mcp-tool-registration: agentic-ai-lab-ai-agentic-context-admit-mcp-tool-registration
      admit-camel-sensitive-sink: agentic-ai-lab-ai-agentic-context-admit-camel-sensitive-sink
      audit-tool-metadata-decision-dependence: agentic-ai-lab-ai-agentic-context-audit-tool-metadata-decision-dependence
      replay-audit-capsule: agentic-ai-lab-ai-agentic-context-replay-audit-capsule
      kv-buffer-block: agentic-ai-lab-ai-agentic-context-kv-buffer-block
      org-extract-c4-blocks: agentic-ai-lab-ai-agentic-context-org-extract-c4-blocks
      kv-buffer-create: agentic-ai-lab-ai-agentic-context-kv-buffer-create
      kv-buffer-sync: agentic-ai-lab-ai-agentic-context-kv-buffer-sync
      kv-buffer-audit-rerank: agentic-ai-lab-ai-agentic-context-kv-buffer-audit-rerank
      assemble-governed-turn: agentic-ai-lab-ai-agentic-context-assemble-governed-turn))
