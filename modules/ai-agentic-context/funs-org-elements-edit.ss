;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later
;;; Parser-verified Org structural updaters (`org-babel`, checklists, TODO state,
;;; and subtree fission) delegating directly to `:orgize/languages/org/modules/org-edit/func`.
(import (only-in :clan/poo/object .o .ref)
        (only-in :std/list/list find)
        (only-in :tao3k/yuanxu/graph/types
                 yuanxu-graph-nodes yuanxu-graph-node-payload)
        (only-in :tao3k/agentic-ai-lab/modules/query/semantic/org-native-scan
                 org-validate-parse!)
        (only-in :orgize/languages/org/modules/org-edit/func
                 org-apply-edit org-extract-subtree
                 org-edit-set-todo org-edit-set-checkbox
                 org-edit-upsert-babel-results)
        "funs-org-elements-projection.ss"
        "funs-org-elements-gql.ss")
(export agentic-ai-lab-ai-agentic-context-babel-upsert-results
        agentic-ai-lab-ai-agentic-context-checklist-set
        agentic-ai-lab-ai-agentic-context-headline-set-todo
        agentic-ai-lab-ai-agentic-context-fission-subtree)

(def (agentic-ai-lab-ai-agentic-context-babel-upsert-results
      source-text block-name body-text (thinking-text #f))
  (org-apply-edit
   source-text
   (org-edit-upsert-babel-results block-name body-text thinking-text: thinking-text)))

(def (agentic-ai-lab-ai-agentic-context-checklist-set
      source-text headline-property-id item-index checked?)
  (unless (and (string? headline-property-id)
               (not (string-empty? headline-property-id)))
    (error "Invalid Org checklist update inputs"))
  (org-apply-edit
   source-text
   (org-edit-set-checkbox headline-property-id item-index checked?)))

(def (agentic-ai-lab-ai-agentic-context-headline-set-todo
      source-text headline-property-id new-keyword)
  (unless (and (string? headline-property-id)
               (not (string-empty? headline-property-id)))
    (error "Invalid headline TODO state update inputs"))
  (org-apply-edit
   source-text
   (org-edit-set-todo headline-property-id new-keyword)))

(def (agentic-ai-lab-ai-agentic-context-fission-subtree
      scratch-cut target-org-text target-property-id
      (origin-module "context.org-babel-fission"))
  (unless (and (org-source-cut? scratch-cut)
               (string? target-org-text)
               (string? target-property-id) (not (string-empty? target-property-id))
               (string? origin-module) (not (string-empty? origin-module)))
    (error "Invalid Org subtree fission inputs"))
  (let* ((eg (agentic-ai-lab-ai-agentic-context-org-element-graph
              'fission-inspect (list scratch-cut) #t))
         (nodes (map yuanxu-graph-node-payload (yuanxu-graph-nodes (.ref eg 'graph))))
         (target-h
          (find (lambda (n)
                  (and (eq? (.ref n 'label) 'OrgHeadline)
                       (equal? (.ref n 'propertyId) target-property-id)))
                nodes)))
    (unless target-h
      (error "Subtree ID not found in scratch Org source" target-property-id))
    (let (streaming-block
          (find (lambda (n)
                  (and (eq? (.ref n 'label) 'OrgSrcBlock)
                       (equal? (.ref n 'headlineId) (.ref target-h 'identity))
                       (string-ci=? (.ref n 'language) "llm")
                       (not (.ref n 'hasResults))))
                nodes))
      (when streaming-block
        (error "Refusing mid-stream Org subtree fission: unevaluated llm block"
               (.ref streaming-block 'blockName))))
    (let-values
        (((scratchOrg promotedSubtree)
          (org-extract-subtree
           (.ref scratch-cut 'source)
           target-property-id
           extra-properties: (list (cons "CONTEXT_ORIGIN_MODULE" origin-module)
                                   (cons "CONTEXT_ORIGIN_SOURCE" (.ref scratch-cut 'identity))
                                   (cons "CONTEXT_ORIGIN_ID" target-property-id)
                                   (cons "CONTEXT_ORIGIN_GENERATION"
                                         (number->string (.ref scratch-cut 'generation))))
           preserve-existing?: #t)))
      (let* ((sep (if (or (string-empty? target-org-text)
                          (char=? (string-ref target-org-text (- (string-length target-org-text) 1)) #\newline))
                    "\n" "\n\n"))
             (targetOrg (string-append target-org-text sep promotedSubtree))
             (kind 'agentic-ai-lab.ai-agentic-context.org-fission-result.v1)
             (promotedPropertyId (string-copy target-property-id))
             (originSource (string-copy (.ref scratch-cut 'identity)))
             (originGeneration (.ref scratch-cut 'generation))
             (action-authorized? #f))
        (org-validate-parse! targetOrg)
        (.o kind promotedPropertyId originSource originGeneration
            scratchOrg targetOrg promotedSubtree action-authorized?)))))
