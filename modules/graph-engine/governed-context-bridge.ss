;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Pure Governed Context, Nono-Sandbox & Cedar Handoff Bridge for GraphEngine
;;; (`modules/graph-engine/governed-context-bridge.ss`).
;;;
;;; INVARIANT: 100% PURE functional / POO — ZERO SQLite, ZERO disk/network I/O,
;;; ZERO in-process Cedar fallback evaluation!
;;; Composes:
;;;   1. `modules/ai-agentic-context/funs-assembly-pipeline.ss`:
;;;      Drives `ContextTrunk.`'s live `kv-prefix-digest`, MINJA/MemoryGraft
;;;      quarantine, active-defeater L3 disclosure floor, Stage-1 ORG AST repair,
;;;      and Capstone-47 zero-LLM `DeterministicAuditCapsule`.
;;;   2. `modules/sandbox/features/nono/profile-interface.ss` + `modules/funflow/governed-runner.ss`:
;;;      Projects real POO `nono-sandbox-profile` into Slice 52 Lethal-Trifecta
;;;      admission (`funflow-admit-external-task-sandbox`).
;;;   3. `modules/authorization/providers/cedar/objects.ss`:
;;;      Packages real Cedar `agentic-ai-lab-cedar-policy` values as inert
;;;      Marlin handoff descriptors (`runtime-executed?: #f`).

(import (only-in :clan/poo/object .def .o .ref .slot? object?)
        (only-in :std/list/list any filter)
        (only-in :tao3k/agentic-ai-lab/modules/ai-agentic-context/org-contract/elements
                 DefaultOrgContractCatalog)
        (only-in :tao3k/agentic-ai-lab/modules/ai-agentic-context/funs-org-properties
                 agentic-ai-lab-ai-agentic-context-org-properties
                 agentic-ai-lab-ai-agentic-context-org-property-key?)
        (only-in :tao3k/agentic-ai-lab/modules/ai-agentic-context/funs-assembly-pipeline
                 agentic-ai-lab-ai-agentic-context-assemble-governed-turn)
        (only-in :tao3k/agentic-ai-lab/modules/funflow/durable-dag
                 funflow-admit-external-task-sandbox)
        (only-in :tao3k/agentic-ai-lab/modules/funflow/governed-runner
                 sandbox-profile->external-binding)
        (only-in :tao3k/agentic-ai-lab/modules/authorization/providers/cedar/objects
                 agentic-ai-lab-cedar-policy
                 agentic-ai-lab-cedar-policy?)
        "obligation-graph.ss"
        "ascent-reconciler.ss"
        "org-context-compiler.ss"
        "convergent-tree.ss")

(export GraphCedarHandoff.
        make-graph-cedar-handoff
        admit-graph-nono-sandbox
        make-governed-context-trunk
        make-org-driven-governed-trunk
        governed-trunk-bundle->marlin-capsule-vector)

(def (opt-ref obj key default)
  (using (key : :symbol)
    (if (and (object? obj) (.slot? obj key))
    (.ref obj key)
    default)))

(.def GraphCedarHandoff.
  kind: 'agentic-ai-lab.graph-engine.cedar-handoff.v1
  runtime-executed?: #f)

;;; Package a real Cedar POO policy (`agentic-ai-lab-cedar-policy`) + trunk/cut
;;; scope into an inert Marlin authorization handoff (`runtime-executed?: #f`).
(def (make-graph-cedar-handoff
      policy-id
      policy-source
      trunk-id
      bound-cut: (bound-cut 1)
      grant-epoch: (grant-epoch 1))
  (using ((policy-source : :string)
          (trunk-id : :string)
          (bound-cut : :fixnum)
          (grant-epoch : :fixnum))
    (let ((policy (agentic-ai-lab-cedar-policy policy-id policy-source)))
      (.o (:: @ GraphCedarHandoff.)
          (policy)
          (policy-valid? := (agentic-ai-lab-cedar-policy? policy))
          (trunk-id) (bound-cut) (grant-epoch)))))

(.def GraphDefaultNonoProfile.
  backend-kind: 'nono
  capabilities: '(process-run filesystem-read tmpdir)
  egress-enabled?: #f)

;;; Evaluate real `nono-sandbox-profile` (or any `sandbox-profile` POO subtype)
;;; against Slice 52's Lethal-Trifecta sandbox gate (`untrusted-input + private-data + unendorsed egress`).
(def (admit-graph-nono-sandbox
      profile: (profile GraphDefaultNonoProfile.)
      env-digest: (env-digest "sha256:nono-default-env")
      has-untrusted-input?: (has-untrusted-input? #f)
      has-private-data?: (has-private-data? #f)
      egress-endorsed?: (egress-endorsed? #f)
      lease-valid?: (lease-valid? #t))
  (using ((env-digest : :string)
          (has-untrusted-input? : :boolean)
          (has-private-data? : :boolean)
          (egress-endorsed? : :boolean)
          (lease-valid? : :boolean))
    (let* ((sandbox-binding (sandbox-profile->external-binding
                             profile
                             env-digest: env-digest
                             has-untrusted-input?: has-untrusted-input?
                             has-private-data?: has-private-data?
                             egress-endorsed?: egress-endorsed?
                             lease-valid?: lease-valid?))
           (decision (funflow-admit-external-task-sandbox sandbox-binding)))
      (.o (kind := 'agentic-ai-lab.graph-engine.sandbox-admission.v1)
          (admitted? := (.ref decision 'admitted?))
          (reason := (.ref decision 'reason))
          (sandbox-binding)
          (decision)
          (runtime-executed? := #f)))))

(def (has-root-contract-id? org-text)
  (using (org-text : :string)
    (let ((props (agentic-ai-lab-ai-agentic-context-org-properties org-text)))
    (if (any (lambda (p)
               (and (eq? (.ref p 'container-kind) 'OrgFile)
                    (agentic-ai-lab-ai-agentic-context-org-property-key? p "CONTRACT_ID")))
             props)
      #t #f))))

;;; Assemble a live governed Context turn via `ai-agentic-context` (Stage-1 ORG
;;; AST repair + real fused ASCENT L0..L3 progressive disclosure + MINJA
;;; quarantine + Two-Zone KV-Prefix + Capstone-47 AuditCapsule) and bind its
;;; exact `frozen-prefix-digest` directly onto a `ContextTrunk.`!
(def (make-governed-context-trunk
      trunk-id
      apex-obligation-id
      obligation-graph
      capability-envelope
      org-text
      frozen-entries: (frozen-entries '())
      memory-candidates: (memory-candidates '())
      cedar-handoff: (cedar-handoff #f)
      sandbox-admission: (sandbox-admission #f)
      live-grant-epoch: (live-grant-epoch 1)
      trunk-grant-live?: (trunk-grant-live? #t)
      compiled-context-graph: (compiled-context-graph #f)
      org-element-graph: (org-element-graph #f)
      org-source-id: (org-source-id "governed-context.org")
      catalog: (catalog DefaultOrgContractCatalog)
      focus-property-ids: (focus-property-ids '())
      defeater-property-ids: (defeater-property-ids '())
      drill-downs: (drill-downs '())
      case-signals: (case-signals '()))
  (using ((trunk-id : :string)
          (apex-obligation-id : :string)
          (obligation-graph :~ obligation-graph?)
          (org-text : :string)
          (frozen-entries : :list)
          (memory-candidates : :list)
          (live-grant-epoch : :fixnum)
          (trunk-grant-live? : :boolean)
          (org-source-id : :string)
          (focus-property-ids : :list)
          (defeater-property-ids : :list)
          (drill-downs : :list)
          (case-signals : :list))
    (let* ((cut-val (.ref obligation-graph 'cut))
           (cut-str (string-append "cut-" (number->string cut-val)))
           (compiled
            (cond
             ((org-compiled-context-graph? compiled-context-graph) compiled-context-graph)
             (org-element-graph
              (org-context->obligation-graph
               org-element-graph
               graph-id: (.ref obligation-graph 'graph-id)
               source-id: org-source-id
               catalog: catalog
               cut: cut-val))
             ((has-root-contract-id? org-text)
              ;; Strictly Fail-Closed: root :CONTRACT_ID: MUST validate against OrgContractCatalog!
              (org-context->obligation-graph
               org-text
               graph-id: (.ref obligation-graph 'graph-id)
               source-id: org-source-id
               catalog: catalog
               cut: cut-val))
             (else #f)))
           (fused
            (and compiled
                 (fused-ascent-reconcile-and-disclose
                  compiled
                  obligation-graph: obligation-graph
                  focus-property-ids: focus-property-ids
                  defeater-property-ids: defeater-property-ids
                  drill-downs: drill-downs
                  case-signals: case-signals)))
           (frontier (if fused
                       (.ref fused 'frontier)
                       (ascent-reconcile-frontier obligation-graph)))
           (disclosure-graph (and fused (.ref fused 'disclosure-graph)))
           (rendered-org (and fused (.ref fused 'rendered-progressive-org)))
           (elem-graph (and compiled (.ref compiled 'org-element-graph)))
           (has-defeater?
            (or (pair? (filter (lambda (o) (pair? (.ref o 'active-defeaters)))
                               (.ref obligation-graph 'obligations)))
                (pair? (.ref frontier 'blocked-on-human-obligations))
                (not (.ref frontier 'governance-healthy?))))
           (assembly (agentic-ai-lab-ai-agentic-context-assemble-governed-turn
                      org-text
                      epoch: cut-val
                      bound-cut: cut-str
                      live-cut: cut-str
                      frozen-entries: frozen-entries
                      memory-candidates: memory-candidates
                      has-active-defeater?: has-defeater?
                      rendered-org-text: rendered-org
                      disclosure-graph: disclosure-graph
                      org-element-graph: elem-graph))
           (kv-dig (.ref (.ref assembly 'two-zone-prompt) 'frozen-prefix-digest))
           (sandbox-ok? (or (not sandbox-admission) (.ref sandbox-admission 'admitted?)))
           (cedar-ok? (or (not cedar-handoff) (.ref cedar-handoff 'policy-valid?)))
           (admitted? (and (.ref assembly 'admitted?) sandbox-ok? cedar-ok?))
           (trunk (make-context-trunk
                   trunk-id
                   apex-obligation-id
                   obligation-graph
                   capability-envelope
                   shared-context-cut: cut-val
                   kv-prefix-digest: kv-dig
                   live-grant-epoch: live-grant-epoch
                   trunk-grant-live?: (and trunk-grant-live? admitted?))))
      (.o (kind := 'agentic-ai-lab.graph-engine.governed-trunk-bundle.v1)
          (admitted?)
          (reason := (cond
                      ((not (.ref assembly 'admitted?)) (.ref assembly 'reason))
                      ((not sandbox-ok?) (.ref sandbox-admission 'reason))
                      ((not cedar-ok?) 'invalid-cedar-policy-handoff)
                      (else 'governed-trunk-assembled)))
          (trunk)
          (compiled-context-graph := compiled)
          (reconcile-frontier := frontier)
          (disclosure-graph)
          (rendered-progressive-org := (or rendered-org (.ref assembly 'disclosed-org-text)))
          (context-assembly := assembly)
          (kv-prefix-digest := kv-dig)
          (effective-disclosure-depth := (.ref assembly 'effective-disclosure-depth))
          (quarantined-excluded := (.ref (.ref assembly 'recall-view) 'quarantined-or-rejected-excluded))
          (audit-capsule := (.ref assembly 'audit-capsule))
          (cedar-handoff)
          (sandbox-admission)
          (runtime-executed? := #f)))))

;;; Single-source Org-Context-driven governed trunk entry:
;;;   Org Context -> Fail-Closed ObligationGraph -> bitemporal event replay ->
;;;   single-pass fused ASCENT reconcile x L0..L3 progressive disclosure ->
;;;   ContextTrunk + DeterministicAuditCapsule + Marlin 10-slot readiness.
(def (make-org-driven-governed-trunk
      trunk-id
      apex-obligation-id
      capability-envelope
      org-input
      source-id: (source-id "org-context.org")
      generation: (generation 1)
      catalog: (catalog DefaultOrgContractCatalog)
      source-resolver: (source-resolver #f)
      extra-contract-definitions: (extra-contract-definitions '())
      cut: (cut 1)
      evidence: (evidence '())
      events: (events '())
      det-tasks: (det-tasks '())
      synthesis-holes: (synthesis-holes '())
      cedar-grant-live?: (cedar-grant-live? #t)
      mcp-manifest-healthy?: (mcp-manifest-healthy? #t)
      frozen-entries: (frozen-entries '())
      memory-candidates: (memory-candidates '())
      cedar-handoff: (cedar-handoff #f)
      sandbox-admission: (sandbox-admission #f)
      live-grant-epoch: (live-grant-epoch 1)
      trunk-grant-live?: (trunk-grant-live? #t)
      focus-property-ids: (focus-property-ids '())
      defeater-property-ids: (defeater-property-ids '())
      drill-downs: (drill-downs '())
      case-signals: (case-signals '()))
  (using ((trunk-id : :string)
          (apex-obligation-id : :string)
          (source-id : :string)
          (generation : :fixnum)
          (extra-contract-definitions : :list)
          (cut : :fixnum)
          (evidence : :list)
          (events : :list)
          (det-tasks : :list)
          (synthesis-holes : :list)
          (cedar-grant-live? : :boolean)
          (mcp-manifest-healthy? : :boolean)
          (frozen-entries : :list)
          (memory-candidates : :list)
          (live-grant-epoch : :fixnum)
          (trunk-grant-live? : :boolean)
          (focus-property-ids : :list)
          (defeater-property-ids : :list)
          (drill-downs : :list)
          (case-signals : :list))
    (let* ((compiled
            (if (org-compiled-context-graph? org-input)
              org-input
              (org-context->obligation-graph
               org-input
               graph-id: trunk-id
               source-id: source-id
               generation: generation
               catalog: catalog
               source-resolver: source-resolver
               extra-contract-definitions: extra-contract-definitions
               cut: cut
               evidence: evidence
               det-tasks: det-tasks
               synthesis-holes: synthesis-holes
               cedar-grant-live?: cedar-grant-live?
               mcp-manifest-healthy?: mcp-manifest-healthy?)))
           (og0 (.ref compiled 'obligation-graph))
           (og1 (foldl (lambda (ev g) (obligation-graph-apply-event g ev)) og0 events))
           (raw-org-text
            (let* ((texts (.ref (.ref compiled 'org-element-graph) 'source-texts))
                   (ig (opt-ref compiled 'import-graph #f))
                   (entry-hit (and ig (assoc (.ref ig 'entry-path) texts))))
              (cond
               (entry-hit (cdr entry-hit))
               ((pair? texts) (cdr (car (reverse texts))))
               (else "")))))
      (make-governed-context-trunk
       trunk-id
       apex-obligation-id
       og1
       capability-envelope
       raw-org-text
       frozen-entries: frozen-entries
       memory-candidates: memory-candidates
       cedar-handoff: cedar-handoff
       sandbox-admission: sandbox-admission
       live-grant-epoch: live-grant-epoch
       trunk-grant-live?: trunk-grant-live?
       compiled-context-graph: compiled
       org-source-id: source-id
       catalog: catalog
       focus-property-ids: focus-property-ids
       defeater-property-ids: defeater-property-ids
       drill-downs: drill-downs
       case-signals: case-signals))))

;;; Project a `make-governed-context-trunk` bundle into the exact 10-slot rooted
;;; Scheme vector consumed by `marlin-agent-core`'s C-ABI symbol
;;; `marlin_graph_engine_governed_context_vector` (MAR-GRAPH-R06 + Design 165):
;;;   #(task-id context-cut kv-prefix-digest disclosure-depth has-active-defeater?
;;;     quarantined-memory-count sandbox-admitted? cedar-handoff-valid?
;;;     detour-mode auto-archive-enabled?)
(def (governed-trunk-bundle->marlin-capsule-vector
      task-id
      bundle
      actor: (actor #f)
      detour-mode: (detour-mode #f)
      auto-archive-enabled?: (auto-archive-enabled? 'auto))
  (using ((task-id : :string)
          (bundle :~ object?))
    (let* ((eff-detour (or detour-mode
                           (if (and (object? actor) (.slot? actor 'detour-mode))
                             (.ref actor 'detour-mode)
                             'mainline)))
           (eff-auto-archive (if (eq? auto-archive-enabled? 'auto)
                               (not (eq? eff-detour 'blocker-active))
                               (and auto-archive-enabled? #t))))
      (unless (memq eff-detour '(mainline blocker-active side-quest-active))
        (error "invalid Scoped Detour mode" eff-detour))
      (when (and (eq? eff-detour 'blocker-active) eff-auto-archive)
        (error "blocker-detour-must-disable-auto-archive"))
      (let* ((trunk (.ref bundle 'trunk))
             (cut (.ref trunk 'shared-context-cut))
             (kv-dig (.ref bundle 'kv-prefix-digest))
             (depth-num (.ref bundle 'effective-disclosure-depth))
             (depth-sym (case depth-num
                          ((0) 'L0)
                          ((1) 'L1)
                          ((2) 'L2)
                          (else 'L3)))
             (og (.ref trunk 'obligation-graph))
             (has-defeater? (pair? (filter (lambda (o) (pair? (.ref o 'active-defeaters)))
                                           (.ref og 'obligations))))
             (quarantined (.ref bundle 'quarantined-excluded))
             (sbx (.ref bundle 'sandbox-admission))
             (cedar (.ref bundle 'cedar-handoff))
             (sandbox-ok? (if sbx (opt-ref sbx 'admitted? #f) #t))
             (cedar-ok? (if cedar (opt-ref cedar 'policy-valid? #f) #t)))
        (vector task-id
                cut
                kv-dig
                depth-sym
                (and has-defeater? #t)
                quarantined
                (and sandbox-ok? #t)
                (and cedar-ok? #t)
                eff-detour
                eff-auto-archive)))))
