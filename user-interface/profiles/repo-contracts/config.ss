;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

(import (only-in "./types.ss" RepoContractsConfigContract))
(export Config)

;; L1 data layer: Agentic AI Lab's own repository license, version/ABI,
;; namespace/proof-pin, and Scheme/Org modularity contract targets live in
;; repo-contracts.json, decoded natively via Yuanxu's config role prelude.
(def Base (json-proto RepoContractsConfigContract "./repo-contracts.json"))

(.def (Config @ [Base]))
