;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; First-Class Typed `OrgTableSpec` Canonical Emitter, `:results table`
;;; Parser-Verified Upserter, and Org-Babel `:var` Relational View Extractor
;;; (`modules/ai-agentic-context/org-table-spec.ss`).
;;;   - Guarantees single-line, `|`-escaped cells so `OrgTableRow` AST spans
;;;     never fracture under arbitrary multi-line code, logs, or UI labels.
;;;   - Supports native `#+NAME:` / `#+TBLNAME:` / `#+RESULTS:`, column
;;;     alignment cookies (`<l>`, `<c>`, `<r>`), `|---+---|` header rules, and
;;;     `#+TBLFM:` spreadsheet formulas, validated via `org-validate-parse!`.

(import (only-in :clan/poo/object .o .ref .slot? object?)
        (only-in :std/list/list find filter)
        (only-in :std/string/misc string-trim string-join)
        (only-in :tao3k/agentic-ai-lab/modules/query/semantic/org-native-scan
                 org-validate-parse! utf8-slice-bytes)
        (only-in :tao3k/agentic-ai-lab/modules/query/semantic/org-native-projection-scan
                 org-scan-projection-document))

(export
  +org-table-spec-kind+
  make-org-table-spec
  org-table-spec?
  escape-org-table-cell
  format-org-table
  upsert-org-babel-table-results
  extract-org-named-tables-map
  parse-babel-var-table-bindings)

(declare (block) (standard-bindings) (extended-bindings))

(def +org-table-spec-kind+ 'org-table-spec.v1)

(def (org-table-spec? v) => :boolean
  (if (and (object? v) (.slot? v 'kind) (eq? (.ref v 'kind) +org-table-spec-kind+)) #t #f))

(def (%cell->str x) => :string
  (cond ((string? x) x)
        ((symbol? x) (symbol->string x))
        ((number? x) (number->string x))
        ((boolean? x) (if x "true" "false"))
        ((not x) "")
        (else (call-with-output-string "" (lambda (p) (write x p))))))

;;; Sanitizes any scalar/multi-line value into a single-line, `|`-safe Org Table cell.
(def (escape-org-table-cell (raw : :t)) => :string
  (let* ((s (%cell->str raw))
         (n (string-length s))
         (os (open-output-string)))
    (let lp ((i 0) (prev-nl? #f))
      (if (fx>= i n)
        (string-trim (get-output-string os))
        (let ((c (string-ref s i)))
          (cond
            ((char=? c #\return) (lp (fx+ i 1) prev-nl?))
            ((char=? c #\newline)
             (unless prev-nl? (display " ; " os))
             (lp (fx+ i 1) #t))
            ((char=? c #\|)
             (display "/" os)
             (lp (fx+ i 1) #f))
            ((char=? c #\tab)
             (write-char #\space os)
             (lp (fx+ i 1) #f))
            (else
             (write-char c os)
             (lp (fx+ i 1) #f))))))))

(def (make-org-table-spec
       headers:     (hdrs : :list := '())
       rows:        (rws : :list := '())
       name:        (nm : :t := #f)
       results-for: (res-for : :t := #f)
       alignments:  (aligns : :list := '())
       tblfm:       (fm : :t := #f))
  (.o kind: +org-table-spec-kind+
      headers: hdrs
      rows: rws
      name: (and (string? nm) (fx> (string-length (string-trim nm)) 0) (string-trim nm))
      results-for: (and (string? res-for) (fx> (string-length (string-trim res-for)) 0) (string-trim res-for))
      alignments: aligns
      tblfm: (and (string? fm) (fx> (string-length (string-trim fm)) 0) (string-trim fm))))

(def (%pad-row (cells : :list) (ncols : :fixnum)) => :list
  (let lp ((xs cells) (k 0) (acc '()))
    (cond ((fx>= k ncols) (reverse acc))
          ((null? xs) (lp '() (fx+ k 1) (cons "" acc)))
          (else (lp (cdr xs) (fx+ k 1) (cons (escape-org-table-cell (car xs)) acc))))))

(def (%format-row-line (cells : :list)) => :string
  (string-append "| " (string-join cells " | ") " |"))

(def (format-org-table (spec : :t)) => :string
  (unless (org-table-spec? spec)
    (error "format-org-table expected OrgTableSpec" spec))
  (let* ((hdrs0 (.ref spec 'headers))
         (rows0 (.ref spec 'rows))
         (alns0 (.ref spec 'alignments))
         (nm    (.ref spec 'name))
         (rfor  (.ref spec 'results-for))
         (fm    (.ref spec 'tblfm))
         (ncols (max 1 (apply max (cons (length hdrs0)
                                        (cons (length alns0) (map length rows0))))))
         (hdrs  (if (pair? hdrs0) (%pad-row hdrs0 ncols) '()))
         (alns  (if (pair? alns0) (%pad-row alns0 ncols) '()))
         (rows  (map (lambda (r) (%pad-row r ncols)) rows0))
         (rule  (string-append "|"
                  (string-join (let lp ((k 0) (a '()))
                                 (if (fx>= k ncols) a (lp (fx+ k 1) (cons "---" a))))
                               "+")
                  "|"))
         (lines (append
                  (if rfor (list (string-append "#+RESULTS: " rfor))
                      (if nm (list (string-append "#+NAME: " nm)) '()))
                  (if (pair? hdrs) (list (%format-row-line hdrs)) '())
                  (if (pair? alns) (list (%format-row-line alns)) '())
                  (if (or (pair? hdrs) (pair? alns)) (list rule) '())
                  (if (pair? rows) (map %format-row-line rows)
                      (list (%format-row-line (%pad-row '("(empty)") ncols))))
                  (if fm (list (string-append "#+TBLFM: " fm)) '()))))
    (string-append (string-join lines "\n") "\n")))

;;; Parser-verified `:results table` upserter: attaches or replaces a pure
;;; drawerless `#+RESULTS: <block-name>` `OrgTable` immediately below the named
;;; `#+NAME: <block-name>` `#+BEGIN_SRC ... #+END_SRC` block (ZERO duplicate
;;; `* Eval Results:` headings, verified via `org-validate-parse!`).
(def (upsert-org-babel-table-results
       (org-doc : :string) (block-name : :string)
       (headers : :list) (rows : :list)
       tblfm: (fm : :t := #f)) => :string
  (let* ((bname (string-trim block-name))
         (tbl-s (format-org-table
                  (make-org-table-spec headers: headers rows: rows results-for: bname tblfm: fm)))
         (doc   (org-scan-projection-document org-doc '("TODO" "ACTIVE" "HYPOTHESIS")
                                                      '("DONE" "SUPERSEDED" "RETRACTED" "UNCERTAIN")))
         (bytes (.ref doc 'bytes))
         (total (u8vector-length bytes))
         (kws   (.ref doc 'keywords))
         (drs   (.ref doc 'drawers-and-specials))
         (tbs   (if (.slot? doc 'tables) (.ref doc 'tables) '()))
         (sbs   (.ref doc 'src-blocks))
         (matched-sb
          (find (lambda (sb)
                  (find (lambda (kw)
                          (and (equal? (.ref kw 'parent-id) (.ref sb 'parent-id))
                               (string-ci=? (.ref kw 'key) "NAME")
                               (equal? (string-trim (.ref kw 'value)) bname)
                               (fx<= (.ref kw 'end) (.ref sb 'start))
                               (string-empty? (string-trim (utf8-slice-bytes bytes (.ref kw 'end) (.ref sb 'start))))))
                        kws))
                sbs)))
    (if (not matched-sb)
      (let ((out (string-append (string-trim org-doc) "\n\n" tbl-s)))
        (org-validate-parse! out) out)
      (let* ((sb-end (.ref matched-sb 'end))
             (sb-pid (.ref matched-sb 'parent-id))
             (res-kw (find (lambda (kw)
                             (and (equal? (.ref kw 'parent-id) sb-pid)
                                  (string-ci=? (.ref kw 'key) "RESULTS")
                                  (equal? (string-trim (.ref kw 'value)) bname)
                                  (fx>= (.ref kw 'start) sb-end)))
                           kws))
             (res-dr (and res-kw
                          (find (lambda (dr)
                                  (and (equal? (.ref dr 'parent-id) sb-pid)
                                       (string-ci=? (.ref dr 'name) "RESULTS")
                                       (fx>= (.ref dr 'start) (.ref res-kw 'end))
                                       (string-empty? (string-trim (utf8-slice-bytes bytes (.ref res-kw 'end) (.ref dr 'start))))))
                                drs)))
             (res-tb (and res-kw (not res-dr)
                          (find (lambda (tb)
                                  (and (equal? (.ref tb 'parent-id) sb-pid)
                                       (fx>= (.ref tb 'start) (.ref res-kw 'end))
                                       (string-empty? (string-trim (utf8-slice-bytes bytes (.ref res-kw 'end) (.ref tb 'start))))))
                                tbs)))
             (out
              (cond
                ((and res-kw (or res-dr res-tb))
                 (let ((r-start (.ref res-kw 'start))
                       (r-end   (.ref (or res-dr res-tb) 'end)))
                   (string-append (utf8-slice-bytes bytes 0 r-start)
                                  tbl-s
                                  (utf8-slice-bytes bytes r-end total))))
                (else
                 (let ((sep (if (and (fx> sb-end 0) (fx= (u8vector-ref bytes (fx- sb-end 1)) 10))
                              "\n" "\n\n")))
                   (string-append (utf8-slice-bytes bytes 0 sb-end)
                                  sep tbl-s
                                  (utf8-slice-bytes bytes sb-end total)))))))
        (org-validate-parse! out)
        out))))

;;; Extracts a hash-table `table-name -> (cons headers data-rows)` across all
;;; `#+NAME:` / `#+TBLNAME:` / `#+RESULTS:` `OrgTable` elements in `scanned-doc` (`O(N)`).
(def (extract-org-named-tables-map (scanned-doc : :t)) => :t
  (let ((ht (make-hash-table))
        (bytes (.ref scanned-doc 'bytes))
        (kws   (.ref scanned-doc 'keywords))
        (tbs   (if (.slot? scanned-doc 'tables) (.ref scanned-doc 'tables) '())))
    (for-each
      (lambda (tb)
        (let* ((t-start (.ref tb 'start))
               (t-pid   (.ref tb 'parent-id))
               (aff-kw  (let lp ((xs (reverse kws)))
                          (cond ((null? xs) #f)
                                ((let ((kw (car xs)))
                                   (and (equal? (.ref kw 'parent-id) t-pid)
                                        (let ((k (.ref kw 'key)))
                                          (or (string-ci=? k "NAME")
                                              (string-ci=? k "TBLNAME")
                                              (string-ci=? k "RESULTS")))
                                        (fx<= (.ref kw 'end) t-start)
                                        (string-empty? (string-trim (utf8-slice-bytes bytes (.ref kw 'end) t-start)))))
                                 (car xs))
                                (else (lp (cdr xs)))))))
          (when aff-kw
            (let ((nm (string-trim (.ref aff-kw 'value))))
              (when (fx> (string-length nm) 0)
                (hash-put! ht nm (cons (or (.ref tb 'headers) '())
                                       (or (.ref tb 'rows) '()))))))))
      tbs)
    ht))

;;; Parses `:var rel_name=table_name` header arguments from an Org-Babel `src-block`
;;; into `((rel-sym . "table_name") ...)`.
(def (parse-babel-var-table-bindings (arg-keys : :list) (arg-raws : :list)) => :list
  (let lp ((ks arg-keys) (rs arg-raws) (acc '()))
    (if (or (null? ks) (null? rs))
      (reverse acc)
      (let ((k (string-trim (car ks)))
            (r (string-trim (car rs))))
        (if (not (string-ci=? k "var"))
          (lp (cdr ks) (cdr rs) acc)
          (let* ((val (if (and (fx>= (string-length r) 4)
                               (string-ci=? (substring r 0 4) ":var"))
                        (string-trim (substring r 4 (string-length r)))
                        r))
                 (eq-idx (let sc ((i 0))
                           (cond ((fx>= i (string-length val)) #f)
                                 ((char=? (string-ref val i) #\=) i)
                                 (else (sc (fx+ i 1)))))))
            (if (and eq-idx (fx> eq-idx 0) (fx< (fx+ eq-idx 1) (string-length val)))
              (let ((lhs (string-trim (substring val 0 eq-idx)))
                    (rhs (string-trim (substring val (fx+ eq-idx 1) (string-length val)))))
                (lp (cdr ks) (cdr rs) (cons (cons (string->symbol lhs) rhs) acc)))
              (lp (cdr ks) (cdr rs) acc))))))))
