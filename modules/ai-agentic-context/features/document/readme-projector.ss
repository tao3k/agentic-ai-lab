;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Boundary: pure homoiconic Scheme S-expression -> NixOS-style Org-Contract
;;; module README projector for `(ai-agentic-context +document)`.
;;; Invariant: ZERO filesystem I/O, ZERO regex, ZERO `eval`. Uses Scheme's
;;; native reader (`read`) over in-memory strings and pure `match` over S-exprs.

(import (only-in :clan/poo/object .o .ref .slot? object<-alist)
        (only-in :std/list/list any filter filter-map take)
        (only-in :std/string/misc string-trim string-prefix? string-suffix? string-contains)
        (only-in :orgize/languages/org/modules/org-edit/emit
                 format-org-property-drawer
                 make-org-section-spec
                 format-org-section))

(export scheme-source->forms
        scheme-forms-extract-surface
        scheme-interface-descriptor
        project-module-readme-org)

;; ---------------------------------------------------------------------------
;; Pure homoiconic Scheme reader & formatting helpers
;; ---------------------------------------------------------------------------

(def (scheme-source->forms (source-text : :string)) => :list
  (let ((port (open-input-string source-text)))
    (let loop ((acc '()))
      (let ((form (read port)))
        (if (eof-object? form)
          (reverse acc)
          (loop (cons form acc)))))))

(def (truncate-str (s : :string) (max-len : :fixnum)) => :string
  (if (<= (string-length s) max-len)
    s
    (string-append (substring s 0 (- max-len 3)) "...")))

(def (fmt-sexpr expr (max-len 110)) => :string
  (truncate-str (object->string expr) max-len))

(def (replace-char (s : :string) (from : :char) (to : :char)) => :string
  (list->string
    (map (lambda (c) (if (char=? c from) to c)) (string->list s))))

(def (org-cell (s : :string)) => :string
  (string-trim (replace-char (replace-char s #\| #\/) #\newline #\space)))

(def (org-code (s : :string)) => :string
  (let ((cleaned (org-cell s)))
    (cond
      ((string-empty? cleaned) "-")
      ((string-contains cleaned "=") (string-append "~" cleaned "~"))
      (else (string-append "=" cleaned "=")))))

;; ---------------------------------------------------------------------------
;; S-expression extractors: `using`, `def`, `.def`, `Record`, `define-type`, macros
;; ---------------------------------------------------------------------------

(def (extract-using-types (body : :list)) => :list
  (let loop ((rest body) (acc '()))
    (if (null? rest)
      acc
      (let ((form (car rest)))
        (if (and (pair? form) (eq? (car form) 'using) (pair? (cdr form)) (pair? (cadr form)))
          (let* ((spec (cadr form))
                 (entries (if (symbol? (car spec)) (list spec) spec))
                 (found
                  (filter-map
                    (lambda (e)
                      (and (pair? e) (symbol? (car e))
                           (pair? (cdr e)) (memq (cadr e) '(: :- :~))
                           (pair? (cddr e))
                           (cons (car e) (fmt-sexpr (caddr e) 40))))
                    entries)))
            (loop (cdr rest) (append found acc)))
          (loop (cdr rest) acc))))))

(def (fmt-param param using-types) => :string
  (cond
    ((symbol? param)
     (let ((hit (assq param using-types)))
       (if hit
         (string-append "(" (symbol->string param) " : " (cdr hit) ")")
         (symbol->string param))))
    (else (fmt-sexpr param 55))))

(def (fmt-params-list params using-types) => :string
  (let loop ((rest params) (acc '()))
    (cond
      ((null? rest)
       (if (null? acc) "()" (string-append "(" (string-join (reverse acc) " ") ")")))
      ((not (pair? rest))
       (string-append "(" (string-join (reverse (cons (string-append ". " (fmt-param rest using-types)) acc)) " ") ")"))
      ((and (keyword? (car rest)) (pair? (cdr rest)))
       (loop (cddr rest)
             (cons (string-append (keyword->string (car rest)) ": "
                                  (fmt-param (cadr rest) using-types))
                   acc)))
      (else
       (loop (cdr rest) (cons (fmt-param (car rest) using-types) acc))))))

(def (fmt-def-signature form) => :string
  (let* ((head (cadr form))
         (params (cdr head))
         (tail (cddr form)))
    (if (and (pair? tail) (eq? (car tail) '=>) (pair? (cdr tail)))
      (let* ((ret (fmt-sexpr (cadr tail) 40))
             (using-types (extract-using-types (cddr tail))))
        (string-append (fmt-params-list params using-types) " => " ret))
      (let ((using-types (extract-using-types tail)))
        (fmt-params-list params using-types)))))

(def (extract-oop-slots expr) => :list
  (cond
    ((and (pair? expr) (eq? (car expr) '.o))
     (let loop ((rest (cdr expr)) (acc '()))
       (cond
         ((null? rest) (reverse acc))
         ((and (pair? (car rest)) (memq (caar rest) '(:: bind-these)))
          (loop (cdr rest) acc))
         ((and (keyword? (car rest)) (pair? (cdr rest)))
          (let ((k (string->symbol (keyword->string (car rest))))
                (v (cadr rest)))
            (if (and (eq? v '=>.+) (pair? (cddr rest)))
              (loop (cdddr rest) (cons (cons k (caddr rest)) acc))
              (loop (cddr rest) (cons (cons k v) acc)))))
         ((pair? (car rest))
          (let ((item (car rest)))
            (cond
              ((and (symbol? (car item)) (pair? (cdr item)) (eq? (cadr item) ':=) (pair? (cddr item)))
               (loop (cdr rest) (cons (cons (car item) (caddr item)) acc)))
              ((and (symbol? (car item)) (pair? (cdr item)) (null? (cddr item)))
               (loop (cdr rest) (cons (cons (car item) (cadr item)) acc)))
              ((and (symbol? (car item)) (null? (cdr item)))
               (loop (cdr rest) (cons (cons (car item) (car item)) acc)))
              (else (loop (cdr rest) acc)))))
         (else (loop (cdr rest) acc)))))
    ((and (pair? expr) (eq? (car expr) 'object<-alist) (pair? (cdr expr))
          (pair? (cadr expr)) (eq? (caadr expr) 'list))
     (filter-map
       (lambda (entry)
         (and (pair? entry) (eq? (car entry) 'cons)
              (pair? (cdr entry)) (pair? (cddr entry))
              (pair? (cadr entry)) (eq? (caadr entry) 'quote)
              (symbol? (cadadr entry))
              (cons (cadadr entry) (caddr entry))))
       (cdadr expr)))
    (else '())))

(def (extract-oop-inherit expr)
  (and (pair? expr) (eq? (car expr) '.o)
       (let loop ((rest (cdr expr)))
         (cond
           ((null? rest) #f)
           ((and (pair? (car rest)) (eq? (caar rest) '::)
                 (pair? (cdar rest)) (pair? (cddar rest))
                 (symbol? (caddar rest)))
            (caddar rest))
           (else (loop (cdr rest)))))))

(def (parse-record-fields record-expr) => :list
  (let loop ((rest (cdr record-expr)) (acc '()))
    (if (and (pair? rest) (keyword? (car rest)) (pair? (cdr rest)))
      (let* ((fname (keyword->string (car rest)))
             (spec (cadr rest)))
        (if (and (pair? spec) (eq? (car spec) 'list) (pair? (cdr spec)))
          (let* ((ftype (fmt-sexpr (cadr spec) 60))
                 (kv (cddr spec))
                 (opt? (let check ((r kv))
                         (cond ((not (and (pair? r) (pair? (cdr r)))) #f)
                               ((eq? (car r) optional:) (eq? (cadr r) #t))
                               (else (check (cdr r))))))
                 (defv (let check ((r kv))
                         (cond ((not (and (pair? r) (pair? (cdr r)))) #f)
                               ((eq? (car r) default:) (fmt-sexpr (cadr r) 40))
                               (else (check (cdr r))))))
                 (constraint
                  (cond
                    ((and opt? defv) (string-append "optional (default: " defv ")"))
                    (opt? "optional")
                    (defv (string-append "default: " defv))
                    (else "required"))))
            (loop (cddr rest) (cons (list fname ftype constraint) acc)))
          (loop (cddr rest) (cons (list fname (fmt-sexpr spec 60) "required") acc))))
      (reverse acc))))

(def (make-symbol-info kind sig owner (raw-slots #f))
  (object<-alist
   (list (cons 'kind kind)
         (cons 'signature sig)
         (cons 'owner owner)
         (cons 'raw-slots raw-slots))))

(def (make-option-row opt type-str constraint owner)
  (object<-alist
   (list (cons 'option opt)
         (cons 'type type-str)
         (cons 'constraint constraint)
         (cons 'owner owner))))

(def (make-macro-row name syntax-form expands-to owner)
  (object<-alist
   (list (cons 'name name)
         (cons 'syntax-form syntax-form)
         (cons 'expands-to expands-to)
         (cons 'owner owner))))

(def (fmt-slot-summary (pslots : :list)) => :string
  (if (null? pslots)
    "POO object"
    (let* ((names (map (lambda (p) (symbol->string (car p)))
                       (if (> (length pslots) 6) (take pslots 6) pslots)))
           (suffix (if (> (length pslots) 6) ", ..." "")))
      (string-append "POO (" (string-join names ", ") suffix ")"))))

(def (scheme-forms-extract-surface (forms : :list) (rel-owner : :string))
  (let ((symbols (make-hash-table-eq))
        (options '())
        (macros '())
        (exports '()))
    (for-each
     (lambda (form)
       (when (and (pair? form) (symbol? (car form)))
         (let ((head (car form)))
           (cond
             ((eq? head 'export)
              (for-each (lambda (x) (when (symbol? x) (set! exports (cons x exports))))
                        (cdr form)))
             ((and (eq? head 'define-type) (pair? (cdr form)))
              (let ((tname (cond ((symbol? (cadr form)) (cadr form))
                                 ((and (pair? (cadr form)) (symbol? (caadr form))) (caadr form))
                                 (else #f))))
                (when tname
                  (let ((ident (let loop ((r (cddr form)))
                                 (cond ((not (and (pair? r) (pair? (cdr r)))) #f)
                                       ((eq? (car r) identity:) (fmt-sexpr (cadr r) 50))
                                       (else (loop (cdr r)))))))
                    (hash-put! symbols tname
                               (make-symbol-info "contract"
                                                 (if ident (string-append "Type (" ident ")") "Type")
                                                 rel-owner))
                    (set! options (cons (make-option-row (symbol->string tname) "Type"
                                                         (or ident "contract") rel-owner)
                                        options))))))
             ((and (eq? head '.def) (pair? (cdr form)))
              (let ((pname (cond ((symbol? (cadr form)) (cadr form))
                                 ((and (pair? (cadr form)) (symbol? (caadr form))) (caadr form))
                                 (else #f))))
                (when pname
                  (let ((pslots (extract-oop-slots (cons '.o (cddr form)))))
                    (hash-put! symbols pname
                               (make-symbol-info "prototype" (fmt-slot-summary pslots)
                                                 rel-owner pslots))))))
             ((and (eq? head 'def) (pair? (cdr form)) (pair? (cddr form)))
              (cond
                ((and (pair? (cadr form)) (symbol? (caadr form)))
                 (let* ((fname (caadr form))
                        (sig (fmt-def-signature form))
                        (kind (if (string-suffix? "?" (symbol->string fname)) "predicate" "function")))
                   (hash-put! symbols fname (make-symbol-info kind sig rel-owner))))
                ((symbol? (cadr form))
                 (let ((vname (cadr form))
                       (val (caddr form)))
                   (cond
                     ((and (pair? val) (eq? (car val) 'Record))
                      (let ((rfields (parse-record-fields val)))
                        (hash-put! symbols vname
                                   (make-symbol-info "contract"
                                                     (string-append "Record (" (number->string (length rfields)) " fields)")
                                                     rel-owner))
                        (for-each
                         (lambda (rf)
                           (set! options
                                 (cons (make-option-row
                                         (string-append (symbol->string vname) "." (car rf))
                                         (cadr rf) (caddr rf) rel-owner)
                                       options)))
                         rfields)))
                     ((and (pair? val) (eq? (car val) 'lambda) (pair? (cdr val)))
                      (let ((kind (if (string-suffix? "?" (symbol->string vname)) "predicate" "function")))
                        (hash-put! symbols vname
                                   (make-symbol-info kind (fmt-sexpr (cadr val) 70) rel-owner))))
                     ((and (pair? val) (eq? (car val) 'cut))
                      (hash-put! symbols vname (make-symbol-info "function" (fmt-sexpr val 70) rel-owner)))
                     ((and (pair? val) (memq (car val) '(.o object<-alist)))
                      (let ((pslots (extract-oop-slots val)))
                        (hash-put! symbols vname
                                   (make-symbol-info "prototype" (fmt-slot-summary pslots)
                                                     rel-owner pslots))))
                     ((and (pair? val) (eq? (car val) 'validate) (pair? (cdr val)) (pair? (cddr val)))
                      (hash-put! symbols vname
                                 (make-symbol-info "function"
                                                   (string-append (fmt-sexpr (caddr val) 45)
                                                                  " : " (fmt-sexpr (cadr val) 45))
                                                   rel-owner)))
                     ((and (pair? val) (eq? (car val) 'Fun))
                      (hash-put! symbols vname (make-symbol-info "contract" (fmt-sexpr val 70) rel-owner)))
                     ((and (pair? val) (eq? (car val) '.cc))
                      (hash-put! symbols vname
                                 (make-symbol-info
                                   (if (string-contains (symbol->string vname) "Contract") "contract" "value")
                                   (fmt-sexpr val 70) rel-owner)))
                     ((and (pair? val) (symbol? (car val)))
                      (hash-put! symbols vname
                                 (make-symbol-info "value"
                                                   (string-append "(" (symbol->string (car val)) " ...)")
                                                   rel-owner)))
                     (else
                      (hash-put! symbols vname (make-symbol-info "value" (fmt-sexpr val 60) rel-owner))))))))
             ((and (eq? head 'defrules) (pair? (cdr form)) (symbol? (cadr form))
                   (pair? (cddr form)) (pair? (cdddr form)))
              (let* ((mname (cadr form))
                     (clause (cadddr form)))
                (when (and (pair? clause) (pair? (car clause)) (pair? (cdr clause)))
                  (let ((pat (fmt-sexpr (cons mname (cdar clause)) 75))
                        (tmpl (fmt-sexpr (cadr clause) 75)))
                    (set! macros (cons (make-macro-row (symbol->string mname) pat tmpl rel-owner) macros))
                    (hash-put! symbols mname (make-symbol-info "macro" pat rel-owner))))))
             ((and (eq? head 'defrule) (pair? (cdr form)) (pair? (cadr form))
                   (symbol? (caadr form)) (pair? (cddr form)))
              (let ((mname (caadr form))
                    (pat (fmt-sexpr (cadr form) 75))
                    (tmpl (fmt-sexpr (caddr form) 75)))
                (set! macros (cons (make-macro-row (symbol->string mname) pat tmpl rel-owner) macros))
                (hash-put! symbols mname (make-symbol-info "macro" pat rel-owner))))
             ((and (eq? head 'defsyntax) (pair? (cdr form)))
              (let ((mname (cond ((symbol? (cadr form)) (cadr form))
                                 ((and (pair? (cadr form)) (symbol? (caadr form))) (caadr form))
                                 (else #f))))
                (when mname
                  (let ((pat (let loop ((r (cddr form)))
                               (cond
                                 ((null? r) (string-append "(" (symbol->string mname) " ...)"))
                                 ((and (pair? (car r)) (eq? (caar r) 'syntax-case)
                                       (pair? (cdar r)) (pair? (cddar r)) (pair? (cdddar r))
                                       (pair? (car (cdddar r))) (pair? (caar (cdddar r))))
                                  (fmt-sexpr (cons mname (cdaar (cdddar r))) 75))
                                 (else (loop (cdr r)))))))
                    (set! macros (cons (make-macro-row (symbol->string mname) pat
                                                       "POO / functional expansion" rel-owner)
                                       macros))
                    (hash-put! symbols mname (make-symbol-info "macro" pat rel-owner))))))
             ((and (eq? head 'defpoo-module-config-prototype) (pair? (cdr form)) (symbol? (cadr form)))
              (hash-put! symbols (cadr form) (make-symbol-info "prototype" "POO config prototype" rel-owner)))
             ((and (eq? head 'defpoo-module-config-kind-predicate) (pair? (cdr form)) (symbol? (cadr form)))
              (hash-put! symbols (cadr form) (make-symbol-info "predicate" "(value) => :boolean" rel-owner)))))))
     forms)
    (object<-alist
     (list (cons 'symbols symbols)
           (cons 'options (reverse options))
           (cons 'macros (reverse macros))
           (cons 'exports (reverse exports))))))

;; ---------------------------------------------------------------------------
;; Interface descriptor & slot flattening
;; ---------------------------------------------------------------------------

(def (unquote-datum expr)
  (if (and (pair? expr) (eq? (car expr) 'quote) (pair? (cdr expr)))
    (cadr expr)
    expr))

(def (parse-slot-spec-form sp)
  (and (pair? sp) (eq? (car sp) 'make-slot-spec) (pair? (cdr sp))
       (let* ((sname (fmt-sexpr (unquote-datum (cadr sp)) 40))
              (kv (cddr sp))
              (get-kv (lambda (k default)
                        (let loop ((r kv))
                          (cond ((not (and (pair? r) (pair? (cdr r)))) default)
                                ((eq? (car r) k) (fmt-sexpr (cadr r) 50))
                                (else (loop (cdr r)))))))
              (allowed (get-kv allowed: "Symbol"))
              (defv (get-kv default: "-"))
              (stage (get-kv stage: #f))
              (comb (get-kv combiner: #f))
              (meta (if (or stage comb)
                      (string-append "default: " defv " (" (or stage "") ", " (or comb "") ")")
                      (string-append "default: " defv))))
         (make-option-row sname allowed meta "interface.ss"))))

(def (scheme-interface-descriptor (forms : :list)
                                  package-prefix: (package-prefix : :string := ":tao3k/agentic-ai-lab/modules/"))
  (let ((extra-imports '())
        (result #f))
    (for-each
     (lambda (form)
       (when (pair? form)
         (cond
           ((eq? (car form) 'import)
            (for-each
             (lambda (imp)
               (when (and (pair? imp) (eq? (car imp) 'only-in) (pair? (cdr imp))
                          (symbol? (cadr imp))
                          (string-prefix? package-prefix (symbol->string (cadr imp))))
                 (set! extra-imports (cons (symbol->string (cadr imp)) extra-imports))))
             (cdr form)))
           ((and (not result) (eq? (car form) '.def) (pair? (cdr form)))
            (let* ((top-slots (extract-oop-slots (cons '.o (cddr form))))
                   (has-id? (assq 'identity top-slots))
                   (has-core? (assq 'core top-slots)))
              (when (or has-id? has-core?)
                (let* ((id-val (and has-id? (unquote-datum (cdr has-id?))))
                       (tags-entry (assq 'tags top-slots))
                       (tags-val (if tags-entry
                                   (let ((u (unquote-datum (cdr tags-entry))))
                                     (if (list? u) (map (lambda (t) (fmt-sexpr t 30)) u) '()))
                                   '()))
                       (feats-entry (assq 'features top-slots))
                       (feats-val (if (and feats-entry (pair? (cdr feats-entry))
                                           (eq? (cadr feats-entry) 'quote)
                                           (pair? (cddr feats-entry))
                                           (list? (caddr feats-entry)))
                                    (map (lambda (f) (fmt-sexpr f 30)) (caddr feats-entry))
                                    '()))
                       (sp-entry (assq 'slot-specs top-slots))
                       (slot-specs (if (and sp-entry (pair? (cdr sp-entry)) (eq? (cadr sp-entry) 'list))
                                     (filter-map parse-slot-spec-form (cddr sp-entry))
                                     '()))
                       (core-slots (if has-core? (extract-oop-slots (cdr has-core?)) '()))
                       (sc-entry (assq 'scope-contract core-slots))
                       (adm-entry (assq 'admissions core-slots))
                       (exp-entry (assq 'exports core-slots))
                       (exp-expr (and exp-entry (cdr exp-entry)))
                       (exp-sym (and (symbol? exp-expr) exp-expr))
                       (exp-inh (and (not exp-sym) (extract-oop-inherit exp-expr)))
                       (exp-slots (if (and exp-expr (not exp-sym)) (extract-oop-slots exp-expr) '())))
                  (set! result
                        (object<-alist
                         (list (cons 'identity (if id-val (fmt-sexpr id-val 40) ""))
                               (cons 'tags tags-val)
                               (cons 'features feats-val)
                               (cons 'slot-specs slot-specs)
                               (cons 'scope-contract (if sc-entry (fmt-sexpr (cdr sc-entry) 50) "-"))
                               (cons 'admissions
                                     (if adm-entry
                                       (map (lambda (p) (symbol->string (car p)))
                                            (extract-oop-slots (cdr adm-entry)))
                                       '()))
                               (cons 'core-exports-sym exp-sym)
                               (cons 'core-inherit exp-inh)
                               (cons 'core-slots exp-slots)
                               (cons 'extra-imports (reverse extra-imports))))))))))))
     forms)
    (or result
        (object<-alist
         (list (cons 'identity "") (cons 'tags '()) (cons 'features '())
               (cons 'slot-specs '()) (cons 'scope-contract "-") (cons 'admissions '())
               (cons 'core-exports-sym #f) (cons 'core-inherit #f)
               (cons 'core-slots '()) (cons 'extra-imports (reverse extra-imports)))))))

(def (flatten-export-slots (slots : :list) sym-table (prefix "")) => :list
  (let loop ((rest slots) (acc '()))
    (if (null? rest)
      (reverse acc)
      (let* ((pair (car rest))
             (name (symbol->string (car pair)))
             (val (cdr pair))
             (full (if (string-empty? prefix) name (string-append prefix "." name))))
        (cond
          ((string=? name "library")
           (loop (cdr rest) acc))
          ((symbol? val)
           (let ((sinfo (hash-get sym-table val)))
             (loop (cdr rest)
                   (cons (list full
                               (if sinfo (.ref sinfo 'signature) (symbol->string val))
                               (if sinfo (.ref sinfo 'kind) "binding"))
                         acc))))
          ((and (pair? val) (memq (car val) '(.o object<-alist)))
           (let* ((nested (extract-oop-slots val))
                  (inh (extract-oop-inherit val))
                  (inh-info (and inh (hash-get sym-table inh)))
                  (inh-rows (if (and inh-info (pair? (.ref inh-info 'raw-slots)))
                              (flatten-export-slots (.ref inh-info 'raw-slots) sym-table full)
                              '()))
                  (nested-rows (flatten-export-slots nested sym-table full))
                  (combined (append inh-rows nested-rows)))
             (if (pair? combined)
               (loop (cdr rest) (append (reverse combined) acc))
               (loop (cdr rest)
                     (cons (list full
                                 (if inh (string-append "POO (@ " (symbol->string inh) ")") "POO object")
                                 "prototype")
                           acc)))))
          ((and (pair? val) (eq? (car val) 'lambda) (pair? (cdr val)))
           (loop (cdr rest) (cons (list full (fmt-sexpr (cadr val) 60) "function") acc)))
          (else
           (loop (cdr rest) (cons (list full (fmt-sexpr val 60) "value") acc))))))))

;; ---------------------------------------------------------------------------
;; Pure Org-Contract NixOS-style README renderer
;; ---------------------------------------------------------------------------

(def (capitalize-token (s : :string)) => :string
  (cond
    ((or (string=? s "d2") (string=? s "c") (string=? s "abi") (string=? s "ai"))
     (string-upcase s))
    ((string-empty? s) s)
    (else (string-append (string (char-upcase (string-ref s 0)))
                         (substring s 1 (string-length s))))))

(def (title-from-rel (rel : :string)) => :string
  (let* ((parts (apply append (map (lambda (p) (string-split p #\-)) (string-split rel #\/)))))
    (string-join (map capitalize-token parts) " ")))

(def (dedup-by-key (items : :list) (key-fn : :procedure)) => :list
  (let ((seen (make-hash-table)))
    (let loop ((rest items) (acc '()))
      (if (null? rest)
        (reverse acc)
        (let ((k (key-fn (car rest))))
          (if (hash-key? seen k)
            (loop (cdr rest) acc)
            (begin
              (hash-put! seen k #t)
              (loop (cdr rest) (cons (car rest) acc)))))))))

(def (extract-feature-descriptor (rel-owner : :string) (forms : :list))
  (let* ((parts (string-split rel-owner #\/))
         (fname (if (and (>= (length parts) 3) (string=? (car parts) "features")
                         (string=? (caddr parts) "interface.ss"))
                  (cadr parts)
                  #f)))
    (and fname
         (let loop ((rest forms))
           (cond
             ((null? rest) #f)
             ((and (pair? (car rest)) (eq? (caar rest) '.def)
                   (pair? (cdar rest)) (eq? (cadar rest) 'Feature))
              (let* ((slots (extract-oop-slots (cons '.o (cddar rest))))
                     (get-list
                      (lambda (k)
                        (let ((e (assq k slots)))
                          (if (and e (pair? (cdr e)) (eq? (cadr e) 'quote)
                                   (pair? (cddr e)) (list? (caddr e)) (pair? (caddr e)))
                            (string-join (map (lambda (x) (fmt-sexpr x 35)) (caddr e)) ", ")
                            "-"))))
                     (get-sym
                      (lambda (k)
                        (let ((e (assq k slots)))
                          (if e (fmt-sexpr (cdr e) 45) "-")))))
                (object<-alist
                 (list (cons 'name (string-append "+" fname))
                       (cons 'requires (get-list 'requires))
                       (cons 'implied-modules (get-list 'implied-modules))
                       (cons 'contract (get-sym 'contract))
                       (cons 'refine (get-sym 'refine))))))
             (else (loop (cdr rest))))))))

(def (org-table (headers : :list) (rows : :list)) => :string
  (let ((sep (string-append "|" (string-join (map (lambda (h) (make-string (+ 2 (string-length h)) #\-)) headers) "+") "|"))
        (hdr (string-append "| " (string-join headers " | ") " |")))
    (string-join (cons hdr (cons sep (map (lambda (r) (string-append "| " (string-join r " | ") " |")) rows))) "\n")))

(def (org-section (title : :string) (body : :string)) => :string
  (format-org-section (make-org-section-spec 1 title body: (string-append "\n" body "\n"))))

(def (project-module-readme-org (module-rel : :string)
                                (file-entries : :list)
                                owner-repo: (owner-repo : :string := "agentic-ai-lab")
                                init-module-path: (init-module-path : :string := ":tao3k/agentic-ai-lab/init")
                                init-exports-symbol: (init-exports-symbol : :string := "tao3k/agentic-ai-lab.init.exports")
                                boundary: (boundary : :string := "Pure POO + functional library module.")
                                owner-tests: (owner-tests : :list := '())
                                preserved-tail: (preserved-tail : :string := "")) => :string
  (let* ((iface-entry (let loop ((r file-entries))
                        (cond ((null? r) #f)
                              ((string=? (caar r) "interface.ss") (cdar r))
                              (else (loop (cdr r))))))
         (iface-forms (if iface-entry iface-entry '()))
         (desc (scheme-interface-descriptor iface-forms))
         (sym-table (make-hash-table-eq))
         (all-options '())
         (exported-macros '())
         (feature-descs '()))
    ;; Merge symbols, top-level/feature options, feature descriptors, and exported public macros
    (for-each
     (lambda (entry)
       (let* ((rel-owner (car entry))
              (forms (cdr entry))
              (fdesc (extract-feature-descriptor rel-owner forms))
              (surf (scheme-forms-extract-surface forms rel-owner))
              (syms (.ref surf 'symbols))
              (exps (.ref surf 'exports))
              (opts (.ref surf 'options))
              (macs (.ref surf 'macros)))
         (when fdesc
           (set! feature-descs (append feature-descs (list fdesc))))
         (hash-for-each
          (lambda (k v)
            (let ((prev (hash-get sym-table k)))
              (when (or (not prev)
                        (and (string=? (.ref prev 'kind) "value")
                             (not (string=? (.ref v 'kind) "value"))))
                (hash-put! sym-table k v))))
          syms)
         ;; Keep top-level types.ss/config.ss and declared features/*/types.ss
         (when (or (string=? rel-owner "types.ss")
                   (string=? rel-owner "config.ss")
                   (and (string-prefix? "features/" rel-owner)
                        (string-suffix? "/types.ss" rel-owner)))
           (set! all-options (append all-options opts)))
         (for-each
          (lambda (m)
            (let ((mname (.ref m 'name)))
              (when (and (memq (string->symbol mname) exps)
                         (not (string-suffix? "-field-rows" mname))
                         (not (string-suffix? "-field-rows/tail" mname))
                         (not (string=? mname "macro-name")))
                (set! exported-macros (append exported-macros (list m))))))
          macs)))
     file-entries)

    (let* ((options (dedup-by-key (append (.ref desc 'slot-specs) all-options)
                                  (lambda (o) (.ref o 'option))))
           (macros (dedup-by-key exported-macros (lambda (m) (.ref m 'name))))
           (raw-exports
            (cond
              ((.ref desc 'core-exports-sym)
               => (lambda (esym)
                    (let ((s (hash-get sym-table esym)))
                      (if (and s (pair? (.ref s 'raw-slots)))
                        (flatten-export-slots (.ref s 'raw-slots) sym-table)
                        (list (list (symbol->string esym)
                                    (if s (.ref s 'signature) "POO scope")
                                    "prototype"))))))
              (else
               (let* ((inh (.ref desc 'core-inherit))
                      (inh-info (and inh (hash-get sym-table inh)))
                      (inh-rows (if (and inh-info (pair? (.ref inh-info 'raw-slots)))
                                  (flatten-export-slots (.ref inh-info 'raw-slots) sym-table)
                                  '())))
                 (append inh-rows (flatten-export-slots (.ref desc 'core-slots) sym-table))))))
           (exports (dedup-by-key raw-exports car))
           (identity (if (string-empty? (.ref desc 'identity)) module-rel (.ref desc 'identity)))
           (tags-str (if (pair? (.ref desc 'tags)) (string-join (.ref desc 'tags) " ") "-"))
           (feats-str (if (pair? (.ref desc 'features))
                        (string-join (map (lambda (f) (string-append "=+" f "=")) (.ref desc 'features)) ", ")
                        "none"))
           (adms (.ref desc 'admissions))
           (adms-str (if (pair? adms) (org-code (string-join adms ", ")) "none"))
           (depth (+ 1 (length (string-split module-rel #\/))))
           (init-rel (string-append (apply string-append (make-list depth "../")) "init.ss"))
           (get-expr
            (cond
              ((string-prefix? "c-abi/" module-rel)
               (string-append "(.get " init-exports-symbol " modules CAbi "
                              (substring module-rel 6 (string-length module-rel)) ")"))
              (else
               (string-append "(.get " init-exports-symbol " modules modules "
                              (string-join (string-split module-rel #\/) " ") ")"))))
           (var-name (car (reverse (string-split module-rel #\/))))
           (shown-opts (if (> (length options) 40) (take options 40) options))
           (shown-exps (if (> (length exports) 45) (take exports 45) exports))
           (shown-macs (if (> (length macros) 25) (take macros 25) macros))
           (shown-tests (if (> (length owner-tests) 8) (take owner-tests 8) owner-tests))
           (sample-exps (if (> (length exports) 2) (take exports 2) exports))
           ;; Canonical Orgize property drawer (zero hand-concatenated drawer syntax)
           (drawer
            (format-org-property-drawer
             (list (cons "OWNER_REPO" owner-repo)
                   (cons "DOC_KIND" "module-readme")
                   (cons "STATUS" "active")
                   (cons "MODULE_IDENTITY" identity))))
           (preamble
            (string-join
             (list "# SPDX-FileCopyrightText: 2026 tao3k team and Contributors"
                   "# SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later"
                   ""
                   (string-append "#+TITLE: " (title-from-rel module-rel) " Module Reference")
                   "#+LANGUAGE: en")
             "\n"))
           (sec-boundary
            (org-section "Module Identity and Boundary"
              (string-join
               (list (string-append "- *Identity*: " (org-code identity)
                                    " | *Tags*: " (org-code tags-str)
                                    " | *Features*: " feats-str)
                     (string-append "- *Mount*: [[file:" init-rel "][init.ss]] -> "
                                    (org-code (string-append "modules/" module-rel)))
                     (string-append "- *Scope Contract*: " (org-code (.ref desc 'scope-contract))
                                    " | *Admissions*: " adms-str)
                     (string-append "- *Boundary*: " boundary))
               "\n")))
           (sec-options
            (org-section "Options and Types"
              (if (pair? shown-opts)
                (org-table
                 '("Option / Contract" "Type" "Default / Constraint" "Source")
                 (append
                  (map (lambda (o)
                         (list (org-code (.ref o 'option))
                               (org-code (.ref o 'type))
                               (org-cell (.ref o 'constraint))
                               (org-code (.ref o 'owner))))
                       shown-opts)
                  (if (> (length options) 40)
                    (list (list (string-append "_(+" (number->string (- (length options) 40)) " more in types.ss)_")
                                "-" "-" "-"))
                    '())))
                "No configurable Record options; scope validated by =interface.ss=.")))
           (sec-exports
            (org-section "Public POO Interface and Functions"
              (string-append
               (if (pair? shown-exps)
                 (org-table
                  '("POO Slot" "Signature (Params -> Return)" "Kind")
                  (append
                   (map (lambda (e) (list (org-code (car e)) (org-code (cadr e)) (caddr e)))
                        shown-exps)
                   (if (> (length exports) 45)
                     (list (list (string-append "_(+" (number->string (- (length exports) 45)) " more in interface.ss)_")
                                 "-" "-"))
                     '())))
                 "See [[file:interface.ss][interface.ss]].")
               (if (pair? feature-descs)
                 (string-append
                  "\n\n"
                  (string-trim
                   (format-org-section
                    (make-org-section-spec
                     2 "Opt-in Features"
                     body:
                     (string-append
                      "\n"
                      (org-table
                       '("Feature" "Requires" "Implied Modules" "Contract" "Refines")
                       (map (lambda (fd)
                              (list (org-code (.ref fd 'name))
                                    (org-code (.ref fd 'requires))
                                    (org-code (.ref fd 'implied-modules))
                                    (org-code (.ref fd 'contract))
                                    (org-code (.ref fd 'refine))))
                            feature-descs))
                      "\n")))))
                 ""))))
           (sec-macros
            (org-section "Hygienic Macros"
              (if (pair? shown-macs)
                (org-table
                 '("Macro" "Syntax Form" "Expands To" "Source")
                 (append
                  (map (lambda (m)
                         (list (org-code (.ref m 'name))
                               (org-code (.ref m 'syntax-form))
                               (org-code (.ref m 'expands-to))
                               (org-code (.ref m 'owner))))
                       shown-macs)
                  (if (> (length macros) 25)
                    (list (list (string-append "_(+" (number->string (- (length macros) 25)) " more in syntax.ss)_")
                                "-" "-" "-"))
                    '())))
                "None (100% POO + functional surface).")))
           (sec-usage
            (org-section "Downstream Usage"
              (string-join
               (append
                (list "#+begin_src scheme"
                      "(import (only-in :clan/poo/object .get)"
                      (string-append "        (only-in " init-module-path " " init-exports-symbol "))")
                      ""
                      (string-append "(def " var-name " " get-expr ")"))
                (map (lambda (e)
                       (string-append "(.get " var-name " "
                                      (string-join (string-split (car e) #\.) " ")
                                      ") ;; " (caddr e) ": " (cadr e)))
                     sample-exps)
                (list "#+end_src"))
               "\n")))
           (sec-verify
            (org-section "Verification"
              (string-join
               (append
                (if (pair? shown-tests)
                  (append
                   (map (lambda (t) (string-append "- =just test-file " t "=")) shown-tests)
                   (if (> (length owner-tests) 8)
                     (list (string-append "- _(+" (number->string (- (length owner-tests) 8))
                                          " additional owner suites under =t/yanxu/modules/" module-rel "/=)_"))
                     '()))
                  (list "- =just test-lab-layout="))
                (list "- =just check-module-architecture="
                      "- =just org-context-audit-docs="))
               "\n")))
           (sections
            (append (list sec-boundary sec-options sec-exports sec-macros sec-usage sec-verify)
                    (if (not (string-empty? (string-trim preserved-tail)))
                      (list (string-append (string-trim preserved-tail) "\n"))
                      '()))))
      (string-append drawer preamble "\n\n" (string-join sections "\n")))))
