;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later
(import (only-in "./types.ss" SandboxProfilesConfigContract))
(export Config)

;; L1 data layer: values live in sandbox.json, decoded through the Contract.
;; Both .def and json-proto come from Yuanxu's built-in config role prelude.
;; Add layers by extending the parent list; the leftmost parent wins. The
;; Contract admits the result once, at publication.
(def Base (json-proto SandboxProfilesConfigContract "./sandbox.json"))

(.def (Config @ [Base]))
