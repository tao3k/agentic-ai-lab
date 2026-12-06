;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Boundary: pure functional repository contract evaluators (license/REUSE,
;;; version/ABI, namespace/proof-pin, Scheme & Org line-modularity) for
;;; `(ai-agentic-context +document)`.
;;; Invariant: ZERO filesystem I/O, ZERO regex, ZERO `eval`, ZERO `objects.ss`
;;; import, ZERO repository-specific hardcoding (RFC 169 + E007 + Rule 4a/4c).

(import (only-in :clan/poo/object .ref .slot? object<-alist)
        (only-in :std/list/list any every filter filter-map)
        (only-in :std/string/misc string-trim string-prefix? string-suffix? string-contains)
        (only-in :clan/poo/support/json json<-string)
        "scheme-reader.ss")

(export parse-toml
        toml-nested-ref
        glob-match?
        compile-glob-set-matcher
        parse-semver
        count-source-lines
        count-u8vector-lines
        u8vector-contains-ascii?
        u8vector-ci-contains-ascii?
        string-ci-contains-ascii?
        string-find-pos
        replace-all-substrings
        extract-scheme-abi-pair
        extract-line-prefix-value
        audit-reuse-toml-text
        audit-cargo-toml-license
        audit-pyproject-toml-license
        audit-package-json-license
        audit-proof-pin-texts
        build-obsolete-identity-matcher
        build-obsolete-identity-u8-fast-check
        namespace-evidence-path?
        audit-namespace-path-and-text)

;; ---------------------------------------------------------------------------
;; Pure line & character utilities (zero regex)
;; ---------------------------------------------------------------------------

(def (digit-ch? c) => :boolean
  (and (char>=? c #\0) (char<=? c #\9)))

(def (hex-ch? c) => :boolean
  (or (digit-ch? c)
      (and (char>=? c #\a) (char<=? c #\f))
      (and (char>=? c #\A) (char<=? c #\F))))

(def (ident-ch? c) => :boolean
  (or (char-alphabetic? c) (digit-ch? c) (char=? c #\_) (char=? c #\/)))

;; Zero-allocation ASCII case-insensitive substring search (no string-downcase copy).
(def (ascii-lower-code (c : :char)) => :fixnum
  (let ((n (char->integer c)))
    (if (and (>= n 65) (<= n 90)) (+ n 32) n)))

(def (string-ci-contains-ascii? (hay : :string) (needle-lower : :string))
  (let ((hlen (string-length hay))
        (nlen (string-length needle-lower)))
    (cond
      ((= nlen 0) #t)
      ((> nlen hlen) #f)
      (else
       (let ((first-code (char->integer (string-ref needle-lower 0)))
             (limit (- hlen nlen)))
         (let outer ((i 0))
           (cond
             ((> i limit) #f)
             ((= (ascii-lower-code (string-ref hay i)) first-code)
              (let inner ((j 1))
                (cond
                  ((>= j nlen) #t)
                  ((= (ascii-lower-code (string-ref hay (+ i j)))
                      (char->integer (string-ref needle-lower j)))
                   (inner (+ j 1)))
                  (else (outer (+ i 1))))))
             (else (outer (+ i 1))))))))))

;; Zero-allocation raw-byte ASCII search over u8vector slice [0, hlen).
(def (u8-lower (b : :fixnum)) => :fixnum
  (if (and (>= b 65) (<= b 90)) (+ b 32) b))

(def (u8vector-contains-ascii? (hay : :u8vector) (hlen : :fixnum) (needle : :u8vector))
  (let ((nlen (u8vector-length needle)))
    (cond
      ((= nlen 0) #t)
      ((> nlen hlen) #f)
      (else
       (let ((first (u8vector-ref needle 0))
             (limit (- hlen nlen)))
         (let outer ((i 0))
           (cond
             ((> i limit) #f)
             ((= (u8vector-ref hay i) first)
              (let inner ((j 1))
                (cond
                  ((>= j nlen) #t)
                  ((= (u8vector-ref hay (+ i j)) (u8vector-ref needle j))
                   (inner (+ j 1)))
                  (else (outer (+ i 1))))))
             (else (outer (+ i 1))))))))))

(def (u8vector-ci-contains-ascii? (hay : :u8vector) (hlen : :fixnum) (needle-lower : :u8vector))
  (let ((nlen (u8vector-length needle-lower)))
    (cond
      ((= nlen 0) #t)
      ((> nlen hlen) #f)
      (else
       (let ((first (u8vector-ref needle-lower 0))
             (limit (- hlen nlen)))
         (let outer ((i 0))
           (cond
             ((> i limit) #f)
             ((= (u8-lower (u8vector-ref hay i)) first)
              (let inner ((j 1))
                (cond
                  ((>= j nlen) #t)
                  ((= (u8-lower (u8vector-ref hay (+ i j))) (u8vector-ref needle-lower j))
                   (inner (+ j 1)))
                  (else (outer (+ i 1))))))
             (else (outer (+ i 1))))))))))

;; Fast raw-byte line counter matching Python `len(text.splitlines())` without UTF-8 decode.
(def (count-u8vector-lines (bytes : :u8vector))
  (let ((n (u8vector-length bytes)))
    (if (= n 0)
      0
      (let loop ((i 0) (lines 0) (saw-byte? #f))
        (cond
          ((>= i n)
           (if saw-byte? (+ lines 1) lines))
          ((= (u8vector-ref bytes i) 10)
           (loop (+ i 1) (+ lines 1) #f))
          (else
           (loop (+ i 1) lines #t)))))))

;; Matches Python `len(text.splitlines())`: empty string -> 0; trailing `\n`
;; does not add an extra blank line.
(def (count-source-lines (text : :string))
  (let ((n (string-length text)))
    (if (= n 0)
      0
      (let loop ((i 0) (lines 0) (saw-char? #f))
        (cond
          ((>= i n)
           (if saw-char? (+ lines 1) lines))
          ((char=? (string-ref text i) #\newline)
           (loop (+ i 1) (+ lines 1) #f))
          ((and (char=? (string-ref text i) #\return)
                (< (+ i 1) n)
                (char=? (string-ref text (+ i 1)) #\newline))
           (loop (+ i 2) (+ lines 1) #f))
          (else
           (loop (+ i 1) lines #t)))))))

(def (split-lines-clean (text : :string))
  (let ((raw (string-split text #\newline)))
    (let ((cleaned (map (lambda (ln)
                          (let ((len (string-length ln)))
                            (if (and (> len 0) (char=? (string-ref ln (- len 1)) #\return))
                              (substring ln 0 (- len 1))
                              ln)))
                        raw)))
      (if (and (pair? cleaned)
               (> (string-length text) 0)
               (char=? (string-ref text (- (string-length text) 1)) #\newline))
        (reverse (cdr (reverse cleaned)))
        cleaned))))

;; ---------------------------------------------------------------------------
;; Pure zero-allocation 2-pointer `fnmatchcase`-exact glob matcher (`*`, `?`)
;; + pre-indexed O(1) literal / prefix / suffix glob-set compiler
;; ---------------------------------------------------------------------------

(def (glob-match? (pattern : :string) (text : :string))
  (let ((plen (string-length pattern))
        (tlen (string-length text)))
    (let loop ((pi 0) (ti 0) (star-pi -1) (star-ti 0))
      (cond
        ((and (< pi plen) (char=? (string-ref pattern pi) #\*))
         (loop (+ pi 1) ti pi ti))
        ((and (< ti tlen) (< pi plen)
              (let ((pc (string-ref pattern pi)))
                (or (char=? pc #\?) (char=? pc (string-ref text ti)))))
         (loop (+ pi 1) (+ ti 1) star-pi star-ti))
        ((>= ti tlen)
         (let skip-stars ((k pi))
           (cond
             ((>= k plen) #t)
             ((char=? (string-ref pattern k) #\*) (skip-stars (+ k 1)))
             (else #f))))
        ((>= star-pi 0)
         (loop (+ star-pi 1) (+ star-ti 1) star-pi (+ star-ti 1)))
        (else #f)))))

(def (string-has-wildcard? (s : :string))
  (let ((n (string-length s)))
    (let loop ((i 0))
      (cond
        ((>= i n) #f)
        ((let ((c (string-ref s i))) (or (char=? c #\*) (char=? c #\?))) #t)
        (else (loop (+ i 1)))))))

;; Compile a list of glob patterns into a fast pure predicate `(rel -> boolean)`:
;;   1. Exact paths (no `*`/`?`) -> O(1) hash table
;;   2. Trailing-wildcard prefixes (`dir/**`, `dir/*`) -> `string-prefix?`
;;   3. Leading-wildcard suffixes (`**/*.ext`, `*.ext`) -> `string-suffix?`
;;   4. General patterns -> zero-allocation 2-pointer `glob-match?`
(def (compile-glob-set-matcher (patterns : :list))
  (let ((exact (make-hash-table))
        (prefixes '())
        (suffixes '())
        (general '()))
    (for-each
     (lambda (pat)
       (let ((len (string-length pat)))
         (cond
           ((not (string-has-wildcard? pat))
            (hash-put! exact pat #t))
           ((and (>= len 2)
                 (string-suffix? "**" pat)
                 (not (string-has-wildcard? (substring pat 0 (- len 2)))))
            (set! prefixes (cons (substring pat 0 (- len 2)) prefixes)))
           ((and (>= len 1)
                 (string-suffix? "*" pat)
                 (not (string-has-wildcard? (substring pat 0 (- len 1)))))
            (set! prefixes (cons (substring pat 0 (- len 1)) prefixes)))
           ((and (>= len 2)
                 (string-prefix? "**" pat)
                 (not (string-has-wildcard? (substring pat 2 len))))
            (set! suffixes (cons (substring pat 2 len) suffixes)))
           ((and (>= len 1)
                 (string-prefix? "*" pat)
                 (not (string-has-wildcard? (substring pat 1 len))))
            (set! suffixes (cons (substring pat 1 len) suffixes)))
           (else
            (set! general (cons pat general))))))
     patterns)
    (let ((pfx-list (reverse prefixes))
          (sfx-list (reverse suffixes))
          (gen-list (reverse general)))
      (lambda (rel)
        (or (hash-key? exact rel)
            (any (lambda (p) (string-prefix? p rel)) pfx-list)
            (any (lambda (s) (string-suffix? s rel)) sfx-list)
            (any (lambda (g) (glob-match? g rel)) gen-list))))))

;; ---------------------------------------------------------------------------
;; Pure Scheme TOML parser (tables, [[array-of-tables]], strings, ints, bools,
;; multi-line arrays, inline tables `{ k = v }`, `#` comments)
;; ---------------------------------------------------------------------------

(def (toml-ws? c) => :boolean
  (or (char=? c #\space) (char=? c #\tab) (char=? c #\newline) (char=? c #\return)))

(def (toml-skip-ws-and-comments (s : :string) (pos : :fixnum) (skip-nl? : :boolean))
  (let ((n (string-length s)))
    (let loop ((i pos))
      (cond
        ((>= i n) i)
        ((let ((c (string-ref s i)))
           (or (char=? c #\space) (char=? c #\tab)
               (and skip-nl? (or (char=? c #\newline) (char=? c #\return)))))
         (loop (+ i 1)))
        ((char=? (string-ref s i) #\#)
         (let skip-line ((j (+ i 1)))
           (cond
             ((>= j n) j)
             ((char=? (string-ref s j) #\newline)
              (if skip-nl? (loop (+ j 1)) j))
             (else (skip-line (+ j 1))))))
        (else i)))))

(def (toml-read-basic-string (s : :string) (pos : :fixnum))
  (let ((n (string-length s))
        (out (open-output-string)))
    (let loop ((i (+ pos 1)))
      (when (>= i n)
        (error "TOML unterminated basic string" pos))
      (let ((c (string-ref s i)))
        (cond
          ((char=? c #\") (cons (get-output-string out) (+ i 1)))
          ((char=? c #\\)
           (when (>= (+ i 1) n)
             (error "TOML unterminated escape" i))
           (let ((e (string-ref s (+ i 1))))
             (write-char
               (case e
                 ((#\n) #\newline)
                 ((#\t) #\tab)
                 ((#\r) #\return)
                 ((#\\) #\\)
                 ((#\") #\")
                 (else e))
               out)
             (loop (+ i 2))))
          (else
           (write-char c out)
           (loop (+ i 1))))))))

(def (toml-read-literal-string (s : :string) (pos : :fixnum))
  (let ((n (string-length s)))
    (let loop ((i (+ pos 1)))
      (when (>= i n)
        (error "TOML unterminated literal string" pos))
      (if (char=? (string-ref s i) #\')
        (cons (substring s (+ pos 1) i) (+ i 1))
        (loop (+ i 1))))))

(def (toml-bare-key-char? c) => :boolean
  (or (char-alphabetic? c) (digit-ch? c) (char=? c #\-) (char=? c #\_)))

(def (toml-read-key-segment (s : :string) (pos : :fixnum))
  (let* ((i (toml-skip-ws-and-comments s pos #f))
         (n (string-length s)))
    (when (>= i n)
      (error "TOML expected key" i))
    (let ((c (string-ref s i)))
      (cond
        ((char=? c #\") (toml-read-basic-string s i))
        ((char=? c #\') (toml-read-literal-string s i))
        (else
         (let loop ((j i))
           (if (and (< j n) (toml-bare-key-char? (string-ref s j)))
             (loop (+ j 1))
             (begin
               (when (= j i)
                 (error "TOML invalid bare key" i))
               (cons (substring s i j) j)))))))))

(def (toml-read-dotted-key (s : :string) (pos : :fixnum))
  (let loop ((i pos) (acc '()))
    (let* ((res (toml-read-key-segment s i))
           (seg (car res))
           (next (toml-skip-ws-and-comments s (cdr res) #f)))
      (if (and (< next (string-length s))
               (char=? (string-ref s next) #\.))
        (loop (+ next 1) (cons seg acc))
        (cons (reverse (cons seg acc)) next)))))

(def (toml-read-value (s : :string) (pos : :fixnum))
  (let* ((i (toml-skip-ws-and-comments s pos #f))
         (n (string-length s)))
    (when (>= i n)
      (error "TOML expected value" i))
    (let ((c (string-ref s i)))
      (cond
        ((char=? c #\") (toml-read-basic-string s i))
        ((char=? c #\') (toml-read-literal-string s i))
        ((char=? c #\[)
         (let loop ((j (toml-skip-ws-and-comments s (+ i 1) #t)) (acc '()))
           (when (>= j n)
             (error "TOML unterminated array" i))
           (if (char=? (string-ref s j) #\])
             (cons (reverse acc) (+ j 1))
             (let* ((vres (toml-read-value s j))
                    (val (car vres))
                    (k (toml-skip-ws-and-comments s (cdr vres) #t)))
               (cond
                 ((and (< k n) (char=? (string-ref s k) #\,))
                  (loop (toml-skip-ws-and-comments s (+ k 1) #t) (cons val acc)))
                 ((and (< k n) (char=? (string-ref s k) #\]))
                  (cons (reverse (cons val acc)) (+ k 1)))
                 (else
                  (error "TOML expected ',' or ']' in array" k)))))))
        ((char=? c #\{)
         (let ((tbl (make-hash-table)))
           (let loop ((j (toml-skip-ws-and-comments s (+ i 1) #f)))
             (when (>= j n)
               (error "TOML unterminated inline table" i))
             (if (char=? (string-ref s j) #\})
               (cons tbl (+ j 1))
               (let* ((kres (toml-read-dotted-key s j))
                      (keys (car kres))
                      (eqp (toml-skip-ws-and-comments s (cdr kres) #f)))
                 (unless (and (< eqp n) (char=? (string-ref s eqp) #\=))
                   (error "TOML expected '=' in inline table" eqp))
                 (let* ((vres (toml-read-value s (+ eqp 1)))
                        (val (car vres))
                        (k (toml-skip-ws-and-comments s (cdr vres) #f)))
                   (toml-put-nested! tbl keys val)
                   (cond
                     ((and (< k n) (char=? (string-ref s k) #\,))
                      (loop (toml-skip-ws-and-comments s (+ k 1) #f)))
                     ((and (< k n) (char=? (string-ref s k) #\}))
                      (cons tbl (+ k 1)))
                     (else
                      (error "TOML expected ',' or '}' in inline table" k)))))))))
        (else
         (let loop ((j i))
           (if (and (< j n)
                    (let ((ch (string-ref s j)))
                      (not (or (toml-ws? ch) (char=? ch #\,) (char=? ch #\])
                               (char=? ch #\}) (char=? ch #\#)))))
             (loop (+ j 1))
             (let ((tok (substring s i j)))
               (cond
                 ((string=? tok "true") (cons #t j))
                 ((string=? tok "false") (cons #f j))
                 ((string->number tok) => (lambda (num) (cons num j)))
                 (else (cons tok j)))))))))))

(def (toml-ensure-table! tbl (keys : :list))
  (let loop ((cur tbl) (rest keys))
    (if (null? rest)
      cur
      (let* ((k (car rest))
             (existing (hash-get cur k)))
        (cond
          ((hash-table? existing) (loop existing (cdr rest)))
          ((and (pair? existing) (hash-table? (car existing)))
           (loop (car (reverse existing)) (cdr rest)))
          (else
           (let ((child (make-hash-table)))
             (hash-put! cur k child)
             (loop child (cdr rest)))))))))

(def (toml-put-nested! tbl (keys : :list) val)
  (let loop ((cur tbl) (rest keys))
    (if (null? (cdr rest))
      (hash-put! cur (car rest) val)
      (let* ((k (car rest))
             (existing (hash-get cur k))
             (child (if (hash-table? existing)
                      existing
                      (let ((c (make-hash-table)))
                        (hash-put! cur k c)
                        c))))
        (loop child (cdr rest))))))

(def (parse-toml (text : :string))
  (let ((root (make-hash-table))
        (n (string-length text)))
    (let loop ((pos (toml-skip-ws-and-comments text 0 #t)) (cur root))
      (if (>= pos n)
        root
        (let ((c (string-ref text pos)))
          (cond
            ((and (char=? c #\[) (< (+ pos 1) n) (char=? (string-ref text (+ pos 1)) #\[))
             (let* ((kres (toml-read-dotted-key text (+ pos 2)))
                    (keys (car kres))
                    (endp (toml-skip-ws-and-comments text (cdr kres) #f)))
               (unless (and (< (+ endp 1) n)
                            (char=? (string-ref text endp) #\])
                            (char=? (string-ref text (+ endp 1)) #\]))
                 (error "TOML expected ']]' for array-of-tables" endp))
               (let* ((parent-keys (reverse (cdr (reverse keys))))
                      (leaf (car (reverse keys)))
                      (parent (toml-ensure-table! root parent-keys))
                      (entry (make-hash-table))
                      (prev (or (hash-get parent leaf) '())))
                 (hash-put! parent leaf (append prev (list entry)))
                 (loop (toml-skip-ws-and-comments text (+ endp 2) #t) entry))))
            ((char=? c #\[)
             (let* ((kres (toml-read-dotted-key text (+ pos 1)))
                    (keys (car kres))
                    (endp (toml-skip-ws-and-comments text (cdr kres) #f)))
               (unless (and (< endp n) (char=? (string-ref text endp) #\]))
                 (error "TOML expected ']' for table header" endp))
               (let ((target (toml-ensure-table! root keys)))
                 (loop (toml-skip-ws-and-comments text (+ endp 1) #t) target))))
            (else
             (let* ((kres (toml-read-dotted-key text pos))
                    (keys (car kres))
                    (eqp (toml-skip-ws-and-comments text (cdr kres) #f)))
               (unless (and (< eqp n) (char=? (string-ref text eqp) #\=))
                 (error "TOML expected '=' after key" eqp))
               (let* ((vres (toml-read-value text (+ eqp 1)))
                      (val (car vres)))
                 (toml-put-nested! cur keys val)
                 (loop (toml-skip-ws-and-comments text (cdr vres) #t) cur))))))))))

(def (toml-nested-ref tbl (keys : :list))
  (let loop ((cur tbl) (rest keys))
    (cond
      ((null? rest) cur)
      ((hash-table? cur)
       (if (hash-key? cur (car rest))
         (loop (hash-get cur (car rest)) (cdr rest))
         #!void))
      (else #!void))))

;; ---------------------------------------------------------------------------
;; Pure SemVer + Version/ABI extractors (zero regex; Scheme ABI via native read)
;; ---------------------------------------------------------------------------

(def (canonical-uint-str? (s : :string))
  (let ((n (string-length s)))
    (and (> n 0)
         (or (and (= n 1) (char=? (string-ref s 0) #\0))
             (and (not (char=? (string-ref s 0) #\0))
                  (every digit-ch? (string->list s)))))))

(def (parse-semver (raw : :string))
  (let* ((trimmed (string-trim raw))
         (parts (string-split trimmed #\.)))
    (if (and (= (length parts) 3)
             (every canonical-uint-str? parts))
      (list trimmed
            (string->number (car parts))
            (string->number (cadr parts))
            (string->number (caddr parts)))
      #f)))

(def (extract-scheme-abi-pair (source-text : :string))
  (let ((forms (scheme-source->forms source-text))
        (maj #f)
        (min #f))
    (def (walk node)
      (when (pair? node)
        (cond
          ((and (eq? (car node) 'abi-major)
                (pair? (cdr node))
                (integer? (cadr node))
                (null? (cddr node)))
           (set! maj (cadr node)))
          ((and (eq? (car node) 'abi-minor)
                (pair? (cdr node))
                (integer? (cadr node))
                (null? (cddr node)))
           (set! min (cadr node)))
          (else
           (walk (car node))
           (walk (cdr node))))))
    (for-each walk forms)
    (if (and (integer? maj) (integer? min))
      (cons maj min)
      #f)))

;; Extract trimmed value after `prefix` (and optional `suffix`) on matching line.
(def (extract-line-prefix-value (text : :string) (prefix : :string)
                                suffix: (suffix : :string := ""))
  (let loop ((lines (split-lines-clean text)))
    (if (null? lines)
      #f
      (let ((ln (string-trim (car lines))))
        (if (string-prefix? prefix ln)
          (let* ((rest (string-trim (substring ln (string-length prefix) (string-length ln))))
                 (slen (string-length suffix)))
            (if (= slen 0)
              rest
              (if (string-suffix? suffix rest)
                (string-trim (substring rest 0 (- (string-length rest) slen)))
                (loop (cdr lines)))))
          (loop (cdr lines)))))))

;; ---------------------------------------------------------------------------
;; Pure REUSE / License metadata evaluators
;; ---------------------------------------------------------------------------

(def (audit-reuse-toml-text (rel-path : :string)
                            (toml-text : :string)
                            (expected-copyright : :string)
                            (expected-license : :string)
                            (frozen-prefixes : :list))
  (let ((parsed
         (with-catch
           (lambda (err)
             (cons 'err (with-output-to-string (lambda () (display-exception err)))))
           (lambda () (cons 'ok (parse-toml toml-text))))))
    (if (eq? (car parsed) 'err)
      (object<-alist
       (list (cons 'errors (list (string-append rel-path ": TOML parse error: " (string-trim (cdr parsed)))))
             (cons 'patterns '())
             (cons 'frozen-patterns '())))
      (let* ((tbl (cdr parsed))
             (errors '())
             (patterns '())
             (frozen '())
             (ver (hash-get tbl "version"))
             (anns (or (hash-get tbl "annotations") '())))
        (unless (equal? ver 1)
          (set! errors (cons (string-append rel-path ": version must equal 1") errors)))
        (let loop ((rest anns) (idx 1))
          (unless (null? rest)
            (let* ((ann (car rest))
                   (cp (and (hash-table? ann) (hash-get ann "SPDX-FileCopyrightText")))
                   (lic (and (hash-table? ann) (hash-get ann "SPDX-License-Identifier")))
                   (raw-paths (and (hash-table? ann) (hash-get ann "path")))
                   (vals (cond ((string? raw-paths) (list raw-paths))
                               ((list? raw-paths) raw-paths)
                               (else #f))))
              (unless (equal? cp expected-copyright)
                (set! errors (cons (string-append rel-path ": annotation " (number->string idx) " has invalid copyright") errors)))
              (unless (equal? lic expected-license)
                (set! errors (cons (string-append rel-path ": annotation " (number->string idx) " has invalid license") errors)))
              (if (and vals (every string? vals))
                (for-each
                 (lambda (p)
                   (set! patterns (cons p patterns))
                   (when (any (lambda (fp) (string-prefix? fp p)) frozen-prefixes)
                     (set! frozen (cons p frozen))))
                 vals)
                (set! errors (cons (string-append rel-path ": annotation " (number->string idx) " has invalid paths") errors))))
            (loop (cdr rest) (+ idx 1))))
        (object<-alist
         (list (cons 'errors (reverse errors))
               (cons 'patterns (reverse patterns))
               (cons 'frozen-patterns (reverse frozen))))))))

(def (audit-cargo-toml-license (rel-path : :string) (text : :string) (expected-license : :string))
  (let ((parsed
         (with-catch
           (lambda (err) (cons 'err (with-output-to-string (lambda () (display-exception err)))))
           (lambda () (cons 'ok (parse-toml text))))))
    (if (eq? (car parsed) 'err)
      (list (string-append rel-path ": TOML parse error: " (string-trim (cdr parsed))))
      (let* ((tbl (cdr parsed))
             (errors '())
             (ws (hash-get tbl "workspace"))
             (pkg (hash-get tbl "package")))
        (when (hash-table? ws)
          (let ((ws-lic (toml-nested-ref ws '("package" "license"))))
            (unless (equal? ws-lic expected-license)
              (set! errors (cons (string-append rel-path ": workspace.package.license must equal '" expected-license "'") errors)))))
        (when (hash-table? pkg)
          (let ((lic (hash-get pkg "license")))
            (unless (or (equal? lic expected-license)
                        (and (hash-table? lic) (eq? (hash-get lic "workspace") #t)))
              (set! errors (cons (string-append rel-path ": package.license must equal '" expected-license "' or inherit from the workspace") errors)))))
        (reverse errors)))))

(def (audit-pyproject-toml-license (rel-path : :string) (text : :string) (expected-license : :string))
  (let ((parsed
         (with-catch
           (lambda (err) (cons 'err (with-output-to-string (lambda () (display-exception err)))))
           (lambda () (cons 'ok (parse-toml text))))))
    (if (eq? (car parsed) 'err)
      (list (string-append rel-path ": TOML parse error: " (string-trim (cdr parsed))))
      (let* ((tbl (cdr parsed))
             (proj (hash-get tbl "project"))
             (errors '()))
        (when (hash-table? proj)
          (unless (equal? (hash-get proj "license") expected-license)
            (set! errors (cons (string-append rel-path ": project.license must equal '" expected-license "'") errors)))
          (unless (equal? (hash-get proj "license-files") '("LICENSE"))
            (set! errors (cons (string-append rel-path ": project.license-files must equal ['LICENSE']") errors))))
        (reverse errors)))))

(def (audit-package-json-license (rel-path : :string) (text : :string) (expected-license : :string))
  (let ((parsed
         (with-catch
           (lambda (err) (cons 'err (with-output-to-string (lambda () (display-exception err)))))
           (lambda () (cons 'ok (json<-string text))))))
    (if (eq? (car parsed) 'err)
      (list (string-append rel-path ": JSON parse error: " (string-trim (cdr parsed))))
      (let ((obj (cdr parsed)))
        (if (and (hash-table? obj) (equal? (hash-get obj "license") expected-license))
          '()
          (list (string-append rel-path ": license must equal '" expected-license "'")))))))

;; ---------------------------------------------------------------------------
;; Pure Namespace & Lean Proof Pin evaluators (zero regex, zero literal legacy)
;; ---------------------------------------------------------------------------

(def (string-find-pos (hay : :string) (needle : :string))
  (let ((hlen (string-length hay))
        (nlen (string-length needle)))
    (cond
      ((= nlen 0) 0)
      ((> nlen hlen) #f)
      (else
       (let ((first (string-ref needle 0))
             (limit (- hlen nlen)))
         (let outer ((i 0))
           (cond
             ((> i limit) #f)
             ((char=? (string-ref hay i) first)
              (let inner ((j 1))
                (cond
                  ((>= j nlen) i)
                  ((char=? (string-ref hay (+ i j)) (string-ref needle j))
                   (inner (+ j 1)))
                  (else (outer (+ i 1))))))
             (else (outer (+ i 1))))))))))

(def (extract-quoted-strings-after (text : :string) (marker : :string))
  (let ((idx (string-find-pos text marker)))
    (if (not (fixnum? idx))
      '()
      (let* ((n (string-length text))
             (start (+ idx (string-length marker))))
        (let loop ((i start) (acc '()))
          (if (or (>= i n) (>= (length acc) 2))
            (reverse acc)
            (if (char=? (string-ref text i) #\")
              (let ((res (toml-read-basic-string text i)))
                (loop (cdr res) (cons (car res) acc)))
              (loop (+ i 1) acc))))))))

(def (is-sha40? (s : :string))
  (and (= (string-length s) 40)
       (every hex-ch? (string->list s))))

(def (audit-proof-pin-texts (expected-rev : :string)
                            (expected-url : :string)
                            (expected-pkg : :string)
                            (expected-subdir : :string)
                            (lakefile-text : :string)
                            (manifest-text : :string))
  (let* ((marker (string-append "require " expected-pkg " from git"))
         (qs (extract-quoted-strings-after lakefile-text marker)))
    (if (not (and (= (length qs) 2)
                  (string=? (car qs) expected-url)
                  (is-sha40? (cadr qs))
                  (string=? (cadr qs) expected-rev)))
      (list "Yuanxu proof declaration must match the Core gitlink")
      (let ((parsed
             (with-catch
               (lambda (err) (cons 'err (with-output-to-string (lambda () (display-exception err)))))
               (lambda () (cons 'ok (json<-string manifest-text))))))
        (if (eq? (car parsed) 'err)
          (list (string-append "Yuanxu proof lock JSON parse error: " (string-trim (cdr parsed))))
          (let* ((manifest (cdr parsed))
                 (pkgs (if (hash-table? manifest) (or (hash-get manifest "packages") '()) '()))
                 (matches (filter (lambda (p) (and (hash-table? p) (equal? (hash-get p "name") expected-pkg)))
                                  pkgs)))
            (if (and (= (length matches) 1)
                     (let ((p (car matches)))
                       (and (equal? (hash-get p "type") "git")
                            (equal? (hash-get p "url") expected-url)
                            (equal? (hash-get p "rev") expected-rev)
                            (equal? (hash-get p "subDir") expected-subdir))))
              '()
              (list "Yuanxu proof lock must match the published Core revision"))))))))

(def (replace-all-substrings (s : :string) (old : :string) (new : :string))
  (let ((olen (string-length old)))
    (if (= olen 0)
      s
      (let ((out (open-output-string)))
        (let loop ((cur s))
          (let ((idx (string-find-pos cur old)))
            (if (not (fixnum? idx))
              (begin (display cur out) (get-output-string out))
              (begin
                (display (substring cur 0 idx) out)
                (display new out)
                (loop (substring cur (+ idx olen) (string-length cur)))))))))))

(def (contains-boundary-prefix-ci? (text : :string) (needle-lower : :string))
  (let ((nlen (string-length needle-lower))
        (tlen (string-length text)))
    (if (or (= nlen 0) (> nlen tlen))
      #f
      (let ((first-code (char->integer (string-ref needle-lower 0)))
            (limit (- tlen nlen)))
        (let outer ((i 0))
          (cond
            ((> i limit) #f)
            ((and (= (ascii-lower-code (string-ref text i)) first-code)
                  (or (= i 0) (not (ident-ch? (string-ref text (- i 1))))))
             (let inner ((j 1))
               (cond
                 ((>= j nlen) #t)
                 ((= (ascii-lower-code (string-ref text (+ i j)))
                     (char->integer (string-ref needle-lower j)))
                  (inner (+ j 1)))
                 (else (outer (+ i 1))))))
            (else (outer (+ i 1)))))))))

(def (build-obsolete-identity-matcher config)
  (let* ((stems (if (.slot? config 'obsolete-product-stem) (.ref config 'obsolete-product-stem) '()))
         (seps (if (.slot? config 'obsolete-product-separators) (.ref config 'obsolete-product-separators) '()))
         (mod-parts (if (.slot? config 'obsolete-module-prefix-parts) (.ref config 'obsolete-module-prefix-parts) '()))
         (ref-parts (if (.slot? config 'allowed-git-ref-parts) (.ref config 'allowed-git-ref-parts) '()))
         (stem-a (if (pair? stems) (string-downcase (car stems)) ""))
         (stem-b (if (and (pair? stems) (pair? (cdr stems))) (string-downcase (cadr stems)) ""))
         (product-needles
          (if (and (not (string-empty? stem-a)) (not (string-empty? stem-b)))
            (map (lambda (sep) (string-append stem-a (string-downcase sep) stem-b)) seps)
            '()))
         (mod-needle (string-downcase (apply string-append mod-parts)))
         (allowed-ref (string-downcase (apply string-append ref-parts))))
    (def (raw-hit? s)
      (or (and (not (string-empty? stem-a))
               (string-ci-contains-ascii? s stem-a)
               (any (lambda (needle) (string-ci-contains-ascii? s needle)) product-needles))
          (and (not (string-empty? mod-needle))
               (contains-boundary-prefix-ci? s mod-needle))))
    (lambda (raw-line)
      ;; Zero-allocation fast path: skip downcase & allowed-ref scrub unless raw candidate hits
      (if (not (raw-hit? raw-line))
        #f
        (if (or (string-empty? allowed-ref)
                (not (string-ci-contains-ascii? raw-line allowed-ref)))
          #t
          (let ((scrubbed (replace-all-substrings (string-downcase raw-line) allowed-ref "existing-pr-ref")))
            (if (raw-hit? scrubbed) #t #f)))))))

;; Fast raw-byte pre-filter: returns #f only when the file bytes are guaranteed
;; to contain ZERO obsolete product stems and ZERO obsolete module prefixes
;; (zero UTF-8 decoding on clean files).
(def (build-obsolete-identity-u8-fast-check config)
  (let* ((stems (if (.slot? config 'obsolete-product-stem) (.ref config 'obsolete-product-stem) '()))
         (mod-parts (if (.slot? config 'obsolete-module-prefix-parts) (.ref config 'obsolete-module-prefix-parts) '()))
         (stem-a (if (pair? stems) (string->utf8 (string-downcase (car stems))) #u8()))
         (mod-b (string->utf8 (string-downcase (apply string-append mod-parts)))))
    (lambda (bytes)
      (let ((len (u8vector-length bytes)))
        (or (and (> (u8vector-length stem-a) 0)
                 (u8vector-ci-contains-ascii? bytes len stem-a))
            (and (> (u8vector-length mod-b) 0)
                 (u8vector-ci-contains-ascii? bytes len mod-b)))))))

(def (dated-qualification-part? (part : :string))
  (let ((n (string-length part)))
    (and (>= n 10)
         (char=? (string-ref part 0) #\2)
         (char=? (string-ref part 1) #\0)
         (digit-ch? (string-ref part 2))
         (digit-ch? (string-ref part 3))
         (char=? (string-ref part 4) #\-)
         (digit-ch? (string-ref part 5))
         (digit-ch? (string-ref part 6))
         (char=? (string-ref part 7) #\-)
         (digit-ch? (string-ref part 8))
         (digit-ch? (string-ref part 9))
         (or (= n 10) (char=? (string-ref part 10) #\-)))))

(def (namespace-evidence-path? (rel-path : :string) (evidence-suffixes : :list)) => :boolean
  (let* ((parts (string-split rel-path #\/))
         (dated-qual? (and (>= (length parts) 3)
                           (string=? (car parts) "t")
                           (string=? (cadr parts) "qualification")
                           (any dated-qualification-part? (cddr parts)))))
    (if (or dated-qual?
            (member "evidence" parts)
            (any (lambda (sfx) (string-suffix? sfx rel-path)) evidence-suffixes))
      #t #f)))

(def (audit-namespace-path-and-text (rel-path : :string)
                                    text-or-false
                                    matcher
                                    (evidence-suffixes : :list))
  (if (namespace-evidence-path? rel-path evidence-suffixes)
    '()
    (let ((errs (if (matcher rel-path)
                  (list (string-append rel-path ": obsolete source path"))
                  '())))
      ;; Whole-file fast path: avoid splitting into lines when entire file has zero hits
      (if (or (not (string? text-or-false))
              (not (matcher text-or-false)))
        errs
        (let loop ((lines (split-lines-clean text-or-false)) (lineno 1) (acc (reverse errs)))
          (if (null? lines)
            (reverse acc)
            (if (matcher (car lines))
              (loop (cdr lines) (+ lineno 1)
                    (cons (string-append rel-path ":" (number->string lineno) ": obsolete product identity")
                          acc))
              (loop (cdr lines) (+ lineno 1) acc))))))))
