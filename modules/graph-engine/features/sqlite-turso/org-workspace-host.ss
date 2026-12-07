;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Optional `+sqlite-turso` Confined Workspace Org-Context Host Facade
;;; (`modules/graph-engine/features/sqlite-turso/org-workspace-host.ss`).
;;; Re-exports modularized `org-workspace-{cache,journal,session-ops,commands,rpc}.ss`.

(import "org-workspace-cache.ss"
        "org-workspace-journal.ss"
        "org-workspace-redemption-journal.ss"
        "org-workspace-session-ops.ss"
        "org-workspace-commands.ss"
        "org-workspace-evidence-rpc.ss"
        "org-workspace-observation-rpc.ss"
        "org-workspace-hypothesis-rpc.ss"
        "org-workspace-json-codec.ss"
        "org-workspace-fork-rpc.ss"
        "org-workspace-cursor-rpc.ss"
        "org-workspace-handover-rpc.ss"
        "org-workspace-rpc.ss")

(export make-org-workspace-session-cache
        org-workspace-session-cache?
        org-workspace-session-cache-stats
        org-workspace-session-cache-evict!
        load-journal-entry-attestations
        save-journal-entry-attestations!
        load-journal-entry-mutations
        append-journal-entry-mutation!
        load-journal-entry-observations
        append-journal-entry-observation!
        load-journal-entry-evidence-reseals
        append-journal-entry-evidence-reseal!
        load-journal-entry-conflict-adjudications
        append-journal-entry-conflict-adjudication!
        load-journal-entry-handoff-redemptions
        append-journal-entry-handoff-redemption!
        load-journal-entry-ticket-revocations
        append-journal-entry-ticket-revocation!
        load-journal-entry-audit-archive-seals
        append-journal-entry-audit-archive-seal!
        load-journal-entry-auditor-attestations
        append-journal-entry-auditor-attestation!
        load-journal-causal-events
        open-org-workspace-session
        commit-org-workspace-session-writeback!
        commit-org-workspace-fleet-proposals!
        claim-org-workspace-anchor!
        handover-org-workspace-anchor!
        sweep-org-workspace-upstream-invalidation
        recover-org-workspace-session!
        decode-json-trust-role
        decode-json-evidence-fact
        decode-json-org-edit-op
        decode-json-evidence-chain-entry
        decode-json-evidence-subject-state
        decode-json-evidence-frontier-policy
        reconcile-evidence-frontier-from-json
        decode-json-evidence-lineage-node
        decode-json-competing-hypothesis
        decode-json-hypothesis-branch-proposal
        decode-json-hypothesis-matrix-policy
        decode-json-evidence-bitemporal-seal
        evaluate-hypothesis-branches-from-json
        journal-projected-hypothesis-result->json-table
        journal-projected-hypothesis-result->json-string
        workspace-evaluate-hypotheses-from-json
        two-zone-hypothesis-turn-packet->json-table
        two-zone-hypothesis-turn-packet->json-string
        workspace-hypothesis-turn-packet-from-json
        decode-json-observation-proposer-role
        decode-json-discriminator-observation
        decode-json-evidence-reseal
        decode-json-proto-into
        OrgWorkspaceReadOnlyRpcHandler.
        workspace-record-observation-from-json
        workspace-reseal-evidence-from-json
        concurrent-reconciliation-report->json-table
        counterfactual-discriminator-fork->json-table
        workspace-counterfactual-discriminator-fork-from-json
        adjudicated-reconciliation-report->json-table
        bounded-decision-tree-plan->json-table
        workspace-adjudicate-observation-conflict-from-json
        workspace-plan-discriminator-tree-from-json
        decision-tree-cursor-result->json-table
        workspace-advance-discriminator-tree-from-json
        handover-envelope->json-table
        external-handoff-verdict->json-table
        ticket-redemption-result->json-table
        post-execution-verification-closure->json-table
        ticket-revocation-result->json-table
        investigation-audit-archive-bundle->json-table
        audit-archive-verification-report->json-table
        audit-archive-custody-diff->json-table
        audit-seal-append-result->json-table
        auditor-quorum-verdict->json-table
        decode-json-external-handoff-verdict
        decode-json-external-execution-receipt
        decode-json-ticket-revocation-request
        decode-json-claimed-audit-archive-surface
        decode-json-independent-auditor-attestation
        workspace-build-handover-envelope-from-json
        workspace-evaluate-handover-approval-from-json
        workspace-redeem-handoff-receipt-from-json
        workspace-verify-post-execution-from-json
        workspace-revoke-handoff-ticket-from-json
        workspace-export-audit-archive-from-json
        workspace-verify-audit-archive-from-json
        workspace-diff-audit-archives-from-json
        workspace-seal-audit-archive-from-json
        workspace-record-auditor-attestation-from-json
        workspace-evaluate-auditor-quorum-from-json
        dispatch-workspace-hypothesis-rpc-command
        org-workspace-host-command
        org-workspace-host-handle-json-request
        org-workspace-host-serve-stdio!
        org-workspace-host-cli-main)
