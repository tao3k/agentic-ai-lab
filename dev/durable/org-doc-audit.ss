;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Heap-fenced CLI entrypoint for multi-repo Org document governance auditing.
;;; Loads `Profiles/document` through Yuanxu's official `yuanxu-load-modules`
;;; loader and emits a compact structured summary without mutating any document.

(import (only-in :clan/poo/object .get .ref)
        (only-in :std/list/list filter take)
        (only-in :std/string/misc string-prefix?)
        (only-in :tao3k/yuanxu/module-system/interface yuanxu-load-modules))

(export main)

(def (sample-violating-files repo-receipt rule-id (limit 25))
  (let ((matches
         (filter
          (lambda (r)
            (let loop ((ds (.ref r 'diagnostics)))
              (cond
                ((null? ds) #f)
                ((string=? (.ref (car ds) 'rule-id) rule-id) #t)
                (else (loop (cdr ds))))))
          (.ref repo-receipt 'receipts))))
    (let ((shown (if (> (length matches) limit) (take matches limit) matches)))
      (values (length matches)
              (map (lambda (r)
                     (let* ((ds (filter (lambda (d) (string=? (.ref d 'rule-id) rule-id))
                                        (.ref r 'diagnostics)))
                            (subjects (filter string? (map (lambda (d) (.ref d 'subject)) ds))))
                       (cons (.ref r 'rel-path) subjects)))
                   shown)))))

(def (print-repo-summary repo-key rr)
  (displayln "=== REPO: " repo-key
             " (owner=" (.ref rr 'owner-repo)
             " mode=" (.ref rr 'mode)
             " passed=" (.ref rr 'passed?) ") ===")
  (displayln "  roots: " (.ref rr 'roots))
  (displayln "  total=" (.ref rr 'total-documents)
             " clean=" (.ref rr 'clean-documents)
             " violating=" (.ref rr 'violating-documents)
             " errors=" (.ref rr 'total-errors)
             " warnings=" (.ref rr 'total-warnings))
  (displayln "  rule-breakdown:")
  (for-each
   (lambda (pair)
     (displayln "    - " (car pair) ": " (cdr pair)))
   (.ref rr 'rule-breakdown))
  (for-each
   (lambda (focus-suffix)
     (let* ((rid (if (string-prefix? "org." focus-suffix)
                   focus-suffix
                   (string-append (symbol->string repo-key) "." focus-suffix))))
       (let-values (((total samples) (sample-violating-files rr rid 30)))
         (when (> total 0)
           (displayln "  samples[" rid "] (" (length samples) "/" total "):")
           (for-each
            (lambda (entry)
              (displayln "    * " (car entry)
                         (if (pair? (cdr entry))
                           (string-append " -> " (string-join (cdr entry) ", "))
                           "")))
            samples)))))
   '("term-isolation" "link-confinement" "duplicate-spec"
     "org.parse-error" "org.workspace-symlink" "org.file-too-large")))

(def (main . args)
  (let* ((workspace (if (and (pair? args) (not (string-empty? (car args))))
                      (car args)
                      "."))
         (init-path
          (if (string=? workspace ".")
            (path-expand "dev/durable/org-doc-audit-init.ss" (path-normalize "."))
            (path-expand "init.ss" (path-normalize workspace))))
         (view (yuanxu-load-modules init-path))
         (doc-scope (.get view modules Profiles document))
         (receipt ((.get doc-scope validate-workspace) workspace)))
    (displayln "ORG-DOC-AUDIT-START workspace=" (.ref receipt 'workspace-root)
               " repos=" (.ref receipt 'repo-order)
               " total=" (.ref receipt 'total-documents)
               " clean=" (.ref receipt 'clean-documents)
               " violating=" (.ref receipt 'violating-documents)
               " passed=" (.ref receipt 'passed?)
               " action-authority=" (.ref receipt 'action-authority?))
    (let ((repo-receipts (.ref receipt 'repo-receipts)))
      (for-each
       (lambda (rk)
         (print-repo-summary rk (.ref repo-receipts rk)))
       (.ref receipt 'repo-order)))
    (displayln "ORG-DOC-AUDIT-OK passed=" (.ref receipt 'passed?))
    (unless (.ref receipt 'passed?)
      (exit 1))))
