-- SPDX-FileCopyrightText: 2026 tao3k team and Contributors
-- SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later
--
-- Machine-generated live real-code refutation receipts.
-- Regenerate via `leanpoo-verify --refute-suite ... --emit-receipts ...`.

import LeanPoo.Functional.EmpiricalRefutation
import LeanPoo.Object.CodeBoundModule
import LeanPoo.Object.CodeContractSyntax

namespace AgenticAILab.LiveRefutationReceipts

open LeanPoo.Functional.EmpiricalRefutation
open LeanPoo.Object
open LeanPoo.Object.CodeContractSyntax
def_live_receipt contextDelta "context-delta" sources: ["modules/ai-agentic-context/funs-delta.ss" @@ "a950ee42a913a366df39804101fed039"] spec: ("packages/proofs/lean-poo/ContextDelta.lean" @@ "71b242ce3edf18305742370cae3ba315") oracle: ("t/yanxu/modules/ai-agentic-context/ai-agentic-context-delta-test.ss" @@ "0ede461b4588d0b0354bbc9760a75036") digest: "e2314ed7b271c88483bf6c910cda3716" probes: [conformanceProbe "context-delta:itf-conformance", faultKillProbe "context-delta:non-vacuity-fault-kill"]
def_live_receipt contextKvGqlNoRerank "context-kv-gql-no-rerank" sources: ["modules/ai-agentic-context/funs-kv-buffer.ss" @@ "dbb1ecfe21739e45fbfe182c4d473bf4", "modules/query/scheme-graph.ss" @@ "2785d5f6e23b62295ea7eca6c825ee06", "modules/ai-agentic-context/funs-org-elements-gql.ss" @@ "ae30b3fea3a4954c9d6ded23c2803985", "modules/ai-agentic-context/funs-org-graph-ops.ss" @@ "209bb41fa1bbdc530b2cab7c95942666", "modules/graph-engine/epistemic-turn-observer.ss" @@ "6f85c12e2e348c64fecd3494d75a95cb"] spec: ("packages/proofs/lean-poo/EpistemicLoop/ContextKvGqlNoRerank.lean" @@ "077c6398f99686e3d6b12dda51643930") oracle: ("t/yanxu/modules/ai-agentic-context/context-kv-gql-no-rerank-comprehensive-test.ss" @@ "c71b8e45acd03ad00544809fc2f3c2c5") digest: "97ca569d8e55e68617ef38db4f4efc1e" probes: [conformanceProbe "context-kv-gql-no-rerank:itf-conformance", faultKillProbe "context-kv-gql-no-rerank:non-vacuity-fault-kill"]
def_live_receipt contextTemporalPolicy "context-temporal-policy" sources: ["modules/ai-agentic-context/funs-temporal.ss" @@ "8cc4284612976807a383f617218095bb"] spec: ("packages/proofs/lean-poo/ContextTemporalPolicy.lean" @@ "d43fa1b73bb1d8949aae87c0d8dd78f6") oracle: ("t/yanxu/modules/ai-agentic-context/ai-agentic-context-temporal-test.ss" @@ "669b042581ddfd9280bed3a837e852b0") digest: "b9922f5a5025aab23ca50c4c0c8b1ae3" probes: [conformanceProbe "context-temporal-policy:itf-conformance", faultKillProbe "context-temporal-policy:non-vacuity-fault-kill"]
def_live_receipt orgAnchor "org-anchor" sources: ["modules/ai-agentic-context/funs-anchors.ss" @@ "f4217713b21a3b87180ed254fff63b6e"] spec: ("packages/proofs/lean-poo/OrgAnchor.lean" @@ "86e4ddf42ff65f4c021db4cab92a4533") oracle: ("t/yanxu/modules/ai-agentic-context/ai-agentic-context-org-anchors-test.ss" @@ "e5cafd0664be2da8d36d24340cb779da") digest: "1eacdd210dbc62c1ffc9c9089abcd4af" probes: [conformanceProbe "org-anchor:itf-conformance", faultKillProbe "org-anchor:non-vacuity-fault-kill"]
def_live_receipt cyclicSubgraphCondensation "cyclic-subgraph-condensation" sources: ["modules/graph-engine/cyclic-subgraph.ss" @@ "2367a01d35a75d596d5b8827ddc2ed28"] spec: ("packages/proofs/lean-poo/AgenticAILabTemporalPooProof/TruthMaintenance.lean" @@ "179fb40c04ba371e04dc3c6e6b0d55a5") oracle: ("t/yanxu/modules/graph-engine/cyclic-subgraph-test.ss" @@ "e4431a90f0cf0f979c0454350537b817") digest: "1e6a1d10ff55d517c84fb898e8cf8afc" probes: [conformanceProbe "cyclic-subgraph-condensation:itf-conformance", faultKillProbe "cyclic-subgraph-condensation:non-vacuity-fault-kill"]
def_live_receipt epistemicGraphLoopAndCeilings "epistemic-graph-loop-and-ceilings" sources: ["modules/graph-engine/epistemic-metrics.ss" @@ "447344ba935a6b5912d8cb27893f83db", "modules/graph-engine/epistemic-halt-calculus.ss" @@ "c0a354ad1ecce1fec3ba7e93ae1d79dc", "modules/graph-engine/epistemic-graph-loop.ss" @@ "ede7e666e580f4d8756cd9e238cf2cbf", "modules/graph-engine/epistemic-stratum-context.ss" @@ "bd8e30ac120f5056a5d0ad56f297c229"] spec: ("packages/proofs/lean-poo/EpistemicGraphLoopAndCeilings.lean" @@ "28c745f47447c8d2791fffd43818b3b8") oracle: ("t/yanxu/modules/graph-engine/epistemic-metrics-and-loop-pbt-test.ss" @@ "b200684730c24ab0e3f5874a9761fa5d") digest: "a271bde3246c30898582244bcceac75d" probes: [conformanceProbe "epistemic-graph-loop-and-ceilings:itf-conformance", faultKillProbe "epistemic-graph-loop-and-ceilings:non-vacuity-fault-kill"]

def allLiveSubjects : List CodeSubject :=
  [ contextDeltaSubject, contextKvGqlNoRerankSubject, contextTemporalPolicySubject, orgAnchorSubject, cyclicSubgraphCondensationSubject, epistemicGraphLoopAndCeilingsSubject ]

def allLiveEntries : List CodeBoundEntry :=
  [ contextDeltaEntry, contextKvGqlNoRerankEntry, contextTemporalPolicyEntry, orgAnchorEntry, cyclicSubgraphCondensationEntry, epistemicGraphLoopAndCeilingsEntry ]

theorem all_live_subjects_bound :
    allLiveSubjects.all CodeSubject.boundToRealCode = true :=
  list_all_cons_true contextDelta_subject_bound (list_all_cons_true contextKvGqlNoRerank_subject_bound (list_all_cons_true contextTemporalPolicy_subject_bound (list_all_cons_true orgAnchor_subject_bound (list_all_cons_true cyclicSubgraphCondensation_subject_bound (list_all_cons_true epistemicGraphLoopAndCeilings_subject_bound (list_all_nil_true))))))

theorem all_live_entries_admitted :
    allLiveEntries.all CodeBoundEntry.admitted = true :=
  list_all_cons_true contextDelta_entry_admitted (list_all_cons_true contextKvGqlNoRerank_entry_admitted (list_all_cons_true contextTemporalPolicy_entry_admitted (list_all_cons_true orgAnchor_entry_admitted (list_all_cons_true cyclicSubgraphCondensation_entry_admitted (list_all_cons_true epistemicGraphLoopAndCeilings_entry_admitted (list_all_nil_true))))))

end AgenticAILab.LiveRefutationReceipts
