;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Confined Workspace Org-Context Session, Atomic Writeback, Fleet Rebase,
;;; Claim/Handover, Upstream Sweep & Cold WAL Recovery (`org-workspace-session-ops.ss`).

(import (only-in :clan/poo/object .o .ref .slot? object?)
        (only-in :std/encoding/json json->string)
        (only-in :std/list/list every filter)
        (only-in :std/string/misc string-trim)
        (only-in :tao3k/agentic-ai-lab/modules/ai-agentic-context/types
                 agentic-ai-lab-ai-agentic-context-trust-role?)
        (only-in :tao3k/agentic-ai-lab/modules/ai-agentic-context/org-contract/elements
                 DefaultOrgContractCatalog)
        (only-in :tao3k/agentic-ai-lab/modules/ai-agentic-context/org-contract/imports
                 normalize-confined-org-path)
        (only-in :tao3k/agentic-ai-lab/modules/ai-agentic-context/org-contract/import-runtime
                 make-confined-org-file-reader
                 read-confined-workspace-org-digest
                 resolve-org-import-graph-from-workspace)
        (only-in "../../obligation-graph.ss" make-obligation-graph)
        (only-in "../../task-actor.ss" task-actor?)
        (only-in "../../org-context-compiler.ss"
                 compiled-graph-effective-evidence
                 fused-ascent-reconcile-and-disclose)
        (only-in "../../org-context-writeback.ss"
                 org-writeback-receipt?
                 org-writeback-receipt->marlin-handoff)
        (only-in "../../org-fleet-coordinator.ss"
                 reconcile-concurrent-org-writebacks
                 propagate-upstream-org-change
                 governed-durable-org-claim-writeback
                 governed-durable-org-handover-writeback)
        (only-in "../../org-context-session.ss"
                 OrgContextSession.
                 org-context-session?
                 open-org-context-session
                 org-context-session-advance-from-writeback)
        (only-in "../../marlin-handoff.ss"
                 make-graph-marlin-dispatch
                 reconcile-marlin-execution-receipt)
        "adapter.ss"
        "org-workspace-cache.ss"
        "org-workspace-journal.ss")

(export open-org-workspace-session
        commit-org-workspace-session-writeback!
        recover-org-workspace-session!
        encode-host-json
        split-csv-nonempty
        commit-org-workspace-fleet-proposals!
        claim-org-workspace-anchor!
        handover-org-workspace-anchor!
        sweep-org-workspace-upstream-invalidation)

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
    (let-values (((eff-ev persisted-ids bt-inv-ids bt-cones bt-root-ids bt-cascade-ids)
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
                           (bitemporal-root-invalidated-ids := bt-root-ids)
                           (bitemporal-cascade-invalidated-ids := bt-cascade-ids)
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
