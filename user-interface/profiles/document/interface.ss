;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

(import (only-in :clan/poo/object .def .o .cc)
        (only-in "./config.ss" Config)
        (only-in "./types.ss" OrgDocGovernanceScopeContract)
        (only-in "./objects.ss" DocGovernanceScope.))

(export Document)

(.def (Document @ [] config)
  identity: 'document
  config: Config
  core: (.o scope-contract: OrgDocGovernanceScopeContract
            exports: (.cc DocGovernanceScope. 'config config))
  features: (.o))
