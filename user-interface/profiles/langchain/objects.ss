;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;;
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; User Interface reusable Profile library: LangChain-style linear chain.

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
   (yuanxu-semantic-identity 'user-interface 'langchain)
   profiles:
   (yuanxu-module-profiles
    (yuanxu-profile-export 'memory (.ref defaults 'memory))
    (yuanxu-profile-export 'prompt (.ref defaults 'prompt))
    (yuanxu-profile-export 'model (.ref defaults 'model))
    (yuanxu-profile-export 'parser (.ref defaults 'parser))
    (yuanxu-profile-export 'no-tool (.ref defaults 'no-tool)))))
