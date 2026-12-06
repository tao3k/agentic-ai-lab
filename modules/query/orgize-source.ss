;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; One document-local, read-only Query over source-derived Orgize Elements.
;;; A host must supply and recheck current source bytes; this value does not
;;; grant file, WorkTree, Session, temporal, or effect authority.
(import (only-in :clan/poo/object .o .ref .slot? object? object<-alist)
        (only-in :clan/poo/type validate)
        (only-in :tao3k/agentic-ai-lab/modules/query/semantic/org-native-projection-scan
                 org-scan-headline-elements)
        (only-in "prototypes.ss"
                 AgenticAILabGqlQueryProgram.
                 GraphSyntaxPath. GraphSyntaxNode. GraphSyntaxEquals.
                 GraphSyntaxProperty. GraphSyntaxLiteral. GraphSyntaxProjection.)
        (only-in "languages.ss"
                 AgenticAILabQuery. AgenticAILabSchemeGqlQueryLanguage.)
        (only-in "func.ss"
                 agentic-ai-lab-query-element-space
                 agentic-ai-lab-query-result-contract)
        (only-in "types.ss" AgenticAILabQuery)
        (only-in "func.ss" agentic-ai-lab-query-admit)
        (only-in "gql.ss" agentic-ai-lab-query->gql)
        (only-in "scheme-select.ss" agentic-ai-lab-query-select-scheme-nodes)
        (only-in "results/func.ss"
                 agentic-ai-lab-query-result-cell agentic-ai-lab-query-result-row
                 agentic-ai-lab-query-result-set agentic-ai-lab-query-result-set-replay))

(export agentic-ai-lab-query-orgize-open-headlines-incremental
        agentic-ai-lab-query-orgize-open-headlines
        agentic-ai-lab-query-orgize-open-headlines-replay
        agentic-ai-lab-query-orgize-source-observation?)

(def OrgOpenHeadlineResult
  (agentic-ai-lab-query-result-contract
   'orgize/open-headline-row-v1 'relation-row
   '(source-sha256 byte-start byte-end title todo-type) 256))

(def OrgOpenHeadlineProgram
  (.o (:: @ AgenticAILabGqlQueryProgram.)
      identity: 'orgize/open-headlines-v1
      match:
      (.o (:: @ GraphSyntaxPath.)
          start: (.o (:: @ GraphSyntaxNode.)
                     binding: 'h label: 'OrgHeadline))
      where:
      (.o (:: @ GraphSyntaxEquals.)
          left: (.o (:: @ GraphSyntaxProperty.)
                    binding: 'h property: 'todoType)
          right: (.o (:: @ GraphSyntaxLiteral.)
                     literal-kind: 'string value: "todo"))
      project:
      (.o (:: @ GraphSyntaxProjection.)
          expression: (.o (:: @ GraphSyntaxProperty.)
                          binding: 'h property: 'identity)
          next:
          (.o (:: @ GraphSyntaxProjection.)
              expression: (.o (:: @ GraphSyntaxProperty.)
                              binding: 'h property: 'byteStart)
              next:
              (.o (:: @ GraphSyntaxProjection.)
                  expression: (.o (:: @ GraphSyntaxProperty.)
                                  binding: 'h property: 'byteEnd)
                  next:
                  (.o (:: @ GraphSyntaxProjection.)
                      expression: (.o (:: @ GraphSyntaxProperty.)
                                      binding: 'h property: 'title)
                      next:
                      (.o (:: @ GraphSyntaxProjection.)
                          expression: (.o (:: @ GraphSyntaxProperty.)
                                          binding: 'h property: 'todoType))))))))

(def org-source-headline-parser-identity
  "orgize.org-v1.native-events+headline-properties.v1")

(def (source-elements->query-nodes elements digest)
  (using ((elements : :list) (digest : :string))
    (map (lambda (element)
         (object<-alist
          (list (cons 'label 'OrgHeadline)
                (cons 'identity (.ref element 'identity))
                (cons 'byteStart (.ref element 'byte-start))
                (cons 'byteEnd (.ref element 'byte-end))
                (cons 'title (.ref element 'title))
                (cons 'todoType (.ref element 'todo-type))
                (cons 'sourceSha256 digest))))
       elements)))

(def (query-row->result-row vals digest)
  (using ((vals : :list) (digest : :string))
    (unless (= (length vals) 5)
    (error "Org Query projection returned an invalid row" vals))
  (agentic-ai-lab-query-result-row
   (car vals)
   (list (agentic-ai-lab-query-result-cell 'source-sha256 digest)
         (agentic-ai-lab-query-result-cell 'byte-start (cadr vals))
         (agentic-ai-lab-query-result-cell 'byte-end (caddr vals))
         (agentic-ai-lab-query-result-cell 'title (cadddr vals))
         (agentic-ai-lab-query-result-cell 'todo-type (car (cddddr vals)))))))

(def (open-headlines source previous)
  (let* ((projection (org-scan-headline-elements source)))
    (unless (and (object? projection)
                 (.slot? projection 'parser-identity)
                 (equal? (.ref projection 'parser-identity)
                         org-source-headline-parser-identity)
                 (.slot? projection 'complete?)
                 (.ref projection 'complete?))
      (error "Orgize source Element projection is incomplete"))
    (let* ((digest (.ref projection 'source-sha256))
           (elements (.ref projection 'elements))
           (space-id (string-append digest ":org-headlines"))
           (space
            (agentic-ai-lab-query-element-space
             space-id digest
             (map (lambda (element) (.ref element 'identity)) elements)
             #t))
           (query-value
            (validate
             AgenticAILabQuery
             (.o (:: @ AgenticAILabQuery.)
                 identity: 'orgize/open-headlines-v1
                 version: "1"
                 semantic-revision: digest
                 element-space-identity: space-id
                 selected-element-identities:
                 (.ref space 'element-identities)
                 language: AgenticAILabSchemeGqlQueryLanguage.
                 program: OrgOpenHeadlineProgram
                 result-bound: 256
                 completeness-requirement: 'complete
                 evidence-requirements: '()
                 visibility-request: 'restricted
                 result-contract: OrgOpenHeadlineResult)))
           (admission-value (agentic-ai-lab-query-admit query-value space)))
      (unless (.ref admission-value 'accepted?)
        (error "source-derived Org Query failed ElementSpace admission"))
      (let* ((nodes (source-elements->query-nodes elements digest))
             ;; Complete local inputs exclude the globally rebound source identity.
             ;; Byte positions are conservative local keys; shifted nodes are recomputed.
             (snapshot (lambda (node)
               (list (.ref node 'byteStart) (.ref node 'byteEnd)
                     (.ref node 'title) (.ref node 'todoType))))
             (old-inputs (make-hash-table test: equal?))
             (old-rows (make-hash-table test: equal?))
             (_ (when previous
                  (for-each (lambda (v) (hash-put! old-inputs (car v) v)) (.ref previous 'node-snapshots))
                  (for-each (lambda (v) (hash-put! old-rows (cadr v) v)) (.ref previous 'selection-rows))))
             (reusable? (lambda (node)
               (equal? (hash-get old-inputs (.ref node 'byteStart)) (snapshot node))))
             (changed (filter (lambda (node) (not (reusable? node))) nodes))
             (selection (agentic-ai-lab-query-select-scheme-nodes query-value changed))
             (changed-rows (make-hash-table test: equal?))
             (_rows (for-each (lambda (v) (hash-put! changed-rows (cadr v) v)) (.ref selection 'rows)))
             (selected-values
               (filter values (map (lambda (node)
                 (let (row (hash-get (if (reusable? node) old-rows changed-rows) (.ref node 'byteStart)))
                   (and row (cons (.ref node 'identity) (cdr row))))) nodes)))
             (rows
              (map (lambda (values) (query-row->result-row values digest))
                   selected-values))
             (result
              (agentic-ai-lab-query-result-set
               (string-append digest ":open-headlines-result")
               OrgOpenHeadlineResult
               (.ref query-value 'identity) (.ref query-value 'version) digest rows #t)))
        (.o kind: 'agentic-ai-lab.query.orgize-source-observation
            node-snapshots: (map snapshot nodes) selection-rows: selected-values
            evaluated-node-count: (length changed) reused-node-count: (- (length nodes) (length changed))
            dependency-profile: 'orgize/local-open-headline-v1
            parser-identity: org-source-headline-parser-identity
            source-sha256: digest
            source-size: (.ref projection 'source-size)
            element-space: space
            query: query-value
            admission: admission-value
            result-set: result
            query-executed-in-scheme?: #t
            worktree-bound?: #f
            session-admitted?: #f
            action-authority?: #f)))))

(def (agentic-ai-lab-query-orgize-open-headlines source)
  (open-headlines source #f))
(def (agentic-ai-lab-query-orgize-open-headlines-incremental base-source observed source)
  ;; Rebuild the cache from source replay; caller-supplied cache slots are never trusted.
  (let (verified (agentic-ai-lab-query-orgize-open-headlines-replay base-source observed))
    (open-headlines source verified)))

(def (agentic-ai-lab-query-orgize-source-observation? value) => :boolean
  (if (and (object? value) (.slot? value 'kind)
           (eq? (.ref value 'kind)
                'agentic-ai-lab.query.orgize-source-observation))
    #t #f))

(def (same-slots? left right names)
  (using (names : :list)
    (if (and (object? left) (object? right)
           (let loop ((rest names))
             (or (null? rest)
                 (and (.slot? left (car rest)) (.slot? right (car rest))
                      (equal? (.ref left (car rest))
                              (.ref right (car rest)))
                      (loop (cdr rest))))))
    #t #f)))

;;; Replay always re-parses the supplied current bytes through Orgize and
;;; re-executes the fixed canonical Query. A digest-valid forged row or altered
;;; Query program still has to match the fresh source-derived result exactly.
(def (agentic-ai-lab-query-orgize-open-headlines-replay source observed)
  (unless (agentic-ai-lab-query-orgize-source-observation? observed)
    (error "invalid Org source Query observation"))
  (let* ((current (agentic-ai-lab-query-orgize-open-headlines source))
         (expected-query (.ref current 'query))
         (observed-query (.ref observed 'query))
         (observed-set
          (agentic-ai-lab-query-result-set-replay
           (.ref observed 'result-set) OrgOpenHeadlineResult)))
    (unless
      (and (same-slots?
            observed current
            '(parser-identity source-sha256 source-size
              query-executed-in-scheme? worktree-bound?
              session-admitted? action-authority?))
           (same-slots?
            observed-query expected-query
            '(identity version semantic-revision element-space-identity
              selected-element-identities result-bound
              completeness-requirement evidence-requirements
              visibility-request mutation-authority? action-authority?
              runtime-executed?))
           (same-slots?
            (.ref observed-query 'language)
            (.ref expected-query 'language)
            '(identity representation execution-boundary runtime-owner
              parser-owner syntax-contract))
           (same-slots?
            (.ref observed-query 'result-contract)
            (.ref expected-query 'result-contract)
            '(identity result-kind required-fields max-results))
           (equal? (agentic-ai-lab-query->gql observed-query)
                   (agentic-ai-lab-query->gql expected-query))
           (same-slots?
            (.ref observed 'element-space) (.ref current 'element-space)
            '(identity semantic-revision element-identities complete?))
           (same-slots?
            (.ref observed 'admission) (.ref current 'admission)
            '(query-identity query-version semantic-revision
              element-space-identity accepted? diagnostics))
           (equal? (.ref observed-set 'identity)
                   (.ref (.ref current 'result-set) 'identity))
           (equal? (.ref observed-set 'semantic-digest)
                   (.ref (.ref current 'result-set) 'semantic-digest)))
      (error "Org source Query observation differs from current source"))
    current))
