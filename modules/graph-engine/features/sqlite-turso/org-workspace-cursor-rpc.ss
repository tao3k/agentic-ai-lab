;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Read-Only SQLite WAL Adaptive Multi-Step Decision Tree Cursor Advancement
;;; RPC Module (`org-workspace-cursor-rpc.ss`, Lean 4 Slice 83 / Stage 24).
;;;
;;; Incrementally extends `OrgWorkspaceReadOnlyRpcHandler.` and delegates all
;;; wire decoding to canonical Core `json-proto` (`org-workspace-json-codec.ss`)
;;; and serialization to inherited POO `object->json-table`.

(import (only-in :clan/poo/object .o .ref)
        (only-in :tao3k/agentic-ai-lab/modules/evidence-assessment/hypothesis-governance-base
                 object->json-table)
        (only-in :tao3k/agentic-ai-lab/modules/evidence-assessment/hypothesis-tree-cursor
                 advance-bounded-decision-tree-cursor)
        "org-workspace-json-codec.ss")

(export decode-json-bounded-decision-tree-node
        decode-json-bounded-decision-tree-plan
        decision-tree-cursor-result->json-table
        WorkspaceAdvanceCursorRpc.
        workspace-advance-discriminator-tree-from-json
        dispatch-workspace-decision-tree-cursor-rpc)

(def (decision-tree-cursor-result->json-table cur)
  (object->json-table cur))

(def WorkspaceAdvanceCursorRpc.
  (.o (:: self OrgWorkspaceReadOnlyRpcHandler.)
      command-name: "workspace-advance-discriminator-tree"
      handle:
      (lambda (workspace-root entry-path journal req session-cache)
        (unless (hash-table? req)
          (error "workspace-advance-discriminator-tree request must be a JSON object" req))
        (let* ((prior-raw (and (hash-key? req "prior_plan") (hash-ref req "prior_plan")))
               (_ (unless (hash-table? prior-raw)
                    (error "workspace-advance-discriminator-tree requires JSON object prior_plan")))
               (prior-plan (decode-json-bounded-decision-tree-plan prior-raw))
               (ctx ((.ref self 'load-wal-context) entry-path journal req))
               (max-depth (if (hash-key? req "max_depth")
                            (json-opt-nonneg-int req "max_depth"
                                                 (.ref prior-plan 'effective-max-depth))
                            (.ref prior-plan 'effective-max-depth)))
               (baseline-obs-ids
                (if (hash-key? req "baseline_observation_ids")
                  (json-opt-string-list req "baseline_observation_ids")
                  (let ((adj-sub (and (hash-key? prior-raw "adjudicated_reconciliation")
                                      (hash-ref prior-raw "adjudicated_reconciliation"))))
                    (if (hash-table? adj-sub)
                      (json-opt-string-list adj-sub "admitted_observation_ids")
                      '()))))
               (prior-inv-ids
                (if (hash-key? req "prior_invalidated_evidence_ids")
                  (json-opt-string-list req "prior_invalidated_evidence_ids")
                  (json-opt-string-list prior-raw "invalidated_evidence_ids")))
               (exp-str (json-opt-string-trim req "expected_prior_plan_digest" ""))
               (cur (advance-bounded-decision-tree-cursor
                     prior-plan: prior-plan
                     hypotheses: (.ref ctx 'hyps)
                     branches: (.ref ctx 'branches)
                     evidence-nodes: (.ref ctx 'nodes)
                     evidence-seals: (.ref ctx 'seals)
                     journal-mutations: (.ref ctx 'all-muts)
                     query-valid-time: (.ref ctx 'qvt)
                     query-knowledge-time: (.ref ctx 'qkt)
                     query-clock-domain: (.ref ctx 'qdom)
                     observations: (.ref ctx 'all-obs)
                     reseals: (.ref ctx 'all-reseals)
                     adjudications: (.ref ctx 'all-adjs)
                     baseline-observation-ids: baseline-obs-ids
                     prior-invalidated-evidence-ids: prior-inv-ids
                     expected-prior-plan-digest: (if (string-empty? exp-str) #f exp-str)
                     branch-costs: (.ref ctx 'costs)
                     max-depth: max-depth
                     policy: (.ref ctx 'policy))))
          ((.ref self 'frame-result)
           cur workspace-root entry-path journal ctx session-cache)))))

(def (workspace-advance-discriminator-tree-from-json
      workspace-root entry-path journal req
      session-cache: (session-cache #f))
  ((.ref WorkspaceAdvanceCursorRpc. 'handle)
   workspace-root entry-path journal req session-cache))

(def (dispatch-workspace-decision-tree-cursor-rpc
      req
      session-cache: (session-cache #f))
  ((.ref WorkspaceAdvanceCursorRpc. 'dispatch) req session-cache))
