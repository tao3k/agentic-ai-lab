;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Boundary: pure homoiconic Scheme S-expression AST + Orgize AST architecture
;;; auditor (Gate 2) for `(ai-agentic-context +document)`.
;;; Invariant: ZERO filesystem I/O, ZERO regex, ZERO `eval`, ZERO `objects.ss`
;;; import, ZERO repository-specific hardcoding (RFC 169 + E007 + Rule 4a/4c).

(import (only-in :clan/poo/object .ref .slot? object<-alist)
        (only-in :std/list/list any filter filter-map)
        (only-in :std/string/misc string-trim string-prefix? string-contains)
        "func.ss"
        "readme-projector.ss")

(export org-arch-audit-scheme-source
        org-arch-audit-text-leaks
        org-arch-audit-module-readme
        config->user-path-needles
        config->module-leak-needles)

(def (config->user-path-needles config)
  (map (lambda (r) (string-append "/" r "/"))
       (if (.slot? config 'forbidden-user-path-roots)
         (.ref config 'forbidden-user-path-roots)
         '())))

(def (config->module-leak-needles config)
  (append (map (lambda (r) (string-append r "/"))
               (if (.slot? config 'forbidden-ui-leak-roots)
                 (.ref config 'forbidden-ui-leak-roots)
                 '()))
          (config->user-path-needles config)))

;; ---------------------------------------------------------------------------
;; Pure line-level leak check (Rules 2 & 4a; forbidden substrings from L1 config)
;; ---------------------------------------------------------------------------

(def (org-arch-audit-text-leaks (rel-path : :string)
                                (source-text : :string)
                                (forbidden-substrings : :list)
                                (tag : :string))
  (if (null? forbidden-substrings)
    '()
    (let ((lines (string-split source-text #\newline)))
      (let loop ((rest lines) (lineno 1) (acc '()))
        (if (null? rest)
          (reverse acc)
          (let* ((line (car rest))
                 (trimmed (string-trim line)))
            (if (or (string-empty? trimmed)
                    (char=? (string-ref trimmed 0) #\;))
              (loop (cdr rest) (+ lineno 1) acc)
              (if (any (lambda (needle)
                         (and (string? needle)
                              (> (string-length needle) 0)
                              (string-contains line needle)))
                       forbidden-substrings)
                (loop (cdr rest) (+ lineno 1)
                      (cons (string-append "[" tag "] " rel-path ":" (number->string lineno))
                            acc))
                (loop (cdr rest) (+ lineno 1) acc)))))))))

;; ---------------------------------------------------------------------------
;; Pure Scheme AST predicates (zero regex)
;; ---------------------------------------------------------------------------

(def (digit-char? c) => :boolean
  (and (char>=? c #\0) (char<=? c #\9)))

(def (ident-boundary-char? c) => :boolean
  (not (or (char-alphabetic? c) (digit-char? c) (char=? c #\_))))

;; Detect blueprint/progress tags in exported identifiers:
;; `AC<d><d>`, `Wave<d>`, `M<d>[-_]`, `P<d>[-_]`, `B<d>[-_]` at identifier boundary.
(def (identifier-has-blueprint-tag? (name : :string))
  (let ((n (string-length name)))
    (let loop ((i 0))
      (cond
        ((>= i n) #f)
        ((and (or (= i 0) (ident-boundary-char? (string-ref name (- i 1))))
              (or
                ;; AC\d\d
                (and (<= (+ i 4) n)
                     (char=? (string-ref name i) #\A)
                     (char=? (string-ref name (+ i 1)) #\C)
                     (digit-char? (string-ref name (+ i 2)))
                     (digit-char? (string-ref name (+ i 3))))
                ;; Wave\d
                (and (<= (+ i 5) n)
                     (string=? (substring name i (+ i 4)) "Wave")
                     (digit-char? (string-ref name (+ i 4))))
                ;; [MPB]\d+[-_]
                (and (< (+ i 2) n)
                     (memv (string-ref name i) '(#\M #\P #\B))
                     (digit-char? (string-ref name (+ i 1)))
                     (let scan-digits ((j (+ i 2)))
                       (cond
                         ((>= j n) #f)
                         ((digit-char? (string-ref name j)) (scan-digits (+ j 1)))
                         ((or (char=? (string-ref name j) #\-)
                              (char=? (string-ref name j) #\_)) #t)
                         (else #f))))))
         #t)
        (else (loop (+ i 1)))))))

(def (quoted-form? form)
  (and (pair? form)
       (memq (car form) '(quote quasiquote))))

(def (silent-swallow-form? form)
  (and (pair? form)
       (eq? (car form) 'with-catch)
       (pair? (cdr form))
       (let ((handler (cadr form)))
         (and (pair? handler)
              (eq? (car handler) 'lambda)
              (pair? (cdr handler))
              (pair? (cadr handler))
              (null? (cdadr handler))
              (symbol? (caadr handler))
              (string-prefix? "_" (symbol->string (caadr handler)))
              (pair? (cddr handler))
              (null? (cdddr handler))
              (let ((ret (caddr handler)))
                (or (eq? ret #f)
                    (eq? ret #t)
                    (equal? ret '(quote ()))))))))

(def (empty-interface-facade-form? form)
  (cond
    ((not (pair? form)) #f)
    ((and (eq? (car form) 'exports:)
          (pair? (cdr form))
          (let ((val (cadr form)))
            (and (pair? val)
                 (eq? (car val) '.o)
                 (pair? (cdr val))
                 (eq? (cadr val) 'library:)
                 (pair? (cddr val))
                 (null? (cdddr val)))))
     #t)
    (else
     (or (empty-interface-facade-form? (car form))
         (empty-interface-facade-form? (cdr form))))))

(def (import-spec-references-self-objects? spec (self-abs-sym : :symbol))
  (cond
    ((string? spec)
     (or (string=? spec "objects.ss")
         (string=? spec "./objects.ss")))
    ((symbol? spec)
     (eq? spec self-abs-sym))
    ((pair? spec)
     (or (import-spec-references-self-objects? (car spec) self-abs-sym)
         (import-spec-references-self-objects? (cdr spec) self-abs-sym)))
    (else #f)))

(def (collect-export-symbols spec acc)
  (cond
    ((null? spec) acc)
    ((symbol? spec) (cons spec acc))
    ((pair? spec)
     (let ((head (car spec)))
       (cond
         ((memq head '(only-out except-out prefix-out struct-out))
          (collect-export-symbols (cdr spec) acc))
         ((eq? head 'rename-out)
          (let loop ((pairs (cdr spec)) (a acc))
            (if (null? pairs)
              a
              (let ((p (car pairs)))
                (if (and (pair? p) (pair? (cdr p)) (symbol? (cadr p)))
                  (loop (cdr pairs) (cons (cadr p) a))
                  (loop (cdr pairs) a))))))
         ((memq head '(import: phi:))
          acc)
         (else
          (collect-export-symbols (cdr spec) (collect-export-symbols head acc))))))
    (else acc)))

;; Single-pass pure AST statistics collector over parsed Scheme forms
(def (analyze-scheme-forms (forms : :list) (io-sym-set : :list))
  (let ((def-fn 0)
        (poo-def 0)
        (deftype 0)
        (macro-cnt 0)
        (io-cnt 0)
        (swallow-cnt 0))
    (def (walk node)
      (cond
        ((null? node) (void))
        ((quoted-form? node) (void))
        ((symbol? node)
         (when (memq node io-sym-set)
           (set! io-cnt (+ io-cnt 1))))
        ((pair? node)
         (let ((head (car node)))
           (cond
             ((and (eq? head 'def) (pair? (cdr node)) (pair? (cadr node)))
              (set! def-fn (+ def-fn 1)))
             ((eq? head '.def)
              (set! poo-def (+ poo-def 1)))
             ((eq? head 'define-type)
              (set! deftype (+ deftype 1)))
             ((memq head '(defrules defrule defsyntax defsyntax-call))
              (set! macro-cnt (+ macro-cnt 1))))
           (when (silent-swallow-form? node)
             (set! swallow-cnt (+ swallow-cnt 1)))
           (walk head)
           (walk (cdr node))))
        ((vector? node)
         (let ((len (vector-length node)))
           (let loop ((i 0))
             (when (< i len)
               (walk (vector-ref node i))
               (loop (+ i 1))))))
        (else (void))))
    (for-each walk forms)
    (object<-alist
     (list (cons 'def-fn def-fn)
           (cons 'poo-def poo-def)
           (cons 'deftype deftype)
           (cons 'macro macro-cnt)
           (cons 'io io-cnt)
           (cons 'swallow swallow-cnt)))))

;; ---------------------------------------------------------------------------
;; Pure single-file Scheme AST architecture audit
;; ---------------------------------------------------------------------------

(def (org-arch-audit-scheme-source (rel-path : :string)
                                   (role : :string)
                                   (source-text : :string)
                                   config
                                   mod-rel: (mod-rel #f))
  (let* ((leak-subs (config->module-leak-needles config))
         (leak-viols (org-arch-audit-text-leaks rel-path source-text leak-subs "Rule-2/4a:ui-or-user-path-leak"))
         (parsed
          (with-catch
            (lambda (err)
              (cons 'read-error
                    (with-output-to-string (lambda () (display-exception err)))))
            (lambda ()
              (cons 'ok (scheme-source->forms source-text))))))
    (if (eq? (car parsed) 'read-error)
      (object<-alist
       (list (cons 'rel-path rel-path)
             (cons 'procedure-count 0)
             (cons 'violations
                   (append leak-viols
                           (list (string-append "[Rule-0:scheme-read-error] " rel-path
                                                " (" (string-trim (cdr parsed)) ")"))))))
      (let* ((forms (cdr parsed))
             (io-syms (map string->symbol
                           (if (.slot? config 'io-primitives)
                             (.ref config 'io-primitives)
                             '())))
             (stats (analyze-scheme-forms forms io-syms))
             (def-fn (.ref stats 'def-fn))
             (poo-def (.ref stats 'poo-def))
             (deftype (.ref stats 'deftype))
             (macro-cnt (.ref stats 'macro))
             (io-cnt (.ref stats 'io))
             (swallow-cnt (.ref stats 'swallow))
             (viols (reverse leak-viols)))
        (def (add-viol! msg) (set! viols (cons msg viols)))
        (when (member role '("config.ss" "objects.ss" "func.ss" "interface.ss"))
          (cond
            ((string=? role "config.ss")
             (when (> def-fn 0)
               (add-viol! (string-append "[Rule-1a:config-has-functions] " rel-path
                                         " (def_fn=" (number->string def-fn) ")")))
             (when (> deftype 0)
               (add-viol! (string-append "[Rule-1a:config-has-types] " rel-path)))
             (when (> macro-cnt 0)
               (add-viol! (string-append "[Rule-1a:config-has-macros] " rel-path)))
             (when (> io-cnt 0)
               (add-viol! (string-append "[Rule-1a:config-has-io] " rel-path))))
            ((string=? role "objects.ss")
             (when (> deftype 0)
               (add-viol! (string-append "[Rule-1b:objects-has-types] " rel-path)))
             (when (> macro-cnt 0)
               (add-viol! (string-append "[Rule-1b:objects-has-macros] " rel-path)))
             (when (> io-cnt 0)
               (add-viol! (string-append "[Rule-1b:objects-has-io] " rel-path)))
             (when (> def-fn 1)
               (add-viol! (string-append "[Rule-1b:objects-has-bare-functions] " rel-path
                                         " (def_fn=" (number->string def-fn) ")"))))
            ((string=? role "func.ss")
             (when (> poo-def 0)
               (add-viol! (string-append "[Rule-1c:func-has-poo-def] " rel-path)))
             (when (> deftype 0)
               (add-viol! (string-append "[Rule-1c:func-has-types] " rel-path)))
             (when (> macro-cnt 0)
               (add-viol! (string-append "[Rule-1c:func-has-macros] " rel-path)))
             (when (> io-cnt 0)
               (add-viol! (string-append "[Rule-1c:func-has-io] " rel-path)))
             (when (string? mod-rel)
               (let* ((pkg-pfx (.ref config 'package-prefix))
                      (mods-root (.ref config 'modules-root))
                      (self-abs-sym (string->symbol (string-append pkg-pfx mods-root "/" mod-rel "/objects")))
                      (import-forms (filter (lambda (f) (and (pair? f) (eq? (car f) 'import))) forms)))
                 (when (any (lambda (imp) (import-spec-references-self-objects? (cdr imp) self-abs-sym))
                            import-forms)
                   (add-viol! (string-append "[Rule-1c:E007-func-imports-objects] " rel-path))))))
            ((string=? role "interface.ss")
             (when (> def-fn 0)
               (add-viol! (string-append "[Rule-1d:interface-has-functions] " rel-path)))
             (when (> io-cnt 0)
               (add-viol! (string-append "[Rule-1d:interface-has-io] " rel-path)))
             (when (any empty-interface-facade-form? forms)
               (add-viol! (string-append "[Rule-1d:empty-interface-facade] " rel-path)))))
          ;; Rule 4c: zero silent exception swallowing in canonical role files
          (when (> swallow-cnt 0)
            (add-viol! (string-append "[Rule-4c:silent-exception-swallow] " rel-path
                                      " (count=" (number->string swallow-cnt) ")")))
          ;; Rule 4e: zero blueprint tags in canonical role exports
          (let ((export-forms (filter (lambda (f) (and (pair? f) (eq? (car f) 'export))) forms)))
            (for-each
             (lambda (ef)
               (let ((syms (collect-export-symbols (cdr ef) '())))
                 (when (any (lambda (s) (identifier-has-blueprint-tag? (symbol->string s))) syms)
                   (add-viol! (string-append "[Rule-4e:blueprint-tag-in-export] " rel-path)))))
             export-forms)))
        ;; Rule 1e: zero wildcard `(export #t)` in all non-exempt library files
        (let* ((exempt-frags
                (if (.slot? config 'wildcard-export-exempt-path-fragments)
                  (.ref config 'wildcard-export-exempt-path-fragments)
                  '()))
               (exempt?
                (any (lambda (frag) (and (string? frag)
                                         (> (string-length frag) 0)
                                         (string-contains rel-path frag)))
                     exempt-frags)))
          (unless exempt?
            (let ((export-forms (filter (lambda (f) (and (pair? f) (eq? (car f) 'export))) forms)))
              (for-each
               (lambda (ef)
                 (when (memq #t (cdr ef))
                   (add-viol! (string-append "[Rule-1e:library-wildcard-export] " rel-path))))
               export-forms))))
        (object<-alist
         (list (cons 'rel-path rel-path)
               (cons 'procedure-count def-fn)
               (cons 'violations (reverse viols))))))))

;; ---------------------------------------------------------------------------
;; Pure Orgize AST audit for primary module README.org (Rule 5)
;; ---------------------------------------------------------------------------

(def (org-arch-audit-module-readme (mod-rel : :string)
                                   (iface-source : :string)
                                   readme-source
                                   config)
  (let* ((mods-root (.ref config 'modules-root))
         (owner-repo (.ref config 'owner-repo))
         (owner-repo-str (symbol->string owner-repo))
         (rel-readme (string-append mods-root "/" mod-rel "/README.org")))
    (if (not (string? readme-source))
      (list (string-append "[Rule-5:missing-module-readme] " rel-readme))
      (let ((ctx (org-doc-context rel-readme readme-source owner-repo: owner-repo)))
        (if (.ref ctx 'parse-error)
          (list (string-append "[Rule-5:readme-parse-error] " rel-readme
                               " (" (.ref ctx 'parse-error) ")"))
          (let ((viols '()))
            (def (add-viol! msg) (set! viols (cons msg viols)))
            ;; Root drawer must exist on line 1 (Org Contract root properties drawer)
            (let ((lines (string-split readme-source #\newline)))
              (when (or (null? lines)
                        (not (string=? (string-trim (car lines)) ":PROPERTIES:")))
                (add-viol! (string-append "[Rule-5:readme-missing-root-drawer] " rel-readme))))
            ;; Required root properties via Orgize AST
            (let ((got-owner (org-doc-root-property ctx "OWNER_REPO"))
                  (got-kind (org-doc-root-property ctx "DOC_KIND"))
                  (got-status (org-doc-root-property ctx "STATUS")))
              (unless (and (string? got-owner) (string=? got-owner owner-repo-str))
                (add-viol! (string-append "[Rule-5:readme-missing-property] " rel-readme
                                          " (:OWNER_REPO: " owner-repo-str ")")))
              (unless (and (string? got-kind) (string=? got-kind "module-readme"))
                (add-viol! (string-append "[Rule-5:readme-missing-property] " rel-readme
                                          " (:DOC_KIND: module-readme)")))
              (unless (and (string? got-status) (not (string-empty? got-status)))
                (add-viol! (string-append "[Rule-5:readme-missing-property] " rel-readme
                                          " (:STATUS:)"))))
            ;; Exact :MODULE_IDENTITY: matching Scheme AST of interface.ss
            (let* ((iface-forms
                    (with-catch
                      (lambda (err) (cons 'err err))
                      (lambda () (cons 'ok (scheme-source->forms iface-source)))))
                   (desc (and (eq? (car iface-forms) 'ok)
                              (scheme-interface-descriptor (cdr iface-forms))))
                   (expected-id (and desc (.ref desc 'identity))))
              (when (and (string? expected-id) (not (string-empty? expected-id)))
                (let ((got-id (org-doc-root-property ctx "MODULE_IDENTITY")))
                  (unless (and (string? got-id) (string=? got-id expected-id))
                    (add-viol! (string-append "[Rule-5:readme-identity-mismatch] " rel-readme
                                              " (expected :MODULE_IDENTITY: " expected-id ")"))))))
            ;; Required top-level Org headings verified via Orgize AST
            (let* ((top-headings
                    (filter-map
                     (lambda (rec)
                       (and (equal? (.ref rec 'kind) "headline")
                            (let ((lvl (org-doc-field rec "level")))
                              (or (equal? lvl 1) (equal? lvl "1")))
                            (string-trim (or (org-doc-field rec "source-title")
                                             (org-doc-field rec "title")
                                             ""))))
                     (org-doc-records ctx)))
                   (required-secs (if (.slot? config 'required-readme-sections)
                                    (.ref config 'required-readme-sections)
                                    '())))
              (for-each
               (lambda (sec)
                 (unless (member sec top-headings)
                   (add-viol! (string-append "[Rule-5:readme-missing-section] " rel-readme
                                             " (* " sec ")"))))
               required-secs))
            (reverse viols)))))))
