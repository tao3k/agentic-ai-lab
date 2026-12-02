;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

(import :std/test
        (only-in :clan/poo/object .get .slot?)
        (only-in :tao3k/yuanxu/observability/testing-case yuanxu-test-case)
        (only-in :tao3k/agentic-ai-lab/t/yanxu/interface Lab))

(export graph-engine-module-test)

(def graph-engine-module-test
  (test-suite "GraphEngine Yuanxu module publication"
    (yuanxu-test-case "loads pure GraphEngine core without loading optional +sqlite-turso Feature"
      (def scope (.get Lab graph-engine))
      (check-equal? (.get scope library)
                    'tao3k/agentic-ai-lab/modules/graph-engine/interface)
      (check (procedure? (.get scope reconcile-frontier)) => #t)
      (check (procedure? (.get scope plan-funflow-c4-frontier)) => #t)
      (check (procedure? (.get scope reconcile-to-fixed-point)) => #t)
      (check (procedure? (.get scope reconcile-event-stream)) => #t)
      (check (procedure? (.get scope work-snapshot->obligation-graph)) => #t)
      (check (procedure? (.get scope attenuate-delegation-envelope)) => #t)
      (check (procedure? (.get scope admit-delegated-execution-fence)) => #t)
      (check (procedure? (.get scope make-context-trunk)) => #t)
      (check (procedure? (.get scope spawn-trunk-branch)) => #t)
      (check (procedure? (.get scope execute-branch-funflow-dag)) => #t)
      (check (procedure? (.get scope absorb-branch-contribution)) => #t)
      (check (procedure? (.get scope converge-trunk-to-apex)) => #t)
      (check (procedure? (.get scope plan-trunk-journal-handoff)) => #t)
      (check (procedure? (.get scope project-recovered-trunk-receipt)) => #t)
      (check (procedure? (.get scope make-graph-cedar-handoff)) => #t)
      (check (procedure? (.get scope admit-graph-nono-sandbox)) => #t)
      (check (procedure? (.get scope org-context->obligation-graph)) => #t)
      (check (procedure? (.get scope fused-ascent-reconcile-and-disclose)) => #t)
      (check (procedure? (.get scope admit-agent-org-document)) => #t)
      (check (procedure? (.get scope admit-agent-org-mutation)) => #t)
      (check (procedure? (.get scope apply-governed-org-edits)) => #t)
      (check (procedure? (.get scope project-frontier-to-org-edits)) => #t)
      (check (procedure? (.get scope org-writeback-receipt->marlin-handoff)) => #t)
      (check (procedure? (.get scope make-typed-org-context-patch)) => #t)
      (check (procedure? (.get scope make-org-worktree-writeback-proposal)) => #t)
      (check (procedure? (.get scope analyze-concurrent-org-writebacks)) => #t)
      (check (procedure? (.get scope reconcile-concurrent-org-writebacks)) => #t)
      (check (procedure? (.get scope propagate-upstream-org-change)) => #t)
      (check (procedure? (.get scope can-archive-org-governed-actor?)) => #t)
      (check (procedure? (.get scope governed-durable-org-claim-writeback)) => #t)
      (check (procedure? (.get scope governed-durable-org-handover-writeback)) => #t)
      (check (procedure? (.get scope make-governed-context-trunk)) => #t)
      (check (procedure? (.get scope make-org-driven-governed-trunk)) => #t)
      (check (procedure? (.get scope condense-graph-sccs)) => #t)
      (check (procedure? (.get scope execute-unified-graph)) => #t)
      ;; Yuanxu INV-6 cold-feature check: default pure GraphEngine NEVER exposes sqlite-turso!
      (check (.slot? scope 'sqlite-turso) => #f))))
