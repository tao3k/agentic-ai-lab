;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Boundary: pure higher-order Org Document Contract combinators over Orgize's
;;; parser-owned `OrgElementGraph`.
;;; Invariant: ZERO filesystem I/O, ZERO regex, ZERO `eval`, ZERO `objects.ss`
;;; import (RFC 169 + E007 compliant). All diagnostics are immutable POO values
;;; with `action-authority?: #f`.

(import (only-in :clan/poo/object .o .ref .slot? .all-slots object? object<-alist)
        (only-in :clan/poo/type validate)
        (only-in :std/list/list any every find filter filter-map delete-duplicates/hash)
        (only-in :std/string/misc string-trim string-prefix? string-contains)
        (only-in :orgize/languages/org/modules/org-elements/values org-element-graph-records)
        (only-in :tao3k/agentic-ai-lab/modules/query/semantic/orgize-source-interface
                 org-source-element-graph org-source-element-field)
        "types.ss")

(export ;; Graph & context helpers
        org-doc-context
        org-doc-records
        org-doc-root
        org-doc-children
        org-doc-descendants
        org-doc-field
        org-doc-root-property
        org-doc-keyword-values
        org-doc-record-text
        ;; First-class predicates
        org-pred-kind
        org-pred-field=
        org-pred-field-ci=
        org-pred-field-in
        org-pred-field-prefix
        org-pred-field-contains
        org-pred-not
        org-pred-and
        org-pred-or
        org-link-file-path
        org-link-confined?
        ;; Higher-order rule combinators
        org-doc-diagnostic
        org-doc-rule
        org-rule-all
        org-rule-any
        org-rule-not
        org-rule-when
        org-rule-forall
        org-rule-exists
        org-rule-forbid
        ;; Document-level authoring combinators
        org-rule-require-keyword
        org-rule-require-root-property
        org-rule-require-headings
        org-rule-forbid-link-escape
        org-rule-forbid-terms
        org-rule-forbid-filenames
        ;; Compilation & pure evaluation
        org-doc-compile-repo-contract
        org-doc-compile-governance-config
        org-doc-evaluate-source
        org-doc-evaluate-snapshot
        make-context-document-refinement)

;; ---------------------------------------------------------------------------
;; Pure string / path utilities (zero regex, zero filesystem I/O)
;; ---------------------------------------------------------------------------

(def (ascii-lower-code-local (c : :char)) => :fixnum
  (let ((n (char->integer c)))
    (if (and (>= n 65) (<= n 90)) (+ n 32) n)))

;; Zero-allocation ASCII case-insensitive substring search (no string-downcase copy).
(def (string-ci-contains? haystack needle)
  (if (not (and (string? haystack) (string? needle)))
    #f
    (let ((hlen (string-length haystack))
          (nlen (string-length needle)))
      (cond
        ((or (= nlen 0) (> nlen hlen)) #f)
        (else
         (let ((first-code (ascii-lower-code-local (string-ref needle 0)))
               (limit (- hlen nlen)))
           (let outer ((i 0))
             (cond
               ((> i limit) #f)
               ((= (ascii-lower-code-local (string-ref haystack i)) first-code)
                (let inner ((j 1))
                  (cond
                    ((>= j nlen) #t)
                    ((= (ascii-lower-code-local (string-ref haystack (+ i j)))
                        (ascii-lower-code-local (string-ref needle j)))
                     (inner (+ j 1)))
                    (else (outer (+ i 1))))))
               (else (outer (+ i 1)))))))))))

(def (strip-trailing-slash (path : :string))
  (let ((n (string-length path)))
    (if (and (> n 0) (char=? (string-ref path (- n 1)) #\/))
      (strip-trailing-slash (substring path 0 (- n 1)))
      path)))

(def (path-dirname (rel-path : :string))
  (let ((parts (string-split rel-path #\/)))
    (if (or (null? parts) (null? (cdr parts)))
      ""
      (string-join (reverse (cdr (reverse parts))) "/"))))

(def (path-basename (rel-path : :string))
  (let ((parts (string-split rel-path #\/)))
    (if (null? parts) "" (car (reverse parts)))))

;; Pure lexical normalization of a relative path from `base-dir`.
;; Returns normalized relative string or `#f` if it escapes above root (`..`),
;; is absolute (`/`), uses home (`~`), or has a Windows drive prefix.
(def (resolve-confined-relative-path base-dir raw-target)
  (let ((trimmed (string-trim raw-target)))
    (cond
      ((or (string-empty? trimmed)
           (char=? (string-ref trimmed 0) #\/)
           (char=? (string-ref trimmed 0) #\~)
           (and (>= (string-length trimmed) 2)
                (char=? (string-ref trimmed 1) #\:)))
       #f)
      (else
       (let* ((base-parts (if (string-empty? base-dir)
                            '()
                            (filter (lambda (s) (not (string-empty? s)))
                                    (string-split base-dir #\/))))
              (rel-parts (filter (lambda (s) (not (string-empty? s)))
                                 (string-split trimmed #\/))))
         (let loop ((rest rel-parts) (acc (reverse base-parts)))
           (cond
             ((null? rest) (string-join (reverse acc) "/"))
             ((string=? (car rest) ".") (loop (cdr rest) acc))
             ((string=? (car rest) "..")
              (if (null? acc) #f (loop (cdr rest) (cdr acc))))
             (else (loop (cdr rest) (cons (car rest) acc))))))))))

(def (strip-org-link-search-option (s : :string))
  (let ((n (string-length s)))
    (let loop ((i 0))
      (cond
        ((>= (+ i 1) n) s)
        ((and (char=? (string-ref s i) #\:)
              (char=? (string-ref s (+ i 1)) #\:))
         (substring s 0 i))
        (else (loop (+ i 1)))))))

;; Extract the filesystem path from an Org `link` element's `"path"` field
;; (e.g. `"file:../foo.org::#anchor"` -> `"../foo.org"`). Returns `#f` for
;; non-file links (`https:`, `id:`, internal `#custom-id`, etc.).
(def (org-link-file-path raw-link)
  (and (string? raw-link)
       (let ((s (string-trim raw-link)))
         (and (string-prefix? "file:" s)
              (strip-org-link-search-option
               (substring s 5 (string-length s)))))))

;; Pure confinement check for a `file:` link inside `doc-rel-path` belonging
;; to `repo-root` (e.g. `"core"` or `""`).
;; - If `allow-escape?` is `#f`, the resolved path must remain within `repo-root`
;;   (or match one of `allowed-prefixes`).
;; - Links escaping the entire workspace (`resolve-confined-relative-path` -> `#f`)
;;   are ALWAYS rejected.
(def (org-link-confined? doc-rel-path repo-root raw-link
                         (allow-escape? #f)
                         (allowed-prefixes '())) => :boolean
  (let ((file-part (org-link-file-path raw-link)))
    (if (not file-part)
      #t
      (let* ((base-dir (path-dirname doc-rel-path))
             (resolved (resolve-confined-relative-path base-dir file-part))
             (norm-root (strip-trailing-slash repo-root)))
        (if (not resolved)
          #f
          (let ((inside-repo?
                 (or (string-empty? norm-root)
                     (string=? resolved norm-root)
                     (string-prefix? (string-append norm-root "/") resolved)))
                (inside-allowed?
                 (and (pair? allowed-prefixes)
                      (any (lambda (prefix)
                             (let ((p (strip-trailing-slash prefix)))
                               (or (string=? resolved p)
                                   (string-prefix? (string-append p "/") resolved))))
                           allowed-prefixes))))
            (if (or inside-repo? allow-escape? inside-allowed?) #t #f)))))))

;; ---------------------------------------------------------------------------
;; Pure Org document graph context (parser-owned Orgize records)
;; ---------------------------------------------------------------------------

(def (org-doc-context (rel-path : :string)
                      (source-text : :string)
                      repo-root: (repo-root : :string := "")
                      owner-repo: (owner-repo : :symbol := 'unknown))
  (let* ((parsed
          (with-catch
            (lambda (err)
              (cons 'parse-error
                    (with-output-to-string (lambda () (display-exception err)))))
            (lambda ()
              (cons 'ok (org-source-element-graph source-text))))))
    (if (eq? (car parsed) 'parse-error)
      (object<-alist
       (list (cons 'kind 'context.org-doc-context.v1)
             (cons 'rel-path rel-path)
             (cons 'basename (path-basename rel-path))
             (cons 'repo-root (strip-trailing-slash repo-root))
             (cons 'owner-repo owner-repo)
             (cons 'source-text source-text)
             (cons 'bytes #f)
             (cons 'parse-error (cdr parsed))
             (cons 'graph #f)
             (cons 'root #f)
             (cons 'records '())
             (cons 'children-index (make-hash-table-eqv))
             (cons 'root-props (make-hash-table))
             (cons 'kw-index (make-hash-table))))
      (let* ((graph (cdr parsed))
             (records (org-element-graph-records graph))
             (children-index (make-hash-table-eqv))
             (id-index (make-hash-table-eqv))
             (root-props (make-hash-table))
             (kw-index (make-hash-table))
             (root-rec #f))
        (for-each
         (lambda (rec)
           (let ((rid (.ref rec 'id))
                 (p (.ref rec 'parent))
                 (k (.ref rec 'kind)))
             (hash-put! id-index rid rec)
             (when (equal? k "org-data")
               (set! root-rec rec))
             (when p
               (hash-put! children-index p
                          (cons rec (or (hash-get children-index p) '()))))))
         records)
        ;; Restore source order per parent
        (hash-for-each
         (lambda (k v) (hash-put! children-index k (reverse v)))
         children-index)
        ;; Single O(N) pass to index keywords & root properties (case-insensitive)
        (let ((root-id (and root-rec (.ref root-rec 'id))))
          (for-each
           (lambda (rec)
             (let ((k (.ref rec 'kind)))
               (cond
                 ((equal? k "keyword")
                  (let ((kw (org-doc-field rec "key"))
                        (val (org-doc-field rec "value")))
                    (when (and (string? kw) (string? val))
                      (let ((up (string-upcase (string-trim kw)))
                            (tv (string-trim val)))
                        (hash-put! kw-index up (cons tv (or (hash-get kw-index up) '())))
                        (when (string=? up "PROPERTY")
                          (let ((parts (filter (lambda (s) (not (string-empty? s)))
                                               (string-split tv #\space))))
                            (when (pair? parts)
                              (let* ((pkey (string-upcase (car parts)))
                                     (klen (string-length (car parts)))
                                     (pval (if (> (string-length tv) klen)
                                             (string-trim (substring tv klen (string-length tv)))
                                             "")))
                                (unless (hash-key? root-props pkey)
                                  (hash-put! root-props pkey pval))))))))))
                 ((and root-id (equal? k "node-property"))
                  (let* ((drawer (hash-get id-index (.ref rec 'parent)))
                         (drawer-parent (and drawer (.ref drawer 'parent))))
                    (when (equal? drawer-parent root-id)
                      (let ((pk (org-doc-field rec "key"))
                            (pv (org-doc-field rec "value")))
                        (when (and (string? pk) (string? pv))
                          (hash-put! root-props (string-upcase (string-trim pk))
                                     (string-trim pv))))))))))
           records))
        (hash-for-each
         (lambda (k v) (hash-put! kw-index k (reverse v)))
         kw-index)
        (object<-alist
         (list (cons 'kind 'context.org-doc-context.v1)
               (cons 'rel-path rel-path)
               (cons 'basename (path-basename rel-path))
               (cons 'repo-root (strip-trailing-slash repo-root))
               (cons 'owner-repo owner-repo)
               (cons 'source-text source-text)
               (cons 'bytes #f)
               (cons 'parse-error #f)
               (cons 'graph graph)
               (cons 'root root-rec)
               (cons 'records records)
               (cons 'children-index children-index)
               (cons 'root-props root-props)
               (cons 'kw-index kw-index)))))))

(def (org-doc-records ctx) (.ref ctx 'records))

(def (org-doc-root ctx)
  (if (.slot? ctx 'root)
    (.ref ctx 'root)
    (find (lambda (r) (equal? (.ref r 'kind) "org-data")) (.ref ctx 'records))))

(def (org-doc-children ctx record)
  (or (hash-get (.ref ctx 'children-index) (.ref record 'id)) '()))

;; Strict O(N) descendant traversal (O(1) fast path when scope is document root).
(def (org-doc-descendants ctx record)
  (let ((root (org-doc-root ctx)))
    (if (and root record (equal? (.ref record 'id) (.ref root 'id)))
      (let ((rid (.ref root 'id)))
        (filter (lambda (r) (not (equal? (.ref r 'id) rid))) (.ref ctx 'records)))
      (let loop ((stack (org-doc-children ctx record)) (acc '()))
        (if (null? stack)
          (reverse acc)
          (let* ((head (car stack))
                 (kids (org-doc-children ctx head)))
            (loop (if (null? kids)
                    (cdr stack)
                    (let push ((ks (reverse kids)) (s (cdr stack)))
                      (if (null? ks) s (push (cdr ks) (cons (car ks) s)))))
                  (cons head acc))))))))

(def (org-doc-field record field-name)
  (org-source-element-field record field-name))

(def (org-doc-record-text ctx record)
  (let* ((bytes (or (.ref ctx 'bytes) (string->utf8 (.ref ctx 'source-text))))
         (start (.ref record 'start))
         (end (.ref record 'end))
         (n (u8vector-length bytes)))
    (if (and (exact-integer? start) (exact-integer? end) (<= 0 start end n))
      (utf8->string (subu8vector bytes start end))
      "")))

;; O(1) case-insensitive lookup of a root `:PROPERTIES:` value or `#+PROPERTY:` keyword.
(def (org-doc-root-property ctx (key : :string))
  (let* ((upper (string-upcase key))
         (root-props (and (.slot? ctx 'root-props) (.ref ctx 'root-props))))
    (or (and root-props (hash-get root-props upper))
        (let ((root (org-doc-root ctx)))
          (and root
               (or (org-doc-field root (string-append "property:" key))
                   (org-doc-field root (string-append "property:" upper))))))))

(def (org-doc-keyword-values ctx (key : :string))
  (let ((kw-index (and (.slot? ctx 'kw-index) (.ref ctx 'kw-index))))
    (if kw-index
      (or (hash-get kw-index (string-upcase key)) '())
      '())))

;; ---------------------------------------------------------------------------
;; First-class Predicate Combinators (Element × Context -> Boolean)
;; ---------------------------------------------------------------------------

(def (org-pred-kind (expected : :string))
  (lambda (_ctx rec) (if (equal? (.ref rec 'kind) expected) #t #f)))

(def (org-pred-field= (field-name : :string) (expected : :string))
  (lambda (_ctx rec)
    (let ((v (org-doc-field rec field-name)))
      (if (and (string? v) (string=? (string-trim v) expected)) #t #f))))

(def (org-pred-field-ci= (field-name : :string) (expected : :string))
  (lambda (_ctx rec)
    (let ((v (org-doc-field rec field-name)))
      (if (and (string? v) (string-ci=? (string-trim v) expected)) #t #f))))

(def (org-pred-field-in (field-name : :string) (allowed : :list))
  (lambda (_ctx rec)
    (let ((v (org-doc-field rec field-name)))
      (if (and (string? v) (member (string-trim v) allowed)) #t #f))))

(def (org-pred-field-prefix (field-name : :string) (prefix : :string))
  (lambda (_ctx rec)
    (let ((v (org-doc-field rec field-name)))
      (if (and (string? v) (string-prefix? prefix (string-trim v))) #t #f))))

(def (org-pred-field-contains (field-name : :string) (needle : :string))
  (lambda (_ctx rec)
    (let ((v (org-doc-field rec field-name)))
      (if (and (string? v) (string-ci-contains? v needle)) #t #f))))

(def (org-pred-not (pred : :procedure))
  (lambda (ctx rec) (not (pred ctx rec))))

(def (org-pred-and . preds)
  (lambda (ctx rec) (if (every (lambda (p) (p ctx rec)) preds) #t #f)))

(def (org-pred-or . preds)
  (lambda (ctx rec) (if (any (lambda (p) (p ctx rec)) preds) #t #f)))

;; ---------------------------------------------------------------------------
;; Diagnostics & Higher-Order Rule Combinators
;; ---------------------------------------------------------------------------

(def (org-doc-diagnostic (rule-id : :string)
                         (severity : :symbol)
                         (message : :string)
                         fix: (fix : :string := "")
                         path: (path : :string := "")
                         element-id: (element-id #f)
                         element-kind: (element-kind #f)
                         byte-start: (byte-start #f)
                         byte-end: (byte-end #f)
                         subject: (subject #f))
  (object<-alist
   (list (cons 'kind 'context.org-doc-diagnostic.v1)
         (cons 'rule-id rule-id)
         (cons 'severity severity)
         (cons 'message message)
         (cons 'fix fix)
         (cons 'path path)
         (cons 'element-id element-id)
         (cons 'element-kind element-kind)
         (cons 'byte-start byte-start)
         (cons 'byte-end byte-end)
         (cons 'subject subject))))

(def (org-doc-rule (id : :string) (check-fn : :procedure))
  (object<-alist
   (list (cons 'kind 'context.org-doc-rule.v1)
         (cons 'id id)
         (cons '.check check-fn))))

(def (run-rule rule ctx scope)
  ((.ref rule '.check) ctx scope))

(def (has-error-diagnostic? diags) => :boolean
  (if (any (lambda (d) (eq? (.ref d 'severity) 'error)) diags) #t #f))

;; Conjunction: run all child rules and collect every diagnostic.
(def (org-rule-all (id : :string) (rules : :list))
  (org-doc-rule id
    (lambda (ctx scope)
      (apply append (map (lambda (r) (run-rule r ctx scope)) rules)))))

;; Disjunction: pass if ANY child rule passes without error; otherwise emit
;; diagnostic for the disjunction.
(def (org-rule-any (id : :string) (severity : :symbol) (rules : :list)
                   message: (message : :string := "none of the alternative Org document rules held")
                   fix: (fix : :string := ""))
  (org-doc-rule id
    (lambda (ctx scope)
      (if (any (lambda (r) (not (has-error-diagnostic? (run-rule r ctx scope)))) rules)
        '()
        (list (org-doc-diagnostic id severity message
                                  fix: fix
                                  path: (.ref ctx 'rel-path)
                                  element-id: (and scope (.ref scope 'id))
                                  element-kind: (and scope (.ref scope 'kind))
                                  byte-start: (and scope (.ref scope 'start))
                                  byte-end: (and scope (.ref scope 'end))))))))

;; Negation: fail if inner rule passed with zero error diagnostics.
(def (org-rule-not (id : :string) (severity : :symbol) inner-rule
                   message: (message : :string := "forbidden Org document rule matched")
                   fix: (fix : :string := ""))
  (org-doc-rule id
    (lambda (ctx scope)
      (if (has-error-diagnostic? (run-rule inner-rule ctx scope))
        '()
        (list (org-doc-diagnostic id severity message
                                  fix: fix
                                  path: (.ref ctx 'rel-path)
                                  element-id: (and scope (.ref scope 'id))
                                  element-kind: (and scope (.ref scope 'kind))
                                  byte-start: (and scope (.ref scope 'start))
                                  byte-end: (and scope (.ref scope 'end))))))))

;; Conditional implication: `(guard-fn ctx scope) => (run-rule consequent ctx scope)`
(def (org-rule-when (id : :string) (guard-fn : :procedure) consequent-rule)
  (org-doc-rule id
    (lambda (ctx scope)
      (if (guard-fn ctx scope)
        (run-rule consequent-rule ctx scope)
        '()))))

;; Universal quantifier: for EVERY element `e` selected by `(selector ctx scope)`,
;; evaluate `body-rule` with `e` bound as sub-scope.
(def (org-rule-forall (id : :string) (selector : :procedure) body-rule)
  (org-doc-rule id
    (lambda (ctx scope)
      (let ((targets (selector ctx scope)))
        (apply append
               (map (lambda (elem) (run-rule body-rule ctx elem)) targets))))))

;; Existential / cardinality quantifier over `(selector ctx scope)`.
(def (org-rule-exists (id : :string)
                      (severity : :symbol)
                      (selector : :procedure)
                      (op : :symbol)
                      (expected : :fixnum)
                      message: (message : :string := "Org element cardinality expectation failed")
                      fix: (fix : :string := ""))
  (org-doc-rule id
    (lambda (ctx scope)
      (let* ((matches (selector ctx scope))
             (actual (length matches))
             (ok? (case op
                    ((at-least) (>= actual expected))
                    ((exactly) (= actual expected))
                    ((at-most) (<= actual expected))
                    (else (error "unknown org-rule-exists operator" op)))))
        (if ok?
          '()
          (list (org-doc-diagnostic
                  id severity
                  (string-append message " (expected " (symbol->string op) " "
                                 (number->string expected) ", got " (number->string actual) ")")
                  fix: fix
                  path: (.ref ctx 'rel-path)
                  element-id: (and scope (.ref scope 'id))
                  element-kind: (and scope (.ref scope 'kind))
                  byte-start: (and scope (.ref scope 'start))
                  byte-end: (and scope (.ref scope 'end)))))))))

;; Universal prohibition: emit one diagnostic per matching element satisfying `pred`.
(def (org-rule-forbid (id : :string)
                      (severity : :symbol)
                      (selector : :procedure)
                      (pred : :procedure)
                      message: (message : :string := "forbidden Org element matched")
                      fix: (fix : :string := "")
                      subject-of: (subject-of #f))
  (org-rule-forall id selector
    (org-doc-rule id
      (lambda (ctx elem)
        (if (pred ctx elem)
          (list (org-doc-diagnostic
                  id severity message
                  fix: fix
                  path: (.ref ctx 'rel-path)
                  element-id: (.ref elem 'id)
                  element-kind: (.ref elem 'kind)
                  byte-start: (.ref elem 'start)
                  byte-end: (.ref elem 'end)
                  subject: (and subject-of (subject-of ctx elem))))
          '())))))

;; ---------------------------------------------------------------------------
;; High-Level Authoring Combinators (composing the primitives above)
;; ---------------------------------------------------------------------------

(def (org-rule-require-keyword (id : :string) (key : :string)
                               severity: (severity : :symbol := 'error))
  (org-doc-rule id
    (lambda (ctx _scope)
      (let ((vals (filter (lambda (v) (not (string-empty? v)))
                          (org-doc-keyword-values ctx key))))
        (if (pair? vals)
          '()
          (list (org-doc-diagnostic
                  id severity
                  (string-append "document is missing required keyword #+" key ":")
                  fix: (string-append "Add '#+" (string-downcase key) ": <value>' near top of document")
                  path: (.ref ctx 'rel-path)
                  subject: key)))))))

(def (org-rule-require-root-property (id : :string) (key : :string)
                                     in: (allowed #f)
                                     severity: (severity : :symbol := 'error))
  (org-doc-rule id
    (lambda (ctx _scope)
      (let ((val (org-doc-root-property ctx key)))
        (cond
          ((or (not val) (string-empty? val))
           (list (org-doc-diagnostic
                   id severity
                   (string-append "document is missing required root property :" key ":")
                   fix: (string-append "Declare :" key ": in root :PROPERTIES: drawer or #+property: " key " <value>")
                   path: (.ref ctx 'rel-path)
                   subject: key)))
          ((and allowed (pair? allowed) (not (member val allowed)))
           (list (org-doc-diagnostic
                   id severity
                   (string-append "root property :" key ": value '" val
                                  "' is outside closed vocabulary " (string-join allowed ", "))
                   fix: (string-append "Set :" key ": to one of: " (string-join allowed ", "))
                   path: (.ref ctx 'rel-path)
                   subject: val)))
          (else '()))))))

(def (org-rule-require-headings (id : :string) (required-titles : :list)
                                severity: (severity : :symbol := 'error))
  (org-rule-all id
    (map (lambda (title)
           (org-rule-exists
             (string-append id "." (string-downcase title))
             severity
             (lambda (ctx scope)
               (filter (lambda (rec)
                         (and (equal? (.ref rec 'kind) "headline")
                              (let ((t (or (org-doc-field rec "source-title")
                                           (org-doc-field rec "title")
                                           "")))
                                (string-ci-contains? t title))))
                       (org-doc-descendants ctx scope)))
             'at-least 1
             message: (string-append "document is missing required section heading '" title "'")
             fix: (string-append "Add a '* " title "' section to this document")))
         required-titles)))

(def (org-rule-forbid-link-escape (id : :string)
                                  severity: (severity : :symbol := 'error)
                                  allow-escape?: (allow-escape? : :boolean := #f)
                                  allowed-prefixes: (allowed-prefixes : :list := '()))
  (org-rule-forbid
    id severity
    (lambda (ctx scope)
      (filter (lambda (r) (equal? (.ref r 'kind) "link"))
              (org-doc-descendants ctx scope)))
    (lambda (ctx link-rec)
      (let ((raw (org-doc-field link-rec "path")))
        (not (org-link-confined? (.ref ctx 'rel-path)
                                 (.ref ctx 'repo-root)
                                 raw
                                 allow-escape?
                                 allowed-prefixes))))
    message: "Org file: link escapes owning repository boundary"
    fix: "Point link inside the owning repository or declare an explicit allowed upstream prefix"
    subject-of: (lambda (_ctx link-rec) (org-doc-field link-rec "path"))))

(def (org-rule-forbid-terms (id : :string)
                            (terms : :list)
                            severity: (severity : :symbol := 'error)
                            exempt-doc-kinds: (exempt-doc-kinds : :list := '()))
  (org-rule-when id
    (lambda (ctx _scope)
      (let ((dk (org-doc-root-property ctx "DOC_KIND")))
        (not (and dk (member dk exempt-doc-kinds)))))
    (org-doc-rule id
      (lambda (ctx _scope)
        (let ((text (.ref ctx 'source-text)))
          (filter-map
           (lambda (term)
             (and (string-ci-contains? text term)
                  (org-doc-diagnostic
                    id severity
                    (string-append "document contains cross-boundary term '" term "'")
                    fix: (string-append "Move this document to the owning repository or mark :DOC_KIND: historical-archive")
                    path: (.ref ctx 'rel-path)
                    subject: term)))
           terms))))))

(def (org-rule-forbid-filenames (id : :string)
                                (forbidden-names : :list)
                                severity: (severity : :symbol := 'error)
                                exempt-doc-kinds: (exempt-doc-kinds : :list := '("index" "historical-archive")))
  (org-rule-when id
    (lambda (ctx _scope)
      (let ((dk (org-doc-root-property ctx "DOC_KIND")))
        (not (and dk (member dk exempt-doc-kinds)))))
    (org-doc-rule id
      (lambda (ctx _scope)
        (let ((base (.ref ctx 'basename)))
          (if (any (lambda (pat) (string-ci-contains? base pat)) forbidden-names)
            (list (org-doc-diagnostic
                    id severity
                    (string-append "document filename '" base "' duplicates an upstream mechanism spec")
                    fix: "Converge into a thin pointer (:DOC_KIND: index) or move to the authoritative repository"
                    path: (.ref ctx 'rel-path)
                    subject: base))
            '()))))))

;; ---------------------------------------------------------------------------
;; Repo Governance Config -> Compiled Higher-Order Contract Profile
;; ---------------------------------------------------------------------------

(def (opt-slot obj slot default-val)
  (if (.slot? obj slot) (.ref obj slot) default-val))

(def (validate-relative-root-path (root : :string))
  (let ((trimmed (strip-trailing-slash (string-trim root))))
    (when (or (string-empty? trimmed)
              (char=? (string-ref trimmed 0) #\/)
              (char=? (string-ref trimmed 0) #\~)
              (any (lambda (seg) (or (string=? seg "..") (string=? seg ".")))
                   (string-split trimmed #\/)))
      (error "document governance root must be a confined relative path" root))
    trimmed))

(def (org-doc-compile-repo-contract (repo-key : :symbol) repo-config)
  (let* ((cfg (validate OrgDocRepoGovernanceConfig repo-config))
         (owner-repo (.ref cfg 'owner-repo))
         (repo-root (strip-trailing-slash (string-trim (opt-slot cfg 'repo-root ""))))
         (roots (map validate-relative-root-path (.ref cfg 'roots)))
         (filename-filter (opt-slot cfg 'filename-filter #f))
         (exclude-prefixes (map validate-relative-root-path (opt-slot cfg 'exclude-prefixes '())))
         (mode (.ref cfg 'mode))
         (_ (unless (memq mode '(report enforce))
              (error "document governance mode must be report or enforce" mode)))
         (_ (when (null? roots)
              (error "document governance repo must declare at least one root" repo-key)))
         (allow-escape? (opt-slot cfg 'allow-link-escape? #f))
         (allowed-prefixes (opt-slot cfg 'allowed-link-prefixes '()))
         (allowed-doc-kinds (opt-slot cfg 'allowed-doc-kinds '()))
         (allowed-statuses (opt-slot cfg 'allowed-statuses '()))
         (required-keywords (opt-slot cfg 'required-keywords '()))
         (required-root-props (opt-slot cfg 'required-root-properties '()))
         (sections-by-kind (opt-slot cfg 'required-sections-by-kind #f))
         (forbidden-terms (opt-slot cfg 'forbidden-terms '()))
         (exempt-doc-kinds (opt-slot cfg 'exempt-doc-kinds '()))
         (forbidden-filenames (opt-slot cfg 'forbidden-filenames '()))
         (prefix (symbol->string repo-key))
         (rules
          (append
           ;; 1. Required keywords (e.g. TITLE, LANGUAGE)
           (map (lambda (kw)
                  (org-rule-require-keyword
                    (string-append prefix ".keyword." (string-downcase kw))
                    kw))
                required-keywords)
           ;; 2. Required root properties (with closed vocabulary for OWNER_REPO / DOC_KIND / STATUS)
           (map (lambda (prop)
                  (let ((enum (cond
                                ((string-ci=? prop "OWNER_REPO") (list (symbol->string owner-repo)))
                                ((and (string-ci=? prop "DOC_KIND") (pair? allowed-doc-kinds)) allowed-doc-kinds)
                                ((and (string-ci=? prop "STATUS") (pair? allowed-statuses)) allowed-statuses)
                                (else #f))))
                    (org-rule-require-root-property
                      (string-append prefix ".prop." (string-downcase prop))
                      prop in: enum)))
                required-root-props)
           ;; 3. Closed DOC_KIND / STATUS check even if not listed in required-root-properties
           (if (pair? allowed-doc-kinds)
             (list (org-rule-when (string-append prefix ".doc-kind-vocab")
                     (lambda (ctx _s) (if (org-doc-root-property ctx "DOC_KIND") #t #f))
                     (org-rule-require-root-property
                       (string-append prefix ".doc-kind-vocab")
                       "DOC_KIND" in: allowed-doc-kinds)))
             '())
           (if (pair? allowed-statuses)
             (list (org-rule-when (string-append prefix ".status-vocab")
                     (lambda (ctx _s) (if (org-doc-root-property ctx "STATUS") #t #f))
                     (org-rule-require-root-property
                       (string-append prefix ".status-vocab")
                       "STATUS" in: allowed-statuses)))
             '())
           ;; 4. Conditional required sections by :DOC_KIND:
           (if (and sections-by-kind (object? sections-by-kind))
             (map (lambda (kind-sym)
                    (let ((kind-str (symbol->string kind-sym))
                          (titles (.ref sections-by-kind kind-sym)))
                      (org-rule-when (string-append prefix ".sections." kind-str)
                        (lambda (ctx _s)
                          (let ((dk (org-doc-root-property ctx "DOC_KIND")))
                            (and (string? dk) (string-ci=? dk kind-str))))
                        (org-rule-require-headings
                          (string-append prefix ".sections." kind-str)
                          titles))))
                  (.all-slots sections-by-kind))
             '())
           ;; 5. Link confinement (universal quantifier over every `link` element)
           (list (org-rule-forbid-link-escape
                   (string-append prefix ".link-confinement")
                   allow-escape?: allow-escape?
                   allowed-prefixes: allowed-prefixes))
           ;; 6. Cross-owner term isolation
           (if (pair? forbidden-terms)
             (list (org-rule-forbid-terms
                     (string-append prefix ".term-isolation")
                     forbidden-terms
                     exempt-doc-kinds: exempt-doc-kinds))
             '())
           ;; 7. Forbidden duplicate mechanism spec filenames
           (if (pair? forbidden-filenames)
             (list (org-rule-forbid-filenames
                     (string-append prefix ".duplicate-spec")
                     forbidden-filenames
                     exempt-doc-kinds: (if (pair? exempt-doc-kinds)
                                         exempt-doc-kinds
                                         '("index" "historical-archive"))))
             '()))))
    (object<-alist
     (list (cons 'kind 'context.org-doc-contract-profile.v1)
           (cons 'repo-key repo-key)
           (cons 'owner-repo owner-repo)
           (cons 'repo-root repo-root)
           (cons 'roots roots)
           (cons 'filename-filter filename-filter)
           (cons 'exclude-prefixes exclude-prefixes)
           (cons 'mode mode)
           (cons 'rule (org-rule-all (string-append prefix ".all") rules))
           (cons 'rule-count (length rules))))))

(def (org-doc-compile-governance-config config)
  (let* ((admitted (validate OrgDocGovernanceConfigContract config))
         (order (.ref admitted 'repo-order))
         (repos (.ref admitted 'repos)))
    (for-each
     (lambda (name)
       (unless (memq name order)
         (error "document governance repo is not listed in repo-order" name)))
     (.all-slots repos))
    (let ((pairs
           (map (lambda (name)
                  (unless (.slot? repos name)
                    (error "repo-order names a repo that is not defined" name))
                  (cons name (org-doc-compile-repo-contract name (.ref repos name))))
                order)))
      (object<-alist
       (list (cons 'repo-order order)
             (cons 'contracts (object<-alist pairs))
             (cons 'repo-count (length order)))))))

;; ---------------------------------------------------------------------------
;; Pure Document & Snapshot Evaluation
;; ---------------------------------------------------------------------------

(def (org-doc-evaluate-source contract-profile
                              (rel-path : :string)
                              (source-text : :string)
                              extra-rules: (extra-rules : :list := '()))
  (let* ((ctx (org-doc-context rel-path source-text
                               repo-root: (.ref contract-profile 'repo-root)
                               owner-repo: (.ref contract-profile 'owner-repo)))
         (mode (.ref contract-profile 'mode))
         (parse-err (.ref ctx 'parse-error)))
    (if parse-err
      (object<-alist
       (list (cons 'kind 'context.org-doc-receipt.v1)
             (cons 'rel-path rel-path)
             (cons 'owner-repo (.ref contract-profile 'owner-repo))
             (cons 'mode mode)
             (cons 'doc-kind #f)
             (cons 'status #f)
             (cons 'passed? (not (eq? mode 'enforce)))
             (cons 'clean? #f)
             (cons 'error-count 1)
             (cons 'warning-count 0)
             (cons 'diagnostics
                   (list (org-doc-diagnostic
                           "org.parse-error" 'error
                           (string-append "Orgize failed to parse document: " parse-err)
                           fix: "Fix Org syntax or oversized element count (>4096)"
                           path: rel-path)))
             (cons 'action-authority? #f)))
      (let* ((root (org-doc-root ctx))
             (base-rule (.ref contract-profile 'rule))
             (all-rule (if (null? extra-rules)
                         base-rule
                         (org-rule-all "eval.combined" (cons base-rule extra-rules))))
             (diags (run-rule all-rule ctx root))
             (err-count (length (filter (lambda (d) (eq? (.ref d 'severity) 'error)) diags)))
             (warn-count (length (filter (lambda (d) (eq? (.ref d 'severity) 'warning)) diags)))
             (clean? (= err-count 0))
             (passed? (if (eq? mode 'enforce) clean? #t)))
        (object<-alist
         (list (cons 'kind 'context.org-doc-receipt.v1)
               (cons 'rel-path rel-path)
               (cons 'owner-repo (.ref contract-profile 'owner-repo))
               (cons 'mode mode)
               (cons 'doc-kind (org-doc-root-property ctx "DOC_KIND"))
               (cons 'status (org-doc-root-property ctx "STATUS"))
               (cons 'passed? passed?)
               (cons 'clean? clean?)
               (cons 'error-count err-count)
               (cons 'warning-count warn-count)
               (cons 'diagnostics diags)
               (cons 'action-authority? #f)))))))

(def (org-doc-evaluate-snapshot contract-profile (documents : :list)
                                extra-rules: (extra-rules : :list := '()))
  (let* ((receipts
          (map (lambda (entry)
                 (org-doc-evaluate-source contract-profile (car entry) (cdr entry)
                                          extra-rules: extra-rules))
               documents))
         (total (length receipts))
         (clean-count (length (filter (lambda (r) (.ref r 'clean?)) receipts)))
         (failing (filter (lambda (r) (not (.ref r 'clean?))) receipts))
         (total-errors (foldl (lambda (r acc) (+ acc (.ref r 'error-count))) 0 receipts))
         (total-warnings (foldl (lambda (r acc) (+ acc (.ref r 'warning-count))) 0 receipts))
         (passed? (every (lambda (r) (.ref r 'passed?)) receipts)))
    (object<-alist
     (list (cons 'kind 'context.org-doc-repo-receipt.v1)
           (cons 'repo-key (.ref contract-profile 'repo-key))
           (cons 'owner-repo (.ref contract-profile 'owner-repo))
           (cons 'mode (.ref contract-profile 'mode))
           (cons 'total-documents total)
           (cons 'clean-documents clean-count)
           (cons 'violating-documents (length failing))
           (cons 'total-errors total-errors)
           (cons 'total-warnings total-warnings)
           (cons 'passed? passed?)
           (cons 'receipts receipts)
           (cons 'action-authority? #f)))))

(def (make-context-document-refinement exports)
  (lambda (inherited)
    (using (inherited :~ object?)
      (.o (:: self inherited)
          document: exports))))
