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
        (only-in :clan/poo/type Record Type. String Bool List)
        (only-in :std/list/list every)
        (only-in :tao3k/agentic-ai-lab/modules/evidence-assessment/hypothesis-governance-base
                 NonEmptyString NonNegInt make-enum-type)
        (only-in :tao3k/agentic-ai-lab/modules/evidence-assessment/hypothesis-branch-matrix
                 HypothesisBranchMatrixPolicy.
                 DefaultHypothesisBranchMatrixPolicy
                 make-evidence-lineage-node
                 make-competing-hypothesis-spec
                 make-hypothesis-branch-proposal-spec
                 hypothesis-branch-matrix-result?
                 evaluate-competing-hypothesis-matrix)
        (only-in :tao3k/agentic-ai-lab/modules/evidence-assessment/hypothesis-journal-projection
                 +default-hypothesis-bitemporal-clock-domain+
                 make-evidence-bitemporal-seal
                 journal-projected-hypothesis-result?
                 evaluate-journal-projected-hypothesis-closure)
        (only-in :tao3k/agentic-ai-lab/modules/evidence-assessment/hypothesis-observation-reseal
                 reconcile-observations-and-reseals)
        (only-in :tao3k/agentic-ai-lab/modules/evidence-assessment/hypothesis-decision-tree
                 reconcile-observations-with-adjudications)
        (only-in "../../org-temporal-gql-context.ss"
                 +default-org-bitemporal-clock-domain+
                 make-org-bitemporal-mutation)
        (only-in "../../org-hypothesis-turn-packet.ss"
                 two-zone-hypothesis-turn-packet?
                 build-two-zone-hypothesis-turn-packet)
        "org-workspace-journal.ss"
        "org-workspace-observation-rpc.ss"
        "org-workspace-session-ops.ss")

(export decode-json-evidence-lineage-node
        decode-json-competing-hypothesis
        decode-json-hypothesis-branch-proposal
        decode-json-hypothesis-matrix-policy
        decode-json-evidence-bitemporal-seal
        decode-json-branch-costs
        decode-json-extra-bitemporal-mutations
        hypothesis-branch-matrix-result->json-table
        hypothesis-branch-matrix-result->json-string
        evaluate-hypothesis-branches-from-json
        journal-projected-hypothesis-result->json-table
        journal-projected-hypothesis-result->json-string
        workspace-evaluate-hypotheses-from-json
        two-zone-hypothesis-turn-packet->json-table
        two-zone-hypothesis-turn-packet->json-string
        workspace-hypothesis-turn-packet-from-json)

;;; ---------------------------------------------------------------------------
;;; 1. Declarative Core `json-proto` Wire Contracts (Zero Hand-Rolled Decoders)
;;; ---------------------------------------------------------------------------

(def PositiveInt
  (.o (:: self NonNegInt)
      .element?: (lambda (x) (and (exact-integer? x) (> x 0)))))

(def BranchKindWireType
  (make-enum-type '(read-discriminator destructive-remediation)))

(def CellImpactWireType
  (make-enum-type '(benign-observation destructive-under-alternative)))

(def (%decode-nonempty-string-map v)
  (unless (hash-table? v)
    (error "Expected JSON object string map" v))
  (map (lambda (k)
         (let ((val (hash-ref v k)))
           (unless (and (string? k) (> (string-length k) 0)
                        (string? val) (> (string-length val) 0))
             (error "Invalid string map entry" k val))
           (cons k val)))
       (hash-keys v)))

(def (%decode-cell-impact-map v)
  (unless (hash-table? v)
    (error "Expected JSON object impact map" v))
  (map (lambda (k)
         (let ((val (hash-ref v k)))
           (unless (and (string? k) (> (string-length k) 0) (string? val))
             (error "Invalid cell impact map entry" k val))
           (cons k ((.ref CellImpactWireType '.<-json) val))))
       (hash-keys v)))

(def NonEmptyStringMapType
  (.o (:: self Type.)
      .element?: (lambda (xs)
                   (and (list? xs)
                        (every (lambda (p)
                                 (and (pair? p)
                                      (string? (car p)) (> (string-length (car p)) 0)
                                      (string? (cdr p)) (> (string-length (cdr p)) 0)))
                               xs)))
      .<-json: %decode-nonempty-string-map))

(def CellImpactMapType
  (.o (:: self Type.)
      .element?: (lambda (xs)
                   (and (list? xs)
                        (every (lambda (p)
                                 (and (pair? p)
                                      (string? (car p)) (> (string-length (car p)) 0)
                                      ((.ref CellImpactWireType '.element?) (cdr p))))
                               xs)))
      .<-json: %decode-cell-impact-map))

(def EvidenceLineageNodeWireContract
  (Record
   evidence-id: [NonEmptyString]
   premise-ids: [(List NonEmptyString) optional: #t]
   retracted: [Bool optional: #t]
   strong: [Bool optional: #t]
   fresh: [Bool optional: #t]
   digest: [String optional: #t]))

(def CompetingHypothesisWireContract
  (Record
   hypothesis-id: [NonEmptyString]
   claim: [NonEmptyString]
   supporting-evidence-ids: [(List NonEmptyString) optional: #t]
   contradicting-evidence-ids: [(List NonEmptyString) optional: #t]
   open-questions: [(List NonEmptyString) optional: #t]
   missing-claim-count: [NonNegInt optional: #t]
   model-fit-score: [NonNegInt optional: #t]))

(def HypothesisBranchProposalWireContract
  (Record
   branch-id: [NonEmptyString]
   question: [NonEmptyString]
   proposer: [String optional: #t]
   branch-kind: [BranchKindWireType optional: #t]
   evidence-refs: [(List NonEmptyString) optional: #t]
   predicted-observations: [NonEmptyStringMapType optional: #t]
   cell-impacts: [CellImpactMapType optional: #t]))

(def HypothesisMatrixPolicyWireContract
  (Record
   max-branches: [PositiveInt optional: #t]
   claims-exhaustive: [Bool optional: #t]
   omitted-hypothesis-ids: [(List NonEmptyString) optional: #t]))

(def EvidenceBitemporalSealWireContractLocal
  (Record
   evidence-id: [NonEmptyString]
   subject-identity: [String optional: #t]
   sealed-valid-time: [NonNegInt optional: #t]
   sealed-knowledge-time: [NonNegInt optional: #t]
   clock-domain: [String optional: #t]))

(def ExtraBitemporalMutationWireContract
  (Record
   id: [NonEmptyString]
   subject: [NonEmptyString]
   valid-time: [NonNegInt optional: #t]
   knowledge-time: [NonNegInt optional: #t]
   clock-domain: [String optional: #t]))

(def (decode-json-evidence-lineage-node obj)
  (let ((w (decode-json-proto-into
            EvidenceLineageNodeWireContract
            (.o premise-ids: '() retracted: #f strong: #t fresh: #t digest: "")
            obj
            source: "evidence_lineage_node")))
    (make-evidence-lineage-node
     (.ref w 'evidence-id)
     premise-ids: (.ref w 'premise-ids)
     retracted?: (.ref w 'retracted)
     strong?: (.ref w 'strong)
     fresh?: (.ref w 'fresh)
     digest: (.ref w 'digest))))

(def (decode-json-competing-hypothesis obj)
  (let ((w (decode-json-proto-into
            CompetingHypothesisWireContract
            (.o supporting-evidence-ids: '()
                contradicting-evidence-ids: '()
                open-questions: '()
                missing-claim-count: 0
                model-fit-score: 0)
            obj
            source: "competing_hypothesis")))
    (make-competing-hypothesis-spec
     (.ref w 'hypothesis-id)
     (.ref w 'claim)
     supporting-evidence-ids: (.ref w 'supporting-evidence-ids)
     contradicting-evidence-ids: (.ref w 'contradicting-evidence-ids)
     open-questions: (.ref w 'open-questions)
     missing-claim-count: (.ref w 'missing-claim-count)
     model-fit-score: (.ref w 'model-fit-score))))

(def (decode-json-hypothesis-branch-proposal obj)
  (let ((w (decode-json-proto-into
            HypothesisBranchProposalWireContract
            (.o proposer: "investigator"
                branch-kind: 'read-discriminator
                evidence-refs: '()
                predicted-observations: '()
                cell-impacts: '())
            obj
            source: "hypothesis_branch_proposal")))
    (make-hypothesis-branch-proposal-spec
     (.ref w 'branch-id)
     (.ref w 'question)
     proposer: (let ((p (.ref w 'proposer)))
                 (if (> (string-length p) 0) p "investigator"))
     branch-kind: (.ref w 'branch-kind)
     evidence-refs: (.ref w 'evidence-refs)
     predicted-observations: (.ref w 'predicted-observations)
     cell-impacts: (.ref w 'cell-impacts))))

(def (decode-json-hypothesis-matrix-policy raw)
  (cond
   ((or (not raw) (eq? raw (void)))
    DefaultHypothesisBranchMatrixPolicy)
   ((hash-table? raw)
    (let ((w (decode-json-proto-into
              HypothesisMatrixPolicyWireContract
              (.o max-branches: 16
                  claims-exhaustive: #f
                  omitted-hypothesis-ids: '())
              raw
              source: "hypothesis_matrix_policy")))
      (.o (:: @ HypothesisBranchMatrixPolicy.)
          (max-branches := (.ref w 'max-branches))
          (claims-exhaustive? := (.ref w 'claims-exhaustive))
          (omitted-hypothesis-ids := (.ref w 'omitted-hypothesis-ids)))))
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

;;; ---------------------------------------------------------------------------
;;; Stage 19 / Lean 4 Slice 78: Journal-Projected Workspace Hypothesis Closure
;;; ---------------------------------------------------------------------------

(def (decode-json-evidence-bitemporal-seal obj)
  (let* ((w (decode-json-proto-into
             EvidenceBitemporalSealWireContractLocal
             (.o subject-identity: ""
                 sealed-valid-time: 0
                 sealed-knowledge-time: 0
                 clock-domain: +default-hypothesis-bitemporal-clock-domain+)
             obj
             source: "evidence_bitemporal_seal"))
         (eid (.ref w 'evidence-id))
         (subj-raw (.ref w 'subject-identity))
         (subj (if (> (string-length subj-raw) 0) subj-raw eid))
         (dom-raw (.ref w 'clock-domain))
         (dom (if (> (string-length dom-raw) 0)
                dom-raw
                +default-hypothesis-bitemporal-clock-domain+)))
    (make-evidence-bitemporal-seal
     eid
     subject-identity: subj
     sealed-valid-time: (.ref w 'sealed-valid-time)
     sealed-knowledge-time: (.ref w 'sealed-knowledge-time)
     clock-domain: dom)))

(def (decode-json-branch-costs tbl key) => :list
  (using ((tbl :~ hash-table?) (key : :string))
    (if (not (hash-key? tbl key))
      '()
      (let ((v (hash-get tbl key)))
        (unless (hash-table? v)
          (error "branch_costs must be a JSON object mapping branch_id -> nonneg int" v))
        (map (lambda (k)
               (let ((val (hash-ref v k)))
                 (unless (and (string? k) (> (string-length k) 0)
                              (fixnum? val) (fx>= val 0))
                   (error "Invalid branch_costs entry" k val))
                 (cons k (fx+ val 0))))
             (hash-keys v))))))

(def (decode-json-extra-bitemporal-mutations tbl key) => :list
  (using ((tbl :~ hash-table?) (key : :string))
    (if (not (hash-key? tbl key))
      '()
      (let ((raw (hash-get tbl key)))
        (unless (list? raw)
          (error "extra_mutations must be a JSON array" raw))
        (map (lambda (m)
               (let* ((w (decode-json-proto-into
                          ExtraBitemporalMutationWireContract
                          (.o valid-time: 0
                              knowledge-time: 0
                              clock-domain: +default-org-bitemporal-clock-domain+)
                          m
                          source: "extra_mutation"
                          key-aliases: '(("mutation_id" . "id"))))
                      (dom-raw (.ref w 'clock-domain))
                      (dom (if (> (string-length dom-raw) 0)
                             dom-raw
                             +default-org-bitemporal-clock-domain+)))
                 (make-org-bitemporal-mutation
                  (.ref w 'id)
                  (.ref w 'subject)
                  (.ref w 'valid-time)
                  (.ref w 'knowledge-time)
                  clock-domain: dom)))
             raw)))))

(def (read-discriminator-candidate->json-table c)
  (list->hash-table
   (list (cons "branch_id" (.ref c 'branch-id))
         (cons "question" (.ref c 'question))
         (cons "proposer" (.ref c 'proposer))
         (cons "branch_kind" (symbol->string (.ref c 'branch-kind)))
         (cons "observation_cost" (.ref c 'observation-cost))
         (cons "discriminating_pairs" (.ref c 'discriminating-pairs))
         (cons "discriminating_pair_count" (.ref c 'discriminating-pair-count))
         (cons "evaluated_hypothesis_count" (.ref c 'evaluated-hypothesis-count))
         (cons "stale_lineage_refs" (.ref c 'stale-lineage-refs))
         (cons "lineage_blocked" #f)
         (cons "safe_for_all_surviving" #t)
         (cons "evidence_authenticated" #f)
         (cons "attribution_established" #f)
         (cons "tool_execution_granted" #f)
         (cons "action_authorized" #f))))

(def (journal-projected-hypothesis-result->json-table res)
  (unless (journal-projected-hypothesis-result? res)
    (error "Expected JournalProjectedHypothesisResult." res))
  (let* ((mat (.ref res 'matrix-result))
         (mat-tbl (hypothesis-branch-matrix-result->json-table mat)))
    (list->hash-table
     (list (cons "ok" #t)
           (cons "command" "workspace-evaluate-hypotheses")
           (cons "kind" (symbol->string (.ref res 'kind)))
           (cons "query_valid_time" (.ref res 'query-valid-time))
           (cons "query_knowledge_time" (.ref res 'query-knowledge-time))
           (cons "query_clock_domain" (.ref res 'query-clock-domain))
           (cons "journal_mutation_count" (.ref res 'journal-mutation-count))
           (cons "reopened_evidence_ids" (.ref res 'reopened-evidence-ids))
           (cons "invalidating_mutation_ids" (.ref res 'invalidating-mutation-ids))
           (cons "cone_uncertain_evidence_ids" (.ref res 'cone-uncertain-evidence-ids))
           (cons "matrix" mat-tbl)
           (cons "read_discriminators"
                 (map read-discriminator-candidate->json-table
                      (.ref res 'read-discriminators)))
           (cons "favored_path_collapsed" #f)
           (cons "missing_claim_likelihood_inferred" #f)
           (cons "destructive_ranked" #f)
           (cons "semantic_digest" (.ref res 'semantic-digest))
           (cons "evidence_authenticated" #f)
           (cons "attribution_established" #f)
           (cons "tool_execution_granted" #f)
           (cons "action_authorized" #f)
           (cons "runtime_executed" #f)))))

(def (journal-projected-hypothesis-result->json-string res) => :string
  (encode-host-json (journal-projected-hypothesis-result->json-table res)))

(def (workspace-evaluate-hypotheses-from-json journal entry-path req)
  (unless (hash-table? req)
    (error "workspace-evaluate-hypotheses request must be a JSON object" req))
  (let* ((raw-nodes (if (hash-key? req "evidence_nodes")
                      (hash-ref req "evidence_nodes")
                      '()))
         (raw-hyps (if (hash-key? req "hypotheses")
                     (hash-ref req "hypotheses")
                     '()))
         (raw-branches (if (hash-key? req "branches")
                         (hash-ref req "branches")
                         '()))
         (raw-seals (if (hash-key? req "evidence_seals")
                      (hash-ref req "evidence_seals")
                      '()))
         (_ (unless (and (list? raw-nodes) (list? raw-hyps)
                         (list? raw-branches) (list? raw-seals))
              (error "evidence_nodes, hypotheses, branches, and evidence_seals must be JSON arrays")))
         (nodes (map decode-json-evidence-lineage-node raw-nodes))
         (hyps (map decode-json-competing-hypothesis raw-hyps))
         (branches (map decode-json-hypothesis-branch-proposal raw-branches))
         (seals (map decode-json-evidence-bitemporal-seal raw-seals))
         (pol (decode-json-hypothesis-matrix-policy (hash-get req "policy")))
         (costs (decode-json-branch-costs req "branch_costs"))
         (qvt (json-opt-nonneg-int req "query_valid_time" 0))
         (qkt (json-opt-nonneg-int req "query_knowledge_time" 0))
         (qdom (json-opt-string-trim req "query_clock_domain" +default-hypothesis-bitemporal-clock-domain+))
         (journal-muts (if journal (load-journal-entry-mutations journal entry-path) '()))
         (extra-muts (decode-json-extra-bitemporal-mutations req "extra_mutations"))
         (all-muts (append journal-muts extra-muts))
         (journal-obs (if journal (load-journal-entry-observations journal entry-path) '()))
         (raw-extra-obs (if (hash-key? req "observations") (hash-ref req "observations") '()))
         (_ (unless (list? raw-extra-obs)
              (error "observations must be a JSON array" raw-extra-obs)))
         (all-obs (append journal-obs (map decode-json-discriminator-observation raw-extra-obs)))
         (journal-reseals (if journal (load-journal-entry-evidence-reseals journal entry-path) '()))
         (raw-extra-reseals (if (hash-key? req "evidence_reseals") (hash-ref req "evidence_reseals") '()))
         (_ (unless (list? raw-extra-reseals)
              (error "evidence_reseals must be a JSON array" raw-extra-reseals)))
         (all-reseals (append journal-reseals (map decode-json-evidence-reseal raw-extra-reseals)))
         (journal-adjs (if journal (load-journal-entry-conflict-adjudications journal entry-path) '()))
         (adj-report (reconcile-observations-with-adjudications
                      all-obs all-reseals journal-adjs query-clock-domain: qdom))
         (effective-obs (.ref adj-report 'admitted-observations))
         (effective-reseals (.ref adj-report 'merged-reseals)))
    (let-values (((eff-nodes eff-seals eff-hyps applied-obs-ids applied-reseal-ids)
                  (reconcile-observations-and-reseals
                   nodes seals hyps branches effective-obs effective-reseals
                   query-clock-domain: qdom)))
      (let* ((res (evaluate-journal-projected-hypothesis-closure
                   eff-nodes all-muts eff-hyps branches
                   query-valid-time: qvt
                   query-knowledge-time: qkt
                   evidence-seals: eff-seals
                   query-clock-domain: qdom
                   policy: pol
                   branch-costs: costs))
             (jtbl (journal-projected-hypothesis-result->json-table res)))
        (hash-put! jtbl "applied_observation_ids" applied-obs-ids)
        (hash-put! jtbl "applied_reseal_ids" applied-reseal-ids)
        (hash-put! jtbl "resolved_conflict_digests" (.ref adj-report 'resolved-conflict-digests))
        (hash-put! jtbl "superseded_observation_ids" (.ref adj-report 'superseded-observation-ids))
        (hash-put! jtbl "quarantined_observation_ids" (.ref adj-report 'quarantined-observation-ids))
        (values res jtbl (encode-host-json jtbl))))))

;;; ---------------------------------------------------------------------------
;;; Stage 20 / Lean 4 Slice 79: Two-Zone KV-Prefix-Stable Hypothesis Turn Packet
;;; ---------------------------------------------------------------------------

(def (zone2-hypothesis-card->json-table c)
  (list->hash-table
   (list (cons "hypothesis_id" (.ref c 'hypothesis-id))
         (cons "claim" (.ref c 'claim))
         (cons "status" (symbol->string (.ref c 'status)))
         (cons "disclosure_level" (symbol->string (.ref c 'disclosure-level)))
         (cons "escalation_reason" (symbol->string (.ref c 'escalation-reason)))
         (cons "stale_lineage_refs" (.ref c 'stale-lineage-refs))
         (cons "supporting_evidence_ids" (.ref c 'supporting-evidence-ids))
         (cons "surfaced_contradiction_ids" (.ref c 'surfaced-contradiction-ids))
         (cons "surfaced_strong_witnesses" (.ref c 'surfaced-strong-witnesses))
         (cons "surfaced_open_questions" (.ref c 'surfaced-open-questions))
         (cons "support_count" (.ref c 'support-count))
         (cons "contradiction_count" (.ref c 'contradiction-count))
         (cons "open_question_count" (.ref c 'open-question-count))
         (cons "omitted_at_l1" (.ref c 'omitted-at-l1?))
         (cons "evidence_authenticated" #f)
         (cons "attribution_established" #f)
         (cons "tool_execution_granted" #f)
         (cons "action_authorized" #f))))

(def (zone2-hypothesis-omission-entry->json-table o)
  (list->hash-table
   (list (cons "hypothesis_id" (.ref o 'hypothesis-id))
         (cons "disclosure_level" (symbol->string (.ref o 'disclosure-level)))
         (cons "reason" (symbol->string (.ref o 'reason)))
         (cons "support_count" (.ref o 'support-count))
         (cons "open_question_count" (.ref o 'open-question-count))
         (cons "drillable" #t))))

(def (two-zone-hypothesis-turn-packet->json-table pkt)
  (unless (two-zone-hypothesis-turn-packet? pkt)
    (error "Expected TwoZoneHypothesisTurnPacket." pkt))
  (let* ((jres (.ref pkt 'journal-hypothesis-result))
         (jres-tbl (journal-projected-hypothesis-result->json-table jres))
         (bpkt (.ref pkt 'base-turn-packet)))
    (list->hash-table
     (list (cons "ok" #t)
           (cons "command" "workspace-hypothesis-turn-packet")
           (cons "kind" (symbol->string (.ref pkt 'kind)))
           (cons "entry_path" (.ref pkt 'entry-path))
           (cons "cut" (.ref pkt 'cut))
           (cons "generation" (.ref pkt 'generation))
           (cons "frontier_mode" (symbol->string (.ref pkt 'frontier-mode)))
           (cons "ledger_mode" (.ref pkt 'ledger-mode))
           (cons "zone1_prefix_text" (.ref pkt 'zone1-prefix-text))
           (cons "zone1_prefix_digest" (.ref pkt 'zone1-prefix-digest))
           (cons "base_zone2_frontier_text" (.ref pkt 'base-zone2-frontier-text))
           (cons "zone2_hypothesis_text" (.ref pkt 'zone2-hypothesis-text))
           (cons "zone2_frontier_text" (.ref pkt 'zone2-frontier-text))
           (cons "zone2_hypothesis_digest" (.ref pkt 'zone2-hypothesis-digest))
           (cons "hypothesis_cards"
                 (map zone2-hypothesis-card->json-table (.ref pkt 'hypothesis-cards)))
           (cons "escalated_l3_hypothesis_ids" (.ref pkt 'escalated-l3-hypothesis-ids))
           (cons "contested_l2_hypothesis_ids" (.ref pkt 'contested-l2-hypothesis-ids))
           (cons "folded_l1_hypothesis_ids" (.ref pkt 'folded-l1-hypothesis-ids))
           (cons "hypothesis_omission_receipt"
                 (map zone2-hypothesis-omission-entry->json-table
                      (.ref pkt 'hypothesis-omission-receipt)))
           (cons "read_discriminators"
                 (map read-discriminator-candidate->json-table
                      (.ref pkt 'read-discriminators)))
           (cons "reopened_evidence_ids" (.ref pkt 'reopened-evidence-ids))
           (cons "invalidating_mutation_ids" (.ref pkt 'invalidating-mutation-ids))
           (cons "cone_uncertain_evidence_ids" (.ref pkt 'cone-uncertain-evidence-ids))
           (cons "journal_mutation_count" (.ref pkt 'journal-mutation-count))
           (cons "query_valid_time" (.ref pkt 'query-valid-time))
           (cons "query_knowledge_time" (.ref pkt 'query-knowledge-time))
           (cons "query_clock_domain" (.ref pkt 'query-clock-domain))
           (cons "full_unfiltered_hypothesis_bytes" (.ref pkt 'full-unfiltered-hypothesis-bytes))
           (cons "zone2_hypothesis_bytes" (.ref pkt 'zone2-hypothesis-bytes))
           (cons "hypothesis_compression_ratio_pct" (.ref pkt 'hypothesis-compression-ratio-pct))
           (cons "base_bitemporal_invalidated_ids" (.ref bpkt 'bitemporal-invalidated-ids))
           (cons "base_actionable_obligation_count" (length (.ref bpkt 'actionable-obligations)))
           (cons "journal_hypothesis_result" jres-tbl)
           (cons "favored_path_collapsed" #f)
           (cons "missing_claim_likelihood_inferred" #f)
           (cons "destructive_ranked" #f)
           (cons "evidence_authenticated" #f)
           (cons "attribution_established" #f)
           (cons "tool_execution_granted" #f)
           (cons "action_authorized" #f)
           (cons "runtime_executed" #f)))))

(def (two-zone-hypothesis-turn-packet->json-string pkt) => :string
  (encode-host-json (two-zone-hypothesis-turn-packet->json-table pkt)))

(def (decode-json-opt-drill-downs-map tbl key) => :list
  (using ((tbl :~ hash-table?) (key : :string))
    (if (not (hash-key? tbl key))
      '()
      (let ((raw (hash-get tbl key)))
        (cond
         ((or (not raw) (eq? raw (void))) '())
         ((hash-table? raw)
          (map (lambda (k)
                 (let ((v (hash-ref raw k)))
                   (unless (and (string? k) (> (string-length k) 0)
                                (fixnum? v) (fx>= v 0) (fx<= v 3))
                     (error "Invalid drill_downs entry (expected 0..3)" k v))
                   (cons k (fx+ v 0))))
               (hash-keys raw)))
         (else (error "drill_downs must be a JSON object" raw)))))))

(def (decode-json-ledger-mode-opt tbl) => :symbol
  (let ((raw (json-opt-string-trim tbl "ledger_mode" "journal")))
    (cond
     ((equal? raw "journal") 'journal)
     ((equal? raw "inline") 'inline)
     (else (error "Invalid ledger_mode (expected journal or inline)" raw)))))

(def (%opt-pos-fixnum tbl key default) => :fixnum
  (let ((v (json-opt-nonneg-int tbl key default)))
    (unless (fx> v 0)
      (error "Invalid positive integer JSON field" key v))
    v))

(def (workspace-hypothesis-turn-packet-from-json
      workspace-root entry-path journal req
      session-cache: (session-cache #f))
  (unless (hash-table? req)
    (error "workspace-hypothesis-turn-packet request must be a JSON object" req))
  (let* ((lm (decode-json-ledger-mode-opt req))
         (cut-v (%opt-pos-fixnum req "cut" 1))
         (qvt (if (hash-key? req "query_valid_time")
                (json-opt-nonneg-int req "query_valid_time" 0)
                #f))
         (qkt (if (hash-key? req "query_knowledge_time")
                (json-opt-nonneg-int req "query_knowledge_time" 0)
                #f))
         (viewer-raw (json-opt-string-trim req "viewer_actor_id" ""))
         (viewer (if (string-empty? viewer-raw) #f viewer-raw))
         (max-b (if (and (hash-key? req "max_disclosed_bytes")
                         (hash-get req "max_disclosed_bytes")
                         (not (eq? (hash-get req "max_disclosed_bytes") (void))))
                  (%opt-pos-fixnum req "max_disclosed_bytes" 1)
                  #f))
         (org-drills (decode-json-opt-drill-downs-map req "drill_downs"))
         (hyp-drills (json-opt-string-list req "drill_down_hypothesis_ids"))
         (sigs (map string->symbol (json-opt-string-list req "case_signals")))
         (focus (json-opt-string-list req "focus_property_ids"))
         (j-atts (if journal (load-journal-entry-attestations journal entry-path) '()))
         (j-muts (if journal (load-journal-entry-mutations journal entry-path) '()))
         (extra-muts (decode-json-extra-bitemporal-mutations req "extra_mutations"))
         (all-muts (append j-muts extra-muts))
         (sess (open-org-workspace-session
                workspace-root entry-path
                case-signals: sigs
                focus-property-ids: focus
                drill-downs: org-drills
                viewer-actor-id: viewer
                max-disclosed-bytes: max-b
                external-attestations: j-atts
                query-valid-time: qvt
                query-knowledge-time: qkt
                bitemporal-mutations: all-muts
                ledger-mode: lm
                cut: cut-v
                session-cache: session-cache)))
    (let-values (((jres jtbl _jstr)
                  (workspace-evaluate-hypotheses-from-json journal entry-path req)))
      (let* ((pkt (build-two-zone-hypothesis-turn-packet
                   sess jres
                   drill-down-hypothesis-ids: hyp-drills))
             (ptbl (two-zone-hypothesis-turn-packet->json-table pkt))
             (applied-obs (if (hash-key? jtbl "applied_observation_ids")
                            (hash-ref jtbl "applied_observation_ids")
                            '()))
             (applied-rs (if (hash-key? jtbl "applied_reseal_ids")
                           (hash-ref jtbl "applied_reseal_ids")
                           '())))
        (hash-put! ptbl "applied_observation_ids" applied-obs)
        (hash-put! ptbl "applied_reseal_ids" applied-rs)
        (let ((inner-jres (hash-get ptbl "journal_hypothesis_result")))
          (when (hash-table? inner-jres)
            (hash-put! inner-jres "applied_observation_ids" applied-obs)
            (hash-put! inner-jres "applied_reseal_ids" applied-rs)))
        (values pkt ptbl (encode-host-json ptbl))))))
