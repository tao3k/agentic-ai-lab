;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Real-Case qualification + Gate 1 negative-mutation test for
;;; `user-interface/profiles/module-architecture`:
;;;   1. Loads THIS repository's own declarative `module-architecture.json`
;;;      via Yuanxu's built-in `json-proto` config prelude and audits the live
;;;      repository with zero violations (`enforced-violations == 0`).
;;;   2. Verifies fail-closed rejection on synthetic adversarial mutations:
;;;      - Rule 1a (`config.ss` with `def (fn)`)
;;;      - Rule 1c E007 (`func.ss` importing own `objects.ss` / absolute objects)
;;;      - Rule 1d (empty `interface.ss` facade `(.o library: 'foo)`)
;;;      - Rule 4c (silent `(with-catch (lambda (_e) #f) ...)` swallowing)
;;;      - Rule 4e (blueprint tag `Wave4-foo` in `(export ...)`)
;;;      - Rule 2/4a (hardcoded UI / personal path leak inside `modules/`)
;;;      - Rule 5 (missing `README.org`, mismatched `:MODULE_IDENTITY:`, missing section)

(import :std/test
        (only-in :std/source this-source-file)
        (only-in :std/list/list any)
        (only-in :std/string/misc string-contains)
        (only-in :clan/poo/object .get .ref)
        (only-in :clan/poo/type validate)
        (only-in :tao3k/yuanxu/module-system/interface yuanxu-load-modules)
        (only-in :tao3k/yuanxu/observability/testing-case yuanxu-test-case)
        (only-in :tao3k/agentic-ai-lab/modules/ai-agentic-context/features/document/types
                 ModuleArchitectureScopeContract
                 ModuleArchitectureReceiptType))

(export module-architecture-profile-test)

(def repo-root (path-normalize (path-expand "../../../.." (path-directory (this-source-file)))))
(def audit-init (path-expand "dev/durable/org-doc-audit-init.ss" repo-root))

(def (has-viol? viols tag)
  (if (any (lambda (v) (string-contains v tag)) viols) #t #f))

(def module-architecture-profile-test
  (test-suite "Real-Case User Interface Module Architecture Profile (`Profiles/module-architecture`)"
    (yuanxu-test-case "loads L1 module-architecture.json via json-proto and audits live repository cleanly"
      (def view (yuanxu-load-modules audit-init))
      (def scope (.get view modules Profiles module-architecture))
      (check-equal? (object? (validate ModuleArchitectureScopeContract scope)) #t)
      (def preview (.get scope preview))
      (check-equal? (.ref preview 'owner-repo) 'agentic-ai-lab)
      (check-equal? (.ref preview 'modules-root) "modules")
      (check-equal? (.ref preview 'required-section-count) 6)

      (def receipt ((.get scope audit-workspace) repo-root))
      (check-equal? (object? (validate ModuleArchitectureReceiptType receipt)) #t)
      (check-equal? (.ref receipt 'enforced-violations) 0)
      (check-equal? (.ref receipt 'exemptions) 0)
      (check-equal? (.ref receipt 'passed?) #t)
      (check-equal? (.ref receipt 'primary-readmes) 29)
      (check-equal? (> (.ref receipt 'scanned-files) 800) #t)
      (check-equal? (.ref receipt 'action-authority?) #f))

    (yuanxu-test-case "rejects synthetic RFC 169, E007, Rule 4a/4c/4e, and Orgize Rule 5 mutations"
      (def view (yuanxu-load-modules audit-init))
      (def scope (.get view modules Profiles module-architecture))
      (def audit-ss (.get scope audit-scheme-source))
      (def audit-rm (.get scope audit-module-readme))

      ;; Rule 1a: function in config.ss
      (def r-1a (audit-ss "modules/demo/config.ss" "config.ss"
                          "(export bad)\n(def (bad x) x)\n" "demo"))
      (check-equal? (has-viol? (.ref r-1a 'violations) "Rule-1a:config-has-functions") #t)

      ;; Rule 1c E007: func.ss importing own objects.ss (relative and absolute)
      (def r-e007-rel (audit-ss "modules/demo/func.ss" "func.ss"
                                "(import \"./objects.ss\")\n(export f)\n(def (f x) x)\n" "demo"))
      (check-equal? (has-viol? (.ref r-e007-rel 'violations) "Rule-1c:E007-func-imports-objects") #t)
      (def r-e007-abs (audit-ss "modules/demo/func.ss" "func.ss"
                                "(import :tao3k/agentic-ai-lab/modules/demo/objects)\n(export f)\n(def (f x) x)\n" "demo"))
      (check-equal? (has-viol? (.ref r-e007-abs 'violations) "Rule-1c:E007-func-imports-objects") #t)

      ;; Rule 1d: empty interface facade
      (def r-1d (audit-ss "modules/demo/interface.ss" "interface.ss"
                          "(.def (Demo @ [] config)\n  identity: 'demo\n  core: (.o exports: (.o library: 'demo)))\n"
                          "demo"))
      (check-equal? (has-viol? (.ref r-1d 'violations) "Rule-1d:empty-interface-facade") #t)

      ;; Rule 4c: silent exception swallow
      (def r-4c (audit-ss "modules/demo/func.ss" "func.ss"
                          "(def (f x) (with-catch (lambda (_e) #f) (lambda () x)))\n" "demo"))
      (check-equal? (has-viol? (.ref r-4c 'violations) "Rule-4c:silent-exception-swallow") #t)

      ;; Rule 1e: wildcard (export #t) rejected in canonical AND non-canonical library modules,
      ;; while configured qualification harnesses remain exempt
      (def r-1e-canon (audit-ss "modules/demo/func.ss" "func.ss"
                                "(export #t)\n(def (helper x) x)\n" "demo"))
      (check-equal? (has-viol? (.ref r-1e-canon 'violations) "Rule-1e:library-wildcard-export") #t)
      (def r-1e-lib (audit-ss "modules/demo/helper.ss" "helper.ss"
                              "(export #t)\n(def (helper x) x)\n" "demo"))
      (check-equal? (has-viol? (.ref r-1e-lib 'violations) "Rule-1e:library-wildcard-export") #t)
      (def r-1e-qual (audit-ss "modules/workflow/qualification/fixture.ss" "fixture.ss"
                               "(export #t)\n(def (helper x) x)\n" #f))
      (check-equal? (has-viol? (.ref r-1e-qual 'violations) "Rule-1e:library-wildcard-export") #f)

      ;; Rule 4e: blueprint tag in export
      (def r-4e (audit-ss "modules/demo/func.ss" "func.ss"
                          "(export Wave4-helper)\n(def (Wave4-helper x) x)\n" "demo"))
      (check-equal? (has-viol? (.ref r-4e 'violations) "Rule-4e:blueprint-tag-in-export") #t)

      ;; Rule 2/4a: personal user path leak synthesized dynamically
      (def synthetic-leak (string-append "(def p \"" "/" "Users" "/alice/x\")\n"))
      (def r-4a (audit-ss "modules/demo/func.ss" "func.ss" synthetic-leak "demo"))
      (check-equal? (has-viol? (.ref r-4a 'violations) "Rule-2/4a:ui-or-user-path-leak") #t)

      ;; Rule 5: missing README.org and Orgize AST property/section mismatches
      (def sample-iface "(.def (Demo @ [] config)\n  identity: 'demo\n  core: (.o exports: DemoExports))\n")
      (check-equal? (has-viol? (audit-rm "demo" sample-iface #f) "Rule-5:missing-module-readme") #t)
      (def bad-readme
        (string-append ":PROPERTIES:\n"
                       ":OWNER_REPO: agentic-ai-lab\n"
                       ":DOC_KIND: module-readme\n"
                       ":MODULE_IDENTITY: wrong-id\n"
                       ":STATUS: active\n"
                       ":END:\n"
                       "#+TITLE: Demo\n\n"
                       "* Module Identity and Boundary\n\nOnly one section.\n"))
      (def r-rm (audit-rm "demo" sample-iface bad-readme))
      (check-equal? (has-viol? r-rm "Rule-5:readme-identity-mismatch") #t)
      (check-equal? (has-viol? r-rm "Rule-5:readme-missing-section") #t))))
