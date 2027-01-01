;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later
(import (only-in "./config.ss" Config)
        (only-in "./types.ss" ScenarioScopeContract)
        (only-in "./objects.ss" Scenario.))
(export Published)

(.def (Published @ [] config)
  identity: 'tool-calling-agent-loop
  config: Config
  core: (.o scope-contract: ScenarioScopeContract
            exports: (.cc Scenario. 'config config))
  features: (.o))
