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
  (Record session: (list ProfileEntryContract)
          state: (list ProfileEntryContract)
          router: (list ProfileEntryContract)
          agent-node: (list ProfileEntryContract)
          tool-node: (list ProfileEntryContract)
          bounded-loop: (list ProfileEntryContract)
          runtime-handoff: (list ProfileEntryContract)))

(def ScopeContract
  (.cc (Record defaults: (list ConfigContract)
               profile: (list SemanticModuleContract))
       identity: 'profiles/langgraph))
