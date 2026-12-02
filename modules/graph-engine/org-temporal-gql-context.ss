;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Converged GraphEngine Native ISO GQL & Bitemporal Causality Engine for
;;; Natural-Language Org-as-Context
;;; (`modules/graph-engine/org-temporal-gql-context.ss`).
;;;
;;; INVARIANT: 100% PURE Typed Gerbil v0.19 / POO — ZERO SQLite, ZERO disk I/O,
;;; ZERO `eval`. Directly reuses:
;;;   1. `modules/temporal-causality/time/{objects,funs,bitemporal-cone}.ss`
;;;      for real `valid-time x knowledge-time` causal-cone dirtiness assessment
;;;      (`cone-dirty?`, Fail-Closed on `'incomparable` / `'unknown`) and native
;;;      Org `SCHEDULED` / `DEADLINE` temporal applicability (`not-yet-effective`
;;;      deferred folding vs `overdue` L3 escalation).
;;;   2. `modules/ai-agentic-context/funs-org-elements-gql.ss` +
;;;      `modules/query/{gql,scheme-graph}.ss` for real bounded ISO GQL
;;;      progressive querying & AST slicing over Org Element graphs.

(import (only-in :clan/poo/object .def .o .ref .slot? object?)
        (only-in :clan/poo/type Type. define-type)
        (only-in :std/list/list every filter find)
        (only-in :std/string/misc string-trim)
        (only-in :tao3k/agentic-ai-lab/modules/temporal-causality/time/objects
                 agentic-ai-lab-temporal-instant
                 agentic-ai-lab-temporal-axes)
        (only-in :tao3k/agentic-ai-lab/modules/temporal-causality/time/funs
                 agentic-ai-lab-temporal-compare)
        (only-in :tao3k/agentic-ai-lab/modules/temporal-causality/time/bitemporal-cone
                 agentic-ai-lab-bitemporal-mutation?
                 agentic-ai-lab-bitemporal-mutation
                 agentic-ai-lab-bitemporal-cone-assess)
        (only-in :tao3k/agentic-ai-lab/modules/ai-agentic-context/types
                 agentic-ai-lab-ai-agentic-context-org-element-graph-shape?)
        (only-in :tao3k/agentic-ai-lab/modules/ai-agentic-context/funs-org-elements-gql
                 agentic-ai-lab-ai-agentic-context-org-elements-select))

(export +default-org-bitemporal-clock-domain+
        GraphOrgGqlResult.
        GraphOrgGqlResultType
        graph-org-gql-result?
        make-org-bitemporal-axes
        make-org-bitemporal-mutation
        assess-org-bitemporal-cone
        assess-org-headline-temporal-schedule
        graph-org-gql-query
        graph-org-gql-result->wire-alist)

(def +default-org-bitemporal-clock-domain+ "org.bitemporal.epoch-sec.v1")

(def (opt-ref obj key default)
  (if (and (object? obj) (.slot? obj key))
    (.ref obj key)
    default))

(def (utf8-slice-text (text : :string) (start : :fixnum) (end : :fixnum)) => :string
  (let* ((bytes (string->utf8 text))
         (len (u8vector-length bytes))
         (s (if (fx< start 0) 0 (if (fx> start len) len start)))
         (e (if (fx< end s) s (if (fx> end len) len end))))
    (utf8->string (subu8vector bytes s e))))

;;; ---------------------------------------------------------------------------
;;; 1. Temporal Causality (`valid-time x knowledge-time` & Org Schedule Gate)
;;; ---------------------------------------------------------------------------

;;; Constructs a verified `AgenticAILabTemporalAxes` over observed valid-time
;;; and knowledge-time coordinates in `clock-domain`.
(def (make-org-bitemporal-axes
      (id : :string)
      (valid-time : :fixnum)
      (knowledge-time : :fixnum)
      clock-domain: (clock-domain : :string := +default-org-bitemporal-clock-domain+)
      provenance: (provenance : :string := "graph-engine:org-context"))
  (let* ((ev (agentic-ai-lab-temporal-instant
              (string-append id ":vt") clock-domain valid-time provenance 'observed))
         (ig (agentic-ai-lab-temporal-instant
              (string-append id ":kt") clock-domain knowledge-time provenance 'observed)))
    (agentic-ai-lab-temporal-axes id ev ig #f)))

;;; Constructs a verified `AgenticAILabBitemporalMutation` targeting `subject`.
(def (make-org-bitemporal-mutation
      (id : :string)
      (subject : :string)
      (valid-time : :fixnum)
      (knowledge-time : :fixnum)
      clock-domain: (clock-domain : :string := +default-org-bitemporal-clock-domain+)
      provenance: (provenance : :string := "graph-engine:bitemporal-mutation"))
  (agentic-ai-lab-bitemporal-mutation
   id
   subject
   (make-org-bitemporal-axes id valid-time knowledge-time
                             clock-domain: clock-domain
                             provenance: provenance)))

;;; Assesses whether any bitemporal mutation in `mutations` invalidates an
;;; attested obligation's `dependency-subjects` causal cone between
;;; `(sealed-valid-time, sealed-knowledge-time)` and
;;; `(query-valid-time, query-knowledge-time)`.
;;; Fails closed (`cone-dirty?: #t, incomparable-or-unknown?: #t`) whenever any
;;; clock domain is incomparable or missing.
(def (assess-org-bitemporal-cone
      (cone-id : :string)
      (dependency-subjects : :list)
      (sealed-valid-time : :fixnum)
      (sealed-knowledge-time : :fixnum)
      (query-valid-time : :fixnum)
      (query-knowledge-time : :fixnum)
      (mutations : :list)
      sealed-clock-domain: (sealed-clock-domain : :string := +default-org-bitemporal-clock-domain+)
      query-clock-domain: (query-clock-domain : :string := +default-org-bitemporal-clock-domain+))
  (let* ((s-axes (make-org-bitemporal-axes
                  (string-append cone-id ":sealed")
                  sealed-valid-time sealed-knowledge-time
                  clock-domain: sealed-clock-domain))
         (q-axes (make-org-bitemporal-axes
                  (string-append cone-id ":query")
                  query-valid-time query-knowledge-time
                  clock-domain: query-clock-domain)))
    (agentic-ai-lab-bitemporal-cone-assess
     cone-id dependency-subjects s-axes q-axes mutations)))

;;; Classifies an Org headline's native `SCHEDULED` / `DEADLINE` timestamps
;;; against `query-valid-time` using real `agentic-ai-lab-temporal-compare`:
;;;   - `'overdue`  when `deadline-epoch > 0` and `deadline < query-valid-time`
;;;                 and `(not discharged?)` (unconditionally escalates to L3)
;;;   - `'deferred` when `scheduled-epoch > 0` and `query-valid-time < scheduled`
;;;                 and `(not discharged?)` (folds to L1 deferred stub)
;;;   - `'active`   otherwise
(def (assess-org-headline-temporal-schedule
      (headline-id : :string)
      (scheduled-epoch : :fixnum)
      (deadline-epoch : :fixnum)
      (query-valid-time :? :fixnum)
      (discharged? : :boolean)) => :symbol
  (if (or discharged? (not (fixnum? query-valid-time)))
    'active
    (let ((now-inst (agentic-ai-lab-temporal-instant
                     (string-append headline-id ":now")
                     +default-org-bitemporal-clock-domain+
                     query-valid-time
                     "graph-engine:schedule-clock"
                     'observed)))
      (cond
       ((and (fx> deadline-epoch 0)
             (eq? (agentic-ai-lab-temporal-compare
                   (agentic-ai-lab-temporal-instant
                    (string-append headline-id ":deadline")
                    +default-org-bitemporal-clock-domain+
                    deadline-epoch
                    "orgize:deadline"
                    'observed)
                   now-inst)
                  'before))
        'overdue)
       ((and (fx> scheduled-epoch 0)
             (eq? (agentic-ai-lab-temporal-compare
                   now-inst
                   (agentic-ai-lab-temporal-instant
                    (string-append headline-id ":scheduled")
                    +default-org-bitemporal-clock-domain+
                    scheduled-epoch
                    "orgize:scheduled"
                    'observed))
                  'before))
        'deferred)
       (else 'active)))))

;;; ---------------------------------------------------------------------------
;;; 2. Native ISO GQL Progressive Query & AST Slicing Inside `graph-engine`
;;; ---------------------------------------------------------------------------

(.def GraphOrgGqlResult.
  (kind := 'agentic-ai-lab.graph-engine.org-gql-result.v1)
  (action-authorized? := #f))

(def (graph-org-gql-result? v) => :boolean
  (and (object? v)
       (every (lambda (k) (.slot? v k))
              '(kind element-kind gql row-count rows matched-nodes
                element-space-revision action-authorized?))
       (eq? (.ref v 'kind) 'agentic-ai-lab.graph-engine.org-gql-result.v1)
       (string? (.ref v 'gql))
       (exact-integer? (.ref v 'row-count))
       (list? (.ref v 'rows))
       (list? (.ref v 'matched-nodes))
       (eq? (.ref v 'action-authorized?) #f)))

(define-type (GraphOrgGqlResultType @ Type.)
  .element?: graph-org-gql-result?)

(def (build-org-elements-selector
      (element-kind : :string)
      (relation :? :string)
      (where-field :? :string)
      (where-op : :string)
      where-value) => :list
  (let* ((kind-sym (string->symbol (string-downcase (string-trim element-kind))))
         (rel-clause
          (if (and (string? relation) (not (string-empty? (string-trim relation))))
            (let ((r (string-downcase (string-trim relation))))
              (cond
               ((equal? r "depends-on") '((depends-on headline)))
               ((equal? r "evolved-from") '((evolved-from headline)))
               ((equal? r "produces-results") '((produces-results drawer)))
               ((equal? r "child-of-headline") '((child-of headline)))
               ((equal? r "child-of-document") '((child-of document)))
               (else (error "Unsupported Org GQL relation" relation))))
            '()))
         (pred-clause
          (if (and (string? where-field) (not (string-empty? (string-trim where-field))))
            (let ((op (string-downcase (string-trim where-op)))
                  (f (string-trim where-field)))
              (cond
               ((equal? op "exact") (list (list 'property f where-value)))
               ((equal? op "contains") (list (list 'property-contains f where-value)))
               (else (error "Unsupported Org GQL where operator" where-op))))
            '())))
    (cons 'org-elements (cons kind-sym (append rel-clause pred-clause)))))

(def (project-gql-matched-node node source-texts)
  (let* ((sid (opt-ref node 'sourceId ""))
         (bs (opt-ref node 'byteStart 0))
         (be (opt-ref node 'byteEnd 0))
         (txt-pair (assoc sid source-texts))
         (excerpt (if (and txt-pair (string? (cdr txt-pair)) (fx> be bs))
                    (utf8-slice-text (cdr txt-pair) bs be)
                    "")))
    (list (cons 'identity (opt-ref node 'identity ""))
          (cons 'label (symbol->string (opt-ref node 'label 'OrgElement)))
          (cons 'source_id sid)
          (cons 'property_id (opt-ref node 'propertyId (opt-ref node 'headlinePropertyId "")))
          (cons 'title (opt-ref node 'title (opt-ref node 'itemText (opt-ref node 'blockName ""))))
          (cons 'todo_type (opt-ref node 'todoType ""))
          (cons 'tags_csv (opt-ref node 'tagsCsv ""))
          (cons 'byte_start bs)
          (cons 'byte_end be)
          (cons 'raw_excerpt excerpt))))

;;; Compiles & executes a bounded native ISO GQL query directly over an
;;; admitted `AiAgenticContextOrgElementGraph.` inside `graph-engine`.
(def (graph-org-gql-query
      elem-graph
      element-kind: (element-kind : :string := "headline")
      relation: (relation :? :string := #f)
      where-field: (where-field :? :string := #f)
      where-op: (where-op : :string := "exact")
      where-value: (where-value : :t := #f)
      query-id: (query-id : :symbol := 'graph-engine-org-gql)
      bound: (bound : :fixnum := 128))
  (unless (agentic-ai-lab-ai-agentic-context-org-element-graph-shape? elem-graph)
    (error "graph-org-gql-query expects AiAgenticContextOrgElementGraph"))
  (let* ((selector (build-org-elements-selector element-kind relation where-field where-op where-value))
         (sel (agentic-ai-lab-ai-agentic-context-org-elements-select elem-graph selector query-id bound))
         (gql-str (.ref sel 'gql))
         (rows (.ref sel 'rows))
         (nodes (.ref sel 'nodes))
         (source-texts (.ref elem-graph 'source-texts))
         (projected (map (lambda (n) (project-gql-matched-node n source-texts)) nodes))
         (rev (.ref elem-graph 'semantic-revision)))
    (.o (:: @ GraphOrgGqlResult.)
        (element-kind)
        (gql := gql-str)
        (row-count := (length rows))
        (rows)
        (matched-nodes := projected)
        (element-space-revision := rev))))

(def (graph-org-gql-result->wire-alist (res :~ graph-org-gql-result?)) => :list
  (list (cons 'kind (symbol->string (.ref res 'kind)))
        (cons 'element_kind (.ref res 'element-kind))
        (cons 'gql (.ref res 'gql))
        (cons 'row_count (.ref res 'row-count))
        (cons 'rows (.ref res 'rows))
        (cons 'matched_nodes (.ref res 'matched-nodes))
        (cons 'element_space_revision (.ref res 'element-space-revision))
        (cons 'action_authorized #f)))
