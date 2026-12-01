;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Single-Source Org Context -> ObligationGraph Compiler & Fused ASCENT Solver
;;; (`modules/graph-engine/org-context-compiler.ss`).
;;;
;;; INVARIANT: 100% PURE functional / POO — ZERO SQLite, ZERO disk/network I/O,
;;; ZERO `eval`!
;;; Projects Orgize-admitted Org Context documents directly into:
;;;   1. `ObligationGraph.` (typed obligations, hypotheses, authority floors,
;;;      disclosure floors, premise lineage, and fail-closed `:DEPENDS_ON:` links)
;;;   2. Single-pass composed `gerbil-ascent` fixed-point solving
;;;      (`relational-compose` of `ascent-reconciler` + `funs-org-progressive-rules`)
;;;      that simultaneously derives:
;;;      - Obligation discharge / unsatisfaction / human-block frontier
;;;      - Exact `L0..L3` progressive Org disclosure plan + rendered token-saving Org view
;;;      - Data-driven symbolic Org facet implication closure (zero hardcoded rules)

(import (only-in :clan/poo/object .def .o .ref .slot? object?)
        (only-in :clan/poo/type Type. define-type)
        (only-in :std/list/list every filter filter-map find delete-duplicates/hash)
        (only-in :std/string/misc string-trim)
        (only-in :tao3k/yuanxu/graph/types
                 yuanxu-graph-nodes yuanxu-graph-node-payload)
        (only-in :gerbil-ascent/program/api
                 relational-compose relational-admit relational-solve)
        (only-in :tao3k/agentic-ai-lab/modules/ai-agentic-context/types
                 agentic-ai-lab-ai-agentic-context-org-element-graph-shape?
                 agentic-ai-lab-ai-agentic-context-progressive-rule-config-shape?
                 agentic-ai-lab-ai-agentic-context-trust-role?)
        (only-in :tao3k/agentic-ai-lab/modules/ai-agentic-context/objects
                 AiAgenticContextProgressiveRuleConfig.)
        (only-in :tao3k/agentic-ai-lab/modules/ai-agentic-context/org-contract/elements
                 context-org-source DefaultOrgContractCatalog)
        (only-in :tao3k/agentic-ai-lab/modules/ai-agentic-context/funs-org-elements-gql
                 agentic-ai-lab-ai-agentic-context-org-element-graph)
        (only-in :tao3k/agentic-ai-lab/modules/ai-agentic-context/funs-org-progressive-rules
                 make-progressive-disclosure-bundle
                 extract-disclosure-graph-from-solution
                 agentic-ai-lab-ai-agentic-context-parse-rule-overrides
                 agentic-ai-lab-ai-agentic-context-render-progressive-org)
        "obligation-graph.ss"
        "ascent-reconciler.ss")

(export OrgCompiledContextGraph.
        OrgCompiledContextGraphType
        org-compiled-context-graph?
        FusedReconcileDisclosure.
        FusedReconcileDisclosureType
        fused-reconcile-disclosure?
        org-context->obligation-graph
        fused-ascent-reconcile-and-disclose)

(.def OrgCompiledContextGraph.
  (kind := 'agentic-ai-lab.graph-engine.org-compiled-context-graph.v1)
  (action-authorized? := #f))

(.def FusedReconcileDisclosure.
  (kind := 'agentic-ai-lab.graph-engine.fused-reconcile-disclosure.v1)
  (action-authorized? := #f))

(def (org-compiled-context-graph? v) => :boolean
  (and (object? v)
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
       (eq? (.ref v 'action-authorized?) #f)))

(define-type (OrgCompiledContextGraphType @ Type.)
  .element?: org-compiled-context-graph?)

(def (fused-reconcile-disclosure? v) => :boolean
  (and (object? v)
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
       (eq? (.ref v 'action-authorized?) #f)))

(define-type (FusedReconcileDisclosureType @ Type.)
  .element?: fused-reconcile-disclosure?)

(def (opt-ref obj key default)
  (if (and (object? obj) (.slot? obj key))
    (.ref obj key)
    default))

(def (split-csv-strings (text : :string))
  (if (string-empty? (string-trim text))
    '()
    (filter-map
     (lambda (part)
       (let ((s (string-trim part)))
         (and (not (string-empty? s)) s)))
     (string-split text #\,))))

(def (org-source-cut? v) => :boolean
  (and (object? v)
       (.slot? v 'kind)
       (eq? (.ref v 'kind) 'context.org-source.v1)
       (eq? (.ref v 'active?) #t)))

(def (parse-trust-role-strict (raw : :string) (context-id : :string))
  (let ((trimmed (string-trim raw)))
    (if (string-empty? trimmed)
      'observed-fact
      (let ((sym (string->symbol trimmed)))
        (unless (agentic-ai-lab-ai-agentic-context-trust-role? sym)
          (error "Invalid :MIN_TRUST_ROLE: in Org Context" context-id trimmed))
        sym))))

(def (parse-disclosure-floor-strict (raw : :string) (context-id : :string)) => :fixnum
  (let ((trimmed (string-trim raw)))
    (if (string-empty? trimmed)
      2
      (let ((n (string->number trimmed)))
        (unless (disclosure-floor? n)
          (error "Invalid :DISCLOSURE_FLOOR: in Org Context (expected 0..3)" context-id trimmed))
        n))))

(def (admit-org-element-graph org-input
                              (graph-id : :string)
                              (source-id : :string)
                              (generation : :fixnum)
                              catalog)
  (cond
   ((agentic-ai-lab-ai-agentic-context-org-element-graph-shape? org-input)
    org-input)
   ((and (pair? org-input) (every org-source-cut? org-input))
    (agentic-ai-lab-ai-agentic-context-org-element-graph
     (string->symbol (string-append "org-ctx/" graph-id))
     org-input #t))
   ((string? org-input)
    ;; Strictly Fail-Closed: admits Org text through canonical Orgize + OrgContractCatalog!
    (let ((cut (context-org-source source-id generation org-input #t catalog)))
      (agentic-ai-lab-ai-agentic-context-org-element-graph
       (string->symbol (string-append "org-ctx/" graph-id))
       (list cut) #t)))
   (else
    (error "org-context->obligation-graph expects OrgElementGraph, active OrgSource cuts, or Org text"
           org-input))))

;;; Pure, Fail-Closed single-source compiler from Org Context -> ObligationGraph.
(def (org-context->obligation-graph
      org-input
      graph-id: (graph-id : :string := "org-context-graph")
      source-id: (source-id : :string := "org-context.org")
      generation: (generation : :fixnum := 1)
      catalog: (catalog : :t := DefaultOrgContractCatalog)
      base-rule-config: (base-rule-config :~ agentic-ai-lab-ai-agentic-context-progressive-rule-config-shape? := AiAgenticContextProgressiveRuleConfig.)
      cut: (cut : :fixnum := 1)
      evidence: (evidence :~ list? := '())
      det-tasks: (det-tasks :~ list? := '())
      synthesis-holes: (synthesis-holes :~ list? := '())
      cedar-grant-live?: (cedar-grant-live? : :boolean := #t)
      mcp-manifest-healthy?: (mcp-manifest-healthy? : :boolean := #t)
      max-reconcile-steps: (max-reconcile-steps : :fixnum := 32))
  (let* ((elem-graph (admit-org-element-graph org-input graph-id source-id generation catalog))
         (rule-config
          (foldl (lambda (pair cfg)
                   (agentic-ai-lab-ai-agentic-context-parse-rule-overrides (cdr pair) cfg))
                 base-rule-config
                 (.ref elem-graph 'source-texts)))
         (all-nodes (map yuanxu-graph-node-payload (yuanxu-graph-nodes (.ref elem-graph 'graph))))
         (headlines (filter (lambda (n) (eq? (.ref n 'label) 'OrgHeadline)) all-nodes))
         (known-anchors (make-hash-table))
         (seen-ob-ids (make-hash-table))
         (seen-hyp-ids (make-hash-table))
         (ob-specs '())
         (hypotheses '()))
    (for-each
     (lambda (h)
       (let ((pid (string-trim (opt-ref h 'propertyId ""))))
         (unless (string-empty? pid)
           (hash-put! known-anchors pid (.ref h 'identity)))))
     headlines)
    ;; First pass: classify and validate every governed headline
    (for-each
     (lambda (h)
       (let* ((kind-raw (string-downcase (string-trim (opt-ref h 'obligationKind ""))))
              (req-ev (split-csv-strings (opt-ref h 'requiredEvidenceCsv "")))
              (min-role-raw (string-trim (opt-ref h 'minTrustRole "")))
              (contra-ev (split-csv-strings (opt-ref h 'contradictingEvidenceCsv "")))
              (has-gov-decl? (or (not (string-empty? kind-raw))
                                 (pair? req-ev)
                                 (not (string-empty? min-role-raw))
                                 (pair? contra-ev))))
         (when has-gov-decl?
           (let ((pid (string-trim (opt-ref h 'propertyId "")))
                 (title (string-trim (opt-ref h 'title "")))
                 (defeaters (split-csv-strings (opt-ref h 'activeDefeaters "")))
                 (premises (split-csv-strings (opt-ref h 'premiseIdsCsv "")))
                 (deps (split-csv-strings (opt-ref h 'dependsOnCsv ""))))
             (when (string-empty? pid)
               (error "Governed Org headline requires non-empty :ID:" title))
             (cond
              ((or (string-empty? kind-raw)
                   (equal? kind-raw "gate")
                   (equal? kind-raw "obligation"))
               (when (hash-get seen-ob-ids pid)
                 (error "Duplicate obligation :ID: in Org Context" pid))
               (hash-put! seen-ob-ids pid #t)
               (let ((min-role (parse-trust-role-strict min-role-raw pid))
                     (floor (parse-disclosure-floor-strict (opt-ref h 'disclosureFloorRaw "") pid)))
                 (set! ob-specs
                   (cons (list pid title req-ev deps defeaters premises min-role floor (.ref h 'identity))
                         ob-specs))))
              ((equal? kind-raw "hypothesis")
               (when (hash-get seen-hyp-ids pid)
                 (error "Duplicate hypothesis :ID: in Org Context" pid))
               (hash-put! seen-hyp-ids pid #t)
               (set! hypotheses
                 (cons (make-hypothesis
                        pid
                        (if (string-empty? title) pid title)
                        supporting-evidence-ids: req-ev
                        contradicting-evidence-ids: contra-ev
                        active-defeaters: defeaters)
                       hypotheses)))
              (else
               (error "Unsupported :OBLIGATION_KIND: in Org Context" pid kind-raw)))))))
     headlines)
    ;; Second pass: enforce Fail-Closed `:DEPENDS_ON:` integrity & materialize obligations
    (let* ((ordered-specs (reverse ob-specs))
           (obligations
            (map
             (lambda (sp)
               (with ([pid title req-ev deps defeaters premises min-role floor _qid] sp)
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
                evidence: evidence
                det-tasks: det-tasks
                synthesis-holes: synthesis-holes
                cedar-grant-live?: cedar-grant-live?
                mcp-manifest-healthy?: mcp-manifest-healthy?
                max-reconcile-steps: max-reconcile-steps)))
      (.o (:: @ OrgCompiledContextGraph.)
          (obligation-graph := og)
          (org-element-graph := elem-graph)
          (rule-config)
          (obligation->org-node := ob->org-node)
          (headline-count := (length headlines))
          (obligation-count := (length obligations))
          (hypothesis-count := (length hypotheses))))))

;;; Single-pass composed `gerbil-ascent` fixed-point solve combining
;;; `ascent-reconciler` (`ObligationGraph.`) and `funs-org-progressive-rules`
;;; (`OrgElementGraph` L0..L3 progressive disclosure + symbolic facet closure).
(def (fused-ascent-reconcile-and-disclose
      (compiled :~ org-compiled-context-graph?)
      obligation-graph: (obligation-graph : :t := #f)
      rule-config: (rule-config : :t := #f)
      focus-property-ids: (focus-property-ids :~ list? := '())
      defeater-property-ids: (defeater-property-ids :~ list? := '())
      drill-downs: (drill-downs :~ list? := '())
      case-signals: (case-signals :~ list? := '())
      source-filter: (source-filter :? :string := #f))
  (let* ((og (or obligation-graph (.ref compiled 'obligation-graph)))
         (_check-og (unless (obligation-graph? og)
                      (error "fused-ascent-reconcile-and-disclose requires an ObligationGraph" og)))
         (elem-graph (.ref compiled 'org-element-graph))
         (cfg (or rule-config (.ref compiled 'rule-config)))
         (ob->org (.ref compiled 'obligation->org-node))
         (ob-bundle (make-obligation-reconciler-bundle og))
         (pd-bundle (make-progressive-disclosure-bundle
                     elem-graph
                     (.o (rule-config := cfg)
                         (focus-property-ids)
                         (defeater-property-ids)
                         (drill-downs)
                         (case-signals)
                         (obligation-bundle := ob-bundle)
                         (obligation->org-node := ob->org))))
         (composed (relational-compose
                    (list (.ref ob-bundle 'fragment)
                          (.ref pd-bundle 'fragment))
                    2048 8192 8192))
         (solution (relational-solve (relational-admit composed)))
         (frontier (extract-reconcile-frontier-from-solution ob-bundle solution))
         (disclosure-graph (extract-disclosure-graph-from-solution pd-bundle solution))
         (rendered (agentic-ai-lab-ai-agentic-context-render-progressive-org
                    elem-graph disclosure-graph source-filter))
         (disclosures (.ref disclosure-graph 'headlineDisclosures))
         (max-h-depth (foldl (lambda (d acc) (max acc (.ref d 'depth))) 0 disclosures))
         (has-blocker? (or (pair? (.ref frontier 'blocked-on-human-obligations))
                           (not (.ref frontier 'governance-healthy?))))
         (max-depth (if has-blocker? 3 max-h-depth)))
    (.o (:: @ FusedReconcileDisclosure.)
        (obligation-graph := og)
        (org-element-graph := elem-graph)
        (frontier)
        (disclosure-graph)
        (rendered-progressive-org := rendered)
        (max-disclosure-depth := max-depth))))
