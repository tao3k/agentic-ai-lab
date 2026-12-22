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
def_live_receipt cyclicSubgraphCondensation "cyclic-subgraph-condensation" sources: ["modules/graph-engine/cyclic-subgraph.ss" @@ "2367a01d35a75d596d5b8827ddc2ed28"] spec: ("packages/proofs/lean-poo/AgenticAILabTemporalPooProof/TruthMaintenance.lean" @@ "179fb40c04ba371e04dc3c6e6b0d55a5") oracle: ("t/yanxu/modules/graph-engine/cyclic-subgraph-test.ss" @@ "e4431a90f0cf0f979c0454350537b817") digest: "1e6a1d10ff55d517c84fb898e8cf8afc" probes: [conformanceProbe "cyclic-subgraph-condensation:itf-conformance", faultKillProbe "cyclic-subgraph-condensation:non-vacuity-fault-kill"]
def_live_receipt epistemicGraphLoopAndCeilings "epistemic-graph-loop-and-ceilings" sources: ["modules/graph-engine/epistemic-metrics.ss" @@ "283cf956ff8e40ceb34eb589b59639bd", "modules/graph-engine/epistemic-graph-loop.ss" @@ "7805e45b91622f8e6b63faed8ec95c09"] spec: ("packages/proofs/lean-poo/EpistemicGraphLoopAndCeilings.lean" @@ "65ad9e147df44b257509d6652c4493c2") oracle: ("t/yanxu/modules/graph-engine/epistemic-metrics-and-loop-pbt-test.ss" @@ "49020d1406b89e5f33123ab46497fb55") digest: "e6dac45b8dba9d6ec20a7ddbebc36dea" probes: [conformanceProbe "epistemic-graph-loop-and-ceilings:itf-conformance", faultKillProbe "epistemic-graph-loop-and-ceilings:non-vacuity-fault-kill"]

def allLiveSubjects : List CodeSubject :=
  [ cyclicSubgraphCondensationSubject, epistemicGraphLoopAndCeilingsSubject ]

def allLiveEntries : List CodeBoundEntry :=
  [ cyclicSubgraphCondensationEntry, epistemicGraphLoopAndCeilingsEntry ]

theorem all_live_subjects_bound :
    allLiveSubjects.all CodeSubject.boundToRealCode = true :=
  list_all_cons_true cyclicSubgraphCondensation_subject_bound (list_all_cons_true epistemicGraphLoopAndCeilings_subject_bound (list_all_nil_true))

theorem all_live_entries_admitted :
    allLiveEntries.all CodeBoundEntry.admitted = true :=
  list_all_cons_true cyclicSubgraphCondensation_entry_admitted (list_all_cons_true epistemicGraphLoopAndCeilings_entry_admitted (list_all_nil_true))

end AgenticAILab.LiveRefutationReceipts
