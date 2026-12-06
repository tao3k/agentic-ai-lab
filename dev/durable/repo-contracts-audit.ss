;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Thin heap-fenced Scheme CLI entrypoint for repository-level contracts
;;; (`just ci-contracts`, `just check-license-contract`, `just check-version-contract`,
;;; `just check-namespace-contract`, `just check-scheme-modularity`, `just check-org-modularity`).
;;; Loads `Profiles/repo-contracts` via Yuanxu's official `yuanxu-load-modules`.

(import (only-in :clan/poo/object .get .ref)
        (only-in :tao3k/yuanxu/module-system/interface yuanxu-load-modules))

(export main)

(def (report-license! r)
  (if (.ref r 'passed?)
    (displayln "license-contract: ok (" (.ref r 'file-count) " project files, "
               (.ref r 'submodule-count) " submodules excluded, "
               (.ref r 'license-expression) ")")
    (begin
      (for-each (lambda (e) (displayln "license-contract: " e)) (.ref r 'errors))
      (exit 1))))

(def (report-version! r)
  (if (.ref r 'passed?)
    (displayln "version-contract: ok (" (.ref r 'version) ")")
    (begin
      (for-each (lambda (e) (displayln "version-contract: " e)) (.ref r 'errors))
      (exit 1))))

(def (report-namespace! r)
  (if (.ref r 'passed?)
    (displayln "namespace-contract: ok (" (.ref r 'file-count) " files; original evidence excluded)")
    (begin
      (for-each (lambda (e) (displayln "namespace-contract: " e)) (.ref r 'errors))
      (exit 1))))

(def (report-scheme-modularity! r)
  (displayln "SCHEME-MODULARITY-SCAN files=" (.ref r 'total-files)
             " threshold=" (.ref r 'threshold)
             " oversized=" (.ref r 'oversized-count))
  (for-each (lambda (item)
              (displayln "  OVERSIZED " (cdr item) " " (car item)))
            (.ref r 'oversized))
  (unless (.ref r 'passed?)
    (exit 1)))

(def (report-org-modularity! r)
  (displayln "ORG-MODULARITY-SCAN files=" (.ref r 'total-files)
             " threshold=" (.ref r 'threshold)
             " oversized=" (.ref r 'oversized-count)
             " actionable=" (.ref r 'actionable-count)
             " frozen_exempt=" (.ref r 'frozen-exempt-count))
  (for-each (lambda (item)
              (displayln "  [" (if (caddr item) "FROZEN-EXEMPT" "ACTIONABLE") "] "
                         (cadr item) " lines  " (car item)))
            (.ref r 'oversized))
  (unless (.ref r 'passed?)
    (exit 1)))

(def (main . args)
  (let* ((cmd (if (pair? args) (car args) "--all"))
         (rest (if (pair? args) (cdr args) '()))
         (workspace (path-normalize "."))
         (init-path (path-expand "dev/durable/org-doc-audit-init.ss" workspace))
         (view (yuanxu-load-modules init-path))
         (scope (.get view modules Profiles repo-contracts)))
    (cond
      ((string=? cmd "--all")
       (let ((r ((.get scope audit-all) workspace)))
         (report-license! (.ref r 'license))
         (report-version! (.ref r 'version))
         (report-namespace! (.ref r 'namespace))
         (report-scheme-modularity! (.ref r 'scheme-modularity))
         (report-org-modularity! (.ref r 'org-modularity))))
      ((string=? cmd "--license")
       (report-license! ((.get scope audit-license) workspace)))
      ((string=? cmd "--version")
       (report-version! ((.get scope audit-version) workspace)))
      ((string=? cmd "--namespace")
       (report-namespace! ((.get scope audit-namespace) workspace)))
      ((string=? cmd "--scheme-modularity")
       (let ((max-l (and (pair? rest) (string->number (car rest)))))
         (report-scheme-modularity!
          (if max-l
            ((.get scope audit-scheme-modularity) workspace max-l)
            ((.get scope audit-scheme-modularity) workspace)))))
      ((string=? cmd "--org-modularity")
       (let ((max-l (and (pair? rest) (string->number (car rest)))))
         (report-org-modularity!
          (if max-l
            ((.get scope audit-org-modularity) workspace max-l)
            ((.get scope audit-org-modularity) workspace)))))
      (else
       (error "usage: repo-contracts-audit.ss [--all|--license|--version|--namespace|--scheme-modularity [N]|--org-modularity [N]]" args)))))
