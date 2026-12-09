;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Minimal Yuanxu selection entrypoint for `just org-context-audit-docs`.
;;; Selects ONLY `Profiles (document)` + `YuanxuModules (json-schema)` so
;;; workspace Org document auditing starts in seconds without loading unrelated
;;; business modules.

(import (only-in :tao3k/yuanxu/lang yuanxu!))

(yuanxu!
  :load-modules "../../user-interface/profiles" mode: explicit mount: Profiles
  (document)
  (module-readme)
  (module-architecture)
  (repo-contracts)
  :load-modules (from: :tao3k/yuanxu/init ModulesSource)
  mode: explicit mount: YuanxuModules
  (json-schema))
