;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Pure POO Read-Discriminator Observation Ingestion & Monotone Bitemporal
;;; Evidence Re-Seal Engine
;;; (`modules/evidence-assessment/hypothesis-observation-reseal.ss`,
;;;  Lean 4 Slice 80).
;;;
;;; Boundary & Core Invariants (AGENTS.md Core Invariant #7 + Slice 80):
;;;   1. 100% pure Scheme / POO — ZERO SQLite, ZERO disk I/O, ZERO eval, ZERO
;;;      silent exception swallowing. Directly composes with
;;;      `hypothesis-branch-matrix.ss` and `hypothesis-journal-projection.ss`.
;;;   2. Trust-floor gated observation admission:
;;;      - Rejects `'destructive-remediation` branch observations fail-closed.
;;;      - Rejects clock-domain mismatches fail-closed.
;;;      - Strong contradiction witness elevation requires
;;;        `proposer-role` in `'(observed-fact signed-attestation)` (rank >= 2);
;;;        `'model-proposal` or `'operator-draft` requesting a strong witness
;;;        is rejected fail-closed and NEVER mints a strong witness.
;;;   3. Monotone bitemporal evidence re-seal:
;;;      - Requires `proposer-role` >= `'observed-fact`, matching `evidence-id`,
;;;        matching `subject-identity`, matching `clock-domain`, and
;;;        non-decreasing `(valid-time, knowledge-time)` vs prior seal.
;;;      - Preserves every unrelated evidence seal unchanged.
;;;   4. Selective contradiction attachment without single-path collapse:
;;;      - Attaches an observation's `evidence-id` to `contradiction-refs` ONLY
;;;        for hypotheses whose predicted observation disagrees with
;;;        `observed-value`. Every consistent competing hypothesis remains
;;;        unchanged, and total hypothesis cardinality is preserved 1-to-1.
;;;   5. Unconditional 5-flag non-authority (`authenticates-evidence?: #f`,
;;;      `establishes-attribution?: #f`, `grants-tool-execution?: #f`,
;;;      `authorizes-effect?: #f`, `runtime-executed?: #f`).

(import (only-in :clan/poo/object .def .o .ref .slot? object?)
        (only-in :clan/poo/type Type. define-type)
        (only-in :std/crypto/digest sha256)
        (only-in :std/encoding/hex hex-encode)
        (only-in :std/list/list delete-duplicates/hash every)
        "hypothesis-branch-matrix.ss"
        "hypothesis-journal-projection.ss")

(export +observation-proposer-roles+
        +observed-fact-trust-floor+
        observation-proposer-rank
        observation-strong-witness-eligible?
        DiscriminatorObservationSpec.
        DiscriminatorObservationSpecType
        discriminator-observation-spec?
        make-discriminator-observation
        EvidenceResealSpec.
        EvidenceResealSpecType
        evidence-reseal-spec?
        make-evidence-reseal
        ObservedResealedHypothesisClosure.
        ObservedResealedHypothesisClosureType
        observed-resealed-hypothesis-closure?
        validate-discriminator-observation
        validate-and-apply-evidence-reseals
        reconcile-observations-and-reseals
        evaluate-observed-resealed-hypothesis-closure)

(def +observation-proposer-roles+
  '(model-proposal operator-draft observed-fact signed-attestation))

(def +observed-fact-trust-floor+ 2)

(def (%text? x) => :boolean
  (if (and (string? x) (> (string-length x) 0)) #t #f))

(def (%slots? value (names : :list)) => :boolean
  (if (and (object? value) (every (lambda (name) (.slot? value name)) names)) #t #f))

(def (%digest datum) => :string
  (string-append
   "sha256:"
   (hex-encode
    (sha256
     (string->utf8
      (call-with-output-string "" (lambda (port) (write datum port))))))))

(def (observation-proposer-rank role) => :fixnum
  (cond
   ((eq? role 'model-proposal) 0)
   ((eq? role 'operator-draft) 1)
   ((eq? role 'observed-fact) 2)
   ((eq? role 'signed-attestation) 3)
   (else (error "Unknown observation proposer-role" role))))

(def (observation-strong-witness-eligible? role) => :boolean
  (fx>= (observation-proposer-rank role) +observed-fact-trust-floor+))

;;; ---------------------------------------------------------------------------
;;; 1. POO Prototypes & Constructors
;;; ---------------------------------------------------------------------------

(.def DiscriminatorObservationSpec.
  kind: 'agentic-ai-lab.evidence-assessment.discriminator-observation.v1
  observation-id: ""
  branch-id: ""
  branch-kind: 'read-discriminator
  evidence-id: ""
  observed-value: ""
  proposer-role: 'observed-fact
  observed-valid-time: 0
  observed-knowledge-time: 0
  clock-domain: +default-hypothesis-bitemporal-clock-domain+
  requested-strong-witness?: #t
  digest: "")

(define-type (DiscriminatorObservationSpecType @ Type.)
  .element?:
  (lambda (v)
    (and (%slots? v '(kind observation-id branch-id branch-kind evidence-id
                           observed-value proposer-role observed-valid-time
                           observed-knowledge-time clock-domain
                           requested-strong-witness? digest))
         (eq? (.ref v 'kind) 'agentic-ai-lab.evidence-assessment.discriminator-observation.v1)
         (%text? (.ref v 'observation-id))
         (%text? (.ref v 'branch-id))
         (if (memq (.ref v 'branch-kind) +hypothesis-branch-kinds+) #t #f)
         (%text? (.ref v 'evidence-id))
         (%text? (.ref v 'observed-value))
         (if (memq (.ref v 'proposer-role) +observation-proposer-roles+) #t #f)
         (fixnum? (.ref v 'observed-valid-time))
         (fx>= (.ref v 'observed-valid-time) 0)
         (fixnum? (.ref v 'observed-knowledge-time))
         (fx>= (.ref v 'observed-knowledge-time) 0)
         (%text? (.ref v 'clock-domain))
         (boolean? (.ref v 'requested-strong-witness?))
         (%text? (.ref v 'digest)))))

(def (discriminator-observation-spec? v) => :boolean
  (if ((.ref DiscriminatorObservationSpecType '.element?) v) #t #f))

(def (make-discriminator-observation
      (observation-id : :string)
      (branch-id : :string)
      (evidence-id : :string)
      (observed-value : :string)
      branch-kind: (branch-kind 'read-discriminator)
      proposer-role: (proposer-role 'observed-fact)
      observed-valid-time: (observed-valid-time 0)
      observed-knowledge-time: (observed-knowledge-time 0)
      clock-domain: (clock-domain +default-hypothesis-bitemporal-clock-domain+)
      requested-strong-witness?: (requested-strong-witness? #t))
  (unless (and (%text? observation-id)
               (%text? branch-id)
               (memq branch-kind +hypothesis-branch-kinds+)
               (%text? evidence-id)
               (%text? observed-value)
               (memq proposer-role +observation-proposer-roles+)
               (fixnum? observed-valid-time) (fx>= observed-valid-time 0)
               (fixnum? observed-knowledge-time) (fx>= observed-knowledge-time 0)
               (%text? clock-domain)
               (boolean? requested-strong-witness?))
    (error "Invalid DiscriminatorObservationSpec. fields"
           observation-id branch-id branch-kind evidence-id observed-value
           proposer-role observed-valid-time observed-knowledge-time
           clock-domain requested-strong-witness?))
  (let ((dig (%digest (list 'discriminator-observation.v1
                            observation-id branch-id branch-kind evidence-id
                            observed-value proposer-role observed-valid-time
                            observed-knowledge-time clock-domain
                            requested-strong-witness?))))
    (.o (:: @ DiscriminatorObservationSpec.)
        (observation-id)
        (branch-id)
        (branch-kind)
        (evidence-id)
        (observed-value)
        (proposer-role)
        (observed-valid-time)
        (observed-knowledge-time)
        (clock-domain)
        (requested-strong-witness?)
        (digest := dig))))

(.def EvidenceResealSpec.
  kind: 'agentic-ai-lab.evidence-assessment.evidence-reseal.v1
  reseal-id: ""
  evidence-id: ""
  subject-identity: ""
  resealed-valid-time: 0
  resealed-knowledge-time: 0
  clock-domain: +default-hypothesis-bitemporal-clock-domain+
  proposer-role: 'observed-fact
  observation-ref: ""
  digest: "")

(define-type (EvidenceResealSpecType @ Type.)
  .element?:
  (lambda (v)
    (and (%slots? v '(kind reseal-id evidence-id subject-identity
                           resealed-valid-time resealed-knowledge-time
                           clock-domain proposer-role observation-ref digest))
         (eq? (.ref v 'kind) 'agentic-ai-lab.evidence-assessment.evidence-reseal.v1)
         (%text? (.ref v 'reseal-id))
         (%text? (.ref v 'evidence-id))
         (%text? (.ref v 'subject-identity))
         (fixnum? (.ref v 'resealed-valid-time))
         (fx>= (.ref v 'resealed-valid-time) 0)
         (fixnum? (.ref v 'resealed-knowledge-time))
         (fx>= (.ref v 'resealed-knowledge-time) 0)
         (%text? (.ref v 'clock-domain))
         (if (memq (.ref v 'proposer-role) +observation-proposer-roles+) #t #f)
         (string? (.ref v 'observation-ref))
         (%text? (.ref v 'digest)))))

(def (evidence-reseal-spec? v) => :boolean
  (if ((.ref EvidenceResealSpecType '.element?) v) #t #f))

(def (make-evidence-reseal
      (reseal-id : :string)
      (evidence-id : :string)
      subject-identity: (subject-identity #f)
      resealed-valid-time: (resealed-valid-time 0)
      resealed-knowledge-time: (resealed-knowledge-time 0)
      clock-domain: (clock-domain +default-hypothesis-bitemporal-clock-domain+)
      proposer-role: (proposer-role 'observed-fact)
      observation-ref: (observation-ref ""))
  (let ((subj (if subject-identity subject-identity evidence-id)))
    (unless (and (%text? reseal-id)
                 (%text? evidence-id)
                 (%text? subj)
                 (fixnum? resealed-valid-time) (fx>= resealed-valid-time 0)
                 (fixnum? resealed-knowledge-time) (fx>= resealed-knowledge-time 0)
                 (%text? clock-domain)
                 (memq proposer-role +observation-proposer-roles+)
                 (string? observation-ref))
      (error "Invalid EvidenceResealSpec. fields"
             reseal-id evidence-id subj resealed-valid-time resealed-knowledge-time
             clock-domain proposer-role observation-ref))
    (let ((dig (%digest (list 'evidence-reseal.v1
                              reseal-id evidence-id subj
                              resealed-valid-time resealed-knowledge-time
                              clock-domain proposer-role observation-ref))))
      (.o (:: @ EvidenceResealSpec.)
          (reseal-id)
          (evidence-id)
          (subject-identity := subj)
          (resealed-valid-time)
          (resealed-knowledge-time)
          (clock-domain)
          (proposer-role)
          (observation-ref)
          (digest := dig)))))

(.def ObservedResealedHypothesisClosure.
  kind: 'agentic-ai-lab.evidence-assessment.observed-resealed-hypothesis-closure.v1
  applied-observation-ids: '()
  applied-reseal-ids: '()
  updated-evidence-seals: '()
  closure-result: #f
  favored-path-collapsed?: #f
  missing-claim-likelihood-inferred?: #f
  destructive-ranked?: #f
  semantic-digest: ""
  authenticates-evidence?: #f
  establishes-attribution?: #f
  grants-tool-execution?: #f
  authorizes-effect?: #f
  runtime-executed?: #f)

(define-type (ObservedResealedHypothesisClosureType @ Type.)
  .element?:
  (lambda (v)
    (and (%slots? v '(kind applied-observation-ids applied-reseal-ids
                           updated-evidence-seals closure-result
                           favored-path-collapsed? missing-claim-likelihood-inferred?
                           destructive-ranked? semantic-digest
                           authenticates-evidence? establishes-attribution?
                           grants-tool-execution? authorizes-effect? runtime-executed?))
         (eq? (.ref v 'kind)
              'agentic-ai-lab.evidence-assessment.observed-resealed-hypothesis-closure.v1)
         (journal-projected-hypothesis-result? (.ref v 'closure-result))
         (not (.ref v 'favored-path-collapsed?))
         (not (.ref v 'missing-claim-likelihood-inferred?))
         (not (.ref v 'destructive-ranked?))
         (not (.ref v 'authenticates-evidence?))
         (not (.ref v 'establishes-attribution?))
         (not (.ref v 'grants-tool-execution?))
         (not (.ref v 'authorizes-effect?))
         (not (.ref v 'runtime-executed?)))))

(def (observed-resealed-hypothesis-closure? v) => :boolean
  (if ((.ref ObservedResealedHypothesisClosureType '.element?) v) #t #f))

;;; ---------------------------------------------------------------------------
;;; 2. Fail-Closed Validation & Monotone Bitemporal Evidence Re-Sealing
;;; ---------------------------------------------------------------------------

;;; Fail-closed admission check matching Lean 4 Slice 80 Part 1:
;;;   - Rejects destructive-remediation branch observations.
;;;   - Rejects clock-domain mismatches when `query-clock-domain` is supplied.
;;;   - Rejects untrusted proposer roles (`model-proposal`, `operator-draft`)
;;;     attempting to mint a strong contradiction witness.
(def (validate-discriminator-observation
      obs
      query-clock-domain: (query-clock-domain #f)) => :boolean
  (unless (discriminator-observation-spec? obs)
    (error "Expected DiscriminatorObservationSpec." obs))
  (unless (eq? (.ref obs 'branch-kind) 'read-discriminator)
    (error "Discriminator observation rejected: destructive-remediation branch cannot be ingested as read-discriminator observation"
           (.ref obs 'observation-id) (.ref obs 'branch-kind)))
  (when (and query-clock-domain
             (not (equal? (.ref obs 'clock-domain) query-clock-domain)))
    (error "Discriminator observation rejected: clock-domain mismatch"
           (.ref obs 'observation-id) (.ref obs 'clock-domain) query-clock-domain))
  (when (and (.ref obs 'requested-strong-witness?)
             (not (observation-strong-witness-eligible? (.ref obs 'proposer-role))))
    (error "Discriminator observation rejected: proposer-role below observed-fact trust floor cannot mint strong contradiction witness"
           (.ref obs 'observation-id) (.ref obs 'proposer-role)))
  #t)

;;; Validates and applies monotone bitemporal evidence re-seals against `base-seals`
;;; (Lean 4 Slice 80 Part 2). Fails closed on trust-floor violation, subject mismatch,
;;; clock-domain mismatch, or backward timestamp regression. Unrelated seals remain
;;; bit-for-bit unchanged.
(def (validate-and-apply-evidence-reseals (base-seals : :list) (reseals : :list))
  (let ((seal-map (make-hash-table)))
    (for-each
     (lambda (s)
       (unless (evidence-bitemporal-seal? s)
         (error "Expected EvidenceBitemporalSeal." s))
       (hash-put! seal-map (.ref s 'evidence-id) s))
     base-seals)
    (let ((applied-ids '()))
      (for-each
       (lambda (r)
         (unless (evidence-reseal-spec? r)
           (error "Expected EvidenceResealSpec." r))
         (unless (observation-strong-witness-eligible? (.ref r 'proposer-role))
           (error "Evidence re-seal rejected: proposer-role below observed-fact trust floor"
                  (.ref r 'reseal-id) (.ref r 'proposer-role)))
         (let* ((eid (.ref r 'evidence-id))
                (subj (.ref r 'subject-identity))
                (rvt (.ref r 'resealed-valid-time))
                (rkt (.ref r 'resealed-knowledge-time))
                (rdom (.ref r 'clock-domain))
                (prior (hash-get seal-map eid)))
           (when prior
             (unless (equal? subj (.ref prior 'subject-identity))
               (error "Evidence re-seal rejected: subject-identity mismatch"
                      (.ref r 'reseal-id) subj (.ref prior 'subject-identity)))
             (unless (equal? rdom (.ref prior 'clock-domain))
               (error "Evidence re-seal rejected: clock-domain mismatch"
                      (.ref r 'reseal-id) rdom (.ref prior 'clock-domain)))
             (when (fx< rvt (.ref prior 'sealed-valid-time))
               (error "Evidence re-seal rejected: valid-time regression"
                      (.ref r 'reseal-id) rvt (.ref prior 'sealed-valid-time)))
             (when (fx< rkt (.ref prior 'sealed-knowledge-time))
               (error "Evidence re-seal rejected: knowledge-time regression"
                      (.ref r 'reseal-id) rkt (.ref prior 'sealed-knowledge-time))))
           (hash-put! seal-map eid
                      (make-evidence-bitemporal-seal
                       eid
                       subject-identity: subj
                       sealed-valid-time: rvt
                       sealed-knowledge-time: rkt
                       clock-domain: rdom))
           (set! applied-ids (cons (.ref r 'reseal-id) applied-ids))))
       reseals)
      (let* ((sorted-eids (list-sort string<? (hash-keys seal-map)))
             (updated-seals (map (lambda (eid) (hash-ref seal-map eid)) sorted-eids)))
        (values updated-seals (reverse applied-ids))))))

;;; ---------------------------------------------------------------------------
;;; 3. Selective Observation Reconciliation Without Single-Path Collapse
;;; ---------------------------------------------------------------------------

(def (reconcile-observations-and-reseals
      (evidence-nodes : :list)
      (evidence-seals : :list)
      (hypotheses : :list)
      (branches : :list)
      (observations : :list)
      (reseals : :list)
      query-clock-domain: (query-clock-domain +default-hypothesis-bitemporal-clock-domain+))
  (let-values (((resealed-list applied-reseal-ids)
                (validate-and-apply-evidence-reseals evidence-seals reseals)))
    (let ((branch-map (make-hash-table))
          (node-map (make-hash-table))
          (seal-map (make-hash-table))
          (cur-nodes evidence-nodes)
          (cur-hyps hypotheses)
          (applied-obs-ids '()))
      (for-each
       (lambda (b)
         (unless (hypothesis-branch-proposal-spec? b)
           (error "Expected HypothesisBranchProposalSpec." b))
         (hash-put! branch-map (.ref b 'branch-id) b))
       branches)
      (for-each
       (lambda (n)
         (unless (evidence-lineage-node? n)
           (error "Expected EvidenceLineageNode." n))
         (hash-put! node-map (.ref n 'evidence-id) n))
       evidence-nodes)
      (for-each
       (lambda (s)
         (hash-put! seal-map (.ref s 'evidence-id) s))
       resealed-list)
      (for-each
       (lambda (obs)
         (validate-discriminator-observation obs query-clock-domain: query-clock-domain)
         (let* ((oid (.ref obs 'observation-id))
                (bid (.ref obs 'branch-id))
                (eid (.ref obs 'evidence-id))
                (oval (.ref obs 'observed-value))
                (strong? (and (.ref obs 'requested-strong-witness?)
                              (observation-strong-witness-eligible? (.ref obs 'proposer-role))))
                (branch (hash-get branch-map bid)))
           (when (and branch (not (eq? (.ref branch 'branch-kind) 'read-discriminator)))
             (error "Discriminator observation rejected: target branch is not read-discriminator"
                    oid bid (.ref branch 'branch-kind)))
           ;; Ensure observation evidence node & seal exist without overwriting a
           ;; retracted/stale node if already present under the same ID.
           (unless (hash-key? node-map eid)
             (let ((obs-node (make-evidence-lineage-node
                              eid
                              premise-ids: '()
                              retracted?: #f
                              strong?: strong?
                              fresh?: #t
                              digest: (.ref obs 'digest))))
               (hash-put! node-map eid obs-node)
               (set! cur-nodes (append cur-nodes (list obs-node)))))
           (unless (hash-key? seal-map eid)
             (hash-put! seal-map eid
                        (make-evidence-bitemporal-seal
                         eid
                         subject-identity: eid
                         sealed-valid-time: (.ref obs 'observed-valid-time)
                         sealed-knowledge-time: (.ref obs 'observed-knowledge-time)
                         clock-domain: (.ref obs 'clock-domain))))
           ;; Selectively attach contradiction ref ONLY to hypotheses whose
           ;; predicted observation disagrees with `oval`. Consistent hypotheses
           ;; stay completely unchanged.
           (when branch
             (let ((preds (.ref branch 'predicted-observations)))
               (set! cur-hyps
                     (map
                      (lambda (h)
                        (let* ((hid (.ref h 'hypothesis-id))
                               (p (assoc hid preds)))
                          (if (and p (not (equal? (cdr p) oval)))
                            (let ((next-contras
                                   (delete-duplicates/hash
                                    (cons eid (.ref h 'contradicting-evidence-ids)))))
                              (make-competing-hypothesis-spec
                               hid
                               (.ref h 'claim)
                               supporting-evidence-ids: (.ref h 'supporting-evidence-ids)
                               contradicting-evidence-ids: next-contras
                               open-questions: (.ref h 'open-questions)
                               missing-claim-count: (.ref h 'missing-claim-count)
                               model-fit-score: (.ref h 'model-fit-score)))
                            h)))
                      cur-hyps))))
           (set! applied-obs-ids (cons oid applied-obs-ids))))
       observations)
      (let* ((sorted-eids (list-sort string<? (hash-keys seal-map)))
             (final-seals (map (lambda (eid) (hash-ref seal-map eid)) sorted-eids)))
        (values cur-nodes final-seals cur-hyps (reverse applied-obs-ids) applied-reseal-ids)))))

;;; ---------------------------------------------------------------------------
;;; 4. Composed Observed & Re-Sealed Hypothesis Closure (Lean 4 Slice 80 Part 4)
;;; ---------------------------------------------------------------------------

(def (evaluate-observed-resealed-hypothesis-closure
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
  (let-values (((next-nodes next-seals next-hyps applied-obs-ids applied-reseal-ids)
                (reconcile-observations-and-reseals
                 evidence-nodes evidence-seals hypotheses branches
                 observations reseals
                 query-clock-domain: query-clock-domain)))
    (let* ((closure
            (evaluate-journal-projected-hypothesis-closure
             next-nodes bitemporal-mutations next-hyps branches
             query-valid-time: query-valid-time
             query-knowledge-time: query-knowledge-time
             evidence-seals: next-seals
             query-clock-domain: query-clock-domain
             policy: policy
             branch-costs: branch-costs))
           (sem-digest
            (%digest (list 'observed-resealed-hypothesis-closure.v1
                           applied-obs-ids applied-reseal-ids
                           (.ref closure 'semantic-digest)))))
      (.o (:: @ ObservedResealedHypothesisClosure.)
          (applied-observation-ids := applied-obs-ids)
          (applied-reseal-ids := applied-reseal-ids)
          (updated-evidence-seals := next-seals)
          (closure-result := closure)
          (favored-path-collapsed? := #f)
          (missing-claim-likelihood-inferred? := #f)
          (destructive-ranked? := #f)
          (semantic-digest := sem-digest)
          (authenticates-evidence? := #f)
          (establishes-attribution? := #f)
          (grants-tool-execution? := #f)
          (authorizes-effect? := #f)
          (runtime-executed? := #f)))))
