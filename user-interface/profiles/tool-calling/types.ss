;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later
(import (only-in :clan/poo/object .cc)
        (only-in :clan/poo/type Record Symbol)
        (only-in :tao3k/yuanxu/module-system/authoring/roles SemanticModuleContract))
(export ScopeContract ProfileEntryContract ConfigContract)

(def ProfileEntryContract
  (Record identity: (list Symbol)
          name: (list Symbol)
          contract: (list Symbol)
          policy: (list Symbol)))

(def ConfigContract
  (Record tool-request: (list ProfileEntryContract)
          tool-schema: (list ProfileEntryContract)
          tool-permission: (list ProfileEntryContract)
          sandbox-scope: (list ProfileEntryContract)
          argument-validation: (list ProfileEntryContract)
          untrusted-observation: (list ProfileEntryContract)
          tool-cooldown: (list ProfileEntryContract)
          result-contract: (list ProfileEntryContract)
          runtime-binding: (list ProfileEntryContract)
          receipt-gate: (list ProfileEntryContract)
          observability: (list ProfileEntryContract)))

(def ScopeContract
  (.cc (Record defaults: (list ConfigContract)
               profile: (list SemanticModuleContract))
       identity: 'profiles/tool-calling))
