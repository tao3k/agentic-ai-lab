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
        recover-org-workspace-session!
        org-workspace-host-command)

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

;;; Single-command typed host dispatcher for CLI / Agent / Marlin integration.
;;; Supported commands: `'inspect`, `'reconcile`, `'project-and-commit`, `'recover`.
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
      cut: (cut : :fixnum := 1))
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
