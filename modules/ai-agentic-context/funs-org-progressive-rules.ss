;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later
;;; ASCENT-driven Progressive Disclosure (`L0..L3` + Agent Drill-Down),
;;; Case-Driven Dynamic Org Facet Synthesis, Declarative Project Rule Overrides,
;;; and re-exports for Two-Zone Progressive Renderer & Two-Stage Org Repair.
(import (only-in :clan/poo/object .o .ref .slot? object?)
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
        (only-in :tao3k/agentic-ai-lab/modules/query/semantic/orgize-source-interface
                 org-source-element-graph org-source-element-field)
        "types.ss" "prototypes.ss" "funs-org-properties.ss"
        "funs-org-elements-gql.ss" "org-contract/elements.ss"
        "funs-org-progressive-render.ss" "funs-org-repair.ss")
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

(def (utf8-slice bytes start end)
  (using ((bytes :- :u8vector) (start :- :fixnum) (end :- :fixnum))
    (utf8->string (subu8vector bytes start end))))

(def (opt-ref opts key default)
  (using (key : :symbol)
    (if (and (object? opts) (.slot? opts key))
    (.ref opts key)
    default)))

(def (split-csv-symbols text)
  (using (text : :string)
    (if (string-empty? (string-trim text))
    '()
    (filter-map
     (lambda (part)
       (let ((s (string-trim part)))
         (and (not (string-empty? s)) (string->symbol s))))
     (string-split text #\,)))))

(def (org-facet-spec? v) => :boolean
  (if (agentic-ai-lab-ai-agentic-context-org-facet-spec-shape? v) #t #f))

(def (make-org-facet-spec
      facet-id
      instruction
      triggers: (triggers '())
      implies: (implies '()))
  (unless (and (symbol? facet-id) (string? instruction) (list? triggers) (list? implies))
    (error "Invalid OrgFacetSpec declaration" facet-id))
  (let ((spec (.o (:: @ AiAgenticContextOrgFacetSpec.)
                  (facet-id)
                  (triggers := (delete-duplicates/hash triggers))
                  (implies := (delete-duplicates/hash implies))
                  (instruction))))
    (unless (org-facet-spec? spec)
      (error "Invalid OrgFacetSpec declaration" facet-id))
    spec))

(def (upsert-facet-spec specs new-spec)
  (using ((specs : :list) (new-spec :~ org-facet-spec?))
    (let ((fid (.ref new-spec 'facet-id)))
    (if (find (lambda (s) (eq? (.ref s 'facet-id) fid)) specs)
      (map (lambda (s) (if (eq? (.ref s 'facet-id) fid) new-spec s)) specs)
      (append specs (list new-spec))))))

(def (parse-facet-form fid clauses)
  (using ((fid : :symbol) (clauses : :list))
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
    (make-org-facet-spec fid instruction triggers: triggers implies: implies))))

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
(def (merge-headline-facet-specs base-specs headlines)
  (using ((base-specs : :list) (headlines : :list))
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
   headlines)))

;;; Builds a signal-symbol -> (list of facet-id symbols) lookup table purely from
;;; data-driven `OrgFacetSpec.` objects (every facet-id also self-triggers).
(def (build-signal-index facet-specs)
  (using (facet-specs : :list)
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
    tbl)))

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
           (cascade-stale-rows
            (delete-duplicates/hash
             (filter-map (lambda (ref)
                           (let (idx (resolve-idx ref))
                             (and idx (list idx))))
                         (opt-ref options 'bitemporal-cascade-ids '()))))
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
                  (bitemporal_cascade_node (idx) cascade-stale-rows)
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
                  (bitemporal_cascade_h (idx))
                  (horizon_blocked_h (idx))
                  (disclose_candidate (idx depth))
                  (disclose_depth (idx depth))
                  (required_facet (facet)))
                 (export
                  (active_frontier_h active_frontier_h)
                  (peer_owned_h peer_owned_h)
                  (temporally_deferred_h temporally_deferred_h)
                  (temporally_escalated_h temporally_escalated_h)
                  (bitemporal_cascade_h bitemporal_cascade_h)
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
                 (rule (bitemporal_cascade_h ?h)
                       (bitemporal_cascade_node ?h)
                       (not (temporally_escalated_node ?h)))
                 (rule (horizon_blocked_h ?h)
                       (ob_org_link ?o ?h ?_)
                       (ob_horizon_blocked ?o))
                 ;; Stratum 4: Frontier, Temporal-Causality & Actor-scoped disclosure candidates (Slices 70, 71, 73, 75)
                 (rule (disclose_candidate ?x 0) (headline_node ?x ?_))
                 (rule (disclose_candidate ?x 1) (ready_todo ?x) (not (linked_discharged_h ?x)))
                 ;; Horizon-blocked downstream obligations compress strictly to L1 interface stubs!
                 (rule (disclose_candidate ?h 1) (horizon_blocked_h ?h))
                 ;; Cascade-stale downstream obligations compress strictly to L1 stubs (NO L3 explosion!)
                 (rule (disclose_candidate ?h 1) (bitemporal_cascade_h ?h))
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

(def (extract-disclosure-graph-from-solution (bundle :~ object?) solution)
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
         (cascade-h-set (make-hash-table))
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
      (for-each (lambda (r) (hash-put! cascade-h-set (car r) #t))
                (relational-query solution frag 'bitemporal_cascade_h))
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
                         ((hash-get cascade-h-set i) 'bitemporal-cascade-stale)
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
