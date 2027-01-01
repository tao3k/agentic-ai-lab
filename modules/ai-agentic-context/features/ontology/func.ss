;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Core Open-Ontology Algebraic-Role Engine for `(ai-agentic-context +ontology)`
;;; (`Theorems 135-136`, ZERO hardcoded closed schemas, ZERO `eval`, ZERO regex):
;;;   Shared across ALL `ai-agentic-context` consumers (Memory, Reasoning,
;;;   Durable Workflows, Knowledge Graphs, and Kontinuum Org-Babel GQL EVAL).

(import (only-in :clan/poo/object .o .ref)
        (only-in :std/string/misc string-trim)
        (only-in :tao3k/agentic-ai-lab/modules/query/semantic/org-native-projection-scan
                 org-scan-projection-document)
        (only-in "../../org-table-spec.ss"
                 extract-org-named-tables-map
                 parse-babel-var-table-bindings)
        "types.ss")

(export
  make-default-context-ontology-contract
  context-ontology-contract-extend
  parse-org-context-ontology-contract
  parse-org-ast-ontology-projection-rules
  context-ontology-valid-algebraic-role?
  context-ontology-role-plane
  context-ontology-resolve-node-role
  context-ontology-resolve-edge-role
  context-ontology-resolve-node-props
  context-ontology-resolve-cascade-value
  make-context-ontology-refinement)

(declare (block) (standard-bindings) (extended-bindings))

(def (%copy-ht ht)
  (let ((out (make-hash-table)))
    (when (hash-table? ht)
      (hash-for-each (lambda (k v) (hash-put! out k v)) ht))
    out))

(def (%dedup-append-ci (base : :list) (extra : :list)) => :list
  (let ((seen (make-hash-table)) (out '()))
    (for-each
      (lambda (x)
        (when (string? x)
          (let ((k (string-downcase (string-trim x))))
            (when (and (fx> (string-length k) 0) (not (hash-key? seen k)))
              (hash-put! seen k #t)
              (set! out (cons (string-trim x) out))))))
      (append base extra))
    (reverse out)))

;;; Verifies membership in the 8 universal algebraic roles (`Theorem 164b`).
(def (context-ontology-valid-algebraic-role? (r : :t)) => :boolean
  (and (symbol? r) (and (memq r +context-ontology-eight-roles+) #t)))

;;; Classifies any algebraic role into `'semantic`, `'kinetic`, or `'dynamic`.
(def (context-ontology-role-plane (r : :symbol)) => :symbol
  (case r
    ((assert quote subsumes aliases) 'semantic)
    ((transitions)                   'kinetic)
    ((contrasts propagate invalidate) 'dynamic)
    (else                            'semantic)))

;;; Default open-world base contract seeding the 8-role 3-Plane ISO GQL algebraic
;;; roles while remaining 100% open to arbitrary custom node/edge labels and
;;; monotonic runtime contract extension (`Theorems 136a, 164b`).
(def (make-default-context-ontology-contract) => context-ontology-contract
  (let ((nht (make-hash-table))
        (eht (make-hash-table)))
    (hash-put! nht "quote" 'quote)
    (hash-put! nht "verbatim" 'quote)
    (hash-put! nht "facet" 'subsumes)
    (hash-put! nht "category" 'subsumes)
    (hash-put! nht "alias" 'aliases)
    (for-each (lambda (k) (hash-put! eht k '(subsumes . forward)))
              '("SUBSUMES" "HAS_INSTANCE" "CONTAINS_OPTION" "HAS_CHILD"))
    (for-each (lambda (k) (hash-put! eht k '(subsumes . reverse)))
              '("IN_FACET" "BELONGS_TO_FACET" "IS_A" "INSTANCE_OF"))
    (for-each (lambda (k) (hash-put! eht k '(aliases . forward)))
              '("ALIASES" "CANONICAL_OF" "SAME_ENTITY_AS" "SUPERSEDES_VERSION"))
    (for-each (lambda (k) (hash-put! eht k '(transitions . forward)))
              '("TRANSITIONS_TO" "LEADS_TO" "EMITS_DIFF" "NEXT_SIBLING" "STEP_NEXT"))
    (for-each (lambda (k) (hash-put! eht k '(contrasts . forward)))
              '("CONTRASTS_WITH" "GOTCHA_COUNTERFACTUAL" "RECOVERS_FROM"))
    (for-each (lambda (k) (hash-put! eht k '(invalidate . reverse)))
              '("DEPENDS_ON" "DETERMINED_BY" "DERIVED_FROM"))
    (for-each (lambda (k) (hash-put! eht k '(propagate . forward)))
              '("CASCADES_TO" "CAUSES" "AFFECTS" "DRIVES" "INVALIDATES"))
    (make-context-ontology-contract
      nht eht
      '("id" "entity" "name" "slot" "key")
      '("value" "val" "current" "content" "state")
      '("text" "quote" "verbatim" "sentence")
      '("new_value" "on_change" "on_change_value" "target_value" "then" "value" "replacement")
      0)))

;;; Monotonically extends a base `context-ontology-contract` (`Theorems 136a, 164b`)
;;; across all 8 algebraic roles WITHOUT mutating the base contract.
(def (context-ontology-contract-extend
       (base : context-ontology-contract)
       node-roles:        (nrs : :list := '())
       edge-roles:        (ers : :list := '())
       id-prop-keys:      (ids : :list := '())
       val-prop-keys:     (vals : :list := '())
       quote-prop-keys:   (qks : :list := '())
       cascade-prop-keys: (cks : :list := '())) => context-ontology-contract
  (let ((nht (%copy-ht (context-ontology-contract-node-roles base)))
        (eht (%copy-ht (context-ontology-contract-edge-roles base)))
        (added 0))
    (for-each
      (lambda (nr)
        (when (and (pair? nr) (string? (car nr))
                   (memq (cdr nr) '(assert quote subsumes aliases transitions contrasts)))
          (hash-put! nht (string-downcase (string-trim (car nr))) (cdr nr))
          (set! added (fx+ added 1))))
      nrs)
    (for-each
      (lambda (er)
        (when (and (pair? er) (string? (car er)) (pair? (cdr er)))
          (let* ((lbl  (string-upcase (string-trim (car er))))
                 (role (cadr er))
                 (dir  (if (and (pair? (cddr er)) (memq (caddr er) '(forward reverse)))
                         (caddr er)
                         (if (eq? role 'invalidate) 'reverse 'forward))))
            (when (memq role '(propagate invalidate subsumes aliases transitions contrasts ignore))
              (hash-put! eht lbl (cons role dir))
              (set! added (fx+ added 1))))))
      ers)
    (make-context-ontology-contract
      nht eht
      (%dedup-append-ci (context-ontology-contract-id-prop-keys base) ids)
      (%dedup-append-ci (context-ontology-contract-val-prop-keys base) vals)
      (%dedup-append-ci (context-ontology-contract-quote-prop-keys base) qks)
      (%dedup-append-ci (context-ontology-contract-cascade-prop-keys base) cks)
      (fx+ (context-ontology-contract-custom-label-count base) added))))

;;; Parses declarative `#+BEGIN_SRC scheme :org-ontology` (or `:org-contract`)
;;; blocks from any Org document strictly via `org-scan-projection-document` AST
;;; + native Scheme `(read port)` S-expr reader (ZERO `eval`, ZERO regex!).
;;; Declarative forms admitted:
;;;   `(ontology-node-role "VerbatimLog" quote)`
;;;   `(ontology-edge-role "MIGRATES_TO" propagate forward)`
;;;   `(ontology-edge-role "BLOCKED_BY" invalidate reverse)`
;;;   `(ontology-prop-role id "service")`
(def (parse-org-context-ontology-contract
       (org-text : :string)
       base: (base : context-ontology-contract := (make-default-context-ontology-contract))) => context-ontology-contract
  (let ((doc (with-catch (lambda (_e) #f)
               (lambda () (org-scan-projection-document org-text '("TODO" "ACTIVE" "HYPOTHESIS")
                                                                 '("DONE" "SUPERSEDED" "RETRACTED" "UNCERTAIN"))))))
    (if (not doc)
      base
      (let ((tbl-map (extract-org-named-tables-map doc))
            (nrs '()) (ers '()) (ids '()) (vals '()) (qks '()) (cks '()))
        (def (ingest-fact-clause! cl)
          (when (and (pair? cl) (eq? (car cl) 'fact) (fx>= (length cl) 4))
            (case (cadr cl)
              ((role_binding)
               (let* ((lbl (let ((x (caddr cl))) (if (string? x) x (symbol->string x))))
                      (r0  (cadddr cl))
                      (rl  (if (symbol? r0) r0 (string->symbol (string-downcase (string-trim r0)))))
                      (d0  (if (fx>= (length cl) 5) (car (cddddr cl)) #f))
                      (ds  (if d0 (string-downcase (if (symbol? d0) (symbol->string d0) (string-trim d0))) ""))
                      (dir (if (string=? ds "reverse") 'reverse (if (eq? rl 'invalidate) 'reverse 'forward))))
                 (set! ers (cons (list lbl rl dir) ers))))
              ((cardinality_binding)
               (let* ((lbl (let ((x (caddr cl))) (if (string? x) x (symbol->string x))))
                      (m0  (cadddr cl))
                      (ms  (string-downcase (if (symbol? m0) (symbol->string m0) (string-trim m0))))
                      (rl  (if (or (string=? ms "verbatim") (string=? ms "verbatim-quote") (string=? ms "quote"))
                             'quote 'assert)))
                 (set! nrs (cons (cons lbl rl) nrs)))))))
        (for-each
          (lambda (sb)
            (let* ((lang  (string-trim (or (.ref sb 'language) "")))
                   (akeys (or (.ref sb 'argument-keys) '()))
                   (args  (or (.ref sb 'argument-raws) '()))
                   (body  (or (.ref sb 'raw-body) ""))
                   (asc?  (string-ci=? lang "ascent"))
                   (is-ont?
                    (or asc?
                        (and (string-ci=? lang "scheme")
                             (let lp ((xs args))
                               (and (pair? xs)
                                    (let ((a (string-trim (car xs))))
                                      (or (string-ci=? a ":ascent")
                                          (string-ci=? a ":org-ontology")
                                          (string-ci=? a ":org-contract")
                                          (lp (cdr xs))))))))))
              (when is-ont?
                (for-each
                  (lambda (vb)
                    (let ((hit (hash-ref tbl-map (cdr vb) #f)))
                      (when (pair? hit)
                        (for-each
                          (lambda (row)
                            (when (fx>= (length row) 2)
                              (ingest-fact-clause! (cons 'fact (cons (car vb) row)))))
                          (cdr hit)))))
                  (parse-babel-var-table-bindings akeys args))
                (with-catch
                  (lambda (_e) (void))
                  (lambda ()
                    (let ((p (open-input-string body)))
                      (let lp ()
                        (let ((form (read p)))
                          (unless (eof-object? form)
                            (when (pair? form)
                              (case (car form)
                                ((ontology)
                                 (when (fx>= (length form) 3)
                                   (for-each ingest-fact-clause! (cddr form))))
                                ((fact)
                                 (ingest-fact-clause! form))
                                ((ontology-node-role)
                                 (when (and (fx>= (length form) 3)
                                            (string? (cadr form))
                                            (symbol? (caddr form)))
                                   (set! nrs (cons (cons (cadr form) (caddr form)) nrs))))
                                ((ontology-edge-role)
                                 (when (and (fx>= (length form) 3)
                                            (string? (cadr form))
                                            (symbol? (caddr form)))
                                   (set! ers (cons (cdr form) ers))))
                                ((ontology-prop-role)
                                 (when (and (fx>= (length form) 3)
                                            (symbol? (cadr form))
                                            (string? (caddr form)))
                                   (case (cadr form)
                                     ((id)      (set! ids  (cons (caddr form) ids)))
                                     ((value)   (set! vals (cons (caddr form) vals)))
                                     ((quote)   (set! qks  (cons (caddr form) qks)))
                                     ((cascade) (set! cks  (cons (caddr form) cks))))))))
                            (lp))))))))))
          (or (.ref doc 'src-blocks) '()))
        (if (and (null? nrs) (null? ers) (null? ids) (null? vals) (null? qks) (null? cks))
          base
          (context-ontology-contract-extend
            base
            node-roles: (reverse nrs)
            edge-roles: (reverse ers)
            id-prop-keys: (reverse ids)
            val-prop-keys: (reverse vals)
            quote-prop-keys: (reverse qks)
            cascade-prop-keys: (reverse cks)))))))

;;; Open-world node role resolver: any unregistered node label defaults to `'assert`.
(def (context-ontology-resolve-node-role (c : context-ontology-contract) (lbl : :t)) => :symbol
  (if (and (string? lbl) (fx> (string-length (string-trim lbl)) 0))
    (hash-ref (context-ontology-contract-node-roles c)
              (string-downcase (string-trim lbl))
              'assert)
    'assert))

;;; Contract-bound edge role resolver: returns `(values role dir)`.
(def (context-ontology-resolve-edge-role (c : context-ontology-contract) (lbl : :t))
  (let* ((k (if (and (string? lbl) (fx> (string-length (string-trim lbl)) 0))
              (string-upcase (string-trim lbl))
              ""))
         (p (hash-ref (context-ontology-contract-edge-roles c) k #f)))
    (if (pair? p)
      (values (car p) (cdr p))
      (values 'ignore 'forward))))

(def (%lookup-prop-ci (props : :list) (keys : :list))
  (let lp ((ks keys))
    (if (null? ks)
      #f
      (let ((hit (let scan ((ps props))
                   (cond ((null? ps) #f)
                         ((string-ci=? (car (car ps)) (car ks)) (cdr (car ps)))
                         (else (scan (cdr ps)))))))
        (if (and (string? hit) (fx> (string-length hit) 0)) hit (lp (cdr ks)))))))

;;; Open-world property resolver with positional fallback for arbitrary schemas.
;;; Returns `(values eid val qtxt)`.
(def (context-ontology-resolve-node-props (c : context-ontology-contract) (props : :list))
  (let* ((eid0  (%lookup-prop-ci props (context-ontology-contract-id-prop-keys c)))
         (val0  (%lookup-prop-ci props (context-ontology-contract-val-prop-keys c)))
         (qtxt0 (%lookup-prop-ci props (context-ontology-contract-quote-prop-keys c)))
         (eid   (or eid0 (and (pair? props) (cdr (car props)))))
         (val   (or val0 (and (pair? props) (pair? (cdr props)) (cdr (cadr props))))))
    (values eid val qtxt0)))

;;; Resolves causal replacement value from edge properties via contract slots
;;; or open single-property fallback.
(def (context-ontology-resolve-cascade-value (c : context-ontology-contract) (eprops : :list))
  (or (%lookup-prop-ci eprops (context-ontology-contract-cascade-prop-keys c))
      (and (pair? eprops) (null? (cdr eprops)) (cdr (car eprops)))))

(def (%kw-arg-ref (kvs : :list) (kw-sym : :symbol) (default-val : :t))
  (let lp ((xs kvs))
    (cond
      ((or (null? xs) (null? (cdr xs))) default-val)
      ((let ((k (car xs)))
         (or (eq? k kw-sym)
             (and (keyword? k) (string-ci=? (keyword->string k) (symbol->string kw-sym)))))
       (cadr xs))
      (else (lp (cdr (cdr xs)))))))

;;; Parses declarative `#+BEGIN_SRC scheme :ast-ontology-projection` (or `:org-ontology`)
;;; blocks strictly via `org-scan-projection-document` + `(read port)` (ZERO `eval`, ZERO regex!):
;;;   `(ast-projection-rule "DropdownControl" subsumes parent: "PageState" ordered-children: #t atomic: #f id-slot: "id" value-slot: "label")`
(def (parse-org-ast-ontology-projection-rules (org-text : :string)) => :list
  (let ((doc (with-catch (lambda (_e) #f)
               (lambda () (org-scan-projection-document org-text '("ACTIVE" "HYPOTHESIS") '("RETRACTED"))))))
    (if (not doc)
      '()
      (let ((rules '()))
        (for-each
          (lambda (sb)
            (let* ((lang (or (.ref sb 'language) ""))
                   (args (or (.ref sb 'argument-raws) '()))
                   (body (or (.ref sb 'raw-body) ""))
                   (hit? (and (string-ci=? lang "scheme")
                              (let lp ((xs args))
                                (and (pair? xs)
                                     (let ((a (string-trim (car xs))))
                                       (or (string-ci=? a ":ast-ontology-projection")
                                           (string-ci=? a ":org-ontology")
                                           (string-ci=? a ":org-contract")
                                           (lp (cdr xs)))))))))
              (when hit?
                (with-catch
                  (lambda (_e) (void))
                  (lambda ()
                    (let ((p (open-input-string body)))
                      (let lp ()
                        (let ((form (read p)))
                          (unless (eof-object? form)
                            (when (and (pair? form)
                                       (eq? (car form) 'ast-projection-rule)
                                       (fx>= (length form) 3)
                                       (string? (cadr form))
                                       (context-ontology-valid-algebraic-role? (caddr form)))
                              (let* ((sk   (string-trim (cadr form)))
                                     (role (caddr form))
                                     (rest (cdddr form))
                                     (p-k  (%kw-arg-ref rest 'parent ""))
                                     (ord? (and (%kw-arg-ref rest 'ordered-children #f) #t))
                                     (atm? (or (eq? role 'quote)
                                               (and (%kw-arg-ref rest 'atomic #f) #t)))
                                     (idk  (%kw-arg-ref rest 'id-slot "id"))
                                     (vlk  (%kw-arg-ref rest 'value-slot "value")))
                                (set! rules
                                  (cons (make-ast-ontology-projection-rule
                                          sk role (context-ontology-role-plane role)
                                          (if (string? p-k) p-k "")
                                          ord? atm?
                                          (if (string? idk) idk "id")
                                          (if (string? vlk) vlk "value"))
                                        rules))))
                            (lp))))))))))
          (or (.ref doc 'src-blocks) '()))
        (reverse rules)))))

;;; Yuanxu POO refinement attaching `.ontology` onto an `ai-agentic-context` scope.
(def (make-context-ontology-refinement exports-obj)
  (lambda (_scope)
    (.o ontology: exports-obj)))
