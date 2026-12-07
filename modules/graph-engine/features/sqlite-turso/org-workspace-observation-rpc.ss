;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Canonical Core `json-proto` Wire Bridge & Durable SQLite WAL RPC Handlers
;;; for Read-Discriminator Observation Ingestion & Monotone Bitemporal Evidence
;;; Re-Sealing (`org-workspace-observation-rpc.ss`, Lean 4 Slice 80).
;;;
;;; Single canonical owner of `decode-json-proto-into` (snake_case -> kebab-case
;;; POO incremental composition onto Core `json-proto-datum`) and shared
;;; fail-closed `json-opt-*` extractors, reused by `org-workspace-json-codec.ss`
;;; with zero duplication and strict acyclic layering.

(import (only-in :clan/poo/object .o .+ .ref)
        (only-in :clan/poo/type Record String Bool validate)
        (only-in :std/string/misc string-trim)
        (only-in :tao3k/yuanxu/modules/json-schema/json-proto json-proto-datum)
        (only-in :tao3k/agentic-ai-lab/modules/evidence-assessment/hypothesis-governance-base
                 FalseOnly NonEmptyString NonNegInt make-enum-type)
        (only-in :tao3k/agentic-ai-lab/modules/evidence-assessment/hypothesis-journal-projection
                 +default-hypothesis-bitemporal-clock-domain+
                 make-evidence-bitemporal-seal)
        (only-in :tao3k/agentic-ai-lab/modules/evidence-assessment/hypothesis-observation-reseal
                 +observation-proposer-roles+
                 make-discriminator-observation
                 make-evidence-reseal)
        "org-workspace-journal.ss"
        "org-workspace-session-ops.ss")

(export json-opt-string-trim
        json-opt-nonneg-int
        json-opt-bool
        json-opt-string-list
        decode-json-proto-into
        DiscriminatorObservationWireContract
        EvidenceResealWireContract
        EvidenceBitemporalSealWireContract
        decode-json-observation-proposer-role
        decode-json-discriminator-observation
        decode-json-evidence-reseal
        decode-json-seal-entry
        observation-record-receipt->json-table
        evidence-reseal-receipt->json-table
        workspace-record-observation-from-json
        workspace-reseal-evidence-from-json)

;;; ---------------------------------------------------------------------------
;;; 1. Shared Fail-Closed JSON Field Extractors & Core `json-proto` Wire Bridge
;;; ---------------------------------------------------------------------------

(def (json-opt-string-trim tbl key default) => :string
  (using ((tbl :~ hash-table?) (key : :string) (default : :string))
    (if (not (hash-key? tbl key))
      default
      (let ((v (hash-get tbl key)))
        (cond
         ((or (not v) (eq? v (void))) default)
         ((string? v) (string-trim v))
         (else (error (string-append "Expected string field: " key) v)))))))

(def (json-opt-nonneg-int tbl key default) => :fixnum
  (using ((tbl :~ hash-table?) (key : :string) (default : :fixnum))
    (if (not (hash-key? tbl key))
      default
      (let ((v (hash-get tbl key)))
        (cond
         ((or (not v) (eq? v (void))) default)
         ((and (exact-integer? v) (fixnum? v) (fx>= v 0)) (fx+ v 0))
         (else (error (string-append "Expected non-negative integer field: " key) v)))))))

(def (json-opt-bool tbl key default) => :boolean
  (using ((tbl :~ hash-table?) (key : :string) (default : :boolean))
    (if (not (hash-key? tbl key))
      default
      (let ((v (hash-get tbl key)))
        (cond
         ((eq? v (void)) default)
         ((boolean? v) v)
         (else (error (string-append "Expected boolean field: " key) v)))))))

(def (json-opt-string-list tbl key) => :list
  (using ((tbl :~ hash-table?) (key : :string))
    (if (not (hash-key? tbl key))
      '()
      (let ((v (hash-get tbl key)))
        (cond
         ((or (not v) (eq? v (void))) '())
         ((list? v)
          (map (lambda (x)
                 (unless (and (string? x) (not (string-empty? (string-trim x))))
                   (error (string-append "Expected non-empty string element in " key) x))
                 (string-trim x))
               v))
         (else (error (string-append "Expected JSON string array field: " key) v)))))))

(def +transport-wrapper-keys+
  '("ok" "command" "query_valid_time" "query_knowledge_time"
    "query_clock_domain" "zone1_prefix_digest"))

(def (%snake->kebab (s : :string)) => :string
  (let* ((n (string-length s))
         (out (make-string n)))
    (let loop ((i 0))
      (if (fx< i n)
        (let ((ch (string-ref s i)))
          (string-set! out i (if (char=? ch #\_) #\- ch))
          (loop (fx+ i 1)))
        out))))

(def (%normalize-wire-hash tbl (key-aliases : :list) (strip-transport? : :boolean)
                           (strip-keys : :list))
  (unless (hash-table? tbl)
    (error "Expected JSON object hash-table for json-proto decoding" tbl))
  (let ((out (make-hash-table)))
    (hash-for-each
     (lambda (k v)
       (unless (or (and strip-transport? (member k +transport-wrapper-keys+))
                   (member k strip-keys))
         (let* ((alias (assoc k key-aliases))
                (target (if alias (cdr alias) (%snake->kebab k))))
           (when (not (eq? v (void)))
             (hash-put! out target (if (string? v) (string-trim v) v))))))
     tbl)
    out))

(def (decode-json-proto-into
      contract base-proto raw-tbl
      source: (source "<wire-json>")
      key-aliases: (key-aliases '())
      strip-transport?: (strip-transport? #f)
      strip-keys: (strip-keys '()))
  (let* ((norm (%normalize-wire-hash raw-tbl key-aliases strip-transport? strip-keys))
         (layer (json-proto-datum contract norm source: source)))
    (validate contract (.+ base-proto layer))))

;;; ---------------------------------------------------------------------------
;;; 2. Core `json-proto` Contracts for Observation, Evidence Re-Seal & Seal
;;; ---------------------------------------------------------------------------

(def ObsProposerRoleType (make-enum-type +observation-proposer-roles+))
(def ObsBranchKindType (make-enum-type '(read-discriminator destructive-remediation)))

(def (decode-json-observation-proposer-role raw) => :symbol
  (let ((sym (and (string? raw) (string->symbol raw))))
    (unless (and sym (memq sym +observation-proposer-roles+))
      (error "Unknown observation proposer_role" raw))
    sym))

(def DiscriminatorObservationWireContract
  (Record observation-id: (list NonEmptyString)
          branch-id: (list NonEmptyString)
          evidence-id: (list NonEmptyString)
          observed-value: (list NonEmptyString)
          branch-kind: (list ObsBranchKindType optional: #t default: 'read-discriminator)
          proposer-role: (list ObsProposerRoleType optional: #t default: 'observed-fact)
          observed-valid-time: (list NonNegInt optional: #t default: 0)
          observed-knowledge-time: (list NonNegInt optional: #t default: 0)
          clock-domain: (list NonEmptyString optional: #t
                              default: +default-hypothesis-bitemporal-clock-domain+)
          requested-strong-witness: (list Bool optional: #t default: #t)
          evidence-authenticated: (list FalseOnly optional: #t default: #f)
          attribution-established: (list FalseOnly optional: #t default: #f)
          tool-execution-granted: (list FalseOnly optional: #t default: #f)
          action-authorized: (list FalseOnly optional: #t default: #f)))

(def (decode-json-discriminator-observation tbl strip-keys: (strip-keys '()))
  (let ((rec (decode-json-proto-into
              DiscriminatorObservationWireContract
              (.o branch-kind: 'read-discriminator
                  proposer-role: 'observed-fact
                  observed-valid-time: 0
                  observed-knowledge-time: 0
                  clock-domain: +default-hypothesis-bitemporal-clock-domain+
                  requested-strong-witness: #t)
              tbl source: "discriminator-observation" strip-keys: strip-keys)))
    (make-discriminator-observation
     (.ref rec 'observation-id)
     (.ref rec 'branch-id)
     (.ref rec 'evidence-id)
     (.ref rec 'observed-value)
     branch-kind: (.ref rec 'branch-kind)
     proposer-role: (.ref rec 'proposer-role)
     observed-valid-time: (.ref rec 'observed-valid-time)
     observed-knowledge-time: (.ref rec 'observed-knowledge-time)
     clock-domain: (.ref rec 'clock-domain)
     requested-strong-witness?: (.ref rec 'requested-strong-witness))))

(def EvidenceResealWireContract
  (Record reseal-id: (list NonEmptyString)
          evidence-id: (list NonEmptyString)
          subject-identity: (list String optional: #t default: "")
          resealed-valid-time: (list NonNegInt optional: #t default: 0)
          resealed-knowledge-time: (list NonNegInt optional: #t default: 0)
          clock-domain: (list NonEmptyString optional: #t
                              default: +default-hypothesis-bitemporal-clock-domain+)
          proposer-role: (list ObsProposerRoleType optional: #t default: 'observed-fact)
          observation-ref: (list String optional: #t default: "")
          evidence-authenticated: (list FalseOnly optional: #t default: #f)
          action-authorized: (list FalseOnly optional: #t default: #f)))

(def (decode-json-evidence-reseal tbl strip-keys: (strip-keys '()))
  (let* ((rec (decode-json-proto-into
               EvidenceResealWireContract
               (.o subject-identity: ""
                   resealed-valid-time: 0
                   resealed-knowledge-time: 0
                   clock-domain: +default-hypothesis-bitemporal-clock-domain+
                   proposer-role: 'observed-fact
                   observation-ref: "")
               tbl source: "evidence-reseal" strip-keys: strip-keys))
         (eid (.ref rec 'evidence-id))
         (subj (.ref rec 'subject-identity)))
    (make-evidence-reseal
     (.ref rec 'reseal-id)
     eid
     subject-identity: (if (string-empty? subj) eid subj)
     resealed-valid-time: (.ref rec 'resealed-valid-time)
     resealed-knowledge-time: (.ref rec 'resealed-knowledge-time)
     clock-domain: (.ref rec 'clock-domain)
     proposer-role: (.ref rec 'proposer-role)
     observation-ref: (.ref rec 'observation-ref))))

(def EvidenceBitemporalSealWireContract
  (Record evidence-id: (list NonEmptyString)
          subject-identity: (list String optional: #t default: "")
          sealed-valid-time: (list NonNegInt optional: #t default: 0)
          sealed-knowledge-time: (list NonNegInt optional: #t default: 0)
          clock-domain: (list NonEmptyString optional: #t
                              default: +default-hypothesis-bitemporal-clock-domain+)))

(def (decode-json-seal-entry tbl)
  (let* ((rec (decode-json-proto-into
               EvidenceBitemporalSealWireContract
               (.o subject-identity: ""
                   sealed-valid-time: 0
                   sealed-knowledge-time: 0
                   clock-domain: +default-hypothesis-bitemporal-clock-domain+)
               tbl source: "base-evidence-seal"))
         (eid (.ref rec 'evidence-id))
         (subj (.ref rec 'subject-identity)))
    (make-evidence-bitemporal-seal
     eid
     subject-identity: (if (string-empty? subj) eid subj)
     sealed-valid-time: (.ref rec 'sealed-valid-time)
     sealed-knowledge-time: (.ref rec 'sealed-knowledge-time)
     clock-domain: (.ref rec 'clock-domain))))

;;; ---------------------------------------------------------------------------
;;; 3. Durable SQLite WAL RPC Handlers (Fail-Closed Unknown-Key Validation)
;;; ---------------------------------------------------------------------------

(def +observation-rpc-envelope-keys+
  '("id" "command" "workspace_root" "entry_path" "journal_db" "query_clock_domain"))

(def +reseal-rpc-envelope-keys+
  '("id" "command" "workspace_root" "entry_path" "journal_db" "base_evidence_seals"))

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
  (let* ((obs (decode-json-discriminator-observation
               req strip-keys: +observation-rpc-envelope-keys+))
         (qdom-raw (json-opt-string-trim req "query_clock_domain" ""))
         (qdom (if (string-empty? qdom-raw) #f qdom-raw))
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
  (let* ((rs (decode-json-evidence-reseal
              req strip-keys: +reseal-rpc-envelope-keys+))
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
