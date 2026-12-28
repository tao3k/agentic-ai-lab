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
        "types.ss")

(export
  make-default-context-ontology-contract
  context-ontology-contract-extend
  parse-org-context-ontology-contract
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

;;; Default open-world base contract seeding the standard ISO GQL algebraic
;;; roles while remaining 100% open to arbitrary custom node/edge labels and
;;; monotonic runtime contract extension (`Theorem 136a`).
(def (make-default-context-ontology-contract) => context-ontology-contract
  (let ((nht (make-hash-table))
        (eht (make-hash-table)))
    (hash-put! nht "quote" 'quote)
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

;;; Monotonically extends a base `context-ontology-contract` (`Theorem 136a`)
;;; with arbitrary model- or user-declared node labels, edge labels, and
;;; property-role slots WITHOUT mutating the base contract.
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
        (when (and (pair? nr) (string? (car nr)) (memq (cdr nr) '(assert quote)))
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
            (when (memq role '(propagate invalidate ignore))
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
               (lambda () (org-scan-projection-document org-text '("ACTIVE" "HYPOTHESIS") '("RETRACTED"))))))
    (if (not doc)
      base
      (let ((nrs '()) (ers '()) (ids '()) (vals '()) (qks '()) (cks '()))
        (for-each
          (lambda (sb)
            (let* ((lang (or (.ref sb 'language) ""))
                   (args (or (.ref sb 'argument-raws) '()))
                   (body (or (.ref sb 'raw-body) ""))
                   (is-ont?
                    (and (string-ci=? lang "scheme")
                         (let lp ((xs args))
                           (and (pair? xs)
                                (or (string-ci=? (string-trim (car xs)) ":org-ontology")
                                    (string-ci=? (string-trim (car xs)) ":org-contract")
                                    (lp (cdr xs))))))))
              (when is-ont?
                (with-catch
                  (lambda (_e) (void))
                  (lambda ()
                    (let ((p (open-input-string body)))
                      (let lp ()
                        (let ((form (read p)))
                          (unless (eof-object? form)
                            (when (pair? form)
                              (case (car form)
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

;;; Yuanxu POO refinement attaching `.ontology` onto an `ai-agentic-context` scope.
(def (make-context-ontology-refinement exports-obj)
  (lambda (_scope)
    (.o ontology: exports-obj)))
