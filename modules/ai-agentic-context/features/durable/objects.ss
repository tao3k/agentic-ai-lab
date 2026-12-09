;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Context `+durable` Feature Bridge POO export bundle.
;;; Contract lives in types.ss; bridge functions live in func.ss.

(import (only-in :clan/poo/object .o)
        (only-in "../../../durable/work.ss" DurableWorkExports)
        (only-in "./org-adapter.ss"
                 ContextDurableOrgExports
                 org-work-funflow-dag
                 org-work-reanchor-mainline
                 org-work-archive-transition
                 org-work-commit-archive!
                 org-work-reopen!
                 org-work-recover
                 org-shared-context-perceive-claims
                 org-shared-context-assert-write-owner
                 org-shared-context-claim!
                 org-shared-context-extend!
                 org-shared-context-handover!)
        "types.ss"
        "func.ss")

(export (import: "types.ss")
        context-durable-effective-rules
        context-durable-orchestration-plan
        ContextDurableExports
        EnableContextDurable)

(def ContextDurableExports
  (.o bind-these: #f
      work-core: DurableWorkExports
      org-adapter: ContextDurableOrgExports
      effective-rules: context-durable-effective-rules
      funflow-dag: org-work-funflow-dag
      orchestration-plan: context-durable-orchestration-plan
      reanchor-mainline: org-work-reanchor-mainline
      archive-transition: org-work-archive-transition
      commit-archive!: org-work-commit-archive!
      reopen!: org-work-reopen!
      recover: org-work-recover
      perceive-claims: org-shared-context-perceive-claims
      assert-write-owner: org-shared-context-assert-write-owner
      claim!: org-shared-context-claim!
      extend!: org-shared-context-extend!
      handover!: org-shared-context-handover!))

(def EnableContextDurable
  (make-context-durable-refinement ContextDurableExports))
