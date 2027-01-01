;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Boundary: confined workspace Gate 2 module architecture scanner decoupled
;;; from `org-edit/emit`, `org-modularize`, and `repo-contracts`.

(import (only-in :clan/poo/object .ref .slot? object<-alist)
        (only-in :std/misc/ports read-all-as-string)
        (only-in :std/string/misc string-suffix?)
        "confined-fs.ss"
        "arch-audit.ss")

(export org-module-architecture-audit-workspace)

(def (rel-dirname (rel : :string))
  (let ((parts (string-split rel #\/)))
    (if (or (null? parts) (null? (cdr parts)))
      ""
      (string-join (reverse (cdr (reverse parts))) "/"))))

(def (rel-basename (rel : :string))
  (let ((parts (string-split rel #\/)))
    (if (null? parts) "" (car (reverse parts)))))

(def (org-module-architecture-audit-workspace config (workspace-root : :string))
  (let* ((norm-root (path-normalize workspace-root))
         (mods-root (if (.slot? config 'modules-root) (.ref config 'modules-root) "modules"))
         (ui-root (if (.slot? config 'ui-root) (.ref config 'ui-root) ""))
         (user-path-subs (config->user-path-needles config))
         (mods-dir (verify-confined-root-dir! norm-root mods-root))
         (mod-ss-files (walk-confined-matching mods-dir "" (lambda (fn) (string-suffix? ".ss" fn))))
         (ui-files (if (and (string? ui-root) (not (string-empty? ui-root))
                            (confined-dir? (path-expand ui-root norm-root)))
                     (walk-confined-matching (verify-confined-root-dir! norm-root ui-root)
                                             ui-root
                                             (lambda (fn)
                                               (or (string-suffix? ".ss" fn)
                                                   (string-suffix? ".json" fn))))
                     '()))
         (primary-mods (discover-primary-module-rels norm-root mods-root))
         (module-dir-set (make-hash-table))
         (scanned-files 0)
         (total-procs 0)
         (viols '()))
    ;; 1. Audit all .ss files under modules-root
    (for-each
     (lambda (entry)
       (let* ((sub-rel (car entry))
              (abs-path (cdr entry))
              (full-rel (string-append mods-root "/" sub-rel))
              (role (rel-basename sub-rel))
              (mod-rel (rel-dirname sub-rel))
              (src (call-with-input-file abs-path read-all-as-string))
              (res (org-arch-audit-scheme-source full-rel role src config mod-rel: mod-rel)))
         (when (string=? role "interface.ss")
           (hash-put! module-dir-set mod-rel #t))
         (set! scanned-files (+ scanned-files 1))
         (set! total-procs (+ total-procs (.ref res 'procedure-count)))
         (for-each (lambda (v) (set! viols (cons v viols))) (.ref res 'violations))))
     mod-ss-files)
    ;; 2. Audit ui-root .ss and .json files for hardcoded user paths (Rule 4a)
    (for-each
     (lambda (entry)
       (let* ((rel (car entry))
              (abs-path (cdr entry))
              (src (call-with-input-file abs-path read-all-as-string))
              (leaks (org-arch-audit-text-leaks rel src user-path-subs "Rule-4a:hardcoded-user-path")))
         (set! scanned-files (+ scanned-files 1))
         (for-each (lambda (v) (set! viols (cons v viols))) leaks)))
     ui-files)
    ;; 3. Audit every primary module README.org via Orgize AST (Rule 5)
    (for-each
     (lambda (mod-rel)
       (let* ((iface-path (path-expand (string-append mods-root "/" mod-rel "/interface.ss") norm-root))
              (readme-path (path-expand (string-append mods-root "/" mod-rel "/README.org") norm-root))
              (iface-src (call-with-input-file iface-path read-all-as-string))
              (readme-src (if (confined-regular? readme-path)
                            (call-with-input-file readme-path read-all-as-string)
                            #f))
              (r-viols (org-arch-audit-module-readme mod-rel iface-src readme-src config)))
         (for-each (lambda (v) (set! viols (cons v viols))) r-viols)))
     primary-mods)
    (let ((ordered-viols (reverse viols)))
      (object<-alist
       (list (cons 'kind 'context.module-architecture-receipt.v1)
             (cons 'workspace-root norm-root)
             (cons 'scanned-files scanned-files)
             (cons 'procedures total-procs)
             (cons 'modules (hash-length module-dir-set))
             (cons 'primary-readmes (length primary-mods))
             (cons 'exemptions 0)
             (cons 'enforced-violations (length ordered-viols))
             (cons 'violations ordered-viols)
             (cons 'passed? (null? ordered-viols))
             (cons 'action-authority? #f))))))
