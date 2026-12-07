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
        (only-in :std/list/list find)
        (only-in :tao3k/agentic-ai-lab/modules/evidence-assessment/hypothesis-governance-base
                 non-empty-text? object->json-table)
        (only-in :tao3k/agentic-ai-lab/modules/evidence-assessment/hypothesis-decision-tree
                 reconcile-observations-with-adjudications)
        (only-in :tao3k/agentic-ai-lab/modules/evidence-assessment/hypothesis-handover-envelope
                 build-converged-handover-envelope
                 evaluate-handover-approval-gate)
        (only-in :tao3k/agentic-ai-lab/modules/evidence-assessment/hypothesis-handoff-redemption
                 build-post-execution-verification-closure)
        (only-in :tao3k/agentic-ai-lab/modules/evidence-assessment/hypothesis-audit-archive
                 build-investigation-audit-archive-bundle)
        (only-in :tao3k/agentic-ai-lab/modules/evidence-assessment/hypothesis-audit-verifier
                 verify-investigation-audit-archive
                 diff-investigation-audit-archives)
        "org-workspace-session-ops.ss"
        "org-workspace-journal.ss"
        "org-workspace-redemption-journal.ss"
        "org-workspace-json-codec.ss"
        "org-workspace-cursor-rpc.ss")

(export decode-json-handover-approval-attestation
        decode-json-handover-envelope
        decode-json-external-handoff-verdict
        decode-json-external-execution-receipt
        decode-json-ticket-revocation-request
        decode-json-claimed-audit-archive-surface
        handover-envelope->json-table
        external-handoff-verdict->json-table
        ticket-redemption-result->json-table
        post-execution-verification-closure->json-table
        ticket-revocation-result->json-table
        investigation-audit-archive-bundle->json-table
        audit-archive-verification-report->json-table
        audit-archive-custody-diff->json-table
        WorkspaceBuildHandoverRpc.
        WorkspaceEvaluateApprovalRpc.
        WorkspaceRedeemHandoffRpc.
        WorkspaceVerifyPostExecutionRpc.
        WorkspaceRevokeHandoffRpc.
        WorkspaceExportAuditArchiveRpc.
        WorkspaceVerifyAuditArchiveRpc.
        WorkspaceDiffAuditArchivesRpc.
        workspace-build-handover-envelope-from-json
        workspace-evaluate-handover-approval-from-json
        workspace-redeem-handoff-receipt-from-json
        workspace-verify-post-execution-from-json
        workspace-revoke-handoff-ticket-from-json
        workspace-export-audit-archive-from-json
        workspace-verify-audit-archive-from-json
        workspace-diff-audit-archives-from-json
        dispatch-workspace-handover-rpc)

(def (handover-envelope->json-table env)
  (object->json-table env))

(def (external-handoff-verdict->json-table verdict)
  (object->json-table verdict))

(def (ticket-redemption-result->json-table res)
  (object->json-table res))

(def (post-execution-verification-closure->json-table closure)
  (object->json-table closure))

(def (ticket-revocation-result->json-table res)
  (object->json-table res))

(def (investigation-audit-archive-bundle->json-table bundle)
  (object->json-table bundle))

(def (audit-archive-verification-report->json-table report)
  (object->json-table report))

(def (audit-archive-custody-diff->json-table diff)
  (object->json-table diff))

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

(def WorkspaceRedeemHandoffRpc.
  (.o (:: self OrgWorkspaceReadOnlyRpcHandler.)
      command-name: "workspace-redeem-handoff-receipt"
      handle:
      (lambda (workspace-root entry-path journal req session-cache)
        (unless (hash-table? req)
          (error "workspace-redeem-handoff-receipt request must be a JSON object" req))
        (let* ((verdict-raw (and (hash-key? req "verdict") (hash-ref req "verdict")))
               (receipt-raw (and (hash-key? req "receipt") (hash-ref req "receipt")))
               (_ (unless (hash-table? verdict-raw)
                    (error "workspace-redeem-handoff-receipt requires JSON object verdict")))
               (_ (unless (hash-table? receipt-raw)
                    (error "workspace-redeem-handoff-receipt requires JSON object receipt")))
               (verdict (decode-json-external-handoff-verdict verdict-raw))
               (receipt (decode-json-external-execution-receipt receipt-raw))
               (approval-time (json-opt-nonneg-int req "approval_time" 0))
               (expires-at
                (if (and (hash-key? req "expires_at")
                         (not (eq? (hash-ref req "expires_at") (void)))
                         (not (eq? (hash-ref req "expires_at") #f)))
                  (json-opt-nonneg-int req "expires_at" 0)
                  #f))
               (sealed-clock-raw (json-opt-string-trim req "sealed_clock_domain" ""))
               (sealed-clock (if (non-empty-text? sealed-clock-raw) sealed-clock-raw #f))
               (ctx ((.ref self 'load-wal-context) entry-path journal req))
               (res (append-journal-entry-handoff-redemption!
                     journal entry-path verdict receipt
                     sealed-clock-domain: sealed-clock
                     approval-time: approval-time
                     expires-at: expires-at)))
          ((.ref self 'frame-result)
           res workspace-root entry-path journal ctx session-cache)))))

(def WorkspaceVerifyPostExecutionRpc.
  (.o (:: self OrgWorkspaceReadOnlyRpcHandler.)
      command-name: "workspace-verify-post-execution"
      handle:
      (lambda (workspace-root entry-path journal req session-cache)
        (unless (hash-table? req)
          (error "workspace-verify-post-execution request must be a JSON object" req))
        (let* ((env-digest (json-opt-string-trim req "envelope_digest" ""))
               (ticket-digest (json-opt-string-trim req "ticket_digest" ""))
               (_ (unless (non-empty-text? env-digest)
                    (error "workspace-verify-post-execution requires non-empty envelope_digest")))
               (ctx ((.ref self 'load-wal-context) entry-path journal req))
               (vtime (json-opt-nonneg-int req "verification_time" (.ref ctx 'qvt)))
               (explicit-conflict? (json-opt-bool req "unresolved_post_execution_conflict" #f))
               (adj-rep (reconcile-observations-with-adjudications
                         (.ref ctx 'all-obs) (.ref ctx 'all-reseals) (.ref ctx 'all-adjs)
                         query-clock-domain: (.ref ctx 'qdom)))
               (wal-conflict?
                (or (not (null? (.ref adj-rep 'unresolved-observation-conflicts)))
                    (not (null? (.ref adj-rep 'reseal-conflicts)))))
               (ledger (if journal (load-journal-entry-handoff-redemptions journal entry-path) '()))
               (matched-entry
                (cond
                 ((non-empty-text? ticket-digest)
                  (find (lambda (e) (string=? (.ref e 'ticket-digest) ticket-digest)) ledger))
                 (else
                  (find (lambda (e) (string=? (.ref e 'envelope-digest) env-digest)) ledger))))
               (z1 ((.ref self 'compute-zone1-digest)
                    workspace-root entry-path journal ctx session-cache))
               (closure (build-post-execution-verification-closure
                         env-digest (.ref ctx 'nodes) (.ref ctx 'hyps)
                         (.ref ctx 'branches) (.ref ctx 'all-muts) matched-entry
                         evidence-seals: (.ref ctx 'seals)
                         observations: (.ref adj-rep 'admitted-observations)
                         reseals: (.ref adj-rep 'merged-reseals)
                         verification-time: vtime
                         clock-domain: (.ref ctx 'qdom)
                         zone1-digest: z1
                         has-unresolved-post-conflict?: (or explicit-conflict? wal-conflict?)
                         policy: (.ref ctx 'policy))))
          ((.ref self 'frame-result)
           closure workspace-root entry-path journal ctx session-cache)))))

(def WorkspaceRevokeHandoffRpc.
  (.o (:: self OrgWorkspaceReadOnlyRpcHandler.)
      command-name: "workspace-revoke-handoff-ticket"
      handle:
      (lambda (workspace-root entry-path journal req session-cache)
        (unless (hash-table? req)
          (error "workspace-revoke-handoff-ticket request must be a JSON object" req))
        (let* ((verdict-raw (and (hash-key? req "verdict") (hash-ref req "verdict")))
               (rev-raw (and (hash-key? req "revocation") (hash-ref req "revocation")))
               (_ (unless (hash-table? verdict-raw)
                    (error "workspace-revoke-handoff-ticket requires JSON object verdict")))
               (_ (unless (hash-table? rev-raw)
                    (error "workspace-revoke-handoff-ticket requires JSON object revocation")))
               (verdict (decode-json-external-handoff-verdict verdict-raw))
               (rev-req (decode-json-ticket-revocation-request rev-raw))
               (approval-time (json-opt-nonneg-int req "approval_time" 0))
               (sealed-clock-raw (json-opt-string-trim req "sealed_clock_domain" ""))
               (sealed-clock (if (non-empty-text? sealed-clock-raw) sealed-clock-raw #f))
               (ctx ((.ref self 'load-wal-context) entry-path journal req))
               (res (append-journal-entry-ticket-revocation!
                     journal entry-path verdict rev-req
                     sealed-clock-domain: sealed-clock
                     approval-time: approval-time)))
          ((.ref self 'frame-result)
           res workspace-root entry-path journal ctx session-cache)))))

(def (%recompute-audit-archive-from-wal self workspace-root entry-path journal req session-cache)
  (let* ((verdict-raw (and (hash-key? req "verdict") (hash-ref req "verdict")))
         (_ (unless (hash-table? verdict-raw)
              (error "audit-archive RPC requires JSON object verdict")))
         (verdict (decode-json-external-handoff-verdict verdict-raw))
         (env-digest-raw (json-opt-string-trim req "envelope_digest" ""))
         (env-digest (if (non-empty-text? env-digest-raw)
                       env-digest-raw
                       (.ref verdict 'bound-envelope-digest)))
         (_ (unless (non-empty-text? env-digest)
              (error "audit-archive RPC requires non-empty envelope_digest")))
         (ctx ((.ref self 'load-wal-context) entry-path journal req))
         (approval-time (json-opt-nonneg-int req "approval_time" 0))
         (expires-at (json-opt-nonneg-int req "expires_at" approval-time))
         (vtime (json-opt-nonneg-int req "verification_time" (.ref ctx 'qvt)))
         (audit-time (json-opt-nonneg-int req "audit_time" vtime))
         (explicit-conflict? (json-opt-bool req "unresolved_post_execution_conflict" #f))
         (adj-rep (reconcile-observations-with-adjudications
                   (.ref ctx 'all-obs) (.ref ctx 'all-reseals) (.ref ctx 'all-adjs)
                   query-clock-domain: (.ref ctx 'qdom)))
         (wal-conflict?
          (or (not (null? (.ref adj-rep 'unresolved-observation-conflicts)))
              (not (null? (.ref adj-rep 'reseal-conflicts)))))
         (redemptions (if journal (load-journal-entry-handoff-redemptions journal entry-path) '()))
         (revocations (if journal (load-journal-entry-ticket-revocations journal entry-path) '()))
         (ticket-digest (.ref verdict 'verdict-digest))
         (matched-entry
          (cond
           ((non-empty-text? ticket-digest)
            (find (lambda (e) (string=? (.ref e 'ticket-digest) ticket-digest)) redemptions))
           (else
            (find (lambda (e) (string=? (.ref e 'envelope-digest) env-digest)) redemptions))))
         (z1 ((.ref self 'compute-zone1-digest)
              workspace-root entry-path journal ctx session-cache))
         (bundle (build-investigation-audit-archive-bundle
                  env-digest verdict (.ref ctx 'nodes) (.ref ctx 'hyps)
                  (.ref ctx 'branches) (.ref ctx 'all-muts)
                  revocations redemptions matched-entry
                  approval-time: approval-time
                  expires-at: expires-at
                  audit-time: audit-time
                  evidence-seals: (.ref ctx 'seals)
                  observations: (.ref adj-rep 'admitted-observations)
                  reseals: (.ref adj-rep 'merged-reseals)
                  verification-time: vtime
                  clock-domain: (.ref ctx 'qdom)
                  zone1-digest: z1
                  has-unresolved-post-conflict?: (or explicit-conflict? wal-conflict?)
                  policy: (.ref ctx 'policy))))
    (values ctx bundle)))

(def WorkspaceExportAuditArchiveRpc.
  (.o (:: self OrgWorkspaceReadOnlyRpcHandler.)
      command-name: "workspace-export-audit-archive"
      handle:
      (lambda (workspace-root entry-path journal req session-cache)
        (unless (hash-table? req)
          (error "workspace-export-audit-archive request must be a JSON object" req))
        (let-values (((ctx bundle)
                      (%recompute-audit-archive-from-wal
                       self workspace-root entry-path journal req session-cache)))
          ((.ref self 'frame-result)
           bundle workspace-root entry-path journal ctx session-cache)))))

(def WorkspaceVerifyAuditArchiveRpc.
  (.o (:: self OrgWorkspaceReadOnlyRpcHandler.)
      command-name: "workspace-verify-audit-archive"
      handle:
      (lambda (workspace-root entry-path journal req session-cache)
        (unless (hash-table? req)
          (error "workspace-verify-audit-archive request must be a JSON object" req))
        (let* ((claimed-raw (and (hash-key? req "claimed_archive")
                                 (hash-ref req "claimed_archive")))
               (_ (unless (hash-table? claimed-raw)
                    (error "workspace-verify-audit-archive requires JSON object claimed_archive")))
               (claimed (decode-json-claimed-audit-archive-surface claimed-raw)))
          (let-values (((ctx expected-bundle)
                        (%recompute-audit-archive-from-wal
                         self workspace-root entry-path journal req session-cache)))
            (let ((report (verify-investigation-audit-archive expected-bundle claimed)))
              ((.ref self 'frame-result)
               report workspace-root entry-path journal ctx session-cache)))))))

(def WorkspaceDiffAuditArchivesRpc.
  (.o (:: self OrgWorkspaceReadOnlyRpcHandler.)
      command-name: "workspace-diff-audit-archives"
      handle:
      (lambda (_workspace-root _entry-path _journal req _session-cache)
        (unless (hash-table? req)
          (error "workspace-diff-audit-archives request must be a JSON object" req))
        (let* ((before-raw (and (hash-key? req "before_archive")
                                (hash-ref req "before_archive")))
               (after-raw (and (hash-key? req "after_archive")
                               (hash-ref req "after_archive")))
               (_ (unless (hash-table? before-raw)
                    (error "workspace-diff-audit-archives requires JSON object before_archive")))
               (_ (unless (hash-table? after-raw)
                    (error "workspace-diff-audit-archives requires JSON object after_archive")))
               (before (decode-json-claimed-audit-archive-surface before-raw))
               (after (decode-json-claimed-audit-archive-surface after-raw))
               (diff (diff-investigation-audit-archives before after))
               (jtbl (object->json-table diff)))
          (hash-put! jtbl "ok" #t)
          (hash-put! jtbl "command" (.ref self 'command-name))
          (values diff jtbl (encode-host-json jtbl))))
      ;; Pure offline comparison: never opens or mutates SQLite WAL.
      dispatch:
      (lambda (req session-cache)
        (let-values (((_diff jtbl _jstr)
                      ((.ref self 'handle) "" "" #f req session-cache)))
          jtbl))))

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

(def (workspace-redeem-handoff-receipt-from-json
      workspace-root entry-path journal req
      session-cache: (session-cache #f))
  ((.ref WorkspaceRedeemHandoffRpc. 'handle)
   workspace-root entry-path journal req session-cache))

(def (workspace-verify-post-execution-from-json
      workspace-root entry-path journal req
      session-cache: (session-cache #f))
  ((.ref WorkspaceVerifyPostExecutionRpc. 'handle)
   workspace-root entry-path journal req session-cache))

(def (workspace-revoke-handoff-ticket-from-json
      workspace-root entry-path journal req
      session-cache: (session-cache #f))
  ((.ref WorkspaceRevokeHandoffRpc. 'handle)
   workspace-root entry-path journal req session-cache))

(def (workspace-export-audit-archive-from-json
      workspace-root entry-path journal req
      session-cache: (session-cache #f))
  ((.ref WorkspaceExportAuditArchiveRpc. 'handle)
   workspace-root entry-path journal req session-cache))

(def (workspace-verify-audit-archive-from-json
      workspace-root entry-path journal req
      session-cache: (session-cache #f))
  ((.ref WorkspaceVerifyAuditArchiveRpc. 'handle)
   workspace-root entry-path journal req session-cache))

(def (workspace-diff-audit-archives-from-json req)
  ((.ref WorkspaceDiffAuditArchivesRpc. 'handle) "" "" #f req #f))

(def (dispatch-workspace-handover-rpc
      cmd req
      session-cache: (session-cache #f))
  (cond
   ((equal? cmd "workspace-build-handover-envelope")
    ((.ref WorkspaceBuildHandoverRpc. 'dispatch) req session-cache))
   ((equal? cmd "workspace-evaluate-handover-approval")
    ((.ref WorkspaceEvaluateApprovalRpc. 'dispatch) req session-cache))
   ((equal? cmd "workspace-redeem-handoff-receipt")
    ((.ref WorkspaceRedeemHandoffRpc. 'dispatch) req session-cache))
   ((equal? cmd "workspace-verify-post-execution")
    ((.ref WorkspaceVerifyPostExecutionRpc. 'dispatch) req session-cache))
   ((equal? cmd "workspace-revoke-handoff-ticket")
    ((.ref WorkspaceRevokeHandoffRpc. 'dispatch) req session-cache))
   ((equal? cmd "workspace-export-audit-archive")
    ((.ref WorkspaceExportAuditArchiveRpc. 'dispatch) req session-cache))
   ((equal? cmd "workspace-verify-audit-archive")
    ((.ref WorkspaceVerifyAuditArchiveRpc. 'dispatch) req session-cache))
   ((equal? cmd "workspace-diff-audit-archives")
    ((.ref WorkspaceDiffAuditArchivesRpc. 'dispatch) req session-cache))
   (else (error "Unknown workspace handover RPC command" cmd))))
