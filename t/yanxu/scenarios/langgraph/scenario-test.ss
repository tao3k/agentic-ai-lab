;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later
(import (only-in :std/test test-suite check-equal?)
        (only-in :clan/poo/object .get .ref)
        (only-in :clan/poo/type element?)
        (only-in :tao3k/yuanxu/observability/testing-case yuanxu-test-case)
        (only-in :tao3k/agentic-ai-lab/modules/workflow/types ScenarioSpecContract)
        (only-in :tao3k/agentic-ai-lab/init tao3k/agentic-ai-lab.init.exports))

(export langgraph-scenario-test)

(def langgraph-scenario-test
  (test-suite "langgraph Yuanxu json-proto scenario module"
    (yuanxu-test-case "publishes contract-validated scenario via Yuanxu config role-prelude"
      (def spec (.get tao3k/agentic-ai-lab.init.exports scenarios langgraph))
      (check-equal? (element? ScenarioSpecContract spec) #t)
      (check-equal? (.ref spec 'name) 'langgraph-scenario))))
