;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;;
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Boundary: sandbox policy core owns shared policy facts that backend and
;;; profile modules inherit through POO object composition.
;;; Invariant: core policy defaults must remain backend-neutral and safe for
;;; module loader reuse.

(import :gerbil/core
        (only-in :clan/poo/object .ref .slot? object?))

(export agentic-ai-lab-sandbox-backend-capability-kind
        agentic-ai-lab-sandbox-backend-capability-registry-kind
        agentic-ai-lab-sandbox-backend-capability-registry-diagnostic-kind
        agentic-ai-lab-sandbox-backend-capability-registry-validation-kind
        agentic-ai-lab-sandbox-profile-policy-kind
        agentic-ai-lab-sandbox-profile-policy-diagnostic-kind
        agentic-ai-lab-sandbox-profile-policy-validation-kind
        agentic-ai-lab-sandbox-profile-policy-projection-kind
        agentic-ai-lab-sandbox-profile-policy-option
        agentic-ai-lab-sandbox-profile-policy-option?
        agentic-ai-lab-sandbox-policy-value-index
        agentic-ai-lab-sandbox-policy-object-kind?
        agentic-ai-lab-sandbox-profile-policy-object-slot/default)

;; agentic-ai-lab-sandbox-backend-capability-kind
;;   : AgenticAILabSandboxBackendCapabilityKindId
;;   | type AgenticAILabSandboxBackendCapabilityKindId = String
;;   | doc m%
;;       Stable schema kind for backend capability POO objects.
;;
;;       # Examples
;;       ```scheme
;;       agentic-ai-lab-sandbox-backend-capability-kind
;;       ;; => "agentic-ai-lab.sandbox.backend-capability.v1"
;;       ```
(defconst agentic-ai-lab-sandbox-backend-capability-kind
  "agentic-ai-lab.sandbox.backend-capability.v1")

;; agentic-ai-lab-sandbox-backend-capability-registry-kind
;;   : AgenticAILabSandboxBackendCapabilityRegistryKindId
;;   | type AgenticAILabSandboxBackendCapabilityRegistryKindId = String
;;   | doc m%
;;       Stable schema kind for backend capability registry POO objects.
;;
;;       # Examples
;;       ```scheme
;;       agentic-ai-lab-sandbox-backend-capability-registry-kind
;;       ;; => "agentic-ai-lab.sandbox.backend-capability-registry.v1"
;;       ```
(defconst agentic-ai-lab-sandbox-backend-capability-registry-kind
  "agentic-ai-lab.sandbox.backend-capability-registry.v1")

;; agentic-ai-lab-sandbox-backend-capability-registry-diagnostic-kind
;;   : String
;;   | contract: stable schema id for backend capability registry diagnostics
;;   | result: literal kind string emitted in projected diagnostic alists
;;   | doc m%
;;       # Examples
;;
;;       ```scheme
;;       agentic-ai-lab-sandbox-backend-capability-registry-diagnostic-kind
;;       ;; => "agentic-ai-lab.sandbox.backend-capability-registry.diagnostic.v1"
;;       ```
;;     %
(defconst agentic-ai-lab-sandbox-backend-capability-registry-diagnostic-kind
  "agentic-ai-lab.sandbox.backend-capability-registry.diagnostic.v1")

;; agentic-ai-lab-sandbox-backend-capability-registry-validation-kind
;;   : String
;;   | contract: stable schema id for backend capability registry validations
;;   | result: literal kind string emitted in registry validation receipts
;;   | doc m%
;;       # Examples
;;
;;       ```scheme
;;       agentic-ai-lab-sandbox-backend-capability-registry-validation-kind
;;       ;; => "agentic-ai-lab.sandbox.backend-capability-registry.validation.v1"
;;       ```
;;     %
(defconst agentic-ai-lab-sandbox-backend-capability-registry-validation-kind
  "agentic-ai-lab.sandbox.backend-capability-registry.validation.v1")

;; agentic-ai-lab-sandbox-profile-policy-kind
;;   : AgenticAILabSandboxProfilePolicyKindId
;;   | type AgenticAILabSandboxProfilePolicyKindId = String
;;   | doc m%
;;       Stable schema kind for profile policy POO objects.
;;
;;       # Examples
;;       ```scheme
;;       agentic-ai-lab-sandbox-profile-policy-kind
;;       ;; => "agentic-ai-lab.sandbox.profile-policy.v1"
;;       ```
(defconst agentic-ai-lab-sandbox-profile-policy-kind
  "agentic-ai-lab.sandbox.profile-policy.v1")

;; agentic-ai-lab-sandbox-profile-policy-diagnostic-kind
;;   : AgenticAILabSandboxProfilePolicyDiagnosticKindId
;;   | type AgenticAILabSandboxProfilePolicyDiagnosticKindId = String
;;   | doc m%
;;       Stable schema kind for profile policy diagnostic POO objects.
;;
;;       # Examples
;;       ```scheme
;;       agentic-ai-lab-sandbox-profile-policy-diagnostic-kind
;;       ;; => "agentic-ai-lab.sandbox.profile-policy.diagnostic.v1"
;;       ```
(defconst agentic-ai-lab-sandbox-profile-policy-diagnostic-kind
  "agentic-ai-lab.sandbox.profile-policy.diagnostic.v1")

;; agentic-ai-lab-sandbox-profile-policy-validation-kind
;;   : AgenticAILabSandboxProfilePolicyValidationKindId
;;   | type AgenticAILabSandboxProfilePolicyValidationKindId = String
;;   | doc m%
;;       Stable schema kind for profile policy validation receipts.
;;
;;       # Examples
;;       ```scheme
;;       agentic-ai-lab-sandbox-profile-policy-validation-kind
;;       ;; => "agentic-ai-lab.sandbox.profile-policy.validation.v1"
;;       ```
(defconst agentic-ai-lab-sandbox-profile-policy-validation-kind
  "agentic-ai-lab.sandbox.profile-policy.validation.v1")

;; agentic-ai-lab-sandbox-profile-policy-projection-kind
;;   : AgenticAILabSandboxProfilePolicyProjectionKindId
;;   | type AgenticAILabSandboxProfilePolicyProjectionKindId = String
;;   | doc m%
;;       Stable schema kind for non-executing profile policy projections.
;;
;;       # Examples
;;       ```scheme
;;       agentic-ai-lab-sandbox-profile-policy-projection-kind
;;       ;; => "agentic-ai-lab.sandbox.profile-policy.projection.v1"
;;       ```
(defconst agentic-ai-lab-sandbox-profile-policy-projection-kind
  "agentic-ai-lab.sandbox.profile-policy.projection.v1")

;;; Profile policy options share the same row shape across sandbox backends.
;;; - Keep kind/value/default metadata construction centralized for backend and profile helpers.
(def (agentic-ai-lab-sandbox-profile-policy-option (options : :list) (key : :symbol) default-value)
  (let (entry (assoc key options))
    (if entry (cdr entry) default-value)))

(def (agentic-ai-lab-sandbox-profile-policy-option? (options : :list) (key : :symbol)) => :boolean
  (if (assoc key options) #t #f))

(def (agentic-ai-lab-sandbox-policy-value-index (vals : :list))
  (let (index (make-hash-table))
    (for-each
     (lambda (value)
       (hash-put! index value #t))
     vals)
    index))

(def (agentic-ai-lab-sandbox-policy-object-kind? value (kind : :string)) => :boolean
  (if (and (object? value)
           (.slot? value 'kind)
           (equal? (.ref value 'kind) kind))
    #t #f))

(def (agentic-ai-lab-sandbox-profile-policy-object-slot/default object
                                                           (key : :symbol)
                                                           default-value)
  (if (and (object? object) (.slot? object key))
    (.ref object key)
    default-value))
