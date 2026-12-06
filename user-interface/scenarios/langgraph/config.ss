;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later
(import (only-in "./types.ss" ScenarioSpecContract))
(export Config)

;; L1 data layer decoded through ScenarioSpecContract.
;; Both .def and json-proto come natively from Yuanxu's built-in config role prelude.
(def Base (json-proto ScenarioSpecContract "./scenario.json"))

(.def (Config @ [Base]))
