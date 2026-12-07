;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Pure POO Counterfactual Read-Discriminator What-If Fork Simulation &
;;; Multi-Investigator Concurrent Observation / Evidence Re-Seal Conflict Engine
;;; (`modules/evidence-assessment/hypothesis-counterfactual-fork.ss`,
;;;  Lean 4 Slice 81).
;;;
;;; Boundary & Core Invariants (AGENTS.md Core Invariant #7 + Slice 81):
;;;   1. 100% pure Scheme / POO — ZERO SQLite, ZERO disk I/O, ZERO eval, ZERO
;;;      silent exception swallowing. Directly composes with
;;;      `hypothesis-branch-matrix.ss`, `hypothesis-journal-projection.ss`, and
;;;      `hypothesis-observation-reseal.ss`.
;;;   2. Fail-closed counterfactual fork isolation:
;;;      - Rejects `'destructive-remediation` forks fail-closed.
;;;      - Simulates every candidate outcome of a `'read-discriminator` branch
;;;        strictly in `'hypothetical` scope with `wal-mutated?: #f`.
;;;      - Preserves ALL competing hypotheses 1-to-1 (`favored-path-collapsed?: #f`).
;;;      - 100% invariant to `missing-claim-count` and `model-fit-score`.
;;;   3. Symmetric fail-closed multi-investigator concurrent conflict governance:
;;;      - Detects disagreeing `observed-value`s on the same
;;;        `(branch-id, clock-domain, observed-valid-time)` symmetrically and
;;;        quarantines BOTH conflicting observations as open conflicts rather
;;;        than silently overwriting or collapsing hypotheses.
;;;      - Merges compatible concurrent evidence re-seals commutatively via
;;;        pointwise `(max valid-time, max knowledge-time)` and quarantines
;;;        subject/clock-domain mismatches fail-closed.
;;;   4. Unconditional non-authority (`authenticates-evidence?: #f`,
;;;      `establishes-attribution?: #f`, `grants-tool-execution?: #f`,
;;;      `authorizes-effect?: #f`, `runtime-executed?: #f`,
;;;      `action-authorized?: #f`, `wal-mutated?: #f`).

(import (only-in :clan/poo/object .o .ref)
        (only-in :std/list/list delete-duplicates/hash every filter foldl)
        "hypothesis-governance-base.ss"
        "hypothesis-branch-matrix.ss"
        "hypothesis-journal-projection.ss"
        "hypothesis-observation-reseal.ss")

(export ConcurrentObservationConflict.
        ConcurrentObservationConflictType
        concurrent-observation-conflict?
        ConcurrentResealConflict.
        ConcurrentResealConflictType
        concurrent-reseal-conflict?
        ConcurrentReconciliationReport.
        ConcurrentReconciliationReportType
        concurrent-reconciliation-report?
        CounterfactualOutcomeProjection.
        CounterfactualOutcomeProjectionType
        counterfactual-outcome-projection?
        CounterfactualDiscriminatorForkResult.
        CounterfactualDiscriminatorForkResultType
        counterfactual-discriminator-fork-result?
        observations-conflict?
        reseals-compatible?
        merge-compatible-evidence-reseals
        audit-and-reconcile-concurrent-observations-and-reseals
        simulate-read-discriminator-counterfactual-fork
        rank-counterfactual-read-discriminators)

(def %text? non-empty-text?)
(def %digest canonical-sha256-digest)

(def (%branch-cost-of branch-id branch-costs) => :fixnum
  (let ((entry (assoc branch-id branch-costs)))
    (if (and entry (fixnum? (cdr entry)) (fx>= (cdr entry) 0)) (cdr entry) 1)))

;;; ---------------------------------------------------------------------------
;;; 1. Incrementally Inherited POO Prototypes & Types
;;; ---------------------------------------------------------------------------

(def ConcurrentObservationConflict.
  (.o (:: self NonAuthoritativeObject.)
      kind: 'agentic-ai-lab.evidence-assessment.concurrent-observation-conflict.v1
      branch-id: ""
      clock-domain: +default-hypothesis-bitemporal-clock-domain+
      observed-valid-time: 0
      observation-id-a: ""
      observed-value-a: ""
      observation-id-b: ""
      observed-value-b: ""
      reason: 'disagreeing-observed-values
      quarantined?: #t
      digest: ""
      json-alist:
      (list (cons "branch_id" (.ref self 'branch-id))
            (cons "clock_domain" (.ref self 'clock-domain))
            (cons "observed_valid_time" (.ref self 'observed-valid-time))
            (cons "observation_id_a" (.ref self 'observation-id-a))
            (cons "observed_value_a" (.ref self 'observed-value-a))
            (cons "observation_id_b" (.ref self 'observation-id-b))
            (cons "observed_value_b" (.ref self 'observed-value-b))
            (cons "reason" (symbol->string (.ref self 'reason)))
            (cons "quarantined" (.ref self 'quarantined?))
            (cons "digest" (.ref self 'digest)))))

(def ConcurrentObservationConflictType
  (make-governance-type
   'agentic-ai-lab.evidence-assessment.concurrent-observation-conflict.v1
   '(branch-id clock-domain observed-valid-time observation-id-a observed-value-a
     observation-id-b observed-value-b reason quarantined? digest)
   (lambda (v)
     (and (every (lambda (s) (non-empty-text? (.ref v s)))
                 '(branch-id clock-domain observation-id-a observed-value-a
                   observation-id-b observed-value-b digest))
          (fixnum? (.ref v 'observed-valid-time))
          (boolean? (.ref v 'quarantined?))))))

(def (concurrent-observation-conflict? v) => :boolean
  (if ((.ref ConcurrentObservationConflictType '.element?) v) #t #f))

(def ConcurrentResealConflict.
  (.o (:: self NonAuthoritativeObject.)
      kind: 'agentic-ai-lab.evidence-assessment.concurrent-reseal-conflict.v1
      evidence-id: ""
      reseal-id-a: ""
      reseal-id-b: ""
      subject-a: ""
      subject-b: ""
      clock-domain-a: ""
      clock-domain-b: ""
      reason: 'incompatible-concurrent-reseals
      quarantined?: #t
      digest: ""
      json-alist:
      (list (cons "evidence_id" (.ref self 'evidence-id))
            (cons "reseal_id_a" (.ref self 'reseal-id-a))
            (cons "reseal_id_b" (.ref self 'reseal-id-b))
            (cons "subject_a" (.ref self 'subject-a))
            (cons "subject_b" (.ref self 'subject-b))
            (cons "clock_domain_a" (.ref self 'clock-domain-a))
            (cons "clock_domain_b" (.ref self 'clock-domain-b))
            (cons "reason" (symbol->string (.ref self 'reason)))
            (cons "quarantined" (.ref self 'quarantined?))
            (cons "digest" (.ref self 'digest)))))

(def ConcurrentResealConflictType
  (make-governance-type
   'agentic-ai-lab.evidence-assessment.concurrent-reseal-conflict.v1
   '(evidence-id reseal-id-a reseal-id-b subject-a subject-b
     clock-domain-a clock-domain-b reason quarantined? digest)
   (lambda (v)
     (and (every (lambda (s) (non-empty-text? (.ref v s)))
                 '(evidence-id reseal-id-a reseal-id-b digest))
          (boolean? (.ref v 'quarantined?))))))

(def (concurrent-reseal-conflict? v) => :boolean
  (if ((.ref ConcurrentResealConflictType '.element?) v) #t #f))

(def ConcurrentReconciliationReport.
  (.o (:: self ReadOnlyGovernanceArtifact.)
      kind: 'agentic-ai-lab.evidence-assessment.concurrent-reconciliation-report.v1
      admitted-observations: '()
      quarantined-observation-ids: '()
      observation-conflicts: '()
      merged-reseals: '()
      quarantined-reseal-ids: '()
      reseal-conflicts: '()
      conflict-free?: #t
      silent-conflict-overwritten?: #f
      wal-mutated?: #f
      semantic-digest: ""
      (non-authoritative? (sup)
        (and (sup)
             (not (.ref self 'silent-conflict-overwritten?))
             (not (.ref self 'wal-mutated?))))
      (json-alist (sup)
        (append
         (list (cons "conflict_free" (.ref self 'conflict-free?))
               (cons "silent_conflict_overwritten" (.ref self 'silent-conflict-overwritten?))
               (cons "wal_mutated" (.ref self 'wal-mutated?))
               (cons "admitted_observation_ids"
                     (map (lambda (o) (.ref o 'observation-id))
                          (.ref self 'admitted-observations)))
               (cons "quarantined_observation_ids" (.ref self 'quarantined-observation-ids))
               (cons "observation_conflicts"
                     (map object->json-table (.ref self 'observation-conflicts)))
               (cons "merged_reseal_ids"
                     (map (lambda (r) (.ref r 'reseal-id)) (.ref self 'merged-reseals)))
               (cons "quarantined_reseal_ids" (.ref self 'quarantined-reseal-ids))
               (cons "reseal_conflicts"
                     (map object->json-table (.ref self 'reseal-conflicts)))
               (cons "semantic_digest" (.ref self 'semantic-digest)))
         (sup)))))

(def ConcurrentReconciliationReportType
  (make-governance-type
   'agentic-ai-lab.evidence-assessment.concurrent-reconciliation-report.v1
   '(admitted-observations quarantined-observation-ids observation-conflicts
     merged-reseals quarantined-reseal-ids reseal-conflicts conflict-free?
     silent-conflict-overwritten? wal-mutated? semantic-digest)
   (lambda (v)
     (every (lambda (s) (list? (.ref v s)))
            '(admitted-observations observation-conflicts merged-reseals reseal-conflicts)))))

(def (concurrent-reconciliation-report? v) => :boolean
  (if ((.ref ConcurrentReconciliationReportType '.element?) v) #t #f))

(def CounterfactualOutcomeProjection.
  (.o (:: self ReadOnlyGovernanceArtifact.)
      kind: 'agentic-ai-lab.evidence-assessment.counterfactual-outcome-projection.v1
      branch-id: ""
      simulated-outcome: ""
      replay-scope: 'hypothetical
      wal-mutated?: #f
      surviving-hypothesis-ids: '()
      contradicted-hypothesis-ids: '()
      lineage-invalidated-hypothesis-ids: '()
      eliminated-hypothesis-ids: '()
      surviving-count: 0
      contradicted-count: 0
      lineage-invalidated-count: 0
      eliminated-count: 0
      closure-result: #f
      semantic-digest: ""
      (non-authoritative? (sup)
        (and (sup)
             (eq? (.ref self 'replay-scope) 'hypothetical)
             (not (.ref self 'wal-mutated?))))
      (json-alist (sup)
        (append
         (list (cons "branch_id" (.ref self 'branch-id))
               (cons "simulated_outcome" (.ref self 'simulated-outcome))
               (cons "replay_scope" (symbol->string (.ref self 'replay-scope)))
               (cons "wal_mutated" (.ref self 'wal-mutated?))
               (cons "surviving_hypothesis_ids" (.ref self 'surviving-hypothesis-ids))
               (cons "contradicted_hypothesis_ids" (.ref self 'contradicted-hypothesis-ids))
               (cons "lineage_invalidated_hypothesis_ids"
                     (.ref self 'lineage-invalidated-hypothesis-ids))
               (cons "eliminated_hypothesis_ids" (.ref self 'eliminated-hypothesis-ids))
               (cons "surviving_count" (.ref self 'surviving-count))
               (cons "contradicted_count" (.ref self 'contradicted-count))
               (cons "lineage_invalidated_count" (.ref self 'lineage-invalidated-count))
               (cons "eliminated_count" (.ref self 'eliminated-count))
               (cons "semantic_digest" (.ref self 'semantic-digest)))
         (sup)))))

(def CounterfactualOutcomeProjectionType
  (make-governance-type
   'agentic-ai-lab.evidence-assessment.counterfactual-outcome-projection.v1
   '(branch-id simulated-outcome replay-scope wal-mutated?
     surviving-hypothesis-ids contradicted-hypothesis-ids
     lineage-invalidated-hypothesis-ids eliminated-hypothesis-ids
     surviving-count contradicted-count lineage-invalidated-count
     eliminated-count closure-result semantic-digest)
   (lambda (v)
     (and (non-empty-text? (.ref v 'branch-id))
          (non-empty-text? (.ref v 'simulated-outcome))))))

(def (counterfactual-outcome-projection? v) => :boolean
  (if ((.ref CounterfactualOutcomeProjectionType '.element?) v) #t #f))

(def CounterfactualDiscriminatorForkResult.
  (.o (:: self ReadOnlyGovernanceArtifact.)
      kind: 'agentic-ai-lab.evidence-assessment.counterfactual-discriminator-fork.v1
      branch-id: ""
      branch-kind: 'read-discriminator
      observation-cost: 1
      replay-scope: 'hypothetical
      wal-mutated?: #f
      initial-surviving-hypothesis-ids: '()
      initial-surviving-count: 0
      outcome-projections: '()
      worst-case-remaining-surviving: 0
      best-case-remaining-surviving: 0
      guaranteed-eliminated-count: 0
      concurrent-conflict-report: #f
      missing-claim-likelihood-inferred?: #f
      destructive-fork-rejected?: #t
      semantic-digest: ""
      (non-authoritative? (sup)
        (and (sup)
             (eq? (.ref self 'replay-scope) 'hypothetical)
             (not (.ref self 'wal-mutated?))
             (not (.ref self 'missing-claim-likelihood-inferred?))
             (eq? (.ref self 'destructive-fork-rejected?) #t)))
      (json-alist (sup)
        (append
         (list (cons "branch_id" (.ref self 'branch-id))
               (cons "branch_kind" (symbol->string (.ref self 'branch-kind)))
               (cons "observation_cost" (.ref self 'observation-cost))
               (cons "replay_scope" (symbol->string (.ref self 'replay-scope)))
               (cons "wal_mutated" (.ref self 'wal-mutated?))
               (cons "initial_surviving_hypothesis_ids"
                     (.ref self 'initial-surviving-hypothesis-ids))
               (cons "initial_surviving_count" (.ref self 'initial-surviving-count))
               (cons "worst_case_remaining_surviving"
                     (.ref self 'worst-case-remaining-surviving))
               (cons "best_case_remaining_surviving"
                     (.ref self 'best-case-remaining-surviving))
               (cons "guaranteed_eliminated_count" (.ref self 'guaranteed-eliminated-count))
               (cons "outcome_projections"
                     (map object->json-table (.ref self 'outcome-projections)))
               (cons "missing_claim_likelihood_inferred"
                     (.ref self 'missing-claim-likelihood-inferred?))
               (cons "destructive_fork_rejected" (.ref self 'destructive-fork-rejected?))
               (cons "semantic_digest" (.ref self 'semantic-digest)))
         (sup)))))

(def CounterfactualDiscriminatorForkResultType
  (make-governance-type
   'agentic-ai-lab.evidence-assessment.counterfactual-discriminator-fork.v1
   '(branch-id branch-kind observation-cost replay-scope wal-mutated?
     initial-surviving-hypothesis-ids initial-surviving-count
     outcome-projections worst-case-remaining-surviving
     best-case-remaining-surviving guaranteed-eliminated-count
     concurrent-conflict-report missing-claim-likelihood-inferred?
     destructive-fork-rejected? semantic-digest)
   (lambda (v)
     (and (non-empty-text? (.ref v 'branch-id))
          (eq? (.ref v 'branch-kind) 'read-discriminator)))))

(def (counterfactual-discriminator-fork-result? v) => :boolean
  (if ((.ref CounterfactualDiscriminatorForkResultType '.element?) v) #t #f))

;;; ---------------------------------------------------------------------------
;;; 2. Concurrent Observation Conflict Detection & Commutative Re-Seal Merging
;;;    (Lean 4 Slice 81 Parts 3 & 4)
;;; ---------------------------------------------------------------------------

(def (observations-conflict? o1 o2) => :boolean
  (unless (and (discriminator-observation-spec? o1)
               (discriminator-observation-spec? o2))
    (error "observations-conflict? expects two DiscriminatorObservationSpec. objects"))
  (if (and (string=? (.ref o1 'branch-id) (.ref o2 'branch-id))
           (string=? (.ref o1 'clock-domain) (.ref o2 'clock-domain))
           (fx= (.ref o1 'observed-valid-time) (.ref o2 'observed-valid-time))
           (not (string=? (.ref o1 'observed-value) (.ref o2 'observed-value))))
    #t
    #f))

(def (reseals-compatible? r1 r2) => :boolean
  (unless (and (evidence-reseal-spec? r1)
               (evidence-reseal-spec? r2))
    (error "reseals-compatible? expects two EvidenceResealSpec. objects"))
  (if (and (string=? (.ref r1 'evidence-id) (.ref r2 'evidence-id))
           (string=? (.ref r1 'subject-identity) (.ref r2 'subject-identity))
           (string=? (.ref r1 'clock-domain) (.ref r2 'clock-domain)))
    #t
    #f))

(def (%max-proposer-role role1 role2)
  (if (fx>= (observation-proposer-rank role1) (observation-proposer-rank role2))
    role1
    role2))

(def (%canonical-merged-reseal-id id1 id2) => :string
  (cond
   ((string=? id1 id2) id1)
   ((string<? id1 id2) (string-append "merged(" id1 "+" id2 ")"))
   (else (string-append "merged(" id2 "+" id1 ")"))))

;;; Commutative pointwise-max merge of two compatible concurrent evidence re-seals.
;;; Returns `#f` fail-closed when `evidence-id`, `subject-identity`, or
;;; `clock-domain` disagree.
(def (merge-compatible-evidence-reseals r1 r2)
  (if (not (reseals-compatible? r1 r2))
    #f
    (make-evidence-reseal
     (%canonical-merged-reseal-id (.ref r1 'reseal-id) (.ref r2 'reseal-id))
     (.ref r1 'evidence-id)
     subject-identity: (.ref r1 'subject-identity)
     resealed-valid-time: (max (.ref r1 'resealed-valid-time)
                               (.ref r2 'resealed-valid-time))
     resealed-knowledge-time: (max (.ref r1 'resealed-knowledge-time)
                                   (.ref r2 'resealed-knowledge-time))
     clock-domain: (.ref r1 'clock-domain)
     proposer-role: (%max-proposer-role (.ref r1 'proposer-role)
                                        (.ref r2 'proposer-role)))))

(def (%make-obs-conflict o1 o2)
  (let* ((ordered (if (string<=? (.ref o1 'observation-id) (.ref o2 'observation-id))
                    (cons o1 o2)
                    (cons o2 o1)))
         (a (car ordered))
         (b (cdr ordered))
         (dig (%digest (list 'concurrent-observation-conflict.v1
                             (.ref a 'branch-id)
                             (.ref a 'clock-domain)
                             (.ref a 'observed-valid-time)
                             (.ref a 'observation-id)
                             (.ref a 'observed-value)
                             (.ref b 'observation-id)
                             (.ref b 'observed-value)))))
    (.o (:: @ ConcurrentObservationConflict.)
        (branch-id := (.ref a 'branch-id))
        (clock-domain := (.ref a 'clock-domain))
        (observed-valid-time := (.ref a 'observed-valid-time))
        (observation-id-a := (.ref a 'observation-id))
        (observed-value-a := (.ref a 'observed-value))
        (observation-id-b := (.ref b 'observation-id))
        (observed-value-b := (.ref b 'observed-value))
        (reason := 'disagreeing-observed-values)
        (quarantined? := #t)
        (digest := dig))))

(def (%make-reseal-conflict r1 r2)
  (let* ((ordered (if (string<=? (.ref r1 'reseal-id) (.ref r2 'reseal-id))
                    (cons r1 r2)
                    (cons r2 r1)))
         (a (car ordered))
         (b (cdr ordered))
         (reason (if (not (string=? (.ref a 'subject-identity) (.ref b 'subject-identity)))
                   'subject-identity-mismatch
                   'clock-domain-mismatch))
         (dig (%digest (list 'concurrent-reseal-conflict.v1
                             (.ref a 'evidence-id)
                             (.ref a 'reseal-id)
                             (.ref b 'reseal-id)
                             (.ref a 'subject-identity)
                             (.ref b 'subject-identity)
                             (.ref a 'clock-domain)
                             (.ref b 'clock-domain)
                             reason))))
    (.o (:: @ ConcurrentResealConflict.)
        (evidence-id := (.ref a 'evidence-id))
        (reseal-id-a := (.ref a 'reseal-id))
        (reseal-id-b := (.ref b 'reseal-id))
        (subject-a := (.ref a 'subject-identity))
        (subject-b := (.ref b 'subject-identity))
        (clock-domain-a := (.ref a 'clock-domain))
        (clock-domain-b := (.ref b 'clock-domain))
        (reason := reason)
        (quarantined? := #t)
        (digest := dig))))

(def (audit-and-reconcile-concurrent-observations-and-reseals
      (observations : :list)
      (reseals : :list)
      query-clock-domain: (query-clock-domain +default-hypothesis-bitemporal-clock-domain+))
  ;; 1. Fail-closed admission validation on every input observation & reseal shape.
  (for-each
   (lambda (obs)
     (validate-discriminator-observation obs query-clock-domain: query-clock-domain))
   observations)
  (for-each
   (lambda (r)
     (unless (evidence-reseal-spec? r)
       (error "Expected EvidenceResealSpec." r))
     (unless (observation-strong-witness-eligible? (.ref r 'proposer-role))
       (error "Evidence re-seal rejected: proposer-role below observed-fact trust floor"
              (.ref r 'reseal-id) (.ref r 'proposer-role))))
   reseals)
  ;; 2. Canonical order-independent sort for observations & symmetric conflict scan.
  (let* ((sorted-obs
          (list-sort (lambda (a b)
                       (string<? (.ref a 'observation-id) (.ref b 'observation-id)))
                     observations))
         (quarantined-obs-set (make-hash-table))
         (obs-conflicts '()))
    (let loop ((rem sorted-obs))
      (when (pair? rem)
        (let ((head (car rem))
              (tail (cdr rem)))
          (for-each
           (lambda (other)
             (when (observations-conflict? head other)
               (hash-put! quarantined-obs-set (.ref head 'observation-id) #t)
               (hash-put! quarantined-obs-set (.ref other 'observation-id) #t)
               (set! obs-conflicts (cons (%make-obs-conflict head other) obs-conflicts))))
           tail)
          (loop tail))))
    (let* ((admitted-obs
            (filter (lambda (o) (not (hash-key? quarantined-obs-set (.ref o 'observation-id))))
                    sorted-obs))
           (quarantined-obs-ids
            (list-sort string<? (hash-keys quarantined-obs-set)))
           (sorted-obs-conflicts
            (list-sort (lambda (a b) (string<? (.ref a 'digest) (.ref b 'digest)))
                       obs-conflicts))
           ;; 3. Group reseals by evidence-id & merge commutatively or quarantine conflicts.
           (reseal-groups (make-hash-table))
           (quarantined-reseal-set (make-hash-table))
           (reseal-conflicts '())
           (merged-reseals '()))
      (for-each
       (lambda (r)
         (let ((eid (.ref r 'evidence-id)))
           (hash-put! reseal-groups eid (cons r (hash-ref reseal-groups eid '())))))
       reseals)
      (for-each
       (lambda (eid)
         (let ((grp (list-sort (lambda (a b)
                                 (string<? (.ref a 'reseal-id) (.ref b 'reseal-id)))
                               (hash-ref reseal-groups eid '())))
               (group-conflict? #f))
           (let loop ((rem grp))
             (when (pair? rem)
               (let ((h (car rem))
                     (t (cdr rem)))
                 (for-each
                  (lambda (other)
                    (unless (reseals-compatible? h other)
                      (set! group-conflict? #t)
                      (hash-put! quarantined-reseal-set (.ref h 'reseal-id) #t)
                      (hash-put! quarantined-reseal-set (.ref other 'reseal-id) #t)
                      (set! reseal-conflicts
                            (cons (%make-reseal-conflict h other) reseal-conflicts))))
                  t)
                 (loop t))))
           (if group-conflict?
             (for-each
              (lambda (r) (hash-put! quarantined-reseal-set (.ref r 'reseal-id) #t))
              grp)
             (let ((merged (foldl (lambda (r acc)
                                    (if acc
                                      (merge-compatible-evidence-reseals acc r)
                                      r))
                                  #f
                                  grp)))
               (when merged
                 (set! merged-reseals (cons merged merged-reseals)))))))
       (list-sort string<? (hash-keys reseal-groups)))
      (let* ((sorted-merged (list-sort (lambda (a b)
                                         (string<? (.ref a 'evidence-id) (.ref b 'evidence-id)))
                                       merged-reseals))
             (sorted-q-reseal-ids (list-sort string<? (hash-keys quarantined-reseal-set)))
             (sorted-reseal-conflicts
              (list-sort (lambda (a b) (string<? (.ref a 'digest) (.ref b 'digest)))
                         reseal-conflicts))
             (conflict-free? (and (null? sorted-obs-conflicts)
                                  (null? sorted-reseal-conflicts)))
             (sem-digest
              (%digest (list 'concurrent-reconciliation-report.v1
                             (map (lambda (o) (.ref o 'observation-id)) admitted-obs)
                             quarantined-obs-ids
                             (map (lambda (c) (.ref c 'digest)) sorted-obs-conflicts)
                             (map (lambda (r) (list (.ref r 'evidence-id)
                                                    (.ref r 'resealed-valid-time)
                                                    (.ref r 'resealed-knowledge-time)))
                                  sorted-merged)
                             sorted-q-reseal-ids
                             (map (lambda (c) (.ref c 'digest)) sorted-reseal-conflicts)))))
        (.o (:: @ ConcurrentReconciliationReport.)
            (admitted-observations := admitted-obs)
            (quarantined-observation-ids := quarantined-obs-ids)
            (observation-conflicts := sorted-obs-conflicts)
            (merged-reseals := sorted-merged)
            (quarantined-reseal-ids := sorted-q-reseal-ids)
            (reseal-conflicts := sorted-reseal-conflicts)
            (conflict-free? := conflict-free?)
            (silent-conflict-overwritten? := #f)
            (wal-mutated? := #f)
            (semantic-digest := sem-digest)
            (authenticates-evidence? := #f)
            (establishes-attribution? := #f)
            (grants-tool-execution? := #f)
            (authorizes-effect? := #f)
            (runtime-executed? := #f))))))

;;; ---------------------------------------------------------------------------
;;; 3. Counterfactual Read-Discriminator What-If Fork Simulation
;;;    (Lean 4 Slice 81 Parts 1, 2 & 5)
;;; ---------------------------------------------------------------------------

(def (%hypothesis-ids-by-status closure status-sym) => :list
  (let* ((matrix (.ref closure 'matrix-result))
         (hyps (.ref matrix 'hypotheses)))
    (list-sort
     string<?
     (map (lambda (h) (.ref h 'hypothesis-id))
          (filter (lambda (h) (eq? (.ref h 'status) status-sym)) hyps)))))

(def (%candidate-outcomes-for-branch branch surviving-ids supplied-outcomes) => :list
  (if (pair? supplied-outcomes)
    (list-sort string<? (delete-duplicates/hash supplied-outcomes))
    (let* ((preds (.ref branch 'predicted-observations))
           (surv-set (make-hash-table))
           (_ (for-each (lambda (hid) (hash-put! surv-set hid #t)) surviving-ids))
           (surv-vals
            (let loop ((rem preds) (acc '()))
              (if (null? rem)
                acc
                (let ((p (car rem)))
                  (if (hash-key? surv-set (car p))
                    (loop (cdr rem) (cons (cdr p) acc))
                    (loop (cdr rem) acc))))))
           (vals (if (pair? surv-vals)
                   surv-vals
                   (map cdr preds))))
      (list-sort string<? (delete-duplicates/hash vals)))))

(def (simulate-read-discriminator-counterfactual-fork
      (evidence-nodes : :list)
      (bitemporal-mutations : :list)
      (hypotheses : :list)
      (branches : :list)
      (target-branch-id : :string)
      observations: (observations '())
      reseals: (reseals '())
      candidate-outcomes: (candidate-outcomes '())
      query-valid-time: (query-valid-time 0)
      query-knowledge-time: (query-knowledge-time 0)
      evidence-seals: (evidence-seals '())
      query-clock-domain: (query-clock-domain +default-hypothesis-bitemporal-clock-domain+)
      policy: (policy DefaultHypothesisBranchMatrixPolicy)
      branch-costs: (branch-costs '()))
  (let ((target-branch
         (let loop ((rem branches))
           (cond
            ((null? rem) #f)
            ((string=? (.ref (car rem) 'branch-id) target-branch-id) (car rem))
            (else (loop (cdr rem)))))))
    (unless target-branch
      (error "Counterfactual fork rejected: target branch not found" target-branch-id))
    (unless (eq? (.ref target-branch 'branch-kind) 'read-discriminator)
      (error "Counterfactual fork rejected fail-closed: branch is not read-discriminator"
             target-branch-id (.ref target-branch 'branch-kind)))
    (let* ((conflict-report
            (audit-and-reconcile-concurrent-observations-and-reseals
             observations reseals query-clock-domain: query-clock-domain))
           (admitted-obs (.ref conflict-report 'admitted-observations))
           (merged-reseals (.ref conflict-report 'merged-reseals))
           (baseline-obs-closure
            (evaluate-observed-resealed-hypothesis-closure
             evidence-nodes bitemporal-mutations hypotheses branches
             observations: admitted-obs
             reseals: merged-reseals
             query-valid-time: query-valid-time
             query-knowledge-time: query-knowledge-time
             evidence-seals: evidence-seals
             query-clock-domain: query-clock-domain
             policy: policy
             branch-costs: branch-costs))
           (baseline-closure (.ref baseline-obs-closure 'closure-result))
           (init-surviving (%hypothesis-ids-by-status baseline-closure 'surviving))
           (init-surv-count (length init-surviving))
           (init-surv-set (make-hash-table))
           (_ (for-each (lambda (hid) (hash-put! init-surv-set hid #t)) init-surviving))
           (outcomes (%candidate-outcomes-for-branch target-branch init-surviving candidate-outcomes))
           (projections
            (map
             (lambda (v)
               (let* ((hyp-obs-id (string-append "cf-obs:" target-branch-id ":" v))
                      (hyp-ev-id (string-append "cf-ev:" target-branch-id ":" v))
                      (hyp-obs (make-discriminator-observation
                                hyp-obs-id
                                target-branch-id
                                hyp-ev-id
                                v
                                branch-kind: 'read-discriminator
                                proposer-role: 'observed-fact
                                observed-valid-time: query-valid-time
                                observed-knowledge-time: query-knowledge-time
                                clock-domain: query-clock-domain
                                requested-strong-witness?: #t))
                      (sim-obs-closure
                       (evaluate-observed-resealed-hypothesis-closure
                        evidence-nodes bitemporal-mutations hypotheses branches
                        observations: (append admitted-obs (list hyp-obs))
                        reseals: merged-reseals
                        query-valid-time: query-valid-time
                        query-knowledge-time: query-knowledge-time
                        evidence-seals: evidence-seals
                        query-clock-domain: query-clock-domain
                        policy: policy
                        branch-costs: branch-costs))
                      (sim-closure (.ref sim-obs-closure 'closure-result))
                      (surv-ids (%hypothesis-ids-by-status sim-closure 'surviving))
                      (contra-ids (%hypothesis-ids-by-status sim-closure 'contradicted-with-witness))
                      (stale-ids (%hypothesis-ids-by-status sim-closure 'lineage-invalidated))
                      (elim-ids (filter (lambda (hid) (hash-key? init-surv-set hid)) contra-ids))
                      (proj-digest
                       (%digest (list 'counterfactual-outcome-projection.v1
                                      target-branch-id v
                                      surv-ids contra-ids stale-ids elim-ids
                                      (.ref sim-closure 'semantic-digest)))))
                 (.o (:: @ CounterfactualOutcomeProjection.)
                     (branch-id := target-branch-id)
                     (simulated-outcome := v)
                     (replay-scope := 'hypothetical)
                     (wal-mutated? := #f)
                     (surviving-hypothesis-ids := surv-ids)
                     (contradicted-hypothesis-ids := contra-ids)
                     (lineage-invalidated-hypothesis-ids := stale-ids)
                     (eliminated-hypothesis-ids := elim-ids)
                     (surviving-count := (length surv-ids))
                     (contradicted-count := (length contra-ids))
                     (lineage-invalidated-count := (length stale-ids))
                     (eliminated-count := (length elim-ids))
                     (closure-result := sim-closure)
                     (semantic-digest := proj-digest)
                     (authenticates-evidence? := #f)
                     (establishes-attribution? := #f)
                     (grants-tool-execution? := #f)
                     (authorizes-effect? := #f)
                     (runtime-executed? := #f)
                     (action-authorized? := #f))))
             outcomes))
           (worst-surv
            (if (null? projections)
              init-surv-count
              (foldl (lambda (p acc) (max acc (.ref p 'surviving-count)))
                     0
                     projections)))
           (best-surv
            (if (null? projections)
              init-surv-count
              (foldl (lambda (p acc) (min acc (.ref p 'surviving-count)))
                     init-surv-count
                     projections)))
           (guaranteed-elim (max 0 (fx- init-surv-count worst-surv)))
           (obs-cost (%branch-cost-of target-branch-id branch-costs))
           (fork-digest
            (%digest (list 'counterfactual-discriminator-fork.v1
                           target-branch-id
                           obs-cost
                           init-surviving
                           worst-surv
                           best-surv
                           guaranteed-elim
                           (.ref conflict-report 'semantic-digest)
                           (map (lambda (p) (.ref p 'semantic-digest)) projections)))))
      (.o (:: @ CounterfactualDiscriminatorForkResult.)
          (branch-id := target-branch-id)
          (branch-kind := 'read-discriminator)
          (observation-cost := obs-cost)
          (replay-scope := 'hypothetical)
          (wal-mutated? := #f)
          (initial-surviving-hypothesis-ids := init-surviving)
          (initial-surviving-count := init-surv-count)
          (outcome-projections := projections)
          (worst-case-remaining-surviving := worst-surv)
          (best-case-remaining-surviving := best-surv)
          (guaranteed-eliminated-count := guaranteed-elim)
          (concurrent-conflict-report := conflict-report)
          (favored-path-collapsed? := #f)
          (missing-claim-likelihood-inferred? := #f)
          (destructive-fork-rejected? := #t)
          (semantic-digest := fork-digest)
          (authenticates-evidence? := #f)
          (establishes-attribution? := #f)
          (grants-tool-execution? := #f)
          (authorizes-effect? := #f)
          (runtime-executed? := #f)
          (action-authorized? := #f)))))

;;; Deterministic minimax ranking of ALL `'read-discriminator` branches in
;;; `branches` (strictly excluding `'destructive-remediation`), 100% invariant
;;; to `missing-claim-count` and `model-fit-score`.
(def (rank-counterfactual-read-discriminators
      (evidence-nodes : :list)
      (bitemporal-mutations : :list)
      (hypotheses : :list)
      (branches : :list)
      observations: (observations '())
      reseals: (reseals '())
      query-valid-time: (query-valid-time 0)
      query-knowledge-time: (query-knowledge-time 0)
      evidence-seals: (evidence-seals '())
      query-clock-domain: (query-clock-domain +default-hypothesis-bitemporal-clock-domain+)
      policy: (policy DefaultHypothesisBranchMatrixPolicy)
      branch-costs: (branch-costs '()))
  (let* ((read-branches
          (filter (lambda (b) (eq? (.ref b 'branch-kind) 'read-discriminator))
                  branches))
         (forks
          (map (lambda (b)
                 (simulate-read-discriminator-counterfactual-fork
                  evidence-nodes bitemporal-mutations hypotheses branches
                  (.ref b 'branch-id)
                  observations: observations
                  reseals: reseals
                  query-valid-time: query-valid-time
                  query-knowledge-time: query-knowledge-time
                  evidence-seals: evidence-seals
                  query-clock-domain: query-clock-domain
                  policy: policy
                  branch-costs: branch-costs))
               read-branches)))
    (list-sort
     (lambda (a b)
       (let ((ga (.ref a 'guaranteed-eliminated-count))
             (gb (.ref b 'guaranteed-eliminated-count)))
         (cond
          ((not (fx= ga gb)) (fx> ga gb))
          ((not (fx= (.ref a 'worst-case-remaining-surviving)
                     (.ref b 'worst-case-remaining-surviving)))
           (fx< (.ref a 'worst-case-remaining-surviving)
                (.ref b 'worst-case-remaining-surviving)))
          ((not (fx= (.ref a 'best-case-remaining-surviving)
                     (.ref b 'best-case-remaining-surviving)))
           (fx< (.ref a 'best-case-remaining-surviving)
                (.ref b 'best-case-remaining-surviving)))
          ((not (fx= (.ref a 'observation-cost) (.ref b 'observation-cost)))
           (fx< (.ref a 'observation-cost) (.ref b 'observation-cost)))
          (else (string<? (.ref a 'branch-id) (.ref b 'branch-id))))))
     forks)))
