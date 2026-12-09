;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Focused tests for `user-interface/profiles/document`:
;;; L1 JSON + `json-proto` multi-repo configuration, layered enforce override,
;;; unknown key refusal, and confined multi-repo workspace auditing.

(import :std/test
        :clan/poo/object
        (only-in :std/source this-source-file)
        (only-in :clan/poo/type TypeError? validate)
        (only-in :tao3k/yuanxu/module-system/interface yuanxu-load-modules)
        (only-in :tao3k/yuanxu/observability/testing-fixture yuanxu-test-fixture)
        (only-in :tao3k/agentic-ai-lab/modules/ai-agentic-context/features/document/types
                 OrgDocGovernanceConfigContract OrgDocGovernanceScopeContract)
        (only-in "../../../fixtures/nix/directory.ss" DirectoryFixture write-source))

(export document-profile-module-test)

(def owner (path-expand "../../../.." (path-directory (this-source-file))))

(.def (DocumentProfileFixture @ DirectoryFixture)
  .prepare:
  (lambda (workspace)
    (def root (.get workspace root))
    (def dest (path-expand "user-interface/profiles/document" root))
    (create-directory* dest)
    (for-each
      (lambda (f)
        (copy-file (path-expand f (path-expand "user-interface/profiles/document" owner))
                   (path-expand f dest)))
      '("types.ss" "objects.ss" "config.ss" "interface.ss" "document.json"))
    (write-source (path-expand "gerbil.pkg" root)
      (string-append "(package: " (symbol->string (gensym 'doc-profile-mod-)) ")\n"))
    (write-source (path-expand "init.ss" root)
      (string-append
        "(import :tao3k/yuanxu/module-system/selection/init-syntax)\n"
        "(yuanxu!\n"
        "  :load-modules \"./user-interface/profiles\" mode: explicit mount: Profiles (document)\n"
        "  :load-modules (from: :tao3k/yuanxu/init ModulesSource) mode: explicit mount: YuanxuModules (json-schema))\n"))
    ;; Clean multi-repo workspace (Core + Lab)
    (def clean-dir (path-expand "clean-ws" root))
    (def dirty-dir (path-expand "dirty-ws" root))
    (write-source (path-expand "core/docs/index.org" clean-dir)
      (string-append
        ":PROPERTIES:\n:OWNER_REPO: gebril-yuanxu\n:DOC_KIND: index\n:STATUS: active\n:END:\n"
        "#+TITLE: Core Yuanxu Index\n\n* Overview\nSee [[file:../module-system/design/01-spec.org][Spec]].\n"))
    (write-source (path-expand "core/module-system/design/01-spec.org" clean-dir)
      (string-append
        ":PROPERTIES:\n:OWNER_REPO: gebril-yuanxu\n:DOC_KIND: design-spec\n:STATUS: active\n:END:\n"
        "#+TITLE: Core Spec\n\n* Scope\nCore mechanism only.\n"))
    (write-source (path-expand "docs/guide.org" clean-dir)
      (string-append
        "#+TITLE: Lab Guide\n#+PROPERTY: OWNER_REPO agentic-ai-lab\n#+PROPERTY: DOC_KIND design-spec\n\n"
        "* Ownership\nConsumes [[file:../core/docs/index.org][Core Index]].\n"))
    (create-directory* (path-expand "user-interface" clean-dir))
    (write-source (path-expand "modules/demo/README.org" clean-dir)
      (string-append
        ":PROPERTIES:\n:OWNER_REPO: agentic-ai-lab\n:DOC_KIND: module-readme\n:STATUS: active\n:MODULE_IDENTITY: demo\n:END:\n"
        "#+TITLE: Demo Module Library\n\n"
        "* Module Identity and Boundary\nPure demo module.\n"
        "* Options and Types\nDemoScope.\n"
        "* Public POO Interface and Functions\nDemo facade.\n"
        "* Hygienic Macros\nNone.\n"
        "* Downstream Usage\nAccess via init.exports.\n"
        "* Verification\nRun just test-file.\n"))
    (write-source (path-expand "modules/evidence-assessment/research/legacy/old.org" clean-dir)
      "#+TITLE: Legacy Archive\nExcluded from module-readme audit.\n")

    ;; Violating multi-repo workspace (Core leak + link escape + Lab duplicate + symlink + bad module README)
    (write-source (path-expand "core/docs/leak.org" dirty-dir)
      (string-append
        ":PROPERTIES:\n:OWNER_REPO: gebril-yuanxu\n:DOC_KIND: design-spec\n:END:\n"
        "#+TITLE: Leaked\n\n* Notes\nMentions agentic-ai-lab and [[file:../../docs/x.org][Lab]].\n"))
    (create-directory* (path-expand "user-interface" dirty-dir))
    (create-directory* (path-expand "core/module-system/design" dirty-dir))
    (write-source (path-expand "docs/44-current-project-programming-style.org" dirty-dir)
      (string-append
        "#+TITLE: Dup Style\n#+PROPERTY: OWNER_REPO agentic-ai-lab\n#+PROPERTY: DOC_KIND design-spec\n\n"
        "* Ownership\nDuplicates Core style doc.\n"))
    (create-symbolic-link (path-expand "core/docs/leak.org" dirty-dir)
                          (path-expand "docs/linked.org" dirty-dir))
    (write-source (path-expand "modules/demo/README.org" dirty-dir)
      (string-append
        ":PROPERTIES:\n:OWNER_REPO: agentic-ai-lab\n:DOC_KIND: module-readme\n:STATUS: active\n:END:\n"
        "#+TITLE: Broken README\n\n* Notes\nMissing identity and required sections.\n"))

    (.o (:: resource [workspace])
        view: (yuanxu-load-modules (path-expand "init.ss" (.get resource root)))
        scope: (.get (.get resource view) modules Profiles document)
        clean-root: clean-dir
        dirty-root: dirty-dir)))

(def document-profile-module-test
  (test-suite "User Interface Document Governance Profile (`Profiles/document`)"
    (yuanxu-test-fixture "loads L1 document.json via json-proto and exposes multi-repo governance scope"
      (fx DocumentProfileFixture)
      (def scope (.get fx scope))
      (check-equal? (object? (validate OrgDocGovernanceScopeContract scope)) #t)
      (check-equal? (.get scope repo-order) '(core-yuanxu agentic-ai-lab agentic-ai-lab-module-readmes))
      (def preview (.get scope preview))
      (check-equal? (.ref preview 'repo-count) 3)
      (check-equal? (.ref (.ref (.ref preview 'repos) 'core-yuanxu) 'owner-repo) 'gebril-yuanxu)
      (check-equal? (.ref (.ref (.ref preview 'repos) 'agentic-ai-lab) 'owner-repo) 'agentic-ai-lab)
      (check-equal? (.ref (.ref (.ref preview 'repos) 'agentic-ai-lab-module-readmes) 'owner-repo) 'agentic-ai-lab)
      ;; Cached access returns identical scope/preview
      (check-equal? (eq? (.get fx scope) scope) #t)
      (check-equal? (eq? (.get scope preview) preview) #t))

    (yuanxu-test-fixture "audits clean and violating multi-repo workspaces with symlink confinement"
      (fx DocumentProfileFixture)
      (def scope (.get fx scope))
      (def validate-ws (.get scope validate-workspace))

      ;; 1. Clean workspace passes with 4/4 clean docs (Core + Lab + Module README, legacy excluded)
      (def clean-receipt (validate-ws (.get fx clean-root)))
      (check-equal? (.ref clean-receipt 'total-documents) 4)
      (check-equal? (.ref clean-receipt 'clean-documents) 4)
      (check-equal? (.ref clean-receipt 'violating-documents) 0)
      (check-equal? (.ref clean-receipt 'passed?) #t)
      (check-equal? (.ref clean-receipt 'action-authority?) #f)

      ;; 2. Violating workspace in default `enforce` mode blocks (`passed? #f`) and reports all violations + symlink
      (def dirty-receipt (validate-ws (.get fx dirty-root)))
      (check-equal? (.ref dirty-receipt 'total-documents) 4)
      (check-equal? (.ref dirty-receipt 'clean-documents) 0)
      (check-equal? (.ref dirty-receipt 'violating-documents) 4)
      (check-equal? (.ref dirty-receipt 'passed?) #f)
      (def breakdown (map car (.ref dirty-receipt 'rule-breakdown)))
      (check-equal? (and (member "core-yuanxu.term-isolation" breakdown) #t) #t)
      (check-equal? (and (member "core-yuanxu.link-confinement" breakdown) #t) #t)
      (check-equal? (and (member "agentic-ai-lab.duplicate-spec" breakdown) #t) #t)
      (check-equal? (and (member "agentic-ai-lab-module-readmes.prop.module_identity" breakdown) #t) #t)
      (check-equal? (and (member "org.workspace-symlink" breakdown) #t) #t))

    (yuanxu-test-fixture "layered report override switches to non-blocking audit and invalid configs are rejected"
      (fx DocumentProfileFixture)
      (def scope (.get fx scope))
      (def base-cfg (.get scope config))
      (def base-repos (.ref base-cfg 'repos))
      (def report-cfg
        (.o (:: @ base-cfg)
            repos: (.o (:: @ base-repos)
                       core-yuanxu: (.o (:: @ (.ref base-repos 'core-yuanxu)) mode: 'report)
                       agentic-ai-lab: (.o (:: @ (.ref base-repos 'agentic-ai-lab)) mode: 'report)
                       agentic-ai-lab-module-readmes:
                       (.o (:: @ (.ref base-repos 'agentic-ai-lab-module-readmes)) mode: 'report))))
      (def report-scope (.cc scope 'config report-cfg))
      (def dirty-report ((.get report-scope validate-workspace) (.get fx dirty-root)))
      (check-equal? (.ref dirty-report 'passed?) #t)
      (check-equal? (.ref dirty-report 'violating-documents) 4)
      (check-exception
        (validate OrgDocGovernanceConfigContract
                  (.o repo-order: '(core-yuanxu)
                      repos: (.o core-yuanxu: (.o owner-repo: 'gebril-yuanxu
                                                  roots: 42
                                                  mode: 'report))))
        TypeError?)
      (check-exception
        (.cc scope 'config
             (.o repo-order: '(core-yuanxu)
                 repos: (.o core-yuanxu: (.o owner-repo: 'gebril-yuanxu
                                             roots: '("core/docs")
                                             mode: 'bogus-mode))))
        true))))
