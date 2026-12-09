;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Fail-Closed Core `json-proto` Wire Decoders & Serializer for ASCENT
;;; Evidence-Chain Monotonic No-Backtracking Frontier
;;; (`org-workspace-evidence-rpc.ss`, Lean 4 Slice 76 / Stage 17).
;;;
;;; Boundary:
;;;   - Pure JSON <-> POO projection over `evidence-chain-frontier.ss` using
;;;     canonical Core `json-proto` (`decode-json-proto-into` from
;;;     `org-workspace-observation-rpc.ss`) and true POO incremental policy
;;;     overlay (`(.+ base layer)`).
;;;   - Strict fail-closed decoding: unknown strengths, directions, presets,
;;;     unknown wire keys, or invalid field types raise structured RFC 6901
;;;     errors instead of defaulting.
;;;   - Always emits `action_authorized: false` and `runtime_executed: false`.

(import (only-in :clan/poo/object .o .ref .slot?)
        (only-in :clan/poo/type Record Type. String Bool)
        (only-in :tao3k/agentic-ai-lab/modules/evidence-assessment/hypothesis-governance-base
                 NonEmptyString NonNegInt make-enum-type)
        (only-in :tao3k/agentic-ai-lab/modules/evidence-assessment/evidence-chain-frontier
                 DefaultEvidenceChainFrontierPolicy
                 StrictCodingReviewFrontierPolicy
                 make-evidence-chain-entry
                 make-evidence-chain-subject-state
                 evidence-chain-frontier-policy?
                 evidence-chain-frontier-result?
                 reconcile-evidence-chain-frontier)
        "org-workspace-observation-rpc.ss"
        "org-workspace-session-ops.ss")

(export EvidenceChainEntryWireContract
        EvidenceSubjectStateWireContract
        EvidenceFrontierPolicyWireContract
        decode-json-evidence-chain-entry
        decode-json-evidence-subject-state
        decode-json-evidence-frontier-policy
        evidence-chain-frontier-result->json-table
        evidence-chain-frontier-result->json-string
        reconcile-evidence-frontier-from-json)

;;; ---------------------------------------------------------------------------
;;; 1. Declarative Core `json-proto` Wire Contracts (Zero Hand-Rolled Decoders)
;;; ---------------------------------------------------------------------------

(def SignedInt
  (.o (:: self Type.)
      .element?: (lambda (x) (and (exact-integer? x) (fixnum? x)))
      .<-json: (lambda (x)
                 (unless (and (exact-integer? x) (fixnum? x))
                   (error "Expected integer JSON value" x))
                 (fx+ x 0))))

(def PositiveInt
  (.o (:: self NonNegInt)
      .element?: (lambda (x) (and (exact-integer? x) (> x 0)))))

(def ExitGatePctInt
  (.o (:: self NonNegInt)
      .element?: (lambda (x) (and (exact-integer? x) (>= x 1) (<= x 100)))))

(def EvidenceStrengthWireType
  (make-enum-type '(weak-prose strong-executable strong-formal strong-dual)))

(def EvidenceDirectionWireType
  (make-enum-type '(verified confirmed-defect wrong-direction-refuted)))

(def EvidenceChainEntryWireContract
  (Record
   entry-id: [NonEmptyString]
   subject: [NonEmptyString]
   recorded-digest: [String optional: #t]
   status: [NonEmptyString optional: #t]
   source-kind: [NonEmptyString optional: #t]
   direction: [EvidenceDirectionWireType optional: #t]
   evidence-strength: [EvidenceStrengthWireType optional: #t]
   evidence-kind: [NonEmptyString optional: #t]
   witness-digest: [String optional: #t]
   loc-weight: [PositiveInt optional: #t]
   valid-time: [SignedInt optional: #t]
   knowledge-time: [SignedInt optional: #t]))

(def EvidenceChainEntryWireDefaults.
  (.o recorded-digest: ""
      status: "verified"
      source-kind: "evidence-record"
      evidence-strength: 'strong-executable
      evidence-kind: "certified-dossier"
      witness-digest: ""
      loc-weight: 1
      valid-time: 1
      knowledge-time: 1))

(def EvidenceSubjectStateWireContract
  (Record
   subject: [NonEmptyString]
   current-digest: [String optional: #t]
   dirty: [Bool optional: #t]
   loc-weight: [PositiveInt optional: #t]))

(def EvidenceSubjectStateWireDefaults.
  (.o current-digest: ""
      dirty: #f
      loc-weight: 1))

(def EvidenceFrontierPolicyWireContract
  (Record
   skip-covered-unchanged?: [Bool optional: #t]
   reopen-on-digest-change?: [Bool optional: #t]
   reopen-on-dirty?: [Bool optional: #t]
   propagate-bitemporal-mutations?: [Bool optional: #t]
   forbid-backtracking?: [Bool optional: #t]
   require-strong-refutation-evidence?: [Bool optional: #t]
   require-strong-evidence-for-all?: [Bool optional: #t]
   exit-gate-target-pct: [ExitGatePctInt optional: #t]))

(def +policy-wire-key-aliases+
  '(("skip_covered_unchanged" . "skip-covered-unchanged?")
    ("reopen_on_digest_change" . "reopen-on-digest-change?")
    ("reopen_on_dirty" . "reopen-on-dirty?")
    ("propagate_bitemporal_mutations" . "propagate-bitemporal-mutations?")
    ("forbid_backtracking" . "forbid-backtracking?")
    ("require_strong_refutation_evidence" . "require-strong-refutation-evidence?")
    ("require_strong_evidence_for_all" . "require-strong-evidence-for-all?")))

(def (decode-json-evidence-chain-entry obj)
  (let ((w (decode-json-proto-into
            EvidenceChainEntryWireContract EvidenceChainEntryWireDefaults. obj
            source: "evidence_chain_entry")))
    (make-evidence-chain-entry
     (.ref w 'entry-id)
     (.ref w 'subject)
     (.ref w 'recorded-digest)
     status: (string->symbol (.ref w 'status))
     source-kind: (string->symbol (.ref w 'source-kind))
     direction: (if (.slot? w 'direction) (.ref w 'direction) #f)
     evidence-strength: (.ref w 'evidence-strength)
     evidence-kind: (string->symbol (.ref w 'evidence-kind))
     witness-digest: (.ref w 'witness-digest)
     loc-weight: (.ref w 'loc-weight)
     valid-time: (.ref w 'valid-time)
     knowledge-time: (.ref w 'knowledge-time))))

(def (decode-json-evidence-subject-state obj)
  (let ((w (decode-json-proto-into
            EvidenceSubjectStateWireContract EvidenceSubjectStateWireDefaults. obj
            source: "evidence_subject_state")))
    (make-evidence-chain-subject-state
     (.ref w 'subject)
     (.ref w 'current-digest)
     dirty?: (.ref w 'dirty)
     loc-weight: (.ref w 'loc-weight))))

(def (policy-preset<-string name)
  (cond
   ((equal? name "default") DefaultEvidenceChainFrontierPolicy)
   ((equal? name "strict-coding-review") StrictCodingReviewFrontierPolicy)
   (else (error "Unknown evidence-frontier policy preset" name))))

(def (decode-json-evidence-frontier-policy raw)
  (cond
   ((or (not raw) (eq? raw (void))) DefaultEvidenceChainFrontierPolicy)
   ((string? raw) (policy-preset<-string raw))
   ((hash-table? raw)
    (let* ((base
            (if (hash-key? raw "preset")
              (let ((p (hash-get raw "preset")))
                (unless (string? p)
                  (error "Invalid evidence-frontier policy preset" p))
                (policy-preset<-string p))
              DefaultEvidenceChainFrontierPolicy))
           (pol (decode-json-proto-into
                 EvidenceFrontierPolicyWireContract base raw
                 source: "evidence_frontier_policy"
                 key-aliases: +policy-wire-key-aliases+
                 strip-keys: '("preset"))))
      (unless (evidence-chain-frontier-policy? pol)
        (error "Invalid EvidenceChainFrontierPolicy" pol))
      pol))
   (else (error "Invalid evidence-frontier policy field" raw))))

;;; ---------------------------------------------------------------------------
;;; 2. Result Serialization & RPC Entry Point
;;; ---------------------------------------------------------------------------

(def (sym->str x) => :string
  (cond ((symbol? x) (symbol->string x))
        ((string? x) (using (x : :string) x))
        (else "")))

(def (evidence-chain-frontier-result->json-table res)
  (unless (evidence-chain-frontier-result? res)
    (error "expected EvidenceChainFrontierResult" res))
  (let ((counts (.ref res 'ascent-derived-counts))
        (cone (.ref res 'bitemporal-cone-receipt))
        (prog (.ref res 'progress-review)))
    (list->hash-table
     (list
      (cons "ok" #t)
      (cons "kind" (sym->str (.ref res 'kind)))
      (cons "action_authorized" #f)
      (cons "runtime_executed" #f)
      (cons "cut" (.ref res 'cut))
      (cons "evidence_chain_digest" (.ref res 'evidence-chain-digest))
      (cons "bitemporal_cone_digest" (.ref cone 'semantic-digest))
      (cons "bitemporal_cone_dirty" (.ref res 'bitemporal-cone-dirty?))
      (cons "covered_unchanged"
            (map (lambda (r)
                   (list->hash-table
                    (list (cons "entry_id" (list-ref r 0))
                          (cons "subject" (list-ref r 1))
                          (cons "status" (sym->str (list-ref r 2)))
                          (cons "source_kind" (sym->str (list-ref r 3)))
                          (cons "direction" (sym->str (list-ref r 4)))
                          (cons "evidence_kind" (sym->str (list-ref r 5)))
                          (cons "witness_digest" (list-ref r 6)))))
                 (.ref res 'covered-unchanged)))
      (cons "wrong_direction_sealed"
            (map (lambda (r)
                   (list->hash-table
                    (list (cons "entry_id" (list-ref r 0))
                          (cons "subject" (list-ref r 1))
                          (cons "evidence_kind" (sym->str (list-ref r 2)))
                          (cons "witness_digest" (list-ref r 3)))))
                 (.ref res 'wrong-direction-sealed)))
      (cons "weak_evidence_rejected"
            (map (lambda (r)
                   (list->hash-table
                    (list (cons "entry_id" (list-ref r 0))
                          (cons "subject" (list-ref r 1))
                          (cons "reason" (sym->str (list-ref r 2)))
                          (cons "direction" (sym->str (list-ref r 3))))))
                 (.ref res 'weak-evidence-rejected)))
      (cons "backtrack_violations"
            (map (lambda (r)
                   (list->hash-table
                    (list (cons "subject" (list-ref r 0))
                          (cons "entry_id" (list-ref r 1))
                          (cons "direction" (sym->str (list-ref r 2)))
                          (cons "witness_digest" (list-ref r 3)))))
                 (.ref res 'backtrack-violations)))
      (cons "stale_reverify"
            (map (lambda (r)
                   (list->hash-table
                    (list (cons "entry_id" (list-ref r 0))
                          (cons "subject" (list-ref r 1))
                          (cons "reason" (sym->str (list-ref r 2)))
                          (cons "status" (sym->str (list-ref r 3)))
                          (cons "source_kind" (sym->str (list-ref r 4))))))
                 (.ref res 'stale-reverify)))
      (cons "unexplored_frontier" (.ref res 'unexplored-frontier))
      (cons "bitemporal_mutation_subjects" (.ref res 'bitemporal-mutation-subjects))
      (cons "progress_review"
            (list->hash-table
             (list (cons "total_scope_subjects" (.ref prog 'total-scope-subjects))
                   (cons "covered_scope_subjects" (.ref prog 'covered-scope-subjects))
                   (cons "sealed_confirmed_count" (.ref prog 'sealed-confirmed-count))
                   (cons "sealed_wrong_direction_count" (.ref prog 'sealed-wrong-direction-count))
                   (cons "stale_reopened_count" (.ref prog 'stale-reopened-count))
                   (cons "unexplored_count" (.ref prog 'unexplored-count))
                   (cons "weak_evidence_rejected_count" (.ref prog 'weak-evidence-rejected-count))
                   (cons "backtrack_violation_count" (.ref prog 'backtrack-violation-count))
                   (cons "covered_loc" (.ref prog 'covered-loc))
                   (cons "total_loc" (.ref prog 'total-loc))
                   (cons "subject_coverage_pct" (.ref prog 'subject-coverage-pct))
                   (cons "loc_coverage_pct" (.ref prog 'loc-coverage-pct))
                   (cons "exit_gate_target_pct" (.ref prog 'exit-gate-target-pct))
                   (cons "exit_gate_reached" (.ref prog 'exit-gate-reached?))
                   (cons "review_phase_decision" (sym->str (.ref prog 'review-phase-decision))))))
      (cons "counts"
            (list->hash-table
             (list (cons "prior_entries" (.ref counts 'prior-entries))
                   (cons "covered_unchanged" (.ref counts 'covered-unchanged))
                   (cons "wrong_direction_sealed" (.ref counts 'wrong-direction-sealed))
                   (cons "weak_evidence_rejected" (.ref counts 'weak-evidence-rejected))
                   (cons "backtrack_violations" (.ref counts 'backtrack-violations))
                   (cons "stale_reverify" (.ref counts 'stale-reverify))
                   (cons "unexplored_frontier" (.ref counts 'unexplored-frontier))
                   (cons "bitemporal_mutations" (.ref counts 'bitemporal-mutations)))))))))

(def (evidence-chain-frontier-result->json-string res) => :string
  (encode-host-json (evidence-chain-frontier-result->json-table res)))

(def (reconcile-evidence-frontier-from-json req)
  (unless (hash-table? req)
    (error "reconcile-evidence-frontier request must be a JSON object" req))
  (let* ((raw-prior (hash-get req "prior_entries"))
         (raw-states (hash-get req "subject_states"))
         (prior-list (cond ((not (hash-key? req "prior_entries")) '())
                           ((list? raw-prior) (map decode-json-evidence-chain-entry raw-prior))
                           (else (error "prior_entries must be a JSON array" raw-prior))))
         (state-list (cond ((not (hash-key? req "subject_states")) '())
                           ((list? raw-states) (map decode-json-evidence-subject-state raw-states))
                           (else (error "subject_states must be a JSON array" raw-states))))
         (cands (json-opt-string-list req "candidate_subjects"))
         (reqs (json-opt-string-list req "requested_subjects"))
         (pol (decode-json-evidence-frontier-policy (hash-get req "policy")))
         (cut-v (if (hash-key? req "cut")
                  (let ((v (hash-get req "cut")))
                    (unless (fixnum? v) (error "Invalid integer JSON field: cut" v))
                    (fx+ v 0))
                  1))
         (res (reconcile-evidence-chain-frontier
               prior-list state-list cands
               policy: pol
               requested-subjects: reqs
               cut: cut-v))
         (jtbl (evidence-chain-frontier-result->json-table res)))
    (values res jtbl (encode-host-json jtbl))))
