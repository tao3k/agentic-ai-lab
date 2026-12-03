;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;;
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Boundary: engine-neutral Governance types and open dispatch protocols.
;;; Invariant: admission and threat assessment never imply action authority.
(import (only-in :clan/poo/object .ref .slot? object?)
        (only-in :clan/poo/mop .defgeneric)
        (only-in :clan/poo/type define-type Type. element?)
        (only-in :std/list/list every))

(export GovernanceScope
        agentic-ai-lab-governance-profile-kind
        agentic-ai-lab-governance-source-kind
        agentic-ai-lab-governance-precondition-kind
        agentic-ai-lab-governance-threat-kind
        agentic-ai-lab-governance-threat-model-kind
        agentic-ai-lab-governance-assessment-kind
        AgenticAILabGovernanceSource
        AgenticAILabGovernancePrecondition
        AgenticAILabGovernanceThreat
        AgenticAILabGovernanceThreatModel
        AgenticAILabGovernanceAssessment
        AgenticAILabGovernanceProfile
        agentic-ai-lab-governance-assess-threats
        agentic-ai-lab-governance-assess
        agentic-ai-lab-governance-source?
        agentic-ai-lab-governance-precondition?
        agentic-ai-lab-governance-threat?
        agentic-ai-lab-governance-threat-model?
        agentic-ai-lab-governance-assessment?
        agentic-ai-lab-governance-profile?)

(define-type (GovernanceScope @ Type.)
  identity: 'governance/scope
  .element?: (lambda (value)
               (and (object? value)
                    (.slot? value 'Profile) (object? (.ref value 'Profile))
                    (.slot? value 'evaluate) (procedure? (.ref value 'evaluate)))))

(def agentic-ai-lab-governance-profile-kind 'agentic-ai-lab.governance-profile)
(def agentic-ai-lab-governance-source-kind 'agentic-ai-lab.governance-source)
(def agentic-ai-lab-governance-precondition-kind 'agentic-ai-lab.governance-precondition)
(def agentic-ai-lab-governance-threat-kind 'agentic-ai-lab.governance-threat)
(def agentic-ai-lab-governance-threat-model-kind 'agentic-ai-lab.governance-threat-model)
(def agentic-ai-lab-governance-assessment-kind 'agentic-ai-lab.governance-assessment)

;;; Threat-model and Profile specializations replace method slots through
;;; ordinary gerbil-poo inheritance; no central case statement owns extension.
(.defgeneric (agentic-ai-lab-governance-assess-threats model profile context)
  slot: .assess-threats)

(.defgeneric (agentic-ai-lab-governance-assess profile context)
  slot: .assess-governance)

(def (governance-text? value) => :boolean
  (if (and (string? value) (> (string-length value) 0)) #t #f))

(def (governance-has-slots? value slots)
  (using (slots : :list)
    (if (and (object? value)
           (every (lambda (slot) (.slot? value slot)) slots))
    #t
    #f)))

(def (governance-kind? value kind slots)
  (using ((kind : :symbol) (slots : :list))
    (if (and (governance-has-slots? value (cons 'kind slots))
           (eq? (.ref value 'kind) kind))
    #t
    #f)))

(def (agentic-ai-lab-governance-source-shape? value) => :boolean
  (if (and (governance-has-slots?
            value '(kind governance-kind identity path language))
           (eq? (.ref value 'governance-kind) agentic-ai-lab-governance-source-kind)
           (governance-text? (.ref value 'identity))
           (governance-text? (.ref value 'path))
           (symbol? (.ref value 'language)))
    #t
    #f))

(define-type (AgenticAILabGovernanceSource @ Type.)
  .element?: agentic-ai-lab-governance-source-shape?)

(def (agentic-ai-lab-governance-precondition-shape? value) => :boolean
  (if (and (governance-kind?
            value agentic-ai-lab-governance-precondition-kind
            '(identity observed? evidence))
           (governance-text? (.ref value 'identity))
           (boolean? (.ref value 'observed?))
           (if (.ref value 'observed?)
             (governance-text? (.ref value 'evidence))
             (or (not (.ref value 'evidence))
                 (governance-text? (.ref value 'evidence)))))
    #t
    #f))

(define-type (AgenticAILabGovernancePrecondition @ Type.)
  .element?: agentic-ai-lab-governance-precondition-shape?)

(def (governance-severity? value) => :boolean
  (if (memq value '(low moderate high critical)) #t #f))

(def (governance-threat-phase? value) => :boolean
  (if (memq value '(latent exposed realized mitigated accepted)) #t #f))

(def (agentic-ai-lab-governance-threat-shape? value) => :boolean
  (if (and
       (governance-kind?
        value agentic-ai-lab-governance-threat-kind
        '(identity severity phase preconditions mitigations acceptance-authority))
       (governance-text? (.ref value 'identity))
       (governance-severity? (.ref value 'severity))
       (governance-threat-phase? (.ref value 'phase))
       (list? (.ref value 'preconditions))
       (pair? (.ref value 'preconditions))
       (every (lambda (item) (element? AgenticAILabGovernancePrecondition item))
              (.ref value 'preconditions))
       (list? (.ref value 'mitigations))
       (every governance-text? (.ref value 'mitigations))
       (if (eq? (.ref value 'phase) 'mitigated)
         (pair? (.ref value 'mitigations))
         #t)
       (if (eq? (.ref value 'phase) 'accepted)
         (governance-text? (.ref value 'acceptance-authority))
         (or (not (.ref value 'acceptance-authority))
             (governance-text? (.ref value 'acceptance-authority)))))
    #t
    #f))

(define-type (AgenticAILabGovernanceThreat @ Type.)
  .element?: agentic-ai-lab-governance-threat-shape?)

(def (agentic-ai-lab-governance-threat-model-shape? value) => :boolean
  (if (and (governance-kind?
            value agentic-ai-lab-governance-threat-model-kind
            '(identity threats .assess-threats))
           (governance-text? (.ref value 'identity))
           (list? (.ref value 'threats))
           (every (lambda (item) (element? AgenticAILabGovernanceThreat item))
                  (.ref value 'threats))
           (procedure? (.ref value '.assess-threats)))
    #t
    #f))

(define-type (AgenticAILabGovernanceThreatModel @ Type.)
  .element?: agentic-ai-lab-governance-threat-model-shape?)

(def (agentic-ai-lab-governance-assessment-shape? value) => :boolean
  (if (and
       (governance-kind?
        value agentic-ai-lab-governance-assessment-kind
        '(profile-identity model-identity assessed-threats unresolved-threats
          handoff-ready? runtime-executed? context))
       (governance-text? (.ref value 'profile-identity))
       (governance-text? (.ref value 'model-identity))
       (list? (.ref value 'assessed-threats))
       (every (lambda (item) (element? AgenticAILabGovernanceThreat item))
              (.ref value 'assessed-threats))
       (list? (.ref value 'unresolved-threats))
       (every governance-text? (.ref value 'unresolved-threats))
       (boolean? (.ref value 'handoff-ready?))
       (eq? (.ref value 'handoff-ready?)
            (null? (.ref value 'unresolved-threats)))
       (eq? (.ref value 'runtime-executed?) #f))
    #t
    #f))

(define-type (AgenticAILabGovernanceAssessment @ Type.)
  .element?: agentic-ai-lab-governance-assessment-shape?)

(def (agentic-ai-lab-governance-profile-shape? value) => :boolean
  (if (and
       (governance-kind?
        value agentic-ai-lab-governance-profile-kind
        '(identity revision owner ontology policies source-assets threat-model
          .assess-governance))
       (every (lambda (slot) (governance-text? (.ref value slot)))
              '(identity revision owner))
       (object? (.ref value 'ontology))
       (object? (.ref value 'policies))
       (list? (.ref value 'source-assets))
       (every (lambda (item) (element? AgenticAILabGovernanceSource item))
              (.ref value 'source-assets))
       (element? AgenticAILabGovernanceThreatModel (.ref value 'threat-model))
       (procedure? (.ref value '.assess-governance)))
    #t
    #f))

(define-type (AgenticAILabGovernanceProfile @ Type.)
  .element?: agentic-ai-lab-governance-profile-shape?)

(def (agentic-ai-lab-governance-source? value) => :boolean
  (if (element? AgenticAILabGovernanceSource value) #t #f))

(def (agentic-ai-lab-governance-precondition? value) => :boolean
  (if (element? AgenticAILabGovernancePrecondition value) #t #f))

(def (agentic-ai-lab-governance-threat? value) => :boolean
  (if (element? AgenticAILabGovernanceThreat value) #t #f))

(def (agentic-ai-lab-governance-threat-model? value) => :boolean
  (if (element? AgenticAILabGovernanceThreatModel value) #t #f))

(def (agentic-ai-lab-governance-assessment? value) => :boolean
  (if (element? AgenticAILabGovernanceAssessment value) #t #f))

(def (agentic-ai-lab-governance-profile? value) => :boolean
  (if (element? AgenticAILabGovernanceProfile value) #t #f))
