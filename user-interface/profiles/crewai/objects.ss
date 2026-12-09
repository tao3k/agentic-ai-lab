;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;;
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; User Interface reusable Profile library: CrewAI-style multi-agent crew.

(import (only-in :clan/poo/object .def .ref)
        (only-in :clan/poo/type validate)
        (only-in :tao3k/yuanxu/module-system/schema/relations yuanxu-semantic-identity)
        (only-in :tao3k/yuanxu/module-system/authoring/roles
                 yuanxu-semantic-module)
        (only-in :tao3k/yuanxu/profile-composition/profile-bundle
                 yuanxu-profile-export
                 yuanxu-module-profiles)
        (only-in "./types.ss" ConfigContract))

(export Profile.)

(.def (Profile. @ [] config defaults)
  defaults: (validate ConfigContract config)
  profile:
  (yuanxu-semantic-module
   (yuanxu-semantic-identity 'user-interface 'crewai)
   profiles:
   (yuanxu-module-profiles
    (yuanxu-profile-export 'agent (.ref defaults 'agent))
    (yuanxu-profile-export 'task (.ref defaults 'task))
    (yuanxu-profile-export 'crew (.ref defaults 'crew))
    (yuanxu-profile-export 'planning (.ref defaults 'planning))
    (yuanxu-profile-export 'memory (.ref defaults 'memory))
    (yuanxu-profile-export 'knowledge (.ref defaults 'knowledge))
    (yuanxu-profile-export 'sequential-process (.ref defaults 'sequential-process))
    (yuanxu-profile-export 'hierarchical-process (.ref defaults 'hierarchical-process))
    (yuanxu-profile-export 'flow-state (.ref defaults 'flow-state))
    (yuanxu-profile-export 'flow-router (.ref defaults 'flow-router))
    (yuanxu-profile-export 'flow-persist (.ref defaults 'flow-persist))
    (yuanxu-profile-export 'guardrail (.ref defaults 'guardrail))
    (yuanxu-profile-export 'human-input (.ref defaults 'human-input))
    (yuanxu-profile-export 'observability (.ref defaults 'observability))
    (yuanxu-profile-export 'runtime-handoff (.ref defaults 'runtime-handoff)))))
