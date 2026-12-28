;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Declarative Multi-File POO Base Context + Epistemic Memory Org Templates &
;;; Runtime Model-Evolution Composer (`modules/ai-agentic-context/org-contract/epistemic-memory-templates.ss`).
;;;
;;; Multi-File POO Diamond DAG (`v1` schema, ZERO filesystem I/O, ZERO `eval`):
;;;   `base-context/contract` (policy: universal physical boundaries)
;;;     ├──> `base-context/root` (document: shared Stratum-0 Anchor, Agenda, tags, columns)
;;;     └──> `epistemic-memory/contract` (policy: POO extension over base-context)
;;;            ├──> `epistemic-memory/temporal`  (Stratum-1: AGM Tombstones + SCHEDULED/CLOSED/:LOGBOOK:)
;;;            ├──> `epistemic-memory/relations` (Stratum-1: #+BEGIN_SRC gql ISO GQL slot + Org Elements)
;;;            └──> `epistemic-memory/evolution` (Stratum-1: Custom #+TODO:/#+TAGS:/:DRAWER:/ascent/:org-contract)
;;;                     └──> `epistemic-memory/entry` -> <Model-Authored Runtime Child Layers!>

(import (only-in :clan/poo/object .def .ref)
        (only-in :std/error exception->string)
        (only-in :std/string/misc string-trim)
        "layers.ss"
        "../funs-org-repair.ss")

(export
  EpistemicMemoryTemplateCatalog.
  base-context-contract-org
  base-context-root-org
  epistemic-memory-base-contract-org
  epistemic-memory-temporal-org
  epistemic-memory-relations-org
  epistemic-memory-evolution-org
  epistemic-memory-seed-template-org
  epistemic-memory-ingest-template-org
  epistemic-memory-gate-template-org
  epistemic-memory-unfold-template-org
  make-epistemic-memory-base-layers
  make-epistemic-memory-diamond-dag-layers
  extend-epistemic-memory-template-layer)

(declare (block) (standard-bindings) (extended-bindings))

(def +base-context-contract-org+
  (string-append
    ":PROPERTIES:\n:ID: base-context-contract-root\n:CONTRACT_ID: context.org.v1\n:CONTRACT_REVISION: 1\n:END:\n"
    "#+title: Base Reasoning Context Org Contract (Universal Physical Boundaries)\n#+language: en\n\n"
    "* Base Context Contract: Universal Structural & EMUU-KV Boundaries\n"
    ":PROPERTIES:\n:ID: contract-base-context-doc\n:CONTRACT_ID: contract.base-context.v1\n:CONTRACT_SCOPE: document\n:END:\n\n"
    "#+begin_src scheme :org-contract\n"
    "(assert-org-element \"base-context.require-contract-id\" error\n"
    "  (bindings (bind file-properties (org-elements property-drawer (child-of scope))))\n"
    "  (org-elements node-property (child-of file-properties) (property key \"CONTRACT_ID\"))\n"
    "  (expect exactly 1)\n"
    "  (message \"Base Org context document must declare root :CONTRACT_ID:\"))\n\n"
    "(assert-org-element \"base-context.require-verify-track\" error\n"
    "  (bindings (bind file-properties (org-elements property-drawer (child-of scope))))\n"
    "  (org-elements node-property (child-of file-properties) (property key \"EMUU_VERIFY_TRACK\"))\n"
    "  (expect exactly 1)\n"
    "  (message \"Base Org context document must declare root :EMUU_VERIFY_TRACK:\"))\n\n"
    "(assert-org-element \"base-context.require-anchored-sections\" error\n"
    "  (bindings)\n"
    "  (org-elements node-property (descendant-of scope) (property key \"ID\"))\n"
    "  (expect at-least 1)\n"
    "  (message \"Base Org context document must anchor sections with unique local :ID: properties\"))\n"
    "#+end_src\n"))

(def +base-context-root-org+
  (string-append
    ":PROPERTIES:\n:ID: base-context-root\n:CONTRACT_ID: context.base.v1\n:CONTRACT_REVISION: 1\n:EMUU_VERIFY_TRACK: measure-conserving-splice\n:END:\n"
    "#+title: Base Reasoning Context (Org Elements, Agenda, ISO GQL & EMUU-KV)\n#+language: en\n"
    "#+EMUU_VERIFY_TRACK: measure-conserving-splice\n"
    "#+TODO: ACTIVE HYPOTHESIS SCHEDULED_FACT | SUPERSEDED RETRACTED UNCERTAIN\n"
    "#+TAGS: { @sediment(s) @working(w) @tombstone(t) } causal(c) verbatim(v) gotcha(g)\n"
    "#+COLUMNS: %ITEM %TODO %PRIORITY %TAGS %SCHEDULED %DEADLINE %CLOSED\n\n"
    "* Reasoning Context Anchor                                         :@sediment:\n"
    ":PROPERTIES:\n:ID: base_reasoning_context_anchor\n:EMUU_STRATUM: 0\n:EMUU_VERIFY_TRACK: measure-conserving-splice\n:TENANT_DOMAIN: base-reasoning-context\n:END:\n"
    "Shared Stratum-0 Org Context Anchor for Kontinuum Reasoning (temporal-causality, evidence, lineage, evolution) and EMUU-KV residency.\n"
    "- Use native Org Agenda planning (SCHEDULED:, DEADLINE:, CLOSED:), :LOGBOOK: transitions, [#A/#B/#C/#D] authority cookies, and hierarchical :tags: for temporal knowledge sedimentation.\n"
    "- Use first-class #+BEGIN_SRC gql placeholders for relational/causal edges (enriched by Org Elements AST, validated via gql-iso).\n"
    "- Extend monotonically via POO OrgContextLayer child documents, custom #+TODO:/#+TAGS:/#+COLUMNS:, custom :DRAWER: blocks, #+BEGIN_SRC ascent rules, and child :org-contract policies.\n"))

(def +epistemic-memory-contract-org+
  (string-append
    ":PROPERTIES:\n:ID: epistemic-memory-contract-root\n:CONTRACT_ID: context.org.v1\n:CONTRACT_REVISION: 1\n:END:\n"
    "#+title: Epistemic Memory POO Extension Contract\n#+language: en\n\n"
    "* Epistemic Memory Contract: POO Extension Over Base Context\n"
    ":PROPERTIES:\n:ID: contract-epistemic-memory-doc\n:CONTRACT_ID: contract.epistemic-memory.v1\n:CONTRACT_SCOPE: document\n:END:\n\n"
    "#+begin_src scheme :org-contract\n"
    "(assert-org-element \"epistemic-memory.advise-gql-babel-eval-slot\" warning\n"
    "  (bindings)\n"
    "  (org-elements src-block (descendant-of scope) (property language \"gql\"))\n"
    "  (expect at-least 1)\n"
    "  (message \"Contract: natural-language paragraphs remain pure context prose; explicit memory mutations and causal rules must be evaluated via Org-Babel #+BEGIN_SRC gql :eval yes :results drawer\"))\n\n"
    "(assert-org-element \"epistemic-memory.advise-custom-evolution\" warning\n"
    "  (bindings)\n"
    "  (org-elements headline (descendant-of scope))\n"
    "  (expect at-least 1)\n"
    "  (message \"Advisory: organize temporal sedimentation with native Org headlines, [#A..#D] priorities, :tags:, SCHEDULED:/CLOSED: planning, and :LOGBOOK:\"))\n"
    "#+end_src\n\n"
    "* Open-Ontology Algebraic Role Contract (Zero Closed Schema)\n"
    ":PROPERTIES:\n:ID: contract-epistemic-memory-open-ontology\n:CONTRACT_ID: contract.epistemic-memory.open-ontology.v1\n:CONTRACT_SCOPE: document\n:END:\n"
    "#+begin_src scheme :org-ontology\n"
    "(ontology-node-role \"Quote\" quote)\n"
    "(ontology-edge-role \"DEPENDS_ON\" invalidate reverse)\n"
    "(ontology-edge-role \"DETERMINED_BY\" invalidate reverse)\n"
    "(ontology-edge-role \"DERIVED_FROM\" invalidate reverse)\n"
    "(ontology-edge-role \"CASCADES_TO\" propagate forward)\n"
    "(ontology-edge-role \"CAUSES\" propagate forward)\n"
    "(ontology-edge-role \"AFFECTS\" propagate forward)\n"
    "(ontology-edge-role \"DRIVES\" propagate forward)\n"
    "(ontology-edge-role \"INVALIDATES\" propagate forward)\n"
    "#+end_src\n"))

(def +epistemic-memory-temporal-org+
  (string-append
    ":PROPERTIES:\n:ID: epistemic-memory-temporal-root\n:CONTRACT_ID: context.epistemic.memory.v1\n:CONTRACT_REVISION: 1\n:EMUU_VERIFY_TRACK: measure-conserving-splice\n:END:\n"
    "#+title: Epistemic Memory Temporal & Agenda Sedimentation Layer\n#+language: en\n"
    "#+EMUU_VERIFY_TRACK: measure-conserving-splice\n"
    "#+TODO: ACTIVE HYPOTHESIS SCHEDULED_FACT | SUPERSEDED RETRACTED UNCERTAIN\n"
    "#+TAGS: { @sediment(s) @working(w) @tombstone(t) } causal(c) verbatim(v) gotcha(g)\n\n"
    "* RETRACTED [#A] Retracted Memory Horizon                :@tombstone:noexport:\n"
    ":PROPERTIES:\n:ID: epistemic_tombstone_horizon\n:EMUU_STRATUM: 1\n:C4_RANK: 1\n:END:\n"
    "First-class AGM tombstones carry CLOSED: [ts] and inherited :@tombstone: tags.\n"
    "Retracted predicates here MUST NOT be revealed or substituted by related active facts.\n\n"
    "* ACTIVE [#A] Temporal Knowledge Sediment                           :@sediment:\n"
    ":PROPERTIES:\n:ID: epistemic_temporal_sediment\n:EMUU_STRATUM: 1\n:C4_RANK: 10\n:END:\n"
    "Native Org Agenda knowledge sedimentation layer (SCHEDULED: valid-from / repeater, DEADLINE: valid-until, CLOSED: superseded time, [#A/#B/#C/#D] authority, :LOGBOOK: state transitions).\n"))

(def +epistemic-memory-relations-org+
  (string-append
    ":PROPERTIES:\n:ID: epistemic-memory-relations-root\n:CONTRACT_ID: context.epistemic.memory.v1\n:CONTRACT_REVISION: 1\n:EMUU_VERIFY_TRACK: measure-conserving-splice\n:END:\n"
    "#+title: Epistemic Memory ISO GQL Relational & Causal Graph Layer\n#+language: en\n"
    "#+EMUU_VERIFY_TRACK: measure-conserving-splice\n\n"
    "* ACTIVE [#B] Relational & Causal Graph (ISO GQL Slot)                :causal:\n"
    ":PROPERTIES:\n:ID: epistemic_gql_relations\n:EMUU_STRATUM: 1\n:C4_RANK: 20\n:END:\n"
    "First-class ISO/IEC 39075:2024 GQL placeholder enriched automatically by Org Elements AST.\n\n"
    "#+NAME: epistemic-relations-gql\n"
    "#+BEGIN_SRC gql :slot relations :dialect iso-39075\n"
    "-- Model-authored ISO GQL relationship placeholder (AST-validated via gql-ast-contract-validator):\n"
    "-- INSERT (src:Entity {id: '...'})-[:CAUSES {rule: '...'}]->(dst:Entity {id: '...'})\n"
    "#+END_SRC\n"))

(def +epistemic-memory-evolution-org+
  (string-append
    ":PROPERTIES:\n:ID: epistemic-memory-evolution-root\n:CONTRACT_ID: context.epistemic.memory.v1\n:CONTRACT_REVISION: 1\n:EMUU_VERIFY_TRACK: measure-conserving-splice\n:END:\n"
    "#+title: Epistemic Memory Custom Org Syntax & Self-Evolution Layer\n#+language: en\n"
    "#+EMUU_VERIFY_TRACK: measure-conserving-splice\n\n"
    "* HYPOTHESIS [#D] Custom Syntax & Evolution Slot                     :@working:\n"
    ":PROPERTIES:\n:ID: epistemic_custom_evolution\n:EMUU_STRATUM: 1\n:C4_RANK: 30\n:END:\n"
    "Open extension slot for custom #+TODO:/#+TAGS:/#+COLUMNS:, custom :DRAWER: blocks, #+BEGIN_SRC ascent deductive rules, and child #+BEGIN_SRC scheme :org-contract constraints.\n"))

(def +epistemic-memory-entry-org+
  (string-append
    ":PROPERTIES:\n:ID: epistemic-memory-template-root\n:CONTRACT_ID: context.epistemic.memory.v1\n:CONTRACT_REVISION: 1\n:EMUU_VERIFY_TRACK: measure-conserving-splice\n:END:\n"
    "#+title: Epistemic Memory Composed Multi-File Entry Layer\n#+language: en\n"
    "#+EMUU_VERIFY_TRACK: measure-conserving-splice\n"
    "#+TODO: ACTIVE HYPOTHESIS SCHEDULED_FACT | SUPERSEDED RETRACTED UNCERTAIN\n"
    "#+TAGS: { @sediment(s) @working(w) @tombstone(t) } causal(c) verbatim(v) gotcha(g)\n"
    "#+COLUMNS: %ITEM %TODO %PRIORITY %TAGS %SCHEDULED %DEADLINE %CLOSED\n\n"
    "* ACTIVE [#B] Composed Epistemic Memory Entry                        :@working:\n"
    ":PROPERTIES:\n:ID: epistemic_memory_entry\n:EMUU_STRATUM: 1\n:C4_RANK: 40\n:END:\n"
    "Entry leaf composing base-context Stratum-0 Anchor + orthogonal Stratum-1 temporal, ISO GQL relational, and custom evolution layers.\n"))

(def +epistemic-memory-ingest-template-org+
  (string-append
    ":PROPERTIES:\n:ID: epistemic-memory-ingest-template-root\n:CONTRACT_ID: context.epistemic.memory.ingest.v1\n:CONTRACT_REVISION: 1\n:EMUU_VERIFY_TRACK: measure-conserving-splice\n:END:\n"
    "#+title: Epistemic Memory Org-Agenda & ISO GQL Ingest Template\n#+language: multilingual\n"
    "#+EMUU_VERIFY_TRACK: measure-conserving-splice\n"
    "#+TODO: ACTIVE UPDATED HYPOTHESIS | SUPERSEDED RETRACTED UNCERTAIN\n"
    "#+TAGS: { @sediment(s) @tombstone(t) } causal(c) verbatim(v)\n\n"
    "* Blind Epistemic Org-Babel Evaluation                               :@working:\n"
    ":PROPERTIES:\n:ID: epistemic_ingest_anchor\n:EMUU_STRATUM: 0\n:EMUU_VERIFY_TRACK: measure-conserving-splice\n:TENANT_DOMAIN: epistemic-memory-ingest\n:END:\n"
    "Paragraphs under Org headings are pure context prose and NEVER mutate state.\n"
    "Check EVERY numbered USER turn below. For ANY persistent user/project state, emit ONE executable Org-Babel ISO GQL block (`#+BEGIN_SRC gql :dialect iso-39075 :eval yes :results drawer`) for deterministic `EVAL` into `#+RESULTS:`, or ONLY `NONE` if ZERO turns contain persistent state.\n\n"
    "#+BEGIN_EXAMPLE\n"
    "#+NAME: mem_eval_delta\n"
    "#+BEGIN_SRC gql :dialect iso-39075 :eval yes :results drawer\n"
    "INSERT (:Entity {id: '<attr>', value: '<bare concrete value>'});\n"
    "INSERT (:Entity {id: '<dependent>'})-[:DEPENDS_ON]->(:Entity {id: '<upstream>'});\n"
    "INSERT (:Entity {id: '<dependent>'})-[:DEPENDS_ON {on_change: '<future dep value>'}]->(:Entity {id: '<upstream>'});\n"
    "MATCH (n:Entity {id: '<attr>'}) SET n.value = '<new active value>';\n"
    "MATCH (s:Entity {id: '<attr>'}) DETACH DELETE s;\n"
    "INSERT (:Quote {id: '<topic>', text: '<exact quote>'});\n"
    "#+END_SRC\n"
    "#+END_EXAMPLE\n\n"
    "Rules:\n"
    "1. Check EVERY turn and emit ONLY the Org-Babel `#+NAME:` + `#+BEGIN_SRC gql :dialect iso-39075 :eval yes :results drawer ... #+END_SRC` block (NO markdown fences, NO `MERGE`).\n"
    "2. Schema: `{id: '...'}` MUST be the attribute/slot name (NEVER put the concrete value in `id`), and `{value: '...'}` MUST be the current concrete value. Reuse KNOWN ENTITIES `id` verbatim in `SET`, `DETACH DELETE`, and `DEPENDS_ON`. Preserve the user's native language, spelling, URLs, and case verbatim — NEVER translate or invent slugs.\n"
    "3. Conditional future rules (`if X changes, Y will be Z`) use ONLY `INSERT (:Entity {id: '<dependent>'})-[:DEPENDS_ON {on_change: '<future value>'}]->(:Entity {id: '<upstream>'});` — NEVER use `INSERT` value or `SET` for unhappened conditional values!\n"
    "4. `MATCH ... SET` is ONLY for changes that ALREADY happened. Non-persistent Q&A, code, translations, or essays: reply ONLY `NONE`.\n"))

(def +epistemic-memory-gate-template-org+
  (string-append
    ":PROPERTIES:\n:ID: epistemic-memory-gate-template-root\n:CONTRACT_ID: context.epistemic.memory.ingest.v1\n:CONTRACT_REVISION: 1\n:EMUU_VERIFY_TRACK: measure-conserving-splice\n:END:\n"
    "#+title: Declarative Persistent State Gate Template (Multilingual POO Extensible)\n#+language: en\n"
    "#+EMUU_VERIFY_TRACK: measure-conserving-splice\n\n"
    "* Persistent State Gate\n"
    ":PROPERTIES:\n:ID: epistemic_gate_anchor\n:EMUU_STRATUM: 0\n:END:\n"
    "Determine whether ANY user turn below declares persistent state (concrete fact, identity, attribute, preference, schedule, update, causal dependency, verbatim quote, or deletion request) in ANY language or domain. Reply NO only for transient Q&A, standalone code/translation/essay tasks, or general knowledge with zero persistent state. Reply ONLY YES or NO.\n"))

(def +epistemic-memory-unfold-template-org+
  (string-append
    ":PROPERTIES:\n:ID: epistemic-memory-unfold-template-root\n:CONTRACT_ID: context.epistemic.memory.ingest.v1\n:CONTRACT_REVISION: 1\n:EMUU_VERIFY_TRACK: measure-conserving-splice\n:END:\n"
    "#+title: Declarative Interactive ISO GQL Unfold Protocol Template (Multilingual POO Extensible)\n#+language: multilingual\n"
    "#+EMUU_VERIFY_TRACK: measure-conserving-splice\n\n"
    "* Interactive ISO GQL Unfold Protocol\n"
    ":PROPERTIES:\n:ID: epistemic_unfold_anchor\n:EMUU_STRATUM: 0\n:END:\n"
    "If the provided Org-Mode context already contains complete evidence to answer the question, output your final concise answer directly.\n"
    "HOWEVER, if a specific detail, UI control, step, or status banner needed to answer the question is missing or truncated from the shown slice, DO NOT guess or abstain yet — instead emit ONLY ONE executable ISO/IEC 39075:2024 Org-Babel GQL block (with NO \\boxed{...} on this turn) using an exact `id` or `traj_id` from a `GQL_HANDLE` visible in the context (at most 1 unfold hop):\n\n"
    "#+NAME: unfold_step_1\n"
    "#+BEGIN_SRC gql :dialect iso-39075 :eval yes :results drawer\n"
    "MATCH (n:Entity {id: '<exact-entity-or-slice-id>'}) RETURN n;\n"
    "#+END_SRC\n\n"
    "To unfold sibling states of a trajectory by trajectory ID, use `{traj_id: '<exact-traj-id>'}` instead of `{id: '...'}`. Do NOT invent IDs that do not appear in the context. Once the unfolded `#+RESULTS:` drawer is appended on Turn 2, output your final grounded answer directly without another GQL block.\n"))

(def (base-context-contract-org) => :string +base-context-contract-org+)
(def (base-context-root-org) => :string +base-context-root-org+)
(def (epistemic-memory-base-contract-org) => :string +epistemic-memory-contract-org+)
(def (epistemic-memory-temporal-org) => :string +epistemic-memory-temporal-org+)
(def (epistemic-memory-relations-org) => :string +epistemic-memory-relations-org+)
(def (epistemic-memory-evolution-org) => :string +epistemic-memory-evolution-org+)
(def (epistemic-memory-seed-template-org) => :string +base-context-root-org+)
(def (epistemic-memory-ingest-template-org) => :string +epistemic-memory-ingest-template-org+)
(def (epistemic-memory-gate-template-org) => :string +epistemic-memory-gate-template-org+)
(def (epistemic-memory-unfold-template-org) => :string +epistemic-memory-unfold-template-org+)

(.def EpistemicMemoryTemplateCatalog.
  catalog-id:                  'epistemic-memory-multi-file-poo-catalog
  base-contract-id:            "contract.base-context.v1"
  base-context-contract-id:    "context.base.v1"
  memory-contract-id:          "contract.epistemic-memory.v1"
  memory-seed-contract-id:     "context.epistemic.memory.v1"
  memory-ingest-contract-id:   "context.epistemic.memory.ingest.v1"
  multi-file-diamond-dag?:     #t
  org-agenda-temporal-native?: #t
  iso-gql-placeholder-native?: #t
  model-extensible?:           #t
  hard-vs-soft-contracts?:     #t
  zero-domain-hardcoding?:     #t
  base-contract-org:           base-context-contract-org
  base-root-org:               base-context-root-org
  memory-contract-org:         epistemic-memory-base-contract-org
  memory-temporal-org:         epistemic-memory-temporal-org
  memory-relations-org:        epistemic-memory-relations-org
  memory-evolution-org:        epistemic-memory-evolution-org
  seed-template-org:           epistemic-memory-seed-template-org
  ingest-template-org:         epistemic-memory-ingest-template-org
  gate-template-org:           epistemic-memory-gate-template-org
  unfold-template-org:         epistemic-memory-unfold-template-org)

;;; Builds the multi-file POO diamond DAG composing Base Context (Stratum-0 Anchor)
;;; and Epistemic Memory Extension (Temporal Agenda + ISO GQL Relations + Custom Evolution).
;;; Returns `(values entry-layer source-alist)`.
(def (make-epistemic-memory-diamond-dag-layers
       temporal-org:  (temp-org : :t := #f)
       relations-org: (rel-org  : :t := #f)
       evolution-org: (evo-org  : :t := #f))
  (let* ((t-txt (if (string? temp-org) temp-org +epistemic-memory-temporal-org+))
         (r-txt (if (string? rel-org)  rel-org  +epistemic-memory-relations-org+))
         (e-txt (if (string? evo-org)  evo-org  +epistemic-memory-evolution-org+))
         (base-pol (make-org-context-layer
                     "base-context/contract"
                     role: 'policy
                     source-path: "base-context/base-context-contract.org"
                     source-text: +base-context-contract-org+))
         (base-doc (make-org-context-layer
                     "base-context/root"
                     role: 'document
                     source-path: "base-context/base-context.org"
                     source-text: +base-context-root-org+
                     extends: (list base-pol)))
         (mem-pol  (extend-org-context-layer
                     base-pol "epistemic-memory/contract"
                     role: 'policy
                     source-path: "epistemic-memory/memory-contract.org"
                     source-text: +epistemic-memory-contract-org+))
         (mem-temp (extend-org-context-layer
                     base-doc "epistemic-memory/temporal"
                     role: 'document
                     source-path: "epistemic-memory/memory-temporal.org"
                     source-text: t-txt
                     extra-extends: (list mem-pol)))
         (mem-rels (extend-org-context-layer
                     base-doc "epistemic-memory/relations"
                     role: 'document
                     source-path: "epistemic-memory/memory-relations.org"
                     source-text: r-txt
                     extra-extends: (list mem-pol)))
         (mem-evo  (extend-org-context-layer
                     base-doc "epistemic-memory/evolution"
                     role: 'document
                     source-path: "epistemic-memory/memory-evolution.org"
                     source-text: e-txt
                     extra-extends: (list mem-pol)))
         (entry    (extend-org-context-layer
                     mem-temp "epistemic-memory/entry"
                     role: 'document
                     source-path: "epistemic-memory/memory-template.org"
                     source-text: +epistemic-memory-entry-org+
                     extra-extends: (list mem-rels mem-evo)))
         (src-alist (list (cons "base-context/base-context-contract.org" +base-context-contract-org+)
                          (cons "base-context/base-context.org"          +base-context-root-org+)
                          (cons "epistemic-memory/memory-contract.org"   +epistemic-memory-contract-org+)
                          (cons "epistemic-memory/memory-temporal.org"   t-txt)
                          (cons "epistemic-memory/memory-relations.org"  r-txt)
                          (cons "epistemic-memory/memory-evolution.org"  e-txt)
                          (cons "epistemic-memory/memory-template.org"   +epistemic-memory-entry-org+))))
    (values entry src-alist)))

(def (make-epistemic-memory-base-layers
       template-kind: (kind : :symbol := 'memory)
       custom-seed-org: (custom-seed : :t := #f)
       custom-contract-org: (custom-contract : :t := #f))
  (let* ((base-pol (make-org-context-layer
                     "base-context/contract"
                     role: 'policy
                     source-path: "base-context/base-context-contract.org"
                     source-text: +base-context-contract-org+))
         (pol-layer (extend-org-context-layer
                      base-pol
                      "epistemic-memory/contract"
                      role: 'policy
                      source-path: "epistemic-memory/memory-contract.org"
                      source-text: (if (string? custom-contract) custom-contract +epistemic-memory-contract-org+)))
         (doc-org (cond
                    ((string? custom-seed) custom-seed)
                    ((eq? kind 'ingest) +epistemic-memory-ingest-template-org+)
                    ((eq? kind 'gate) +epistemic-memory-gate-template-org+)
                    ((eq? kind 'unfold) +epistemic-memory-unfold-template-org+)
                    (else +base-context-root-org+)))
         (doc-layer (make-org-context-layer
                      (cond ((eq? kind 'ingest) "epistemic-memory/memory-ingest-template")
                            ((eq? kind 'gate)   "epistemic-memory/memory-gate-template")
                            ((eq? kind 'unfold) "epistemic-memory/memory-unfold-template")
                            (else "base-context/root"))
                      role: 'document
                      source-path: (cond ((eq? kind 'ingest) "epistemic-memory/memory-ingest-template.org")
                                         ((eq? kind 'gate)   "epistemic-memory/memory-gate-template.org")
                                         ((eq? kind 'unfold) "epistemic-memory/memory-unfold-template.org")
                                         (else "base-context/base-context.org"))
                      source-text: doc-org
                      extends: (list pol-layer))))
    (values pol-layer doc-layer)))

;;; Runtime Model-Evolution Entrypoint over the Multi-File Diamond DAG:
;;; Allows the model to author a child `.org` template (with custom `#+TODO:`,
;;; `#+TAGS:`, `SCHEDULED:`/`DEADLINE:`/`CLOSED:`, `:LOGBOOK:`, `#+BEGIN_SRC gql`,
;;; `#+BEGIN_SRC ascent`) and optional child `:org-contract` policy extending the
;;; full `base-context -> epistemic-memory` diamond DAG.
(def (extend-epistemic-memory-template-layer
       (child-layer-id : :string)
       (child-org-text : :string)
       template-kind:      (kind : :symbol := 'memory)
       child-contract-org: (child-pol-org : :t := #f)
       child-contract-id:  (child-pol-id : :string := "model-ext/child-contract")
       auto-repair?:       (repair? : :boolean := #t))
  (let-values (((parent-entry base-sources)
                (if (or (eq? kind 'ingest) (eq? kind 'gate) (eq? kind 'unfold))
                  (let-values (((pol doc) (make-epistemic-memory-base-layers template-kind: kind)))
                    (values doc
                            (list (cons "base-context/base-context-contract.org" +base-context-contract-org+)
                                  (cons (.ref pol 'source-path) (.ref pol 'source-text))
                                  (cons (.ref doc 'source-path) (.ref doc 'source-text)))))
                  (make-epistemic-memory-diamond-dag-layers))))
    (let* ((repaired-doc
             (if repair?
               (let ((r (agentic-ai-lab-ai-agentic-context-ast-auto-repair child-org-text)))
                 (if (and r (string? (.ref r 'repairedOrg))) (.ref r 'repairedOrg) child-org-text))
               child-org-text))
           (repaired-pol
             (and (string? child-pol-org)
                  (fx> (string-length (string-trim child-pol-org)) 0)
                  (if repair?
                    (let ((r (agentic-ai-lab-ai-agentic-context-ast-auto-repair child-pol-org)))
                      (if (and r (string? (.ref r 'repairedOrg))) (.ref r 'repairedOrg) child-pol-org))
                    child-pol-org)))
           (extra-pol
             (if (string? repaired-pol)
               (list (make-org-context-layer
                       child-pol-id
                       role: 'policy
                       source-path: (string-append child-pol-id ".org")
                       source-text: repaired-pol))
               '()))
           (child-layer (extend-org-context-layer
                          parent-entry
                          child-layer-id
                          role: 'document
                          source-path: (string-append child-layer-id ".org")
                          source-text: repaired-doc
                          extra-extends: extra-pol))
           (src-alist
             (append base-sources
                     (list (cons (.ref child-layer 'source-path) repaired-doc))
                     (if (string? repaired-pol)
                       (list (cons (string-append child-pol-id ".org") repaired-pol))
                       '())))
           (resolver (make-memory-org-source-resolver src-alist)))
      (with-catch
        (lambda (e)
          (values #f #f repaired-doc '() (exception->string e)))
        (lambda ()
          (let* ((g (resolve-org-context-layers child-layer resolver))
                 (ok? (.ref g 'contracts-passed?))
                 (advs (.ref g 'contract-advisories)))
            (values ok? g repaired-doc advs (if ok? #f "child-contract-rejected"))))))))
