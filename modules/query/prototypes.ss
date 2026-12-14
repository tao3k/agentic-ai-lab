;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;;
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Boundary: inert base Query prototypes and GQL syntax re-exports.
;;; Invariant: depends only on `types.ss` and `:gerbil-parser/graph-support/syntax`.
(import (only-in :clan/poo/object .o)
        (only-in :clan/poo/mop clos-class)
        (only-in :gerbil-parser/graph-support/syntax
                 GraphSyntaxNode.
                 GraphSyntaxStep.
                 GraphSyntaxPath.
                 GraphSyntaxProperty.
                 GraphSyntaxLiteral.
                 GraphSyntaxEquals.
                 GraphSyntaxProjection.
                 GraphSyntaxProgram.)
        (only-in "types.ss"
                 agentic-ai-lab-query-language-kind
                 agentic-ai-lab-query-program-kind
                 agentic-ai-lab-query-element-space-kind
                 agentic-ai-lab-query-result-contract-kind))

(export QueryReceiptBindingExecutor
        GraphSyntaxNode.
        GraphSyntaxStep.
        GraphSyntaxPath.
        GraphSyntaxProperty.
        GraphSyntaxLiteral.
        GraphSyntaxEquals.
        GraphSyntaxProjection.
        GraphSyntaxProgram.
        AgenticAILabQueryProgram.
        AgenticAILabGqlQueryProgram.
        AgenticAILabQueryResultContract.
        AgenticAILabQueryElementSpace.
        AgenticAILabQueryLanguage.)

(def QueryReceiptBindingExecutor
  (clos-class 'query/receipt-binding-executor))

(def AgenticAILabQueryProgram.
  (.o kind: agentic-ai-lab-query-program-kind
      identity: #f
      language-identity: #f
      representation: 'poo-object
      immutable?: #t))

(def AgenticAILabGqlQueryProgram.
  (.o (:: @ GraphSyntaxProgram.)
      kind: agentic-ai-lab-query-program-kind
      identity: #f
      language-identity: 'gql
      representation: 'poo-gql-ast
      immutable?: #t))

(def AgenticAILabQueryResultContract.
  (.o kind: agentic-ai-lab-query-result-contract-kind
      identity: #f
      result-kind: 'query-result
      required-fields: '()
      max-results: 1
      immutable?: #t))

(def AgenticAILabQueryElementSpace.
  (.o kind: agentic-ai-lab-query-element-space-kind
      identity: #f
      semantic-revision: #f
      element-identities: '()
      complete?: #f
      immutable?: #t
      runtime-executed?: #f))

(def AgenticAILabQueryLanguage.
  (.o kind: agentic-ai-lab-query-language-kind
      identity: #f
      representation: 'poo-object
      authoring-surface: 'scheme-poo
      source-surface: 'unbound
      execution-boundary: 'external-provider
      runtime-owner: 'unbound
      parser-owner: #f
      syntax-contract: #f
      .program?: (lambda (_) #f)
      raw-source-allowed?: #f
      action-authority?: #f
      runtime-executed?: #f))
