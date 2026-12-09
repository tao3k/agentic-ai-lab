;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Single-Command Typed Host Dispatcher (`org-workspace-commands.ss`).

(import (only-in :clan/poo/object .o .ref .slot? object?)
        (only-in :tao3k/agentic-ai-lab/modules/ai-agentic-context/types
                 agentic-ai-lab-ai-agentic-context-trust-role?)
        (only-in :tao3k/agentic-ai-lab/modules/ai-agentic-context/org-contract/paths
                 normalize-confined-org-path)
        (only-in "../../task-actor.ss" task-actor?)
        (only-in "../../org-temporal-gql-context.ss"
                 +default-org-bitemporal-clock-domain+
                 graph-org-gql-query
                 graph-org-gql-result->wire-alist
                 graph-org-structural-impact
                 graph-org-structural-impact->wire-alist
                 graph-org-temporal-lens-replay
                 graph-org-temporal-replay->wire-alist
                 graph-org-temporal-what-if-fork
                 graph-org-temporal-fork->wire-alist
                 graph-org-temporal-compare-generations
                 graph-org-temporal-compare->wire-alist)
        (only-in "../../org-context-session.ss"
                 org-context-session?
                 org-context-session-apply-edits
                 org-context-session-project-frontier
                 org-context-session->wire-alist
                 org-context-session->json-string)
        (only-in "../../org-hypothesis-turn-packet.ss"
                 build-two-zone-hypothesis-turn-packet)
        (only-in :tao3k/agentic-ai-lab/modules/evidence-assessment/evidence-chain-frontier
                 DefaultEvidenceChainFrontierPolicy
                 reconcile-evidence-chain-frontier)
        (only-in :tao3k/agentic-ai-lab/modules/evidence-assessment/hypothesis-branch-matrix
                 DefaultHypothesisBranchMatrixPolicy
                 evaluate-competing-hypothesis-matrix)
        (only-in :tao3k/agentic-ai-lab/modules/evidence-assessment/hypothesis-journal-projection
                 +default-hypothesis-bitemporal-clock-domain+
                 evaluate-journal-projected-hypothesis-closure)
        (only-in :tao3k/agentic-ai-lab/modules/evidence-assessment/hypothesis-observation-reseal
                 reconcile-observations-and-reseals)
        "org-workspace-cache.ss"
        "org-workspace-journal.ss"
        "org-workspace-session-ops.ss"
        "org-workspace-evidence-rpc.ss"
        "org-workspace-hypothesis-rpc.ss")

(export org-workspace-host-command)

(def (org-workspace-host-command
      command
      workspace-root
      entry-rel-path
      context-layer: (context-layer #f)
      journal: (journal #f)
      actor: (actor #f)
      cedar-handoff: (cedar-handoff #f)
      sandbox-admission: (sandbox-admission #f)
      evidence: (evidence '())
      case-signals: (case-signals '())
      focus-property-ids: (focus-property-ids '())
      proposer-role: (proposer-role 'observed-fact)
      cut: (cut 1)
      proposals: (proposals '())
      live-actors: (live-actors '())
      node-id: (node-id #f)
      actor-id: (actor-id #f)
      from-actor-id: (from-actor-id #f)
      next-actor-id: (next-actor-id #f)
      worktree: (worktree "wt/main")
      lease-epoch: (lease-epoch 1)
      custody-oid: (custody-oid "custody:transfer")
      now: (now 0)
      ttl: (ttl 120)
      entry-paths: (entry-paths '())
      updated-paths: (updated-paths '())
      edit-ops: (edit-ops '())
      drill-downs: (drill-downs '())
      viewer-actor-id: (viewer-actor-id #f)
      max-disclosed-bytes: (max-disclosed-bytes #f)
      external-attestations: (external-attestations '())
      query-valid-time: (query-valid-time #f)
      query-knowledge-time: (query-knowledge-time #f)
      bitemporal-mutations: (bitemporal-mutations '())
      ledger-mode: (ledger-mode 'inline)
      gql-element-kind: (gql-element-kind "headline")
      gql-relation: (gql-relation #f)
      gql-where-field: (gql-where-field #f)
      gql-where-op: (gql-where-op "exact")
      gql-where-value: (gql-where-value #f)
      gql-bound: (gql-bound 128)
      impact-changed-ids: (impact-changed-ids '())
      impact-relations: (impact-relations '(DEPENDS_ON PARENT_OF EVOLVED_FROM))
      impact-direction: (impact-direction 'dependents)
      mutation-id: (mutation-id #f)
      mutation-subject: (mutation-subject #f)
      mutation-clock-domain: (mutation-clock-domain +default-org-bitemporal-clock-domain+)
      replay-root-event-id: (replay-root-event-id #f)
      replay-start-valid-time: (replay-start-valid-time 0)
      replay-end-valid-time: (replay-end-valid-time 0)
      replay-as-of-knowledge-time: (replay-as-of-knowledge-time 0)
      replay-horizon: (replay-horizon 16)
      replay-closed?: (replay-closed? #t)
      fork-name: (fork-name "what-if")
      hypothetical-events: (hypothetical-events '())
      compare-before-count: (compare-before-count 1)
      compare-after-count: (compare-after-count #f)
      prior-entries: (prior-entries '())
      subject-states: (subject-states '())
      candidate-subjects: (candidate-subjects '())
      requested-subjects: (requested-subjects '())
      frontier-policy: (frontier-policy DefaultEvidenceChainFrontierPolicy)
      evidence-nodes: (evidence-nodes '())
      competing-hypotheses: (competing-hypotheses '())
      branch-proposals: (branch-proposals '())
      hypothesis-matrix-policy: (hypothesis-matrix-policy DefaultHypothesisBranchMatrixPolicy)
      evidence-seals: (evidence-seals '())
      branch-costs: (branch-costs '())
      query-clock-domain: (query-clock-domain +default-hypothesis-bitemporal-clock-domain+)
      drill-down-hypothesis-ids: (drill-down-hypothesis-ids '())
      session-cache: (session-cache #f))
  (case command
    ((inspect reconcile)
     (let* ((j-atts (if journal (load-journal-entry-attestations journal entry-rel-path) '()))
            (j-muts (if journal (load-journal-entry-mutations journal entry-rel-path) '()))
            (eff-atts (append j-atts external-attestations))
            (eff-muts (append j-muts bitemporal-mutations))
            (sess (open-org-workspace-session
                   workspace-root entry-rel-path
                   context-layer: context-layer
                   evidence: evidence
                   case-signals: case-signals
                   focus-property-ids: focus-property-ids
                   drill-downs: drill-downs
                   viewer-actor-id: viewer-actor-id
                   max-disclosed-bytes: max-disclosed-bytes
                   external-attestations: eff-atts
                   query-valid-time: query-valid-time
                   query-knowledge-time: query-knowledge-time
                   bitemporal-mutations: eff-muts
                   ledger-mode: ledger-mode
                   cut: cut
                   session-cache: session-cache)))
       (.o (kind := 'agentic-ai-lab.graph-engine.org-workspace-command-result.v1)
           (command)
           (ok? := #t)
           (session := sess)
           (wire-alist := (org-context-session->wire-alist sess))
           (json-output := (org-context-session->json-string sess)))))
    ((gql-query)
     (let* ((sess (open-org-workspace-session
                   workspace-root entry-rel-path
                   context-layer: context-layer
                   cut: cut
                   session-cache: session-cache))
            (elem-graph (.ref (.ref sess 'compiled-context-graph) 'org-element-graph))
            (gres (graph-org-gql-query
                   elem-graph
                   element-kind: gql-element-kind
                   relation: gql-relation
                   where-field: gql-where-field
                   where-op: gql-where-op
                   where-value: gql-where-value
                   bound: gql-bound))
            (wire (graph-org-gql-result->wire-alist gres))
            (jout (encode-host-json
                   (list->hash-table
                    (list (cons "ok" #t)
                          (cons "command" "gql-query")
                          (cons "entry_path" (.ref sess 'entry-path))
                          (cons "element_kind" (.ref gres 'element-kind))
                          (cons "gql" (.ref gres 'gql))
                          (cons "row_count" (.ref gres 'row-count))
                          (cons "rows" (.ref gres 'rows))
                          (cons "matched_nodes"
                                (map (lambda (al)
                                       (list->hash-table
                                        (map (lambda (kv) (cons (symbol->string (car kv)) (cdr kv))) al)))
                                     (.ref gres 'matched-nodes)))
                          (cons "element_space_revision" (.ref gres 'element-space-revision))
                          (cons "action_authorized" #f))))))
       (.o (kind := 'agentic-ai-lab.graph-engine.org-workspace-command-result.v1)
           (command)
           (ok? := #t)
           (session := sess)
           (gql-result := gres)
           (wire-alist := wire)
           (json-output := jout))))
    ((structural-impact)
     (let* ((sess (open-org-workspace-session
                   workspace-root entry-rel-path
                   context-layer: context-layer
                   cut: cut
                   session-cache: session-cache))
            (elem-graph (.ref (.ref sess 'compiled-context-graph) 'org-element-graph))
            (ires (graph-org-structural-impact
                   elem-graph
                   impact-changed-ids
                   relations: impact-relations
                   direction: impact-direction))
            (wire (graph-org-structural-impact->wire-alist ires))
            (jout (encode-host-json
                   (list->hash-table
                    (list (cons "ok" #t)
                          (cons "command" "structural-impact")
                          (cons "entry_path" (.ref sess 'entry-path))
                          (cons "status" (symbol->string (.ref ires 'status)))
                          (cons "direction" (symbol->string (.ref ires 'direction)))
                          (cons "selected_relations" (map symbol->string (.ref ires 'selected-relations)))
                          (cons "changed_property_ids" (.ref ires 'changed-property-ids))
                          (cons "affected_property_ids" (.ref ires 'affected-property-ids))
                          (cons "trajectories"
                                (map (lambda (al)
                                       (list->hash-table
                                        (map (lambda (kv) (cons (symbol->string (car kv)) (cdr kv))) al)))
                                     (.ref ires 'trajectories)))
                          (cons "unresolved_edge_count" (.ref ires 'unresolved-edge-count))
                          (cons "action_authorized" #f))))))
       (.o (kind := 'agentic-ai-lab.graph-engine.org-workspace-command-result.v1)
           (command)
           (ok? := #t)
           (session := sess)
           (impact-result := ires)
           (wire-alist := wire)
           (json-output := jout))))
    ((record-mutation)
     (unless (and journal (string? mutation-id) (string? mutation-subject)
                  (fixnum? query-valid-time) (fixnum? query-knowledge-time))
       (error "org-workspace-host-command 'record-mutation requires journal, mutation-id, subject, valid-time, knowledge-time"))
     (let* ((rec (append-journal-entry-mutation!
                  journal entry-rel-path mutation-id mutation-subject
                  query-valid-time query-knowledge-time
                  clock-domain: mutation-clock-domain))
            (canonical-entry (normalize-confined-org-path "" entry-rel-path))
            (jout (encode-host-json
                   (list->hash-table
                    (list (cons "ok" #t)
                          (cons "command" "record-mutation")
                          (cons "entry_path" canonical-entry)
                          (cons "recorded" (.ref rec 'recorded?))
                          (cons "changed" (.ref rec 'changed?))
                          (cons "mutation_id" (.ref rec 'mutation-id))
                          (cons "subject" (.ref rec 'subject))
                          (cons "total_mutations" (.ref rec 'total-mutations))
                          (cons "causal_event_id" (.ref rec 'causal-event-id))
                          (cons "action_authorized" #f))))))
       (.o (kind := 'agentic-ai-lab.graph-engine.org-workspace-command-result.v1)
           (command)
           (ok? := #t)
           (record-result := rec)
           (json-output := jout))))
    ((temporal-replay)
     (unless journal
       (error "org-workspace-host-command 'temporal-replay requires journal"))
     (let* ((canonical-entry (normalize-confined-org-path "" entry-rel-path))
            (events (load-journal-causal-events journal canonical-entry))
            (root-eid (or replay-root-event-id
                          (and (pair? events) (.ref (car events) 'event-id))))
            (_check (unless (string? root-eid)
                      (error "No causal events recorded in Journal for temporal-replay" canonical-entry)))
            (rres (graph-org-temporal-lens-replay
                   canonical-entry events root-eid
                   replay-start-valid-time replay-end-valid-time replay-as-of-knowledge-time
                   horizon: replay-horizon
                   closed?: replay-closed?))
            (wire (graph-org-temporal-replay->wire-alist rres))
            (ev-wire
             (map (lambda (ev)
                    (list->hash-table
                     (list (cons "event_id" (.ref ev 'event-id))
                           (cons "obligation_id" (.ref ev 'obligation-id))
                           (cons "event_kind" (symbol->string (.ref ev 'event-kind)))
                           (cons "logical_position" (.ref ev 'logical-position))
                           (cons "parent_ids" (.ref ev 'parent-ids))
                           (cons "valid_time" (.ref ev 'valid-time))
                           (cons "knowledge_time" (.ref ev 'knowledge-time)))))
                  events))
            (jout (encode-host-json
                   (list->hash-table
                    (list (cons "ok" #t)
                          (cons "command" "temporal-replay")
                          (cons "entry_path" canonical-entry)
                          (cons "root_event_id" (.ref rres 'root-event-id))
                          (cons "start_valid_time" (.ref rres 'start-valid-time))
                          (cons "end_valid_time" (.ref rres 'end-valid-time))
                          (cons "as_of_knowledge_time" (.ref rres 'as-of-knowledge-time))
                          (cons "horizon" (.ref rres 'horizon))
                          (cons "closed" (.ref rres 'closed?))
                          (cons "status" (symbol->string (.ref rres 'status)))
                          (cons "verification" (symbol->string (.ref rres 'verification)))
                          (cons "reachable_rows" (.ref rres 'reachable-rows))
                          (cons "evidence_verdicts" (map symbol->string (.ref rres 'evidence-verdicts)))
                          (cons "cut_complete" (.ref rres 'cut-complete?))
                          (cons "event_count" (.ref rres 'event-count))
                          (cons "causal_events" ev-wire)
                          (cons "action_authorized" #f))))))
       (.o (kind := 'agentic-ai-lab.graph-engine.org-workspace-command-result.v1)
           (command)
           (ok? := #t)
           (replay-result := rres)
           (wire-alist := wire)
           (json-output := jout))))
    ((temporal-fork)
     (unless journal
       (error "org-workspace-host-command 'temporal-fork requires journal"))
     (let* ((canonical-entry (normalize-confined-org-path "" entry-rel-path))
            (events (load-journal-causal-events journal canonical-entry))
            (root-eid (or replay-root-event-id
                          (and (pair? events) (.ref (car events) 'event-id))))
            (_check (unless (string? root-eid)
                      (error "No causal events recorded in Journal for temporal-fork" canonical-entry)))
            (fres (graph-org-temporal-what-if-fork
                   canonical-entry events hypothetical-events fork-name root-eid
                   replay-start-valid-time replay-end-valid-time replay-as-of-knowledge-time
                   horizon: replay-horizon
                   closed?: replay-closed?))
            (wire (graph-org-temporal-fork->wire-alist fres))
            (jout (encode-host-json
                   (list->hash-table
                    (list (cons "ok" #t)
                          (cons "command" "temporal-fork")
                          (cons "entry_path" canonical-entry)
                          (cons "fork_name" (.ref fres 'fork-name))
                          (cons "root_event_id" (.ref fres 'root-event-id))
                          (cons "scope_kind" (symbol->string (.ref fres 'scope-kind)))
                          (cons "base_status" (symbol->string (.ref fres 'base-status)))
                          (cons "forked_status" (symbol->string (.ref fres 'forked-status)))
                          (cons "forked_verification" (symbol->string (.ref fres 'forked-verification)))
                          (cons "base_reachable_rows" (.ref fres 'base-reachable-rows))
                          (cons "forked_reachable_rows" (.ref fres 'forked-reachable-rows))
                          (cons "added_rows" (.ref fres 'added-rows))
                          (cons "removed_rows" (.ref fres 'removed-rows))
                          (cons "base_event_count" (.ref fres 'base-event-count))
                          (cons "forked_event_count" (.ref fres 'forked-event-count))
                          (cons "action_authorized" #f))))))
       (.o (kind := 'agentic-ai-lab.graph-engine.org-workspace-command-result.v1)
           (command)
           (ok? := #t)
           (fork-result := fres)
           (wire-alist := wire)
           (json-output := jout))))
    ((temporal-compare)
     (unless journal
       (error "org-workspace-host-command 'temporal-compare requires journal"))
     (let* ((canonical-entry (normalize-confined-org-path "" entry-rel-path))
            (events (load-journal-causal-events journal canonical-entry))
            (root-eid (or replay-root-event-id
                          (and (pair? events) (.ref (car events) 'event-id))))
            (_check (unless (string? root-eid)
                      (error "No causal events recorded in Journal for temporal-compare" canonical-entry)))
            (eff-after (if (fixnum? compare-after-count) compare-after-count (length events)))
            (cres (graph-org-temporal-compare-generations
                   canonical-entry events root-eid
                   compare-before-count eff-after
                   replay-start-valid-time replay-end-valid-time replay-as-of-knowledge-time
                   horizon: replay-horizon
                   closed?: replay-closed?))
            (wire (graph-org-temporal-compare->wire-alist cres))
            (jout (encode-host-json
                   (list->hash-table
                    (list (cons "ok" #t)
                          (cons "command" "temporal-compare")
                          (cons "entry_path" canonical-entry)
                          (cons "root_event_id" (.ref cres 'root-event-id))
                          (cons "before_generation" (.ref cres 'before-generation))
                          (cons "after_generation" (.ref cres 'after-generation))
                          (cons "before_event_count" (.ref cres 'before-event-count))
                          (cons "after_event_count" (.ref cres 'after-event-count))
                          (cons "before_status" (symbol->string (.ref cres 'before-status)))
                          (cons "after_status" (symbol->string (.ref cres 'after-status)))
                          (cons "added_rows" (.ref cres 'added-rows))
                          (cons "removed_rows" (.ref cres 'removed-rows))
                          (cons "action_authorized" #f))))))
       (.o (kind := 'agentic-ai-lab.graph-engine.org-workspace-command-result.v1)
           (command)
           (ok? := #t)
           (compare-result := cres)
           (wire-alist := wire)
           (json-output := jout))))
    ((project-and-commit)
     (unless (and journal (task-actor? actor))
       (error "org-workspace-host-command 'project-and-commit requires journal and TaskActor." command))
     (let* ((j-atts (load-journal-entry-attestations journal entry-rel-path))
            (j-muts (load-journal-entry-mutations journal entry-rel-path))
            (eff-atts (append j-atts external-attestations))
            (eff-muts (append j-muts bitemporal-mutations))
            (sess (open-org-workspace-session
                   workspace-root entry-rel-path
                   context-layer: context-layer
                   evidence: evidence
                   case-signals: case-signals
                   focus-property-ids: focus-property-ids
                   external-attestations: eff-atts
                   query-valid-time: query-valid-time
                   query-knowledge-time: query-knowledge-time
                   bitemporal-mutations: eff-muts
                   ledger-mode: ledger-mode
                   cut: cut
                   session-cache: session-cache))
            (proj (org-context-session-project-frontier
                   sess
                   proposer-role: proposer-role
                   ledger-mode: ledger-mode
                   sealed-valid-time: query-valid-time
                   sealed-knowledge-time: query-knowledge-time))
            (commit (commit-org-workspace-session-writeback!
                     journal workspace-root sess actor (.ref proj 'writeback-receipt)
                     cedar-handoff: cedar-handoff
                     sandbox-admission: sandbox-admission))
            (final-sess (.ref commit 'session))
            (ok? (.ref commit 'committed?))
            (changed? (if (.slot? commit 'changed?) (.ref commit 'changed?) #f))
            (j-persisted (if (.slot? commit 'journal-attestations-persisted)
                           (.ref commit 'journal-attestations-persisted)
                           0))
            (_cache-upd (when (and ok? changed? (org-context-session? final-sess))
                          (session-cache-store! session-cache workspace-root final-sess #f)))
            (wire (org-context-session->wire-alist final-sess))
            (jout (encode-host-json
                   (list->hash-table
                    (list (cons "ok" ok?)
                          (cons "command" "project-and-commit")
                          (cons "changed" changed?)
                          (cons "ledger_mode" (symbol->string ledger-mode))
                          (cons "journal_attestations_persisted" j-persisted)
                          (cons "reason" (symbol->string (.ref commit 'reason)))
                          (cons "entry_path" (.ref final-sess 'entry-path))
                          (cons "entry_doc_digest" (.ref final-sess 'entry-doc-digest))
                          (cons "layer_digest" (cdr (assq 'layer-digest wire)))
                          (cons "discharged_obligation_ids" (cdr (assq 'discharged-obligation-ids wire)))
                          (cons "unsatisfied_obligation_ids" (cdr (assq 'unsatisfied-obligation-ids wire)))
                          (cons "blocked_obligation_ids" (cdr (assq 'blocked-obligation-ids wire)))
                          (cons "action_authorized" #f))))))
       (.o (kind := 'agentic-ai-lab.graph-engine.org-workspace-command-result.v1)
           (command)
           (ok? := ok?)
           (changed? := changed?)
           (reason := (.ref commit 'reason))
           (journal-attestations-persisted := j-persisted)
           (session := final-sess)
           (commit-result := commit)
           (wire-alist := wire)
           (json-output := jout))))
    ((apply-edits)
     (unless (and journal (task-actor? actor))
       (error "org-workspace-host-command 'apply-edits requires journal and TaskActor." command))
     (let* ((sess (open-org-workspace-session
                   workspace-root entry-rel-path
                   context-layer: context-layer
                   evidence: evidence
                   case-signals: case-signals
                   focus-property-ids: focus-property-ids
                   cut: cut
                   session-cache: session-cache))
            (applied (org-context-session-apply-edits sess edit-ops proposer-role: proposer-role))
            (commit (commit-org-workspace-session-writeback!
                     journal workspace-root sess actor (.ref applied 'writeback-receipt)
                     cedar-handoff: cedar-handoff
                     sandbox-admission: sandbox-admission))
            (final-sess (.ref commit 'session))
            (ok? (.ref commit 'committed?))
            (changed? (if (.slot? commit 'changed?) (.ref commit 'changed?) #f))
            (_cache-upd (when (and ok? changed? (org-context-session? final-sess))
                          (session-cache-store! session-cache workspace-root final-sess #f)))
            (wire (org-context-session->wire-alist final-sess))
            (jout (encode-host-json
                   (list->hash-table
                    (list (cons "ok" ok?)
                          (cons "command" "apply-edits")
                          (cons "changed" changed?)
                          (cons "reason" (symbol->string (.ref commit 'reason)))
                          (cons "entry_path" (.ref final-sess 'entry-path))
                          (cons "entry_doc_digest" (.ref final-sess 'entry-doc-digest))
                          (cons "layer_digest" (cdr (assq 'layer-digest wire)))
                          (cons "discharged_obligation_ids" (cdr (assq 'discharged-obligation-ids wire)))
                          (cons "unsatisfied_obligation_ids" (cdr (assq 'unsatisfied-obligation-ids wire)))
                          (cons "action_authorized" #f))))))
       (.o (kind := 'agentic-ai-lab.graph-engine.org-workspace-command-result.v1)
           (command)
           (ok? := ok?)
           (changed? := changed?)
           (reason := (.ref commit 'reason))
           (session := final-sess)
           (edit-result := applied)
           (commit-result := commit)
           (wire-alist := wire)
           (json-output := jout))))
    ((fleet-rebase-and-commit)
     (unless (and journal (task-actor? actor))
       (error "org-workspace-host-command 'fleet-rebase-and-commit requires journal and coordinator TaskActor." command))
     (let* ((sess (open-org-workspace-session
                   workspace-root entry-rel-path
                   context-layer: context-layer
                   evidence: evidence
                   case-signals: case-signals
                   focus-property-ids: focus-property-ids
                   cut: cut
                   session-cache: session-cache))
            (res (commit-org-workspace-fleet-proposals!
                  journal workspace-root sess actor proposals
                  live-actors: live-actors
                  cedar-handoff: cedar-handoff
                  sandbox-admission: sandbox-admission
                  now: now
                  max-proposer-role: proposer-role)))
       (when (and (.ref res 'ok?) (.ref res 'changed?) (org-context-session? (.ref res 'session)))
         (session-cache-store! session-cache workspace-root (.ref res 'session) #f))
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
                   context-layer: context-layer
                   evidence: evidence
                   case-signals: case-signals
                   focus-property-ids: focus-property-ids
                   cut: cut
                   session-cache: session-cache))
            (res (claim-org-workspace-anchor!
                  journal workspace-root sess actor node-id actor-id worktree lease-epoch
                  now: now ttl: ttl proposer-role: proposer-role
                  cedar-handoff: cedar-handoff
                  sandbox-admission: sandbox-admission)))
       (when (and (.ref res 'ok?) (.ref res 'changed?) (org-context-session? (.ref res 'session)))
         (session-cache-store! session-cache workspace-root (.ref res 'session) #f))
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
                   context-layer: context-layer
                   evidence: evidence
                   case-signals: case-signals
                   focus-property-ids: focus-property-ids
                   cut: cut
                   session-cache: session-cache))
            (res (handover-org-workspace-anchor!
                  journal workspace-root sess actor node-id from-actor-id next-actor-id worktree lease-epoch
                  custody-oid: custody-oid now: now ttl: ttl proposer-role: proposer-role
                  cedar-handoff: cedar-handoff
                  sandbox-admission: sandbox-admission)))
       (when (and (.ref res 'ok?) (.ref res 'changed?) (org-context-session? (.ref res 'session)))
         (session-cache-store! session-cache workspace-root (.ref res 'session) #f))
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
                  focus-property-ids: focus-property-ids
                  session-cache: session-cache))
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
    ((reconcile-evidence-frontier)
     (let* ((res (reconcile-evidence-chain-frontier
                  prior-entries subject-states candidate-subjects
                  policy: frontier-policy
                  requested-subjects: requested-subjects
                  cut: cut))
            (jout (evidence-chain-frontier-result->json-string res)))
       (.o (kind := 'agentic-ai-lab.graph-engine.org-workspace-command-result.v1)
           (command)
           (ok? := #t)
           (frontier-result := res)
           (json-output := jout))))
    ((evaluate-hypothesis-branches)
     (let* ((res (evaluate-competing-hypothesis-matrix
                  evidence-nodes competing-hypotheses branch-proposals
                  policy: hypothesis-matrix-policy))
            (jout (hypothesis-branch-matrix-result->json-string res)))
       (.o (kind := 'agentic-ai-lab.graph-engine.org-workspace-command-result.v1)
           (command)
           (ok? := #t)
           (hypothesis-matrix-result := res)
           (json-output := jout))))
    ((workspace-evaluate-hypotheses)
     (let* ((j-muts (if journal (load-journal-entry-mutations journal entry-rel-path) '()))
            (all-muts (append j-muts bitemporal-mutations))
            (j-obs (if journal (load-journal-entry-observations journal entry-rel-path) '()))
            (j-reseals (if journal (load-journal-entry-evidence-reseals journal entry-rel-path) '()))
            (qvt (if (fixnum? query-valid-time) query-valid-time 0))
            (qkt (if (fixnum? query-knowledge-time) query-knowledge-time 0)))
       (let-values (((eff-nodes eff-seals eff-hyps _aobs _ars)
                     (reconcile-observations-and-reseals
                      evidence-nodes evidence-seals competing-hypotheses branch-proposals
                      j-obs j-reseals query-clock-domain: query-clock-domain)))
         (let* ((res (evaluate-journal-projected-hypothesis-closure
                      eff-nodes all-muts eff-hyps branch-proposals
                      query-valid-time: qvt
                      query-knowledge-time: qkt
                      evidence-seals: eff-seals
                      query-clock-domain: query-clock-domain
                      policy: hypothesis-matrix-policy
                      branch-costs: branch-costs))
                (jout (journal-projected-hypothesis-result->json-string res)))
           (.o (kind := 'agentic-ai-lab.graph-engine.org-workspace-command-result.v1)
               (command)
               (ok? := #t)
               (journal-hypothesis-result := res)
               (json-output := jout))))))
    ((workspace-hypothesis-turn-packet)
     (let* ((j-atts (if journal (load-journal-entry-attestations journal entry-rel-path) '()))
            (j-muts (if journal (load-journal-entry-mutations journal entry-rel-path) '()))
            (j-obs (if journal (load-journal-entry-observations journal entry-rel-path) '()))
            (j-reseals (if journal (load-journal-entry-evidence-reseals journal entry-rel-path) '()))
            (eff-atts (append j-atts external-attestations))
            (all-muts (append j-muts bitemporal-mutations))
            (qvt (if (fixnum? query-valid-time) query-valid-time 0))
            (qkt (if (fixnum? query-knowledge-time) query-knowledge-time 0))
            (sess (open-org-workspace-session
                   workspace-root entry-rel-path
                   context-layer: context-layer
                   evidence: evidence
                   case-signals: case-signals
                   focus-property-ids: focus-property-ids
                   drill-downs: drill-downs
                   viewer-actor-id: viewer-actor-id
                   max-disclosed-bytes: max-disclosed-bytes
                   external-attestations: eff-atts
                   query-valid-time: query-valid-time
                   query-knowledge-time: query-knowledge-time
                   bitemporal-mutations: all-muts
                   ledger-mode: ledger-mode
                   cut: cut
                   session-cache: session-cache)))
       (let-values (((eff-nodes eff-seals eff-hyps _aobs _ars)
                     (reconcile-observations-and-reseals
                      evidence-nodes evidence-seals competing-hypotheses branch-proposals
                      j-obs j-reseals query-clock-domain: query-clock-domain)))
         (let* ((jres (evaluate-journal-projected-hypothesis-closure
                       eff-nodes all-muts eff-hyps branch-proposals
                       query-valid-time: qvt
                       query-knowledge-time: qkt
                       evidence-seals: eff-seals
                       query-clock-domain: query-clock-domain
                       policy: hypothesis-matrix-policy
                       branch-costs: branch-costs))
                (pkt (build-two-zone-hypothesis-turn-packet
                      sess jres
                      drill-down-hypothesis-ids: drill-down-hypothesis-ids))
                (jout (two-zone-hypothesis-turn-packet->json-string pkt)))
           (.o (kind := 'agentic-ai-lab.graph-engine.org-workspace-command-result.v1)
               (command)
               (ok? := #t)
               (session := sess)
               (journal-hypothesis-result := jres)
               (hypothesis-turn-packet := pkt)
               (json-output := jout))))))
    (else
     (error "Unsupported org-workspace-host-command" command))))

