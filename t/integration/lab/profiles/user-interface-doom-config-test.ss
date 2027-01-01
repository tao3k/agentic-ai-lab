(import (only-in :tao3k/agentic-ai-lab/init tao3k/agentic-ai-lab.init.exports)
        (only-in :clan/poo/object .get))
;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;;
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

(import (only-in :tao3k/yuanxu/observability/testing-case yuanxu-test-case)
        (only-in :clan/poo/object .all-slots/sort .ref)
        (only-in :std/test check-equal? test-suite)
        (only-in :clan/poo/type element?)
        (only-in :tao3k/agentic-ai-lab/modules/workflow/types ScenarioSpecContract)

        :tao3k/yuanxu/module-system/source/collection
        (only-in :tao3k/agentic-ai-lab/modules/module-authoring/module-source-collection make-agentic-ai-lab-contribution-module-load-path agentic-ai-lab-default-module-load-path agentic-ai-lab-maintained-module-source)
        (only-in :tao3k/yuanxu/module-system/source/objects
                 yuanxu-module-source-ref-value)
        :tao3k/agentic-ai-lab/user-interface/config)

(def (langchain-defaults) (.get tao3k/agentic-ai-lab.init.exports Profiles langchain defaults))
(def (langchain-scenario) (.get tao3k/agentic-ai-lab.init.exports scenarios langchain))
(def (tool-calling-agent-loop-scenario)
  (.get tao3k/agentic-ai-lab.init.exports scenarios tool-calling-agent-loop))

(export user-interface-doom-config-test)

(def user-interface-doom-config-test
  (test-suite
   "Doom-style User Interface roots"
   (yuanxu-test-case
    "config directly composes reusable Profiles across three stages via json-proto"
    (check-equal?
     (element? ScenarioSpecContract default-agent-control-plane) #t)
    (check-equal?
     (.ref default-agent-control-plane 'name)
     'default-agent-control-plane)
    (check-equal?
     (length (.all-slots/sort (.ref default-agent-control-plane 'control))) 7)
    (check-equal?
     (length (.all-slots/sort (.ref default-agent-control-plane 'tools))) 11)
    (check-equal?
     (.all-slots/sort
      (.ref default-agent-control-plane 'stages))
     '(development production staging)))
   (yuanxu-test-case
    "Profile and Scenario libraries retain explicit import paths"
    (check-equal? (.ref (.ref (langchain-defaults) 'memory) 'name)
                  'langchain-stateless-memory)
    (check-equal? (element? ScenarioSpecContract (langchain-scenario)) #t)
    (check-equal? (element? ScenarioSpecContract (tool-calling-agent-loop-scenario))
                  #t))
   (yuanxu-test-case
    "custom modules expose one admitted interface entry"
    (let* ((collection
            (make-yuanxu-module-source-collection
             'user-custom 'user "user-interface" "custom"))
           (sources (yuanxu-module-source-collection-interfaces collection)))
      (check-equal? (map yuanxu-module-source-ref-value sources)
                    (list (path-expand "user-interface/custom/my-module/interface.ss")))))))
