;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;;
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Boundary: pure authorization constructors and accessors.
;;; Invariant: authorization has no in-process fallback evaluator.
(import (only-in :clan/poo/object .o .ref)
        (only-in :clan/poo/type validate)
        (only-in :tao3k/agentic-ai-lab/modules/authorization/types
                 agentic-ai-lab-authorization-provider-kind
                 agentic-ai-lab-authorization-capability-kind
                 AgenticAILabAuthorizationProvider
                 AgenticAILabAuthorizationCapability
                 agentic-ai-lab-authorization-provider?))

(export agentic-ai-lab-authorization-provider
        agentic-ai-lab-authorization-capability
        agentic-ai-lab-authorization-provider-engines)

(def (agentic-ai-lab-authorization-provider identity-value engines-value
                                      arbitration-value executor-value
                                      runtime-owner-value)
  (validate
   AgenticAILabAuthorizationProvider
   (.o kind: agentic-ai-lab-authorization-provider-kind
       identity: identity-value
       engines: engines-value
       arbitration: arbitration-value
       contract-executor: executor-value
       runtime-owner: runtime-owner-value
       runtime-executed?: #f)))

(def (agentic-ai-lab-authorization-capability identity-value action-value
                                        event-kind-value risk-value)
  (validate
   AgenticAILabAuthorizationCapability
   (.o kind: agentic-ai-lab-authorization-capability-kind
       identity: identity-value
       action: action-value
       event-kind: event-kind-value
       risk: risk-value
       runtime-executed?: #f)))

(def (agentic-ai-lab-authorization-provider-engines provider)
  (unless (agentic-ai-lab-authorization-provider? provider)
    (error "invalid authorization Provider" provider))
  (.ref provider 'engines))
