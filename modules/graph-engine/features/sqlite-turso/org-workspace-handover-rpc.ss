;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Read-Only SQLite WAL Converged Investigation Handover Envelope & External
;;; Signed-Attestation / Cedar Approval Boundary RPC Module
;;; (`org-workspace-handover-rpc.ss`, Lean 4 Slice 84 / Stage 25).
;;;
;;; Incrementally extends `OrgWorkspaceReadOnlyRpcHandler.` and delegates all
;;; wire decoding to canonical Core `json-proto` (`org-workspace-json-codec.ss`)
;;; and serialization to inherited POO `object->json-table`.

(import (only-in :clan/poo/object .o .ref)
        (only-in :tao3k/agentic-ai-lab/modules/evidence-assessment/hypothesis-governance-base
                 object->json-table)
        (only-in :tao3k/agentic-ai-lab/modules/evidence-assessment/hypothesis-decision-tree
                 reconcile-observations-with-adjudications)
        (only-in :tao3k/agentic-ai-lab/modules/evidence-assessment/hypothesis-handover-envelope
                 build-converged-handover-envelope
                 evaluate-handover-approval-gate)
        "org-workspace-json-codec.ss"
        "org-workspace-cursor-rpc.ss")

(export decode-json-handover-approval-attestation
        decode-json-handover-envelope
        handover-envelope->json-table
        external-handoff-verdict->json-table
        WorkspaceBuildHandoverRpc.
        WorkspaceEvaluateApprovalRpc.
        workspace-build-handover-envelope-from-json
        workspace-evaluate-handover-approval-from-json
        dispatch-workspace-handover-rpc)

(def (handover-envelope->json-table env)
  (object->json-table env))

(def (external-handoff-verdict->json-table verdict)
  (object->json-table verdict))

(def WorkspaceBuildHandoverRpc.
  (.o (:: self OrgWorkspaceReadOnlyRpcHandler.)
      command-name: "workspace-build-handover-envelope"
      handle:
      (lambda (workspace-root entry-path journal req session-cache)
        (unless (hash-table? req)
          (error "workspace-build-handover-envelope request must be a JSON object" req))
        (let-values (((cur _ctbl _cstr)
                      (workspace-advance-discriminator-tree-from-json
                       workspace-root entry-path journal req session-cache: session-cache)))
          (let* ((ctx ((.ref self 'load-wal-context) entry-path journal req))
                 (env (build-converged-handover-envelope
                       cursor-result: cur
                       hypotheses: (.ref ctx 'hyps)
                       branches: (.ref ctx 'branches)
                       evidence-nodes: (.ref ctx 'nodes)
                       evidence-seals: (.ref ctx 'seals)
                       journal-mutations: (.ref ctx 'all-muts)
                       query-valid-time: (.ref ctx 'qvt)
                       query-knowledge-time: (.ref ctx 'qkt)
                       query-clock-domain: (.ref ctx 'qdom)
                       policy: (.ref ctx 'policy))))
            ((.ref self 'frame-result)
             env workspace-root entry-path journal ctx session-cache))))))

(def WorkspaceEvaluateApprovalRpc.
  (.o (:: self OrgWorkspaceReadOnlyRpcHandler.)
      command-name: "workspace-evaluate-handover-approval"
      handle:
      (lambda (workspace-root entry-path journal req session-cache)
        (unless (hash-table? req)
          (error "workspace-evaluate-handover-approval request must be a JSON object" req))
        (let* ((env-raw (and (hash-key? req "envelope") (hash-ref req "envelope")))
               (att-raw (and (hash-key? req "attestation") (hash-ref req "attestation")))
               (_ (unless (hash-table? env-raw)
                    (error "workspace-evaluate-handover-approval requires JSON object envelope")))
               (_ (unless (hash-table? att-raw)
                    (error "workspace-evaluate-handover-approval requires JSON object attestation")))
               (env (decode-json-handover-envelope env-raw))
               (att (decode-json-handover-approval-attestation att-raw))
               (ctx ((.ref self 'load-wal-context) entry-path journal req))
               (explicit-conflict? (json-opt-bool req "live_unresolved_conflict" #f))
               (adj-rep (reconcile-observations-with-adjudications
                         (.ref ctx 'all-obs) (.ref ctx 'all-reseals) (.ref ctx 'all-adjs)
                         query-clock-domain: (.ref ctx 'qdom)))
               (wal-conflict?
                (or (not (null? (.ref adj-rep 'unresolved-observation-conflicts)))
                    (not (null? (.ref adj-rep 'reseal-conflicts)))))
               (verdict (evaluate-handover-approval-gate
                         envelope: env
                         attestation: att
                         evidence-nodes: (.ref ctx 'nodes)
                         evidence-seals: (.ref ctx 'seals)
                         journal-mutations: (.ref ctx 'all-muts)
                         reseals: (.ref adj-rep 'merged-reseals)
                         query-valid-time: (.ref ctx 'qvt)
                         query-knowledge-time: (.ref ctx 'qkt)
                         query-clock-domain: (.ref ctx 'qdom)
                         live-unresolved-conflict?: (or explicit-conflict? wal-conflict?))))
          ((.ref self 'frame-result)
           verdict workspace-root entry-path journal ctx session-cache)))))

(def (workspace-build-handover-envelope-from-json
      workspace-root entry-path journal req
      session-cache: (session-cache #f))
  ((.ref WorkspaceBuildHandoverRpc. 'handle)
   workspace-root entry-path journal req session-cache))

(def (workspace-evaluate-handover-approval-from-json
      workspace-root entry-path journal req
      session-cache: (session-cache #f))
  ((.ref WorkspaceEvaluateApprovalRpc. 'handle)
   workspace-root entry-path journal req session-cache))

(def (dispatch-workspace-handover-rpc
      cmd req
      session-cache: (session-cache #f))
  (cond
   ((equal? cmd "workspace-build-handover-envelope")
    ((.ref WorkspaceBuildHandoverRpc. 'dispatch) req session-cache))
   ((equal? cmd "workspace-evaluate-handover-approval")
    ((.ref WorkspaceEvaluateApprovalRpc. 'dispatch) req session-cache))
   (else (error "Unknown workspace handover RPC command" cmd))))
