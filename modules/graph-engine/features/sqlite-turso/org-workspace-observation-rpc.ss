;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Fail-Closed JSON Wire Decoders & Durable SQLite WAL RPC Handlers for
;;; Read-Discriminator Observation Ingestion & Monotone Bitemporal Evidence
;;; Re-Sealing (`org-workspace-observation-rpc.ss`, Lean 4 Slice 80).

(import (only-in :clan/poo/object .ref)
        (only-in :std/string/misc string-trim)
        (only-in :tao3k/agentic-ai-lab/modules/evidence-assessment/hypothesis-journal-projection
                 +default-hypothesis-bitemporal-clock-domain+
                 make-evidence-bitemporal-seal)
        (only-in :tao3k/agentic-ai-lab/modules/evidence-assessment/hypothesis-observation-reseal
                 make-discriminator-observation
                 make-evidence-reseal)
        "org-workspace-journal.ss"
        "org-workspace-session-ops.ss")

(export decode-json-observation-proposer-role
        decode-json-discriminator-observation
        decode-json-evidence-reseal
        observation-record-receipt->json-table
        evidence-reseal-receipt->json-table
        workspace-record-observation-from-json
        workspace-reseal-evidence-from-json)

(def (req-nonempty-string tbl key) => :string
  (using ((tbl :~ hash-table?) (key : :string))
    (let ((v (hash-get tbl key)))
      (unless (and (string? v) (not (string-empty? (string-trim v))))
        (error (string-append "Missing or empty string field: " key) v))
      (string-trim v))))

(def (opt-string tbl key default) => :string
  (using ((tbl :~ hash-table?) (key : :string) (default : :string))
    (if (not (hash-key? tbl key))
      default
      (let ((v (hash-get tbl key)))
        (cond
         ((or (not v) (eq? v (void))) default)
         ((string? v) v)
         (else (error (string-append "Expected string field: " key) v)))))))

(def (opt-nonneg-fixnum tbl key default) => :fixnum
  (using ((tbl :~ hash-table?) (key : :string) (default : :fixnum))
    (if (not (hash-key? tbl key))
      default
      (let ((v (hash-get tbl key)))
        (cond
         ((or (not v) (eq? v (void))) default)
         ((and (exact-integer? v) (fixnum? v) (fx>= v 0)) (fx+ v 0))
         (else (error (string-append "Expected non-negative integer field: " key) v)))))))

(def (opt-bool tbl key default) => :boolean
  (using ((tbl :~ hash-table?) (key : :string) (default : :boolean))
    (if (not (hash-key? tbl key))
      default
      (let ((v (hash-get tbl key)))
        (cond
         ((boolean? v) v)
         ((eq? v (void)) default)
         (else (error (string-append "Expected boolean field: " key) v)))))))

(def (decode-json-branch-kind-strict raw) => :symbol
  (cond
   ((equal? raw "read-discriminator") 'read-discriminator)
   ((equal? raw "destructive-remediation") 'destructive-remediation)
   (else (error "Unknown branch_kind" raw))))

(def (decode-json-observation-proposer-role raw) => :symbol
  (cond
   ((equal? raw "model-proposal") 'model-proposal)
   ((equal? raw "operator-draft") 'operator-draft)
   ((equal? raw "observed-fact") 'observed-fact)
   ((equal? raw "signed-attestation") 'signed-attestation)
   (else (error "Unknown observation proposer_role" raw))))

(def (decode-json-discriminator-observation tbl)
  (unless (hash-table? tbl)
    (error "Discriminator observation entry must be a JSON object" tbl))
  (let* ((oid (req-nonempty-string tbl "observation_id"))
         (bid (req-nonempty-string tbl "branch_id"))
         (eid (req-nonempty-string tbl "evidence_id"))
         (oval (req-nonempty-string tbl "observed_value"))
         (bkind (decode-json-branch-kind-strict
                 (opt-string tbl "branch_kind" "read-discriminator")))
         (role (decode-json-observation-proposer-role
                (opt-string tbl "proposer_role" "observed-fact")))
         (vt (opt-nonneg-fixnum tbl "observed_valid_time" 0))
         (kt (opt-nonneg-fixnum tbl "observed_knowledge_time" 0))
         (dom (opt-string tbl "clock_domain" +default-hypothesis-bitemporal-clock-domain+))
         (strong? (opt-bool tbl "requested_strong_witness" #t)))
    (make-discriminator-observation
     oid bid eid oval
     branch-kind: bkind
     proposer-role: role
     observed-valid-time: vt
     observed-knowledge-time: kt
     clock-domain: dom
     requested-strong-witness?: strong?)))

(def (decode-json-evidence-reseal tbl)
  (unless (hash-table? tbl)
    (error "Evidence re-seal entry must be a JSON object" tbl))
  (let* ((rid (req-nonempty-string tbl "reseal_id"))
         (eid (req-nonempty-string tbl "evidence_id"))
         (subj-raw (opt-string tbl "subject_identity" ""))
         (subj (if (string-empty? (string-trim subj-raw)) eid (string-trim subj-raw)))
         (vt (opt-nonneg-fixnum tbl "resealed_valid_time" 0))
         (kt (opt-nonneg-fixnum tbl "resealed_knowledge_time" 0))
         (dom (opt-string tbl "clock_domain" +default-hypothesis-bitemporal-clock-domain+))
         (role (decode-json-observation-proposer-role
                (opt-string tbl "proposer_role" "observed-fact")))
         (obs-ref (opt-string tbl "observation_ref" "")))
    (make-evidence-reseal
     rid eid
     subject-identity: subj
     resealed-valid-time: vt
     resealed-knowledge-time: kt
     clock-domain: dom
     proposer-role: role
     observation-ref: obs-ref)))

(def (decode-json-seal-entry tbl)
  (unless (hash-table? tbl)
    (error "base_evidence_seals entry must be a JSON object" tbl))
  (let* ((eid (req-nonempty-string tbl "evidence_id"))
         (subj-raw (opt-string tbl "subject_identity" ""))
         (subj (if (string-empty? (string-trim subj-raw)) eid (string-trim subj-raw)))
         (vt (opt-nonneg-fixnum tbl "sealed_valid_time" 0))
         (kt (opt-nonneg-fixnum tbl "sealed_knowledge_time" 0))
         (dom (opt-string tbl "clock_domain" +default-hypothesis-bitemporal-clock-domain+)))
    (make-evidence-bitemporal-seal
     eid
     subject-identity: subj
     sealed-valid-time: vt
     sealed-knowledge-time: kt
     clock-domain: dom)))

(def (observation-record-receipt->json-table rec)
  (list->hash-table
   (list (cons "ok" #t)
         (cons "command" "workspace-record-observation")
         (cons "recorded" (.ref rec 'recorded?))
         (cons "changed" (.ref rec 'changed?))
         (cons "observation_id" (.ref rec 'observation-id))
         (cons "branch_id" (.ref rec 'branch-id))
         (cons "evidence_id" (.ref rec 'evidence-id))
         (cons "observed_value" (.ref rec 'observed-value))
         (cons "proposer_role" (symbol->string (.ref rec 'proposer-role)))
         (cons "strong_witness" (.ref rec 'strong-witness?))
         (cons "observed_valid_time" (.ref rec 'observed-valid-time))
         (cons "observed_knowledge_time" (.ref rec 'observed-knowledge-time))
         (cons "clock_domain" (.ref rec 'clock-domain))
         (cons "total_observations" (.ref rec 'total-observations))
         (cons "causal_event_id" (.ref rec 'causal-event-id))
         (cons "digest" (.ref rec 'digest))
         (cons "evidence_authenticated" #f)
         (cons "attribution_established" #f)
         (cons "tool_execution_granted" #f)
         (cons "action_authorized" #f)
         (cons "runtime_executed" #f))))

(def (evidence-reseal-receipt->json-table rec)
  (list->hash-table
   (list (cons "ok" #t)
         (cons "command" "workspace-reseal-evidence")
         (cons "recorded" (.ref rec 'recorded?))
         (cons "changed" (.ref rec 'changed?))
         (cons "reseal_id" (.ref rec 'reseal-id))
         (cons "evidence_id" (.ref rec 'evidence-id))
         (cons "subject_identity" (.ref rec 'subject-identity))
         (cons "resealed_valid_time" (.ref rec 'resealed-valid-time))
         (cons "resealed_knowledge_time" (.ref rec 'resealed-knowledge-time))
         (cons "clock_domain" (.ref rec 'clock-domain))
         (cons "proposer_role" (symbol->string (.ref rec 'proposer-role)))
         (cons "observation_ref" (.ref rec 'observation-ref))
         (cons "total_reseals" (.ref rec 'total-reseals))
         (cons "causal_event_id" (.ref rec 'causal-event-id))
         (cons "digest" (.ref rec 'digest))
         (cons "evidence_authenticated" #f)
         (cons "attribution_established" #f)
         (cons "tool_execution_granted" #f)
         (cons "action_authorized" #f)
         (cons "runtime_executed" #f))))

(def (workspace-record-observation-from-json journal entry-path req)
  (unless (hash-table? req)
    (error "workspace-record-observation request must be a JSON object" req))
  (let* ((obs (decode-json-discriminator-observation req))
         (qdom-raw (opt-string req "query_clock_domain" ""))
         (qdom (if (string-empty? (string-trim qdom-raw)) #f (string-trim qdom-raw)))
         (rec (append-journal-entry-observation!
               journal entry-path
               (.ref obs 'observation-id)
               (.ref obs 'branch-id)
               (.ref obs 'evidence-id)
               (.ref obs 'observed-value)
               branch-kind: (.ref obs 'branch-kind)
               proposer-role: (.ref obs 'proposer-role)
               observed-valid-time: (.ref obs 'observed-valid-time)
               observed-knowledge-time: (.ref obs 'observed-knowledge-time)
               clock-domain: (.ref obs 'clock-domain)
               requested-strong-witness?: (.ref obs 'requested-strong-witness?)
               query-clock-domain: qdom))
         (rtbl (observation-record-receipt->json-table rec))
         (rstr (encode-host-json rtbl)))
    (values rec rtbl rstr)))

(def (workspace-reseal-evidence-from-json journal entry-path req)
  (unless (hash-table? req)
    (error "workspace-reseal-evidence request must be a JSON object" req))
  (let* ((rs (decode-json-evidence-reseal req))
         (raw-base (if (hash-key? req "base_evidence_seals")
                     (hash-ref req "base_evidence_seals")
                     '()))
         (_ (unless (list? raw-base)
              (error "base_evidence_seals must be a JSON array" raw-base)))
         (base-seals (map decode-json-seal-entry raw-base))
         (rec (append-journal-entry-evidence-reseal!
               journal entry-path
               (.ref rs 'reseal-id)
               (.ref rs 'evidence-id)
               subject-identity: (.ref rs 'subject-identity)
               resealed-valid-time: (.ref rs 'resealed-valid-time)
               resealed-knowledge-time: (.ref rs 'resealed-knowledge-time)
               clock-domain: (.ref rs 'clock-domain)
               proposer-role: (.ref rs 'proposer-role)
               observation-ref: (.ref rs 'observation-ref)
               base-evidence-seals: base-seals))
         (rtbl (evidence-reseal-receipt->json-table rec))
         (rstr (encode-host-json rtbl)))
    (values rec rtbl rstr)))
