;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Boundary: minimal zero-Orgize homoiconic Scheme S-expression reader and
;;; interface descriptor extractor shared by `readme-projector.ss`,
;;; `arch-audit.ss`, and `repo-contracts.ss`.

(import (only-in :clan/poo/object object<-alist)
        (only-in :std/list/list filter-map)
        (only-in :std/string/misc string-prefix?))

(export scheme-source->forms
        truncate-str
        fmt-sexpr
        extract-oop-slots
        extract-oop-inherit
        make-option-row
        unquote-datum
        parse-slot-spec-form
        scheme-interface-descriptor)

(def (scheme-source->forms (source-text : :string))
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

(def (extract-oop-slots expr)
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

(def (make-option-row opt type-str constraint owner)
  (object<-alist
   (list (cons 'option opt)
         (cons 'type type-str)
         (cons 'constraint constraint)
         (cons 'owner owner))))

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
