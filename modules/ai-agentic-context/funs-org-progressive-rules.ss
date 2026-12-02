;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later
;;; ASCENT-driven Progressive Disclosure (`L0..L3` + Agent Drill-Down),
;;; Case-Driven Dynamic Org Facet Synthesis (replacing static templates),
;;; Declarative Project Rule Overrides, and Two-Stage Org Repair (~90% AST
;;; Auto-Repair at 0 tokens + ~10% Diagnostic-Guided Flash Repair Request).
(import (only-in :clan/poo/object .o .ref .slot? object?)
        (only-in :std/error exception->string)
        (only-in :std/list/list every find filter-map append-map delete-duplicates/hash)
        (only-in :std/string/misc string-trim string-prefix? string-contains)
        (only-in :tao3k/yuanxu/graph/types
                 yuanxu-graph-edges yuanxu-graph-edge-from yuanxu-graph-edge-to
                 yuanxu-graph-edge-kind yuanxu-graph-nodes yuanxu-graph-node-id
                 yuanxu-graph-node-payload)
        (only-in :gerbil-ascent/program/api
                 relational-fragment relational-compose relational-export
                 relational-admit relational-solve relational-query)
        (only-in :orgize/languages/org/modules/org-elements/values
                 org-element-graph-records)
        (only-in :orgize/languages/org/modules/org-elements/query
                 make-org-element-query-context org-element-property)
        (only-in :orgize/languages/org/modules/org-contract/source
                 org-source-contract-definitions)
        (only-in :orgize/languages/org/modules/org-contract/evaluation
                 org-contract-evaluate-definition)
        (only-in :orgize/languages/org/modules/org-contract/values
                 org-contract-definition-assertions
                 org-contract-assertion-id
                 org-contract-assertion-message
                 org-contract-assertion-fix
                 org-contract-result-assertion-id
                 org-contract-result-passed?)
        (only-in :tao3k/agentic-ai-lab/modules/query/semantic/orgize-source-interface
                 org-source-element-graph org-source-element-field)
        (only-in "funs-scope.ss" agentic-ai-lab-ai-agentic-context-digest)
        "types.ss" "objects.ss" "funs-org-properties.ss"
        "funs-org-elements-gql.ss" "org-contract/elements.ss")
(export make-org-facet-spec
        org-facet-spec?
        make-progressive-disclosure-bundle
        extract-disclosure-graph-from-solution
        agentic-ai-lab-ai-agentic-context-parse-rule-overrides
        agentic-ai-lab-ai-agentic-context-ascent-disclosure-graph
        agentic-ai-lab-ai-agentic-context-render-progressive-bundle
        agentic-ai-lab-ai-agentic-context-render-progressive-org
        agentic-ai-lab-ai-agentic-context-ast-auto-repair
        agentic-ai-lab-ai-agentic-context-repair-org)

(def (utf8-slice (bytes : :u8vector) (start : :fixnum) (end : :fixnum)) => :string
  (utf8->string (subu8vector bytes start end)))

(def (opt-ref opts key default)
  (if (and (object? opts) (.slot? opts key))
    (.ref opts key)
    default))

(def (split-csv-symbols (text : :string))
  (if (string-empty? (string-trim text))
    '()
    (filter-map
     (lambda (part)
       (let ((s (string-trim part)))
         (and (not (string-empty? s)) (string->symbol s))))
     (string-split text #\,))))

(def (org-facet-spec? v) => :boolean
  (agentic-ai-lab-ai-agentic-context-org-facet-spec-shape? v))

(def (make-org-facet-spec
      (facet-id : :symbol)
      (instruction : :string)
      triggers: (triggers :~ list? := '())
      implies: (implies :~ list? := '()))
  (let ((spec (.o (:: @ AiAgenticContextOrgFacetSpec.)
                  (facet-id)
                  (triggers := (delete-duplicates/hash triggers))
                  (implies := (delete-duplicates/hash implies))
                  (instruction))))
    (unless (org-facet-spec? spec)
      (error "Invalid OrgFacetSpec declaration" facet-id))
    spec))

(def (upsert-facet-spec (specs :~ list?) (new-spec :~ org-facet-spec?))
  (let ((fid (.ref new-spec 'facet-id)))
    (if (find (lambda (s) (eq? (.ref s 'facet-id) fid)) specs)
      (map (lambda (s) (if (eq? (.ref s 'facet-id) fid) new-spec s)) specs)
      (append specs (list new-spec)))))

(def (parse-facet-form (fid : :symbol) (clauses :~ list?))
  (let ((triggers '())
        (implies '())
        (instruction #f))
    (for-each
     (lambda (cl)
       (match cl
         (['triggers . syms]
          (unless (every symbol? syms)
            (error "Invalid triggers list in :org-progressive-rules facet" fid syms))
          (set! triggers (append triggers syms)))
         (['implies . syms]
          (unless (every symbol? syms)
            (error "Invalid implies list in :org-progressive-rules facet" fid syms))
          (set! implies (append implies syms)))
         (['instruction text]
          (unless (and (string? text) (> (string-length text) 0))
            (error "Invalid instruction in :org-progressive-rules facet" fid text))
          (set! instruction text))
         (_ (error "Unsupported clause in :org-progressive-rules facet" fid cl))))
     clauses)
    (unless (string? instruction)
      (error "Missing instruction in :org-progressive-rules facet" fid))
    (make-org-facet-spec fid instruction triggers: triggers implies: implies)))

;;; ---------------------------------------------------------------------------
;;; 1. Declarative Project Rule Overrides (`:org-progressive-rules`)
;;; ---------------------------------------------------------------------------

;; Reads inert `(split-line-watermark N)`, `(default-focus-depth 0..3)`,
;; `(require-sod-reviewer #t|#f)`, `(fold-thinking-by-default #t|#f)`,
;; `(allow-agent-drill-down #t|#f)`, `(facet <id> (triggers ...) (implies ...) (instruction "..."))`,
;; and `(implies <from> <to>)` forms from `#+begin_src scheme :org-progressive-rules`
;; blocks without `eval`.
(def (agentic-ai-lab-ai-agentic-context-parse-rule-overrides
      (org-text : :string)
      (base-config :~ agentic-ai-lab-ai-agentic-context-progressive-rule-config-shape? := AiAgenticContextProgressiveRuleConfig.))
  (unless (agentic-ai-lab-ai-agentic-context-progressive-rule-config-shape? base-config)
    (error "Invalid progressive rule override inputs"))
  (let* ((view (org-source-element-graph org-text))
         (blocks (filter (lambda (r)
                           (and (equal? (.ref r 'kind) "src-block")
                                (equal? (org-source-element-field r "language") "scheme")
                                (let (hk (org-source-element-field r "header-key"))
                                  (and (list? hk) (member "org-progressive-rules" hk)))))
                         (org-element-graph-records view)))
         (split-line-watermark (.ref base-config 'split-line-watermark))
         (default-focus-depth (.ref base-config 'default-focus-depth))
         (require-sod-reviewer? (.ref base-config 'require-sod-reviewer?))
         (fold-thinking-by-default? (.ref base-config 'fold-thinking-by-default?))
         (allow-agent-drill-down? (.ref base-config 'allow-agent-drill-down?))
         (facet-specs (opt-ref base-config 'facet-specs DefaultOrgFacetSpecs))
         (extra-implications (opt-ref base-config 'extra-implications '())))
    (for-each
     (lambda (blk)
       (let (body (or (org-source-element-field blk "body") ""))
         (call-with-input-string body
           (lambda (port)
             (let loop ()
               (let (form (read port))
                 (unless (eof-object? form)
                   (match form
                     (['split-line-watermark n]
                      (unless (and (exact-integer? n) (<= 50 n 100000))
                        (error "Invalid split-line-watermark in :org-progressive-rules" n))
                      (set! split-line-watermark n))
                     (['default-focus-depth d]
                      (unless (and (exact-integer? d) (<= 0 d 3))
                        (error "Invalid default-focus-depth in :org-progressive-rules" d))
                      (set! default-focus-depth d))
                     (['require-sod-reviewer b]
                      (unless (boolean? b)
                        (error "Invalid require-sod-reviewer in :org-progressive-rules" b))
                      (set! require-sod-reviewer? b))
                     (['fold-thinking-by-default b]
                      (unless (boolean? b)
                        (error "Invalid fold-thinking-by-default in :org-progressive-rules" b))
                      (set! fold-thinking-by-default? b))
                     (['allow-agent-drill-down b]
                      (unless (boolean? b)
                        (error "Invalid allow-agent-drill-down in :org-progressive-rules" b))
                      (set! allow-agent-drill-down? b))
                     (['facet fid . clauses]
                      (unless (symbol? fid)
                        (error "Invalid facet id in :org-progressive-rules" fid))
                      (set! facet-specs (upsert-facet-spec facet-specs (parse-facet-form fid clauses))))
                     (['implies from-id to-id]
                      (unless (and (symbol? from-id) (symbol? to-id))
                        (error "Invalid implies rule in :org-progressive-rules" form))
                      (set! extra-implications (append extra-implications (list (cons from-id to-id)))))
                     (_ (error "Unsupported declaration in :org-progressive-rules" form)))
                   (loop))))))))
     blocks)
    (let (cfg (.o (:: @ base-config)
                  (split-line-watermark)
                  (default-focus-depth)
                  (require-sod-reviewer?)
                  (fold-thinking-by-default?)
                  (allow-agent-drill-down?)
                  (facet-specs)
                  (extra-implications)))
      (unless (agentic-ai-lab-ai-agentic-context-progressive-rule-config-shape? cfg)
        (error "Invalid resulting progressive rule configuration"))
      cfg)))

;;; ---------------------------------------------------------------------------
;;; 2. Composable Data-Driven ASCENT Progressive Disclosure (`L0..L3`) & Facets
;;; ---------------------------------------------------------------------------

;;; Merges headline-level `:RULE_FACET:`, `:RULE_SIGNALS:`, and `:RULE_IMPLIES:`
;;; properties into the active data-driven facet specification catalog.
(def (merge-headline-facet-specs (base-specs :~ list?) (headlines :~ list?))
  (foldl
   (lambda (h acc)
     (let* ((rf (string-trim (opt-ref h 'ruleFacet "")))
            (sigs (split-csv-symbols (opt-ref h 'ruleSignalsCsv "")))
            (imps (split-csv-symbols (opt-ref h 'ruleImpliesCsv ""))))
       (if (string-empty? rf)
         acc
         (let* ((fid (string->symbol rf))
                (existing (find (lambda (s) (eq? (.ref s 'facet-id) fid)) acc))
                (instr (if existing
                         (.ref existing 'instruction)
                         (let ((t (string-trim (opt-ref h 'title ""))))
                           (if (string-empty? t)
                             (string-append "Enforce Org Context facet " rf ".")
                             t))))
                (merged-triggers (delete-duplicates/hash
                                  (append (if existing (.ref existing 'triggers) '()) sigs)))
                (merged-implies (delete-duplicates/hash
                                 (append (if existing (.ref existing 'implies) '()) imps))))
           (upsert-facet-spec
            acc
            (make-org-facet-spec fid instr
                                 triggers: merged-triggers
                                 implies: merged-implies))))))
   base-specs
   headlines))

;;; Builds a signal-symbol -> (list of facet-id symbols) lookup table purely from
;;; data-driven `OrgFacetSpec.` objects (every facet-id also self-triggers).
(def (build-signal-index (facet-specs :~ list?))
  (let ((tbl (make-hash-table-eq)))
    (for-each
     (lambda (spec)
       (let ((fid (.ref spec 'facet-id)))
         (for-each
          (lambda (sig)
            (let ((cur (or (hash-get tbl sig) '())))
              (unless (memq fid cur)
                (hash-put! tbl sig (append cur (list fid))))))
          (cons fid (.ref spec 'triggers)))))
     facet-specs)
    tbl))

(def (make-progressive-disclosure-bundle
      (elem-graph :~ agentic-ai-lab-ai-agentic-context-org-element-graph-shape?)
      (options : :t := #f))
  (let* ((cfg (or (opt-ref options 'rule-config #f) AiAgenticContextProgressiveRuleConfig.))
         (focus-props (opt-ref options 'focus-property-ids '()))
         (extra-defeater-props (opt-ref options 'defeater-property-ids '()))
         (drill-downs (if (.ref cfg 'allow-agent-drill-down?)
                        (opt-ref options 'drill-downs '())
                        '()))
         (case-signals (opt-ref options 'case-signals '()))
         (ob-bundle (opt-ref options 'obligation-bundle #f))
         (ob->org-alist (opt-ref options 'obligation->org-node #f))
         (graph (.ref elem-graph 'graph))
         (all-nodes (map yuanxu-graph-node-payload (yuanxu-graph-nodes graph)))
         (headlines (filter (lambda (n) (eq? (.ref n 'label) 'OrgHeadline)) all-nodes))
         (sources (filter (lambda (n) (eq? (.ref n 'label) 'OrgSource)) all-nodes))
         (links (filter (lambda (n) (eq? (.ref n 'label) 'OrgLink)) all-nodes))
         (base-specs (opt-ref cfg 'facet-specs DefaultOrgFacetSpecs))
         (facet-specs (merge-headline-facet-specs base-specs headlines))
         (extra-implications (opt-ref cfg 'extra-implications '()))
         (signal-idx (build-signal-index facet-specs))
         (idx-by-qid (make-hash-table))
         (idx-by-prop (make-hash-table))
         (node-by-idx (make-hash-table)))
    (let loop ((hs headlines) (i 0))
      (unless (null? hs)
        (let* ((h (car hs))
               (qid (.ref h 'identity))
               (pid (.ref h 'propertyId)))
          (hash-put! idx-by-qid qid i)
          (unless (string-empty? pid)
            (unless (hash-get idx-by-prop pid)
              (hash-put! idx-by-prop pid i)))
          (hash-put! node-by-idx i h)
          (loop (cdr hs) (+ i 1)))))
    (let* ((resolve-idx (lambda (id-or-prop)
                          (or (hash-get idx-by-prop id-or-prop)
                              (hash-get idx-by-qid id-or-prop))))
           (resolve-signal
            (lambda (sig strict?)
              (unless (symbol? sig)
                (error "ASCENT case signal must be a symbol" sig))
              (let ((hits (hash-get signal-idx sig)))
                (cond
                 ((pair? hits) hits)
                 (strict? (error "Unknown ASCENT case signal" sig))
                 (else '())))))
           ;; EDB 1: `(headline_node idx state_code)` where 0 = settled/ADR, 1 = todo, 2 = done
           (headline-rows
            (let loop ((hs headlines) (i 0) (acc '()))
              (if (null? hs) (reverse acc)
                (let* ((tt (.ref (car hs) 'todoType))
                       (sc (cond ((equal? tt "todo") 1)
                                 ((equal? tt "done") 2)
                                 (else 0))))
                  (loop (cdr hs) (+ i 1) (cons (list i sc) acc))))))
           ;; EDB 2: `(depends_edge from_idx to_idx)` & `(parent_edge parent_idx child_idx)`
           (depends-rows
            (filter-map
             (lambda (e)
               (and (eq? (yuanxu-graph-edge-kind e) 'DEPENDS_ON)
                    (let ((fi (hash-get idx-by-qid (yuanxu-graph-edge-from e)))
                          (ti (hash-get idx-by-qid (yuanxu-graph-edge-to e))))
                      (and fi ti (list fi ti)))))
             (yuanxu-graph-edges graph)))
           (parent-rows
            (filter-map
             (lambda (e)
               (and (eq? (yuanxu-graph-edge-kind e) 'PARENT_OF)
                    (let ((pi (hash-get idx-by-qid (yuanxu-graph-edge-from e)))
                          (ci (hash-get idx-by-qid (yuanxu-graph-edge-to e))))
                      (and pi ci (list pi ci)))))
             (yuanxu-graph-edges graph)))
           ;; Ready TODO indices via GQL ready-task resolver
           (ready-res (agentic-ai-lab-ai-agentic-context-ready-task-slices elem-graph))
           (ready-rows
            (filter-map
             (lambda (sl)
               (let (idx (hash-get idx-by-qid (.ref sl 'headlineIdentity)))
                 (and idx (list idx))))
             (.ref ready-res 'slices)))
           (focus-depth (if (.ref cfg 'fold-thinking-by-default?)
                          (.ref cfg 'default-focus-depth)
                          3))
           (focus-rows
            (filter-map
             (lambda (fid)
               (let (idx (resolve-idx fid))
                 (and idx (list idx focus-depth))))
             focus-props))
           (defeater-rows
            (delete-duplicates/hash
             (append
              (filter-map
               (lambda (h)
                 (and (not (string-empty? (.ref h 'activeDefeaters)))
                      (list (hash-get idx-by-qid (.ref h 'identity)))))
               headlines)
              (filter-map
               (lambda (did)
                 (let (idx (resolve-idx did))
                   (and idx (list idx))))
               extra-defeater-props))))
           (drill-rows
            (filter-map
             (lambda (pr)
               (let ((idx (resolve-idx (car pr)))
                     (lvl (cdr pr)))
                 (and idx (exact-integer? lvl) (<= 0 lvl 3)
                      (list idx lvl))))
             drill-downs))
           ;; EDB Case & AST signals resolved purely through data-driven facet triggers
           (over-watermark?
            (ormap (lambda (s) (>= (.ref s 'lineCount) (.ref cfg 'split-line-watermark)))
                   sources))
           (has-attach-links?
            (ormap (lambda (l) (equal? (.ref l 'protocol) "attachment")) links))
           (multi-todo? (>= (length (filter (lambda (r) (= (cadr r) 1)) headline-rows)) 2))
           (structural-signals
            (append
             (if over-watermark? '(over-watermark) '())
             (if has-attach-links? '(has-attachments) '())
             (if multi-todo? '(multi-step) '())
             (if (.ref cfg 'require-sod-reviewer?) '(sod-reviewer) '())
             (if (pair? defeater-rows) '(competing-hypotheses) '())))
           (signal-rows
            (delete-duplicates/hash
             (map list
                  (append
                   (append-map (lambda (s) (resolve-signal s #t)) case-signals)
                   (append-map (lambda (s) (resolve-signal s #f)) structural-signals)))))
           ;; Data-driven symbolic implication closure `(rule_implies from_facet to_facet)`
           (rule-implies-rows
            (delete-duplicates/hash
             (append
              (append-map
               (lambda (spec)
                 (let ((from-id (.ref spec 'facet-id)))
                   (map (lambda (to-id) (list from-id to-id)) (.ref spec 'implies))))
               facet-specs)
              (map (lambda (pr) (list (car pr) (cdr pr))) extra-implications))))
           (blocked-facet-rows
            (map list (resolve-signal 'competing-hypotheses #f)))
           ;; EDB: Headline-bound `:RULE_FACET:` declarations for autonomous active-frontier activation
           (headline-rule-facet-rows
            (let loop ((hs headlines) (i 0) (acc '()))
              (if (null? hs) (reverse acc)
                (let ((rf (string-trim (opt-ref (car hs) 'ruleFacet ""))))
                  (if (string-empty? rf)
                    (loop (cdr hs) (fx+ i 1) acc)
                    (loop (cdr hs) (fx+ i 1) (cons (list i (string->symbol rf)) acc)))))))
           ;; EDB: Multi-Agent Actor-Scoped peer ownership (`viewer-actor-id:`, Lean 4 Slice 71 Sec 2)
           (viewer-actor-raw (opt-ref options 'viewer-actor-id #f))
           (viewer-actor (and (string? viewer-actor-raw)
                              (let (s (string-trim viewer-actor-raw))
                                (and (not (string-empty? s)) s))))
           (headline-owner-actor
            (lambda (h)
              (let ((c-state (string-trim (opt-ref h 'claimState "")))
                    (c-owner (string-trim (opt-ref h 'claimOwnerActor "")))
                    (a-owner (string-trim (opt-ref h 'ownerAgentId ""))))
                (cond
                 ((and (equal? c-state "claimed-active") (not (string-empty? c-owner))) c-owner)
                 ((not (string-empty? a-owner)) a-owner)
                 (else "")))))
           (peer-owned-rows
            (if (not viewer-actor)
              '()
              (let loop ((hs headlines) (i 0) (acc '()))
                (if (null? hs) (reverse acc)
                  (let (own (headline-owner-actor (car hs)))
                    (if (and (not (string-empty? own)) (not (equal? own viewer-actor)))
                      (loop (cdr hs) (fx+ i 1) (cons (list i) acc))
                      (loop (cdr hs) (fx+ i 1) acc)))))))
           ;; EDB: Temporal Causality schedule & bitemporal causal-cone overrides (Lean 4 Slice 73)
           (deferred-rows
            (delete-duplicates/hash
             (filter-map (lambda (ref)
                           (let (idx (resolve-idx ref))
                             (and idx (list idx))))
                         (opt-ref options 'temporally-deferred-ids '()))))
           (escalated-rows
            (delete-duplicates/hash
             (filter-map (lambda (ref)
                           (let (idx (resolve-idx ref))
                             (and idx (list idx))))
                         (opt-ref options 'temporally-escalated-ids '()))))
           ;; Optional ObligationGraph <-> OrgHeadline link rows `(ob_idx headline_idx floor)`
           (ob-org-link-rows
            (if (not ob-bundle)
              '()
              (let ((og (.ref ob-bundle 'graph))
                    (ob->i (.ref ob-bundle 'ob->i)))
                (filter-map
                 (lambda (ob)
                   (let* ((oid (.ref ob 'obligation-id))
                          (oi (hash-get ob->i oid))
                          (mapped-ref (and (list? ob->org-alist)
                                           (let ((pr (assoc oid ob->org-alist)))
                                             (and pr (cdr pr)))))
                          (node-ref (or mapped-ref (opt-ref ob 'org-node-id #f) oid))
                          (hi (and (string? node-ref) (resolve-idx node-ref)))
                          (floor (opt-ref ob 'disclosure-floor 2)))
                     (and oi hi (list oi hi floor))))
                 (.ref og 'obligations)))))
           (frag
            (if ob-bundle
              (let ((ob-frag (.ref ob-bundle 'fragment)))
                (relational-fragment
                 (import
                  (ob_unsat (relational-export ob-frag 'obligation_unsatisfied))
                  (ob_active_frontier (relational-export ob-frag 'active_frontier_obligation))
                  (ob_horizon_blocked (relational-export ob-frag 'horizon_blocked_obligation))
                  (ob_blocked (relational-export ob-frag 'blocked_on_human))
                  (ob_discharged (relational-export ob-frag 'discharged_obligation)))
                 (source
                  (headline_node (idx state) headline-rows)
                  (depends_edge (from to) depends-rows)
                  (parent_edge (parent child) parent-rows)
                  (ready_todo (idx) ready-rows)
                  (focus_node (idx depth) focus-rows)
                  (defeated_node (idx) defeater-rows)
                  (drill_request (idx depth) drill-rows)
                  (peer_owned_node (idx) peer-owned-rows)
                  (temporally_deferred_node (idx) deferred-rows)
                  (temporally_escalated_node (idx) escalated-rows)
                  (case_signal (facet) signal-rows)
                  (headline_rule_facet (h_idx facet) headline-rule-facet-rows)
                  (rule_implies (from_facet to_facet) rule-implies-rows)
                  (blocked_trigger_facet (facet) blocked-facet-rows)
                  (ob_org_link (ob_idx h_idx floor) ob-org-link-rows))
                 (private
                  (linked_discharged_h (idx))
                  (active_frontier_h (idx))
                  (peer_owned_h (idx))
                  (temporally_deferred_h (idx))
                  (temporally_escalated_h (idx))
                  (horizon_blocked_h (idx))
                  (disclose_candidate (idx depth))
                  (disclose_depth (idx depth))
                  (required_facet (facet)))
                 (export
                  (active_frontier_h active_frontier_h)
                  (peer_owned_h peer_owned_h)
                  (temporally_deferred_h temporally_deferred_h)
                  (temporally_escalated_h temporally_escalated_h)
                  (horizon_blocked_h horizon_blocked_h)
                  (linked_discharged_h linked_discharged_h)
                  (disclose_depth disclose_depth)
                  (required_facet required_facet))
                 ;; Stratum 3: Obligation frontier classification mapped onto Org headlines
                 (rule (linked_discharged_h ?h)
                       (ob_org_link ?o ?h ?_)
                       (ob_discharged ?o))
                 (rule (active_frontier_h ?h)
                       (ob_org_link ?o ?h ?_)
                       (ob_active_frontier ?o))
                 (rule (peer_owned_h ?h)
                       (active_frontier_h ?h)
                       (peer_owned_node ?h))
                 (rule (temporally_deferred_h ?h)
                       (temporally_deferred_node ?h)
                       (not (linked_discharged_h ?h)))
                 (rule (temporally_escalated_h ?h)
                       (temporally_escalated_node ?h))
                 (rule (horizon_blocked_h ?h)
                       (ob_org_link ?o ?h ?_)
                       (ob_horizon_blocked ?o))
                 ;; Stratum 4: Frontier, Temporal-Causality & Actor-scoped disclosure candidates (Slices 70, 71, 73)
                 (rule (disclose_candidate ?x 0) (headline_node ?x ?_))
                 (rule (disclose_candidate ?x 1) (ready_todo ?x) (not (linked_discharged_h ?x)))
                 ;; Horizon-blocked downstream obligations compress strictly to L1 interface stubs!
                 (rule (disclose_candidate ?h 1) (horizon_blocked_h ?h))
                 ;; Peer-owned active-frontier obligations compress to L1 stubs for other viewers!
                 (rule (disclose_candidate ?h 1) (peer_owned_h ?h))
                 ;; Future SCHEDULED obligations fold to L1 until valid-time arrives!
                 (rule (disclose_candidate ?h 1) (temporally_deferred_h ?h))
                 (rule (disclose_candidate ?x ?d) (focus_node ?x ?d))
                 (rule (disclose_candidate ?dep 2)
                       (focus_node ?x ?_) (depends_edge ?x ?dep) (headline_node ?dep 0))
                 (rule (disclose_candidate ?dep 1)
                       (focus_node ?x ?_) (depends_edge ?x ?dep))
                 ;; ONLY viewer-owned/unassigned, non-deferred active-frontier obligations expand to their floor!
                 (rule (disclose_candidate ?h ?floor)
                       (ob_org_link ?o ?h ?floor)
                       (ob_active_frontier ?o)
                       (not (peer_owned_node ?h))
                       (not (temporally_deferred_node ?h)))
                 ;; Safety dominance: active defeaters, human blockers, overdue DEADLINEs, and
                 ;; dirty/incomparable bitemporal causal cones unconditionally force L3!
                 (rule (disclose_candidate ?x 3) (defeated_node ?x))
                 (rule (disclose_candidate ?p 3) (parent_edge ?p ?c) (defeated_node ?c))
                 (rule (disclose_candidate ?x 3) (temporally_escalated_node ?x))
                 (rule (disclose_candidate ?p 3) (parent_edge ?p ?c) (temporally_escalated_node ?c))
                 (rule (disclose_candidate ?h 3)
                       (ob_org_link ?o ?h ?_)
                       (ob_blocked ?o))
                 (rule (disclose_candidate ?p 3)
                       (parent_edge ?p ?h)
                       (ob_org_link ?o ?h ?_)
                       (ob_blocked ?o))
                 (rule (disclose_candidate ?x ?d) (drill_request ?x ?d))
                 ;; Stratum 5: Unique maximum disclosure depth per headline
                 (rule (disclose_depth ?x ?d)
                       (headline_node ?x ?_)
                       (reduce ?d (max ?cand) (disclose_candidate ?x ?cand)))
                 ;; Autonomous active-frontier facet triggering (scoped to viewer's active nodes)!
                 (rule (required_facet ?f) (case_signal ?f))
                 (rule (required_facet ?f)
                       (headline_rule_facet ?h ?f)
                       (active_frontier_h ?h)
                       (not (peer_owned_node ?h)))
                 (rule (required_facet ?f)
                       (blocked_trigger_facet ?f)
                       (ob_org_link ?o ?_ ?_)
                       (ob_blocked ?o))
                 (rule (required_facet ?to)
                       (required_facet ?from)
                       (rule_implies ?from ?to))))
              (relational-fragment
               (import)
               (source
                (headline_node (idx state) headline-rows)
                (depends_edge (from to) depends-rows)
                (parent_edge (parent child) parent-rows)
                (ready_todo (idx) ready-rows)
                (focus_node (idx depth) focus-rows)
                (defeated_node (idx) defeater-rows)
                (drill_request (idx depth) drill-rows)
                (case_signal (facet) signal-rows)
                (rule_implies (from_facet to_facet) rule-implies-rows))
               (private
                (disclose_candidate (idx depth))
                (disclose_depth (idx depth))
                (required_facet (facet)))
               (export
                (disclose_depth disclose_depth)
                (required_facet required_facet))
               (rule (disclose_candidate ?x 0) (headline_node ?x ?_))
               (rule (disclose_candidate ?x 1) (ready_todo ?x))
               (rule (disclose_candidate ?x ?d) (focus_node ?x ?d))
               (rule (disclose_candidate ?dep 2)
                     (focus_node ?x ?_) (depends_edge ?x ?dep) (headline_node ?dep 0))
               (rule (disclose_candidate ?dep 1)
                     (focus_node ?x ?_) (depends_edge ?x ?dep))
               (rule (disclose_candidate ?x 3) (defeated_node ?x))
               (rule (disclose_candidate ?p 3) (parent_edge ?p ?c) (defeated_node ?c))
               (rule (disclose_candidate ?x ?d) (drill_request ?x ?d))
               (rule (disclose_depth ?x ?d)
                     (headline_node ?x ?_)
                     (reduce ?d (max ?cand) (disclose_candidate ?x ?cand)))
               (rule (required_facet ?f) (case_signal ?f))
               (rule (required_facet ?to)
                     (required_facet ?from)
                     (rule_implies ?from ?to))))))
      (.o (kind := 'agentic-ai-lab.ai-agentic-context.progressive-disclosure-bundle.v1)
          (fragment := frag)
          (has-obligation-bundle? := (and ob-bundle #t))
          (viewer-actor-id := viewer-actor)
          (headlines)
          (node-by-idx)
          (facet-specs)
          (rule-config := cfg)))))

(def (extract-disclosure-graph-from-solution bundle solution)
  (let* ((frag (.ref bundle 'fragment))
         (has-ob? (opt-ref bundle 'has-obligation-bundle? #f))
         (viewer-actor (opt-ref bundle 'viewer-actor-id #f))
         (headlines (.ref bundle 'headlines))
         (node-by-idx (.ref bundle 'node-by-idx))
         (facet-specs (.ref bundle 'facet-specs))
         (depth-rows (relational-query solution frag 'disclose_depth))
         (facet-rows (relational-query solution frag 'required_facet))
         (active-h-set (make-hash-table))
         (peer-h-set (make-hash-table))
         (deferred-h-set (make-hash-table))
         (escalated-h-set (make-hash-table))
         (horizon-h-set (make-hash-table))
         (discharged-h-set (make-hash-table))
         (depth-by-idx (make-hash-table))
         (derived-facets (delete-duplicates/hash (map car facet-rows))))
    (for-each (lambda (r) (hash-put! depth-by-idx (car r) (cadr r))) depth-rows)
    (when has-ob?
      (for-each (lambda (r) (hash-put! active-h-set (car r) #t))
                (relational-query solution frag 'active_frontier_h))
      (for-each (lambda (r) (hash-put! peer-h-set (car r) #t))
                (relational-query solution frag 'peer_owned_h))
      (for-each (lambda (r) (hash-put! deferred-h-set (car r) #t))
                (relational-query solution frag 'temporally_deferred_h))
      (for-each (lambda (r) (hash-put! escalated-h-set (car r) #t))
                (relational-query solution frag 'temporally_escalated_h))
      (for-each (lambda (r) (hash-put! horizon-h-set (car r) #t))
                (relational-query solution frag 'horizon_blocked_h))
      (for-each (lambda (r) (hash-put! discharged-h-set (car r) #t))
                (relational-query solution frag 'linked_discharged_h)))
    (let* ((headlineDisclosures
            (let loop ((i 0) (acc '()))
              (if (= i (length headlines))
                (reverse acc)
                (let* ((h (hash-get node-by-idx i))
                       (depth (or (hash-get depth-by-idx i) 0))
                       (levelSymbol (vector-ref '#(L0 L1 L2 L3) depth))
                       (frontierRole
                        (cond
                         ((hash-get escalated-h-set i) 'temporally-escalated)
                         ((hash-get deferred-h-set i) 'temporally-deferred)
                         ((hash-get peer-h-set i) 'peer-owned)
                         ((hash-get active-h-set i) 'active-frontier)
                         ((hash-get horizon-h-set i) 'horizon-blocked)
                         ((hash-get discharged-h-set i) 'discharged)
                         (else 'settled)))
                       (ownerActor
                        (let ((c-state (string-trim (opt-ref h 'claimState "")))
                              (c-owner (string-trim (opt-ref h 'claimOwnerActor "")))
                              (a-owner (string-trim (opt-ref h 'ownerAgentId ""))))
                          (cond
                           ((and (equal? c-state "claimed-active") (not (string-empty? c-owner))) c-owner)
                           ((not (string-empty? a-owner)) a-owner)
                           (else ""))))
                       (identity (.ref h 'identity))
                       (sourceId (.ref h 'sourceId))
                       (propertyId (.ref h 'propertyId))
                       (title (.ref h 'title)))
                  (loop (fx+ i 1)
                        (cons (.o identity sourceId propertyId title depth levelSymbol
                                  frontierRole ownerActor)
                              acc))))))
           ;; Preserve deterministic declaration order for registered facets,
           ;; plus append any purely implied custom facet symbols cleanly.
           (registered-triggered
            (let loop ((specs facet-specs) (code 1) (acc '()))
              (if (null? specs)
                (reverse acc)
                (let* ((spec (car specs))
                       (fid (.ref spec 'facet-id)))
                  (if (memq fid derived-facets)
                    (loop (cdr specs) (+ code 1)
                          (cons (.o (facetCode := code)
                                    (facetId := fid)
                                    (flashInstruction := (.ref spec 'instruction)))
                                acc))
                    (loop (cdr specs) (+ code 1) acc))))))
           (known-ids (map (lambda (s) (.ref s 'facet-id)) facet-specs))
           (extra-triggered
            (let loop ((fs (filter (lambda (f) (not (memq f known-ids))) derived-facets))
                       (code (+ 1 (length facet-specs)))
                       (acc '()))
              (if (null? fs)
                (reverse acc)
                (let ((fid (car fs)))
                  (loop (cdr fs) (+ code 1)
                        (cons (.o (facetCode := code)
                                  (facetId := fid)
                                  (flashInstruction := (string-append "Satisfy implied Org facet "
                                                                      (symbol->string fid) ".")))
                              acc))))))
           (triggeredFacets (append registered-triggered extra-triggered))
           (flashGuidancePrompt
            (if (null? triggeredFacets)
              "Keep minimal Org turn structure; no extra structural facets triggered."
              (string-join
               (map (lambda (f)
                      (string-append "- [" (symbol->string (.ref f 'facetId)) "]: "
                                     (.ref f 'flashInstruction)))
                    triggeredFacets)
               "\n")))
           (kind 'agentic-ai-lab.ai-agentic-context.ascent-disclosure-graph.v1)
           (action-authorized? #f))
      (.o kind headlineDisclosures triggeredFacets flashGuidancePrompt
          action-authorized?))))

(def (agentic-ai-lab-ai-agentic-context-ascent-disclosure-graph
      (elem-graph :~ agentic-ai-lab-ai-agentic-context-org-element-graph-shape?)
      (options : :t := #f))
  (let* ((bundle (make-progressive-disclosure-bundle elem-graph options))
         (program (relational-compose (list (.ref bundle 'fragment)) 1024 4096 4096))
         (solution (relational-solve (relational-admit program))))
    (extract-disclosure-graph-from-solution bundle solution)))

;;; ---------------------------------------------------------------------------
;;; 3. Two-Zone KV-Prefix-Stable Progressive Org Renderer & Omission Receipt
;;;    (Orgize Parser-Owned Thinking-Block Spans + Lean 4 Slice 70)
;;; ---------------------------------------------------------------------------

(def (format-l0-headline h (depth-sym : :symbol)) => :string
  (let ((stars (make-string (.ref h 'level) #\*))
        (kw (if (string-empty? (.ref h 'todoKeyword)) ""
              (string-append " " (.ref h 'todoKeyword))))
        (prio (if (string-empty? (.ref h 'priority)) ""
                (string-append " [#" (.ref h 'priority) "]")))
        (tags (if (string-empty? (.ref h 'tagsCsv)) ""
                (string-append " " (.ref h 'tagsCsv))))
        (pid (if (string-empty? (.ref h 'propertyId)) "unanchored" (.ref h 'propertyId))))
    (string-append stars kw prio " " (.ref h 'title) tags
                   "  ;; [ID: " pid " | " (symbol->string depth-sym) "]\n")))

;;; Extracts official Orgize parser-owned `#+BEGIN_THINKING ... #+END_THINKING`
;;; `special-block` UTF-8 byte spans `(start . end)` sorted by `start`.
(def (extract-orgize-thinking-spans (org-text : :string)) => :list
  (let* ((view (org-source-element-graph org-text))
         (spans
          (filter-map
           (lambda (r)
             (and (equal? (.ref r 'kind) "special-block")
                  (let (nm (org-source-element-field r "name"))
                    (and (string? nm) (string-ci=? (string-trim nm) "THINKING")))
                  (cons (.ref r 'start) (.ref r 'end))))
           (org-element-graph-records view))))
    (list-sort (lambda (a b) (fx< (car a) (car b))) spans)))

;;; Folds `#+BEGIN_THINKING` blocks strictly via Orgize AST byte spans (ZERO
;;; line-splitting / regex!). Returns `(values folded-text saved-bytes folded?)`.
(def (fold-thinking-blocks-via-orgize-ast
      (bytes : :u8vector)
      (hstart : :fixnum)
      (own-end : :fixnum)
      (thinking-spans : :list))
  (let* ((local-spans
          (filter (lambda (sp) (and (fx>= (car sp) hstart) (fx<= (cdr sp) own-end)))
                  thinking-spans))
         (stub "#+BEGIN_THINKING [folded at L2; request drill-down L3 to inspect]\n#+END_THINKING\n")
         (stub-len (u8vector-length (string->utf8 stub))))
    (if (null? local-spans)
      (values (utf8-slice bytes hstart own-end) 0 #f)
      (let loop ((rest local-spans) (cursor hstart) (parts '()) (saved 0))
        (if (null? rest)
          (let* ((tail (if (fx< cursor own-end) (utf8-slice bytes cursor own-end) ""))
                 (final-parts (reverse (cons tail parts))))
            (values (string-join final-parts "") saved #t))
          (let* ((sp (car rest))
                 (ts (car sp))
                 (te (cdr sp))
                 (pre (if (fx< cursor ts) (utf8-slice bytes cursor ts) ""))
                 (orig-len (fx- te ts))
                 (delta (if (fx> orig-len stub-len) (fx- orig-len stub-len) 0)))
            (loop (cdr rest) te (cons stub (cons pre parts)) (fx+ saved delta))))))))

(defstruct progressive-render-item
  (source-id property-id qid depth frontier-role owner-actor priority-rank
   doc-order own-raw-bytes chunk chunk-bytes folded-thinking? saved-thinking
   l1-chunk l1-bytes shed?)
  final: #t)

(def (org-priority-rank (prio : :string)) => :fixnum
  (let (p (string-upcase (string-trim prio)))
    (cond
     ((equal? p "A") 0)
     ((equal? p "B") 1)
     ((equal? p "C") 2)
     (else 3))))

(def (format-l1-stub h (frole : :symbol) (owner-actor : :string) (deps-csv : :string)
                     (items : :list) (budget-note : :string)) => :string
  (let* ((wait-line
          (cond
           ((and (eq? frole 'peer-owned) (not (string-empty? owner-actor)))
            (string-append ";; OWNED_BY: " owner-actor "\n"))
           ((eq? frole 'temporally-deferred)
            (string-append ";; SCHEDULED_DEFERRED: "
                           (if (string-empty? (.ref h 'scheduledRaw)) "future" (.ref h 'scheduledRaw))
                           "\n"))
           ((and (eq? frole 'horizon-blocked) (not (string-empty? deps-csv)))
            (string-append ";; WAITING_ON: " deps-csv "\n"))
           (else "")))
         (sched (if (string-empty? (.ref h 'scheduledRaw)) ""
                  (string-append "SCHEDULED: " (.ref h 'scheduledRaw) "\n")))
         (deadl (if (string-empty? (.ref h 'deadlineRaw)) ""
                  (string-append "DEADLINE: " (.ref h 'deadlineRaw) "\n")))
         (checklist (if (null? items) ""
                      (string-append
                       (string-join
                        (map (lambda (it) (string-append "- [ ] " (.ref it 'itemText)))
                             items)
                        "\n")
                       "\n"))))
    (string-append (format-l0-headline h 'L1) wait-line budget-note sched deadl checklist)))

(def (agentic-ai-lab-ai-agentic-context-render-progressive-bundle
      (elem-graph :~ agentic-ai-lab-ai-agentic-context-org-element-graph-shape?)
      disclosure-graph
      (source-filter :? :string := #f)
      (max-disclosed-bytes :? :fixnum := #f))
  (unless (and (object? disclosure-graph)
               (.slot? disclosure-graph 'headlineDisclosures))
    (error "Invalid progressive Org render inputs"))
  (let* ((graph (.ref elem-graph 'graph))
         (source-map (.ref elem-graph 'source-texts))
         (all-nodes (map yuanxu-graph-node-payload (yuanxu-graph-nodes graph)))
         (items-by-h (make-hash-table))
         (depth-by-qid (make-hash-table))
         (role-by-qid (make-hash-table))
         (owner-by-qid (make-hash-table))
         (guidance (opt-ref disclosure-graph 'flashGuidancePrompt ""))
         (raw-total-bytes 0)
         (disclosed-slice-bytes 0)
         (budget-shed-count 0)
         (doc-seq 0)
         (all-items-rev '())
         (omission-entries-rev '()))
    (for-each
     (lambda (d)
       (hash-put! depth-by-qid (.ref d 'identity) (.ref d 'depth))
       (hash-put! role-by-qid (.ref d 'identity) (opt-ref d 'frontierRole 'settled))
       (hash-put! owner-by-qid (.ref d 'identity) (opt-ref d 'ownerActor "")))
     (.ref disclosure-graph 'headlineDisclosures))
    (for-each
     (lambda (n)
       (when (eq? (.ref n 'label) 'OrgListItem)
         (let (hid (.ref n 'headlineId))
           (unless (string-empty? hid)
             (hash-put! items-by-h hid
                        (append (or (hash-get items-by-h hid) '()) (list n)))))))
     all-nodes)
    (let* ((selected-sources
            (filter (lambda (pr) (or (not source-filter) (equal? (car pr) source-filter)))
                    source-map))
           ;; Zone 1: Frozen Immutable Document Topology Index (KV-Prefix Stable across
           ;; turns, viewers, attestation ledger commits, AND budget shedding — Slices 70–72!)
           (internal-ledger-headline?
            (lambda (h)
              (equal? (string-trim (opt-ref h 'attestationLedger "")) "imported-gates")))
           (zone1-sections
            (map
             (lambda (pr)
               (let* ((sid (car pr))
                      (src-headlines
                       (list-sort (lambda (a b) (< (.ref a 'byteStart) (.ref b 'byteStart)))
                                  (filter (lambda (n)
                                            (and (eq? (.ref n 'label) 'OrgHeadline)
                                                 (equal? (.ref n 'sourceId) sid)
                                                 (not (internal-ledger-headline? n))))
                                          all-nodes)))
                      (outline-lines
                       (map (lambda (h)
                              (let* ((pid (if (string-empty? (.ref h 'propertyId)) "unanchored" (.ref h 'propertyId)))
                                     (d1 (string-trim (opt-ref h 'dependsOnCsv "")))
                                     (d2 (string-trim (opt-ref h 'afterCsv "")))
                                     (deps (cond
                                            ((string-empty? d1) d2)
                                            ((string-empty? d2) d1)
                                            (else (string-append d1 "," d2)))))
                                (string-append ";;   - " pid ": " (.ref h 'title)
                                               (if (string-empty? deps) "" (string-append " [deps: " deps "]")))))
                            src-headlines)))
                 (string-append ";; Map: " sid "\n" (string-join outline-lines "\n"))))
             selected-sources))
           (zone1-prefix-text
            (string-append ";; === ZONE 1: FROZEN TOPOLOGY PREFIX (KV-CACHE STABLE) ===\n"
                           (string-join zone1-sections "\n")
                           "\n"))
           (zone1-prefix-digest
            (agentic-ai-lab-ai-agentic-context-digest (list 'progressive-zone1.v1 zone1-prefix-text)))
           (budget-note-str
            (if (and (fixnum? max-disclosed-bytes) (fx> max-disclosed-bytes 0))
              (string-append ";; BUDGET_SHED: max-disclosed-bytes="
                             (number->string max-disclosed-bytes)
                             "; request drill-down L3\n")
              ""))
           ;; Pass 1: Build per-headline rendered items (with precomputed L1 fallback for L2 nodes)
           (source-item-groups
            (map
             (lambda (pr)
               (let* ((sid (car pr))
                      (txt (cdr pr))
                      (bytes (string->utf8 txt))
                      (thinking-spans (extract-orgize-thinking-spans txt))
                      (src-headlines
                       (list-sort (lambda (a b) (< (.ref a 'byteStart) (.ref b 'byteStart)))
                                  (filter (lambda (n)
                                            (and (eq? (.ref n 'label) 'OrgHeadline)
                                                 (equal? (.ref n 'sourceId) sid)
                                                 (not (internal-ledger-headline? n))))
                                          all-nodes))))
                 (set! raw-total-bytes (fx+ raw-total-bytes (u8vector-length bytes)))
                 (let ((items
                        (let loop ((hs src-headlines) (acc '()))
                          (if (null? hs) (reverse acc)
                            (let* ((h (car hs))
                                   (hstart (.ref h 'byteStart))
                                   (hend (.ref h 'byteEnd))
                                   (first-child
                                    (find (lambda (c) (< hstart (.ref c 'byteStart) hend))
                                          (cdr hs)))
                                   (own-end (if first-child (.ref first-child 'byteStart) hend))
                                   (own-raw-bytes (max 0 (fx- own-end hstart)))
                                   (qid (.ref h 'identity))
                                   (pid (if (string-empty? (.ref h 'propertyId)) "unanchored" (.ref h 'propertyId)))
                                   (depth (or (hash-get depth-by-qid qid) 0))
                                   (frole (or (hash-get role-by-qid qid) 'settled))
                                   (owner-actor (or (hash-get owner-by-qid qid) ""))
                                   (d1 (string-trim (opt-ref h 'dependsOnCsv "")))
                                   (d2 (string-trim (opt-ref h 'afterCsv "")))
                                   (deps-csv (cond
                                              ((string-empty? d1) d2)
                                              ((string-empty? d2) d1)
                                              (else (string-append d1 "," d2))))
                                   (unchecked-its
                                    (filter (lambda (it)
                                              (and (< (.ref it 'byteStart) own-end)
                                                   (equal? (.ref it 'checkboxState) "unchecked")))
                                            (or (hash-get items-by-h qid) '())))
                                   (l1-fallback
                                    (format-l1-stub h frole owner-actor deps-csv unchecked-its budget-note-str))
                                   (l1-fallback-bytes (u8vector-length (string->utf8 l1-fallback))))
                              (let-values (((chunk folded-thinking? saved-thinking)
                                            (case depth
                                              ((0) (values (format-l0-headline h 'L0) #f 0))
                                              ((1) (values (format-l1-stub h frole owner-actor deps-csv unchecked-its "")
                                                           #f 0))
                                              ((2)
                                               (let-values (((ftxt saved-b f?)
                                                             (fold-thinking-blocks-via-orgize-ast bytes hstart own-end thinking-spans)))
                                                 (values ftxt f? saved-b)))
                                              (else (values (utf8-slice bytes hstart own-end) #f 0)))))
                                (let* ((chunk-bytes (u8vector-length (string->utf8 chunk)))
                                       (item (make-progressive-render-item
                                              sid pid qid depth frole owner-actor
                                              (org-priority-rank (.ref h 'priority))
                                              doc-seq own-raw-bytes
                                              chunk chunk-bytes folded-thinking? saved-thinking
                                              l1-fallback l1-fallback-bytes #f)))
                                  (set! doc-seq (fx+ doc-seq 1))
                                  (set! disclosed-slice-bytes (fx+ disclosed-slice-bytes chunk-bytes))
                                  (set! all-items-rev (cons item all-items-rev))
                                  (loop (cdr hs) (cons item acc)))))))))
                   (cons sid items))))
             selected-sources)))
      ;; Pass 2: Safety-Monotone Deterministic Context Budget Shedding (Slice 71 Sec 3)
      ;; NEVER sheds `depth >= 3` safety/defeater/blocker/drill-down nodes!
      (when (and (fixnum? max-disclosed-bytes)
                 (fx> max-disclosed-bytes 0)
                 (fx> disclosed-slice-bytes max-disclosed-bytes))
        (let* ((l2-candidates
                (filter (lambda (it)
                          (using (it : progressive-render-item)
                            (and (fx= (progressive-render-item-depth it) 2)
                                 (fx> (progressive-render-item-chunk-bytes it)
                                      (progressive-render-item-l1-bytes it)))))
                        all-items-rev))
               ;; Shed lowest priority first (`priority-rank` descending), breaking ties by latest doc-order
               (ordered-shed
                (list-sort
                 (lambda (a b)
                   (using ((a : progressive-render-item) (b : progressive-render-item))
                     (let ((pa (progressive-render-item-priority-rank a))
                           (pb (progressive-render-item-priority-rank b)))
                       (if (not (fx= pa pb))
                         (fx> pa pb)
                         (fx> (progressive-render-item-doc-order a)
                              (progressive-render-item-doc-order b))))))
                 l2-candidates)))
          (let loop ((rest ordered-shed))
            (when (and (pair? rest) (fx> disclosed-slice-bytes max-disclosed-bytes))
              (let ((it (car rest)))
                (using (it : progressive-render-item)
                  (let* ((old-b (progressive-render-item-chunk-bytes it))
                         (new-b (progressive-render-item-l1-bytes it))
                         (delta (fx- old-b new-b)))
                    (set! (progressive-render-item-depth it) 1)
                    (set! (progressive-render-item-chunk it) (progressive-render-item-l1-chunk it))
                    (set! (progressive-render-item-chunk-bytes it) new-b)
                    (set! (progressive-render-item-folded-thinking? it) #f)
                    (set! (progressive-render-item-shed? it) #t)
                    (set! disclosed-slice-bytes (fx- disclosed-slice-bytes delta))
                    (set! budget-shed-count (fx+ budget-shed-count 1)))))
              (loop (cdr rest))))))
      ;; Pass 3: Emit Zone-2 sources + Complete Omission Receipt + Compression Metrics
      (let* ((rendered-sources
              (map
               (lambda (grp)
                 (let ((sid (car grp))
                       (items (cdr grp)))
                   (for-each
                    (lambda (it)
                      (using (it : progressive-render-item)
                        (let* ((depth (progressive-render-item-depth it))
                               (frole (progressive-render-item-frontier-role it))
                               (shed? (progressive-render-item-shed? it))
                               (folded? (progressive-render-item-folded-thinking? it))
                               (saved-bytes
                                (cond
                                 ((fx< depth 2)
                                  (max 0 (fx- (progressive-render-item-own-raw-bytes it)
                                              (progressive-render-item-chunk-bytes it))))
                                 ((and (fx= depth 2) folded?)
                                  (progressive-render-item-saved-thinking it))
                                 (else 0))))
                          (when (or (fx< depth 2) (and (fx= depth 2) folded?))
                            (let ((reason
                                   (cond
                                    (shed? 'budget-shed-l1)
                                    ((and (fx= depth 0) (eq? frole 'discharged)) 'discharged-l0)
                                    ((fx= depth 0) 'unfocused-l0)
                                    ((and (fx= depth 1) (eq? frole 'peer-owned)) 'peer-owned-l1)
                                    ((and (fx= depth 1) (eq? frole 'horizon-blocked)) 'horizon-blocked-l1)
                                    ((fx= depth 1) 'summary-l1)
                                    (else 'thinking-folded-l2))))
                              (set! omission-entries-rev
                                (cons (.o (property-id := (progressive-render-item-property-id it))
                                          (source-id := (progressive-render-item-source-id it))
                                          (depth)
                                          (level := (vector-ref '#(L0 L1 L2 L3) depth))
                                          (reason)
                                          (omitted-bytes := saved-bytes)
                                          (drill-down-level := 3))
                                      omission-entries-rev)))))))
                    items)
                   (string-append ";; Source: " sid "\n"
                                  (string-join (map progressive-render-item-chunk items) ""))))
               source-item-groups))
             (omission-entries (reverse omission-entries-rev))
             (omitted-total-bytes (max 0 (fx- raw-total-bytes disclosed-slice-bytes)))
             (compression-pct
              (if (fx> raw-total-bytes 0)
                (quotient (* omitted-total-bytes 100) raw-total-bytes)
                0))
             (guidance-section
              (if (and (string? guidance) (not (string-empty? (string-trim guidance))))
                (string-append ";; Active Facet Guidance:\n" guidance "\n")
                ""))
             (omission-lines
              (map (lambda (e)
                     (string-append ";; OMIT " (.ref e 'property-id)
                                    " level=" (symbol->string (.ref e 'level))
                                    " reason=" (symbol->string (.ref e 'reason))
                                    " saved=" (number->string (.ref e 'omitted-bytes)) "B"
                                    " drill=(" (.ref e 'property-id) " . 3)"))
                   omission-entries))
             (omission-section
              (if (null? omission-lines)
                ";; === OMISSION RECEIPT: 0 folded nodes (full L3 resolution) ===\n"
                (string-append ";; === OMISSION RECEIPT (" (number->string (length omission-entries))
                               " folded nodes | slice=" (number->string disclosed-slice-bytes)
                               "B / raw=" (number->string raw-total-bytes)
                               "B | saved=" (number->string compression-pct) "%"
                               (if (fx> budget-shed-count 0)
                                 (string-append " | budget-shed=" (number->string budget-shed-count))
                                 "")
                               ") ===\n"
                               (string-join omission-lines "\n") "\n")))
             (zone2-frontier-text
              (string-append ";; === ZONE 2: ACTIVE FRONTIER & PROGRESSIVE DISCLOSURE ===\n"
                             guidance-section
                             (string-join rendered-sources "\n")
                             "\n"
                             omission-section))
             (full-rendered (string-append zone1-prefix-text zone2-frontier-text))
             (total-rendered-bytes (u8vector-length (string->utf8 full-rendered))))
        (.o (kind := 'agentic-ai-lab.ai-agentic-context.progressive-render-bundle.v1)
            (rendered-progressive-org := full-rendered)
            (zone1-prefix-text)
            (zone1-prefix-digest)
            (zone2-frontier-text)
            (omission-receipt := omission-entries)
            (raw-org-bytes := raw-total-bytes)
            (disclosed-slice-bytes)
            (total-rendered-bytes)
            (omitted-bytes := omitted-total-bytes)
            (compression-ratio-pct := compression-pct)
            (budget-max-bytes := max-disclosed-bytes)
            (budget-shed-count)
            (action-authorized? := #f))))))

(def (agentic-ai-lab-ai-agentic-context-render-progressive-org
      (elem-graph :~ agentic-ai-lab-ai-agentic-context-org-element-graph-shape?)
      disclosure-graph
      (source-filter :? :string := #f)
      (max-disclosed-bytes :? :fixnum := #f))
  (.ref (agentic-ai-lab-ai-agentic-context-render-progressive-bundle
         elem-graph disclosure-graph source-filter max-disclosed-bytes)
        'rendered-progressive-org))

;;; ---------------------------------------------------------------------------
;;; 4. Two-Stage Org Repair Pipeline (~90% AST Auto-Repair + ~10% Flash Request)
;;; ---------------------------------------------------------------------------

(def (headline-line? trimmed)
  (and (> (string-length trimmed) 0)
       (char=? (string-ref trimmed 0) #\*)))

(def (normalize-headline-line line fixes-box)
  ;; 1) Ensure space after leading `*+` (`*TODO Title` -> `* TODO Title`)
  ;; 2) Ensure trailing `:` on malformed end tag (`* Title :ATTACH` -> `* Title :ATTACH:`)
  (let* ((len (string-length line))
         (stars-end (let loop ((i 0))
                      (if (and (< i len) (char=? (string-ref line i) #\*))
                        (loop (+ i 1)) i)))
         (step1
          (if (and (> stars-end 0) (< stars-end len)
                   (not (char-whitespace? (string-ref line stars-end))))
            (begin
              (set-box! fixes-box (cons 'normalized-headline-star-space (unbox fixes-box)))
              (string-append (substring line 0 stars-end) " "
                             (substring line stars-end len)))
            line))
         (trimmed-end (string-trim step1))
         (last-space (let loop ((i (- (string-length trimmed-end) 1)))
                       (cond ((< i 0) #f)
                             ((char-whitespace? (string-ref trimmed-end i)) i)
                             (else (loop (- i 1))))))
         (tail-tok (and last-space
                        (substring trimmed-end (+ last-space 1) (string-length trimmed-end)))))
    (if (and tail-tok
             (> (string-length tail-tok) 1)
             (char=? (string-ref tail-tok 0) #\:)
             (not (char=? (string-ref tail-tok (- (string-length tail-tok) 1)) #\:))
             (let loop ((i 1))
               (or (= i (string-length tail-tok))
                   (let (ch (string-ref tail-tok i))
                     (and (or (char-alphabetic? ch) (char-numeric? ch)
                              (memv ch '(#\_ #\@ #\# #\% #\:)))
                          (loop (+ i 1)))))))
      (begin
        (set-box! fixes-box (cons 'normalized-headline-tag-colon (unbox fixes-box)))
        (string-append trimmed-end ":"))
      step1)))

(def (normalize-checkbox-line line fixes-box)
  ;; Normalizes `-[x] foo`, `- [x] foo`, `- [] foo` -> `- [X] foo`, `- [ ] foo`
  (let* ((len (string-length line))
         (indent-end (let loop ((i 0))
                       (if (and (< i len) (char=? (string-ref line i) #\space))
                         (loop (+ i 1)) i)))
         (indent (substring line 0 indent-end))
         (rest (substring line indent-end len)))
    (cond
     ((or (string-prefix? "- [x] " rest) (string-prefix? "-[x] " rest)
          (string-prefix? "- [X]" rest) (string-prefix? "-[X] " rest))
      (let* ((rb (string-index rest #\]))
             (tail (string-trim (substring rest (+ rb 1) (string-length rest))))
             (fixed (string-append indent "- [X] " tail)))
        (unless (equal? fixed line)
          (set-box! fixes-box (cons 'normalized-checkbox-token (unbox fixes-box))))
        fixed))
     ((or (string-prefix? "- [] " rest) (string-prefix? "-[] " rest)
          (string-prefix? "-[ ] " rest))
      (let* ((rb (string-index rest #\]))
             (tail (string-trim (substring rest (+ rb 1) (string-length rest)))))
        (set-box! fixes-box (cons 'normalized-checkbox-token (unbox fixes-box)))
        (string-append indent "- [ ] " tail)))
     (else line))))

(def (recompute-all-cookies org-text fixes-box)
  (let* ((bytes (string->utf8 org-text))
         (view (org-source-element-graph org-text))
         (records (list-sort (lambda (a b) (< (.ref a 'start) (.ref b 'start)))
                             (org-element-graph-records view)))
         (by-id (make-hash-table))
         (cookies (filter (lambda (r) (equal? (.ref r 'kind) "statistics-cookie")) records))
         (items (filter (lambda (r)
                          (and (equal? (.ref r 'kind) "item")
                               (org-source-element-field r "checkbox")))
                        records)))
    (for-each (lambda (r) (hash-put! by-id (.ref r 'id) r)) records)
    (if (null? cookies)
      org-text
      ;; Patch from right to left so earlier byte offsets remain exact!
      (foldl
       (lambda (cookie current-text)
         (let* ((hid (.ref cookie 'parent))
                (owned-items
                 (filter (lambda (it)
                           (let loop ((pid (.ref it 'parent)))
                             (and pid
                                  (let (p (hash-get by-id pid))
                                    (and p (if (member (.ref p 'kind) '("headline" "inlinetask"))
                                             (= (.ref p 'id) hid)
                                             (loop (.ref p 'parent))))))))
                         items)))
           (if (null? owned-items)
             current-text
             (let* ((total-cnt (length owned-items))
                    (done-cnt
                     (length (filter (lambda (it)
                                       (let (cb (org-source-element-field it "checkbox"))
                                         (or (equal? cb "X") (equal? cb "x"))))
                                     owned-items)))
                    (old-val (or (org-source-element-field cookie "value") ""))
                    (new-val
                     (if (string-contains old-val "%")
                       (string-append "[" (number->string (quotient (* done-cnt 100) total-cnt)) "%]")
                       (string-append "[" (number->string done-cnt) "/" (number->string total-cnt) "]"))))
               (if (equal? old-val new-val)
                 current-text
                 (let (cbytes (string->utf8 current-text))
                   (set-box! fixes-box (cons 'recomputed-statistics-cookie (unbox fixes-box)))
                   (string-append (utf8-slice cbytes 0 (.ref cookie 'start))
                                  new-val
                                  (utf8-slice cbytes (.ref cookie 'end)
                                              (u8vector-length cbytes)))))))))
       org-text
       (reverse cookies)))))

(def (agentic-ai-lab-ai-agentic-context-ast-auto-repair
      raw-org-text (defaults #f))
  (unless (string? raw-org-text)
    (error "AST auto-repair requires raw Org text"))
  (let ((fixes-box (box '()))
        (lines (string-split raw-org-text #\newline)))
    ;; Structural line-state pass:
    ;; - Converts nested `:THINKING: ... :END:` inside `:RESULTS:` into `#+BEGIN_THINKING ... #+END_THINKING`
    ;; - Closes unclosed `:PROPERTIES:`, `:RESULTS:`, `#+BEGIN_THINKING`, `#+BEGIN_SRC` before next headline / EOF
    ;; - Normalizes headline stars/tags and checkbox markers inside prose (never inside `src-block`!)
    (let loop ((rest lines)
               (in-src? #f)
               (open-drawer #f)       ;; 'properties | 'results | 'other | #f
               (in-nested-thinking? #f)
               (in-special-thinking? #f)
               (out '()))
      (if (null? rest)
        (let* ((closed-out
                (let* ((o1 (if in-src?
                             (begin
                               (set-box! fixes-box (cons 'closed-unterminated-src-block (unbox fixes-box)))
                               (cons "#+END_SRC" out))
                             out))
                       (o2 (if (or in-nested-thinking? in-special-thinking?)
                             (begin
                               (set-box! fixes-box (cons 'closed-unterminated-thinking-block (unbox fixes-box)))
                               (cons "#+END_THINKING" o1))
                             o1))
                       (o3 (if open-drawer
                             (begin
                               (set-box! fixes-box (cons 'closed-unterminated-drawer (unbox fixes-box)))
                               (cons ":END:" o2))
                             o2)))
                  (reverse o3)))
               (joined (let (s (string-join closed-out "\n"))
                         (if (or (string-empty? s)
                                 (char=? (string-ref s (- (string-length s) 1)) #\newline))
                           s (string-append s "\n"))))
               ;; Inject missing root `:PROPERTIES:` when caller supplies `defaults`
               (with-root
                (if (not (object? defaults))
                  joined
                  (let* ((props (agentic-ai-lab-ai-agentic-context-org-properties joined))
                         (root-props (filter (lambda (p) (eq? (.ref p 'container-kind) 'OrgFile)) props))
                         (has-root-key?
                          (lambda (k)
                            (find (cut agentic-ai-lab-ai-agentic-context-org-property-key? <> k) root-props))))
                    (if (pair? root-props)
                      joined
                      (let ((rid (opt-ref defaults 'root-id #f))
                            (cid (opt-ref defaults 'contract-id #f))
                            (crev (opt-ref defaults 'contract-revision "1"))
                            (proj (opt-ref defaults 'project-id #f)))
                        (if (and rid cid proj (not (has-root-key? "ID")))
                          (begin
                            (set-box! fixes-box (cons 'synthesized-root-property-drawer (unbox fixes-box)))
                            (string-append ":PROPERTIES:\n"
                                           ":ID: " rid "\n"
                                           ":CONTRACT_ID: " cid "\n"
                                           ":CONTRACT_REVISION: " crev "\n"
                                           ":GITOPS_PROJECT: " proj "\n"
                                           ":END:\n"
                                           joined))
                          joined))))))
               (cookie-fixed (recompute-all-cookies with-root fixes-box))
               (repairedOrg cookie-fixed)
               (appliedFixes (delete-duplicates/hash (reverse (unbox fixes-box))))
               (repaired? (pair? appliedFixes))
               (kind 'agentic-ai-lab.ai-agentic-context.ast-auto-repair.v1))
          (org-source-element-graph repairedOrg)
          (.o kind repaired? appliedFixes repairedOrg))
        (let* ((line (car rest))
               (trimmed (string-trim line)))
          (cond
           ;; Inside `#+BEGIN_SRC ... #+END_SRC`: preserve verbatim until `#+END_SRC`.
           ;; Only treat a `* ` line as an escaped headline if NO closing `#+END_SRC`
           ;; exists later before EOF (avoids corrupting Markdown/Org bullets inside src blocks).
           (in-src?
            (cond
             ((string-prefix? "#+end_src" (string-downcase trimmed))
              (loop (cdr rest) #f open-drawer in-nested-thinking? in-special-thinking?
                    (cons line out)))
             ((and (headline-line? trimmed)
                   (not (ormap (lambda (ahead)
                                 (string-prefix? "#+end_src" (string-downcase (string-trim ahead))))
                               (cdr rest))))
              (set-box! fixes-box (cons 'closed-unterminated-src-block (unbox fixes-box)))
              (loop rest #f open-drawer in-nested-thinking? in-special-thinking?
                    (cons "#+END_SRC" out)))
             (else
              (loop (cdr rest) #t open-drawer in-nested-thinking? in-special-thinking?
                    (cons line out)))))
           ;; Start of source block
           ((string-prefix? "#+begin_src" (string-downcase trimmed))
            (loop (cdr rest) #t open-drawer in-nested-thinking? in-special-thinking?
                  (cons line out)))
           ;; Headline encountered while a drawer or thinking block was left open -> close before headline!
           ((and (headline-line? trimmed)
                 (or open-drawer in-nested-thinking? in-special-thinking?))
            (let* ((o1 (if (or in-nested-thinking? in-special-thinking?)
                         (begin
                           (set-box! fixes-box (cons 'closed-unterminated-thinking-block (unbox fixes-box)))
                           (cons "#+END_THINKING" out))
                         out))
                   (o2 (if open-drawer
                         (begin
                           (set-box! fixes-box (cons 'closed-unterminated-drawer (unbox fixes-box)))
                           (cons ":END:" o1))
                         o1)))
              (loop rest #f #f #f #f o2)))
           ;; Nested `:THINKING:` drawer accidentally written inside `:RESULTS:` -> convert to `#+BEGIN_THINKING`!
           ((and (eq? open-drawer 'results) (string-ci=? trimmed ":THINKING:"))
            (set-box! fixes-box (cons 'rewrote-nested-thinking-drawer-to-special-block (unbox fixes-box)))
            (loop (cdr rest) #f 'results #t #f (cons "#+BEGIN_THINKING" out)))
           ;; Matching `:END:` for converted nested `:THINKING:` -> emit `#+END_THINKING` keeping `:RESULTS:` open!
           ((and in-nested-thinking? (string-ci=? trimmed ":END:"))
            (loop (cdr rest) #f open-drawer #f #f (cons "#+END_THINKING" out)))
           ((string-ci=? trimmed "#+BEGIN_THINKING")
            (loop (cdr rest) #f open-drawer in-nested-thinking? #t (cons line out)))
           ((string-ci=? trimmed "#+END_THINKING")
            (loop (cdr rest) #f open-drawer #f #f (cons line out)))
           ((string-ci=? trimmed ":PROPERTIES:")
            (loop (cdr rest) #f 'properties #f in-special-thinking? (cons line out)))
           ((string-ci=? trimmed ":RESULTS:")
            (loop (cdr rest) #f 'results #f in-special-thinking? (cons line out)))
           ((string-ci=? trimmed ":END:")
            (loop (cdr rest) #f #f #f in-special-thinking? (cons line out)))
           ((headline-line? trimmed)
            (loop (cdr rest) #f #f #f #f
                  (cons (normalize-headline-line line fixes-box) out)))
           (else
            (loop (cdr rest) #f open-drawer in-nested-thinking? in-special-thinking?
                  (cons (if open-drawer line (normalize-checkbox-line line fixes-box))
                        out)))))))))

(def (evaluate-inline-org-contracts org-text)
  (let* ((view (org-source-element-graph org-text))
         (defs (org-source-contract-definitions view))
         (failures '()))
    (for-each
     (lambda (d)
       (let* ((scope-id (if (eq? (.ref d 'scope) 'document) 0 (.ref d 'source-scope-id)))
              (results (org-contract-evaluate-definition d view scope-id))
              (assertions (org-contract-definition-assertions d)))
         (for-each
          (lambda (res)
            (unless (org-contract-result-passed? res)
              (let* ((aid (org-contract-result-assertion-id res))
                     (adecl (find (lambda (a) (equal? (org-contract-assertion-id a) aid))
                                  assertions))
                     (assertionId aid)
                     (message (or (and adecl (org-contract-assertion-message adecl))
                                  (string-append "Failed inline Org Contract assertion: " aid)))
                     (fixHint (or (and adecl (org-contract-assertion-fix adecl))
                                  "Update the Org section to satisfy the declared org-elements expectation.")))
                (set! failures (cons (.o assertionId message fixHint) failures)))))
          results)))
     defs)
    (reverse failures)))

(def (agentic-ai-lab-ai-agentic-context-repair-org
      source-id generation raw-org-text
      (defaults #f) (catalog DefaultOrgContractCatalog))
  (unless (and (string? source-id) (< 0 (string-length source-id) 257)
               (exact-integer? generation) (<= 1 generation 65534)
               (string? raw-org-text))
    (error "Invalid two-stage Org repair inputs"))
  (let* ((stage1 (agentic-ai-lab-ai-agentic-context-ast-auto-repair raw-org-text defaults))
         (repairedOrg (.ref stage1 'repairedOrg))
         (appliedFixes (.ref stage1 'appliedFixes)))
    (with-catch
     (lambda (exn)
       (let* ((diagnostic (exception->string exn))
              (offendingSlice (if (> (string-length repairedOrg) 2048)
                                (substring repairedOrg 0 2048)
                                repairedOrg))
              (sourceId (string-copy source-id))
              (fixHint "Resolve the Org Contract schema/property gap in this bounded slice using Flash.")
              (flashRepairRequest
               (.o kind: 'agentic-ai-lab.ai-agentic-context.flash-repair-request.v1
                   sourceId offendingSlice diagnostic fixHint))
              (kind 'agentic-ai-lab.ai-agentic-context.org-repair-receipt.v1)
              (accepted? #f)
              (stage 'needs-flash-semantic-repair)
              (sourceCut #f)
              (action-authorized? #f))
         (.o kind accepted? stage repairedOrg appliedFixes
             sourceCut flashRepairRequest action-authorized?)))
     (lambda ()
       (let ((cut (context-org-source source-id generation repairedOrg #t catalog))
             (inline-failures (evaluate-inline-org-contracts repairedOrg)))
         (if (pair? inline-failures)
           (let* ((first-f (car inline-failures))
                  (diagnostic (.ref first-f 'message))
                  (fixHint (.ref first-f 'fixHint))
                  (offendingSlice (if (> (string-length repairedOrg) 2048)
                                    (substring repairedOrg 0 2048)
                                    repairedOrg))
                  (sourceId (string-copy source-id))
                  (flashRepairRequest
                   (.o kind: 'agentic-ai-lab.ai-agentic-context.flash-repair-request.v1
                       sourceId offendingSlice diagnostic fixHint inlineFailures: inline-failures))
                  (kind 'agentic-ai-lab.ai-agentic-context.org-repair-receipt.v1)
                  (accepted? #f)
                  (stage 'needs-flash-semantic-repair)
                  (sourceCut #f)
                  (action-authorized? #f))
             (.o kind accepted? stage repairedOrg appliedFixes
                 sourceCut flashRepairRequest action-authorized?))
           (let ((kind 'agentic-ai-lab.ai-agentic-context.org-repair-receipt.v1)
                 (accepted? #t)
                 (stage (if (.ref stage1 'repaired?) 'ast-auto-repaired 'clean-as-is))
                 (sourceCut cut)
                 (flashRepairRequest #f)
                 (action-authorized? #f))
             (.o kind accepted? stage repairedOrg appliedFixes
                 sourceCut flashRepairRequest action-authorized?))))))))
