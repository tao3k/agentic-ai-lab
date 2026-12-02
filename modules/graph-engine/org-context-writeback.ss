;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Pure Parser-Verified Org-Edit Writeback & Frontier Projection Engine
;;; (`modules/graph-engine/org-context-writeback.ss`).
;;;
;;; INVARIANT: 100% PURE functional / POO — ZERO disk I/O, ZERO SQLite,
;;; ZERO regex rewriting (`runtime-executed?: #f`, `handoff-required?: #t`).
;;; Directly reuses official Orgize `org-edit` (`org-apply-edits`,
;;; `org-edit-set-todo`, `org-edit-upsert-properties`) and closes the loop with:
;;;   1. `apply-governed-org-edits`: validates every `org-edit-op?`, applies
;;;      parser-span-verified edits via Orgize `org-apply-edits`, and runs full
;;;      `admit-agent-org-mutation` (import DAG + universal contract closure +
;;;      Slice 62 anti-downgrade + Slice 63 discharge-backed `TODO -> DONE` law).
;;;   2. `project-frontier-to-org-edits`: idempotently projects a solved
;;;      `FusedReconcileDisclosure.` frontier onto ONLY the entry document's own
;;;      obligation headlines (strictly preserving all imported upstream files).
;;;   3. `org-writeback-receipt->marlin-handoff`: projects any `OrgWritebackReceipt.`
;;;      into a flat wire alist + 8-slot rooted Scheme C-ABI vector for `marlin-agent-core`.

(import (only-in :clan/poo/object .def .o .ref .slot? object?)
        (only-in :clan/poo/type Type. define-type)
        (only-in :std/error exception->string)
        (only-in :std/list/list every filter find delete-duplicates/hash)
        (only-in :std/string/misc string-trim)
        (only-in :tao3k/yuanxu/ops/progress
                 current-execution-progress-check)
        (only-in :orgize/languages/org/modules/org-elements/values
                 org-element-graph-records org-element-graph-field-of)
        (only-in :tao3k/agentic-ai-lab/modules/query/semantic/orgize-source-interface
                 org-source-element-graph
                 org-edit-op?
                 org-apply-edits
                 make-org-section-spec
                 org-edit-set-todo
                 org-edit-upsert-properties
                 org-edit-append-section)
        (only-in :tao3k/agentic-ai-lab/modules/ai-agentic-context/types
                 agentic-ai-lab-ai-agentic-context-trust-role?)
        (only-in :tao3k/agentic-ai-lab/modules/ai-agentic-context/funs-scope
                 agentic-ai-lab-ai-agentic-context-digest)
        (only-in :tao3k/agentic-ai-lab/modules/ai-agentic-context/org-contract/elements
                 DefaultOrgContractCatalog)
        (only-in :tao3k/agentic-ai-lab/modules/ai-agentic-context/org-contract/imports
                 normalize-confined-org-path)
        "obligation-graph.ss"
        "org-temporal-gql-context.ss"
        "org-context-compiler.ss")

(export OrgWritebackReceipt.
        OrgWritebackReceiptType
        org-writeback-receipt?
        apply-governed-org-edits
        project-frontier-to-org-edits
        org-writeback-receipt->marlin-handoff)

(def digest agentic-ai-lab-ai-agentic-context-digest)

(.def OrgWritebackReceipt.
  (kind := 'agentic-ai-lab.graph-engine.org-writeback-receipt.v1)
  (handoff-required? := #t)
  (runtime-executed? := #f)
  (action-authorized? := #f))

(def (org-writeback-receipt? v) => :boolean
  (and (object? v)
       (every (lambda (k) (.slot? v k))
              '(kind accepted? changed? reason source-path proposer-role
                edit-count before-digest after-digest next-org-text
                admission-receipt violations handoff-required?
                runtime-executed? action-authorized?))
       (eq? (.ref v 'kind) 'agentic-ai-lab.graph-engine.org-writeback-receipt.v1)
       (boolean? (.ref v 'accepted?))
       (boolean? (.ref v 'changed?))
       (symbol? (.ref v 'reason))
       (string? (.ref v 'source-path))
       (agentic-ai-lab-ai-agentic-context-trust-role? (.ref v 'proposer-role))
       (exact-integer? (.ref v 'edit-count))
       (>= (.ref v 'edit-count) 0)
       (string? (.ref v 'before-digest))
       (list? (.ref v 'violations))
       (eq? (.ref v 'handoff-required?) #t)
       (eq? (.ref v 'runtime-executed?) #f)
       (eq? (.ref v 'action-authorized?) #f)))

(define-type (OrgWritebackReceiptType @ Type.)
  .element?: org-writeback-receipt?)

(def (opt-ref obj key default)
  (if (and (object? obj) (.slot? obj key))
    (.ref obj key)
    default))

;;; Applies official Orgize `org-edit-op?` operations strictly to `source-path`,
;;; then gates the result through `admit-agent-org-mutation` (import DAG +
;;; universal contract closure + Slice 62 anti-downgrade + Slice 63 discharge-backed DONE).
(def (apply-governed-org-edits
      (source-path : :string)
      (before-org-text : :string)
      (edit-ops :~ list?)
      source-resolver: (source-resolver : :t := #f)
      catalog: (catalog : :t := DefaultOrgContractCatalog)
      proposer-role: (proposer-role :~ agentic-ai-lab-ai-agentic-context-trust-role? := 'model-proposal)
      generation: (generation : :fixnum := 1)
      cut: (cut : :fixnum := 1)
      evidence: (evidence :~ list? := '())
      case-signals: (case-signals :~ list? := '())
      extra-contract-definitions: (extra-contract-definitions :~ list? := '())
      before-compiled-graph: (before-compiled-graph : :t := #f)
      external-attestations: (external-attestations :~ list? := '())
      query-valid-time: (query-valid-time :? :fixnum := #f)
      query-knowledge-time: (query-knowledge-time :? :fixnum := #f)
      bitemporal-mutations: (bitemporal-mutations :~ list? := '()))
  (let ((before-dig (digest (list 'org-writeback-doc.v1 source-path before-org-text))))
    (cond
     ((not (every org-edit-op? edit-ops))
      (.o (:: @ OrgWritebackReceipt.)
          (accepted? := #f)
          (changed? := #f)
          (reason := 'invalid-org-edit-op)
          (source-path)
          (proposer-role)
          (edit-count := (length edit-ops))
          (before-digest := before-dig)
          (after-digest := #f)
          (next-org-text := #f)
          (admission-receipt := #f)
          (violations := (list (list 'invalid-org-edit-op "Every edit must be an official Orgize org-edit-op")))
          (diagnostics := "Non-OrgEditOp rejected fail-closed")))
     ((null? edit-ops)
      (let* ((canonical-path (normalize-confined-org-path "" source-path))
             (reuse-before?
              (compiled-graph-matches-entry-text? before-compiled-graph canonical-path before-org-text))
             (adm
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
                    (diagnostics := #f))
                (admit-agent-org-document
                 source-path before-org-text
                 source-resolver: source-resolver
                 catalog: catalog
                 proposer-role: proposer-role
                 generation: generation
                 cut: cut
                 evidence: evidence
                 case-signals: case-signals
                 extra-contract-definitions: extra-contract-definitions
                 external-attestations: external-attestations
                 query-valid-time: query-valid-time
                 query-knowledge-time: query-knowledge-time
                 bitemporal-mutations: bitemporal-mutations))))
        (.o (:: @ OrgWritebackReceipt.)
            (accepted? := (.ref adm 'accepted?))
            (changed? := #f)
            (reason := (if (.ref adm 'accepted?) 'org-writeback-noop-converged (.ref adm 'reason)))
            (source-path := (.ref adm 'source-path))
            (proposer-role)
            (edit-count := 0)
            (before-digest := before-dig)
            (after-digest := (and (.ref adm 'accepted?) before-dig))
            (next-org-text := (and (.ref adm 'accepted?) before-org-text))
            (admission-receipt := adm)
            (violations := (.ref adm 'violations))
            (diagnostics := (.ref adm 'diagnostics)))))
     (else
      (with-catch
       (lambda (exn)
         ;; Never swallow authoritative Yuanxu watchdog stops or fatal runtime interrupts!
         (let ((check! (current-execution-progress-check)))
           (when (procedure? check!) (check!)))
         (when (or (heap-overflow-exception? exn)
                   (terminated-thread-exception? exn))
           (raise exn))
         (let ((diag (exception->string exn)))
           (.o (:: @ OrgWritebackReceipt.)
               (accepted? := #f)
               (changed? := #f)
               (reason := 'org-edit-apply-failed)
               (source-path)
               (proposer-role)
               (edit-count := (length edit-ops))
               (before-digest := before-dig)
               (after-digest := #f)
               (next-org-text := #f)
               (admission-receipt := #f)
               (violations := (list (list 'org-edit-apply-failed diag)))
               (diagnostics := diag))))
       (lambda ()
         (let* ((canonical-path (normalize-confined-org-path "" source-path))
                (candidate-text (org-apply-edits before-org-text edit-ops))
                (after-dig (digest (list 'org-writeback-doc.v1 canonical-path candidate-text)))
                (adm (admit-agent-org-mutation
                      canonical-path before-org-text candidate-text
                      source-resolver: source-resolver
                      catalog: catalog
                      proposer-role: proposer-role
                      generation: generation
                      cut: cut
                      evidence: evidence
                      case-signals: case-signals
                      extra-contract-definitions: extra-contract-definitions
                      before-compiled-graph: before-compiled-graph
                      external-attestations: external-attestations
                      query-valid-time: query-valid-time
                      query-knowledge-time: query-knowledge-time
                      bitemporal-mutations: bitemporal-mutations))
                (ok? (.ref adm 'accepted?)))
           (.o (:: @ OrgWritebackReceipt.)
               (accepted? := ok?)
               (changed? := (and ok? (not (equal? before-org-text candidate-text))))
               (reason := (if ok? 'org-writeback-admitted (.ref adm 'reason)))
               (source-path := canonical-path)
               (proposer-role)
               (edit-count := (length edit-ops))
               (before-digest := before-dig)
               (after-digest := (and ok? after-dig))
               (next-org-text := (and ok? candidate-text))
               (admission-receipt := adm)
               (violations := (.ref adm 'violations))
               (diagnostics := (.ref adm 'diagnostics))))))))))

(def (obligation-discharge-attestation ob (live-ev : :list))
  (let* ((pid (.ref ob 'obligation-id))
         (req-ev (.ref ob 'required-evidence-ids))
         (min-role (opt-ref ob 'min-trust-role 'observed-fact))
         (min-rank (evidence-authority-rank min-role))
         (premises (opt-ref ob 'premise-ids '()))
         (best-tier
          (if (null? req-ev)
            min-role
            (let loop ((rest req-ev) (min-found #f))
              (if (null? rest)
                (or min-found min-role)
                (let* ((eid (car rest))
                       (matching (filter (lambda (e)
                                           (and (equal? (.ref e 'evidence-id) eid)
                                                (eq? (.ref e 'endorsed?) #t)
                                                (not (.ref e 'retracted?))
                                                (>= (evidence-authority-rank (.ref e 'origin-tier)) min-rank)))
                                         live-ev))
                       (tier-for-e
                        (foldl (lambda (e acc)
                                 (let ((t (.ref e 'origin-tier)))
                                   (if (or (not acc)
                                           (> (evidence-authority-rank t) (evidence-authority-rank acc)))
                                     t acc)))
                               #f matching))
                       (next-min
                        (cond
                         ((not tier-for-e) min-found)
                         ((not min-found) tier-for-e)
                         ((< (evidence-authority-rank tier-for-e) (evidence-authority-rank min-found))
                          tier-for-e)
                         (else min-found))))
                  (loop (cdr rest) next-min))))))
         (sorted-ev (list-sort string<? req-ev))
         (rcpt (compute-org-discharge-receipt pid req-ev min-role premises sorted-ev best-tier)))
    (values (string-join sorted-ev ",") (symbol->string best-tier) rcpt)))

;;; Idempotently projects a solved `FusedReconcileDisclosure.` frontier onto
;;; ONLY the entry document's own obligation headlines (Slices 63, 71–73).
;;; In `ledger-mode: 'journal` (Clean Org Mode, Lean 4 Slice 73):
;;;   - Entry-local discharged headlines receive ONLY native Org `* DONE`
;;;     (ZERO `:DISCHARGE_RECEIPT:`, ZERO `:FRONTIER_STATUS:`, ZERO hashes!)
;;;   - Imported discharged gates emit ZERO edits to ANY `.org` file!
;;;   - All cryptographic discharge attestations + bitemporal seal coordinates
;;;     are emitted as pure `journal-attestations` for atomic SQLite WAL storage.
(def (project-frontier-to-org-edits
      (fused-disclosure :~ fused-reconcile-disclosure?)
      (entry-path : :string)
      (entry-org-text : :string)
      source-resolver: (source-resolver : :t := #f)
      catalog: (catalog : :t := DefaultOrgContractCatalog)
      proposer-role: (proposer-role :~ agentic-ai-lab-ai-agentic-context-trust-role? := 'observed-fact)
      generation: (generation : :fixnum := 1)
      case-signals: (case-signals :~ list? := '())
      extra-contract-definitions: (extra-contract-definitions :~ list? := '())
      before-compiled-graph: (before-compiled-graph : :t := #f)
      ledger-mode: (ledger-mode : :symbol := 'inline)
      sealed-valid-time: (sealed-valid-time : :fixnum := 0)
      sealed-knowledge-time: (sealed-knowledge-time : :fixnum := 0)
      external-attestations: (external-attestations :~ list? := '())
      query-valid-time: (query-valid-time :? :fixnum := #f)
      query-knowledge-time: (query-knowledge-time :? :fixnum := #f)
      bitemporal-mutations: (bitemporal-mutations :~ list? := '()))
  (unless (memq ledger-mode '(inline journal))
    (error "Unsupported ledger-mode (expected 'inline or 'journal)" ledger-mode))
  (let* ((canonical-entry (normalize-confined-org-path "" entry-path))
         (journal-mode? (eq? ledger-mode 'journal))
         (og (.ref fused-disclosure 'obligation-graph))
         (frontier (.ref fused-disclosure 'frontier))
         (cut-val (.ref og 'cut))
         (cut-str (string-append "cut-" (number->string cut-val)))
         (live-ev (obligation-graph-live-evidence og))
         (discharged-ids (map (lambda (o) (.ref o 'obligation-id))
                              (.ref frontier 'discharged-obligations)))
         (blocked-ids (map (lambda (o) (.ref o 'obligation-id))
                           (.ref frontier 'blocked-on-human-obligations)))
         (ob-by-id (make-hash-table))
         (ob-ids (map (lambda (o)
                        (hash-put! ob-by-id (.ref o 'obligation-id) o)
                        (.ref o 'obligation-id))
                      (.ref og 'obligations)))
         (entry-view (org-source-element-graph entry-org-text))
         (field-of (org-element-graph-field-of entry-view))
         (entry-headlines
          (filter (lambda (r) (equal? (.ref r 'kind) "headline"))
                  (list-sort (lambda (a b) (< (.ref a 'start) (.ref b 'start)))
                             (org-element-graph-records entry-view))))
         (entry-pid-set (make-hash-table))
         (ledger-headline-pid #f)
         (existing-ledger-raw "")
         (already-persisted-ids (if (object? before-compiled-graph)
                                  (opt-ref before-compiled-graph 'persisted-discharged-ids '())
                                  '()))
         (ext-att-oids
          (filter-map (lambda (att)
                        (cond
                         ((and (object? att) (.slot? att 'obligation-id)) (.ref att 'obligation-id))
                         ((and (list? att) (assq 'obligation-id att)) (cdr (assq 'obligation-id att)))
                         (else #f)))
                      external-attestations))
         (journal-att-rev '())
         (ops '()))
    ;; Emit pure external Journal attestations ONLY for newly discharged or
    ;; newly re-sealed obligations — never silently overwrite authentic earlier
    ;; `(sealed-valid-time, sealed-knowledge-time)` coordinates of obligations
    ;; already cleanly persisted & verified in the Journal!
    (for-each
     (lambda (pid)
       (let ((ob (hash-get ob-by-id pid)))
         (when (and ob
                    (not (and (member pid already-persisted-ids)
                              (member pid ext-att-oids))))
           (let-values (((_ev-csv tier-str _local-rcpt)
                         (obligation-discharge-attestation ob live-ev)))
             (let* ((req-ev (.ref ob 'required-evidence-ids))
                    (min-role (opt-ref ob 'min-trust-role 'observed-fact))
                    (premises (opt-ref ob 'premise-ids '()))
                    (deps (opt-ref ob 'depends-on '()))
                    (sorted-ev (list-sort string<? req-ev))
                    (tier-sym (string->symbol tier-str))
                    (rcpt (compute-org-imported-discharge-receipt
                           canonical-entry pid req-ev min-role premises sorted-ev tier-sym))
                    (dep-subjs (delete-duplicates/hash (cons pid (append premises deps)))))
               (when (pair? sorted-ev)
                 (set! journal-att-rev
                   (cons (.o (kind := 'agentic-ai-lab.graph-engine.journal-discharge-attestation.v1)
                             (entry-path := canonical-entry)
                             (obligation-id := pid)
                             (trust-tier := tier-sym)
                             (evidence-ids := sorted-ev)
                             (receipt := rcpt)
                             (sealed-valid-time)
                             (sealed-knowledge-time)
                             (clock-domain := +default-org-bitemporal-clock-domain+)
                             (dependency-subjects := dep-subjs))
                         journal-att-rev))))))))
     discharged-ids)
    (for-each
     (lambda (r)
       (let ((pid (string-trim (or (field-of r "property:ID") "")))
             (todo-type (or (field-of r "todo-type") ""))
             (frontier-status (string-trim (or (field-of r "property:FRONTIER_STATUS") "")))
             (discharged-cut (string-trim (or (field-of r "property:DISCHARGED_AT_CUT") "")))
             (existing-rcpt (string-trim (or (field-of r "property:DISCHARGE_RECEIPT") "")))
             (blocked-cut (string-trim (or (field-of r "property:BLOCKED_AT_CUT") "")))
             (ledger-kind (string-trim (or (field-of r "property:ATTESTATION_LEDGER") ""))))
         (unless (string-empty? pid)
           (hash-put! entry-pid-set pid #t))
         (when (and (equal? ledger-kind "imported-gates") (not (string-empty? pid)))
           (set! ledger-headline-pid pid)
           (set! existing-ledger-raw
             (string-trim (or (field-of r "property:ATTESTED_IMPORTED_DISCHARGES") ""))))
         (when (and (not (string-empty? pid)) (member pid ob-ids))
           (cond
            ((member pid discharged-ids)
             (unless (equal? todo-type "done")
               (set! ops (append ops (list (org-edit-set-todo pid "DONE")))))
             (unless journal-mode?
               (let-values (((ev-csv tier-str rcpt)
                             (obligation-discharge-attestation (hash-get ob-by-id pid) live-ev)))
                 (unless (and (equal? frontier-status "discharged")
                              (equal? discharged-cut cut-str)
                              (equal? existing-rcpt rcpt))
                   (set! ops
                     (append ops
                             (list (org-edit-upsert-properties
                                    pid
                                    (list (cons "DISCHARGED_AT_CUT" cut-str)
                                          (cons "DISCHARGE_EVIDENCE_IDS" ev-csv)
                                          (cons "DISCHARGE_RECEIPT" rcpt)
                                          (cons "DISCHARGE_TRUST_TIER" tier-str)
                                          (cons "FRONTIER_STATUS" "discharged"))
                                    #f))))))))
            ((member pid blocked-ids)
             (unless (equal? todo-type "todo")
               (set! ops (append ops (list (org-edit-set-todo pid "TODO")))))
             (unless journal-mode?
               (unless (and (equal? frontier-status "blocked-on-human")
                            (equal? blocked-cut cut-str))
                 (set! ops
                   (append ops
                           (list (org-edit-upsert-properties
                                  pid
                                  (list (cons "BLOCKED_AT_CUT" cut-str)
                                        (cons "FRONTIER_STATUS" "blocked-on-human"))
                                  #f)))))))))))
     entry-headlines)
    ;; Inline imported-gate ledger only in legacy `'inline` mode; `'journal` keeps `.org` 100% pure!
    (unless journal-mode?
      (let ((imported-discharged-ids
             (filter (lambda (pid) (not (hash-get entry-pid-set pid))) discharged-ids)))
        (when (pair? imported-discharged-ids)
          (let ((merged-tbl (make-hash-table)))
            (for-each
             (lambda (pr) (hash-put! merged-tbl (car pr) (cdr pr)))
             (parse-imported-discharge-ledger existing-ledger-raw))
            (for-each
             (lambda (pid)
               (let ((ob (hash-get ob-by-id pid)))
                 (when ob
                   (let-values (((_ev-csv tier-str _local-rcpt)
                                 (obligation-discharge-attestation ob live-ev)))
                     (let* ((req-ev (.ref ob 'required-evidence-ids))
                            (min-role (opt-ref ob 'min-trust-role 'observed-fact))
                            (premises (opt-ref ob 'premise-ids '()))
                            (sorted-ev (list-sort string<? req-ev))
                            (tier-sym (string->symbol tier-str))
                            (imp-rcpt (compute-org-imported-discharge-receipt
                                       canonical-entry pid req-ev min-role premises sorted-ev tier-sym)))
                       (when (pair? sorted-ev)
                         (hash-put! merged-tbl pid (list tier-sym sorted-ev imp-rcpt))))))))
             imported-discharged-ids)
            (let ((entries '()))
              (hash-for-each (lambda (k v) (set! entries (cons (cons k v) entries))) merged-tbl)
              (when (pair? entries)
                (let ((next-ledger-str (format-imported-discharge-ledger entries)))
                  (unless (equal? next-ledger-str existing-ledger-raw)
                    (if ledger-headline-pid
                      (set! ops
                        (append ops
                                (list (org-edit-upsert-properties
                                       ledger-headline-pid
                                       (list (cons "ATTESTATION_LEDGER" "imported-gates")
                                             (cons "ATTESTED_IMPORTED_DISCHARGES" next-ledger-str))
                                       #f))))
                      (set! ops
                        (append ops
                                (list (org-edit-append-section
                                       (make-org-section-spec
                                        1 "Imported Gate Discharge Attestations"
                                        properties:
                                        (list (cons "ID" "imported-discharge-ledger")
                                              (cons "ATTESTATION_LEDGER" "imported-gates")
                                              (cons "ATTESTED_IMPORTED_DISCHARGES" next-ledger-str))
                                        body: ""))))))))))))))
    (let* ((journal-attestations (reverse journal-att-rev))
           (wb (apply-governed-org-edits
                canonical-entry
                entry-org-text
                ops
                source-resolver: source-resolver
                catalog: catalog
                proposer-role: proposer-role
                generation: generation
                cut: cut-val
                evidence: (.ref og 'evidence)
                case-signals: case-signals
                extra-contract-definitions: extra-contract-definitions
                before-compiled-graph: before-compiled-graph
                external-attestations: (append journal-attestations external-attestations)
                query-valid-time: query-valid-time
                query-knowledge-time: query-knowledge-time
                bitemporal-mutations: bitemporal-mutations)))
      (.o (:: @ wb)
          (ledger-mode)
          (journal-attestations)))))

;;; Pure flat wire / 8-slot rooted C-ABI projection for `marlin-agent-core`
;;; host writeback (`runtime-executed?: #f`, `handoff-required?: #t`):
;;;   #(source-path accepted? reason proposer-role before-digest after-digest edit-count next-org-text)
(def (org-writeback-receipt->marlin-handoff (receipt :~ org-writeback-receipt?))
  (let* ((source-path (.ref receipt 'source-path))
         (accepted? (.ref receipt 'accepted?))
         (changed? (.ref receipt 'changed?))
         (reason (.ref receipt 'reason))
         (proposer-role (.ref receipt 'proposer-role))
         (before-digest (.ref receipt 'before-digest))
         (after-digest (.ref receipt 'after-digest))
         (edit-count (.ref receipt 'edit-count))
         (next-org-text (.ref receipt 'next-org-text))
         (alist
          (list (cons 'schema 'agentic-ai-lab.graph-engine.org-writeback-handoff.v1)
                (cons 'source-path source-path)
                (cons 'accepted? accepted?)
                (cons 'changed? changed?)
                (cons 'reason reason)
                (cons 'proposer-role proposer-role)
                (cons 'before-digest before-digest)
                (cons 'after-digest after-digest)
                (cons 'edit-count edit-count)
                (cons 'next-org-text next-org-text)
                (cons 'handoff-required? #t)
                (cons 'runtime-executed? #f)))
         (vec (vector source-path
                      accepted?
                      reason
                      proposer-role
                      before-digest
                      after-digest
                      edit-count
                      next-org-text)))
    (.o (kind := 'agentic-ai-lab.graph-engine.org-writeback-marlin-handoff.v1)
        (runtime-owner := "marlin-agent-core")
        (handoff-required? := #t)
        (runtime-executed? := #f)
        (action-authorized? := #f)
        (alist)
        (c-abi-vector := vec))))
