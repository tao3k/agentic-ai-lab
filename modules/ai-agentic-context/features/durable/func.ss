;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Boundary: pure Context `+durable` bridge functions.

(import (only-in :clan/poo/object .o .ref object?)
        (only-in "../../org-contract/elements.ss" context-org-source)
        (only-in "../../funs-org-elements-gql.ss"
                 agentic-ai-lab-ai-agentic-context-org-element-graph)
        (only-in "../../funs-org-progressive-rules.ss"
                 agentic-ai-lab-ai-agentic-context-parse-rule-overrides
                 agentic-ai-lab-ai-agentic-context-ascent-disclosure-graph)
        (only-in "../../../durable/work.ss" work-effective-rules opt-ref)
        (only-in "./org-adapter.ss" org-work-orchestration-plan))

(export context-durable-effective-rules
        context-durable-orchestration-plan
        make-context-durable-refinement)

(def (context-durable-effective-rules node org-source-text)
  (let ((overrides (if (and (string? org-source-text) (> (string-length org-source-text) 0))
                     (agentic-ai-lab-ai-agentic-context-parse-rule-overrides org-source-text)
                     #f)))
    (work-effective-rules node overrides)))

(def (context-durable-orchestration-plan task org-source-text journal-state)
  (let* ((overrides (if (and (string? org-source-text) (> (string-length org-source-text) 0))
                      (agentic-ai-lab-ai-agentic-context-parse-rule-overrides org-source-text)
                      #f))
         (plan (org-work-orchestration-plan task org-source-text journal-state
                                            rule-overrides: overrides))
         (dag-proj (.ref plan 'dag-projection))
         (task-id (.ref plan 'task-id))
         (progressive
          (if (and (string? org-source-text) (> (string-length org-source-text) 0))
            (with-catch
              (lambda (err)
                (.o kind: 'context.durable.disclosure-error.v1
                    task-id: (.ref plan 'task-id)
                    error: (with-output-to-string (lambda () (display-exception err)))
                    action-authority?: #f))
              (lambda ()
                (let* ((src-cut-obj (context-org-source (or (opt-ref task 'org-path task-id) task-id)
                                                        1
                                                        org-source-text
                                                        #t))
                       (elem-graph (agentic-ai-lab-ai-agentic-context-org-element-graph
                                    task-id (list src-cut-obj))))
                  (agentic-ai-lab-ai-agentic-context-ascent-disclosure-graph
                   elem-graph
                   (.o focus-property-ids: (list (.ref dag-proj 'root-id))
                       drill-downs: (opt-ref journal-state 'drill-downs '()))))))
            #f)))
    (.o (:: @ plan)
        bind-these: #f
        disclosure-graph: progressive)))

(def (make-context-durable-refinement exports)
  (lambda (inherited)
    (using (inherited :~ object?)
      (.o (:: self inherited)
          durable: exports))))
