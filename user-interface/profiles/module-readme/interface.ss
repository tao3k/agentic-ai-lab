;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

(import (only-in :clan/poo/object .def .o .cc)
        (only-in "./config.ss" Config)
        (only-in "./types.ss" ModuleReadmeScopeContract)
        (only-in "./objects.ss" ModuleReadmeScope.))

(export ModuleReadme)

(.def (ModuleReadme @ [] config)
  identity: 'module-readme
  config: Config
  core: (.o scope-contract: ModuleReadmeScopeContract
            exports: (.cc ModuleReadmeScope. 'config config))
  features: (.o))
