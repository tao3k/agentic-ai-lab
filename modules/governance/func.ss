;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;;
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Boundary: pure governance constructors, threat assessment logic, and
;;; contribution projections.
;;; Invariant: all assessments remain inert semantic values and grant no runtime authority.
(import (only-in :clan/poo/object .o .ref .slot?)
        (only-in :clan/poo/type validate)
        (only-in :std/list/list every filter)
        (only-in :tao3k/yuanxu/contribution/objects
                 make-contribution
                 contribution?)
        (only-in :tao3k/yuanxu/module-system/selection/objects
                 yuanxu-user-module-selection?
                 yuanxu-user-module-selection-flags
                 yuanxu-user-module-selection-key)
        (only-in :tao3k/agentic-ai-lab/modules/governance/types
                 agentic-ai-lab-governance-source-kind
                 agentic-ai-lab-governance-precondition-kind
                 agentic-ai-lab-governance-threat-kind
                 agentic-ai-lab-governance-assessment-kind
                 AgenticAILabGovernanceSource
                 AgenticAILabGovernancePrecondition
                 AgenticAILabGovernanceThreat
                 AgenticAILabGovernanceAssessment
                 agentic-ai-lab-governance-profile?
                 agentic-ai-lab-governance-assess
                 agentic-ai-lab-governance-assess-threats))

(export agentic-ai-lab-governance-source
        agentic-ai-lab-governance-precondition
        agentic-ai-lab-governance-threat
        agentic-ai-lab-governance-threat-blocking?
        agentic-ai-lab-governance-assessment-value
        agentic-ai-lab-governance-default-assessment
        agentic-ai-lab-governance-assessment
        agentic-ai-lab-governance-contribution
        agentic-ai-lab-governance-module-contribution
        agentic-ai-lab-governance-module-config
        agentic-ai-lab-governance-evaluate)

(def (agentic-ai-lab-governance-source identity-value path-value language-value)
  (validate
   AgenticAILabGovernanceSource
   (.o kind: agentic-ai-lab-governance-source-kind
       governance-kind: agentic-ai-lab-governance-source-kind
       identity: identity-value
       path: path-value
       language: language-value)))

(def (agentic-ai-lab-governance-precondition identity-value observed-value
                                       evidence-value)
  (validate
   AgenticAILabGovernancePrecondition
   (.o kind: agentic-ai-lab-governance-precondition-kind
       identity: identity-value
       observed?: (if observed-value #t #f)
       evidence: evidence-value)))

(def (agentic-ai-lab-governance-threat identity-value severity-value phase-value
                                 precondition-values
                                 mitigations: (mitigation-values '())
                                 acceptance-authority:
                                 (acceptance-authority-value #f))
  (validate
   AgenticAILabGovernanceThreat
   (.o kind: agentic-ai-lab-governance-threat-kind
       identity: identity-value
       severity: severity-value
       phase: phase-value
       preconditions: precondition-values
       mitigations: mitigation-values
       acceptance-authority: acceptance-authority-value)))

(def (agentic-ai-lab-governance-assessment-value
      profile model unresolved-threat-values context-value)
  (validate
   AgenticAILabGovernanceAssessment
   (.o kind: agentic-ai-lab-governance-assessment-kind
       profile-identity: (.ref profile 'identity)
       model-identity: (.ref model 'identity)
       assessed-threats: (.ref model 'threats)
       unresolved-threats: unresolved-threat-values
       handoff-ready?: (null? unresolved-threat-values)
       runtime-executed?: #f
       context: context-value)))

(def (agentic-ai-lab-governance-threat-blocking? threat) => :boolean
  (if (and (memq (.ref threat 'severity) '(high critical))
           (memq (.ref threat 'phase) '(exposed realized)))
    #t
    #f))

(def (agentic-ai-lab-governance-default-assessment model profile context-value)
  (let* ((threats (.ref model 'threats))
         (unresolved
          (map (lambda (threat) (.ref threat 'identity))
               (filter agentic-ai-lab-governance-threat-blocking? threats))))
    (agentic-ai-lab-governance-assessment-value
     profile model unresolved context-value)))

(def (agentic-ai-lab-governance-assessment profile context)
  (agentic-ai-lab-governance-assess-threats
   (.ref profile 'threat-model) profile context))

;;; Derived Profiles replace their runtime method slot while callers retain one
;;; open protocol.  The result remains a semantic assessment, not authority.
(def (agentic-ai-lab-governance-evaluate profile-value context-value)
  (unless (agentic-ai-lab-governance-profile? profile-value)
    (error "invalid governance profile" profile-value))
  (agentic-ai-lab-governance-assess profile-value context-value))

(def (agentic-ai-lab-governance-contribution profile-value facets requirements)
  (unless (agentic-ai-lab-governance-profile? profile-value)
    (error "invalid governance profile" profile-value))
  (unless (and (list? facets) (pair? facets) (every symbol? facets)
               (list? requirements) (every symbol? requirements))
    (error "invalid governance contribution facets or requirements"))
  (make-contribution
   (.ref profile-value 'identity)
   (.ref profile-value 'revision)
   (.ref profile-value 'owner)
   profile-value
   facets
   requirements))

;;; Module families declare their identity once on the Profile.  This shared
;;; projection keeps contributor func/config roles thin without introducing a
;;; macro or a parallel module declaration language.
(def (agentic-ai-lab-governance-module-contribution
      profile-value module-family-value facets requirements)
  (unless (and (symbol? module-family-value)
               (.slot? profile-value 'module-family)
               (eq? (.ref profile-value 'module-family) module-family-value))
    (error "governance Profile belongs to another module family"
           module-family-value profile-value))
  (agentic-ai-lab-governance-contribution profile-value facets requirements))

(def (agentic-ai-lab-governance-module-config
      selection module-family-value contribution-value)
  (unless (and (symbol? module-family-value)
               (yuanxu-user-module-selection? selection)
               (equal? (yuanxu-user-module-selection-key selection)
                       (cons 'custom module-family-value))
               (null? (yuanxu-user-module-selection-flags selection))
               (contribution? contribution-value)
               (.slot? (.ref contribution-value 'profile) 'module-family)
               (eq? (.ref (.ref contribution-value 'profile) 'module-family)
                    module-family-value))
    (error "invalid governance module selection"
           module-family-value selection contribution-value))
  contribution-value)
