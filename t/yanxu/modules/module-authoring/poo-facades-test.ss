;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

(import (only-in :std/test test-suite check-equal? check-predicate)
        (only-in :clan/poo/object .o .get .ref .slot? object?)
        (only-in :clan/poo/type validate)
        (only-in :tao3k/yuanxu/observability/testing-case yuanxu-test-case)
        (only-in :tao3k/agentic-ai-lab/modules/query/interface Query)
        (only-in :tao3k/agentic-ai-lab/modules/proof/interface Proof)
        (only-in :tao3k/agentic-ai-lab/modules/standards/interface Standards)
        (only-in :tao3k/agentic-ai-lab/modules/evidence-assessment/interface EvidenceAssessment)
        (only-in :tao3k/agentic-ai-lab/modules/search-engine/interface SearchEngine)
        (only-in :tao3k/agentic-ai-lab/modules/docker/interface Docker)
        (only-in :tao3k/agentic-ai-lab/modules/docker/types docker-task-input?)
        (only-in :tao3k/agentic-ai-lab/modules/building/interface Building)
        (only-in :tao3k/agentic-ai-lab/modules/text/interface Text)
        (only-in :tao3k/agentic-ai-lab/modules/tool-core/interface ToolCore)
        (only-in :tao3k/agentic-ai-lab/modules/governor/interface Governor)
        (only-in :tao3k/agentic-ai-lab/modules/loop-engine/interface LoopEngine)
        (only-in :tao3k/agentic-ai-lab/modules/session/interface Session)
        (only-in :tao3k/agentic-ai-lab/modules/model-core/interface ModelCore)
        (only-in :tao3k/agentic-ai-lab/modules/workflow/interface Workflow)
        (only-in :tao3k/agentic-ai-lab/modules/custom-task/interface CustomTask))

(export poo-facades-test)

(def (check-module-facade! mod expected-slots)
  (def contract (.get mod core scope-contract))
  (def exports (.get mod core exports))
  (validate contract exports)
  (for-each
   (lambda (slot)
     (check-equal? (.slot? exports slot) #t))
   expected-slots))

(def poo-facades-test
  (test-suite "Single-object POO module facades across all 13 upgraded Lab modules"
    (yuanxu-test-case "all 13 upgraded module facades expose validated POO operations and prototypes"
      (check-module-facade! Query
        '(library Module. gql-program? element-space result-contract provider
          execution-candidate source-receipt admit))
      (check-module-facade! Proof
        '(library Module. module artifact receipt impact-binding
          refinement-binding digest refinement-current? assurance))
      (check-module-facade! Standards
        '(library Module. module default-budget empty-catalog digest
          find-edition find-artifact observe resolve compose-profiles))
      (check-module-facade! EvidenceAssessment
        '(library Case. reference claim step hypothesis branch
          evaluate hypothesis-result explore))
      (check-module-facade! SearchEngine
        '(library stage chain parallel merge strategy factor-observation
          stage? composition? strategy? node-flow engine frontier evidence))
      (check-module-facade! Docker
        '(library descriptor task-family-registry enable-strategy
          enabled-strategy enabled-adapter run-config empty-input
          merge-input input->request task flow))
      (check-module-facade! Building
        '(library ObservabilityPolicy. default-observability-policy
          official-contribution-sources official-contribution-load-path
          elapsed-milliseconds make-observed-projector admit-package-spec!
          observe-projection))
      (check-module-facade! Text
        '(library descriptor task-family-registry enable-strategy
          enabled-strategy run-config words counts count-ref
          sort-counts-desc format-counts summary word-count-task))
      (check-module-facade! ToolCore
        '(library bundles validate-catalog validation-row poo-spec?
          poo-catalog? poo-spec->tool-spec poo-catalog->catalog
          poo-config-flags))
      (check-module-facade! Governor
        '(library bundles role prototype node-prototype make agent-node human-node node?))
      (check-module-facade! Session
        '(library bundles config config? config->rows chunk lineage placement
          value session? lifecycle-receipt lifecycle-gate lifecycle-gate->lean-facts))
      (check-module-facade! LoopEngine
        '(library agent-role strategy-plan? governor-role prototypes))
      (check-module-facade! ModelCore
        '(library fast-text-model tool-json-model default-catalog
          default-selection-policy catalog-find supports-capability?
          supports-capabilities? select))
      (check-module-facade! Workflow
        '(library contracts alignment-schema alignment-spec alignment-spec?
          alignment-specs alignment-gate-proofs alignment-gate-ids))
      (check-module-facade! CustomTask
        '(library descriptor task-family-registry enable-strategy
          enabled-strategy run-config repeat-task operation payload
          repeat? repeat-flow)))

    (yuanxu-test-case "upgraded POO facades execute live pure operations directly"
      (def ref-obj ((.get EvidenceAssessment core exports reference) "src-1" "file:///a" 'grp-1))
      (check-predicate ref-obj object?)
      (check-equal? (.ref ref-obj 'source) "src-1")
      (def stage-obj ((.get SearchEngine core exports stage)
                      'scan 'query-docs '() 'query 'docs (.o search/stage-role: 'acquisition)))
      (check-equal? ((.get SearchEngine core exports stage?) stage-obj) #t)
      (def empty-docker ((.get Docker core exports empty-input)))
      (check-predicate empty-docker docker-task-input?)
      (def std-budget (.get Standards core exports default-budget))
      (check-predicate std-budget object?)
      (def proof-mod-proto (.get Proof core exports Module.))
      (check-predicate proof-mod-proto object?)
      (def query-mod-proto (.get Query core exports Module.))
      (check-predicate query-mod-proto object?)
      (check-equal? ((.get Text core exports words) "hello scheme library") '("hello" "scheme" "library"))
      (check-predicate (.get Building core exports default-observability-policy) object?)
      (check-predicate (.get ModelCore core exports default-catalog) object?)
      (check-predicate (.get ToolCore core exports bundles) pair?)
      (check-predicate (.get Governor core exports bundles) pair?)
      (check-predicate (.get Governor core exports prototype) object?)
      (check-predicate (.get Session core exports config) object?)
      (check-predicate (.get LoopEngine core exports prototypes) object?)
      (check-predicate (.get Workflow core exports contracts) object?)
      (def repeat-task-obj ((.get CustomTask core exports repeat-task) 'repeat-demo "hi" 2))
      (check-equal? ((.get CustomTask core exports repeat?) repeat-task-obj) #t)
      (check-predicate ((.get Workflow core exports alignment-specs)) pair?))))
