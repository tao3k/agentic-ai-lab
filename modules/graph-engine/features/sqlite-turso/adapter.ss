;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Optional Marlin / Turso (SQLite-compatible MVCC/WAL) Substrate Adapter for
;;; `(graph-engine +sqlite-turso)` (`modules/graph-engine/features/sqlite-turso/adapter.ss`).
;;;
;;; INVARIANT (Yuanxu INV-6 & 10.07 Runtime ABI):
;;; - Lives strictly inside the optional `+sqlite-turso` Feature and is NEVER
;;;   loaded by pure `(graph-engine)` core!
;;; - Models Turso / SQLite-compatible storage strictly as a durable runtime
;;;   substrate for AI concurrent branch writes, NEVER as a policy engine.
;;; - Executes pure `JournalHandoffIntent.` values from `journal-handoff.ss`
;;;   against the local SQLite/WAL substrate OR emits a Turso/Marlin substrate
;;;   envelope (`plan-turso-substrate-envelope`) for Marlin / `pyturso` handoff.

(import (only-in :clan/poo/object .o .ref .slot? object?)
        (only-in :tao3k/agentic-ai-lab/modules/temporal-causality/runtime/durable-journal
                 journal-open
                 journal-close!
                 journal-epoch
                 journal-get
                 journal-put!
                 journal-evidence!
                 journal-receive!
                 journal-begin!
                 journal-commit!
                 journal-terminal!
                 journal-verify!)
        (only-in :tao3k/agentic-ai-lab/modules/ai-agentic-context/org-contract/paths
                 normalize-confined-org-path)
        (only-in :tao3k/agentic-ai-lab/modules/ai-agentic-context/org-contract/workspace-runtime
                 read-confined-workspace-org-digest
                 verify-workspace-org-cas-preconditions
                 atomic-write-confined-org-file!
                 commit-governed-org-writeback-to-workspace!)
        (only-in "../../journal-handoff.ss"
                 plan-trunk-journal-handoff
                 project-recovered-trunk-receipt)
        (only-in "../../marlin-handoff.ss"
                 marlin-dispatch-envelope?
                 make-marlin-execution-receipt))

(export plan-turso-substrate-envelope
        durable-trunk-open
        durable-trunk-close!
        durable-trunk-execute-handoff!
        durable-trunk-execute-marlin-dispatch!
        durable-trunk-recover-org-writeback
        durable-trunk-commit-step!
        durable-trunk-recover)

;;; Project a pure `JournalHandoffIntent.` into a Turso/Marlin durable substrate
;;; envelope suitable for `RuntimeDurableAdapter.turso_from_envelope` handoff.
(def (plan-turso-substrate-envelope intent db-uri: (db-uri "file:graph-engine-turso.db"))
  (using ((intent :~ object?)
          (db-uri : :string))
    (.o (kind := 'agentic-ai-lab.graph-engine.sqlite-turso-envelope.v1)
        (substrate := 'sqlite-turso)
        (concurrency-mode := 'turso-mvcc-wal)
        (policy-authority := 'none)
        (db-uri)
        (handoff-intent := intent)
        (runtime-executed? := #f))))

(def (durable-trunk-open (db-path : :string))
  (journal-open db-path))

(def (durable-trunk-close! journal)
  (journal-close! journal))

;;; Execute a pure `JournalHandoffIntent.` at the SQLite/Turso WAL substrate boundary.
(def (durable-trunk-execute-handoff! journal (intent :~ object?))
  (let ((event-id (.ref intent 'event-id))
        (event-payload (.ref intent 'event-payload))
        (state-key (.ref intent 'state-key))
        (snap (.ref intent 'inert-snapshot))
        (evs (.ref intent 'immutable-evidence-records))
        (term (.ref intent 'terminal-record)))
    ;; 1. Persist immutable evidence records first (fail-closed on replacement!)
    (for-each
     (lambda (pair) (journal-evidence! journal (car pair) (cdr pair)))
     evs)
    ;; 2. Inbox admission precedes decision transaction
    (journal-receive! journal event-id event-payload)
    ;; 3. Fenced transaction writing inert trunk snapshot + optional Apex terminal
    (journal-begin! journal event-id)
    (journal-put! journal state-key snap)
    (when term
      (journal-terminal! journal term))
    (journal-commit! journal)
    (.o (committed? := #t)
        (substrate := 'sqlite-turso)
        (event-id)
        (journal-epoch := (journal-epoch journal))
        (trunk-id := (.ref intent 'trunk-id))
        (apex-status := (.ref intent 'apex-status)))))

(def (durable-trunk-commit-step! journal (event-id : :string) event-payload (trunk :~ object?))
  (durable-trunk-execute-handoff!
   journal
   (plan-trunk-journal-handoff event-id event-payload trunk)))

;;; Execute a validated `MarlinDispatchEnvelope.` carrying a `journal-handoff`
;;; and/or `operation = 'commit-org-writeback` (Journal-First WAL + POSIX atomic
;;; rename, Lean 4 Slice 65) against the local SQLite/Turso WAL substrate and
;;; emit a real verified `MarlinExecutionReceipt.`.
(def (durable-trunk-execute-marlin-dispatch!
      journal
      dispatch-envelope
      branch-outcomes: (branch-outcomes '())
      executed-wave-ids: (executed-wave-ids '())
      workspace-root: (workspace-root #f)
      expected-import-digest: (expected-import-digest #f)
      expected-layer-digest: (expected-layer-digest #f)
      context-layer: (context-layer #f)
      simulate-crash-before-disk-rename?: (simulate-crash-before-disk-rename? #f))
  (using ((branch-outcomes : :list)
          (executed-wave-ids : :list)
          (simulate-crash-before-disk-rename? : :boolean))
    (unless (marlin-dispatch-envelope? dispatch-envelope)
      (error "durable-trunk-execute-marlin-dispatch!: expected MarlinDispatchEnvelope." dispatch-envelope))
    (let* ((op (.ref dispatch-envelope 'operation))
           (intent (.ref dispatch-envelope 'journal-handoff))
           (commit-res (if intent
                         (durable-trunk-execute-handoff! journal intent)
                         #f)))
      (if (eq? op 'commit-org-writeback)
        (begin
          (unless (string? workspace-root)
            (error "durable-trunk-execute-marlin-dispatch!: commit-org-writeback requires workspace-root"))
          (let* ((wb-handoff (and (.slot? dispatch-envelope 'org-writeback-handoff)
                                  (.ref dispatch-envelope 'org-writeback-handoff)))
                 ;; 1. Fail-Closed CAS + symlink + layer-digest check BEFORE touching SQLite!
                 (pre (verify-workspace-org-cas-preconditions
                       workspace-root wb-handoff
                       expected-layer-digest: (or expected-layer-digest expected-import-digest)
                       entry-spec: context-layer))
                 (canonical-rel (.ref pre 'canonical-rel))
                 (before-dig (.ref pre 'before-digest))
                 (after-dig (.ref pre 'after-digest))
                 (next-txt (.ref pre 'next-org-text))
                 (req-id (.ref dispatch-envelope 'request-id))
                 (state-key (string-append "graph-engine:org-writeback:" canonical-rel))
                 (prev-head (journal-verify! journal))
                 (ev-id (string-append "org-wb:" req-id
                                       ":" (number->string (journal-epoch journal))
                                       ":" prev-head
                                       ":" after-dig))
                 (wb-record (.o (kind := 'agentic-ai-lab.graph-engine.durable-org-writeback-record.v1)
                                (request-id := req-id)
                                (task-id := (.ref dispatch-envelope 'task-id))
                                (fencing-epoch := (.ref dispatch-envelope 'fencing-epoch))
                                (source-path := canonical-rel)
                                (before-digest := before-dig)
                                (after-digest := after-dig)
                                (next-org-text := next-txt)
                                (status := 'journal-committed))))
            ;; 2. Journal-First WAL commit (`PRAGMA synchronous=FULL`)
            (journal-evidence! journal (string-append "ev:" ev-id) wb-record)
            (journal-receive! journal ev-id (list 'commit-org-writeback canonical-rel before-dig after-dig))
            (journal-begin! journal ev-id)
            (journal-put! journal state-key wb-record)
            (journal-commit! journal)
            ;; 3. POSIX atomic rename onto confined workspace file (unless crash simulated)
            (unless simulate-crash-before-disk-rename?
              (let-values (((_c _fp _live-txt live-dig)
                            (read-confined-workspace-org-digest workspace-root canonical-rel)))
                (unless (equal? live-dig before-dig)
                  (error "Workspace Org file drifted between WAL commit and atomic rename"
                         canonical-rel before-dig live-dig))
                (atomic-write-confined-org-file! workspace-root canonical-rel next-txt after-dig)))
            (let ((head-hash (journal-verify! journal)))
              (make-marlin-execution-receipt
               req-id
               (.ref dispatch-envelope 'task-id)
               (.ref dispatch-envelope 'fencing-epoch)
               status: (if simulate-crash-before-disk-rename?
                         'journal-committed-pending-disk-rename
                         'ok)
               journal-epoch: (journal-epoch journal)
               chain-head-hash: head-hash
               executed-wave-ids: executed-wave-ids
               branch-outcomes: branch-outcomes
               substrate: 'sqlite-turso))))
        (let* ((head-hash (journal-verify! journal))
               (j-epoch (if commit-res (.ref commit-res 'journal-epoch) (journal-epoch journal))))
          (make-marlin-execution-receipt
           (.ref dispatch-envelope 'request-id)
           (.ref dispatch-envelope 'task-id)
           (.ref dispatch-envelope 'fencing-epoch)
           status: 'ok
           journal-epoch: j-epoch
           chain-head-hash: head-hash
           executed-wave-ids: executed-wave-ids
           branch-outcomes: branch-outcomes
           substrate: 'sqlite-turso))))))

;;; Cold Journal-First Org Writeback Recovery (Lean 4 Slice 65 Section 2):
;;; - `disk == after-digest`  -> `already-converged` (0 disk writes, idempotent!)
;;; - `disk == before-digest` -> `rolled-forward-to-disk` (completes atomic rename!)
;;; - `disk ∉ {before, after}` -> `external-workspace-drift-detected` (Fail-Closed, 0 overwrite!)
(def (durable-trunk-recover-org-writeback journal (workspace-root : :string) (source-path : :string))
  (let* ((head-hash (journal-verify! journal))
         (canonical-rel (normalize-confined-org-path "" source-path))
         (state-key (string-append "graph-engine:org-writeback:" canonical-rel))
         (wb-record (journal-get journal state-key)))
    (let-values (((_c _fp _live-txt live-dig)
                  (read-confined-workspace-org-digest workspace-root canonical-rel)))
      (cond
       ((not wb-record)
        (.o (kind := 'agentic-ai-lab.graph-engine.org-writeback-recovery-receipt.v1)
            (recovered? := #t)
            (recovery-action := 'no-pending-writeback)
            (source-path := canonical-rel)
            (disk-digest := live-dig)
            (expected-before-digest := #f)
            (expected-after-digest := #f)
            (journal-epoch := (journal-epoch journal))
            (chain-head-hash := head-hash)))
       ((equal? live-dig (.ref wb-record 'after-digest))
        (.o (kind := 'agentic-ai-lab.graph-engine.org-writeback-recovery-receipt.v1)
            (recovered? := #t)
            (recovery-action := 'already-converged)
            (source-path := canonical-rel)
            (disk-digest := live-dig)
            (expected-before-digest := (.ref wb-record 'before-digest))
            (expected-after-digest := (.ref wb-record 'after-digest))
            (journal-epoch := (journal-epoch journal))
            (chain-head-hash := head-hash)))
       ((equal? live-dig (.ref wb-record 'before-digest))
        (let ((commit-res (atomic-write-confined-org-file!
                           workspace-root
                           canonical-rel
                           (.ref wb-record 'next-org-text)
                           (.ref wb-record 'after-digest))))
          (.o (kind := 'agentic-ai-lab.graph-engine.org-writeback-recovery-receipt.v1)
              (recovered? := #t)
              (recovery-action := 'rolled-forward-to-disk)
              (source-path := canonical-rel)
              (disk-digest := (.ref commit-res 'after-digest))
              (expected-before-digest := (.ref wb-record 'before-digest))
              (expected-after-digest := (.ref wb-record 'after-digest))
              (journal-epoch := (journal-epoch journal))
              (chain-head-hash := head-hash))))
       (else
        (.o (kind := 'agentic-ai-lab.graph-engine.org-writeback-recovery-receipt.v1)
            (recovered? := #f)
            (recovery-action := 'external-workspace-drift-detected)
            (source-path := canonical-rel)
            (disk-digest := live-dig)
            (expected-before-digest := (.ref wb-record 'before-digest))
            (expected-after-digest := (.ref wb-record 'after-digest))
            (journal-epoch := (journal-epoch journal))
            (chain-head-hash := head-hash)))))))

(def (durable-trunk-recover journal task-flow-registry: (task-flow-registry '()))
  (using ((task-flow-registry : :list))
    (let* ((head-hash (journal-verify! journal))
           (snap (journal-get journal "graph-engine:trunk")))
      (project-recovered-trunk-receipt
       snap
       journal-epoch: (journal-epoch journal)
       chain-head-hash: head-hash
       task-flow-registry: task-flow-registry))))
