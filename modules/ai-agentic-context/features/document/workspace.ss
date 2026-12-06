;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Boundary: unified workspace scanner re-export facade for
;;; `(ai-agentic-context +document)`. Individual CLI tools import the minimal
;;; decoupled scanner (`doc-governance-workspace.ss`, `arch-audit-workspace.ss`,
;;; `readme-projector-workspace.ss`, `repo-contracts-workspace.ss`) directly.

(import "doc-governance-workspace.ss"
        "readme-projector-workspace.ss"
        "arch-audit-workspace.ss")

(export org-doc-collect-repo-entries
        org-doc-evaluate-confined-entry
        org-doc-build-repo-receipt
        org-doc-validate-repo-workspace
        org-doc-validate-governance-workspace
        org-doc-receipt-rule-breakdown
        org-module-readme-check-workspace
        org-module-readme-project-workspace!
        org-module-architecture-audit-workspace)
