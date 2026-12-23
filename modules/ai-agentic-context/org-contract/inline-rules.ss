;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Converged POO `+document` Inline `:org-contract` & L1 JSON Rule Engine
;;; (`modules/ai-agentic-context/org-contract/inline-rules.ss`).
;;;
;;; Compiles BOTH:
;;;   1. Inert inline `#+BEGIN_SRC scheme :org-contract` `(assert-org-element ...)`
;;;      blocks inside `.org` documents, AND
;;;   2. Declarative L1 JSON rules (`org-contract-rule<-json`),
;;; into canonical POO `+document` `OrgDocRuleType` rules evaluated directly
;;; over `org-doc-context` (`features/document/func.ss` + `parse-org-native-events`).
;;;
;;; INVARIANT: ZERO `eval`, ZERO `:orgize/.../org-elements/*`, ZERO
;;; `:orgize/.../org-contract/*`, ZERO regex, ZERO filesystem I/O, Fail-Closed.

(import (only-in :clan/poo/object .def .o .ref .slot? object? object<-alist)
        (only-in :clan/poo/type Type. define-type)
        (only-in :std/error exception->string)
        (only-in :std/list/list any every filter filter-map find append-map delete-duplicates/hash)
        (only-in :std/string/misc string-trim string-prefix? string-contains)
        (only-in :tao3k/agentic-ai-lab/modules/ai-agentic-context/funs-scope
                 agentic-ai-lab-ai-agentic-context-digest)
        "doc-ast.ss")

(export OrgContractDefinition.
        OrgContractDefinitionType
        org-contract-definition?
        OrgContractEvalResult.
        OrgContractEvalResultType
        org-contract-eval-result?
        make-org-contract-definition
        compile-inline-assertion->poo-rule
        org-contract-rule<-json
        org-contract-definition<-json
        extract-inline-org-contract-definitions
        evaluate-org-document-rules
        org-contract-memo-stats
        reset-org-contract-memo!)

(def org-doc-context org-doc-context-basic)
(def org-doc-records org-doc-records-basic)
(def org-doc-root org-doc-root-basic)
(def org-doc-children org-doc-children-basic)
(def org-doc-descendants org-doc-descendants-basic)
(def org-doc-field org-doc-field-basic)
(def org-doc-record-text org-doc-record-text-basic)
(def org-doc-diagnostic org-doc-diagnostic-basic)
(def org-doc-rule org-doc-rule-basic)
(def org-doc-rule? org-doc-rule-value?)

(def digest agentic-ai-lab-ai-agentic-context-digest)

;; ---------------------------------------------------------------------------
;; POO Prototypes & Predicates
;; ---------------------------------------------------------------------------

(.def OrgContractDefinition.
  (kind := 'agentic-ai-lab.ai-agentic-context.org-contract-definition.v1)
  (scope := 'document)
  (target-property := #f)
  (target-value := #f)
  (origin := 'poo-rule)
  (rule-digest := #f)
  (action-authorized? := #f))

(def (org-contract-definition? v) => :boolean
  (if (and (object? v)
           (.slot? v 'kind)
           (eq? (.ref v 'kind) 'agentic-ai-lab.ai-agentic-context.org-contract-definition.v1)
           (.slot? v 'contract-id) (string? (.ref v 'contract-id))
           (.slot? v 'scope) (memq (.ref v 'scope) '(document subtree inline-local))
           (.slot? v 'rules) (list? (.ref v 'rules))
           (every org-doc-rule? (.ref v 'rules))
           (.slot? v 'action-authorized?) (eq? (.ref v 'action-authorized?) #f))
    #t #f))

(define-type (OrgContractDefinitionType @ Type.)
  .element?: org-contract-definition?)

(.def OrgContractEvalResult.
  (kind := 'agentic-ai-lab.ai-agentic-context.org-contract-eval-result.v1)
  (action-authorized? := #f))

(def (org-contract-eval-result? v) => :boolean
  (if (and (object? v)
           (.slot? v 'kind)
           (eq? (.ref v 'kind) 'agentic-ai-lab.ai-agentic-context.org-contract-eval-result.v1)
           (.slot? v 'source-path) (string? (.ref v 'source-path))
           (.slot? v 'passed?) (boolean? (.ref v 'passed?))
           (.slot? v 'failures) (list? (.ref v 'failures))
           (.slot? v 'advisories) (list? (.ref v 'advisories))
           (.slot? v 'contract-definitions) (list? (.ref v 'contract-definitions))
           (.slot? v 'action-authorized?) (eq? (.ref v 'action-authorized?) #f))
    #t #f))

(define-type (OrgContractEvalResultType @ Type.)
  .element?: org-contract-eval-result?)

(def (make-org-contract-definition
      (contract-id : :string)
      (rules : :list)
      scope: (scope : :symbol := 'document)
      target-property: (target-property #f)
      target-value: (target-value #f)
      source-path: (source-path : :string := "")
      origin: (origin : :symbol := 'poo-rule)
      scope-record-id: (scope-record-id #f)
      rule-digest: (rule-digest #f))
  (unless (memq scope '(document subtree inline-local))
    (error "Invalid OrgContractDefinition scope" contract-id scope))
  (unless (every org-doc-rule? rules)
    (error "OrgContractDefinition rules must all satisfy org-doc-rule?" contract-id))
  (.o (:: @ OrgContractDefinition.)
      (contract-id)
      (scope)
      (target-property)
      (target-value)
      (source-path)
      (origin)
      (scope-record-id)
      (rules)
      (rule-digest)))

;; ---------------------------------------------------------------------------
;; Bounded Mutex-Guarded Rule Evaluation Memoization
;; ---------------------------------------------------------------------------

(def *org-contract-memo-mutex* (make-mutex 'org-contract-rule-memo))
(def *org-contract-memo-table* (make-hash-table))
(def *org-contract-memo-hits* 0)
(def *org-contract-memo-misses* 0)
(def *org-unit-memo-table* (make-hash-table))
(def *org-unit-memo-hits* 0)
(def *org-unit-memo-misses* 0)
(def +org-contract-memo-max-entries+ 256)
(def +org-unit-memo-max-entries+ 1024)

(def (org-contract-memo-stats)
  (mutex-lock! *org-contract-memo-mutex*)
  (let ((res (.o (hits := *org-contract-memo-hits*)
                 (misses := *org-contract-memo-misses*)
                 (entries := (hash-length *org-contract-memo-table*))
                 (file-memo-entries := (hash-length *org-contract-memo-table*))
                 (unit-memo-entries := (hash-length *org-unit-memo-table*))
                 (unit-memo-hits := *org-unit-memo-hits*)
                 (unit-memo-misses := *org-unit-memo-misses*))))
    (mutex-unlock! *org-contract-memo-mutex*)
    res))

(def (reset-org-contract-memo!)
  (mutex-lock! *org-contract-memo-mutex*)
  (set! *org-contract-memo-table* (make-hash-table))
  (set! *org-contract-memo-hits* 0)
  (set! *org-contract-memo-misses* 0)
  (set! *org-unit-memo-table* (make-hash-table))
  (set! *org-unit-memo-hits* 0)
  (set! *org-unit-memo-misses* 0)
  (mutex-unlock! *org-contract-memo-mutex*)
  #t)

;; ---------------------------------------------------------------------------
;; Pure Org Document Helpers over `org-doc-context`
;; ---------------------------------------------------------------------------

(def (opt-slot obj key default)
  (if (and (object? obj) (.slot? obj key)) (.ref obj key) default))

(def (record-direct-properties ctx rec)
  (let ((drawer (find (lambda (c) (equal? (.ref c 'kind) "property-drawer"))
                      (org-doc-children ctx rec))))
    (if (not drawer)
      '()
      (filter-map
       (lambda (c)
         (and (equal? (.ref c 'kind) "node-property")
              (let ((k (org-doc-field c "key"))
                    (v (or (org-doc-field c "value") "")))
                (and (string? k) (cons (string-upcase k) v)))))
       (org-doc-children ctx drawer)))))

(def (record-prop-ci props (key : :string))
  (let ((pair (assoc (string-upcase key) props)))
    (and pair (cdr pair))))

(def (split-csv-trimmed (raw : :string)) => :list
  (filter (lambda (s) (not (string-empty? s)))
          (map string-trim (string-split raw #\,))))

(def (normalize-severity sym)
  (let ((s (cond
             ((symbol? sym) (string-downcase (symbol->string sym)))
             ((string? sym) (string-downcase (string-trim sym)))
             (else ""))))
    (cond
      ((string=? s "error") 'error)
      ((string=? s "warning") 'warning)
      ((string=? s "advisory") 'advisory)
      ((string=? s "info") 'info)
      (else (error "Invalid Org contract assertion severity" sym)))))

(def (make-contract-diagnostic (contract-id : :string)
                               (rule-id : :string)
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
         (cons 'contract-id contract-id)
         (cons 'assertion-id rule-id)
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

(def (attach-contract-id-to-diagnostic (contract-id : :string) d)
  (if (and (object? d) (.slot? d 'contract-id) (.slot? d 'assertion-id))
    d
    (make-contract-diagnostic
     contract-id
     (or (opt-slot d 'rule-id #f) "org-doc.rule")
     (or (opt-slot d 'severity #f) 'error)
     (or (opt-slot d 'message #f) "Org document contract rule failed")
     fix: (or (opt-slot d 'fix #f) "")
     path: (or (opt-slot d 'path #f) "")
     element-id: (opt-slot d 'element-id #f)
     element-kind: (opt-slot d 'element-kind #f)
     byte-start: (opt-slot d 'byte-start #f)
     byte-end: (opt-slot d 'byte-end #f)
     subject: (opt-slot d 'subject #f))))

;; ---------------------------------------------------------------------------
;; Inert `#+BEGIN_SRC scheme :org-contract` -> POO `OrgDocRuleType` Compiler
;; (ZERO `eval`! Strictly inert S-expression data parsing & lowering.)
;; ---------------------------------------------------------------------------

(def (symbol-or-string->string x)
  (cond
    ((string? x) x)
    ((symbol? x) (symbol->string x))
    (else (error "Expected symbol or string in inline :org-contract form" x))))

(def (read-all-inert-sexps (body : :string)) => :list
  (let ((port (open-input-string body)))
    (let loop ((acc '()))
      (let ((datum (read port)))
        (if (eof-object? datum)
          (reverse acc)
          (loop (cons datum acc)))))))

(def (compile-property-value-matcher expected)
  (cond
    ((string? expected)
     (lambda (actual) (and (string? actual) (string=? actual expected))))
    ((number? expected)
     (lambda (actual)
       (or (and (number? actual) (= actual expected))
           (and (string? actual)
                (let ((n (string->number (string-trim actual))))
                  (and (number? n) (= n expected)))))))
    ((symbol? expected)
     (let ((s (symbol->string expected)))
       (lambda (actual) (and (string? actual) (string=? actual s)))))
    ((and (pair? expected) (symbol? (car expected)))
     (case (car expected)
       ((one-of in)
        (let ((vals (map symbol-or-string->string (cdr expected))))
          (lambda (actual) (and (string? actual) (if (member actual vals) #t #f)))))
       ((prefix)
        (let ((p (symbol-or-string->string (cadr expected))))
          (lambda (actual) (and (string? actual) (string-prefix? p actual)))))
       ((contains)
        (let ((sub (symbol-or-string->string (cadr expected))))
          (lambda (actual) (and (string? actual) (if (string-contains actual sub) #t #f)))))
       ((non-empty)
        (lambda (actual) (and (string? actual) (not (string-empty? (string-trim actual))))))
       (else
        (error "Unsupported property matcher in inline :org-contract" expected))))
    (else
     (error "Invalid property value matcher in inline :org-contract" expected))))

(def (compile-clause-pred clause)
  (unless (and (pair? clause) (symbol? (car clause)))
    (error "Invalid clause in inline :org-contract query" clause))
  (case (car clause)
    ((property field)
     (unless (fx>= (length clause) 3)
       (error "Malformed (property <field> <value>) clause" clause))
     (let* ((field-name (symbol-or-string->string (cadr clause)))
            (val-match (compile-property-value-matcher (caddr clause))))
       (lambda (_ctx rec)
         (let ((actual (org-doc-field rec field-name)))
           (cond
             ((val-match actual) #t)
             ;; Support Org-style `property:<KEY>` lookup directly on headline/root
             ((string-prefix? "property:" field-name)
              (let* ((pkey (substring field-name 9 (string-length field-name)))
                     (v (record-prop-ci (record-direct-properties _ctx rec) pkey)))
                (val-match v)))
             (else #f))))))
    ((all-of and)
     (let ((preds (map compile-clause-pred (cdr clause))))
       (lambda (ctx rec) (every (lambda (p) (p ctx rec)) preds))))
    ((any-of or)
     (let ((preds (map compile-clause-pred (cdr clause))))
       (lambda (ctx rec) (if (any (lambda (p) (p ctx rec)) preds) #t #f))))
    ((not)
     (unless (fx= (length clause) 2)
       (error "Malformed (not <clause>) in inline :org-contract" clause))
     (let ((inner (compile-clause-pred (cadr clause))))
       (lambda (ctx rec) (not (inner ctx rec)))))
    (else
     (error "Unsupported clause in inline :org-contract query" clause))))

(def (dedup-records-by-id (recs : :list)) => :list
  (let ((seen (make-hash-table-eqv))
        (out '()))
    (for-each
     (lambda (r)
       (let ((rid (.ref r 'id)))
         (unless (hash-key? seen rid)
           (hash-put! seen rid #t)
           (set! out (cons r out)))))
     recs)
    (reverse out)))

(def (compile-org-elements-query qform) => :procedure
  (unless (and (pair? qform) (eq? (car qform) 'org-elements) (fx>= (length qform) 2))
    (error "Inline :org-contract query must start with (org-elements <kind> ...)" qform))
  (let* ((kind-sym (cadr qform))
         (kind-str (if (memq kind-sym '(any *)) #f (symbol-or-string->string kind-sym)))
         (tail (cddr qform))
         (rel-form (and (pair? tail)
                        (pair? (car tail))
                        (memq (caar tail) '(child-of descendant-of at self any))
                        (car tail)))
         (clause-forms (if rel-form (cdr tail) tail))
         (clause-preds (map compile-clause-pred clause-forms)))
    (def (base-candidates ctx env)
      (cond
        ((or (not rel-form) (eq? (car rel-form) 'any))
         (org-doc-records ctx))
        (else
         (unless (and (fx= (length rel-form) 2) (symbol? (cadr rel-form)))
           (error "Malformed relation in inline :org-contract query" rel-form))
         (let* ((rel (car rel-form))
                (target-var (cadr rel-form))
                (entry (assq target-var env)))
           (unless entry
             (error "Unbound target variable in inline :org-contract relation" target-var))
           (let ((targets (cdr entry)))
             (dedup-records-by-id
              (case rel
                ((at self) targets)
                ((child-of)
                 (append-map (lambda (t) (org-doc-children ctx t)) targets))
                ((descendant-of)
                 (append-map (lambda (t) (org-doc-descendants ctx t)) targets))
                (else '()))))))))
    (lambda (ctx env)
      (filter
       (lambda (rec)
         (and (or (not kind-str) (equal? (.ref rec 'kind) kind-str))
              (every (lambda (p) (p ctx rec)) clause-preds)))
       (base-candidates ctx env)))))

(def (compile-expect-check expect-form)
  (unless (and (pair? expect-form) (eq? (car expect-form) 'expect) (fx>= (length expect-form) 3))
    (error "Malformed (expect ...) form in inline :org-contract" expect-form))
  (let ((op (cadr expect-form))
        (n (caddr expect-form)))
    (unless (and (symbol? op) (exact-integer? n) (>= n 0))
      (error "Invalid (expect <op> <nonneg-int>) in inline :org-contract" expect-form))
    (case op
      ((exactly) (values (lambda (actual) (= actual n)) (string-append "exactly " (number->string n))))
      ((at-least) (values (lambda (actual) (>= actual n)) (string-append "at-least " (number->string n))))
      ((at-most) (values (lambda (actual) (<= actual n)) (string-append "at-most " (number->string n))))
      ((between)
       (unless (and (fx= (length expect-form) 4) (exact-integer? (cadddr expect-form)))
         (error "Invalid (expect between <lo> <hi>) in inline :org-contract" expect-form))
       (let ((hi (cadddr expect-form)))
         (values (lambda (actual) (and (>= actual n) (<= actual hi)))
                 (string-append "between " (number->string n) " and " (number->string hi)))))
      (else (error "Unsupported expect operator in inline :org-contract" op)))))

;;; Compiles one inert `(assert-org-element ...)` S-expression directly into a
;;; canonical POO `+document` `OrgDocRuleType` rule!
(def (compile-inline-assertion->poo-rule form (contract-id : :string := "inline.org-contract"))
  (unless (and (pair? form) (eq? (car form) 'assert-org-element) (fx>= (length form) 5))
    (error "Inline :org-contract block only permits (assert-org-element ...) forms" form))
  (let* ((assertion-id (cadr form))
         (severity (normalize-severity (caddr form)))
         (rest (cdddr form)))
    (unless (string? assertion-id)
      (error "assert-org-element ID must be a string" assertion-id))
    (let* ((bindings-form (and (pair? rest) (pair? (car rest)) (eq? (caar rest) 'bindings) (car rest)))
           (after-bindings (if bindings-form (cdr rest) rest))
           (query-form (and (pair? after-bindings) (car after-bindings)))
           (tail (if (pair? after-bindings) (cdr after-bindings) '()))
           (expect-form (find (lambda (x) (and (pair? x) (eq? (car x) 'expect))) tail))
           (msg-form (find (lambda (x) (and (pair? x) (eq? (car x) 'message))) tail))
           (fix-form (find (lambda (x) (and (pair? x) (eq? (car x) 'fix))) tail)))
      (unless query-form
        (error "assert-org-element missing (org-elements ...) query" assertion-id))
      (unless expect-form
        (error "assert-org-element missing (expect ...) clause" assertion-id))
      (let* ((compiled-bindings
              (if bindings-form
                (map (lambda (b)
                       (unless (and (pair? b) (eq? (car b) 'bind) (fx= (length b) 3) (symbol? (cadr b)))
                         (error "Malformed (bind <var> <query>) in inline :org-contract" b))
                       (cons (cadr b) (compile-org-elements-query (caddr b))))
                     (cdr bindings-form))
                '()))
             (compiled-query (compile-org-elements-query query-form))
             (custom-msg (and msg-form (pair? (cdr msg-form)) (string? (cadr msg-form)) (cadr msg-form)))
             (custom-fix (and fix-form (pair? (cdr fix-form)) (string? (cadr fix-form)) (cadr fix-form))))
        (let-values (((check-count expect-desc) (compile-expect-check expect-form)))
          (org-doc-rule assertion-id
            (lambda (ctx scope)
              (let* ((env0 (list (cons 'scope (if scope (list scope) '()))))
                     (env (foldl (lambda (b acc)
                                   (cons (cons (car b) ((cdr b) ctx acc)) acc))
                                 env0
                                 compiled-bindings))
                     (matched (compiled-query ctx env))
                     (actual (length matched)))
                (if (check-count actual)
                  '()
                  (list (make-contract-diagnostic
                         contract-id
                         assertion-id
                         severity
                         (or custom-msg
                             (string-append "Org contract assertion `" assertion-id
                                            "` expected " expect-desc
                                            ", found " (number->string actual)))
                         fix: (or custom-fix "")
                         path: (.ref ctx 'rel-path)
                         element-id: (and scope (.ref scope 'id))
                         element-kind: (and scope (.ref scope 'kind))
                         byte-start: (and scope (.ref scope 'start))
                         byte-end: (and scope (.ref scope 'end)))))))))))))

;; ---------------------------------------------------------------------------
;; L1 JSON Declarative Rule Decoder -> POO `OrgDocRuleType`
;; ---------------------------------------------------------------------------

(def (jref ht (key : :string) (default #f))
  (if (and (hash-table? ht) (hash-key? ht key))
    (hash-get ht key)
    default))

(def (org-contract-rule<-json jspec (contract-id : :string := "json.org-contract"))
  (unless (hash-table? jspec)
    (error "L1 JSON contract rule must be a JSON object" jspec))
  (let* ((kind (jref jspec "kind"))
         (severity (normalize-severity (or (jref jspec "severity") "error")))
         (msg (jref jspec "message"))
         (fix (or (jref jspec "fix") "")))
    (unless (string? kind)
      (error "L1 JSON contract rule missing string `kind`" jspec))
    (cond
      ((string=? kind "require-root-property")
       (let ((key (jref jspec "key"))
             (val (jref jspec "value"))
             (id (or (jref jspec "id") (string-append "json.require-prop:" (or (jref jspec "key") "")))))
         (unless (string? key) (error "require-root-property needs string `key`" jspec))
         (let ((allowed (cond ((string? val) (list val))
                              ((list? val) val)
                              (else #f))))
           (org-doc-rule id
             (lambda (ctx _scope)
               (let ((actual (org-doc-root-property-basic ctx key)))
                 (cond
                   ((or (not actual) (string-empty? actual))
                    (list (make-contract-diagnostic
                           contract-id id severity
                           (or msg (string-append "Missing required root property :" key ":"))
                           fix: fix path: (.ref ctx 'rel-path) subject: key)))
                   ((and allowed (pair? allowed) (not (member actual allowed)))
                    (list (make-contract-diagnostic
                           contract-id id severity
                           (or msg (string-append "Root property :" key ": value `" actual "` not allowed"))
                           fix: fix path: (.ref ctx 'rel-path) subject: actual)))
                   (else '()))))))))
      ((string=? kind "require-keyword")
       (let ((key (jref jspec "key"))
             (id (or (jref jspec "id") (string-append "json.require-kw:" (or (jref jspec "key") "")))))
         (unless (string? key) (error "require-keyword needs string `key`" jspec))
         (org-doc-rule id
           (lambda (ctx _scope)
             (let ((vals (filter (lambda (v) (not (string-empty? v)))
                                 (org-doc-keyword-values-basic ctx key))))
               (if (pair? vals)
                 '()
                 (list (make-contract-diagnostic
                        contract-id id severity
                        (or msg (string-append "Missing required keyword #+" key ":"))
                        fix: fix path: (.ref ctx 'rel-path) subject: key))))))))
      ((string=? kind "require-headings")
       (let ((titles (jref jspec "titles"))
             (id (or (jref jspec "id") "json.require-headings")))
         (unless (and (list? titles) (every string? titles))
           (error "require-headings needs string list `titles`" jspec))
         (org-doc-rule id
           (lambda (ctx _scope)
             (filter-map
              (lambda (title)
                (let ((found? (any (lambda (hl)
                                     (let ((t (or (org-doc-field hl "source-title")
                                                  (org-doc-field hl "title") "")))
                                       (string-contains (string-downcase t) (string-downcase title))))
                                   (.ref ctx 'headlines))))
                  (and (not found?)
                       (make-contract-diagnostic
                        contract-id id severity
                        (or msg (string-append "Missing required heading '" title "'"))
                        fix: fix path: (.ref ctx 'rel-path) subject: title))))
              titles)))))
      ((string=? kind "forbid-terms")
       (let ((terms (jref jspec "terms"))
             (id (or (jref jspec "id") "json.forbid-terms")))
         (unless (and (list? terms) (every string? terms))
           (error "forbid-terms needs string list `terms`" jspec))
         (org-doc-rule id
           (lambda (ctx _scope)
             (let ((low (string-downcase (.ref ctx 'source-text))))
               (filter-map
                (lambda (term)
                  (and (string-contains low (string-downcase term))
                       (make-contract-diagnostic
                        contract-id id severity
                        (or msg (string-append "Document contains forbidden term '" term "'"))
                        fix: fix path: (.ref ctx 'rel-path) subject: term)))
                terms))))))
      ((string=? kind "assert-element")
       (let* ((id (or (jref jspec "id") "json.assert-element"))
              (elem-kind (or (jref jspec "element_kind") "any"))
              (rel-str (or (jref jspec "relation") "descendant-of"))
              (where-ht (jref jspec "where"))
              (exp-ht (jref jspec "expect"))
              (exp-op (string->symbol (or (and (hash-table? exp-ht) (jref exp-ht "op")) "at-least")))
              (exp-cnt (or (and (hash-table? exp-ht) (jref exp-ht "count")) 1))
              (clauses
               (if (hash-table? where-ht)
                 (let ((acc '()))
                   (hash-for-each
                    (lambda (k v)
                      (set! acc (cons (list 'property k v) acc)))
                    where-ht)
                   acc)
                 '()))
              (qform (append (list 'org-elements (string->symbol elem-kind)
                                   (list (string->symbol rel-str) 'scope))
                             clauses))
              (aform (append (list 'assert-org-element id severity '(bindings) qform
                                   (list 'expect exp-op exp-cnt))
                             (if (string? msg) (list (list 'message msg)) '())
                             (if (and (string? fix) (not (string-empty? fix)))
                               (list (list 'fix fix))
                               '()))))
         (compile-inline-assertion->poo-rule aform contract-id)))
      (else
       (error "Unsupported L1 JSON Org contract rule kind" kind)))))

(def (org-contract-definition<-json jspec (default-id : :string := "json.layer-contract"))
  (unless (hash-table? jspec)
    (error "L1 JSON contract definition must be a JSON object" jspec))
  (let* ((cid (or (jref jspec "contract_id") (jref jspec "id") default-id))
         (scope-str (or (jref jspec "scope") "document"))
         (scope (cond
                  ((string-ci=? scope-str "document") 'document)
                  ((string-ci=? scope-str "subtree") 'subtree)
                  (else (error "Invalid L1 JSON contract scope" scope-str))))
         (target-prop (jref jspec "target_property"))
         (target-val (jref jspec "target_value"))
         (raw-rules (or (jref jspec "rules")
                        (if (jref jspec "kind") (list jspec) '())))
         (rules (map (lambda (r) (org-contract-rule<-json r cid)) raw-rules)))
    (make-org-contract-definition
     cid rules
     scope: scope
     target-property: target-prop
     target-value: target-val
     origin: 'json-layer
     rule-digest: (digest (list 'json-contract-def.v1 cid scope target-prop target-val raw-rules)))))

;; ---------------------------------------------------------------------------
;; Extract Inline `#+BEGIN_SRC scheme :org-contract` Definitions from `org-doc-context`
;; ---------------------------------------------------------------------------

(def (src-block-is-org-contract? rec) => :boolean
  (if (and (equal? (.ref rec 'kind) "src-block")
           (let ((lang (org-doc-field rec "language"))
                 (hkeys (org-doc-field rec "header-keys")))
             (or (and (string? lang) (string-ci=? lang "org-contract"))
                 (and (string? lang)
                      (string-ci=? lang "scheme")
                      (list? hkeys)
                      (any (lambda (k)
                             (or (string-ci=? k "org-contract")
                                 (string-ci=? k ":org-contract")))
                           hkeys)))))
    #t #f))

(def (find-enclosing-headline ctx by-id rec)
  (let loop ((pid (.ref rec 'parent)))
    (cond
      ((not pid) #f)
      (else
       (let ((p (hash-get by-id pid)))
         (cond
           ((not p) #f)
           ((equal? (.ref p 'kind) "headline") p)
           (else (loop (.ref p 'parent)))))))))

;;; Extracts all inline `#+BEGIN_SRC scheme :org-contract` blocks from `ctx`
;;; (`org-doc-context`) and compiles them into first-class POO
;;; `OrgContractDefinition.` objects backed by `OrgDocRuleType` rules.
;;; Returns `(values definitions parse-error-diagnostics)` (Fail-Closed!).
(def (extract-inline-org-contract-definitions (source-path : :string) ctx)
  (let ((by-id (make-hash-table-eqv))
        (defs-rev '())
        (errs-rev '()))
    (for-each (lambda (r) (hash-put! by-id (.ref r 'id) r)) (org-doc-records ctx))
    (for-each
     (lambda (rec)
       (when (src-block-is-org-contract? rec)
         (let* ((body (or (org-doc-field rec "body") ""))
                (hl (find-enclosing-headline ctx by-id rec))
                (hl-props (if hl (record-direct-properties ctx hl) '()))
                (decl-cid (record-prop-ci hl-props "CONTRACT_ID"))
                (decl-scope (record-prop-ci hl-props "CONTRACT_SCOPE"))
                (target-prop (record-prop-ci hl-props "CONTRACT_TARGET_PROPERTY"))
                (target-val (record-prop-ci hl-props "CONTRACT_TARGET_VALUE"))
                (scope (cond
                         ((and (string? decl-scope) (string-ci=? decl-scope "subtree")) 'subtree)
                         ((and (string? decl-scope) (string-ci=? decl-scope "document")) 'document)
                         ((string? decl-scope)
                          (set! errs-rev
                            (cons (make-contract-diagnostic
                                   (or decl-cid "inline.org-contract")
                                   "org-contract.invalid-scope"
                                   'error
                                   (string-append "Invalid :CONTRACT_SCOPE: value: " decl-scope)
                                   path: source-path
                                   element-id: (.ref rec 'id)
                                   element-kind: "src-block"
                                   byte-start: (.ref rec 'start)
                                   byte-end: (.ref rec 'end))
                                  errs-rev))
                          'document)
                         (decl-cid 'document)
                         (hl 'inline-local)
                         (else 'document)))
                (cid (or decl-cid
                         (string-append "inline:" source-path ":" (number->string (.ref rec 'id)))))
                (scope-rec-id (and (eq? scope 'inline-local) hl (.ref hl 'id))))
           (with-catch
            (lambda (exn)
              (set! errs-rev
                (cons (make-contract-diagnostic
                       cid
                       "org-contract.syntax-error"
                       'error
                       (string-append "Failed to compile inline :org-contract block: "
                                      (exception->string exn))
                       path: source-path
                       element-id: (.ref rec 'id)
                       element-kind: "src-block"
                       byte-start: (.ref rec 'start)
                       byte-end: (.ref rec 'end))
                      errs-rev)))
            (lambda ()
              (let* ((forms (read-all-inert-sexps body))
                     (rules (map (lambda (f) (compile-inline-assertion->poo-rule f cid)) forms)))
                (when (null? rules)
                  (error "Empty inline :org-contract block" cid))
                (set! defs-rev
                  (cons (make-org-contract-definition
                         cid rules
                         scope: scope
                         target-property: target-prop
                         target-value: target-val
                         source-path: source-path
                         origin: 'inline-src-block
                         scope-record-id: scope-rec-id
                         rule-digest: (digest (list 'inline-contract.v1 cid scope target-prop target-val body)))
                        defs-rev))))))))
     (org-doc-records ctx))
    (values (reverse defs-rev) (reverse errs-rev))))

;; ---------------------------------------------------------------------------
;; Unified Converged Evaluator (`evaluate-org-document-rules`)
;; ---------------------------------------------------------------------------

(def (normalize-external-defs (raw-defs : :list)) => :list
  (map (lambda (d)
         (cond
           ((org-contract-definition? d) d)
           ((org-doc-rule? d)
            (make-org-contract-definition (.ref d 'id) (list d) scope: 'document origin: 'poo-rule))
           ((hash-table? d)
            (org-contract-definition<-json d))
           (else
            (error "Expected OrgContractDefinition., OrgDocRuleType, or JSON rule object" d))))
       raw-defs))

(def (evaluate-org-document-rules-uncached
      (source-path : :string)
      ctx
      (ext-defs : :list)
      (strict-contract-ref? : :boolean)
      (evaluate-local-definitions? : :boolean))
  (if (.ref ctx 'parse-error)
    (.o (:: @ OrgContractEvalResult.)
        (source-path)
        (passed? := #f)
        (failures := (list (make-contract-diagnostic
                            "org-contract.parse"
                            "org-contract.parse-error"
                            'error
                            (.ref ctx 'parse-error)
                            path: source-path)))
        (advisories := '())
        (contract-definitions := '()))
    (let-values (((local-defs parse-errs) (extract-inline-org-contract-definitions source-path ctx)))
      (let* ((root (org-doc-root ctx))
             (by-id (make-hash-table-eqv))
             (subtree-by-cid (make-hash-table))
             (all-diags-rev (reverse parse-errs)))
        (for-each (lambda (r) (hash-put! by-id (.ref r 'id) r)) (org-doc-records ctx))
        (def (run-def-on-scope! defn scope-rec)
          (let* ((cid (.ref defn 'contract-id))
                 (rdig (.ref defn 'rule-digest))
                 (unit-key
                  (and (eq? (.ref defn 'scope) 'subtree)
                       (string? rdig)
                       scope-rec
                       (digest (list 'org-unit-rule.v1 source-path rdig
                                     (org-doc-record-text ctx scope-rec))))))
            (if unit-key
              (let ((hit (begin
                           (mutex-lock! *org-contract-memo-mutex*)
                           (let ((v (hash-get *org-unit-memo-table* unit-key)))
                             (when v (set! *org-unit-memo-hits* (fx+ *org-unit-memo-hits* 1)))
                             (mutex-unlock! *org-contract-memo-mutex*)
                             v))))
                (if hit
                  (for-each (lambda (d) (set! all-diags-rev (cons d all-diags-rev))) hit)
                  (let ((out-rev '()))
                    (for-each
                     (lambda (rule)
                       (for-each
                        (lambda (d)
                          (set! out-rev (cons (attach-contract-id-to-diagnostic cid d) out-rev)))
                        ((.ref rule '.check) ctx scope-rec)))
                     (.ref defn 'rules))
                    (let ((out (reverse out-rev)))
                      (mutex-lock! *org-contract-memo-mutex*)
                      (when (fx>= (hash-length *org-unit-memo-table*) +org-unit-memo-max-entries+)
                        (set! *org-unit-memo-table* (make-hash-table)))
                      (hash-put! *org-unit-memo-table* unit-key out)
                      (set! *org-unit-memo-misses* (fx+ *org-unit-memo-misses* 1))
                      (mutex-unlock! *org-contract-memo-mutex*)
                      (for-each (lambda (d) (set! all-diags-rev (cons d all-diags-rev))) out)))))
              (for-each
               (lambda (rule)
                 (for-each
                  (lambda (d)
                    (set! all-diags-rev (cons (attach-contract-id-to-diagnostic cid d) all-diags-rev)))
                  ((.ref rule '.check) ctx scope-rec)))
               (.ref defn 'rules)))))
        ;; Register subtree definitions (external + optional local)
        (for-each
         (lambda (d)
           (when (eq? (.ref d 'scope) 'subtree)
             (let ((cid (.ref d 'contract-id)))
               (hash-put! subtree-by-cid cid (cons d (or (hash-get subtree-by-cid cid) '()))))))
         (append ext-defs (if evaluate-local-definitions? local-defs '())))
        ;; 1. Run document-scoped external definitions on document root
        (for-each
         (lambda (d)
           (when (and root (eq? (.ref d 'scope) 'document))
             (run-def-on-scope! d root)))
         ext-defs)
        ;; 2. Run local inline definitions (when evaluating a work/document layer)
        (when evaluate-local-definitions?
          (for-each
           (lambda (d)
             (case (.ref d 'scope)
               ((document)
                (when root (run-def-on-scope! d root)))
               ((inline-local)
                (let ((srec (and (.ref d 'scope-record-id)
                                 (hash-get by-id (.ref d 'scope-record-id)))))
                  (when srec (run-def-on-scope! d srec))))))
           local-defs))
        ;; 3. Run subtree-scoped definitions bound by `:CONTRACT_REF:` or `target-property`
        (let ((active-subtrees (filter (lambda (d) (eq? (.ref d 'scope) 'subtree))
                                       (append ext-defs (if evaluate-local-definitions? local-defs '())))))
          (for-each
           (lambda (hl)
             (let* ((props (record-direct-properties ctx hl))
                    (ref-raw (record-prop-ci props "CONTRACT_REF"))
                    (refs (if (string? ref-raw) (split-csv-trimmed ref-raw) '()))
                    (applied (make-hash-table)))
               ;; Explicit `:CONTRACT_REF:` bindings
               (for-each
                (lambda (cid)
                  (let ((defs (hash-get subtree-by-cid cid)))
                    (cond
                      ((pair? defs)
                       (unless (hash-key? applied cid)
                         (hash-put! applied cid #t)
                         (for-each (lambda (d) (run-def-on-scope! d hl)) (reverse defs))))
                      (strict-contract-ref?
                       (set! all-diags-rev
                         (cons (make-contract-diagnostic
                                cid
                                "org-contract.unknown-contract-ref"
                                'error
                                (string-append "Unknown :CONTRACT_REF: `" cid "` on headline")
                                fix: "Declare this subtree contract inline or extend a POO/JSON policy layer defining it"
                                path: source-path
                                element-id: (.ref hl 'id)
                                element-kind: "headline"
                                byte-start: (.ref hl 'start)
                                byte-end: (.ref hl 'end))
                               all-diags-rev))))))
                refs)
               ;; Property-targeted subtree contracts
               (for-each
                (lambda (d)
                  (let ((tp (.ref d 'target-property))
                        (tv (.ref d 'target-value))
                        (cid (.ref d 'contract-id)))
                    (when (and (string? tp) (not (hash-key? applied cid)))
                      (let ((actual (record-prop-ci props tp)))
                        (when (and (string? actual)
                                   (or (not (string? tv)) (string=? actual tv)))
                          (hash-put! applied cid #t)
                          (run-def-on-scope! d hl))))))
                active-subtrees)))
           (.ref ctx 'headlines)))
        (let* ((all-diags (reverse all-diags-rev))
               (failures (filter (lambda (d) (eq? (.ref d 'severity) 'error)) all-diags))
               (advisories (filter (lambda (d) (not (eq? (.ref d 'severity) 'error))) all-diags)))
          (.o (:: @ OrgContractEvalResult.)
              (source-path)
              (passed? := (null? failures))
              (failures)
              (advisories)
              (contract-definitions := local-defs)))))))

;;; Evaluates inline `#+BEGIN_SRC scheme :org-contract` blocks + inherited POO/JSON
;;; `OrgContractDefinition.` / `OrgDocRuleType` rules over `source-or-ctx`.
(def (evaluate-org-document-rules
      (source-path : :string)
      source-or-ctx
      (external-contract-defs : :list := '())
      (strict-contract-ref? : :boolean := #t)
      (evaluate-local-definitions? : :boolean := #t))
  (let* ((ext-defs (normalize-external-defs external-contract-defs))
         (memoizable? (and (string? source-or-ctx)
                           (every (lambda (d) (string? (.ref d 'rule-digest))) ext-defs)))
         (memo-key
          (and memoizable?
               (digest (list 'org-doc-rule-eval.v1
                             source-path
                             source-or-ctx
                             (map (lambda (d) (.ref d 'rule-digest)) ext-defs)
                             strict-contract-ref?
                             evaluate-local-definitions?)))))
    (if memo-key
      (let ((hit (begin
                   (mutex-lock! *org-contract-memo-mutex*)
                   (let ((v (hash-get *org-contract-memo-table* memo-key)))
                     (when v (set! *org-contract-memo-hits* (fx+ *org-contract-memo-hits* 1)))
                     (mutex-unlock! *org-contract-memo-mutex*)
                     v))))
        (if hit
          hit
          (let* ((ctx (org-doc-context source-path source-or-ctx))
                 (res (evaluate-org-document-rules-uncached
                       source-path ctx ext-defs strict-contract-ref? evaluate-local-definitions?)))
            (mutex-lock! *org-contract-memo-mutex*)
            (when (fx>= (hash-length *org-contract-memo-table*) +org-contract-memo-max-entries+)
              (set! *org-contract-memo-table* (make-hash-table)))
            (hash-put! *org-contract-memo-table* memo-key res)
            (set! *org-contract-memo-misses* (fx+ *org-contract-memo-misses* 1))
            (mutex-unlock! *org-contract-memo-mutex*)
            res)))
      (let ((ctx (if (string? source-or-ctx)
                   (org-doc-context source-path source-or-ctx)
                   source-or-ctx)))
        (evaluate-org-document-rules-uncached
         source-path ctx ext-defs strict-contract-ref? evaluate-local-definitions?)))))
