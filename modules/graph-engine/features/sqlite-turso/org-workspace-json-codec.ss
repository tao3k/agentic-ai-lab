;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Three-in-One Unified `json-proto` Wire Codec & Incremental POO Read-Only
;;; WAL RPC Handler Base
;;; (`modules/graph-engine/features/sqlite-turso/org-workspace-json-codec.ss`).
;;;
;;; Consolidates three previously duplicated JSON wire-decoding families onto
;;; canonical Core `:tao3k/yuanxu/modules/json-schema/json-proto`
;;; (`json-proto-datum`) + POO `(Record ...)` Contracts + true incremental POO
;;; prototype composition (`(.+ DefaultProto layer)`):
;;;   1. Conflict Adjudication & Hypothesis Governance Wire Contracts
;;;   2. Bounded Decision-Tree Node & Plan Wire Contracts (enforcing
;;;      read-discriminator purity and anti-tamper `FalseOnly` flags)
;;;   3. Handover Envelope, Candidate Proposal, Summary, & Approval Attestation
;;;      Wire Contracts (enforcing all 8 anti-tamper `FalseOnly` flags)
;;;
;;; Also provides `OrgWorkspaceReadOnlyRpcHandler.`, an incremental POO base
;;; prototype encapsulating read-only SQLite WAL opening/closing, WAL bundle
;;; loading, cached Zone-1 KV-Prefix digest projection, and JSON response
;;; framing so every read-only workspace RPC module extends only its delta.

(import (only-in :clan/poo/object .o .+ .ref .slot? object?)
        (only-in :clan/poo/type Record String Symbol Bool List validate)
        (only-in :std/list/list every)
        (only-in :std/string/misc string-trim)
        (only-in :tao3k/yuanxu/modules/json-schema/json-proto json-proto-datum)
        (only-in :tao3k/agentic-ai-lab/modules/evidence-assessment/hypothesis-governance-base
                 FalseOnly TrueOnly NonEmptyString NonNegInt JsonValue make-enum-type
                 object->json-table)
        (only-in :tao3k/agentic-ai-lab/modules/evidence-assessment/hypothesis-branch-matrix
                 DefaultHypothesisBranchMatrixPolicy)
        (only-in :tao3k/agentic-ai-lab/modules/evidence-assessment/hypothesis-journal-projection
                 +default-hypothesis-bitemporal-clock-domain+)
        (only-in :tao3k/agentic-ai-lab/modules/evidence-assessment/hypothesis-observation-reseal
                 +observation-proposer-roles+)
        (only-in :tao3k/agentic-ai-lab/modules/evidence-assessment/hypothesis-decision-tree
                 +max-decision-tree-depth+
                 +conflict-adjudication-decisions+
                 make-conflict-adjudication
                 BoundedDecisionTreeChild.
                 BoundedDecisionTreeNode.
                 BoundedDecisionTreePlan.
                 decision-tree-all-read-discriminators?)
        (only-in :tao3k/agentic-ai-lab/modules/evidence-assessment/hypothesis-handover-envelope
                 +handover-envelope-statuses+
                 +handover-not-ready-reasons+
                 +cedar-policy-decisions+
                 +approval-rejection-reasons+
                 +external-handoff-statuses+
                 CandidateRemediationProposal.
                 CompetingHypothesisHandoverSummary.
                 InvestigationHandoverEnvelope.
                 ExternalHandoffVerdict.
                 investigation-handover-envelope?
                 external-handoff-verdict?
                 make-handover-approval-attestation)
        (only-in :tao3k/agentic-ai-lab/modules/evidence-assessment/hypothesis-handoff-redemption
                 +external-execution-outcomes+
                 make-external-execution-receipt)
        (only-in :tao3k/agentic-ai-lab/modules/evidence-assessment/hypothesis-tree-cursor
                 +decision-tree-cursor-statuses+)
        (only-in "../../org-context-session.ss"
                 org-context-session->turn-packet)
        "adapter.ss"
        "org-workspace-journal.ss"
        "org-workspace-session-ops.ss"
        "org-workspace-observation-rpc.ss"
        "org-workspace-hypothesis-rpc.ss")

(export json-opt-string-trim
        json-opt-nonneg-int
        json-opt-bool
        json-opt-string-list
        decode-json-proto-into
        ConflictAdjudicationWireContract
        DecisionTreeNodeWireContract
        DecisionTreePlanWireContract
        CandidateProposalWireContract
        CompetingSummaryWireContract
        HandoverEnvelopeWireContract
        HandoverApprovalAttestationWireContract
        ExternalHandoffVerdictWireContract
        ExternalExecutionReceiptWireContract
        decode-json-conflict-adjudication
        decode-json-bounded-decision-tree-node
        decode-json-bounded-decision-tree-plan
        decode-json-candidate-proposal
        decode-json-competing-summary
        decode-json-handover-envelope
        decode-json-handover-approval-attestation
        decode-json-external-handoff-verdict
        decode-json-external-execution-receipt
        OrgWorkspaceReadOnlyRpcHandler.)

;;; ---------------------------------------------------------------------------
;;; 1. Shared Fail-Closed JSON Field Extractors (Single Canonical Owner)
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

;;; ---------------------------------------------------------------------------
;;; 2. Canonical Core `json-proto` Wire Bridge (snake_case -> kebab-case POO)
;;; ---------------------------------------------------------------------------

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

(def (%normalize-wire-hash tbl (key-aliases : :list) (strip-transport? : :boolean))
  (unless (hash-table? tbl)
    (error "Expected JSON object hash-table for json-proto decoding" tbl))
  (let ((out (make-hash-table)))
    (hash-for-each
     (lambda (k v)
       (unless (and strip-transport? (member k +transport-wrapper-keys+))
         (let* ((alias (assoc k key-aliases))
                (target (if alias (cdr alias) (%snake->kebab k))))
           (when (not (eq? v (void)))
             (hash-put! out target (if (string? v) (string-trim v) v))))))
     tbl)
    out))

;;; Decodes a wire JSON hash-table through canonical Core `json-proto-datum`,
;;; composes the resulting partial POO prototype incrementally onto `base-proto`
;;; via `(.+ base-proto layer)`, and validates once against `contract`.
(def (decode-json-proto-into
      contract base-proto raw-tbl
      source: (source "<wire-json>")
      key-aliases: (key-aliases '())
      strip-transport?: (strip-transport? #f))
  (let* ((norm (%normalize-wire-hash raw-tbl key-aliases strip-transport?))
         (layer (json-proto-datum contract norm source: source)))
    (validate contract (.+ base-proto layer))))

;;; ---------------------------------------------------------------------------
;;; 3. Three-in-One Declarative `json-proto` Wire Contracts
;;; ---------------------------------------------------------------------------

(def ProposerRoleType (make-enum-type +observation-proposer-roles+))
(def AdjudicationDecisionType (make-enum-type +conflict-adjudication-decisions+))
(def TreeNodeKindType (make-enum-type '(leaf branch)))
(def ReadDiscriminatorOnlyType (make-enum-type '(read-discriminator)))
(def DestructiveOnlyType (make-enum-type '(destructive-remediation)))
(def HypotheticalOnlyType (make-enum-type '(hypothetical)))
(def HandoverStatusType (make-enum-type +handover-envelope-statuses+))
(def HandoverNotReadyReasonType (make-enum-type +handover-not-ready-reasons+))
(def HypothesisStatusType
  (make-enum-type '(surviving contradicted-with-witness lineage-invalidated)))
(def CursorStatusType (make-enum-type +decision-tree-cursor-statuses+))
(def CedarDecisionType (make-enum-type +cedar-policy-decisions+))

(def +non-auth-wire-aliases+
  '(("wal_mutated" . "wal-mutated?")
    ("favored_path_collapsed" . "favored-path-collapsed?")
    ("missing_claim_likelihood_inferred" . "missing-claim-likelihood-inferred?")
    ("all_nodes_read_discriminators" . "all-nodes-read-discriminators?")
    ("candidate_proposal_only" . "candidate-proposal-only?")
    ("evidence_authenticated" . "authenticates-evidence?")
    ("attribution_established" . "establishes-attribution?")
    ("tool_execution_granted" . "grants-tool-execution?")
    ("action_authorized" . "action-authorized?")
    ("destructive_auto_authorized" . "destructive-auto-authorized?")
    ("runtime_executed" . "runtime-executed?")))

;;; Family 1: Conflict Adjudication Wire Contract
(def ConflictAdjudicationWireContract
  (Record adjudication-id: (list NonEmptyString)
          conflict-digest: (list NonEmptyString)
          adjudicator-role: (list ProposerRoleType)
          decision: (list AdjudicationDecisionType)
          winning-observation-id: (list String optional: #t default: "")
          clock-domain: (list NonEmptyString optional: #t
                              default: +default-hypothesis-bitemporal-clock-domain+)
          adjudicated-valid-time: (list NonNegInt optional: #t default: 0)
          adjudicated-knowledge-time: (list NonNegInt optional: #t default: 0)
          rationale: (list String optional: #t default: "")))

(def (decode-json-conflict-adjudication tbl)
  (let ((rec (decode-json-proto-into
              ConflictAdjudicationWireContract
              (.o winning-observation-id: ""
                  clock-domain: +default-hypothesis-bitemporal-clock-domain+
                  adjudicated-valid-time: 0
                  adjudicated-knowledge-time: 0
                  rationale: "")
              tbl source: "conflict-adjudication")))
    (make-conflict-adjudication
     adjudication-id: (.ref rec 'adjudication-id)
     conflict-digest: (.ref rec 'conflict-digest)
     adjudicator-role: (.ref rec 'adjudicator-role)
     decision: (.ref rec 'decision)
     winning-observation-id: (.ref rec 'winning-observation-id)
     clock-domain: (.ref rec 'clock-domain)
     adjudicated-valid-time: (.ref rec 'adjudicated-valid-time)
     adjudicated-knowledge-time: (.ref rec 'adjudicated-knowledge-time)
     rationale: (.ref rec 'rationale))))

;;; Family 2: Bounded Decision-Tree Node & Plan Wire Contracts
(def DecisionTreeNodeWireContract
  (Record node-kind: (list TreeNodeKindType)
          branch-id: (list String optional: #t default: "")
          branch-kind: (list ReadDiscriminatorOnlyType optional: #t default: 'read-discriminator)
          step-cost: (list NonNegInt optional: #t default: 0)
          cumulative-cost: (list NonNegInt optional: #t default: 0)
          depth: (list NonNegInt optional: #t default: 0)
          remaining-surviving-count: (list NonNegInt optional: #t default: 0)
          surviving-hypothesis-ids: (list (List NonEmptyString) optional: #t default: '())
          worst-case-remaining-surviving: (list NonNegInt optional: #t default: 0)
          best-case-remaining-surviving: (list NonNegInt optional: #t default: 0)
          worst-case-total-cost: (list NonNegInt optional: #t default: 0)
          children: (list (List JsonValue) optional: #t default: '())))

(def (decode-json-bounded-decision-tree-node tbl)
  (let* ((base (decode-json-proto-into
                DecisionTreeNodeWireContract
                BoundedDecisionTreeNode.
                tbl source: "decision-tree-node"))
         (nkind (.ref base 'node-kind))
         (bid (.ref base 'branch-id))
         (raw-children (.ref base 'children))
         (decoded-children
          (map (lambda (ch)
                 (unless (hash-table? ch)
                   (error "decision tree child must be a JSON object" ch))
                 (let ((po (json-opt-string-trim ch "predicted_outcome" ""))
                       (st (and (hash-key? ch "subtree") (hash-ref ch "subtree"))))
                   (when (string-empty? po)
                     (error "decision tree child requires non-empty predicted_outcome" ch))
                   (unless (hash-table? st)
                     (error "decision tree child requires JSON object subtree" ch))
                   (.o (:: @ BoundedDecisionTreeChild.)
                       (predicted-outcome := po)
                       (subtree := (decode-json-bounded-decision-tree-node st)))))
               raw-children)))
    (when (and (eq? nkind 'branch) (string-empty? bid))
      (error "branch decision tree node requires non-empty branch_id" tbl))
    (when (and (eq? nkind 'leaf) (not (null? decoded-children)))
      (error "leaf decision tree node must not have children" tbl))
    (let ((node (.+ base (.o (children := decoded-children)
                             (remaining-surviving-count :=
                              (let ((n (.ref base 'remaining-surviving-count)))
                                (if (fx> n 0) n (length (.ref base 'surviving-hypothesis-ids)))))))))
      (unless (decision-tree-all-read-discriminators? node)
        (error "Fail-closed: decoded decision tree node violates read-discriminator purity" tbl))
      node)))

(def DecisionTreePlanWireContract
  (Record replay-scope: (list HypotheticalOnlyType optional: #t default: 'hypothetical)
          wal-mutated?: (list FalseOnly optional: #t default: #f)
          requested-max-depth: (list NonNegInt optional: #t default: 1)
          effective-max-depth: (list NonNegInt optional: #t default: 1)
          initial-surviving-hypothesis-ids: (list (List NonEmptyString) optional: #t default: '())
          initial-surviving-count: (list NonNegInt optional: #t default: 0)
          recommended-first-branch-id: (list String optional: #t default: "")
          tree-depth: (list NonNegInt optional: #t default: 0)
          worst-case-remaining-surviving: (list NonNegInt optional: #t default: 0)
          best-case-remaining-surviving: (list NonNegInt optional: #t default: 0)
          guaranteed-eliminated-count: (list NonNegInt optional: #t default: 0)
          worst-case-total-cost: (list NonNegInt optional: #t default: 0)
          all-nodes-read-discriminators?: (list TrueOnly optional: #t default: #t)
          excluded-destructive-branch-ids: (list (List NonEmptyString) optional: #t default: '())
          root-node: (list JsonValue)
          adjudicated-reconciliation: (list JsonValue optional: #t default: #f)
          invalidated-evidence-ids: (list (List NonEmptyString) optional: #t default: '())
          lineage-signature-digest: (list String optional: #t default: "")
          favored-path-collapsed?: (list FalseOnly optional: #t default: #f)
          missing-claim-likelihood-inferred?: (list FalseOnly optional: #t default: #f)
          semantic-digest: (list NonEmptyString)
          authenticates-evidence?: (list FalseOnly optional: #t default: #f)
          establishes-attribution?: (list FalseOnly optional: #t default: #f)
          grants-tool-execution?: (list FalseOnly optional: #t default: #f)
          action-authorized?: (list FalseOnly optional: #t default: #f)
          runtime-executed?: (list FalseOnly optional: #t default: #f)))

(def (decode-json-bounded-decision-tree-plan tbl)
  (let* ((base (decode-json-proto-into
                DecisionTreePlanWireContract
                BoundedDecisionTreePlan.
                tbl
                source: "decision-tree-plan"
                key-aliases: +non-auth-wire-aliases+
                strip-transport?: #t))
         (raw-root (.ref base 'root-node))
         (_ (unless (hash-table? raw-root)
              (error "prior_plan requires JSON object root_node" tbl)))
         (root (decode-json-bounded-decision-tree-node raw-root))
         (eff-d (.ref base 'effective-max-depth))
         (t-depth (.ref base 'tree-depth)))
    (when (fx> eff-d +max-decision-tree-depth+)
      (error "Fail-closed: prior_plan effective_max_depth exceeds cap" eff-d))
    (when (fx> t-depth eff-d)
      (error "Fail-closed: prior_plan tree_depth exceeds effective_max_depth" t-depth eff-d))
    (.+ base (.o (root-node := root)
                 (tree-depth := (if (fx> t-depth 0) t-depth (.ref root 'depth)))))))

;;; Family 3: Handover Envelope, Candidate Proposal, Summary, & Approval Attestation
(def CandidateProposalWireContract
  (Record branch-id: (list NonEmptyString)
          question: (list NonEmptyString)
          proposer: (list NonEmptyString)
          branch-kind: (list DestructiveOnlyType)
          evidence-refs: (list (List NonEmptyString) optional: #t default: '())
          candidate-proposal-only?: (list TrueOnly optional: #t default: #t)
          action-authorized?: (list FalseOnly optional: #t default: #f)
          runtime-executed?: (list FalseOnly optional: #t default: #f)))

(def (decode-json-candidate-proposal tbl)
  (decode-json-proto-into
   CandidateProposalWireContract
   CandidateRemediationProposal.
   tbl
   source: "candidate-proposal"
   key-aliases: +non-auth-wire-aliases+))

(def CompetingSummaryWireContract
  (Record hypothesis-id: (list NonEmptyString)
          claim: (list NonEmptyString)
          status: (list HypothesisStatusType)
          supporting-evidence-ids: (list (List NonEmptyString) optional: #t default: '())
          contradicting-evidence-ids: (list (List NonEmptyString) optional: #t default: '())
          strong-contradiction-witnesses: (list (List NonEmptyString) optional: #t default: '())
          stale-lineage-refs: (list (List NonEmptyString) optional: #t default: '())
          open-questions: (list (List NonEmptyString) optional: #t default: '())))

(def (decode-json-competing-summary tbl)
  (decode-json-proto-into
   CompetingSummaryWireContract
   CompetingHypothesisHandoverSummary.
   tbl
   source: "competing-hypothesis-summary"))

(def HandoverEnvelopeWireContract
  (Record kind: (list Symbol optional: #t
                      default: 'agentic-ai-lab.evidence-assessment.investigation-handover-envelope.v1)
          scope: (list HypotheticalOnlyType optional: #t default: 'hypothetical)
          wal-mutated?: (list FalseOnly optional: #t default: #f)
          status: (list HandoverStatusType)
          not-ready-reasons: (list (List HandoverNotReadyReasonType) optional: #t default: '())
          winning-hypothesis-id: (list String optional: #t default: "")
          surviving-hypothesis-ids: (list (List NonEmptyString) optional: #t default: '())
          contradicted-hypothesis-ids: (list (List NonEmptyString) optional: #t default: '())
          lineage-invalidated-hypothesis-ids: (list (List NonEmptyString) optional: #t default: '())
          competing-hypothesis-count: (list NonNegInt optional: #t default: 0)
          competing-hypothesis-summaries: (list (List JsonValue) optional: #t default: '())
          open-question-count: (list NonNegInt optional: #t default: 0)
          open-questions: (list (List NonEmptyString) optional: #t default: '())
          candidate-proposals: (list (List JsonValue) optional: #t default: '())
          sealed-invalidated-evidence-ids: (list (List NonEmptyString) optional: #t default: '())
          sealed-lineage-signature-digest: (list NonEmptyString)
          sealed-clock-domain: (list NonEmptyString optional: #t
                                     default: +default-hypothesis-bitemporal-clock-domain+)
          cursor-status: (list CursorStatusType optional: #t default: 'on-track)
          cursor-semantic-digest: (list String optional: #t default: "")
          prior-plan-digest: (list String optional: #t default: "")
          adjudication-count: (list NonNegInt optional: #t default: 0)
          unresolved-conflict-count: (list NonNegInt optional: #t default: 0)
          envelope-digest: (list NonEmptyString)
          favored-path-collapsed?: (list FalseOnly optional: #t default: #f)
          authenticates-evidence?: (list FalseOnly optional: #t default: #f)
          establishes-attribution?: (list FalseOnly optional: #t default: #f)
          grants-tool-execution?: (list FalseOnly optional: #t default: #f)
          action-authorized?: (list FalseOnly optional: #t default: #f)
          destructive-auto-authorized?: (list FalseOnly optional: #t default: #f)
          runtime-executed?: (list FalseOnly optional: #t default: #f)))

(def (decode-json-handover-envelope tbl)
  (let* ((base (decode-json-proto-into
                HandoverEnvelopeWireContract
                InvestigationHandoverEnvelope.
                tbl
                source: "handover-envelope"
                key-aliases: +non-auth-wire-aliases+
                strip-transport?: #t))
         (sums (map decode-json-competing-summary (.ref base 'competing-hypothesis-summaries)))
         (cands (map decode-json-candidate-proposal (.ref base 'candidate-proposals)))
         (env (.+ base (.o (kind := 'agentic-ai-lab.evidence-assessment.investigation-handover-envelope.v1)
                           (competing-hypothesis-count := (length sums))
                           (competing-hypothesis-summaries := sums)
                           (candidate-proposals := cands)))))
    (unless (investigation-handover-envelope? env)
      (error "Decoded JSON envelope failed InvestigationHandoverEnvelopeType validation" tbl))
    env))

(def HandoverApprovalAttestationWireContract
  (Record attestation-id: (list NonEmptyString)
          envelope-digest: (list NonEmptyString)
          target-branch-id: (list NonEmptyString)
          approver-id: (list NonEmptyString)
          approver-role: (list ProposerRoleType optional: #t default: 'signed-attestation)
          cedar-decision: (list CedarDecisionType optional: #t default: 'absent)
          cedar-policy-digest: (list String optional: #t default: "")
          clock-domain: (list NonEmptyString optional: #t
                              default: +default-hypothesis-bitemporal-clock-domain+)
          signature-ref: (list String optional: #t default: "")
          rationale: (list String optional: #t default: "")))

(def (decode-json-handover-approval-attestation tbl)
  (let ((rec (decode-json-proto-into
              HandoverApprovalAttestationWireContract
              (.o approver-role: 'signed-attestation
                  cedar-decision: 'absent
                  cedar-policy-digest: ""
                  clock-domain: +default-hypothesis-bitemporal-clock-domain+
                  signature-ref: ""
                  rationale: "")
              tbl source: "handover-approval-attestation")))
    (make-handover-approval-attestation
     (.ref rec 'attestation-id)
     (.ref rec 'envelope-digest)
     (.ref rec 'target-branch-id)
     (.ref rec 'approver-id)
     approver-role: (.ref rec 'approver-role)
     cedar-decision: (.ref rec 'cedar-decision)
     cedar-policy-digest: (.ref rec 'cedar-policy-digest)
     clock-domain: (.ref rec 'clock-domain)
     signature-ref: (.ref rec 'signature-ref)
     rationale: (.ref rec 'rationale))))

;;; ---------------------------------------------------------------------------
;;; 3b. External Handoff Verdict & Execution Receipt Wire Contracts (Slice 85)
;;; ---------------------------------------------------------------------------

(def ExternalHandoffStatusType (make-enum-type +external-handoff-statuses+))
(def ApprovalRejectionReasonType (make-enum-type +approval-rejection-reasons+))
(def ExternalExecutionOutcomeType (make-enum-type +external-execution-outcomes+))

(def ExternalHandoffVerdictWireContract
  (Record kind: (list Symbol optional: #t)
          status: (list ExternalHandoffStatusType)
          rejection-reasons: (list (List ApprovalRejectionReasonType) optional: #t default: '())
          bound-envelope-digest: (list String optional: #t default: "")
          bound-winning-hypothesis-id: (list String optional: #t default: "")
          bound-target-branch-id: (list String optional: #t default: "")
          bound-attestation-id: (list String optional: #t default: "")
          bound-approver-id: (list String optional: #t default: "")
          bound-cedar-policy-digest: (list String optional: #t default: "")
          bound-clock-domain: (list String optional: #t default: "")
          sealed-lineage-signature-digest: (list String optional: #t default: "")
          live-lineage-signature-digest: (list String optional: #t default: "")
          toctou-lineage-match: (list Bool optional: #t default: #f)
          verdict-digest: (list NonEmptyString)
          scope: (list Symbol optional: #t default: 'hypothetical)
          wal-mutated: (list FalseOnly optional: #t default: #f)
          favored-path-collapsed: (list FalseOnly optional: #t default: #f)
          action-authorized: (list FalseOnly optional: #t default: #f)
          runtime-executed: (list FalseOnly optional: #t default: #f)
          destructive-auto-authorized: (list FalseOnly optional: #t default: #f)
          inference-layer-authorized: (list FalseOnly optional: #t default: #f)
          evidence-authenticated: (list FalseOnly optional: #t default: #f)
          attribution-established: (list FalseOnly optional: #t default: #f)
          tool-execution-granted: (list FalseOnly optional: #t default: #f)))

(def (decode-json-external-handoff-verdict tbl)
  (let* ((base (decode-json-proto-into
                ExternalHandoffVerdictWireContract
                ExternalHandoffVerdict.
                tbl source: "external-handoff-verdict"))
         (verdict (.+ base
                      (.o (kind := 'agentic-ai-lab.evidence-assessment.external-handoff-verdict.v1)
                          (toctou-lineage-match? := (.ref base 'toctou-lineage-match))))))
    (unless (external-handoff-verdict? verdict)
      (error "Decoded JSON verdict failed ExternalHandoffVerdictType validation" tbl))
    verdict))

(def ExternalExecutionReceiptWireContract
  (Record kind: (list Symbol optional: #t)
          receipt-id: (list NonEmptyString)
          receipt-digest: (list String optional: #t default: "")
          ticket-digest: (list NonEmptyString)
          envelope-digest: (list NonEmptyString)
          winning-hypothesis-id: (list NonEmptyString)
          target-branch-id: (list NonEmptyString)
          attestation-id: (list NonEmptyString)
          executor-id: (list NonEmptyString)
          executor-role: (list ProposerRoleType optional: #t default: 'signed-attestation)
          cedar-decision: (list CedarDecisionType optional: #t default: 'absent)
          cedar-policy-digest: (list String optional: #t default: "")
          clock-domain: (list NonEmptyString optional: #t
                              default: +default-hypothesis-bitemporal-clock-domain+)
          execution-time: (list NonNegInt optional: #t default: 0)
          outcome: (list ExternalExecutionOutcomeType optional: #t default: 'succeeded)
          signature-ref: (list String optional: #t default: "")
          summary: (list String optional: #t default: "")
          evidence-authenticated: (list FalseOnly optional: #t default: #f)
          attribution-established: (list FalseOnly optional: #t default: #f)
          tool-execution-granted: (list FalseOnly optional: #t default: #f)))

(def (decode-json-external-execution-receipt tbl)
  (let ((rec (decode-json-proto-into
              ExternalExecutionReceiptWireContract
              (.o receipt-digest: ""
                  executor-role: 'signed-attestation
                  cedar-decision: 'absent
                  cedar-policy-digest: ""
                  clock-domain: +default-hypothesis-bitemporal-clock-domain+
                  execution-time: 0
                  outcome: 'succeeded
                  signature-ref: ""
                  summary: "")
              tbl source: "external-execution-receipt")))
    (make-external-execution-receipt
     (.ref rec 'receipt-id)
     (.ref rec 'ticket-digest)
     (.ref rec 'envelope-digest)
     (.ref rec 'winning-hypothesis-id)
     (.ref rec 'target-branch-id)
     (.ref rec 'attestation-id)
     (.ref rec 'executor-id)
     executor-role: (.ref rec 'executor-role)
     cedar-decision: (.ref rec 'cedar-decision)
     cedar-policy-digest: (.ref rec 'cedar-policy-digest)
     clock-domain: (.ref rec 'clock-domain)
     execution-time: (.ref rec 'execution-time)
     outcome: (.ref rec 'outcome)
     signature-ref: (.ref rec 'signature-ref)
     summary: (.ref rec 'summary)
     receipt-digest: (let ((d (.ref rec 'receipt-digest)))
                       (if (> (string-length d) 0) d #f)))))

;;; ---------------------------------------------------------------------------
;;; 4. Incremental POO Read-Only WAL RPC Handler Base Prototype
;;; ---------------------------------------------------------------------------

(def OrgWorkspaceReadOnlyRpcHandler.
  (.o (:: self)
      command-name: ""
      decode-array:
      (lambda (req key decoder)
        (let ((raw (if (hash-key? req key) (hash-ref req key) '())))
          (unless (list? raw)
            (error (string-append "Expected JSON array field: " key) raw))
          (map decoder raw)))
      load-wal-context:
      (lambda (entry-path journal req)
        (let* ((qvt (json-opt-nonneg-int req "query_valid_time" 0))
               (qkt (json-opt-nonneg-int req "query_knowledge_time" 0))
               (qdom (json-opt-string-trim req "query_clock_domain"
                                           +default-hypothesis-bitemporal-clock-domain+))
               (dec (.ref self 'decode-array))
               (nodes (dec req "evidence_nodes" decode-json-evidence-lineage-node))
               (hyps (dec req "hypotheses" decode-json-competing-hypothesis))
               (branches (dec req "branches" decode-json-hypothesis-branch-proposal))
               (seals (dec req "evidence_seals" decode-json-evidence-bitemporal-seal))
               (inline-obs (dec req "observations" decode-json-discriminator-observation))
               (inline-reseals (dec req "evidence_reseals" decode-json-evidence-reseal))
               (inline-adjs (dec req "adjudications" decode-json-conflict-adjudication))
               (pol (if (hash-key? req "policy")
                      (decode-json-hypothesis-matrix-policy (hash-ref req "policy"))
                      DefaultHypothesisBranchMatrixPolicy))
               (costs (decode-json-branch-costs req "branch_costs"))
               (extra-muts (decode-json-extra-bitemporal-mutations req "extra_mutations"))
               ;; Strictly READ-ONLY WAL inspection: ZERO writes to SQLite!
               (j-muts (if journal (load-journal-entry-mutations journal entry-path) '()))
               (j-obs (if journal (load-journal-entry-observations journal entry-path) '()))
               (j-reseals (if journal (load-journal-entry-evidence-reseals journal entry-path) '()))
               (j-adjs (if journal (load-journal-entry-conflict-adjudications journal entry-path) '())))
          (.o (qvt := qvt)
              (qkt := qkt)
              (qdom := qdom)
              (nodes := nodes)
              (hyps := hyps)
              (branches := branches)
              (seals := seals)
              (policy := pol)
              (costs := costs)
              (all-muts := (append j-muts extra-muts))
              (all-obs := (append j-obs inline-obs))
              (all-reseals := (append j-reseals inline-reseals))
              (all-adjs := (append j-adjs inline-adjs)))))
      compute-zone1-digest:
      (lambda (workspace-root entry-path journal ctx session-cache)
        (if (and (string? workspace-root)
                 (not (string-empty? (string-trim workspace-root))))
          (let* ((j-atts (if journal (load-journal-entry-attestations journal entry-path) '()))
                 (sess (open-org-workspace-session
                        workspace-root entry-path
                        external-attestations: j-atts
                        query-valid-time: (.ref ctx 'qvt)
                        query-knowledge-time: (.ref ctx 'qkt)
                        bitemporal-mutations: (.ref ctx 'all-muts)
                        ledger-mode: 'journal
                        cut: 1
                        session-cache: session-cache))
                 (bpkt (org-context-session->turn-packet sess)))
            (.ref bpkt 'zone1-prefix-digest))
          ""))
      frame-result:
      (lambda (res workspace-root entry-path journal ctx session-cache . extra-pairs)
        (let ((jtbl (object->json-table res))
              (z1 ((.ref self 'compute-zone1-digest)
                   workspace-root entry-path journal ctx session-cache)))
          (hash-put! jtbl "ok" #t)
          (hash-put! jtbl "command" (.ref self 'command-name))
          (hash-put! jtbl "query_valid_time" (.ref ctx 'qvt))
          (hash-put! jtbl "query_knowledge_time" (.ref ctx 'qkt))
          (hash-put! jtbl "query_clock_domain" (.ref ctx 'qdom))
          (hash-put! jtbl "zone1_prefix_digest" z1)
          (for-each (lambda (p) (hash-put! jtbl (car p) (cdr p))) extra-pairs)
          (values res jtbl (encode-host-json jtbl))))
      dispatch:
      (lambda (req session-cache)
        (let ((entry (json-opt-string-trim req "entry_path" ""))
              (db-path (json-opt-string-trim req "journal_db" ""))
              (ws (json-opt-string-trim req "workspace_root" "")))
          (when (string-empty? entry)
            (error "Missing required non-empty JSON string field: entry_path"))
          (when (string-empty? db-path)
            (error "Missing required non-empty JSON string field: journal_db"))
          (let ((j (durable-trunk-open db-path)))
            (try
             (let-values (((_res jtbl _jstr)
                           ((.ref self 'handle) ws entry j req session-cache)))
               jtbl)
             (finally (durable-trunk-close! j))))))))
