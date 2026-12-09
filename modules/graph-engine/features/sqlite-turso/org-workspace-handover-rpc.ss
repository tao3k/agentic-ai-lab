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
                 project-archive-to-claimed-surface
                 verify-investigation-audit-archive
                 diff-investigation-audit-archives)
        (only-in :tao3k/agentic-ai-lab/modules/evidence-assessment/hypothesis-audit-seal-quorum
                 verify-audit-seal-chain
                 evaluate-auditor-quorum)
        (only-in :tao3k/agentic-ai-lab/modules/evidence-assessment/hypothesis-audit-certificate
                 export-audit-quorum-certificate
                 verify-audit-quorum-certificate-offline
                 evaluate-federated-audit-portfolio)
        (only-in :tao3k/agentic-ai-lab/modules/evidence-assessment/hypothesis-journal-projection
                 +default-hypothesis-bitemporal-clock-domain+)
        "org-workspace-session-ops.ss"
        "org-workspace-journal.ss"
        "org-workspace-redemption-journal.ss"
        "org-workspace-json-codec.ss"
        "org-workspace-cursor-rpc.ss"
        "org-workspace-crl-rpc.ss"
        "org-workspace-crl-checkpoint-rpc.ss"
        "org-workspace-crl-relay-rpc.ss")

(export decode-json-handover-approval-attestation
        decode-json-handover-envelope
        decode-json-external-handoff-verdict
        decode-json-external-execution-receipt
        decode-json-ticket-revocation-request
        decode-json-claimed-audit-archive-surface
        decode-json-independent-auditor-attestation
        decode-json-audit-archive-seal-entry
        decode-json-audit-quorum-certificate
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
        audit-quorum-certificate->json-table
        audit-certificate-verification-report->json-table
        federated-audit-portfolio-report->json-table
        WorkspaceBuildHandoverRpc.
        WorkspaceEvaluateApprovalRpc.
        WorkspaceRedeemHandoffRpc.
        WorkspaceVerifyPostExecutionRpc.
        WorkspaceRevokeHandoffRpc.
        WorkspaceExportAuditArchiveRpc.
        WorkspaceVerifyAuditArchiveRpc.
        WorkspaceDiffAuditArchivesRpc.
        WorkspaceSealAuditArchiveRpc.
        WorkspaceRecordAuditorAttestationRpc.
        WorkspaceEvaluateAuditorQuorumRpc.
        WorkspaceExportAuditCertificateRpc.
        WorkspaceVerifyAuditCertificateRpc.
        WorkspaceEvaluateFederatedAuditPortfolioRpc.
        +workspace-handover-rpc-commands+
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
        workspace-export-audit-certificate-from-json
        workspace-verify-audit-certificate-from-json
        workspace-evaluate-federated-audit-portfolio-from-json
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

(def (audit-seal-append-result->json-table res)
  (object->json-table res))

(def (auditor-quorum-verdict->json-table verdict)
  (object->json-table verdict))

(def (audit-quorum-certificate->json-table cert)
  (object->json-table cert))

(def (audit-certificate-verification-report->json-table report)
  (object->json-table report))

(def (federated-audit-portfolio-report->json-table report)
  (object->json-table report))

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

(def WorkspaceSealAuditArchiveRpc.
  (.o (:: self OrgWorkspaceReadOnlyRpcHandler.)
      command-name: "workspace-seal-audit-archive"
      handle:
      (lambda (workspace-root entry-path journal req session-cache)
        (unless (hash-table? req)
          (error "workspace-seal-audit-archive request must be a JSON object" req))
        (let* ((seal-id (json-opt-string-trim req "seal_id" ""))
               (_ (when (string-empty? seal-id)
                    (error "workspace-seal-audit-archive requires non-empty seal_id")))
               (sealed-at (json-opt-nonneg-int req "sealed_at" 0))
               (existing-seals (if journal
                                 (load-journal-entry-audit-archive-seals journal entry-path)
                                 '()))
               (default-prev (if (null? existing-seals)
                               ""
                               (.ref (car (reverse existing-seals)) 'seal-digest)))
               (claimed-prev (if (hash-key? req "prev_seal_digest")
                               (let ((v (hash-ref req "prev_seal_digest")))
                                 (unless (string? v)
                                   (error "prev_seal_digest must be a JSON string" v))
                                 v)
                               default-prev)))
          (let-values (((ctx expected-bundle)
                        (%recompute-audit-archive-from-wal
                         self workspace-root entry-path journal req session-cache)))
            (let* ((claimed (if (and (hash-key? req "claimed_archive")
                                     (hash-table? (hash-ref req "claimed_archive")))
                              (decode-json-claimed-audit-archive-surface
                               (hash-ref req "claimed_archive"))
                              (project-archive-to-claimed-surface expected-bundle)))
                   (report (verify-investigation-audit-archive expected-bundle claimed))
                   (res (append-journal-entry-audit-archive-seal!
                         journal entry-path seal-id claimed-prev report claimed sealed-at))
                   (cver (verify-audit-seal-chain (.ref res 'ledger))))
              ((.ref self 'frame-result)
               res workspace-root entry-path journal ctx session-cache
               (cons "verification_status" (symbol->string (.ref report 'status)))
               (cons "chain_verification" (object->json-table cver)))))))))

(def WorkspaceRecordAuditorAttestationRpc.
  (.o (:: self OrgWorkspaceReadOnlyRpcHandler.)
      command-name: "workspace-record-auditor-attestation"
      handle:
      (lambda (workspace-root entry-path journal req session-cache)
        (unless (hash-table? req)
          (error "workspace-record-auditor-attestation request must be a JSON object" req))
        (let* ((att-raw (and (hash-key? req "attestation")
                             (hash-ref req "attestation")))
               (_ (unless (hash-table? att-raw)
                    (error "workspace-record-auditor-attestation requires JSON object attestation")))
               (att (decode-json-independent-auditor-attestation att-raw))
               (target-clock (json-opt-string-trim
                              req "target_clock_domain"
                              (.ref att 'clock-domain)))
               (res (append-journal-entry-auditor-attestation!
                     journal entry-path target-clock att))
               (jtbl (object->json-table res)))
          (hash-put! jtbl "ok" #t)
          (hash-put! jtbl "command" (.ref self 'command-name))
          (hash-put! jtbl "target_clock_domain" target-clock)
          (values res jtbl (encode-host-json jtbl))))))

(def WorkspaceEvaluateAuditorQuorumRpc.
  (.o (:: self OrgWorkspaceReadOnlyRpcHandler.)
      command-name: "workspace-evaluate-auditor-quorum"
      handle:
      (lambda (workspace-root entry-path journal req session-cache)
        (unless (hash-table? req)
          (error "workspace-evaluate-auditor-quorum request must be a JSON object" req))
        (let* ((seals (if journal
                        (load-journal-entry-audit-archive-seals journal entry-path)
                        '()))
               (_ (when (null? seals)
                    (error "workspace-evaluate-auditor-quorum: no sealed audit archives in WAL")))
               (req-seal-dig (json-opt-string-trim req "seal_digest" ""))
               (target-seal (if (string-empty? req-seal-dig)
                              (car (reverse seals))
                              (or (find (lambda (e)
                                          (string=? (.ref e 'seal-digest) req-seal-dig))
                                        seals)
                                  (error "workspace-evaluate-auditor-quorum: seal_digest not found"
                                         req-seal-dig))))
               (required-quorum (json-opt-nonneg-int req "required_quorum" 2))
               (target-clock (json-opt-string-trim
                              req "target_clock_domain"
                              +default-hypothesis-bitemporal-clock-domain+))
               (j-atts (if journal
                         (load-journal-entry-auditor-attestations journal entry-path)
                         '()))
               (extra-atts ((.ref self 'decode-array)
                            req "extra_attestations"
                            decode-json-independent-auditor-attestation))
               (all-atts (append j-atts extra-atts))
               (cver (verify-audit-seal-chain seals))
               (verdict (evaluate-auditor-quorum
                         target-seal target-clock required-quorum all-atts))
               (jtbl (object->json-table verdict)))
          (hash-put! jtbl "ok" #t)
          (hash-put! jtbl "command" (.ref self 'command-name))
          (hash-put! jtbl "persisted_attestation_count" (length j-atts))
          (hash-put! jtbl "extra_attestation_count" (length extra-atts))
          (hash-put! jtbl "seal_chain_valid" (.ref cver 'valid?))
          (hash-put! jtbl "seal_chain_length" (.ref cver 'entry-count))
          (values verdict jtbl (encode-host-json jtbl))))))

;;; Strictly READ-ONLY WAL export of a portable content-addressed audit quorum
;;; certificate bundle (Slice 89, zero WAL writes).
(def WorkspaceExportAuditCertificateRpc.
  (.o (:: self OrgWorkspaceReadOnlyRpcHandler.)
      command-name: "workspace-export-audit-certificate"
      handle:
      (lambda (_workspace-root entry-path journal req _session-cache)
        (unless (hash-table? req)
          (error "workspace-export-audit-certificate request must be a JSON object" req))
        (let* ((cert-id (json-opt-string-trim req "certificate_id" ""))
               (ws-id (json-opt-string-trim req "workspace_id" ""))
               (target-seal-dig (json-opt-string-trim req "target_seal_digest" ""))
               (target-clock (json-opt-string-trim
                              req "target_clock_domain"
                              +default-hypothesis-bitemporal-clock-domain+))
               (required-quorum (json-opt-nonneg-int req "required_quorum" 2))
               (exported-at (json-opt-nonneg-int req "exported_at" 0))
               (seals (if journal
                        (load-journal-entry-audit-archive-seals journal entry-path)
                        '()))
               (resolved-target-dig
                (cond
                 ((non-empty-text? target-seal-dig) target-seal-dig)
                 ((pair? seals) (.ref (car (reverse seals)) 'seal-digest))
                 (else
                  (error "workspace-export-audit-certificate requires sealed archive entry"))))
               (j-atts (if journal
                         (load-journal-entry-auditor-attestations journal entry-path)
                         '()))
               (extra-atts ((.ref self 'decode-array)
                            req "extra_attestations"
                            decode-json-independent-auditor-attestation))
               (all-atts (append j-atts extra-atts))
               (cert (export-audit-quorum-certificate
                      (if (non-empty-text? cert-id) cert-id "cert-default")
                      (if (non-empty-text? ws-id) ws-id entry-path)
                      resolved-target-dig
                      target-clock
                      required-quorum
                      seals
                      all-atts
                      exported-at))
               (jtbl (object->json-table cert)))
          (hash-put! jtbl "ok" #t)
          (hash-put! jtbl "command" (.ref self 'command-name))
          (hash-put! jtbl "seal_chain_length" (length seals))
          (hash-put! jtbl "persisted_attestation_count" (length j-atts))
          (values cert jtbl (encode-host-json jtbl))))))

;;; 100% ZERO-WAL OFFLINE portable audit quorum certificate verifier (Slice 89).
;;; Never opens any SQLite WAL handle; recomputes digest, seal chain, target
;;; membership, and independent auditor quorum strictly from the wire bundle.
(def WorkspaceVerifyAuditCertificateRpc.
  (.o (:: self OrgWorkspaceReadOnlyRpcHandler.)
      command-name: "workspace-verify-audit-certificate"
      handle:
      (lambda (_workspace-root _entry-path _journal req _session-cache)
        (unless (hash-table? req)
          (error "workspace-verify-audit-certificate request must be a JSON object" req))
        (unless (hash-key? req "certificate")
          (error "workspace-verify-audit-certificate requires JSON object field: certificate"))
        (let* ((cert (decode-json-audit-quorum-certificate (hash-ref req "certificate")))
               (rep (verify-audit-quorum-certificate-offline cert))
               (jtbl (object->json-table rep)))
          (hash-put! jtbl "ok" #t)
          (hash-put! jtbl "command" (.ref self 'command-name))
          (hash-put! jtbl "offline_zero_wal" #t)
          (values rep jtbl (encode-host-json jtbl))))
      dispatch:
      (lambda (req _session-cache)
        (let-values (((_res jtbl _jstr)
                      ((.ref self 'handle) "" "" #f req #f)))
          jtbl))))

;;; 100% ZERO-WAL OFFLINE federated cross-workspace audit certificate portfolio
;;; aggregator (Slice 89). Never opens any SQLite WAL handle.
(def WorkspaceEvaluateFederatedAuditPortfolioRpc.
  (.o (:: self OrgWorkspaceReadOnlyRpcHandler.)
      command-name: "workspace-evaluate-federated-audit-portfolio"
      handle:
      (lambda (_workspace-root _entry-path _journal req _session-cache)
        (unless (hash-table? req)
          (error "workspace-evaluate-federated-audit-portfolio request must be a JSON object" req))
        (let* ((expected-clock (json-opt-string-trim
                                req "expected_clock_domain"
                                +default-hypothesis-bitemporal-clock-domain+))
               (certs ((.ref self 'decode-array)
                       req "certificates"
                       decode-json-audit-quorum-certificate))
               (port (evaluate-federated-audit-portfolio expected-clock certs))
               (jtbl (object->json-table port)))
          (hash-put! jtbl "ok" #t)
          (hash-put! jtbl "command" (.ref self 'command-name))
          (hash-put! jtbl "offline_zero_wal" #t)
          (values port jtbl (encode-host-json jtbl))))
      dispatch:
      (lambda (req _session-cache)
        (let-values (((_res jtbl _jstr)
                      ((.ref self 'handle) "" "" #f req #f)))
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

(def (workspace-seal-audit-archive-from-json
      workspace-root entry-path journal req
      session-cache: (session-cache #f))
  ((.ref WorkspaceSealAuditArchiveRpc. 'handle)
   workspace-root entry-path journal req session-cache))

(def (workspace-record-auditor-attestation-from-json
      workspace-root entry-path journal req
      session-cache: (session-cache #f))
  ((.ref WorkspaceRecordAuditorAttestationRpc. 'handle)
   workspace-root entry-path journal req session-cache))

(def (workspace-evaluate-auditor-quorum-from-json
      workspace-root entry-path journal req
      session-cache: (session-cache #f))
  ((.ref WorkspaceEvaluateAuditorQuorumRpc. 'handle)
   workspace-root entry-path journal req session-cache))

(def (workspace-export-audit-certificate-from-json
      workspace-root entry-path journal req
      session-cache: (session-cache #f))
  ((.ref WorkspaceExportAuditCertificateRpc. 'handle)
   workspace-root entry-path journal req session-cache))

(def (workspace-verify-audit-certificate-from-json req)
  ((.ref WorkspaceVerifyAuditCertificateRpc. 'handle) "" "" #f req #f))

(def (workspace-evaluate-federated-audit-portfolio-from-json req)
  ((.ref WorkspaceEvaluateFederatedAuditPortfolioRpc. 'handle) "" "" #f req #f))

(def +workspace-handover-rpc-handlers+
  (list (cons "workspace-build-handover-envelope" WorkspaceBuildHandoverRpc.)
        (cons "workspace-evaluate-handover-approval" WorkspaceEvaluateApprovalRpc.)
        (cons "workspace-redeem-handoff-receipt" WorkspaceRedeemHandoffRpc.)
        (cons "workspace-verify-post-execution" WorkspaceVerifyPostExecutionRpc.)
        (cons "workspace-revoke-handoff-ticket" WorkspaceRevokeHandoffRpc.)
        (cons "workspace-export-audit-archive" WorkspaceExportAuditArchiveRpc.)
        (cons "workspace-verify-audit-archive" WorkspaceVerifyAuditArchiveRpc.)
        (cons "workspace-diff-audit-archives" WorkspaceDiffAuditArchivesRpc.)
        (cons "workspace-seal-audit-archive" WorkspaceSealAuditArchiveRpc.)
        (cons "workspace-record-auditor-attestation" WorkspaceRecordAuditorAttestationRpc.)
        (cons "workspace-evaluate-auditor-quorum" WorkspaceEvaluateAuditorQuorumRpc.)
        (cons "workspace-export-audit-certificate" WorkspaceExportAuditCertificateRpc.)
        (cons "workspace-verify-audit-certificate" WorkspaceVerifyAuditCertificateRpc.)
        (cons "workspace-evaluate-federated-audit-portfolio"
              WorkspaceEvaluateFederatedAuditPortfolioRpc.)
        (cons "workspace-verify-audit-certificate-crl"
              WorkspaceVerifyAuditCertificateCrlRpc.)
        (cons "workspace-evaluate-federated-portfolio-crl"
              WorkspaceEvaluateFederatedPortfolioCrlRpc.)
        (cons "workspace-append-crl-snapshot"
              WorkspaceAppendCrlSnapshotRpc.)
        (cons "workspace-verify-audit-certificate-crl-chain"
              WorkspaceVerifyAuditCertificateCrlChainRpc.)
        (cons "workspace-evaluate-federated-portfolio-crl-chain"
              WorkspaceEvaluateFederatedPortfolioCrlChainRpc.)
        (cons "workspace-compact-crl-chain"
              WorkspaceCompactCrlChainRpc.)
        (cons "workspace-verify-audit-certificate-compacted-crl"
              WorkspaceVerifyAuditCertificateCompactedCrlRpc.)
        (cons "workspace-evaluate-federated-portfolio-compacted-crl"
              WorkspaceEvaluateFederatedPortfolioCompactedCrlRpc.)
        (cons "workspace-create-crl-relay-link"
              WorkspaceCreateCrlRelayLinkRpc.)
        (cons "workspace-verify-audit-certificate-checkpoint-relay"
              WorkspaceVerifyAuditCertificateCheckpointRelayRpc.)
        (cons "workspace-evaluate-federated-portfolio-checkpoint-relay"
              WorkspaceEvaluateFederatedPortfolioCheckpointRelayRpc.)))

(def +workspace-handover-rpc-commands+
  (map car +workspace-handover-rpc-handlers+))

(def (dispatch-workspace-handover-rpc
      cmd req
      session-cache: (session-cache #f))
  (let ((entry (assoc cmd +workspace-handover-rpc-handlers+)))
    (if entry
      ((.ref (cdr entry) 'dispatch) req session-cache)
      (error "Unknown workspace handover RPC command" cmd))))
