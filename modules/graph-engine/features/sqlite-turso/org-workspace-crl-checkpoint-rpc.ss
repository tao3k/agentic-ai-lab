;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Dedicated Core `json-proto` Codec & Zero-WAL Offline CRL Checkpoint
;;; Anchoring & Bounded-Window Compaction RPC Module
;;; (`modules/graph-engine/features/sqlite-turso/org-workspace-crl-checkpoint-rpc.ss`,
;;;  Lean 4 Slice 92 / Stage 33).
;;;
;;; Incrementally extends `OrgWorkspaceReadOnlyRpcHandler.` for 100% zero-WAL
;;; offline CRL chain compaction and bounded-window single-certificate /
;;; federated portfolio verification, reusing canonical Core `json-proto`
;;; (`decode-json-proto-into`) and POO `object->json-table` with strict
;;; unknown-key rejection.

(import (only-in :clan/poo/object .o .ref)
        (only-in :clan/poo/type Bool Symbol Record)
        (only-in :tao3k/agentic-ai-lab/modules/evidence-assessment/hypothesis-governance-base
                 NonEmptyString NonNegInt JsonValue object->json-table)
        (only-in :tao3k/agentic-ai-lab/modules/evidence-assessment/hypothesis-audit-crl-checkpoint
                 CrlCheckpointAnchor.
                 make-crl-checkpoint-anchor
                 CrlCompactionPolicy.
                 make-crl-compaction-policy
                 compact-crl-snapshot-chain
                 verify-compacted-crl-window?
                 verify-audit-certificate-with-compacted-crl
                 evaluate-federated-portfolio-with-compacted-crl)
        "org-workspace-session-ops.ss"
        "org-workspace-json-codec.ss"
        "org-workspace-crl-rpc.ss")

(export CrlCheckpointAnchorWireContract
        CrlCompactionPolicyWireContract
        decode-json-crl-checkpoint-anchor
        decode-json-crl-compaction-policy
        compacted-crl-window-bundle->json-table
        compacted-crl-certificate-report->json-table
        compacted-crl-federated-portfolio-report->json-table
        WorkspaceCompactCrlChainRpc.
        WorkspaceVerifyAuditCertificateCompactedCrlRpc.
        WorkspaceEvaluateFederatedPortfolioCompactedCrlRpc.
        workspace-compact-crl-chain-from-json
        workspace-verify-audit-certificate-compacted-crl-from-json
        workspace-evaluate-federated-portfolio-compacted-crl-from-json)

;;; ---------------------------------------------------------------------------
;;; 1. Declarative Core `json-proto` Wire Contracts (Fail-Closed Unknown Keys)
;;; ---------------------------------------------------------------------------

(def +crl-checkpoint-wire-strip-keys+
  '("ok" "command" "kind"))

(def CrlCheckpointAnchorWireContract
  (Record
   checkpoint-id: [NonEmptyString]
   anchor-snapshot-id: [NonEmptyString]
   anchor-seq-index: [NonNegInt optional: #t]
   anchor-snapshot-digest: [NonEmptyString]
   anchor-published-at: [NonNegInt optional: #t]
   anchor-policy: [JsonValue]
   checkpoint-digest: [JsonValue optional: #t]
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

(def (decode-json-crl-checkpoint-anchor obj)
  (let* ((rec (decode-json-proto-into
               CrlCheckpointAnchorWireContract
               CrlCheckpointAnchor.
               obj
               source: "crl_checkpoint_anchor"
               key-aliases: +claimed-archive-key-aliases+
               strip-transport?: #f
               strip-keys: +crl-checkpoint-wire-strip-keys+))
         (raw-pol (.ref rec 'anchor-policy))
         (raw-digest (.ref rec 'checkpoint-digest)))
    (unless (hash-table? raw-pol)
      (error "crl_checkpoint_anchor anchor_policy must be a JSON object" raw-pol))
    (unless (or (not raw-digest) (eq? raw-digest (void)) (string? raw-digest))
      (error "crl_checkpoint_anchor checkpoint_digest must be null/false or string" raw-digest))
    (make-crl-checkpoint-anchor
     (.ref rec 'checkpoint-id)
     (.ref rec 'anchor-snapshot-id)
     (.ref rec 'anchor-seq-index)
     (.ref rec 'anchor-snapshot-digest)
     (.ref rec 'anchor-published-at)
     (decode-json-audit-revocation-policy raw-pol)
     checkpoint-digest: (if (string? raw-digest) raw-digest #f)
     action-authorized?: (.ref rec 'action-authorized?)
     follow-up-auto-authorized?: (.ref rec 'follow-up-auto-authorized?)
     retroactive-hypothesis-authenticated?:
     (.ref rec 'retroactive-hypothesis-authenticated?)
     runtime-executed?: (.ref rec 'runtime-executed?)
     wal-mutated?: (.ref rec 'wal-mutated?))))

(def CrlCompactionPolicyWireContract
  (Record
   freshness-policy: [JsonValue]
   required-checkpoint-quorum: [NonNegInt optional: #t]
   max-suffix-window-length: [NonNegInt optional: #t]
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

(def (decode-json-crl-compaction-policy obj)
  (let* ((rec (decode-json-proto-into
               CrlCompactionPolicyWireContract
               CrlCompactionPolicy.
               obj
               source: "crl_compaction_policy"
               key-aliases: +claimed-archive-key-aliases+
               strip-transport?: #f
               strip-keys: +crl-checkpoint-wire-strip-keys+))
         (raw-fp (.ref rec 'freshness-policy)))
    (unless (hash-table? raw-fp)
      (error "crl_compaction_policy freshness_policy must be a JSON object" raw-fp))
    (make-crl-compaction-policy
     (decode-json-crl-freshness-policy raw-fp)
     (.ref rec 'required-checkpoint-quorum)
     (.ref rec 'max-suffix-window-length)
     action-authorized?: (.ref rec 'action-authorized?)
     follow-up-auto-authorized?: (.ref rec 'follow-up-auto-authorized?)
     retroactive-hypothesis-authenticated?:
     (.ref rec 'retroactive-hypothesis-authenticated?)
     runtime-executed?: (.ref rec 'runtime-executed?)
     wal-mutated?: (.ref rec 'wal-mutated?))))

;;; ---------------------------------------------------------------------------
;;; 2. JSON Projection Helpers (Inherited POO `object->json-table`)
;;; ---------------------------------------------------------------------------

(def (compacted-crl-window-bundle->json-table bundle)
  (object->json-table bundle))

(def (compacted-crl-certificate-report->json-table rep)
  (object->json-table rep))

(def (compacted-crl-federated-portfolio-report->json-table rep)
  (object->json-table rep))

;;; ---------------------------------------------------------------------------
;;; 3. Zero-WAL Offline POO RPC Handlers (`OrgWorkspaceReadOnlyRpcHandler.`)
;;; ---------------------------------------------------------------------------

(def WorkspaceCompactCrlChainRpc.
  (.o (:: self OrgWorkspaceReadOnlyRpcHandler.)
      command-name: "workspace-compact-crl-chain"
      handle:
      (lambda (_workspace-root _entry-path _journal req _session-cache)
        (unless (hash-table? req)
          (error "workspace-compact-crl-chain request must be a JSON object" req))
        (let* ((cp-id (json-opt-string-trim req "checkpoint_id" ""))
               (_check-id (when (string=? cp-id "")
                            (error "workspace-compact-crl-chain requires non-empty checkpoint_id")))
               (chain ((.ref self 'decode-array)
                       req "crl_snapshot_chain" decode-json-crl-snapshot-entry))
               (anchor-seq
                (if (and (hash-key? req "anchor_seq_index")
                         (let ((v (hash-ref req "anchor_seq_index")))
                           (and v (not (eq? v (void))))))
                  (json-opt-nonneg-int req "anchor_seq_index" 0)
                  #f))
               (bundle (compact-crl-snapshot-chain cp-id chain anchor-seq-index: anchor-seq))
               (jtbl (object->json-table bundle)))
          (hash-put! jtbl "ok" #t)
          (hash-put! jtbl "command" (.ref self 'command-name))
          (hash-put! jtbl "offline_zero_wal" #t)
          (hash-put! jtbl "compacted_window_valid"
                     (verify-compacted-crl-window?
                      (.ref bundle 'checkpoint)
                      (.ref bundle 'suffix-chain)
                      (.ref bundle 'compacted-suffix-length)))
          (values bundle jtbl (encode-host-json jtbl))))
      dispatch:
      (lambda (req _session-cache)
        (let-values (((_res jtbl _jstr)
                      ((.ref self 'handle) "" "" #f req #f)))
          jtbl))))

(def WorkspaceVerifyAuditCertificateCompactedCrlRpc.
  (.o (:: self OrgWorkspaceReadOnlyRpcHandler.)
      command-name: "workspace-verify-audit-certificate-compacted-crl"
      handle:
      (lambda (_workspace-root _entry-path _journal req _session-cache)
        (unless (hash-table? req)
          (error "workspace-verify-audit-certificate-compacted-crl request must be a JSON object"
                 req))
        (unless (hash-key? req "compaction_policy")
          (error "workspace-verify-audit-certificate-compacted-crl requires JSON object field: compaction_policy"))
        (unless (hash-key? req "checkpoint")
          (error "workspace-verify-audit-certificate-compacted-crl requires JSON object field: checkpoint"))
        (unless (hash-key? req "certificate")
          (error "workspace-verify-audit-certificate-compacted-crl requires JSON object field: certificate"))
        (let* ((cp-pol (decode-json-crl-compaction-policy (hash-ref req "compaction_policy")))
               (cp (decode-json-crl-checkpoint-anchor (hash-ref req "checkpoint")))
               (cp-atts ((.ref self 'decode-array)
                         req "checkpoint_attestations" decode-json-crl-issuer-attestation))
               (suffix ((.ref self 'decode-array)
                        req "suffix_chain" decode-json-crl-snapshot-entry))
               (head-atts ((.ref self 'decode-array)
                           req "head_issuer_attestations" decode-json-crl-issuer-attestation))
               (cert (decode-json-audit-quorum-certificate (hash-ref req "certificate")))
               (rep (verify-audit-certificate-with-compacted-crl
                     cp-pol cp cp-atts suffix head-atts cert))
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

(def WorkspaceEvaluateFederatedPortfolioCompactedCrlRpc.
  (.o (:: self OrgWorkspaceReadOnlyRpcHandler.)
      command-name: "workspace-evaluate-federated-portfolio-compacted-crl"
      handle:
      (lambda (_workspace-root _entry-path _journal req _session-cache)
        (unless (hash-table? req)
          (error "workspace-evaluate-federated-portfolio-compacted-crl request must be a JSON object"
                 req))
        (unless (hash-key? req "compaction_policy")
          (error "workspace-evaluate-federated-portfolio-compacted-crl requires JSON object field: compaction_policy"))
        (unless (hash-key? req "checkpoint")
          (error "workspace-evaluate-federated-portfolio-compacted-crl requires JSON object field: checkpoint"))
        (let* ((cp-pol (decode-json-crl-compaction-policy (hash-ref req "compaction_policy")))
               (cp (decode-json-crl-checkpoint-anchor (hash-ref req "checkpoint")))
               (cp-atts ((.ref self 'decode-array)
                         req "checkpoint_attestations" decode-json-crl-issuer-attestation))
               (suffix ((.ref self 'decode-array)
                        req "suffix_chain" decode-json-crl-snapshot-entry))
               (head-atts ((.ref self 'decode-array)
                           req "head_issuer_attestations" decode-json-crl-issuer-attestation))
               (certs ((.ref self 'decode-array)
                       req "certificates" decode-json-audit-quorum-certificate))
               (port (evaluate-federated-portfolio-with-compacted-crl
                      cp-pol cp cp-atts suffix head-atts certs))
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

(def (workspace-compact-crl-chain-from-json req)
  ((.ref WorkspaceCompactCrlChainRpc. 'handle) "" "" #f req #f))

(def (workspace-verify-audit-certificate-compacted-crl-from-json req)
  ((.ref WorkspaceVerifyAuditCertificateCompactedCrlRpc. 'handle) "" "" #f req #f))

(def (workspace-evaluate-federated-portfolio-compacted-crl-from-json req)
  ((.ref WorkspaceEvaluateFederatedPortfolioCompactedCrlRpc. 'handle) "" "" #f req #f))
