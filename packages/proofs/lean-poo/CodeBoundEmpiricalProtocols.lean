-- SPDX-FileCopyrightText: 2026 tao3k team and Contributors
-- SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later
--
-- Code-Bound Empirical Contract & Protocol Suite for `tao3k/agentic-ai-lab`
-- (`packages/proofs/lean-poo/CodeBoundEmpiricalProtocols.lean`).
--
-- Powered by `LeanPoo.Object.CodeContractSyntax` (`def_code_protocol_suite`)
-- and machine-emitted `AgenticAILab.LiveRefutationReceipts` (verified strictly
-- against real disk source digests and live source-mutation kills by
-- `leanpoo-verify`).

import LeanPoo.Object.CodeContractSyntax
import LiveRefutationReceipts
import EpistemicGraphLoopAndCeilings

namespace AgenticAILab.CodeBoundEmpiricalProtocols

open LeanPoo.Functional.EmpiricalRefutation
open LeanPoo.Functional.ObjectContract
open LeanPoo.Object
open LeanPoo.Object.CodeContractSyntax
open LeanPoo.Proof
open AgenticAILab.LiveRefutationReceipts
open AgenticAILab.GraphEngine.EpistemicLoopAndCeilings

@[instance_reducible] def graphEngineCeilingBaseSpec : Protocol (List BoundReading) Bool where
  inv bs := allBoundsAdmissible bs = true
  authorized _ _ := True
  transition _ _ bs' := allBoundsAdmissible bs' = true
  step_sound _ _ _ _ _ hTr := hTr

def_code_protocol_suite (List BoundReading, Bool)
  default_protocol: graphEngineCeilingBaseSpec {
  bind: cyclicSubgraphCondensationProtocol   entry: cyclicSubgraphCondensationEntry
  bind: epistemicGraphLoopAndCeilingsProtocol entry: epistemicGraphLoopAndCeilingsEntry
}

end AgenticAILab.CodeBoundEmpiricalProtocols
