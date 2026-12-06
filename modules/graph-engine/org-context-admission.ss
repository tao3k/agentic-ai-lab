;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Pure Fail-Closed Agent Org Document & Mutation Admission Gate
;;; (`modules/graph-engine/org-context-admission.ss`).

(import (only-in :clan/poo/object .o .ref .slot? object?)
        (only-in :std/error exception->string)
        (only-in :std/list/list every filter)
        (only-in :std/string/misc string-trim)
        (only-in :tao3k/yuanxu/ops/progress
                 current-execution-progress-check)
        (only-in :tao3k/yuanxu/graph/types
                 yuanxu-graph-nodes yuanxu-graph-node-payload)
        (only-in :tao3k/agentic-ai-lab/modules/ai-agentic-context/types
                 agentic-ai-lab-ai-agentic-context-trust-role?)
        (only-in :tao3k/agentic-ai-lab/modules/ai-agentic-context/funs-scope
                 agentic-ai-lab-ai-agentic-context-digest)
        (only-in :tao3k/agentic-ai-lab/modules/ai-agentic-context/org-contract/elements
                 DefaultOrgContractCatalog)
        (only-in :tao3k/agentic-ai-lab/modules/ai-agentic-context/org-contract/layers
                 org-context-layer?
                 org-context-layer-graph?
                 make-org-context-layer
                 normalize-confined-org-path
                 resolve-org-context-layers)
        (only-in :tao3k/agentic-ai-lab/modules/ai-agentic-context/funs-org-progressive-rules
                 agentic-ai-lab-ai-agentic-context-ast-auto-repair)
        "obligation-graph.ss"
        "org-context-attestation.ss"
        "org-context-compiler-core.ss")

(export compiled-graph-matches-entry-text?
        admit-agent-org-document
        admit-agent-org-mutation)

(def digest agentic-ai-lab-ai-agentic-context-digest)

;;; ---------------------------------------------------------------------------
;;; Agent Org Document & Mutation Admission Gate (Slice 62)
;;; ---------------------------------------------------------------------------

(def (overlay-context-layer-text context-layer (canonical-path : :string) (effective-text : :string))
  (cond
    ((org-context-layer? context-layer)
     (make-org-context-layer
      (.ref context-layer 'layer-id)
      role: (.ref context-layer 'role)
      source-path: (or (.ref context-layer 'source-path) canonical-path)
      source-text: effective-text
      extends: (.ref context-layer 'extends)
      rules: (.ref context-layer 'rules)))
    ((hash-table? context-layer)
     (let ((cp (hash-copy context-layer)))
       (hash-put! cp "source_text" effective-text)
       cp))
    (else
     (make-org-context-layer
      canonical-path
      role: 'document
      source-path: canonical-path
      source-text: effective-text))))

;;; Admits an Agent-created or standalone Agent-authored `.org` document:
;;;   1. Optional zero-token Stage-1 Orgize AST repair
;;;   2. POO / L1 JSON `OrgContextLayer.` DAG resolution
;;;   3. Universal converged POO `+document` & inline `:org-contract` confirmation
;;;   4. Full `ObligationGraph.` compilation + fused ASCENT `DisclosureGraph` solve
(def (admit-agent-org-document
      source-path
      candidate-org-text
      source-resolver: (source-resolver #f)
      context-layer: (context-layer #f)
      catalog: (catalog DefaultOrgContractCatalog)
      proposer-role: (proposer-role 'model-proposal)
      allow-stage1-repair?: (allow-stage1-repair? #f)
      generation: (generation 1)
      cut: (cut 1)
      evidence: (evidence '())
      case-signals: (case-signals '())
      extra-contract-definitions: (extra-contract-definitions '())
      allowed-persisted-ids: (allowed-persisted-ids #t)
      external-attestations: (external-attestations '())
      query-valid-time: (query-valid-time #f)
      query-knowledge-time: (query-knowledge-time #f)
      bitemporal-mutations: (bitemporal-mutations '()))
  (with-catch
   (lambda (exn)
     ;; Never swallow authoritative Yuanxu watchdog stops or fatal runtime interrupts!
     (let ((check! (current-execution-progress-check)))
       (when (procedure? check!) (check!)))
     (when (or (heap-overflow-exception? exn)
               (terminated-thread-exception? exn))
       (raise exn))
     (let ((diag (exception->string exn)))
       (.o (:: @ AgentOrgAdmissionReceipt.)
           (accepted? := #f)
           (reason := 'agent-org-document-rejected)
           (source-path)
           (proposer-role)
           (violations := (list (list 'admission-error diag)))
           (import-graph := #f)
           (compiled-context-graph := #f)
           (fused-disclosure := #f)
           (diagnostics := diag))))
   (lambda ()
     (let* ((canonical-path (normalize-confined-org-path "" source-path))
            (effective-text
             (if allow-stage1-repair?
               (.ref (agentic-ai-lab-ai-agentic-context-ast-auto-repair candidate-org-text) 'repairedOrg)
               candidate-org-text))
            (overlay (make-overlay-source-resolver canonical-path effective-text source-resolver))
            (entry-layer (overlay-context-layer-text context-layer canonical-path effective-text))
            (import-graph
             (resolve-org-context-layers
              entry-layer overlay
              catalog: catalog
              generation: generation
              extra-rules: extra-contract-definitions))
            (compiled
             (org-context->obligation-graph
              import-graph
              graph-id: (string-append "agent-org:" canonical-path)
              source-id: canonical-path
              generation: generation
              catalog: catalog
              cut: cut
              evidence: evidence
              allowed-persisted-ids: allowed-persisted-ids
              external-attestations: external-attestations
              query-valid-time: query-valid-time
              query-knowledge-time: query-knowledge-time
              bitemporal-mutations: bitemporal-mutations))
            (fused
             (fused-ascent-reconcile-and-disclose
              compiled
              case-signals: case-signals
              query-valid-time: query-valid-time
              query-knowledge-time: query-knowledge-time)))
       (.o (:: @ AgentOrgAdmissionReceipt.)
           (accepted? := #t)
           (reason := 'agent-org-document-admitted)
           (source-path := canonical-path)
           (proposer-role)
           (violations := '())
           (import-graph)
           (compiled-context-graph := compiled)
           (fused-disclosure := fused)
           (diagnostics := #f)
           (document-digest := (digest (list 'agent-org-doc.v1 canonical-path effective-text))))))))

(def (org-headline-todo-type-map elem-graph)
  (using (elem-graph :~ object?)
    (let ((tbl (make-hash-table)))
    (for-each
     (lambda (n)
       (let ((p (yuanxu-graph-node-payload n)))
         (when (eq? (.ref p 'label) 'OrgHeadline)
           (let ((pid (string-trim (opt-ref p 'propertyId ""))))
             (unless (string-empty? pid)
               (hash-put! tbl pid (opt-ref p 'todoType "")))))))
     (yuanxu-graph-nodes (.ref elem-graph 'graph)))
    tbl)))

(def (org-headline-discharge-receipt-map elem-graph)
  (using (elem-graph :~ object?)
    (let ((tbl (make-hash-table)))
    (for-each
     (lambda (n)
       (let ((p (yuanxu-graph-node-payload n)))
         (when (eq? (.ref p 'label) 'OrgHeadline)
           (let ((pid (string-trim (opt-ref p 'propertyId ""))))
             (unless (string-empty? pid)
               (hash-put! tbl pid (string-trim (opt-ref p 'dischargeReceipt ""))))))))
     (yuanxu-graph-nodes (.ref elem-graph 'graph)))
    tbl)))

(def (org-entry-imported-receipt-map elem-graph canonical-entry)
  (using ((elem-graph :~ object?) (canonical-entry : :string))
    (let* ((all-nodes (map yuanxu-graph-node-payload (yuanxu-graph-nodes (.ref elem-graph 'graph))))
         (headlines (filter (lambda (n) (eq? (.ref n 'label) 'OrgHeadline)) all-nodes))
         (att-tbl (extract-entry-imported-attestations headlines canonical-entry))
         (out (make-hash-table)))
    (hash-for-each (lambda (oid meta) (hash-put! out oid (caddr meta))) att-tbl)
    out)))

(def (audit-agent-org-mutation-downgrades proposer-role canonical-entry before-ig after-ig before-og after-og before-elem-graph after-elem-graph after-frontier)
  (using ((proposer-role : :symbol) (canonical-entry : :string) (before-og :~ object?) (after-og :~ object?) (before-elem-graph :~ object?) (after-elem-graph :~ object?) (after-frontier :~ object?))
    (let ((proposer-rank (evidence-authority-rank proposer-role))
        (user-rank (evidence-authority-rank 'user-intent))
        (violations '())
        (after-by-id (make-hash-table))
        (before-todo-map (org-headline-todo-type-map before-elem-graph))
        (after-todo-map (org-headline-todo-type-map after-elem-graph))
        (before-rcpt-map (org-headline-discharge-receipt-map before-elem-graph))
        (after-rcpt-map (org-headline-discharge-receipt-map after-elem-graph))
        (before-imp-map (org-entry-imported-receipt-map before-elem-graph canonical-entry))
        (after-imp-map (org-entry-imported-receipt-map after-elem-graph canonical-entry))
        (discharged-ids (map (lambda (o) (.ref o 'obligation-id))
                             (.ref after-frontier 'discharged-obligations))))
    (for-each
     (lambda (ob) (hash-put! after-by-id (.ref ob 'obligation-id) ob))
     (.ref after-og 'obligations))
    ;; 1. Proposers below `user-intent` MUST NOT drop declared parent context layers!
    (when (and (< proposer-rank user-rank)
               (org-context-layer-graph? before-ig)
               (org-context-layer-graph? after-ig))
      (let ((before-entry (.ref before-ig 'entry-path))
            (after-paths (.ref after-ig 'ordered-paths)))
        (for-each
         (lambda (imp-path)
           (unless (or (equal? imp-path before-entry)
                       (member imp-path after-paths))
             (set! violations
               (cons (list 'contract-import-dropped imp-path) violations))))
         (.ref before-ig 'ordered-paths))))
    ;; 2. Protected obligations (`proposer-rank < ob.min-trust-role`) MUST NOT be
    ;;    deleted, downgraded in authority/floor, stripped of evidence/deps/defeaters,
    ;;    or prematurely transitioned to `DONE` / stamped with forged receipts without
    ;;    qualified live discharge (Slices 63 & 71)!
    (for-each
     (lambda (before-ob)
       (let* ((oid (.ref before-ob 'obligation-id))
              (before-role (opt-ref before-ob 'min-trust-role 'observed-fact))
              (before-rank (evidence-authority-rank before-role))
              (before-floor (opt-ref before-ob 'disclosure-floor 2))
              (before-todo (or (hash-get before-todo-map oid) ""))
              (before-rcpt (or (hash-get before-rcpt-map oid) "")))
         (when (< proposer-rank before-rank)
           (let ((after-ob (hash-get after-by-id oid)))
             (if (not after-ob)
               (set! violations
                 (cons (list 'protected-obligation-deleted oid before-role) violations))
               (let* ((after-role (opt-ref after-ob 'min-trust-role 'observed-fact))
                      (after-rank (evidence-authority-rank after-role))
                      (after-floor (opt-ref after-ob 'disclosure-floor 2))
                      (after-todo (or (hash-get after-todo-map oid) ""))
                      (after-rcpt (or (hash-get after-rcpt-map oid) "")))
                 (when (< after-rank before-rank)
                   (set! violations
                     (cons (list 'authority-floor-downgrade-blocked oid before-role after-role) violations)))
                 (when (and (equal? after-todo "done")
                            (not (equal? before-todo "done"))
                            (not (member oid discharged-ids)))
                   (set! violations
                     (cons (list 'premature-done-transition-blocked oid before-role) violations)))
                 (when (and (not (string-empty? after-rcpt))
                            (not (equal? after-rcpt before-rcpt))
                            (not (member oid discharged-ids)))
                   (set! violations
                     (cons (list 'forged-discharge-receipt-blocked oid before-role) violations)))
                 (let ((before-imp (or (hash-get before-imp-map oid) ""))
                       (after-imp (or (hash-get after-imp-map oid) "")))
                   (when (and (not (string-empty? after-imp))
                              (not (equal? after-imp before-imp))
                              (not (member oid discharged-ids)))
                     (set! violations
                       (cons (list 'forged-imported-discharge-attestation-blocked oid before-role) violations))))
                 (for-each
                  (lambda (ev-id)
                    (unless (member ev-id (.ref after-ob 'required-evidence-ids))
                      (set! violations
                        (cons (list 'protected-requirement-weakened oid ev-id) violations))))
                  (.ref before-ob 'required-evidence-ids))
                 (for-each
                  (lambda (dep-id)
                    (unless (member dep-id (.ref after-ob 'depends-on))
                      (set! violations
                        (cons (list 'protected-dependency-dropped oid dep-id) violations))))
                  (.ref before-ob 'depends-on))
                 (for-each
                  (lambda (def-id)
                    (unless (member def-id (.ref after-ob 'active-defeaters))
                      (set! violations
                        (cons (list 'defeater-suppression-blocked oid def-id) violations))))
                  (.ref before-ob 'active-defeaters))
                 (when (< after-floor before-floor)
                   (set! violations
                     (cons (list 'disclosure-floor-downgrade-blocked oid before-floor after-floor) violations)))))))))
     (.ref before-og 'obligations))
    (reverse violations))))

;;; Verifies exact content identity between an already-compiled
;;; `OrgCompiledContextGraph.` and `(canonical-path, entry-text)` so callers
;;; may reuse baseline compilation strictly Fail-Closed (never trusting stale graphs).
(def (compiled-graph-matches-entry-text? ccg (canonical-path : :string) (entry-text : :string)) => :boolean
  (if (and (org-compiled-context-graph? ccg)
           (let* ((eg (.ref ccg 'org-element-graph))
                  (pairs (and (object? eg) (.slot? eg 'source-texts) (.ref eg 'source-texts)))
                  (entry (and (list? pairs) (assoc canonical-path pairs))))
             (and entry (equal? (cdr entry) entry-text))))
    #t #f))

(def (admission-receipt-matches-after-text? adm canonical-path after-org-text evidence extra-contract-definitions)
  (using ((canonical-path : :string) (after-org-text : :string) (evidence : :list) (extra-contract-definitions : :list))
    (if (and (agent-org-admission-receipt? adm)
           (eq? (.ref adm 'accepted?) #t)
           (null? extra-contract-definitions)
           (equal? (.ref adm 'source-path) canonical-path)
           (org-context-layer-graph? (.ref adm 'import-graph))
           (fused-reconcile-disclosure? (.ref adm 'fused-disclosure))
           (let ((ccg (.ref adm 'compiled-context-graph)))
             (and (compiled-graph-matches-entry-text? ccg canonical-path after-org-text)
                  (equal? (opt-ref ccg 'caller-evidence (.ref (.ref ccg 'obligation-graph) 'evidence))
                          evidence))))
    #t #f)))

;;; Admits an Agent-proposed modification `(before-org-text -> after-org-text)`
;;; enforcing universal Org Contract confirmation AND Slice 62's monotonic
;;; anti-downgrade invariants parameterized by `proposer-role`.
(def (admit-agent-org-mutation
      source-path
      before-org-text
      after-org-text
      source-resolver: (source-resolver #f)
      context-layer: (context-layer #f)
      before-context-layer: (before-context-layer #f)
      after-context-layer: (after-context-layer #f)
      catalog: (catalog DefaultOrgContractCatalog)
      proposer-role: (proposer-role 'model-proposal)
      allow-stage1-repair?: (allow-stage1-repair? #f)
      generation: (generation 1)
      cut: (cut 1)
      evidence: (evidence '())
      case-signals: (case-signals '())
      extra-contract-definitions: (extra-contract-definitions '())
      before-compiled-graph: (before-compiled-graph #f)
      after-admission-receipt: (after-admission-receipt #f)
      external-attestations: (external-attestations '())
      query-valid-time: (query-valid-time #f)
      query-knowledge-time: (query-knowledge-time #f)
      bitemporal-mutations: (bitemporal-mutations '()))
  (let* ((canonical-path (normalize-confined-org-path "" source-path))
         (reuse-before?
          (compiled-graph-matches-entry-text? before-compiled-graph canonical-path before-org-text))
         (before-res
          (if reuse-before?
            (.o (:: @ AgentOrgAdmissionReceipt.)
                (accepted? := #t)
                (reason := 'agent-org-document-reused-verified-baseline)
                (source-path := canonical-path)
                (proposer-role)
                (violations := '())
                (import-graph := (opt-ref before-compiled-graph 'import-graph #f))
                (compiled-context-graph := before-compiled-graph)
                (fused-disclosure := #f)
                (diagnostics := #f)
                (document-digest := (digest (list 'agent-org-doc.v1 canonical-path before-org-text))))
            (admit-agent-org-document
             source-path before-org-text
             source-resolver: source-resolver
             context-layer: (or before-context-layer context-layer)
             catalog: catalog
             proposer-role: proposer-role
             allow-stage1-repair?: #f
             generation: generation
             cut: cut
             evidence: evidence
             case-signals: case-signals
             extra-contract-definitions: extra-contract-definitions
             external-attestations: external-attestations
             query-valid-time: query-valid-time
             query-knowledge-time: query-knowledge-time
             bitemporal-mutations: bitemporal-mutations))))
    (if (not (.ref before-res 'accepted?))
      (.o (:: @ AgentOrgAdmissionReceipt.)
          (accepted? := #f)
          (reason := 'invalid-baseline-org-document)
          (source-path)
          (proposer-role)
          (violations := (.ref before-res 'violations))
          (import-graph := #f)
          (compiled-context-graph := #f)
          (fused-disclosure := #f)
          (diagnostics := (.ref before-res 'diagnostics)))
      (let* ((before-ccg-early (.ref before-res 'compiled-context-graph))
             (before-persisted-ids (opt-ref before-ccg-early 'persisted-discharged-ids '()))
             (reuse-after?
              (and (not allow-stage1-repair?)
                   (admission-receipt-matches-after-text?
                    after-admission-receipt canonical-path after-org-text
                    evidence extra-contract-definitions)
                   (every (lambda (pid) (and (member pid before-persisted-ids) #t))
                          (opt-ref (.ref after-admission-receipt 'compiled-context-graph)
                                   'persisted-discharged-ids '()))))
             (after-res
              (if reuse-after?
                after-admission-receipt
                (admit-agent-org-document
                 source-path after-org-text
                 source-resolver: source-resolver
                 context-layer: (or after-context-layer context-layer)
                 catalog: catalog
                 proposer-role: proposer-role
                 allow-stage1-repair?: allow-stage1-repair?
                 generation: (+ generation 1)
                 cut: (+ cut 1)
                 evidence: evidence
                 case-signals: case-signals
                 extra-contract-definitions: extra-contract-definitions
                 allowed-persisted-ids: before-persisted-ids
                 external-attestations: external-attestations
                 query-valid-time: query-valid-time
                 query-knowledge-time: query-knowledge-time
                 bitemporal-mutations: bitemporal-mutations))))
        (if (not (.ref after-res 'accepted?))
          after-res
          (let* ((before-ig (.ref before-res 'import-graph))
                 (after-ig (.ref after-res 'import-graph))
                 (before-ccg (.ref before-res 'compiled-context-graph))
                 (after-ccg (.ref after-res 'compiled-context-graph))
                 (before-og (.ref before-ccg 'obligation-graph))
                 (after-og (.ref after-ccg 'obligation-graph))
                 (after-frontier (.ref (.ref after-res 'fused-disclosure) 'frontier))
                 (violations (audit-agent-org-mutation-downgrades
                              proposer-role canonical-path
                              before-ig after-ig before-og after-og
                              (.ref before-ccg 'org-element-graph)
                              (.ref after-ccg 'org-element-graph)
                              after-frontier))
                 (before-ids (map (lambda (o) (.ref o 'obligation-id)) (.ref before-og 'obligations)))
                 (added-ids (filter (lambda (id) (not (member id before-ids)))
                                    (map (lambda (o) (.ref o 'obligation-id)) (.ref after-og 'obligations))))
                 (after-doc-dig (or (opt-ref after-res 'document-digest #f)
                                    (digest (list 'agent-org-doc.v1 canonical-path after-org-text)))))
            (if (pair? violations)
              (.o (:: @ AgentOrgAdmissionReceipt.)
                  (accepted? := #f)
                  (reason := (caar violations))
                  (source-path := (.ref after-res 'source-path))
                  (proposer-role)
                  (violations)
                  (import-graph := #f)
                  (compiled-context-graph := #f)
                  (fused-disclosure := #f)
                  (diagnostics := "Agent Org mutation violated monotonic anti-downgrade governance invariants")
                  (before-digest := (.ref before-res 'document-digest))
                  (after-digest := after-doc-dig))
              (.o (:: @ AgentOrgAdmissionReceipt.)
                  (accepted? := #t)
                  (reason := 'agent-org-mutation-admitted)
                  (source-path := (.ref after-res 'source-path))
                  (proposer-role)
                  (violations := '())
                  (import-graph := after-ig)
                  (compiled-context-graph := (.ref after-res 'compiled-context-graph))
                  (fused-disclosure := (.ref after-res 'fused-disclosure))
                  (diagnostics := #f)
                  (added-obligation-ids := added-ids)
                  (before-digest := (.ref before-res 'document-digest))
                  (after-digest := after-doc-dig)))))))))
