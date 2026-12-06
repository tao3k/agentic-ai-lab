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
        (only-in :std/string/misc string-prefix? string-suffix? string-trim)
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

(def +ignored-dir-names+
  '(".git" ".gerbil" ".jj" "node_modules" "target" "_build"))

(def (strip-trailing-slash-local (path : :string))
  (let ((n (string-length path)))
    (if (and (> n 0) (char=? (string-ref path (- n 1)) #\/))
      (strip-trailing-slash-local (substring path 0 (- n 1)))
      path)))

(def (any-segment-escape? segs)
  (cond
    ((null? segs) #f)
    ((or (string=? (car segs) "..") (string=? (car segs) ".")) #t)
    (else (any-segment-escape? (cdr segs)))))

(def (verify-confined-root-dir! (workspace-root : :string) (rel-root : :string))
  (let* ((clean (strip-trailing-slash-local (string-trim rel-root)))
         (segs (filter (lambda (s) (not (string-empty? s)))
                       (string-split clean #\/))))
    (when (or (null? segs)
              (char=? (string-ref clean 0) #\/)
              (any-segment-escape? segs))
      (error "document governance root escapes workspace confinement" rel-root))
    (let loop ((rest segs) (cur workspace-root))
      (if (null? rest)
        cur
        (let* ((seg (car rest))
               (next (path-expand seg cur)))
          (unless (file-exists? next)
            (error "document governance root does not exist" rel-root next))
          (let ((kind (file-info-type (file-info next #f))))
            (unless (eq? kind 'directory)
              (error "document governance root segment must be a real non-symlink directory"
                     rel-root seg kind))
            (loop (cdr rest) next)))))))

(def (confined-dir? p) => :boolean
  (and (file-exists? p) (eq? (file-info-type (file-info p #f)) 'directory)))

(def (confined-regular? p) => :boolean
  (and (file-exists? p) (eq? (file-info-type (file-info p #f)) 'regular)))

(def (walk-confined-matching abs-dir rel-prefix pred?)
  (if (not (confined-dir? abs-dir))
    '()
    (let ((entries (list-sort string<? (directory-files abs-dir))))
      (let loop ((rest entries) (acc '()))
        (if (null? rest)
          (reverse acc)
          (let* ((name (car rest))
                 (full (path-expand name abs-dir))
                 (rel (if (string-empty? rel-prefix) name (string-append rel-prefix "/" name))))
            (cond
              ((or (string-prefix? "." name) (member name +ignored-dir-names+))
               (loop (cdr rest) acc))
              ((confined-dir? full)
               (loop (cdr rest)
                     (append (reverse (walk-confined-matching full rel pred?)) acc)))
              ((and (confined-regular? full) (pred? name))
               (loop (cdr rest) (cons (cons rel full) acc)))
              (else (loop (cdr rest) acc)))))))))

(def (discover-primary-module-rels (workspace-root : :string) (modules-root : :string))
  (let* ((mods-dir (verify-confined-root-dir! workspace-root modules-root))
         (children (list-sort string<? (directory-files mods-dir))))
    (let loop ((rest children) (acc '()))
      (if (null? rest)
        (reverse acc)
        (let* ((name (car rest))
               (full (path-expand name mods-dir)))
          (cond
            ((or (string-prefix? "." name) (not (confined-dir? full)))
             (loop (cdr rest) acc))
            ((confined-regular? (path-expand "interface.ss" full))
             (loop (cdr rest) (cons name acc)))
            (else
             (let* ((ifaces (walk-confined-matching full name (lambda (fn) (string=? fn "interface.ss"))))
                    (sub-rels
                     (map (lambda (p)
                            (let ((s (car p)))
                              (substring s 0 (- (string-length s) (string-length "/interface.ss")))))
                          ifaces)))
               (loop (cdr rest) (append (reverse sub-rels) acc))))))))))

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
