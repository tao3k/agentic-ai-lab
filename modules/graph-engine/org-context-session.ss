;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Pure Org-as-Context Session Engine & POO-Free Wire / JSON Projection
;;; (`modules/graph-engine/org-context-session.ss`).
;;;
;;; INVARIANT: 100% PURE functional / POO — ZERO disk I/O, ZERO SQLite
;;; (Yuanxu INV-6 compliant; real confined filesystem & WAL execution lives in
;;; optional `features/sqlite-turso/org-workspace-host.ss`).
;;;
;;; Unifies Stages 1–5 behind one cohesive immutable session abstraction:
;;;   1. `open-org-context-session`: resolves `OrgImportGraph.`, compiles
;;;      `ObligationGraph.`, and runs single-pass fused `gerbil-ascent`
;;;      `ObligationGraph × DisclosureGraph` solving.
;;;   2. `org-context-session-with-evidence` / `org-context-session-with-signals`:
;;;      advances cut / evidence / focus / case-signals immutably and re-solves.
;;;   3. `org-context-session-apply-edits` / `org-context-session-project-frontier`:
;;;      runs parser-verified Orgize `org-edit` writebacks gated by universal
;;;      contracts + Slice 62 anti-downgrade + Slice 63 discharge-backed `DONE`,
;;;      emitting inert `marlin-handoff` payloads (`runtime-executed?: #f`).
;;;   4. `org-context-session->wire-alist` & `org-context-session->json-string`:
;;;      flat POO-free wire alist & native `:std/encoding/json` projection for
;;;      CLI, IDE, and `marlin-agent-core` host consumers.

(import (only-in :clan/poo/object .def .o .ref .slot? object?)
        (only-in :clan/poo/type Type. define-type)
        (only-in :std/encoding/json json->string)
        (only-in :std/list/list every filter find)
        (only-in :tao3k/agentic-ai-lab/modules/ai-agentic-context/types
                 agentic-ai-lab-ai-agentic-context-trust-role?)
        (only-in :tao3k/agentic-ai-lab/modules/ai-agentic-context/org-contract/elements
                 DefaultOrgContractCatalog)
        (only-in :tao3k/agentic-ai-lab/modules/ai-agentic-context/org-contract/layers
                 org-context-layer-graph?
                 normalize-confined-org-path)
        (only-in :tao3k/agentic-ai-lab/modules/temporal-causality/time/objects
                 agentic-ai-lab-temporal-instant
                 agentic-ai-lab-temporal-axes)
        (only-in :tao3k/agentic-ai-lab/modules/temporal-causality/time/bitemporal-cone
                 agentic-ai-lab-bitemporal-cone-assess)
        "obligation-graph.ss"
        "org-context-compiler.ss"
        "org-context-writeback.ss"
        "org-fleet-coordinator.ss")

(export OrgContextSession.
        OrgContextSessionType
        org-context-session?
        open-org-context-session
        org-context-session-with-evidence
        org-context-session-with-signals
        org-context-session-apply-edits
        org-context-session-project-frontier
        org-context-session-advance-from-writeback
        org-context-session->wire-alist
        org-context-session->turn-packet
        org-context-session->json-string)

(def (opt-ref obj key default)
  (using (key : :symbol)
    (if (and (object? obj) (.slot? obj key))
    (.ref obj key)
    default)))

(.def OrgContextSession.
  (kind := 'agentic-ai-lab.graph-engine.org-context-session.v1)
  (action-authorized? := #f))

(def (org-context-session? v) => :boolean
  (if (and (object? v)
           (every (lambda (k) (.slot? v k))
                  '(kind entry-path entry-org-text entry-doc-digest
                    import-graph compiled-context-graph fused-disclosure
                    source-resolver catalog extra-contract-definitions
                    evidence case-signals focus-property-ids
                    defeater-property-ids drill-downs cut generation
                    action-authorized?))
           (eq? (.ref v 'kind) 'agentic-ai-lab.graph-engine.org-context-session.v1)
           (string? (.ref v 'entry-path))
           (string? (.ref v 'entry-org-text))
           (string? (.ref v 'entry-doc-digest))
           (org-compiled-context-graph? (.ref v 'compiled-context-graph))
           (fused-reconcile-disclosure? (.ref v 'fused-disclosure))
           (exact-integer? (.ref v 'cut))
           (exact-integer? (.ref v 'generation))
           (eq? (.ref v 'action-authorized?) #f))
    #t #f))

(define-type (OrgContextSessionType @ Type.)
  .element?: org-context-session?)

(def +org-session-clock-domain+ "agentic-ai-lab.graph-engine.bitemporal.v1")

;;; Built-in always-on bi-temporal (`valid-time × knowledge-time`) causal-cone
;;; assessment for every `OrgContextSession.` solve/evidence/writeback step.
(def (assess-session-bitemporal-cone entry-path cut discharged-ids (mutations '()))
  (using ((entry-path :- :string) (discharged-ids :- :list))
    (let* ((eff-cut (if (and (exact-integer? cut) (> cut 0)) cut 1))
         (sealed-ev (agentic-ai-lab-temporal-instant
                     (string-append "org-session:ev:sealed:" (number->string eff-cut))
                     +org-session-clock-domain+ 1 "graph-engine:org-session" 'observed))
         (sealed-ig (agentic-ai-lab-temporal-instant
                     (string-append "org-session:ig:sealed:" (number->string eff-cut))
                     +org-session-clock-domain+ 1 "graph-engine:org-session" 'observed))
         (query-ev (agentic-ai-lab-temporal-instant
                    (string-append "org-session:ev:query:" (number->string eff-cut))
                    +org-session-clock-domain+ eff-cut "graph-engine:org-session" 'observed))
         (query-ig (agentic-ai-lab-temporal-instant
                    (string-append "org-session:ig:query:" (number->string eff-cut))
                    +org-session-clock-domain+ eff-cut "graph-engine:org-session" 'observed))
         (s-axes (agentic-ai-lab-temporal-axes "org-session:sealed" sealed-ev sealed-ig #f))
         (q-axes (agentic-ai-lab-temporal-axes "org-session:query" query-ev query-ig #f))
         (deps (if (pair? discharged-ids)
                 (map (lambda (x) (if (symbol? x) (symbol->string x) x)) discharged-ids)
                 (list entry-path))))
    (agentic-ai-lab-bitemporal-cone-assess
     (string-append "org-session:cone:" entry-path ":" (number->string eff-cut))
     deps s-axes q-axes mutations))))

(def (fused-discharged-ids fused)
  (using (fused :~ object?)
    (map (lambda (o) (.ref o 'obligation-id))
       (.ref (.ref fused 'frontier) 'discharged-obligations))))

(def (append-causal-trajectory prev-log event-kind cut generation discharged-ids cone-receipt)
  (using ((cut :- :fixnum) (generation :- :fixnum) (discharged-ids :- :list) (cone-receipt :~ object?))
    (let ((res
         (append
          (if (list? prev-log) prev-log '())
          (list (list->hash-table
                 (list (cons "event" (if (symbol? event-kind) (symbol->string event-kind) event-kind))
                       (cons "cut" cut)
                       (cons "generation" generation)
                       (cons "discharged_count" (length discharged-ids))
                       (cons "bitemporal_cone_digest" (.ref cone-receipt 'semantic-digest))
                       (cons "cone_dirty" (.ref cone-receipt 'cone-dirty?))))))))
    (using (res :- :list) res))))

(def (resolve-entry-text-from-import-graph ig)
  (using (ig :~ org-context-layer-graph?)
    (let* ((entry (.ref ig 'entry-path))
         (cut (find (lambda (c) (equal? (.ref c 'identity) entry))
                    (.ref ig 'ordered-cuts))))
    (unless cut
      (error "OrgContextLayerGraph missing entry cut" entry))
    (.ref cut 'source))))

;;; Opens a pure immutable `OrgContextSession.` from either an `OrgContextLayerGraph.`,
;;; an `OrgContextLayer.`, or `(entry-path, entry-org-text, source-resolver:)`.
(def (open-org-context-session
      entry-path
      entry-org-text: (entry-org-text #f)
      import-graph: (import-graph #f)
      layer-graph: (layer-graph #f)
      context-layer: (context-layer #f)
      source-resolver: (source-resolver #f)
      catalog: (catalog DefaultOrgContractCatalog)
      extra-contract-definitions: (extra-contract-definitions '())
      evidence: (evidence '())
      case-signals: (case-signals '())
      focus-property-ids: (focus-property-ids '())
      defeater-property-ids: (defeater-property-ids '())
      drill-downs: (drill-downs '())
      viewer-actor-id: (viewer-actor-id #f)
      max-disclosed-bytes: (max-disclosed-bytes #f)
      external-attestations: (external-attestations '())
      query-valid-time: (query-valid-time #f)
      query-knowledge-time: (query-knowledge-time #f)
      bitemporal-mutations: (bitemporal-mutations '())
      temporal-mutations: (temporal-mutations '())
      ledger-mode: (ledger-mode 'inline)
      cut: (cut 1)
      generation: (generation 1)
      cedar-grant-live?: (cedar-grant-live? #t)
      mcp-manifest-healthy?: (mcp-manifest-healthy? #t))
  (let* ((canonical-entry (normalize-confined-org-path "" entry-path))
         (supplied-lg (or layer-graph import-graph))
         (input-source
          (cond
           ((org-context-layer-graph? supplied-lg) supplied-lg)
           (context-layer context-layer)
           ((string? entry-org-text) entry-org-text)
           ((procedure? source-resolver) (source-resolver canonical-entry))
           (else (error "open-org-context-session requires entry-org-text, layer-graph, context-layer, or source-resolver"
                        canonical-entry))))
         (compiled
          (org-context->obligation-graph
           input-source
           graph-id: (string-append "session:" canonical-entry)
           source-id: canonical-entry
           generation: generation
           catalog: catalog
           source-resolver: source-resolver
           extra-contract-definitions: extra-contract-definitions
           cut: cut
           evidence: evidence
           cedar-grant-live?: cedar-grant-live?
           mcp-manifest-healthy?: mcp-manifest-healthy?
           external-attestations: external-attestations
           query-valid-time: query-valid-time
           query-knowledge-time: query-knowledge-time
           bitemporal-mutations: bitemporal-mutations))
         (ig (or (and (org-context-layer-graph? supplied-lg) supplied-lg)
                 (.ref compiled 'import-graph)))
         (effective-entry-text
          (cond
           ((string? entry-org-text) entry-org-text)
           ((org-context-layer-graph? ig) (resolve-entry-text-from-import-graph ig))
           ((string? input-source) input-source)
           (else (error "Unable to resolve entry Org text for session" canonical-entry))))
         (entry-dig (compute-org-document-digest canonical-entry effective-entry-text))
         (fused
          (fused-ascent-reconcile-and-disclose
           compiled
           focus-property-ids: focus-property-ids
           defeater-property-ids: defeater-property-ids
           drill-downs: drill-downs
           case-signals: case-signals
           viewer-actor-id: viewer-actor-id
           max-disclosed-bytes: max-disclosed-bytes
           query-valid-time: query-valid-time
           query-knowledge-time: query-knowledge-time))
         (discharged-ids (fused-discharged-ids fused))
         (cone (assess-session-bitemporal-cone
                canonical-entry cut discharged-ids
                (append (if (list? bitemporal-mutations) bitemporal-mutations '())
                        (if (list? temporal-mutations) temporal-mutations '()))))
         (traj (append-causal-trajectory '() 'open cut generation discharged-ids cone)))
    (.o (:: @ OrgContextSession.)
        (entry-path := canonical-entry)
        (entry-org-text := effective-entry-text)
        (entry-doc-digest := entry-dig)
        (import-graph := ig)
        (layer-graph := ig)
        (context-layer)
        (compiled-context-graph := compiled)
        (fused-disclosure := fused)
        (bitemporal-cone := cone)
        (bitemporal-cone-digest := (.ref cone 'semantic-digest))
        (cone-dirty? := (.ref cone 'cone-dirty?))
        (cone-incomparable-or-unknown? := (.ref cone 'incomparable-or-unknown?))
        (causal-trajectory := traj)
        (temporal-mutations)
        (source-resolver)
        (catalog)
        (extra-contract-definitions)
        (evidence)
        (case-signals)
        (focus-property-ids)
        (defeater-property-ids)
        (drill-downs)
        (viewer-actor-id)
        (max-disclosed-bytes)
        (external-attestations)
        (query-valid-time)
        (query-knowledge-time)
        (bitemporal-mutations)
        (ledger-mode)
        (cut)
        (generation))))

(def (re-solve-session
      session
      next-og
      next-evidence
      next-signals
      next-focus
      next-defeaters
      next-drills
      next-cut
      viewer-actor-id: (viewer-actor-id 'keep)
      max-disclosed-bytes: (max-disclosed-bytes 'keep)
      temporal-mutations: (temporal-mutations 'keep)
      event-kind: (event-kind 're-solve))
  (let* ((ccg (.ref session 'compiled-context-graph))
         (eff-viewer (if (eq? viewer-actor-id 'keep)
                       (opt-ref session 'viewer-actor-id #f)
                       viewer-actor-id))
         (eff-budget (if (eq? max-disclosed-bytes 'keep)
                       (opt-ref session 'max-disclosed-bytes #f)
                       max-disclosed-bytes))
         (eff-muts (if (eq? temporal-mutations 'keep)
                     (opt-ref session 'temporal-mutations '())
                     temporal-mutations))
         (fused (fused-ascent-reconcile-and-disclose
                 ccg
                 obligation-graph: next-og
                 focus-property-ids: next-focus
                 defeater-property-ids: next-defeaters
                 drill-downs: next-drills
                 case-signals: next-signals
                 viewer-actor-id: eff-viewer
                 max-disclosed-bytes: eff-budget
                 query-valid-time: (opt-ref session 'query-valid-time #f)
                 query-knowledge-time: (opt-ref session 'query-knowledge-time #f)))
         (discharged-ids (fused-discharged-ids fused))
         (cone (assess-session-bitemporal-cone
                (.ref session 'entry-path) next-cut discharged-ids
                (append (opt-ref session 'bitemporal-mutations '())
                        (if (list? eff-muts) eff-muts '()))))
         (traj (append-causal-trajectory
                (opt-ref session 'causal-trajectory '())
                event-kind next-cut (.ref session 'generation) discharged-ids cone)))
    (.o (:: @ session)
        (fused-disclosure := fused)
        (bitemporal-cone := cone)
        (bitemporal-cone-digest := (.ref cone 'semantic-digest))
        (cone-dirty? := (.ref cone 'cone-dirty?))
        (cone-incomparable-or-unknown? := (.ref cone 'incomparable-or-unknown?))
        (causal-trajectory := traj)
        (temporal-mutations := eff-muts)
        (evidence := next-evidence)
        (case-signals := next-signals)
        (focus-property-ids := next-focus)
        (defeater-property-ids := next-defeaters)
        (drill-downs := next-drills)
        (viewer-actor-id := eff-viewer)
        (max-disclosed-bytes := eff-budget)
        (cut := next-cut))))

;;; Appends verified `EvidenceFact.` items to `session`, increments `cut`, and
;;; re-solves the fused `gerbil-ascent` `ObligationGraph × DisclosureGraph`.
(def (org-context-session-with-evidence
      (session :~ org-context-session?)
      (new-evidence : :list)
      temporal-mutations: (temporal-mutations 'keep))
  (let* ((next-cut (+ (.ref session 'cut) 1))
         (cur-og (.ref (.ref session 'fused-disclosure) 'obligation-graph))
         (next-og
          (let loop ((rest new-evidence) (g cur-og))
            (if (null? rest)
              (obligation-graph-apply-event g (.o (event-kind := 'advance-cut) (cut := next-cut)))
              (loop (cdr rest) (obligation-graph-with-evidence g (car rest)))))))
    (re-solve-session
     session
     next-og
     (.ref next-og 'evidence)
     (.ref session 'case-signals)
     (.ref session 'focus-property-ids)
     (.ref session 'defeater-property-ids)
     (.ref session 'drill-downs)
     next-cut
     temporal-mutations: temporal-mutations
     event-kind: 'evidence)))

;;; Updates progressive disclosure focus, drill-downs, or symbolic `case-signals`
;;; and re-solves the fused `gerbil-ascent` `DisclosureGraph`.
(def (org-context-session-with-signals
      session
      case-signals: (case-signals 'keep)
      focus-property-ids: (focus-property-ids 'keep)
      defeater-property-ids: (defeater-property-ids 'keep)
      drill-downs: (drill-downs 'keep))
  (let ((next-signals (if (eq? case-signals 'keep) (.ref session 'case-signals) case-signals))
        (next-focus (if (eq? focus-property-ids 'keep) (.ref session 'focus-property-ids) focus-property-ids))
        (next-defeaters (if (eq? defeater-property-ids 'keep) (.ref session 'defeater-property-ids) defeater-property-ids))
        (next-drills (if (eq? drill-downs 'keep) (.ref session 'drill-downs) drill-downs))
        (cur-og (.ref (.ref session 'fused-disclosure) 'obligation-graph)))
    (re-solve-session
     session
     cur-og
     (.ref session 'evidence)
     next-signals
     next-focus
     next-defeaters
     next-drills
     (.ref session 'cut))))

(def (org-context-session-advance-from-writeback
      (session :~ org-context-session?)
      (wb :~ org-writeback-receipt?))
  (if (and (.ref wb 'accepted?) (string? (.ref wb 'next-org-text)))
    (let* ((next-txt (.ref wb 'next-org-text))
           (next-gen (+ (.ref session 'generation) 1))
           (adm (.ref wb 'admission-receipt))
           (next-ig (and (object? adm) (opt-ref adm 'import-graph #f)))
           (next-ccg (and (object? adm) (opt-ref adm 'compiled-context-graph #f)))
           (adm-fused (and (object? adm) (opt-ref adm 'fused-disclosure #f)))
           (default-focus? (and (null? (.ref session 'focus-property-ids))
                                (null? (.ref session 'defeater-property-ids))
                                (null? (.ref session 'drill-downs))
                                (not (opt-ref session 'viewer-actor-id #f))
                                (not (opt-ref session 'max-disclosed-bytes #f))))
           (next-fused
            (cond
             ((and default-focus? (fused-reconcile-disclosure? adm-fused))
              adm-fused)
             ((org-compiled-context-graph? next-ccg)
              (fused-ascent-reconcile-and-disclose
               next-ccg
               focus-property-ids: (.ref session 'focus-property-ids)
               defeater-property-ids: (.ref session 'defeater-property-ids)
               drill-downs: (.ref session 'drill-downs)
               case-signals: (.ref session 'case-signals)
               viewer-actor-id: (opt-ref session 'viewer-actor-id #f)
               max-disclosed-bytes: (opt-ref session 'max-disclosed-bytes #f)
               query-valid-time: (opt-ref session 'query-valid-time #f)
               query-knowledge-time: (opt-ref session 'query-knowledge-time #f)))
             (else (.ref session 'fused-disclosure))))
           (next-cut (.ref (.ref next-fused 'obligation-graph) 'cut))
           (next-discharged (fused-discharged-ids next-fused))
           (next-cone (assess-session-bitemporal-cone
                       (.ref session 'entry-path)
                       next-cut
                       next-discharged
                       (opt-ref session 'temporal-mutations '())))
           (next-traj (append-causal-trajectory
                       (opt-ref session 'causal-trajectory '())
                       'writeback next-cut next-gen next-discharged next-cone)))
      (.o (:: @ session)
          (entry-org-text := next-txt)
          (entry-doc-digest := (.ref wb 'after-digest))
          (import-graph := (or next-ig (.ref session 'import-graph)))
          (layer-graph := (or next-ig (opt-ref session 'layer-graph (.ref session 'import-graph))))
          (context-layer := (opt-ref session 'context-layer #f))
          (compiled-context-graph := (or next-ccg (.ref session 'compiled-context-graph)))
          (fused-disclosure := next-fused)
          (bitemporal-cone := next-cone)
          (bitemporal-cone-digest := (.ref next-cone 'semantic-digest))
          (cone-dirty? := (.ref next-cone 'cone-dirty?))
          (cone-incomparable-or-unknown? := (.ref next-cone 'incomparable-or-unknown?))
          (causal-trajectory := next-traj)
          (generation := next-gen)
          (cut := next-cut)))
    session))

;;; Applies official Orgize `org-edit-op?` operations to `session` via
;;; `apply-governed-org-edits` (enforcing full contracts + Slice 62 + Slice 63).
(def (org-context-session-apply-edits
      session
      edit-ops
      proposer-role: (proposer-role 'model-proposal))
  (let* ((wb (apply-governed-org-edits
              (.ref session 'entry-path)
              (.ref session 'entry-org-text)
              edit-ops
              source-resolver: (.ref session 'source-resolver)
             context-layer: (opt-ref session 'context-layer #f)
              catalog: (.ref session 'catalog)
              proposer-role: proposer-role
              generation: (.ref session 'generation)
              cut: (.ref session 'cut)
              evidence: (.ref session 'evidence)
              case-signals: (.ref session 'case-signals)
              extra-contract-definitions: (.ref session 'extra-contract-definitions)
              before-compiled-graph: (.ref session 'compiled-context-graph)))
         (ok? (.ref wb 'accepted?))
         (next-session (if ok? (org-context-session-advance-from-writeback session wb) session))
         (handoff (and ok? (org-writeback-receipt->marlin-handoff wb))))
    (.o (kind := 'agentic-ai-lab.graph-engine.org-context-session-edit-result.v1)
        (accepted? := ok?)
        (changed? := (.ref wb 'changed?))
        (reason := (.ref wb 'reason))
        (session := next-session)
        (writeback-receipt := wb)
        (marlin-handoff := handoff)
        (action-authorized? := #f))))

;;; Idempotently projects `session`'s solved frontier onto its owned entry Org
;;; document via `project-frontier-to-org-edits` (Slices 63, 71–73).
(def (org-context-session-project-frontier
      session
      proposer-role: (proposer-role 'observed-fact)
      ledger-mode: (ledger-mode 'keep)
      sealed-valid-time: (sealed-valid-time #f)
      sealed-knowledge-time: (sealed-knowledge-time #f))
  (let* ((eff-mode (if (eq? ledger-mode 'keep)
                     (opt-ref session 'ledger-mode 'inline)
                     ledger-mode))
         (svt (or sealed-valid-time (opt-ref session 'query-valid-time #f) 0))
         (skt (or sealed-knowledge-time (opt-ref session 'query-knowledge-time #f) 0))
         (wb (project-frontier-to-org-edits
              (.ref session 'fused-disclosure)
              (.ref session 'entry-path)
              (.ref session 'entry-org-text)
              source-resolver: (.ref session 'source-resolver)
             context-layer: (opt-ref session 'context-layer #f)
              catalog: (.ref session 'catalog)
              proposer-role: proposer-role
              generation: (.ref session 'generation)
              case-signals: (.ref session 'case-signals)
              extra-contract-definitions: (.ref session 'extra-contract-definitions)
              before-compiled-graph: (.ref session 'compiled-context-graph)
              ledger-mode: eff-mode
              sealed-valid-time: svt
              sealed-knowledge-time: skt
              external-attestations: (opt-ref session 'external-attestations '())
              query-valid-time: (opt-ref session 'query-valid-time #f)
              query-knowledge-time: (opt-ref session 'query-knowledge-time #f)
              bitemporal-mutations: (opt-ref session 'bitemporal-mutations '())))
         (ok? (.ref wb 'accepted?))
         (next-session (if (and ok? (.ref wb 'changed?))
                         (org-context-session-advance-from-writeback session wb)
                         session))
         (handoff (and ok? (org-writeback-receipt->marlin-handoff wb))))
    (.o (kind := 'agentic-ai-lab.graph-engine.org-context-session-edit-result.v1)
        (accepted? := ok?)
        (changed? := (.ref wb 'changed?))
        (reason := (.ref wb 'reason))
        (session := next-session)
        (writeback-receipt := wb)
        (marlin-handoff := handoff)
        (action-authorized? := #f))))

(def (compute-actionable-obligations-wire fused dg)
  (using ((fused :~ object?) (dg :~ object?))
    (let* ((og (.ref fused 'obligation-graph))
         (frontier (.ref fused 'frontier))
         (active-obs (opt-ref frontier 'active-frontier-obligations '()))
         (live-ev (obligation-graph-live-evidence og))
         (disc-by-pid (make-hash-table)))
    (for-each
     (lambda (d)
       (let ((pid (opt-ref d 'propertyId "")))
         (unless (string-empty? pid)
           (hash-put! disc-by-pid pid d))))
     (opt-ref dg 'headlineDisclosures '()))
    (let (res
          (let loop ((rest active-obs) (acc '()))
            (if (null? rest)
              (reverse acc)
              (let* ((ob (car rest))
                     (oid (.ref ob 'obligation-id))
                     (d (hash-get disc-by-pid oid))
                     (frole (if d (opt-ref d 'frontierRole 'active-frontier) 'active-frontier)))
                (if (or (eq? frole 'peer-owned) (eq? frole 'temporally-deferred))
                  (loop (cdr rest) acc)
                  (let* ((min-role (opt-ref ob 'min-trust-role 'observed-fact))
                         (min-rank (evidence-authority-rank min-role))
                         (req-ev (.ref ob 'required-evidence-ids))
                         (missing-ev
                          (filter
                           (lambda (eid)
                             (not (find (lambda (e)
                                          (and (equal? (.ref e 'evidence-id) eid)
                                               (eq? (.ref e 'endorsed?) #t)
                                               (not (.ref e 'retracted?))
                                               (>= (evidence-authority-rank (.ref e 'origin-tier)) min-rank)))
                                        live-ev)))
                           req-ev))
                         (depth (if d (.ref d 'depth) (opt-ref ob 'disclosure-floor 2)))
                         (owner (if d (opt-ref d 'ownerActor "") ""))
                         (entry
                          (list->hash-table
                           (list (cons "obligation_id" oid)
                                 (cons "title" (opt-ref ob 'title oid))
                                 (cons "required_evidence_ids" req-ev)
                                 (cons "missing_evidence_ids" missing-ev)
                                 (cons "min_trust_role" (symbol->string min-role))
                                 (cons "disclosure_depth" depth)
                                 (cons "owner_actor" owner)))))
                    (loop (cdr rest) (cons entry acc))))))))
      (using (res : :list) res)))))

;;; Flat, POO-free wire alist projection for CLI, IDE, and Marlin C-ABI consumers.
(def (org-context-session->wire-alist (session :~ org-context-session?)) => :list
  (let* ((ig (.ref session 'import-graph))
         (fused (.ref session 'fused-disclosure))
         (frontier (.ref fused 'frontier))
         (dg (.ref fused 'disclosure-graph))
         (discharged (map (lambda (o) (.ref o 'obligation-id))
                          (.ref frontier 'discharged-obligations)))
         (unsatisfied (map (lambda (o) (.ref o 'obligation-id))
                           (.ref frontier 'unsatisfied-obligations)))
         (active-frontier (map (lambda (o) (.ref o 'obligation-id))
                               (opt-ref frontier 'active-frontier-obligations '())))
         (horizon-blocked (map (lambda (o) (.ref o 'obligation-id))
                               (opt-ref frontier 'horizon-blocked-obligations '())))
         (blocked (map (lambda (o) (.ref o 'obligation-id))
                       (.ref frontier 'blocked-on-human-obligations)))
         (raw-facets (opt-ref dg 'triggeredFacets '()))
         (guidance (opt-ref dg 'flashGuidancePrompt ""))
         (facets
          (map (lambda (f)
                 (cond
                  ((and (object? f) (.slot? f 'facetId))
                   (let ((fid (.ref f 'facetId)))
                     (if (symbol? fid) (symbol->string fid) fid)))
                  ((symbol? f) (symbol->string f))
                  (else f)))
               raw-facets))
         (facet-instructions
          (map (lambda (f)
                 (if (object? f)
                   (let* ((fid (opt-ref f 'facetId ""))
                          (fid-str (if (symbol? fid) (symbol->string fid) fid))
                          (instr (opt-ref f 'flashInstruction "")))
                     (list fid-str instr))
                   (list (if (symbol? f) (symbol->string f) f) "")))
               raw-facets))
         (actionable-wire (compute-actionable-obligations-wire fused dg))
         (raw-omissions (opt-ref fused 'omission-receipt '()))
         (omission-wire
          (map (lambda (e)
                 (list->hash-table
                  (list (cons "property_id" (.ref e 'property-id))
                        (cons "source_id" (.ref e 'source-id))
                        (cons "depth" (.ref e 'depth))
                        (cons "level" (symbol->string (.ref e 'level)))
                        (cons "reason" (symbol->string (.ref e 'reason)))
                        (cons "omitted_bytes" (.ref e 'omitted-bytes))
                        (cons "drill_down_level" (.ref e 'drill-down-level)))))
               raw-omissions))
         (compression-wire
          (list->hash-table
           (list (cons "raw_org_bytes" (opt-ref fused 'raw-org-bytes 0))
                 (cons "disclosed_slice_bytes" (opt-ref fused 'disclosed-slice-bytes 0))
                 (cons "total_rendered_bytes" (opt-ref fused 'total-rendered-bytes 0))
                 (cons "omitted_bytes" (opt-ref fused 'omitted-bytes 0))
                 (cons "compression_ratio_pct" (opt-ref fused 'compression-ratio-pct 0)))))
         (zone1-dig (opt-ref fused 'zone1-prefix-digest ""))
         (zone1-txt (opt-ref fused 'zone1-prefix-text ""))
         (zone2-txt (opt-ref fused 'zone2-frontier-text ""))
         (viewer-actor (opt-ref fused 'viewer-actor-id #f))
         (budget-max (opt-ref fused 'max-disclosed-bytes #f))
         (budget-shed (opt-ref fused 'budget-shed-count 0))
         (persisted-ids (opt-ref (.ref session 'compiled-context-graph) 'persisted-discharged-ids '()))
         (raw-advisories (opt-ref fused 'contract-advisories '()))
         (advisories-wire
          (map (lambda (adv)
                 (list->hash-table
                  (list (cons "source_path" (opt-ref adv 'source-path ""))
                        (cons "contract_id" (opt-ref adv 'contract-id ""))
                        (cons "assertion_id" (opt-ref adv 'assertion-id ""))
                        (cons "severity" (symbol->string (opt-ref adv 'severity 'warning)))
                        (cons "message" (opt-ref adv 'message ""))
                        (cons "fix_hint" (opt-ref adv 'fix-hint "")))))
               raw-advisories))
         (bitemp-inv-ids (opt-ref fused 'bitemporal-invalidated-ids '()))
         (bitemp-root-inv-ids (opt-ref fused 'bitemporal-root-invalidated-ids '()))
         (bitemp-cascade-inv-ids (opt-ref fused 'bitemporal-cascade-invalidated-ids '()))
         (raw-cones (opt-ref fused 'bitemporal-cone-receipts '()))
         (cones-wire
          (map (lambda (c)
                 (list->hash-table
                  (list (cons "identity" (.ref c 'identity))
                        (cons "dependency_subjects" (.ref c 'dependency-subjects))
                        (cons "invalidating_mutation_ids" (.ref c 'invalidating-mutation-ids))
                        (cons "cone_dirty" (.ref c 'cone-dirty?))
                        (cons "incomparable_or_unknown" (.ref c 'incomparable-or-unknown?))
                        (cons "semantic_digest" (.ref c 'semantic-digest)))))
               raw-cones))
         (deferred-ids (opt-ref fused 'temporally-deferred-ids '()))
         (overdue-ids (opt-ref fused 'temporally-overdue-ids '()))
         (ledger-mode-str (symbol->string (opt-ref session 'ledger-mode 'inline)))
         (ordered-paths (if (org-context-layer-graph? ig)
                          (.ref ig 'ordered-paths)
                          (list (.ref session 'entry-path))))
         (imp-dig (if (org-context-layer-graph? ig)
                    (.ref ig 'layer-digest)
                    (.ref session 'entry-doc-digest))))
    (list
     (cons 'schema 'agentic-ai-lab.graph-engine.org-context-session-wire.v1)
     (cons 'entry-path (.ref session 'entry-path))
     (cons 'entry-doc-digest (.ref session 'entry-doc-digest))
     (cons 'import-digest imp-dig)
     (cons 'ordered-paths ordered-paths)
     (cons 'cut (.ref session 'cut))
     (cons 'generation (.ref session 'generation))
     (cons 'frontier-mode (.ref frontier 'frontier-mode))
     (cons 'governance-healthy? (.ref frontier 'governance-healthy?))
     (cons 'discharged-obligation-ids discharged)
     (cons 'persisted-discharged-ids persisted-ids)
     (cons 'unsatisfied-obligation-ids unsatisfied)
     (cons 'active-frontier-obligation-ids active-frontier)
     (cons 'horizon-blocked-obligation-ids horizon-blocked)
     (cons 'blocked-obligation-ids blocked)
     (cons 'actionable-obligations actionable-wire)
     (cons 'triggered-facets facets)
     (cons 'triggered-facet-instructions facet-instructions)
     (cons 'flash-guidance-prompt guidance)
     (cons 'viewer-actor-id (or viewer-actor ""))
     (cons 'budget-max-bytes (or budget-max 0))
     (cons 'budget-shed-count budget-shed)
     (cons 'ledger-mode ledger-mode-str)
     (cons 'contract-advisories advisories-wire)
     (cons 'bitemporal-invalidated-ids bitemp-inv-ids)
     (cons 'bitemporal-root-invalidated-ids bitemp-root-inv-ids)
     (cons 'bitemporal-cascade-invalidated-ids bitemp-cascade-inv-ids)
     (cons 'bitemporal-cone-receipts cones-wire)
     (cons 'temporally-deferred-ids deferred-ids)
     (cons 'temporally-overdue-ids overdue-ids)
     (cons 'zone1-prefix-digest zone1-dig)
     (cons 'zone1-prefix-text zone1-txt)
     (cons 'zone2-frontier-text zone2-txt)
     (cons 'omission-receipt omission-wire)
     (cons 'compression-metrics compression-wire)
     (cons 'max-disclosure-depth (.ref fused 'max-disclosure-depth))
     (cons 'rendered-progressive-org (.ref fused 'rendered-progressive-org))
     (cons 'bitemporal-cone-digest (opt-ref session 'bitemporal-cone-digest ""))
     (cons 'cone-dirty? (opt-ref session 'cone-dirty? #f))
     (cons 'cone-incomparable-or-unknown? (opt-ref session 'cone-incomparable-or-unknown? #f))
     (cons 'causal-trajectory (opt-ref session 'causal-trajectory '()))
     (cons 'action-authorized? #f))))

;;; Projects a solved `OrgContextSession.` into a Two-Zone LLM/Agent Turn Packet
;;; (`zone1-prefix-text` for provider KV-cache + `zone2-frontier-text` for volatile
;;; active frontier + structured `actionable-obligations` & `omission-receipt`).
(def (org-context-session->turn-packet (session :~ org-context-session?))
  (let ((wire (org-context-session->wire-alist session)))
    (.o (kind := 'agentic-ai-lab.graph-engine.org-agent-turn-packet.v1)
        (entry-path := (cdr (assq 'entry-path wire)))
        (cut := (cdr (assq 'cut wire)))
        (generation := (cdr (assq 'generation wire)))
        (frontier-mode := (cdr (assq 'frontier-mode wire)))
        (zone1-prefix-text := (cdr (assq 'zone1-prefix-text wire)))
        (zone1-prefix-digest := (cdr (assq 'zone1-prefix-digest wire)))
        (zone2-frontier-text := (cdr (assq 'zone2-frontier-text wire)))
        (actionable-obligations := (cdr (assq 'actionable-obligations wire)))
        (omission-receipt := (cdr (assq 'omission-receipt wire)))
        (triggered-facet-instructions := (cdr (assq 'triggered-facet-instructions wire)))
        (compression-metrics := (cdr (assq 'compression-metrics wire)))
        (viewer-actor-id := (cdr (assq 'viewer-actor-id wire)))
        (budget-max-bytes := (cdr (assq 'budget-max-bytes wire)))
        (budget-shed-count := (cdr (assq 'budget-shed-count wire)))
        (ledger-mode := (cdr (assq 'ledger-mode wire)))
        (contract-advisories := (cdr (assq 'contract-advisories wire)))
        (bitemporal-invalidated-ids := (cdr (assq 'bitemporal-invalidated-ids wire)))
        (temporally-deferred-ids := (cdr (assq 'temporally-deferred-ids wire)))
        (temporally-overdue-ids := (cdr (assq 'temporally-overdue-ids wire)))
        (bitemporal-cone-digest := (cdr (assq 'bitemporal-cone-digest wire)))
        (cone-dirty? := (cdr (assq 'cone-dirty? wire)))
        (cone-incomparable-or-unknown? := (cdr (assq 'cone-incomparable-or-unknown? wire)))
        (causal-trajectory := (cdr (assq 'causal-trajectory wire)))
        (action-authorized? := #f))))

(def (wire-value->json-datum v)
  (cond
   ((object? v) (error "POO object leaked into OrgContextSession JSON wire datum" v))
   ((symbol? v) (symbol->string v))
   ((hash-table? v)
    (let ((out (make-hash-table)))
      (hash-for-each (lambda (k val) (hash-put! out k (wire-value->json-datum val))) v)
      out))
   ((list? v) (map wire-value->json-datum v))
   (else v)))

;;; Canonical JSON serialization via official `:std/encoding/json` `json->string`.
(def (org-context-session->json-string (session :~ org-context-session?)) => :string
  (let* ((alist (org-context-session->wire-alist session))
         (tbl (list->hash-table
               (map (lambda (kv)
                      (cons (symbol->string (car kv))
                            (wire-value->json-datum (cdr kv))))
                    alist))))
    (json->string tbl)))
