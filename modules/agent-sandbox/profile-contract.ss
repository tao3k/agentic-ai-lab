;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;;
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Boundary: Type/Contract owner for inert sandbox profile recipes.
;;; Invariant: profile objects are semantic POO values; rows are projections.

(import (only-in :clan/poo/object .ref .slot? object?)
        (only-in :tao3k/yuanxu/module-system/schema/slot-contracts
                 yuanxu-contract-slot
                 yuanxu-contract-value-type
                 yuanxu-object-contract
                 yuanxu-object-contract->alist)
        (only-in :clan/poo/type element? validate))

(export agentic-ai-lab-sandbox-profile-kind
        AgenticAILabSandboxProfileContract
        agentic-ai-lab-sandbox-profile-contract-admitted?
        agentic-ai-lab-sandbox-profile-type-contract->alist
        agentic-ai-lab-require-sandbox-profile-contract!)

;; Kind ids remain boundary vocabulary. They do not select a runtime backend.
(def agentic-ai-lab-sandbox-profile-kind
  "agentic-ai-lab.agent-sandbox.user-profile.v1")

(def (agentic-ai-lab-sandbox-profile-object? value) => :boolean
  (if (and (object? value)
           (.slot? value 'kind)
           (equal? (.ref value 'kind) agentic-ai-lab-sandbox-profile-kind))
    #t
    #f))

(def (agentic-ai-lab-sandbox-profile-kind-value? value) => :boolean
  (equal? value agentic-ai-lab-sandbox-profile-kind))

(def AgenticAILabSandboxProfileKindType
  (yuanxu-contract-value-type
   'PooSandboxProfileKind
   agentic-ai-lab-sandbox-profile-kind-value?
   'String
   'sandbox-profile-kind))

(def AgenticAILabSandboxProfileSymbolType
  (yuanxu-contract-value-type 'Symbol symbol? 'Symbol))

(def AgenticAILabSandboxProfileListType
  (yuanxu-contract-value-type 'List list? 'List))

(def (agentic-ai-lab-sandbox-profile-slot (key : :symbol)
                                          (slot : :symbol)
                                          (value-type :~ object?)
                                          (metadata : :list))
  (yuanxu-contract-slot key slot value-type #t metadata))

(def +agentic-ai-lab-sandbox-profile-slots+
  (list
   (agentic-ai-lab-sandbox-profile-slot
    'sandbox.profile/kind 'kind AgenticAILabSandboxProfileKindType
    '((scope . agent-sandbox) (owned-by . profile-contract)))
   (agentic-ai-lab-sandbox-profile-slot
    'sandbox.profile/name 'name AgenticAILabSandboxProfileSymbolType
    '((scope . agent-sandbox) (owned-by . user-declaration)))
   (agentic-ai-lab-sandbox-profile-slot
    'sandbox.profile/backend-kind 'backend-kind AgenticAILabSandboxProfileSymbolType
    '((scope . sandbox-core) (owned-by . module-config)))
   (agentic-ai-lab-sandbox-profile-slot
    'sandbox.profile/backend-ref 'backend-ref AgenticAILabSandboxProfileSymbolType
    '((scope . sandbox-core) (owned-by . module-config)))
   (agentic-ai-lab-sandbox-profile-slot
    'sandbox.profile/network-policy 'network-policy AgenticAILabSandboxProfileListType
    '((scope . sandbox-core) (projection . network)))
   (agentic-ai-lab-sandbox-profile-slot
    'sandbox.profile/capabilities 'capabilities AgenticAILabSandboxProfileListType
    '((scope . sandbox-core) (projection . capabilities)))
   (agentic-ai-lab-sandbox-profile-slot
    'sandbox.profile/resource-policy 'resource-policy AgenticAILabSandboxProfileListType
    '((scope . sandbox-core) (projection . resources)))
   (agentic-ai-lab-sandbox-profile-slot
    'sandbox.profile/metadata 'metadata AgenticAILabSandboxProfileListType
    '((scope . agent-sandbox) (projection . metadata)))))

(def AgenticAILabSandboxProfileContract
  (yuanxu-object-contract
   'PooSandboxProfileContract
   'agent-sandbox
   'PooSandboxProfile
   agentic-ai-lab-sandbox-profile-object?
   +agentic-ai-lab-sandbox-profile-slots+

   '((semantic-owner . agent-sandbox)
     (runtime-executed . #f)
     (projection . sandbox-profile-recipe))))

(def (agentic-ai-lab-sandbox-profile-contract-admitted? profile) => :boolean
  (if (element? AgenticAILabSandboxProfileContract profile) #t #f))

;; : (-> Alist)
(def (agentic-ai-lab-sandbox-profile-type-contract->alist)
  (yuanxu-object-contract->alist AgenticAILabSandboxProfileContract))

;; : (-> PooSandboxProfile PooSandboxProfile)
(def (agentic-ai-lab-require-sandbox-profile-contract! profile)
  (validate AgenticAILabSandboxProfileContract profile))
