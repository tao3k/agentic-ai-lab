;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

(import (only-in :std/test test-suite check-equal? check-predicate)
        (only-in :clan/poo/object .o .get .ref .slot? object?)
        (only-in :clan/poo/type validate)
        (only-in :tao3k/yuanxu/observability/testing-case yuanxu-test-case)
        :tao3k/agentic-ai-lab/modules/module-authoring/use)

(use-lab-modules
  (query Query)
  (proof Proof)
  (standards Standards)
  (evidence-assessment EvidenceAssessment)
  (search-engine SearchEngine)
  (docker (interface: Docker) (types: docker-task-input?)))

(export use-syntax-and-facades-test)

(def (check-module-facade! mod expected-slots)
  (def contract (.get mod core scope-contract))
  (def exports (.get mod core exports))
  (validate contract exports)
  (for-each
   (lambda (slot)
     (check-equal? (.slot? exports slot) #t))
   expected-slots))

(def use-syntax-and-facades-test
  (test-suite "Lab O(k) short import syntax and single-object POO module facades"
    (yuanxu-test-case "all 6 upgraded module facades expose validated POO operations and prototypes"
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
          merge-input input->request task flow)))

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
      (check-predicate query-mod-proto object?))))
