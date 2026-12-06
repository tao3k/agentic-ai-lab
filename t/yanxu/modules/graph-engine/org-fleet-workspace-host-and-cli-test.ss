;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Stage 7 End-to-End Verification Suite:
;;; Multi-Worktree Concurrent Org Fleet Workspace Atomic WAL Commit,
;;; Durable Lease Claim/Handover, Multi-File Upstream Invalidation Sweep,
;;; Optional `(graph-engine +sqlite-turso)` Yuanxu Feature Publication, and
;;; Executable `org-workspace-host-cli-main` JSON / Exit-Code Semantics
;;; (`t/yanxu/modules/graph-engine/org-fleet-workspace-host-and-cli-test.ss`).

(import :std/test
        (only-in :std/encoding/json
                 string->json
                 make-JSONReadOptions
                 current-json-read-options)
        (only-in :std/misc/ports read-file-string)
        (only-in :std/string/misc string-contains)
        (only-in :clan/poo/object .o .ref)
        (only-in :tao3k/yuanxu/observability/testing-case yuanxu-test-case)
        (only-in :tao3k/agentic-ai-lab/modules/temporal-causality/runtime/durable-journal
                 journal-epoch
                 journal-verify!)
        (only-in :tao3k/agentic-ai-lab/modules/query/semantic/orgize-source-interface
                 org-edit-upsert-properties)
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
        (only-in :tao3k/agentic-ai-lab/modules/graph-engine/org-fleet-coordinator
                 make-org-worktree-writeback-proposal)
        (only-in :tao3k/agentic-ai-lab/modules/graph-engine/features/sqlite-turso/adapter
                 durable-trunk-open
                 durable-trunk-close!)
        (only-in :tao3k/agentic-ai-lab/modules/graph-engine/features/sqlite-turso/org-workspace-host
                 open-org-workspace-session
                 org-workspace-host-command
                 org-workspace-host-cli-main)
        (only-in :tao3k/agentic-ai-lab/modules/graph-engine/features/sqlite-turso/objects
                 GraphEngineSqliteTursoExports
                 GraphEngineSqliteTursoContract
                 EnableGraphEngineSqliteTurso))

(export graph-engine-org-fleet-workspace-host-and-cli-test)

(def (parse-json-hash (json-str : :string))
  (parameterize ((current-json-read-options (make-JSONReadOptions object-as-hash: #t)))
    (string->json json-str)))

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

(def real-governance-rules-root
  (path-expand "modules/ai-agentic-context/org-contract/templates/governance-rules"
               (current-directory)))

(def independent-work-org
  (string-append
   ":PROPERTIES:\n"
   ":ID: independent-note-root\n"
   ":CONTRACT_ID: context.governance.rules.v1\n"
   ":CONTRACT_REVISION: 1\n"
   ":PROJECT_ID: agentic-ai-lab\n"
   ":END:\n"
   "#+title: Independent Uncoupled Work Note\n\n"
   "* TODO Standalone Local Verification\n"
   ":PROPERTIES:\n"
   ":ID: gate-independent-local\n"
   ":OBLIGATION_KIND: gate\n"
   ":REQUIRED_EVIDENCE: ev:local-ok\n"
   ":MIN_TRUST_ROLE: observed-fact\n"
   ":DISCLOSURE_FLOOR: 2\n"
   ":END:\n"
   "This work document does not import phased-engineering-governance.org.\n"))

(def (copy-real-governance-workspace! tag)
  (let ((dir (string-append "/tmp/agentic-ai-lab-s7-" tag "-"
                            (number->string (inexact->exact (floor (time->seconds (current-time))))))))
    (delete-tree! dir)
    (ensure-dir! (path-expand "contracts" dir))
    (ensure-dir! (path-expand "work" dir))
    (for-each
     (lambda (rel)
       (write-text-file!
        (path-expand rel dir)
        (read-file-string (path-expand rel real-governance-rules-root))))
     '("contracts/engineering-delivery-contract.org"
       "phased-engineering-governance.org"
       "work/phased-stage-delivery.org"
       "work/phased-stage-delivery.layer.json"))
    (write-text-file! (path-expand "work/independent-note.org" dir) independent-work-org)
    dir))

(def (make-s7-actor task-id worktree)
  (let* ((env (make-capability-envelope
               "s7-owner"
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
                                    kv-prefix-digest: "sha256:s7-prefix")))
    (make-task-actor task-id trunk '(scope/s7)
                     title: task-id worktree: worktree
                     scope-mode: 'project fencing-epoch: 1)))

(def (make-s7-cedar-and-nono)
  (let* ((cedar (make-graph-cedar-handoff "pol/s7" "permit(principal, action, resource);" "trunk-s7"))
         (nono (admit-graph-nono-sandbox has-untrusted-input?: #f has-private-data?: #f)))
    (values cedar nono)))

(def graph-engine-org-fleet-workspace-host-and-cli-test
  (test-suite "Stage 7: Multi-Worktree Fleet Workspace Host, +sqlite-turso Feature & Live CLI"

    (yuanxu-test-case "1. Concurrent fleet-rebase-and-commit merges disjoint worktrees & rejects overlap all-or-nothing"
      (let* ((root (copy-real-governance-workspace! "fleet"))
             (db-path (path-expand "s7-fleet.sqlite" root))
             (journal (durable-trunk-open db-path))
             (coord (make-s7-actor "coord-s7" "wt/coord"))
             (actor-arch (make-s7-actor "task-arch" "wt/arch"))
             (actor-impl (make-s7-actor "task-impl" "wt/impl"))
             (upstream-before (read-file-string (path-expand "phased-engineering-governance.org" root))))
        (let-values (((cedar nono) (make-s7-cedar-and-nono)))
          (dynamic-wind
            void
            (lambda ()
              (let* ((sess0 (open-org-workspace-session root "work/phased-stage-delivery.org"))
                     (doc-dig0 (.ref sess0 'entry-doc-digest))
                     (imp-dig0 (.ref (.ref sess0 'import-graph) 'layer-digest))
                     (prop-arch (make-org-worktree-writeback-proposal
                                 "agent/arch" "task-arch" "wt/arch" 1
                                 "work/phased-stage-delivery.org" doc-dig0
                                 (list (org-edit-upsert-properties
                                        "gate-stage-architecture"
                                        '(("ARCH_REVIEWER" . "reviewer-a"))
                                        #f))
                                 proposer-role: 'observed-fact
                                 base-import-digest: imp-dig0))
                     (prop-impl (make-org-worktree-writeback-proposal
                                 "agent/impl" "task-impl" "wt/impl" 1
                                 "work/phased-stage-delivery.org" doc-dig0
                                 (list (org-edit-upsert-properties
                                        "gate-stage-implementation"
                                        '(("IMPL_VERIFIER" . "verifier-b"))
                                        #f))
                                 proposer-role: 'observed-fact
                                 base-import-digest: imp-dig0))
                     (res-ok (org-workspace-host-command
                              'fleet-rebase-and-commit root "work/phased-stage-delivery.org"
                              journal: journal
                              actor: coord
                              proposals: (list prop-impl prop-arch)
                              live-actors: (list actor-arch actor-impl)
                              cedar-handoff: cedar
                              sandbox-admission: nono
                              proposer-role: 'observed-fact))
                     (json-ok (parse-json-hash (.ref res-ok 'json-output)))
                     (disk-after-ok (read-file-string (path-expand "work/phased-stage-delivery.org" root)))
                     (wal-epoch-after-ok (journal-epoch journal))
                     (wal-head-after-ok (journal-verify! journal))
                     ;; Now submit an OVERLAPPING concurrent batch on the SAME anchor!
                     (sess1 (.ref res-ok 'session))
                     (doc-dig1 (.ref sess1 'entry-doc-digest))
                     (imp-dig1 (.ref (.ref sess1 'import-graph) 'layer-digest))
                     (prop-c1 (make-org-worktree-writeback-proposal
                               "agent/arch" "task-arch" "wt/arch" 1
                               "work/phased-stage-delivery.org" doc-dig1
                               (list (org-edit-upsert-properties
                                      "gate-stage-architecture"
                                      '(("CONFLICT_TAG" . "from-arch"))
                                      #f))
                               proposer-role: 'observed-fact
                               base-import-digest: imp-dig1))
                     (prop-c2 (make-org-worktree-writeback-proposal
                               "agent/impl" "task-impl" "wt/impl" 1
                               "work/phased-stage-delivery.org" doc-dig1
                               (list (org-edit-upsert-properties
                                      "gate-stage-architecture"
                                      '(("CONFLICT_TAG" . "from-impl"))
                                      #f))
                               proposer-role: 'observed-fact
                               base-import-digest: imp-dig1))
                     (res-bad (org-workspace-host-command
                               'fleet-rebase-and-commit root "work/phased-stage-delivery.org"
                               journal: journal
                               actor: coord
                               proposals: (list prop-c1 prop-c2)
                               live-actors: (list actor-arch actor-impl)
                               cedar-handoff: cedar
                               sandbox-admission: nono
                               proposer-role: 'observed-fact))
                     (json-bad (parse-json-hash (.ref res-bad 'json-output))))
                ;; Disjoint concurrent merge succeeded atomically!
                (check (.ref res-ok 'ok?) => #t)
                (check (.ref res-ok 'committed?) => #t)
                (check (.ref res-ok 'changed?) => #t)
                (check (hash-ref json-ok "ok") => #t)
                (check (hash-ref json-ok "action_authorized") => #f)
                (check (length (hash-ref json-ok "applied_actor_ids")) => 2)
                (check (and (string-contains disk-after-ok ":ARCH_REVIEWER: reviewer-a") #t) => #t)
                (check (and (string-contains disk-after-ok ":IMPL_VERIFIER: verifier-b") #t) => #t)
                (check (read-file-string (path-expand "phased-engineering-governance.org" root))
                       => upstream-before)
                (check (length (directory-files (path-expand "work" root))) => 3)

                ;; Overlapping concurrent batch rejected ALL-OR-NOTHING with ZERO WAL or disk change!
                (check (.ref res-bad 'ok?) => #f)
                (check (.ref res-bad 'committed?) => #f)
                (check (.ref res-bad 'changed?) => #f)
                (check (hash-ref json-bad "ok") => #f)
                (check (> (length (hash-ref json-bad "conflicts")) 0) => #t)
                (check (read-file-string (path-expand "work/phased-stage-delivery.org" root))
                       => disk-after-ok)
                (check (journal-epoch journal) => wal-epoch-after-ok)
                (check (journal-verify! journal) => wal-head-after-ok)))
            (lambda ()
              (durable-trunk-close! journal)
              (delete-tree! root))))))

    (yuanxu-test-case "2. Workspace claim/handover commands enforce active lease exclusivity & custody authority"
      (let* ((root (copy-real-governance-workspace! "lease"))
             (db-path (path-expand "s7-lease.sqlite" root))
             (journal (durable-trunk-open db-path))
             (coord (make-s7-actor "coord-lease" "wt/coord")))
        (let-values (((cedar nono) (make-s7-cedar-and-nono)))
          (dynamic-wind
            void
            (lambda ()
              (let* ((claim-ok (org-workspace-host-command
                                'claim root "work/phased-stage-delivery.org"
                                journal: journal actor: coord
                                node-id: "gate-stage-architecture"
                                actor-id: "agent/alpha"
                                worktree: "wt/alpha"
                                lease-epoch: 1 now: 100 ttl: 300
                                cedar-handoff: cedar sandbox-admission: nono))
                     (disk-after-claim (read-file-string (path-expand "work/phased-stage-delivery.org" root)))
                     (head-after-claim (journal-verify! journal))
                     ;; Foreign claim on actively leased anchor -> Fail-Closed!
                     (claim-conflict (org-workspace-host-command
                                      'claim root "work/phased-stage-delivery.org"
                                      journal: journal actor: coord
                                      node-id: "gate-stage-architecture"
                                      actor-id: "agent/beta"
                                      worktree: "wt/beta"
                                      lease-epoch: 2 now: 120 ttl: 300
                                      cedar-handoff: cedar sandbox-admission: nono))
                     (head-after-conflict (journal-verify! journal))
                     ;; Unauthorized non-owner handover -> Fail-Closed!
                     (handover-bad (org-workspace-host-command
                                    'handover root "work/phased-stage-delivery.org"
                                    journal: journal actor: coord
                                    node-id: "gate-stage-architecture"
                                    from-actor-id: "agent/beta"
                                    next-actor-id: "agent/beta"
                                    worktree: "wt/beta"
                                    lease-epoch: 2 now: 130 ttl: 300
                                    proposer-role: 'observed-fact
                                    cedar-handoff: cedar sandbox-admission: nono))
                     (head-after-bad-handover (journal-verify! journal))
                     ;; Legitimate owner custody transfer alpha -> beta -> Admitted!
                     (handover-ok (org-workspace-host-command
                                   'handover root "work/phased-stage-delivery.org"
                                   journal: journal actor: coord
                                   node-id: "gate-stage-architecture"
                                   from-actor-id: "agent/alpha"
                                   next-actor-id: "agent/beta"
                                   worktree: "wt/beta"
                                   lease-epoch: 2
                                   custody-oid: "custody:s7-handoff"
                                   now: 140 ttl: 300
                                   cedar-handoff: cedar sandbox-admission: nono))
                     (head-after-handover (journal-verify! journal))
                     (disk-after-handover (read-file-string (path-expand "work/phased-stage-delivery.org" root))))
                (check (.ref claim-ok 'ok?) => #t)
                (check (and (string-contains disk-after-claim ":OWNER_ACTOR: agent/alpha") #t) => #t)
                (check (and (string-contains disk-after-claim ":CLAIM_STATE: claimed-active") #t) => #t)

                (check (.ref claim-conflict 'ok?) => #f)
                (check (.ref claim-conflict 'reason) => 'anchor-lease-conflict)
                (check head-after-conflict => head-after-claim)

                (check (.ref handover-bad 'ok?) => #f)
                (check (.ref handover-bad 'reason) => 'unauthorized-lease-handover)
                ;; Neither rejected op touched disk or WAL hash chain!
                (check head-after-bad-handover => head-after-claim)

                (check (.ref handover-ok 'ok?) => #t)
                (check (not (equal? head-after-handover head-after-claim)) => #t)
                (check (and (string-contains disk-after-handover ":OWNER_ACTOR: agent/beta") #t) => #t)
                (check (and (string-contains disk-after-handover ":CUSTODY_OID: custody:s7-handoff") #t) => #t)))
            (lambda ()
              (durable-trunk-close! journal)
              (delete-tree! root))))))

    (yuanxu-test-case "3. sweep-upstream-invalidation selectively flags dependent entries and preserves independent work"
      (let ((root (copy-real-governance-workspace! "sweep")))
        (dynamic-wind
          void
          (lambda ()
            (let* ((res (org-workspace-host-command
                         'sweep-upstream-invalidation root "work/phased-stage-delivery.org"
                         entry-paths: '("work/phased-stage-delivery.org" "work/independent-note.org")
                         updated-paths: '("phased-engineering-governance.org")))
                   (parsed (parse-json-hash (.ref res 'json-output)))
                   (inv (hash-ref parsed "invalidated_entries"))
                   (unaff (hash-ref parsed "unaffected_entries"))
                   (evs (hash-ref parsed "bitemporal_events")))
              (check (.ref res 'ok?) => #t)
              (check (hash-ref parsed "ok") => #t)
              (check (hash-ref parsed "action_authorized") => #f)
              (check inv => '("work/phased-stage-delivery.org"))
              (check unaff => '("work/independent-note.org"))
              (check (length evs) => 1)
              (check (hash-ref (car evs) "event_kind") => "defeater-discovered")))
          (lambda ()
            (delete-tree! root)))))

    (yuanxu-test-case "4. Yuanxu optional +sqlite-turso Feature exports full Stage 5-7 Org Workspace Host surface"
      (let ((refined (EnableGraphEngineSqliteTurso (.o (core := 'pure)))))
        (check ((.ref GraphEngineSqliteTursoContract '.element?) refined) => #t)
        (let ((ex (.ref refined 'sqlite-turso)))
          (check (eq? ex GraphEngineSqliteTursoExports) => #t)
          (check (procedure? (.ref ex 'recover-org-writeback)) => #t)
          (check (procedure? (.ref ex 'open-org-workspace-session)) => #t)
          (check (procedure? (.ref ex 'commit-org-workspace-session-writeback!)) => #t)
          (check (procedure? (.ref ex 'commit-org-workspace-fleet-proposals!)) => #t)
          (check (procedure? (.ref ex 'claim-org-workspace-anchor!)) => #t)
          (check (procedure? (.ref ex 'handover-org-workspace-anchor!)) => #t)
          (check (procedure? (.ref ex 'sweep-org-workspace-upstream-invalidation)) => #t)
          (check (procedure? (.ref ex 'recover-org-workspace-session!)) => #t)
          (check (procedure? (.ref ex 'org-workspace-host-command)) => #t)
          (check (procedure? (.ref ex 'org-workspace-host-cli-main)) => #t))))

    (yuanxu-test-case "5. org-workspace-host-cli-main returns exit 0 + canonical JSON on valid inspect/sweep & exit 2 Fail-Closed on escape"
      (let* ((rc-ok #f)
             (out-ok
              (with-output-to-string
                (lambda ()
                  (set! rc-ok
                    (org-workspace-host-cli-main
                     "inspect"
                     real-governance-rules-root
                     "work/phased-stage-delivery.org"
                     "phased-delivery,formal-verification"
                     "gate-stage-architecture")))))
             (json-ok (parse-json-hash out-ok))
             (rc-escape #f)
             (out-escape
              (with-output-to-string
                (lambda ()
                  (set! rc-escape
                    (org-workspace-host-cli-main
                     "inspect"
                     real-governance-rules-root
                     "../escape.org")))))
             (json-escape (parse-json-hash out-escape))
             (rc-bad #f)
             (out-bad
              (with-output-to-string
                (lambda ()
                  (set! rc-bad
                    (org-workspace-host-cli-main "unknown-subcommand")))))
             (json-bad (parse-json-hash out-bad)))
        (check rc-ok => 0)
        (check (hash-ref json-ok "entry-path") => "work/phased-stage-delivery.org")
        (check (length (hash-ref json-ok "ordered-paths")) => 3)
        (check (length (hash-ref json-ok "unsatisfied-obligation-ids")) => 8)
        (check (hash-ref json-ok "action-authorized?") => #f)

        (check rc-escape => 2)
        (check (hash-ref json-escape "ok") => #f)
        (check (hash-ref json-escape "action_authorized") => #f)

        (check rc-bad => 2)
        (check (hash-ref json-bad "ok") => #f)))))
