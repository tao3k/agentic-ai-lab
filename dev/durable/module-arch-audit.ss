;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Thin heap-fenced Scheme CLI entrypoint for `just check-module-architecture`.
;;; Loads the project's own Real-Case Profile `Profiles/module-architecture`
;;; through Yuanxu's official `yuanxu-load-modules` loader; zero hardcoded data.

(import (only-in :clan/poo/object .get .ref)
        (only-in :tao3k/yuanxu/module-system/interface yuanxu-load-modules))

(export main)

(def (main . args)
  (let* ((workspace (path-normalize (if (pair? args) (car args) ".")))
         (init-path (path-expand "dev/durable/org-doc-audit-init.ss" workspace))
         (view (yuanxu-load-modules init-path))
         (scope (.get view modules Profiles module-architecture))
         (receipt ((.get scope audit-workspace) workspace)))
    (displayln "GATE-2-MODULE-ARCHITECTURE: scanned_files=" (.ref receipt 'scanned-files)
               " procedures=" (.ref receipt 'procedures)
               " modules=" (.ref receipt 'modules)
               " primary_readmes=" (.ref receipt 'primary-readmes)
               " exemptions=" (.ref receipt 'exemptions)
               " enforced_violations=" (.ref receipt 'enforced-violations))
    (if (.ref receipt 'passed?)
      (displayln "GATE-2-MODULE-ARCHITECTURE-OK violations=0")
      (begin
        (displayln "VIOLATIONS:")
        (for-each (lambda (v) (displayln "  - " v)) (.ref receipt 'violations))
        (exit 1)))))
