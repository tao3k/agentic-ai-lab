;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Dedicated Core `json-proto` Codec & Zero-WAL Offline Chained Checkpoint
;;; Relay & CRL-Issuer Key-Rotation Epoch RPC Module
;;; (`modules/graph-engine/features/sqlite-turso/org-workspace-crl-relay-rpc.ss`,
;;;  Lean 4 Slice 93 / Stage 34).
;;;
;;; Incrementally extends `OrgWorkspaceReadOnlyRpcHandler.` for 100% zero-WAL
;;; offline multi-epoch checkpoint relay link creation and single-certificate /
;;; federated portfolio verification across rotated CRL-issuer key epochs,
;;; reusing canonical Core `json-proto` (`decode-json-proto-into`) and POO
;;; `object->json-table` with strict unknown-key rejection.

(import (only-in :clan/poo/object .o .ref)
        (only-in :clan/poo/type Bool Symbol Record)
        (only-in :tao3k/agentic-ai-lab/modules/evidence-assessment/hypothesis-governance-base
                 NonEmptyString NonNegInt JsonValue object->json-table)
        (only-in :tao3k/agentic-ai-lab/modules/evidence-assessment/hypothesis-audit-crl-relay
                 CrlIssuerKeyEpochEntry.
                 make-crl-issuer-key-epoch-entry
                 CrlCheckpointRelayLink.
                 make-crl-checkpoint-relay-link
                 create-crl-checkpoint-relay-link
                 CrlRelayPolicy.
                 make-crl-relay-policy
                 verify-checkpoint-relay-links?
                 verify-audit-certificate-with-checkpoint-relay
                 evaluate-federated-portfolio-with-checkpoint-relay)
        "org-workspace-session-ops.ss"
        "org-workspace-json-codec.ss"
        "org-workspace-crl-rpc.ss"
        "org-workspace-crl-checkpoint-rpc.ss")

(export CrlIssuerKeyEpochEntryWireContract
        CrlCheckpointRelayLinkWireContract
        CrlRelayPolicyWireContract
        decode-json-crl-issuer-key-epoch-entry
        decode-json-crl-checkpoint-relay-link
        decode-json-crl-relay-policy
        crl-checkpoint-relay-link->json-table
        relay-crl-certificate-report->json-table
        relay-crl-federated-portfolio-report->json-table
        WorkspaceCreateCrlRelayLinkRpc.
        WorkspaceVerifyAuditCertificateCheckpointRelayRpc.
        WorkspaceEvaluateFederatedPortfolioCheckpointRelayRpc.
        workspace-create-crl-relay-link-from-json
        workspace-verify-audit-certificate-checkpoint-relay-from-json
        workspace-evaluate-federated-portfolio-checkpoint-relay-from-json)

;;; ---------------------------------------------------------------------------
;;; 1. Declarative Core `json-proto` Wire Contracts (Fail-Closed Unknown Keys)
;;; ---------------------------------------------------------------------------

(def +crl-relay-wire-strip-keys+
  '("ok" "command" "kind" "offline_zero_wal"))

(def CrlIssuerKeyEpochEntryWireContract
  (Record
   issuer-id: [NonEmptyString]
   key-epoch: [NonNegInt optional: #t]
   status: [Symbol]
   valid-from: [NonNegInt optional: #t]
   valid-until: [NonNegInt optional: #t]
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

(def (decode-json-crl-issuer-key-epoch-entry obj)
  (let ((rec (decode-json-proto-into
              CrlIssuerKeyEpochEntryWireContract
              CrlIssuerKeyEpochEntry.
              obj
              source: "crl_issuer_key_epoch_entry"
              key-aliases: +claimed-archive-key-aliases+
              strip-transport?: #f
              strip-keys: +crl-relay-wire-strip-keys+)))
    (make-crl-issuer-key-epoch-entry
     (.ref rec 'issuer-id)
     (.ref rec 'status)
     key-epoch: (.ref rec 'key-epoch)
     valid-from: (.ref rec 'valid-from)
     valid-until: (.ref rec 'valid-until)
     action-authorized?: (.ref rec 'action-authorized?)
     follow-up-auto-authorized?: (.ref rec 'follow-up-auto-authorized?)
     retroactive-hypothesis-authenticated?:
     (.ref rec 'retroactive-hypothesis-authenticated?)
     runtime-executed?: (.ref rec 'runtime-executed?)
     wal-mutated?: (.ref rec 'wal-mutated?))))

(def CrlCheckpointRelayLinkWireContract
  (Record
   link-id: [NonEmptyString]
   prev-checkpoint-digest: [NonEmptyString]
   next-checkpoint: [JsonValue]
   relay-link-digest: [JsonValue optional: #t]
   relay-attestations: [JsonValue]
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

(def (decode-json-crl-checkpoint-relay-link obj)
  (let* ((rec (decode-json-proto-into
               CrlCheckpointRelayLinkWireContract
               CrlCheckpointRelayLink.
               obj
               source: "crl_checkpoint_relay_link"
               key-aliases: +claimed-archive-key-aliases+
               strip-transport?: #f
               strip-keys: +crl-relay-wire-strip-keys+))
         (raw-next (.ref rec 'next-checkpoint))
         (raw-digest (.ref rec 'relay-link-digest))
         (raw-atts (.ref rec 'relay-attestations)))
    (unless (hash-table? raw-next)
      (error "crl_checkpoint_relay_link next_checkpoint must be a JSON object" raw-next))
    (unless (or (not raw-digest) (eq? raw-digest (void)) (string? raw-digest))
      (error "crl_checkpoint_relay_link relay_link_digest must be null/false or string" raw-digest))
    (unless (list? raw-atts)
      (error "crl_checkpoint_relay_link relay_attestations must be a JSON array" raw-atts))
    (make-crl-checkpoint-relay-link
     (.ref rec 'link-id)
     (.ref rec 'prev-checkpoint-digest)
     (decode-json-crl-checkpoint-anchor raw-next)
     (map decode-json-crl-issuer-attestation raw-atts)
     relay-link-digest: (if (string? raw-digest) raw-digest #f)
     action-authorized?: (.ref rec 'action-authorized?)
     follow-up-auto-authorized?: (.ref rec 'follow-up-auto-authorized?)
     retroactive-hypothesis-authenticated?:
     (.ref rec 'retroactive-hypothesis-authenticated?)
     runtime-executed?: (.ref rec 'runtime-executed?)
     wal-mutated?: (.ref rec 'wal-mutated?))))

(def CrlRelayPolicyWireContract
  (Record
   compaction-policy: [JsonValue]
   required-relay-quorum: [NonNegInt optional: #t]
   max-relay-hops: [NonNegInt optional: #t]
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

(def (decode-json-crl-relay-policy obj)
  (let* ((rec (decode-json-proto-into
               CrlRelayPolicyWireContract
               CrlRelayPolicy.
               obj
               source: "crl_relay_policy"
               key-aliases: +claimed-archive-key-aliases+
               strip-transport?: #f
               strip-keys: +crl-relay-wire-strip-keys+))
         (raw-cp-pol (.ref rec 'compaction-policy)))
    (unless (hash-table? raw-cp-pol)
      (error "crl_relay_policy compaction_policy must be a JSON object" raw-cp-pol))
    (make-crl-relay-policy
     (decode-json-crl-compaction-policy raw-cp-pol)
     (.ref rec 'required-relay-quorum)
     (.ref rec 'max-relay-hops)
     action-authorized?: (.ref rec 'action-authorized?)
     follow-up-auto-authorized?: (.ref rec 'follow-up-auto-authorized?)
     retroactive-hypothesis-authenticated?:
     (.ref rec 'retroactive-hypothesis-authenticated?)
     runtime-executed?: (.ref rec 'runtime-executed?)
     wal-mutated?: (.ref rec 'wal-mutated?))))

;;; ---------------------------------------------------------------------------
;;; 2. JSON Projection Helpers (Inherited POO `object->json-table`)
;;; ---------------------------------------------------------------------------

(def (crl-checkpoint-relay-link->json-table link)
  (object->json-table link))

(def (relay-crl-certificate-report->json-table rep)
  (object->json-table rep))

(def (relay-crl-federated-portfolio-report->json-table rep)
  (object->json-table rep))

;;; ---------------------------------------------------------------------------
;;; 3. Zero-WAL Offline POO RPC Handlers (`OrgWorkspaceReadOnlyRpcHandler.`)
;;; ---------------------------------------------------------------------------

(def WorkspaceCreateCrlRelayLinkRpc.
  (.o (:: self OrgWorkspaceReadOnlyRpcHandler.)
      command-name: "workspace-create-crl-relay-link"
      handle:
      (lambda (_workspace-root _entry-path _journal req _session-cache)
        (unless (hash-table? req)
          (error "workspace-create-crl-relay-link request must be a JSON object" req))
        (let* ((link-id (json-opt-string-trim req "link_id" ""))
               (_check-id (when (string=? link-id "")
                            (error "workspace-create-crl-relay-link requires non-empty link_id")))
               (_check-prev (unless (hash-key? req "prev_checkpoint")
                              (error "workspace-create-crl-relay-link requires prev_checkpoint")))
               (_check-next (unless (hash-key? req "next_checkpoint")
                              (error "workspace-create-crl-relay-link requires next_checkpoint")))
               (prev-cp (decode-json-crl-checkpoint-anchor (hash-ref req "prev_checkpoint")))
               (next-cp (decode-json-crl-checkpoint-anchor (hash-ref req "next_checkpoint")))
               (atts ((.ref self 'decode-array)
                      req "relay_attestations" decode-json-crl-issuer-attestation))
               (link (create-crl-checkpoint-relay-link link-id prev-cp next-cp atts))
               (jtbl (object->json-table link)))
          (hash-put! jtbl "ok" #t)
          (hash-put! jtbl "command" (.ref self 'command-name))
          (hash-put! jtbl "offline_zero_wal" #t)
          (values link jtbl (encode-host-json jtbl))))
      dispatch:
      (lambda (req _session-cache)
        (let-values (((_res jtbl _jstr)
                      ((.ref self 'handle) "" "" #f req #f)))
          jtbl))))

(def (%decode-relay-common-request self req cmd-name)
  (unless (hash-table? req)
    (error (string-append cmd-name " request must be a JSON object") req))
  (unless (hash-key? req "relay_policy")
    (error (string-append cmd-name " requires JSON object field: relay_policy")))
  (unless (hash-key? req "trust_anchor_checkpoint")
    (error (string-append cmd-name " requires JSON object field: trust_anchor_checkpoint")))
  (values (decode-json-crl-relay-policy (hash-ref req "relay_policy"))
          ((.ref self 'decode-array)
           req "issuer_key_epochs" decode-json-crl-issuer-key-epoch-entry)
          (decode-json-crl-checkpoint-anchor (hash-ref req "trust_anchor_checkpoint"))
          ((.ref self 'decode-array)
           req "trust_anchor_attestations" decode-json-crl-issuer-attestation)
          ((.ref self 'decode-array)
           req "relay_links" decode-json-crl-checkpoint-relay-link)
          ((.ref self 'decode-array)
           req "suffix_chain" decode-json-crl-snapshot-entry)
          ((.ref self 'decode-array)
           req "head_issuer_attestations" decode-json-crl-issuer-attestation)))

(def WorkspaceVerifyAuditCertificateCheckpointRelayRpc.
  (.o (:: self OrgWorkspaceReadOnlyRpcHandler.)
      command-name: "workspace-verify-audit-certificate-checkpoint-relay"
      handle:
      (lambda (_workspace-root _entry-path _journal req _session-cache)
        (let-values (((rp keys anchor-cp anchor-atts links suffix head-atts)
                      (%decode-relay-common-request self req (.ref self 'command-name))))
          (unless (hash-key? req "certificate")
            (error "workspace-verify-audit-certificate-checkpoint-relay requires JSON object field: certificate"))
          (let* ((cert (decode-json-audit-quorum-certificate (hash-ref req "certificate")))
                 (rep (verify-audit-certificate-with-checkpoint-relay
                       rp keys anchor-cp anchor-atts links suffix head-atts cert))
                 (jtbl (object->json-table rep)))
            (hash-put! jtbl "ok" #t)
            (hash-put! jtbl "command" (.ref self 'command-name))
            (hash-put! jtbl "offline_zero_wal" #t)
            (values rep jtbl (encode-host-json jtbl)))))
      dispatch:
      (lambda (req _session-cache)
        (let-values (((_res jtbl _jstr)
                      ((.ref self 'handle) "" "" #f req #f)))
          jtbl))))

(def WorkspaceEvaluateFederatedPortfolioCheckpointRelayRpc.
  (.o (:: self OrgWorkspaceReadOnlyRpcHandler.)
      command-name: "workspace-evaluate-federated-portfolio-checkpoint-relay"
      handle:
      (lambda (_workspace-root _entry-path _journal req _session-cache)
        (let-values (((rp keys anchor-cp anchor-atts links suffix head-atts)
                      (%decode-relay-common-request self req (.ref self 'command-name))))
          (let* ((certs ((.ref self 'decode-array)
                         req "certificates" decode-json-audit-quorum-certificate))
                 (port (evaluate-federated-portfolio-with-checkpoint-relay
                        rp keys anchor-cp anchor-atts links suffix head-atts certs))
                 (jtbl (object->json-table port)))
            (hash-put! jtbl "ok" #t)
            (hash-put! jtbl "command" (.ref self 'command-name))
            (hash-put! jtbl "offline_zero_wal" #t)
            (values port jtbl (encode-host-json jtbl)))))
      dispatch:
      (lambda (req _session-cache)
        (let-values (((_res jtbl _jstr)
                      ((.ref self 'handle) "" "" #f req #f)))
          jtbl))))

(def (workspace-create-crl-relay-link-from-json req)
  ((.ref WorkspaceCreateCrlRelayLinkRpc. 'handle) "" "" #f req #f))

(def (workspace-verify-audit-certificate-checkpoint-relay-from-json req)
  ((.ref WorkspaceVerifyAuditCertificateCheckpointRelayRpc. 'handle) "" "" #f req #f))

(def (workspace-evaluate-federated-portfolio-checkpoint-relay-from-json req)
  ((.ref WorkspaceEvaluateFederatedPortfolioCheckpointRelayRpc. 'handle) "" "" #f req #f))
