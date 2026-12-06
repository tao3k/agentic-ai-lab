;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Stage 4 Comprehensive Verification Suite:
;;; Multi-Actor Concurrent Worktree Org Writeback, ASCENT Anchor Containment &
;;; Lease Conflict Algebra, Cross-File Import-DAG Epoch Consistency, Selective
;;; Upstream Invalidation, Fleet Archive Gate & Marlin Org Writeback Dispatch
;;; (`t/yanxu/modules/graph-engine/org-fleet-concurrent-writeback-test.ss`).

(import :std/test
        (only-in :std/list/list find)
        (only-in :std/string/misc string-contains)
        (only-in :clan/poo/object .o .ref object?)
        (only-in :tao3k/yuanxu/observability/testing-case yuanxu-test-case)
        (only-in :tao3k/agentic-ai-lab/modules/query/semantic/orgize-source-interface
                 make-org-section-spec
                 org-edit-set-todo
                 org-edit-set-checkbox
                 org-edit-upsert-properties
                 org-edit-append-section)
        (only-in :tao3k/agentic-ai-lab/modules/ai-agentic-context/org-contract/layers
                 make-org-context-layer
                 extend-org-context-layer
                 make-memory-org-source-resolver
                 resolve-org-context-layers)
        (only-in :tao3k/agentic-ai-lab/modules/graph-engine/obligation-graph
                 make-obligation
                 make-obligation-graph
                 make-evidence-fact)
        (only-in :tao3k/agentic-ai-lab/modules/graph-engine/delegation-fence
                 make-capability-envelope)
        (only-in :tao3k/agentic-ai-lab/modules/graph-engine/convergent-tree
                 make-context-trunk)
        (only-in :tao3k/agentic-ai-lab/modules/graph-engine/governed-context-bridge
                 make-graph-cedar-handoff
                 admit-graph-nono-sandbox)
        (only-in :tao3k/agentic-ai-lab/modules/graph-engine/task-actor
                 make-task-actor
                 make-open-focus-actor
                 make-steering-message
                 steer-task-actor
                 enter-task-actor-detour)
        (only-in :tao3k/agentic-ai-lab/modules/graph-engine/org-context-writeback
                 org-writeback-receipt?)
        (only-in :tao3k/agentic-ai-lab/modules/graph-engine/org-fleet-coordinator
                 org-worktree-writeback-proposal?
                 org-fleet-conflict-report?
                 org-fleet-rebase-receipt?
                 org-upstream-invalidation-report?
                 compute-org-document-digest
                 make-org-worktree-writeback-proposal
                 extract-org-anchor-hierarchy
                 extract-org-active-leases
                 analyze-concurrent-org-writebacks
                 reconcile-concurrent-org-writebacks
                 propagate-upstream-org-change
                 can-archive-org-governed-actor?)
        (only-in :tao3k/agentic-ai-lab/modules/graph-engine/marlin-handoff
                 marlin-dispatch-envelope?
                 make-graph-marlin-dispatch
                 graph-marlin-dispatch->alist
                 graph-marlin-dispatch->c-abi-vector))

(export graph-engine-org-fleet-concurrent-writeback-test)

(def (no-poo-objects-in-alist? alist)
  (cond
   ((null? alist) #t)
   ((pair? alist)
    (and (not (object? (car alist)))
         (not (object? (cdr (car alist))))
         (no-poo-objects-in-alist? (cdr alist))))
   (else #f)))

(def (make-fleet-actor task-id worktree (scope-mode 'project) (fencing-epoch 1))
  (let* ((env (make-capability-envelope
               "fleet-owner"
               allowed-caps: '(context-read repo-scan verify-build)
               denied-caps: '(host-egress)
               egress-allowed?: #f))
         (g (make-obligation-graph
             (string-append "g-" task-id)
             cut: 1
             obligations: (list (make-obligation (string-append "ob-" task-id)
                                                 title: task-id
                                                 required-evidence-ids: '())))))
    (if (eq? scope-mode 'detached)
      (make-open-focus-actor task-id '(scope/detached) env scope-mode: 'detached)
      (let ((trunk (make-context-trunk (string-append "trunk-" task-id)
                                       (string-append "ob-" task-id)
                                       g env
                                       shared-context-cut: 1
                                       kv-prefix-digest: "sha256:fleet-prefix")))
        (make-task-actor task-id trunk '(scope/fleet)
                         title: task-id
                         worktree: worktree
                         scope-mode: scope-mode
                         fencing-epoch: fencing-epoch)))))

(def fleet-contract-org
  (string-append
   ":PROPERTIES:\n"
   ":ID: fleet-contract-root\n"
   ":CONTRACT_ID: context.governance.rules.v1\n"
   ":CONTRACT_REVISION: 1\n"
   ":PROJECT_ID: agentic-ai-lab\n"
   ":END:\n"
   "#+title: Fleet Delivery Contract Policy\n\n"
   "* Document Contract: Require FLEET_ID\n"
   ":PROPERTIES:\n"
   ":ID: s4-contract-doc-fleet\n"
   ":CONTRACT_ID: contract.s4-fleet-id.v1\n"
   ":CONTRACT_SCOPE: document\n"
   ":END:\n"
   "#+begin_src scheme :org-contract\n"
   "(assert-org-element \"s4.require-fleet-id\" error\n"
   "  (bindings\n"
   "   (bind file-properties (org-elements property-drawer (child-of scope))))\n"
   "  (org-elements node-property (child-of file-properties)\n"
   "                (property key \"FLEET_ID\"))\n"
   "  (expect exactly 1)\n"
   "  (message \"Fleet mission Org document must declare :FLEET_ID:\")\n"
   "  (fix \"Add :FLEET_ID: to the root :PROPERTIES: drawer\"))\n"
   "#+end_src\n\n"
   "* Subtree Contract: Require Evidence on Governed Deliverable\n"
   ":PROPERTIES:\n"
   ":ID: s4-contract-sub-deliverable\n"
   ":CONTRACT_ID: contract.s4-deliverable.v1\n"
   ":CONTRACT_SCOPE: subtree\n"
   ":END:\n"
   "#+begin_src scheme :org-contract\n"
   "(assert-org-element \"s4.deliverable-evidence\" error\n"
   "  (bindings\n"
   "   (bind sec-props (org-elements property-drawer (child-of scope))))\n"
   "  (org-elements node-property (child-of sec-props)\n"
   "                (property key \"REQUIRED_EVIDENCE\"))\n"
   "  (expect exactly 1)\n"
   "  (message \"Fleet deliverable subtree must preserve :REQUIRED_EVIDENCE:\")\n"
   "  (fix \"Keep :REQUIRED_EVIDENCE: in subtree properties\"))\n"
   "#+end_src\n"))

(def fleet-mission-org
  (string-append
   ":PROPERTIES:\n"
   ":ID: fleet-mission-root\n"
   ":CONTRACT_ID: context.governance.rules.v1\n"
   ":CONTRACT_REVISION: 1\n"
   ":PROJECT_ID: agentic-ai-lab\n"
   ":FLEET_ID: fleet-alpha\n"
   ":END:\n"
   "#+title: Multi-Worktree Fleet Mission\n\n"
   "* TODO Backend Subsystem\n"
   ":PROPERTIES:\n"
   ":ID: sec-backend\n"
   ":CONTRACT_REF: contract.s4-deliverable.v1\n"
   ":OBLIGATION_KIND: gate\n"
   ":REQUIRED_EVIDENCE: ev:backend-ok\n"
   ":MIN_TRUST_ROLE: observed-fact\n"
   ":DISCLOSURE_FLOOR: 2\n"
   ":END:\n"
   "Backend root tracking section.\n\n"
   "** TODO Database Layer\n"
   ":PROPERTIES:\n"
   ":ID: sec-backend-db\n"
   ":CONTRACT_REF: contract.s4-deliverable.v1\n"
   ":OBLIGATION_KIND: gate\n"
   ":REQUIRED_EVIDENCE: ev:db-ok\n"
   ":MIN_TRUST_ROLE: observed-fact\n"
   ":DISCLOSURE_FLOOR: 2\n"
   ":END:\n"
   "- [ ] Verify SQLite WAL schema migration\n\n"
   "*** TODO Migration Rollback Proof\n"
   ":PROPERTIES:\n"
   ":ID: sec-backend-db-mig\n"
   ":CONTRACT_REF: contract.s4-deliverable.v1\n"
   ":OBLIGATION_KIND: gate\n"
   ":REQUIRED_EVIDENCE: ev:mig-ok\n"
   ":MIN_TRUST_ROLE: user-intent\n"
   ":DISCLOSURE_FLOOR: 3\n"
   ":END:\n"
   "- [ ] Confirm reversible migration dry-run\n\n"
   "* TODO Frontend Subsystem\n"
   ":PROPERTIES:\n"
   ":ID: sec-frontend\n"
   ":CONTRACT_REF: contract.s4-deliverable.v1\n"
   ":OBLIGATION_KIND: gate\n"
   ":REQUIRED_EVIDENCE: ev:frontend-ok\n"
   ":MIN_TRUST_ROLE: observed-fact\n"
   ":DISCLOSURE_FLOOR: 2\n"
   ":END:\n"
   "Frontend root tracking section.\n\n"
   "** TODO Workbench UI Panel\n"
   ":PROPERTIES:\n"
   ":ID: sec-frontend-ui\n"
   ":CONTRACT_REF: contract.s4-deliverable.v1\n"
   ":OBLIGATION_KIND: gate\n"
   ":REQUIRED_EVIDENCE: ev:ui-ok\n"
   ":MIN_TRUST_ROLE: observed-fact\n"
   ":DISCLOSURE_FLOOR: 2\n"
   ":END:\n"
   "- [ ] Render progressive Org disclosure badges\n"))

(def leased-mission-org
  (string-append
   ":PROPERTIES:\n"
   ":ID: leased-mission-root\n"
   ":CONTRACT_ID: context.governance.rules.v1\n"
   ":CONTRACT_REVISION: 1\n"
   ":PROJECT_ID: agentic-ai-lab\n"
   ":FLEET_ID: fleet-lease\n"
   ":END:\n"
   "#+title: Leased Multi-Worktree Mission\n\n"
   "* TODO Backend Subsystem\n"
   ":PROPERTIES:\n"
   ":ID: sec-backend\n"
   ":CONTRACT_REF: contract.s4-deliverable.v1\n"
   ":OBLIGATION_KIND: gate\n"
   ":REQUIRED_EVIDENCE: ev:backend-ok\n"
   ":MIN_TRUST_ROLE: observed-fact\n"
   ":OWNER_ACTOR: agent/backend-owner\n"
   ":CLAIM_STATE: claimed-active\n"
   ":CLAIM_LEASE_EPOCH: 1\n"
   ":CLAIM_HEARTBEAT_AT: 100\n"
   ":CLAIM_TTL_SEC: 120\n"
   ":CLAIM_WORKTREE: wt/backend\n"
   ":END:\n"
   "Actively leased parent subtree.\n\n"
   "** TODO Database Layer\n"
   ":PROPERTIES:\n"
   ":ID: sec-backend-db\n"
   ":CONTRACT_REF: contract.s4-deliverable.v1\n"
   ":OBLIGATION_KIND: gate\n"
   ":REQUIRED_EVIDENCE: ev:db-ok\n"
   ":MIN_TRUST_ROLE: observed-fact\n"
   ":END:\n"
   "- [ ] Verify leased child item\n"))

(def fleet-policy-layer
  (make-org-context-layer "policies/fleet-contract" role: 'policy source-path: "policies/fleet-contract.org"))

(def fleet-mission-layer
  (extend-org-context-layer fleet-policy-layer "work/fleet-mission" source-path: "work/fleet-mission.org"))

(def leased-mission-layer
  (extend-org-context-layer fleet-policy-layer "work/leased-mission" source-path: "work/leased-mission.org"))

(def graph-engine-org-fleet-concurrent-writeback-test
  (test-suite "Stage 4: Multi-Actor Concurrent Org Writeback, ASCENT Overlap/Lease Algebra & Import-Epoch Consistency"

    (yuanxu-test-case "1. Disjoint-anchor concurrent worktree writebacks commute deterministically and project Marlin dispatch"
      (let* ((resolver (make-memory-org-source-resolver
                        (list (cons "policies/fleet-contract.org" fleet-contract-org)
                              (cons "work/fleet-mission.org" fleet-mission-org))))
             (ig (resolve-org-context-layers fleet-mission-layer resolver))
             (imp-dig (.ref ig 'layer-digest))
             (doc-dig (compute-org-document-digest "work/fleet-mission.org" fleet-mission-org))
             (actor-be (make-fleet-actor "task-be" "wt/backend"))
             (actor-fe (make-fleet-actor "task-fe" "wt/frontend"))
             (new-gate (make-org-section-spec
                        1 "Telemetry Audit Gate"
                        todo: "TODO"
                        properties: '(("ID" . "sec-telemetry")
                                      ("CONTRACT_REF" . "contract.s4-deliverable.v1")
                                      ("OBLIGATION_KIND" . "gate")
                                      ("REQUIRED_EVIDENCE" . "ev:telemetry-ok")
                                      ("MIN_TRUST_ROLE" . "observed-fact")
                                      ("DISCLOSURE_FLOOR" . "2"))
                        body: "Added concurrently by backend worktree actor."))
             (prop-be (make-org-worktree-writeback-proposal
                       "agent/backend" "task-be" "wt/backend" 1
                       "work/fleet-mission.org" doc-dig
                       (list (org-edit-set-checkbox "sec-backend-db" 0 #t)
                             (org-edit-append-section new-gate))
                       base-import-digest: imp-dig
                       proposer-role: 'model-proposal))
             (prop-fe (make-org-worktree-writeback-proposal
                       "agent/frontend" "task-fe" "wt/frontend" 1
                       "work/fleet-mission.org" doc-dig
                       (list (org-edit-set-checkbox "sec-frontend-ui" 0 #t))
                       base-import-digest: imp-dig
                       proposer-role: 'model-proposal))
             ;; Rebase in BOTH submission orders (A, B) and (B, A) -> Slice 64 commutativity!
             (rec-ab (reconcile-concurrent-org-writebacks
                      "work/fleet-mission.org" fleet-mission-org (list prop-be prop-fe)
                      live-actors: (list actor-be actor-fe)
                      source-resolver: resolver
                      context-layer: fleet-mission-layer
                      live-import-digest: imp-dig))
             (rec-ba (reconcile-concurrent-org-writebacks
                      "work/fleet-mission.org" fleet-mission-org (list prop-fe prop-be)
                      live-actors: (list actor-be actor-fe)
                      source-resolver: resolver
                      context-layer: fleet-mission-layer
                      live-import-digest: imp-dig))
             (next-txt (.ref rec-ab 'next-org-text))
             (handoff (.ref rec-ab 'marlin-handoff))
             (cedar (make-graph-cedar-handoff "pol/s4-wb" "permit(principal, action, resource);" "trunk-task-be"))
             (sbx (admit-graph-nono-sandbox has-untrusted-input?: #f has-private-data?: #f))
             (disp (make-graph-marlin-dispatch
                    actor-be
                    operation: 'commit-org-writeback
                    cedar-handoff: cedar
                    sandbox-admission: sbx
                    org-writeback-handoff: handoff
                    substrate-target: 'marlin-store))
             (env (.ref disp 'envelope))
             (abi-alist (graph-marlin-dispatch->alist env))
             (c-vec (graph-marlin-dispatch->c-abi-vector env)))
        (check (org-worktree-writeback-proposal? prop-be) => #t)
        (check (org-fleet-rebase-receipt? rec-ab) => #t)
        (check (.ref rec-ab 'accepted?) => #t)
        (check (.ref rec-ab 'reason) => 'org-fleet-rebase-admitted)
        (check (.ref rec-ab 'applied-actor-ids) => '("agent/backend" "agent/frontend"))
        (check (.ref rec-ba 'reason) => 'org-fleet-rebase-admitted)
        (check (.ref rec-ba 'accepted?) => #t)
        ;; Exact commutativity / canonical determinism across submission permutations!
        (check (.ref rec-ab 'after-digest) => (.ref rec-ba 'after-digest))
        (check next-txt => (.ref rec-ba 'next-org-text))
        (check (and (string-contains next-txt "- [X] Verify SQLite WAL schema migration") #t) => #t)
        (check (and (string-contains next-txt "- [X] Render progressive Org disclosure badges") #t) => #t)
        (check (and (string-contains next-txt ":ID: sec-telemetry") #t) => #t)
        (check (org-writeback-receipt? (.ref rec-ab 'final-writeback-receipt)) => #t)
        (check (.ref handoff 'runtime-executed?) => #f)
        (check (.ref handoff 'handoff-required?) => #t)
        ;; Unified MarlinDispatchEnvelope projection
        (check (.ref disp 'admitted?) => #t)
        (check (marlin-dispatch-envelope? env) => #t)
        (check (no-poo-objects-in-alist? abi-alist) => #t)
        (check (cdr (assq 'operation abi-alist)) => 'commit-org-writeback)
        (check (cdr (assq 'org-writeback-source-path abi-alist)) => "work/fleet-mission.org")
        (check (cdr (assq 'org-writeback-after-digest abi-alist)) => (.ref rec-ab 'after-digest))
        (check (vector-length c-vec) => 7)
        (check (vector-ref c-vec 2) => 'commit-org-writeback)))

    (yuanxu-test-case "2. ASCENT anchor containment rejects same-ID, 3-level ancestor/descendant, level-2 nesting & same-actor races"
      (let* ((resolver (make-memory-org-source-resolver
                        (list (cons "policies/fleet-contract.org" fleet-contract-org)
                              (cons "work/fleet-mission.org" fleet-mission-org))))
             (ig (resolve-org-context-layers fleet-mission-layer resolver))
             (imp-dig (.ref ig 'layer-digest))
             (doc-dig (compute-org-document-digest "work/fleet-mission.org" fleet-mission-org))
             (hier (extract-org-anchor-hierarchy fleet-mission-org))
             (actor-a (make-fleet-actor "task-a" "wt/a"))
             (actor-b (make-fleet-actor "task-b" "wt/b"))
             ;; 2a. Exact same :ID: collision
             (p-same-a (make-org-worktree-writeback-proposal
                        "agent/a" "task-a" "wt/a" 1 "work/fleet-mission.org" doc-dig
                        (list (org-edit-set-checkbox "sec-backend-db" 0 #t))
                        base-import-digest: imp-dig))
             (p-same-b (make-org-worktree-writeback-proposal
                        "agent/b" "task-b" "wt/b" 1 "work/fleet-mission.org" doc-dig
                        (list (org-edit-upsert-properties "sec-backend-db" '(("NOTE" . "b")) #f))
                        base-import-digest: imp-dig))
             (rec-same (reconcile-concurrent-org-writebacks
                        "work/fleet-mission.org" fleet-mission-org (list p-same-a p-same-b)
                        live-actors: (list actor-a actor-b)
                        source-resolver: resolver context-layer: fleet-mission-layer live-import-digest: imp-dig))
             ;; 2b. 3-level ancestor/descendant overlap (sec-backend contains sec-backend-db contains sec-backend-db-mig!)
             (p-anc (make-org-worktree-writeback-proposal
                     "agent/a" "task-a" "wt/a" 1 "work/fleet-mission.org" doc-dig
                     (list (org-edit-upsert-properties "sec-backend" '(("OWNER_NOTE" . "top")) #f))
                     base-import-digest: imp-dig))
             (p-desc (make-org-worktree-writeback-proposal
                      "agent/b" "task-b" "wt/b" 1 "work/fleet-mission.org" doc-dig
                      (list (org-edit-set-checkbox "sec-backend-db-mig" 0 #t))
                      base-import-digest: imp-dig))
             (rec-tree (reconcile-concurrent-org-writebacks
                        "work/fleet-mission.org" fleet-mission-org (list p-anc p-desc)
                        live-actors: (list actor-a actor-b)
                        source-resolver: resolver context-layer: fleet-mission-layer live-import-digest: imp-dig))
             ;; 2c. Level-2 append-section nesting hazard colliding with edit to last section (`sec-frontend-ui`)
             (p-last-edit (make-org-worktree-writeback-proposal
                           "agent/a" "task-a" "wt/a" 1 "work/fleet-mission.org" doc-dig
                           (list (org-edit-set-checkbox "sec-frontend-ui" 0 #t))
                           base-import-digest: imp-dig))
             (p-lvl2-append (make-org-worktree-writeback-proposal
                             "agent/b" "task-b" "wt/b" 1 "work/fleet-mission.org" doc-dig
                             (list (org-edit-append-section
                                    (make-org-section-spec
                                     2 "Nested Sub-Gate"
                                     todo: "TODO"
                                     properties: '(("ID" . "sec-nested-sub")
                                                   ("CONTRACT_REF" . "contract.s4-deliverable.v1")
                                                   ("REQUIRED_EVIDENCE" . "ev:sub")))))
                             base-import-digest: imp-dig))
             (rec-nest (reconcile-concurrent-org-writebacks
                        "work/fleet-mission.org" fleet-mission-org (list p-last-edit p-lvl2-append)
                        live-actors: (list actor-a actor-b)
                        source-resolver: resolver context-layer: fleet-mission-layer live-import-digest: imp-dig))
             ;; 2d. Same actor-id submitting two racing tasks on the same anchor!
             (p-race-1 (make-org-worktree-writeback-proposal
                        "agent/same" "task-a" "wt/a" 1 "work/fleet-mission.org" doc-dig
                        (list (org-edit-set-checkbox "sec-backend-db" 0 #t))
                        base-import-digest: imp-dig))
             (p-race-2 (make-org-worktree-writeback-proposal
                        "agent/same" "task-b" "wt/b" 1 "work/fleet-mission.org" doc-dig
                        (list (org-edit-upsert-properties "sec-backend-db" '(("K" . "v")) #f))
                        base-import-digest: imp-dig))
             (rec-race (reconcile-concurrent-org-writebacks
                        "work/fleet-mission.org" fleet-mission-org (list p-race-1 p-race-2)
                        live-actors: (list actor-a actor-b)
                        source-resolver: resolver context-layer: fleet-mission-layer live-import-digest: imp-dig)))
        ;; Verify exact Orgize span parent edges extracted
        (check (and (member '("sec-backend" . "sec-backend-db") (.ref hier 'parent-edges)) #t) => #t)
        (check (and (member '("sec-backend-db" . "sec-backend-db-mig") (.ref hier 'parent-edges)) #t) => #t)
        ;; 2a
        (check (.ref rec-same 'accepted?) => #f)
        (check (.ref rec-same 'reason) => 'concurrent-anchor-overlap)
        (check (.ref rec-same 'next-org-text) => #f)
        (check (length (.ref rec-same 'blocker-escalations)) => 2)
        ;; 2b (3-level transitive ASCENT overlap!)
        (check (.ref rec-tree 'accepted?) => #f)
        (check (.ref rec-tree 'reason) => 'concurrent-anchor-overlap)
        (check (pair? (.ref (.ref rec-tree 'conflict-report) 'concurrent-conflicts)) => #t)
        ;; 2c (level-2 append nesting conflict!)
        (check (.ref rec-nest 'accepted?) => #f)
        (check (.ref rec-nest 'reason) => 'concurrent-anchor-overlap)
        ;; 2d (same-actor racing tasks!)
        (check (.ref rec-race 'accepted?) => #f)
        (check (.ref rec-race 'reason) => 'concurrent-anchor-overlap)))

    (yuanxu-test-case "3. Active foreign lease blocks descendant subtree writes until lease expires, while owner succeeds"
      (let* ((resolver (make-memory-org-source-resolver
                        (list (cons "policies/fleet-contract.org" fleet-contract-org)
                              (cons "work/leased-mission.org" leased-mission-org))))
             (ig (resolve-org-context-layers leased-mission-layer resolver))
             (imp-dig (.ref ig 'layer-digest))
             (doc-dig (compute-org-document-digest "work/leased-mission.org" leased-mission-org))
             (leases-active (extract-org-active-leases leased-mission-org 150))
             (leases-expired (extract-org-active-leases leased-mission-org 250))
             (actor-foreign (make-fleet-actor "task-foreign" "wt/frontend"))
             (actor-owner (make-fleet-actor "task-owner" "wt/backend"))
             (prop-foreign (make-org-worktree-writeback-proposal
                            "agent/frontend-worker" "task-foreign" "wt/frontend" 1
                            "work/leased-mission.org" doc-dig
                            (list (org-edit-set-checkbox "sec-backend-db" 0 #t))
                            base-import-digest: imp-dig))
             (prop-owner (make-org-worktree-writeback-proposal
                          "agent/backend-owner" "task-owner" "wt/backend" 1
                          "work/leased-mission.org" doc-dig
                          (list (org-edit-set-checkbox "sec-backend-db" 0 #t))
                          base-import-digest: imp-dig))
             ;; Active lease at now=150 blocks foreign actor editing child `sec-backend-db`!
             (rec-foreign-blocked (reconcile-concurrent-org-writebacks
                                   "work/leased-mission.org" leased-mission-org (list prop-foreign)
                                   live-actors: (list actor-foreign)
                                   source-resolver: resolver context-layer: leased-mission-layer live-import-digest: imp-dig now: 150))
             ;; Active lease at now=150 allows legitimate owner!
             (rec-owner-ok (reconcile-concurrent-org-writebacks
                            "work/leased-mission.org" leased-mission-org (list prop-owner)
                            live-actors: (list actor-owner)
                            source-resolver: resolver context-layer: leased-mission-layer live-import-digest: imp-dig now: 150))
             ;; Expired lease at now=250 admits foreign actor!
             (rec-expired-ok (reconcile-concurrent-org-writebacks
                              "work/leased-mission.org" leased-mission-org (list prop-foreign)
                              live-actors: (list actor-foreign)
                              source-resolver: resolver context-layer: leased-mission-layer live-import-digest: imp-dig now: 250)))
        (check (length leases-active) => 1)
        (check (length leases-expired) => 0)
        (check (.ref rec-foreign-blocked 'accepted?) => #f)
        (check (.ref rec-foreign-blocked 'reason) => 'anchor-lease-conflict)
        (check (pair? (.ref (.ref rec-foreign-blocked 'conflict-report) 'lease-conflicts)) => #t)
        (check (.ref rec-owner-ok 'accepted?) => #t)
        (check (.ref rec-expired-ok 'accepted?) => #t)))

    (yuanxu-test-case "4. Fencing-epoch pivot, worktree mismatch, detached actor, stale import digest & premature DONE all fail closed"
      (let* ((resolver (make-memory-org-source-resolver
                        (list (cons "policies/fleet-contract.org" fleet-contract-org)
                              (cons "work/fleet-mission.org" fleet-mission-org))))
             (ig (resolve-org-context-layers fleet-mission-layer resolver))
             (imp-dig (.ref ig 'layer-digest))
             (doc-dig (compute-org-document-digest "work/fleet-mission.org" fleet-mission-org))
             ;; Mid-flight C4 trunk steering bumps fencing-epoch 1 -> 2
             (actor0 (make-fleet-actor "task-be" "wt/backend"))
             (actor-pivoted (.ref (steer-task-actor
                                   actor0 (make-steering-message "s-piv" 'trunk "Pivot" c4-priority: 0))
                                  'actor))
             (actor-detached (make-fleet-actor "task-det" "wt/detached" 'detached))
             ;; 4a. Stale fencing epoch (1 vs live 2)
             (p-stale-ep (make-org-worktree-writeback-proposal
                          "agent/be" "task-be" "wt/backend" 1
                          "work/fleet-mission.org" doc-dig
                          (list (org-edit-set-checkbox "sec-backend-db" 0 #t))
                          base-import-digest: imp-dig))
             (r-stale-ep (reconcile-concurrent-org-writebacks
                          "work/fleet-mission.org" fleet-mission-org (list p-stale-ep)
                          live-actors: (list actor-pivoted)
                          source-resolver: resolver context-layer: fleet-mission-layer live-import-digest: imp-dig))
             ;; 4b. Worktree mismatch
             (p-bad-wt (make-org-worktree-writeback-proposal
                        "agent/be" "task-be" "wt/rogue" 2
                        "work/fleet-mission.org" doc-dig
                        (list (org-edit-set-checkbox "sec-backend-db" 0 #t))
                        base-import-digest: imp-dig))
             (r-bad-wt (reconcile-concurrent-org-writebacks
                        "work/fleet-mission.org" fleet-mission-org (list p-bad-wt)
                        live-actors: (list actor-pivoted)
                        source-resolver: resolver context-layer: fleet-mission-layer live-import-digest: imp-dig))
             ;; 4c. Detached actor forbidden
             (p-det (make-org-worktree-writeback-proposal
                     "agent/det" "task-det" "main" 1
                     "work/fleet-mission.org" doc-dig
                     (list (org-edit-set-checkbox "sec-backend-db" 0 #t))
                     base-import-digest: imp-dig))
             (r-det (reconcile-concurrent-org-writebacks
                     "work/fleet-mission.org" fleet-mission-org (list p-det)
                     live-actors: (list actor-detached)
                     source-resolver: resolver context-layer: fleet-mission-layer live-import-digest: imp-dig))
             ;; 4d. Stale cross-file OrgImportGraph digest
             (p-stale-imp (make-org-worktree-writeback-proposal
                           "agent/be" "task-be" "wt/backend" 2
                           "work/fleet-mission.org" doc-dig
                           (list (org-edit-set-checkbox "sec-backend-db" 0 #t))
                           base-import-digest: "sha256:outdated-policy-digest"))
             (r-stale-imp (reconcile-concurrent-org-writebacks
                           "work/fleet-mission.org" fleet-mission-org (list p-stale-imp)
                           live-actors: (list actor-pivoted)
                           source-resolver: resolver context-layer: fleet-mission-layer live-import-digest: imp-dig))
             ;; 4e. Authority escalation above max-proposer-role
             (p-esc (make-org-worktree-writeback-proposal
                     "agent/be" "task-be" "wt/backend" 2
                     "work/fleet-mission.org" doc-dig
                     (list (org-edit-set-checkbox "sec-backend-db" 0 #t))
                     base-import-digest: imp-dig
                     proposer-role: 'system-policy))
             (r-esc (reconcile-concurrent-org-writebacks
                     "work/fleet-mission.org" fleet-mission-org (list p-esc)
                     live-actors: (list actor-pivoted)
                     source-resolver: resolver context-layer: fleet-mission-layer live-import-digest: imp-dig
                     max-proposer-role: 'observed-fact))
             ;; 4f. Premature DONE forgery during multi-actor rebase -> atomic rejection!
             (actor-fe (make-fleet-actor "task-fe" "wt/frontend"))
             (p-ok-fe (make-org-worktree-writeback-proposal
                       "agent/fe" "task-fe" "wt/frontend" 1
                       "work/fleet-mission.org" doc-dig
                       (list (org-edit-set-checkbox "sec-frontend-ui" 0 #t))
                       base-import-digest: imp-dig))
             (p-forge-done (make-org-worktree-writeback-proposal
                            "agent/be" "task-be" "wt/backend" 2
                            "work/fleet-mission.org" doc-dig
                            (list (org-edit-set-todo "sec-backend-db-mig" "DONE"))
                            base-import-digest: imp-dig
                            proposer-role: 'model-proposal))
             (r-forge (reconcile-concurrent-org-writebacks
                       "work/fleet-mission.org" fleet-mission-org (list p-ok-fe p-forge-done)
                       live-actors: (list actor-pivoted actor-fe)
                       source-resolver: resolver context-layer: fleet-mission-layer live-import-digest: imp-dig)))
        (check (.ref r-stale-ep 'accepted?) => #f)
        (check (.ref r-stale-ep 'reason) => 'stale-fencing-epoch)
        (check (.ref r-bad-wt 'accepted?) => #f)
        (check (.ref r-bad-wt 'reason) => 'worktree-mismatch)
        (check (.ref r-det 'accepted?) => #f)
        (check (.ref r-det 'reason) => 'detached-actor-cannot-write-org)
        (check (.ref r-stale-imp 'accepted?) => #f)
        (check (.ref r-stale-imp 'reason) => 'stale-import-graph-digest)
        (check (.ref r-esc 'accepted?) => #f)
        (check (.ref r-esc 'reason) => 'proposer-role-escalation-blocked)
        (check (.ref r-forge 'accepted?) => #f)
        (check (.ref r-forge 'reason) => 'premature-done-transition-blocked)
        (check (.ref r-forge 'next-org-text) => #f)
        (check (.ref r-forge 'applied-actor-ids) => '())))

    (yuanxu-test-case "5. ASCENT selective upstream invalidation isolates independent actors and archive gate fails closed"
      (let* ((base-policy
              (string-append
               ":PROPERTIES:\n:ID: base-pol-root\n:CONTRACT_ID: context.governance.rules.v1\n"
               ":CONTRACT_REVISION: 1\n:PROJECT_ID: agentic-ai-lab\n:END:\n#+title: Base Policy\n"))
             (other-policy
              (string-append
               ":PROPERTIES:\n:ID: other-pol-root\n:CONTRACT_ID: context.governance.rules.v1\n"
               ":CONTRACT_REVISION: 1\n:PROJECT_ID: agentic-ai-lab\n:END:\n#+title: Other Policy\n"))
             (mid-rules
              (string-append
               ":PROPERTIES:\n:ID: mid-rules-root\n:CONTRACT_ID: context.governance.rules.v1\n"
               ":CONTRACT_REVISION: 1\n:PROJECT_ID: agentic-ai-lab\n:END:\n#+title: Mid Rules\n"))
             (svc-a-org
              (string-append
               ":PROPERTIES:\n:ID: svc-a-root\n:CONTRACT_ID: context.governance.rules.v1\n"
               ":CONTRACT_REVISION: 1\n:PROJECT_ID: agentic-ai-lab\n:END:\n#+title: Service A\n"))
             (svc-b-org
              (string-append
               ":PROPERTIES:\n:ID: svc-b-root\n:CONTRACT_ID: context.governance.rules.v1\n"
               ":CONTRACT_REVISION: 1\n:PROJECT_ID: agentic-ai-lab\n:END:\n#+title: Service B\n"))
             (indep-org
              (string-append
               ":PROPERTIES:\n:ID: indep-root\n:CONTRACT_ID: context.governance.rules.v1\n"
               ":CONTRACT_REVISION: 1\n:PROJECT_ID: agentic-ai-lab\n:END:\n#+title: Independent\n"))
             (resolver (make-memory-org-source-resolver
                        (list (cons "policies/base-contract.org" base-policy)
                              (cons "policies/other-contract.org" other-policy)
                              (cons "shared/mid-rules.org" mid-rules)
                              (cons "work/svc-a.org" svc-a-org)
                              (cons "work/svc-b.org" svc-b-org)
                              (cons "work/indep.org" indep-org))))
             (l-base (make-org-context-layer "policies/base-contract" role: 'policy source-path: "policies/base-contract.org"))
             (l-other (make-org-context-layer "policies/other-contract" role: 'policy source-path: "policies/other-contract.org"))
             (l-mid (extend-org-context-layer l-base "shared/mid-rules" source-path: "shared/mid-rules.org"))
             (l-svc-a (extend-org-context-layer l-mid "work/svc-a" source-path: "work/svc-a.org"))
             (l-svc-b (extend-org-context-layer l-base "work/svc-b" source-path: "work/svc-b.org"))
             (l-indep (extend-org-context-layer l-other "work/indep" source-path: "work/indep.org"))
             (ig-a (resolve-org-context-layers l-svc-a resolver))
             (ig-b (resolve-org-context-layers l-svc-b resolver))
             (ig-i (resolve-org-context-layers l-indep resolver))
             (inv-rep (propagate-upstream-org-change
                       (list (.o (actor-id := "agent/svc-a") (task-id := "t-a")
                                 (apex-obligation-id := "ob-a") (import-graph := ig-a))
                             (.o (actor-id := "agent/svc-b") (task-id := "t-b")
                                 (apex-obligation-id := "ob-b") (import-graph := ig-b))
                             (.o (actor-id := "agent/indep") (task-id := "t-i")
                                 (apex-obligation-id := "ob-i") (import-graph := ig-i)))
                       '("policies/base-contract.org")))
             (inv-ids (map (lambda (e) (.ref e 'actor-id)) (.ref inv-rep 'invalidated-actors)))
             ;; Archive Gate checks (Slice 64 Section 3)
             (clean-actor (make-fleet-actor "task-arch" "wt/arch"))
             (blocked-actor (.ref (enter-task-actor-detour clean-actor 'blocker-active "blk-1") 'actor))
             (clean-g (make-obligation-graph "g-clean" obligations: (list (make-obligation "ob-1"))))
             (defeated-g (make-obligation-graph "g-def" obligations: (list (make-obligation "ob-1" active-defeaters: '("def-x")))))
             (gate-ok (can-archive-org-governed-actor?
                       clean-actor clean-g
                       actor-import-digest: "sha256:d1" live-import-digest: "sha256:d1"))
             (gate-conflict (can-archive-org-governed-actor?
                             clean-actor clean-g
                             pending-org-conflicts: '(conflict-1)))
             (gate-defeater (can-archive-org-governed-actor? clean-actor defeated-g))
             (gate-detour (can-archive-org-governed-actor? blocked-actor clean-g))
             (gate-stale (can-archive-org-governed-actor?
                          clean-actor clean-g
                          actor-import-digest: "sha256:old" live-import-digest: "sha256:new")))
        (check (org-upstream-invalidation-report? inv-rep) => #t)
        ;; Both 2-hop transitive `agent/svc-a` and direct `agent/svc-b` invalidated!
        (check (and (member "agent/svc-a" inv-ids) #t) => #t)
        (check (and (member "agent/svc-b" inv-ids) #t) => #t)
        (check (length (.ref inv-rep 'bitemporal-events)) => 2)
        ;; Independent `agent/indep` strictly untouched!
        (check (.ref inv-rep 'unaffected-actors) => '("agent/indep"))
        ;; Fleet archive gate Fail-Closed checks
        (check (.ref gate-ok 'can-archive?) => #t)
        (check (.ref gate-ok 'blocking-reasons) => '())
        (check (.ref gate-conflict 'can-archive?) => #f)
        (check (and (member 'unresolved-org-writeback-conflicts (.ref gate-conflict 'blocking-reasons)) #t) => #t)
        (check (.ref gate-defeater 'can-archive?) => #f)
        (check (and (member 'active-obligation-defeaters (.ref gate-defeater 'blocking-reasons)) #t) => #t)
        (check (.ref gate-detour 'can-archive?) => #f)
        (check (and (member 'blocker-detour-active (.ref gate-detour 'blocking-reasons)) #t) => #t)
        (check (.ref gate-stale 'can-archive?) => #f)
        (check (and (member 'stale-import-graph-digest (.ref gate-stale 'blocking-reasons)) #t) => #t)))

    (yuanxu-test-case "6. Unified Marlin commit-org-writeback dispatch enforces inert handoff, blocker detour & detached bounds"
      (let* ((actor (make-fleet-actor "task-marlin-wb" "wt/main"))
             (detached (make-fleet-actor "task-det-wb" "wt/det" 'detached))
             (fake-live-handoff (.o (kind := 'agentic-ai-lab.graph-engine.org-writeback-marlin-handoff.v1)
                                    (runtime-executed? := #t)
                                    (alist := '((accepted? . #t)))))
             (rejected-handoff (.o (kind := 'agentic-ai-lab.graph-engine.org-writeback-marlin-handoff.v1)
                                   (runtime-executed? := #f)
                                   (alist := '((accepted? . #f)))))
             (d-missing (make-graph-marlin-dispatch actor operation: 'commit-org-writeback))
             (d-blocker (make-graph-marlin-dispatch actor operation: 'commit-org-writeback detour-mode: 'blocker-active))
             (d-det (make-graph-marlin-dispatch detached operation: 'commit-org-writeback))
             (d-non-inert (make-graph-marlin-dispatch actor operation: 'commit-org-writeback org-writeback-handoff: fake-live-handoff))
             (d-unacc (make-graph-marlin-dispatch actor operation: 'commit-org-writeback org-writeback-handoff: rejected-handoff)))
        (check (.ref d-missing 'admitted?) => #f)
        (check (and (member 'org-writeback-handoff-required (.ref d-missing 'errors)) #t) => #t)
        (check (.ref d-blocker 'admitted?) => #f)
        (check (and (member 'blocker-detour-blocks-org-writeback (.ref d-blocker 'errors)) #t) => #t)
        (check (.ref d-det 'admitted?) => #f)
        (check (and (member 'detached-actor-cannot-write-org (.ref d-det 'errors)) #t) => #t)
        (check (.ref d-non-inert 'admitted?) => #f)
        (check (and (member 'org-writeback-handoff-must-be-inert (.ref d-non-inert 'errors)) #t) => #t)
        (check (.ref d-unacc 'admitted?) => #f)
        (check (and (member 'org-writeback-handoff-not-accepted (.ref d-unacc 'errors)) #t) => #t)))))
