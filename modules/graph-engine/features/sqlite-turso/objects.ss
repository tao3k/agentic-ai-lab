;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Optional Yuanxu Feature refinement for `(graph-engine +sqlite-turso)`.
;;; Never loaded unless explicitly selected by a Marlin/runtime host.

(import (only-in :clan/poo/object .o .ref .slot? object?)
        (only-in :clan/poo/type Type. define-type)
        (only-in "./adapter.ss"
                 plan-turso-substrate-envelope
                 durable-trunk-open
                 durable-trunk-close!
                 durable-trunk-execute-handoff!
                 durable-trunk-execute-marlin-dispatch!
                 durable-trunk-recover-org-writeback
                 durable-trunk-commit-step!
                 durable-trunk-recover)
        (only-in "./org-workspace-host.ss"
                 make-org-workspace-session-cache
                 org-workspace-session-cache?
                 org-workspace-session-cache-stats
                 org-workspace-session-cache-evict!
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
                 org-workspace-host-command
                 org-workspace-host-handle-json-request
                 org-workspace-host-serve-stdio!
                 org-workspace-host-cli-main))

(export GraphEngineSqliteTursoExports
        GraphEngineSqliteTursoContract
        EnableGraphEngineSqliteTurso)

(def GraphEngineSqliteTursoExports
  (.o (substrate := 'sqlite-turso)
      (plan-envelope := plan-turso-substrate-envelope)
      (open := durable-trunk-open)
      (close! := durable-trunk-close!)
      (execute-handoff! := durable-trunk-execute-handoff!)
      (execute-marlin-dispatch! := durable-trunk-execute-marlin-dispatch!)
      (recover-org-writeback := durable-trunk-recover-org-writeback)
      (commit-step! := durable-trunk-commit-step!)
      (recover := durable-trunk-recover)
      (make-org-workspace-session-cache)
      (org-workspace-session-cache?)
      (org-workspace-session-cache-stats)
      (org-workspace-session-cache-evict!)
      (open-org-workspace-session)
      (commit-org-workspace-session-writeback!)
      (commit-org-workspace-fleet-proposals!)
      (claim-org-workspace-anchor!)
      (handover-org-workspace-anchor!)
      (sweep-org-workspace-upstream-invalidation)
      (recover-org-workspace-session!)
      (decode-json-trust-role)
      (decode-json-evidence-fact)
      (decode-json-org-edit-op)
      (org-workspace-host-command)
      (org-workspace-host-handle-json-request)
      (org-workspace-host-serve-stdio!)
      (org-workspace-host-cli-main)))

(define-type (GraphEngineSqliteTursoContract @ Type.)
  identity: 'graph-engine/sqlite-turso-feature
  .element?: (lambda (scope)
    (and (object? scope)
         (.slot? scope 'sqlite-turso)
         (object? (.ref scope 'sqlite-turso)))))

(def (EnableGraphEngineSqliteTurso (inherited :~ object?))
  (.o (:: self inherited)
      sqlite-turso: GraphEngineSqliteTursoExports))
