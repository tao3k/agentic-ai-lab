;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;;
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; User Interface reusable Profile library: LangGraph-style state graph.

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
   (yuanxu-semantic-identity 'user-interface 'langgraph)
   profiles:
   (yuanxu-module-profiles
    (yuanxu-profile-export 'session (.ref defaults 'session))
    (yuanxu-profile-export 'state (.ref defaults 'state))
    (yuanxu-profile-export 'router (.ref defaults 'router))
    (yuanxu-profile-export 'agent-node (.ref defaults 'agent-node))
    (yuanxu-profile-export 'tool-node (.ref defaults 'tool-node))
    (yuanxu-profile-export 'bounded-loop (.ref defaults 'bounded-loop))
    (yuanxu-profile-export 'runtime-handoff (.ref defaults 'runtime-handoff)))))
