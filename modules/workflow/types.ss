;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Boundary: Workflow Yuanxu module scope type and declarative Scenario JSON contracts.
(import (only-in :clan/poo/object .cc .ref .slot? object?)
        (only-in :clan/poo/type define-type Type. Record MonomorphicObject Bool Symbol)
        (only-in :clan/poo/number UInt))
(export WorkflowScope
        LoopSpecContract
        StageSpecContract
        ScenarioSpecContract
        ScenarioScopeContract)

(define-type (WorkflowScope @ Type.)
  identity: 'workflow/scope
  .element?: (lambda (value)
               (and (object? value)
                    (.slot? value 'library)
                    (eq? (.ref value 'library) 'tao3k/agentic-ai-lab/modules/workflow/interface))))

(def LoopSpecContract
  (Record fuel: (list UInt)
          exit: (list Symbol)))

(def StageSpecContract
  (Record graph: (list Symbol)
          loop: (list LoopSpecContract)
          proofs: (list (MonomorphicObject Bool))
          handoff: (list Symbol optional: #t)))

(def ScenarioSpecContract
  (Record name: (list Symbol)
          identity: (list Symbol)
          stages: (list (MonomorphicObject StageSpecContract))))

(def ScenarioScopeContract
  (.cc ScenarioSpecContract identity: 'workflow/scenario-scope))
