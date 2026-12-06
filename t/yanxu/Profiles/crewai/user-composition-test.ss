;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;;
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Scenario: user-interface CrewAI-style composition instance.

(import (only-in :tao3k/yuanxu/observability/testing-case yuanxu-test-case)
        (only-in :clan/poo/object .all-slots/sort .def .get .ref)
        (only-in :std/test check-equal? test-suite)
        (only-in :clan/poo/type element?)
        (only-in :tao3k/agentic-ai-lab/modules/workflow/types ScenarioSpecContract)
        (only-in :tao3k/agentic-ai-lab/init tao3k/agentic-ai-lab.init.exports))

(.def (crewai-composition @ [(.get tao3k/agentic-ai-lab.init.exports scenarios crewai)])
  profiles: (.get tao3k/agentic-ai-lab.init.exports Profiles crewai defaults))

(export crewai-user-composition-test)

(def crewai-user-composition-test
 (test-suite "crewai user composition"
  (yuanxu-test-case "crewai declares one reusable production json-proto scenario"
    (let* ((stage-space (.ref crewai-composition 'stages))
           (stage (.ref stage-space 'production))
           (profiles-obj (.ref crewai-composition 'profiles))
           (loop-value (.ref stage 'loop)))
      (check-equal? (element? ScenarioSpecContract crewai-composition) #t)
      (check-equal? (.ref crewai-composition 'name) 'crewai-scenario)
      (check-equal? (.all-slots/sort stage-space) '(production))
      (check-equal? (.all-slots/sort profiles-obj)
                    '(agent
                      crew
                      flow-persist
                      flow-router
                      flow-state
                      guardrail
                      hierarchical-process
                      human-input
                      knowledge
                      memory
                      observability
                      planning
                      runtime-handoff
                      sequential-process
                      task))
      (check-equal? (.ref stage 'graph) 'crewai-flow-graph)
      (check-equal? (.ref loop-value 'fuel) 6)
      (check-equal? (.ref loop-value 'exit) 'final-output)
      (check-equal? (.all-slots/sort (.ref stage 'proofs))
                    '(agent-tool-scope-contained
                      checkpoint-before-resume
                      crew-members-declared
                      guardrail-before-downstream-task
                      handoff-after-proof-gate
                      human-review-before-final-output
                      knowledge-sources-declared
                      memory-scope-contained
                      planning-before-task-dispatch
                      router-targets-declared
                      task-dependencies-closed
                      task-order-respects-dependencies
                      trace-covers-agent-task-flow))
      (check-equal? (.ref stage 'handoff) 'marlin-control-plane)))))
