;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Thin heap-fenced Scheme CLI entrypoint for `just project-module-readmes`
;;; and `just check-module-readmes`.
;;; Loads the project's own Real-Case Profile `Profiles/module-readme` through
;;; Yuanxu's official `yuanxu-load-modules` loader; zero hardcoded project data.

(import (only-in :clan/poo/object .get .ref)
        (only-in :tao3k/yuanxu/module-system/interface yuanxu-load-modules))

(export main)

(def (main . args)
  (let* ((mode (if (pair? args) (car args) "--check"))
         (workspace (path-normalize "."))
         (init-path (path-expand "dev/durable/org-doc-audit-init.ss" workspace))
         (view (yuanxu-load-modules init-path))
         (scope (.get view modules Profiles module-readme)))
    (cond
      ((string=? mode "--write")
       (let ((receipt ((.get scope project-workspace!) workspace)))
         (displayln "SCHEME-MODULE-README-PROJECTOR-OK modules=" (.ref receipt 'module-count)
                    " written=" (.ref receipt 'written-count)
                    " mode=--write")))
      ((string=? mode "--check")
       (let ((receipt ((.get scope check-workspace) workspace)))
         (if (.ref receipt 'passed?)
           (displayln "SCHEME-MODULE-README-PROJECTOR-OK modules=" (.ref receipt 'module-count)
                      " drifted=0 mode=--check")
           (begin
             (displayln "SCHEME-MODULE-README-DRIFT count=" (.ref receipt 'drifted-count))
             (for-each (lambda (d) (displayln "  - " d)) (.ref receipt 'drifted))
             (exit 1)))))
      (else
       (error "usage: module-readme-projector.ss [--write|--check]" args)))))
