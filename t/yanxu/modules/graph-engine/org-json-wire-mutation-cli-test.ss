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
          (check (hash-ref j-bye "ok") => #t))))))
