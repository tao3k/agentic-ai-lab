;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Focused tests for the `(ai-agentic-context +document)` Yuanxu Feature:
;;; higher-order Org document contract combinators, POO inheritance,
;;; link confinement, cross-repo term isolation, and opt-in Feature gating.

(import :std/test
        (only-in :std/source this-source-file)
        (only-in :clan/poo/object .def .o .ref .get .slot?)
        (only-in :clan/poo/type validate)
        (only-in :tao3k/yuanxu/module-system/interface yuanxu-load-modules)
        (only-in :tao3k/yuanxu/observability/testing-fixture yuanxu-test-fixture)
        (only-in :tao3k/agentic-ai-lab/modules/ai-agentic-context/features/document/types
                 OrgDocGovernanceConfigContract ContextDocumentFeatureContract
                 OrgDocRuleType OrgDocReceiptType)
        :tao3k/agentic-ai-lab/modules/ai-agentic-context/features/document/func
        :tao3k/agentic-ai-lab/modules/ai-agentic-context/features/document/syntax
        :tao3k/agentic-ai-lab/modules/ai-agentic-context/features/document/readme-projector
        :tao3k/agentic-ai-lab/modules/ai-agentic-context/features/document/objects
        (only-in "../../../fixtures/nix/directory.ss" DirectoryFixture write-source))

(export ai-agentic-context-document-feature-test)

(def owner (path-expand "../../../.." (path-directory (this-source-file))))
(def ctx-module-dir (path-expand "modules/ai-agentic-context" owner))

(.def (FeatureOptInFixture @ DirectoryFixture)
  .prepare:
  (lambda (workspace)
    (def root (.get workspace root))
    (write-source (path-expand "gerbil.pkg" root)
      (string-append "(package: " (symbol->string (gensym 'doc-feature-optin-)) ")\n"))
    (write-source (path-expand "init-core-only.ss" root)
      (string-append
        "(import :tao3k/yuanxu/module-system/selection/init-syntax)\n"
        "(yuanxu!\n"
        "  :load-modules " (object->string ctx-module-dir) " mode: explicit mount: CoreOnly\n"
        "  (ai-agentic-context @ " (object->string ctx-module-dir) "))\n"))
    (write-source (path-expand "init-with-doc.ss" root)
      (string-append
        "(import :tao3k/yuanxu/module-system/selection/init-syntax)\n"
        "(yuanxu!\n"
        "  :load-modules " (object->string ctx-module-dir) " mode: explicit mount: WithDoc\n"
        "  (ai-agentic-context @ " (object->string ctx-module-dir) " +document))\n"))
    (.o (:: resource [workspace])
        core-only: (yuanxu-load-modules (path-expand "init-core-only.ss" (.get resource root)))
        with-doc: (yuanxu-load-modules (path-expand "init-with-doc.ss" (.get resource root))))))

(def (diag-rule-ids receipt)
  (map (lambda (d) (.ref d 'rule-id)) (.ref receipt 'diagnostics)))

(define-org-doc-contract (StrictCoreContract. @ BaseOrgDocumentContract.)
  owner-repo: 'gebril-yuanxu
  repo-root: "core"
  roots: '("core/docs" "core/module-system/design")
  mode: 'enforce
  allow-link-escape?: #f
  allowed-doc-kinds: '("index" "design-spec" "rfc" "historical-archive")
  allowed-statuses: '("draft" "active" "archived")
  required-keywords: '("TITLE")
  required-root-properties: '("OWNER_REPO" "DOC_KIND")
  required-sections-by-kind: (.o design-spec: '("Scope") rfc: '("Motivation"))
  forbidden-terms: '("agentic-ai-lab" "marlin-agent-core")
  exempt-doc-kinds: '("historical-archive"))

(define-org-doc-contract (StrictLabContract. @ BaseOrgDocumentContract.)
  owner-repo: 'agentic-ai-lab
  repo-root: ""
  roots: '("docs")
  mode: 'enforce
  allow-link-escape?: #f
  allowed-link-prefixes: '("core/docs" "core/module-system/design" "modules")
  allowed-doc-kinds: '("index" "design-spec" "consumer-migration" "historical-archive")
  allowed-statuses: '("draft" "active" "archived")
  required-keywords: '("TITLE")
  required-root-properties: '("OWNER_REPO" "DOC_KIND")
  required-sections-by-kind: (.o design-spec: '("Ownership"))
  exempt-doc-kinds: '("index" "historical-archive")
  forbidden-filenames: '("44-current-project-programming-style"))

(def ai-agentic-context-document-feature-test
  (test-suite "AI Agentic-context +document Feature & Higher-Order Org Contracts"
    (test-case "higher-order combinators & macro surface evaluate pure OrgElementGraphs"
      (def core-profile (org-doc-compile-repo-contract 'core-yuanxu StrictCoreContract.))
      (check-equal? (.ref core-profile 'owner-repo) 'gebril-yuanxu)
      (check-equal? (.ref core-profile 'repo-root) "core")

      ;; 1. Clean Core design-spec passes with zero diagnostics and action-authority?: #f
      (def clean-core-org
        (string-append
          ":PROPERTIES:\n"
          ":OWNER_REPO: gebril-yuanxu\n"
          ":DOC_KIND: design-spec\n"
          ":STATUS: active\n"
          ":END:\n"
          "#+TITLE: Yuanxu Source Roles\n\n"
          "* Scope\n"
          "See [[file:./02-prelude.org][Prelude]] for details.\n"))
      (def clean-receipt
        (org-doc-evaluate-source core-profile "core/docs/01-roles.org" clean-core-org))
      (check-equal? (object? (validate OrgDocReceiptType clean-receipt)) #t)
      (check-equal? (.ref clean-receipt 'passed?) #t)
      (check-equal? (.ref clean-receipt 'clean?) #t)
      (check-equal? (.ref clean-receipt 'error-count) 0)
      (check-equal? (.ref clean-receipt 'action-authority?) #f)

      ;; 2. Core doc with Lab leak + link escape + missing Scope + invalid STATUS fails enforce
      (def leaky-core-org
        (string-append
          ":PROPERTIES:\n"
          ":OWNER_REPO: gebril-yuanxu\n"
          ":DOC_KIND: design-spec\n"
          ":STATUS: bogus-status\n"
          ":END:\n"
          "#+TITLE: Leaked Lab Doc\n\n"
          "* Notes\n"
          "Mentions agentic-ai-lab and links [[file:../../docs/lab-only.org][Lab]].\n"))
      (def leaky-receipt
        (org-doc-evaluate-source core-profile "core/docs/99-leak.org" leaky-core-org))
      (check-equal? (.ref leaky-receipt 'passed?) #f)
      (check-equal? (.ref leaky-receipt 'clean?) #f)
      (def ids (diag-rule-ids leaky-receipt))
      (check-equal? (and (member "core-yuanxu.status-vocab" ids) #t) #t)
      (check-equal? (and (member "core-yuanxu.sections.design-spec.scope" ids) #t) #t)
      (check-equal? (and (member "core-yuanxu.link-confinement" ids) #t) #t)
      (check-equal? (and (member "core-yuanxu.term-isolation" ids) #t) #t)

      ;; 3. historical-archive is exempt from term-isolation, while link confinement STILL holds
      (def archived-core-org
        (string-append
          ":PROPERTIES:\n"
          ":OWNER_REPO: gebril-yuanxu\n"
          ":DOC_KIND: historical-archive\n"
          ":END:\n"
          "#+TITLE: Historical Audit\n\n"
          "* Archive\n"
          "Historical mention of agentic-ai-lab stays exempt.\n"))
      (def archived-receipt
        (org-doc-evaluate-source core-profile "core/docs/archive.org" archived-core-org))
      (check-equal? (.ref archived-receipt 'passed?) #t)
      (check-equal? (.ref archived-receipt 'clean?) #t))

    (test-case "Lab contract permits upward Core links while rejecting duplicate specs and workspace escapes"
      (def lab-profile (org-doc-compile-repo-contract 'agentic-ai-lab StrictLabContract.))
      (def good-lab-org
        (string-append
          "#+TITLE: Lab Consumer Guide\n"
          "#+PROPERTY: OWNER_REPO agentic-ai-lab\n"
          "#+PROPERTY: DOC_KIND design-spec\n\n"
          "* Ownership\n"
          "References upstream [[file:../core/docs/01-roles.org][Core Roles]].\n"))
      (def good-receipt
        (org-doc-evaluate-source lab-profile "docs/guide.org" good-lab-org))
      (check-equal? (.ref good-receipt 'passed?) #t)
      (check-equal? (.ref good-receipt 'clean?) #t)

      (def dup-lab-org
        (string-append
          "#+TITLE: Duplicate Style Spec\n"
          "#+PROPERTY: OWNER_REPO agentic-ai-lab\n"
          "#+PROPERTY: DOC_KIND design-spec\n\n"
          "* Ownership\n"
          "Escapes workspace: [[file:../../../etc/passwd][escape]].\n"))
      (def dup-receipt
        (org-doc-evaluate-source lab-profile "docs/44-current-project-programming-style.org" dup-lab-org))
      (check-equal? (.ref dup-receipt 'passed?) #f)
      (def dup-ids (diag-rule-ids dup-receipt))
      (check-equal? (and (member "agentic-ai-lab.duplicate-spec" dup-ids) #t) #t)
      (check-equal? (and (member "agentic-ai-lab.link-confinement" dup-ids) #t) #t))

    (test-case "custom higher-order rules via forall-org-elements, when-org-doc, org-rule-not, org-rule-any"
      (def no-sh-src-in-rfc
        (when-org-doc "custom.rfc-no-raw-shell"
          (lambda (ctx _scope)
            (equal? (org-doc-root-property ctx "DOC_KIND") "rfc"))
          (forall-org-elements "custom.no-shell-blocks"
            (lambda (ctx scope)
              (filter (lambda (r) ((org-pred-kind "src-block") ctx r))
                      (org-doc-descendants ctx scope)))
            (org-rule-not "custom.forbid-bash" 'error
              (org-doc-rule "is-bash"
                (lambda (ctx elem)
                  (if ((org-pred-field-ci= "language" "bash") ctx elem)
                    '()
                    (list (org-doc-diagnostic "not-bash" 'error "not bash")))))
              message: "RFC documents must not embed raw bash blocks"))))
      (check-equal? (object? (validate OrgDocRuleType no-sh-src-in-rfc)) #t)
      (def core-profile (org-doc-compile-repo-contract 'core-yuanxu StrictCoreContract.))
      (def rfc-with-bash
        (string-append
          ":PROPERTIES:\n:OWNER_REPO: gebril-yuanxu\n:DOC_KIND: rfc\n:END:\n"
          "#+TITLE: RFC 999\n* Motivation\n#+begin_src bash\necho hi\n#+end_src\n"))
      (def r1 (org-doc-evaluate-source core-profile "core/docs/rfc-999.org" rfc-with-bash
                                       extra-rules: (list no-sh-src-in-rfc)))
      (check-equal? (.ref r1 'passed?) #f)
      (check-equal? (and (member "custom.forbid-bash" (diag-rule-ids r1)) #t) #t)

      ;; org-rule-any passes when at least one alternative holds
      (def either-section
        (org-rule-any "custom.either-section" 'error
          (list (org-rule-require-headings "h.a" '("Invariants"))
                (org-rule-require-headings "h.b" '("Motivation")))))
      (def r2 (org-doc-evaluate-source core-profile "core/docs/rfc-999.org"
                ":PROPERTIES:\n:OWNER_REPO: gebril-yuanxu\n:DOC_KIND: rfc\n:END:\n#+TITLE: RFC\n* Motivation\n"
                extra-rules: (list either-section)))
      (check-equal? (.ref r2 'passed?) #t))

    (test-case "module-readme Org Contract enforces fixed drawer properties, sections, and filename-filter/exclude-prefixes"
      (define-org-doc-contract (ModuleReadmeContract. @ BaseOrgDocumentContract.)
        owner-repo: 'agentic-ai-lab
        repo-root: ""
        roots: '("modules")
        filename-filter: "README.org"
        exclude-prefixes: '("modules/legacy")
        mode: 'enforce
        allow-link-escape?: #f
        allowed-link-prefixes: '("modules" "init.ss" "t")
        allowed-doc-kinds: '("module-readme" "index")
        allowed-statuses: '("draft" "active" "accepted" "superseded")
        required-keywords: '("TITLE")
        required-root-properties: '("OWNER_REPO" "DOC_KIND" "STATUS" "MODULE_IDENTITY")
        required-sections-by-kind:
        (.o module-readme: '("Module Identity and Boundary"
                             "Options and Types"
                             "Public POO Interface and Functions"
                             "Hygienic Macros"
                             "Downstream Usage"
                             "Verification")))
      (def readme-profile (org-doc-compile-repo-contract 'module-readmes ModuleReadmeContract.))
      (check-equal? (.ref readme-profile 'filename-filter) "README.org")
      (check-equal? (.ref readme-profile 'exclude-prefixes) '("modules/legacy"))
      (def valid-readme
        (string-append
          ":PROPERTIES:\n"
          ":OWNER_REPO: agentic-ai-lab\n"
          ":DOC_KIND: module-readme\n"
          ":STATUS: active\n"
          ":MODULE_IDENTITY: text\n"
          ":END:\n"
          "#+TITLE: Text Module Library\n\n"
          "* Module Identity and Boundary\nPure text library.\n"
          "* Options and Types\nTextScope.\n"
          "* Public POO Interface and Functions\nExposes words and counts.\n"
          "* Hygienic Macros\nNone.\n"
          "* Downstream Usage\nAccess via init.exports.\n"
          "* Verification\nRun just test-file.\n"))
      (def ok-receipt (org-doc-evaluate-source readme-profile "modules/text/README.org" valid-readme))
      (check-equal? (.ref ok-receipt 'passed?) #t)
      (check-equal? (.ref ok-receipt 'clean?) #t)

      ;; Negative mutation: missing MODULE_IDENTITY and missing Verification section
      (def bad-readme
        (string-append
          ":PROPERTIES:\n"
          ":OWNER_REPO: agentic-ai-lab\n"
          ":DOC_KIND: module-readme\n"
          ":STATUS: active\n"
          ":END:\n"
          "#+TITLE: Incomplete Module\n\n"
          "* Module Identity and Boundary\nPure.\n"
          "* Public POO Interface\nSlots.\n"
          "* Downstream Usage\nUsage.\n"))
      (def bad-receipt (org-doc-evaluate-source readme-profile "modules/text/README.org" bad-readme))
      (check-equal? (.ref bad-receipt 'passed?) #f)
      (def bad-ids (diag-rule-ids bad-receipt))
      (check-equal? (and (member "module-readmes.prop.module_identity" bad-ids) #t) #t)
      (check-equal? (and (member "module-readmes.sections.module-readme.verification" bad-ids) #t) #t)

      ;; Homoiconic Scheme AST -> NixOS-style Org-Contract README projection roundtrip
      (def projected-org
        (project-module-readme-org
          "demo"
          (list
            (cons "types.ss"
                  (scheme-source->forms
                    "(def DemoContract (Record fuel: (list UInt) handoff: (list Symbol optional: #t)))"))
            (cons "func.ss"
                  (scheme-source->forms
                    "(def (demo-select policy (catalog : :list)) => :boolean #t)"))
            (cons "syntax.ss"
                  (scheme-source->forms
                    "(export demo-rule)\n(defrules demo-rule () ((_ id body) (demo-select id body)))"))
            (cons "interface.ss"
                  (scheme-source->forms
                    "(.def Demo identity: 'demo tags: '(demo) core: (.o scope-contract: DemoScope exports: (.o select: demo-select)))")))
          boundary: "Demo pure module."
          owner-tests: '("t/yanxu/modules/demo/module-test.ss")))
      (def proj-receipt
        (org-doc-evaluate-source readme-profile "modules/demo/README.org" projected-org))
      (check-equal? (.ref proj-receipt 'passed?) #t)
      (check-equal? (.ref proj-receipt 'clean?) #t))

    (yuanxu-test-fixture "Yuanxu Feature opt-in boundary: +document is absent unless explicitly selected"
      (fx FeatureOptInFixture)
      (def core-scope (.get (.get fx core-only) modules CoreOnly ai-agentic-context))
      (def doc-scope (.get (.get fx with-doc) modules WithDoc ai-agentic-context))
      (check-equal? (.slot? core-scope 'document) #f)
      (check-equal? (.slot? doc-scope 'document) #t)
      (check-equal? (object? (validate ContextDocumentFeatureContract doc-scope)) #t)
      (check-equal? (.ref (.ref doc-scope 'document) 'kind) 'context.org-doc-feature-exports.v1))))
