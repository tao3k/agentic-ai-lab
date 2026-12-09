;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later
(import (only-in "./types.ss" ConfigContract))
(export Config)

;; L1 data layer: values live in langchain.json, decoded through ConfigContract.
;; Both .def and json-proto come from Yuanxu's built-in config role prelude.
(def Base (json-proto ConfigContract "./langchain.json"))

(.def (Config @ [Base]))
