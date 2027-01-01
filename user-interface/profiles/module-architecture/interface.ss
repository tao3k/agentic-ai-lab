;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

(import (only-in :clan/poo/object .def .o .cc)
        (only-in "./config.ss" Config)
        (only-in "./types.ss" ModuleArchitectureScopeContract)
        (only-in "./objects.ss" ModuleArchitectureScope.))

(export ModuleArchitecture)

(.def (ModuleArchitecture @ [] config)
  identity: 'module-architecture
  config: Config
  core: (.o scope-contract: ModuleArchitectureScopeContract
            exports: (.cc ModuleArchitectureScope. 'config config))
  features: (.o))
