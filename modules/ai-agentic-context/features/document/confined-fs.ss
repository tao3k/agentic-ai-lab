;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Boundary: confined workspace filesystem primitives shared by document
;;; governance, module architecture, and README projection scanners.
;;; Invariant: ZERO Orgize imports, ZERO repository-specific hardcoding,
;;; rejects symlinks at every path segment.

(import (only-in :std/list/list filter)
        (only-in :std/string/misc string-prefix? string-trim))

(export +ignored-dir-names+
        strip-trailing-slash-local
        verify-confined-root-dir!
        confined-dir?
        confined-regular?
        walk-confined-matching
        discover-primary-module-rels)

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
