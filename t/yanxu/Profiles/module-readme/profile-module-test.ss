;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Real-Case qualification test for `user-interface/profiles/module-readme`:
;;; loads THIS repository's own declarative `module-readme.json` Profile via
;;; Yuanxu's built-in `json-proto` config prelude and verifies:
;;;   1. All 29 primary `modules/*/README.org` files have zero AST drift against
;;;      the real Scheme source via native `(read)` + Orgize `org-edit/emit`.
;;;   2. Every `modules/**/README.org` passes `Profiles/document`'s Orgize
;;;      Org Contract in `enforce` mode with zero diagnostics.

(import :std/test
        (only-in :std/source this-source-file)
        (only-in :clan/poo/object .get .ref)
        (only-in :clan/poo/type validate)
        (only-in :tao3k/yuanxu/module-system/interface yuanxu-load-modules)
        (only-in :tao3k/yuanxu/observability/testing-case yuanxu-test-case)
        (only-in :tao3k/agentic-ai-lab/modules/ai-agentic-context/features/document/types
                 ModuleReadmeScopeContract)
        (only-in :tao3k/agentic-ai-lab/modules/ai-agentic-context/features/document/doc-governance-workspace
                 org-doc-validate-repo-workspace))

(export module-readme-profile-test)

(def repo-root (path-normalize (path-expand "../../../.." (path-directory (this-source-file)))))
(def audit-init (path-expand "dev/durable/org-doc-audit-init.ss" repo-root))

(def module-readme-profile-test
  (test-suite "Real-Case User Interface Module README Profile (`Profiles/module-readme`)"
    (yuanxu-test-case "loads L1 module-readme.json via json-proto and verifies zero AST drift on live repository"
      (def view (yuanxu-load-modules audit-init))
      (def scope (.get view modules Profiles module-readme))
      (check-equal? (object? (validate ModuleReadmeScopeContract scope)) #t)
      (def preview (.get scope preview))
      (check-equal? (.ref preview 'owner-repo) 'agentic-ai-lab)
      (check-equal? (.ref preview 'modules-root) "modules")
      (check-equal? (.ref preview 'boundary-count) 29)

      ;; Live Real-Case check against this repository's 29 primary modules
      (def check-receipt ((.get scope check-workspace) repo-root))
      (check-equal? (.ref check-receipt 'module-count) 29)
      (check-equal? (.ref check-receipt 'drifted-count) 0)
      (check-equal? (.ref check-receipt 'passed?) #t)
      (check-equal? (.ref check-receipt 'action-authority?) #f)

      ;; Cross-verify via `Profiles/document`'s real Orgize Org Contract (`agentic-ai-lab-module-readmes`)
      (def doc-scope (.get view modules Profiles document))
      (def readme-contract (.ref (.get doc-scope contracts) 'agentic-ai-lab-module-readmes))
      (def doc-receipt (org-doc-validate-repo-workspace readme-contract repo-root))
      (check-equal? (.ref doc-receipt 'passed?) #t)
      (check-equal? (.ref doc-receipt 'violating-documents) 0)
      (check-equal? (>= (.ref doc-receipt 'clean-documents) 29) #t))))
