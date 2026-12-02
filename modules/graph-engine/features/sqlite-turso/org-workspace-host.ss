;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Optional `+sqlite-turso` Confined Workspace Org-Context Session Host &
;;; Command Runner (`modules/graph-engine/features/sqlite-turso/org-workspace-host.ss`).
;;;
;;; INVARIANT (Yuanxu INV-6):
;;; - Lives strictly inside optional `+sqlite-turso` Feature; NEVER loaded by
;;;   pure `(graph-engine)` core!
;;; - Composes confined workspace FS (`import-runtime.ss`), pure `OrgContextSession.`,
;;;   `MarlinDispatchEnvelope.` (`commit-org-writeback`), and Journal-First SQLite WAL
;;;   execution/cold recovery (`adapter.ss`) behind one single-command host API.

(import (only-in :clan/poo/object .o .ref .slot? object?)
        (only-in :std/encoding/json
                 json->string
                 string->json
                 make-JSONReadOptions
                 current-json-read-options)
        (only-in :std/error exception->string)
        (only-in :std/list/list every filter)
        (only-in :std/misc/ports read-file-string)
        (only-in :std/string/misc string-trim)
        (only-in :tao3k/yuanxu/ops/progress current-execution-progress-check)
        (only-in :tao3k/agentic-ai-lab/modules/query/semantic/orgize-source-interface
                 make-org-section-spec
                 org-edit-set-todo
                 org-edit-upsert-properties
                 org-edit-delete-properties
                 org-edit-set-checkbox
                 org-edit-append-section)
        (only-in :tao3k/agentic-ai-lab/modules/ai-agentic-context/types
                 agentic-ai-lab-ai-agentic-context-trust-role?)
        (only-in :tao3k/agentic-ai-lab/modules/ai-agentic-context/funs-scope
                 agentic-ai-lab-ai-agentic-context-digest)
        (only-in :tao3k/agentic-ai-lab/modules/ai-agentic-context/org-contract/elements
                 DefaultOrgContractCatalog)
        (only-in :tao3k/agentic-ai-lab/modules/ai-agentic-context/org-contract/imports
                 normalize-confined-org-path
                 org-import-graph?
                 org-contract-memo-stats)
        (only-in :tao3k/agentic-ai-lab/modules/ai-agentic-context/org-contract/import-runtime
                 make-confined-org-file-reader
                 read-confined-workspace-org-digest
                 resolve-org-import-graph-from-workspace)
        (only-in "../../obligation-graph.ss"
                 make-evidence-fact
                 make-obligation
                 make-obligation-graph)
        (only-in "../../delegation-fence.ss" make-capability-envelope)
        (only-in "../../convergent-tree.ss" make-context-trunk)
        (only-in "../../governed-context-bridge.ss"
                 make-graph-cedar-handoff
                 admit-graph-nono-sandbox)
        (only-in "../../task-actor.ss" task-actor? make-task-actor)
        (only-in :tao3k/agentic-ai-lab/modules/temporal-causality/runtime/durable-journal
                 journal-get
                 journal-put!
                 journal-evidence!
                 journal-receive!
                 journal-begin!
                 journal-commit!
                 journal-verify!)
        (only-in "../../org-temporal-gql-context.ss"
                 +default-org-bitemporal-clock-domain+
                 make-org-bitemporal-mutation
                 graph-org-gql-query
                 graph-org-gql-result->wire-alist)
        (only-in "../../org-context-compiler.ss"
                 org-compiled-context-graph?
                 compiled-graph-effective-evidence
                 fused-ascent-reconcile-and-disclose)
        (only-in "../../org-context-writeback.ss"
                 org-writeback-receipt?
                 org-writeback-receipt->marlin-handoff)
        (only-in "../../org-fleet-coordinator.ss"
                 compute-org-document-digest
                 make-org-worktree-writeback-proposal
                 reconcile-concurrent-org-writebacks
                 propagate-upstream-org-change
                 governed-durable-org-claim-writeback
                 governed-durable-org-handover-writeback)
        (only-in "../../org-context-session.ss"
                 OrgContextSession.
                 org-context-session?
                 open-org-context-session
                 org-context-session-apply-edits
                 org-context-session-project-frontier
                 org-context-session-advance-from-writeback
                 org-context-session->wire-alist
                 org-context-session->json-string)
        (only-in "../../marlin-handoff.ss"
                 make-graph-marlin-dispatch
                 reconcile-marlin-execution-receipt)
        "adapter.ss")

(export make-org-workspace-session-cache
        org-workspace-session-cache?
        org-workspace-session-cache-stats
        org-workspace-session-cache-evict!
        open-org-workspace-session
        commit-org-workspace-session-writeback!
        commit-org-workspace-fleet-proposals!
        claim-org-workspace-anchor!
        handover-org-workspace-anchor!
        sweep-org-workspace-upstream-invalidation
        recover-org-workspace-session!
        decode-json-trust-role
        decode-json-evidence-fact
        decode-json-org-edit-op
        load-journal-entry-attestations
        save-journal-entry-attestations!
        org-workspace-host-command
        org-workspace-host-handle-json-request
        org-workspace-host-serve-stdio!
        org-workspace-host-cli-main)

(def digest agentic-ai-lab-ai-agentic-context-digest)

;;; ---------------------------------------------------------------------------
;;; Content-Verified Multi-Workspace Live Session Cache (Lean 4 Slice 69 Sec 2)
;;; ---------------------------------------------------------------------------

(def +workspace-session-cache-limit+ 32)

(defstruct org-workspace-cache-state
  (tier1-entries tier2-entries session-hits compiled-hits misses evictions)
  final: #t)

(def (org-workspace-session-cache? x) => :boolean
  (org-workspace-cache-state? x))

(def (make-org-workspace-session-cache) => org-workspace-cache-state
  (make-org-workspace-cache-state (make-hash-table) (make-hash-table) 0 0 0 0))

(def (canonical-evidence-wire-key (evidence : :list)) => :list
  (map (lambda (e)
         (list (.ref e 'evidence-id)
               (if (.slot? e 'payload) (.ref e 'payload) #f)
               (.ref e 'origin-tier)
               (.ref e 'endorsed?)
               (.ref e 'retracted?)
               (if (.slot? e 'premise-ids) (.ref e 'premise-ids) '())))
       evidence))

(def (session-ordered-file-digests (sess :~ org-context-session?)) => :list
  (let (ig (.ref sess 'import-graph))
    (if (org-import-graph? ig)
      (map (lambda (c)
             (let (p (.ref c 'identity))
               (cons p (compute-org-document-digest p (.ref c 'source)))))
           (.ref ig 'ordered-cuts))
      (list (cons (.ref sess 'entry-path) (.ref sess 'entry-doc-digest))))))

(def (workspace-root-real-dir-or-false (ws : :string))
  (with-catch
   (lambda (exn)
     (let (check! (current-execution-progress-check))
       (when (procedure? check!) (check!)))
     (when (or (heap-overflow-exception? exn)
               (terminated-thread-exception? exn))
       (raise exn))
     #f)
   (lambda ()
     (let (norm (path-normalize ws))
       (and (eq? (file-info-type (file-info norm #f)) 'directory)
            norm)))))

(def (verify-ordered-files-match-disk? (norm-ws : :string) (ordered-digests : :list)) => :boolean
  (and (pair? ordered-digests)
       (with-catch
        (lambda (exn)
          (let (check! (current-execution-progress-check))
            (when (procedure? check!) (check!)))
          (when (or (heap-overflow-exception? exn)
                    (terminated-thread-exception? exn))
            (raise exn))
          #f)
        (lambda ()
          (every
           (lambda (pr)
             (let-values (((_c _fp _txt live-dig)
                           (read-confined-workspace-org-digest norm-ws (car pr))))
               (equal? live-dig (cdr pr))))
           ordered-digests)))))

(def (workspace-cache-tier1-key
      (norm-ws : :string)
      (canonical-entry : :string)
      (evidence : :list)
      (case-signals : :list)
      (focus-property-ids : :list)
      (drill-downs : :list)
      (viewer-actor-id :? :string)
      (max-disclosed-bytes :? :fixnum)
      (cut : :fixnum)
      (generation : :fixnum)) => :string
  (let (s (digest (list 'org-ws-tier1.v3
                        norm-ws canonical-entry
                        (canonical-evidence-wire-key evidence)
                        case-signals focus-property-ids drill-downs
                        viewer-actor-id max-disclosed-bytes cut generation)))
    (using (s : :string) s)))

(def (workspace-cache-tier2-key (norm-ws : :string) (canonical-entry : :string)) => :string
  (let (s (digest (list 'org-ws-tier2.v1 norm-ws canonical-entry)))
    (using (s : :string) s)))

(def (session-cache-evict-entry! (cache : org-workspace-cache-state)
                                 (norm-ws : :string)
                                 (canonical-entry : :string)) => :fixnum
  (let ((t1 (org-workspace-cache-state-tier1-entries cache))
        (t2 (org-workspace-cache-state-tier2-entries cache))
        (removed 0)
        (to-del '()))
    (hash-for-each
     (lambda (k entry)
       (when (and (equal? (.ref entry 'workspace-root) norm-ws)
                  (equal? (.ref entry 'entry-path) canonical-entry))
         (set! to-del (cons k to-del))))
     t1)
    (for-each (lambda (k) (hash-remove! t1 k) (set! removed (fx+ removed 1))) to-del)
    (let (k2 (workspace-cache-tier2-key norm-ws canonical-entry))
      (when (hash-get t2 k2)
        (hash-remove! t2 k2)
        (set! removed (fx+ removed 1))))
    (when (fx> removed 0)
      (set! (org-workspace-cache-state-evictions cache)
        (fx+ (org-workspace-cache-state-evictions cache) removed)))
    removed))

(def (org-workspace-session-cache-evict! cache (workspace-root :? :string := #f)) => :fixnum
  (if (not (org-workspace-cache-state? cache))
    0
    (using (cache : org-workspace-cache-state)
      (let ((t1 (org-workspace-cache-state-tier1-entries cache))
            (t2 (org-workspace-cache-state-tier2-entries cache)))
        (if (string? workspace-root)
          (let ((norm (or (workspace-root-real-dir-or-false workspace-root)
                          (path-normalize workspace-root)))
                (del1 '())
                (del2 '()))
            (hash-for-each
             (lambda (k entry)
               (when (equal? (.ref entry 'workspace-root) norm)
                 (set! del1 (cons k del1))))
             t1)
            (hash-for-each
             (lambda (k entry)
               (when (equal? (.ref entry 'workspace-root) norm)
                 (set! del2 (cons k del2))))
             t2)
            (for-each (lambda (k) (hash-remove! t1 k)) del1)
            (for-each (lambda (k) (hash-remove! t2 k)) del2)
            (let (n (fx+ (length del1) (length del2)))
              (set! (org-workspace-cache-state-evictions cache)
                (fx+ (org-workspace-cache-state-evictions cache) n))
              n))
          (let (n (fx+ (hash-length t1) (hash-length t2)))
            (hash-clear! t1)
            (hash-clear! t2)
            (set! (org-workspace-cache-state-evictions cache)
              (fx+ (org-workspace-cache-state-evictions cache) n))
            n))))))

(def (org-workspace-session-cache-stats cache)
  (let ((memo-al (org-contract-memo-stats))
        (valid? (org-workspace-cache-state? cache)))
    (list->hash-table
     (list (cons "ok" #t)
           (cons "session_entries" (if valid? (hash-length (org-workspace-cache-state-tier1-entries cache)) 0))
           (cons "compiled_entries" (if valid? (hash-length (org-workspace-cache-state-tier2-entries cache)) 0))
           (cons "session_hits" (if valid? (org-workspace-cache-state-session-hits cache) 0))
           (cons "compiled_hits" (if valid? (org-workspace-cache-state-compiled-hits cache) 0))
           (cons "misses" (if valid? (org-workspace-cache-state-misses cache) 0))
           (cons "evictions" (if valid? (org-workspace-cache-state-evictions cache) 0))
           (cons "file_memo_entries" (cdr (assq 'file-memo-entries memo-al)))
           (cons "unit_memo_entries" (cdr (assq 'unit-memo-entries memo-al)))
           (cons "unit_memo_hits" (cdr (assq 'unit-memo-hits memo-al)))
           (cons "unit_memo_misses" (cdr (assq 'unit-memo-misses memo-al)))
           (cons "action_authorized" #f)))))

(def (session-cache-store! cache (workspace-root : :string) (sess :~ org-context-session?)
                           (store-tier1? : :boolean := #t))
  (when (and (org-workspace-cache-state? cache)
             (eq? (.ref sess 'action-authorized?) #f)
             (null? (.ref sess 'extra-contract-definitions))
             (null? (.ref sess 'defeater-property-ids)))
    (using (cache : org-workspace-cache-state)
      (let (norm-ws (workspace-root-real-dir-or-false workspace-root))
        (when (string? norm-ws)
          (let* ((canonical-entry (.ref sess 'entry-path))
                 (ordered-digs (session-ordered-file-digests sess))
                 (t1 (org-workspace-cache-state-tier1-entries cache))
                 (t2 (org-workspace-cache-state-tier2-entries cache))
                 (k2 (workspace-cache-tier2-key norm-ws canonical-entry)))
            ;; When disk content for this entry changed, evict stale Tier-1 entries
            ;; for `(norm-ws, canonical-entry)` cleanly before recording the new state.
            (let (prev2 (hash-get t2 k2))
              (when (and prev2 (not (equal? (.ref prev2 'ordered-file-digests) ordered-digs)))
                (session-cache-evict-entry! cache norm-ws canonical-entry)))
            (when (fx>= (hash-length t2) +workspace-session-cache-limit+)
              (hash-clear! t2))
            (hash-put! t2 k2
                       (.o (workspace-root := norm-ws)
                           (entry-path := canonical-entry)
                           (ordered-file-digests := ordered-digs)
                           (entry-org-text := (.ref sess 'entry-org-text))
                           (entry-doc-digest := (.ref sess 'entry-doc-digest))
                           (import-graph := (.ref sess 'import-graph))
                           (compiled-context-graph := (.ref sess 'compiled-context-graph))))
            (when store-tier1?
              (when (fx>= (hash-length t1) +workspace-session-cache-limit+)
                (hash-clear! t1))
              (let (k1 (workspace-cache-tier1-key
                        norm-ws canonical-entry
                        (.ref sess 'evidence)
                        (.ref sess 'case-signals)
                        (.ref sess 'focus-property-ids)
                        (.ref sess 'drill-downs)
                        (opt-ref sess 'viewer-actor-id #f)
                        (opt-ref sess 'max-disclosed-bytes #f)
                        (.ref sess 'cut)
                        (.ref sess 'generation)))
                (hash-put! t1 k1
                           (.o (workspace-root := norm-ws)
                               (entry-path := canonical-entry)
                               (ordered-file-digests := ordered-digs)
                               (session := sess)))))))))))

;;; ---------------------------------------------------------------------------
;;; Externalized SQLite WAL Journal Discharge Attestation Ledger (Lean 4 Slice 73)
;;; Keeps `.org` files 100% pure human text while preserving hash-chained
;;; anti-spoof, consumer-local isolation, contract-tamper detection, and
;;; bitemporal causal-cone coordinates in SQLite WAL.
;;; ---------------------------------------------------------------------------

(def (journal-attestation-state-key (canonical-entry : :string)) => :string
  (string-append "org-discharge-attestations:" canonical-entry))

(def (load-journal-entry-attestations journal (entry-path : :string)) => :list
  (if (not journal)
    '()
    (let ((canonical-entry (normalize-confined-org-path "" entry-path)))
      (journal-verify! journal)
      (let ((raw (journal-get journal (journal-attestation-state-key canonical-entry))))
        (if (list? raw) raw '())))))

(def (save-journal-entry-attestations! journal (entry-path : :string) (new-attestations : :list)) => :fixnum
  (if (or (not journal) (null? new-attestations))
    0
    (let* ((canonical-entry (normalize-confined-org-path "" entry-path))
           (state-key (journal-attestation-state-key canonical-entry))
           (existing (load-journal-entry-attestations journal canonical-entry))
           (merged-tbl (make-hash-table)))
      (for-each
       (lambda (att)
         (let ((oid (if (object? att) (.ref att 'obligation-id) (cdr (assq 'obligation-id att)))))
           (hash-put! merged-tbl oid att)))
       existing)
      (for-each
       (lambda (att)
         (let ((oid (if (object? att) (.ref att 'obligation-id) (cdr (assq 'obligation-id att)))))
           (hash-put! merged-tbl oid att)))
       new-attestations)
      (let ((merged-list '()))
        (hash-for-each (lambda (_k v) (set! merged-list (cons v merged-list))) merged-tbl)
        (let* ((sorted
                (list-sort
                 (lambda (a b)
                   (let ((ka (if (object? a) (.ref a 'obligation-id) (cdr (assq 'obligation-id a))))
                         (kb (if (object? b) (.ref b 'obligation-id) (cdr (assq 'obligation-id b)))))
                     (string<? ka kb)))
                 merged-list))
               (existing-dig (digest (list 'journal-att-list.v1 canonical-entry existing)))
               (sorted-dig (digest (list 'journal-att-list.v1 canonical-entry sorted))))
          (if (equal? existing-dig sorted-dig)
            0
            (let ((event-id (string-append "att:" canonical-entry ":" sorted-dig)))
              (for-each
               (lambda (att)
                 (let* ((oid (if (object? att) (.ref att 'obligation-id) (cdr (assq 'obligation-id att))))
                        (rcpt (if (object? att) (.ref att 'receipt) (cdr (assq 'receipt att))))
                        (ev-key (string-append "att:" canonical-entry ":" oid ":" rcpt)))
                   (journal-evidence! journal ev-key att)))
               new-attestations)
              (journal-receive! journal event-id
                                (.o (kind := 'agentic-ai-lab.graph-engine.journal-attestation-commit.v1)
                                    (entry-path := canonical-entry)
                                    (digest := sorted-dig)
                                    (count := (length sorted))))
              (journal-begin! journal event-id)
              (journal-put! journal state-key sorted)
              (journal-commit! journal)
              (length new-attestations))))))))

(def (rebuild-session-from-cached-compiled
      (workspace-root : :string)
      t2-entry
      catalog
      (evidence :~ list?)
      (case-signals :~ list?)
      (focus-property-ids :~ list?)
      (drill-downs :~ list?)
      (viewer-actor-id :? :string)
      (max-disclosed-bytes :? :fixnum)
      (cut : :fixnum)
      (generation : :fixnum)
      external-attestations: (external-attestations :~ list? := '())
      query-valid-time: (query-valid-time :? :fixnum := #f)
      query-knowledge-time: (query-knowledge-time :? :fixnum := #f)
      bitemporal-mutations: (bitemporal-mutations :~ list? := '())
      ledger-mode: (ledger-mode : :symbol := 'inline))
  (let* ((reader (make-confined-org-file-reader workspace-root))
         (canonical-entry (.ref t2-entry 'entry-path))
         (ig (.ref t2-entry 'import-graph))
         (cached-ccg (.ref t2-entry 'compiled-context-graph))
         (cached-og (.ref cached-ccg 'obligation-graph)))
    (let-values (((eff-ev persisted-ids bt-inv-ids bt-cones)
                  (compiled-graph-effective-evidence
                   cached-ccg evidence
                   external-attestations: external-attestations
                   query-valid-time: query-valid-time
                   query-knowledge-time: query-knowledge-time
                   bitemporal-mutations: bitemporal-mutations)))
      (let* ((next-og (make-obligation-graph
                       (string-append "session:" canonical-entry)
                       cut: cut
                       obligations: (.ref cached-og 'obligations)
                       hypotheses: (.ref cached-og 'hypotheses)
                       evidence: eff-ev
                       det-tasks: (.ref cached-og 'det-tasks)
                       synthesis-holes: (.ref cached-og 'synthesis-holes)
                       cedar-grant-live?: (.ref cached-og 'cedar-grant-live?)
                       mcp-manifest-healthy?: (.ref cached-og 'mcp-manifest-healthy?)
                       max-reconcile-steps: (.ref cached-og 'max-reconcile-steps)))
             (next-ccg (.o (:: @ cached-ccg)
                           (obligation-graph := next-og)
                           (persisted-discharged-ids := persisted-ids)
                           (bitemporal-invalidated-ids := bt-inv-ids)
                           (bitemporal-cone-receipts := bt-cones)
                           (caller-evidence := evidence)))
             (fused (fused-ascent-reconcile-and-disclose
                     next-ccg
                     obligation-graph: next-og
                     focus-property-ids: focus-property-ids
                     defeater-property-ids: '()
                     drill-downs: drill-downs
                     case-signals: case-signals
                     viewer-actor-id: viewer-actor-id
                     max-disclosed-bytes: max-disclosed-bytes
                     query-valid-time: query-valid-time
                     query-knowledge-time: query-knowledge-time)))
        (.o (:: @ OrgContextSession.)
            (entry-path := canonical-entry)
            (entry-org-text := (.ref t2-entry 'entry-org-text))
            (entry-doc-digest := (.ref t2-entry 'entry-doc-digest))
            (import-graph := ig)
            (compiled-context-graph := next-ccg)
            (fused-disclosure := fused)
            (source-resolver := reader)
            (catalog)
            (extra-contract-definitions := '())
            (evidence)
            (case-signals)
            (focus-property-ids)
            (defeater-property-ids := '())
            (drill-downs)
            (viewer-actor-id)
            (max-disclosed-bytes)
            (external-attestations)
            (query-valid-time)
            (query-knowledge-time)
            (bitemporal-mutations)
            (ledger-mode)
            (cut)
            (generation))))))

;;; Opens a live `OrgContextSession.` directly from a real confined workspace
;;; directory (rejecting symlinks, path escapes, contract failures & TOCTOU drift).
;;; When `session-cache:` is provided, reuses Tier-1 (exact session) or Tier-2
;;; (compiled graph) ONLY after verifying every file's live on-disk SHA-256 digest!
(def (open-org-workspace-session
      (workspace-root : :string)
      (entry-rel-path : :string)
      catalog: (catalog : :t := DefaultOrgContractCatalog)
      extra-contract-definitions: (extra-contract-definitions :~ list? := '())
      evidence: (evidence :~ list? := '())
      case-signals: (case-signals :~ list? := '())
      focus-property-ids: (focus-property-ids :~ list? := '())
      defeater-property-ids: (defeater-property-ids :~ list? := '())
      drill-downs: (drill-downs :~ list? := '())
      viewer-actor-id: (viewer-actor-id :? :string := #f)
      max-disclosed-bytes: (max-disclosed-bytes :? :fixnum := #f)
      external-attestations: (external-attestations :~ list? := '())
      query-valid-time: (query-valid-time :? :fixnum := #f)
      query-knowledge-time: (query-knowledge-time :? :fixnum := #f)
      bitemporal-mutations: (bitemporal-mutations :~ list? := '())
      ledger-mode: (ledger-mode : :symbol := 'inline)
      cut: (cut : :fixnum := 1)
      generation: (generation : :fixnum := 1)
      session-cache: (session-cache : :t := #f))
  (let* ((tier1-eligible? (and (null? external-attestations)
                               (not (fixnum? query-valid-time))
                               (not (fixnum? query-knowledge-time))
                               (null? bitemporal-mutations)
                               (eq? ledger-mode 'inline)))
         (cacheable? (and (org-workspace-session-cache? session-cache)
                          (eq? catalog DefaultOrgContractCatalog)
                          (null? extra-contract-definitions)
                          (null? defeater-property-ids))))
    (or
     (and cacheable?
          (using (session-cache : org-workspace-cache-state)
            (let (norm-ws (workspace-root-real-dir-or-false workspace-root))
              (and (string? norm-ws)
                   (let* ((canonical-entry (normalize-confined-org-path "" entry-rel-path))
                          (t1 (org-workspace-cache-state-tier1-entries session-cache))
                          (t2 (org-workspace-cache-state-tier2-entries session-cache))
                          (k1 (and tier1-eligible?
                                   (workspace-cache-tier1-key
                                    norm-ws canonical-entry evidence case-signals focus-property-ids
                                    drill-downs viewer-actor-id max-disclosed-bytes cut generation)))
                          (e1 (and k1 (hash-get t1 k1))))
                     (cond
                      ((and e1
                            (eq? (.ref (.ref e1 'session) 'action-authorized?) #f)
                            (verify-ordered-files-match-disk? norm-ws (.ref e1 'ordered-file-digests)))
                       (set! (org-workspace-cache-state-session-hits session-cache)
                         (fx+ (org-workspace-cache-state-session-hits session-cache) 1))
                       (.ref e1 'session))
                      (else
                       (when e1
                         (session-cache-evict-entry! session-cache norm-ws canonical-entry))
                       (let* ((k2 (workspace-cache-tier2-key norm-ws canonical-entry))
                              (e2 (hash-get t2 k2)))
                         (if (and e2
                                  (verify-ordered-files-match-disk? norm-ws (.ref e2 'ordered-file-digests)))
                           (let (rebuilt (rebuild-session-from-cached-compiled
                                          workspace-root e2 catalog evidence case-signals
                                          focus-property-ids drill-downs viewer-actor-id
                                          max-disclosed-bytes cut generation
                                          external-attestations: external-attestations
                                          query-valid-time: query-valid-time
                                          query-knowledge-time: query-knowledge-time
                                          bitemporal-mutations: bitemporal-mutations
                                          ledger-mode: ledger-mode))
                             (set! (org-workspace-cache-state-compiled-hits session-cache)
                               (fx+ (org-workspace-cache-state-compiled-hits session-cache) 1))
                             (when tier1-eligible?
                               (session-cache-store! session-cache workspace-root rebuilt #t))
                             rebuilt)
                           (begin
                             (when e2
                               (session-cache-evict-entry! session-cache norm-ws canonical-entry))
                             (set! (org-workspace-cache-state-misses session-cache)
                               (fx+ (org-workspace-cache-state-misses session-cache) 1))
                             #f))))))))))
     (let* ((reader (make-confined-org-file-reader workspace-root))
            (ig (resolve-org-import-graph-from-workspace
                 workspace-root entry-rel-path
                 catalog: catalog
                 generation: generation
                 extra-contract-definitions: extra-contract-definitions))
            (sess (open-org-context-session
                   (.ref ig 'entry-path)
                   import-graph: ig
                   source-resolver: reader
                   catalog: catalog
                   extra-contract-definitions: extra-contract-definitions
                   evidence: evidence
                   case-signals: case-signals
                   focus-property-ids: focus-property-ids
                   defeater-property-ids: defeater-property-ids
                   drill-downs: drill-downs
                   viewer-actor-id: viewer-actor-id
                   max-disclosed-bytes: max-disclosed-bytes
                   external-attestations: external-attestations
                   query-valid-time: query-valid-time
                   query-knowledge-time: query-knowledge-time
                   bitemporal-mutations: bitemporal-mutations
                   ledger-mode: ledger-mode
                   cut: cut
                   generation: generation)))
       (when cacheable?
         (session-cache-store! session-cache workspace-root sess tier1-eligible?))
       sess))))

;;; Atomically commits an admitted `OrgWritebackReceipt.` through
;;; `MarlinDispatchEnvelope.` (`commit-org-writeback`) + Journal-First SQLite WAL
;;; + POSIX atomic CAS rename, then reloads the verified live session from disk.
(def (commit-org-workspace-session-writeback!
      journal
      (workspace-root : :string)
      (session :~ org-context-session?)
      (actor :~ task-actor?)
      (writeback-receipt :~ org-writeback-receipt?)
      cedar-handoff: (cedar-handoff : :t := #f)
      sandbox-admission: (sandbox-admission : :t := #f)
      simulate-crash-before-disk-rename?: (simulate-crash-before-disk-rename? : :boolean := #f))
  (cond
   ((not (.ref writeback-receipt 'accepted?))
    (.o (kind := 'agentic-ai-lab.graph-engine.org-workspace-commit-result.v1)
        (committed? := #f)
        (changed? := #f)
        (reason := (.ref writeback-receipt 'reason))
        (session)
        (marlin-receipt := #f)
        (dispatch-errors := (list (.ref writeback-receipt 'reason)))))
   ((not (.ref writeback-receipt 'changed?))
    (let* ((j-atts (if (.slot? writeback-receipt 'journal-attestations)
                     (.ref writeback-receipt 'journal-attestations)
                     '()))
           (l-mode (if (.slot? writeback-receipt 'ledger-mode)
                     (.ref writeback-receipt 'ledger-mode)
                     'inline))
           (persisted-n (if (and (eq? l-mode 'journal) (pair? j-atts))
                          (save-journal-entry-attestations! journal (.ref session 'entry-path) j-atts)
                          0)))
      (.o (kind := 'agentic-ai-lab.graph-engine.org-workspace-commit-result.v1)
          (committed? := #t)
          (changed? := (fx> persisted-n 0))
          (reason := (if (fx> persisted-n 0)
                       'org-workspace-journal-attestations-committed
                       'org-workspace-writeback-noop))
          (journal-attestations-persisted := persisted-n)
          (session)
          (marlin-receipt := #f)
          (dispatch-errors := '()))))
   (else
    (let* ((j-atts (if (.slot? writeback-receipt 'journal-attestations)
                     (.ref writeback-receipt 'journal-attestations)
                     '()))
           (l-mode (if (.slot? writeback-receipt 'ledger-mode)
                     (.ref writeback-receipt 'ledger-mode)
                     'inline))
           (handoff (org-writeback-receipt->marlin-handoff writeback-receipt))
           (disp (make-graph-marlin-dispatch
                  actor
                  operation: 'commit-org-writeback
                  cedar-handoff: cedar-handoff
                  sandbox-admission: sandbox-admission
                  org-writeback-handoff: handoff
                  substrate-target: 'sqlite-turso
                  request-id: (string-append "org-session:" (.ref actor 'task-id)
                                             ":g" (number->string (.ref session 'generation))
                                             ":c" (number->string (.ref session 'cut))
                                             ":" (.ref writeback-receipt 'after-digest)))))
      (if (not (.ref disp 'admitted?))
        (.o (kind := 'agentic-ai-lab.graph-engine.org-workspace-commit-result.v1)
            (committed? := #f)
            (changed? := #f)
            (reason := (car (.ref disp 'errors)))
            (journal-attestations-persisted := 0)
            (session)
            (marlin-receipt := #f)
            (dispatch-errors := (.ref disp 'errors)))
        (let* ((ig (.ref session 'import-graph))
               (exp-imp (and (object? ig) (.slot? ig 'import-digest) (.ref ig 'import-digest)))
               (persisted-n (if (and (eq? l-mode 'journal) (pair? j-atts))
                              (save-journal-entry-attestations! journal (.ref session 'entry-path) j-atts)
                              0))
               (rcpt (durable-trunk-execute-marlin-dispatch!
                      journal
                      (.ref disp 'envelope)
                      workspace-root: workspace-root
                      expected-import-digest: exp-imp
                      simulate-crash-before-disk-rename?: simulate-crash-before-disk-rename?))
               (rec (reconcile-marlin-execution-receipt actor rcpt))
               (reloaded
                (if simulate-crash-before-disk-rename?
                  session
                  (let-values (((_c _fp _disk-txt disk-dig)
                                (read-confined-workspace-org-digest workspace-root (.ref session 'entry-path))))
                    (unless (equal? disk-dig (.ref writeback-receipt 'after-digest))
                      (error "Post-commit on-disk digest mismatch against admitted writeback"
                             (.ref session 'entry-path) (.ref writeback-receipt 'after-digest) disk-dig))
                    (org-context-session-advance-from-writeback session writeback-receipt)))))
          (.o (kind := 'agentic-ai-lab.graph-engine.org-workspace-commit-result.v1)
              (committed? := #t)
              (changed? := (not simulate-crash-before-disk-rename?))
              (reason := (if simulate-crash-before-disk-rename?
                           'journal-committed-pending-disk-rename
                           'org-workspace-writeback-committed))
              (journal-attestations-persisted := persisted-n)
              (session := reloaded)
              (marlin-receipt := rcpt)
              (actor-reconciliation := rec)
              (dispatch-errors := '()))))))))

;;; Cold-recovers an Org workspace from SQLite WAL (`durable-trunk-recover-org-writeback`)
;;; and reloads the verified `OrgContextSession.` when converged or rolled forward.
(def (recover-org-workspace-session!
      journal
      (workspace-root : :string)
      (entry-rel-path : :string)
      catalog: (catalog : :t := DefaultOrgContractCatalog)
      extra-contract-definitions: (extra-contract-definitions :~ list? := '())
      evidence: (evidence :~ list? := '())
      case-signals: (case-signals :~ list? := '())
      focus-property-ids: (focus-property-ids :~ list? := '())
      session-cache: (session-cache : :t := #f))
  (let ((rec (durable-trunk-recover-org-writeback journal workspace-root entry-rel-path)))
    (if (not (.ref rec 'recovered?))
      (.o (kind := 'agentic-ai-lab.graph-engine.org-workspace-recovery-session.v1)
          (recovered? := #f)
          (recovery-action := (.ref rec 'recovery-action))
          (recovery-receipt := rec)
          (session := #f))
      (let ((sess (open-org-workspace-session
                   workspace-root
                   (.ref rec 'source-path)
                   catalog: catalog
                   extra-contract-definitions: extra-contract-definitions
                   evidence: evidence
                   case-signals: case-signals
                   focus-property-ids: focus-property-ids
                   session-cache: session-cache)))
        (.o (kind := 'agentic-ai-lab.graph-engine.org-workspace-recovery-session.v1)
            (recovered? := #t)
            (recovery-action := (.ref rec 'recovery-action))
            (recovery-receipt := rec)
            (session := sess))))))

(def (encode-host-json tbl) => :string
  (let ((s (json->string tbl)))
    (using (s : :string)
      s)))

(def (split-csv-nonempty (raw : :string))
  (filter (lambda (s) (not (string-empty? s)))
          (map string-trim (string-split raw #\,))))

(def (opt-ref obj key default)
  (if (and (object? obj) (.slot? obj key)) (.ref obj key) default))

;;; All-or-nothing multi-worktree concurrent Org fleet rebase & atomic SQLite WAL
;;; commit (Lean 4 Slice 64 + Slice 65 + Slice 66 Section 3):
;;;   - Runs `reconcile-concurrent-org-writebacks` (native `gerbil-ascent`
;;;     transitive byte-span anchor overlap + active lease exclusivity + import-digest CAS)
;;;   - On ANY conflict, lease violation, stale import digest, or contract failure:
;;;     ZERO WAL writes and ZERO workspace disk mutations!
;;;   - On full admission: atomically commits merged result via `commit-org-workspace-session-writeback!`.
(def (commit-org-workspace-fleet-proposals!
      journal
      (workspace-root : :string)
      (session :~ org-context-session?)
      (coordinator-actor :~ task-actor?)
      (proposals :~ list?)
      live-actors: (live-actors :~ list? := '())
      cedar-handoff: (cedar-handoff : :t := #f)
      sandbox-admission: (sandbox-admission : :t := #f)
      now: (now : :fixnum := 0)
      max-proposer-role: (max-proposer-role :~ agentic-ai-lab-ai-agentic-context-trust-role? := 'observed-fact)
      simulate-crash-before-disk-rename?: (simulate-crash-before-disk-rename? : :boolean := #f))
  (let* ((ig (.ref session 'import-graph))
         (live-imp (and (object? ig) (.slot? ig 'import-digest) (.ref ig 'import-digest)))
         (rebase (reconcile-concurrent-org-writebacks
                  (.ref session 'entry-path)
                  (.ref session 'entry-org-text)
                  proposals
                  live-actors: live-actors
                  source-resolver: (.ref session 'source-resolver)
                  catalog: (.ref session 'catalog)
                  generation: (.ref session 'generation)
                  cut: (.ref session 'cut)
                  evidence: (.ref session 'evidence)
                  case-signals: (.ref session 'case-signals)
                  extra-contract-definitions: (.ref session 'extra-contract-definitions)
                  live-import-digest: live-imp
                  now: now
                  max-proposer-role: max-proposer-role
                  before-compiled-graph: (.ref session 'compiled-context-graph)))
         (report (opt-ref rebase 'conflict-report #f))
         (raw-conflicts (if report (opt-ref report 'concurrent-conflicts '()) '()))
         (raw-leases (if report (opt-ref report 'lease-conflicts '()) '()))
         (raw-rejections (if report (opt-ref report 'claim-rejections '()) '()))
         (wire-conflicts
          (map (lambda (c)
                 (list->hash-table
                  (list (cons "actor_a" (.ref c 'actor-a))
                        (cons "actor_b" (.ref c 'actor-b))
                        (cons "target_a" (.ref c 'target-a))
                        (cons "target_b" (.ref c 'target-b))
                        (cons "kind" "concurrent-anchor-overlap"))))
               raw-conflicts))
         (wire-leases
          (map (lambda (l)
                 (list->hash-table
                  (list (cons "actor_id" (.ref l 'actor-id))
                        (cons "target_anchor" (.ref l 'target-anchor))
                        (cons "leased_anchor" (.ref l 'leased-anchor))
                        (cons "lease_owner" (.ref l 'lease-owner)))))
               raw-leases))
         (wire-rejections
          (map (lambda (r)
                 (list->hash-table
                  (list (cons "actor_id" (.ref r 'actor-id))
                        (cons "task_id" (.ref r 'task-id))
                        (cons "reason" (symbol->string (.ref r 'reason))))))
               raw-rejections)))
    (if (not (.ref rebase 'accepted?))
      (let ((jout (encode-host-json
                   (list->hash-table
                    (list (cons "ok" #f)
                          (cons "committed" #f)
                          (cons "reason" (symbol->string (.ref rebase 'reason)))
                          (cons "entry_path" (.ref session 'entry-path))
                          (cons "applied_actor_ids" '())
                          (cons "conflicts" wire-conflicts)
                          (cons "lease_conflicts" wire-leases)
                          (cons "claim_rejections" wire-rejections)
                          (cons "action_authorized" #f))))))
        (.o (kind := 'agentic-ai-lab.graph-engine.org-workspace-fleet-commit-result.v1)
            (ok? := #f)
            (committed? := #f)
            (changed? := #f)
            (reason := (.ref rebase 'reason))
            (applied-actor-ids := '())
            (session)
            (rebase-receipt := rebase)
            (commit-result := #f)
            (json-output := jout)
            (action-authorized? := #f)))
      (let* ((final-wb (.ref rebase 'final-writeback-receipt))
             (commit (commit-org-workspace-session-writeback!
                      journal workspace-root session coordinator-actor final-wb
                      cedar-handoff: cedar-handoff
                      sandbox-admission: sandbox-admission
                      simulate-crash-before-disk-rename?: simulate-crash-before-disk-rename?))
             (ok? (.ref commit 'committed?))
             (final-sess (.ref commit 'session))
             (applied (.ref rebase 'applied-actor-ids))
             (jout (encode-host-json
                    (list->hash-table
                     (list (cons "ok" ok?)
                           (cons "committed" ok?)
                           (cons "changed" (if (.slot? commit 'changed?) (.ref commit 'changed?) #f))
                           (cons "reason" (symbol->string (.ref commit 'reason)))
                           (cons "entry_path" (.ref final-sess 'entry-path))
                           (cons "entry_doc_digest" (.ref final-sess 'entry-doc-digest))
                           (cons "applied_actor_ids" applied)
                           (cons "conflicts" '())
                           (cons "lease_conflicts" '())
                           (cons "action_authorized" #f))))))
        (.o (kind := 'agentic-ai-lab.graph-engine.org-workspace-fleet-commit-result.v1)
            (ok? := ok?)
            (committed? := ok?)
            (changed? := (if (.slot? commit 'changed?) (.ref commit 'changed?) #f))
            (reason := (.ref commit 'reason))
            (applied-actor-ids := (if ok? applied '()))
            (session := final-sess)
            (rebase-receipt := rebase)
            (commit-result := commit)
            (json-output := jout)
            (action-authorized? := #f))))))

;;; Atomically claims an Org section anchor (`:OWNER_ACTOR:` + lease properties)
;;; on disk through `governed-durable-org-claim-writeback` + SQLite WAL + CAS rename.
(def (claim-org-workspace-anchor!
      journal
      (workspace-root : :string)
      (session :~ org-context-session?)
      (actor :~ task-actor?)
      (node-id : :string)
      (actor-id : :string)
      (worktree : :string)
      (lease-epoch : :fixnum)
      now: (now : :fixnum := 0)
      ttl: (ttl : :fixnum := 120)
      proposer-role: (proposer-role :~ agentic-ai-lab-ai-agentic-context-trust-role? := 'observed-fact)
      cedar-handoff: (cedar-handoff : :t := #f)
      sandbox-admission: (sandbox-admission : :t := #f))
  (let* ((wb (governed-durable-org-claim-writeback
              (.ref session 'entry-path)
              (.ref session 'entry-org-text)
              node-id actor-id worktree lease-epoch
              now: now ttl: ttl
              source-resolver: (.ref session 'source-resolver)
              catalog: (.ref session 'catalog)
              proposer-role: proposer-role
              evidence: (.ref session 'evidence)
              before-compiled-graph: (.ref session 'compiled-context-graph)))
         (commit (commit-org-workspace-session-writeback!
                  journal workspace-root session actor wb
                  cedar-handoff: cedar-handoff
                  sandbox-admission: sandbox-admission)))
    (.o (kind := 'agentic-ai-lab.graph-engine.org-workspace-lease-result.v1)
        (operation := 'claim)
        (ok? := (.ref commit 'committed?))
        (changed? := (if (.slot? commit 'changed?) (.ref commit 'changed?) #f))
        (reason := (.ref commit 'reason))
        (node-id)
        (actor-id)
        (session := (.ref commit 'session))
        (writeback-receipt := wb)
        (commit-result := commit)
        (json-output :=
         (encode-host-json
          (list->hash-table
           (list (cons "ok" (.ref commit 'committed?))
                 (cons "changed" (if (.slot? commit 'changed?) (.ref commit 'changed?) #f))
                 (cons "operation" "claim")
                 (cons "node_id" node-id)
                 (cons "actor_id" actor-id)
                 (cons "reason" (symbol->string (.ref commit 'reason)))
                 (cons "entry_path" (.ref (.ref commit 'session) 'entry-path))
                 (cons "entry_doc_digest" (.ref (.ref commit 'session) 'entry-doc-digest))
                 (cons "action_authorized" #f)))))
        (action-authorized? := #f))))

;;; Atomically transfers custody of an actively leased Org section anchor through
;;; `governed-durable-org-handover-writeback` + SQLite WAL + CAS rename.
(def (handover-org-workspace-anchor!
      journal
      (workspace-root : :string)
      (session :~ org-context-session?)
      (actor :~ task-actor?)
      (node-id : :string)
      (from-actor-id : :string)
      (next-actor-id : :string)
      (next-worktree : :string)
      (next-lease-epoch : :fixnum)
      custody-oid: (custody-oid : :string := "custody:transfer")
      now: (now : :fixnum := 0)
      ttl: (ttl : :fixnum := 120)
      proposer-role: (proposer-role :~ agentic-ai-lab-ai-agentic-context-trust-role? := 'observed-fact)
      cedar-handoff: (cedar-handoff : :t := #f)
      sandbox-admission: (sandbox-admission : :t := #f))
  (let* ((wb (governed-durable-org-handover-writeback
              (.ref session 'entry-path)
              (.ref session 'entry-org-text)
              node-id from-actor-id next-actor-id next-worktree next-lease-epoch
              custody-oid: custody-oid
              now: now ttl: ttl
              source-resolver: (.ref session 'source-resolver)
              catalog: (.ref session 'catalog)
              proposer-role: proposer-role
              evidence: (.ref session 'evidence)
              before-compiled-graph: (.ref session 'compiled-context-graph)))
         (commit (commit-org-workspace-session-writeback!
                  journal workspace-root session actor wb
                  cedar-handoff: cedar-handoff
                  sandbox-admission: sandbox-admission)))
    (.o (kind := 'agentic-ai-lab.graph-engine.org-workspace-lease-result.v1)
        (operation := 'handover)
        (ok? := (.ref commit 'committed?))
        (changed? := (if (.slot? commit 'changed?) (.ref commit 'changed?) #f))
        (reason := (.ref commit 'reason))
        (node-id)
        (from-actor-id)
        (next-actor-id)
        (session := (.ref commit 'session))
        (writeback-receipt := wb)
        (commit-result := commit)
        (json-output :=
         (encode-host-json
          (list->hash-table
           (list (cons "ok" (.ref commit 'committed?))
                 (cons "changed" (if (.slot? commit 'changed?) (.ref commit 'changed?) #f))
                 (cons "operation" "handover")
                 (cons "node_id" node-id)
                 (cons "from_actor_id" from-actor-id)
                 (cons "next_actor_id" next-actor-id)
                 (cons "reason" (symbol->string (.ref commit 'reason)))
                 (cons "entry_path" (.ref (.ref commit 'session) 'entry-path))
                 (cons "entry_doc_digest" (.ref (.ref commit 'session) 'entry-doc-digest))
                 (cons "action_authorized" #f)))))
        (action-authorized? := #f))))

;;; Sweeps multiple workspace entry Org files against changed upstream `.org`
;;; paths via native `gerbil-ascent` transitive import-DAG reachability
;;; (`propagate-upstream-org-change`), leaving unaffected work files untouched.
(def (sweep-org-workspace-upstream-invalidation
      (workspace-root : :string)
      (entry-rel-paths :~ list?)
      (updated-org-paths :~ list?)
      catalog: (catalog : :t := DefaultOrgContractCatalog)
      extra-contract-definitions: (extra-contract-definitions :~ list? := '()))
  (let* ((bindings
          (map (lambda (ep)
                 (let ((ig (resolve-org-import-graph-from-workspace
                            workspace-root ep
                            catalog: catalog
                            extra-contract-definitions: extra-contract-definitions)))
                   (.o (actor-id := (.ref ig 'entry-path))
                       (task-id := (.ref ig 'entry-path))
                       (import-graph := ig)
                       (apex-obligation-id := (.ref ig 'entry-path)))))
               entry-rel-paths))
         (rep (propagate-upstream-org-change bindings updated-org-paths))
         (inv-wire
          (map (lambda (e)
                 (list->hash-table
                  (list (cons "entry_path" (.ref e 'actor-id))
                        (cons "triggered_upstream_paths" (.ref e 'triggered-upstream-paths))
                        (cons "stale_import_digest" (.ref e 'stale-import-digest)))))
               (.ref rep 'invalidated-actors)))
         (ev-wire
          (map (lambda (ev)
                 (list->hash-table
                  (list (cons "event_kind" (symbol->string (.ref ev 'event-kind)))
                        (cons "entry_path" (.ref ev 'actor-id))
                        (cons "defeater_id" (.ref ev 'defeater-id)))))
               (.ref rep 'bitemporal-events)))
         (inv-paths (map (lambda (e) (.ref e 'actor-id)) (.ref rep 'invalidated-actors)))
         (unaff-paths (.ref rep 'unaffected-actors))
         (jout (encode-host-json
                (list->hash-table
                 (list (cons "schema" "agentic-ai-lab.graph-engine.org-upstream-invalidation-wire.v1")
                       (cons "ok" #t)
                       (cons "updated_paths" (.ref rep 'updated-paths))
                       (cons "invalidated_entries" inv-paths)
                       (cons "invalidated_details" inv-wire)
                       (cons "unaffected_entries" unaff-paths)
                       (cons "bitemporal_events" ev-wire)
                       (cons "action_authorized" #f))))))
    (.o (kind := 'agentic-ai-lab.graph-engine.org-workspace-invalidation-sweep.v1)
        (ok? := #t)
        (updated-paths := (.ref rep 'updated-paths))
        (invalidated-entries := inv-paths)
        (unaffected-entries := unaff-paths)
        (invalidation-report := rep)
        (json-output := jout)
        (action-authorized? := #f))))

;;; Single-command typed host dispatcher for CLI / Agent / Marlin integration.
;;; Supported commands: `'inspect`, `'reconcile`, `'project-and-commit`, `'recover`,
;;; `'fleet-rebase-and-commit`, `'claim`, `'handover`, `'sweep-upstream-invalidation`.
(def (org-workspace-host-command
      (command : :symbol)
      (workspace-root : :string)
      (entry-rel-path : :string)
      journal: (journal : :t := #f)
      actor: (actor : :t := #f)
      cedar-handoff: (cedar-handoff : :t := #f)
      sandbox-admission: (sandbox-admission : :t := #f)
      evidence: (evidence :~ list? := '())
      case-signals: (case-signals :~ list? := '())
      focus-property-ids: (focus-property-ids :~ list? := '())
      proposer-role: (proposer-role :~ agentic-ai-lab-ai-agentic-context-trust-role? := 'observed-fact)
      cut: (cut : :fixnum := 1)
      proposals: (proposals :~ list? := '())
      live-actors: (live-actors :~ list? := '())
      node-id: (node-id :? :string := #f)
      actor-id: (actor-id :? :string := #f)
      from-actor-id: (from-actor-id :? :string := #f)
      next-actor-id: (next-actor-id :? :string := #f)
      worktree: (worktree : :string := "wt/main")
      lease-epoch: (lease-epoch : :fixnum := 1)
      custody-oid: (custody-oid : :string := "custody:transfer")
      now: (now : :fixnum := 0)
      ttl: (ttl : :fixnum := 120)
      entry-paths: (entry-paths :~ list? := '())
      updated-paths: (updated-paths :~ list? := '())
      edit-ops: (edit-ops :~ list? := '())
      drill-downs: (drill-downs :~ list? := '())
      viewer-actor-id: (viewer-actor-id :? :string := #f)
      max-disclosed-bytes: (max-disclosed-bytes :? :fixnum := #f)
      external-attestations: (external-attestations :~ list? := '())
      query-valid-time: (query-valid-time :? :fixnum := #f)
      query-knowledge-time: (query-knowledge-time :? :fixnum := #f)
      bitemporal-mutations: (bitemporal-mutations :~ list? := '())
      ledger-mode: (ledger-mode : :symbol := 'inline)
      gql-element-kind: (gql-element-kind : :string := "headline")
      gql-relation: (gql-relation :? :string := #f)
      gql-where-field: (gql-where-field :? :string := #f)
      gql-where-op: (gql-where-op : :string := "exact")
      gql-where-value: (gql-where-value : :t := #f)
      gql-bound: (gql-bound : :fixnum := 128)
      session-cache: (session-cache : :t := #f))
  (case command
    ((inspect reconcile)
     (let* ((j-atts (if journal (load-journal-entry-attestations journal entry-rel-path) '()))
            (eff-atts (append j-atts external-attestations))
            (sess (open-org-workspace-session
                   workspace-root entry-rel-path
                   evidence: evidence
                   case-signals: case-signals
                   focus-property-ids: focus-property-ids
                   drill-downs: drill-downs
                   viewer-actor-id: viewer-actor-id
                   max-disclosed-bytes: max-disclosed-bytes
                   external-attestations: eff-atts
                   query-valid-time: query-valid-time
                   query-knowledge-time: query-knowledge-time
                   bitemporal-mutations: bitemporal-mutations
                   ledger-mode: ledger-mode
                   cut: cut
                   session-cache: session-cache)))
       (.o (kind := 'agentic-ai-lab.graph-engine.org-workspace-command-result.v1)
           (command)
           (ok? := #t)
           (session := sess)
           (wire-alist := (org-context-session->wire-alist sess))
           (json-output := (org-context-session->json-string sess)))))
    ((gql-query)
     (let* ((sess (open-org-workspace-session
                   workspace-root entry-rel-path
                   cut: cut
                   session-cache: session-cache))
            (elem-graph (.ref (.ref sess 'compiled-context-graph) 'org-element-graph))
            (gres (graph-org-gql-query
                   elem-graph
                   element-kind: gql-element-kind
                   relation: gql-relation
                   where-field: gql-where-field
                   where-op: gql-where-op
                   where-value: gql-where-value
                   bound: gql-bound))
            (wire (graph-org-gql-result->wire-alist gres))
            (jout (encode-host-json
                   (list->hash-table
                    (list (cons "ok" #t)
                          (cons "command" "gql-query")
                          (cons "entry_path" (.ref sess 'entry-path))
                          (cons "element_kind" (.ref gres 'element-kind))
                          (cons "gql" (.ref gres 'gql))
                          (cons "row_count" (.ref gres 'row-count))
                          (cons "rows" (.ref gres 'rows))
                          (cons "matched_nodes"
                                (map (lambda (al)
                                       (list->hash-table
                                        (map (lambda (kv) (cons (symbol->string (car kv)) (cdr kv))) al)))
                                     (.ref gres 'matched-nodes)))
                          (cons "element_space_revision" (.ref gres 'element-space-revision))
                          (cons "action_authorized" #f))))))
       (.o (kind := 'agentic-ai-lab.graph-engine.org-workspace-command-result.v1)
           (command)
           (ok? := #t)
           (session := sess)
           (gql-result := gres)
           (wire-alist := wire)
           (json-output := jout))))
    ((project-and-commit)
     (unless (and journal (task-actor? actor))
       (error "org-workspace-host-command 'project-and-commit requires journal and TaskActor." command))
     (let* ((j-atts (load-journal-entry-attestations journal entry-rel-path))
            (eff-atts (append j-atts external-attestations))
            (sess (open-org-workspace-session
                   workspace-root entry-rel-path
                   evidence: evidence
                   case-signals: case-signals
                   focus-property-ids: focus-property-ids
                   external-attestations: eff-atts
                   query-valid-time: query-valid-time
                   query-knowledge-time: query-knowledge-time
                   bitemporal-mutations: bitemporal-mutations
                   ledger-mode: ledger-mode
                   cut: cut
                   session-cache: session-cache))
            (proj (org-context-session-project-frontier
                   sess
                   proposer-role: proposer-role
                   ledger-mode: ledger-mode
                   sealed-valid-time: query-valid-time
                   sealed-knowledge-time: query-knowledge-time))
            (commit (commit-org-workspace-session-writeback!
                     journal workspace-root sess actor (.ref proj 'writeback-receipt)
                     cedar-handoff: cedar-handoff
                     sandbox-admission: sandbox-admission))
            (final-sess (.ref commit 'session))
            (ok? (.ref commit 'committed?))
            (changed? (if (.slot? commit 'changed?) (.ref commit 'changed?) #f))
            (j-persisted (if (.slot? commit 'journal-attestations-persisted)
                           (.ref commit 'journal-attestations-persisted)
                           0))
            (_cache-upd (when (and ok? changed? (org-context-session? final-sess))
                          (session-cache-store! session-cache workspace-root final-sess #f)))
            (wire (org-context-session->wire-alist final-sess))
            (jout (encode-host-json
                   (list->hash-table
                    (list (cons "ok" ok?)
                          (cons "command" "project-and-commit")
                          (cons "changed" changed?)
                          (cons "ledger_mode" (symbol->string ledger-mode))
                          (cons "journal_attestations_persisted" j-persisted)
                          (cons "reason" (symbol->string (.ref commit 'reason)))
                          (cons "entry_path" (.ref final-sess 'entry-path))
                          (cons "entry_doc_digest" (.ref final-sess 'entry-doc-digest))
                          (cons "import_digest" (cdr (assq 'import-digest wire)))
                          (cons "discharged_obligation_ids" (cdr (assq 'discharged-obligation-ids wire)))
                          (cons "unsatisfied_obligation_ids" (cdr (assq 'unsatisfied-obligation-ids wire)))
                          (cons "blocked_obligation_ids" (cdr (assq 'blocked-obligation-ids wire)))
                          (cons "action_authorized" #f))))))
       (.o (kind := 'agentic-ai-lab.graph-engine.org-workspace-command-result.v1)
           (command)
           (ok? := ok?)
           (changed? := changed?)
           (reason := (.ref commit 'reason))
           (journal-attestations-persisted := j-persisted)
           (session := final-sess)
           (commit-result := commit)
           (wire-alist := wire)
           (json-output := jout))))
    ((apply-edits)
     (unless (and journal (task-actor? actor))
       (error "org-workspace-host-command 'apply-edits requires journal and TaskActor." command))
     (let* ((sess (open-org-workspace-session
                   workspace-root entry-rel-path
                   evidence: evidence
                   case-signals: case-signals
                   focus-property-ids: focus-property-ids
                   cut: cut
                   session-cache: session-cache))
            (applied (org-context-session-apply-edits sess edit-ops proposer-role: proposer-role))
            (commit (commit-org-workspace-session-writeback!
                     journal workspace-root sess actor (.ref applied 'writeback-receipt)
                     cedar-handoff: cedar-handoff
                     sandbox-admission: sandbox-admission))
            (final-sess (.ref commit 'session))
            (ok? (.ref commit 'committed?))
            (changed? (if (.slot? commit 'changed?) (.ref commit 'changed?) #f))
            (_cache-upd (when (and ok? changed? (org-context-session? final-sess))
                          (session-cache-store! session-cache workspace-root final-sess #f)))
            (wire (org-context-session->wire-alist final-sess))
            (jout (encode-host-json
                   (list->hash-table
                    (list (cons "ok" ok?)
                          (cons "command" "apply-edits")
                          (cons "changed" changed?)
                          (cons "reason" (symbol->string (.ref commit 'reason)))
                          (cons "entry_path" (.ref final-sess 'entry-path))
                          (cons "entry_doc_digest" (.ref final-sess 'entry-doc-digest))
                          (cons "import_digest" (cdr (assq 'import-digest wire)))
                          (cons "discharged_obligation_ids" (cdr (assq 'discharged-obligation-ids wire)))
                          (cons "unsatisfied_obligation_ids" (cdr (assq 'unsatisfied-obligation-ids wire)))
                          (cons "action_authorized" #f))))))
       (.o (kind := 'agentic-ai-lab.graph-engine.org-workspace-command-result.v1)
           (command)
           (ok? := ok?)
           (changed? := changed?)
           (reason := (.ref commit 'reason))
           (session := final-sess)
           (edit-result := applied)
           (commit-result := commit)
           (wire-alist := wire)
           (json-output := jout))))
    ((fleet-rebase-and-commit)
     (unless (and journal (task-actor? actor))
       (error "org-workspace-host-command 'fleet-rebase-and-commit requires journal and coordinator TaskActor." command))
     (let* ((sess (open-org-workspace-session
                   workspace-root entry-rel-path
                   evidence: evidence
                   case-signals: case-signals
                   focus-property-ids: focus-property-ids
                   cut: cut
                   session-cache: session-cache))
            (res (commit-org-workspace-fleet-proposals!
                  journal workspace-root sess actor proposals
                  live-actors: live-actors
                  cedar-handoff: cedar-handoff
                  sandbox-admission: sandbox-admission
                  now: now
                  max-proposer-role: proposer-role)))
       (when (and (.ref res 'ok?) (.ref res 'changed?) (org-context-session? (.ref res 'session)))
         (session-cache-store! session-cache workspace-root (.ref res 'session) #f))
       (.o (kind := 'agentic-ai-lab.graph-engine.org-workspace-command-result.v1)
           (command)
           (ok? := (.ref res 'ok?))
           (committed? := (.ref res 'committed?))
           (changed? := (.ref res 'changed?))
           (reason := (.ref res 'reason))
           (applied-actor-ids := (.ref res 'applied-actor-ids))
           (session := (.ref res 'session))
           (fleet-result := res)
           (json-output := (.ref res 'json-output)))))
    ((claim)
     (unless (and journal (task-actor? actor) (string? node-id) (string? actor-id))
       (error "org-workspace-host-command 'claim requires journal, TaskActor., node-id:, and actor-id:" command))
     (let* ((sess (open-org-workspace-session
                   workspace-root entry-rel-path
                   evidence: evidence
                   case-signals: case-signals
                   focus-property-ids: focus-property-ids
                   cut: cut
                   session-cache: session-cache))
            (res (claim-org-workspace-anchor!
                  journal workspace-root sess actor node-id actor-id worktree lease-epoch
                  now: now ttl: ttl proposer-role: proposer-role
                  cedar-handoff: cedar-handoff
                  sandbox-admission: sandbox-admission)))
       (when (and (.ref res 'ok?) (.ref res 'changed?) (org-context-session? (.ref res 'session)))
         (session-cache-store! session-cache workspace-root (.ref res 'session) #f))
       (.o (kind := 'agentic-ai-lab.graph-engine.org-workspace-command-result.v1)
           (command)
           (ok? := (.ref res 'ok?))
           (changed? := (.ref res 'changed?))
           (reason := (.ref res 'reason))
           (session := (.ref res 'session))
           (lease-result := res)
           (json-output := (.ref res 'json-output)))))
    ((handover)
     (unless (and journal (task-actor? actor) (string? node-id) (string? from-actor-id) (string? next-actor-id))
       (error "org-workspace-host-command 'handover requires journal, TaskActor., node-id:, from-actor-id:, next-actor-id:" command))
     (let* ((sess (open-org-workspace-session
                   workspace-root entry-rel-path
                   evidence: evidence
                   case-signals: case-signals
                   focus-property-ids: focus-property-ids
                   cut: cut
                   session-cache: session-cache))
            (res (handover-org-workspace-anchor!
                  journal workspace-root sess actor node-id from-actor-id next-actor-id worktree lease-epoch
                  custody-oid: custody-oid now: now ttl: ttl proposer-role: proposer-role
                  cedar-handoff: cedar-handoff
                  sandbox-admission: sandbox-admission)))
       (when (and (.ref res 'ok?) (.ref res 'changed?) (org-context-session? (.ref res 'session)))
         (session-cache-store! session-cache workspace-root (.ref res 'session) #f))
       (.o (kind := 'agentic-ai-lab.graph-engine.org-workspace-command-result.v1)
           (command)
           (ok? := (.ref res 'ok?))
           (changed? := (.ref res 'changed?))
           (reason := (.ref res 'reason))
           (session := (.ref res 'session))
           (lease-result := res)
           (json-output := (.ref res 'json-output)))))
    ((sweep-upstream-invalidation)
     (let* ((entries (if (pair? entry-paths) entry-paths (list entry-rel-path)))
            (res (sweep-org-workspace-upstream-invalidation workspace-root entries updated-paths)))
       (.o (kind := 'agentic-ai-lab.graph-engine.org-workspace-command-result.v1)
           (command)
           (ok? := (.ref res 'ok?))
           (updated-paths := (.ref res 'updated-paths))
           (invalidated-entries := (.ref res 'invalidated-entries))
           (unaffected-entries := (.ref res 'unaffected-entries))
           (sweep-result := res)
           (json-output := (.ref res 'json-output)))))
    ((recover)
     (unless journal
       (error "org-workspace-host-command 'recover requires journal"))
     (let* ((res (recover-org-workspace-session!
                  journal workspace-root entry-rel-path
                  evidence: evidence
                  case-signals: case-signals
                  focus-property-ids: focus-property-ids
                  session-cache: session-cache))
            (sess (.ref res 'session)))
       (.o (kind := 'agentic-ai-lab.graph-engine.org-workspace-command-result.v1)
           (command)
           (ok? := (.ref res 'recovered?))
           (recovery-action := (.ref res 'recovery-action))
           (recovery-result := res)
           (session := sess)
           (json-output :=
            (if sess
              (org-context-session->json-string sess)
              (encode-host-json
               (list->hash-table
                (list (cons "ok" #f)
                      (cons "recovery_action" (symbol->string (.ref res 'recovery-action)))
                      (cons "source_path" (.ref (.ref res 'recovery-receipt) 'source-path))))))))))
    (else
     (error "Unsupported org-workspace-host-command" command))))

;;; ---------------------------------------------------------------------------
;;; Fail-Closed JSON Wire Decoders (Lean 4 Slice 67 Section 1)
;;; ---------------------------------------------------------------------------

(def (parse-json-object-file (path : :string))
  (let* ((raw (read-file-string path))
         (parsed (parameterize ((current-json-read-options (make-JSONReadOptions object-as-hash: #t)))
                   (string->json raw))))
    (unless (hash-table? parsed)
      (error "Org-Context JSON request root must be a JSON object" path))
    parsed))

(def (json-req-string tbl (key : :string)) => :string
  (let ((v (hash-get tbl key)))
    (unless (and (string? v) (not (string-empty? (string-trim v))))
      (error "Missing or invalid required non-empty JSON string field" key v))
    (using (v : :string) v)))

(def (json-opt-string tbl (key : :string) (default : :string)) => :string
  (let ((v (hash-get tbl key)))
    (cond
     ((not v) default)
     ((string? v) (using (v : :string) v))
     (else (error "Invalid optional JSON string field" key v)))))

(def (json-opt-fixnum tbl (key : :string) (default : :fixnum)) => :fixnum
  (let ((v (hash-get tbl key)))
    (cond
     ((not v) default)
     ((fixnum? v) (fx+ v 0))
     (else (error "Invalid optional JSON integer field" key v)))))

(def (json-opt-string-list tbl (key : :string))
  (let ((v (hash-get tbl key)))
    (cond
     ((not v) '())
     ((and (list? v) (every string? v)) v)
     (else (error "Invalid JSON string list field" key v)))))

;;; Strict Fail-Closed trust-role decoder (Lean 4 Slice 67 Section 1).
;;; Unknown roles NEVER silently default to any authority tier!
(def (decode-json-trust-role raw)
  (cond
   ((equal? raw "model-proposal") 'model-proposal)
   ((equal? raw "observed-fact") 'observed-fact)
   ((equal? raw "user-intent") 'user-intent)
   (else (error "Unknown trust role in Org-Context JSON request" raw))))

(def (decode-json-evidence-fact obj)
  (unless (hash-table? obj)
    (error "Evidence entry must be a JSON object" obj))
  (let* ((eid (json-req-string obj "evidence_id"))
         (payload (json-opt-string obj "payload" "verified-evidence"))
         (tier (decode-json-trust-role (hash-get obj "origin_tier")))
         (end-raw (hash-get obj "endorsed"))
         (endorsed? (cond ((not (hash-key? obj "endorsed")) #t)
                          ((boolean? end-raw) end-raw)
                          (else (error "Evidence endorsed field must be boolean" end-raw))))
         (ret-raw (hash-get obj "retracted"))
         (retracted? (cond ((not (hash-key? obj "retracted")) #f)
                           ((boolean? ret-raw) ret-raw)
                           (else (error "Evidence retracted field must be boolean" ret-raw)))))
    (make-evidence-fact eid payload
                        origin-tier: tier
                        endorsed?: endorsed?
                        retracted?: retracted?)))

(def (decode-json-properties-alist obj)
  (unless (hash-table? obj)
    (error "Properties field must be a JSON object" obj))
  (let ((pairs '()))
    (hash-for-each
     (lambda (k v)
       (unless (and (string? k) (string? v))
         (error "Org property key and value must be strings" k v))
       (set! pairs (cons (cons k v) pairs)))
     obj)
    (list-sort (lambda (a b) (string<? (car a) (car b))) pairs)))

;;; Strict Fail-Closed Orgize `org-edit-op?` decoder (Lean 4 Slice 67 Section 1).
(def (decode-json-org-edit-op obj)
  (unless (hash-table? obj)
    (error "Org edit op must be a JSON object" obj))
  (let ((op (json-req-string obj "op")))
    (cond
     ((equal? op "set-todo")
      (org-edit-set-todo (json-req-string obj "target_id")
                         (json-req-string obj "keyword")))
     ((equal? op "upsert-properties")
      (org-edit-upsert-properties (json-req-string obj "target_id")
                                  (decode-json-properties-alist (hash-get obj "properties"))
                                  #f))
     ((equal? op "delete-properties")
      (let ((ks (json-opt-string-list obj "keys")))
        (unless (pair? ks)
          (error "delete-properties requires non-empty keys string list"))
        (org-edit-delete-properties (json-req-string obj "target_id") ks)))
     ((equal? op "set-checkbox")
      (let ((idx (hash-get obj "item_index"))
            (chk (hash-get obj "checked")))
        (unless (and (fixnum? idx) (>= idx 0) (boolean? chk))
          (error "set-checkbox requires non-negative integer item_index and boolean checked" idx chk))
        (org-edit-set-checkbox (json-req-string obj "target_id") idx chk)))
     ((equal? op "append-section")
      (let* ((lvl (hash-get obj "level"))
             (title (json-req-string obj "title"))
             (todo-v (hash-get obj "todo"))
             (todo (cond ((not todo-v) #f)
                         ((string? todo-v) todo-v)
                         (else (error "append-section todo must be string or null" todo-v))))
             (props-v (hash-get obj "properties"))
             (props (if props-v (decode-json-properties-alist props-v) '()))
             (body (json-opt-string obj "body" "")))
        (unless (and (fixnum? lvl) (>= lvl 1))
          (error "append-section level must be positive integer" lvl))
        (org-edit-append-section
         (make-org-section-spec lvl title todo: todo properties: props body: body))))
     (else
      (error "Unknown org-edit JSON op rejected fail-closed" op)))))

(def (decode-json-evidence-list tbl)
  (let ((raw (hash-get tbl "evidence")))
    (cond
     ((not raw) '())
     ((list? raw) (map decode-json-evidence-fact raw))
     (else (error "JSON evidence field must be a list" raw)))))

(def (decode-json-drill-downs (tbl :~ hash-table?)) => :list
  (let (raw (hash-get tbl "drill_downs"))
    (cond
     ((not raw) '())
     ((hash-table? raw)
      (let (pairs '())
        (hash-for-each
         (lambda (k v)
           (unless (and (string? k)
                        (not (string-empty? (string-trim k)))
                        (fixnum? v)
                        (fx<= 0 v 3))
             (error "Invalid JSON drill_downs entry (expected non-empty string -> 0..3)" k v))
           (set! pairs (cons (cons (string-trim k) (fx+ v 0)) pairs)))
         raw)
        (list-sort (lambda (a b) (string<? (car a) (car b))) pairs)))
     (else (error "JSON drill_downs field must be a JSON object mapping node_id -> 0..3" raw)))))

(def (decode-json-opt-viewer-actor (tbl :~ hash-table?)) => (Maybe :string)
  (let (v (hash-get tbl "viewer_actor_id"))
    (cond
     ((not v) #f)
     ((string? v)
      (let (s (string-trim v))
        (if (string-empty? s)
          (error "JSON viewer_actor_id must be non-empty string or null" v)
          (using (s : :string) s))))
     (else (error "Invalid JSON viewer_actor_id field" v)))))

(def (decode-json-opt-max-disclosed-bytes (tbl :~ hash-table?)) => (Maybe :fixnum)
  (let (v (hash-get tbl "max_disclosed_bytes"))
    (cond
     ((not v) #f)
     ((and (fixnum? v) (fx> v 0)) (fx+ v 0))
     (else (error "Invalid JSON max_disclosed_bytes field (expected positive integer or null)" v)))))

(def (decode-json-opt-fixnum (tbl :~ hash-table?) (key : :string)) => (Maybe :fixnum)
  (let (v (hash-get tbl key))
    (cond
     ((not v) #f)
     ((fixnum? v) (fx+ v 0))
     (else (error "Invalid optional JSON fixnum field" key v)))))

(def (decode-json-opt-nonempty-string (tbl :~ hash-table?) (key : :string)) => (Maybe :string)
  (let (v (hash-get tbl key))
    (cond
     ((not v) #f)
     ((string? v)
      (let (s (string-trim v))
        (if (string-empty? s)
          (error "Invalid optional non-empty JSON string field" key v)
          (using (s : :string) s))))
     (else (error "Invalid optional JSON string field" key v)))))

(def (decode-json-ledger-mode (tbl :~ hash-table?)) => :symbol
  (let (v (hash-get tbl "ledger_mode"))
    (cond
     ((not v) 'inline)
     ((equal? v "inline") 'inline)
     ((equal? v "journal") 'journal)
     (else (error "Unknown ledger_mode in JSON request (expected \"inline\" or \"journal\")" v)))))

(def (decode-json-bitemporal-mutations (tbl :~ hash-table?)) => :list
  (let (raw (hash-get tbl "bitemporal_mutations"))
    (cond
     ((not raw) '())
     ((list? raw)
      (map (lambda (obj)
             (unless (hash-table? obj)
               (error "bitemporal_mutations entry must be a JSON object" obj))
             (let* ((mid (json-req-string obj "id"))
                    (subj (json-req-string obj "subject"))
                    (vt (hash-get obj "valid_time"))
                    (kt (hash-get obj "knowledge_time"))
                    (dom (json-opt-string obj "clock_domain" +default-org-bitemporal-clock-domain+)))
               (unless (and (fixnum? vt) (fixnum? kt))
                 (error "bitemporal_mutations entry requires integer valid_time and knowledge_time" mid vt kt))
               (make-org-bitemporal-mutation mid subj (fx+ vt 0) (fx+ kt 0) clock-domain: dom)))
           raw))
     (else (error "JSON bitemporal_mutations field must be a list" raw)))))

(def (decode-json-edit-ops-list tbl)
  (let ((raw (hash-get tbl "edit_ops")))
    (unless (list? raw)
      (error "JSON edit_ops field must be a list" raw))
    (map decode-json-org-edit-op raw)))

(def (make-cli-host-actor (task-id : :string) (worktree : :string) (fencing-epoch : :fixnum))
  (let* ((env (make-capability-envelope
               task-id
               allowed-caps: '(context-read repo-scan verify-build)
               denied-caps: '(host-egress)
               egress-allowed?: #f))
         (g (make-obligation-graph
             (string-append "cli-graph:" task-id)
             cut: 1
             obligations: (list (make-obligation (string-append "ob:" task-id)
                                                 title: task-id
                                                 required-evidence-ids: '()))))
         (trunk (make-context-trunk (string-append "trunk:" task-id)
                                    (string-append "ob:" task-id)
                                    g env
                                    shared-context-cut: 1
                                    kv-prefix-digest: (string-append "sha256:cli:" task-id))))
    (make-task-actor task-id trunk '(scope/cli-host)
                     title: task-id worktree: worktree
                     scope-mode: 'project fencing-epoch: fencing-epoch)))

(def (make-cli-cedar-and-nono (actor-id : :string) (entry-path : :string))
  (values (make-graph-cedar-handoff
           (string-append "pol/cli:" actor-id)
           "permit(principal, action, resource);"
           (string-append "trunk:" actor-id ":" entry-path))
          (admit-graph-nono-sandbox has-untrusted-input?: #f has-private-data?: #f)))

(def (parse-json-object-string (raw : :string))
  (let ((parsed (parameterize ((current-json-read-options (make-JSONReadOptions object-as-hash: #t)))
                  (string->json raw))))
    (unless (hash-table? parsed)
      (error "Org-Context JSON payload must be a JSON object"))
    parsed))

(def (dispatch-json-mutation-request
      (cmd : :string)
      (ws : :string)
      (entry : :string)
      (db-path : :string)
      req
      session-cache: (session-cache : :t := #f))
  (cond
   ((equal? cmd "project-and-commit")
    (let* ((task-id (json-opt-string req "task_id" "cli-project-actor"))
           (wt (json-opt-string req "worktree" "wt/cli"))
           (epoch (json-opt-fixnum req "fencing_epoch" 1))
           (cut-v (json-opt-fixnum req "cut" 1))
           (role (decode-json-trust-role (json-opt-string req "proposer_role" "observed-fact")))
           (ev (decode-json-evidence-list req))
           (sigs (map string->symbol (json-opt-string-list req "case_signals")))
           (focus (json-opt-string-list req "focus_property_ids"))
           (lmode (decode-json-ledger-mode req))
           (qvt (decode-json-opt-fixnum req "valid_time"))
           (qkt (decode-json-opt-fixnum req "knowledge_time"))
           (bt-muts (decode-json-bitemporal-mutations req))
           (actor (make-cli-host-actor task-id wt epoch))
           (j (durable-trunk-open db-path)))
      (let-values (((cedar nono) (make-cli-cedar-and-nono task-id entry)))
        (try
         (let ((res (org-workspace-host-command
                     'project-and-commit ws entry
                     journal: j actor: actor
                     cedar-handoff: cedar sandbox-admission: nono
                     evidence: ev case-signals: sigs focus-property-ids: focus
                     proposer-role: role cut: cut-v
                     ledger-mode: lmode
                     query-valid-time: qvt
                     query-knowledge-time: qkt
                     bitemporal-mutations: bt-muts
                     session-cache: session-cache)))
           (values (if (.ref res 'ok?) 0 2) (.ref res 'json-output)))
         (finally
          (durable-trunk-close! j))))))
   ((equal? cmd "apply-edits")
    (let* ((task-id (json-opt-string req "task_id" "cli-edit-actor"))
           (wt (json-opt-string req "worktree" "wt/cli"))
           (epoch (json-opt-fixnum req "fencing_epoch" 1))
           (cut-v (json-opt-fixnum req "cut" 1))
           (role (decode-json-trust-role (json-opt-string req "proposer_role" "model-proposal")))
           (ev (decode-json-evidence-list req))
           (ops (decode-json-edit-ops-list req))
           (sigs (map string->symbol (json-opt-string-list req "case_signals")))
           (focus (json-opt-string-list req "focus_property_ids"))
           (actor (make-cli-host-actor task-id wt epoch))
           (j (durable-trunk-open db-path)))
      (let-values (((cedar nono) (make-cli-cedar-and-nono task-id entry)))
        (try
         (let ((res (org-workspace-host-command
                     'apply-edits ws entry
                     journal: j actor: actor
                     cedar-handoff: cedar sandbox-admission: nono
                     evidence: ev case-signals: sigs focus-property-ids: focus
                     proposer-role: role cut: cut-v edit-ops: ops
                     session-cache: session-cache)))
           (values (if (.ref res 'ok?) 0 2) (.ref res 'json-output)))
         (finally
          (durable-trunk-close! j))))))
   ((equal? cmd "claim")
    (let* ((node-id (json-req-string req "node_id"))
           (actor-id (json-req-string req "actor_id"))
           (task-id (json-opt-string req "task_id" actor-id))
           (wt (json-opt-string req "worktree" "wt/cli"))
           (lease-epoch (json-opt-fixnum req "lease_epoch" 1))
           (now-v (json-opt-fixnum req "now" 0))
           (ttl-v (json-opt-fixnum req "ttl" 120))
           (role (decode-json-trust-role (json-opt-string req "proposer_role" "observed-fact")))
           (actor (make-cli-host-actor task-id wt 1))
           (j (durable-trunk-open db-path)))
      (let-values (((cedar nono) (make-cli-cedar-and-nono task-id entry)))
        (try
         (let ((res (org-workspace-host-command
                     'claim ws entry
                     journal: j actor: actor
                     node-id: node-id actor-id: actor-id worktree: wt
                     lease-epoch: lease-epoch now: now-v ttl: ttl-v
                     proposer-role: role
                     cedar-handoff: cedar sandbox-admission: nono
                     session-cache: session-cache)))
           (values (if (.ref res 'ok?) 0 2) (.ref res 'json-output)))
         (finally
          (durable-trunk-close! j))))))
   ((equal? cmd "handover")
    (let* ((node-id (json-req-string req "node_id"))
           (from-id (json-req-string req "from_actor_id"))
           (next-id (json-req-string req "next_actor_id"))
           (task-id (json-opt-string req "task_id" from-id))
           (wt (json-opt-string req "worktree" "wt/cli"))
           (lease-epoch (json-opt-fixnum req "lease_epoch" 2))
           (custody (json-opt-string req "custody_oid" "custody:transfer"))
           (now-v (json-opt-fixnum req "now" 0))
           (ttl-v (json-opt-fixnum req "ttl" 120))
           (role (decode-json-trust-role (json-opt-string req "proposer_role" "observed-fact")))
           (actor (make-cli-host-actor task-id wt 1))
           (j (durable-trunk-open db-path)))
      (let-values (((cedar nono) (make-cli-cedar-and-nono task-id entry)))
        (try
         (let ((res (org-workspace-host-command
                     'handover ws entry
                     journal: j actor: actor
                     node-id: node-id from-actor-id: from-id next-actor-id: next-id
                     worktree: wt lease-epoch: lease-epoch custody-oid: custody
                     now: now-v ttl: ttl-v proposer-role: role
                     cedar-handoff: cedar sandbox-admission: nono
                     session-cache: session-cache)))
           (values (if (.ref res 'ok?) 0 2) (.ref res 'json-output)))
         (finally
          (durable-trunk-close! j))))))
   ((equal? cmd "fleet-rebase")
    (let* ((coord-id (json-opt-string req "coordinator_id" "cli-fleet-coord"))
           (now-v (json-opt-fixnum req "now" 0))
           (max-role (decode-json-trust-role (json-opt-string req "max_proposer_role" "observed-fact")))
           (ev (decode-json-evidence-list req))
           (raw-props (hash-get req "proposals"))
           (_ (unless (list? raw-props)
                (error "fleet-rebase requires JSON proposals array" raw-props)))
           (decoded-pairs
            (map (lambda (pobj)
                   (unless (hash-table? pobj)
                     (error "Fleet proposal must be a JSON object" pobj))
                   (let* ((aid (json-req-string pobj "actor_id"))
                          (tid (json-req-string pobj "task_id"))
                          (wt (json-opt-string pobj "worktree" "wt/worker"))
                          (ep (json-opt-fixnum pobj "fencing_epoch" 1))
                          (bdig (json-req-string pobj "base_doc_digest"))
                          (bimp (hash-get pobj "base_import_digest"))
                          (prole (decode-json-trust-role (json-opt-string pobj "proposer_role" "observed-fact")))
                          (ops (decode-json-edit-ops-list pobj))
                          (prop (make-org-worktree-writeback-proposal
                                 aid tid wt ep entry bdig ops
                                 proposer-role: prole
                                 base-import-digest: (and (string? bimp) bimp)))
                          (live-a (make-cli-host-actor tid wt ep)))
                     (cons prop live-a)))
                 raw-props))
           (props (map car decoded-pairs))
           (live-actors (map cdr decoded-pairs))
           (coord (make-cli-host-actor coord-id "wt/coord" 1))
           (j (durable-trunk-open db-path)))
      (let-values (((cedar nono) (make-cli-cedar-and-nono coord-id entry)))
        (try
         (let ((res (org-workspace-host-command
                     'fleet-rebase-and-commit ws entry
                     journal: j actor: coord
                     proposals: props live-actors: live-actors
                     evidence: ev now: now-v proposer-role: max-role
                     cedar-handoff: cedar sandbox-admission: nono
                     session-cache: session-cache)))
           (values (if (.ref res 'ok?) 0 2) (.ref res 'json-output)))
         (finally
          (durable-trunk-close! j))))))
   (else
    (error "Unsupported JSON mutation command" cmd))))

(def (encode-rpc-frame req-id (cmd : :string) (exit-code : :fixnum) (ok? : :boolean) result-obj) => :string
  (encode-host-json
   (list->hash-table
    (list (cons "schema" "agentic-ai-lab.graph-engine.org-host-rpc-response.v1")
          (cons "id" req-id)
          (cons "command" cmd)
          (cons "exit_code" exit-code)
          (cons "ok" ok?)
          (cons "result" result-obj)
          (cons "action_authorized" #f)))))

;;; Handles ONE JSON-Lines RPC request string in a persistent warm host session
;;; (Lean 4 Slice 68 + Slice 69: strict request-ID correlation, per-request fault
;;; isolation, content-verified multi-workspace live session cache, warm-vs-cold
;;; extensional equivalence via live on-disk SHA-256 verification).
;;; Returns `(values should-shutdown? response-json-line)`.
(def (org-workspace-host-handle-json-request
      (line-str : :string)
      session-cache: (session-cache : :t := #f))
  (let ((req-id "")
        (cmd ""))
    (with-catch
     (lambda (exn)
       (let ((check! (current-execution-progress-check)))
         (when (procedure? check!) (check!)))
       (when (or (heap-overflow-exception? exn)
                 (terminated-thread-exception? exn))
         (raise exn))
       (let ((err-obj (list->hash-table
                       (list (cons "ok" #f)
                             (cons "command" cmd)
                             (cons "error" (exception->string exn))
                             (cons "action_authorized" #f)))))
         (values #f (encode-rpc-frame req-id cmd 2 #f err-obj))))
     (lambda ()
       (let* ((req (parse-json-object-string line-str))
              (raw-id (hash-get req "id"))
              (id-val (cond ((string? raw-id) raw-id)
                            ((fixnum? raw-id) raw-id)
                            (else "")))
              (raw-cmd (json-req-string req "command")))
         (set! req-id id-val)
         (set! cmd raw-cmd)
         (cond
          ((equal? cmd "ping")
           (values #f
                   (encode-rpc-frame
                    req-id "ping" 0 #t
                    (list->hash-table
                     (list (cons "ok" #t)
                           (cons "ready" #t)
                           (cons "action_authorized" #f))))))
          ((equal? cmd "shutdown")
           (values #t
                   (encode-rpc-frame
                    req-id "shutdown" 0 #t
                    (list->hash-table
                     (list (cons "ok" #t)
                           (cons "shutdown" #t)
                           (cons "action_authorized" #f))))))
          ((equal? cmd "cache-stats")
           (values #f
                   (encode-rpc-frame
                    req-id "cache-stats" 0 #t
                    (org-workspace-session-cache-stats session-cache))))
          ((equal? cmd "evict-cache")
           (let* ((ws-raw (hash-get req "workspace_root"))
                  (ws-opt (cond ((not ws-raw) #f)
                                ((string? ws-raw) ws-raw)
                                (else (error "evict-cache workspace_root must be string or null" ws-raw))))
                  (evicted (org-workspace-session-cache-evict! session-cache ws-opt)))
             (values #f
                     (encode-rpc-frame
                      req-id "evict-cache" 0 #t
                      (list->hash-table
                       (list (cons "ok" #t)
                             (cons "evicted" evicted)
                             (cons "action_authorized" #f)))))))
          ((equal? cmd "inspect")
           (let* ((ws (json-req-string req "workspace_root"))
                  (entry (json-req-string req "entry_path"))
                  (sigs (map string->symbol (json-opt-string-list req "case_signals")))
                  (focus (json-opt-string-list req "focus_property_ids"))
                  (drills (decode-json-drill-downs req))
                  (ev (decode-json-evidence-list req))
                  (viewer (decode-json-opt-viewer-actor req))
                  (max-bytes (decode-json-opt-max-disclosed-bytes req))
                  (lmode (decode-json-ledger-mode req))
                  (qvt (decode-json-opt-fixnum req "valid_time"))
                  (qkt (decode-json-opt-fixnum req "knowledge_time"))
                  (bt-muts (decode-json-bitemporal-mutations req))
                  (db-opt (decode-json-opt-nonempty-string req "journal_db"))
                  (cut-v (json-opt-fixnum req "cut" 1))
                  (j (and db-opt (file-exists? db-opt) (durable-trunk-open db-opt))))
             (try
              (let* ((res (org-workspace-host-command
                           'inspect ws entry
                           journal: j
                           evidence: ev
                           case-signals: sigs
                           focus-property-ids: focus
                           drill-downs: drills
                           viewer-actor-id: viewer
                           max-disclosed-bytes: max-bytes
                           ledger-mode: lmode
                           query-valid-time: qvt
                           query-knowledge-time: qkt
                           bitemporal-mutations: bt-muts
                           cut: cut-v
                           session-cache: session-cache))
                     (ok? (.ref res 'ok?))
                     (parsed-res (parse-json-object-string (.ref res 'json-output))))
                (values #f (encode-rpc-frame req-id cmd (if ok? 0 2) ok? parsed-res)))
              (finally
               (when j (durable-trunk-close! j))))))
          ((equal? cmd "gql-query")
           (let* ((ws (json-req-string req "workspace_root"))
                  (entry (json-req-string req "entry_path"))
                  (ekind (json-opt-string req "element_kind" "headline"))
                  (rel (decode-json-opt-nonempty-string req "relation"))
                  (wf (decode-json-opt-nonempty-string req "where_field"))
                  (wop (json-opt-string req "where_op" "exact"))
                  (wval (hash-get req "where_value"))
                  (bnd (json-opt-fixnum req "bound" 128))
                  (cut-v (json-opt-fixnum req "cut" 1))
                  (res (org-workspace-host-command
                        'gql-query ws entry
                        gql-element-kind: ekind
                        gql-relation: rel
                        gql-where-field: wf
                        gql-where-op: wop
                        gql-where-value: wval
                        gql-bound: bnd
                        cut: cut-v
                        session-cache: session-cache))
                  (ok? (.ref res 'ok?))
                  (parsed-res (parse-json-object-string (.ref res 'json-output))))
             (values #f (encode-rpc-frame req-id cmd (if ok? 0 2) ok? parsed-res))))
          ((equal? cmd "sweep")
           (let* ((ws (json-req-string req "workspace_root"))
                  (entries (json-opt-string-list req "entry_paths"))
                  (updated (json-opt-string-list req "updated_paths")))
             (unless (and (pair? entries) (pair? updated))
               (error "sweep requires non-empty entry_paths and updated_paths"))
             (let* ((res (org-workspace-host-command
                          'sweep-upstream-invalidation ws (car entries)
                          entry-paths: entries
                          updated-paths: updated
                          session-cache: session-cache))
                    (ok? (.ref res 'ok?))
                    (parsed-res (parse-json-object-string (.ref res 'json-output))))
               (values #f (encode-rpc-frame req-id cmd (if ok? 0 2) ok? parsed-res)))))
          ((equal? cmd "recover")
           (let* ((ws (json-req-string req "workspace_root"))
                  (entry (json-req-string req "entry_path"))
                  (db-path (json-req-string req "journal_db"))
                  (j (durable-trunk-open db-path)))
             (try
              (let* ((res (org-workspace-host-command
                           'recover ws entry journal: j
                           session-cache: session-cache))
                     (ok? (.ref res 'ok?))
                     (parsed-res (parse-json-object-string (.ref res 'json-output))))
                (values #f (encode-rpc-frame req-id cmd (if ok? 0 2) ok? parsed-res)))
              (finally
               (durable-trunk-close! j)))))
          ((member cmd '("project-and-commit" "apply-edits" "claim" "handover" "fleet-rebase"))
           (let* ((ws (json-req-string req "workspace_root"))
                  (entry (json-req-string req "entry_path"))
                  (db-path (json-req-string req "journal_db")))
             (let-values (((ec jout) (dispatch-json-mutation-request
                                      cmd ws entry db-path req
                                      session-cache: session-cache)))
               (values #f (encode-rpc-frame req-id cmd ec (= ec 0) (parse-json-object-string jout))))))
          (else
           (error "Unknown Org-Context RPC command" cmd))))))))

;;; Persistent newline-delimited JSON-Lines stdio server (`serve-stdio`).
;;; Keeps Gerbil + Orgize + subtree/root-header unit contract memo + two-tier
;;; content-verified multi-workspace session cache warm across requests while
;;; strictly isolating SQLite WAL handles and faults per request (Slices 68 & 69).
(def (org-workspace-host-serve-stdio!) => :fixnum
  (let ((session-cache (make-org-workspace-session-cache)))
    (let loop ()
      (let ((line (read-line (current-input-port))))
        (when (string? line)
          (using (line : :string)
            (if (string-empty? (string-trim line))
              (loop)
              (let-values (((stop? resp-json)
                            (org-workspace-host-handle-json-request
                             line session-cache: session-cache)))
                (displayln resp-json)
                (force-output (current-output-port))
                (unless stop? (loop)))))))))
  0)

;;; Executable CLI runner returning integer exit code (`0` = admitted/ok, `2` = Fail-Closed).
;;; Emits canonical `:std/encoding/json` on `current-output-port`.
;;; Subcommands:
;;;   serve-stdio
;;;   inspect            <workspace-root> <entry.org> [signals-csv] [focus-csv]
;;;   sweep              <workspace-root> <entries-csv> <updated-csv>
;;;   recover            <workspace-root> <entry.org> <journal-db-path>
;;;   project-and-commit <workspace-root> <entry.org> <journal-db-path> <request.json>
;;;   apply-edits        <workspace-root> <entry.org> <journal-db-path> <request.json>
;;;   claim              <workspace-root> <entry.org> <journal-db-path> <request.json>
;;;   handover           <workspace-root> <entry.org> <journal-db-path> <request.json>
;;;   fleet-rebase       <workspace-root> <entry.org> <journal-db-path> <request.json>
(def (org-workspace-host-cli-main . args) => :fixnum
  (let* ((cmd (if (pair? args) (car args) ""))
         (rc
          (with-catch
           (lambda (exn)
             (let ((check! (current-execution-progress-check)))
               (when (procedure? check!) (check!)))
             (when (or (heap-overflow-exception? exn)
                       (terminated-thread-exception? exn))
               (raise exn))
             (displayln
              (encode-host-json
               (list->hash-table
                (list (cons "ok" #f)
                      (cons "command" (if (string? cmd) cmd ""))
                      (cons "error" (exception->string exn))
                      (cons "action_authorized" #f)))))
             2)
           (lambda ()
             (cond
              ((equal? cmd "serve-stdio")
               (org-workspace-host-serve-stdio!))
              ((and (equal? cmd "inspect") (>= (length args) 3))
               (let* ((ws (cadr args))
                      (entry (caddr args))
                      (sig-strs (if (>= (length args) 4) (split-csv-nonempty (list-ref args 3)) '()))
                      (sigs (map string->symbol sig-strs))
                      (focus (if (>= (length args) 5) (split-csv-nonempty (list-ref args 4)) '()))
                      (res (org-workspace-host-command
                            'inspect ws entry
                            case-signals: sigs
                            focus-property-ids: focus)))
                 (displayln (.ref res 'json-output))
                 (if (.ref res 'ok?) 0 2)))
              ((and (equal? cmd "inspect-json") (>= (length args) 4))
               (let* ((ws (cadr args))
                      (entry (caddr args))
                      (req (parse-json-object-file (list-ref args 3)))
                      (sigs (map string->symbol (json-opt-string-list req "case_signals")))
                      (focus (json-opt-string-list req "focus_property_ids"))
                      (drills (decode-json-drill-downs req))
                      (ev (decode-json-evidence-list req))
                      (viewer (decode-json-opt-viewer-actor req))
                      (max-bytes (decode-json-opt-max-disclosed-bytes req))
                      (cut-v (json-opt-fixnum req "cut" 1))
                      (res (org-workspace-host-command
                            'inspect ws entry
                            evidence: ev
                            case-signals: sigs
                            focus-property-ids: focus
                            drill-downs: drills
                            viewer-actor-id: viewer
                            max-disclosed-bytes: max-bytes
                            cut: cut-v)))
                 (displayln (.ref res 'json-output))
                 (if (.ref res 'ok?) 0 2)))
              ((and (equal? cmd "sweep") (>= (length args) 4))
               (let* ((ws (cadr args))
                      (entries (split-csv-nonempty (caddr args)))
                      (updated (split-csv-nonempty (list-ref args 3))))
                 (unless (and (pair? entries) (pair? updated))
                   (error "sweep requires non-empty entries-csv and updated-csv"))
                 (let ((res (org-workspace-host-command
                             'sweep-upstream-invalidation ws (car entries)
                             entry-paths: entries
                             updated-paths: updated)))
                   (displayln (.ref res 'json-output))
                   (if (.ref res 'ok?) 0 2))))
              ((and (equal? cmd "recover") (>= (length args) 4))
               (let* ((ws (cadr args))
                      (entry (caddr args))
                      (db-path (list-ref args 3))
                      (j (durable-trunk-open db-path)))
                 (try
                  (let ((res (org-workspace-host-command 'recover ws entry journal: j)))
                    (displayln (.ref res 'json-output))
                    (if (.ref res 'ok?) 0 2))
                  (finally
                   (durable-trunk-close! j)))))
              ((and (member cmd '("project-and-commit" "apply-edits" "claim" "handover" "fleet-rebase"))
                    (>= (length args) 5))
               (let* ((ws (cadr args))
                      (entry (caddr args))
                      (db-path (list-ref args 3))
                      (req (parse-json-object-file (list-ref args 4))))
                 (let-values (((ec jout) (dispatch-json-mutation-request cmd ws entry db-path req)))
                   (displayln jout)
                   ec)))
              (else
               (displayln
                (encode-host-json
                 (list->hash-table
                  (list (cons "ok" #f)
                        (cons "command" (if (string? cmd) cmd ""))
                        (cons "error" "Usage: org-context-host (serve-stdio|inspect|sweep|recover|project-and-commit|apply-edits|claim|handover|fleet-rebase) ...")
                        (cons "action_authorized" #f)))))
               2))))))
    (if (fixnum? rc) (fx+ rc 0) 2)))
