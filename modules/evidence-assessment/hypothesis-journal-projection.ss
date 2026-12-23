;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Pure POO Bitemporal Journal-to-Evidence Projection & Read-Only Discriminator
;;; Ranking (`modules/evidence-assessment/hypothesis-journal-projection.ss`,
;;; Lean 4 Slice 78 / Stage 19).
;;;
;;; Boundary & Core Invariants (AGENTS.md Core Invariant #7 + Slice 78):
;;;   1. 100% pure Scheme / POO — ZERO SQLite, ZERO disk I/O, ZERO eval, ZERO
;;;      silent exception swallowing. Directly reuses canonical
;;;      `agentic-ai-lab-bitemporal-cone-assess` (from `temporal-causality`) and
;;;      `evaluate-competing-hypothesis-matrix` (from `hypothesis-branch-matrix`).
;;;   2. Monotone journal projection: WAL bitemporal mutations can mark an
;;;      evidence node stale (`fresh?: #f`) when its causal cone is dirty or its
;;;      clock domain is incomparable/unknown (fail-closed), and NEVER revive an
;;;      already stale or retracted evidence node.
;;;   3. Non-interference: WAL mutations outside a premise-closed subgraph with
;;;      matching clock domains leave that subgraph's evidence nodes unchanged.
;;;   4. Read-only discriminator ranking: strictly surfaces ONLY eligible
;;;      `'read-discriminator` branches (complete matrix, discriminates at least
;;;      one surviving hypothesis pair, zero lineage block, safe for all
;;;      surviving hypotheses). NEVER surfaces `'destructive-remediation`, NEVER
;;;      collapses competing hypotheses, and is strictly invariant to
;;;      `missing-claim-count`, `model-fit-score`, and `claims-exhaustive?`.
;;;   5. Unconditional 5-flag non-authority (`authenticates-evidence?: #f`,
;;;      `establishes-attribution?: #f`, `grants-tool-execution?: #f`,
;;;      `authorizes-effect?: #f`, `runtime-executed?: #f`).

(import (only-in :clan/poo/object .def .o .ref .slot? object?)
        (only-in :clan/poo/type Type. define-type)
        (only-in :std/crypto/digest sha256)
        (only-in :std/encoding/hex hex-encode)
        (only-in :std/list/list delete-duplicates/hash every filter)
        (only-in :tao3k/agentic-ai-lab/modules/temporal-causality/time/objects
                 agentic-ai-lab-temporal-instant
                 agentic-ai-lab-temporal-axes)
        (only-in :tao3k/agentic-ai-lab/modules/temporal-causality/time/bitemporal-cone
                 agentic-ai-lab-bitemporal-mutation?
                 agentic-ai-lab-bitemporal-cone-assess)
        "hypothesis-branch-matrix.ss")

(export +default-hypothesis-bitemporal-clock-domain+
        EvidenceBitemporalSeal.
        EvidenceBitemporalSealType
        evidence-bitemporal-seal?
        make-evidence-bitemporal-seal
        ReadDiscriminatorCandidate.
        ReadDiscriminatorCandidateType
        read-discriminator-candidate?
        JournalProjectedHypothesisResult.
        JournalProjectedHypothesisResultType
        journal-projected-hypothesis-result?
        project-journal-mutations-onto-evidence-nodes
        rank-read-only-discriminators
        evaluate-journal-projected-hypothesis-closure)

(def +default-hypothesis-bitemporal-clock-domain+
  "org.bitemporal.epoch-sec.v1")

(def (%text? x) => :boolean
  (if (and (string? x) (> (string-length x) 0)) #t #f))

(def (%slots? value (names : :list)) => :boolean
  (if (and (object? value) (every (lambda (name) (.slot? value name)) names)) #t #f))

(def (%sorted-unique-strings (xs : :list)) => :list
  (list-sort string<? (delete-duplicates/hash xs)))

(def (%digest datum) => :string
  (string-append
   "sha256:"
   (hex-encode
    (sha256
     (string->utf8
      (call-with-output-string "" (lambda (port) (write datum port))))))))

(def (%make-observed-axes id vt kt clock-domain)
  (using ((id : :string) (vt : :fixnum) (kt : :fixnum) (clock-domain : :string))
    (let ((ev (agentic-ai-lab-temporal-instant
               (string-append id ":vt") clock-domain vt
               "evidence-assessment:journal-projection" 'observed))
          (ig (agentic-ai-lab-temporal-instant
               (string-append id ":kt") clock-domain kt
               "evidence-assessment:journal-projection" 'observed)))
      (agentic-ai-lab-temporal-axes id ev ig #f))))

(def (%normalize-branch-costs raw) => :list
  (let ((pairs
         (cond
          ((null? raw) '())
          ((hash-table? raw)
           (map (lambda (k) (cons k (hash-ref raw k))) (hash-keys raw)))
          ((list? raw) raw)
          (else (error "branch-costs must be an alist or hash-table" raw)))))
    (let ((seen (make-hash-table)))
      (for-each
       (lambda (entry)
         (unless (and (pair? entry)
                      (%text? (car entry))
                      (fixnum? (cdr entry))
                      (fx>= (cdr entry) 0))
           (error "branch-costs entries must be (nonempty-string . nonneg-fixnum)" entry))
         (when (hash-key? seen (car entry))
           (error "Duplicate branch-cost entry" (car entry)))
         (hash-put! seen (car entry) (cdr entry)))
       pairs))
    (list-sort (lambda (a b) (string<? (car a) (car b))) pairs)))

;;; ---------------------------------------------------------------------------
;;; 1. POO Data Types
;;; ---------------------------------------------------------------------------

(.def EvidenceBitemporalSeal.
  kind: 'agentic-ai-lab.evidence-assessment.evidence-bitemporal-seal.v1
  evidence-id: ""
  subject-identity: ""
  sealed-valid-time: 0
  sealed-knowledge-time: 0
  clock-domain: +default-hypothesis-bitemporal-clock-domain+)

(define-type (EvidenceBitemporalSealType @ Type.)
  .element?:
  (lambda (v)
    (and (%slots? v '(kind evidence-id subject-identity
                           sealed-valid-time sealed-knowledge-time clock-domain))
         (eq? (.ref v 'kind) 'agentic-ai-lab.evidence-assessment.evidence-bitemporal-seal.v1)
         (%text? (.ref v 'evidence-id))
         (%text? (.ref v 'subject-identity))
         (fixnum? (.ref v 'sealed-valid-time))
         (fx>= (.ref v 'sealed-valid-time) 0)
         (fixnum? (.ref v 'sealed-knowledge-time))
         (fx>= (.ref v 'sealed-knowledge-time) 0)
         (%text? (.ref v 'clock-domain)))))

(def (evidence-bitemporal-seal? v) => :boolean
  (if ((.ref EvidenceBitemporalSealType '.element?) v) #t #f))

(def (make-evidence-bitemporal-seal
      (evidence-id : :string)
      subject-identity: (subject-identity #f)
      sealed-valid-time: (sealed-valid-time 0)
      sealed-knowledge-time: (sealed-knowledge-time 0)
      clock-domain: (clock-domain +default-hypothesis-bitemporal-clock-domain+))
  (let ((subj (if subject-identity subject-identity evidence-id)))
    (unless (and (%text? evidence-id)
                 (%text? subj)
                 (fixnum? sealed-valid-time) (fx>= sealed-valid-time 0)
                 (fixnum? sealed-knowledge-time) (fx>= sealed-knowledge-time 0)
                 (%text? clock-domain))
      (error "Invalid EvidenceBitemporalSeal. fields"
             evidence-id subj sealed-valid-time sealed-knowledge-time clock-domain))
    (.o (:: @ EvidenceBitemporalSeal.)
        (evidence-id)
        (subject-identity := subj)
        (sealed-valid-time)
        (sealed-knowledge-time)
        (clock-domain))))

(.def ReadDiscriminatorCandidate.
  kind: 'agentic-ai-lab.evidence-assessment.read-discriminator-candidate.v1
  branch-id: ""
  question: ""
  proposer: "investigator"
  branch-kind: 'read-discriminator
  observation-cost: 0
  discriminating-pairs: '()
  discriminating-pair-count: 0
  evaluated-hypothesis-count: 0
  stale-lineage-refs: '()
  lineage-blocked?: #f
  safe-for-all-surviving?: #t
  authenticates-evidence?: #f
  establishes-attribution?: #f
  grants-tool-execution?: #f
  authorizes-effect?: #f)

(define-type (ReadDiscriminatorCandidateType @ Type.)
  .element?:
  (lambda (v)
    (and (%slots? v '(kind branch-id question proposer branch-kind
                           observation-cost discriminating-pairs
                           discriminating-pair-count evaluated-hypothesis-count
                           stale-lineage-refs lineage-blocked? safe-for-all-surviving?
                           authenticates-evidence? establishes-attribution?
                           grants-tool-execution? authorizes-effect?))
         (eq? (.ref v 'kind) 'agentic-ai-lab.evidence-assessment.read-discriminator-candidate.v1)
         (%text? (.ref v 'branch-id))
         (eq? (.ref v 'branch-kind) 'read-discriminator)
         (fixnum? (.ref v 'observation-cost))
         (fx>= (.ref v 'observation-cost) 0)
         (fixnum? (.ref v 'discriminating-pair-count))
         (fx> (.ref v 'discriminating-pair-count) 0)
         (eq? (.ref v 'lineage-blocked?) #f)
         (eq? (.ref v 'safe-for-all-surviving?) #t)
         (eq? (.ref v 'authenticates-evidence?) #f)
         (eq? (.ref v 'establishes-attribution?) #f)
         (eq? (.ref v 'grants-tool-execution?) #f)
         (eq? (.ref v 'authorizes-effect?) #f))))

(def (read-discriminator-candidate? v) => :boolean
  (if ((.ref ReadDiscriminatorCandidateType '.element?) v) #t #f))

(.def JournalProjectedHypothesisResult.
  kind: 'agentic-ai-lab.evidence-assessment.journal-projected-hypothesis-result.v1
  query-valid-time: 0
  query-knowledge-time: 0
  query-clock-domain: +default-hypothesis-bitemporal-clock-domain+
  journal-mutation-count: 0
  projected-evidence-nodes: '()
  reopened-evidence-ids: '()
  invalidating-mutation-ids: '()
  cone-uncertain-evidence-ids: '()
  matrix-result: #f
  read-discriminators: '()
  favored-path-collapsed?: #f
  missing-claim-likelihood-inferred?: #f
  destructive-ranked?: #f
  semantic-digest: ""
  authenticates-evidence?: #f
  establishes-attribution?: #f
  grants-tool-execution?: #f
  authorizes-effect?: #f
  runtime-executed?: #f)

(define-type (JournalProjectedHypothesisResultType @ Type.)
  .element?:
  (lambda (v)
    (and (%slots? v '(kind query-valid-time query-knowledge-time query-clock-domain
                           journal-mutation-count projected-evidence-nodes
                           reopened-evidence-ids invalidating-mutation-ids
                           cone-uncertain-evidence-ids matrix-result
                           read-discriminators favored-path-collapsed?
                           missing-claim-likelihood-inferred? destructive-ranked?
                           semantic-digest authenticates-evidence?
                           establishes-attribution? grants-tool-execution?
                           authorizes-effect? runtime-executed?))
         (eq? (.ref v 'kind) 'agentic-ai-lab.evidence-assessment.journal-projected-hypothesis-result.v1)
         (hypothesis-branch-matrix-result? (.ref v 'matrix-result))
         (list? (.ref v 'read-discriminators))
         (every read-discriminator-candidate? (.ref v 'read-discriminators))
         (eq? (.ref v 'favored-path-collapsed?) #f)
         (eq? (.ref v 'missing-claim-likelihood-inferred?) #f)
         (eq? (.ref v 'destructive-ranked?) #f)
         (eq? (.ref v 'authenticates-evidence?) #f)
         (eq? (.ref v 'establishes-attribution?) #f)
         (eq? (.ref v 'grants-tool-execution?) #f)
         (eq? (.ref v 'authorizes-effect?) #f)
         (eq? (.ref v 'runtime-executed?) #f))))

(def (journal-projected-hypothesis-result? v) => :boolean
  (if ((.ref JournalProjectedHypothesisResultType '.element?) v) #t #f))

;;; ---------------------------------------------------------------------------
;;; 2. Pure Bitemporal Journal-to-Evidence Projection (Lean 4 Slice 78 Part 1)
;;; ---------------------------------------------------------------------------

;;; Projects `bitemporal-mutations` (each an `AgenticAILabBitemporalMutation`)
;;; onto `evidence-nodes` via canonical `agentic-ai-lab-bitemporal-cone-assess`.
;;; Returns `(values projected-nodes reopened-evidence-ids invalidating-mutation-ids uncertain-evidence-ids)`.
(def (project-journal-mutations-onto-evidence-nodes
      (evidence-nodes : :list)
      (bitemporal-mutations : :list)
      (query-valid-time : :fixnum)
      (query-knowledge-time : :fixnum)
      evidence-seals: (evidence-seals '())
      query-clock-domain: (query-clock-domain +default-hypothesis-bitemporal-clock-domain+))
  (unless (and (every evidence-lineage-node? evidence-nodes)
               (every agentic-ai-lab-bitemporal-mutation? bitemporal-mutations)
               (fx>= query-valid-time 0)
               (fx>= query-knowledge-time 0)
               (%text? query-clock-domain)
               (list? evidence-seals)
               (every evidence-bitemporal-seal? evidence-seals))
    (error "Invalid inputs to project-journal-mutations-onto-evidence-nodes"))
  (let ((seal-tbl (make-hash-table))
        (q-axes (%make-observed-axes "hypothesis-query" query-valid-time
                                     query-knowledge-time query-clock-domain)))
    (for-each
     (lambda (seal)
       (let ((eid (.ref seal 'evidence-id)))
         (when (hash-key? seal-tbl eid)
           (error "Duplicate EvidenceBitemporalSeal. for evidence-id" eid))
         (hash-put! seal-tbl eid seal)))
     evidence-seals)
    (let loop ((rest evidence-nodes)
               (proj-rev '())
               (reopened '())
               (inv-muts '())
               (uncertain '()))
      (if (null? rest)
        (values (reverse proj-rev)
                (%sorted-unique-strings reopened)
                (%sorted-unique-strings inv-muts)
                (%sorted-unique-strings uncertain))
        (let* ((node (car rest))
               (eid (.ref node 'evidence-id))
               (seal (or (hash-get seal-tbl eid)
                         (make-evidence-bitemporal-seal
                          eid
                          subject-identity: eid
                          sealed-valid-time: 0
                          sealed-knowledge-time: 0
                          clock-domain: query-clock-domain)))
               (s-axes (%make-observed-axes
                        (string-append "evidence-seal:" eid)
                        (.ref seal 'sealed-valid-time)
                        (.ref seal 'sealed-knowledge-time)
                        (.ref seal 'clock-domain)))
               (receipt (agentic-ai-lab-bitemporal-cone-assess
                         (string-append "cone:" eid)
                         (list (.ref seal 'subject-identity))
                         s-axes
                         q-axes
                         bitemporal-mutations))
               (clock-mismatch? (not (equal? (.ref seal 'clock-domain) query-clock-domain)))
               (unc? (or clock-mismatch? (.ref receipt 'incomparable-or-unknown?)))
               (dirty? (or unc? (.ref receipt 'cone-dirty?)))
               (hit-muts (.ref receipt 'invalidating-mutation-ids))
               (next-fresh? (and (.ref node 'fresh?) (not dirty?)))
               (projected-node
                (if (eq? next-fresh? (.ref node 'fresh?))
                  node
                  (make-evidence-lineage-node
                   eid
                   premise-ids: (.ref node 'premise-ids)
                   retracted?: (.ref node 'retracted?)
                   strong?: (.ref node 'strong?)
                   fresh?: next-fresh?
                   digest: (.ref node 'digest)))))
          (loop (cdr rest)
                (cons projected-node proj-rev)
                (if dirty? (cons eid reopened) reopened)
                (append hit-muts inv-muts)
                (if unc? (cons eid uncertain) uncertain)))))))

;;; ---------------------------------------------------------------------------
;;; 3. Pure Read-Only Discriminator Ranking (Lean 4 Slice 78 Part 2)
;;; ---------------------------------------------------------------------------

;;; Ranks eligible `'read-discriminator` branches from `matrix-result`.
;;; Strictly excludes `'destructive-remediation`, lineage-blocked, unsafe, or
;;; non-discriminating branches. Sorted deterministically by:
;;;   1. Higher `discriminating-pair-count` first
;;;   2. Lower `observation-cost` first
;;;   3. Lexicographic `branch-id`
(def (rank-read-only-discriminators
      matrix-result
      branch-costs: (branch-costs '())) => :list
  (unless (hypothesis-branch-matrix-result? matrix-result)
    (error "rank-read-only-discriminators requires HypothesisBranchMatrixResult." matrix-result))
  (let* ((cost-alist (%normalize-branch-costs branch-costs))
         (cost-of (lambda (bid)
                    (let ((p (assoc bid cost-alist)))
                      (if p (cdr p) 0))))
         (eligible
          (filter
           (lambda (bv)
             (and (eq? (.ref bv 'branch-kind) 'read-discriminator)
                  (.ref bv 'matrix-complete?)
                  (.ref bv 'discriminates-surviving-pair?)
                  (not (.ref bv 'lineage-blocked?))
                  (.ref bv 'safe-for-all-surviving?)))
           (.ref matrix-result 'branch-verdicts)))
         (candidates
          (map
           (lambda (bv)
             (let* ((bid (.ref bv 'branch-id))
                    (pairs (.ref bv 'discriminating-pairs)))
               (.o (:: @ ReadDiscriminatorCandidate.)
                   (branch-id := bid)
                   (question := (.ref bv 'question))
                   (proposer := (.ref bv 'proposer))
                   (branch-kind := 'read-discriminator)
                   (observation-cost := (cost-of bid))
                   (discriminating-pairs := pairs)
                   (discriminating-pair-count := (length pairs))
                   (evaluated-hypothesis-count := (.ref bv 'evaluated-hypothesis-count))
                   (stale-lineage-refs := (.ref bv 'stale-lineage-refs))
                   (lineage-blocked? := #f)
                   (safe-for-all-surviving? := #t)
                   (authenticates-evidence? := #f)
                   (establishes-attribution? := #f)
                   (grants-tool-execution? := #f)
                   (authorizes-effect? := #f))))
           eligible)))
    (list-sort
     (lambda (a b)
       (let ((pa (.ref a 'discriminating-pair-count))
             (pb (.ref b 'discriminating-pair-count))
             (ca (.ref a 'observation-cost))
             (cb (.ref b 'observation-cost)))
         (cond
          ((fx> pa pb) #t)
          ((fx< pa pb) #f)
          ((fx< ca cb) #t)
          ((fx> ca cb) #f)
          (else (string<? (.ref a 'branch-id) (.ref b 'branch-id))))))
     candidates)))

;;; ---------------------------------------------------------------------------
;;; 4. Composed Journal-Projected Competing-Hypotheses Closure (Slice 78 Part 3)
;;; ---------------------------------------------------------------------------

(def (evaluate-journal-projected-hypothesis-closure
      (evidence-nodes : :list)
      (bitemporal-mutations : :list)
      (hypotheses : :list)
      (branches : :list)
      query-valid-time: (query-valid-time 0)
      query-knowledge-time: (query-knowledge-time 0)
      evidence-seals: (evidence-seals '())
      query-clock-domain: (query-clock-domain +default-hypothesis-bitemporal-clock-domain+)
      policy: (policy DefaultHypothesisBranchMatrixPolicy)
      branch-costs: (branch-costs '()))
  (let-values (((projected-nodes reopened-ids inv-mut-ids unc-ids)
                (project-journal-mutations-onto-evidence-nodes
                 evidence-nodes bitemporal-mutations
                 query-valid-time query-knowledge-time
                 evidence-seals: evidence-seals
                 query-clock-domain: query-clock-domain)))
    (let* ((matrix-res
            (evaluate-competing-hypothesis-matrix
             projected-nodes hypotheses branches policy: policy))
           (discriminators
            (rank-read-only-discriminators matrix-res branch-costs: branch-costs))
           (sem-digest
            (%digest
             (list 'journal-projected-hypothesis-closure.v1
                   query-valid-time query-knowledge-time query-clock-domain
                   reopened-ids inv-mut-ids unc-ids
                   (.ref matrix-res 'semantic-digest)
                   (map (lambda (c)
                          (list (.ref c 'branch-id)
                                (.ref c 'observation-cost)
                                (.ref c 'discriminating-pair-count)
                                (.ref c 'discriminating-pairs)))
                        discriminators)))))
      (.o (:: @ JournalProjectedHypothesisResult.)
          (query-valid-time)
          (query-knowledge-time)
          (query-clock-domain)
          (journal-mutation-count := (length bitemporal-mutations))
          (projected-evidence-nodes := projected-nodes)
          (reopened-evidence-ids := reopened-ids)
          (invalidating-mutation-ids := inv-mut-ids)
          (cone-uncertain-evidence-ids := unc-ids)
          (matrix-result := matrix-res)
          (read-discriminators := discriminators)
          (favored-path-collapsed? := #f)
          (missing-claim-likelihood-inferred? := #f)
          (destructive-ranked? := #f)
          (semantic-digest := sem-digest)
          (authenticates-evidence? := #f)
          (establishes-attribution? := #f)
          (grants-tool-execution? := #f)
          (authorizes-effect? := #f)
          (runtime-executed? := #f)))))
