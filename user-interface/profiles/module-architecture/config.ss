;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

(import (only-in "./types.ss" ModuleArchitectureConfigContract))
(export Config)

;; L1 data layer: Agentic AI Lab's own Gate 2 architecture invariant rules live
;; in module-architecture.json, decoded via ModuleArchitectureConfigContract.
;; Both .def and json-proto come natively from Yuanxu's config role prelude.
(def Base (json-proto ModuleArchitectureConfigContract "./module-architecture.json"))

(.def (Config @ [Base]))
