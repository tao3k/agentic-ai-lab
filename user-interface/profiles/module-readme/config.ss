;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

(import (only-in "./types.ss" ModuleReadmeProjectorConfigContract))
(export Config)

;; L1 data layer: Agentic AI Lab's own module README projection config lives in
;; module-readme.json, decoded via ModuleReadmeProjectorConfigContract.
;; Both .def and json-proto come natively from Yuanxu's config role prelude.
(def Base (json-proto ModuleReadmeProjectorConfigContract "./module-readme.json"))

(.def (Config @ [Base]))
