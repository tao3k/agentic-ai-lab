;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Dedicated Core `json-proto` Codec & Zero-WAL Offline CRL / Key-Rotation
;;; Epoch Verification RPC Module
;;; (`modules/graph-engine/features/sqlite-turso/org-workspace-crl-rpc.ss`,
;;;  Lean 4 Slice 90 / Stage 31).
;;;
;;; Incrementally extends `OrgWorkspaceReadOnlyRpcHandler.` for 100% zero-WAL
;;; offline certificate & federated portfolio CRL verification, reusing
;;; canonical Core `json-proto` (`decode-json-proto-into`) and POO
;;; `object->json-table` with strict unknown-key rejection.

(import (only-in :clan/poo/object .o .ref)
        (only-in :clan/poo/type Bool Symbol Record)
        (only-in :tao3k/agentic-ai-lab/modules/evidence-assessment/hypothesis-governance-base
                 NonEmptyString NonNegInt JsonValue
                 make-enum-type object->json-table)
        (only-in :tao3k/agentic-ai-lab/modules/evidence-assessment/hypothesis-journal-projection
                 +default-hypothesis-bitemporal-clock-domain+)
        (only-in :tao3k/agentic-ai-lab/modules/evidence-assessment/hypothesis-observation-reseal
                 +observation-proposer-roles+)
        (only-in :tao3k/agentic-ai-lab/modules/evidence-assessment/hypothesis-audit-crl
                 +auditor-key-epoch-statuses+
                 AuditorKeyEpochEntry.
                 make-auditor-key-epoch-entry
                 CertificateRevocationEntry.
                 make-certificate-revocation-entry
                 AuditRevocationPolicyBundle.
                 make-audit-revocation-policy-bundle
                 verify-audit-certificate-against-crl
                 evaluate-federated-portfolio-against-crl)
        (only-in :tao3k/agentic-ai-lab/modules/evidence-assessment/hypothesis-audit-crl-chain
                 CrlSnapshotEntry.
                 make-crl-snapshot-entry
                 append-crl-snapshot-entry
                 CrlIssuerAttestation.
                 make-crl-issuer-attestation
                 CrlFreshnessPolicy.
                 make-crl-freshness-policy
                 verify-crl-snapshot-chain?
                 crl-chain-head
                 verify-audit-certificate-with-crl-chain
                 evaluate-federated-portfolio-with-crl-chain)
        "org-workspace-session-ops.ss"
        "org-workspace-json-codec.ss")

(export AuditorKeyEpochEntryWireContract
        CertificateRevocationEntryWireContract
        AuditRevocationPolicyWireContract
        CrlSnapshotEntryWireContract
        CrlIssuerAttestationWireContract
        CrlFreshnessPolicyWireContract
        decode-json-auditor-key-epoch-entry
        decode-json-certificate-revocation-entry
        decode-json-audit-revocation-policy
        decode-json-crl-snapshot-entry
        decode-json-crl-issuer-attestation
        decode-json-crl-freshness-policy
        revocation-aware-certificate-report->json-table
        revocation-aware-federated-portfolio-report->json-table
        freshness-verified-certificate-report->json-table
        freshness-verified-federated-portfolio-report->json-table
        WorkspaceVerifyAuditCertificateCrlRpc.
        WorkspaceEvaluateFederatedPortfolioCrlRpc.
        WorkspaceAppendCrlSnapshotRpc.
        WorkspaceVerifyAuditCertificateCrlChainRpc.
        WorkspaceEvaluateFederatedPortfolioCrlChainRpc.
        workspace-verify-audit-certificate-crl-from-json
        workspace-evaluate-federated-portfolio-crl-from-json
        workspace-append-crl-snapshot-from-json
        workspace-verify-audit-certificate-crl-chain-from-json
        workspace-evaluate-federated-portfolio-crl-chain-from-json)

;;; ---------------------------------------------------------------------------
;;; 1. Declarative Core `json-proto` Wire Contracts (Fail-Closed Unknown Keys)
;;; ---------------------------------------------------------------------------

(def AuditorKeyEpochStatusType
  (make-enum-type +auditor-key-epoch-statuses+))

(def RevokerProposerRoleType
  (make-enum-type +observation-proposer-roles+))

(def +crl-wire-strip-keys+
  '("ok" "command" "kind"))

(def AuditorKeyEpochEntryWireContract
  (Record
   auditor-id: [NonEmptyString]
   key-epoch: [NonNegInt optional: #t]
   status: [AuditorKeyEpochStatusType]
   valid-from: [NonNegInt]
   valid-until: [NonNegInt]
   favored-path-collapsed?: [Bool optional: #t]
   action-authorized?: [Bool optional: #t]
   follow-up-auto-authorized?: [Bool optional: #t]
   retroactive-hypothesis-authenticated?: [Bool optional: #t]
   runtime-executed?: [Bool optional: #t]
   wal-mutated?: [Bool optional: #t]
   authenticates-evidence?: [Bool optional: #t]
   establishes-attribution?: [Bool optional: #t]
   grants-tool-execution?: [Bool optional: #t]
   authorizes-effect?: [Bool optional: #t]
   destructive-auto-authorized?: [Bool optional: #t]
   scope: [Symbol optional: #t]))

(def (decode-json-auditor-key-epoch-entry obj)
  (let ((rec (decode-json-proto-into
              AuditorKeyEpochEntryWireContract
              AuditorKeyEpochEntry.
              obj
              source: "auditor_key_epoch_entry"
              key-aliases: +claimed-archive-key-aliases+
              strip-transport?: #f
              strip-keys: +crl-wire-strip-keys+)))
    (make-auditor-key-epoch-entry
     (.ref rec 'auditor-id)
     (.ref rec 'key-epoch)
     (.ref rec 'status)
     (.ref rec 'valid-from)
     (.ref rec 'valid-until)
     action-authorized?: (.ref rec 'action-authorized?)
     follow-up-auto-authorized?: (.ref rec 'follow-up-auto-authorized?)
     retroactive-hypothesis-authenticated?:
     (.ref rec 'retroactive-hypothesis-authenticated?)
     runtime-executed?: (.ref rec 'runtime-executed?)
     wal-mutated?: (.ref rec 'wal-mutated?))))

(def CertificateRevocationEntryWireContract
  (Record
   revocation-id: [NonEmptyString]
   revoker-role: [RevokerProposerRoleType]
   target-certificate-id: [NonEmptyString]
   target-certificate-digest: [NonEmptyString]
   revoked-at: [NonNegInt optional: #t]
   favored-path-collapsed?: [Bool optional: #t]
   action-authorized?: [Bool optional: #t]
   follow-up-auto-authorized?: [Bool optional: #t]
   retroactive-hypothesis-authenticated?: [Bool optional: #t]
   runtime-executed?: [Bool optional: #t]
   wal-mutated?: [Bool optional: #t]
   authenticates-evidence?: [Bool optional: #t]
   establishes-attribution?: [Bool optional: #t]
   grants-tool-execution?: [Bool optional: #t]
   authorizes-effect?: [Bool optional: #t]
   destructive-auto-authorized?: [Bool optional: #t]
   scope: [Symbol optional: #t]))

(def (decode-json-certificate-revocation-entry obj)
  (let ((rec (decode-json-proto-into
              CertificateRevocationEntryWireContract
              CertificateRevocationEntry.
              obj
              source: "certificate_revocation_entry"
              key-aliases: +claimed-archive-key-aliases+
              strip-transport?: #f
              strip-keys: +crl-wire-strip-keys+)))
    (make-certificate-revocation-entry
     (.ref rec 'revocation-id)
     (.ref rec 'revoker-role)
     (.ref rec 'target-certificate-id)
     (.ref rec 'target-certificate-digest)
     (.ref rec 'revoked-at)
     action-authorized?: (.ref rec 'action-authorized?)
     follow-up-auto-authorized?: (.ref rec 'follow-up-auto-authorized?)
     retroactive-hypothesis-authenticated?:
     (.ref rec 'retroactive-hypothesis-authenticated?)
     runtime-executed?: (.ref rec 'runtime-executed?)
     wal-mutated?: (.ref rec 'wal-mutated?))))

(def AuditRevocationPolicyWireContract
  (Record
   policy-id: [NonEmptyString]
   policy-clock-domain: [NonEmptyString]
   evaluation-time: [NonNegInt optional: #t]
   key-epochs: [JsonValue optional: #t]
   revocations: [JsonValue optional: #t]
   favored-path-collapsed?: [Bool optional: #t]
   action-authorized?: [Bool optional: #t]
   follow-up-auto-authorized?: [Bool optional: #t]
   retroactive-hypothesis-authenticated?: [Bool optional: #t]
   runtime-executed?: [Bool optional: #t]
   wal-mutated?: [Bool optional: #t]
   authenticates-evidence?: [Bool optional: #t]
   establishes-attribution?: [Bool optional: #t]
   grants-tool-execution?: [Bool optional: #t]
   authorizes-effect?: [Bool optional: #t]
   destructive-auto-authorized?: [Bool optional: #t]
   scope: [Symbol optional: #t]))

(def (decode-json-audit-revocation-policy obj)
  (let* ((rec (decode-json-proto-into
               AuditRevocationPolicyWireContract
               AuditRevocationPolicyBundle.
               obj
               source: "audit_revocation_policy"
               key-aliases: +claimed-archive-key-aliases+
               strip-transport?: #f
               strip-keys: +crl-wire-strip-keys+))
         (raw-epochs (.ref rec 'key-epochs))
         (raw-revs (.ref rec 'revocations)))
    (unless (list? raw-epochs)
      (error "audit_revocation_policy key_epochs must be a JSON array" raw-epochs))
    (unless (list? raw-revs)
      (error "audit_revocation_policy revocations must be a JSON array" raw-revs))
    (make-audit-revocation-policy-bundle
     (.ref rec 'policy-id)
     (.ref rec 'policy-clock-domain)
     (.ref rec 'evaluation-time)
     (map decode-json-auditor-key-epoch-entry raw-epochs)
     (map decode-json-certificate-revocation-entry raw-revs)
     action-authorized?: (.ref rec 'action-authorized?)
     follow-up-auto-authorized?: (.ref rec 'follow-up-auto-authorized?)
     retroactive-hypothesis-authenticated?:
     (.ref rec 'retroactive-hypothesis-authenticated?)
     runtime-executed?: (.ref rec 'runtime-executed?)
     wal-mutated?: (.ref rec 'wal-mutated?))))

(def (revocation-aware-certificate-report->json-table rep)
  (object->json-table rep))

(def (revocation-aware-federated-portfolio-report->json-table rep)
  (object->json-table rep))

;;; ---------------------------------------------------------------------------
;;; 2. Zero-WAL Offline CRL POO RPC Handlers (Extending OrgWorkspaceReadOnlyRpcHandler.)
;;; ---------------------------------------------------------------------------

(def WorkspaceVerifyAuditCertificateCrlRpc.
  (.o (:: self OrgWorkspaceReadOnlyRpcHandler.)
      command-name: "workspace-verify-audit-certificate-crl"
      handle:
      (lambda (_workspace-root _entry-path _journal req _session-cache)
        (unless (hash-table? req)
          (error "workspace-verify-audit-certificate-crl request must be a JSON object" req))
        (unless (hash-key? req "revocation_policy")
          (error "workspace-verify-audit-certificate-crl requires JSON object field: revocation_policy"))
        (unless (hash-key? req "certificate")
          (error "workspace-verify-audit-certificate-crl requires JSON object field: certificate"))
        (let* ((policy (decode-json-audit-revocation-policy (hash-ref req "revocation_policy")))
               (cert (decode-json-audit-quorum-certificate (hash-ref req "certificate")))
               (rep (verify-audit-certificate-against-crl policy cert))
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

(def WorkspaceEvaluateFederatedPortfolioCrlRpc.
  (.o (:: self OrgWorkspaceReadOnlyRpcHandler.)
      command-name: "workspace-evaluate-federated-portfolio-crl"
      handle:
      (lambda (_workspace-root _entry-path _journal req _session-cache)
        (unless (hash-table? req)
          (error "workspace-evaluate-federated-portfolio-crl request must be a JSON object" req))
        (unless (hash-key? req "revocation_policy")
          (error "workspace-evaluate-federated-portfolio-crl requires JSON object field: revocation_policy"))
        (let* ((expected-clock (json-opt-string-trim
                                req "expected_clock_domain"
                                +default-hypothesis-bitemporal-clock-domain+))
               (policy (decode-json-audit-revocation-policy (hash-ref req "revocation_policy")))
               (certs ((.ref self 'decode-array)
                       req "certificates"
                       decode-json-audit-quorum-certificate))
               (port (evaluate-federated-portfolio-against-crl expected-clock policy certs))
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

(def (workspace-verify-audit-certificate-crl-from-json req)
  ((.ref WorkspaceVerifyAuditCertificateCrlRpc. 'handle) "" "" #f req #f))

(def (workspace-evaluate-federated-portfolio-crl-from-json req)
  ((.ref WorkspaceEvaluateFederatedPortfolioCrlRpc. 'handle) "" "" #f req #f))

;;; ---------------------------------------------------------------------------
;;; 3. Signed CRL Snapshot Chain & Freshness Fence Wire Contracts & Zero-WAL RPCs
;;;    (Lean 4 Slice 91 / Stage 32)
;;; ---------------------------------------------------------------------------

(def CrlSnapshotEntryWireContract
  (Record
   snapshot-id: [NonEmptyString]
   crl-seq-index: [NonNegInt optional: #t]
   prev-snapshot-digest: [JsonValue optional: #t]
   snapshot-digest: [JsonValue optional: #t]
   published-at: [NonNegInt optional: #t]
   policy: [JsonValue]
   favored-path-collapsed?: [Bool optional: #t]
   action-authorized?: [Bool optional: #t]
   follow-up-auto-authorized?: [Bool optional: #t]
   retroactive-hypothesis-authenticated?: [Bool optional: #t]
   runtime-executed?: [Bool optional: #t]
   wal-mutated?: [Bool optional: #t]
   authenticates-evidence?: [Bool optional: #t]
   establishes-attribution?: [Bool optional: #t]
   grants-tool-execution?: [Bool optional: #t]
   authorizes-effect?: [Bool optional: #t]
   destructive-auto-authorized?: [Bool optional: #t]
   scope: [Symbol optional: #t]))

(def (decode-json-crl-snapshot-entry obj)
  (let* ((rec (decode-json-proto-into
               CrlSnapshotEntryWireContract
               CrlSnapshotEntry.
               obj
               source: "crl_snapshot_entry"
               key-aliases: +claimed-archive-key-aliases+
               strip-transport?: #f
               strip-keys: +crl-wire-strip-keys+))
         (raw-prev (.ref rec 'prev-snapshot-digest))
         (raw-digest (.ref rec 'snapshot-digest))
         (raw-policy (.ref rec 'policy)))
    (unless (or (not raw-prev) (eq? raw-prev (void)) (string? raw-prev))
      (error "crl_snapshot_entry prev_snapshot_digest must be null/false or string" raw-prev))
    (unless (or (not raw-digest) (eq? raw-digest (void)) (string? raw-digest))
      (error "crl_snapshot_entry snapshot_digest must be null/false or string" raw-digest))
    (unless (hash-table? raw-policy)
      (error "crl_snapshot_entry policy must be a JSON object" raw-policy))
    (make-crl-snapshot-entry
     (.ref rec 'snapshot-id)
     (.ref rec 'crl-seq-index)
     (if (string? raw-prev) raw-prev #f)
     (.ref rec 'published-at)
     (decode-json-audit-revocation-policy raw-policy)
     snapshot-digest: (if (string? raw-digest) raw-digest #f)
     action-authorized?: (.ref rec 'action-authorized?)
     follow-up-auto-authorized?: (.ref rec 'follow-up-auto-authorized?)
     retroactive-hypothesis-authenticated?:
     (.ref rec 'retroactive-hypothesis-authenticated?)
     runtime-executed?: (.ref rec 'runtime-executed?)
     wal-mutated?: (.ref rec 'wal-mutated?))))

(def CrlIssuerAttestationWireContract
  (Record
   attestation-id: [NonEmptyString]
   issuer-id: [NonEmptyString]
   issuer-role: [RevokerProposerRoleType]
   signed-snapshot-digest: [NonEmptyString]
   clock-domain: [NonEmptyString]
   signed-at: [NonNegInt optional: #t]
   favored-path-collapsed?: [Bool optional: #t]
   action-authorized?: [Bool optional: #t]
   follow-up-auto-authorized?: [Bool optional: #t]
   retroactive-hypothesis-authenticated?: [Bool optional: #t]
   runtime-executed?: [Bool optional: #t]
   wal-mutated?: [Bool optional: #t]
   authenticates-evidence?: [Bool optional: #t]
   establishes-attribution?: [Bool optional: #t]
   grants-tool-execution?: [Bool optional: #t]
   authorizes-effect?: [Bool optional: #t]
   destructive-auto-authorized?: [Bool optional: #t]
   scope: [Symbol optional: #t]))

(def (decode-json-crl-issuer-attestation obj)
  (let ((rec (decode-json-proto-into
              CrlIssuerAttestationWireContract
              CrlIssuerAttestation.
              obj
              source: "crl_issuer_attestation"
              key-aliases: +claimed-archive-key-aliases+
              strip-transport?: #f
              strip-keys: +crl-wire-strip-keys+)))
    (make-crl-issuer-attestation
     (.ref rec 'attestation-id)
     (.ref rec 'issuer-id)
     (.ref rec 'issuer-role)
     (.ref rec 'signed-snapshot-digest)
     (.ref rec 'clock-domain)
     (.ref rec 'signed-at)
     action-authorized?: (.ref rec 'action-authorized?)
     follow-up-auto-authorized?: (.ref rec 'follow-up-auto-authorized?)
     retroactive-hypothesis-authenticated?:
     (.ref rec 'retroactive-hypothesis-authenticated?)
     runtime-executed?: (.ref rec 'runtime-executed?)
     wal-mutated?: (.ref rec 'wal-mutated?))))

(def CrlFreshnessPolicyWireContract
  (Record
   target-clock-domain: [NonEmptyString]
   verifier-now: [NonNegInt]
   max-crl-age: [NonNegInt]
   min-crl-seq-index: [NonNegInt optional: #t]
   required-issuer-quorum: [NonNegInt optional: #t]
   favored-path-collapsed?: [Bool optional: #t]
   action-authorized?: [Bool optional: #t]
   follow-up-auto-authorized?: [Bool optional: #t]
   retroactive-hypothesis-authenticated?: [Bool optional: #t]
   runtime-executed?: [Bool optional: #t]
   wal-mutated?: [Bool optional: #t]
   authenticates-evidence?: [Bool optional: #t]
   establishes-attribution?: [Bool optional: #t]
   grants-tool-execution?: [Bool optional: #t]
   authorizes-effect?: [Bool optional: #t]
   destructive-auto-authorized?: [Bool optional: #t]
   scope: [Symbol optional: #t]))

(def (decode-json-crl-freshness-policy obj)
  (let ((rec (decode-json-proto-into
              CrlFreshnessPolicyWireContract
              CrlFreshnessPolicy.
              obj
              source: "crl_freshness_policy"
              key-aliases: +claimed-archive-key-aliases+
              strip-transport?: #f
              strip-keys: +crl-wire-strip-keys+)))
    (make-crl-freshness-policy
     (.ref rec 'target-clock-domain)
     (.ref rec 'verifier-now)
     (.ref rec 'max-crl-age)
     (.ref rec 'min-crl-seq-index)
     (.ref rec 'required-issuer-quorum)
     action-authorized?: (.ref rec 'action-authorized?)
     follow-up-auto-authorized?: (.ref rec 'follow-up-auto-authorized?)
     retroactive-hypothesis-authenticated?:
     (.ref rec 'retroactive-hypothesis-authenticated?)
     runtime-executed?: (.ref rec 'runtime-executed?)
     wal-mutated?: (.ref rec 'wal-mutated?))))

(def (freshness-verified-certificate-report->json-table rep)
  (object->json-table rep))

(def (freshness-verified-federated-portfolio-report->json-table rep)
  (object->json-table rep))

(def WorkspaceAppendCrlSnapshotRpc.
  (.o (:: self OrgWorkspaceReadOnlyRpcHandler.)
      command-name: "workspace-append-crl-snapshot"
      handle:
      (lambda (_workspace-root _entry-path _journal req _session-cache)
        (unless (hash-table? req)
          (error "workspace-append-crl-snapshot request must be a JSON object" req))
        (unless (hash-key? req "policy")
          (error "workspace-append-crl-snapshot requires JSON object field: policy"))
        (let* ((prev-chain
                (if (hash-key? req "prev_chain")
                  ((.ref self 'decode-array)
                   req "prev_chain" decode-json-crl-snapshot-entry)
                  '()))
               (snapshot-id (json-opt-string-trim req "snapshot_id" ""))
               (published-at (json-opt-nonneg-int req "published_at" 0))
               (_check-id (when (string=? snapshot-id "")
                            (error "workspace-append-crl-snapshot requires non-empty snapshot_id")))
               (policy (decode-json-audit-revocation-policy (hash-ref req "policy")))
               (new-chain (append-crl-snapshot-entry
                           prev-chain snapshot-id published-at policy))
               (head (crl-chain-head new-chain))
               (jtbl (make-hash-table)))
          (hash-put! jtbl "ok" #t)
          (hash-put! jtbl "command" (.ref self 'command-name))
          (hash-put! jtbl "offline_zero_wal" #t)
          (hash-put! jtbl "crl_snapshot_chain" (map object->json-table new-chain))
          (hash-put! jtbl "head_snapshot_id" (.ref head 'snapshot-id))
          (hash-put! jtbl "head_crl_seq_index" (.ref head 'crl-seq-index))
          (hash-put! jtbl "head_snapshot_digest" (.ref head 'snapshot-digest))
          (hash-put! jtbl "chain_length" (length new-chain))
          (hash-put! jtbl "crl_chain_valid" (verify-crl-snapshot-chain? new-chain))
          (hash-put! jtbl "action_authorized" #f)
          (hash-put! jtbl "follow_up_auto_authorized" #f)
          (hash-put! jtbl "retroactive_hypothesis_authenticated" #f)
          (hash-put! jtbl "runtime_executed" #f)
          (hash-put! jtbl "wal_mutated" #f)
          (values new-chain jtbl (encode-host-json jtbl))))
      dispatch:
      (lambda (req _session-cache)
        (let-values (((_res jtbl _jstr)
                      ((.ref self 'handle) "" "" #f req #f)))
          jtbl))))

(def WorkspaceVerifyAuditCertificateCrlChainRpc.
  (.o (:: self OrgWorkspaceReadOnlyRpcHandler.)
      command-name: "workspace-verify-audit-certificate-crl-chain"
      handle:
      (lambda (_workspace-root _entry-path _journal req _session-cache)
        (unless (hash-table? req)
          (error "workspace-verify-audit-certificate-crl-chain request must be a JSON object" req))
        (unless (hash-key? req "freshness_policy")
          (error "workspace-verify-audit-certificate-crl-chain requires JSON object field: freshness_policy"))
        (unless (hash-key? req "certificate")
          (error "workspace-verify-audit-certificate-crl-chain requires JSON object field: certificate"))
        (let* ((fp (decode-json-crl-freshness-policy (hash-ref req "freshness_policy")))
               (chain ((.ref self 'decode-array)
                       req "crl_snapshot_chain" decode-json-crl-snapshot-entry))
               (iss-atts ((.ref self 'decode-array)
                          req "issuer_attestations" decode-json-crl-issuer-attestation))
               (cert (decode-json-audit-quorum-certificate (hash-ref req "certificate")))
               (rep (verify-audit-certificate-with-crl-chain fp chain iss-atts cert))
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

(def WorkspaceEvaluateFederatedPortfolioCrlChainRpc.
  (.o (:: self OrgWorkspaceReadOnlyRpcHandler.)
      command-name: "workspace-evaluate-federated-portfolio-crl-chain"
      handle:
      (lambda (_workspace-root _entry-path _journal req _session-cache)
        (unless (hash-table? req)
          (error "workspace-evaluate-federated-portfolio-crl-chain request must be a JSON object" req))
        (unless (hash-key? req "freshness_policy")
          (error "workspace-evaluate-federated-portfolio-crl-chain requires JSON object field: freshness_policy"))
        (let* ((fp (decode-json-crl-freshness-policy (hash-ref req "freshness_policy")))
               (chain ((.ref self 'decode-array)
                       req "crl_snapshot_chain" decode-json-crl-snapshot-entry))
               (iss-atts ((.ref self 'decode-array)
                          req "issuer_attestations" decode-json-crl-issuer-attestation))
               (certs ((.ref self 'decode-array)
                       req "certificates" decode-json-audit-quorum-certificate))
               (port (evaluate-federated-portfolio-with-crl-chain fp chain iss-atts certs))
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

(def (workspace-append-crl-snapshot-from-json req)
  ((.ref WorkspaceAppendCrlSnapshotRpc. 'handle) "" "" #f req #f))

(def (workspace-verify-audit-certificate-crl-chain-from-json req)
  ((.ref WorkspaceVerifyAuditCertificateCrlChainRpc. 'handle) "" "" #f req #f))

(def (workspace-evaluate-federated-portfolio-crl-chain-from-json req)
  ((.ref WorkspaceEvaluateFederatedPortfolioCrlChainRpc. 'handle) "" "" #f req #f))
