;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later
(import (only-in :clan/poo/type validate)
        (only-in "./types.ss" ScenarioSpecContract))
(export Scenario.)

(.def (Scenario. @ [] config)
  name: (.ref (validate ScenarioSpecContract config) 'name)
  identity: (.ref (validate ScenarioSpecContract config) 'identity)
  stages: (.ref (validate ScenarioSpecContract config) 'stages))
