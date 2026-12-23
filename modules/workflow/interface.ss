;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Public workflow module interface.
(import (only-in :clan/poo/object .def .o)
        "types.ss" "objects.ss" "func.ss" "config.ss" "flows-alignment-specs.ss")
(export Workflow
        (import: "types.ss")
        (import: "objects.ss")
        (import: "func.ss")
        (import: "config.ss")
        (import: "flows-alignment-specs.ss"))

(.def Workflow
  identity: 'workflow
  tags: '(workflow orchestration)
  core: (.o scope-contract: WorkflowScope
            exports: (.o library: 'tao3k/agentic-ai-lab/modules/workflow/interface
                         contracts: (.o LoopSpec: LoopSpecContract
                                        StageSpec: StageSpecContract
                                        ScenarioSpec: ScenarioSpecContract
                                        ScenarioScope: ScenarioScopeContract)
                         alignment-schema: agentic-ai-lab-funflow-tutorial-alignment-schema
                         alignment-spec: agentic-ai-lab-funflow-tutorial-alignment-spec
                         alignment-spec?: agentic-ai-lab-funflow-tutorial-alignment-spec?
                         alignment-specs: agentic-ai-lab-funflow-tutorial-alignment-specs
                         alignment-gate-proofs: agentic-ai-lab-funflow-tutorial-alignment-gate-proofs
                         alignment-gate-ids: agentic-ai-lab-funflow-tutorial-alignment-gate-ids))
  features: (.o))
