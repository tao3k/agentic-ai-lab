;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Fail-Closed JSON Wire Decoders & Serializer for ASCENT Evidence-Chain
;;; Monotonic No-Backtracking Frontier (`org-workspace-evidence-rpc.ss`,
;;; Lean 4 Slice 76 / Stage 17).
;;;
;;; Boundary:
;;;   - Pure JSON <-> POO projection over `evidence-chain-frontier.ss`.
;;;   - Strict fail-closed decoding: unknown strengths, directions, presets,
;;;     or invalid field types raise structured errors instead of defaulting.
;;;   - Always emits `action_authorized: false` and `runtime_executed: false`.

(import (only-in :clan/poo/object .o .ref)
        (only-in :std/list/list every)
        (only-in :std/string/misc string-trim)
        (only-in :tao3k/agentic-ai-lab/modules/evidence-assessment/evidence-chain-frontier
                 EvidenceChainFrontierPolicy.
                 DefaultEvidenceChainFrontierPolicy
                 StrictCodingReviewFrontierPolicy
                 make-evidence-chain-entry
                 make-evidence-chain-subject-state
                 evidence-chain-frontier-policy?
                 evidence-chain-frontier-result?
                 reconcile-evidence-chain-frontier)
        "org-workspace-session-ops.ss")

(export decode-json-evidence-chain-entry
        decode-json-evidence-subject-state
        decode-json-evidence-frontier-policy
        evidence-chain-frontier-result->json-table
        evidence-chain-frontier-result->json-string
        reconcile-evidence-frontier-from-json)

(def (req-nonempty-string tbl key) => :string
  (using ((tbl :~ hash-table?) (key : :string))
    (let ((v (hash-get tbl key)))
      (unless (and (string? v) (not (string-empty? (string-trim v))))
        (error "Missing or invalid required non-empty JSON string field" key v))
      (using (v : :string) v))))

(def (opt-nullable-string tbl key default) => :string
  (using ((tbl :~ hash-table?) (key : :string) (default : :string))
    (let ((v (hash-get tbl key)))
      (cond
       ((or (not v) (eq? v (void))) default)
       ((string? v) (using (v : :string) v))
       (else (error "Invalid optional JSON string field" key v))))))

(def (opt-bool tbl key default) => :boolean
  (using ((tbl :~ hash-table?) (key : :string) (default : :boolean))
    (if (not (hash-key? tbl key))
      default
      (let ((v (hash-get tbl key)))
        (if (boolean? v)
          v
          (error "Invalid JSON boolean field" key v))))))

(def (opt-pos-fixnum tbl key default) => :fixnum
  (using ((tbl :~ hash-table?) (key : :string) (default : :fixnum))
    (if (not (hash-key? tbl key))
      default
      (let ((v (hash-get tbl key)))
        (if (and (fixnum? v) (> v 0))
          (fx+ v 0)
          (error "Invalid positive integer JSON field" key v))))))

(def (opt-fixnum tbl key default) => :fixnum
  (using ((tbl :~ hash-table?) (key : :string) (default : :fixnum))
    (if (not (hash-key? tbl key))
      default
      (let ((v (hash-get tbl key)))
        (if (fixnum? v)
          (fx+ v 0)
          (error "Invalid integer JSON field" key v))))))

(def (opt-string-list tbl key) => :list
  (using ((tbl :~ hash-table?) (key : :string))
    (if (not (hash-key? tbl key))
      '()
      (let ((v (hash-get tbl key)))
        (if (and (list? v) (every string? v))
          v
          (error "Invalid JSON string list field" key v))))))

(def (decode-evidence-strength raw)
  (cond
   ((equal? raw "weak-prose") 'weak-prose)
   ((equal? raw "strong-executable") 'strong-executable)
   ((equal? raw "strong-formal") 'strong-formal)
   ((equal? raw "strong-dual") 'strong-dual)
   (else (error "Unknown evidence_strength in evidence-frontier request" raw))))

(def (decode-opt-evidence-direction tbl)
  (if (not (hash-key? tbl "direction"))
    #f
    (let ((raw (hash-get tbl "direction")))
      (cond
       ((or (not raw) (eq? raw (void))) #f)
       ((equal? raw "verified") 'verified)
       ((equal? raw "confirmed-defect") 'confirmed-defect)
       ((equal? raw "wrong-direction-refuted") 'wrong-direction-refuted)
       (else (error "Unknown direction in evidence-frontier entry" raw))))))

(def (decode-json-evidence-chain-entry obj)
  (unless (hash-table? obj)
    (error "Evidence chain entry must be a JSON object" obj))
  (let* ((eid (req-nonempty-string obj "entry_id"))
         (subj (req-nonempty-string obj "subject"))
         (rec-dig (opt-nullable-string obj "recorded_digest" ""))
         (status-str (opt-nullable-string obj "status" "verified"))
         (src-kind-str (opt-nullable-string obj "source_kind" "evidence-record"))
         (dir-sym (decode-opt-evidence-direction obj))
         (str-raw (opt-nullable-string obj "evidence_strength" "strong-executable"))
         (str-sym (decode-evidence-strength str-raw))
         (ev-kind-str (opt-nullable-string obj "evidence_kind" "certified-dossier"))
         (wit-dig (opt-nullable-string obj "witness_digest" ""))
         (loc-w (opt-pos-fixnum obj "loc_weight" 1))
         (vt (opt-fixnum obj "valid_time" 1))
         (kt (opt-fixnum obj "knowledge_time" 1)))
    (when (string-empty? (string-trim status-str))
      (error "Evidence chain entry status must be non-empty string" status-str))
    (when (string-empty? (string-trim src-kind-str))
      (error "Evidence chain entry source_kind must be non-empty string" src-kind-str))
    (when (string-empty? (string-trim ev-kind-str))
      (error "Evidence chain entry evidence_kind must be non-empty string" ev-kind-str))
    (make-evidence-chain-entry
     eid subj rec-dig
     status: (string->symbol status-str)
     source-kind: (string->symbol src-kind-str)
     direction: dir-sym
     evidence-strength: str-sym
     evidence-kind: (string->symbol ev-kind-str)
     witness-digest: wit-dig
     loc-weight: loc-w
     valid-time: vt
     knowledge-time: kt)))

(def (decode-json-evidence-subject-state obj)
  (unless (hash-table? obj)
    (error "Evidence subject state must be a JSON object" obj))
  (let* ((subj (req-nonempty-string obj "subject"))
         (cur-dig (opt-nullable-string obj "current_digest" ""))
         (dirty? (opt-bool obj "dirty" #f))
         (loc-w (opt-pos-fixnum obj "loc_weight" 1)))
    (make-evidence-chain-subject-state
     subj cur-dig
     dirty?: dirty?
     loc-weight: loc-w)))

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
    (let* ((base (if (hash-key? raw "preset")
                   (policy-preset<-string (req-nonempty-string raw "preset"))
                   DefaultEvidenceChainFrontierPolicy))
           (skip? (opt-bool raw "skip_covered_unchanged" (.ref base 'skip-covered-unchanged?)))
           (reopen-chg? (opt-bool raw "reopen_on_digest_change" (.ref base 'reopen-on-digest-change?)))
           (reopen-dirty? (opt-bool raw "reopen_on_dirty" (.ref base 'reopen-on-dirty?)))
           (prop-muts? (opt-bool raw "propagate_bitemporal_mutations" (.ref base 'propagate-bitemporal-mutations?)))
           (forbid-bt? (opt-bool raw "forbid_backtracking" (.ref base 'forbid-backtracking?)))
           (req-refut? (opt-bool raw "require_strong_refutation_evidence" (.ref base 'require-strong-refutation-evidence?)))
           (req-all? (opt-bool raw "require_strong_evidence_for_all" (.ref base 'require-strong-evidence-for-all?)))
           (target-pct (opt-pos-fixnum raw "exit_gate_target_pct" (.ref base 'exit-gate-target-pct)))
           (pol (.o (:: @ EvidenceChainFrontierPolicy.)
                    skip-covered-unchanged?: skip?
                    reopen-on-digest-change?: reopen-chg?
                    reopen-on-dirty?: reopen-dirty?
                    propagate-bitemporal-mutations?: prop-muts?
                    forbid-backtracking?: forbid-bt?
                    require-strong-refutation-evidence?: req-refut?
                    require-strong-evidence-for-all?: req-all?
                    exit-gate-target-pct: target-pct)))
      (unless (evidence-chain-frontier-policy? pol)
        (error "Invalid EvidenceChainFrontierPolicy (exit_gate_target_pct must be in 1..100)" target-pct))
      pol))
   (else (error "Invalid evidence-frontier policy field" raw))))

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
         (cands (opt-string-list req "candidate_subjects"))
         (reqs (opt-string-list req "requested_subjects"))
         (pol (decode-json-evidence-frontier-policy (hash-get req "policy")))
         (cut-v (opt-fixnum req "cut" 1))
         (res (reconcile-evidence-chain-frontier
               prior-list state-list cands
               policy: pol
               requested-subjects: reqs
               cut: cut-v))
         (jtbl (evidence-chain-frontier-result->json-table res)))
    (values res jtbl (encode-host-json jtbl))))
