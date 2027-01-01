;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Pure Functional Symbolic Graph Jump & Certified SCC=0 Edge Gate
;;; (`modules/ai-agentic-context/funs-org-graph-ops.ss`).
;;;
;;; Reuses the cached `(index, adjacency)` structures from `modules/query/scheme-graph.ss`
;;; (Theorem 32) so bounded multi-hop traversal (`org-graph-hop-reachable`),
;;; acyclicity verification (`org-graph-scc-zero?`), and fail-closed certified
;;; edge admission (`org-graph-add-certified-edge`) touch only reachable
;;; neighborhoods instead of rebuilding full node/edge hash tables on every call.

(import (only-in :clan/poo/object .o .ref .slot? object?)
        (only-in :std/list/list every find filter-map)
        (only-in :tao3k/yuanxu/graph/types
                 yuanxu-graph yuanxu-graph-edge
                 yuanxu-graph-edges yuanxu-graph-edge-from yuanxu-graph-edge-to
                 yuanxu-graph-edge-kind yuanxu-graph-nodes yuanxu-graph-node-id)
        (only-in :tao3k/agentic-ai-lab/modules/query/prototypes
                 AgenticAILabQueryElementSpace.)
        (only-in :tao3k/agentic-ai-lab/modules/query/scheme-graph
                 agentic-ai-lab-query-scheme-graph-compiled-index)
        "types.ss" "prototypes.ss" "funs-scope.ss")

(export agentic-ai-lab-ai-agentic-context-org-graph-hop-reachable
        agentic-ai-lab-ai-agentic-context-org-graph-scc-zero?
        agentic-ai-lab-ai-agentic-context-org-graph-add-certified-edge
        agentic-ai-lab-ai-agentic-context-org-graph-anchor-cache-size)

(def digest agentic-ai-lab-ai-agentic-context-digest)

;; Bounded eq?-keyed `(graph, rev)` -> `:ID:` property anchor lookup cache.
;; Entry: `#(rev by-prop)`
(def *org-graph-prop-anchor-cache* (make-hash-table-eq))
(def +org-graph-prop-anchor-cache-max+ 64)

(def (agentic-ai-lab-ai-agentic-context-org-graph-anchor-cache-size)
  (hash-length *org-graph-prop-anchor-cache*))

(def (org-graph-compiled-index+props elem-graph)
  (let* ((graph (.ref elem-graph 'graph))
         (space (.ref elem-graph 'element-space))
         (rev   (.ref space 'semantic-revision)))
    (let-values (((by-id adj) (agentic-ai-lab-query-scheme-graph-compiled-index space graph)))
      (let* ((hit (hash-get *org-graph-prop-anchor-cache* graph))
             (by-prop
              (if (and hit (equal? (vector-ref hit 0) rev))
                (vector-ref hit 1)
                (let ((bp (make-hash-table)))
                  (hash-for-each
                   (lambda (nid payload)
                     (let ((pid (and (object? payload)
                                     (.slot? payload 'propertyId)
                                     (.ref payload 'propertyId))))
                       (when (and (string? pid) (not (string-empty? pid)) (not (hash-get bp pid)))
                         (hash-put! bp pid nid))))
                   by-id)
                  (when (>= (hash-length *org-graph-prop-anchor-cache*) +org-graph-prop-anchor-cache-max+)
                    (hash-clear! *org-graph-prop-anchor-cache*))
                  (hash-put! *org-graph-prop-anchor-cache* graph (vector rev bp))
                  bp))))
        (values by-id by-prop adj)))))

(def (org-graph-resolve-node-id by-id by-prop ref)
  (and (string? ref)
       (cond
         ((hash-get by-id ref) ref)
         ((hash-get by-prop ref) => values)
         (else #f))))

(def (org-graph-edge-matches-filter? edge allowed-relations)
  (let ((k (yuanxu-graph-edge-kind edge)))
    (cond
      ((or (eq? allowed-relations '*) (null? allowed-relations)) #t)
      ((symbol? allowed-relations) (eq? k allowed-relations))
      ((list? allowed-relations) (and (memq k allowed-relations) #t))
      (else #f))))

;;; Bounded multi-hop symbolic traversal over an `AiAgenticContextOrgElementGraph.`.
;;; Seeds may be either full node identities or Org `:ID:` property anchors.
;;; Complexity: `O(|visited| * deg_avg)` via cached outgoing adjacency (Theorem 32).
(def (agentic-ai-lab-ai-agentic-context-org-graph-hop-reachable
      elem-graph seed-ids (allowed-relations '*) (max-hops 2))
  (unless (and (agentic-ai-lab-ai-agentic-context-org-element-graph-shape? elem-graph)
               (list? seed-ids)
               (exact-integer? max-hops) (>= max-hops 0))
    (error "Invalid Org graph hop traversal inputs"))
  (let-values (((by-id by-prop adj) (org-graph-compiled-index+props elem-graph)))
    (let ((visited (make-hash-table))
          (start-frontier
           (filter-map (lambda (s) (org-graph-resolve-node-id by-id by-prop s))
                       seed-ids)))
      (let loop ((frontier start-frontier) (hop 0))
        (for-each (lambda (id) (hash-put! visited id #t)) frontier)
        (if (or (null? frontier) (>= hop max-hops))
          (list-sort string<? (hash-keys visited))
          (let ((next-f '()))
            (for-each
             (lambda (u)
               (for-each
                (lambda (e)
                  (when (org-graph-edge-matches-filter? e allowed-relations)
                    (let ((v (yuanxu-graph-edge-to e)))
                      (when (and (hash-get by-id v) (not (hash-get visited v)))
                        (hash-put! visited v #t)
                        (set! next-f (cons v next-f))))))
                (or (hash-get adj u) '())))
             frontier)
            (loop next-f (+ hop 1))))))))

;;; Deterministic 3-color DFS acyclicity verifier (`SCC = 0`) over `elem-graph`,
;;; reusing cached outgoing adjacency (zero edge-table rebuild per check).
(def (agentic-ai-lab-ai-agentic-context-org-graph-scc-zero?
      elem-graph (allowed-relations '*))
  (unless (agentic-ai-lab-ai-agentic-context-org-element-graph-shape? elem-graph)
    (error "Expected AiAgenticContextOrgElementGraph for SCC=0 check"))
  (let-values (((by-id _by-prop adj) (org-graph-compiled-index+props elem-graph)))
    (let* ((graph (.ref elem-graph 'graph))
           (nodes (yuanxu-graph-nodes graph))
           (color (make-hash-table))) ;; 0=unvisited, 1=visiting, 2=done
      (letrec ((dfs
                (lambda (u)
                  (hash-put! color u 1)
                  (let loop ((es (or (hash-get adj u) '())))
                    (cond
                      ((null? es)
                       (hash-put! color u 2)
                       #t)
                      (else
                       (let ((e (car es)))
                         (if (not (org-graph-edge-matches-filter? e allowed-relations))
                           (loop (cdr es))
                           (let* ((v (yuanxu-graph-edge-to e))
                                  (c (or (hash-get color v) 0)))
                             (cond
                               ((not (hash-get by-id v)) (loop (cdr es)))
                               ((= c 1) #f)
                               ((= c 2) (loop (cdr es)))
                               ((dfs v) (loop (cdr es)))
                               (else #f)))))))))))
        (every (lambda (n)
                 (let ((id (yuanxu-graph-node-id n)))
                   (or (= (or (hash-get color id) 0) 2)
                       (dfs id))))
               nodes)))))

;;; Pure functional fail-closed certified edge admission on `AiAgenticContextOrgElementGraph.`:
;;; verifies existential endpoints (rejects hallucinated IDs), rejects self-loops
;;; and cycle-introducing edges (`SCC = 0`), and returns an immutable updated graph.
(def (agentic-ai-lab-ai-agentic-context-org-graph-add-certified-edge
      elem-graph from-ref to-ref edge-kind)
  (unless (and (agentic-ai-lab-ai-agentic-context-org-element-graph-shape? elem-graph)
               (string? from-ref) (string? to-ref) (symbol? edge-kind))
    (error "Invalid certified Org graph edge inputs"))
  (let* ((graph (.ref elem-graph 'graph))
         (edges (yuanxu-graph-edges graph))
         (kind 'agentic-ai-lab.ai-agentic-context.org-graph-edge-decision.v1))
    (let-values (((by-id by-prop adj) (org-graph-compiled-index+props elem-graph)))
      (let ((from-id (org-graph-resolve-node-id by-id by-prop from-ref))
            (to-id (org-graph-resolve-node-id by-id by-prop to-ref)))
        (cond
          ((or (not from-id) (not to-id))
           (.o kind admitted?: #f reason: 'hallucinated-node-id-rejected
               from-id to-id edge-kind graph: elem-graph action-authorized?: #f))
          ((equal? from-id to-id)
           (.o kind admitted?: #f reason: 'scc-cycle-rejected
               from-id to-id edge-kind graph: elem-graph action-authorized?: #f))
          ((find (lambda (e)
                   (and (equal? (yuanxu-graph-edge-to e) to-id)
                        (eq? (yuanxu-graph-edge-kind e) edge-kind)))
                 (or (hash-get adj from-id) '()))
           (.o kind admitted?: #t reason: 'edge-already-present
               from-id to-id edge-kind graph: elem-graph action-authorized?: #f))
          (else
           ;; Fail closed if `to-id` already reaches `from-id` (would create a cycle / SCC > 0).
           (let ((reachable-from-to
                  (agentic-ai-lab-ai-agentic-context-org-graph-hop-reachable
                    elem-graph (list to-id) '* (length (yuanxu-graph-nodes graph)))))
             (if (member from-id reachable-from-to)
               (.o kind admitted?: #f reason: 'scc-cycle-rejected
                   from-id to-id edge-kind graph: elem-graph action-authorized?: #f)
               (let* ((new-edges (append edges (list (yuanxu-graph-edge from-id to-id edge-kind))))
                      (id (.ref elem-graph 'identity))
                      (new-graph (yuanxu-graph id (yuanxu-graph-nodes graph) new-edges))
                      (source-digests (.ref elem-graph 'source-digests))
                      (element-identities (.ref elem-graph 'element-identities))
                      (complete? (.ref elem-graph 'complete?))
                      (new-rev (digest (list 'context-org-element-graph.v1 id source-digests
                                             element-identities
                                             (map (lambda (e)
                                                    (list (yuanxu-graph-edge-from e)
                                                          (yuanxu-graph-edge-to e)
                                                          (yuanxu-graph-edge-kind e)))
                                                  new-edges))))
                      (new-space (.o (:: @ AgenticAILabQueryElementSpace.)
                                     identity: id
                                     semantic-revision: new-rev
                                     element-identities
                                     complete?))
                      (updated (.o (:: @ AiAgenticContextOrgElementGraph.)
                                   identity: id
                                   semantic-revision: new-rev
                                   element-space: new-space
                                   graph: new-graph
                                   source-digests
                                   source-texts: (.ref elem-graph 'source-texts)
                                   progressive-rule-bodies: (.ref elem-graph 'progressive-rule-bodies)
                                   element-identities
                                   complete?)))
                 (.o kind admitted?: #t reason: 'edge-admitted
                     from-id to-id edge-kind graph: updated action-authorized?: #f))))))))))
