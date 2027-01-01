;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Pure POO Converged Investigation Handover Envelope & External
;;; Signed-Attestation / Cedar Approval Boundary
;;; (`modules/evidence-assessment/hypothesis-handover-envelope.ss`,
;;;  Lean 4 Slice 84).
;;;
;;; Uses true incremental POO inheritance (`(:: self HypotheticalReadOnlyResult.)`,
;;; `(:: self NonAuthoritativeObject.)`, `(json-alist (sup) ...)`) from
;;; `hypothesis-governance-base.ss` so every domain artifact inherits
;;; non-authority invariants, wire JSON projection (`object->json-table`), and
;;; incremental `.refine` without boilerplate duplication.

(import (only-in :clan/poo/object .o .ref)
        (only-in :std/list/list append-map every filter foldl)
        (only-in :tao3k/agentic-ai-lab/modules/temporal-causality/time/bitemporal-cone
                 agentic-ai-lab-bitemporal-mutation?)
        "hypothesis-governance-base.ss"
        "hypothesis-branch-matrix.ss"
        "hypothesis-journal-projection.ss"
        "hypothesis-observation-reseal.ss"
        "hypothesis-decision-tree.ss"
        "hypothesis-tree-cursor.ss")

(export +handover-envelope-statuses+
        +handover-not-ready-reasons+
        +cedar-policy-decisions+
        +approval-rejection-reasons+
        +external-handoff-statuses+
        CandidateRemediationProposal.
        CandidateRemediationProposalType
        candidate-remediation-proposal?
        CompetingHypothesisHandoverSummary.
        CompetingHypothesisHandoverSummaryType
        competing-hypothesis-handover-summary?
        InvestigationHandoverEnvelope.
        InvestigationHandoverEnvelopeType
        investigation-handover-envelope?
        HandoverApprovalAttestation.
        HandoverApprovalAttestationType
        handover-approval-attestation?
        make-handover-approval-attestation
        ExternalHandoffVerdict.
        ExternalHandoffVerdictType
        external-handoff-verdict?
        build-converged-handover-envelope
        evaluate-handover-approval-gate)

(def +handover-envelope-statuses+ '(ready-for-approval not-converged))
(def +handover-not-ready-reasons+
  '(cursor-not-converged surviving-not-unique unresolved-conflict bitemporal-lineage-drift))
(def +cedar-policy-decisions+ '(permit deny absent))
(def +approval-rejection-reasons+
  '(envelope-not-ready unresolved-conflict bitemporal-toctou-drift
    below-signed-attestation-floor envelope-digest-mismatch
    target-branch-not-candidate clock-domain-mismatch cedar-not-permitted))
(def +external-handoff-statuses+ '(handoff-ready rejected))

;;; ---------------------------------------------------------------------------
;;; 1. Incrementally Inherited POO Prototypes & Composed Types
;;; ---------------------------------------------------------------------------

(def CandidateRemediationProposal.
  (.o (:: self NonAuthoritativeObject.)
      kind: 'agentic-ai-lab.evidence-assessment.candidate-remediation-proposal.v1
      branch-id: ""
      question: ""
      proposer: ""
      branch-kind: 'destructive-remediation
      evidence-refs: '()
      candidate-proposal-only?: #t
      action-authorized?: #f
      runtime-executed?: #f
      (non-authoritative? (sup)
        (and (sup)
             (eq? (.ref self 'candidate-proposal-only?) #t)
             (not (.ref self 'action-authorized?))
             (not (.ref self 'runtime-executed?))))
      json-alist:
      (list (cons "branch_id" (.ref self 'branch-id))
            (cons "question" (.ref self 'question))
            (cons "proposer" (.ref self 'proposer))
            (cons "branch_kind" (symbol->string (.ref self 'branch-kind)))
            (cons "evidence_refs" (.ref self 'evidence-refs))
            (cons "candidate_proposal_only" (.ref self 'candidate-proposal-only?))
            (cons "action_authorized" (.ref self 'action-authorized?))
            (cons "runtime_executed" (.ref self 'runtime-executed?)))))

(def CandidateRemediationProposalType
  (make-governance-type
   'agentic-ai-lab.evidence-assessment.candidate-remediation-proposal.v1
   '(branch-id question proposer branch-kind evidence-refs
     candidate-proposal-only? action-authorized? runtime-executed?)
   (lambda (v)
     (and (non-empty-text? (.ref v 'branch-id))
          (non-empty-text? (.ref v 'question))
          (non-empty-text? (.ref v 'proposer))
          (eq? (.ref v 'branch-kind) 'destructive-remediation)
          (list? (.ref v 'evidence-refs))
          (every non-empty-text? (.ref v 'evidence-refs))))))

(def (candidate-remediation-proposal? v) => :boolean
  (if ((.ref CandidateRemediationProposalType '.element?) v) #t #f))

(def CompetingHypothesisHandoverSummary.
  (.o (:: self NonAuthoritativeObject.)
      kind: 'agentic-ai-lab.evidence-assessment.competing-hypothesis-handover-summary.v1
      hypothesis-id: ""
      claim: ""
      status: 'surviving
      supporting-evidence-ids: '()
      contradicting-evidence-ids: '()
      strong-contradiction-witnesses: '()
      stale-lineage-refs: '()
      open-questions: '()
      json-alist:
      (list (cons "hypothesis_id" (.ref self 'hypothesis-id))
            (cons "claim" (.ref self 'claim))
            (cons "status" (symbol->string (.ref self 'status)))
            (cons "supporting_evidence_ids" (.ref self 'supporting-evidence-ids))
            (cons "contradicting_evidence_ids" (.ref self 'contradicting-evidence-ids))
            (cons "strong_contradiction_witnesses" (.ref self 'strong-contradiction-witnesses))
            (cons "stale_lineage_refs" (.ref self 'stale-lineage-refs))
            (cons "open_questions" (.ref self 'open-questions)))))

(def CompetingHypothesisHandoverSummaryType
  (make-governance-type
   'agentic-ai-lab.evidence-assessment.competing-hypothesis-handover-summary.v1
   '(hypothesis-id claim status supporting-evidence-ids contradicting-evidence-ids
     strong-contradiction-witnesses stale-lineage-refs open-questions)
   (lambda (v)
     (and (non-empty-text? (.ref v 'hypothesis-id))
          (non-empty-text? (.ref v 'claim))
          (if (memq (.ref v 'status) '(surviving contradicted-with-witness lineage-invalidated)) #t #f)
          (every (lambda (s) (and (list? (.ref v s)) (every non-empty-text? (.ref v s))))
                 '(supporting-evidence-ids contradicting-evidence-ids
                   strong-contradiction-witnesses stale-lineage-refs open-questions))))))

(def (competing-hypothesis-handover-summary? v) => :boolean
  (if ((.ref CompetingHypothesisHandoverSummaryType '.element?) v) #t #f))

(def InvestigationHandoverEnvelope.
  (.o (:: self HypotheticalReadOnlyResult.)
      kind: 'agentic-ai-lab.evidence-assessment.investigation-handover-envelope.v1
      status: 'not-converged
      not-ready-reasons: '()
      winning-hypothesis-id: ""
      surviving-hypothesis-ids: '()
      contradicted-hypothesis-ids: '()
      lineage-invalidated-hypothesis-ids: '()
      competing-hypothesis-count: 0
      competing-hypothesis-summaries: '()
      open-question-count: 0
      open-questions: '()
      candidate-proposals: '()
      sealed-invalidated-evidence-ids: '()
      sealed-lineage-signature-digest: ""
      sealed-clock-domain: +default-hypothesis-bitemporal-clock-domain+
      cursor-status: 'on-track
      cursor-semantic-digest: ""
      prior-plan-digest: ""
      adjudication-count: 0
      unresolved-conflict-count: 0
      envelope-digest: ""
      (json-alist (sup)
        (append
         (list (cons "kind" (symbol->string (.ref self 'kind)))
               (cons "status" (symbol->string (.ref self 'status)))
               (cons "not_ready_reasons" (map symbol->string (.ref self 'not-ready-reasons)))
               (cons "winning_hypothesis_id" (.ref self 'winning-hypothesis-id))
               (cons "surviving_hypothesis_ids" (.ref self 'surviving-hypothesis-ids))
               (cons "contradicted_hypothesis_ids" (.ref self 'contradicted-hypothesis-ids))
               (cons "lineage_invalidated_hypothesis_ids"
                     (.ref self 'lineage-invalidated-hypothesis-ids))
               (cons "competing_hypothesis_count" (.ref self 'competing-hypothesis-count))
               (cons "competing_hypothesis_summaries"
                     (map object->json-table (.ref self 'competing-hypothesis-summaries)))
               (cons "open_question_count" (.ref self 'open-question-count))
               (cons "open_questions" (.ref self 'open-questions))
               (cons "candidate_proposals"
                     (map object->json-table (.ref self 'candidate-proposals)))
               (cons "sealed_invalidated_evidence_ids"
                     (.ref self 'sealed-invalidated-evidence-ids))
               (cons "sealed_lineage_signature_digest"
                     (.ref self 'sealed-lineage-signature-digest))
               (cons "sealed_clock_domain" (.ref self 'sealed-clock-domain))
               (cons "cursor_status" (symbol->string (.ref self 'cursor-status)))
               (cons "cursor_semantic_digest" (.ref self 'cursor-semantic-digest))
               (cons "prior_plan_digest" (.ref self 'prior-plan-digest))
               (cons "adjudication_count" (.ref self 'adjudication-count))
               (cons "unresolved_conflict_count" (.ref self 'unresolved-conflict-count))
               (cons "envelope_digest" (.ref self 'envelope-digest)))
         (sup)))))

(def InvestigationHandoverEnvelopeType
  (make-governance-type
   'agentic-ai-lab.evidence-assessment.investigation-handover-envelope.v1
   '(status not-ready-reasons winning-hypothesis-id surviving-hypothesis-ids
     contradicted-hypothesis-ids lineage-invalidated-hypothesis-ids
     competing-hypothesis-count competing-hypothesis-summaries
     open-question-count open-questions candidate-proposals
     sealed-invalidated-evidence-ids sealed-lineage-signature-digest
     sealed-clock-domain cursor-status cursor-semantic-digest
     prior-plan-digest adjudication-count unresolved-conflict-count
     envelope-digest)
   (lambda (v)
     (and (if (memq (.ref v 'status) +handover-envelope-statuses+) #t #f)
          (list? (.ref v 'not-ready-reasons))
          (every (lambda (r) (if (memq r +handover-not-ready-reasons+) #t #f))
                 (.ref v 'not-ready-reasons))
          (string? (.ref v 'winning-hypothesis-id))
          (if (eq? (.ref v 'status) 'ready-for-approval)
            (and (non-empty-text? (.ref v 'winning-hypothesis-id))
                 (null? (.ref v 'not-ready-reasons))
                 (fx= (length (.ref v 'surviving-hypothesis-ids)) 1))
            (string=? (.ref v 'winning-hypothesis-id) ""))
          (list? (.ref v 'competing-hypothesis-summaries))
          (every competing-hypothesis-handover-summary?
                 (.ref v 'competing-hypothesis-summaries))
          (fx= (.ref v 'competing-hypothesis-count)
               (length (.ref v 'competing-hypothesis-summaries)))
          (list? (.ref v 'candidate-proposals))
          (every candidate-remediation-proposal? (.ref v 'candidate-proposals))
          (non-empty-text? (.ref v 'sealed-lineage-signature-digest))
          (non-empty-text? (.ref v 'sealed-clock-domain))
          (non-empty-text? (.ref v 'envelope-digest))))))

(def (investigation-handover-envelope? v) => :boolean
  (if ((.ref InvestigationHandoverEnvelopeType '.element?) v) #t #f))

(def HandoverApprovalAttestation.
  (.o (:: self NonAuthoritativeObject.)
      kind: 'agentic-ai-lab.evidence-assessment.handover-approval-attestation.v1
      attestation-id: ""
      envelope-digest: ""
      target-branch-id: ""
      approver-id: ""
      approver-role: 'signed-attestation
      cedar-decision: 'absent
      cedar-policy-digest: ""
      clock-domain: +default-hypothesis-bitemporal-clock-domain+
      signature-ref: ""
      rationale: ""))

(def HandoverApprovalAttestationType
  (make-governance-type
   'agentic-ai-lab.evidence-assessment.handover-approval-attestation.v1
   '(attestation-id envelope-digest target-branch-id approver-id approver-role
     cedar-decision cedar-policy-digest clock-domain signature-ref rationale)
   (lambda (v)
     (and (every (lambda (s) (non-empty-text? (.ref v s)))
                 '(attestation-id envelope-digest target-branch-id approver-id clock-domain))
          (if (memq (.ref v 'approver-role) +observation-proposer-roles+) #t #f)
          (if (memq (.ref v 'cedar-decision) +cedar-policy-decisions+) #t #f)
          (every (lambda (s) (string? (.ref v s)))
                 '(cedar-policy-digest signature-ref rationale))))))

(def (handover-approval-attestation? v) => :boolean
  (if ((.ref HandoverApprovalAttestationType '.element?) v) #t #f))

(def (make-handover-approval-attestation
      (attestation-id : :string)
      (envelope-digest : :string)
      (target-branch-id : :string)
      (approver-id : :string)
      approver-role: (approver-role 'signed-attestation)
      cedar-decision: (cedar-decision 'absent)
      cedar-policy-digest: (cedar-policy-digest "")
      clock-domain: (clock-domain +default-hypothesis-bitemporal-clock-domain+)
      signature-ref: (signature-ref "")
      rationale: (rationale ""))
  (let ((att (.o (:: @ HandoverApprovalAttestation.)
                 (attestation-id := attestation-id)
                 (envelope-digest := envelope-digest)
                 (target-branch-id := target-branch-id)
                 (approver-id := approver-id)
                 (approver-role := approver-role)
                 (cedar-decision := cedar-decision)
                 (cedar-policy-digest := cedar-policy-digest)
                 (clock-domain := clock-domain)
                 (signature-ref := signature-ref)
                 (rationale := rationale))))
    (unless (handover-approval-attestation? att)
      (error "make-handover-approval-attestation: invalid attestation fields"
             attestation-id approver-role cedar-decision))
    att))

(def ExternalHandoffVerdict.
  (.o (:: self HypotheticalReadOnlyResult.)
      kind: 'agentic-ai-lab.evidence-assessment.external-handoff-verdict.v1
      status: 'rejected
      rejection-reasons: '()
      bound-envelope-digest: ""
      bound-winning-hypothesis-id: ""
      bound-target-branch-id: ""
      bound-attestation-id: ""
      bound-approver-id: ""
      bound-cedar-policy-digest: ""
      bound-clock-domain: ""
      sealed-lineage-signature-digest: ""
      live-lineage-signature-digest: ""
      toctou-lineage-match?: #f
      verdict-digest: ""
      inference-layer-authorized?: #f
      (non-authoritative? (sup)
        (and (sup) (not (.ref self 'inference-layer-authorized?))))
      (json-alist (sup)
        (append
         (list (cons "kind" (symbol->string (.ref self 'kind)))
               (cons "status" (symbol->string (.ref self 'status)))
               (cons "rejection_reasons" (map symbol->string (.ref self 'rejection-reasons)))
               (cons "bound_envelope_digest" (.ref self 'bound-envelope-digest))
               (cons "bound_winning_hypothesis_id" (.ref self 'bound-winning-hypothesis-id))
               (cons "bound_target_branch_id" (.ref self 'bound-target-branch-id))
               (cons "bound_attestation_id" (.ref self 'bound-attestation-id))
               (cons "bound_approver_id" (.ref self 'bound-approver-id))
               (cons "bound_cedar_policy_digest" (.ref self 'bound-cedar-policy-digest))
               (cons "bound_clock_domain" (.ref self 'bound-clock-domain))
               (cons "sealed_lineage_signature_digest"
                     (.ref self 'sealed-lineage-signature-digest))
               (cons "live_lineage_signature_digest"
                     (.ref self 'live-lineage-signature-digest))
               (cons "toctou_lineage_match" (.ref self 'toctou-lineage-match?))
               (cons "verdict_digest" (.ref self 'verdict-digest))
               (cons "inference_layer_authorized" (.ref self 'inference-layer-authorized?)))
         (sup)))))

(def ExternalHandoffVerdictType
  (make-governance-type
   'agentic-ai-lab.evidence-assessment.external-handoff-verdict.v1
   '(status rejection-reasons bound-envelope-digest bound-winning-hypothesis-id
     bound-target-branch-id bound-attestation-id bound-approver-id
     bound-cedar-policy-digest bound-clock-domain sealed-lineage-signature-digest
     live-lineage-signature-digest toctou-lineage-match? verdict-digest
     inference-layer-authorized?)
   (lambda (v)
     (and (if (memq (.ref v 'status) +external-handoff-statuses+) #t #f)
          (list? (.ref v 'rejection-reasons))
          (every (lambda (r) (if (memq r +approval-rejection-reasons+) #t #f))
                 (.ref v 'rejection-reasons))
          (if (eq? (.ref v 'status) 'handoff-ready)
            (and (null? (.ref v 'rejection-reasons))
                 (every (lambda (s) (non-empty-text? (.ref v s)))
                        '(bound-envelope-digest bound-winning-hypothesis-id
                          bound-target-branch-id bound-attestation-id
                          bound-approver-id bound-clock-domain))
                 (eq? (.ref v 'toctou-lineage-match?) #t))
            (and (pair? (.ref v 'rejection-reasons))
                 (every (lambda (s) (string=? (.ref v s) ""))
                        '(bound-envelope-digest bound-winning-hypothesis-id
                          bound-target-branch-id bound-attestation-id))))
          (non-empty-text? (.ref v 'verdict-digest))))))

(def (external-handoff-verdict? v) => :boolean
  (if ((.ref ExternalHandoffVerdictType '.element?) v) #t #f))

;;; ---------------------------------------------------------------------------
;;; 2. Pure Converged Handover Envelope Builder & 8-Guard Approval Gate
;;; ---------------------------------------------------------------------------

(def (%extract-candidate-remediation-proposals (branches : :list)) => :list
  (map (lambda (b)
         (.o (:: @ CandidateRemediationProposal.)
             (branch-id := (.ref b 'branch-id))
             (question := (.ref b 'question))
             (proposer := (.ref b 'proposer))
             (evidence-refs := (.ref b 'evidence-refs))))
       (list-sort (lambda (a b) (string<? (.ref a 'branch-id) (.ref b 'branch-id)))
                  (filter (lambda (b) (eq? (.ref b 'branch-kind) 'destructive-remediation))
                          branches))))

(def (%canonical-summary-sexpr s)
  (map (lambda (slot) (.ref s slot))
       '(hypothesis-id claim status supporting-evidence-ids contradicting-evidence-ids
         strong-contradiction-witnesses stale-lineage-refs open-questions)))

(def (build-converged-handover-envelope
      cursor-result: (cursor-result #f)
      hypotheses: (hypotheses '())
      branches: (branches '())
      evidence-nodes: (evidence-nodes '())
      evidence-seals: (evidence-seals '())
      journal-mutations: (journal-mutations '())
      query-valid-time: (query-valid-time 0)
      query-knowledge-time: (query-knowledge-time 0)
      query-clock-domain: (query-clock-domain +default-hypothesis-bitemporal-clock-domain+)
      policy: (policy DefaultHypothesisBranchMatrixPolicy))
  (unless (and (decision-tree-cursor-result? cursor-result)
               (list? hypotheses) (every competing-hypothesis-spec? hypotheses)
               (list? branches) (every hypothesis-branch-proposal-spec? branches)
               (list? evidence-nodes) (every evidence-lineage-node? evidence-nodes)
               (list? evidence-seals) (every evidence-bitemporal-seal? evidence-seals)
               (list? journal-mutations)
               (every agentic-ai-lab-bitemporal-mutation? journal-mutations)
               (fixnum? query-valid-time) (fx>= query-valid-time 0)
               (fixnum? query-knowledge-time) (fx>= query-knowledge-time 0)
               (non-empty-text? query-clock-domain))
    (error "build-converged-handover-envelope: invalid inputs"))
  (let* ((adj-report (.ref cursor-result 'adjudicated-reconciliation-report))
         (admitted-obs (.ref adj-report 'admitted-observations))
         (merged-reseals (.ref adj-report 'merged-reseals))
         (unresolved-count
          (fx+ (length (.ref adj-report 'unresolved-observation-conflicts))
               (length (.ref adj-report 'reseal-conflicts))))
         (adjudication-count (length (.ref adj-report 'applied-adjudications)))
         (ingested
          (evaluate-observed-resealed-hypothesis-closure
           evidence-nodes journal-mutations hypotheses branches
           observations: admitted-obs reseals: merged-reseals
           query-valid-time: query-valid-time query-knowledge-time: query-knowledge-time
           evidence-seals: evidence-seals query-clock-domain: query-clock-domain
           policy: policy))
         (hyp-views (.ref (.ref (.ref ingested 'closure-result) 'matrix-result) 'hypotheses))
         (cursor-surv-set (make-hash-table)))
    (for-each (lambda (hid) (hash-put! cursor-surv-set hid #t))
              (.ref cursor-result 'remaining-surviving-hypothesis-ids))
    (let-values (((live-invalidated live-sig-digest)
                  (compute-evidence-lineage-invalidated-ids
                   evidence-nodes journal-mutations query-valid-time query-knowledge-time
                   evidence-seals: evidence-seals reseals: merged-reseals
                   query-clock-domain: query-clock-domain)))
      (let* ((summaries
              (map (lambda (hv)
                     (let* ((hid (.ref hv 'hypothesis-id))
                            (base-st (.ref hv 'status))
                            (eff-st (if (and (eq? base-st 'surviving)
                                             (not (hash-key? cursor-surv-set hid)))
                                      'contradicted-with-witness
                                      base-st)))
                       (.o (:: @ CompetingHypothesisHandoverSummary.)
                           (hypothesis-id := hid)
                           (claim := (.ref hv 'claim))
                           (status := eff-st)
                           (supporting-evidence-ids := (.ref hv 'supporting-evidence-ids))
                           (contradicting-evidence-ids := (.ref hv 'contradicting-evidence-ids))
                           (strong-contradiction-witnesses :=
                            (.ref hv 'strong-contradiction-witnesses))
                           (stale-lineage-refs := (.ref hv 'stale-lineage-refs))
                           (open-questions := (.ref hv 'open-questions)))))
                   hyp-views))
             (by-status (lambda (st)
                          (sorted-unique-strings
                           (map (lambda (s) (.ref s 'hypothesis-id))
                                (filter (lambda (s) (eq? (.ref s 'status) st)) summaries)))))
             (surviving-ids (by-status 'surviving))
             (contradicted-ids (by-status 'contradicted-with-witness))
             (invalidated-hyp-ids (by-status 'lineage-invalidated))
             (all-open-questions
              (sorted-unique-strings (append-map (lambda (s) (.ref s 'open-questions)) summaries)))
             (total-oq (foldl (lambda (h acc) (fx+ acc (length (.ref h 'open-questions)))) 0 hypotheses))
             (candidates (%extract-candidate-remediation-proposals branches))
             (cursor-status (.ref cursor-result 'status))
             (lineage-drifted?
              (or (not (equal? (.ref cursor-result 'live-lineage-signature-digest) live-sig-digest))
                  (if (memq 'bitemporal-lineage-drift (.ref cursor-result 'replan-reasons)) #t #f)))
             (reasons
              (append (if (not (eq? cursor-status 'converged)) '(cursor-not-converged) '())
                      (if (not (fx= (length surviving-ids) 1)) '(surviving-not-unique) '())
                      (if (fx> unresolved-count 0) '(unresolved-conflict) '())
                      (if lineage-drifted? '(bitemporal-lineage-drift) '())))
             (ready? (and (null? reasons) (fx= (length surviving-ids) 1)))
             (status (if ready? 'ready-for-approval 'not-converged))
             (winning-id (if ready? (car surviving-ids) ""))
             (env-digest
              (canonical-sha256-digest
               (list 'investigation-handover-envelope.v1 status reasons winning-id
                     surviving-ids contradicted-ids invalidated-hyp-ids
                     (map %canonical-summary-sexpr summaries) total-oq all-open-questions
                     (map (lambda (c) (list (.ref c 'branch-id) (.ref c 'evidence-refs))) candidates)
                     live-invalidated live-sig-digest query-clock-domain cursor-status
                     (.ref cursor-result 'semantic-digest) (.ref cursor-result 'prior-plan-digest)
                     adjudication-count unresolved-count))))
        (.o (:: @ InvestigationHandoverEnvelope.)
            (status := status)
            (not-ready-reasons := reasons)
            (winning-hypothesis-id := winning-id)
            (surviving-hypothesis-ids := surviving-ids)
            (contradicted-hypothesis-ids := contradicted-ids)
            (lineage-invalidated-hypothesis-ids := invalidated-hyp-ids)
            (competing-hypothesis-count := (length summaries))
            (competing-hypothesis-summaries := summaries)
            (open-question-count := total-oq)
            (open-questions := all-open-questions)
            (candidate-proposals := candidates)
            (sealed-invalidated-evidence-ids := live-invalidated)
            (sealed-lineage-signature-digest := live-sig-digest)
            (sealed-clock-domain := query-clock-domain)
            (cursor-status := cursor-status)
            (cursor-semantic-digest := (.ref cursor-result 'semantic-digest))
            (prior-plan-digest := (.ref cursor-result 'prior-plan-digest))
            (adjudication-count := adjudication-count)
            (unresolved-conflict-count := unresolved-count)
            (envelope-digest := env-digest))))))

(def (evaluate-handover-approval-gate
      envelope: (envelope #f)
      attestation: (attestation #f)
      evidence-nodes: (evidence-nodes '())
      evidence-seals: (evidence-seals '())
      journal-mutations: (journal-mutations '())
      reseals: (reseals '())
      query-valid-time: (query-valid-time 0)
      query-knowledge-time: (query-knowledge-time 0)
      query-clock-domain: (query-clock-domain +default-hypothesis-bitemporal-clock-domain+)
      live-unresolved-conflict?: (live-unresolved-conflict? #f))
  (unless (and (investigation-handover-envelope? envelope)
               (handover-approval-attestation? attestation)
               (list? evidence-nodes) (every evidence-lineage-node? evidence-nodes)
               (list? evidence-seals) (every evidence-bitemporal-seal? evidence-seals)
               (list? journal-mutations)
               (every agentic-ai-lab-bitemporal-mutation? journal-mutations)
               (list? reseals) (every evidence-reseal-spec? reseals)
               (fixnum? query-valid-time) (fx>= query-valid-time 0)
               (fixnum? query-knowledge-time) (fx>= query-knowledge-time 0)
               (non-empty-text? query-clock-domain)
               (boolean? live-unresolved-conflict?))
    (error "evaluate-handover-approval-gate: invalid inputs"))
  (let-values (((_live-invalidated live-sig-digest)
                (compute-evidence-lineage-invalidated-ids
                 evidence-nodes journal-mutations query-valid-time query-knowledge-time
                 evidence-seals: evidence-seals reseals: reseals
                 query-clock-domain: query-clock-domain)))
    (let* ((sealed-sig (.ref envelope 'sealed-lineage-signature-digest))
           (toctou-match? (equal? sealed-sig live-sig-digest))
           (candidate-ids (map (lambda (p) (.ref p 'branch-id)) (.ref envelope 'candidate-proposals)))
           (target-bid (.ref attestation 'target-branch-id))
           (reasons
            (append
             (if (not (eq? (.ref envelope 'status) 'ready-for-approval)) '(envelope-not-ready) '())
             (if (or live-unresolved-conflict? (fx> (.ref envelope 'unresolved-conflict-count) 0))
               '(unresolved-conflict) '())
             (if (not toctou-match?) '(bitemporal-toctou-drift) '())
             (if (not (adjudicator-role-eligible? (.ref attestation 'approver-role)))
               '(below-signed-attestation-floor) '())
             (if (not (equal? (.ref attestation 'envelope-digest) (.ref envelope 'envelope-digest)))
               '(envelope-digest-mismatch) '())
             (if (not (member target-bid candidate-ids)) '(target-branch-not-candidate) '())
             (if (not (equal? (.ref attestation 'clock-domain) (.ref envelope 'sealed-clock-domain)))
               '(clock-domain-mismatch) '())
             (if (not (eq? (.ref attestation 'cedar-decision) 'permit)) '(cedar-not-permitted) '())))
           (win-id (.ref envelope 'winning-hypothesis-id))
           (admitted? (and (null? reasons) (non-empty-text? win-id))))
      (if admitted?
        (.o (:: @ ExternalHandoffVerdict.)
            (status := 'handoff-ready)
            (rejection-reasons := '())
            (bound-envelope-digest := (.ref envelope 'envelope-digest))
            (bound-winning-hypothesis-id := win-id)
            (bound-target-branch-id := target-bid)
            (bound-attestation-id := (.ref attestation 'attestation-id))
            (bound-approver-id := (.ref attestation 'approver-id))
            (bound-cedar-policy-digest := (.ref attestation 'cedar-policy-digest))
            (bound-clock-domain := (.ref attestation 'clock-domain))
            (sealed-lineage-signature-digest := sealed-sig)
            (live-lineage-signature-digest := live-sig-digest)
            (toctou-lineage-match? := #t)
            (verdict-digest :=
             (canonical-sha256-digest
              (list 'external-handoff-verdict.v1 'handoff-ready
                    (.ref envelope 'envelope-digest) win-id target-bid
                    (.ref attestation 'attestation-id) (.ref attestation 'approver-id)
                    (.ref attestation 'cedar-policy-digest) (.ref attestation 'clock-domain)
                    sealed-sig live-sig-digest))))
        (let ((effective-reasons (if (null? reasons) '(envelope-not-ready) reasons)))
          (.o (:: @ ExternalHandoffVerdict.)
              (status := 'rejected)
              (rejection-reasons := effective-reasons)
              (sealed-lineage-signature-digest := sealed-sig)
              (live-lineage-signature-digest := live-sig-digest)
              (toctou-lineage-match? := toctou-match?)
              (verdict-digest :=
               (canonical-sha256-digest
                (list 'external-handoff-verdict.v1 'rejected effective-reasons
                      (.ref envelope 'envelope-digest) (.ref attestation 'attestation-id)
                      sealed-sig live-sig-digest)))))))))
