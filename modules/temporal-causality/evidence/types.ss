;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;;
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

(import (only-in :clan/poo/object .ref .slot? object?)
        (only-in :clan/poo/type define-type Type. element?)
        (only-in :std/list/list every))
(export PooFlowEvidenceRetrieval PooFlowEvidenceUse PooFlowEvidenceAssessment
        PooFlowEvidenceDependency PooFlowEvidenceLineage
        PooFlowEvidenceUseAudit PooFlowEvidenceImpactFrontier
        agentic-ai-lab-evidence-retrieval? agentic-ai-lab-evidence-use?
        agentic-ai-lab-evidence-assessment?
        agentic-ai-lab-evidence-dependency? agentic-ai-lab-evidence-lineage?
        agentic-ai-lab-evidence-use-audit? agentic-ai-lab-evidence-impact-frontier?)

(def (text? value) => :boolean (if (and (string? value) (> (string-length value) 0)) #t #f))
(def (texts? value) => :boolean (if (and (list? value) (every text? value)) #t #f))
(def (slots? value names)
  (using (names : :list)
    (if (and (object? value) (every (lambda (name) (.slot? value name)) names)) #t #f)))
(def (common? value tag names)
  (using ((tag : :symbol) (names : :list))
    (if (and (slots? value (append '(kind identity semantic-digest) names))
           (eq? (.ref value 'kind) tag)
           (every text? (map (lambda (name) (.ref value name))
                             (append '(identity semantic-digest) names))))
    #t
    #f)))

(def (retrieval-shape? value) => :boolean
  (common? value 'poo-flow.temporal-causality.evidence-retrieval
           '(query-identity evidence-identity source-digest)))
(define-type (PooFlowEvidenceRetrieval @ Type.)
  .element?: retrieval-shape?)
(def (agentic-ai-lab-evidence-retrieval? value) => :boolean
  (if (element? PooFlowEvidenceRetrieval value) #t #f))

(def (use-shape? value) => :boolean
  (common? value 'poo-flow.temporal-causality.evidence-use
           '(evidence-identity claim-identity source-digest
                                 claim-digest)))
(define-type (PooFlowEvidenceUse @ Type.)
  .element?: use-shape?)
(def (agentic-ai-lab-evidence-use? value) => :boolean
  (if (element? PooFlowEvidenceUse value) #t #f))

(def (assessment-shape? value) => :boolean
  (if (and (common? value 'poo-flow.temporal-causality.evidence-assessment
                    '(use-identity use-digest assessor-identity method-identity
                                   basis-digest))
           (slots? value '(verdict))
           (memq (.ref value 'verdict) '(supports refutes uncertain)))
    #t
    #f))
(define-type (PooFlowEvidenceAssessment @ Type.)
  .element?: assessment-shape?)
(def (agentic-ai-lab-evidence-assessment? value) => :boolean
  (if (element? PooFlowEvidenceAssessment value) #t #f))

(def (dependency-shape? value) => :boolean
  (common? value 'poo-flow.temporal-causality.evidence-dependency
           '(source-claim-identity dependent-claim-identity)))
(define-type (PooFlowEvidenceDependency @ Type.)
  .element?: dependency-shape?)
(def (agentic-ai-lab-evidence-dependency? value) => :boolean
  (if (element? PooFlowEvidenceDependency value) #t #f))

(def (lineage-shape? value) => :boolean
  (if (and (common? value 'poo-flow.temporal-causality.evidence-lineage '())
           (slots? value '(retrievals uses assessments dependencies))
           (list? (.ref value 'retrievals))
           (list? (.ref value 'uses))
           (list? (.ref value 'assessments))
           (list? (.ref value 'dependencies))
           (every agentic-ai-lab-evidence-retrieval? (.ref value 'retrievals))
           (every agentic-ai-lab-evidence-use? (.ref value 'uses))
           (every agentic-ai-lab-evidence-assessment? (.ref value 'assessments))
           (every agentic-ai-lab-evidence-dependency? (.ref value 'dependencies)))
    #t
    #f))
(define-type (PooFlowEvidenceLineage @ Type.)
  .element?: lineage-shape?)
(def (agentic-ai-lab-evidence-lineage? value) => :boolean
  (if (element? PooFlowEvidenceLineage value) #t #f))

(def (audit-shape? value) => :boolean
  (if (and (common? value 'poo-flow.temporal-causality.evidence-use-audit
                    '(lineage-digest))
           (slots? value '(retrieved-unused-evidence cited-unretrieved-evidence
                           unreviewed-use-identities supported-use-identities
                           refuted-use-identities uncertain-use-identities
                           contested-use-identities status))
           (every texts?
                  (map (lambda (name) (.ref value name))
                       '(retrieved-unused-evidence cited-unretrieved-evidence
                         unreviewed-use-identities supported-use-identities
                         refuted-use-identities uncertain-use-identities
                         contested-use-identities)))
           (memq (.ref value 'status) '(declared-reviewed needs-review)))
    #t
    #f))
(define-type (PooFlowEvidenceUseAudit @ Type.)
  .element?: audit-shape?)
(def (agentic-ai-lab-evidence-use-audit? value) => :boolean
  (if (element? PooFlowEvidenceUseAudit value) #t #f))

(def (frontier-shape? value) => :boolean
  (if (and (common? value 'poo-flow.temporal-causality.evidence-impact-frontier
                    '(lineage-digest))
           (slots? value '(seed-evidence-identities reachable-claim-identities
                           actual-impact-admitted?))
           (texts? (.ref value 'seed-evidence-identities))
           (texts? (.ref value 'reachable-claim-identities))
           (eq? (.ref value 'actual-impact-admitted?) #f))
    #t
    #f))
(define-type (PooFlowEvidenceImpactFrontier @ Type.)
  .element?: frontier-shape?)
(def (agentic-ai-lab-evidence-impact-frontier? value) => :boolean
  (if (element? PooFlowEvidenceImpactFrontier value) #t #f))
