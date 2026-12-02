;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Single-Source Org Context -> ObligationGraph Compiler, Fused ASCENT Solver,
;;; and Fail-Closed Agent Org Authoring/Mutation Admission Gate
;;; (`modules/graph-engine/org-context-compiler.ss`).
;;;
;;; INVARIANT: 100% PURE functional / POO — ZERO SQLite, ZERO disk/network I/O,
;;; ZERO `eval`!
;;; Projects Orgize-admitted Org Context documents & transitive Org import DAGs
;;; (`OrgImportGraph.`) directly into:
;;;   1. `ObligationGraph.` (typed obligations, hypotheses, authority floors,
;;;      disclosure floors, premise lineage, and fail-closed `:DEPENDS_ON:` links)
;;;   2. Single-pass composed `gerbil-ascent` fixed-point solving
;;;      (`relational-compose` of `ascent-reconciler` + `funs-org-progressive-rules`)
;;;      simultaneously deriving obligation frontier + `L0..L3` `DisclosureGraph`
;;;   3. `admit-agent-org-document` & `admit-agent-org-mutation` (Slice 62):
;;;      universal Org Contract confirmation + monotonic anti-downgrade gate for
;;;      Agent-created and Agent-modified Org documents.

(import (only-in :clan/poo/object .def .o .ref .slot? object?)
        (only-in :clan/poo/type Type. define-type)
        (only-in :std/error exception->string)
        (only-in :std/list/list every filter filter-map find delete-duplicates/hash)
        (only-in :std/string/misc string-trim string-contains)
        (only-in :tao3k/yuanxu/ops/progress
                 current-execution-progress-check)
        (only-in :tao3k/yuanxu/graph/types
                 yuanxu-graph-nodes yuanxu-graph-node-payload)
        (only-in :gerbil-ascent/program/api
                 relational-compose relational-admit relational-solve)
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
                 context-org-source DefaultOrgContractCatalog)
        (only-in :tao3k/agentic-ai-lab/modules/ai-agentic-context/org-contract/imports
                 org-import-graph?
                 normalize-confined-org-path
                 extract-org-import-refs
                 evaluate-org-document-contracts
                 resolve-org-import-graph)
        (only-in :tao3k/agentic-ai-lab/modules/ai-agentic-context/funs-org-elements-gql
                 agentic-ai-lab-ai-agentic-context-org-element-graph)
        (only-in :tao3k/agentic-ai-lab/modules/ai-agentic-context/funs-org-progressive-rules
                 make-progressive-disclosure-bundle
                 extract-disclosure-graph-from-solution
                 agentic-ai-lab-ai-agentic-context-parse-rule-overrides
                 agentic-ai-lab-ai-agentic-context-render-progressive-bundle
                 agentic-ai-lab-ai-agentic-context-render-progressive-org
                 agentic-ai-lab-ai-agentic-context-ast-auto-repair)
        "obligation-graph.ss"
        "ascent-reconciler.ss"
        "org-temporal-gql-context.ss")

(export OrgCompiledContextGraph.
        OrgCompiledContextGraphType
        org-compiled-context-graph?
        FusedReconcileDisclosure.
        FusedReconcileDisclosureType
        fused-reconcile-disclosure?
        AgentOrgAdmissionReceipt.
        AgentOrgAdmissionReceiptType
        agent-org-admission-receipt?
        org-context->obligation-graph
        compute-org-discharge-receipt
        compute-org-imported-discharge-receipt
        parse-imported-discharge-ledger
        format-imported-discharge-ledger
        compiled-graph-effective-evidence
        fused-ascent-reconcile-and-disclose
        compiled-graph-matches-entry-text?
        admit-agent-org-document
        admit-agent-org-mutation)

(def digest agentic-ai-lab-ai-agentic-context-digest)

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

(def (agent-org-admission-receipt? v) => :boolean
  (and (object? v)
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
       (eq? (.ref v 'action-authorized?) #f)))

(define-type (AgentOrgAdmissionReceiptType @ Type.)
  .element?: agent-org-admission-receipt?)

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

;;; Natural-language Org tag -> trust-tier derivation (`:human:` -> `user-intent`,
;;; `:model:` -> `model-proposal`, `:tool:` or default -> `observed-fact`), while
;;; honoring explicit `:MIN_TRUST_ROLE:` strictly Fail-Closed when declared.
(def (infer-trust-role-from-headline h (pid : :string)) => :symbol
  (let ((explicit (string-trim (opt-ref h 'minTrustRole ""))))
    (if (not (string-empty? explicit))
      (parse-trust-role-strict explicit pid)
      (let ((tags (string-downcase (opt-ref h 'tagsCsv ""))))
        (cond
         ((or (string-contains tags ":human:")
              (string-contains tags ":user:")
              (string-contains tags ":user-intent:"))
          'user-intent)
         ((or (string-contains tags ":model:")
              (string-contains tags ":model-proposal:"))
          'model-proposal)
         (else 'observed-fact))))))

(def (internal-ledger-headline? h) => :boolean
  (equal? (string-trim (opt-ref h 'attestationLedger "")) "imported-gates"))

(def (headline-is-clean-obligation? h) => :boolean
  (let ((todo-type (string-trim (opt-ref h 'todoType "")))
        (pid (string-trim (opt-ref h 'propertyId ""))))
    (and (not (internal-ledger-headline? h))
         (not (string-empty? pid))
         (and (member todo-type '("todo" "done")) #t))))

(def (headline-raw-deps h) => :list
  (let (res (delete-duplicates/hash
             (append (split-csv-strings (opt-ref h 'dependsOnCsv ""))
                     (split-csv-strings (opt-ref h 'afterCsv "")))))
    (using (res : :list) res)))

(def (headline-effective-required-evidence h (pid : :string)) => :list
  (let* ((explicit (split-csv-strings (opt-ref h 'requiredEvidenceCsv "")))
         (res (if (pair? explicit)
                explicit
                (if (headline-is-clean-obligation? h)
                  (list (string-append "ev:complete:" pid))
                  '()))))
    (using (res : :list) res)))

(def (attestation-field rec (key : :symbol) default)
  (cond
   ((object? rec) (if (.slot? rec key) (.ref rec key) default))
   ((list? rec)
    (let ((pr (assq key rec)))
      (if pr (cdr pr) default)))
   (else default)))

(def (find-external-attestation (external-attestations : :list) (canonical-entry : :string) (pid : :string))
  (find (lambda (rec)
          (and (equal? (attestation-field rec 'entry-path "") canonical-entry)
               (equal? (attestation-field rec 'obligation-id "") pid)))
        external-attestations))

(def (parse-disclosure-floor-strict (raw : :string) (context-id : :string)) => :fixnum
  (let ((trimmed (string-trim raw)))
    (if (string-empty? trimmed)
      2
      (let ((n (string->number trimmed)))
        (unless (disclosure-floor? n)
          (error "Invalid :DISCLOSURE_FLOOR: in Org Context (expected 0..3)" context-id trimmed))
        n))))

(def (confirm-inline-contracts! (source-path : :string) (text : :string) (extra-defs :~ list?))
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
    view))

(def (make-overlay-source-resolver (canonical-entry : :string) (entry-text : :string) base-resolver)
  (lambda (path)
    (let ((norm (normalize-confined-org-path "" path)))
      (cond
       ((equal? norm canonical-entry) entry-text)
       ((procedure? base-resolver) (base-resolver norm))
       (else
        (error "Org document declares file import but no source-resolver was supplied"
               canonical-entry norm))))))

(def (admit-org-element-graph org-input
                              (graph-id : :string)
                              (source-id : :string)
                              (generation : :fixnum)
                              catalog
                              source-resolver
                              (extra-contract-definitions :~ list?))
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
      ;; Standalone single Org text: strictly confirm catalog schema + inline contracts,
      ;; and Fail-Closed if the document declares external imports without a resolver!
      (let* ((cut (context-org-source source-id generation org-input #t catalog))
             (view (confirm-inline-contracts! source-id org-input extra-contract-definitions))
             (refs (extract-org-import-refs source-id view)))
        (when (pair? refs)
          (error "Org document declares file imports but no source-resolver was supplied"
                 source-id (map (lambda (r) (.ref r 'target-path)) refs)))
        (values
         (agentic-ai-lab-ai-agentic-context-org-element-graph
          (string->symbol (string-append "org-ctx/" graph-id))
          (list cut) #t)
         #f))))
   (else
    (error "org-context->obligation-graph expects OrgImportGraph, OrgElementGraph, active OrgSource cuts, or Org text"
           org-input))))

(def (sort-unique-strings (xs : :list)) => :list
  (list-sort string<? (delete-duplicates/hash xs)))

;;; Canonical SHA-256 commitment binding an attested durable Org discharge
;;; strictly to the obligation's live contract (`ob-id`, `req-ev`, `min-role`,
;;; `premises`, `ev-ids`, `trust-tier`) — Lean 4 Slice 71 Section 1.
(def (compute-org-discharge-receipt
      (ob-id : :string)
      (req-ev : :list)
      (min-role : :symbol)
      (premises : :list)
      (ev-ids : :list)
      (trust-tier : :symbol)) => :string
  (let (s (digest (list 'org-attested-discharge-receipt.v1
                        ob-id
                        (sort-unique-strings req-ev)
                        min-role
                        (sort-unique-strings premises)
                        (sort-unique-strings ev-ids)
                        trust-tier)))
    (using (s : :string) s)))

;;; Canonical SHA-256 commitment for a consumer-local imported-gate discharge
;;; attestation strictly bound to `(entry-path, ob-id, req-ev, min-role,
;;; premises, ev-ids, trust-tier)` — Lean 4 Slice 72 Section 1.
(def (compute-org-imported-discharge-receipt
      (entry-path : :string)
      (ob-id : :string)
      (req-ev : :list)
      (min-role : :symbol)
      (premises : :list)
      (ev-ids : :list)
      (trust-tier : :symbol)) => :string
  (let* ((norm-entry (normalize-confined-org-path "" entry-path))
         (s (digest (list 'org-imported-discharge-receipt.v1
                          norm-entry
                          ob-id
                          (sort-unique-strings req-ev)
                          min-role
                          (sort-unique-strings premises)
                          (sort-unique-strings ev-ids)
                          trust-tier))))
    (using (s : :string) s)))

(def (parse-optional-trust-role-or-false (raw : :string))
  (let (trimmed (string-trim raw))
    (if (string-empty? trimmed)
      #f
      (let (sym (string->symbol trimmed))
        (and (agentic-ai-lab-ai-agentic-context-trust-role? sym) sym)))))

;;; Parses `:ATTESTED_IMPORTED_DISCHARGES:` (`ob-id|tier|ev1,ev2|receipt;...`)
;;; Fail-Closed into an alist `((ob-id . (tier-sym ev-ids receipt)) ...)`.
(def (parse-imported-discharge-ledger (raw : :string)) => :list
  (if (string-empty? (string-trim raw))
    '()
    (filter-map
     (lambda (rec)
       (let ((trimmed (string-trim rec)))
         (and (not (string-empty? trimmed))
              (let ((parts (string-split trimmed #\|)))
                (and (fx= (length parts) 4)
                     (let* ((oid (string-trim (car parts)))
                            (tier (parse-optional-trust-role-or-false (cadr parts)))
                            (evs (sort-unique-strings (split-csv-strings (caddr parts))))
                            (rcpt (string-trim (cadddr parts))))
                       (and (not (string-empty? oid))
                            (symbol? tier)
                            (pair? evs)
                            (not (string-empty? rcpt))
                            (cons oid (list tier evs rcpt)))))))))
     (string-split raw #\;))))

;;; Canonically encodes an imported-gate attestation alist sorted by `ob-id`.
(def (format-imported-discharge-ledger (entries : :list)) => :string
  (let ((sorted (list-sort (lambda (a b) (string<? (car a) (car b))) entries)))
    (string-join
     (map (lambda (entry)
            (let* ((oid (car entry))
                   (meta (cdr entry))
                   (tier (car meta))
                   (evs (sort-unique-strings (cadr meta)))
                   (rcpt (caddr meta)))
              (string-append oid "|" (symbol->string tier) "|"
                             (string-join evs ",") "|" rcpt)))
          sorted)
     "; ")))

;;; Extracts consumer-local imported-gate attestations ONLY from `canonical-entry`'s
;;; own `:ATTESTATION_LEDGER: imported-gates` headlines (`ob-id -> (tier evs rcpt)`).
(def (extract-entry-imported-attestations (headlines : :list) (canonical-entry : :string))
  (let ((tbl (make-hash-table)))
    (for-each
     (lambda (h)
       (when (and (equal? (.ref h 'sourceId) canonical-entry)
                  (equal? (string-trim (opt-ref h 'attestationLedger "")) "imported-gates"))
         (for-each
          (lambda (pr)
            (hash-put! tbl (car pr) (cdr pr)))
          (parse-imported-discharge-ledger (opt-ref h 'attestedImportedDischarges "")))))
     headlines)
    tbl))

;;; Checks an attested discharge's bitemporal causal cone (`valid-time x knowledge-time`)
;;; via real `agentic-ai-lab-bitemporal-cone-assess` (Lean 4 Slice 73).
;;; Returns `(values clean? cone-receipt-or-#f)`.
(def (check-attested-bitemporal-cone
      (pid : :string)
      (dep-subjects : :list)
      (sealed-vt : :fixnum)
      (sealed-kt : :fixnum)
      (sealed-domain : :string)
      (query-vt :? :fixnum)
      (query-kt :? :fixnum)
      (mutations : :list))
  (if (null? mutations)
    (values #t #f)
    (let* ((qvt (if (fixnum? query-vt) query-vt sealed-vt))
           (qkt (if (fixnum? query-kt) query-kt sealed-kt))
           (cone (assess-org-bitemporal-cone
                  (string-append "cone:" pid)
                  (delete-duplicates/hash dep-subjects)
                  sealed-vt sealed-kt qvt qkt mutations
                  sealed-clock-domain: sealed-domain
                  query-clock-domain: +default-org-bitemporal-clock-domain+)))
      (values (and (not (.ref cone 'cone-dirty?))
                   (not (.ref cone 'incomparable-or-unknown?)))
              cone))))

;;; Verifies an Org headline's persisted discharge strictly Fail-Closed (Slices 71–73):
;;;   1. External SQLite WAL Journal attestation (`external-attestations`, ZERO hashes in `.org`)
;;;   2. Entry-local inline `:DISCHARGE_RECEIPT:` fallback (stateless mode)
;;;   3. Consumer-local inline imported-gate ledger fallback (stateless mode)
;;; Every matching attestation is gated by real `assess-org-bitemporal-cone` when
;;; `bitemporal-mutations` are observed (dirty/incomparable cone -> Fail-Closed reopen!).
;;; Returns `(values valid? synthesized-evidence-facts bitemporal-invalidated? cone-receipt)`.
(def (verify-persisted-headline-discharge
      h
      (canonical-entry : :string)
      (imported-attestations :~ hash-table?)
      (external-attestations : :list)
      (pid : :string)
      (req-ev : :list)
      (min-role : :symbol)
      (premises : :list)
      (resolved-deps : :list)
      (allowed-persisted-ids : :t)
      (query-valid-time :? :fixnum := #f)
      (query-knowledge-time :? :fixnum := #f)
      (bitemporal-mutations : :list := '()))
  (let* ((allowed? (or (eq? allowed-persisted-ids #t)
                       (and (list? allowed-persisted-ids)
                            (and (member pid allowed-persisted-ids) #t))))
         (ext-att (and allowed?
                       (find-external-attestation external-attestations canonical-entry pid))))
    (cond
     ;; 1. Externalized SQLite WAL Journal Attestation (Clean Org Mode — ZERO hashes in `.org`!)
     ((and ext-att
           (let* ((raw-tier (attestation-field ext-att 'trust-tier #f))
                  (tier-sym (cond ((symbol? raw-tier) raw-tier)
                                  ((string? raw-tier) (parse-optional-trust-role-or-false raw-tier))
                                  (else #f)))
                  (ev-ids (attestation-field ext-att 'evidence-ids '()))
                  (rcpt (attestation-field ext-att 'receipt "")))
             (and (symbol? tier-sym)
                  (>= (evidence-authority-rank tier-sym) (evidence-authority-rank min-role))
                  (pair? req-ev)
                  (list? ev-ids)
                  (every (lambda (e) (and (member e ev-ids) #t)) req-ev)
                  (equal? rcpt
                          (compute-org-imported-discharge-receipt
                           canonical-entry pid req-ev min-role premises ev-ids tier-sym)))))
      (let* ((raw-tier (attestation-field ext-att 'trust-tier 'observed-fact))
             (tier-sym (if (symbol? raw-tier) raw-tier (string->symbol raw-tier)))
             (rcpt (attestation-field ext-att 'receipt ""))
             (svt (let (v (attestation-field ext-att 'sealed-valid-time 0))
                    (if (fixnum? v) v 0)))
             (skt (let (v (attestation-field ext-att 'sealed-knowledge-time 0))
                    (if (fixnum? v) v 0)))
             (sdom (let (d (attestation-field ext-att 'clock-domain +default-org-bitemporal-clock-domain+))
                     (if (string? d) d +default-org-bitemporal-clock-domain+)))
             (extra-deps (let (ds (attestation-field ext-att 'dependency-subjects '()))
                           (if (list? ds) ds '())))
             (dep-subjs (append (list pid) premises resolved-deps extra-deps)))
        (let-values (((clean? cone-rec)
                      (check-attested-bitemporal-cone
                       pid dep-subjs svt skt sdom
                       query-valid-time query-knowledge-time bitemporal-mutations)))
          (if clean?
            (values #t
                    (map (lambda (eid)
                           (make-evidence-fact
                            eid
                            (list 'journal-attested-org-discharge canonical-entry pid rcpt)
                            origin-tier: tier-sym
                            endorsed?: #t
                            retracted?: #f
                            premise-ids: premises))
                         req-ev)
                    #f
                    cone-rec)
            (values #f '() #t cone-rec)))))
     (else
      ;; 2. Legacy stateless inline Org receipt / imported-ledger fallback
      (let* ((todo-type (string-trim (opt-ref h 'todoType "")))
             (fstatus (string-trim (opt-ref h 'frontierStatus "")))
             (rcpt (string-trim (opt-ref h 'dischargeReceipt "")))
             (ev-ids (split-csv-strings (opt-ref h 'dischargeEvidenceCsv "")))
             (tier-sym (parse-optional-trust-role-or-false (opt-ref h 'dischargeTrustTier "")))
             (direct-valid?
              (and allowed?
                   (equal? todo-type "done")
                   (equal? fstatus "discharged")
                   (not (string-empty? rcpt))
                   (symbol? tier-sym)
                   (>= (evidence-authority-rank tier-sym) (evidence-authority-rank min-role))
                   (pair? req-ev)
                   (every (lambda (e) (and (member e ev-ids) #t)) req-ev)
                   (equal? rcpt (compute-org-discharge-receipt pid req-ev min-role premises ev-ids tier-sym))))
             (dep-subjs (append (list pid) premises resolved-deps)))
        (if direct-valid?
          (let-values (((clean? cone-rec)
                        (check-attested-bitemporal-cone
                         pid dep-subjs 0 0 +default-org-bitemporal-clock-domain+
                         query-valid-time query-knowledge-time bitemporal-mutations)))
            (if clean?
              (values #t
                      (map (lambda (eid)
                             (make-evidence-fact
                              eid
                              (list 'persisted-org-discharge pid rcpt)
                              origin-tier: tier-sym
                              endorsed?: #t
                              retracted?: #f
                              premise-ids: premises))
                           req-ev)
                      #f
                      cone-rec)
              (values #f '() #t cone-rec)))
          (let ((imp-hit (and allowed?
                              (not (equal? (.ref h 'sourceId) canonical-entry))
                              (hash-get imported-attestations pid))))
            (if (and imp-hit
                     (let* ((imp-tier (car imp-hit))
                            (imp-evs (cadr imp-hit))
                            (imp-rcpt (caddr imp-hit)))
                       (and (symbol? imp-tier)
                            (>= (evidence-authority-rank imp-tier) (evidence-authority-rank min-role))
                            (pair? req-ev)
                            (every (lambda (e) (and (member e imp-evs) #t)) req-ev)
                            (equal? imp-rcpt
                                    (compute-org-imported-discharge-receipt
                                     canonical-entry pid req-ev min-role premises imp-evs imp-tier)))))
              (let ((imp-tier (car imp-hit))
                    (imp-rcpt (caddr imp-hit)))
                (let-values (((clean? cone-rec)
                              (check-attested-bitemporal-cone
                               pid dep-subjs 0 0 +default-org-bitemporal-clock-domain+
                               query-valid-time query-knowledge-time bitemporal-mutations)))
                  (if clean?
                    (values #t
                            (map (lambda (eid)
                                   (make-evidence-fact
                                    eid
                                    (list 'persisted-imported-org-discharge canonical-entry pid imp-rcpt)
                                    origin-tier: imp-tier
                                    endorsed?: #t
                                    retracted?: #f
                                    premise-ids: premises))
                                 req-ev)
                            #f
                            cone-rec)
                    (values #f '() #t cone-rec))))
              (values #f '() #f #f)))))))))

;;; Pure, Fail-Closed single-source compiler from Org Context -> ObligationGraph.
;;; Supports BOTH full explicit governance Org files AND zero-boilerplate clean
;;; natural-language Org (`* TODO` + `:tool:`/`:human:` tags + `:AFTER:` + native
;;; `SCHEDULED`/`DEADLINE` + externalized SQLite Journal attestations).
(def (org-context->obligation-graph
      org-input
      graph-id: (graph-id : :string := "org-context-graph")
      source-id: (source-id : :string := "org-context.org")
      generation: (generation : :fixnum := 1)
      catalog: (catalog : :t := DefaultOrgContractCatalog)
      source-resolver: (source-resolver : :t := #f)
      extra-contract-definitions: (extra-contract-definitions :~ list? := '())
      base-rule-config: (base-rule-config :~ agentic-ai-lab-ai-agentic-context-progressive-rule-config-shape? := AiAgenticContextProgressiveRuleConfig.)
      cut: (cut : :fixnum := 1)
      evidence: (evidence :~ list? := '())
      det-tasks: (det-tasks :~ list? := '())
      synthesis-holes: (synthesis-holes :~ list? := '())
      cedar-grant-live?: (cedar-grant-live? : :boolean := #t)
      mcp-manifest-healthy?: (mcp-manifest-healthy? : :boolean := #t)
      max-reconcile-steps: (max-reconcile-steps : :fixnum := 32)
      allowed-persisted-ids: (allowed-persisted-ids : :t := #t)
      external-attestations: (external-attestations :~ list? := '())
      query-valid-time: (query-valid-time :? :fixnum := #f)
      query-knowledge-time: (query-knowledge-time :? :fixnum := #f)
      bitemporal-mutations: (bitemporal-mutations :~ list? := '()))
  (let-values (((elem-graph import-graph)
                (admit-org-element-graph org-input graph-id source-id generation
                                         catalog source-resolver
                                         extra-contract-definitions)))
    (let* ((rule-config
            (foldl (lambda (pair cfg)
                     (agentic-ai-lab-ai-agentic-context-parse-rule-overrides (cdr pair) cfg))
                   base-rule-config
                   (.ref elem-graph 'source-texts)))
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
                   (let-values (((p-ok? p-facts bt-inv? cone-rec)
                                 (verify-persisted-headline-discharge
                                  h canonical-entry imported-attestations external-attestations
                                  pid req-ev min-role premises resolved-deps
                                  allowed-persisted-ids
                                  query-valid-time query-knowledge-time bitemporal-mutations)))
                     (when cone-rec
                       (set! bitemp-cones-rev (cons cone-rec bitemp-cones-rev)))
                     (when bt-inv?
                       (set! bitemp-inv-ids-rev (cons pid bitemp-inv-ids-rev)))
                     (when p-ok?
                       (set! persisted-ob-ids-rev (cons pid persisted-ob-ids-rev))
                       (for-each
                        (lambda (pf)
                          ;; Caller-supplied live evidence or retractions ALWAYS take precedence!
                          (unless (member (.ref pf 'evidence-id) caller-ev-ids)
                            (set! persisted-ev-rev (cons pf persisted-ev-rev))))
                        p-facts)))
                   (set! ob-specs
                     (cons (list pid title req-ev resolved-deps defeaters premises min-role floor (.ref h 'identity))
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
      ;; Second pass: enforce Fail-Closed `:DEPENDS_ON:` / `:AFTER:` integrity & materialize obligations
      (let* ((ordered-specs (reverse ob-specs))
             (persisted-ev (reverse persisted-ev-rev))
             (persisted-discharged-ids (reverse persisted-ob-ids-rev))
             (bitemporal-invalidated-ids (delete-duplicates/hash (reverse bitemp-inv-ids-rev)))
             (bitemporal-cone-receipts (reverse bitemp-cones-rev))
             (effective-evidence (append evidence persisted-ev))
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
            (bitemporal-cone-receipts)
            (caller-evidence := evidence)
            (headline-count := (length headlines))
            (obligation-count := (length obligations))
            (hypothesis-count := (length hypotheses)))))))

;;; Merges caller-supplied live `evidence` over verified persisted Org / external
;;; SQLite Journal attestations (gated by bitemporal causal cones) with ZERO re-parse!
;;; Returns `(values effective-evidence persisted-discharged-ids bitemporal-invalidated-ids bitemporal-cone-receipts)`.
(def (compiled-graph-effective-evidence
      (compiled :~ org-compiled-context-graph?)
      (caller-evidence :~ list?)
      external-attestations: (external-attestations :~ list? := '())
      query-valid-time: (query-valid-time :? :fixnum := #f)
      query-knowledge-time: (query-knowledge-time :? :fixnum := #f)
      bitemporal-mutations: (bitemporal-mutations :~ list? := '()))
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
         (bt-cones-rev '()))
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
             (let-values (((p-ok? p-facts bt-inv? cone-rec)
                           (verify-persisted-headline-discharge
                            h canonical-entry imported-attestations external-attestations
                            pid req-ev min-role premises resolved-deps #t
                            query-valid-time query-knowledge-time bitemporal-mutations)))
               (when cone-rec
                 (set! bt-cones-rev (cons cone-rec bt-cones-rev)))
               (when bt-inv?
                 (set! bt-inv-rev (cons pid bt-inv-rev)))
               (when p-ok?
                 (set! persisted-ids-rev (cons pid persisted-ids-rev))
                 (for-each
                  (lambda (pf)
                    (unless (member (.ref pf 'evidence-id) caller-ev-ids)
                      (set! persisted-rev (cons pf persisted-rev))))
                  p-facts)))))))
     headlines)
    (values (append caller-evidence (reverse persisted-rev))
            (reverse persisted-ids-rev)
            (delete-duplicates/hash (reverse bt-inv-rev))
            (reverse bt-cones-rev))))

;;; Single-pass composed `gerbil-ascent` fixed-point solve combining
;;; `ascent-reconciler` (`ObligationGraph.`), `funs-org-progressive-rules`
;;; (`OrgElementGraph` L0..L3 progressive disclosure), and `temporal-causality`
;;; (`SCHEDULED`/`DEADLINE` applicability + bitemporal causal-cone re-opening).
(def (fused-ascent-reconcile-and-disclose
      (compiled :~ org-compiled-context-graph?)
      obligation-graph: (obligation-graph : :t := #f)
      rule-config: (rule-config : :t := #f)
      focus-property-ids: (focus-property-ids :~ list? := '())
      defeater-property-ids: (defeater-property-ids :~ list? := '())
      drill-downs: (drill-downs :~ list? := '())
      case-signals: (case-signals :~ list? := '())
      viewer-actor-id: (viewer-actor-id :? :string := #f)
      max-disclosed-bytes: (max-disclosed-bytes :? :fixnum := #f)
      source-filter: (source-filter :? :string := #f)
      query-valid-time: (query-valid-time :? :fixnum := #f)
      query-knowledge-time: (query-knowledge-time :? :fixnum := #f))
  (let* ((og (or obligation-graph (.ref compiled 'obligation-graph)))
         (_check-og (unless (obligation-graph? og)
                      (error "fused-ascent-reconcile-and-disclose requires an ObligationGraph" og)))
         (elem-graph (.ref compiled 'org-element-graph))
         (cfg (or rule-config (.ref compiled 'rule-config)))
         (ob->org (.ref compiled 'obligation->org-node))
         (bitemp-inv-ids (opt-ref compiled 'bitemporal-invalidated-ids '()))
         (bitemp-cones (opt-ref compiled 'bitemporal-cone-receipts '()))
         (contract-advisories (opt-ref compiled 'contract-advisories '()))
         (persisted-ids (opt-ref compiled 'persisted-discharged-ids '()))
         (all-nodes (map yuanxu-graph-node-payload (yuanxu-graph-nodes (.ref elem-graph 'graph))))
         (headlines (filter (lambda (n) (eq? (.ref n 'label) 'OrgHeadline)) all-nodes))
         (ob-ids (map (lambda (o) (.ref o 'obligation-id)) (.ref og 'obligations)))
         (deferred-ids-rev '())
         (overdue-ids-rev '()))
    ;; Evaluate native Org `SCHEDULED` / `DEADLINE` via real `temporal-causality`
    (when (fixnum? query-valid-time)
      (for-each
       (lambda (h)
         (let ((pid (string-trim (opt-ref h 'propertyId ""))))
           (when (and (not (string-empty? pid)) (member pid ob-ids))
             (let* ((sched-ep (let (v (opt-ref h 'scheduledEpoch -1)) (if (fixnum? v) v -1)))
                    (deadl-ep (let (v (opt-ref h 'deadlineEpoch -1)) (if (fixnum? v) v -1)))
                    (already-done? (and (member pid persisted-ids) #t))
                    (status (assess-org-headline-temporal-schedule
                             pid sched-ep deadl-ep query-valid-time already-done?)))
               (cond
                ((eq? status 'deferred)
                 (set! deferred-ids-rev (cons pid deferred-ids-rev)))
                ((eq? status 'overdue)
                 (set! overdue-ids-rev (cons pid overdue-ids-rev))))))))
       headlines))
    (let* ((temporally-deferred-ids (delete-duplicates/hash (reverse deferred-ids-rev)))
           (temporally-overdue-ids (delete-duplicates/hash (reverse overdue-ids-rev)))
           (temporally-escalated-ids
            (delete-duplicates/hash (append temporally-overdue-ids bitemp-inv-ids)))
           (ob-bundle (make-obligation-reconciler-bundle og))
           (pd-bundle (make-progressive-disclosure-bundle
                       elem-graph
                       (.o (rule-config := cfg)
                           (focus-property-ids)
                           (defeater-property-ids)
                           (drill-downs)
                           (case-signals)
                           (viewer-actor-id)
                           (temporally-deferred-ids)
                           (temporally-escalated-ids)
                           (obligation-bundle := ob-bundle)
                           (obligation->org-node := ob->org))))
           (composed (relational-compose
                      (list (.ref ob-bundle 'fragment)
                            (.ref pd-bundle 'fragment))
                      2048 8192 8192))
           (solution (relational-solve (relational-admit composed)))
           (frontier (extract-reconcile-frontier-from-solution ob-bundle solution))
           (disclosure-graph (extract-disclosure-graph-from-solution pd-bundle solution))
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
          (max-disclosure-depth := max-depth)))))

;;; ---------------------------------------------------------------------------
;;; Agent Org Document & Mutation Admission Gate (Slice 62)
;;; ---------------------------------------------------------------------------

;;; Admits an Agent-created or standalone Agent-authored `.org` document:
;;;   1. Optional zero-token Stage-1 Orgize AST repair
;;;   2. Full declarative import DAG resolution (`:IMPORT_ORG:`, `:CONTRACT_FILE:`, `#+INCLUDE:`)
;;;   3. Universal Org Contract confirmation across every file in the import DAG
;;;   4. Full `ObligationGraph.` compilation + fused ASCENT `DisclosureGraph` solve
(def (admit-agent-org-document
      (source-path : :string)
      (candidate-org-text : :string)
      source-resolver: (source-resolver : :t := #f)
      catalog: (catalog : :t := DefaultOrgContractCatalog)
      proposer-role: (proposer-role :~ agentic-ai-lab-ai-agentic-context-trust-role? := 'model-proposal)
      allow-stage1-repair?: (allow-stage1-repair? : :boolean := #f)
      generation: (generation : :fixnum := 1)
      cut: (cut : :fixnum := 1)
      evidence: (evidence :~ list? := '())
      case-signals: (case-signals :~ list? := '())
      extra-contract-definitions: (extra-contract-definitions :~ list? := '())
      allowed-persisted-ids: (allowed-persisted-ids : :t := #t)
      external-attestations: (external-attestations :~ list? := '())
      query-valid-time: (query-valid-time :? :fixnum := #f)
      query-knowledge-time: (query-knowledge-time :? :fixnum := #f)
      bitemporal-mutations: (bitemporal-mutations :~ list? := '()))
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
            (import-graph
             (resolve-org-import-graph
              canonical-path overlay
              catalog: catalog
              generation: generation
              extra-contract-definitions: extra-contract-definitions))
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
  (let ((tbl (make-hash-table)))
    (for-each
     (lambda (n)
       (let ((p (yuanxu-graph-node-payload n)))
         (when (eq? (.ref p 'label) 'OrgHeadline)
           (let ((pid (string-trim (opt-ref p 'propertyId ""))))
             (unless (string-empty? pid)
               (hash-put! tbl pid (opt-ref p 'todoType "")))))))
     (yuanxu-graph-nodes (.ref elem-graph 'graph)))
    tbl))

(def (org-headline-discharge-receipt-map elem-graph)
  (let ((tbl (make-hash-table)))
    (for-each
     (lambda (n)
       (let ((p (yuanxu-graph-node-payload n)))
         (when (eq? (.ref p 'label) 'OrgHeadline)
           (let ((pid (string-trim (opt-ref p 'propertyId ""))))
             (unless (string-empty? pid)
               (hash-put! tbl pid (string-trim (opt-ref p 'dischargeReceipt ""))))))))
     (yuanxu-graph-nodes (.ref elem-graph 'graph)))
    tbl))

(def (org-entry-imported-receipt-map elem-graph (canonical-entry : :string))
  (let* ((all-nodes (map yuanxu-graph-node-payload (yuanxu-graph-nodes (.ref elem-graph 'graph))))
         (headlines (filter (lambda (n) (eq? (.ref n 'label) 'OrgHeadline)) all-nodes))
         (att-tbl (extract-entry-imported-attestations headlines canonical-entry))
         (out (make-hash-table)))
    (hash-for-each (lambda (oid meta) (hash-put! out oid (caddr meta))) att-tbl)
    out))

(def (audit-agent-org-mutation-downgrades
      (proposer-role : :symbol)
      (canonical-entry : :string)
      before-ig after-ig
      before-og after-og
      before-elem-graph after-elem-graph
      after-frontier)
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
    ;; 1. Proposers below `user-intent` MUST NOT drop declared governance imports!
    (when (and (< proposer-rank user-rank)
               (org-import-graph? before-ig)
               (org-import-graph? after-ig))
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
    (reverse violations)))

;;; Verifies exact content identity between an already-compiled
;;; `OrgCompiledContextGraph.` and `(canonical-path, entry-text)` so callers
;;; may reuse baseline compilation strictly Fail-Closed (never trusting stale graphs).
(def (compiled-graph-matches-entry-text? ccg (canonical-path : :string) (entry-text : :string)) => :boolean
  (and (org-compiled-context-graph? ccg)
       (let* ((eg (.ref ccg 'org-element-graph))
              (pairs (and (object? eg) (.slot? eg 'source-texts) (.ref eg 'source-texts)))
              (entry (and (list? pairs) (assoc canonical-path pairs))))
         (and entry (equal? (cdr entry) entry-text)))))

(def (admission-receipt-matches-after-text?
      adm
      (canonical-path : :string)
      (after-org-text : :string)
      (evidence :~ list?)
      (extra-contract-definitions :~ list?)) => :boolean
  (and (agent-org-admission-receipt? adm)
       (eq? (.ref adm 'accepted?) #t)
       (null? extra-contract-definitions)
       (equal? (.ref adm 'source-path) canonical-path)
       (org-import-graph? (.ref adm 'import-graph))
       (fused-reconcile-disclosure? (.ref adm 'fused-disclosure))
       (let ((ccg (.ref adm 'compiled-context-graph)))
         (and (compiled-graph-matches-entry-text? ccg canonical-path after-org-text)
              (equal? (opt-ref ccg 'caller-evidence (.ref (.ref ccg 'obligation-graph) 'evidence))
                      evidence)))))

;;; Admits an Agent-proposed modification `(before-org-text -> after-org-text)`
;;; enforcing universal Org Contract confirmation AND Slice 62's monotonic
;;; anti-downgrade invariants parameterized by `proposer-role`.
(def (admit-agent-org-mutation
      (source-path : :string)
      (before-org-text : :string)
      (after-org-text : :string)
      source-resolver: (source-resolver : :t := #f)
      catalog: (catalog : :t := DefaultOrgContractCatalog)
      proposer-role: (proposer-role :~ agentic-ai-lab-ai-agentic-context-trust-role? := 'model-proposal)
      allow-stage1-repair?: (allow-stage1-repair? : :boolean := #f)
      generation: (generation : :fixnum := 1)
      cut: (cut : :fixnum := 1)
      evidence: (evidence :~ list? := '())
      case-signals: (case-signals :~ list? := '())
      extra-contract-definitions: (extra-contract-definitions :~ list? := '())
      before-compiled-graph: (before-compiled-graph : :t := #f)
      after-admission-receipt: (after-admission-receipt : :t := #f)
      external-attestations: (external-attestations :~ list? := '())
      query-valid-time: (query-valid-time :? :fixnum := #f)
      query-knowledge-time: (query-knowledge-time :? :fixnum := #f)
      bitemporal-mutations: (bitemporal-mutations :~ list? := '()))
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
