;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Fail-Closed JSON Wire Decoders & Serializer for ASCENT Competing-Hypotheses
;;; Multi-Branch Security Inference Matrix (`org-workspace-hypothesis-rpc.ss`,
;;; Lean 4 Slice 77 / Stage 18).
;;;
;;; Boundary:
;;;   - Pure JSON <-> POO projection over `hypothesis-branch-matrix.ss`.
;;;   - Strict fail-closed decoding: unknown branch-kind, cell-impact, invalid
;;;     types, duplicate IDs, or over-cap branch sets raise structured errors.
;;;   - Always emits `evidence_authenticated: false`, `attribution_established: false`,
;;;     `tool_execution_granted: false`, `action_authorized: false`, and
;;;     `runtime_executed: false`.

(import (only-in :clan/poo/object .o .ref)
        (only-in :std/list/list every)
        (only-in :std/string/misc string-trim)
        (only-in :tao3k/agentic-ai-lab/modules/evidence-assessment/hypothesis-branch-matrix
                 HypothesisBranchMatrixPolicy.
                 DefaultHypothesisBranchMatrixPolicy
                 make-evidence-lineage-node
                 make-competing-hypothesis-spec
                 make-hypothesis-branch-proposal-spec
                 hypothesis-branch-matrix-result?
                 evaluate-competing-hypothesis-matrix)
        "org-workspace-session-ops.ss")

(export decode-json-evidence-lineage-node
        decode-json-competing-hypothesis
        decode-json-hypothesis-branch-proposal
        decode-json-hypothesis-matrix-policy
        hypothesis-branch-matrix-result->json-table
        hypothesis-branch-matrix-result->json-string
        evaluate-hypothesis-branches-from-json)

(def (req-nonempty-string tbl key) => :string
  (using ((tbl :~ hash-table?) (key : :string))
    (let ((v (hash-get tbl key)))
      (unless (and (string? v) (not (string-empty? (string-trim v))))
        (error "Missing or invalid required non-empty JSON string field" key v))
      (using (v : :string) v))))

(def (opt-string tbl key default) => :string
  (using ((tbl :~ hash-table?) (key : :string) (default : :string))
    (if (not (hash-key? tbl key))
      default
      (let ((v (hash-get tbl key)))
        (cond
         ((or (not v) (eq? v (void))) default)
         ((string? v) (using (v : :string) v))
         (else (error "Invalid optional JSON string field" key v)))))))

(def (opt-bool tbl key default) => :boolean
  (using ((tbl :~ hash-table?) (key : :string) (default : :boolean))
    (if (not (hash-key? tbl key))
      default
      (let ((v (hash-get tbl key)))
        (if (boolean? v)
          v
          (error "Invalid JSON boolean field" key v))))))

(def (opt-nonneg-fixnum tbl key default) => :fixnum
  (using ((tbl :~ hash-table?) (key : :string) (default : :fixnum))
    (if (not (hash-key? tbl key))
      default
      (let ((v (hash-get tbl key)))
        (if (and (fixnum? v) (fx>= v 0))
          (fx+ v 0)
          (error "Invalid non-negative integer JSON field" key v))))))

(def (opt-pos-fixnum tbl key default) => :fixnum
  (using ((tbl :~ hash-table?) (key : :string) (default : :fixnum))
    (if (not (hash-key? tbl key))
      default
      (let ((v (hash-get tbl key)))
        (if (and (fixnum? v) (fx> v 0))
          (fx+ v 0)
          (error "Invalid positive integer JSON field" key v))))))

(def (opt-string-list tbl key) => :list
  (using ((tbl :~ hash-table?) (key : :string))
    (if (not (hash-key? tbl key))
      '()
      (let ((v (hash-get tbl key)))
        (if (and (list? v) (every (lambda (s) (and (string? s) (> (string-length s) 0))) v))
          v
          (error "Invalid JSON non-empty string list field" key v))))))

(def (decode-branch-kind raw)
  (cond
   ((equal? raw "read-discriminator") 'read-discriminator)
   ((equal? raw "destructive-remediation") 'destructive-remediation)
   (else (error "Unknown hypothesis branch_kind" raw))))

(def (decode-cell-impact raw)
  (cond
   ((equal? raw "benign-observation") 'benign-observation)
   ((equal? raw "destructive-under-alternative") 'destructive-under-alternative)
   (else (error "Unknown hypothesis cell_impact" raw))))

(def (decode-string-map tbl key) => :list
  (using ((tbl :~ hash-table?) (key : :string))
    (if (not (hash-key? tbl key))
      '()
      (let ((v (hash-get tbl key)))
        (unless (hash-table? v)
          (error "Expected JSON object map" key v))
        (map (lambda (k)
               (let ((val (hash-ref v k)))
                 (unless (and (string? k) (> (string-length k) 0)
                              (string? val) (> (string-length val) 0))
                   (error "Invalid string map entry" key k val))
                 (cons k val)))
             (hash-keys v))))))

(def (decode-impact-map tbl key) => :list
  (using ((tbl :~ hash-table?) (key : :string))
    (if (not (hash-key? tbl key))
      '()
      (let ((v (hash-get tbl key)))
        (unless (hash-table? v)
          (error "Expected JSON object impact map" key v))
        (map (lambda (k)
               (let ((val (hash-ref v k)))
                 (unless (and (string? k) (> (string-length k) 0) (string? val))
                   (error "Invalid cell impact map entry" key k val))
                 (cons k (decode-cell-impact val))))
             (hash-keys v))))))

(def (decode-json-evidence-lineage-node obj)
  (unless (hash-table? obj)
    (error "evidence_lineage_node must be a JSON object" obj))
  (make-evidence-lineage-node
   (req-nonempty-string obj "evidence_id")
   premise-ids: (opt-string-list obj "premise_ids")
   retracted?: (opt-bool obj "retracted" #f)
   strong?: (opt-bool obj "strong" #t)
   fresh?: (opt-bool obj "fresh" #t)
   digest: (opt-string obj "digest" "")))

(def (decode-json-competing-hypothesis obj)
  (unless (hash-table? obj)
    (error "competing_hypothesis must be a JSON object" obj))
  (make-competing-hypothesis-spec
   (req-nonempty-string obj "hypothesis_id")
   (req-nonempty-string obj "claim")
   supporting-evidence-ids: (opt-string-list obj "supporting_evidence_ids")
   contradicting-evidence-ids: (opt-string-list obj "contradicting_evidence_ids")
   open-questions: (opt-string-list obj "open_questions")
   missing-claim-count: (opt-nonneg-fixnum obj "missing_claim_count" 0)
   model-fit-score: (opt-nonneg-fixnum obj "model_fit_score" 0)))

(def (decode-json-hypothesis-branch-proposal obj)
  (unless (hash-table? obj)
    (error "hypothesis_branch_proposal must be a JSON object" obj))
  (let ((kind-raw (opt-string obj "branch_kind" "read-discriminator")))
    (make-hypothesis-branch-proposal-spec
     (req-nonempty-string obj "branch_id")
     (req-nonempty-string obj "question")
     proposer: (opt-string obj "proposer" "investigator")
     branch-kind: (decode-branch-kind kind-raw)
     evidence-refs: (opt-string-list obj "evidence_refs")
     predicted-observations: (decode-string-map obj "predicted_observations")
     cell-impacts: (decode-impact-map obj "cell_impacts"))))

(def (decode-json-hypothesis-matrix-policy raw)
  (cond
   ((or (not raw) (eq? raw (void)))
    DefaultHypothesisBranchMatrixPolicy)
   ((hash-table? raw)
    (.o (:: @ HypothesisBranchMatrixPolicy.)
        (max-branches := (opt-pos-fixnum raw "max_branches" 16))
        (claims-exhaustive? := (opt-bool raw "claims_exhaustive" #f))
        (omitted-hypothesis-ids := (opt-string-list raw "omitted_hypothesis_ids"))))
   (else
    (error "hypothesis matrix policy must be a JSON object or null" raw))))

(def (hypothesis-view->json-table hv)
  (list->hash-table
   (list (cons "hypothesis_id" (.ref hv 'hypothesis-id))
         (cons "claim" (.ref hv 'claim))
         (cons "status" (symbol->string (.ref hv 'status)))
         (cons "supporting_evidence_ids" (.ref hv 'supporting-evidence-ids))
         (cons "contradicting_evidence_ids" (.ref hv 'contradicting-evidence-ids))
         (cons "strong_contradiction_witnesses" (.ref hv 'strong-contradiction-witnesses))
         (cons "stale_lineage_refs" (.ref hv 'stale-lineage-refs))
         (cons "open_questions" (.ref hv 'open-questions)))))

(def (matrix-cell->json-table c)
  (list->hash-table
   (list (cons "branch_id" (.ref c 'branch-id))
         (cons "hypothesis_id" (.ref c 'hypothesis-id))
         (cons "hypothesis_status" (symbol->string (.ref c 'hypothesis-status)))
         (cons "predicted_observation" (.ref c 'predicted-observation))
         (cons "cell_impact" (symbol->string (.ref c 'cell-impact)))
         (cons "evidence_lineage" (.ref c 'evidence-lineage))
         (cons "stale_lineage_refs" (.ref c 'stale-lineage-refs))
         (cons "lineage_stale" (.ref c 'lineage-stale?))
         (cons "strong_contradiction_witnesses" (.ref c 'strong-contradiction-witnesses))
         (cons "open_questions" (.ref c 'open-questions))
         (cons "evidence_authenticated" #f)
         (cons "attribution_established" #f)
         (cons "tool_execution_granted" #f)
         (cons "action_authorized" #f))))

(def (branch-verdict->json-table bv)
  (list->hash-table
   (list (cons "branch_id" (.ref bv 'branch-id))
         (cons "question" (.ref bv 'question))
         (cons "proposer" (.ref bv 'proposer))
         (cons "branch_kind" (symbol->string (.ref bv 'branch-kind)))
         (cons "evaluated_hypothesis_count" (.ref bv 'evaluated-hypothesis-count))
         (cons "matrix_complete" (.ref bv 'matrix-complete?))
         (cons "discriminating_pairs" (.ref bv 'discriminating-pairs))
         (cons "discriminates_surviving_pair" (.ref bv 'discriminates-surviving-pair?))
         (cons "unsafe_surviving_hypotheses" (.ref bv 'unsafe-surviving-hypotheses))
         (cons "safe_for_all_surviving" (.ref bv 'safe-for-all-surviving?))
         (cons "stale_lineage_refs" (.ref bv 'stale-lineage-refs))
         (cons "lineage_blocked" (.ref bv 'lineage-blocked?))
         (cons "omission_blocked" (.ref bv 'omission-blocked?))
         (cons "destructive_admissible" (.ref bv 'destructive-admissible?))
         (cons "evidence_authenticated" #f)
         (cons "attribution_established" #f)
         (cons "tool_execution_granted" #f)
         (cons "action_authorized" #f))))

(def (hypothesis-branch-matrix-result->json-table res)
  (unless (hypothesis-branch-matrix-result? res)
    (error "Expected HypothesisBranchMatrixResult." res))
  (list->hash-table
   (list (cons "ok" #t)
         (cons "command" "evaluate-hypothesis-branches")
         (cons "kind" (symbol->string (.ref res 'kind)))
         (cons "hypothesis_count" (.ref res 'hypothesis-count))
         (cons "branch_count" (.ref res 'branch-count))
         (cons "cell_count" (.ref res 'cell-count))
         (cons "hypotheses" (map hypothesis-view->json-table (.ref res 'hypotheses)))
         (cons "cells" (map matrix-cell->json-table (.ref res 'cells)))
         (cons "branch_verdicts" (map branch-verdict->json-table (.ref res 'branch-verdicts)))
         (cons "surviving_hypothesis_ids" (.ref res 'surviving-hypothesis-ids))
         (cons "contradicted_hypothesis_ids" (.ref res 'contradicted-hypothesis-ids))
         (cons "lineage_invalidated_hypothesis_ids" (.ref res 'lineage-invalidated-hypothesis-ids))
         (cons "invalidated_evidence_ids" (.ref res 'invalidated-evidence-ids))
         (cons "claims_exhaustive" (.ref res 'claims-exhaustive?))
         (cons "omitted_hypothesis_ids" (.ref res 'omitted-hypothesis-ids))
         (cons "favored_path_collapsed" #f)
         (cons "missing_claim_likelihood_inferred" #f)
         (cons "semantic_digest" (.ref res 'semantic-digest))
         (cons "evidence_authenticated" #f)
         (cons "attribution_established" #f)
         (cons "tool_execution_granted" #f)
         (cons "action_authorized" #f)
         (cons "runtime_executed" #f))))

(def (hypothesis-branch-matrix-result->json-string res) => :string
  (encode-host-json (hypothesis-branch-matrix-result->json-table res)))

(def (evaluate-hypothesis-branches-from-json req)
  (unless (hash-table? req)
    (error "evaluate-hypothesis-branches request must be a JSON object" req))
  (let* ((raw-nodes (if (hash-key? req "evidence_nodes")
                      (hash-ref req "evidence_nodes")
                      '()))
         (raw-hyps (if (hash-key? req "hypotheses")
                     (hash-ref req "hypotheses")
                     '()))
         (raw-branches (if (hash-key? req "branches")
                         (hash-ref req "branches")
                         '()))
         (_ (unless (and (list? raw-nodes) (list? raw-hyps) (list? raw-branches))
              (error "evidence_nodes, hypotheses, and branches must be JSON arrays")))
         (nodes (map decode-json-evidence-lineage-node raw-nodes))
         (hyps (map decode-json-competing-hypothesis raw-hyps))
         (branches (map decode-json-hypothesis-branch-proposal raw-branches))
         (pol (decode-json-hypothesis-matrix-policy (hash-get req "policy")))
         (res (evaluate-competing-hypothesis-matrix nodes hyps branches policy: pol))
         (jtbl (hypothesis-branch-matrix-result->json-table res))
         (jstr (encode-host-json jtbl)))
    (values res jtbl jstr)))
