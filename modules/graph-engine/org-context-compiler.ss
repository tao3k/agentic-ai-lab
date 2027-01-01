;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Public Org Context Compiler & Admission Facade (`modules/graph-engine/org-context-compiler.ss`).
;;; Re-exports modularized `org-context-attestation.ss`, `org-context-compiler-core.ss`,
;;; and `org-context-admission.ss`.

(import "org-context-attestation.ss"
        "org-context-compiler-core.ss"
        "org-context-admission.ss")

(export OrgCompiledContextGraph.
        OrgCompiledContextGraphType
        org-compiled-context-graph?
        FusedReconcileDisclosure.
        FusedReconcileDisclosureType
        fused-reconcile-disclosure?
        AgentOrgAdmissionReceipt.
        AgentOrgAdmissionReceiptType
        agent-org-admission-receipt?
        org-context->obligation-graph
        compute-org-discharge-receipt
        compute-org-imported-discharge-receipt
        parse-imported-discharge-ledger
        format-imported-discharge-ledger
        compiled-graph-effective-evidence
        fused-ascent-reconcile-and-disclose
        compiled-graph-matches-entry-text?
        admit-agent-org-document
        admit-agent-org-mutation)
