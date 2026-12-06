;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;;
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Boundary: POO Governance prototypes and default method slots.
;;; Invariant: pure constructors and assessment functions live in `func.ss`.
(import (only-in :clan/poo/object .def .o)
        (only-in :clan/poo/type validate)
        (only-in :tao3k/agentic-ai-lab/modules/governance/types
                 agentic-ai-lab-governance-profile-kind
                 agentic-ai-lab-governance-threat-model-kind
                 AgenticAILabGovernanceThreatModel
                 agentic-ai-lab-governance-assess-threats)
        (only-in :tao3k/agentic-ai-lab/modules/governance/func
                 agentic-ai-lab-governance-default-assessment))

(export AgenticAILabGovernanceProfile.
        AgenticAILabGovernanceThreatModel.
        agentic-ai-lab-governance-threat-model)

(def AgenticAILabGovernanceThreatModel.
  (.o (:: self)
      kind: agentic-ai-lab-governance-threat-model-kind
      identity: "agentic-ai-lab/governance/threat-model/empty"
      threats: '()
      .assess-threats:
      (lambda (profile context)
        (agentic-ai-lab-governance-default-assessment self profile context))))

(def AgenticAILabGovernanceProfile.
  (.o (:: self)
      kind: agentic-ai-lab-governance-profile-kind
      identity: #f
      revision: #f
      owner: #f
      ontology: (.o)
      policies: (.o)
      source-assets: '()
      threat-model: AgenticAILabGovernanceThreatModel.
      .assess-governance:
      (lambda (context)
        (agentic-ai-lab-governance-assess-threats threat-model self context))))

(def (agentic-ai-lab-governance-threat-model identity-value threat-values)
  (validate
   AgenticAILabGovernanceThreatModel
   (.o (:: @ AgenticAILabGovernanceThreatModel.)
       identity: identity-value
       threats: threat-values)))
