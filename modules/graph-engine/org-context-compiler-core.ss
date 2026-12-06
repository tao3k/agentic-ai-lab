;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Pure Org Context -> ObligationGraph Compiler & Single-Pass Fused ASCENT
;;; Solver (`modules/graph-engine/org-context-compiler-core.ss`).

(import (only-in :clan/poo/object .def .o .ref .slot? object?)
        (only-in :clan/poo/type Type. define-type)
        (only-in :std/list/list every filter filter-map find delete-duplicates/hash)
        (only-in :std/string/misc string-trim)
        (only-in :tao3k/yuanxu/graph/types
                 yuanxu-graph-nodes yuanxu-graph-node-payload)
        (only-in :gerbil-ascent/program/api
                 relational-fragment relational-compose relational-admit
                 relational-solve relational-query
                 relational-prepare-queries relational-open-session
                 relational-session-prepare-replacements
                 relational-session-prepare-transaction)
        (only-in :tao3k/agentic-ai-lab/modules/query/semantic/org-native-scan
                 org-scan-contract-and-import-signals)
        (only-in :tao3k/agentic-ai-lab/modules/query/semantic/org-native-projection-scan
                 org-scan-projection-document)
        (only-in :tao3k/agentic-ai-lab/modules/query/semantic/orgize-source-interface
                 org-source-element-graph)
        (only-in :tao3k/agentic-ai-lab/modules/ai-agentic-context/types
                 agentic-ai-lab-ai-agentic-context-org-element-graph-shape?
                 agentic-ai-lab-ai-agentic-context-progressive-rule-config-shape?
                 agentic-ai-lab-ai-agentic-context-trust-role?)
        (only-in :tao3k/agentic-ai-lab/modules/ai-agentic-context/objects
                 AiAgenticContextProgressiveRuleConfig.)
        (only-in :tao3k/agentic-ai-lab/modules/ai-agentic-context/funs-scope
                 agentic-ai-lab-ai-agentic-context-digest)
        (only-in :tao3k/agentic-ai-lab/modules/ai-agentic-context/org-contract/elements
                 context-org-source context-org-source/scanned DefaultOrgContractCatalog)
        (only-in :tao3k/agentic-ai-lab/modules/ai-agentic-context/org-contract/imports
                 org-import-graph?
                 normalize-confined-org-path
                 extract-org-import-refs
                 extract-org-import-refs-from-signals
                 evaluate-org-document-contracts
                 resolve-org-import-graph)
        (only-in :tao3k/agentic-ai-lab/modules/ai-agentic-context/funs-org-elements-gql
                 agentic-ai-lab-ai-agentic-context-org-element-graph)
        (only-in :tao3k/agentic-ai-lab/modules/ai-agentic-context/funs-org-progressive-rules
                 progressive-disclosure-fused-source-names
                 progressive-disclosure-fused-export-names
                 build-progressive-disclosure-inputs
                 make-fused-progressive-disclosure-template-fragment
                 make-progressive-disclosure-bundle
                 build-disclosure-graph-from-rows
                 extract-disclosure-graph-from-solution
                 agentic-ai-lab-ai-agentic-context-parse-rule-overrides-from-bodies
                 agentic-ai-lab-ai-agentic-context-parse-rule-overrides
                 agentic-ai-lab-ai-agentic-context-render-progressive-bundle)
        "obligation-graph.ss"
        "ascent-reconciler.ss"
        "org-temporal-gql-context.ss"
        "org-context-attestation.ss")

(export OrgCompiledContextGraph.
        OrgCompiledContextGraphType
        org-compiled-context-graph?
        FusedReconcileDisclosure.
        FusedReconcileDisclosureType
        fused-reconcile-disclosure?
        AgentOrgAdmissionReceipt.
        AgentOrgAdmissionReceiptType
        agent-org-admission-receipt?
        confirm-inline-contracts!
        make-overlay-source-resolver
        org-context->obligation-graph
        compiled-graph-effective-evidence
        fused-ascent-reconcile-and-disclose)

(def digest agentic-ai-lab-ai-agentic-context-digest)

(def *dep-ancestors-session-mutex* (make-mutex 'dep-ancestors-session))
(def *dep-ancestors-session-state* #f)

(def (ensure-dep-ancestors-session!)
  (or *dep-ancestors-session-state*
      (let* ((frag
              (relational-fragment
               (import)
               (source (dep_edge (child parent) '()))
               (private (dep_trans (child anc)))
               (export (dep_edge dep_edge) (dep_trans dep_trans))
               (rule (dep_trans ?c ?p) (dep_edge ?c ?p))
               (rule (dep_trans ?c ?a) (dep_edge ?c ?m) (dep_trans ?m ?a))))
             (composed (relational-compose (list frag) 1024 4096 4096))
             (sess (relational-open-session composed))
             (prep-rep (relational-session-prepare-replacements sess frag))
             (prep-q (relational-prepare-queries frag '(dep_trans)))
             (state (vector prep-rep prep-q)))
        (set! *dep-ancestors-session-state* state)
        state)))

;;; Computes full transitive ancestor dependency map (`pid -> list of transitive
;;; ancestor pids`) over `:AFTER:` / `:DEPENDS_ON:` edges using native
;;; `gerbil-ascent` fixed-point reachability (Lean 4 Slice 75).
(def (compute-transitive-dep-ancestors direct-deps-alist)
  (using (direct-deps-alist : :list)
    (let ((anc-tbl (make-hash-table))
        (id->idx (make-hash-table))
        (idx->id-rev '())
        (next-idx 1)
        (edge-rows-rev '()))
    (def (intern! s)
      (using (s :- :string)
        (let ((hit (hash-get id->idx s)))
        (if (fixnum? hit)
          (fx+ hit 0)
          (let ((i next-idx))
            (hash-put! id->idx s i)
            (set! idx->id-rev (cons s idx->id-rev))
            (set! next-idx (fx+ next-idx 1))
            (fx+ i 0))))))
    (for-each
     (lambda (entry)
       (let ((c (car entry))
             (ds (cdr entry)))
         (when (and (string? c) (pair? ds))
           (let ((ci (intern! c)))
             (for-each
              (lambda (d)
                (when (and (string? d) (not (string-empty? d)))
                  (let ((di (intern! d)))
                    (set! edge-rows-rev (cons (list ci di) edge-rows-rev)))))
              ds)))))
     direct-deps-alist)
    (when (pair? edge-rows-rev)
      (let* ((idx->id (list->vector (reverse idx->id-rev)))
             (edge-rows (delete-duplicates/hash (reverse edge-rows-rev)))
             (rows
              (begin
                (mutex-lock! *dep-ancestors-session-mutex*)
                (try
                 (let* ((state (ensure-dep-ancestors-session!))
                        (sol ((vector-ref state 0) (list (cons 'dep_edge edge-rows)))))
                   (car ((vector-ref state 1) sol)))
                 (catch (e)
                   (set! *dep-ancestors-session-state* #f)
                   (raise e))
                 (finally
                  (mutex-unlock! *dep-ancestors-session-mutex*))))))
        (for-each
         (lambda (r)
           (let ((cid (vector-ref idx->id (fx- (car r) 1)))
                 (aid (vector-ref idx->id (fx- (cadr r) 1))))
             (hash-put! anc-tbl cid (cons aid (or (hash-get anc-tbl cid) '())))))
         rows)))
    anc-tbl)))

(.def OrgCompiledContextGraph.
  (kind := 'agentic-ai-lab.graph-engine.org-compiled-context-graph.v1)
  (action-authorized? := #f))

(.def FusedReconcileDisclosure.
  (kind := 'agentic-ai-lab.graph-engine.fused-reconcile-disclosure.v1)
  (action-authorized? := #f))

(.def AgentOrgAdmissionReceipt.
  (kind := 'agentic-ai-lab.graph-engine.agent-org-admission-receipt.v1)
  (action-authorized? := #f))

(def (org-compiled-context-graph? v) => :boolean
  (if (and (object? v)
           (every (lambda (k) (.slot? v k))
                  '(kind obligation-graph org-element-graph rule-config
                    obligation->org-node headline-count obligation-count
                    hypothesis-count action-authorized?))
           (eq? (.ref v 'kind) 'agentic-ai-lab.graph-engine.org-compiled-context-graph.v1)
           (obligation-graph? (.ref v 'obligation-graph))
           (agentic-ai-lab-ai-agentic-context-org-element-graph-shape?
            (.ref v 'org-element-graph))
           (agentic-ai-lab-ai-agentic-context-progressive-rule-config-shape?
            (.ref v 'rule-config))
           (list? (.ref v 'obligation->org-node))
           (exact-integer? (.ref v 'headline-count))
           (exact-integer? (.ref v 'obligation-count))
           (exact-integer? (.ref v 'hypothesis-count))
           (eq? (.ref v 'action-authorized?) #f))
    #t #f))

(define-type (OrgCompiledContextGraphType @ Type.)
  .element?: org-compiled-context-graph?)

(def (fused-reconcile-disclosure? v) => :boolean
  (if (and (object? v)
           (every (lambda (k) (.slot? v k))
                  '(kind obligation-graph org-element-graph frontier
                    disclosure-graph rendered-progressive-org
                    max-disclosure-depth action-authorized?))
           (eq? (.ref v 'kind) 'agentic-ai-lab.graph-engine.fused-reconcile-disclosure.v1)
           (obligation-graph? (.ref v 'obligation-graph))
           (agentic-ai-lab-ai-agentic-context-org-element-graph-shape?
            (.ref v 'org-element-graph))
           (object? (.ref v 'frontier))
           (object? (.ref v 'disclosure-graph))
           (string? (.ref v 'rendered-progressive-org))
           (disclosure-floor? (.ref v 'max-disclosure-depth))
           (eq? (.ref v 'action-authorized?) #f))
    #t #f))

(define-type (FusedReconcileDisclosureType @ Type.)
  .element?: fused-reconcile-disclosure?)

(def (agent-org-admission-receipt? v) => :boolean
  (if (and (object? v)
           (every (lambda (k) (.slot? v k))
                  '(kind accepted? reason source-path proposer-role violations
                    import-graph compiled-context-graph fused-disclosure
                    diagnostics action-authorized?))
           (eq? (.ref v 'kind) 'agentic-ai-lab.graph-engine.agent-org-admission-receipt.v1)
           (boolean? (.ref v 'accepted?))
           (symbol? (.ref v 'reason))
           (string? (.ref v 'source-path))
           (agentic-ai-lab-ai-agentic-context-trust-role? (.ref v 'proposer-role))
           (list? (.ref v 'violations))
           (eq? (.ref v 'action-authorized?) #f))
    #t #f))

(define-type (AgentOrgAdmissionReceiptType @ Type.)
  .element?: agent-org-admission-receipt?)


(def (confirm-inline-contracts! (source-path : :string) (text : :string) (extra-defs : :list))
  (let-values (((_bytes _props _imports has-inline-contract? has-contract-ref?)
                (if (null? extra-defs)
                  (org-scan-contract-and-import-signals text)
                  (values #f '() '() #t #t))))
    (if (and (null? extra-defs) (not has-inline-contract?) (not has-contract-ref?))
      #t
      (let* ((view (org-source-element-graph text))
             (eval-res (evaluate-org-document-contracts source-path view extra-defs #t)))
        (unless (.ref eval-res 'passed?)
          (error "Org Contract verification failed"
                 source-path
                 (map (lambda (f)
                        (list (.ref f 'contract-id)
                              (.ref f 'assertion-id)
                              (.ref f 'message)))
                      (.ref eval-res 'failures))))
        view))))

(def (make-overlay-source-resolver (canonical-entry : :string) (entry-text : :string) base-resolver) => :procedure
  (lambda (path)
    (let ((norm (normalize-confined-org-path "" path)))
      (cond
       ((equal? norm canonical-entry) entry-text)
       ((procedure? base-resolver) (base-resolver norm))
       (else
        (error "Org document declares file import but no source-resolver was supplied"
               canonical-entry norm))))))

(def (admit-org-element-graph org-input graph-id source-id generation catalog source-resolver extra-contract-definitions)
  (using ((graph-id : :string) (source-id : :string) (generation : :fixnum) (extra-contract-definitions : :list))
    (cond
   ((org-import-graph? org-input)
    (unless (.ref org-input 'contracts-passed?)
      (error "OrgImportGraph did not pass contract confirmation" (.ref org-input 'entry-path)))
    (values
     (agentic-ai-lab-ai-agentic-context-org-element-graph
      (string->symbol (string-append "org-ctx/" graph-id))
      (.ref org-input 'ordered-cuts) #t)
     org-input))
   ((agentic-ai-lab-ai-agentic-context-org-element-graph-shape? org-input)
    (for-each
     (lambda (pair)
       (confirm-inline-contracts! (car pair) (cdr pair) extra-contract-definitions))
     (.ref org-input 'source-texts))
    (values org-input #f))
   ((and (pair? org-input) (every org-source-cut? org-input))
    (for-each
     (lambda (cut)
       (confirm-inline-contracts! (.ref cut 'identity) (.ref cut 'source) extra-contract-definitions))
     org-input)
    (values
     (agentic-ai-lab-ai-agentic-context-org-element-graph
      (string->symbol (string-append "org-ctx/" graph-id))
      org-input #t)
     #f))
   ((string? org-input)
    (if (procedure? source-resolver)
      (let* ((canonical-entry (normalize-confined-org-path "" source-id))
             (overlay (make-overlay-source-resolver canonical-entry org-input source-resolver))
             (ig (resolve-org-import-graph
                  canonical-entry overlay
                  catalog: catalog
                  generation: generation
                  extra-contract-definitions: extra-contract-definitions)))
        (values
         (agentic-ai-lab-ai-agentic-context-org-element-graph
          (string->symbol (string-append "org-ctx/" graph-id))
          (.ref ig 'ordered-cuts) #t)
         ig))
      ;; Standalone single Org text: single-pass native projection+contract+import scan
      ;; shared across `context-org-source/scanned` and `org-element-graph` (ZERO double-parse!).
      ;; Fail-Closed if the document declares external imports without a resolver.
      (let* ((scanned (org-scan-projection-document org-input))
             (bytes (.ref scanned 'bytes))
             (prop-entries (.ref scanned 'prop-entries))
             (import-items (.ref scanned 'import-items))
             (has-inline-contract? (.ref scanned 'has-inline-contract?))
             (has-contract-ref? (.ref scanned 'has-contract-ref?))
             (cut (context-org-source/scanned source-id generation org-input bytes prop-entries #t catalog))
             (_ (when (or has-inline-contract? has-contract-ref? (pair? extra-contract-definitions))
                  (confirm-inline-contracts! source-id org-input extra-contract-definitions)))
             (refs (extract-org-import-refs-from-signals source-id import-items))
             (prescanned (make-hash-table)))
        (when (pair? refs)
          (error "Org document declares file imports but no source-resolver was supplied"
                 source-id (map (lambda (r) (.ref r 'target-path)) refs)))
        (hash-put! prescanned source-id scanned)
        (values
         (agentic-ai-lab-ai-agentic-context-org-element-graph
          (string->symbol (string-append "org-ctx/" graph-id))
          (list cut) #t 0 prescanned)
         #f))))
   (else
    (error "org-context->obligation-graph expects OrgImportGraph, OrgElementGraph, active OrgSource cuts, or Org text"
           org-input)))))


(def (org-context->obligation-graph
      org-input
      graph-id: (graph-id "org-context-graph")
      source-id: (source-id "org-context.org")
      generation: (generation 1)
      catalog: (catalog DefaultOrgContractCatalog)
      source-resolver: (source-resolver #f)
      extra-contract-definitions: (extra-contract-definitions '())
      base-rule-config: (base-rule-config AiAgenticContextProgressiveRuleConfig.)
      cut: (cut 1)
      evidence: (evidence '())
      det-tasks: (det-tasks '())
      synthesis-holes: (synthesis-holes '())
      cedar-grant-live?: (cedar-grant-live? #t)
      mcp-manifest-healthy?: (mcp-manifest-healthy? #t)
      max-reconcile-steps: (max-reconcile-steps 32)
      allowed-persisted-ids: (allowed-persisted-ids #t)
      external-attestations: (external-attestations '())
      query-valid-time: (query-valid-time #f)
      query-knowledge-time: (query-knowledge-time #f)
      bitemporal-mutations: (bitemporal-mutations '()))
  (let-values (((elem-graph import-graph)
                (admit-org-element-graph org-input graph-id source-id generation
                                         catalog source-resolver
                                         extra-contract-definitions)))
    (let* ((rule-config
            (if (.slot? elem-graph 'progressive-rule-bodies)
              (agentic-ai-lab-ai-agentic-context-parse-rule-overrides-from-bodies
               (.ref elem-graph 'progressive-rule-bodies) base-rule-config)
              (foldl (lambda (pair cfg)
                       (agentic-ai-lab-ai-agentic-context-parse-rule-overrides (cdr pair) cfg))
                     base-rule-config
                     (.ref elem-graph 'source-texts))))
           (all-nodes (map yuanxu-graph-node-payload (yuanxu-graph-nodes (.ref elem-graph 'graph))))
           (headlines (filter (lambda (n) (eq? (.ref n 'label) 'OrgHeadline)) all-nodes))
           (canonical-entry (if (org-import-graph? import-graph)
                              (.ref import-graph 'entry-path)
                              (normalize-confined-org-path "" source-id)))
           (contract-advisories (if (org-import-graph? import-graph)
                                  (opt-ref import-graph 'contract-advisories '())
                                  '()))
           (imported-attestations (extract-entry-imported-attestations headlines canonical-entry))
           (known-anchors (make-hash-table))
           (title->pid (make-hash-table))
           (seen-ob-ids (make-hash-table))
           (seen-hyp-ids (make-hash-table))
           (caller-ev-ids (map (lambda (e) (.ref e 'evidence-id)) evidence))
           (persisted-ev-rev '())
           (persisted-ob-ids-rev '())
           (bitemp-inv-ids-rev '())
           (bitemp-root-ids-rev '())
           (bitemp-cascade-ids-rev '())
           (bitemp-cones-rev '())
           (ob-specs '())
           (hypotheses '()))
      (for-each
       (lambda (h)
         (let ((pid (string-trim (opt-ref h 'propertyId "")))
               (ttl (string-trim (opt-ref h 'title ""))))
           (unless (string-empty? pid)
             (hash-put! known-anchors pid (.ref h 'identity))
             (unless (string-empty? ttl)
               (unless (hash-get title->pid ttl)
                 (hash-put! title->pid ttl pid))))))
       headlines)
      ;; First pass: classify and validate every governed or clean natural-language TODO headline
      (for-each
       (lambda (h)
         (let* ((kind-raw (string-downcase (string-trim (opt-ref h 'obligationKind ""))))
                (explicit-req-ev (split-csv-strings (opt-ref h 'requiredEvidenceCsv "")))
                (min-role-raw (string-trim (opt-ref h 'minTrustRole "")))
                (contra-ev (split-csv-strings (opt-ref h 'contradictingEvidenceCsv "")))
                (after-deps (split-csv-strings (opt-ref h 'afterCsv "")))
                (clean-ob? (headline-is-clean-obligation? h))
                (has-gov-decl? (or (not (string-empty? kind-raw))
                                   (pair? explicit-req-ev)
                                   (not (string-empty? min-role-raw))
                                   (pair? contra-ev)
                                   (pair? after-deps)
                                   clean-ob?)))
           (when has-gov-decl?
             (let ((pid (string-trim (opt-ref h 'propertyId "")))
                   (title (string-trim (opt-ref h 'title "")))
                   (defeaters (split-csv-strings (opt-ref h 'activeDefeaters "")))
                   (premises (split-csv-strings (opt-ref h 'premiseIdsCsv "")))
                   (raw-deps (headline-raw-deps h)))
               (when (string-empty? pid)
                 (error "Governed Org headline requires non-empty :ID:" title))
               (cond
                ((or (string-empty? kind-raw)
                     (equal? kind-raw "gate")
                     (equal? kind-raw "obligation"))
                 (when (hash-get seen-ob-ids pid)
                   (error "Duplicate obligation :ID: in Org Context" pid))
                 (hash-put! seen-ob-ids pid #t)
                 (let* ((req-ev (headline-effective-required-evidence h pid))
                        (min-role (infer-trust-role-from-headline h pid))
                        (floor (parse-disclosure-floor-strict (opt-ref h 'disclosureFloorRaw "") pid))
                        (resolved-deps
                         (map (lambda (d)
                                (cond
                                 ((hash-get known-anchors d) d)
                                 ((hash-get title->pid (string-trim d))
                                  => (lambda (mapped) mapped))
                                 (else d)))
                              raw-deps)))
                   (set! ob-specs
                     (cons (list pid title req-ev resolved-deps defeaters premises min-role floor (.ref h 'identity) h)
                           ob-specs))))
                ((equal? kind-raw "hypothesis")
                 (when (hash-get seen-hyp-ids pid)
                   (error "Duplicate hypothesis :ID: in Org Context" pid))
                 (hash-put! seen-hyp-ids pid #t)
                 (set! hypotheses
                   (cons (make-hypothesis
                          pid
                          (if (string-empty? title) pid title)
                          supporting-evidence-ids: explicit-req-ev
                          contradicting-evidence-ids: contra-ev
                          active-defeaters: defeaters)
                         hypotheses)))
                (else
                 (error "Unsupported :OBLIGATION_KIND: in Org Context" pid kind-raw)))))))
       headlines)
      ;; Second pass: compute native `gerbil-ascent` transitive dependency closure,
      ;; verify persisted discharges against full transitive bitemporal cones, and
      ;; partition direct root invalidations (L3) from cascade-only downstream (L1)!
      (let* ((ordered-specs (reverse ob-specs))
             (trans-anc-tbl
              (if (pair? bitemporal-mutations)
                (compute-transitive-dep-ancestors
                 (map (lambda (sp) (cons (car sp) (list-ref sp 3))) ordered-specs))
                (make-hash-table)))
             (_verify-persisted
              (for-each
               (lambda (sp)
                 (with ([pid _title req-ev resolved-deps _defeaters premises min-role _floor _qid h] sp)
                   (let ((trans-deps (delete-duplicates/hash
                                      (append resolved-deps (or (hash-get trans-anc-tbl pid) '())))))
                     (let-values (((p-ok? p-facts bt-inv? cone-rec cascade-only?)
                                   (verify-persisted-headline-discharge
                                    h canonical-entry imported-attestations external-attestations
                                    pid req-ev min-role premises trans-deps
                                    allowed-persisted-ids
                                    query-valid-time query-knowledge-time bitemporal-mutations)))
                       (when cone-rec
                         (set! bitemp-cones-rev (cons cone-rec bitemp-cones-rev)))
                       (when bt-inv?
                         (set! bitemp-inv-ids-rev (cons pid bitemp-inv-ids-rev))
                         (if cascade-only?
                           (set! bitemp-cascade-ids-rev (cons pid bitemp-cascade-ids-rev))
                           (set! bitemp-root-ids-rev (cons pid bitemp-root-ids-rev))))
                       (when p-ok?
                         (set! persisted-ob-ids-rev (cons pid persisted-ob-ids-rev))
                         (for-each
                          (lambda (pf)
                            ;; Caller-supplied live evidence or retractions ALWAYS take precedence!
                            (unless (member (.ref pf 'evidence-id) caller-ev-ids)
                              (set! persisted-ev-rev (cons pf persisted-ev-rev))))
                          p-facts))))))
               ordered-specs))
             (persisted-ev (reverse persisted-ev-rev))
             (persisted-discharged-ids (reverse persisted-ob-ids-rev))
             (bitemporal-invalidated-ids (delete-duplicates/hash (reverse bitemp-inv-ids-rev)))
             (bitemporal-root-invalidated-ids (delete-duplicates/hash (reverse bitemp-root-ids-rev)))
             (bitemporal-cascade-invalidated-ids (delete-duplicates/hash (reverse bitemp-cascade-ids-rev)))
             (bitemporal-cone-receipts (reverse bitemp-cones-rev))
             (effective-evidence (append evidence persisted-ev))
             (obligations
              (map
               (lambda (sp)
                 (with ([pid title req-ev deps defeaters premises min-role floor _qid _h] sp)
                   (for-each
                    (lambda (dep-id)
                      (unless (hash-get known-anchors dep-id)
                        (error "Dangling :DEPENDS_ON: target in Org Context" pid dep-id)))
                    deps)
                   (let ((ob-deps (filter (lambda (d) (and (hash-get seen-ob-ids d) #t)) deps)))
                     (make-obligation
                      pid
                      title: title
                      required-evidence-ids: req-ev
                      depends-on: ob-deps
                      active-defeaters: defeaters
                      premise-ids: premises
                      min-trust-role: min-role
                      org-node-id: pid
                      disclosure-floor: floor))))
               ordered-specs))
             (ob->org-node
              (map (lambda (sp) (cons (car sp) (car sp))) ordered-specs))
             (og (make-obligation-graph
                  graph-id
                  cut: cut
                  obligations: obligations
                  hypotheses: (reverse hypotheses)
                  evidence: effective-evidence
                  det-tasks: det-tasks
                  synthesis-holes: synthesis-holes
                  cedar-grant-live?: cedar-grant-live?
                  mcp-manifest-healthy?: mcp-manifest-healthy?
                  max-reconcile-steps: max-reconcile-steps)))
        (.o (:: @ OrgCompiledContextGraph.)
            (entry-path := canonical-entry)
            (obligation-graph := og)
            (org-element-graph := elem-graph)
            (import-graph)
            (rule-config)
            (obligation->org-node := ob->org-node)
            (contract-advisories)
            (persisted-discharged-ids)
            (persisted-evidence := persisted-ev)
            (bitemporal-invalidated-ids)
            (bitemporal-root-invalidated-ids)
            (bitemporal-cascade-invalidated-ids)
            (bitemporal-cone-receipts)
            (caller-evidence := evidence)
            (headline-count := (length headlines))
            (obligation-count := (length obligations))
            (hypothesis-count := (length hypotheses)))))))

;;; Merges caller-supplied live `evidence` over verified persisted Org / external
;;; SQLite Journal attestations (gated by transitive bitemporal causal cones) with ZERO re-parse!
;;; Returns `(values effective-evidence persisted-discharged-ids bitemporal-invalidated-ids
;;;                  bitemporal-cone-receipts bitemporal-root-invalidated-ids bitemporal-cascade-invalidated-ids)`.
(def (compiled-graph-effective-evidence
      compiled
      caller-evidence
      external-attestations: (external-attestations '())
      query-valid-time: (query-valid-time #f)
      query-knowledge-time: (query-knowledge-time #f)
      bitemporal-mutations: (bitemporal-mutations '()))
  (let* ((elem-graph (.ref compiled 'org-element-graph))
         (all-nodes (map yuanxu-graph-node-payload (yuanxu-graph-nodes (.ref elem-graph 'graph))))
         (headlines (filter (lambda (n) (eq? (.ref n 'label) 'OrgHeadline)) all-nodes))
         (ig (opt-ref compiled 'import-graph #f))
         (canonical-entry
          (cond
           ((string? (opt-ref compiled 'entry-path #f)) (.ref compiled 'entry-path))
           ((org-import-graph? ig) (.ref ig 'entry-path))
           (else "")))
         (imported-attestations (extract-entry-imported-attestations headlines canonical-entry))
         (known-anchors (make-hash-table))
         (title->pid (make-hash-table))
         (caller-ev-ids (map (lambda (e) (.ref e 'evidence-id)) caller-evidence))
         (persisted-rev '())
         (persisted-ids-rev '())
         (bt-inv-rev '())
         (bt-root-rev '())
         (bt-cascade-rev '())
         (bt-cones-rev '())
         (cand-specs-rev '()))
    (for-each
     (lambda (h)
       (let ((pid (string-trim (opt-ref h 'propertyId "")))
             (ttl (string-trim (opt-ref h 'title ""))))
         (unless (string-empty? pid)
           (hash-put! known-anchors pid (.ref h 'identity))
           (unless (string-empty? ttl)
             (unless (hash-get title->pid ttl)
               (hash-put! title->pid ttl pid))))))
     headlines)
    (for-each
     (lambda (h)
       (let* ((kind-raw (string-downcase (string-trim (opt-ref h 'obligationKind ""))))
              (pid (string-trim (opt-ref h 'propertyId "")))
              (req-ev (headline-effective-required-evidence h pid)))
         (when (and (not (string-empty? pid))
                    (pair? req-ev)
                    (or (string-empty? kind-raw)
                        (equal? kind-raw "gate")
                        (equal? kind-raw "obligation")))
           (let* ((min-role (infer-trust-role-from-headline h pid))
                  (premises (split-csv-strings (opt-ref h 'premiseIdsCsv "")))
                  (resolved-deps
                   (map (lambda (d)
                          (cond
                           ((hash-get known-anchors d) d)
                           ((hash-get title->pid (string-trim d)) => (lambda (m) m))
                           (else d)))
                        (headline-raw-deps h))))
             (set! cand-specs-rev (cons (list h pid req-ev min-role premises resolved-deps) cand-specs-rev))))))
     headlines)
    (let* ((cand-specs (reverse cand-specs-rev))
           (trans-anc-tbl
            (if (pair? bitemporal-mutations)
              (compute-transitive-dep-ancestors
               (map (lambda (sp) (cons (cadr sp) (list-ref sp 5))) cand-specs))
              (make-hash-table))))
      (for-each
       (lambda (sp)
         (with ([h pid req-ev min-role premises resolved-deps] sp)
           (let ((trans-deps (delete-duplicates/hash
                              (append resolved-deps (or (hash-get trans-anc-tbl pid) '())))))
             (let-values (((p-ok? p-facts bt-inv? cone-rec cascade-only?)
                           (verify-persisted-headline-discharge
                            h canonical-entry imported-attestations external-attestations
                            pid req-ev min-role premises trans-deps #t
                            query-valid-time query-knowledge-time bitemporal-mutations)))
               (when cone-rec
                 (set! bt-cones-rev (cons cone-rec bt-cones-rev)))
               (when bt-inv?
                 (set! bt-inv-rev (cons pid bt-inv-rev))
                 (if cascade-only?
                   (set! bt-cascade-rev (cons pid bt-cascade-rev))
                   (set! bt-root-rev (cons pid bt-root-rev))))
               (when p-ok?
                 (set! persisted-ids-rev (cons pid persisted-ids-rev))
                 (for-each
                  (lambda (pf)
                    (unless (member (.ref pf 'evidence-id) caller-ev-ids)
                      (set! persisted-rev (cons pf persisted-rev))))
                  p-facts))))))
       cand-specs))
    (values (append caller-evidence (reverse persisted-rev))
            (reverse persisted-ids-rev)
            (delete-duplicates/hash (reverse bt-inv-rev))
            (reverse bt-cones-rev)
            (delete-duplicates/hash (reverse bt-root-rev))
            (delete-duplicates/hash (reverse bt-cascade-rev)))))

(def *fused-ascent-session-mutex* (make-mutex 'fused-ascent-session))
(def *fused-ascent-session-state* #f)

(def (ensure-fused-ascent-session!)
  (or *fused-ascent-session-state*
      (let* ((ob-frag (make-obligation-reconciler-template-fragment))
             (pd-frag (make-fused-progressive-disclosure-template-fragment ob-frag))
             (composed (relational-compose (list ob-frag pd-frag) 2048 8192 8192))
             (sess (relational-open-session composed))
             (tx-sources
              (append
               (map (lambda (s) (list ob-frag s)) obligation-reconciler-source-names)
               (map (lambda (s) (list pd-frag s)) progressive-disclosure-fused-source-names)))
             (prep-tx (relational-session-prepare-transaction sess tx-sources))
             (prep-q-ob (relational-prepare-queries ob-frag obligation-reconciler-export-names))
             (prep-q-pd (relational-prepare-queries pd-frag progressive-disclosure-fused-export-names))
             (state (vector prep-tx prep-q-ob prep-q-pd)))
        (set! *fused-ascent-session-state* state)
        state)))

;;; Single-pass composed `gerbil-ascent` fixed-point solve combining
;;; `ascent-reconciler` (`ObligationGraph.`), `funs-org-progressive-rules`
;;; (`OrgElementGraph` L0..L3 progressive disclosure), and `temporal-causality`
;;; (`SCHEDULED`/`DEADLINE` applicability + bitemporal causal-cone re-opening).
(def (fused-ascent-reconcile-and-disclose
      compiled
      obligation-graph: (obligation-graph #f)
      rule-config: (rule-config #f)
      focus-property-ids: (focus-property-ids '())
      defeater-property-ids: (defeater-property-ids '())
      drill-downs: (drill-downs '())
      case-signals: (case-signals '())
      viewer-actor-id: (viewer-actor-id #f)
      max-disclosed-bytes: (max-disclosed-bytes #f)
      source-filter: (source-filter #f)
      query-valid-time: (query-valid-time #f)
      query-knowledge-time: (query-knowledge-time #f))
  (let* ((og (or obligation-graph (.ref compiled 'obligation-graph)))
         (_check-og (unless (obligation-graph? og)
                      (error "fused-ascent-reconcile-and-disclose requires an ObligationGraph" og)))
         (elem-graph (.ref compiled 'org-element-graph))
         (cfg (or rule-config (.ref compiled 'rule-config)))
         (ob->org (.ref compiled 'obligation->org-node))
         (bitemp-inv-ids (opt-ref compiled 'bitemporal-invalidated-ids '()))
         (bitemp-root-inv-ids (opt-ref compiled 'bitemporal-root-invalidated-ids bitemp-inv-ids))
         (bitemp-cascade-inv-ids (opt-ref compiled 'bitemporal-cascade-invalidated-ids '()))
         (bitemp-cones (opt-ref compiled 'bitemporal-cone-receipts '()))
         (contract-advisories (opt-ref compiled 'contract-advisories '()))
         (persisted-ids (opt-ref compiled 'persisted-discharged-ids '()))
         (deferred-ids-rev '())
         (overdue-ids-rev '()))
    ;; Evaluate native Org `SCHEDULED` / `DEADLINE` via real `temporal-causality`
    (when (fixnum? query-valid-time)
      (let ((ob-id-set (make-hash-table))
            (persisted-set (make-hash-table)))
        (for-each (lambda (o) (hash-put! ob-id-set (.ref o 'obligation-id) #t)) (.ref og 'obligations))
        (for-each (lambda (p) (hash-put! persisted-set p #t)) persisted-ids)
        (for-each
         (lambda (gn)
           (let ((h (yuanxu-graph-node-payload gn)))
             (when (eq? (.ref h 'label) 'OrgHeadline)
               (let ((pid (string-trim (opt-ref h 'propertyId ""))))
                 (when (and (not (string-empty? pid)) (hash-get ob-id-set pid))
                   (let* ((sched-ep (let (v (opt-ref h 'scheduledEpoch -1)) (if (fixnum? v) v -1)))
                          (deadl-ep (let (v (opt-ref h 'deadlineEpoch -1)) (if (fixnum? v) v -1)))
                          (already-done? (and (hash-get persisted-set pid) #t))
                          (status (assess-org-headline-temporal-schedule
                                   pid sched-ep deadl-ep query-valid-time already-done?)))
                     (cond
                      ((eq? status 'deferred)
                       (set! deferred-ids-rev (cons pid deferred-ids-rev)))
                      ((eq? status 'overdue)
                       (set! overdue-ids-rev (cons pid overdue-ids-rev))))))))))
         (yuanxu-graph-nodes (.ref elem-graph 'graph)))))
    (let* ((temporally-deferred-ids (delete-duplicates/hash (reverse deferred-ids-rev)))
           (temporally-overdue-ids (delete-duplicates/hash (reverse overdue-ids-rev)))
           ;; Root-Focused Progressive Disclosure (Lean 4 Slice 75):
           ;; ONLY directly hit roots + overdue deadlines escalate to L3;
           ;; cascade-only downstream nodes stay compact at L1 (NO L3 explosion!).
           (temporally-escalated-ids
            (delete-duplicates/hash (append temporally-overdue-ids bitemp-root-inv-ids))))
      (let-values (((ob-source-rows ob-meta) (build-obligation-reconciler-inputs og)))
        (let-values (((pd-source-rows pd-meta)
                      (build-progressive-disclosure-inputs
                       elem-graph
                       (.o (rule-config := cfg)
                           (focus-property-ids)
                           (defeater-property-ids)
                           (drill-downs)
                           (case-signals)
                           (viewer-actor-id)
                           (temporally-deferred-ids)
                           (temporally-escalated-ids)
                           (bitemporal-cascade-ids := bitemp-cascade-inv-ids)
                           (obligation-meta := ob-meta)
                           (obligation->org-node := ob->org)))))
          (let ((all-batches (append ob-source-rows pd-source-rows)))
            (mutex-lock! *fused-ascent-session-mutex*)
            (let-values (((ob-rows pd-rows)
                          (try
                           (let* ((state (ensure-fused-ascent-session!))
                                  (sol ((vector-ref state 0) all-batches)))
                             (values ((vector-ref state 1) sol)
                                     ((vector-ref state 2) sol)))
                           (catch (e)
                             (set! *fused-ascent-session-state* #f)
                             (raise e))
                           (finally
                            (mutex-unlock! *fused-ascent-session-mutex*)))))
              (let* ((frontier (build-reconcile-frontier-from-rows ob-meta ob-rows))
                     (disclosure-graph (build-disclosure-graph-from-rows pd-meta pd-rows))
                     (render-bundle (agentic-ai-lab-ai-agentic-context-render-progressive-bundle
                                     elem-graph disclosure-graph source-filter max-disclosed-bytes))
                     (rendered (.ref render-bundle 'rendered-progressive-org))
                     (disclosures (.ref disclosure-graph 'headlineDisclosures))
                     (max-h-depth (foldl (lambda (d acc) (max acc (.ref d 'depth))) 0 disclosures))
                     (has-blocker? (or (pair? (.ref frontier 'blocked-on-human-obligations))
                                       (pair? temporally-escalated-ids)
                                       (not (.ref frontier 'governance-healthy?))))
                     (max-depth (if has-blocker? 3 max-h-depth)))
                (.o (:: @ FusedReconcileDisclosure.)
                    (obligation-graph := og)
                    (org-element-graph := elem-graph)
                    (frontier)
                    (disclosure-graph)
                    (render-bundle)
                    (rendered-progressive-org := rendered)
                    (zone1-prefix-text := (.ref render-bundle 'zone1-prefix-text))
                    (zone2-frontier-text := (.ref render-bundle 'zone2-frontier-text))
                    (viewer-actor-id)
                    (max-disclosed-bytes)
                    (budget-shed-count := (.ref render-bundle 'budget-shed-count))
                    (zone1-prefix-digest := (.ref render-bundle 'zone1-prefix-digest))
                    (omission-receipt := (.ref render-bundle 'omission-receipt))
                    (contract-advisories)
                    (bitemporal-invalidated-ids := bitemp-inv-ids)
                    (bitemporal-root-invalidated-ids := bitemp-root-inv-ids)
                    (bitemporal-cascade-invalidated-ids := bitemp-cascade-inv-ids)
                    (bitemporal-cone-receipts := bitemp-cones)
                    (temporally-deferred-ids)
                    (temporally-overdue-ids)
                    (query-valid-time)
                    (query-knowledge-time)
                    (raw-org-bytes := (.ref render-bundle 'raw-org-bytes))
                    (disclosed-slice-bytes := (.ref render-bundle 'disclosed-slice-bytes))
                    (total-rendered-bytes := (.ref render-bundle 'total-rendered-bytes))
                    (omitted-bytes := (.ref render-bundle 'omitted-bytes))
                    (compression-ratio-pct := (.ref render-bundle 'compression-ratio-pct))
                    (max-disclosure-depth := max-depth))))))))))

