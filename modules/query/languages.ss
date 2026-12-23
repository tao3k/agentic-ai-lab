;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;;
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Boundary: canonical GQL Query language & query prototypes.
;;; Invariant: binds pure `agentic-ai-lab-gql-query-program?` without depending on `objects.ss`.
(import (only-in :clan/poo/object .o)
        (only-in "types.ss" agentic-ai-lab-query-kind)
        (only-in "prototypes.ss"
                 GraphSyntaxNode.
                 GraphSyntaxPath.
                 GraphSyntaxProperty.
                 GraphSyntaxProjection.
                 AgenticAILabGqlQueryProgram.
                 AgenticAILabQueryResultContract.
                 AgenticAILabQueryLanguage.)
        (only-in "func.ss" agentic-ai-lab-gql-query-program?))

(export AgenticAILabGqlQueryLanguage.
        AgenticAILabSchemeGqlQueryLanguage.
        AgenticAILabQuery.)

(def AgenticAILabGqlQueryLanguage.
  (.o (:: @ AgenticAILabQueryLanguage.)
      identity: 'gql
      representation: 'poo-gql-ast
      authoring-surface: 'scheme-poo
      source-surface: 'gql
      execution-boundary: 'external-provider
      runtime-owner: 'mrr
      parser-owner: 'gerbil-parser
      syntax-contract: "iso-iec-39075-2024.opengql-1.9.0-syntax.v1"
      .program?: agentic-ai-lab-gql-query-program?))

(def AgenticAILabSchemeGqlQueryLanguage.
  (.o (:: @ AgenticAILabGqlQueryLanguage.)
      execution-boundary: 'pure-control-plane
      runtime-owner: 'agentic-ai-lab))

(def AgenticAILabQuery.
  (.o kind: agentic-ai-lab-query-kind
      identity: #f
      version: #f
      semantic-revision: #f
      element-space-identity: #f
      selected-element-identities: '()
      language: AgenticAILabGqlQueryLanguage.
      program:
      (.o (:: @ AgenticAILabGqlQueryProgram.)
          identity: 'unbound-query-program
          match:
          (.o (:: @ GraphSyntaxPath.)
              start: (.o (:: @ GraphSyntaxNode.) binding: 'x label: 'Element))
          project:
          (.o (:: @ GraphSyntaxProjection.)
              expression:
              (.o (:: @ GraphSyntaxProperty.) binding: 'x property: 'identity)))
      result-bound: 1
      completeness-requirement: 'bounded
      evidence-requirements: '()
      visibility-request: 'restricted
      result-contract: AgenticAILabQueryResultContract.
      mutation-authority?: #f
      action-authority?: #f
      runtime-executed?: #f))
