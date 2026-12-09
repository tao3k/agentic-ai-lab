;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; First-Class POO + L1 JSON Org Context Extension Layer DAG
;;; (`modules/ai-agentic-context/org-contract/layers.ss`).
;;;
;;; Replaces the legacy Org-text file-path importer (`:IMPORT_ORG:`,
;;; `:CONTRACT_FILE:`, `#+INCLUDE:`) with native POO DAG composition + L1 JSON
;;; extension layers:
;;;   - `OrgContextLayer.` models each layer (document or policy) with explicit
;;;     `extends` parent layers (forming a native POO DAG) and POO/JSON `rules`.
;;;   - `org-context-layer<-json` / `org-context-layer-from-json-string` decode
;;;     L1 JSON extension layers (including diamond DAGs via named `"layers"`).
;;;   - `resolve-org-context-layers` linearizes the DAG topologically (fail-closed
;;;     on cycles, depth/layer bounds, or cross-layer duplicate `:ID:`s), scans
;;;     each `.org` source once via `org-scan-projection-document` (caching
;;;     `prescanned-docs` to eliminate downstream double-parsing), and evaluates
;;;     converged inline `#+BEGIN_SRC scheme :org-contract` + inherited POO/JSON
;;;     rules via `inline-rules.ss`.
;;;
;;; INVARIANT: 100% PURE functional / POO — ZERO filesystem I/O, ZERO `eval`,
;;; ZERO `:orgize/.../org-elements/*`, ZERO `:orgize/.../org-contract/*`.

(import (only-in :clan/poo/object .def .o .ref .slot? object?)
        (only-in :clan/poo/type Type. define-type)
        (only-in :std/encoding/json
                 string->json
                 make-JSONReadOptions
                 current-json-read-options)
        (only-in :std/list/list any every filter filter-map find)
        (only-in :tao3k/agentic-ai-lab/modules/query/semantic/org-native-projection-scan
                 org-scan-projection-document)
        (only-in :tao3k/agentic-ai-lab/modules/ai-agentic-context/funs-scope
                 agentic-ai-lab-ai-agentic-context-digest)
        "paths.ss"
        "elements.ss"
        "inline-rules.ss")

(export OrgContextLayer.
        OrgContextLayerType
        org-context-layer?
        OrgContextLayerGraph.
        OrgContextLayerGraphType
        org-context-layer-graph?
        make-org-context-layer
        extend-org-context-layer
        org-context-layer<-json
        org-context-layer-from-json-string
        resolve-org-context-layers
        (import: "paths.ss")
        (import: "inline-rules.ss"))

(def digest agentic-ai-lab-ai-agentic-context-digest)

;; ---------------------------------------------------------------------------
;; POO Prototypes & Constructors
;; ---------------------------------------------------------------------------

(.def OrgContextLayer.
  (kind := 'agentic-ai-lab.ai-agentic-context.org-context-layer.v1)
  (role := 'document)
  (source-path := #f)
  (source-text := #f)
  (extends := '())
  (rules := '())
  (action-authorized? := #f))

(def (org-context-layer? v) => :boolean
  (if (and (object? v)
           (.slot? v 'kind)
           (eq? (.ref v 'kind) 'agentic-ai-lab.ai-agentic-context.org-context-layer.v1)
           (.slot? v 'layer-id) (string? (.ref v 'layer-id))
           (not (string-empty? (.ref v 'layer-id)))
           (.slot? v 'role) (memq (.ref v 'role) '(document policy))
           (.slot? v 'source-path) (or (not (.ref v 'source-path)) (string? (.ref v 'source-path)))
           (.slot? v 'source-text) (or (not (.ref v 'source-text)) (string? (.ref v 'source-text)))
           (.slot? v 'extends) (list? (.ref v 'extends))
           (.slot? v 'rules) (list? (.ref v 'rules))
           (.slot? v 'action-authorized?) (eq? (.ref v 'action-authorized?) #f))
    #t #f))

(define-type (OrgContextLayerType @ Type.)
  .element?: org-context-layer?)

(.def OrgContextLayerGraph.
  (kind := 'agentic-ai-lab.ai-agentic-context.org-context-layer-graph.v1)
  (action-authorized? := #f))

(def (org-context-layer-graph? v) => :boolean
  (if (and (object? v)
           (every (lambda (k) (.slot? v k))
                  '(kind entry-layer-id entry-path ordered-layers ordered-paths
                    ordered-file-digests ordered-cuts layer-edges prescanned-docs
                    rule-evaluations contract-advisories contracts-passed? layer-digest
                    action-authorized?))
           (eq? (.ref v 'kind) 'agentic-ai-lab.ai-agentic-context.org-context-layer-graph.v1)
           (string? (.ref v 'entry-layer-id))
           (string? (.ref v 'entry-path))
           (list? (.ref v 'ordered-layers))
           (list? (.ref v 'ordered-paths))
           (list? (.ref v 'ordered-file-digests))
           (list? (.ref v 'ordered-cuts))
           (list? (.ref v 'layer-edges))
           (hash-table? (.ref v 'prescanned-docs))
           (list? (.ref v 'rule-evaluations))
           (list? (.ref v 'contract-advisories))
           (boolean? (.ref v 'contracts-passed?))
           (string? (.ref v 'layer-digest))
           (eq? (.ref v 'action-authorized?) #f))
    #t #f))

(define-type (OrgContextLayerGraphType @ Type.)
  .element?: org-context-layer-graph?)

;;; First-class POO constructor for an `OrgContextLayer.` node in the DAG.
(def (make-org-context-layer
      (layer-id : :string)
      role: (role : :symbol := 'document)
      source-path: (source-path #f)
      source-text: (source-text #f)
      extends: (extends : :list := '())
      rules: (rules : :list := '()))
  (unless (not (string-empty? layer-id))
    (error "OrgContextLayer requires non-empty layer-id" layer-id))
  (unless (memq role '(document policy))
    (error "OrgContextLayer role must be 'document or 'policy" layer-id role))
  (let ((norm-path (and source-path (normalize-confined-org-path "" source-path))))
    (when (and (eq? role 'document) (not norm-path))
      (error "Document OrgContextLayer requires a confined source-path" layer-id))
    (unless (every org-context-layer? extends)
      (error "OrgContextLayer extends must contain only OrgContextLayer. objects" layer-id))
    (.o (:: @ OrgContextLayer.)
        (layer-id)
        (role)
        (source-path := norm-path)
        (source-text)
        (extends)
        (rules))))

;;; POO prototype extension helper: derives a child `OrgContextLayer.` extending
;;; `base-layer` (plus any additional parent layers) with optional overrides and
;;; additive POO/JSON rules.
(def (extend-org-context-layer
      (base-layer :~ org-context-layer?)
      (layer-id : :string)
      role: (role : :symbol := 'document)
      source-path: (source-path #f)
      source-text: (source-text #f)
      extra-extends: (extra-extends : :list := '())
      rules: (rules : :list := '()))
  (make-org-context-layer
   layer-id
   role: role
   source-path: source-path
   source-text: source-text
   extends: (cons base-layer extra-extends)
   rules: rules))

;; ---------------------------------------------------------------------------
;; L1 JSON Extension Layer Decoder (supports inline trees & named diamond DAGs)
;; ---------------------------------------------------------------------------

(def (jget ht (key : :string) (default #f))
  (if (and (hash-table? ht) (hash-key? ht key))
    (hash-get ht key)
    default))

(def (parse-layer-role raw)
  (cond
    ((not raw) 'document)
    ((and (string? raw) (string-ci=? raw "document")) 'document)
    ((and (string? raw) (string-ci=? raw "policy")) 'policy)
    (else (error "Invalid L1 JSON OrgContextLayer role (expected document or policy)" raw))))

(def (decode-json-layer-rules (layer-id : :string) raw-rules)
  (cond
    ((not raw-rules) '())
    ((list? raw-rules)
     (map (lambda (r)
            (unless (hash-table? r)
              (error "L1 JSON layer rule entry must be a JSON object" layer-id r))
            (if (or (hash-key? r "rules") (hash-key? r "contract_id") (hash-key? r "scope"))
              (org-contract-definition<-json r layer-id)
              (let ((rule (org-contract-rule<-json r layer-id)))
                (make-org-contract-definition
                 (or (jget r "id") layer-id)
                 (list rule)
                 scope: 'document
                 origin: 'json-layer
                 rule-digest: (digest (list 'json-layer-rule.v1 layer-id r))))))
          raw-rules))
    (else (error "L1 JSON layer `rules` must be a JSON array" layer-id raw-rules))))

;;; Decodes an L1 JSON hash-table into a first-class POO `OrgContextLayer.` DAG.
;;; Supports:
;;;   - Single/nested layer object: `{"layer_id": ..., "source_path": ..., "extends": [...], "rules": [...]}`
;;;   - Named diamond DAG manifest: `{"entry": "<id>", "layers": {"<id>": {...}, ...}}`
(def (org-context-layer<-json jspec (base-path : :string := ""))
  (unless (hash-table? jspec)
    (error "org-context-layer<-json expects a JSON object hash-table" jspec))
  (let ((registry (jget jspec "layers"))
        (entry-name (jget jspec "entry"))
        (built (make-hash-table))
        (visiting (make-hash-table)))
    (def (decode-node obj)
      (unless (hash-table? obj)
        (error "L1 JSON layer specification must be an object" obj))
      (let* ((lid (or (jget obj "layer_id") (jget obj "id")))
             (role (parse-layer-role (jget obj "role")))
             (raw-sp (jget obj "source_path"))
             (norm-sp (and (string? raw-sp) (normalize-confined-org-path base-path raw-sp)))
             (stext (jget obj "source_text"))
             (raw-ext (or (jget obj "extends") '()))
             (rules (decode-json-layer-rules (or lid "json-layer") (jget obj "rules"))))
        (unless (and (string? lid) (not (string-empty? lid)))
          (error "L1 JSON OrgContextLayer missing non-empty `layer_id`" obj))
        (unless (or (not stext) (string? stext))
          (error "L1 JSON OrgContextLayer `source_text` must be string" lid))
        (unless (list? raw-ext)
          (error "L1 JSON OrgContextLayer `extends` must be an array" lid))
        (let ((parents (map decode-parent raw-ext)))
          (make-org-context-layer
           lid
           role: role
           source-path: norm-sp
           source-text: stext
           extends: parents
           rules: rules))))
    (def (decode-named name)
      (unless (and (hash-table? registry) (hash-key? registry name))
        (error "Unknown named layer in L1 JSON `extends`" name))
      (when (hash-key? visiting name)
        (error "Cycle detected in L1 JSON OrgContextLayer DAG" name))
      (or (hash-get built name)
          (begin
            (hash-put! visiting name #t)
            (let* ((raw (hash-get registry name))
                   (node-obj (if (and (hash-table? raw) (not (hash-key? raw "layer_id")) (not (hash-key? raw "id")))
                               (let ((cp (hash-copy raw)))
                                 (hash-put! cp "layer_id" name)
                                 cp)
                               raw))
                   (layer (decode-node node-obj)))
              (hash-remove! visiting name)
              (hash-put! built name layer)
              layer))))
    (def (decode-parent p)
      (cond
        ((string? p) (decode-named p))
        ((hash-table? p) (decode-node p))
        (else (error "Invalid entry in L1 JSON OrgContextLayer `extends`" p))))
    (cond
      ((and (string? entry-name) (hash-table? registry))
       (decode-named entry-name))
      (else
       (decode-node jspec)))))

(def (org-context-layer-from-json-string (json-str : :string) (base-dir : :string := ""))
  (let ((parsed (parameterize ((current-json-read-options (make-JSONReadOptions object-as-hash: #t)))
                  (string->json json-str))))
    (org-context-layer<-json parsed base-dir)))

;; ---------------------------------------------------------------------------
;; Pure POO DAG Topological Linearization, Single-Pass Scan & Rule Evaluation
;; ---------------------------------------------------------------------------

(def (coerce-entry-layer entry-spec)
  (cond
    ((org-context-layer? entry-spec) entry-spec)
    ((hash-table? entry-spec) (org-context-layer<-json entry-spec))
    ((string? entry-spec)
     (let ((norm (normalize-confined-org-path "" entry-spec)))
       (make-org-context-layer norm role: 'document source-path: norm)))
    (else
     (error "resolve-org-context-layers expects OrgContextLayer., L1 JSON hash-table, or confined .org path"
            entry-spec))))

(def (layer-resolve-source layer read-source-fn)
  (let ((sp (.ref layer 'source-path))
        (st (.ref layer 'source-text)))
    (cond
      ((string? st) st)
      ((and (string? sp) (procedure? read-source-fn))
       (let ((txt (read-source-fn sp)))
         (unless (string? txt)
           (error "Source resolver did not return Org string for layer" (.ref layer 'layer-id) sp))
         txt))
      ((not sp) #f)
      (else
       (error "OrgContextLayer requires source-text or read-source-fn for source-path"
              (.ref layer 'layer-id) sp)))))

;;; Resolves a POO / L1 JSON `OrgContextLayer.` DAG into a verified, immutable
;;; `OrgContextLayerGraph.`:
;;;   1. DFS topological linearization with 3-color cycle detection, diamond
;;;      dedup, `max-layers`, and `max-depth` bounds (Fail-Closed).
;;;   2. Single-pass `org-scan-projection-document` per `.org` source (stored
;;;      in `prescanned-docs` to eliminate multi-file double-parsing!).
;;;   3. Converged POO `+document` evaluation of BOTH inline
;;;      `#+BEGIN_SRC scheme :org-contract` blocks AND inherited POO/JSON rules.
;;;   4. Cross-layer global unique `:ID:` check across all `'document` layers.
(def (resolve-org-context-layers
      entry-spec
      (read-source-fn #f)
      catalog: (catalog DefaultOrgContractCatalog)
      generation: (generation : :fixnum := 1)
      max-layers: (max-layers : :fixnum := 64)
      max-depth: (max-depth : :fixnum := 16)
      unique-global-ids?: (unique-global-ids? : :boolean := #t)
      extra-rules: (extra-rules : :list := '()))
  (let* ((entry-layer (coerce-entry-layer entry-spec))
         (entry-path (.ref entry-layer 'source-path)))
    (unless (string? entry-path)
      (error "Entry OrgContextLayer must have a confined source-path" (.ref entry-layer 'layer-id)))
    (let ((state (make-hash-table))      ;; layer-id -> 'visiting | 'visited
          (layer-by-id (make-hash-table))
          (ordered-layers-rev '())
          (edges-rev '())
          (layer-count 0))
      ;; 1. DFS post-order topological sort (parents before child)
      (def (visit! layer depth stack)
        (when (fx> depth max-depth)
          (error "OrgContextLayer DAG exceeds max-depth" (.ref layer 'layer-id) max-depth))
        (let ((lid (.ref layer 'layer-id)))
          (case (hash-get state lid)
            ((visiting)
             (error "Cycle detected in OrgContextLayer DAG" lid (reverse (cons lid stack))))
            ((visited)
             ;; Verify same layer-id does not silently alias a different source-path
             (let ((prev (hash-get layer-by-id lid)))
               (unless (equal? (.ref prev 'source-path) (.ref layer 'source-path))
                 (error "Conflicting OrgContextLayer definitions for same layer-id"
                        lid (.ref prev 'source-path) (.ref layer 'source-path)))))
            (else
             (set! layer-count (fx+ layer-count 1))
             (when (fx> layer-count max-layers)
               (error "OrgContextLayer DAG exceeds max-layers" lid max-layers))
             (hash-put! state lid 'visiting)
             (hash-put! layer-by-id lid layer)
             (let ((child-path (.ref layer 'source-path)))
               (for-each
                (lambda (parent)
                  (let ((p-path (.ref parent 'source-path)))
                    (when (and (string? child-path) (string? p-path))
                      (set! edges-rev (cons (list child-path p-path (.ref parent 'role)) edges-rev))))
                  (visit! parent (fx+ depth 1) (cons lid stack)))
                (.ref layer 'extends)))
             (hash-put! state lid 'visited)
             (set! ordered-layers-rev (cons layer ordered-layers-rev))))))
      (visit! entry-layer 0 '())
      (let* ((ordered-layers (reverse ordered-layers-rev))
             (layer-edges (reverse edges-rev))
             (prescanned-docs (make-hash-table))
             (ordered-paths-rev '())
             (ordered-file-digests-rev '())
             (seen-paths (make-hash-table))
             (ordered-cuts-rev '())
             (rule-evals-rev '())
             (advisories-rev '())
             (inherited-defs-by-layer (make-hash-table))
             (global-ids (make-hash-table))
             (digest-parts-rev '()))
        ;; 2. Evaluate layers in topological order (parents before children)
        (for-each
         (lambda (layer)
           (let* ((lid (.ref layer 'layer-id))
                  (role (.ref layer 'role))
                  (sp (.ref layer 'source-path))
                  (own-rules (.ref layer 'rules))
                  (parent-defs
                   (apply append
                          (map (lambda (p) (or (hash-get inherited-defs-by-layer (.ref p 'layer-id)) '()))
                               (.ref layer 'extends))))
                  (effective-ext-defs (append extra-rules parent-defs own-rules))
                  (src-text (layer-resolve-source layer read-source-fn)))
             (when (string? sp)
               (unless (hash-key? seen-paths sp)
                 (hash-put! seen-paths sp #t)
                 (set! ordered-paths-rev (cons sp ordered-paths-rev))))
             (cond
               ((string? src-text)
                (let* ((scanned (or (and (string? sp) (hash-get prescanned-docs sp))
                                    (org-scan-projection-document src-text)))
                       (bytes (.ref scanned 'bytes))
                       (prop-entries (.ref scanned 'prop-entries))
                       (cut (context-org-source/scanned sp generation src-text bytes prop-entries #t catalog))
                       (eval-local? (eq? role 'document))
                       (eval-res (evaluate-org-document-rules
                                  sp src-text
                                  (if (eq? role 'document) effective-ext-defs '())
                                  #t
                                  eval-local?))
                       (exported-defs
                        (if (eq? role 'policy)
                          (append parent-defs own-rules (.ref eval-res 'contract-definitions))
                          (append parent-defs own-rules))))
                  (when (string? sp)
                    (hash-put! prescanned-docs sp scanned)
                    (set! ordered-file-digests-rev
                      (cons (cons sp (digest (list 'org-writeback-doc.v1 sp src-text)))
                            ordered-file-digests-rev)))
                  (hash-put! inherited-defs-by-layer lid exported-defs)
                  (set! rule-evals-rev (cons eval-res rule-evals-rev))
                  (for-each (lambda (a) (set! advisories-rev (cons a advisories-rev)))
                            (.ref eval-res 'advisories))
                  (unless (.ref eval-res 'passed?)
                    (error "OrgContextLayer contract verification failed"
                           lid sp
                           (map (lambda (f)
                                  (list (.ref f 'contract-id)
                                        (.ref f 'assertion-id)
                                        (.ref f 'message)))
                                (.ref eval-res 'failures))))
                  (when (eq? role 'document)
                    ;; Enforce unique global `:ID:` across document layers
                    (when unique-global-ids?
                      (for-each
                       (lambda (node)
                         (let ((pid (.ref node 'propertyId)))
                           (when (and (string? pid) (not (string-empty? pid)))
                             (let ((owner (hash-get global-ids pid)))
                               (when (and owner (not (equal? owner sp)))
                                 (error "Duplicate Org :ID: across OrgContextLayer DAG"
                                        pid owner sp))
                               (hash-put! global-ids pid sp)))))
                       (.ref cut 'nodes)))
                    (set! ordered-cuts-rev (cons cut ordered-cuts-rev)))
                  (set! digest-parts-rev
                    (cons (list lid role sp (.ref cut 'source-digest)
                                (.ref cut 'contract-identity) (.ref cut 'contract-revision))
                          digest-parts-rev))))
               (else
                ;; Pure POO / L1 JSON policy layer (zero .org file!)
                (hash-put! inherited-defs-by-layer lid (append parent-defs own-rules))
                (set! digest-parts-rev
                  (cons (list lid role #f (map (lambda (d) (if (and (object? d) (.slot? d 'rule-digest))
                                                             (.ref d 'rule-digest)
                                                             (if (and (object? d) (.slot? d 'id)) (.ref d 'id) 'rule)))
                                               own-rules))
                        digest-parts-rev))))))
         ordered-layers)
        (let* ((ordered-paths (reverse ordered-paths-rev))
               (ordered-file-digests (reverse ordered-file-digests-rev))
               (ordered-cuts (reverse ordered-cuts-rev))
               (rule-evaluations (reverse rule-evals-rev))
               (contract-advisories (reverse advisories-rev))
               (layer-digest
                (digest (list 'org-context-layer-graph.v1
                              (.ref entry-layer 'layer-id)
                              entry-path
                              (reverse digest-parts-rev)
                              layer-edges))))
          (.o (:: @ OrgContextLayerGraph.)
              (entry-layer-id := (.ref entry-layer 'layer-id))
              (entry-path)
              (ordered-layers)
              (ordered-paths)
              (ordered-file-digests)
              (ordered-cuts)
              (layer-edges)
              (prescanned-docs)
              (rule-evaluations)
              (contract-advisories)
              (contracts-passed? := #t)
              (layer-digest)))))))
