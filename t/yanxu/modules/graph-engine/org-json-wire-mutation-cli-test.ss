;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Stage 8 Scheme Verification Suite:
;;; Fail-Closed JSON Decoders & Full-Lifecycle CLI Mutation Subcommands
;;; (`project-and-commit`, `apply-edits`, `claim`, `handover`, `fleet-rebase`)
;;; (`t/yanxu/modules/graph-engine/org-json-wire-mutation-cli-test.ss`).

(import :std/test
        (only-in :std/encoding/json
                 json->string
                 string->json
                 make-JSONReadOptions
                 current-json-read-options)
        (only-in :std/misc/ports read-file-string)
        (only-in :std/string/misc string-contains)
        (only-in :tao3k/yuanxu/observability/testing-case yuanxu-test-case)
        (only-in :tao3k/agentic-ai-lab/modules/graph-engine/features/sqlite-turso/org-workspace-host
                 make-org-workspace-session-cache
                 org-workspace-session-cache-stats
                 decode-json-trust-role
                 decode-json-evidence-fact
                 decode-json-org-edit-op
                 org-workspace-host-handle-json-request
                 org-workspace-host-cli-main))

(export graph-engine-org-json-wire-mutation-cli-test)

(def (rejected? thunk)
  (with-catch (lambda (_) #t) (lambda () (thunk) #f)))

(def (parse-json-hash (json-str : :string))
  (parameterize ((current-json-read-options (make-JSONReadOptions object-as-hash: #t)))
    (string->json json-str)))

(def (write-text-file! path content)
  (call-with-output-file path (lambda (p) (display content p))))

(def (write-json-file! path obj)
  (write-text-file! path (json->string obj)))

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

(def (copy-s8-workspace! tag)
  (let ((dir (string-append "/tmp/agentic-ai-lab-s8-" tag "-"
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
       "work/phased-stage-delivery.org"))
    dir))

(def (run-cli . args)
  (let* ((rc #f)
         (out (with-output-to-string
                (lambda ()
                  (set! rc (apply org-workspace-host-cli-main args))))))
    (values rc (parse-json-hash out))))

(def graph-engine-org-json-wire-mutation-cli-test
  (test-suite "Stage 8: Fail-Closed JSON Decoders & Full-Lifecycle CLI Mutations"

    (yuanxu-test-case "1. Fail-Closed JSON decoders reject unknown roles, unknown ops & malformed fields"
      (check (decode-json-trust-role "model-proposal") => 'model-proposal)
      (check (decode-json-trust-role "observed-fact") => 'observed-fact)
      (check (decode-json-trust-role "user-intent") => 'user-intent)
      (check (rejected? (lambda () (decode-json-trust-role "superuser"))) => #t)
      (check (rejected? (lambda () (decode-json-trust-role ""))) => #t)
      (check (rejected? (lambda () (decode-json-trust-role #f))) => #t)

      (check (rejected?
              (lambda ()
                (decode-json-org-edit-op
                 (list->hash-table '(("op" . "raw-eval") ("target_id" . "x"))))))
             => #t)
      (check (rejected?
              (lambda ()
                (decode-json-org-edit-op
                 (list->hash-table '(("op" . "delete-properties")
                                     ("target_id" . "gate-stage-architecture")
                                     ("keys" . ()))))))
             => #t)
      (check (rejected?
              (lambda ()
                (decode-json-evidence-fact
                 (list->hash-table '(("evidence_id" . "ev:x")
                                     ("origin_tier" . "observed-fact")
                                     ("endorsed" . "yes"))))))
             => #t))

    (yuanxu-test-case "2. CLI project-and-commit and apply-edits enforce Slice 63 DONE gate & JSON decode Fail-Closed"
      (let* ((root (copy-s8-workspace! "edits"))
             (db (path-expand "s8-edits.sqlite" root))
             (req-proj (path-expand "req-proj.json" root))
             (req-bad-done (path-expand "req-bad-done.json" root))
             (req-bad-op (path-expand "req-bad-op.json" root))
             (req-good-edit (path-expand "req-good-edit.json" root))
             (eng-ev
              (map (lambda (eid)
                     (list->hash-table
                      (list (cons "evidence_id" eid)
                            (cons "payload" "verified")
                            (cons "origin_tier" "observed-fact")
                            (cons "endorsed" #t))))
                   '("ev:root-audit-receipt"
                     "ev:arch-leverage-review"
                     "ev:adversarial-negative-controls"
                     "ev:anti-defensive-audit"
                     "ev:zero-hardcode-check"
                     "ev:native-typed-gerbil-check"
                     "ev:no-reinvented-lib-check"
                     "ev:lean-axiom-audit-ok"
                     "ev:scheme-regression-ok"
                     "ev:stage-arch-design-ok"
                     "ev:stage-impl-verified"))))
        (dynamic-wind
          void
          (lambda ()
            ;; 2a. Valid project-and-commit -> exit 0, marks arch/impl DONE, leaves human gate TODO
            (write-json-file!
             req-proj
             (list->hash-table
              (list (cons "proposer_role" "observed-fact")
                    (cons "cut" 1)
                    (cons "evidence" eng-ev))))
            (let-values (((rc1 j1) (run-cli "project-and-commit" root "work/phased-stage-delivery.org" db req-proj)))
              (check rc1 => 0)
              (check (hash-ref j1 "ok") => #t)
              (check (hash-ref j1 "changed") => #t)
              (check (hash-ref j1 "action_authorized") => #f)
              (check (length (hash-ref j1 "discharged_obligation_ids")) => 6))

            (let ((disk-after-proj (read-file-string (path-expand "work/phased-stage-delivery.org" root))))
              (check (and (string-contains disk-after-proj "* DONE Stage Architecture & Leverage Approval") #t) => #t)
              (check (and (string-contains disk-after-proj "* TODO Stage Ship & GitHub Push Approval") #t) => #t)

              ;; 2b. Premature DONE on user-intent gate via apply-edits -> exit 2 Fail-Closed, disk unchanged!
              (write-json-file!
               req-bad-done
               (list->hash-table
                (list (cons "proposer_role" "observed-fact")
                      (cons "evidence" eng-ev)
                      (cons "edit_ops"
                            (list (list->hash-table
                                   '(("op" . "set-todo")
                                     ("target_id" . "gate-stage-ship-approval")
                                     ("keyword" . "DONE"))))))))
              (let-values (((rc2 j2) (run-cli "apply-edits" root "work/phased-stage-delivery.org" db req-bad-done)))
                (check rc2 => 2)
                (check (hash-ref j2 "ok") => #f)
                (check (hash-ref j2 "reason") => "premature-done-transition-blocked")
                (check (read-file-string (path-expand "work/phased-stage-delivery.org" root)) => disk-after-proj))

              ;; 2c. Unknown edit op in batch -> exit 2 Fail-Closed BEFORE touching disk!
              (write-json-file!
               req-bad-op
               (list->hash-table
                (list (cons "proposer_role" "observed-fact")
                      (cons "edit_ops"
                            (list (list->hash-table
                                   '(("op" . "upsert-properties")
                                     ("target_id" . "gate-stage-architecture")
                                     ("properties" . (("SAFE_KEY" . "v1")))))
                                  (list->hash-table
                                   '(("op" . "raw-shell-exec")
                                     ("target_id" . "gate-stage-architecture"))))))))
              (let-values (((rc3 j3) (run-cli "apply-edits" root "work/phased-stage-delivery.org" db req-bad-op)))
                (check rc3 => 2)
                (check (hash-ref j3 "ok") => #f)
                (check (read-file-string (path-expand "work/phased-stage-delivery.org" root)) => disk-after-proj))

              ;; 2d. Valid apply-edits upsert-properties -> exit 0, persisted to disk!
              (write-json-file!
               req-good-edit
               (list->hash-table
                (list (cons "proposer_role" "observed-fact")
                      (cons "edit_ops"
                            (list (list->hash-table
                                   (list (cons "op" "upsert-properties")
                                         (cons "target_id" "gate-stage-architecture")
                                         (cons "properties"
                                               (list->hash-table '(("CLI_AUDIT_TAG" . "s8-verified")))))))))))
              (let-values (((rc4 j4) (run-cli "apply-edits" root "work/phased-stage-delivery.org" db req-good-edit)))
                (check rc4 => 0)
                (check (hash-ref j4 "ok") => #t)
                (check (hash-ref j4 "changed") => #t)
                (check (and (string-contains
                             (read-file-string (path-expand "work/phased-stage-delivery.org" root))
                             ":CLI_AUDIT_TAG: s8-verified")
                            #t)
                       => #t))))
          (lambda ()
            (delete-tree! root)))))

    (yuanxu-test-case "3. CLI claim, handover & fleet-rebase enforce leases and all-or-nothing conflict rejection"
      (let* ((root (copy-s8-workspace! "fleetcli"))
             (db (path-expand "s8-fleet.sqlite" root))
             (req-claim1 (path-expand "req-claim1.json" root))
             (req-claim2 (path-expand "req-claim2.json" root))
             (req-handover (path-expand "req-handover.json" root))
             (req-fleet-ok (path-expand "req-fleet-ok.json" root))
             (req-fleet-bad (path-expand "req-fleet-bad.json" root)))
        (dynamic-wind
          void
          (lambda ()
            ;; 3a. Claim -> foreign claim rejected (exit 2) -> authorized handover (exit 0)
            (write-json-file!
             req-claim1
             (list->hash-table
              '(("node_id" . "gate-stage-architecture")
                ("actor_id" . "agent/alpha")
                ("worktree" . "wt/alpha")
                ("lease_epoch" . 1)
                ("now" . 100)
                ("ttl" . 300))))
            (let-values (((rc1 j1) (run-cli "claim" root "work/phased-stage-delivery.org" db req-claim1)))
              (check rc1 => 0)
              (check (hash-ref j1 "ok") => #t))

            (write-json-file!
             req-claim2
             (list->hash-table
              '(("node_id" . "gate-stage-architecture")
                ("actor_id" . "agent/beta")
                ("worktree" . "wt/beta")
                ("lease_epoch" . 2)
                ("now" . 110)
                ("ttl" . 300))))
            (let-values (((rc2 j2) (run-cli "claim" root "work/phased-stage-delivery.org" db req-claim2)))
              (check rc2 => 2)
              (check (hash-ref j2 "ok") => #f)
              (check (hash-ref j2 "reason") => "anchor-lease-conflict"))

            (write-json-file!
             req-handover
             (list->hash-table
              '(("node_id" . "gate-stage-architecture")
                ("from_actor_id" . "agent/alpha")
                ("next_actor_id" . "agent/beta")
                ("worktree" . "wt/beta")
                ("lease_epoch" . 2)
                ("custody_oid" . "custody:s8-cli")
                ("now" . 120)
                ("ttl" . 300))))
            (let-values (((rc3 j3) (run-cli "handover" root "work/phased-stage-delivery.org" db req-handover)))
              (check rc3 => 0)
              (check (hash-ref j3 "ok") => #t))

            ;; 3b. Inspect live digests -> fleet-rebase disjoint merge -> exit 0!
            (let-values (((rc-i ji) (run-cli "inspect" root "work/phased-stage-delivery.org")))
              (check rc-i => 0)
              (let ((doc-dig (hash-ref ji "entry-doc-digest"))
                    (imp-dig (hash-ref ji "import-digest")))
                (write-json-file!
                 req-fleet-ok
                 (list->hash-table
                  (list (cons "now" 130)
                        (cons "proposals"
                              (list (list->hash-table
                                     (list (cons "actor_id" "agent/beta")
                                           (cons "task_id" "t-arch")
                                           (cons "worktree" "wt/beta")
                                           (cons "base_doc_digest" doc-dig)
                                           (cons "base_import_digest" imp-dig)
                                           (cons "edit_ops"
                                                 (list (list->hash-table
                                                        (list (cons "op" "upsert-properties")
                                                              (cons "target_id" "gate-stage-architecture")
                                                              (cons "properties" (list->hash-table '(("F_A" . "ok-a"))))))))))
                                    (list->hash-table
                                     (list (cons "actor_id" "agent/gamma")
                                           (cons "task_id" "t-impl")
                                           (cons "worktree" "wt/gamma")
                                           (cons "base_doc_digest" doc-dig)
                                           (cons "base_import_digest" imp-dig)
                                           (cons "edit_ops"
                                                 (list (list->hash-table
                                                        (list (cons "op" "upsert-properties")
                                                              (cons "target_id" "gate-stage-implementation")
                                                              (cons "properties" (list->hash-table '(("F_B" . "ok-b"))))))))))))))))
                (let-values (((rc4 j4) (run-cli "fleet-rebase" root "work/phased-stage-delivery.org" db req-fleet-ok)))
                  (check rc4 => 0)
                  (check (hash-ref j4 "ok") => #t)
                  (check (length (hash-ref j4 "applied_actor_ids")) => 2)
                  (let ((disk-ok (read-file-string (path-expand "work/phased-stage-delivery.org" root))))
                    (check (and (string-contains disk-ok ":F_A: ok-a") #t) => #t)
                    (check (and (string-contains disk-ok ":F_B: ok-b") #t) => #t)

                    ;; 3c. Overlapping fleet-rebase -> exit 2 all-or-nothing, disk unchanged!
                    (let-values (((rc-i2 ji2) (run-cli "inspect" root "work/phased-stage-delivery.org")))
                      (check rc-i2 => 0)
                      (write-json-file!
                       req-fleet-bad
                       (list->hash-table
                        (list (cons "now" 140)
                              (cons "proposals"
                                    (list (list->hash-table
                                           (list (cons "actor_id" "agent/gamma")
                                                 (cons "task_id" "t-c1")
                                                 (cons "worktree" "wt/g1")
                                                 (cons "base_doc_digest" (hash-ref ji2 "entry-doc-digest"))
                                                 (cons "base_import_digest" (hash-ref ji2 "import-digest"))
                                                 (cons "edit_ops"
                                                       (list (list->hash-table
                                                              (list (cons "op" "upsert-properties")
                                                                    (cons "target_id" "gate-stage-implementation")
                                                                    (cons "properties" (list->hash-table '(("COLLIDE" . "1"))))))))))
                                          (list->hash-table
                                           (list (cons "actor_id" "agent/delta")
                                                 (cons "task_id" "t-c2")
                                                 (cons "worktree" "wt/d2")
                                                 (cons "base_doc_digest" (hash-ref ji2 "entry-doc-digest"))
                                                 (cons "base_import_digest" (hash-ref ji2 "import-digest"))
                                                 (cons "edit_ops"
                                                       (list (list->hash-table
                                                              (list (cons "op" "upsert-properties")
                                                                    (cons "target_id" "gate-stage-implementation")
                                                                    (cons "properties" (list->hash-table '(("COLLIDE" . "2"))))))))))))))))
                      (let-values (((rc5 j5) (run-cli "fleet-rebase" root "work/phased-stage-delivery.org" db req-fleet-bad)))
                        (check rc5 => 2)
                        (check (hash-ref j5 "ok") => #f)
                        (check (> (length (hash-ref j5 "conflicts")) 0) => #t)
                        (check (read-file-string (path-expand "work/phased-stage-delivery.org" root)) => disk-ok))))))
          (lambda ()
            (delete-tree! root)))))

    (yuanxu-test-case "4. serve-stdio JSON-Lines handler preserves request-ID correlation, fault isolation & graceful shutdown"
      (let-values (((stop-ping raw-ping)
                    (org-workspace-host-handle-json-request
                     "{\"id\":\"r-1\",\"command\":\"ping\"}")))
        (let ((j-ping (parse-json-hash raw-ping)))
          (check stop-ping => #f)
          (check (hash-ref j-ping "id") => "r-1")
          (check (hash-ref j-ping "exit_code") => 0)
          (check (hash-ref j-ping "ok") => #t)
          (check (hash-ref j-ping "action_authorized") => #f)
          (check (hash-ref (hash-ref j-ping "result") "ready") => #t)))

      ;; Malformed JSON line fails closed with exit_code=2 without stopping the host!
      (let-values (((stop-bad raw-bad)
                    (org-workspace-host-handle-json-request "{broken-json")))
        (let ((j-bad (parse-json-hash raw-bad)))
          (check stop-bad => #f)
          (check (hash-ref j-bad "exit_code") => 2)
          (check (hash-ref j-bad "ok") => #f)
          (check (hash-ref j-bad "action_authorized") => #f)))

      ;; Subsequent valid inspect request succeeds cleanly after malformed line!
      (let-values (((stop-insp raw-insp)
                    (org-workspace-host-handle-json-request
                     (json->string
                      (list->hash-table
                       (list (cons "id" "r-2")
                             (cons "command" "inspect")
                             (cons "workspace_root" real-governance-rules-root)
                             (cons "entry_path" "work/phased-stage-delivery.org")
                             (cons "case_signals" '("phased-delivery"))))))))
        (let ((j-insp (parse-json-hash raw-insp)))
          (check stop-insp => #f)
          (check (hash-ref j-insp "id") => "r-2")
          (check (hash-ref j-insp "exit_code") => 0)
          (check (hash-ref j-insp "ok") => #t)
          (check (hash-ref (hash-ref j-insp "result") "entry-path") => "work/phased-stage-delivery.org")
          (check (length (hash-ref (hash-ref j-insp "result") "ordered-paths")) => 3)))

      ;; Graceful shutdown returns stop? = #t
      (let-values (((stop-bye raw-bye)
                    (org-workspace-host-handle-json-request
                     "{\"id\":\"r-3\",\"command\":\"shutdown\"}")))
        (let ((j-bye (parse-json-hash raw-bye)))
          (check stop-bye => #t)
          (check (hash-ref j-bye "id") => "r-3")
          (check (hash-ref j-bye "exit_code") => 0)
          (check (hash-ref j-bye "ok") => #t))))

    (yuanxu-test-case "5. Stage 10 multi-workspace verified session cache, external disk-drift invalidation & unit memo"
      (let* ((ws-a (copy-s8-workspace! "cache-a"))
             (ws-b (copy-s8-workspace! "cache-b"))
             (db-a (path-expand "s10-a.sqlite" ws-a))
             (cache (make-org-workspace-session-cache))
             (rpc (lambda (req-tbl)
                    (let-values (((stop? raw)
                                  (org-workspace-host-handle-json-request
                                   (json->string req-tbl)
                                   session-cache: cache)))
                      (values stop? (parse-json-hash raw))))))
        (dynamic-wind
          void
          (lambda ()
            ;; 5a. Cold inspect on ws-a, then warm Tier-1 hit on ws-a, then Tier-2 hit on new signals!
            (let-values (((_s1 f1) (rpc (list->hash-table
                                         (list (cons "id" "c-1") (cons "command" "inspect")
                                               (cons "workspace_root" ws-a)
                                               (cons "entry_path" "work/phased-stage-delivery.org")))))
                         ((_s2 f2) (rpc (list->hash-table
                                         (list (cons "id" "c-2") (cons "command" "inspect")
                                               (cons "workspace_root" ws-a)
                                               (cons "entry_path" "work/phased-stage-delivery.org")))))
                         ((_s3 f3) (rpc (list->hash-table
                                         (list (cons "id" "c-3") (cons "command" "inspect")
                                               (cons "workspace_root" ws-a)
                                               (cons "entry_path" "work/phased-stage-delivery.org")
                                               (cons "case_signals" '("formal-verification")))))))
              (check (hash-ref f1 "ok") => #t)
              (check (hash-ref f2 "ok") => #t)
              (check (hash-ref f3 "ok") => #t)
              (check (hash-ref (hash-ref f2 "result") "entry-doc-digest")
                     => (hash-ref (hash-ref f1 "result") "entry-doc-digest"))
              (let-values (((_st fst) (rpc (list->hash-table '(("id" . "st-1") ("command" . "cache-stats"))))))
                (let ((st (hash-ref fst "result")))
                  (check (hash-ref st "ok") => #t)
                  (check (hash-ref st "action_authorized") => #f)
                  (check (>= (hash-ref st "session_hits") 1) => #t)
                  (check (>= (hash-ref st "compiled_hits") 1) => #t)))

              ;; 5b. Mutate ONE headline on ws-a via claim -> unit contract memo hits on untouched subtrees/root-header!
              (let* ((st-pre (org-workspace-session-cache-stats cache))
                     (unit-hits-pre (hash-ref st-pre "unit_memo_hits")))
                (let-values (((_sc fc) (rpc (list->hash-table
                                             (list (cons "id" "cl-1") (cons "command" "claim")
                                                   (cons "workspace_root" ws-a)
                                                   (cons "entry_path" "work/phased-stage-delivery.org")
                                                   (cons "journal_db" db-a)
                                                   (cons "node_id" "gate-stage-architecture")
                                                   (cons "actor_id" "agent/s10")
                                                   (cons "now" 10) (cons "ttl" 300))))))
                  (check (hash-ref fc "ok") => #t)
                  (let ((st-post (org-workspace-session-cache-stats cache)))
                    (check (> (hash-ref st-post "unit_memo_hits") unit-hits-pre) => #t))))

              ;; 5c. Populate ws-b in the same multiplexed daemon cache
              (let-values (((_sb1 fb1) (rpc (list->hash-table
                                             (list (cons "id" "b-1") (cons "command" "inspect")
                                                   (cons "workspace_root" ws-b)
                                                   (cons "entry_path" "work/phased-stage-delivery.org")))))
                           ((_sb2 fb2) (rpc (list->hash-table
                                             (list (cons "id" "b-2") (cons "command" "inspect")
                                                   (cons "workspace_root" ws-b)
                                                   (cons "entry_path" "work/phased-stage-delivery.org"))))))
                (check (hash-ref fb1 "ok") => #t)
                (check (hash-ref fb2 "ok") => #t)

                ;; 5d. External out-of-band disk edit on ws-a forces cache miss on ws-a while ws-b stays cached!
                (let* ((a-file (path-expand "work/phased-stage-delivery.org" ws-a))
                       (orig-a (read-file-string a-file)))
                  (let-values (((_sa0 fa0) (rpc (list->hash-table
                                                 (list (cons "id" "a-0") (cons "command" "inspect")
                                                       (cons "workspace_root" ws-a)
                                                       (cons "entry_path" "work/phased-stage-delivery.org"))))))
                    (let ((dig-before (hash-ref (hash-ref fa0 "result") "entry-doc-digest"))
                          (ev-before (hash-ref (org-workspace-session-cache-stats cache) "evictions"))
                          (hits-before (hash-ref (org-workspace-session-cache-stats cache) "session_hits")))
                      (write-text-file! a-file (string-append orig-a "\n# external-oob-edit\n"))
                      (let-values (((_sa1 fa1) (rpc (list->hash-table
                                                     (list (cons "id" "a-1") (cons "command" "inspect")
                                                           (cons "workspace_root" ws-a)
                                                           (cons "entry_path" "work/phased-stage-delivery.org")))))
                                   ((_sb3 fb3) (rpc (list->hash-table
                                                     (list (cons "id" "b-3") (cons "command" "inspect")
                                                           (cons "workspace_root" ws-b)
                                                           (cons "entry_path" "work/phased-stage-delivery.org"))))))
                        (check (hash-ref fa1 "ok") => #t)
                        (check (not (equal? (hash-ref (hash-ref fa1 "result") "entry-doc-digest") dig-before)) => #t)
                        (check (> (hash-ref (org-workspace-session-cache-stats cache) "evictions") ev-before) => #t)
                        ;; ws-b hit Tier-1 cleanly despite ws-a drift!
                        (check (hash-ref fb3 "ok") => #t)
                        (check (> (hash-ref (org-workspace-session-cache-stats cache) "session_hits") hits-before) => #t)

                        ;; 5e. Selective evict-cache on ws-a leaves ws-b untouched!
                        (let ((hits-before-ev (hash-ref (org-workspace-session-cache-stats cache) "session_hits")))
                          (let-values (((_sev fev) (rpc (list->hash-table
                                                         (list (cons "id" "ev-a") (cons "command" "evict-cache")
                                                               (cons "workspace_root" ws-a)))))
                                       ((_sb4 fb4) (rpc (list->hash-table
                                                         (list (cons "id" "b-4") (cons "command" "inspect")
                                                               (cons "workspace_root" ws-b)
                                                               (cons "entry_path" "work/phased-stage-delivery.org"))))))
                            (check (hash-ref fev "ok") => #t)
                            (check (> (hash-ref (hash-ref fev "result") "evicted") 0) => #t)
                            (check (hash-ref fb4 "ok") => #t)
                            (check (> (hash-ref (org-workspace-session-cache-stats cache) "session_hits") hits-before-ev) => #t))))))))))
          (lambda ()
            (delete-tree! ws-a)
            (delete-tree! ws-b)))))

    (yuanxu-test-case "6. Stage 11 Frontier Progressive Disclosure, Omission Receipt, Autonomous Facets & Closed-Loop Drill-Down RPC"
      (let* ((cache (make-org-workspace-session-cache))
             (rpc (lambda (req-tbl)
                    (let-values (((stop? raw)
                                  (org-workspace-host-handle-json-request
                                   (json->string req-tbl)
                                   session-cache: cache)))
                      (values stop? (parse-json-hash raw))))))
        ;; 6a. Turn 1 inspect with ZERO manual case_signals -> ONLY gate-root-audit active frontier,
        ;; autonomous root-audit-facet, Omission Receipt, and real UTF-8 byte savings!
        (let-values (((_s1 f1) (rpc (list->hash-table
                                     (list (cons "id" "s11-1")
                                           (cons "command" "inspect")
                                           (cons "workspace_root" real-governance-rules-root)
                                           (cons "entry_path" "work/phased-stage-delivery.org"))))))
          (check (hash-ref f1 "ok") => #t)
          (let* ((r1 (hash-ref f1 "result"))
                 (active1 (hash-ref r1 "active-frontier-obligation-ids"))
                 (horizon1 (hash-ref r1 "horizon-blocked-obligation-ids"))
                 (facets1 (hash-ref r1 "triggered-facets"))
                 (omits1 (hash-ref r1 "omission-receipt"))
                 (comp1 (hash-ref r1 "compression-metrics"))
                 (z1 (hash-ref r1 "zone1-prefix-digest"))
                 (org1 (hash-ref r1 "rendered-progressive-org")))
            (check active1 => '("gate-root-audit"))
            (check (length horizon1) => 7)
            (check (and (member "root-audit-facet" facets1) #t) => #t)
            (check (member "formal-leverage-facet" facets1) => #f)
            (check (> (length omits1) 5) => #t)
            (check (> (hash-ref comp1 "raw_org_bytes") (hash-ref comp1 "disclosed_slice_bytes")) => #t)
            (check (>= (hash-ref comp1 "compression_ratio_pct") 50) => #t)
            (check (and (string? z1) (> (string-length z1) 16)) => #t)
            (check (not (string-contains org1 "Are we touching the semantic owner")) => #t)

            ;; 6b. Closed-loop L3 drill-down on gate-root-audit unfolds Orgize THINKING while keeping zone1-prefix-digest identical!
            (let-values (((_s2 f2) (rpc (list->hash-table
                                         (list (cons "id" "s11-2")
                                               (cons "command" "inspect")
                                               (cons "workspace_root" real-governance-rules-root)
                                               (cons "entry_path" "work/phased-stage-delivery.org")
                                               (cons "drill_downs" (list->hash-table '(("gate-root-audit" . 3)))))))))
              (check (hash-ref f2 "ok") => #t)
              (let* ((r2 (hash-ref f2 "result"))
                     (org2 (hash-ref r2 "rendered-progressive-org"))
                     (omit-ids2 (map (lambda (e) (hash-ref e "property_id")) (hash-ref r2 "omission-receipt"))))
                (check (hash-ref r2 "zone1-prefix-digest") => z1)
                (check (and (string-contains org2 "Are we touching the semantic owner") #t) => #t)
                (check (member "gate-root-audit" omit-ids2) => #f)))

            ;; 6c. Turn 2 inspect with root-audit evidence collapses gate-root-audit to L0 and advances frontier!
            (let-values (((_s3 f3) (rpc (list->hash-table
                                         (list (cons "id" "s11-3")
                                               (cons "command" "inspect")
                                               (cons "workspace_root" real-governance-rules-root)
                                               (cons "entry_path" "work/phased-stage-delivery.org")
                                               (cons "evidence"
                                                     (list (list->hash-table '(("evidence_id" . "ev:root-audit-receipt") ("origin_tier" . "observed-fact")))
                                                           (list->hash-table '(("evidence_id" . "ev:arch-leverage-review") ("origin_tier" . "observed-fact"))))))))))
              (check (hash-ref f3 "ok") => #t)
              (let* ((r3 (hash-ref f3 "result"))
                     (active3 (hash-ref r3 "active-frontier-obligation-ids"))
                     (facets3 (hash-ref r3 "triggered-facets")))
                (check (hash-ref r3 "zone1-prefix-digest") => z1)
                (check (hash-ref r3 "discharged-obligation-ids") => '("gate-root-audit"))
                (check (and (member "gate-adversarial-anti-defensive" active3) #t) => #t)
                (check (and (member "gate-native-clean-impl" active3) #t) => #t)
                (check (and (member "anti-defensive-ai-facet" facets3) #t) => #t)
                (check (member "formal-leverage-facet" facets3) => #f)))

            ;; 6d. Negative control: invalid drill_downs depth fails closed (exit_code=2, ok=#f)!
            (let-values (((stop-bad fbad) (rpc (list->hash-table
                                                (list (cons "id" "s11-bad")
                                                      (cons "command" "inspect")
                                                      (cons "workspace_root" real-governance-rules-root)
                                                      (cons "entry_path" "work/phased-stage-delivery.org")
                                                      (cons "drill_downs" (list->hash-table '(("gate-root-audit" . 9)))))))))
              (check stop-bad => #f)
              (check (hash-ref fbad "exit_code") => 2)
              (check (hash-ref fbad "ok") => #f)
              (check (hash-ref fbad "action_authorized") => #f))))))

    (yuanxu-test-case "7. Stage 12 Durable Attested Discharge Persistence, Actor-Scoped Views & Budget Shedding RPC"
      (let* ((ws (copy-s8-workspace! "stage12-rpc"))
             (db (path-expand "s12.sqlite" ws))
             (entry "phased-engineering-governance.org")
             (cache (make-org-workspace-session-cache))
             (rpc (lambda (req-tbl)
                    (let-values (((stop? raw)
                                  (org-workspace-host-handle-json-request
                                   (json->string req-tbl)
                                   session-cache: cache)))
                      (values stop? (parse-json-hash raw))))))
        (dynamic-wind
          void
          (lambda ()
            ;; 7a. Turn 1 `project-and-commit` discharges `gate-root-audit` onto disk with `:DISCHARGE_RECEIPT:`
            (let-values (((_sp fp)
                          (rpc (list->hash-table
                                (list (cons "id" "s12-p1")
                                      (cons "command" "project-and-commit")
                                      (cons "workspace_root" ws)
                                      (cons "entry_path" entry)
                                      (cons "journal_db" db)
                                      (cons "evidence"
                                            (list (list->hash-table '(("evidence_id" . "ev:root-audit-receipt") ("origin_tier" . "observed-fact")))
                                                  (list->hash-table '(("evidence_id" . "ev:arch-leverage-review") ("origin_tier" . "observed-fact"))))))))))
              (check (hash-ref fp "ok") => #t)
              (check (hash-ref (hash-ref fp "result") "changed") => #t))

            ;; 7b. Turn 2 fresh `inspect` with ZERO evidence -> persisted receipt advances frontier automatically!
            (let-values (((_si fi)
                          (rpc (list->hash-table
                                (list (cons "id" "s12-i2")
                                      (cons "command" "inspect")
                                      (cons "workspace_root" ws)
                                      (cons "entry_path" entry))))))
              (check (hash-ref fi "ok") => #t)
              (let ((ri (hash-ref fi "result")))
                (check (hash-ref ri "persisted-discharged-ids") => '("gate-root-audit"))
                (check (hash-ref ri "discharged-obligation-ids") => '("gate-root-audit"))
                (check (and (member "gate-adversarial-anti-defensive" (hash-ref ri "active-frontier-obligation-ids")) #t) => #t)
                (check (and (member "gate-native-clean-impl" (hash-ref ri "active-frontier-obligation-ids")) #t) => #t)))

            ;; 7c. Two peer actors claim the two parallel active-frontier gates -> viewer_actor_id scopes each view
            ;; while preserving bit-for-bit identical `zone1-prefix-digest`!
            (let-values (((_sc1 fc1)
                          (rpc (list->hash-table
                                (list (cons "id" "s12-c1") (cons "command" "claim")
                                      (cons "workspace_root" ws) (cons "entry_path" entry) (cons "journal_db" db)
                                      (cons "node_id" "gate-adversarial-anti-defensive")
                                      (cons "actor_id" "agent/alpha") (cons "now" 10) (cons "ttl" 300)))))
                         ((_sc2 fc2)
                          (rpc (list->hash-table
                                (list (cons "id" "s12-c2") (cons "command" "claim")
                                      (cons "workspace_root" ws) (cons "entry_path" entry) (cons "journal_db" db)
                                      (cons "node_id" "gate-native-clean-impl")
                                      (cons "actor_id" "agent/beta") (cons "now" 20) (cons "ttl" 300))))))
              (check (hash-ref fc1 "ok") => #t)
              (check (hash-ref fc2 "ok") => #t))

            (let-values (((_sva fva)
                          (rpc (list->hash-table
                                (list (cons "id" "s12-va") (cons "command" "inspect")
                                      (cons "workspace_root" ws) (cons "entry_path" entry)
                                      (cons "viewer_actor_id" "agent/alpha")))))
                         ((_svb fvb)
                          (rpc (list->hash-table
                                (list (cons "id" "s12-vb") (cons "command" "inspect")
                                      (cons "workspace_root" ws) (cons "entry_path" entry)
                                      (cons "viewer_actor_id" "agent/beta")))))
                         ((_sbud fbud)
                          (rpc (list->hash-table
                                (list (cons "id" "s12-bud") (cons "command" "inspect")
                                      (cons "workspace_root" ws) (cons "entry_path" entry)
                                      (cons "drill_downs" (list->hash-table '(("gate-human-push-auth" . 3))))
                                      (cons "max_disclosed_bytes" 1500)))))
                         ((_sbad fbad)
                          (rpc (list->hash-table
                                (list (cons "id" "s12-bad") (cons "command" "inspect")
                                      (cons "workspace_root" ws) (cons "entry_path" entry)
                                      (cons "max_disclosed_bytes" 0))))))
              (check (hash-ref fva "ok") => #t)
              (check (hash-ref fvb "ok") => #t)
              (let ((ra (hash-ref fva "result"))
                    (rb (hash-ref fvb "result"))
                    (rbud (hash-ref fbud "result")))
                (check (hash-ref ra "viewer-actor-id") => "agent/alpha")
                (check (hash-ref rb "viewer-actor-id") => "agent/beta")
                (check (hash-ref ra "zone1-prefix-digest") => (hash-ref rb "zone1-prefix-digest"))
                (check (and (string-contains (hash-ref ra "rendered-progressive-org") "OWNED_BY: agent/beta") #t) => #t)
                (check (and (string-contains (hash-ref rb "rendered-progressive-org") "OWNED_BY: agent/alpha") #t) => #t)
                (check (hash-ref fbud "ok") => #t)
                (check (>= (hash-ref rbud "budget-shed-count") 1) => #t)
                (check (hash-ref rbud "zone1-prefix-digest") => (hash-ref ra "zone1-prefix-digest"))
                (check (and (string-contains (hash-ref rbud "rendered-progressive-org") "observed-fact` CI pass or") #t) => #t)
                ;; Negative control: max_disclosed_bytes=0 rejected fail-closed
                (check (hash-ref fbad "exit_code") => 2)
                (check (hash-ref fbad "ok") => #f))))
          (lambda ()
            (delete-tree! ws)))))

    (yuanxu-test-case "8. Stage 13 Consumer-Local Imported-Gate Attestation Ledger, Isolation, Upstream Tightening & Two-Zone Turn Packet"
      (let* ((ws (copy-s8-workspace! "stage13-imported-ledger"))
             (db (path-expand "s13.sqlite" ws))
             (entry-a "work/phased-stage-delivery.org")
             (entry-b "work/second-delivery.org")
             (upstream-path (path-expand "phased-engineering-governance.org" ws))
             (orig-upstream (read-file-string upstream-path))
             (cache (make-org-workspace-session-cache))
             (rpc (lambda (req-tbl)
                    (let-values (((stop? raw)
                                  (org-workspace-host-handle-json-request
                                   (json->string req-tbl)
                                   session-cache: cache)))
                      (values stop? (parse-json-hash raw))))))
        (dynamic-wind
          void
          (lambda ()
            ;; Seed sibling consumer B importing the exact same upstream governance file
            (write-text-file! (path-expand entry-b ws)
                              (read-file-string (path-expand entry-a ws)))

            ;; 8a. Turn 1 baseline inspect on entry-a -> capture Zone-1 digest before ledger creation
            (let-values (((_s0 f0)
                          (rpc (list->hash-table
                                (list (cons "id" "s13-i0") (cons "command" "inspect")
                                      (cons "workspace_root" ws) (cons "entry_path" entry-a))))))
              (check (hash-ref f0 "ok") => #t)
              (let* ((r0 (hash-ref f0 "result"))
                     (z1-before (hash-ref r0 "zone1-prefix-digest"))
                     (z1-txt0 (hash-ref r0 "zone1-prefix-text"))
                     (z2-txt0 (hash-ref r0 "zone2-frontier-text"))
                     (act0 (hash-ref r0 "actionable-obligations")))
                ;; Two-Zone Turn Packet concatenation exactness!
                (check (string-append z1-txt0 z2-txt0) => (hash-ref r0 "rendered-progressive-org"))
                (check (length act0) => 1)
                (check (hash-ref (car act0) "obligation_id") => "gate-root-audit")
                (check (length (hash-ref (car act0) "missing_evidence_ids")) => 2)

                ;; 8b. Commit ONLY imported `gate-root-audit` on entry-a!
                (let-values (((_sp fp)
                              (rpc (list->hash-table
                                    (list (cons "id" "s13-p1") (cons "command" "project-and-commit")
                                          (cons "workspace_root" ws) (cons "entry_path" entry-a)
                                          (cons "journal_db" db)
                                          (cons "evidence"
                                                (list (list->hash-table '(("evidence_id" . "ev:root-audit-receipt") ("origin_tier" . "observed-fact")))
                                                      (list->hash-table '(("evidence_id" . "ev:arch-leverage-review") ("origin_tier" . "observed-fact"))))))))))
                  (check (hash-ref fp "ok") => #t)
                  (check (hash-ref (hash-ref fp "result") "changed") => #t)
                  ;; Upstream shared file MUST remain byte-for-byte untouched!
                  (check (read-file-string upstream-path) => orig-upstream)
                  (check (and (string-contains (read-file-string (path-expand entry-a ws))
                                               ":ATTESTED_IMPORTED_DISCHARGES:") #t) => #t))

                ;; 8c. Turn 2 inspect on entry-a with ZERO carried-over evidence -> frontier advances & Zone-1 digest IDENTICAL!
                (let-values (((_s1 f1)
                              (rpc (list->hash-table
                                    (list (cons "id" "s13-i1") (cons "command" "inspect")
                                          (cons "workspace_root" ws) (cons "entry_path" entry-a))))))
                  (check (hash-ref f1 "ok") => #t)
                  (let ((r1 (hash-ref f1 "result")))
                    (check (hash-ref r1 "zone1-prefix-digest") => z1-before)
                    (check (hash-ref r1 "persisted-discharged-ids") => '("gate-root-audit"))
                    (check (hash-ref r1 "discharged-obligation-ids") => '("gate-root-audit"))
                    (check (length (hash-ref r1 "actionable-obligations")) => 2)))

                ;; 8d. Consumer-local isolation: sibling entry-b STILL sees gate-root-audit unsatisfied,
                ;;     and verbatim cross-entry ledger replay into entry-b is REJECTED Fail-Closed!
                (let-values (((_sb fb)
                              (rpc (list->hash-table
                                    (list (cons "id" "s13-ib1") (cons "command" "inspect")
                                          (cons "workspace_root" ws) (cons "entry_path" entry-b))))))
                  (check (hash-ref fb "ok") => #t)
                  (check (hash-ref (hash-ref fb "result") "persisted-discharged-ids") => '())
                  (check (hash-ref (hash-ref fb "result") "active-frontier-obligation-ids") => '("gate-root-audit")))
                ;; Copy entry-a (with its attested ledger!) verbatim onto entry-b -> entry-path mismatch rejects replay!
                (write-text-file! (path-expand entry-b ws)
                                  (read-file-string (path-expand entry-a ws)))
                (let-values (((_sb2 fb2)
                              (rpc (list->hash-table
                                    (list (cons "id" "s13-ib2") (cons "command" "inspect")
                                          (cons "workspace_root" ws) (cons "entry_path" entry-b))))))
                  (check (hash-ref fb2 "ok") => #t)
                  (check (hash-ref (hash-ref fb2 "result") "persisted-discharged-ids") => '())
                  (check (hash-ref (hash-ref fb2 "result") "discharged-obligation-ids") => '()))

                ;; 8e. Anti-forgery: untrusted model-proposal cannot forge an imported attestation via apply-edits!
                (let-values (((_sf ff)
                              (rpc (list->hash-table
                                    (list (cons "id" "s13-forge") (cons "command" "apply-edits")
                                          (cons "workspace_root" ws) (cons "entry_path" entry-a)
                                          (cons "journal_db" db)
                                          (cons "proposer_role" "model-proposal")
                                          (cons "edit_ops"
                                                (list (list->hash-table
                                                       (list (cons "op" "upsert-properties")
                                                             (cons "target_id" "imported-discharge-ledger")
                                                             (cons "properties"
                                                                   (list->hash-table
                                                                    '(("ATTESTED_IMPORTED_DISCHARGES"
                                                                       . "gate-formal-verification|observed-fact|ev:lean-axiom-audit-ok,ev:scheme-regression-ok|sha256:forged")))))))))))))
                  (check (hash-ref ff "exit_code") => 2)
                  (check (hash-ref ff "ok") => #f))

                ;; 8f. Upstream policy tightening immediately invalidates entry-a's persisted imported attestation!
                (let* ((tightened (string-append
                                   (substring orig-upstream 0
                                              (string-contains orig-upstream ":REQUIRED_EVIDENCE: ev:root-audit-receipt,ev:arch-leverage-review"))
                                   ":REQUIRED_EVIDENCE: ev:root-audit-receipt,ev:arch-leverage-review,ev:new-mandatory-audit"
                                   (substring orig-upstream
                                              (+ (string-contains orig-upstream ":REQUIRED_EVIDENCE: ev:root-audit-receipt,ev:arch-leverage-review")
                                                 (string-length ":REQUIRED_EVIDENCE: ev:root-audit-receipt,ev:arch-leverage-review"))
                                              (string-length orig-upstream)))))
                  (write-text-file! upstream-path tightened)
                  (let-values (((_st ft)
                                (rpc (list->hash-table
                                      (list (cons "id" "s13-tight") (cons "command" "inspect")
                                            (cons "workspace_root" ws) (cons "entry_path" entry-a))))))
                    (check (hash-ref ft "ok") => #t)
                    (check (hash-ref (hash-ref ft "result") "persisted-discharged-ids") => '())
                    (check (hash-ref (hash-ref ft "result") "active-frontier-obligation-ids") => '("gate-root-audit")))))))
          (lambda ()
            (delete-tree! ws)))))

    (yuanxu-test-case "9. Stage 14 Clean Org-First Convergence in graph-engine: Soft/Hard Org Contract, External SQLite Journal Ledger, Native GQL & Bitemporal Cone"
      (let* ((clean-src-root
              (path-expand "modules/ai-agentic-context/org-contract/templates/clean-delivery"
                           (current-directory)))
             (ws (path-expand "tmp-stage14-clean-ws" (current-directory)))
             (ws-multi (copy-s8-workspace! "stage14-multi-journal"))
             (db (path-expand "s14-clean.sqlite" ws))
             (db-multi (path-expand "s14-multi.sqlite" ws-multi))
             (cache (make-org-workspace-session-cache))
             (rpc (lambda (req-tbl)
                    (let-values (((stop? raw)
                                  (org-workspace-host-handle-json-request
                                   (json->string req-tbl)
                                   session-cache: cache)))
                      (values stop? (parse-json-hash raw))))))
        (delete-tree! ws)
        (ensure-dir! ws)
        (for-each
         (lambda (fname)
           (write-text-file! (path-expand fname ws)
                             (read-file-string (path-expand fname clean-src-root))))
         '("template-contract.org" "delivery.org"))
        (dynamic-wind
          void
          (lambda ()
            ;; 9a. Clean Natural-Language Org (`delivery.org`): zero boilerplate + soft warning advisory!
            (let-values (((_s0 f0)
                          (rpc (list->hash-table
                                (list (cons "id" "s14-i0") (cons "command" "inspect")
                                      (cons "workspace_root" ws) (cons "entry_path" "delivery.org")
                                      (cons "ledger_mode" "journal")
                                      (cons "valid_time" 1796200000)
                                      (cons "knowledge_time" 1796200000))))))
              (check (hash-ref f0 "ok") => #t)
              (let* ((r0 (hash-ref f0 "result"))
                     (advs (hash-ref r0 "contract-advisories"))
                     (act0 (hash-ref r0 "actionable-obligations")))
                ;; Soft warning Org Contract surfaces guidance WITHOUT blocking admission!
                (check (length advs) => 1)
                (check (hash-ref (car advs) "assertion_id") => "clean-delivery.advise-notes-section")
                (check (hash-ref (car advs) "severity") => "warning")
                ;; Clean `* TODO` + `:AFTER: Root Audit` + `:tool:`/`:human:` tags compiled automatically!
                (check (hash-ref r0 "active-frontier-obligation-ids") => '("root-audit"))
                (check (length act0) => 1)
                (check (hash-ref (car act0) "obligation_id") => "root-audit")
                (check (hash-ref (car act0) "required_evidence_ids") => '("ev:complete:root-audit"))
                (check (hash-ref (car act0) "min_trust_role") => "observed-fact")
                ;; Future `SCHEDULED:` headline classified as temporally deferred!
                (check (hash-ref r0 "temporally-deferred-ids") => '("future-release"))
                (check (hash-ref r0 "temporally-overdue-ids") => '())))

            ;; 9b. Native ISO GQL `gql-query` over clean Org headlines, `:AFTER:` DEPENDS_ON edges & checklists!
            (let-values (((_sg1 fg1)
                          (rpc (list->hash-table
                                (list (cons "id" "s14-gql1") (cons "command" "gql-query")
                                      (cons "workspace_root" ws) (cons "entry_path" "delivery.org")
                                      (cons "element_kind" "headline")
                                      (cons "where_field" "tags")
                                      (cons "where_op" "contains")
                                      (cons "where_value" ":human:")))))
                         ((_sg2 fg2)
                          (rpc (list->hash-table
                                (list (cons "id" "s14-gql2") (cons "command" "gql-query")
                                      (cons "workspace_root" ws) (cons "entry_path" "delivery.org")
                                      (cons "element_kind" "headline")
                                      (cons "relation" "depends-on")))))
                         ((_sg3 fg3)
                          (rpc (list->hash-table
                                (list (cons "id" "s14-gql3") (cons "command" "gql-query")
                                      (cons "workspace_root" ws) (cons "entry_path" "delivery.org")
                                      (cons "element_kind" "item")
                                      (cons "relation" "child-of-headline"))))))
              (check (hash-ref fg1 "ok") => #t)
              (let ((rg1 (hash-ref fg1 "result")))
                (check (and (string-contains (hash-ref rg1 "gql") "MATCH") #t) => #t)
                (check (hash-ref rg1 "row_count") => 1)
                (check (hash-ref (car (hash-ref rg1 "matched_nodes")) "property_id") => "human-push"))
              (check (hash-ref fg2 "ok") => #t)
              (let ((rg2 (hash-ref fg2 "result")))
                (check (and (string-contains (hash-ref rg2 "gql") "DEPENDS_ON") #t) => #t)
                (check (>= (hash-ref rg2 "row_count") 3) => #t))
              (check (hash-ref fg3 "ok") => #t)
              (check (hash-ref (hash-ref fg3 "result") "row_count") => 2))

            ;; 9c. Externalized SQLite WAL Journal Ledger (`ledger_mode="journal"`): ZERO machine hashes in `.org`!
            (let-values (((_sp fp)
                          (rpc (list->hash-table
                                (list (cons "id" "s14-p1") (cons "command" "project-and-commit")
                                      (cons "workspace_root" ws) (cons "entry_path" "delivery.org")
                                      (cons "journal_db" db)
                                      (cons "ledger_mode" "journal")
                                      (cons "valid_time" 1796200000)
                                      (cons "knowledge_time" 1796200000)
                                      (cons "evidence"
                                            (list (list->hash-table
                                                   '(("evidence_id" . "ev:complete:root-audit")
                                                     ("origin_tier" . "observed-fact"))))))))))
              (check (hash-ref fp "ok") => #t)
              (let ((rp (hash-ref fp "result"))
                    (disk-txt (read-file-string (path-expand "delivery.org" ws))))
                (check (hash-ref rp "ledger_mode") => "journal")
                (check (hash-ref rp "journal_attestations_persisted") => 1)
                (check (and (string-contains disk-txt "* DONE Root Audit") #t) => #t)
                ;; PURE HUMAN ORG INVARIANT: ZERO hashes or machine ledger sections in `.org`!
                (check (string-contains disk-txt ":DISCHARGE_RECEIPT:") => #f)
                (check (string-contains disk-txt ":FRONTIER_STATUS:") => #f)
                (check (string-contains disk-txt "sha256:") => #f)
                (check (string-contains disk-txt "ATTESTED_IMPORTED_DISCHARGES") => #f)))

            ;; Turn 2 inspect from SQLite WAL Journal with ZERO carried-over evidence!
            (let-values (((_s1 f1)
                          (rpc (list->hash-table
                                (list (cons "id" "s14-i1") (cons "command" "inspect")
                                      (cons "workspace_root" ws) (cons "entry_path" "delivery.org")
                                      (cons "journal_db" db)
                                      (cons "ledger_mode" "journal")
                                      (cons "valid_time" 1796200000)
                                      (cons "knowledge_time" 1796200000))))))
              (check (hash-ref f1 "ok") => #t)
              (let ((r1 (hash-ref f1 "result")))
                (check (hash-ref r1 "persisted-discharged-ids") => '("root-audit"))
                (check (hash-ref r1 "discharged-obligation-ids") => '("root-audit"))
                (check (hash-ref r1 "active-frontier-obligation-ids") => '("impl-verify"))))

            ;; Negative control: manual `* DONE` spoof on `human-push` without Journal attestation FAILS CLOSED!
            (let* ((dpath (path-expand "delivery.org" ws))
                   (clean-disk (read-file-string dpath))
                   (pos (string-contains clean-disk "* TODO Human Push Approval"))
                   (spoofed (string-append (substring clean-disk 0 pos)
                                           "* DONE Human Push Approval"
                                           (substring clean-disk (+ pos (string-length "* TODO Human Push Approval"))
                                                      (string-length clean-disk)))))
              (write-text-file! dpath spoofed)
              (let-values (((_ss fs)
                            (rpc (list->hash-table
                                  (list (cons "id" "s14-spoof") (cons "command" "inspect")
                                        (cons "workspace_root" ws) (cons "entry_path" "delivery.org")
                                        (cons "journal_db" db)
                                        (cons "ledger_mode" "journal"))))))
                (check (hash-ref fs "ok") => #t)
                (check (member "human-push" (hash-ref (hash-ref fs "result") "discharged-obligation-ids")) => #f))
              (write-text-file! dpath clean-disk))

            ;; 9d. Temporal Schedule Gate: overdue `DEADLINE` escalates to L3 while future `SCHEDULED` stays deferred L1!
            (let-values (((_sd fd)
                          (rpc (list->hash-table
                                (list (cons "id" "s14-overdue") (cons "command" "inspect")
                                      (cons "workspace_root" ws) (cons "entry_path" "delivery.org")
                                      (cons "journal_db" db)
                                      (cons "ledger_mode" "journal")
                                      (cons "valid_time" 1796300000)
                                      (cons "knowledge_time" 1796300000))))))
              (check (hash-ref fd "ok") => #t)
              (let ((rd (hash-ref fd "result")))
                (check (hash-ref rd "temporally-overdue-ids") => '("impl-verify"))
                (check (hash-ref rd "temporally-deferred-ids") => '("future-release"))
                (check (hash-ref rd "max-disclosure-depth") => 3)
                (check (and (string-contains (hash-ref rd "rendered-progressive-org") "SCHEDULED_DEFERRED:") #t) => #t)))

            ;; 9e. Bitemporal Causal-Cone Precision Re-Opening (clean vs dirty vs incomparable clock domain!)
            (let-values (((_sc fc)
                          (rpc (list->hash-table
                                (list (cons "id" "s14-cone-clean") (cons "command" "inspect")
                                      (cons "workspace_root" ws) (cons "entry_path" "delivery.org")
                                      (cons "journal_db" db)
                                      (cons "ledger_mode" "journal")
                                      (cons "valid_time" 1796200500)
                                      (cons "knowledge_time" 1796200500)
                                      (cons "bitemporal_mutations"
                                            (list (list->hash-table
                                                   '(("id" . "m-unrelated")
                                                     ("subject" . "unrelated-subsystem")
                                                     ("valid_time" . 1796200100)
                                                     ("knowledge_time" . 1796200100)))))))))
                         ((_sr fr)
                          (rpc (list->hash-table
                                (list (cons "id" "s14-cone-dirty") (cons "command" "inspect")
                                      (cons "workspace_root" ws) (cons "entry_path" "delivery.org")
                                      (cons "journal_db" db)
                                      (cons "ledger_mode" "journal")
                                      (cons "valid_time" 1796200500)
                                      (cons "knowledge_time" 1796200500)
                                      (cons "bitemporal_mutations"
                                            (list (list->hash-table
                                                   '(("id" . "m-late-audit-change")
                                                     ("subject" . "root-audit")
                                                     ("valid_time" . 1796199000)
                                                     ("knowledge_time" . 1796200500)))))))))
                         ((_si fi)
                          (rpc (list->hash-table
                                (list (cons "id" "s14-cone-incomp") (cons "command" "inspect")
                                      (cons "workspace_root" ws) (cons "entry_path" "delivery.org")
                                      (cons "journal_db" db)
                                      (cons "ledger_mode" "journal")
                                      (cons "valid_time" 1796200500)
                                      (cons "knowledge_time" 1796200500)
                                      (cons "bitemporal_mutations"
                                            (list (list->hash-table
                                                   '(("id" . "m-alien-clock")
                                                     ("subject" . "root-audit")
                                                     ("valid_time" . 10)
                                                     ("knowledge_time" . 10)
                                                     ("clock_domain" . "alien.clock.v1"))))))))))
              ;; Clean cone: unrelated mutation keeps `root-audit` collapsed & discharged!
              (check (hash-ref fc "ok") => #t)
              (let ((rc (hash-ref fc "result")))
                (check (hash-ref rc "bitemporal-invalidated-ids") => '())
                (check (hash-ref rc "persisted-discharged-ids") => '("root-audit")))
              ;; Dirty cone: late-arriving knowledge invalidates & reopens `root-audit` to L3!
              (check (hash-ref fr "ok") => #t)
              (let ((rr (hash-ref fr "result")))
                (check (hash-ref rr "bitemporal-invalidated-ids") => '("root-audit"))
                (check (hash-ref rr "persisted-discharged-ids") => '())
                (check (hash-ref rr "active-frontier-obligation-ids") => '("root-audit"))
                (check (hash-ref rr "max-disclosure-depth") => 3))
              ;; Incomparable clock domain: Fail-Closed marks cone dirty & reopens `root-audit`!
              (check (hash-ref fi "ok") => #t)
              (let ((ri (hash-ref fi "result")))
                (check (hash-ref ri "bitemporal-invalidated-ids") => '("root-audit"))
                (check (hash-ref (car (hash-ref ri "bitemporal-cone-receipts")) "incomparable_or_unknown") => #t)))

            ;; 9f. Multi-file imported gate in `ledger_mode="journal"`: ZERO edits to BOTH consumer & upstream `.org`!
            (let* ((entry-m "work/phased-stage-delivery.org")
                   (orig-entry-m (read-file-string (path-expand entry-m ws-multi)))
                   (orig-up-m (read-file-string (path-expand "phased-engineering-governance.org" ws-multi))))
              (let-values (((_sm fm)
                            (rpc (list->hash-table
                                  (list (cons "id" "s14-multi-p1") (cons "command" "project-and-commit")
                                        (cons "workspace_root" ws-multi) (cons "entry_path" entry-m)
                                        (cons "journal_db" db-multi)
                                        (cons "ledger_mode" "journal")
                                        (cons "valid_time" 1796200000)
                                        (cons "knowledge_time" 1796200000)
                                        (cons "evidence"
                                              (list (list->hash-table '(("evidence_id" . "ev:root-audit-receipt") ("origin_tier" . "observed-fact")))
                                                    (list->hash-table '(("evidence_id" . "ev:arch-leverage-review") ("origin_tier" . "observed-fact"))))))))))
                (check (hash-ref fm "ok") => #t)
                (check (hash-ref (hash-ref fm "result") "journal_attestations_persisted") => 1)
                ;; BOTH `.org` files stay 100% byte-for-byte untouched!
                (check (read-file-string (path-expand entry-m ws-multi)) => orig-entry-m)
                (check (read-file-string (path-expand "phased-engineering-governance.org" ws-multi)) => orig-up-m))
              ;; Next turn inspect loads imported attestation purely from SQLite WAL Journal!
              (let-values (((_sm2 fm2)
                            (rpc (list->hash-table
                                  (list (cons "id" "s14-multi-i2") (cons "command" "inspect")
                                        (cons "workspace_root" ws-multi) (cons "entry_path" entry-m)
                                        (cons "journal_db" db-multi)
                                        (cons "ledger_mode" "journal"))))))
                (check (hash-ref fm2 "ok") => #t)
                (check (hash-ref (hash-ref fm2 "result") "persisted-discharged-ids") => '("gate-root-audit")))))
          (lambda ()
            (delete-tree! ws)
            (delete-tree! ws-multi)))))))
