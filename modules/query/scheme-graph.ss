;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Bounded GQL paths over the existing Yuanxu graph and canonical Query.
;;; Features compiled reusable graph index caching (`O(1)` lookup on repeated
;;; queries), early start-node `WHERE` predicate pushdown, and exact pre-bound
;;; conjunctive filtering (`post-filter:`).
;;; This evaluator admits no external source and grants no action authority.
(import (only-in :clan/poo/object .o .ref .slot? object?)
        (only-in :gerbil/core filter-map)
        (only-in :std/list/list append-map)
        (only-in :tao3k/yuanxu/graph/types
                 yuanxu-graph? yuanxu-graph-id yuanxu-graph-nodes yuanxu-graph-edges
                 yuanxu-graph-node-id yuanxu-graph-node-payload
                 yuanxu-graph-edge-from yuanxu-graph-edge-to yuanxu-graph-edge-kind)
        (only-in "types.ss" agentic-ai-lab-query?)
        (only-in "func.ss" agentic-ai-lab-query-admit)
        (only-in "contracts.ss" agentic-ai-lab-query-source-content-identity))
(export agentic-ai-lab-query-select-scheme-graph
        agentic-ai-lab-query-scheme-graph-payload-index
        agentic-ai-lab-query-scheme-graph-compiled-index)

;; Bounded eq?-keyed compiled index cache (immutable YuanxuGraph -> compiled index)
;; Entry: `#(rev index adjacency by-label prop-indexes)`
(def *scheme-graph-index-cache* (make-hash-table-eq))
(def +scheme-graph-cache-max-entries+ 64)

;; Bounded eq?-keyed query admission + source-identity cache
;; Entry: `#(rev admission source-content-identity)`
(def *scheme-graph-admit-cache* (make-hash-table-eq))
(def +scheme-graph-admit-cache-max+ 128)

(def (get-or-admit-query query element-space)
  (let* ((rev (.ref element-space 'semantic-revision))
         (hit (hash-get *scheme-graph-admit-cache* query)))
    (if (and hit (equal? (vector-ref hit 0) rev))
      (values (vector-ref hit 1) (vector-ref hit 2))
      (let ((adm (agentic-ai-lab-query-admit query element-space)))
        (if (.ref adm 'accepted?)
          (let ((src-id (agentic-ai-lab-query-source-content-identity query)))
            (when (>= (hash-length *scheme-graph-admit-cache*) +scheme-graph-admit-cache-max+)
              (hash-clear! *scheme-graph-admit-cache*))
            (hash-put! *scheme-graph-admit-cache* query (vector rev adm src-id))
            (values adm src-id))
          (values adm #f))))))

(def (get-or-compile-graph-index graph element-space)
  (let* ((rev (.ref element-space 'semantic-revision))
         (cached (hash-get *scheme-graph-index-cache* graph)))
    (if (and cached (equal? (vector-ref cached 0) rev))
      cached
      (let* ((nodes (yuanxu-graph-nodes graph))
             (edges (yuanxu-graph-edges graph))
             (index (make-hash-table))
             (adjacency (make-hash-table))
             (by-label (make-hash-table))
             (prop-indexes (make-hash-table))
             (space-index (make-hash-table)))
        (unless (and (<= (length nodes) 4096) (<= (length edges) 8192))
          (error "GQL graph inventory exceeds its finite bound"))
        (for-each (lambda (id) (hash-put! space-index id #t))
                  (.ref element-space 'element-identities))
        (for-each
         (lambda (node)
           (let ((id (yuanxu-graph-node-id node)) (value (yuanxu-graph-node-payload node)))
             (unless (and (not (hash-get index id)) (object? value)
                          (.slot? value 'label) (symbol? (.ref value 'label))
                          (.slot? value 'identity) (equal? id (.ref value 'identity))
                          (hash-get space-index id))
               (error "GQL graph has an invalid or duplicate node" id))
             (hash-put! index id value)
             (let ((lbl (.ref value 'label)))
               (hash-put! by-label lbl (cons id (or (hash-get by-label lbl) '()))))))
         nodes)
        (unless (= (length nodes) (length (.ref element-space 'element-identities)))
          (error "GQL graph inventory differs from its ElementSpace"))
        (hash-for-each (lambda (k v) (hash-put! by-label k (reverse v))) by-label)
        (for-each
         (lambda (edge)
           (let ((from (yuanxu-graph-edge-from edge)) (to (yuanxu-graph-edge-to edge)))
             (unless (and (hash-get index from) (hash-get index to))
               (error "GQL graph has a dangling relation" from to))
             (hash-put! adjacency from (cons edge (or (hash-get adjacency from) '())))))
         (reverse edges))
        (when (>= (hash-length *scheme-graph-index-cache*) +scheme-graph-cache-max-entries+)
          (hash-clear! *scheme-graph-index-cache*))
        (let ((entry (vector rev index adjacency by-label prop-indexes)))
          (hash-put! *scheme-graph-index-cache* graph entry)
          entry)))))

(def (agentic-ai-lab-query-scheme-graph-payload-index element-space graph)
  (vector-ref (get-or-compile-graph-index graph element-space) 1))

(def (agentic-ai-lab-query-scheme-graph-compiled-index element-space graph)
  (let ((compiled (get-or-compile-graph-index graph element-space)))
    (values (vector-ref compiled 1) (vector-ref compiled 2))))

;; Lazy O(|V_label|) once-per-(label, prop) inverted property index -> O(1) bucket lookup.
(def (get-or-build-prop-bucket compiled label prop val)
  (let* ((index (vector-ref compiled 1))
         (by-label (vector-ref compiled 3))
         (prop-indexes (vector-ref compiled 4))
         (key (cons label prop))
         (val-ht (or (hash-get prop-indexes key)
                     (let ((ht (make-hash-table)))
                       (for-each
                        (lambda (id)
                          (let ((node (hash-get index id)))
                            (unless (.slot? node prop)
                              (error "GQL node lacks the projected property" prop))
                            (let ((v (.ref node prop)))
                              (hash-put! ht v (cons id (or (hash-get ht v) '()))))))
                        (or (hash-get by-label label) '()))
                       (hash-for-each (lambda (k v) (hash-put! ht k (reverse v))) ht)
                       (hash-put! prop-indexes key ht)
                       ht))))
    (or (hash-get val-ht val) '())))

;; Cardinality-ordered smallest-first intersection of exact inverted-index buckets (Theorem 29).
(def (select-start-ids-by-exact-clauses compiled start-label exact-pairs)
  (let* ((index (vector-ref compiled 1))
         (buckets (map (lambda (pr)
                         (let ((b (get-or-build-prop-bucket compiled start-label (car pr) (cdr pr))))
                           (vector (length b) b (car pr) (cdr pr))))
                       exact-pairs))
         (best (let lp ((xs (cdr buckets)) (mn (car buckets)))
                 (if (null? xs) mn
                   (lp (cdr xs) (if (< (vector-ref (car xs) 0) (vector-ref mn 0)) (car xs) mn)))))
         (min-ids (vector-ref best 1))
         (rest (filter (lambda (b) (not (eq? b best))) buckets)))
    (if (or (null? min-ids) (null? rest))
      min-ids
      (filter
       (lambda (id)
         (let ((node (hash-get index id)))
           (let lp ((rs rest))
             (or (null? rs)
                 (and (equal? (.ref node (vector-ref (car rs) 2)) (vector-ref (car rs) 3))
                      (lp (cdr rs)))))))
       min-ids))))

(def (agentic-ai-lab-query-select-scheme-graph query element-space graph
                                               post-filter: (post-filter #f)
                                               extra-where-exact: (extra-where-exact '()))
  (let* ((rev (and (object? element-space) (.slot? element-space 'semantic-revision)
                   (.ref element-space 'semantic-revision)))
         (fast-hit (and (object? query) (yuanxu-graph? graph) rev
                        (let ((h (hash-get *scheme-graph-admit-cache* query)))
                          (and h (equal? (vector-ref h 0) rev)
                               (equal? (yuanxu-graph-id graph) (.ref element-space 'identity))
                               h)))))
    (unless fast-hit
      (unless (and (agentic-ai-lab-query? query) (yuanxu-graph? graph)
                   (eq? (.ref (.ref query 'language) 'runtime-owner) 'agentic-ai-lab)
                   (equal? (yuanxu-graph-id graph) (.ref element-space 'identity)))
        (error "GQL graph selection requires its declared Graph and Scheme Query")))
    (let-values (((admission query-src-id)
                  (if fast-hit
                    (values (vector-ref fast-hit 1) (vector-ref fast-hit 2))
                    (get-or-admit-query query element-space))))
      (unless (.ref admission 'accepted?)
        (error "GQL graph admission refused" (.ref admission 'diagnostics)))
      (let* ((compiled (get-or-compile-graph-index graph element-space))
         (index (vector-ref compiled 1))
         (adjacency (vector-ref compiled 2))
         (by-label (vector-ref compiled 3))
         (sel-ids (.ref query 'selected-element-identities))
         (all-selected? (= (length sel-ids) (hash-length index)))
         (allowed (if all-selected?
                    #f
                    (let ((ht (make-hash-table)))
                      (for-each (lambda (id) (hash-put! ht id #t)) sel-ids)
                      ht)))
         (work 0)
         (program (.ref query 'program))
         (path (.ref program 'match))
         (start (.ref path 'start))
         (start-binding (.ref start 'binding))
         (start-label (.ref start 'label))
         (predicate (.ref program 'where))
         ;; Early predicate pushdown when WHERE or extra-where-exact tests start binding directly!
         (pushdown-start? (and predicate
                               (eq? (.ref (.ref predicate 'left) 'binding) start-binding)))
         (start-exact-pairs
          (let ((acc (if pushdown-start?
                       (list (cons (.ref (.ref predicate 'left) 'property)
                                   (.ref (.ref predicate 'right) 'value)))
                       '())))
            (for-each
             (lambda (cl)
               (when (eq? (car cl) start-binding)
                 (set! acc (cons (cons (cadr cl) (caddr cl)) acc))))
             extra-where-exact)
            (reverse acc)))
         (later-exact
          (filter (lambda (cl) (not (eq? (car cl) start-binding))) extra-where-exact)))
    (def (allowed-id? id)
      (or all-selected? (and (hash-get allowed id) #t)))
    (def (bind environment pattern id)
      (using (environment : :list)
        (let* ((value (hash-get index id)) (name (.ref pattern 'binding))
               (prior (assoc name environment)))
          (and (allowed-id? id)
               (eq? (.ref value 'label) (.ref pattern 'label))
               (or (not prior) (equal? (cdr prior) id))
               (if prior environment (cons (cons name id) environment))))))
    (def (property environment expression)
      (using (environment : :list)
        (let (binding (assoc (.ref expression 'binding) environment))
          (unless binding (error "GQL projection references an unbound node"))
          (let* ((node (hash-get index (cdr binding))) (key (.ref expression 'property)))
            (unless (.slot? node key) (error "GQL node lacks the projected property" key))
            (.ref node key)))))
    (def (where? environment)
      (using (environment : :list)
        (and (or (not predicate)
                 pushdown-start?
                 (equal? (property environment (.ref predicate 'left))
                         (.ref (.ref predicate 'right) 'value)))
             (let lp ((xs later-exact))
               (or (null? xs)
                   (let* ((cl (car xs))
                          (b (assoc (car cl) environment)))
                     (and b
                          (let ((nd (hash-get index (cdr b))))
                            (and (.slot? nd (cadr cl))
                                 (equal? (.ref nd (cadr cl)) (caddr cl))
                                 (lp (cdr xs)))))))))))
    (def (project environment projection)
      (using (environment :- :list)
        (if projection
          (cons (property environment (.ref projection 'expression))
                (project environment (.ref projection 'next)))
          '())))
    (def (walk environments previous step)
      (using (environments :- :list)
        (if (not step) environments
          (let (expanded
                (append-map
                 (lambda (environment)
                   (let (id (cdr (assoc previous environment)))
                     (filter-map
                      (lambda (edge)
                        (set! work (+ work 1))
                        (when (> work 16384) (error "GQL path expansion bound exceeded"))
                        (and (eq? (yuanxu-graph-edge-kind edge) (.ref step 'relation))
                             (let (target (yuanxu-graph-edge-to edge))
                               (unless (allowed-id? target)
                                 (error "GQL path crosses the selected Element boundary" target))
                               (bind environment (.ref step 'target) target))))
                      (or (hash-get adjacency id) '()))))
                 environments))
            (walk expanded (.ref (.ref step 'target) 'binding) (.ref step 'next))))))
    (let* ((candidate-ids
            (if (pair? start-exact-pairs)
              (select-start-ids-by-exact-clauses compiled start-label start-exact-pairs)
              (or (hash-get by-label start-label) '())))
           (seeds
            (filter-map
             (lambda (id) (and (allowed-id? id) (list (cons start-binding id))))
             candidate-ids))
           (environments (walk seeds start-binding (.ref path 'next)))
           (filtered-envs (if (and (or (not predicate) pushdown-start?) (null? later-exact))
                            environments
                            (filter where? environments)))
           (raw-rows (map (lambda (environment) (project environment (.ref program 'project)))
                          filtered-envs))
           (rows-value (if (procedure? post-filter)
                         (filter (lambda (row) (post-filter row index)) raw-rows)
                         raw-rows)))
      (when (> (length rows-value) (.ref query 'result-bound))
        (error "GQL graph result bound exceeded"))
      (.o kind: 'agentic-ai-lab.query.scheme-graph-selection
          query-identity: (.ref query 'identity)
          query-source-identity: query-src-id
          element-space-identity: (.ref element-space 'identity)
          semantic-revision: (.ref element-space 'semantic-revision)
          complete?: (.ref element-space 'complete?) rows: rows-value
          executed-in-scheme?: #t external-provenance-verified?: #f
          mutation-authority?: #f action-authority?: #f))))))
