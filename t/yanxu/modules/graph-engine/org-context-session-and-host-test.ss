;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Stage 6 End-to-End Verification Suite:
;;; Pure `OrgContextSession.`, POO-Free Wire / Native JSON Projection,
;;; Optional `+sqlite-turso` `org-workspace-host-command`, Cold WAL Crash Recovery,
;;; and Self-Hosting Multi-File `governance-rules/` Template Workspace
;;; (`t/yanxu/modules/graph-engine/org-context-session-and-host-test.ss`).

(import :std/test
        (only-in :std/encoding/json
                 string->json
                 make-JSONReadOptions
                 current-json-read-options)
        (only-in :std/list/list every)
        (only-in :std/misc/ports read-file-string)
        (only-in :std/string/misc string-contains)
        (only-in :clan/poo/object .ref object?)
        (only-in :tao3k/yuanxu/observability/testing-case yuanxu-test-case)
        (only-in :tao3k/agentic-ai-lab/modules/query/semantic/orgize-source-interface
                 make-org-section-spec
                 org-edit-set-todo
                 org-edit-delete-properties
                 org-edit-append-section)
        (only-in :tao3k/agentic-ai-lab/modules/graph-engine/obligation-graph
                 make-evidence-fact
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
        (only-in :tao3k/agentic-ai-lab/modules/graph-engine/org-context-session
                 org-context-session?
                 org-context-session-with-evidence
                 org-context-session-with-signals
                 org-context-session-apply-edits
                 org-context-session-project-frontier
                 org-context-session->wire-alist
                 org-context-session->json-string)
        (only-in :tao3k/agentic-ai-lab/modules/graph-engine/features/sqlite-turso/adapter
                 durable-trunk-open
                 durable-trunk-close!)
        (only-in :tao3k/agentic-ai-lab/modules/graph-engine/features/sqlite-turso/org-workspace-host
                 open-org-workspace-session
                 commit-org-workspace-session-writeback!
                 org-workspace-host-command))

(export graph-engine-org-context-session-and-host-test)

(def (parse-json-hash (json-str : :string))
  (parameterize ((current-json-read-options (make-JSONReadOptions object-as-hash: #t)))
    (string->json json-str)))

(def (poo-free-wire-value? v)
  (cond
   ((object? v) #f)
   ((pair? v) (and (poo-free-wire-value? (car v))
                   (poo-free-wire-value? (cdr v))))
   ((vector? v) (every poo-free-wire-value? (vector->list v)))
   (else #t)))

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

(def (copy-real-governance-workspace! tag)
  (let ((dir (string-append "/tmp/agentic-ai-lab-s6-" tag "-"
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
    dir))

(def (make-s6-actor task-id worktree)
  (let* ((env (make-capability-envelope
               "s6-owner"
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
                                    kv-prefix-digest: "sha256:s6-prefix")))
    (make-task-actor task-id trunk '(scope/s6)
                     title: task-id worktree: worktree
                     scope-mode: 'project fencing-epoch: 1)))

(def (make-s6-cedar-and-nono)
  (let* ((cedar (make-graph-cedar-handoff "pol/s6" "permit(principal, action, resource);" "trunk-actor-s6"))
         (nono (admit-graph-nono-sandbox has-untrusted-input?: #f has-private-data?: #f)))
    (values cedar nono)))

(def (make-engineering-observed-evidence)
  (map (lambda (eid)
         (make-evidence-fact eid (string-append "verified:" eid)
                             origin-tier: 'observed-fact
                             endorsed?: #t))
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
         "ev:stage-impl-verified")))

(def graph-engine-org-context-session-and-host-test
  (test-suite "Stage 6: Self-Hosting OrgContextSession, Native JSON Wire & Workspace Host"

    (yuanxu-test-case "1. Self-hosting real governance-rules/ multi-file workspace opens, triggers facets & emits POO-free JSON"
      (let* ((sess (open-org-workspace-session
                    real-governance-rules-root
                    "work/phased-stage-delivery.org"
                    case-signals: '(phased-delivery formal-verification)
                    focus-property-ids: '("gate-stage-architecture")))
             (wire (org-context-session->wire-alist sess))
             (json-str (org-context-session->json-string sess))
             (parsed (parse-json-hash json-str))
             (ordered (hash-ref parsed "ordered-paths"))
             (facets (hash-ref parsed "triggered-facets"))
             (unsat (hash-ref parsed "unsatisfied-obligation-ids"))
             (rendered (hash-ref parsed "rendered-progressive-org"))
             ;; Dynamic signal/focus update re-solves purely without disk re-read
             (sess2 (org-context-session-with-signals
                     sess
                     case-signals: '(root-audit)
                     focus-property-ids: '("gate-stage-ship-approval")))
             (wire2 (org-context-session->wire-alist sess2))
             (facets2 (cdr (assq 'triggered-facets wire2))))
        (check (org-context-session? sess) => #t)
        (check (.ref sess 'entry-path) => "work/phased-stage-delivery.org")
        (check (.ref sess 'action-authorized?) => #f)
        (check (poo-free-wire-value? wire) => #t)

        ;; JSON round-trip via official `:std/encoding/json`
        (check (hash-table? parsed) => #t)
        (check (hash-ref parsed "schema") => "agentic-ai-lab.graph-engine.org-context-session-wire.v1")
        (check (hash-ref parsed "entry-path") => "work/phased-stage-delivery.org")
        (check (hash-ref parsed "action-authorized?") => #f)
        (check (hash-ref parsed "governance-healthy?") => #t)
        (check (length ordered) => 3)
        (check (and (member "contracts/engineering-delivery-contract.org" ordered) #t) => #t)
        (check (and (member "phased-engineering-governance.org" ordered) #t) => #t)
        (check (and (member "work/phased-stage-delivery.org" ordered) #t) => #t)

        ;; All 8 governance + stage delivery obligations present
        (check (length unsat) => 8)
        (check (and (member "gate-root-audit" unsat) #t) => #t)
        (check (and (member "gate-human-push-auth" unsat) #t) => #t)
        (check (and (member "gate-stage-architecture" unsat) #t) => #t)
        (check (and (member "gate-stage-implementation" unsat) #t) => #t)
        (check (and (member "gate-stage-ship-approval" unsat) #t) => #t)

        ;; Symbolic facets triggered transitively from imported `phased-engineering-governance.org`
        (check (and (member "phased-architecture-gate" facets) #t) => #t)
        (check (and (member "root-audit-facet" facets) #t) => #t)
        (check (and (member "anti-defensive-ai-facet" facets) #t) => #t)
        (check (and (member "formal-leverage-facet" facets) #t) => #t)
        (check (and (member "no-hardcoding-facet" facets) #t) => #t)
        (check (and (string? rendered) (> (string-length rendered) 80)) => #t)

        ;; Pure signal update narrows triggered facets to root-audit closure
        (check (org-context-session? sess2) => #t)
        (check (and (member "root-audit-facet" facets2) #t) => #t)
        (check (and (member "no-hardcoding-facet" facets2) #t) => #t)
        (check (not (member "phased-architecture-gate" facets2)) => #t)))

    (yuanxu-test-case "2. Progressive evidence advancement enforces Slice 61 authority floor & Slice 63 DONE gate"
      (let* ((sess0 (open-org-workspace-session
                     real-governance-rules-root
                     "work/phased-stage-delivery.org"
                     case-signals: '(phased-delivery)))
             ;; Supply engineering observed-fact evidence PLUS insufficient observed-fact
             ;; evidence for the two user-intent human authorization gates!
             (weak-human-ev
              (list (make-evidence-fact "ev:human-git-push-auth" "ci-bot-attempt"
                                        origin-tier: 'observed-fact endorsed?: #t)
                    (make-evidence-fact "ev:human-stage-ship-ok" "ci-bot-attempt"
                                        origin-tier: 'observed-fact endorsed?: #t)))
             (sess1 (org-context-session-with-evidence
                     sess0
                     (append (make-engineering-observed-evidence) weak-human-ev)))
             (wire1 (org-context-session->wire-alist sess1))
             (discharged1 (cdr (assq 'discharged-obligation-ids wire1)))
             (unsat1 (cdr (assq 'unsatisfied-obligation-ids wire1)))
             ;; Attempting DONE on user-intent gate at observed-fact MUST fail closed!
             (forged-done (org-context-session-apply-edits
                           sess1
                           (list (org-edit-set-todo "gate-stage-ship-approval" "DONE"))
                           proposer-role: 'observed-fact))
             ;; Now supply genuine user-intent evidence for both human gates
             (human-ev
              (list (make-evidence-fact "ev:human-git-push-auth" "explicit-human-auth"
                                        origin-tier: 'user-intent endorsed?: #t)
                    (make-evidence-fact "ev:human-stage-ship-ok" "explicit-human-ship"
                                        origin-tier: 'user-intent endorsed?: #t)))
             (sess2 (org-context-session-with-evidence sess1 human-ev))
             (wire2 (org-context-session->wire-alist sess2))
             (discharged2 (cdr (assq 'discharged-obligation-ids wire2)))
             (unsat2 (cdr (assq 'unsatisfied-obligation-ids wire2)))
             ;; Now marking gate-stage-ship-approval DONE succeeds!
             (valid-done (org-context-session-apply-edits
                          sess2
                          (list (org-edit-set-todo "gate-stage-ship-approval" "DONE"))
                          proposer-role: 'user-intent)))
        ;; 6 engineering gates discharged; 2 human gates remain unsatisfied
        (check (length discharged1) => 6)
        (check (and (member "gate-stage-architecture" discharged1) #t) => #t)
        (check (and (member "gate-stage-implementation" discharged1) #t) => #t)
        (check (length unsat1) => 2)
        (check (and (member "gate-human-push-auth" unsat1) #t) => #t)
        (check (and (member "gate-stage-ship-approval" unsat1) #t) => #t)

        ;; Slice 63 premature DONE rejected Fail-Closed
        (check (.ref forged-done 'accepted?) => #f)
        (check (.ref forged-done 'reason) => 'premature-done-transition-blocked)
        (check (.ref (.ref forged-done 'session) 'entry-doc-digest)
               => (.ref sess1 'entry-doc-digest))

        ;; Genuine user-intent discharges all 8 gates and admits DONE
        (check (length discharged2) => 8)
        (check unsat2 => '())
        (check (.ref valid-done 'accepted?) => #t)
        (check (.ref valid-done 'changed?) => #t)
        (check (and (string-contains (.ref (.ref valid-done 'session) 'entry-org-text)
                                     "* DONE Stage Ship & GitHub Push Approval")
                    #t)
               => #t)))

    (yuanxu-test-case "3. Single-command org-workspace-host-command inspect + project-and-commit is atomic & idempotent"
      (let* ((root (copy-real-governance-workspace! "cmd"))
             (db-path (path-expand "s6-cmd.sqlite" root))
             (journal (durable-trunk-open db-path))
             (actor (make-s6-actor "actor-s6-cmd" "wt/s6-cmd"))
             (upstream-before (read-file-string (path-expand "phased-engineering-governance.org" root)))
             (eng-ev (make-engineering-observed-evidence)))
        (let-values (((cedar nono) (make-s6-cedar-and-nono)))
          (dynamic-wind
            void
            (lambda ()
              (let* ((insp (org-workspace-host-command
                            'inspect root "work/phased-stage-delivery.org"
                            evidence: eng-ev
                            case-signals: '(phased-delivery)))
                     (insp-json (parse-json-hash (.ref insp 'json-output)))
                     (cmd1 (org-workspace-host-command
                            'project-and-commit root "work/phased-stage-delivery.org"
                            journal: journal
                            actor: actor
                            cedar-handoff: cedar
                            sandbox-admission: nono
                            evidence: eng-ev
                            case-signals: '(phased-delivery)
                            proposer-role: 'observed-fact
                            cut: 1))
                     (entry-after-1 (read-file-string (path-expand "work/phased-stage-delivery.org" root)))
                     (upstream-after-1 (read-file-string (path-expand "phased-engineering-governance.org" root)))
                     ;; Second run at same cut is exact idempotent noop!
                     (cmd2 (org-workspace-host-command
                            'project-and-commit root "work/phased-stage-delivery.org"
                            journal: journal
                            actor: actor
                            cedar-handoff: cedar
                            sandbox-admission: nono
                            evidence: eng-ev
                            case-signals: '(phased-delivery)
                            proposer-role: 'observed-fact
                            cut: 1)))
                (check (.ref insp 'ok?) => #t)
                (check (length (hash-ref insp-json "discharged-obligation-ids")) => 6)

                (check (.ref cmd1 'ok?) => #t)
                (check (.ref cmd1 'changed?) => #t)
                (check (.ref cmd1 'reason) => 'org-workspace-writeback-committed)
                (check (and (string-contains entry-after-1 "* DONE Stage Architecture & Leverage Approval") #t) => #t)
                (check (and (string-contains entry-after-1 "* DONE Stage Typed Gerbil Implementation & Zero-Sorry Proofs") #t) => #t)
                (check (and (string-contains entry-after-1 ":DISCHARGED_AT_CUT: cut-1") #t) => #t)
                (check (and (string-contains entry-after-1 ":FRONTIER_STATUS: discharged") #t) => #t)
                ;; Unsatisfied human gate remains TODO!
                (check (and (string-contains entry-after-1 "* TODO Stage Ship & GitHub Push Approval") #t) => #t)
                ;; Imported upstream governance file is 100% untouched!
                (check upstream-after-1 => upstream-before)

                ;; Idempotent pass-2 noop
                (check (.ref cmd2 'ok?) => #t)
                (check (.ref cmd2 'changed?) => #f)
                (check (.ref cmd2 'reason) => 'org-workspace-writeback-noop)))
            (lambda ()
              (durable-trunk-close! journal)
              (delete-tree! root))))))

    (yuanxu-test-case "4. org-workspace-host-command 'recover rolls forward crash & detects external disk tamper"
      (let* ((root (copy-real-governance-workspace! "recover"))
             (db-path (path-expand "s6-recover.sqlite" root))
             (actor (make-s6-actor "actor-s6-rec" "wt/s6-rec"))
             (eng-ev (make-engineering-observed-evidence))
             (all-ev (append eng-ev
                             (list (make-evidence-fact "ev:human-git-push-auth" "human-ok"
                                                       origin-tier: 'user-intent endorsed?: #t)
                                   (make-evidence-fact "ev:human-stage-ship-ok" "human-ok"
                                                       origin-tier: 'user-intent endorsed?: #t)))))
        (let-values (((cedar nono) (make-s6-cedar-and-nono)))
          (dynamic-wind
            void
            (lambda ()
              ;; Phase A: Crash after SQLite WAL commit, before disk rename -> roll forward!
              (let ((j1 (durable-trunk-open db-path)))
                (let* ((sess (open-org-workspace-session
                              root "work/phased-stage-delivery.org"
                              evidence: eng-ev cut: 1))
                       (proj (org-context-session-project-frontier sess proposer-role: 'observed-fact))
                       (cr (commit-org-workspace-session-writeback!
                            j1 root sess actor (.ref proj 'writeback-receipt)
                            cedar-handoff: cedar sandbox-admission: nono
                            simulate-crash-before-disk-rename?: #t)))
                  (check (.ref cr 'committed?) => #t)
                  (check (.ref cr 'changed?) => #f)
                  (check (.ref cr 'reason) => 'journal-committed-pending-disk-rename)
                  (durable-trunk-close! j1)))
              ;; Disk still has TODO before recovery
              (check (and (string-contains
                           (read-file-string (path-expand "work/phased-stage-delivery.org" root))
                           "* TODO Stage Architecture & Leverage Approval")
                          #t)
                     => #t)
              (let* ((j2 (durable-trunk-open db-path))
                     (rec-ok (org-workspace-host-command
                              'recover root "work/phased-stage-delivery.org"
                              journal: j2 evidence: eng-ev))
                     (rec-json (parse-json-hash (.ref rec-ok 'json-output)))
                     (disk-after-rec (read-file-string (path-expand "work/phased-stage-delivery.org" root))))
                (check (.ref rec-ok 'ok?) => #t)
                (check (.ref rec-ok 'recovery-action) => 'rolled-forward-to-disk)
                (check (org-context-session? (.ref rec-ok 'session)) => #t)
                (check (hash-ref rec-json "entry-path") => "work/phased-stage-delivery.org")
                (check (and (string-contains disk-after-rec "* DONE Stage Architecture & Leverage Approval") #t) => #t)

                ;; Phase B: Second simulated crash + external disk tamper -> Fail-Closed!
                (let* ((sess-all (open-org-workspace-session
                                  root "work/phased-stage-delivery.org"
                                  evidence: all-ev cut: 2))
                       (proj2 (org-context-session-project-frontier sess-all proposer-role: 'user-intent))
                       (cr2 (commit-org-workspace-session-writeback!
                             j2 root sess-all actor (.ref proj2 'writeback-receipt)
                             cedar-handoff: cedar sandbox-admission: nono
                             simulate-crash-before-disk-rename?: #t))
                       (tampered (string-append disk-after-rec "\n# EXTERNAL TAMPER\n")))
                  (check (.ref cr2 'committed?) => #t)
                  (write-text-file! (path-expand "work/phased-stage-delivery.org" root) tampered)
                  (let* ((rec-bad (org-workspace-host-command
                                   'recover root "work/phased-stage-delivery.org"
                                   journal: j2))
                         (bad-json (parse-json-hash (.ref rec-bad 'json-output))))
                    (check (.ref rec-bad 'ok?) => #f)
                    (check (.ref rec-bad 'recovery-action) => 'external-workspace-drift-detected)
                    (check (.ref rec-bad 'session) => #f)
                    (check (hash-ref bad-json "ok") => #f)
                    (check (hash-ref bad-json "recovery_action") => "external-workspace-drift-detected")
                    ;; External tampered file is preserved untouched (never blindly overwritten!)
                    (check (read-file-string (path-expand "work/phased-stage-delivery.org" root))
                           => tampered)))
                (durable-trunk-close! j2)))
            (lambda ()
              (delete-tree! root))))))

    (yuanxu-test-case "5. Pure org-context-session-apply-edits enforces imported document & subtree contracts"
      (let* ((sess (open-org-workspace-session
                    real-governance-rules-root
                    "work/phased-stage-delivery.org"
                    case-signals: '(phased-delivery)))
             (valid-gate
              (make-org-section-spec
               1 "Canary Rollout Verification"
               todo: "TODO"
               properties: '(("ID" . "gate-canary-rollout")
                             ("CONTRACT_REF" . "contract.engineering-gate.v1")
                             ("OBLIGATION_KIND" . "gate")
                             ("DEPENDS_ON" . "gate-stage-implementation")
                             ("REQUIRED_EVIDENCE" . "ev:canary-metrics-ok")
                             ("MIN_TRUST_ROLE" . "observed-fact")
                             ("DISCLOSURE_FLOOR" . "2"))
               body: "Verify zero error-budget burn across canary replicas."))
             (invalid-gate
              (make-org-section-spec
               1 "Broken Gate Missing Min Trust Role"
               todo: "TODO"
               properties: '(("ID" . "gate-broken-missing-trust")
                             ("CONTRACT_REF" . "contract.engineering-gate.v1")
                             ("OBLIGATION_KIND" . "gate")
                             ("REQUIRED_EVIDENCE" . "ev:broken"))
               body: "Missing required :MIN_TRUST_ROLE: property."))
             (res-ok (org-context-session-apply-edits
                      sess (list (org-edit-append-section valid-gate))
                      proposer-role: 'model-proposal))
             (res-missing-trust (org-context-session-apply-edits
                                 sess (list (org-edit-append-section invalid-gate))
                                 proposer-role: 'model-proposal))
             (res-strip-subtree (org-context-session-apply-edits
                                 sess (list (org-edit-delete-properties
                                             "gate-stage-architecture" '("MIN_TRUST_ROLE")))
                                 proposer-role: 'model-proposal))
             (res-strip-root (org-context-session-apply-edits
                              sess (list (org-edit-delete-properties
                                          "phased-stage-delivery-root" '("TASK_OWNER")))
                              proposer-role: 'model-proposal))
             (next-sess (.ref res-ok 'session))
             (next-wire (org-context-session->wire-alist next-sess)))
        ;; Valid contract-compliant section append admitted!
        (check (.ref res-ok 'accepted?) => #t)
        (check (.ref res-ok 'changed?) => #t)
        (check (.ref res-ok 'action-authorized?) => #f)
        (check (and (.ref res-ok 'marlin-handoff) #t) => #t)
        (check (.ref (.ref res-ok 'marlin-handoff) 'runtime-executed?) => #f)
        (check (.ref next-sess 'generation) => 2)
        (check (and (member "gate-canary-rollout"
                            (cdr (assq 'unsatisfied-obligation-ids next-wire)))
                    #t)
               => #t)

        ;; Contract violations rejected Fail-Closed with unchanged session!
        (check (.ref res-missing-trust 'accepted?) => #f)
        (check (.ref (.ref res-missing-trust 'session) 'entry-doc-digest)
               => (.ref sess 'entry-doc-digest))

        (check (.ref res-strip-subtree 'accepted?) => #f)
        (check (.ref (.ref res-strip-subtree 'session) 'entry-doc-digest)
               => (.ref sess 'entry-doc-digest))

        (check (.ref res-strip-root 'accepted?) => #f)
        (check (.ref (.ref res-strip-root 'session) 'entry-doc-digest)
               => (.ref sess 'entry-doc-digest))))))
