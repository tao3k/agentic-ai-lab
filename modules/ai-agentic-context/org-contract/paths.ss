;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Pure Confined Relative Path Normalization & Memory Source Resolver
;;; (`modules/ai-agentic-context/org-contract/paths.ss`).
;;;
;;; Invariant: ZERO filesystem I/O, ZERO Orgize dependencies — safe for every
;;; pure module that only needs confined relative `.org` / `.json` path checks.

(import (only-in :std/list/list filter)
        (only-in :std/string/misc string-trim string-suffix?))

(export org-path-dirname
        normalize-confined-org-path
        normalize-confined-workspace-path
        make-memory-org-source-resolver)

(def (has-forbidden-path-char? (s : :string)) => :boolean
  (let ((n (string-length s)))
    (let loop ((i 0))
      (cond
        ((fx>= i n) #f)
        ((let ((c (string-ref s i)))
           (or (char=? c #\\)
               (fx< (char->integer c) 32)))
         #t)
        (else (loop (fx+ i 1)))))))

(def (org-path-dirname (rel-path : :string)) => :string
  (let ((parts (string-split rel-path #\/)))
    (if (or (null? parts) (null? (cdr parts)))
      ""
      (string-join (reverse (cdr (reverse parts))) "/"))))

(def (normalize-confined-relative-path-with-ext (base-dir : :string)
                                                (raw-ref : :string)
                                                (required-ext : :t))
  (unless (and (string? base-dir) (string? raw-ref))
    (error "Invalid confined path arguments" base-dir raw-ref))
  (let ((trimmed (string-trim raw-ref)))
    (when (or (string-empty? trimmed)
              (has-forbidden-path-char? trimmed)
              (char=? (string-ref trimmed 0) #\/)
              (char=? (string-ref trimmed 0) #\~)
              (and (fx>= (string-length trimmed) 2)
                   (char=? (string-ref trimmed 1) #\:)))
      (error "Confined path must be relative within workspace" base-dir raw-ref))
    (let ((raw-rel-parts (string-split trimmed #\/)))
      (when (let loop ((ps raw-rel-parts))
              (and (pair? ps) (or (string-empty? (car ps)) (loop (cdr ps)))))
        (error "Confined path must not contain empty path segments" base-dir raw-ref))
      (let* ((base-parts (if (string-empty? base-dir)
                           '()
                           (filter (lambda (s) (not (string-empty? s)))
                                   (string-split base-dir #\/)))))
        (let loop ((rest raw-rel-parts) (acc (reverse base-parts)))
          (cond
            ((null? rest)
             (let ((out (string-join (reverse acc) "/")))
               (when (string-empty? out)
                 (error "Confined path resolved empty" base-dir raw-ref))
               (when (and (string? required-ext)
                          (not (string-suffix? required-ext out)))
                 (error "Confined path has disallowed extension" required-ext out))
               out))
            ((string=? (car rest) ".")
             (loop (cdr rest) acc))
            ((string=? (car rest) "..")
             (if (null? acc)
               (error "Confined path escapes workspace root" base-dir raw-ref)
               (loop (cdr rest) (cdr acc))))
            (else
             (loop (cdr rest) (cons (car rest) acc)))))))))

(def (normalize-confined-org-path (base-path : :string) (raw-ref : :string))
  (normalize-confined-relative-path-with-ext base-path raw-ref ".org"))

(def (normalize-confined-workspace-path (base-path : :string) (raw-ref : :string))
  (normalize-confined-relative-path-with-ext base-path raw-ref #f))

;;; Pure in-memory source resolver backed by an alist or hash-table mapping
;;; confined relative `.org` paths to Org UTF-8 strings.
(def (make-memory-org-source-resolver sources) => :procedure
  (let ((tbl (make-hash-table)))
    (cond
      ((hash-table? sources)
       (hash-for-each
        (lambda (k v)
          (hash-put! tbl (normalize-confined-org-path "" k) v))
        sources))
      ((list? sources)
       (for-each
        (lambda (pair)
          (unless (and (pair? pair) (string? (car pair)) (string? (cdr pair)))
            (error "make-memory-org-source-resolver expects (path . text) pairs" pair))
          (hash-put! tbl (normalize-confined-org-path "" (car pair)) (cdr pair)))
        sources))
      (else
       (error "make-memory-org-source-resolver expects alist or hash-table" sources)))
    (lambda (rel-path)
      (let* ((norm (normalize-confined-org-path "" rel-path))
             (hit (hash-get tbl norm)))
        (unless (string? hit)
          (error "Org source not found in memory resolver" norm))
        hit))))
