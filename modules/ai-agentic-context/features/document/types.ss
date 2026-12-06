;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Boundary: typed Contracts for `(ai-agentic-context +document)` — the
;;; reusable higher-order Org Document Contract Library Feature.
;;; Invariant: every configuration field uses a JSON-decodable Type so
;;; User Interface instances (`user-interface/profiles/document`) can compose
;;; L1 JSON layers through `json-proto` with zero boilerplate.

(import (only-in :clan/poo/object .cc .ref .slot? object?)
        (only-in :clan/poo/number UInt)
        (only-in :clan/poo/type define-type Type. Record MonomorphicObject List String Symbol Bool OrFalse))

(export OrgDocRepoGovernanceConfig
        OrgDocGovernanceConfigContract
        OrgDocGovernanceScopeContract
        ModuleReadmeProjectorConfigContract
        ModuleReadmeScopeContract
        ModuleArchitectureConfigContract
        ModuleArchitectureScopeContract
        ModuleArchitectureReceiptType
        RepoContractsConfigContract
        RepoContractsScopeContract
        RepoContractsReceiptType
        ContextDocumentFeatureContract
        OrgDocRuleType
        OrgDocDiagnosticType
        OrgDocReceiptType)

(def OrgDocRepoGovernanceConfig
  (Record owner-repo: (list Symbol)
          repo-root: (list String optional: #t default: "")
          roots: (list (List String))
          filename-filter: (list (OrFalse String) optional: #t default: #f)
          exclude-prefixes: (list (List String) optional: #t default: '())
          mode: (list Symbol)
          allow-link-escape?: (list Bool optional: #t default: #f)
          allowed-link-prefixes: (list (List String) optional: #t default: '())
          allowed-doc-kinds: (list (List String) optional: #t default: '())
          allowed-statuses: (list (List String) optional: #t default: '())
          required-keywords: (list (List String) optional: #t default: '())
          required-root-properties: (list (List String) optional: #t default: '())
          required-sections-by-kind: (list (MonomorphicObject (List String)) optional: #t)
          forbidden-terms: (list (List String) optional: #t default: '())
          exempt-doc-kinds: (list (List String) optional: #t default: '())
          forbidden-filenames: (list (List String) optional: #t default: '())))

(def OrgDocGovernanceConfigContract
  (Record repo-order: (list (List Symbol))
          repos: (list (MonomorphicObject OrgDocRepoGovernanceConfig))))

(define-type (OrgDocRuleType @ Type.)
  identity: 'ai-agentic-context/org-doc-rule
  .element?: (lambda (value)
               (and (object? value)
                    (.slot? value 'kind)
                    (eq? (.ref value 'kind) 'context.org-doc-rule.v1)
                    (.slot? value 'id)
                    (string? (.ref value 'id))
                    (.slot? value '.check)
                    (procedure? (.ref value '.check)))))

(define-type (OrgDocDiagnosticType @ Type.)
  identity: 'ai-agentic-context/org-doc-diagnostic
  .element?: (lambda (value)
               (and (object? value)
                    (.slot? value 'kind)
                    (eq? (.ref value 'kind) 'context.org-doc-diagnostic.v1)
                    (.slot? value 'rule-id)
                    (string? (.ref value 'rule-id))
                    (.slot? value 'severity)
                    (memq (.ref value 'severity) '(error warning info))
                    (.slot? value 'message)
                    (string? (.ref value 'message)))))

(define-type (OrgDocReceiptType @ Type.)
  identity: 'ai-agentic-context/org-doc-receipt
  .element?: (lambda (value)
               (and (object? value)
                    (.slot? value 'kind)
                    (eq? (.ref value 'kind) 'context.org-doc-receipt.v1)
                    (.slot? value 'passed?)
                    (boolean? (.ref value 'passed?))
                    (.slot? value 'diagnostics)
                    (list? (.ref value 'diagnostics))
                    (.slot? value 'action-authority?)
                    (eq? (.ref value 'action-authority?) #f))))

(define-type (OrgDocGovernanceScopeContract @ Type.)
  identity: 'ai-agentic-context/org-doc-governance-scope
  .element?: (lambda (value)
               (and (object? value)
                    (.slot? value 'repo-order)
                    (list? (.ref value 'repo-order))
                    (.slot? value 'contracts)
                    (object? (.ref value 'contracts))
                    (.slot? value 'preview)
                    (object? (.ref value 'preview)))))

(def ModuleReadmeProjectorConfigContract
  (Record owner-repo: (list Symbol)
          modules-root: (list String optional: #t default: "modules")
          init-module-path: (list String)
          init-exports-symbol: (list String)
          package-prefix: (list String)
          preserve-domain-notes: (list (List String) optional: #t default: '())
          boundaries: (list (MonomorphicObject String))))

(define-type (ModuleReadmeScopeContract @ Type.)
  identity: 'ai-agentic-context/module-readme-scope
  .element?: (lambda (value)
               (and (object? value)
                    (.slot? value 'config)
                    (object? (.ref value 'config))
                    (.slot? value 'preview)
                    (object? (.ref value 'preview))
                    (.slot? value 'check-workspace)
                    (procedure? (.ref value 'check-workspace))
                    (.slot? value 'project-workspace!)
                    (procedure? (.ref value 'project-workspace!)))))

(def ModuleArchitectureConfigContract
  (Record owner-repo: (list Symbol)
          package-prefix: (list String)
          modules-root: (list String optional: #t default: "modules")
          ui-root: (list String optional: #t default: "")
          required-readme-sections: (list (List String))
          io-primitives: (list (List String))
          forbidden-ui-leak-roots: (list (List String) optional: #t default: '())
          forbidden-user-path-roots: (list (List String) optional: #t default: '())
          wildcard-export-exempt-path-fragments: (list (List String) optional: #t default: '())))

(define-type (ModuleArchitectureReceiptType @ Type.)
  identity: 'ai-agentic-context/module-architecture-receipt
  .element?: (lambda (value)
               (and (object? value)
                    (.slot? value 'kind)
                    (eq? (.ref value 'kind) 'context.module-architecture-receipt.v1)
                    (.slot? value 'scanned-files)
                    (integer? (.ref value 'scanned-files))
                    (.slot? value 'procedures)
                    (integer? (.ref value 'procedures))
                    (.slot? value 'modules)
                    (integer? (.ref value 'modules))
                    (.slot? value 'primary-readmes)
                    (integer? (.ref value 'primary-readmes))
                    (.slot? value 'enforced-violations)
                    (integer? (.ref value 'enforced-violations))
                    (.slot? value 'passed?)
                    (boolean? (.ref value 'passed?))
                    (.slot? value 'action-authority?)
                    (eq? (.ref value 'action-authority?) #f))))

(define-type (ModuleArchitectureScopeContract @ Type.)
  identity: 'ai-agentic-context/module-architecture-scope
  .element?: (lambda (value)
               (and (object? value)
                    (.slot? value 'config)
                    (object? (.ref value 'config))
                    (.slot? value 'preview)
                    (object? (.ref value 'preview))
                    (.slot? value 'audit-workspace)
                    (procedure? (.ref value 'audit-workspace))
                    (.slot? value 'audit-scheme-source)
                    (procedure? (.ref value 'audit-scheme-source))
                    (.slot? value 'audit-module-readme)
                    (procedure? (.ref value 'audit-module-readme)))))

(def CanonicalLicenseFileSpec
  (Record path: (list String)
          markers: (list (List String))))

(def TomlVersionTargetSpec
  (Record path: (list String)
          keys: (list (List String))))

(def JsonVersionTargetSpec
  (Record path: (list String)
          label: (list String)
          keys: (list (List String))))

(def LineAbiTargetSpec
  (Record path: (list String)
          label: (list String)
          major-prefix: (list String)
          minor-prefix: (list String)
          suffix: (list String optional: #t default: "")))

(def RepoContractsConfigContract
  (Record license-expression: (list String)
          copyright-text: (list String)
          reuse-file: (list String optional: #t default: "REUSE.toml")
          root-license-and-marker: (list String)
          canonical-license-files: (list (List CanonicalLicenseFileSpec))
          published-license-copies: (list (List String))
          version-file: (list String optional: #t default: "VERSION")
          toml-version-targets: (list (List TomlVersionTargetSpec))
          json-version-targets: (list (List JsonVersionTargetSpec))
          pkgconfig-file: (list String)
          scheme-abi-file: (list String)
          line-abi-targets: (list (List LineAbiTargetSpec))
          obsolete-product-stem: (list (List String))
          obsolete-product-separators: (list (List String))
          obsolete-module-prefix-parts: (list (List String))
          allowed-git-ref-parts: (list (List String))
          namespace-evidence-suffixes: (list (List String))
          namespace-source-suffixes: (list (List String))
          namespace-source-filenames: (list (List String))
          proof-pin-submodule: (list String)
          proof-pin-lakefile: (list String)
          proof-pin-manifest: (list String)
          proof-pin-url: (list String)
          proof-pin-package: (list String)
          proof-pin-subdir: (list String)
          scheme-modularity-roots: (list (List String))
          scheme-max-lines: (list UInt optional: #t default: 1000)
          org-modularity-roots: (list (List String))
          org-max-lines: (list UInt optional: #t default: 1000)
          org-frozen-prefixes: (list (List String) optional: #t default: '())))

(define-type (RepoContractsReceiptType @ Type.)
  identity: 'ai-agentic-context/repo-contracts-receipt
  .element?: (lambda (value)
               (and (object? value)
                    (.slot? value 'kind)
                    (eq? (.ref value 'kind) 'context.repo-contracts-receipt.v1)
                    (.slot? value 'license)
                    (object? (.ref value 'license))
                    (.slot? value 'version)
                    (object? (.ref value 'version))
                    (.slot? value 'namespace)
                    (object? (.ref value 'namespace))
                    (.slot? value 'scheme-modularity)
                    (object? (.ref value 'scheme-modularity))
                    (.slot? value 'org-modularity)
                    (object? (.ref value 'org-modularity))
                    (.slot? value 'passed?)
                    (boolean? (.ref value 'passed?))
                    (.slot? value 'action-authority?)
                    (eq? (.ref value 'action-authority?) #f))))

(define-type (RepoContractsScopeContract @ Type.)
  identity: 'ai-agentic-context/repo-contracts-scope
  .element?: (lambda (value)
               (and (object? value)
                    (.slot? value 'config)
                    (object? (.ref value 'config))
                    (.slot? value 'preview)
                    (object? (.ref value 'preview))
                    (.slot? value 'audit-license)
                    (procedure? (.ref value 'audit-license))
                    (.slot? value 'audit-version)
                    (procedure? (.ref value 'audit-version))
                    (.slot? value 'audit-namespace)
                    (procedure? (.ref value 'audit-namespace))
                    (.slot? value 'audit-scheme-modularity)
                    (procedure? (.ref value 'audit-scheme-modularity))
                    (.slot? value 'audit-org-modularity)
                    (procedure? (.ref value 'audit-org-modularity))
                    (.slot? value 'audit-all)
                    (procedure? (.ref value 'audit-all)))))

(define-type (ContextDocumentFeatureContract @ Type.)
  identity: 'ai-agentic-context/document-feature
  .element?: (lambda (scope)
               (and (object? scope)
                    (.slot? scope 'document)
                    (object? (.ref scope 'document)))))
