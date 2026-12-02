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
        (only-in :std/encoding/json json->string)
        (only-in :std/error exception->string)
        (only-in :std/list/list filter)
        (only-in :std/string/misc string-trim)
        (only-in :tao3k/yuanxu/ops/progress current-execution-progress-check)
        (only-in :tao3k/agentic-ai-lab/modules/ai-agentic-context/types
                 agentic-ai-lab-ai-agentic-context-trust-role?)
        (only-in :tao3k/agentic-ai-lab/modules/ai-agentic-context/org-contract/elements
                 DefaultOrgContractCatalog)
        (only-in :tao3k/agentic-ai-lab/modules/ai-agentic-context/org-contract/import-runtime
                 make-confined-org-file-reader
                 read-confined-workspace-org-digest
                 resolve-org-import-graph-from-workspace)
        (only-in "../../task-actor.ss" task-actor?)
        (only-in "../../org-context-writeback.ss"
                 org-writeback-receipt?
                 org-writeback-receipt->marlin-handoff)
        (only-in "../../org-fleet-coordinator.ss"
                 reconcile-concurrent-org-writebacks
                 propagate-upstream-org-change
                 governed-durable-org-claim-writeback
                 governed-durable-org-handover-writeback)
        (only-in "../../org-context-session.ss"
                 org-context-session?
                 open-org-context-session
                 org-context-session-project-frontier
                 org-context-session-advance-from-writeback
                 org-context-session->wire-alist
                 org-context-session->json-string)
        (only-in "../../marlin-handoff.ss"
                 make-graph-marlin-dispatch
                 reconcile-marlin-execution-receipt)
        "adapter.ss")

(export open-org-workspace-session
        commit-org-workspace-session-writeback!
        commit-org-workspace-fleet-proposals!
        claim-org-workspace-anchor!
        handover-org-workspace-anchor!
        sweep-org-workspace-upstream-invalidation
        recover-org-workspace-session!
        org-workspace-host-command
        org-workspace-host-cli-main)

;;; Opens a live `OrgContextSession.` directly from a real confined workspace
;;; directory (rejecting symlinks, path escapes, contract failures & TOCTOU drift).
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
      cut: (cut : :fixnum := 1)
      generation: (generation : :fixnum := 1))
  (let* ((reader (make-confined-org-file-reader workspace-root))
         (ig (resolve-org-import-graph-from-workspace
              workspace-root entry-rel-path
              catalog: catalog
              generation: generation
              extra-contract-definitions: extra-contract-definitions)))
    (open-org-context-session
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
     cut: cut
     generation: generation)))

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
    (.o (kind := 'agentic-ai-lab.graph-engine.org-workspace-commit-result.v1)
        (committed? := #t)
        (changed? := #f)
        (reason := 'org-workspace-writeback-noop)
        (session)
        (marlin-receipt := #f)
        (dispatch-errors := '())))
   (else
    (let* ((handoff (org-writeback-receipt->marlin-handoff writeback-receipt))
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
            (session)
            (marlin-receipt := #f)
            (dispatch-errors := (.ref disp 'errors)))
        (let* ((ig (.ref session 'import-graph))
               (exp-imp (and (object? ig) (.slot? ig 'import-digest) (.ref ig 'import-digest)))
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
      focus-property-ids: (focus-property-ids :~ list? := '()))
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
                   focus-property-ids: focus-property-ids)))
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
                  max-proposer-role: max-proposer-role))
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
              evidence: (.ref session 'evidence)))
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
              evidence: (.ref session 'evidence)))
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
      updated-paths: (updated-paths :~ list? := '()))
  (case command
    ((inspect reconcile)
     (let ((sess (open-org-workspace-session
                  workspace-root entry-rel-path
                  evidence: evidence
                  case-signals: case-signals
                  focus-property-ids: focus-property-ids
                  cut: cut)))
       (.o (kind := 'agentic-ai-lab.graph-engine.org-workspace-command-result.v1)
           (command)
           (ok? := #t)
           (session := sess)
           (wire-alist := (org-context-session->wire-alist sess))
           (json-output := (org-context-session->json-string sess)))))
    ((project-and-commit)
     (unless (and journal (task-actor? actor))
       (error "org-workspace-host-command 'project-and-commit requires journal and TaskActor." command))
     (let* ((sess (open-org-workspace-session
                   workspace-root entry-rel-path
                   evidence: evidence
                   case-signals: case-signals
                   focus-property-ids: focus-property-ids
                   cut: cut))
            (proj (org-context-session-project-frontier sess proposer-role: proposer-role))
            (commit (commit-org-workspace-session-writeback!
                     journal workspace-root sess actor (.ref proj 'writeback-receipt)
                     cedar-handoff: cedar-handoff
                     sandbox-admission: sandbox-admission))
            (final-sess (.ref commit 'session)))
       (.o (kind := 'agentic-ai-lab.graph-engine.org-workspace-command-result.v1)
           (command)
           (ok? := (.ref commit 'committed?))
           (changed? := (if (.slot? commit 'changed?) (.ref commit 'changed?) #f))
           (reason := (.ref commit 'reason))
           (session := final-sess)
           (commit-result := commit)
           (wire-alist := (org-context-session->wire-alist final-sess))
           (json-output := (org-context-session->json-string final-sess)))))
    ((fleet-rebase-and-commit)
     (unless (and journal (task-actor? actor))
       (error "org-workspace-host-command 'fleet-rebase-and-commit requires journal and coordinator TaskActor." command))
     (let* ((sess (open-org-workspace-session
                   workspace-root entry-rel-path
                   evidence: evidence
                   case-signals: case-signals
                   focus-property-ids: focus-property-ids
                   cut: cut))
            (res (commit-org-workspace-fleet-proposals!
                  journal workspace-root sess actor proposals
                  live-actors: live-actors
                  cedar-handoff: cedar-handoff
                  sandbox-admission: sandbox-admission
                  now: now
                  max-proposer-role: proposer-role)))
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
                   cut: cut))
            (res (claim-org-workspace-anchor!
                  journal workspace-root sess actor node-id actor-id worktree lease-epoch
                  now: now ttl: ttl proposer-role: proposer-role
                  cedar-handoff: cedar-handoff
                  sandbox-admission: sandbox-admission)))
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
                   cut: cut))
            (res (handover-org-workspace-anchor!
                  journal workspace-root sess actor node-id from-actor-id next-actor-id worktree lease-epoch
                  custody-oid: custody-oid now: now ttl: ttl proposer-role: proposer-role
                  cedar-handoff: cedar-handoff
                  sandbox-admission: sandbox-admission)))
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
                  focus-property-ids: focus-property-ids))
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

;;; Executable CLI runner returning integer exit code (`0` = admitted/ok, `2` = Fail-Closed).
;;; Emits canonical `:std/encoding/json` on `current-output-port`.
;;; Subcommands:
;;;   inspect <workspace-root> <entry.org> [signals-csv] [focus-csv]
;;;   sweep   <workspace-root> <entries-csv> <updated-csv>
;;;   recover <workspace-root> <entry.org> <journal-db-path>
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
              (else
               (displayln
                (encode-host-json
                 (list->hash-table
                  (list (cons "ok" #f)
                        (cons "command" (if (string? cmd) cmd ""))
                        (cons "error" "Usage: org-context-host (inspect <ws> <entry> [signals] [focus] | sweep <ws> <entries-csv> <updated-csv> | recover <ws> <entry> <journal-db>)")
                        (cons "action_authorized" #f)))))
               2))))))
    (if (fixnum? rc) (fx+ rc 0) 2)))
