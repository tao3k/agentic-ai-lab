;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Upstream Unit Test Suite for `(ai-agentic-context +ontology)` & `OrgTable` Relational Views:
;;;   1. `defontology-law` hygienic `relational-fragment` combinators & `defontology`
;;;      C3/C4 `.mix` inheritance (`ZERO` Palantir CRUD noun tables!),
;;;   2. First-Class `OrgTable` (`OrgTable` & `OrgTableRow` linear GQL query,
;;;      `:var role_binding=table_name` binding into `#+BEGIN_SRC scheme :dialect gerbil :dsl ascent`,
;;;      and parser-verified `:results table` `upsert-org-babel-table-results`),
;;;   3. Runtime `#+BEGIN_SRC scheme :dialect gerbil :dsl ascent` fail-closed stratification rejection (`0` `eval`),
;;;   4. In-round semilattice closure (`canon_entity` `min`, `latest_obs_ts` `max`),
;;;      2-hop bitemporal causal-cone DReD, `multi-set` conservation, AGM tombstones,
;;;      and Certified `Why-Not` Nonmembership Proofs (`WHY_NOT_NONMEMBERSHIP`,
;;;      `ADJACENT_WHY_NOT`, `OPEN_COMPETITION_UNFOLD`),
;;;   5. Native Dusa Finite-Choice (`closed` intersection, **empty-offer `()` trap veto**,
;;;      `open` competing world preservation, `provenance?: #t`, and `OrgTable` proof emission).

(import (only-in :std/test test-suite test-case check check-equal?)
        (only-in :clan/poo/object .ref)
        (only-in :std/string/misc string-contains)
        (only-in :tao3k/agentic-ai-lab/modules/ai-agentic-context/org-contract/elements
                 context-org-source)
        (only-in :tao3k/agentic-ai-lab/modules/ai-agentic-context/funs-org-elements-gql
                 agentic-ai-lab-ai-agentic-context-org-element-graph
                 agentic-ai-lab-ai-agentic-context-org-elements-select)
        :tao3k/agentic-ai-lab/modules/ai-agentic-context/features/ontology/objects)

(export ascent-ontology-finite-choice-test)

(defontology BaseProjectOntology
  (fact cardinality_binding "HobbySet" multiset)
  (fact role_binding "BUILT_WITH" invalidate reverse))

(defontology EnterpriseEngineeringOntology
  (extends BaseProjectOntology)
  (fact cardinality_binding "AuditQuote" verbatim)
  (relation critical_uncertain (ent root))
  (rule (critical_uncertain ?ent ?root)
        (uncertain_by ?ent ?root)
        (not (tombstoned ?ent)))
  (choice resolved_slot (raw canonical))
  (rule (closed (resolved_slot ?raw) (?c1 ?c2))
        (lex_candidates ?raw ?c1 ?c2))
  (rule (closed (resolved_slot ?raw) (?c2 ?c3))
        (type_candidates ?raw ?c2 ?c3)))

(def ascent-ontology-finite-choice-test
  (test-suite "Native :gerbil-ascent Semilattice + Dusa Finite-Choice + Why-Not + OrgTable Ontology"

    (test-case "defontology-law + defontology C4 composition, OrgTable :var & GQL query, and fail-closed stratification"
      (let* ((spec (.ref EnterpriseEngineeringOntology 'ontology-spec))
             (adm  (compile-ascent-ontology-program spec)))
        (check (ascent-ontology-admission-receipt-admitted? adm) => #t)
        (check (and (lookup-ontology-law 'equivalence-closure) #t) => #t)
        (check (and (lookup-ontology-law 'closed-world-ast-whynot) #t) => #t)
        (check (ascent-ontology-resolve-cardinality spec "HobbySet") => 'multi-set)
        (check (ascent-ontology-resolve-cardinality spec "AuditQuote") => 'verbatim-quote)
        (let-values (((erole edir) (ascent-ontology-resolve-edge-role spec "BUILT_WITH")))
          (check erole => 'invalidate)
          (check edir => 'reverse))
        ;; Verify OrgTable `:var` binding + `OrgTable` / `OrgTableRow` linear GQL element query + `:results table` upsert!
        (let* ((org-doc
                (string-append
                  ":PROPERTIES:\n:ID: compliance_doc\n:CONTRACT_ID: context.epistemic.memory.v1\n:CONTRACT_REVISION: 1\n:END:\n"
                  "* DONE [#A] compliance_unfold :unfold:\n"
                  ":PROPERTIES:\n:ID: compliance_unfold\n:END:\n"
                  "#+NAME: custom_roles\n"
                  "| edge_label                 | algebraic_role | direction |\n"
                  "|----------------------------+----------------+-----------|\n"
                  "| RESTRICTED_BY_JURISDICTION | invalidate     | reverse   |\n\n"
                  "#+NAME: compliance_ont\n"
                  "#+BEGIN_SRC scheme :dialect gerbil :dsl ascent :var role_binding=custom_roles :eval yes :results table\n"
                  "(ontology ComplianceOnt\n"
                  "  (choice failover_region (svc reg))\n"
                  "  (rule (open (failover_region ?s) ?r) (replica ?s ?r))\n"
                  "  (rule (closed (failover_region ?s) ()) (failover_region ?s ?r) (forbidden_reg ?r)))\n"
                  "#+END_SRC\n"))
               (cspec (parse-org-ascent-ontology-spec org-doc))
               (updated (upsert-org-babel-table-results
                          org-doc "compliance_ont"
                          '("proof_kind" "subject" "verdict")
                          '(("DUSA_FORCED_DEDUCTION" "(failover_region auth)" "eu-west"))))
               (cut (context-org-source "compliance.org" 1 updated))
               (eg  (agentic-ai-lab-ai-agentic-context-org-element-graph 'test-tbl (list cut) #t))
               (sb-sel (agentic-ai-lab-ai-agentic-context-org-elements-select
                         eg '(org-elements src-block
                               (all-of (property language "scheme")
                                       (property dialect "gerbil")
                                       (property dsl "ascent")))
                         'q-sb 16))
               (tbl-sel (agentic-ai-lab-ai-agentic-context-org-elements-select
                          eg '(org-elements table (property tableName "compliance_ont")) 'q-tbl 16))
               (row-sel (agentic-ai-lab-ai-agentic-context-org-elements-select
                          eg '(org-elements table-row (property col2 "eu-west")) 'q-row 16))
               (done-sel (agentic-ai-lab-ai-agentic-context-org-elements-select
                           eg '(org-elements headline (property todoType "done")) 'q-done 16)))
          (let-values (((r2 d2) (ascent-ontology-resolve-edge-role cspec "RESTRICTED_BY_JURISDICTION")))
            (check r2 => 'invalidate)
            (check d2 => 'reverse))
          (check (length (.ref sb-sel 'nodes)) => 1)
          (check (length (.ref tbl-sel 'nodes)) => 1)
          (check (length (.ref row-sel 'nodes)) => 1)
          (check (length (.ref done-sel 'nodes)) => 1)
          (check (string-contains updated ":RESULTS:") => #f))
        ;; Runtime LLM-authored `#+BEGIN_SRC scheme :dialect gerbil :dsl ascent` with unstratified negation cycle MUST fail-closed!
        (let* ((bad-org
                (string-append
                  "* Bad Dynamic Ontology\n"
                  "#+BEGIN_SRC scheme :dialect gerbil :dsl ascent\n"
                  "(ontology BadCycle\n"
                  "  (rule (bad_p ?x) (eqv_node ?x) (not (bad_q ?x)))\n"
                  "  (rule (bad_q ?x) (eqv_node ?x) (not (bad_p ?x))))\n"
                  "#+END_SRC\n"))
               (bad-spec (parse-org-ascent-ontology-spec bad-org))
               (bad-adm  (compile-ascent-ontology-program bad-spec)))
          (check (ascent-ontology-admission-receipt-admitted? bad-adm) => #f))))

    (test-case "Semilattice closure, 2-hop bitemporal DReD, and Certified Why-Not Nonmembership + Adjacent Sibling Proofs"
      (let* ((spec (.ref EnterpriseEngineeringOntology 'ontology-spec))
             (rec  (evaluate-ascent-ontology-closure
                     spec
                     alias-links:        '(("car_model" . "car"))
                     functional-obs:     '(("car" "Therwyn Compact" 1)
                                           ("car_model" "Xylorim Scooter" 2)
                                           ("car" "Zephyra Sedan" 3)
                                           ("health condition" "lactose intolerance" 1)
                                           ("exercise routine" "swimming 2x/week" 2)
                                           ("workout facility" "Crysthene Pool" 2)
                                           ("framework" "Tarvex" 1)
                                           ("project structure" "modular-v1" 2)
                                           ("test command" "tarvex verify" 2)
                                           ("docs url" "https://docs.internal" 1))
                     multiset-obs:       '(("hobbies" "rock climbing" 1)
                                           ("hobbies" "book club" 2)
                                           ("hobbies" "pottery" 3))
                     quote-obs:          '(("error log" "OutOfMemoryError: Java heap space." 1))
                     dep-edges:          '(("exercise routine" "health condition" 2)
                                           ("workout facility" "exercise routine" 2)
                                           ("project structure" "framework" 2)
                                           ("test command" "project structure" 2))
                     cond-rules:         '(("health condition" "exercise routine" "cycling weekends" 4)
                                           ("exercise routine" "workout facility" "Velthari Studio" 4)
                                           ("project structure" "test command" "spurious-cmd" 4)
                                           ("health condition" "exercise routine" "retroactive-illegal" 7))
                     root-mutations:     '(("health condition" . 5)
                                           ("framework" . 5))
                     tombstones:         '("docs url")
                     facet-members:      '(("hobbies" . "personal_interests")
                                           ("docs url" . "team_docs")
                                           ("project structure" . "architecture"))
                     traj-fail-steps:    '(("traj_fail_1" "hardware_config_page" "click_Back"))
                     traj-pass-steps:    '(("traj_pass_2" "hardware_config_page" "click_Save_Attribute"))
                     ast-closed-scopes:  '("cms_toolbar_1")
                     ast-scope-children: '(("cms_toolbar_1" . "Save")
                                           ("cms_toolbar_1" . "Reset Password"))
                     ast-req-premises:   '(("cms_toolbar_1" . "Bulk Export CSV")
                                           ("unseen_modal_9" . "Confirm Delete"))
                     dom-next-siblings:  '(("cms_toolbar_1" "Save" "Reset Password")))))
        (check (ascent-ontology-closure-receipt-admitted? rec) => #t)
        (check (assoc "car" (ascent-ontology-closure-receipt-active-functional rec))
               => '("car" . "Zephyra Sedan"))
        (check (map cdr (cdr (assoc "car" (ascent-ontology-closure-receipt-temporal-spines rec))))
               => '("Therwyn Compact" "Xylorim Scooter" "Zephyra Sedan"))
        (check (cdr (assoc "hobbies" (ascent-ontology-closure-receipt-active-multiset rec)))
               => '("rock climbing" "book club" "pottery"))
        (check (assoc "exercise routine" (ascent-ontology-closure-receipt-cascaded-facts rec))
               => '("exercise routine" . "cycling weekends"))
        (check (assoc "workout facility" (ascent-ontology-closure-receipt-cascaded-facts rec))
               => '("workout facility" . "Velthari Studio"))
        (check (and (assoc "project structure" (ascent-ontology-closure-receipt-uncertain-entities rec)) #t) => #t)
        (check (and (assoc "test command" (ascent-ontology-closure-receipt-uncertain-entities rec)) #t) => #t)
        (check (assoc "test command" (ascent-ontology-closure-receipt-active-functional rec)) => #f)
        (check (member "docs url" (ascent-ontology-closure-receipt-tombstoned-entities rec)) => '("docs url"))
        (check (assoc "personal_interests" (ascent-ontology-closure-receipt-facet-members rec))
               => '("personal_interests" "hobbies"))
        (let ((crows (cdr (assq 'critical_uncertain (ascent-ontology-closure-receipt-custom-derived-facts rec)))))
          (check (>= (length crows) 2) => #t))
        ;; Certified Why-Not Nonmembership + Adjacent DOM Sibling Why-Not + Open-Scope Unfold Trichotomy!
        (check (ascent-ontology-closure-receipt-refuted-ast-premises rec)
               => '(("cms_toolbar_1" . "Bulk Export CSV")))
        (check (ascent-ontology-closure-receipt-ungrounded-ast-scopes rec)
               => '(("unseen_modal_9" . "Confirm Delete")))
        (check (ascent-ontology-closure-receipt-adjacent-whynot-pairs rec)
               => '(("cms_toolbar_1" "Save" "Reset Password")))
        (check (length (ascent-ontology-closure-receipt-whynot-proofs rec)) => 3)))

    (test-case "Dusa Finite-Choice closed intersection, empty-offer () Gotcha trap veto, open competition & OrgTable proofs"
      (let* ((spec (.ref EnterpriseEngineeringOntology 'ontology-spec))
             (crec (solve-ascent-ontology-finite-choice
                     spec
                     source-facts:
                     '((lex_candidates  3 (("my_ride" "car" "vehicle_fleet")))
                       (type_candidates 3 (("my_ride" "vehicle_fleet" "scooter"))))
                     state-budget: 32)))
        (check (ascent-ontology-choice-receipt-admitted? crec) => #t)
        (check (ascent-ontology-choice-receipt-model-count crec) => 1)
        (check (ascent-ontology-choice-receipt-forced-deductions crec)
               => '((resolved_slot "my_ride" "vehicle_fleet")))
        (check (caar (ascent-ontology-choice-model-provenance
                       (car (ascent-ontology-choice-receipt-models crec)))) => 'deduction)
        ;; Dusa Empty-Offer `()` Integrity Veto: `click_Back` failed in practice, leaving ONLY `click_Save`!
        (let* ((gotcha-org
                (string-append
                  "* Gotcha Empty-Offer Veto\n"
                  "#+BEGIN_SRC scheme :dialect gerbil :dsl ascent\n"
                  "(ontology GotchaVeto\n"
                  "  (choice valid_action (screen act))\n"
                  "  (rule (open (valid_action ?s) ?a) (candidate_act ?s ?a))\n"
                  "  (rule (closed (valid_action ?s) ()) (valid_action ?s ?a) (failed_act ?s ?a)))\n"
                  "#+END_SRC\n"))
               (gspec (parse-org-ascent-ontology-spec gotcha-org base: (%make-empty-test-base spec)))
               (grec  (solve-ascent-ontology-finite-choice
                        gspec
                        source-facts:
                        '((candidate_act 2 (("magento_attr" "click_Back")
                                            ("magento_attr" "click_Save_Attribute")))
                          (failed_act    2 (("magento_attr" "click_Back"))))
                        state-budget: 32))
               (ptbl  (format-ontology-proofs-org-table #f grec results-for: "gotcha_ont")))
          (check (ascent-ontology-choice-receipt-admitted? grec) => #t)
          (check (ascent-ontology-choice-receipt-model-count grec) => 1)
          (check (ascent-ontology-choice-receipt-forced-deductions grec)
                 => '((valid_action "magento_attr" "click_Save_Attribute")))
          (check (and (string-contains ptbl "#+RESULTS: gotcha_ont") #t) => #t)
          (check (and (string-contains ptbl "DUSA_FORCED_DEDUCTION") #t) => #t))))))

(def (%make-empty-test-base (spec : ascent-ontology-spec))
  (make-ascent-ontology-spec
    'TestEmpty '() '() '() '() '() '() '() '(8192 32768 32768) '()
    (ascent-ontology-spec-role-contract spec)))
