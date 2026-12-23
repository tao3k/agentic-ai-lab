;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;;
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Boundary: pure Query predicates, validated value constructors, and admission
;;; over one immutable ElementSpace.
;;; Invariant: zero Provider execution, zero `objects.ss` import (E007 compliant).
(import (only-in :clan/poo/object .o .ref .slot? object?)
        (only-in :clan/poo/type validate)
        (only-in :gerbil/core hash-get hash-put!)
        (only-in :std/list/list every filter)
        (only-in :gerbil-parser/graph-support/syntax graph-syntax-program?)
        (only-in "types.ss"
                 agentic-ai-lab-query-program-kind
                 agentic-ai-lab-query-provider-kind
                 agentic-ai-lab-query-execution-candidate-kind
                 agentic-ai-lab-source-query-receipt-kind
                 agentic-ai-lab-query-admission-receipt-kind
                 AgenticAILabQueryElementSpace
                 AgenticAILabQueryResultContract
                 AgenticAILabQueryProvider
                 AgenticAILabQueryExecutionCandidate
                 AgenticAILabSourceQueryReceipt
                 AgenticAILabQueryAdmissionReceipt
                 agentic-ai-lab-query?
                 agentic-ai-lab-query-element-space?)
        (only-in "prototypes.ss"
                 AgenticAILabQueryElementSpace.
                 AgenticAILabQueryResultContract.))

(export agentic-ai-lab-gql-query-program?
        agentic-ai-lab-query-element-space
        agentic-ai-lab-query-result-contract
        agentic-ai-lab-query-provider
        agentic-ai-lab-query-execution-candidate
        agentic-ai-lab-source-query-receipt
        agentic-ai-lab-query-admit)

(def (query-program-has-slots? value slots)
  (using (slots : :list)
    (if (and (object? value)
             (every (lambda (slot) (.slot? value slot)) slots))
      #t #f)))

(def (agentic-ai-lab-gql-query-program? value) => :boolean
  (if (and (graph-syntax-program? value)
           (query-program-has-slots?
            value '(kind identity language-identity representation
                         immutable?))
           (eq? (.ref value 'kind) agentic-ai-lab-query-program-kind)
           (eq? (.ref value 'language-identity) 'gql)
           (eq? (.ref value 'representation) 'poo-gql-ast)
           (eq? (.ref value 'immutable?) #t))
    #t #f))

(def (agentic-ai-lab-query-element-space identity-value semantic-revision-value
                                   element-identities-value complete?-value)
  (validate
   AgenticAILabQueryElementSpace
   (.o (:: @ AgenticAILabQueryElementSpace.)
       identity: identity-value
       semantic-revision: semantic-revision-value
       element-identities: element-identities-value
       complete?: complete?-value)))

(def (agentic-ai-lab-query-result-contract identity-value result-kind-value
                                     required-fields-value max-results-value)
  (validate
   AgenticAILabQueryResultContract
   (.o (:: @ AgenticAILabQueryResultContract.)
       identity: identity-value
       result-kind: result-kind-value
       required-fields: required-fields-value
       max-results: max-results-value)))

(def (agentic-ai-lab-query-provider identity-value supported-languages-value
                              runtime-owner-value receipt-executor-value)
  (validate
   AgenticAILabQueryProvider
   (.o kind: agentic-ai-lab-query-provider-kind
       identity: identity-value
       supported-languages: supported-languages-value
       runtime-owner: runtime-owner-value
       receipt-executor: receipt-executor-value
       runtime-executed?: #f
       action-authority?: #f)))

(def (agentic-ai-lab-query-execution-candidate
      provider-identity-value query-identity-value query-version-value
      semantic-revision-value source-content-identity-value
      parser-identity-value provenance-root-value result-digest-value
      result-count-value complete?-value)
  (validate
   AgenticAILabQueryExecutionCandidate
   (.o kind: agentic-ai-lab-query-execution-candidate-kind
       provider-identity: provider-identity-value
       query-identity: query-identity-value
       query-version: query-version-value
       semantic-revision: semantic-revision-value
       source-content-identity: source-content-identity-value
       parser-identity: parser-identity-value
       provenance-root: provenance-root-value
       result-digest: result-digest-value
       result-count: result-count-value
       complete?: complete?-value
       runtime-executed?: #t
       mutation-authority?: #f
       action-authority?: #f)))

(def (agentic-ai-lab-source-query-receipt candidate result-contract-identity-value
                                    diagnostic-values)
  (validate
   AgenticAILabSourceQueryReceipt
   (.o kind: agentic-ai-lab-source-query-receipt-kind
       provider-identity: (.ref candidate 'provider-identity)
       query-identity: (.ref candidate 'query-identity)
       query-version: (.ref candidate 'query-version)
       semantic-revision: (.ref candidate 'semantic-revision)
       source-content-identity: (.ref candidate 'source-content-identity)
       parser-identity: (.ref candidate 'parser-identity)
       provenance-root: (.ref candidate 'provenance-root)
       result-digest: (.ref candidate 'result-digest)
       result-count: (.ref candidate 'result-count)
       complete?: (.ref candidate 'complete?)
       result-contract-identity: result-contract-identity-value
       admitted?: (null? diagnostic-values)
       diagnostics: diagnostic-values
       runtime-executed?: #t
       mutation-authority?: #f
       action-authority?: #f)))

(def (query-element-index element-identities)
  (using (element-identities : :list)
    (let (index (make-hash-table))
    (for-each (lambda (identity) (hash-put! index identity #t))
              element-identities)
    index)))

(def (query-missing-selected-elements query element-space)
  (let ((space-ids (.ref element-space 'element-identities))
        (sel-ids (.ref query 'selected-element-identities)))
    (if (eq? sel-ids space-ids)
      '()
      (let (index (query-element-index space-ids))
        (filter (lambda (identity) (not (hash-get index identity))) sel-ids)))))

(def (query-admission-diagnostics query element-space) => :list
  (let ((diagnostics '()))
    (unless (equal? (.ref query 'element-space-identity)
                    (.ref element-space 'identity))
      (set! diagnostics
            (cons (list 'element-space-identity-mismatch
                        (.ref query 'element-space-identity)
                        (.ref element-space 'identity))
                  diagnostics)))
    (unless (equal? (.ref query 'semantic-revision)
                    (.ref element-space 'semantic-revision))
      (set! diagnostics
            (cons (list 'semantic-revision-mismatch
                        (.ref query 'semantic-revision)
                        (.ref element-space 'semantic-revision))
                  diagnostics)))
    (let (missing (query-missing-selected-elements query element-space))
      (unless (null? missing)
        (set! diagnostics
              (cons (list 'undeclared-selected-elements missing)
                    diagnostics))))
    (when (and (eq? (.ref query 'completeness-requirement) 'complete)
               (not (.ref element-space 'complete?)))
      (set! diagnostics
            (cons '(incomplete-element-space) diagnostics)))
    (reverse diagnostics)))

(def (agentic-ai-lab-query-admit query element-space)
  (unless (agentic-ai-lab-query? query)
    (error "invalid canonical Query" query))
  (unless (agentic-ai-lab-query-element-space? element-space)
    (error "invalid canonical Query ElementSpace" element-space))
  (let (diagnostic-values (query-admission-diagnostics query element-space))
    (validate
     AgenticAILabQueryAdmissionReceipt
     (.o kind: agentic-ai-lab-query-admission-receipt-kind
         query-identity: (.ref query 'identity)
         query-version: (.ref query 'version)
         semantic-revision: (.ref query 'semantic-revision)
         element-space-identity: (.ref query 'element-space-identity)
         language-identity: (.ref (.ref query 'language) 'identity)
         accepted?: (null? diagnostic-values)
         diagnostics: diagnostic-values
         mutation-authority?: #f
         action-authority?: #f
         runtime-executed?: #f))))
