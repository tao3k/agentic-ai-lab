;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Boundary: confined workspace filesystem projection and drift verification
;;; for primary module `README.org` files.
;;; Invariant: decoupled from `orgize-fold` / `org-elements` so standalone AOT
;;; `module-readme-projector` links cleanly and executes in sub-second time.

(import (only-in :clan/poo/object .ref .slot? object<-alist)
        (only-in :std/list/list filter filter-map)
        (only-in :std/misc/ports read-all-as-string)
        (only-in :std/string/misc string-prefix? string-suffix?)
        "confined-fs.ss"
        "readme-projector.ss"
        (only-in "repo-contracts.ss" string-find-pos))

(export +ignored-dir-names+
        strip-trailing-slash-local
        verify-confined-root-dir!
        confined-dir?
        confined-regular?
        walk-confined-matching
        discover-primary-module-rels
        org-module-readme-check-workspace
        org-module-readme-project-workspace!)

(def (read-scheme-forms-file (abs-path : :string))
  (scheme-source->forms (call-with-input-file abs-path read-all-as-string)))

(def (extract-domain-reference-tail (readme-path : :string))
  (if (not (confined-regular? readme-path))
    ""
    (let* ((text (call-with-input-file readme-path read-all-as-string))
           (idx (string-find-pos text "\n* Domain Reference\n")))
      (if (fixnum? idx)
        (substring text (+ idx 1) (string-length text))
        ""))))

(def (collect-workspace-module-entries (workspace-root : :string) (modules-root : :string)
                                       (package-prefix : :string) (mod-rel : :string))
  (let* ((mod-dir (path-expand (string-append modules-root "/" mod-rel) workspace-root))
         (canonical '("types.ss" "config.ss" "objects.ss" "func.ss" "syntax.ss" "exports.ss" "interface.ss"))
         (all-ss (walk-confined-matching mod-dir "" (lambda (fn) (string-suffix? ".ss" fn))))
         (ordered (append (filter (lambda (p) (member (car p) canonical)) all-ss)
                          (filter (lambda (p) (not (member (car p) canonical))) all-ss)))
         (base-entries (map (lambda (p) (cons (car p) (read-scheme-forms-file (cdr p)))) ordered))
         (iface-entry (assoc "interface.ss" base-entries))
         (desc (scheme-interface-descriptor (if iface-entry (cdr iface-entry) '())
                                            package-prefix: (string-append package-prefix modules-root "/")))
         (extra-entries
          (let loop ((imps (.ref desc 'extra-imports)) (acc '()))
            (if (null? imps)
              (reverse acc)
              (let* ((imp (car imps))
                     (sub-rel (string-append (substring imp (string-length package-prefix) (string-length imp)) ".ss"))
                     (ext-abs (path-expand sub-rel workspace-root)))
                (if (confined-regular? ext-abs)
                  (loop (cdr imps) (cons (cons sub-rel (read-scheme-forms-file ext-abs)) acc))
                  (loop (cdr imps) acc)))))))
    (append base-entries extra-entries)))

(def (collect-workspace-owner-tests (workspace-root : :string) (mod-rel : :string))
  (let* ((rel-base (if (string-prefix? "c-abi/" mod-rel)
                     (string-append "t/yanxu/CAbi/" (substring mod-rel 6 (string-length mod-rel)))
                     (string-append "t/yanxu/modules/" mod-rel)))
         (abs-dir (path-expand rel-base workspace-root)))
    (map car (walk-confined-matching abs-dir rel-base (lambda (fn) (string-suffix? "-test.ss" fn))))))

(def (render-workspace-module-readme config (workspace-root : :string) (mod-rel : :string))
  (let* ((owner-repo (symbol->string (.ref config 'owner-repo)))
         (modules-root (if (.slot? config 'modules-root) (.ref config 'modules-root) "modules"))
         (init-mod (.ref config 'init-module-path))
         (init-exp (.ref config 'init-exports-symbol))
         (pkg-pfx (.ref config 'package-prefix))
         (preserve-list (if (.slot? config 'preserve-domain-notes) (.ref config 'preserve-domain-notes) '()))
         (boundaries (.ref config 'boundaries))
         (mod-sym (string->symbol mod-rel))
         (boundary (if (.slot? boundaries mod-sym)
                     (.ref boundaries mod-sym)
                     "Pure POO + functional library module."))
         (readme-path (path-expand (string-append modules-root "/" mod-rel "/README.org") workspace-root))
         (entries (collect-workspace-module-entries workspace-root modules-root pkg-pfx mod-rel))
         (tests (collect-workspace-owner-tests workspace-root mod-rel))
         (preserved (if (member mod-rel preserve-list) (extract-domain-reference-tail readme-path) "")))
    (project-module-readme-org mod-rel entries
                               owner-repo: owner-repo
                               init-module-path: init-mod
                               init-exports-symbol: init-exp
                               boundary: boundary
                               owner-tests: tests
                               preserved-tail: preserved)))

(def (org-module-readme-check-workspace config (workspace-root : :string))
  (let* ((norm-root (path-normalize workspace-root))
         (modules-root (if (.slot? config 'modules-root) (.ref config 'modules-root) "modules"))
         (mods (discover-primary-module-rels norm-root modules-root))
         (drifted
          (filter-map
           (lambda (mod-rel)
             (let* ((readme-path (path-expand (string-append modules-root "/" mod-rel "/README.org") norm-root))
                    (expected (render-workspace-module-readme config norm-root mod-rel))
                    (current (if (confined-regular? readme-path)
                               (call-with-input-file readme-path read-all-as-string)
                               "")))
               (and (not (string=? current expected))
                    (string-append modules-root "/" mod-rel "/README.org"))))
           mods)))
    (object<-alist
     (list (cons 'kind 'context.module-readme-check-receipt.v1)
           (cons 'workspace-root norm-root)
           (cons 'module-count (length mods))
           (cons 'drifted-count (length drifted))
           (cons 'drifted drifted)
           (cons 'passed? (null? drifted))
           (cons 'action-authority? #f)))))

(def (org-module-readme-project-workspace! config (workspace-root : :string))
  (let* ((norm-root (path-normalize workspace-root))
         (modules-root (if (.slot? config 'modules-root) (.ref config 'modules-root) "modules"))
         (mods (discover-primary-module-rels norm-root modules-root)))
    (for-each
     (lambda (mod-rel)
       (let* ((readme-path (path-expand (string-append modules-root "/" mod-rel "/README.org") norm-root))
              (rendered (render-workspace-module-readme config norm-root mod-rel)))
         (call-with-output-file readme-path (lambda (port) (display rendered port)))))
     mods)
    (object<-alist
     (list (cons 'kind 'context.module-readme-project-receipt.v1)
           (cons 'workspace-root norm-root)
           (cons 'module-count (length mods))
           (cons 'written-count (length mods))
           (cons 'action-authority? #f)))))
