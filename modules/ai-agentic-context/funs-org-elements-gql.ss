;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later
;;; Org Elements -> ISO GQL expression compiler and ready-task slice resolver
;;; (pure read-only projection; structural Org-Edit updaters live in `funs-org-elements-edit.ss`).
(import (only-in :clan/poo/object .o .ref .slot? object?)
        (only-in :std/list/list every find filter-map append-map)
        (only-in :std/string/misc string-trim string-prefix? string-contains)
        (only-in :tao3k/yuanxu/graph/types
                 yuanxu-graph yuanxu-graph-edge
                 yuanxu-graph-edges yuanxu-graph-edge-from yuanxu-graph-edge-to
                 yuanxu-graph-edge-kind yuanxu-graph-nodes yuanxu-graph-node-id
                 yuanxu-graph-node-payload)
        (only-in :tao3k/agentic-ai-lab/modules/query/prototypes
                 AgenticAILabQueryElementSpace.
                 AgenticAILabGqlQueryProgram.
                 GraphSyntaxNode. GraphSyntaxStep. GraphSyntaxPath.
                 GraphSyntaxEquals. GraphSyntaxLiteral. GraphSyntaxProperty.
                 GraphSyntaxProjection.)
        (only-in :tao3k/agentic-ai-lab/modules/query/languages
                 AgenticAILabQuery.
                 AgenticAILabSchemeGqlQueryLanguage.)
        (only-in :tao3k/agentic-ai-lab/modules/query/func
                 agentic-ai-lab-query-result-contract)
        (only-in :tao3k/agentic-ai-lab/modules/query/gql agentic-ai-lab-query->gql)
        (only-in :tao3k/agentic-ai-lab/modules/query/scheme-graph
                 agentic-ai-lab-query-select-scheme-graph
                 agentic-ai-lab-query-scheme-graph-payload-index)
        "types.ss" "prototypes.ss" "funs-scope.ss" "funs-org-properties.ss"
        "funs-org-elements-projection.ss")
(export agentic-ai-lab-ai-agentic-context-org-element-graph
        agentic-ai-lab-ai-agentic-context-org-element->gql-query
        agentic-ai-lab-ai-agentic-context-org-elements-select
        agentic-ai-lab-ai-agentic-context-ready-task-slices
        agentic-ai-lab-ai-agentic-context-org-graph-hop-reachable
        agentic-ai-lab-ai-agentic-context-org-graph-scc-zero?
        agentic-ai-lab-ai-agentic-context-org-graph-add-certified-edge)

(def digest agentic-ai-lab-ai-agentic-context-digest)

(def (gql-node binding label)
  (using ((binding : :symbol) (label : :symbol))
    (.o (:: @ GraphSyntaxNode.) binding label)))

(def (gql-path start-binding start-label steps)
  (using ((start-binding : :symbol) (start-label : :symbol) (steps : :list))
    (let ((start (gql-node start-binding start-label))
        (next (foldr (lambda (step next)
                       (with ([relation binding label] step)
                         (let (target (gql-node binding label))
                           (.o (:: @ GraphSyntaxStep.) relation target next))))
                     #f steps)))
    (.o (:: @ GraphSyntaxPath.) start next))))

(def (gql-literal val)
  (let ((literal-kind (cond ((string? val) 'string)
                            ((exact-integer? val) 'integer)
                            ((boolean? val) 'boolean)
                            ((symbol? val) 'symbol)
                            (else (error "Unsupported GQL literal value" val))))
        (value (if (string? val) (string-copy val) val)))
    (.o (:: @ GraphSyntaxLiteral.) literal-kind value)))

(def (gql-equals binding property val)
  (using ((binding : :symbol) (property : :symbol))
    (let ((left (.o (:: @ GraphSyntaxProperty.) binding property))
        (right (gql-literal val)))
    (.o (:: @ GraphSyntaxEquals.) left right))))

(def (gql-projections pairs)
  (using (pairs : :list)
    (foldr (lambda (pair next)
           (let* ((binding (car pair))
                  (property (cdr pair))
                  (expression (.o (:: @ GraphSyntaxProperty.) binding property)))
             (.o (:: @ GraphSyntaxProjection.) expression next)))
         #f pairs)))

(def (make-element-gql-query elem-graph identity fields bound match where project)
  (using ((elem-graph :~ object?) (identity : :symbol) (fields : :list) (bound : :fixnum))
    (let ((version "1")
        (semantic-revision (.ref elem-graph 'semantic-revision))
        (element-space-identity (.ref elem-graph 'identity))
        (selected-element-identities (.ref elem-graph 'element-identities))
        (language AgenticAILabSchemeGqlQueryLanguage.)
        (result-bound bound)
        (completeness-requirement (if (.ref elem-graph 'complete?) 'complete 'partial-allowed))
        (result-contract (agentic-ai-lab-query-result-contract identity 'relation-row fields bound))
        (program (.o (:: @ AgenticAILabGqlQueryProgram.) identity match where project)))
    (.o (:: @ AgenticAILabQuery.)
        identity version semantic-revision element-space-identity
        selected-element-identities language result-bound
        completeness-requirement result-contract program))))


;;; ---------------------------------------------------------------------------
;;; Pillar 2: Native Org Elements -> GQL Expression Compiler & Executor
;;; ---------------------------------------------------------------------------

(def (org-element-kind->gql-spec kind-str)
  (let (k (string-downcase (if (symbol? kind-str) (symbol->string kind-str) kind-str)))
    (cond
     ((or (equal? k "headline") (equal? k "inlinetask") (equal? k "section"))
      (values 'h 'OrgHeadline
              '((h . identity) (h . sourceId) (h . propertyId) (h . title)
                (h . todoKeyword) (h . todoType) (h . priority)
                (h . scheduledEpoch) (h . byteStart) (h . byteEnd))))
     ((or (equal? k "item") (equal? k "checklist-item") (equal? k "list-item"))
      (values 'i 'OrgListItem
              '((i . identity) (i . sourceId) (i . headlinePropertyId)
                (i . checkbox) (i . checkboxState) (i . itemText)
                (i . byteStart) (i . byteEnd))))
     ((or (equal? k "src-block") (equal? k "babel-block"))
      (values 'b 'OrgSrcBlock
              '((b . identity) (b . sourceId) (b . headlinePropertyId)
                (b . blockName) (b . language) (b . model) (b . thinking)
                (b . hasResults) (b . byteStart) (b . byteEnd))))
     ((or (equal? k "drawer") (equal? k "special-block"))
      (values 'd 'OrgDrawer
              '((d . identity) (d . sourceId) (d . headlinePropertyId)
                (d . drawerName) (d . drawerKind) (d . bodyText)
                (d . byteStart) (d . byteEnd))))
     ((or (equal? k "link") (equal? k "attachment-link"))
      (values 'l 'OrgLink
              '((l . identity) (l . sourceId) (l . headlinePropertyId)
                (l . protocol) (l . targetPath) (l . imageLink)
                (l . attachDir) (l . byteStart) (l . byteEnd))))
     ((or (equal? k "org-data") (equal? k "org-source") (equal? k "document"))
      (values 's 'OrgSource
              '((s . identity) (s . sourceId) (s . projectId) (s . worktreeId)
                (s . rootAnchorId) (s . lineCount) (s . byteSize))))
     (else (error "Unsupported Org Element kind for GQL compilation" kind-str)))))

(def (org-element-field->gql-property label field-raw)
  (using (label : :symbol)
    (let (f (if (symbol? field-raw) (symbol->string field-raw) field-raw))
    (cond
     ((or (equal? f "todo-type") (equal? f "todoType")) 'todoType)
     ((or (equal? f "todo-keyword") (equal? f "todoKeyword") (equal? f "todo")) 'todoKeyword)
     ((or (equal? f "source-title") (equal? f "sourceTitle")) 'sourceTitle)
     ((equal? f "title") 'title)
     ((equal? f "priority") 'priority)
     ((equal? f "level") 'level)
     ((or (equal? f "property:ID") (equal? f "id") (equal? f "property-id") (equal? f "propertyId")) 'propertyId)
     ((or (equal? f "source-id") (equal? f "sourceId")) 'sourceId)
     ((or (equal? f "tags") (equal? f "tags-csv") (equal? f "tagsCsv")) 'tagsCsv)
     ((or (equal? f "has-attach-tag") (equal? f "hasAttachTag")) 'hasAttachTag)
     ((or (equal? f "property:DIR") (equal? f "attach-dir") (equal? f "attachDir")) 'attachDir)
     ((or (equal? f "scheduled") (equal? f "scheduled-raw") (equal? f "scheduledRaw")) 'scheduledRaw)
     ((or (equal? f "deadline") (equal? f "deadline-raw") (equal? f "deadlineRaw")) 'deadlineRaw)
     ((or (equal? f "cookie") (equal? f "cookie-value") (equal? f "cookieValue")) 'cookieValue)
     ((or (equal? f "property:AGENT_ID") (equal? f "agent-id") (equal? f "ownerAgentId")) 'ownerAgentId)
     ((or (equal? f "property:REVIEWER_AGENT_ID") (equal? f "reviewer-agent-id") (equal? f "reviewerAgentId")) 'reviewerAgentId)
     ((or (equal? f "property:AGENT_TIER") (equal? f "property:MODEL_TIER")
          (equal? f "agent-tier") (equal? f "agentTier")) 'agentTier)
     ((or (equal? f "property:TASK_ID") (equal? f "task-id") (equal? f "taskId")) 'taskId)
     ((or (equal? f "property:ARCH_COMPONENT") (equal? f "arch-component") (equal? f "componentId")) 'componentId)
     ((or (equal? f "property:ACTIVE_DEFEATERS") (equal? f "active-defeaters") (equal? f "activeDefeaters")) 'activeDefeaters)
     ((or (equal? f "property:OBLIGATION_KIND") (equal? f "obligation-kind") (equal? f "obligationKind")) 'obligationKind)
     ((or (equal? f "property:REQUIRED_EVIDENCE") (equal? f "required-evidence") (equal? f "requiredEvidenceCsv")) 'requiredEvidenceCsv)
     ((or (equal? f "property:MIN_TRUST_ROLE") (equal? f "min-trust-role") (equal? f "minTrustRole")) 'minTrustRole)
     ((or (equal? f "property:DISCLOSURE_FLOOR") (equal? f "disclosure-floor") (equal? f "disclosureFloorRaw")) 'disclosureFloorRaw)
     ((or (equal? f "property:DEPENDS_ON") (equal? f "depends-on") (equal? f "dependsOnCsv")) 'dependsOnCsv)
     ((or (equal? f "property:AFTER") (equal? f "after") (equal? f "afterCsv")) 'afterCsv)
     ((or (equal? f "property:RESONATED_WITH") (equal? f "resonated-with") (equal? f "resonatedWithCsv")) 'resonatedWithCsv)
     ((or (equal? f "property:ANSWERS") (equal? f "answers") (equal? f "answersCsv")) 'answersCsv)
     ((or (equal? f "property:FOLLOWS") (equal? f "follows") (equal? f "followsCsv")) 'followsCsv)
     ((or (equal? f "property:SUPPORTS") (equal? f "supports") (equal? f "supportsCsv")) 'supportsCsv)
     ((or (equal? f "property:PREMISE_IDS") (equal? f "premise-ids") (equal? f "premiseIdsCsv")) 'premiseIdsCsv)
     ((or (equal? f "property:CONTRADICTING_EVIDENCE") (equal? f "contradicting-evidence") (equal? f "contradictingEvidenceCsv")) 'contradictingEvidenceCsv)
     ((or (equal? f "property:RULE_FACET") (equal? f "rule-facet") (equal? f "ruleFacet")) 'ruleFacet)
     ((or (equal? f "property:RULE_SIGNALS") (equal? f "rule-signals") (equal? f "ruleSignalsCsv")) 'ruleSignalsCsv)
     ((or (equal? f "property:RULE_IMPLIES") (equal? f "rule-implies") (equal? f "ruleImpliesCsv")) 'ruleImpliesCsv)
     ((or (equal? f "property:CONTRACT_REF") (equal? f "contract-ref") (equal? f "contractRef")) 'contractRef)
     ((or (equal? f "property:CONTEXT_ORIGIN_MODULE") (equal? f "origin-module") (equal? f "originModule")) 'originModule)
     ((or (equal? f "property:CONTEXT_ORIGIN_SOURCE") (equal? f "origin-source") (equal? f "originSource")) 'originSource)
     ((or (equal? f "property:CONTEXT_ORIGIN_ID") (equal? f "origin-id") (equal? f "originId")) 'originId)
     ((equal? f "checkbox") 'checkbox)
     ((or (equal? f "checkbox-state") (equal? f "checkboxState")) 'checkboxState)
     ((equal? f "bullet") 'bullet)
     ((or (equal? f "item-text") (equal? f "itemText")) 'itemText)
     ((or (equal? f "block-name") (equal? f "blockName")) 'blockName)
     ((equal? f "language") 'language)
     ((equal? f "model") 'model)
     ((equal? f "thinking") 'thinking)
     ((or (equal? f "results-mode") (equal? f "resultsMode") (equal? f "results")) 'resultsMode)
     ((equal? f "tier") 'tier)
     ((or (equal? f "raw-body") (equal? f "rawBody") (equal? f "body")) 'rawBody)
     ((or (equal? f "has-results") (equal? f "hasResults")) 'hasResults)
     ((equal? f "name")
      (if (eq? label 'OrgSrcBlock) 'blockName 'drawerName))
     ((or (equal? f "drawer-name") (equal? f "drawerName")) 'drawerName)
     ((or (equal? f "drawer-kind") (equal? f "drawerKind")) 'drawerKind)
     ((equal? f "protocol") 'protocol)
     ((or (equal? f "link-kind") (equal? f "linkKind")) 'linkKind)
     ((or (equal? f "path") (equal? f "raw-path") (equal? f "rawPath")) 'rawPath)
     ((or (equal? f "target-path") (equal? f "targetPath")) 'targetPath)
     ((or (equal? f "image-link") (equal? f "imageLink")) 'imageLink)
     (else (error "Unsupported Org Element field for GQL mapping" label field-raw))))))

(def (normalize-clause-value prop val)
  (using (prop : :symbol)
    (if (eq? prop 'checkbox)
    (let-values (((cb _raw _state) (normalize-checkbox val))) cb)
    val)))

(def (parse-sexp-predicate-groups expr label)
  (using (label : :symbol)
    (match expr
    (['property field val]
     (let (prop (org-element-field->gql-property label field))
       (list (list (list prop 'exact (normalize-clause-value prop val))))))
    (['property-contains field val]
     (let (prop (org-element-field->gql-property label field))
       (list (list (list prop 'contains val)))))
    (['all-of . subs]
     (unless (pair? subs) (error "all-of requires at least one clause"))
     (foldl (lambda (sub groups)
              (let (rhs (parse-sexp-predicate-groups sub label))
                (append-map (lambda (g) (map (lambda (r) (append g r)) rhs)) groups)))
            (list '()) subs))
    (['any-of . subs]
     (unless (pair? subs) (error "any-of requires at least one clause"))
     (append-map (cut parse-sexp-predicate-groups <> label) subs))
    (_ (error "Invalid Org Element S-expression clause" expr)))))

(def (poo-element-query? v) => :boolean
  (if (and (object? v) (.slot? v 'node-kind) (.slot? v 'groups))
    #t
    #f))

(def (relation-clause->step-spec cl label step-idx)
  (let ((mk-bind (lambda (base)
                   (if (= step-idx 0) base
                     (string->symbol (string-append (symbol->string base) (number->string step-idx)))))))
    (match cl
      (['depends-on _target-sym]
       (unless (eq? label 'OrgHeadline) (error "depends-on relation requires headline Org Element"))
       (list 'DEPENDS_ON (mk-bind 'dep) 'OrgHeadline))
      (['resonated-with _target-sym]
       (unless (eq? label 'OrgHeadline) (error "resonated-with relation requires headline Org Element"))
       (list 'RESONATED_WITH (mk-bind 'res) 'OrgHeadline))
      (['answers _target-sym]
       (unless (eq? label 'OrgHeadline) (error "answers relation requires headline Org Element"))
       (list 'ANSWERS (mk-bind 'ans) 'OrgHeadline))
      (['follows _target-sym]
       (unless (eq? label 'OrgHeadline) (error "follows relation requires headline Org Element"))
       (list 'FOLLOWS (mk-bind 'nxt) 'OrgHeadline))
      (['supports _target-sym]
       (unless (eq? label 'OrgHeadline) (error "supports relation requires headline Org Element"))
       (list 'SUPPORTS (mk-bind 'sup) 'OrgHeadline))
      (['evolved-from _origin-sym]
       (unless (eq? label 'OrgHeadline) (error "evolved-from relation requires headline Org Element"))
       (list 'EVOLVED_FROM (mk-bind 'orig) 'OrgHeadline))
      (['produces-results _drawer-sym]
       (unless (eq? label 'OrgSrcBlock) (error "produces-results relation requires src-block Org Element"))
       (list 'PRODUCES_RESULTS (mk-bind 'dr) 'OrgDrawer))
      (_ (error "Unsupported relation clause in Org Element selector" cl)))))

(def (normalize-selector selector)
  (cond
   ((poo-element-query? selector)
    (let-values (((binding label default-proj)
                  (org-element-kind->gql-spec (.ref selector 'node-kind))))
      (let* ((rel (and (.slot? selector 'relation) (.ref selector 'relation)))
             (target (and (.slot? selector 'target) (.ref selector 'target)))
             (groups
              (map (lambda (grp)
                     (map (lambda (cl)
                            (let ((prop (org-element-field->gql-property label (.ref cl 'name)))
                                  (m (.ref cl 'match))
                                  (v (.ref cl 'value)))
                              (list prop m (normalize-clause-value prop v))))
                          grp))
                   (.ref selector 'groups))))
        (if (and (memq rel '(child-of descendant-of)) (equal? target "headline"))
          (let (edge (case label
                       ((OrgListItem) 'HAS_ITEM)
                       ((OrgSrcBlock) 'HAS_SRC_BLOCK)
                       ((OrgDrawer) 'HAS_DRAWER)
                       ((OrgLink) 'HAS_LINK)
                       ((OrgHeadline) 'PARENT_OF)
                       (else (error "Unsupported child-of relation for Org Element" label))))
            (values 'p 'OrgHeadline (list (list edge binding label))
                    binding label
                    (append '((p . propertyId) (p . title))
                            (filter (lambda (pr) (not (eq? (cdr pr) 'headlinePropertyId)))
                                    default-proj))
                    groups))
          (values binding label '() binding label default-proj groups)))))
   ((and (pair? selector) (eq? (car selector) 'org-elements) (pair? (cdr selector)))
    (let-values (((binding label default-proj)
                  (org-element-kind->gql-spec (cadr selector))))
      (let loop ((clauses (cddr selector))
                 (rels-rev '())
                 (groups (list '())))
        (if (null? clauses)
          (let ((rels (reverse rels-rev)))
            (cond
             ((null? rels) (values binding label '() binding label default-proj groups))
             ((and (= (length rels) 1) (eq? (caar rels) 'child-of))
              (let ((parent-sym (cadar rels)))
                (if (memq parent-sym '(org-data document source))
                  (let (edge (case label
                               ((OrgHeadline) 'HAS_HEADLINE)
                               ((OrgSrcBlock) 'HAS_SRC_BLOCK)
                               ((OrgLink) 'HAS_LINK)
                               (else (error "Unsupported source child-of relation" label))))
                    (values 's 'OrgSource (list (list edge binding label))
                            binding label (cons '(s . sourceId) default-proj) groups))
                  (let ((pbind (if (eq? binding 'h) 'ph 'h))
                        (edge (case label
                                ((OrgListItem) 'HAS_ITEM)
                                ((OrgSrcBlock) 'HAS_SRC_BLOCK)
                                ((OrgDrawer) 'HAS_DRAWER)
                                ((OrgLink) 'HAS_LINK)
                                ((OrgHeadline) 'PARENT_OF)
                                (else (error "Unsupported headline child-of relation" label)))))
                    (values pbind 'OrgHeadline (list (list edge binding label))
                            binding label
                            (append (list (cons pbind 'propertyId) (cons pbind 'title))
                                    (filter (lambda (pr) (not (eq? (cdr pr) 'headlinePropertyId)))
                                            default-proj))
                            groups)))))
             ((= (length rels) 1)
              (let* ((st (relation-clause->step-spec (car rels) label 0))
                     (edge (car st)) (tb (cadr st)) (tlbl (caddr st))
                     (proj (case edge
                             ((DEPENDS_ON)
                              '((h . identity) (h . sourceId) (h . propertyId) (h . title)
                                (h . todoKeyword) (h . todoType)
                                (dep . propertyId) (dep . title) (dep . todoType)
                                (h . byteStart) (h . byteEnd)))
                             ((EVOLVED_FROM)
                              '((h . identity) (h . sourceId) (h . propertyId) (h . title)
                                (h . originModule) (orig . sourceId) (orig . propertyId) (orig . title)
                                (h . byteStart) (h . byteEnd)))
                             ((PRODUCES_RESULTS)
                              '((b . identity) (b . sourceId) (b . blockName) (b . language)
                                (b . model) (dr . drawerName) (dr . bodyText)
                                (b . byteStart) (dr . byteEnd)))
                             (else
                              (list '(h . identity) '(h . sourceId) '(h . propertyId) '(h . title)
                                    (cons tb 'identity) (cons tb 'propertyId) (cons tb 'title)
                                    '(h . byteStart) '(h . byteEnd))))))
                (values binding label (list (list edge tb tlbl)) binding label proj groups)))
             (else
              ;; Multi-hop relational GQL chain: `(depends-on headline) (supports headline) ...`
              (let* ((steps (let lp ((rs rels) (idx 0) (cur-lbl label) (acc '()))
                              (if (null? rs) (reverse acc)
                                (let ((st (relation-clause->step-spec (car rs) cur-lbl idx)))
                                  (lp (cdr rs) (+ idx 1) (caddr st) (cons st acc))))))
                     (last-b (cadr (car (reverse steps))))
                     (proj (list (cons binding 'identity) (cons binding 'sourceId)
                                 (cons binding 'propertyId) (cons binding 'title)
                                 (cons last-b 'identity) (cons last-b 'propertyId)
                                 (cons last-b 'title) (cons binding 'byteStart) (cons binding 'byteEnd))))
                (values binding label steps binding label proj groups)))))
          (let (cl (car clauses))
            (if (and (pair? cl)
                     (memq (car cl) '(child-of depends-on evolved-from produces-results
                                      resonated-with answers follows supports)))
              (loop (cdr clauses) (cons cl rels-rev) groups)
              (let (rhs (parse-sexp-predicate-groups cl label))
                (loop (cdr clauses) rels-rev
                      (append-map (lambda (g) (map (lambda (r) (append g r)) rhs))
                                  groups)))))))))
   (else (error "Expected Orgize OrgElementQuery or `(org-elements ...)` S-expression" selector))))

;; Bounded revision-keyed compiled GQL plan cache (Theorem 30: referential transparency).
(def *org-element-gql-plan-cache* (make-hash-table))
(def +org-element-gql-plan-cache-max+ 128)

(def (agentic-ai-lab-ai-agentic-context-org-element->gql-query
      elem-graph selector (query-id 'org-elements-gql) (bound 128))
  (unless (and (agentic-ai-lab-ai-agentic-context-org-element-graph-shape? elem-graph)
               (symbol? query-id) (exact-integer? bound) (>= bound 1))
    (error "Invalid Org Element -> GQL compilation inputs"))
  (let* ((cacheable? (pair? selector))
         (ckey (and cacheable? (list (.ref elem-graph 'semantic-revision) selector query-id bound)))
         (cached (and ckey (hash-get *org-element-gql-plan-cache* ckey))))
    (or cached
        (let-values (((start-bind start-label steps target-bind _target-label proj-pairs groups)
                      (normalize-selector selector)))
          (let* ((single-group? (= (length groups) 1))
                 (all-exact (if single-group?
                              (filter (lambda (cl) (eq? (cadr cl) 'exact)) (car groups))
                              '()))
                 (primary-exact (and (pair? all-exact) (car all-exact)))
                 (extra-exact (if (pair? all-exact)
                                (map (lambda (cl) (list target-bind (car cl) (caddr cl)))
                                     (cdr all-exact))
                                '()))
                 (where-ast
                  (and primary-exact
                       (gql-equals target-bind (car primary-exact) (caddr primary-exact))))
                 (residual-groups
                  (if primary-exact
                    (let (rest (filter (lambda (cl) (not (eq? (cadr cl) 'exact))) (car groups)))
                      (if (null? rest) '() (list rest)))
                    (if (equal? groups (list '())) '() groups)))
                 (field-names
                  (let loop ((ps proj-pairs) (seen '()) (out '()))
                    (if (null? ps) (reverse out)
                      (let* ((p (car ps))
                             (base (cdr p))
                             (fname (if (memq base seen)
                                      (string->symbol (string-append (symbol->string (car p)) "_"
                                                                     (symbol->string base)))
                                      base)))
                        (loop (cdr ps) (cons fname seen) (cons fname out))))))
                 (query
                  (make-element-gql-query
                   elem-graph query-id field-names bound
                   (gql-path start-bind start-label steps)
                   where-ast
                   (gql-projections proj-pairs)))
                 (gql (agentic-ai-lab-query->gql query))
                 (kind 'agentic-ai-lab.ai-agentic-context.org-element-gql-plan.v1)
                 (target-binding target-bind)
                 (target-index
                  (let loop ((ps proj-pairs) (idx 0))
                    (cond
                     ((null? ps) #f)
                     ((and (eq? (caar ps) target-bind) (eq? (cdar ps) 'identity)) idx)
                     (else (loop (cdr ps) (+ idx 1))))))
                 (plan (.o kind query gql target-binding target-index residual-groups extra-exact)))
            (when ckey
              (when (>= (hash-length *org-element-gql-plan-cache*) +org-element-gql-plan-cache-max+)
                (hash-clear! *org-element-gql-plan-cache*))
              (hash-put! *org-element-gql-plan-cache* ckey plan))
            plan)))))

(def (node-matches-residual-groups? node residual-groups)
  (using (residual-groups : :list)
    (if (or (null? residual-groups)
          (and (object? node)
               (ormap
                (lambda (grp)
                  (every
                   (lambda (cl)
                     (with ([prop matcher expected] cl)
                       (and (.slot? node prop)
                            (let (actual (.ref node prop))
                              (case matcher
                                ((exact) (equal? actual expected))
                                ((contains) (and (string? actual) (string? expected)
                                                 (and (string-contains actual expected) #t)))
                                (else #f))))))
                   grp))
                residual-groups)))
    #t #f)))

(def (agentic-ai-lab-ai-agentic-context-org-elements-select
      elem-graph selector (query-id 'org-elements-gql) (bound 128))
  (let* ((plan (agentic-ai-lab-ai-agentic-context-org-element->gql-query
                elem-graph selector query-id bound))
         (query (.ref plan 'query))
         (gql (.ref plan 'gql))
         (residuals (.ref plan 'residual-groups))
         (extra-exact (if (.slot? plan 'extra-exact) (.ref plan 'extra-exact) '()))
         (t-idx (.ref plan 'target-index))
         (pfilt (and (pair? residuals)
                     (lambda (row idx-ht)
                       (and t-idx (< t-idx (length row))
                            (node-matches-residual-groups?
                             (hash-get idx-ht (list-ref row t-idx))
                             residuals)))))
         (selection (agentic-ai-lab-query-select-scheme-graph
                     query (.ref elem-graph 'element-space) (.ref elem-graph 'graph)
                     post-filter: pfilt extra-where-exact: extra-exact))
         (rows (.ref selection 'rows))
         (payload-by-id (and t-idx (pair? rows)
                             (agentic-ai-lab-query-scheme-graph-payload-index
                              (.ref elem-graph 'element-space) (.ref elem-graph 'graph))))
         (nodes (if payload-by-id
                  (filter-map (lambda (row)
                                (and (< t-idx (length row))
                                     (hash-get payload-by-id (list-ref row t-idx))))
                              rows)
                  '()))
         (kind 'agentic-ai-lab.ai-agentic-context.org-elements-selection.v1)
         (action-authorized? #f))
    (.o kind plan query gql selection rows nodes action-authorized?)))

;;; ---------------------------------------------------------------------------
;;; Pillar 3: Ready-Task Context Slice Resolver
;;; ---------------------------------------------------------------------------

(def (priority-rank prio)
  (using (prio : :string)
    (cond
   ((equal? prio "A") 0)
   ((equal? prio "B") 1)
   ((equal? prio "C") 2)
   ((string-empty? prio) 9)
   (else 5))))

(def (slice-node-bytes source-bytes-tbl node)
  (let ((bytes (hash-get source-bytes-tbl (.ref node 'sourceId))))
    (if bytes
      (utf8-slice bytes (.ref node 'byteStart) (.ref node 'byteEnd))
      "")))

(def (agentic-ai-lab-ai-agentic-context-ready-task-slices
      elem-graph (tier-filter #f))
  (unless (and (agentic-ai-lab-ai-agentic-context-org-element-graph-shape? elem-graph)
               (or (not tier-filter) (string? tier-filter)))
    (error "Invalid ready-task slice inputs"))
  (let* ((todo-sel
          (agentic-ai-lab-ai-agentic-context-org-elements-select
           elem-graph
           (if tier-filter
             `(org-elements headline (all-of (property todo-type "todo")
                                             (property agent-tier ,tier-filter)))
             '(org-elements headline (property todo-type "todo")))
           'context-ready-todo-headlines 256))
         (graph (.ref elem-graph 'graph))
         (source-map (.ref elem-graph 'source-texts))
         (source-bytes-tbl (make-hash-table))
         (payloads (make-hash-table))
         (deps-out-rev (make-hash-table))
         (items-out-rev (make-hash-table))
         (links-out-rev (make-hash-table))
         (deps-out (make-hash-table))
         (items-out (make-hash-table))
         (links-out (make-hash-table)))
    (for-each (lambda (pr) (hash-put! source-bytes-tbl (car pr) (string->utf8 (cdr pr))))
              source-map)
    (for-each (lambda (n) (hash-put! payloads (yuanxu-graph-node-id n) (yuanxu-graph-node-payload n)))
              (yuanxu-graph-nodes graph))
    (for-each
     (lambda (e)
       (let ((from (yuanxu-graph-edge-from e))
             (to (yuanxu-graph-edge-to e))
             (k (yuanxu-graph-edge-kind e)))
         (case k
           ((DEPENDS_ON)
            (hash-put! deps-out-rev from (cons to (or (hash-get deps-out-rev from) '()))))
           ((HAS_ITEM)
            (hash-put! items-out-rev from (cons to (or (hash-get items-out-rev from) '()))))
           ((HAS_LINK)
            (hash-put! links-out-rev from (cons to (or (hash-get links-out-rev from) '())))))))
     (yuanxu-graph-edges graph))
    (hash-for-each (lambda (k v) (hash-put! deps-out k (reverse v))) deps-out-rev)
    (hash-for-each (lambda (k v) (hash-put! items-out k (reverse v))) items-out-rev)
    (hash-for-each (lambda (k v) (hash-put! links-out k (reverse v))) links-out-rev)
    (let* ((candidates (.ref todo-sel 'nodes))
           (ready-slices
            (filter-map
             (lambda (h)
               (let* ((hid (.ref h 'identity))
                      (dep-ids (or (hash-get deps-out hid) '()))
                      (dep-nodes (filter-map (cut hash-get payloads <>) dep-ids))
                      (blocked?
                       (ormap (lambda (dn) (equal? (.ref dn 'todoType) "todo")) dep-nodes)))
                 (and (not blocked?)
                      (let* ((item-nodes (filter-map (cut hash-get payloads <>)
                                                     (or (hash-get items-out hid) '())))
                             (uncheckedItems
                              (map (lambda (it) (.ref it 'itemText))
                                   (filter (lambda (it) (equal? (.ref it 'checkboxState) "unchecked"))
                                           item-nodes)))
                             (all-scoped-nodes (cons h dep-nodes))
                             (attachments
                              (append-map
                               (lambda (sn)
                                 (filter-map
                                  (lambda (lid)
                                    (let (ln (hash-get payloads lid))
                                      (and ln (equal? (.ref ln 'protocol) "attachment")
                                           (let ((sourceId (.ref ln 'sourceId))
                                                 (headlinePropertyId (.ref ln 'headlinePropertyId))
                                                 (attachDir (.ref ln 'attachDir))
                                                 (targetPath (.ref ln 'targetPath))
                                                 (imageLink (.ref ln 'imageLink)))
                                             (.o sourceId headlinePropertyId attachDir targetPath imageLink)))))
                                  (or (hash-get links-out (.ref sn 'identity)) '())))
                               all-scoped-nodes))
                             (dependencySlices
                              (map (lambda (dn)
                                     (let ((sourceId (.ref dn 'sourceId))
                                           (propertyId (.ref dn 'propertyId))
                                           (title (.ref dn 'title))
                                           (todoType (.ref dn 'todoType))
                                           (orgSlice (slice-node-bytes source-bytes-tbl dn)))
                                       (.o sourceId propertyId title todoType orgSlice)))
                                   dep-nodes))
                             (headlineIdentity hid)
                             (sourceId (.ref h 'sourceId))
                             (propertyId (.ref h 'propertyId))
                             (title (.ref h 'title))
                             (todoKeyword (.ref h 'todoKeyword))
                             (priority (.ref h 'priority))
                             (scheduledEpoch (.ref h 'scheduledEpoch))
                             (ownerAgentId (.ref h 'ownerAgentId))
                             (agentTier (.ref h 'agentTier))
                             (taskId (.ref h 'taskId))
                             (taskOrgSlice (slice-node-bytes source-bytes-tbl h)))
                        (.o headlineIdentity sourceId propertyId title todoKeyword
                            priority scheduledEpoch ownerAgentId agentTier taskId
                            taskOrgSlice uncheckedItems dependencySlices attachments)))))
             candidates))
           (slices
            (list-sort
             (lambda (a b)
               (let ((pa (priority-rank (.ref a 'priority)))
                     (pb (priority-rank (.ref b 'priority))))
                 (if (not (= pa pb)) (< pa pb)
                   (let ((sa (if (< (.ref a 'scheduledEpoch) 0) 999999999999 (.ref a 'scheduledEpoch)))
                         (sb (if (< (.ref b 'scheduledEpoch) 0) 999999999999 (.ref b 'scheduledEpoch))))
                     (if (not (= sa sb)) (< sa sb)
                       (string<? (.ref a 'headlineIdentity) (.ref b 'headlineIdentity)))))))
             ready-slices))
           (kind 'agentic-ai-lab.ai-agentic-context.ready-task-slices.v1)
           (gql (.ref todo-sel 'gql))
           (action-authorized? #f))
      (.o kind gql slices action-authorized?))))

;;; ---------------------------------------------------------------------------
;;; Pillar 4: Pure Functional Symbolic Graph Jump & Certified SCC=0 Edge Gate
;;; ---------------------------------------------------------------------------

(def (org-graph-index-nodes graph)
  (let ((by-id (make-hash-table))
        (by-prop (make-hash-table)))
    (for-each
     (lambda (n)
       (let* ((nid (yuanxu-graph-node-id n))
              (payload (yuanxu-graph-node-payload n))
              (pid (and (object? payload) (.slot? payload 'propertyId) (.ref payload 'propertyId))))
         (hash-put! by-id nid n)
         (when (and (string? pid) (not (string-empty? pid)) (not (hash-get by-prop pid)))
           (hash-put! by-prop pid nid))))
     (yuanxu-graph-nodes graph))
    (values by-id by-prop)))

(def (org-graph-resolve-node-id by-id by-prop ref)
  (and (string? ref)
       (cond
         ((hash-get by-id ref) ref)
         ((hash-get by-prop ref) => values)
         (else #f))))

(def (org-graph-edge-matches-filter? edge allowed-relations)
  (let ((k (yuanxu-graph-edge-kind edge)))
    (cond
      ((or (eq? allowed-relations '*) (null? allowed-relations)) #t)
      ((symbol? allowed-relations) (eq? k allowed-relations))
      ((list? allowed-relations) (and (memq k allowed-relations) #t))
      (else #f))))

;;; Bounded multi-hop symbolic traversal over an `AiAgenticContextOrgElementGraph.`.
;;; Seeds may be either full node identities or Org `:ID:` property anchors.
(def (agentic-ai-lab-ai-agentic-context-org-graph-hop-reachable
      elem-graph seed-ids (allowed-relations '*) (max-hops 2))
  (unless (and (agentic-ai-lab-ai-agentic-context-org-element-graph-shape? elem-graph)
               (list? seed-ids)
               (exact-integer? max-hops) (>= max-hops 0))
    (error "Invalid Org graph hop traversal inputs"))
  (let* ((graph (.ref elem-graph 'graph))
         (edges (yuanxu-graph-edges graph))
         (adj (make-hash-table))
         (visited (make-hash-table)))
    (for-each
     (lambda (e)
       (when (org-graph-edge-matches-filter? e allowed-relations)
         (let ((u (yuanxu-graph-edge-from e)))
           (hash-put! adj u (cons (yuanxu-graph-edge-to e) (or (hash-get adj u) '()))))))
     edges)
    (let-values (((by-id by-prop) (org-graph-index-nodes graph)))
      (let ((start-frontier
             (filter-map (lambda (s) (org-graph-resolve-node-id by-id by-prop s))
                         seed-ids)))
        (let loop ((frontier start-frontier) (hop 0))
          (for-each (lambda (id) (hash-put! visited id #t)) frontier)
          (if (or (null? frontier) (>= hop max-hops))
            (list-sort string<? (hash-keys visited))
            (let ((next-f '()))
              (for-each
               (lambda (u)
                 (for-each
                  (lambda (v)
                    (when (and (hash-get by-id v) (not (hash-get visited v)))
                      (hash-put! visited v #t)
                      (set! next-f (cons v next-f))))
                  (or (hash-get adj u) '())))
               frontier)
              (loop next-f (+ hop 1)))))))))

;;; Deterministic 3-color DFS acyclicity verifier (`SCC = 0`) over `elem-graph`.
(def (agentic-ai-lab-ai-agentic-context-org-graph-scc-zero?
      elem-graph (allowed-relations '*))
  (unless (agentic-ai-lab-ai-agentic-context-org-element-graph-shape? elem-graph)
    (error "Expected AiAgenticContextOrgElementGraph for SCC=0 check"))
  (let* ((graph (.ref elem-graph 'graph))
         (nodes (yuanxu-graph-nodes graph))
         (edges (yuanxu-graph-edges graph))
         (adj (make-hash-table))
         (color (make-hash-table))) ;; 0=unvisited, 1=visiting, 2=done
    (for-each (lambda (n) (hash-put! adj (yuanxu-graph-node-id n) '())) nodes)
    (for-each
     (lambda (e)
       (when (org-graph-edge-matches-filter? e allowed-relations)
         (let ((u (yuanxu-graph-edge-from e))
               (v (yuanxu-graph-edge-to e)))
           (when (and (hash-key? adj u) (hash-key? adj v))
             (hash-put! adj u (cons v (hash-get adj u)))))))
     edges)
    (letrec ((dfs
              (lambda (u)
                (hash-put! color u 1)
                (let loop ((nbrs (or (hash-get adj u) '())))
                  (cond
                    ((null? nbrs)
                     (hash-put! color u 2)
                     #t)
                    (else
                     (let* ((v (car nbrs))
                            (c (or (hash-get color v) 0)))
                       (cond
                         ((= c 1) #f)
                         ((= c 2) (loop (cdr nbrs)))
                         ((dfs v) (loop (cdr nbrs)))
                         (else #f)))))))))
      (every (lambda (n)
               (let ((id (yuanxu-graph-node-id n)))
                 (or (= (or (hash-get color id) 0) 2)
                     (dfs id))))
             nodes))))

;;; Pure functional fail-closed certified edge admission on `AiAgenticContextOrgElementGraph.`:
;;; verifies existential endpoints (rejects hallucinated IDs), rejects self-loops
;;; and cycle-introducing edges (`SCC = 0`), and returns an immutable updated graph.
(def (agentic-ai-lab-ai-agentic-context-org-graph-add-certified-edge
      elem-graph from-ref to-ref edge-kind)
  (unless (and (agentic-ai-lab-ai-agentic-context-org-element-graph-shape? elem-graph)
               (string? from-ref) (string? to-ref) (symbol? edge-kind))
    (error "Invalid certified Org graph edge inputs"))
  (let* ((graph (.ref elem-graph 'graph))
         (edges (yuanxu-graph-edges graph))
         (kind 'agentic-ai-lab.ai-agentic-context.org-graph-edge-decision.v1))
    (let-values (((by-id by-prop) (org-graph-index-nodes graph)))
      (let ((from-id (org-graph-resolve-node-id by-id by-prop from-ref))
            (to-id (org-graph-resolve-node-id by-id by-prop to-ref)))
        (cond
          ((or (not from-id) (not to-id))
           (.o kind admitted?: #f reason: 'hallucinated-node-id-rejected
               from-id to-id edge-kind graph: elem-graph action-authorized?: #f))
          ((equal? from-id to-id)
           (.o kind admitted?: #f reason: 'scc-cycle-rejected
               from-id to-id edge-kind graph: elem-graph action-authorized?: #f))
          ((find (lambda (e)
                   (and (equal? (yuanxu-graph-edge-from e) from-id)
                        (equal? (yuanxu-graph-edge-to e) to-id)
                        (eq? (yuanxu-graph-edge-kind e) edge-kind)))
                 edges)
           (.o kind admitted?: #t reason: 'edge-already-present
               from-id to-id edge-kind graph: elem-graph action-authorized?: #f))
          (else
           ;; Fail closed if `to-id` already reaches `from-id` (would create a cycle / SCC > 0).
           (let ((reachable-from-to
                  (agentic-ai-lab-ai-agentic-context-org-graph-hop-reachable
                    elem-graph (list to-id) '* (length (yuanxu-graph-nodes graph)))))
             (if (member from-id reachable-from-to)
               (.o kind admitted?: #f reason: 'scc-cycle-rejected
                   from-id to-id edge-kind graph: elem-graph action-authorized?: #f)
               (let* ((new-edges (append edges (list (yuanxu-graph-edge from-id to-id edge-kind))))
                      (id (.ref elem-graph 'identity))
                      (new-graph (yuanxu-graph id (yuanxu-graph-nodes graph) new-edges))
                      (source-digests (.ref elem-graph 'source-digests))
                      (element-identities (.ref elem-graph 'element-identities))
                      (complete? (.ref elem-graph 'complete?))
                      (new-rev (digest (list 'context-org-element-graph.v1 id source-digests
                                             element-identities
                                             (map (lambda (e)
                                                    (list (yuanxu-graph-edge-from e)
                                                          (yuanxu-graph-edge-to e)
                                                          (yuanxu-graph-edge-kind e)))
                                                  new-edges))))
                      (new-space (.o (:: @ AgenticAILabQueryElementSpace.)
                                     identity: id
                                     semantic-revision: new-rev
                                     element-identities
                                     complete?))
                      (updated (.o (:: @ AiAgenticContextOrgElementGraph.)
                                   identity: id
                                   semantic-revision: new-rev
                                   element-space: new-space
                                   graph: new-graph
                                   source-digests
                                   source-texts: (.ref elem-graph 'source-texts)
                                   progressive-rule-bodies: (.ref elem-graph 'progressive-rule-bodies)
                                   element-identities
                                   complete?)))
                 (.o kind admitted?: #t reason: 'edge-admitted
                     from-id to-id edge-kind graph: updated action-authorized?: #f))))))))))
