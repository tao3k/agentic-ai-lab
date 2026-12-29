;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Native Homoiconic `:gerbil-ascent` Semilattice, Dusa Finite-Choice & Why-Not
;;; Ontology Language (`modules/ai-agentic-context/features/ontology/ascent-ontology-dsl.ss`).
;;;   - ZERO Palantir CRUD `object-type`/`link-type`/`action-type` wrappers!
;;;   - Unifies compile-time `defontology` macros and runtime Org-Babel
;;;     `#+BEGIN_SRC scheme :dialect gerbil :dsl ascent :var ... :results table`
;;;     blocks on native `:gerbil-ascent` + Dusa grammar (`use-law`, `relation`,
;;;     `lattice`, `choice`, `fact`, `rule`).

(import (only-in :clan/poo/object .o .mix .ref .slot? object?)
        (only-in :std/list/list filter delete-duplicates/hash)
        (only-in :std/string/misc string-trim string-join)
        (only-in :tao3k/agentic-ai-lab/modules/query/semantic/org-native-projection-scan
                 org-scan-projection-document)
        (only-in "../../org-table-spec.ss"
                 extract-org-named-tables-map parse-babel-var-table-bindings)
        (only-in "../../org-contract/epistemic-memory-templates.ss"
                 epistemic-memory-ontology-org)
        "types.ss"
        "func.ss"
        "ascent-ontology-laws.ss")

(export
  (import: "ascent-ontology-laws.ss")
  (struct-out dusa-choice-rule-spec)
  (struct-out ascent-ontology-spec)
  make-dusa-choice-rule
  ascent-ontology-valid-cardinality?
  make-base-ascent-ontology-spec
  ascent-ontology-spec-compose
  compile-ontology-sexprs-to-spec
  parse-org-ascent-ontology-spec
  ascent-ontology-spec->sexprs
  render-ascent-ontology-spec-babel-block
  ascent-ontology-resolve-cardinality
  ascent-ontology-resolve-edge-role
  ascent-ontology-spec->poo-prototype
  defontology)

(declare (block) (standard-bindings) (extended-bindings))

(defstruct dusa-choice-rule-spec
  ((kind : :symbol) (choice-attr : :symbol) (key-terms : :list)
   (offer-terms : :list) (body-forms : :list) (clause-idx : :fixnum))
  transparent: #t final: #t)

(defstruct ascent-ontology-spec
  ((identity : :symbol) (law-uses : :list) (relations : :list) (lattices : :list)
   (choices : :list) (facts : :list) (rules : :list) (choice-rules : :list)
   (limits : :list) (parse-errors : :list) (role-contract : context-ontology-contract))
  transparent: #t final: #t)

(def (make-dusa-choice-rule
       (kind : :symbol) (attr : :symbol) (keys : :list)
       (offers : :list) (bodies : :list) clause-idx: (cidx : :fixnum := 0)) => dusa-choice-rule-spec
  (make-dusa-choice-rule-spec kind attr keys offers bodies cidx))

(def (ascent-ontology-valid-cardinality? (c : :t)) => :boolean
  (and (symbol? c) (and (memq c '(functional multiset multi-set verbatim verbatim-quote)) #t)))

(def (%norm-card (x : :t)) => :symbol
  (let ((s (string-downcase (if (symbol? x) (symbol->string x) (if (string? x) (string-trim x) "")))))
    (cond ((or (string=? s "multiset") (string=? s "multi-set")) 'multi-set)
          ((or (string=? s "verbatim") (string=? s "verbatim-quote") (string=? s "quote")) 'verbatim-quote)
          (else 'functional))))

(def (%norm-dir (x : :t) (role : :symbol)) => :symbol
  (let ((s (string-downcase (if (symbol? x) (symbol->string x) (if (string? x) (string-trim x) "")))))
    (cond ((string=? s "reverse") 'reverse)
          ((or (string=? s "forward") (string=? s "bidirectional") (string=? s "symmetric")) 'forward)
          ((eq? role 'invalidate) 'reverse) (else 'forward))))

(def (%derive-role-contract (base-rc : context-ontology-contract) (facts : :list)) => context-ontology-contract
  (let ((nrs '()) (ers '()))
    (for-each
      (lambda (f)
        (when (pair? f)
          (case (car f)
            ((role_binding)
             (when (fx>= (length f) 3)
               (let* ((lbl (let ((x (cadr f))) (if (string? x) x (symbol->string x))))
                      (r0  (caddr f))
                      (rl  (if (symbol? r0) r0 (string->symbol (string-downcase (string-trim r0)))))
                      (dir (%norm-dir (and (fx>= (length f) 4) (cadddr f)) rl)))
                 (when (or (eq? rl 'ignore) (context-ontology-valid-algebraic-role? rl))
                   (set! ers (cons (list (string-upcase (string-trim lbl)) rl dir) ers))))))
            ((cardinality_binding)
             (when (fx>= (length f) 3)
               (let* ((lbl (let ((x (cadr f))) (if (string? x) x (symbol->string x))))
                      (cm  (%norm-card (caddr f))))
                 (set! nrs (cons (cons (string-trim lbl) (if (eq? cm 'verbatim-quote) 'quote 'assert)) nrs))))))))
      facts)
    (if (and (null? nrs) (null? ers)) base-rc
        (context-ontology-contract-extend base-rc node-roles: (reverse nrs) edge-roles: (reverse ers)))))

(def (%empty-seed) => ascent-ontology-spec
  (make-ascent-ontology-spec 'ai-agentic-context/empty-ascent-seed
    '() '() '() '() '() '() '() '(16384 65536 65536) '() (make-default-context-ontology-contract)))

(def (ascent-ontology-spec-compose (base : ascent-ontology-spec) (ext : ascent-ontology-spec)) => ascent-ontology-spec
  (let* ((dedup-car (lambda (xs)
                      (let ((seen (make-hash-table-eq)) (out '()))
                        (for-each (lambda (p) (when (and (pair? p) (not (hash-key? seen (car p))))
                                                (hash-put! seen (car p) #t) (set! out (cons p out))))
                                  (reverse xs)) out)))
         (laws   (delete-duplicates/hash (append (ascent-ontology-spec-law-uses base) (ascent-ontology-spec-law-uses ext))))
         (rels   (dedup-car (append (ascent-ontology-spec-relations base) (ascent-ontology-spec-relations ext))))
         (lats   (dedup-car (append (ascent-ontology-spec-lattices base) (ascent-ontology-spec-lattices ext))))
         (chs    (dedup-car (append (ascent-ontology-spec-choices base) (ascent-ontology-spec-choices ext))))
         (facts  (delete-duplicates/hash (append (ascent-ontology-spec-facts base) (ascent-ontology-spec-facts ext))))
         (rules  (append (ascent-ontology-spec-rules base) (ascent-ontology-spec-rules ext)))
         (crules (append (ascent-ontology-spec-choice-rules base) (ascent-ontology-spec-choice-rules ext)))
         (lims   (if (pair? (ascent-ontology-spec-limits ext)) (ascent-ontology-spec-limits ext) (ascent-ontology-spec-limits base)))
         (errs   (append (ascent-ontology-spec-parse-errors base) (ascent-ontology-spec-parse-errors ext)))
         (rc     (%derive-role-contract (ascent-ontology-spec-role-contract base) facts)))
    (make-ascent-ontology-spec (ascent-ontology-spec-identity ext) laws rels lats chs facts rules crules lims errs rc)))

(def (%parse-use-law (sf : :list))
  (and (pair? sf) (symbol? (car sf))
       (let lp ((xs (cdr sf)) (ins '()))
         (cond ((null? xs) (list (car sf) (reverse ins) '()))
               ((eq? (car xs) '=>) (list (car sf) (reverse ins) (cdr xs)))
               (else (lp (cdr xs) (cons (car xs) ins)))))))

(def (compile-ontology-sexprs-to-spec
       (ident : :symbol) (forms0 : :list)
       base: (base : ascent-ontology-spec := (make-base-ascent-ontology-spec))
       extra-facts: (xfacts : :list := '())) => ascent-ontology-spec
  (let* ((unw (if (and (fx= (length forms0) 1) (pair? (car forms0))
                       (eq? (caar forms0) 'ontology) (fx>= (length (car forms0)) 2) (symbol? (cadar forms0)))
                (cons (cadar forms0) (cddar forms0)) (cons ident forms0)))
         (eff-id (car unw)) (forms (cdr unw))
         (laws '()) (rels '()) (lats '()) (chs '()) (facts (reverse xfacts))
         (rules '()) (crules '()) (lims (ascent-ontology-spec-limits base)) (errs '()) (cidx 0))
    (for-each
      (lambda (form)
        (set! cidx (fx+ cidx 1))
        (if (not (pair? form))
          (set! errs (cons (list 'invalid-clause (list 'clause cidx) form) errs))
          (case (car form)
            ((extends) (void))
            ((use-law)
             (let ((ul (and (fx= (length form) 2) (pair? (cadr form)) (%parse-use-law (cadr form)))))
               (if ul (set! laws (cons ul laws)) (set! errs (cons (list 'invalid-use-law (list 'clause cidx) form) errs)))))
            ((relation)
             (if (and (fx>= (length form) 3) (symbol? (cadr form)) (list? (caddr form)))
               (set! rels (cons (list (cadr form) (caddr form)) rels))
               (set! errs (cons (list 'invalid-relation (list 'clause cidx) form) errs))))
            ((lattice)
             (let ((md (cond ((and (fx= (length form) 4) (symbol? (cadddr form))) (cadddr form))
                             ((and (fx= (length form) 5) (symbol? (car (cddddr form)))) (car (cddddr form))) (else #f))))
               (if (and (fx>= (length form) 4) (symbol? (cadr form)) (list? (caddr form)) (memq md '(min max)))
                 (set! lats (cons (list (cadr form) (caddr form) md) lats))
                 (set! errs (cons (list 'invalid-lattice (list 'clause cidx) form) errs)))))
            ((choice)
             (if (and (fx= (length form) 3) (symbol? (cadr form)) (pair? (caddr form)))
               (set! chs (cons (list (cadr form) (caddr form)) chs))
               (set! errs (cons (list 'invalid-choice (list 'clause cidx) form) errs))))
            ((fact)
             (if (and (fx>= (length form) 3) (symbol? (cadr form)))
               (set! facts (cons (cdr form) facts))
               (set! errs (cons (list 'invalid-fact (list 'clause cidx) form) errs))))
            ((rule)
             (if (and (fx>= (length form) 2) (pair? (cadr form)))
               (let ((hd (cadr form)) (bds (cddr form)))
                 (cond
                   ((and (eq? (car hd) 'closed) (fx= (length hd) 3) (pair? (cadr hd)) (symbol? (caadr hd)) (list? (caddr hd)))
                    (set! crules (cons (make-dusa-choice-rule-spec 'closed (caadr hd) (cdadr hd) (caddr hd) bds cidx) crules)))
                   ((and (eq? (car hd) 'open) (fx= (length hd) 3) (pair? (cadr hd)) (symbol? (caadr hd)))
                    (set! crules (cons (make-dusa-choice-rule-spec 'open (caadr hd) (cdadr hd) (list (caddr hd)) bds cidx) crules)))
                   ((symbol? (car hd)) (set! rules (cons (cons cidx (cons hd bds)) rules)))
                   (else (set! errs (cons (list 'invalid-rule-head (list 'clause cidx) form) errs)))))
               (set! errs (cons (list 'invalid-rule (list 'clause cidx) form) errs))))
            ((limits)
             (if (and (fx= (length form) 4) (exact-integer? (cadr form)) (exact-integer? (caddr form)) (exact-integer? (cadddr form)))
               (set! lims (cdr form)) (set! errs (cons (list 'invalid-limits (list 'clause cidx) form) errs))))
            (else (set! errs (cons (list 'unknown-ontology-clause (list 'clause cidx) form) errs))))))
      forms)
    (let* ((af (reverse facts)) (rc (%derive-role-contract (ascent-ontology-spec-role-contract base) af))
           (ext (make-ascent-ontology-spec eff-id (reverse laws) (reverse rels) (reverse lats) (reverse chs)
                  af (reverse rules) (reverse crules) lims (reverse errs) rc)))
      (ascent-ontology-spec-compose base ext))))

(def (%coerce-cell (rsym : :symbol) (ci : :fixnum) (cell : :string))
  (let ((t (string-trim cell)))
    (cond ((and (eq? rsym 'role_binding) (fx>= ci 1)) (string->symbol (string-downcase t)))
          ((and (eq? rsym 'cardinality_binding) (fx= ci 1)) (string->symbol (string-downcase t)))
          ((string->number t) => (lambda (n) (if (exact-integer? n) n t)))
          (else t))))

(def *cached-ssot-base-ontology* #f)

(def (make-base-ascent-ontology-spec) => ascent-ontology-spec
  (let ((org-txt (epistemic-memory-ontology-org)))
    (if (and (pair? *cached-ssot-base-ontology*) (string=? (car *cached-ssot-base-ontology*) org-txt))
      (cdr *cached-ssot-base-ontology*)
      (let ((spec (parse-org-ascent-ontology-spec org-txt identity: 'BaseEpistemicAscentDusaOntology base: (%empty-seed))))
        (set! *cached-ssot-base-ontology* (cons org-txt spec)) spec))))

(def (%scheme-ascent-dsl-block? (lang : :string) (akeys : :list) (araws : :list)) => :boolean
  (and (string-ci=? lang "scheme")
       (let lp ((ks akeys) (rs araws))
         (and (pair? ks) (pair? rs)
              (let ((k (string-downcase (string-trim (car ks))))
                    (r (string-downcase (string-trim (car rs)))))
                (or (string=? k "ascent")
                    (string=? k "ascent-ontology")
                    (and (string=? k "dsl")
                         (let ((v (string-trim (if (fx>= (string-length r) 4)
                                                 (substring r 4 (string-length r)) r))))
                           (or (string=? v "ascent") (string=? v "ascent-ontology"))))
                    (lp (cdr ks) (cdr rs))))))))

(def (parse-org-ascent-ontology-spec
       (org-text : :string)
       identity: (ident : :symbol := 'DynamicAscentOntology)
       base: (base : ascent-ontology-spec := (make-base-ascent-ontology-spec))) => ascent-ontology-spec
  (let ((doc (with-catch (lambda (_e) #f)
               (lambda () (org-scan-projection-document org-text '("TODO" "ACTIVE" "HYPOTHESIS")
                                                                 '("DONE" "SUPERSEDED" "RETRACTED" "UNCERTAIN"))))))
    (if (not doc) base
      (let ((tbl-map (extract-org-named-tables-map doc)) (cur base))
        (for-each
          (lambda (sb)
            (let* ((lang (string-trim (or (.ref sb 'language) "")))
                   (akeys (or (.ref sb 'argument-keys) '())) (araws (or (.ref sb 'argument-raws) '()))
                   (body (or (.ref sb 'raw-body) ""))
                   (hit? (%scheme-ascent-dsl-block? lang akeys araws)))
              (when hit?
                (let ((vfacts '()) (forms '()) (rerr #f))
                  (for-each
                    (lambda (vb)
                      (let ((hit (hash-ref tbl-map (cdr vb) #f)))
                        (when (pair? hit)
                          (for-each (lambda (row)
                                      (when (pair? row)
                                        (set! vfacts
                                          (cons (cons (car vb)
                                                      (let lp ((cs row) (ci 0) (a '()))
                                                        (if (null? cs) (reverse a)
                                                            (lp (cdr cs) (fx+ ci 1) (cons (%coerce-cell (car vb) ci (car cs)) a)))))
                                                vfacts))))
                                    (cdr hit)))))
                    (parse-babel-var-table-bindings akeys araws))
                  (with-catch (lambda (e) (set! rerr (call-with-output-string "" (lambda (p) (display e p)))))
                    (lambda ()
                      (let ((p (open-input-string body)))
                        (let lp () (let ((f (read p))) (unless (eof-object? f) (set! forms (cons f forms)) (lp)))))))
                  (if rerr
                    (set! cur (make-ascent-ontology-spec (ascent-ontology-spec-identity cur)
                                (ascent-ontology-spec-law-uses cur) (ascent-ontology-spec-relations cur)
                                (ascent-ontology-spec-lattices cur) (ascent-ontology-spec-choices cur)
                                (ascent-ontology-spec-facts cur) (ascent-ontology-spec-rules cur)
                                (ascent-ontology-spec-choice-rules cur) (ascent-ontology-spec-limits cur)
                                (append (ascent-ontology-spec-parse-errors cur) (list (list 'sexpr-read-error '(src-block) rerr)))
                                (ascent-ontology-spec-role-contract cur)))
                    (when (or (pair? forms) (pair? vfacts))
                      (set! cur (compile-ontology-sexprs-to-spec ident (reverse forms) base: cur extra-facts: (reverse vfacts)))))))))
          (or (.ref doc 'src-blocks) '()))
        cur))))

(def (ascent-ontology-spec->sexprs (spec : ascent-ontology-spec) compact?: (compact? : :boolean := #f)) => :list
  (let* ((laws (map (lambda (ul) (list 'use-law (append (cons (car ul) (cadr ul)) (if (pair? (caddr ul)) (cons '=> (caddr ul)) '()))))
                    (ascent-ontology-spec-law-uses spec)))
         (lats (map (lambda (lt) (list 'lattice (car lt) (cadr lt) (caddr lt))) (ascent-ontology-spec-lattices spec)))
         (rels (if compact? '() (map (lambda (r) (list 'relation (car r) (cadr r))) (ascent-ontology-spec-relations spec))))
         (chs  (map (lambda (c) (list 'choice (car c) (cadr c))) (ascent-ontology-spec-choices spec)))
         (fcts (map (lambda (f) (cons 'fact f))
                    (if compact?
                      (filter (lambda (f) (or (not (memq (car f) '(role_binding cardinality_binding)))
                                              (member (cadr f) '("Entity" "MultiFact" "Quote" "DEPENDS_ON" "CASCADES_TO" "ALIASES"))))
                              (ascent-ontology-spec-facts spec))
                      (ascent-ontology-spec-facts spec))))
         (rls  (let ((all (ascent-ontology-spec-rules spec)))
                 (map (lambda (r) (cons 'rule (cdr r))) (if (and compact? (fx> (length all) 2)) (list (car all) (car (reverse all))) all))))
         (crls (map (lambda (cr)
                      (let ((knd (dusa-choice-rule-spec-kind cr))
                            (hd  (cons (dusa-choice-rule-spec-choice-attr cr) (dusa-choice-rule-spec-key-terms cr)))
                            (ofs (dusa-choice-rule-spec-offer-terms cr)))
                        (cons 'rule (cons (if (eq? knd 'closed) (list 'closed hd ofs) (list 'open hd (if (pair? ofs) (car ofs) '?_)))
                                          (dusa-choice-rule-spec-body-forms cr)))))
                    (ascent-ontology-spec-choice-rules spec)))
         (lims (list (cons 'limits (ascent-ontology-spec-limits spec)))))
    (list (cons 'ontology (cons (ascent-ontology-spec-identity spec) (append laws lats rels chs fcts rls crls lims))))))

(def (render-ascent-ontology-spec-babel-block
       (spec : ascent-ontology-spec) block-name: (bname : :string := "active_ascent_dusa_ontology")
       compact?: (compact? : :boolean := #f)) => :string
  (let* ((top (car (ascent-ontology-spec->sexprs spec compact?: compact?)))
         (cls (map (lambda (c) (string-append "  " (call-with-output-string "" (lambda (p) (write c p))))) (cddr top))))
    (string-join
      (append (if (fx> (string-length (string-trim bname)) 0) (list (string-append "#+NAME: " (string-trim bname))) '())
              (list "#+BEGIN_SRC scheme :dialect gerbil :dsl ascent :eval yes :results table"
                    (string-append "(ontology " (symbol->string (cadr top))))
              cls (list ")" "#+END_SRC")) "\n")))

(def (ascent-ontology-resolve-cardinality (spec : ascent-ontology-spec) (label : :string)) => :symbol
  (let ((target (string-trim label)))
    (let lp ((fs (reverse (ascent-ontology-spec-facts spec))))
      (cond
        ((null? fs)
         (case (context-ontology-resolve-node-role (ascent-ontology-spec-role-contract spec) target)
           ((quote) 'verbatim-quote) ((subsumes) 'multi-set) (else 'functional)))
        ((and (pair? (car fs)) (eq? (caar fs) 'cardinality_binding) (fx>= (length (car fs)) 3)
              (string-ci=? (let ((x (cadar fs))) (if (string? x) x (symbol->string x))) target))
         (%norm-card (caddar fs)))
        (else (lp (cdr fs)))))))

(def (ascent-ontology-resolve-edge-role (spec : ascent-ontology-spec) (edge-label : :string))
  (context-ontology-resolve-edge-role (ascent-ontology-spec-role-contract spec) edge-label))

(def (ascent-ontology-spec->poo-prototype (spec : ascent-ontology-spec))
  (.o kind: 'ai-agentic-context.ascent-ontology-prototype.v2
      identity: (ascent-ontology-spec-identity spec) ontology-spec: spec
      law-uses: (ascent-ontology-spec-law-uses spec) relations: (ascent-ontology-spec-relations spec)
      lattices: (ascent-ontology-spec-lattices spec) choices: (ascent-ontology-spec-choices spec)
      facts: (ascent-ontology-spec-facts spec) rules: (ascent-ontology-spec-rules spec)
      choice-rules: (ascent-ontology-spec-choice-rules spec)
      role-contract: (ascent-ontology-spec-role-contract spec)))

(defsyntax (defontology stx)
  (syntax-case stx (extends)
    ((_ name (extends parent ...) clause ...)
     (identifier? (syntax name))
     (with-syntax ((quoted-clauses (datum->syntax (syntax name) (map syntax->datum (syntax->list (syntax (clause ...)))))))
       (syntax
         (def name
           (let* ((parents (list parent ...))
                  (merged-base
                   (let lp ((ps parents) (acc (make-base-ascent-ontology-spec)))
                     (if (null? ps) acc
                       (let ((p (car ps)))
                         (lp (cdr ps)
                             (cond ((ascent-ontology-spec? p) (ascent-ontology-spec-compose acc p))
                                   ((and (object? p) (.slot? p 'ontology-spec) (ascent-ontology-spec? (.ref p 'ontology-spec)))
                                    (ascent-ontology-spec-compose acc (.ref p 'ontology-spec)))
                                   (else acc)))))))
                  (spec (compile-ontology-sexprs-to-spec 'name 'quoted-clauses base: merged-base))
                  (proto (ascent-ontology-spec->poo-prototype spec)))
             (if (null? parents) proto (apply .mix proto (filter object? parents))))))))
    ((_ name clause ...) (identifier? (syntax name)) (syntax (defontology name (extends) clause ...)))))
