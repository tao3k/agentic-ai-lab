;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

(import (only-in :clan/poo/object .def .o .cc)
        (only-in "./config.ss" Config)
        (only-in "./types.ss" RepoContractsScopeContract)
        (only-in "./objects.ss" RepoContractsScope.))

(export RepoContracts)

(.def (RepoContracts @ [] config)
  identity: 'repo-contracts
  config: Config
  core: (.o scope-contract: RepoContractsScopeContract
            exports: (.cc RepoContractsScope. 'config config))
  features: (.o))
