;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Stage 5 End-to-End Verification Suite:
;;; Confined Workspace Atomic CAS Writeback, Journal-First SQLite WAL Dual-Write
;;; Crash Recovery, External Tamper Fail-Closed Detection, Symlink Confinement,
;;; and Governed Durable Claim/Handover Bridge
;;; (`t/yanxu/modules/graph-engine/org-workspace-atomic-recovery-test.ss`).

(import :std/test
        (only-in :std/string/misc string-contains)
        (only-in :std/misc/ports read-file-string)
        (only-in :clan/poo/object .o .ref)
        (only-in :tao3k/yuanxu/observability/testing-case yuanxu-test-case)
        (only-in :tao3k/agentic-ai-lab/modules/query/semantic/orgize-source-interface
                 org-edit-set-checkbox)
        (only-in :tao3k/agentic-ai-lab/modules/ai-agentic-context/org-contract/layers
                 make-org-context-layer
                 extend-org-context-layer)
        (only-in :tao3k/agentic-ai-lab/modules/ai-agentic-context/org-contract/workspace-runtime
                 org-workspace-writeback-commit?
                 make-confined-org-file-reader
                 read-confined-workspace-org-digest
                 resolve-org-context-layers-from-workspace
                 commit-governed-org-writeback-to-workspace!)
        (only-in :tao3k/agentic-ai-lab/modules/graph-engine/obligation-graph
                 make-obligation
                 make-obligation-graph)
        (only-in :tao3k/agentic-ai-lab/modules/graph-engine/delegation-fence
                 make-capability-envelope)
        (only-in :tao3k/agentic-ai-lab/modules/graph-engine/convergent-tree
                 make-context-trunk)
        (only-in :tao3k/agentic-ai-lab/modules/graph-engine/governed-context-bridge
                 make-graph-cedar-handoff
                 admit-graph-nono-sandbox)
        (only-in :tao3k/agentic-ai-lab/modules/graph-engine/task-actor
                 make-task-actor)
        (only-in :tao3k/agentic-ai-lab/modules/graph-engine/org-context-writeback
                 org-writeback-receipt->marlin-handoff)
        (only-in :tao3k/agentic-ai-lab/modules/graph-engine/org-fleet-coordinator
                 compute-org-document-digest
                 make-org-worktree-writeback-proposal
                 reconcile-concurrent-org-writebacks
                 governed-durable-org-claim-writeback
                 governed-durable-org-handover-writeback)
        (only-in :tao3k/agentic-ai-lab/modules/graph-engine/marlin-handoff
                 marlin-execution-receipt?
                 make-graph-marlin-dispatch
                 reconcile-marlin-execution-receipt)
        (only-in :tao3k/agentic-ai-lab/modules/graph-engine/features/sqlite-turso/adapter
                 durable-trunk-open
                 durable-trunk-close!
                 durable-trunk-execute-marlin-dispatch!
                 durable-trunk-recover-org-writeback))

(export graph-engine-org-workspace-atomic-recovery-test)

(def (rejected? thunk)
  (with-catch (lambda (_) #t) (lambda () (thunk) #f)))

(def (write-text-file! path content)
  (call-with-output-file path (lambda (p) (display content p))))

(def (ensure-dir! path)
  (unless (file-exists? path)
    (create-directory* path)))

(def (delete-tree! path)
  (when (file-exists? path #f)
    (let ((kind (file-info-type (file-info path #f))))
      (if (eq? kind 'directory)
        (begin
          (for-each (lambda (name) (delete-tree! (path-expand name path)))
                    (directory-files path))
          (delete-directory path))
        (delete-file path)))))

(def (make-temp-root tag)
  (let ((dir (string-append "/tmp/agentic-ai-lab-s5-" tag "-"
                            (number->string (inexact->exact (floor (time->seconds (current-time))))))))
    (delete-tree! dir)
    (ensure-dir! (path-expand "policies" dir))
    (ensure-dir! (path-expand "work" dir))
    dir))

(def (make-s5-actor task-id worktree)
  (let* ((env (make-capability-envelope
               "s5-owner"
               allowed-caps: '(context-read repo-scan verify-build)
               denied-caps: '(host-egress)
               egress-allowed?: #f))
         (g (make-obligation-graph
             (string-append "g-" task-id)
             cut: 1
             obligations: (list (make-obligation (string-append "ob-" task-id)
                                                 title: task-id
                                                 required-evidence-ids: '()))))
         (trunk (make-context-trunk (string-append "trunk-" task-id)
                                    (string-append "ob-" task-id)
                                    g env
                                    shared-context-cut: 1
                                    kv-prefix-digest: "sha256:s5-prefix")))
    (make-task-actor task-id trunk '(scope/s5)
                     title: task-id worktree: worktree
                     scope-mode: 'project fencing-epoch: 1)))

(def s5-contract-org
  (string-append
   ":PROPERTIES:\n"
   ":ID: s5-contract-root\n"
   ":CONTRACT_ID: context.governance.rules.v1\n"
   ":CONTRACT_REVISION: 1\n"
   ":PROJECT_ID: agentic-ai-lab\n"
   ":END:\n"
   "#+title: Stage 5 Contract Policy\n\n"
   "* Document Contract: Require FLEET_ID\n"
   ":PROPERTIES:\n"
   ":ID: s5-contract-doc-fleet\n"
   ":CONTRACT_ID: contract.s5-fleet.v1\n"
   ":CONTRACT_SCOPE: document\n"
   ":END:\n"
   "#+begin_src scheme :org-contract\n"
   "(assert-org-element \"s5.require-fleet-id\" error\n"
   "  (bindings\n"
   "   (bind file-properties (org-elements property-drawer (child-of scope))))\n"
   "  (org-elements node-property (child-of file-properties)\n"
   "                (property key \"FLEET_ID\"))\n"
   "  (expect exactly 1))\n"
   "#+end_src\n"))

(def s5-mission-org
  (string-append
   ":PROPERTIES:\n"
   ":ID: s5-mission-root\n"
   ":CONTRACT_ID: context.governance.rules.v1\n"
   ":CONTRACT_REVISION: 1\n"
   ":PROJECT_ID: agentic-ai-lab\n"
   ":FLEET_ID: fleet-s5\n"
   ":END:\n"
   "#+title: Stage 5 Durable Workspace Mission\n\n"
   "* TODO Backend Subsystem\n"
   ":PROPERTIES:\n"
   ":ID: sec-backend\n"
   ":OBLIGATION_KIND: gate\n"
   ":REQUIRED_EVIDENCE: ev:backend-ok\n"
   ":MIN_TRUST_ROLE: observed-fact\n"
   ":END:\n"
   "- [ ] Implement backend WAL sync\n\n"
   "** TODO Backend Storage Child\n"
   ":PROPERTIES:\n"
   ":ID: sec-backend-db\n"
   ":OBLIGATION_KIND: gate\n"
   ":REQUIRED_EVIDENCE: ev:db-ok\n"
   ":MIN_TRUST_ROLE: observed-fact\n"
   ":END:\n"
   "- [ ] Verify atomic rename durability\n\n"
   "* TODO Frontend Subsystem\n"
   ":PROPERTIES:\n"
   ":ID: sec-frontend\n"
   ":OBLIGATION_KIND: gate\n"
   ":REQUIRED_EVIDENCE: ev:frontend-ok\n"
   ":MIN_TRUST_ROLE: observed-fact\n"
   ":END:\n"
   "- [ ] Render recovery receipt status\n"))

(def s5-mission-layer
  (extend-org-context-layer
   (make-org-context-layer "policies/s5-contract" role: 'policy source-path: "policies/s5-contract.org")
   "work/mission"
   source-path: "work/mission.org"))

(def (seed-s5-workspace! root)
  (write-text-file! (path-expand "policies/s5-contract.org" root) s5-contract-org)
  (write-text-file! (path-expand "work/mission.org" root) s5-mission-org))

(def graph-engine-org-workspace-atomic-recovery-test
  (test-suite "Stage 5: Atomic Workspace CAS Writeback, Journal-First Cold Recovery & Governed Durable Bridge"

    (yuanxu-test-case "1. End-to-end concurrent rebase -> Marlin dispatch -> SQLite WAL + atomic workspace rename"
      (let* ((root (make-temp-root "e2e"))
             (db-path (path-expand "journal.db" root)))
        (try
          (seed-s5-workspace! root)
          (let* ((ig (resolve-org-context-layers-from-workspace root s5-mission-layer))
                 (imp-dig (.ref ig 'layer-digest))
                 (reader (make-confined-org-file-reader root))
                 (doc-dig (compute-org-document-digest "work/mission.org" s5-mission-org))
                 (actor-be (make-s5-actor "task-be" "wt/backend"))
                 (actor-fe (make-s5-actor "task-fe" "wt/frontend"))
                 (prop-be (make-org-worktree-writeback-proposal
                           "agent/be" "task-be" "wt/backend" 1 "work/mission.org" doc-dig
                           (list (org-edit-set-checkbox "sec-backend-db" 0 #t))
                           base-import-digest: imp-dig))
                 (prop-fe (make-org-worktree-writeback-proposal
                           "agent/fe" "task-fe" "wt/frontend" 1 "work/mission.org" doc-dig
                           (list (org-edit-set-checkbox "sec-frontend" 0 #t))
                           base-import-digest: imp-dig))
                 (rebase (reconcile-concurrent-org-writebacks
                          "work/mission.org" s5-mission-org (list prop-be prop-fe)
                          live-actors: (list actor-be actor-fe)
                          source-resolver: reader
                          context-layer: s5-mission-layer
                          live-import-digest: imp-dig))
                 (cedar (make-graph-cedar-handoff "pol/s5" "permit(principal, action, resource);" "trunk-task-be"))
                 (sbx (admit-graph-nono-sandbox has-untrusted-input?: #f has-private-data?: #f))
                 (disp (make-graph-marlin-dispatch
                        actor-be
                        operation: 'commit-org-writeback
                        cedar-handoff: cedar
                        sandbox-admission: sbx
                        org-writeback-handoff: (.ref rebase 'marlin-handoff)
                        substrate-target: 'sqlite-turso))
                 (j (durable-trunk-open db-path)))
            (try
              (let* ((rcpt (durable-trunk-execute-marlin-dispatch!
                            j (.ref disp 'envelope)
                            workspace-root: root
                            expected-layer-digest: imp-dig
                            context-layer: s5-mission-layer))
                     (rec-actor (reconcile-marlin-execution-receipt actor-be rcpt))
                     (rec-cold (durable-trunk-recover-org-writeback j root "work/mission.org"))
                     (disk-txt (read-file-string (path-expand "work/mission.org" root)))
                     (work-files (directory-files (path-expand "work" root)))
                     (ig-after (resolve-org-context-layers-from-workspace root s5-mission-layer)))
                (check (.ref rebase 'accepted?) => #t)
                (check (.ref disp 'admitted?) => #t)
                (check (marlin-execution-receipt? rcpt) => #t)
                (check (.ref rcpt 'status) => 'ok)
                (check (string? (.ref rcpt 'chain-head-hash)) => #t)
                (check (.ref rec-actor 'accepted?) => #t)
                ;; On-disk file converged atomically with both worktrees' edits & zero stray temp files!
                (check (and (string-contains disk-txt "- [X] Verify atomic rename durability") #t) => #t)
                (check (and (string-contains disk-txt "- [X] Render recovery receipt status") #t) => #t)
                (check work-files => '("mission.org"))
                (check (.ref ig-after 'contracts-passed?) => #t)
                ;; Steady-state recovery is a 0-write noop!
                (check (.ref rec-cold 'recovered?) => #t)
                (check (.ref rec-cold 'recovery-action) => 'already-converged)
                (check (.ref rec-cold 'disk-digest) => (.ref rebase 'after-digest)))
              (finally (durable-trunk-close! j))))
          (finally (delete-tree! root)))))

    (yuanxu-test-case "2. Slice 65 crash after SQLite WAL commit & before rename rolls forward idempotently on cold reopen"
      (let* ((root (make-temp-root "crash"))
             (db-path (path-expand "journal.db" root)))
        (try
          (seed-s5-workspace! root)
          (let* ((ig (resolve-org-context-layers-from-workspace root s5-mission-layer))
                 (imp-dig (.ref ig 'layer-digest))
                 (reader (make-confined-org-file-reader root))
                 (doc-dig (compute-org-document-digest "work/mission.org" s5-mission-org))
                 (actor-be (make-s5-actor "task-be" "wt/backend"))
                 (prop (make-org-worktree-writeback-proposal
                        "agent/be" "task-be" "wt/backend" 1 "work/mission.org" doc-dig
                        (list (org-edit-set-checkbox "sec-backend" 0 #t))
                        base-import-digest: imp-dig))
                 (rebase (reconcile-concurrent-org-writebacks
                          "work/mission.org" s5-mission-org (list prop)
                          live-actors: (list actor-be)
                          source-resolver: reader
                          context-layer: s5-mission-layer
                          live-import-digest: imp-dig))
                 (disp (make-graph-marlin-dispatch
                        actor-be
                        operation: 'commit-org-writeback
                        org-writeback-handoff: (.ref rebase 'marlin-handoff)
                        substrate-target: 'sqlite-turso))
                 (j1 (durable-trunk-open db-path)))
            ;; Simulate crash RIGHT AFTER SQLite WAL commit and BEFORE POSIX rename!
            (let ((rcpt (durable-trunk-execute-marlin-dispatch!
                         j1 (.ref disp 'envelope)
                         workspace-root: root
                         expected-layer-digest: imp-dig
                         context-layer: s5-mission-layer
                         simulate-crash-before-disk-rename?: #t)))
              (durable-trunk-close! j1)
              (check (.ref rcpt 'status) => 'journal-committed-pending-disk-rename)
              ;; Disk is still at `before-digest`!
              (let-values (((_c _fp _txt before-disk-dig)
                            (read-confined-workspace-org-digest root "work/mission.org")))
                (check before-disk-dig => doc-dig)))
            ;; Cold reopen & recover -> deterministic roll-forward + idempotent second call!
            (let ((j2 (durable-trunk-open db-path)))
              (try
                (let* ((rec1 (durable-trunk-recover-org-writeback j2 root "work/mission.org"))
                       (disk-after (read-file-string (path-expand "work/mission.org" root)))
                       (rec2 (durable-trunk-recover-org-writeback j2 root "work/mission.org")))
                  (check (.ref rec1 'recovered?) => #t)
                  (check (.ref rec1 'recovery-action) => 'rolled-forward-to-disk)
                  (check (.ref rec1 'disk-digest) => (.ref rebase 'after-digest))
                  (check (and (string-contains disk-after "- [X] Implement backend WAL sync") #t) => #t)
                  ;; Second recovery pass is idempotent (`already-converged`)!
                  (check (.ref rec2 'recovered?) => #t)
                  (check (.ref rec2 'recovery-action) => 'already-converged)
                  (check (.ref rec2 'disk-digest) => (.ref rebase 'after-digest)))
                (finally (durable-trunk-close! j2)))))
          (finally (delete-tree! root)))))

    (yuanxu-test-case "3. Slice 65 external disk tamper fails closed during cold recovery with zero destructive overwrite"
      (let* ((root (make-temp-root "tamper"))
             (db-path (path-expand "journal.db" root)))
        (try
          (seed-s5-workspace! root)
          (let* ((ig (resolve-org-context-layers-from-workspace root s5-mission-layer))
                 (imp-dig (.ref ig 'layer-digest))
                 (reader (make-confined-org-file-reader root))
                 (doc-dig (compute-org-document-digest "work/mission.org" s5-mission-org))
                 (actor-be (make-s5-actor "task-be" "wt/backend"))
                 (prop (make-org-worktree-writeback-proposal
                        "agent/be" "task-be" "wt/backend" 1 "work/mission.org" doc-dig
                        (list (org-edit-set-checkbox "sec-backend" 0 #t))
                        base-import-digest: imp-dig))
                 (rebase (reconcile-concurrent-org-writebacks
                          "work/mission.org" s5-mission-org (list prop)
                          live-actors: (list actor-be)
                          source-resolver: reader
                          context-layer: s5-mission-layer
                          live-import-digest: imp-dig))
                 (disp (make-graph-marlin-dispatch
                        actor-be
                        operation: 'commit-org-writeback
                        org-writeback-handoff: (.ref rebase 'marlin-handoff)
                        substrate-target: 'sqlite-turso))
                 (j1 (durable-trunk-open db-path))
                 (rogue-text (string-append s5-mission-org "\n# ROGUE EXTERNAL EDIT\n")))
            (durable-trunk-execute-marlin-dispatch!
             j1 (.ref disp 'envelope)
             workspace-root: root
             expected-layer-digest: imp-dig
             context-layer: s5-mission-layer
             simulate-crash-before-disk-rename?: #t)
            (durable-trunk-close! j1)
            ;; Out-of-band external editor mutates disk file!
            (write-text-file! (path-expand "work/mission.org" root) rogue-text)
            (let ((j2 (durable-trunk-open db-path)))
              (try
                (let ((rec (durable-trunk-recover-org-writeback j2 root "work/mission.org")))
                  (check (.ref rec 'recovered?) => #f)
                  (check (.ref rec 'recovery-action) => 'external-workspace-drift-detected)
                  ;; Disk content preserved intact — ZERO destructive overwrite!
                  (check (read-file-string (path-expand "work/mission.org" root)) => rogue-text))
                (finally (durable-trunk-close! j2)))))
          (finally (delete-tree! root)))))

    (yuanxu-test-case "4. Workspace CAS mismatch, upstream policy drift, tampered after-digest & symlink escape all fail closed"
      (let* ((root (make-temp-root "precond"))
             (outside-file (string-append "/tmp/agentic-ai-lab-s5-outside-"
                                          (number->string (inexact->exact (floor (time->seconds (current-time)))))
                                          ".org")))
        (try
          (seed-s5-workspace! root)
          (write-text-file! outside-file s5-mission-org)
          (let* ((ig (resolve-org-context-layers-from-workspace root s5-mission-layer))
                 (imp-dig (.ref ig 'layer-digest))
                 (reader (make-confined-org-file-reader root))
                 (doc-dig (compute-org-document-digest "work/mission.org" s5-mission-org))
                 (actor-be (make-s5-actor "task-be" "wt/backend"))
                 (prop (make-org-worktree-writeback-proposal
                        "agent/be" "task-be" "wt/backend" 1 "work/mission.org" doc-dig
                        (list (org-edit-set-checkbox "sec-backend" 0 #t))
                        base-import-digest: imp-dig))
                 (rebase (reconcile-concurrent-org-writebacks
                          "work/mission.org" s5-mission-org (list prop)
                          live-actors: (list actor-be)
                          source-resolver: reader
                          context-layer: s5-mission-layer
                          live-import-digest: imp-dig))
                 (handoff (.ref rebase 'marlin-handoff))
                 (tampered-handoff
                  (.o (kind := 'agentic-ai-lab.graph-engine.org-writeback-marlin-handoff.v1)
                      (runtime-executed? := #f)
                      (alist := (list (cons 'source-path "work/mission.org")
                                      (cons 'accepted? #t)
                                      (cons 'runtime-executed? #f)
                                      (cons 'before-digest doc-dig)
                                      (cons 'after-digest "sha256:forged-digest")
                                      (cons 'next-org-text (.ref rebase 'next-org-text)))))))
            ;; 4a. Tampered after-digest rejected
            (check (rejected? (lambda () (commit-governed-org-writeback-to-workspace! root tampered-handoff))) => #t)
            ;; 4b. Upstream policy drift rejected when expected-import-digest checked!
            (write-text-file! (path-expand "policies/s5-contract.org" root)
                              (string-append s5-contract-org "\n# Policy v2 comment\n"))
            (check (rejected? (lambda ()
                                (commit-governed-org-writeback-to-workspace!
                                 root handoff expected-layer-digest: imp-dig entry-spec: s5-mission-layer)))
                   => #t)
            ;; Restore policy, then mutate target file -> CAS before-digest mismatch rejected!
            (write-text-file! (path-expand "policies/s5-contract.org" root) s5-contract-org)
            (write-text-file! (path-expand "work/mission.org" root)
                              (string-append s5-mission-org "\n# Concurrent external edit\n"))
            (check (rejected? (lambda () (commit-governed-org-writeback-to-workspace! root handoff))) => #t)
            ;; 4d. Symlink target escape rejected without touching outside file!
            (delete-file (path-expand "work/mission.org" root))
            (create-symbolic-link outside-file (path-expand "work/mission.org" root))
            (check (rejected? (lambda () (commit-governed-org-writeback-to-workspace! root handoff))) => #t)
            (check (read-file-string outside-file) => s5-mission-org))
          (finally
            (delete-tree! root)
            (when (file-exists? outside-file #f) (delete-file outside-file))))))

    (yuanxu-test-case "5. Governed durable claim & handover writeback enforces subtree lease protection, contracts & atomic commit"
      (let* ((root (make-temp-root "durable")))
        (try
          (seed-s5-workspace! root)
          (let* ((reader (make-confined-org-file-reader root))
                 ;; 5a. Actor A claims parent `sec-backend` -> admitted & committed to disk!
                 (wb-claim-a (governed-durable-org-claim-writeback
                              "work/mission.org" s5-mission-org
                              "sec-backend" "agent/a" "wt/a" 1
                              now: 100 ttl: 120 source-resolver: reader context-layer: s5-mission-layer))
                 (commit-a (commit-governed-org-writeback-to-workspace! root wb-claim-a))
                 (claimed-txt (.ref wb-claim-a 'next-org-text))
                 ;; 5b. Foreign Actor B tries to claim child `sec-backend-db` under leased `sec-backend` -> ASCENT blocks!
                 (wb-foreign-child (governed-durable-org-claim-writeback
                                    "work/mission.org" claimed-txt
                                    "sec-backend-db" "agent/b" "wt/b" 1
                                    now: 150 ttl: 120 source-resolver: reader context-layer: s5-mission-layer))
                 ;; 5c. Non-owner unauthorized handover at `observed-fact` -> rejected!
                 (wb-bad-handover (governed-durable-org-handover-writeback
                                   "work/mission.org" claimed-txt
                                   "sec-backend" "agent/rogue" "agent/b" "wt/b" 2
                                   now: 160 ttl: 120 source-resolver: reader context-layer: s5-mission-layer
                                   proposer-role: 'observed-fact))
                 ;; 5d. Authorized owner handover `agent/a -> agent/b` -> admitted & committed atomically!
                 (wb-ok-handover (governed-durable-org-handover-writeback
                                  "work/mission.org" claimed-txt
                                  "sec-backend" "agent/a" "agent/b" "wt/b" 2
                                  custody-oid: "custody:s5-01"
                                  now: 165 ttl: 120 source-resolver: reader context-layer: s5-mission-layer))
                 (commit-b (commit-governed-org-writeback-to-workspace!
                            root (org-writeback-receipt->marlin-handoff wb-ok-handover)))
                 (final-disk (read-file-string (path-expand "work/mission.org" root))))
            (check (.ref wb-claim-a 'accepted?) => #t)
            (check (org-workspace-writeback-commit? commit-a) => #t)
            (check (.ref commit-a 'committed?) => #t)
            (check (.ref wb-foreign-child 'accepted?) => #f)
            (check (.ref wb-foreign-child 'reason) => 'anchor-lease-conflict)
            (check (.ref wb-bad-handover 'accepted?) => #f)
            (check (.ref wb-bad-handover 'reason) => 'unauthorized-lease-handover)
            (check (.ref wb-ok-handover 'accepted?) => #t)
            (check (.ref commit-b 'committed?) => #t)
            (check (and (string-contains final-disk ":OWNER_ACTOR: agent/b") #t) => #t)
            (check (and (string-contains final-disk ":CUSTODY_OID: custody:s5-01") #t) => #t))
          (finally (delete-tree! root)))))))
