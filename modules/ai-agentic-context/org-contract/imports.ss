;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Pure Declarative Org File-Path Import DAG & Universal Contract Closure
;;; (`modules/ai-agentic-context/org-contract/imports.ss`).
;;;
;;; INVARIANT: 100% PURE functional / POO — ZERO direct filesystem I/O,
;;; ZERO regex parsing, ZERO `eval`!
;;; Reuses official Orgize parser-owned events (`org-source-element-graph`,
;;; `org-element-graph-field-of`, `org-local-path-occurrence?`,
;;; `org-source-contract-definitions`, `org-contract-evaluate-definition`) to:
;;;   1. Extract declarative Org path imports (`:IMPORT_ORG:`, `:CONTRACT_FILE:`,
;;;      and native Org `#+INCLUDE:` keywords)
;;;   2. Enforce workspace-confined canonical relative `.org` paths (Fail-Closed
;;;      against absolute paths, `~/`, drive letters, `..` escapes, and non-`.org`)
;;;   3. Resolve the full transitive import DAG in dependency-first topological
;;;      order (rejecting cycles and cross-file `:ID:` collisions Fail-Closed)
;;;   4. Confirm EVERY file against BOTH `OrgContractCatalog` AND all applicable
;;;      inline + imported Orgize `:org-contract` definitions & `:CONTRACT_REF:`s.

(import (only-in :clan/poo/object .def .o .ref .slot? object?)
        (only-in :clan/poo/type Type. define-type)
        (only-in :std/list/list any every find filter filter-map delete-duplicates/hash)
        (only-in :std/string/misc string-trim string-prefix?)
        (only-in :orgize/languages/org/modules/org-elements/values
                 make-org-element-graph-view
                 org-element-graph-records
                 org-element-graph-id-of
                 org-element-graph-parent-of
                 org-element-graph-kind-of
                 org-element-graph-field-of
                 org-element-query-node-kind
                 org-element-query-relation
                 org-element-query-target
                 org-element-query-groups
                 org-element-clause-kind
                 org-element-clause-name
                 org-element-clause-value
                 org-element-clause-match)
        (only-in :orgize/languages/org/modules/org-elements/query
                 org-local-path-occurrence?)
        (only-in :orgize/languages/org/modules/org-contract/source
                 org-source-contract-definitions)
        (only-in :orgize/languages/org/modules/org-contract/evaluation
                 org-contract-evaluate-definition)
        (only-in :orgize/languages/org/modules/org-contract/values
                 org-contract-definition-id
                 org-contract-definition-scope
                 org-contract-definition-assertions
                 org-contract-assertion-id
                 org-contract-assertion-severity
                 org-contract-assertion-bindings
                 org-contract-assertion-query
                 org-contract-assertion-expectation
                 org-contract-assertion-message
                 org-contract-assertion-fix
                 org-contract-binding-name
                 org-contract-binding-query
                 org-contract-expectation-operator
                 org-contract-expectation-count
                 org-contract-result-assertion-id
                 org-contract-result-passed?)
        (only-in :tao3k/agentic-ai-lab/modules/query/semantic/org-native-scan
                 org-scan-contract-and-import-signals)
        (only-in :tao3k/agentic-ai-lab/modules/query/semantic/orgize-source-interface
                 org-source-element-graph org-source-element-field)
        "../funs-scope.ss"
        "elements.ss")

(export OrgImportRef.
        org-import-ref?
        OrgImportGraph.
        OrgImportGraphType
        org-import-graph?
        normalize-confined-org-path
        extract-org-import-refs
        extract-org-import-refs-from-signals
        org-contract-definition-root-header-only?
        org-contract-memo-stats
        evaluate-org-document-contracts
        make-memory-org-source-resolver
        resolve-org-import-graph)

(def digest agentic-ai-lab-ai-agentic-context-digest)

(.def OrgImportRef.
  (kind := 'agentic-ai-lab.ai-agentic-context.org-import-ref.v1)
  (from-path := "")
  (raw-path := "")
  (target-path := "")
  (import-kind := 'import-org))

(.def OrgImportGraph.
  (kind := 'agentic-ai-lab.ai-agentic-context.org-import-graph.v1)
  (action-authorized? := #f))

(def (org-import-ref? v) => :boolean
  (if (and (object? v)
           (every (lambda (k) (.slot? v k))
                  '(kind from-path raw-path target-path import-kind))
           (eq? (.ref v 'kind) 'agentic-ai-lab.ai-agentic-context.org-import-ref.v1)
           (string? (.ref v 'from-path))
           (string? (.ref v 'raw-path))
           (string? (.ref v 'target-path))
           (memq (.ref v 'import-kind) '(import-org contract-file include)))
    #t #f))

(def (org-import-graph? v) => :boolean
  (if (and (object? v)
           (every (lambda (k) (.slot? v k))
                  '(kind entry-path ordered-paths ordered-cuts import-edges
                    contract-definitions contract-evaluations contracts-passed?
                    import-digest action-authorized?))
           (eq? (.ref v 'kind) 'agentic-ai-lab.ai-agentic-context.org-import-graph.v1)
           (string? (.ref v 'entry-path))
           (list? (.ref v 'ordered-paths)) (every string? (.ref v 'ordered-paths))
           (list? (.ref v 'ordered-cuts))
           (list? (.ref v 'import-edges))
           (list? (.ref v 'contract-definitions))
           (list? (.ref v 'contract-evaluations))
           (boolean? (.ref v 'contracts-passed?))
           (string? (.ref v 'import-digest))
           (eq? (.ref v 'action-authorized?) #f))
    #t #f))

(define-type (OrgImportGraphType @ Type.)
  .element?: org-import-graph?)

(def (split-csv-paths text)
  (using (text : :string)
    (if (string-empty? (string-trim text))
    '()
    (filter-map
     (lambda (part)
       (let ((s (string-trim part)))
         (and (not (string-empty? s)) s)))
     (string-split text #\,)))))

(def (path-dir-of canonical-path)
  (using (canonical-path : :string)
    (let ((parts (string-split canonical-path #\/)))
    (if (or (null? parts) (null? (cdr parts)))
      ""
      (string-join (reverse (cdr (reverse parts))) "/")))))

(def (ends-with-org? name)
  (using (name : :string)
    (let ((len (string-length name)))
    (if (and (> len 4)
             (string-ci=? (substring name (- len 4) len) ".org"))
      #t #f))))

(def (contains-char? s ch)
  (using ((s : :string) (ch : :char))
    (let ((len (string-length s)))
    (let loop ((i 0))
      (cond
       ((= i len) #f)
       ((char=? (string-ref s i) ch) #t)
       (else (loop (+ i 1))))))))

(def (strip-surrounding-quotes raw)
  (using (raw : :string)
    (let* ((s (string-trim raw))
         (len (string-length s)))
    (if (and (>= len 2)
             (char=? (string-ref s 0) #\")
             (char=? (string-ref s (- len 1)) #\"))
      (string-trim (substring s 1 (- len 1)))
      s))))

;;; Pure canonical workspace-confined `.org` path normalizer (Slice 62 Section 1).
;;; Rejects absolute/rooted paths, home/drive prefixes (via Orgize's official
;;; `org-local-path-occurrence?`), backslashes, null bytes, `..` escapes above
;;; workspace root, and non-`.org` extensions.
(def (normalize-confined-org-path
      (base-dir : :string)
      (raw-path : :string)) => :string
  (let ((cleaned (strip-surrounding-quotes raw-path)))
    (when (or (string-empty? cleaned)
              (> (string-length cleaned) 512)
              (contains-char? cleaned #\nul)
              (contains-char? cleaned #\\)
              (char=? (string-ref cleaned 0) #\/)
              (char=? (string-ref cleaned 0) #\~)
              (string-prefix? "file:" (string-downcase cleaned))
              (org-local-path-occurrence? cleaned))
      (error "Org import path escapes workspace confinement" raw-path))
    (let* ((base-segs (if (string-empty? (string-trim base-dir))
                        '()
                        (filter (lambda (s) (not (string-empty? s)))
                                (string-split base-dir #\/))))
           (rel-segs (string-split cleaned #\/)))
      (when (any string-empty? rel-segs)
        (error "Org import path contains empty segment" raw-path))
      (let loop ((rest rel-segs) (stack (reverse base-segs)))
        (if (null? rest)
          (let ((final-segs (reverse stack)))
            (when (null? final-segs)
              (error "Org import path resolves to empty workspace root" raw-path))
            (let ((leaf (car (reverse final-segs))))
              (unless (ends-with-org? leaf)
                (error "Org import path must target a .org file" raw-path))
              (string-join final-segs "/")))
          (let ((seg (car rest)))
            (cond
             ((equal? seg ".") (loop (cdr rest) stack))
             ((equal? seg "..")
              (when (null? stack)
                (error "Org import path escapes workspace root via .." raw-path))
              (loop (cdr rest) (cdr stack)))
             (else (loop (cdr rest) (cons seg stack))))))))))

(def (assert-org-element-graph-view! view)
  (unless (and (object? view)
               (.slot? view 'kind)
               (eq? (.ref view 'kind) 'org-element-graph-view))
    (error "Expected admitted OrgElementGraphView" view)))

;;; Extracts ALL declarative Org file-path references from an Orgize-parsed
;;; `org-source-element-graph` using ONLY native parser-owned records:
;;;   - `:IMPORT_ORG:` (root or section property, comma-separated)
;;;   - `:CONTRACT_FILE:` (root or section property, comma-separated)
;;;   - `#+INCLUDE:` (native Orgize `keyword` with `include-path` / `include-unclosed-path`)
(def (extract-org-import-refs (source-path : :string) view) => :list
  (assert-org-element-graph-view! view)
  (let* ((field-of (org-element-graph-field-of view))
         (records (list-sort (lambda (a b) (< (.ref a 'start) (.ref b 'start)))
                             (org-element-graph-records view)))
         (base-dir (path-dir-of source-path))
         (seen (make-hash-table))
         (refs '()))
    (def (record-ref! raw ikind)
      (using ((raw :- :string) (ikind :- :symbol))
        (let* ((target (normalize-confined-org-path base-dir raw))
             (dedup-key (cons target ikind)))
        (unless (hash-get seen dedup-key)
          (hash-put! seen dedup-key #t)
          (set! refs
            (cons (.o (:: @ OrgImportRef.)
                      (from-path := source-path)
                      (raw-path := raw)
                      (target-path := target)
                      (import-kind := ikind))
                  refs))))))
    (for-each
     (lambda (r)
       (let ((k (.ref r 'kind)))
         (cond
          ((member k '("org-data" "headline" "inlinetask"))
           (let ((imp-val (field-of r "property:IMPORT_ORG"))
                 (cf-val (field-of r "property:CONTRACT_FILE")))
             (when (string? imp-val)
               (for-each (lambda (p) (record-ref! p 'import-org))
                         (split-csv-paths imp-val)))
             (when (string? cf-val)
               (for-each (lambda (p) (record-ref! p 'contract-file))
                         (split-csv-paths cf-val)))))
          ((equal? k "keyword")
           (let ((kw (string-trim (or (org-source-element-field r "key") ""))))
             (when (string-ci=? kw "INCLUDE")
               (let ((unclosed (org-source-element-field r "include-unclosed-path"))
                     (inc-path (or (org-source-element-field r "include-path")
                                   (org-source-element-field r "include-raw-path"))))
                 (when unclosed
                   (error "Unclosed #+INCLUDE path in Org document" source-path unclosed))
                 (unless (and (string? inc-path) (not (string-empty? (string-trim inc-path))))
                   (error "Empty #+INCLUDE path in Org document" source-path))
                 (record-ref! inc-path 'include))))))))
     records)
    (reverse refs)))

;;; Fast single-pass projection of declarative Org file-path references from
;;; `org-scan-contract-and-import-signals` (`import-items`), preserving exact
;;; source-offset ordering, deduplication, and fail-closed `#+INCLUDE:` errors.
(def (extract-org-import-refs-from-signals (source-path : :string) (import-items : :list)) => :list
  (let ((base-dir (path-dir-of source-path))
        (seen (make-hash-table))
        (refs '()))
    (def (record-ref! raw ikind)
      (using ((raw :- :string) (ikind :- :symbol))
        (let* ((target (normalize-confined-org-path base-dir raw))
               (dedup-key (cons target ikind)))
          (unless (hash-get seen dedup-key)
            (hash-put! seen dedup-key #t)
            (set! refs
              (cons (.o (:: @ OrgImportRef.)
                        (from-path := source-path)
                        (raw-path := raw)
                        (target-path := target)
                        (import-kind := ikind))
                    refs))))))
    (for-each
     (lambda (item)
       (let ((ikind (vector-ref item 2))
             (payload-a (vector-ref item 3))
             (payload-b (vector-ref item 4)))
         (case ikind
           ((import-org contract-file)
            (when (string? payload-a)
              (for-each (lambda (p) (record-ref! p ikind))
                        (split-csv-paths payload-a))))
           ((include)
            (when payload-b
              (error "Unclosed #+INCLUDE path in Org document" source-path payload-b))
            (unless (and (string? payload-a) (not (string-empty? (string-trim payload-a))))
              (error "Empty #+INCLUDE path in Org document" source-path))
            (record-ref! payload-a 'include)))))
     import-items)
    (reverse refs)))

;;; ---------------------------------------------------------------------------
;;; Sound Subtree & Root-Header Graph-View Projection + Unit Contract Memo
;;; (Lean 4 Slice 69 Section 1)
;;; ---------------------------------------------------------------------------

(def (org-document-todo-directives view)
  (using (view :~ object?)
    (let ((field-of (org-element-graph-field-of view))
        (kind-of (org-element-graph-kind-of view)))
    (filter-map
     (lambda (r)
       (and (equal? (kind-of r) "keyword")
            (let ((k (field-of r "key"))
                  (v (field-of r "value")))
              (and (string? k)
                   (string? v)
                   (or (string-ci=? k "TODO")
                       (string-ci=? k "SEQ_TODO")
                       (string-ci=? k "TYP_TODO"))
                   v))))
     (org-element-graph-records view)))))

(def (canonical-org-query-sexp q) => :list
  (list (org-element-query-node-kind q)
        (org-element-query-relation q)
        (org-element-query-target q)
        (map (lambda (grp)
               (map (lambda (cl)
                      (list (org-element-clause-kind cl)
                            (org-element-clause-name cl)
                            (org-element-clause-value cl)
                            (org-element-clause-match cl)))
                    grp))
             (org-element-query-groups q))))

(def (org-contract-definition-digest def-obj) => :string
  (let ((s (digest
            (list 'org-contract-def.v1
                  (org-contract-definition-id def-obj)
                  (org-contract-definition-scope def-obj)
                  (map (lambda (a)
                         (list (org-contract-assertion-id a)
                               (org-contract-assertion-severity a)
                               (map (lambda (b)
                                      (list (org-contract-binding-name b)
                                            (canonical-org-query-sexp (org-contract-binding-query b))))
                                    (org-contract-assertion-bindings a))
                               (canonical-org-query-sexp (org-contract-assertion-query a))
                               (org-contract-expectation-operator (org-contract-assertion-expectation a))
                               (org-contract-expectation-count (org-contract-assertion-expectation a))
                               (org-contract-assertion-message a)
                               (org-contract-assertion-fix a)))
                       (org-contract-definition-assertions def-obj))))))
    (using (s : :string) s)))

;;; Static Fail-Closed classifier (Lean 4 Slice 69 Section 1):
;;; Returns `#t` ONLY when a `document`-scoped contract's bindings and assertion
;;; queries inspect strictly non-headline root records via `'at` / `'child-of`
;;; chains rooted at `'scope`. Any `'any`, `'descendant-of`, or headline/section
;;; node kind returns `#f` and evaluates against the full document view.
(def (org-contract-definition-root-header-only? def-obj) => :boolean
  (if (and (eq? (org-contract-definition-scope def-obj) 'document)
           (every
            (lambda (a)
              (let loop ((bs (org-contract-assertion-bindings a))
                         (allowed '(scope)))
                (if (null? bs)
                  (let ((q (org-contract-assertion-query a)))
                    (and (memq (org-element-query-relation q) '(at child-of))
                         (not (member (org-element-query-node-kind q)
                                      '("headline" "inlinetask" "section")))
                         (and (member (org-element-query-target q) allowed) #t)))
                  (let* ((b (car bs))
                         (q (org-contract-binding-query b)))
                    (and (memq (org-element-query-relation q) '(at child-of))
                         (not (member (org-element-query-node-kind q)
                                      '("headline" "inlinetask" "section")))
                         (and (member (org-element-query-target q) allowed) #t)
                         (loop (cdr bs) (cons (org-contract-binding-name b) allowed)))))))
            (org-contract-definition-assertions def-obj)))
    #t #f))

(def (record-canonical-fields-alist r) => :list
  (let ((ftbl (and (object? r) (.slot? r 'fields) (.ref r 'fields))))
    (if (hash-table? ftbl)
      (let ((pairs '()))
        (hash-for-each (lambda (k v) (set! pairs (cons (cons k v) pairs))) ftbl)
        (list-sort (lambda (a b) (string<? (car a) (car b))) pairs))
      '())))

(def (canonical-projected-records-digest sub-recs id-of parent-of kind-of)
  (using ((sub-recs : :list) (id-of : :procedure) (parent-of : :procedure) (kind-of : :procedure))
    (let ((id->rel (make-hash-table))
        (idx 0))
    (for-each
     (lambda (r)
       (hash-put! id->rel (id-of r) idx)
       (set! idx (+ idx 1)))
     sub-recs)
    (let ((s (digest
              (list 'org-projected-unit.v1
                    (map (lambda (r)
                           (let ((p (parent-of r)))
                             (list (hash-get id->rel (id-of r))
                                   (and p (hash-get id->rel p))
                                   (kind-of r)
                                   (record-canonical-fields-alist r))))
                         sub-recs)))))
      (using (s : :string) s)))))

(def (project-org-subtree-view view root-id by-id by-parent)
  (using ((view :~ object?) (by-id :~ hash-table?) (by-parent :~ hash-table?))
    (let* ((recs (org-element-graph-records view))
         (id-of (org-element-graph-id-of view))
         (parent-of (org-element-graph-parent-of view))
         (kind-of (org-element-graph-kind-of view))
         (field-of (org-element-graph-field-of view))
         (kept (make-hash-table)))
    (let walk ((nid root-id))
      (when (and (hash-get by-id nid) (not (hash-get kept nid)))
        (hash-put! kept nid #t)
        (for-each (lambda (ch) (walk (id-of ch))) (or (hash-get by-parent nid) '()))))
    (let* ((sub-recs (filter (lambda (r) (hash-get kept (id-of r))) recs))
           (sub-parent-of (lambda (r) (if (equal? (id-of r) root-id) #f (parent-of r))))
           (sub-view (make-org-element-graph-view sub-recs id-of sub-parent-of kind-of field-of))
           (unit-dig (canonical-projected-records-digest sub-recs id-of sub-parent-of kind-of)))
      (values sub-view unit-dig)))))

(def (project-org-root-header-view view by-id by-parent)
  (using ((view :~ object?) (by-id :~ hash-table?) (by-parent :~ hash-table?))
    (let* ((recs (org-element-graph-records view))
         (id-of (org-element-graph-id-of view))
         (parent-of (org-element-graph-parent-of view))
         (kind-of (org-element-graph-kind-of view))
         (field-of (org-element-graph-field-of view))
         (kept (make-hash-table)))
    (let walk ((nid 0))
      (when (and (hash-get by-id nid) (not (hash-get kept nid)))
        (hash-put! kept nid #t)
        (for-each
         (lambda (ch)
           (unless (member (kind-of ch) '("headline" "inlinetask" "section"))
             (walk (id-of ch))))
         (or (hash-get by-parent nid) '()))))
    (let* ((sub-recs (filter (lambda (r) (hash-get kept (id-of r))) recs))
           (sub-view (make-org-element-graph-view sub-recs id-of parent-of kind-of field-of))
           (unit-dig (canonical-projected-records-digest sub-recs id-of parent-of kind-of)))
      (values sub-view unit-dig)))))

(def +org-unit-contract-eval-memo-limit+ 512)
(def *org-unit-contract-eval-memo* (make-hash-table))
(def *org-unit-contract-eval-hits* 0)
(def *org-unit-contract-eval-misses* 0)

(def (org-unit-contract-memo-get key)
  (using (key : :string)
    (let ((hit (hash-get *org-unit-contract-eval-memo* key)))
    (when hit
      (set! *org-unit-contract-eval-hits* (+ *org-unit-contract-eval-hits* 1)))
    hit)))

(def (org-unit-contract-memo-put! key val)
  (using (key : :string)
    (when (>= (hash-length *org-unit-contract-eval-memo*) +org-unit-contract-eval-memo-limit+)
    (hash-clear! *org-unit-contract-eval-memo*))
  (hash-put! *org-unit-contract-eval-memo* key val)))

(def (org-contract-memo-stats) => :list
  (list (cons 'file-memo-entries (hash-length *org-contract-eval-memo*))
        (cons 'unit-memo-entries (hash-length *org-unit-contract-eval-memo*))
        (cons 'unit-memo-hits *org-unit-contract-eval-hits*)
        (cons 'unit-memo-misses *org-unit-contract-eval-misses*)))

;;; Evaluates ALL applicable Orgize `:org-contract` definitions (local inline +
;;; imported `:CONTRACT_FILE:` / `:IMPORT_ORG:` contracts) and enforces strict
;;; `:CONTRACT_REF:` resolution (Fail-Closed).
(def (evaluate-org-document-contracts
      (source-path : :string)
      view
      (external-contract-defs : :list := '())
      (strict-contract-ref? : :boolean := #t)
      (evaluate-local-definitions? : :boolean := #t))
  (assert-org-element-graph-view! view)
  (let* ((field-of (org-element-graph-field-of view))
         (id-of (org-element-graph-id-of view))
         (parent-of (org-element-graph-parent-of view))
         (records (org-element-graph-records view))
         (todo-directives (org-document-todo-directives view))
         (by-id (make-hash-table))
         (by-parent (make-hash-table))
         (local-defs (org-source-contract-definitions view))
         ;; Deduplicate identical contract IDs from diamond imports while
         ;; preserving every distinct contract definition cleanly.
         ;; When `evaluate-local-definitions?` is `#f` (a `:CONTRACT_FILE:`
         ;; contract-definition document, mirroring Orgize's `common` DI boundary),
         ;; its exported definitions govern consumers rather than the policy file itself.
         (seen-ids (make-hash-table))
         (combined-defs '())
         (eval-seen-ids (make-hash-table))
         (eval-defs '())
         (cached-root-proj #f))
    (for-each
     (lambda (r)
       (hash-put! by-id (id-of r) r)
       (let ((p (parent-of r)))
         (when p
           (hash-put! by-parent p (cons r (or (hash-get by-parent p) '()))))))
     records)
    (for-each
     (lambda (d)
       (let ((cid (org-contract-definition-id d)))
         (unless (hash-get seen-ids cid)
           (hash-put! seen-ids cid d)
           (set! combined-defs (cons d combined-defs)))))
     (append external-contract-defs local-defs))
    (set! combined-defs (reverse combined-defs))
    (for-each
     (lambda (d)
       (let ((cid (org-contract-definition-id d)))
         (unless (hash-get eval-seen-ids cid)
           (hash-put! eval-seen-ids cid d)
           (set! eval-defs (cons d eval-defs)))))
     (if evaluate-local-definitions?
       (append external-contract-defs local-defs)
       external-contract-defs))
    (set! eval-defs (reverse eval-defs))
    ;; Strict `:CONTRACT_REF:` integrity: an unknown referenced contract fails closed!
    (when strict-contract-ref?
      (for-each
       (lambda (rec)
         (when (member (.ref rec 'kind) '("org-data" "headline" "inlinetask"))
           (let ((cref (field-of rec "property:CONTRACT_REF")))
             (when (and (string? cref) (not (string-empty? (string-trim cref))))
               (unless (hash-get seen-ids (string-trim cref))
                 (error "Unresolved :CONTRACT_REF: in Org document" source-path cref))))))
       records))
    (let ((all-results '())
          (failures '())
          (advisories '()))
      (for-each
       (lambda (def-obj)
         (let* ((cid (org-contract-definition-id def-obj))
                (scope (org-contract-definition-scope def-obj))
                (assertions (org-contract-definition-assertions def-obj))
                (def-digest (org-contract-definition-digest def-obj))
                (root-header-only? (and (eq? scope 'document)
                                        (org-contract-definition-root-header-only? def-obj)))
                (is-local? (and (memq def-obj local-defs) #t))
                (targets
                 (if (eq? scope 'document)
                   '(0)
                   (filter-map
                    (lambda (rec)
                      (and (equal? (.ref rec 'kind) "headline")
                           (or (equal? (field-of rec "property:CONTRACT_REF") cid)
                               (and is-local?
                                    (.slot? def-obj 'source-scope-id)
                                    (equal? (.ref rec 'id) (.ref def-obj 'source-scope-id)))
                               (and (.slot? def-obj 'target-property)
                                    (.ref def-obj 'target-property)
                                    (equal? (field-of rec (string-append "property:" (.ref def-obj 'target-property)))
                                            (.ref def-obj 'target-value))))
                           (.ref rec 'id)))
                    records))))
           (for-each
            (lambda (target-id)
              (when (not (= target-id 0))
                (let* ((trec (hash-get by-id target-id))
                       (sid (and trec (field-of trec "property:ID"))))
                  (unless (and (string? sid) (not (string-empty? (string-trim sid))))
                    (error "Addressed Org Contract subtree lacks stable :ID:" source-path cid target-id))))
              ;; Project subtree / root-header view and check unit content-addressed memo
              ;; (Lean 4 Slice 69 Section 1: 100% sound projection + strict invalidation).
              (let-values (((eval-view unit-memo-key)
                            (cond
                             ((eq? scope 'subtree)
                              (let-values (((sv udig) (project-org-subtree-view view target-id by-id by-parent)))
                                (values sv (digest (list 'org-unit-contract-eval.v1
                                                         def-digest todo-directives udig)))))
                             (root-header-only?
                              (unless cached-root-proj
                                (let-values (((rv rdig) (project-org-root-header-view view by-id by-parent)))
                                  (set! cached-root-proj (cons rv rdig))))
                              (values (car cached-root-proj)
                                      (digest (list 'org-unit-contract-eval.v1
                                                    def-digest todo-directives (cdr cached-root-proj)))))
                             (else
                              (values view #f)))))
                (let* ((cached-res (and unit-memo-key (org-unit-contract-memo-get unit-memo-key)))
                       (res-list
                        (if cached-res
                          cached-res
                          (begin
                            (set! *org-unit-contract-eval-misses*
                              (+ *org-unit-contract-eval-misses* 1))
                            (let ((live-res (org-contract-evaluate-definition def-obj eval-view target-id)))
                              (when (and unit-memo-key (every org-contract-result-passed? live-res))
                                (org-unit-contract-memo-put! unit-memo-key live-res))
                              live-res)))))
                  (for-each
                   (lambda (res)
                     (let* ((aid (org-contract-result-assertion-id res))
                            (ok? (org-contract-result-passed? res))
                            (adecl (find (lambda (a) (equal? (org-contract-assertion-id a) aid)) assertions))
                            (sev (or (and adecl (org-contract-assertion-severity adecl)) 'error))
                            (advisory? (and (memq sev '(warning advisory info)) #t))
                            (msg (or (and adecl (org-contract-assertion-message adecl))
                                     (string-append "Org Contract assertion failed: " aid)))
                            (fix (or (and adecl (org-contract-assertion-fix adecl))
                                     "Update the Org document to satisfy the contract assertion.")))
                       (set! all-results
                         (cons (.o (source-path)
                                   (contract-id := cid)
                                   (scope-id := target-id)
                                   (assertion-id := aid)
                                   (severity := sev)
                                   (passed? := ok?))
                               all-results))
                       (unless ok?
                         (let ((diag (.o (source-path)
                                         (contract-id := cid)
                                         (scope-id := target-id)
                                         (assertion-id := aid)
                                         (severity := sev)
                                         (message := msg)
                                         (fix-hint := fix))))
                           (if advisory?
                             (set! advisories (cons diag advisories))
                             (set! failures (cons diag failures)))))))
                   res-list))))
            targets)))
       eval-defs)
      (let ((passed? (null? failures)))
        (.o (kind := 'agentic-ai-lab.ai-agentic-context.org-contract-evaluation.v1)
            (source-path)
            (passed?)
            (results := (reverse all-results))
            (failures := (reverse failures))
            (advisories := (reverse advisories))
            (local-definitions := local-defs)
            (combined-definitions := combined-defs)
            (action-authorized? := #f))))))

;;; Pure in-memory `(path . org-text)` alist resolver for testing & pure hosts.
(def (make-memory-org-source-resolver (entries : :list)) => :procedure
  (let ((table (make-hash-table)))
    (for-each
     (lambda (pr)
       (unless (and (pair? pr) (string? (car pr)) (string? (cdr pr)))
         (error "Invalid in-memory Org source entry" pr))
       (hash-put! table (normalize-confined-org-path "" (car pr)) (cdr pr)))
     entries)
    (lambda (canonical-path)
      (let ((txt (hash-get table canonical-path)))
        (unless (string? txt)
          (error "Missing declared Org import target" canonical-path))
        txt))))

;;; Bounded SHA-256 content-addressed memo table for pure Orgize contract
;;; evaluations whose `(canonical-path, source-digest, doc-contract-id,
;;; transitive-import-closure-fingerprints, evaluate-local-definitions?)` are
;;; byte-for-byte identical. Only admitted (`passed?: #t`) evaluations with empty
;;; `extra-contract-definitions` are memoized; any 1-byte change in any file in
;;; the transitive import DAG misses and runs full official Orgize evaluation.
(def +org-contract-eval-memo-limit+ 256)
(def *org-contract-eval-memo* (make-hash-table))

(def (org-contract-eval-memo-get key)
  (using (key : :string)
    (hash-get *org-contract-eval-memo* key)))

(def (org-contract-eval-memo-put! key val)
  (using (key : :string)
    (when (>= (hash-length *org-contract-eval-memo*) +org-contract-eval-memo-limit+)
    (hash-clear! *org-contract-eval-memo*))
  (hash-put! *org-contract-eval-memo* key val)))

;;; Resolves a declarative Org import DAG starting from `entry-path` using
;;; caller-supplied `read-source-fn` (pure memory resolver or confined workspace
;;; disk reader). Enforces:
;;;   - Workspace-confined relative `.org` paths (zero traversal/escape)
;;;   - Acyclic DAG (exact cycle trace on violation)
;;;   - Bounded closure (`max-files`, `max-depth`)
;;;   - Universal Contract Confirmation on EVERY document in the closure
;;;   - Cross-file global unique `:ID:` enforcement (when `unique-global-ids?` is `#t`)
(def (resolve-org-import-graph
      entry-path
      read-source-fn
      catalog: (catalog DefaultOrgContractCatalog)
      generation: (generation 1)
      max-files: (max-files 64)
      max-depth: (max-depth 16)
      unique-global-ids?: (unique-global-ids? #t)
      extra-contract-definitions: (extra-contract-definitions '()))
  (unless (and (string? entry-path) (procedure? read-source-fn)
               (fixnum? generation) (fixnum? max-files) (fixnum? max-depth)
               (boolean? unique-global-ids?) (list? extra-contract-definitions)
               (<= 1 max-files 64) (<= 1 max-depth 32))
    (error "Invalid Org import graph bounds" max-files max-depth))
  (let ((root-canonical (normalize-confined-org-path "" entry-path))
        (visiting (make-hash-table))
        (visited (make-hash-table))
        (defs-by-path (make-hash-table))
        (closure-digest-by-path (make-hash-table))
        (ordered-paths '())
        (ordered-cuts '())
        (import-edges '())
        (all-evals '())
        (all-defs '())
        (global-ids (make-hash-table))
        (file-count 0))
    (def (visit! canonical-path depth stack visit-kind)
      (using ((canonical-path :- :string) (depth :- :fixnum) (stack :- :list) (visit-kind :- :symbol))
        (when (hash-get visiting canonical-path)
        (error "Circular Org import cycle detected"
               (reverse (cons canonical-path stack))))
      (unless (hash-get visited canonical-path)
        (when (> depth max-depth)
          (error "Org import DAG exceeds max depth" canonical-path max-depth))
        (set! file-count (+ file-count 1))
        (when (> file-count max-files)
          (error "Org import DAG exceeds max file bound" max-files))
        (hash-put! visiting canonical-path #t)
        (let ((raw-text (read-source-fn canonical-path)))
          (unless (and (string? raw-text)
                       (<= (u8vector-length (string->utf8 raw-text)) 1048576))
            (error "Org import source invalid or exceeds 1 MiB" canonical-path))
          ;; Single-pass compiled native scan validates tree completeness, extracts
          ;; properties + import references, and detects inline `:org-contract` /
          ;; `:CONTRACT_REF:` presence; heavy `org-source-element-graph` is built
          ;; lazily ONLY on memo miss when at least one contract applies.
          (let-values (((bytes prop-entries import-items has-inline-contract? has-contract-ref?)
                        (org-scan-contract-and-import-signals raw-text)))
            (let* ((cut (context-org-source/scanned canonical-path generation raw-text bytes prop-entries #t catalog))
                   (doc-contract-id (.ref cut 'contract-identity))
                   (doc-source-digest (.ref cut 'source-digest))
                   (refs (extract-org-import-refs-from-signals canonical-path import-items))
                   (imported-defs '())
                   (imported-fingerprints '()))
              ;; Visit imported targets FIRST (dependency-first topological order!)
              (for-each
               (lambda (ref)
                 (let ((target (.ref ref 'target-path))
                       (ikind (.ref ref 'import-kind)))
                   (set! import-edges (cons (list canonical-path target ikind) import-edges))
                   (visit! target (+ depth 1) (cons canonical-path stack) ikind)
                   ;; `:CONTRACT_FILE:` applies ALL its definitions (document + subtree)
                   ;; to the importing document; `:IMPORT_ORG:` / `#+INCLUDE:` applies
                   ;; subtree contracts + document contracts matching this doc's CONTRACT_ID.
                   (let* ((target-defs (or (hash-get defs-by-path target) '()))
                          (target-closure-dig (or (hash-get closure-digest-by-path target) ""))
                          (applicable
                           (if (eq? ikind 'contract-file)
                             target-defs
                             (filter (lambda (d)
                                       (or (eq? (org-contract-definition-scope d) 'subtree)
                                           (equal? (org-contract-definition-id d) doc-contract-id)))
                                     target-defs))))
                     (set! imported-fingerprints
                       (cons (list target ikind target-closure-dig) imported-fingerprints))
                     (set! imported-defs (append imported-defs applicable)))))
               refs)
              ;; Confirm EVERY contract on this document!
              ;; Pure `:CONTRACT_FILE:` definition files validate their syntax, catalog schema,
              ;; and any contracts they themselves import; their exported consumer contracts
              ;; apply to every work document importing them (matching Orgize `directory-runtime.ss`).
              (let* ((eval-local? (not (eq? visit-kind 'contract-file)))
                     (memo-key
                      (and (null? extra-contract-definitions)
                           (digest (list 'org-contract-eval.v1
                                         canonical-path
                                         doc-source-digest
                                         doc-contract-id
                                         (reverse imported-fingerprints)
                                         eval-local?))))
                     (cached (and memo-key (org-contract-eval-memo-get memo-key)))
                     (eval-res
                      (cond
                       (cached cached)
                       ((and (not has-inline-contract?)
                             (not has-contract-ref?)
                             (null? extra-contract-definitions)
                             (null? imported-defs))
                        (.o (kind := 'agentic-ai-lab.ai-agentic-context.org-contract-evaluation.v1)
                            (source-path := canonical-path)
                            (passed? := #t)
                            (results := '())
                            (failures := '())
                            (advisories := '())
                            (local-definitions := '())
                            (combined-definitions := '())
                            (action-authorized? := #f)))
                       (else
                        (evaluate-org-document-contracts
                         canonical-path
                         (org-source-element-graph raw-text)
                         (append extra-contract-definitions imported-defs)
                         #t
                         eval-local?)))))
                (unless (.ref eval-res 'passed?)
                  (error "Org Contract verification failed"
                         canonical-path
                         (map (lambda (f)
                                (list (.ref f 'contract-id)
                                      (.ref f 'assertion-id)
                                      (.ref f 'message)))
                              (.ref eval-res 'failures))))
                (when (and memo-key (not cached))
                  (org-contract-eval-memo-put! memo-key eval-res))
                ;; Global unique `:ID:` enforcement across the entire import DAG
                (when unique-global-ids?
                  (for-each
                   (lambda (node)
                     (let ((pid (.ref node 'propertyId)))
                       (when (hash-get global-ids pid)
                         (error "Duplicate :ID: across Org import DAG"
                                pid (hash-get global-ids pid) canonical-path))
                       (hash-put! global-ids pid canonical-path)))
                   (.ref cut 'nodes)))
                (hash-put! defs-by-path canonical-path (.ref eval-res 'combined-definitions))
                (hash-put! closure-digest-by-path
                           canonical-path
                           (digest (list 'org-closure.v1
                                         canonical-path
                                         doc-source-digest
                                         (reverse imported-fingerprints))))
                (hash-remove! visiting canonical-path)
                (hash-put! visited canonical-path #t)
                (set! ordered-paths (cons canonical-path ordered-paths))
                (set! ordered-cuts (cons cut ordered-cuts))
                (set! all-evals (cons eval-res all-evals))
                (set! all-defs (append all-defs (.ref eval-res 'local-definitions))))))))))
    (visit! root-canonical 0 '() 'entry)
    (let* ((final-paths (reverse ordered-paths))
           (final-cuts (reverse ordered-cuts))
           (final-edges (reverse import-edges))
           (final-evals (reverse all-evals))
           (all-advisories
            (apply append
                   (map (lambda (ev)
                          (if (.slot? ev 'advisories) (.ref ev 'advisories) '()))
                        final-evals)))
           ;; Pure content-addressed import DAG digest (invariant to call-site
           ;; `generation:` so multi-generation sessions & cold workspace CAS
           ;; agree identically on unchanged bytes, while any 1-byte change in
           ;; any file/edge/contract strictly changes the digest).
           (import-digest
            (digest (list 'org-import-graph.v1
                          root-canonical
                          final-paths
                          final-edges
                          (map (lambda (c)
                                 (list (.ref c 'identity)
                                       (.ref c 'source-digest)
                                       (.ref c 'contract-identity)
                                       (.ref c 'contract-revision)
                                       (.ref c 'active?)))
                               final-cuts)))))
      (.o (:: @ OrgImportGraph.)
          (entry-path := root-canonical)
          (ordered-paths := final-paths)
          (ordered-cuts := final-cuts)
          (import-edges := final-edges)
          (contract-definitions := all-defs)
          (contract-evaluations := final-evals)
          (contract-advisories := all-advisories)
          (contracts-passed? := #t)
          (import-digest)))))
