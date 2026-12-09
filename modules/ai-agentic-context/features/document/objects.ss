;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Boundary: POO prototypes and Yuanxu Feature refinement for
;;; `(ai-agentic-context +document)`.
;;; Consumers instantiate `DocGovernanceScope.` in their User Interface
;;; (`user-interface/profiles/document`) with a JSON/POO config, or inherit
;;; from `BaseOrgDocumentContract.` for custom higher-order Org rules.

(import (only-in :clan/poo/object object<-alist)
        "types.ss"
        "func.ss"
        "doc-governance-workspace.ss"
        "doc-governance-objects.ss"
        "readme-projector.ss"
        "readme-projector-objects.ss"
        "arch-audit.ss"
        "arch-audit-workspace.ss"
        "arch-audit-objects.ss"
        "repo-contracts.ss"
        "repo-contracts-workspace.ss"
        "repo-contracts-objects.ss"
        "org-modularize-objects.ss")

(export BaseOrgDocumentContract.
        DocGovernanceScope.
        ModuleReadmeScope.
        ModuleArchitectureScope.
        RepoContractsScope.
        OrgModularizeScope.
        ContextDocumentExports
        EnableContextDocument)

(def ContextDocumentExports
  (object<-alist
   (list
    (cons 'kind 'context.org-doc-feature-exports.v1)
    ;; Reusable POO prototypes
    (cons 'BaseOrgDocumentContract. BaseOrgDocumentContract.)
    (cons 'DocGovernanceScope. DocGovernanceScope.)
    (cons 'ModuleReadmeScope. ModuleReadmeScope.)
    (cons 'ModuleArchitectureScope. ModuleArchitectureScope.)
    (cons 'RepoContractsScope. RepoContractsScope.)
    (cons 'OrgModularizeScope. OrgModularizeScope.)
    ;; Contracts
    (cons 'OrgDocRepoGovernanceConfig OrgDocRepoGovernanceConfig)
    (cons 'OrgDocGovernanceConfigContract OrgDocGovernanceConfigContract)
    (cons 'OrgDocGovernanceScopeContract OrgDocGovernanceScopeContract)
    (cons 'ModuleReadmeProjectorConfigContract ModuleReadmeProjectorConfigContract)
    (cons 'ModuleReadmeScopeContract ModuleReadmeScopeContract)
    (cons 'ModuleArchitectureConfigContract ModuleArchitectureConfigContract)
    (cons 'ModuleArchitectureScopeContract ModuleArchitectureScopeContract)
    (cons 'ModuleArchitectureReceiptType ModuleArchitectureReceiptType)
    (cons 'RepoContractsConfigContract RepoContractsConfigContract)
    (cons 'RepoContractsScopeContract RepoContractsScopeContract)
    (cons 'RepoContractsReceiptType RepoContractsReceiptType)
    (cons 'OrgDocRuleType OrgDocRuleType)
    (cons 'OrgDocDiagnosticType OrgDocDiagnosticType)
    (cons 'OrgDocReceiptType OrgDocReceiptType)
    ;; Graph & predicate helpers
    (cons 'org-doc-context org-doc-context)
    (cons 'org-doc-root org-doc-root)
    (cons 'org-doc-records org-doc-records)
    (cons 'org-doc-children org-doc-children)
    (cons 'org-doc-descendants org-doc-descendants)
    (cons 'org-doc-field org-doc-field)
    (cons 'org-doc-root-property org-doc-root-property)
    (cons 'org-doc-keyword-values org-doc-keyword-values)
    (cons 'org-pred-kind org-pred-kind)
    (cons 'org-pred-field= org-pred-field=)
    (cons 'org-pred-field-ci= org-pred-field-ci=)
    (cons 'org-pred-field-in org-pred-field-in)
    (cons 'org-pred-field-prefix org-pred-field-prefix)
    (cons 'org-pred-field-contains org-pred-field-contains)
    (cons 'org-pred-not org-pred-not)
    (cons 'org-pred-and org-pred-and)
    (cons 'org-pred-or org-pred-or)
    (cons 'org-link-file-path org-link-file-path)
    (cons 'org-link-confined? org-link-confined?)
    ;; Higher-order rule combinators
    (cons 'org-doc-diagnostic org-doc-diagnostic)
    (cons 'org-doc-rule org-doc-rule)
    (cons 'org-rule-all org-rule-all)
    (cons 'org-rule-any org-rule-any)
    (cons 'org-rule-not org-rule-not)
    (cons 'org-rule-when org-rule-when)
    (cons 'org-rule-forall org-rule-forall)
    (cons 'org-rule-exists org-rule-exists)
    (cons 'org-rule-forbid org-rule-forbid)
    (cons 'org-rule-require-keyword org-rule-require-keyword)
    (cons 'org-rule-require-root-property org-rule-require-root-property)
    (cons 'org-rule-require-headings org-rule-require-headings)
    (cons 'org-rule-forbid-link-escape org-rule-forbid-link-escape)
    (cons 'org-rule-forbid-terms org-rule-forbid-terms)
    (cons 'org-rule-forbid-filenames org-rule-forbid-filenames)
    ;; Compilation & evaluation
    (cons 'compile-repo-contract org-doc-compile-repo-contract)
    (cons 'compile-governance-config org-doc-compile-governance-config)
    (cons 'evaluate-source org-doc-evaluate-source)
    (cons 'evaluate-snapshot org-doc-evaluate-snapshot)
    ;; Confined workspace audit boundary
    (cons 'validate-repo-workspace org-doc-validate-repo-workspace)
    (cons 'validate-governance-workspace org-doc-validate-governance-workspace)
    (cons 'receipt-rule-breakdown org-doc-receipt-rule-breakdown)
    ;; Pure homoiconic Scheme -> Org-Contract module README projection
    (cons 'scheme-source->forms scheme-source->forms)
    (cons 'scheme-forms-extract-surface scheme-forms-extract-surface)
    (cons 'scheme-interface-descriptor scheme-interface-descriptor)
    (cons 'project-module-readme-org project-module-readme-org)
    ;; Pure Scheme AST + Orgize AST Gate 2 module architecture auditor
    (cons 'audit-scheme-source org-arch-audit-scheme-source)
    (cons 'audit-text-leaks org-arch-audit-text-leaks)
    (cons 'audit-module-readme-org org-arch-audit-module-readme)
    (cons 'audit-architecture-workspace org-module-architecture-audit-workspace)
    ;; Pure Scheme repository contract & modularity auditors
    (cons 'parse-toml parse-toml)
    (cons 'glob-match? glob-match?)
    (cons 'parse-semver parse-semver)
    (cons 'audit-repo-license org-repo-audit-license-workspace)
    (cons 'audit-repo-version org-repo-audit-version-workspace)
    (cons 'audit-repo-namespace org-repo-audit-namespace-workspace)
    (cons 'audit-repo-scheme-modularity org-repo-audit-scheme-modularity-workspace)
    (cons 'audit-repo-org-modularity org-repo-audit-org-modularity-workspace)
    (cons 'audit-repo-all-contracts org-repo-audit-all-contracts-workspace))))

(def EnableContextDocument
  (make-context-document-refinement ContextDocumentExports))
