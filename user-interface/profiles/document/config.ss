;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

(import (only-in "./types.ss" OrgDocGovernanceConfigContract))
(export Config)

;; L1 data layer: multi-repo Org document governance lives in document.json,
;; decoded through OrgDocGovernanceConfigContract.
;; Both .def and json-proto come from Yuanxu's built-in config role prelude.
;; Add layers (e.g. enforce overrides) by extending the parent list; leftmost wins.
(def Base (json-proto OrgDocGovernanceConfigContract "./document.json"))

(.def (Config @ [Base]))
