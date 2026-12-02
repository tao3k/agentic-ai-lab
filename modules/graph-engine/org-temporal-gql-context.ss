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
        (only-in :std/list/list every filter find filter-map)
        (only-in :std/string/misc string-trim)
        (only-in :tao3k/yuanxu/graph/types
                 yuanxu-graph-nodes yuanxu-graph-node-id yuanxu-graph-node-payload)
        (only-in :gerbil-ascent/temporal/lens
                 temporal-lens temporal-source temporal-solve temporal-verify
                 temporal-fork temporal-scope temporal-compare
                 temporal-status temporal-rows temporal-evidence-verdicts)
        (only-in :tao3k/agentic-ai-lab/modules/temporal-causality/objects
                 agentic-ai-lab-temporal-observation
                 agentic-ai-lab-causal-event)
        (only-in :tao3k/agentic-ai-lab/modules/temporal-causality/funs
                 agentic-ai-lab-structural-impact-analyze
                 agentic-ai-lab-causal-event-graph
                 agentic-ai-lab-causal-cut)
        (only-in :tao3k/agentic-ai-lab/modules/temporal-causality/ascent-exchange
                 agentic-ai-lab-ascent-event-binding
                 agentic-ai-lab-ascent-exchange
                 agentic-ai-lab-ascent-exchange-solve
                 agentic-ai-lab-ascent-exchange-verify)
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
        GraphOrgStructuralImpactResult.
        GraphOrgStructuralImpactResultType
        graph-org-structural-impact-result?
        GraphOrgTemporalReplayResult.
        GraphOrgTemporalReplayResultType
        graph-org-temporal-replay-result?
        GraphOrgTemporalForkResult.
        GraphOrgTemporalForkResultType
        graph-org-temporal-fork-result?
        GraphOrgTemporalCompareResult.
        GraphOrgTemporalCompareResultType
        graph-org-temporal-compare-result?
        make-org-bitemporal-axes
        make-org-bitemporal-mutation
        assess-org-bitemporal-cone
        assess-org-headline-temporal-schedule
        graph-org-gql-query
        graph-org-gql-result->wire-alist
        graph-org-structural-impact
        graph-org-structural-impact->wire-alist
        graph-org-temporal-lens-replay
        graph-org-temporal-replay->wire-alist
        graph-org-temporal-what-if-fork
        graph-org-temporal-fork->wire-alist
        graph-org-temporal-compare-generations
        graph-org-temporal-compare->wire-alist)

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

;;; ---------------------------------------------------------------------------
;;; 3. Structural Impact Closure Over Orgize `YuanxuGraph`
;;;    (Reuses `agentic-ai-lab-structural-impact-analyze`, $O(V + E + witness)$)
;;; ---------------------------------------------------------------------------

(.def GraphOrgStructuralImpactResult.
  (kind := 'agentic-ai-lab.graph-engine.org-structural-impact-result.v1)
  (action-authorized? := #f))

(def (graph-org-structural-impact-result? v) => :boolean
  (and (object? v)
       (every (lambda (k) (.slot? v k))
              '(kind status direction selected-relations changed-property-ids
                affected-property-ids trajectories unresolved-edge-count
                action-authorized?))
       (eq? (.ref v 'kind) 'agentic-ai-lab.graph-engine.org-structural-impact-result.v1)
       (symbol? (.ref v 'status))
       (symbol? (.ref v 'direction))
       (list? (.ref v 'affected-property-ids))
       (list? (.ref v 'trajectories))
       (eq? (.ref v 'action-authorized?) #f)))

(define-type (GraphOrgStructuralImpactResultType @ Type.)
  .element?: graph-org-structural-impact-result?)

;;; Computes output-sensitive minimal structural impact closure + witness
;;; trajectories over an admitted Org `YuanxuGraph` (`DEPENDS_ON` / `:AFTER:` /
;;; `PARENT_OF` / `EVOLVED_FROM`).
(def (graph-org-structural-impact
      elem-graph
      (changed-ids : :list)
      relations: (relations : :list := '(DEPENDS_ON PARENT_OF EVOLVED_FROM))
      direction: (direction : :symbol := 'dependents))
  (unless (agentic-ai-lab-ai-agentic-context-org-element-graph-shape? elem-graph)
    (error "graph-org-structural-impact expects AiAgenticContextOrgElementGraph"))
  (unless (and (pair? changed-ids) (every string? changed-ids))
    (error "graph-org-structural-impact requires non-empty changed-ids string list"))
  (let* ((ygraph (.ref elem-graph 'graph))
         (qid->pid (make-hash-table))
         (pid->qid (make-hash-table))
         (qid->title (make-hash-table)))
    (for-each
     (lambda (n)
       (let* ((qid (yuanxu-graph-node-id n))
              (p (yuanxu-graph-node-payload n))
              (pid (string-trim (opt-ref p 'propertyId "")))
              (ttl (string-trim (opt-ref p 'title ""))))
         (hash-put! qid->title qid ttl)
         (unless (string-empty? pid)
           (hash-put! qid->pid qid pid)
           (unless (hash-get pid->qid pid)
             (hash-put! pid->qid pid qid)))
         (unless (string-empty? ttl)
           (unless (hash-get pid->qid ttl)
             (hash-put! pid->qid ttl qid)))))
     (yuanxu-graph-nodes ygraph))
    (let* ((changed-qids
            (map (lambda (cid)
                   (or (hash-get pid->qid cid)
                       (and (hash-get qid->title cid) cid)
                       (error "Unknown Org headline anchor for structural impact" cid)))
                 changed-ids))
           (receipt (agentic-ai-lab-structural-impact-analyze
                     ygraph changed-qids relations direction (.ref elem-graph 'complete?)))
           (label-for (lambda (qid) (or (hash-get qid->pid qid) qid)))
           (affected-pids (map label-for (.ref receipt 'affected-node-ids)))
           (traj-wire
            (map (lambda (w)
                   (list (cons 'target_property_id (label-for (.ref w 'target-node-id)))
                         (cons 'target_title (or (hash-get qid->title (.ref w 'target-node-id)) ""))
                         (cons 'node_path (map label-for (.ref w 'node-path)))
                         (cons 'relation_path (map symbol->string (.ref w 'relation-path)))))
                 (.ref receipt 'relation-trajectories))))
      (.o (:: @ GraphOrgStructuralImpactResult.)
          (status := (.ref receipt 'status))
          (direction)
          (selected-relations := relations)
          (changed-property-ids := (map label-for changed-qids))
          (affected-property-ids := affected-pids)
          (trajectories := traj-wire)
          (unresolved-edge-count := (length (.ref receipt 'unresolved-edges)))))))

(def (graph-org-structural-impact->wire-alist (res :~ graph-org-structural-impact-result?)) => :list
  (list (cons 'kind (symbol->string (.ref res 'kind)))
        (cons 'status (symbol->string (.ref res 'status)))
        (cons 'direction (symbol->string (.ref res 'direction)))
        (cons 'selected_relations (map symbol->string (.ref res 'selected-relations)))
        (cons 'changed_property_ids (.ref res 'changed-property-ids))
        (cons 'affected_property_ids (.ref res 'affected-property-ids))
        (cons 'trajectories (.ref res 'trajectories))
        (cons 'unresolved_edge_count (.ref res 'unresolved-edge-count))
        (cons 'action_authorized #f)))

;;; ---------------------------------------------------------------------------
;;; 4. Real `:gerbil-ascent/temporal/lens` Time-Travel Causal Replay
;;;    (Reuses `modules/temporal-causality/ascent-exchange.ss`, Lean 4 Slice 74)
;;; ---------------------------------------------------------------------------

(.def GraphOrgTemporalReplayResult.
  (kind := 'agentic-ai-lab.graph-engine.org-temporal-replay-result.v1)
  (action-authorized? := #f))

(def (graph-org-temporal-replay-result? v) => :boolean
  (and (object? v)
       (every (lambda (k) (.slot? v k))
              '(kind entry-path root-event-id start-valid-time end-valid-time
                as-of-knowledge-time horizon closed? status verification
                reachable-rows evidence-verdicts cut-complete? event-count
                action-authorized?))
       (eq? (.ref v 'kind) 'agentic-ai-lab.graph-engine.org-temporal-replay-result.v1)
       (symbol? (.ref v 'status))
       (symbol? (.ref v 'verification))
       (list? (.ref v 'reachable-rows))
       (eq? (.ref v 'action-authorized?) #f)))

(define-type (GraphOrgTemporalReplayResultType @ Type.)
  .element?: graph-org-temporal-replay-result?)

(def (causal-log-field rec (key : :symbol) default)
  (cond
   ((object? rec) (if (.slot? rec key) (.ref rec key) default))
   ((list? rec)
    (let ((pr (assq key rec)))
      (if pr (cdr pr) default)))
   (else default)))

;;; Replays a durable Org causal event log through real
;;; `agentic-ai-lab-causal-event-graph`, `agentic-ai-lab-causal-cut`,
;;; `agentic-ai-lab-ascent-exchange`, `agentic-ai-lab-ascent-exchange-solve`,
;;; and `agentic-ai-lab-ascent-exchange-verify` (`:gerbil-ascent/temporal/lens`).
(def (graph-org-temporal-lens-replay
      (entry-path : :string)
      (causal-event-records : :list)
      (root-event-id : :string)
      (start-valid-time : :fixnum)
      (end-valid-time : :fixnum)
      (as-of-knowledge-time : :fixnum)
      horizon: (horizon : :fixnum := 16)
      closed?: (closed? : :boolean := #t)
      generation: (generation : :fixnum := 1))
  (unless (pair? causal-event-records)
    (error "graph-org-temporal-lens-replay requires non-empty causal event log" entry-path))
  (let* ((ordered
          (list-sort
           (lambda (a b)
             (fx< (causal-log-field a 'logical-position 0)
                  (causal-log-field b 'logical-position 0)))
           causal-event-records))
         (valid-dom "org.temporal-lens.valid-time.v1")
         (know-dom "org.temporal-lens.knowledge-time.v1")
         (sym->eid (make-hash-table))
         (seen-eids (make-hash-table))
         (causal-events-rev '())
         (bindings-rev '())
         (max-pos 0))
    (let loop ((rest ordered) (idx 0))
      (unless (null? rest)
        (let* ((rec (car rest))
               (eid (causal-log-field rec 'event-id ""))
               (pos (causal-log-field rec 'logical-position idx))
               (vt (causal-log-field rec 'valid-time 0))
               (kt (causal-log-field rec 'knowledge-time 0))
               (payload-id (causal-log-field rec 'payload-id (string-append eid ":payload")))
               (raw-parents (causal-log-field rec 'parent-ids '()))
               (valid-parents (filter (lambda (p) (and (hash-get seen-eids p) #t)) raw-parents))
               (rsym (string->symbol (string-append "ev" (number->string idx))))
               (obs (agentic-ai-lab-temporal-observation
                     (string-append eid ":logical") 'logical-version pos "graph-engine:wal"))
               (cev (agentic-ai-lab-causal-event
                     eid entry-path 'observed obs payload-id valid-parents 'observed #t))
               (v-inst (agentic-ai-lab-temporal-instant
                        (string-append eid ":vt") valid-dom vt "graph-engine:wal" 'observed))
               (k-inst (agentic-ai-lab-temporal-instant
                        (string-append eid ":kt") know-dom kt "graph-engine:wal" 'observed))
               (bnd (agentic-ai-lab-ascent-event-binding eid rsym v-inst k-inst)))
          (hash-put! seen-eids eid #t)
          (hash-put! sym->eid rsym eid)
          (when (fx> pos max-pos) (set! max-pos pos))
          (set! causal-events-rev (cons cev causal-events-rev))
          (set! bindings-rev (cons bnd bindings-rev))
          (loop (cdr rest) (fx+ idx 1)))))
    (let* ((c-events (reverse causal-events-rev))
           (bindings (reverse bindings-rev))
           (c-graph (agentic-ai-lab-causal-event-graph entry-path c-events))
           (c-cut (agentic-ai-lab-causal-cut c-graph max-pos))
           (eff-horizon (if (fx< horizon 1) 1 horizon))
           (ex (agentic-ai-lab-ascent-exchange
                c-graph c-cut bindings 'graph-engine-org-wal generation 'org-temporal-clock
                valid-dom know-dom 'org-wal-cut
                start-valid-time end-valid-time as-of-knowledge-time eff-horizon closed?))
           (answer (agentic-ai-lab-ascent-exchange-solve ex root-event-id))
           (verdict (agentic-ai-lab-ascent-exchange-verify ex root-event-id answer))
           (raw-rows (temporal-rows answer))
           (mapped-rows
            (map (lambda (pair)
                   (map (lambda (s) (or (hash-get sym->eid s) (symbol->string s))) pair))
                 raw-rows)))
      (.o (:: @ GraphOrgTemporalReplayResult.)
          (entry-path)
          (root-event-id)
          (start-valid-time)
          (end-valid-time)
          (as-of-knowledge-time)
          (horizon := eff-horizon)
          (closed?)
          (status := (temporal-status answer))
          (verification := verdict)
          (reachable-rows := mapped-rows)
          (evidence-verdicts := (temporal-evidence-verdicts answer))
          (cut-complete? := (.ref c-cut 'complete?))
          (event-count := (length c-events))))))

(def (graph-org-temporal-replay->wire-alist (res :~ graph-org-temporal-replay-result?)) => :list
  (list (cons 'kind (symbol->string (.ref res 'kind)))
        (cons 'entry_path (.ref res 'entry-path))
        (cons 'root_event_id (.ref res 'root-event-id))
        (cons 'start_valid_time (.ref res 'start-valid-time))
        (cons 'end_valid_time (.ref res 'end-valid-time))
        (cons 'as_of_knowledge_time (.ref res 'as-of-knowledge-time))
        (cons 'horizon (.ref res 'horizon))
        (cons 'closed (.ref res 'closed?))
        (cons 'status (symbol->string (.ref res 'status)))
        (cons 'verification (symbol->string (.ref res 'verification)))
        (cons 'reachable_rows (.ref res 'reachable-rows))
        (cons 'evidence_verdicts (map symbol->string (.ref res 'evidence-verdicts)))
        (cons 'cut_complete (.ref res 'cut-complete?))
        (cons 'event_count (.ref res 'event-count))
        (cons 'action_authorized #f)))

;;; ---------------------------------------------------------------------------
;;; 5. Real `:gerbil-ascent/temporal/lens` Counterfactual `temporal-fork` &
;;;    Verified Generation `temporal-compare` (Lean 4 Slice 75 / Stage 16)
;;; ---------------------------------------------------------------------------

(.def GraphOrgTemporalForkResult.
  (kind := 'agentic-ai-lab.graph-engine.org-temporal-fork-result.v1)
  (action-authorized? := #f))

(def (graph-org-temporal-fork-result? v) => :boolean
  (and (object? v)
       (every (lambda (k) (.slot? v k))
              '(kind entry-path fork-name root-event-id scope-kind
                base-status forked-status forked-verification
                base-reachable-rows forked-reachable-rows
                added-rows removed-rows base-event-count forked-event-count
                action-authorized?))
       (eq? (.ref v 'kind) 'agentic-ai-lab.graph-engine.org-temporal-fork-result.v1)
       (symbol? (.ref v 'forked-status))
       (symbol? (.ref v 'forked-verification))
       (eq? (.ref v 'action-authorized?) #f)))

(define-type (GraphOrgTemporalForkResultType @ Type.)
  .element?: graph-org-temporal-fork-result?)

(.def GraphOrgTemporalCompareResult.
  (kind := 'agentic-ai-lab.graph-engine.org-temporal-compare-result.v1)
  (action-authorized? := #f))

(def (graph-org-temporal-compare-result? v) => :boolean
  (and (object? v)
       (every (lambda (k) (.slot? v k))
              '(kind entry-path root-event-id before-generation after-generation
                before-event-count after-event-count
                before-status after-status added-rows removed-rows
                action-authorized?))
       (eq? (.ref v 'kind) 'agentic-ai-lab.graph-engine.org-temporal-compare-result.v1)
       (list? (.ref v 'added-rows))
       (list? (.ref v 'removed-rows))
       (eq? (.ref v 'action-authorized?) #f)))

(define-type (GraphOrgTemporalCompareResultType @ Type.)
  .element?: graph-org-temporal-compare-result?)

(def (take-prefix (xs : :list) (n : :fixnum)) => :list
  (let loop ((rest xs) (k n) (acc '()))
    (if (or (null? rest) (fx<= k 0))
      (reverse acc)
      (loop (cdr rest) (fx- k 1) (cons (car rest) acc)))))

;;; Builds a detached `(values lens source sym->eid eid->sym)` bundle over an
;;; ordered list of causal event records for real `temporal-fork` / `temporal-compare`.
(def (build-temporal-lens-bundle
      (ordered-records : :list)
      (source-sym : :symbol)
      (cut-sym : :symbol)
      (generation : :fixnum)
      (clock : :symbol)
      (start-vt : :fixnum)
      (end-vt : :fixnum)
      (as-of-kt : :fixnum)
      (horizon : :fixnum)
      (closed? : :boolean))
  (let ((sym->eid (make-hash-table))
        (eid->sym (make-hash-table))
        (rows-rev '())
        (parents-rev '())
        (members-rev '()))
    (let loop ((rest ordered-records) (idx 0))
      (unless (null? rest)
        (let* ((rec (car rest))
               (eid (causal-log-field rec 'event-id ""))
               (vt (causal-log-field rec 'valid-time 0))
               (kt (causal-log-field rec 'knowledge-time 0))
               (raw-parents (causal-log-field rec 'parent-ids '()))
               (rsym (string->symbol (string-append "ev" (number->string idx)))))
          (hash-put! sym->eid rsym eid)
          (hash-put! eid->sym eid rsym)
          (set! rows-rev (cons (list rsym vt kt) rows-rev))
          (set! members-rev (cons rsym members-rev))
          (for-each
           (lambda (p-eid)
             (let ((p-sym (hash-get eid->sym p-eid)))
               (when p-sym
                 (set! parents-rev (cons (list p-sym rsym) parents-rev)))))
           raw-parents)
          (loop (cdr rest) (fx+ idx 1)))))
    (let* ((eff-horizon (if (fx< horizon 1) 1 horizon))
           (lens (temporal-lens generation clock start-vt end-vt as-of-kt
                                cut-sym (reverse members-rev) eff-horizon closed?))
           (src (temporal-source source-sym generation clock
                                 (reverse rows-rev) (reverse parents-rev))))
      (values lens src sym->eid eid->sym))))

(def (map-temporal-rows-to-eids (raw-rows : :list) (sym->eid :~ hash-table?)) => :list
  (map (lambda (pair)
         (map (lambda (s) (or (hash-get sym->eid s) (symbol->string s))) pair))
       raw-rows))

;;; Runs a strictly isolated counterfactual what-if fork via real
;;; `:gerbil-ascent/temporal/lens` `temporal-fork` (Lean 4 Slice 75):
;;; base WAL and `.org` files remain 100% immutable and `scope = 'hypothetical`.
(def (graph-org-temporal-what-if-fork
      (entry-path : :string)
      (base-causal-events : :list)
      (hypothetical-events : :list)
      (fork-name : :string)
      (root-event-id : :string)
      (start-valid-time : :fixnum)
      (end-valid-time : :fixnum)
      (as-of-knowledge-time : :fixnum)
      horizon: (horizon : :fixnum := 16)
      closed?: (closed? : :boolean := #t)
      generation: (generation : :fixnum := 1))
  (unless (and (pair? base-causal-events) (not (string-empty? (string-trim fork-name))))
    (error "graph-org-temporal-what-if-fork requires non-empty base events and fork-name" entry-path))
  (let* ((ordered-base
          (list-sort (lambda (a b)
                       (fx< (causal-log-field a 'logical-position 0)
                            (causal-log-field b 'logical-position 0)))
                     base-causal-events))
         (base-len (length ordered-base))
         (normalized-hyp
          (let loop ((rest hypothetical-events) (pos base-len) (acc '()))
            (if (null? rest)
              (reverse acc)
              (let ((rec (car rest)))
                (loop (cdr rest)
                      (fx+ pos 1)
                      (cons (list (cons 'event-id (causal-log-field rec 'event-id
                                                                    (string-append "hyp:" fork-name ":" (number->string pos))))
                                  (cons 'logical-position pos)
                                  (cons 'valid-time (causal-log-field rec 'valid-time 0))
                                  (cons 'knowledge-time (causal-log-field rec 'knowledge-time 0))
                                  (cons 'parent-ids (causal-log-field rec 'parent-ids '())))
                            acc))))))
         (combined (append ordered-base normalized-hyp))
         (clock 'org-temporal-clock)
         (hyp-src-sym (string->symbol (string-append "org-wal-fork-src-" fork-name)))
         (hyp-cut-sym (string->symbol (string-append "org-wal-fork-cut-" fork-name))))
    (let-values (((base-lens base-src base-sym->eid base-eid->sym)
                  (build-temporal-lens-bundle
                   ordered-base 'org-wal-base 'org-wal-base-cut generation clock
                   start-valid-time end-valid-time as-of-knowledge-time horizon closed?))
                 ((hyp-lens hyp-src hyp-sym->eid _hyp-eid->sym)
                  (build-temporal-lens-bundle
                   combined hyp-src-sym hyp-cut-sym generation clock
                   start-valid-time end-valid-time as-of-knowledge-time horizon closed?)))
      (let* ((root-sym (or (hash-get base-eid->sym root-event-id)
                           (error "Unknown root event for temporal-fork" root-event-id)))
             (base-ans (temporal-solve base-lens base-src root-sym))
             (forked-ans (temporal-fork base-ans hyp-lens hyp-src))
             (fork-verdict (temporal-verify hyp-lens hyp-src root-sym forked-ans))
             (scope-val (temporal-scope forked-ans))
             (scope-kind (if (pair? scope-val) (car scope-val) 'unknown))
             (base-rows (map-temporal-rows-to-eids (temporal-rows base-ans) base-sym->eid))
             (fork-rows (map-temporal-rows-to-eids (temporal-rows forked-ans) hyp-sym->eid))
             (added (filter (lambda (r) (not (member r base-rows))) fork-rows))
             (removed (filter (lambda (r) (not (member r fork-rows))) base-rows)))
        (.o (:: @ GraphOrgTemporalForkResult.)
            (entry-path)
            (fork-name)
            (root-event-id)
            (scope-kind)
            (base-status := (temporal-status base-ans))
            (forked-status := (temporal-status forked-ans))
            (forked-verification := fork-verdict)
            (base-reachable-rows := base-rows)
            (forked-reachable-rows := fork-rows)
            (added-rows := added)
            (removed-rows := removed)
            (base-event-count := base-len)
            (forked-event-count := (length combined)))))))

(def (graph-org-temporal-fork->wire-alist (res :~ graph-org-temporal-fork-result?)) => :list
  (list (cons 'kind (symbol->string (.ref res 'kind)))
        (cons 'entry_path (.ref res 'entry-path))
        (cons 'fork_name (.ref res 'fork-name))
        (cons 'root_event_id (.ref res 'root-event-id))
        (cons 'scope_kind (symbol->string (.ref res 'scope-kind)))
        (cons 'base_status (symbol->string (.ref res 'base-status)))
        (cons 'forked_status (symbol->string (.ref res 'forked-status)))
        (cons 'forked_verification (symbol->string (.ref res 'forked-verification)))
        (cons 'base_reachable_rows (.ref res 'base-reachable-rows))
        (cons 'forked_reachable_rows (.ref res 'forked-reachable-rows))
        (cons 'added_rows (.ref res 'added-rows))
        (cons 'removed_rows (.ref res 'removed-rows))
        (cons 'base_event_count (.ref res 'base-event-count))
        (cons 'forked_event_count (.ref res 'forked-event-count))
        (cons 'action_authorized #f)))

;;; Compares two complete verified generations (`before-event-count < after-event-count`)
;;; of the same causal event log via real `:gerbil-ascent/temporal/lens` `temporal-compare`
;;; (Lean 4 Slice 75 / Stage 16).
(def (graph-org-temporal-compare-generations
      (entry-path : :string)
      (causal-event-records : :list)
      (root-event-id : :string)
      (before-event-count : :fixnum)
      (after-event-count : :fixnum)
      (start-valid-time : :fixnum)
      (end-valid-time : :fixnum)
      (as-of-knowledge-time : :fixnum)
      horizon: (horizon : :fixnum := 16)
      closed?: (closed? : :boolean := #t))
  (let* ((ordered
          (list-sort (lambda (a b)
                       (fx< (causal-log-field a 'logical-position 0)
                            (causal-log-field b 'logical-position 0)))
                     causal-event-records))
         (total (length ordered)))
    (unless (and (fx>= before-event-count 1)
                 (fx< before-event-count after-event-count)
                 (fx<= after-event-count total))
      (error "Invalid generation prefix counts for temporal-compare"
             before-event-count after-event-count total))
    (let* ((prefix-a (take-prefix ordered before-event-count))
           (prefix-b (take-prefix ordered after-event-count))
           (clock 'org-temporal-clock))
      (let-values (((lens-a src-a _sym-a eid->sym-a)
                    (build-temporal-lens-bundle
                     prefix-a 'org-wal-stream 'org-wal-cut-g1 1 clock
                     start-valid-time end-valid-time as-of-knowledge-time horizon closed?))
                   ((lens-b src-b sym->eid-b _eid->sym-b)
                    (build-temporal-lens-bundle
                     prefix-b 'org-wal-stream 'org-wal-cut-g2 2 clock
                     start-valid-time end-valid-time as-of-knowledge-time horizon closed?)))
        (let* ((root-sym (or (hash-get eid->sym-a root-event-id)
                             (error "Unknown root event in before-generation for temporal-compare" root-event-id)))
               (ans-a (temporal-solve lens-a src-a root-sym))
               (ans-b (temporal-solve lens-b src-b root-sym))
               (delta (temporal-compare ans-a ans-b))
               (added (map-temporal-rows-to-eids (car delta) sym->eid-b))
               (removed (map-temporal-rows-to-eids (cadr delta) sym->eid-b)))
          (.o (:: @ GraphOrgTemporalCompareResult.)
              (entry-path)
              (root-event-id)
              (before-generation := 1)
              (after-generation := 2)
              (before-event-count)
              (after-event-count)
              (before-status := (temporal-status ans-a))
              (after-status := (temporal-status ans-b))
              (added-rows := added)
              (removed-rows := removed)))))))

(def (graph-org-temporal-compare->wire-alist (res :~ graph-org-temporal-compare-result?)) => :list
  (list (cons 'kind (symbol->string (.ref res 'kind)))
        (cons 'entry_path (.ref res 'entry-path))
        (cons 'root_event_id (.ref res 'root-event-id))
        (cons 'before_generation (.ref res 'before-generation))
        (cons 'after_generation (.ref res 'after-generation))
        (cons 'before_event_count (.ref res 'before-event-count))
        (cons 'after_event_count (.ref res 'after-event-count))
        (cons 'before_status (symbol->string (.ref res 'before-status)))
        (cons 'after_status (symbol->string (.ref res 'after-status)))
        (cons 'added_rows (.ref res 'added-rows))
        (cons 'removed_rows (.ref res 'removed-rows))
        (cons 'action_authorized #f)))
