;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;;
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; User Interface reusable Profile library: Tool Calling control plane.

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
   (yuanxu-semantic-identity 'user-interface 'tool-calling)
   profiles:
   (yuanxu-module-profiles
    (yuanxu-profile-export 'tool-request (.ref defaults 'tool-request))
    (yuanxu-profile-export 'tool-schema (.ref defaults 'tool-schema))
    (yuanxu-profile-export 'tool-permission (.ref defaults 'tool-permission))
    (yuanxu-profile-export 'sandbox-scope (.ref defaults 'sandbox-scope))
    (yuanxu-profile-export 'argument-validation (.ref defaults 'argument-validation))
    (yuanxu-profile-export 'untrusted-observation (.ref defaults 'untrusted-observation))
    (yuanxu-profile-export 'tool-cooldown (.ref defaults 'tool-cooldown))
    (yuanxu-profile-export 'result-contract (.ref defaults 'result-contract))
    (yuanxu-profile-export 'runtime-binding (.ref defaults 'runtime-binding))
    (yuanxu-profile-export 'receipt-gate (.ref defaults 'receipt-gate))
    (yuanxu-profile-export 'observability (.ref defaults 'observability)))))
