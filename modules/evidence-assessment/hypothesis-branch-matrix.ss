;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Pure POO & Prepared-Session ASCENT Competing-Hypotheses Multi-Branch
;;; Security Inference Evaluator
;;; (`modules/evidence-assessment/hypothesis-branch-matrix.ss`, Lean 4 Slice 77).
;;;
;;; Boundary & Core Invariants (AGENTS.md Core Invariant #7):
;;;   1. 100% pure Scheme / POO / Prepared Gerbil-ASCENT — ZERO disk I/O,
;;;      ZERO subprocesses, ZERO eval, ZERO silent exception swallowing.
;;;   2. Preserves ALL competing hypotheses, their evidence lineage, strong
;;;      contradiction witnesses, stale lineage refs, and open questions.
;;;      Never collapses to a favored attack path or hard-coded "next" step.
;;;   3. Evaluates EVERY bounded POO branch against EVERY competing hypothesis
;;;      (`|cells| = |branches| * |hypotheses|`).
;;;   4. Strictly invariant to `missing-claim-count` and `model-fit-score`:
;;;      perturbing either field leaves statuses, verdicts, and semantic digest
;;;      bit-for-bit identical.
;;;   5. Computes N-hop transitive evidence-lineage invalidation in ONE
;;;      mutex-guarded Prepared ASCENT fixpoint session: retracting or marking
;;;      stale an upstream evidence leaf invalidates every dependent hypothesis
;;;      and branch while leaving independent lineages intact.
;;;   6. Unconditional non-authority: every cell, branch verdict, and result
;;;      carries `authenticates-evidence?: #f`, `establishes-attribution?: #f`,
;;;      `grants-tool-execution?: #f`, `authorizes-effect?: #f`, and
;;;      `runtime-executed?: #f`.

(import (only-in :clan/poo/object .def .o .ref .slot? object?)
        (only-in :clan/poo/type Type. define-type)
        (only-in :std/crypto/digest sha256)
        (only-in :std/encoding/hex hex-encode)
        (only-in :std/list/list append-map delete-duplicates/hash every filter)
        (only-in :gerbil-ascent/program/api
                 relational-fragment relational-compose
                 relational-prepare-queries relational-open-session
                 relational-session-prepare-replacements))

(export +hypothesis-branch-kinds+
        +hypothesis-cell-impacts+
        +hypothesis-statuses+
        EvidenceLineageNode.
        EvidenceLineageNodeType
        evidence-lineage-node?
        make-evidence-lineage-node
        CompetingHypothesisSpec.
        CompetingHypothesisSpecType
        competing-hypothesis-spec?
        make-competing-hypothesis-spec
        HypothesisBranchProposalSpec.
        HypothesisBranchProposalSpecType
        hypothesis-branch-proposal-spec?
        make-hypothesis-branch-proposal-spec
        HypothesisBranchMatrixPolicy.
        HypothesisBranchMatrixPolicyType
        hypothesis-branch-matrix-policy?
        DefaultHypothesisBranchMatrixPolicy
        HypothesisBranchMatrixCell.
        HypothesisBranchVerdict.
        HypothesisStatusView.
        HypothesisBranchMatrixResult.
        HypothesisBranchMatrixResultType
        hypothesis-branch-matrix-result?
        evaluate-competing-hypothesis-matrix)

(def +hypothesis-branch-kinds+
  '(read-discriminator destructive-remediation))

(def +hypothesis-cell-impacts+
  '(benign-observation destructive-under-alternative))

(def +hypothesis-statuses+
  '(surviving contradicted-with-witness lineage-invalidated))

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

(def (%normalize-string-alist raw label) => :list
  (using (label : :string)
    (let ((pairs
           (cond
            ((hash-table? raw)
             (map (lambda (k) (cons k (hash-ref raw k))) (hash-keys raw)))
            ((list? raw) raw)
            (else (error (string-append label ": expected alist or hash-table") raw)))))
      (for-each
       (lambda (entry)
         (unless (and (pair? entry) (%text? (car entry)) (%text? (cdr entry)))
           (error (string-append label ": entries must be (nonempty-string . nonempty-string)")
                  entry)))
       pairs)
      (let ((seen (make-hash-table)))
        (for-each
         (lambda (entry)
           (when (hash-key? seen (car entry))
             (error (string-append label ": duplicate hypothesis key") (car entry)))
           (hash-put! seen (car entry) (cdr entry)))
         pairs))
      (list-sort (lambda (a b) (string<? (car a) (car b))) pairs))))

(def (%normalize-impact-alist raw label) => :list
  (using (label : :string)
    (let ((pairs
           (cond
            ((hash-table? raw)
             (map (lambda (k) (cons k (hash-ref raw k))) (hash-keys raw)))
            ((list? raw) raw)
            (else (error (string-append label ": expected alist or hash-table") raw)))))
      (for-each
       (lambda (entry)
         (unless (and (pair? entry)
                      (%text? (car entry))
                      (memq (cdr entry) +hypothesis-cell-impacts+))
           (error (string-append label ": entries must be (nonempty-string . cell-impact)")
                  entry)))
       pairs)
      (let ((seen (make-hash-table)))
        (for-each
         (lambda (entry)
           (when (hash-key? seen (car entry))
             (error (string-append label ": duplicate hypothesis impact key") (car entry)))
           (hash-put! seen (car entry) (cdr entry)))
         pairs))
      (list-sort (lambda (a b) (string<? (car a) (car b))) pairs))))

;;; ---------------------------------------------------------------------------
;;; POO Prototypes & Constructors
;;; ---------------------------------------------------------------------------

(.def EvidenceLineageNode.
  kind: 'agentic-ai-lab.evidence-assessment.evidence-lineage-node.v1
  evidence-id: ""
  premise-ids: '()
  retracted?: #f
  strong?: #t
  fresh?: #t
  digest: "")

(define-type (EvidenceLineageNodeType @ Type.)
  .element?: (lambda (value)
               (and (%slots? value '(kind evidence-id premise-ids retracted? strong? fresh? digest))
                    (eq? (.ref value 'kind)
                         'agentic-ai-lab.evidence-assessment.evidence-lineage-node.v1)
                    (%text? (.ref value 'evidence-id))
                    (list? (.ref value 'premise-ids))
                    (every %text? (.ref value 'premise-ids))
                    (boolean? (.ref value 'retracted?))
                    (boolean? (.ref value 'strong?))
                    (boolean? (.ref value 'fresh?))
                    (string? (.ref value 'digest)))))

(def (evidence-lineage-node? value) => :boolean
  (if ((.ref EvidenceLineageNodeType '.element?) value) #t #f))

(def (make-evidence-lineage-node
      (evidence-id : :string)
      premise-ids: (premise-ids '())
      retracted?: (retracted? #f)
      strong?: (strong? #t)
      fresh?: (fresh? #t)
      digest: (digest ""))
  (using ((premise-ids : :list)
          (retracted? : :boolean)
          (strong? : :boolean)
          (fresh? : :boolean)
          (digest : :string))
    (unless (%text? evidence-id)
      (error "make-evidence-lineage-node: evidence-id must be non-empty string" evidence-id))
    (unless (every %text? premise-ids)
      (error "make-evidence-lineage-node: premise-ids must be non-empty strings" premise-ids))
    (let ((sorted-premises (%sorted-unique-strings premise-ids)))
      (.o (:: @ EvidenceLineageNode.)
          (evidence-id := evidence-id)
          (premise-ids := sorted-premises)
          (retracted? := retracted?)
          (strong? := strong?)
          (fresh? := fresh?)
          (digest := digest)))))

(.def CompetingHypothesisSpec.
  kind: 'agentic-ai-lab.evidence-assessment.competing-hypothesis-spec.v1
  hypothesis-id: ""
  claim: ""
  supporting-evidence-ids: '()
  contradicting-evidence-ids: '()
  open-questions: '()
  missing-claim-count: 0
  model-fit-score: 0)

(define-type (CompetingHypothesisSpecType @ Type.)
  .element?: (lambda (value)
               (and (%slots? value '(kind hypothesis-id claim
                                     supporting-evidence-ids contradicting-evidence-ids
                                     open-questions missing-claim-count model-fit-score))
                    (eq? (.ref value 'kind)
                         'agentic-ai-lab.evidence-assessment.competing-hypothesis-spec.v1)
                    (%text? (.ref value 'hypothesis-id))
                    (%text? (.ref value 'claim))
                    (list? (.ref value 'supporting-evidence-ids))
                    (every %text? (.ref value 'supporting-evidence-ids))
                    (list? (.ref value 'contradicting-evidence-ids))
                    (every %text? (.ref value 'contradicting-evidence-ids))
                    (list? (.ref value 'open-questions))
                    (every %text? (.ref value 'open-questions))
                    (fixnum? (.ref value 'missing-claim-count))
                    (fx>= (.ref value 'missing-claim-count) 0)
                    (fixnum? (.ref value 'model-fit-score))
                    (fx>= (.ref value 'model-fit-score) 0))))

(def (competing-hypothesis-spec? value) => :boolean
  (if ((.ref CompetingHypothesisSpecType '.element?) value) #t #f))

(def (make-competing-hypothesis-spec
      (hypothesis-id : :string)
      (claim : :string)
      supporting-evidence-ids: (supporting-evidence-ids '())
      contradicting-evidence-ids: (contradicting-evidence-ids '())
      open-questions: (open-questions '())
      missing-claim-count: (missing-claim-count 0)
      model-fit-score: (model-fit-score 0))
  (using ((supporting-evidence-ids : :list)
          (contradicting-evidence-ids : :list)
          (open-questions : :list)
          (missing-claim-count : :fixnum)
          (model-fit-score : :fixnum))
    (unless (%text? hypothesis-id)
      (error "make-competing-hypothesis-spec: hypothesis-id must be non-empty" hypothesis-id))
    (unless (%text? claim)
      (error "make-competing-hypothesis-spec: claim must be non-empty" claim))
    (unless (and (every %text? supporting-evidence-ids)
                 (every %text? contradicting-evidence-ids)
                 (every %text? open-questions))
      (error "make-competing-hypothesis-spec: refs and open-questions must be non-empty strings"))
    (unless (and (fx>= missing-claim-count 0) (fx>= model-fit-score 0))
      (error "make-competing-hypothesis-spec: counts must be non-negative"))
    (let ((sup (%sorted-unique-strings supporting-evidence-ids))
          (con (%sorted-unique-strings contradicting-evidence-ids))
          (oq (%sorted-unique-strings open-questions)))
      (.o (:: @ CompetingHypothesisSpec.)
          (hypothesis-id := hypothesis-id)
          (claim := claim)
          (supporting-evidence-ids := sup)
          (contradicting-evidence-ids := con)
          (open-questions := oq)
          (missing-claim-count := missing-claim-count)
          (model-fit-score := model-fit-score)))))

(.def HypothesisBranchProposalSpec.
  kind: 'agentic-ai-lab.evidence-assessment.hypothesis-branch-proposal-spec.v1
  branch-id: ""
  question: ""
  proposer: "investigator"
  branch-kind: 'read-discriminator
  evidence-refs: '()
  predicted-observations: '()
  cell-impacts: '()
  authenticates-evidence?: #f
  establishes-attribution?: #f
  grants-tool-execution?: #f
  authorizes-effect?: #f)

(define-type (HypothesisBranchProposalSpecType @ Type.)
  .element?: (lambda (value)
               (and (%slots? value '(kind branch-id question proposer branch-kind
                                     evidence-refs predicted-observations cell-impacts
                                     authorizes-effect?))
                    (eq? (.ref value 'kind)
                         'agentic-ai-lab.evidence-assessment.hypothesis-branch-proposal-spec.v1)
                    (%text? (.ref value 'branch-id))
                    (%text? (.ref value 'question))
                    (%text? (.ref value 'proposer))
                    (if (memq (.ref value 'branch-kind) +hypothesis-branch-kinds+) #t #f)
                    (list? (.ref value 'evidence-refs))
                    (every %text? (.ref value 'evidence-refs))
                    (list? (.ref value 'predicted-observations))
                    (list? (.ref value 'cell-impacts))
                    (not (.ref value 'authorizes-effect?)))))

(def (hypothesis-branch-proposal-spec? value) => :boolean
  (if ((.ref HypothesisBranchProposalSpecType '.element?) value) #t #f))

(def (make-hypothesis-branch-proposal-spec
      (branch-id : :string)
      (question : :string)
      proposer: (proposer "investigator")
      branch-kind: (branch-kind 'read-discriminator)
      evidence-refs: (evidence-refs '())
      predicted-observations: (predicted-observations '())
      cell-impacts: (cell-impacts '()))
  (using ((proposer : :string)
          (branch-kind : :symbol)
          (evidence-refs : :list))
    (unless (%text? branch-id)
      (error "make-hypothesis-branch-proposal-spec: branch-id must be non-empty" branch-id))
    (unless (%text? question)
      (error "make-hypothesis-branch-proposal-spec: question must be non-empty" question))
    (unless (%text? proposer)
      (error "make-hypothesis-branch-proposal-spec: proposer must be non-empty" proposer))
    (unless (memq branch-kind +hypothesis-branch-kinds+)
      (error "make-hypothesis-branch-proposal-spec: invalid branch-kind" branch-kind))
    (unless (every %text? evidence-refs)
      (error "make-hypothesis-branch-proposal-spec: evidence-refs must be non-empty strings"))
    (let ((refs (%sorted-unique-strings evidence-refs))
          (preds (%normalize-string-alist predicted-observations "predicted-observations"))
          (impacts (%normalize-impact-alist cell-impacts "cell-impacts")))
      (.o (:: @ HypothesisBranchProposalSpec.)
          (branch-id := branch-id)
          (question := question)
          (proposer := proposer)
          (branch-kind := branch-kind)
          (evidence-refs := refs)
          (predicted-observations := preds)
          (cell-impacts := impacts)))))

(.def HypothesisBranchMatrixPolicy.
  kind: 'agentic-ai-lab.evidence-assessment.hypothesis-branch-matrix-policy.v1
  max-branches: 16
  claims-exhaustive?: #f
  omitted-hypothesis-ids: '())

(define-type (HypothesisBranchMatrixPolicyType @ Type.)
  .element?: (lambda (value)
               (and (%slots? value '(kind max-branches claims-exhaustive? omitted-hypothesis-ids))
                    (eq? (.ref value 'kind)
                         'agentic-ai-lab.evidence-assessment.hypothesis-branch-matrix-policy.v1)
                    (fixnum? (.ref value 'max-branches))
                    (fx> (.ref value 'max-branches) 0)
                    (boolean? (.ref value 'claims-exhaustive?))
                    (list? (.ref value 'omitted-hypothesis-ids))
                    (every %text? (.ref value 'omitted-hypothesis-ids)))))

(def (hypothesis-branch-matrix-policy? value) => :boolean
  (if ((.ref HypothesisBranchMatrixPolicyType '.element?) value) #t #f))

(def DefaultHypothesisBranchMatrixPolicy
  (.o (:: @ HypothesisBranchMatrixPolicy.)))

(.def HypothesisStatusView.
  kind: 'agentic-ai-lab.evidence-assessment.hypothesis-status-view.v1)

(.def HypothesisBranchMatrixCell.
  kind: 'agentic-ai-lab.evidence-assessment.hypothesis-branch-matrix-cell.v1
  authenticates-evidence?: #f
  establishes-attribution?: #f
  grants-tool-execution?: #f
  authorizes-effect?: #f)

(.def HypothesisBranchVerdict.
  kind: 'agentic-ai-lab.evidence-assessment.hypothesis-branch-verdict.v1
  authenticates-evidence?: #f
  establishes-attribution?: #f
  grants-tool-execution?: #f
  authorizes-effect?: #f)

(.def HypothesisBranchMatrixResult.
  kind: 'agentic-ai-lab.evidence-assessment.hypothesis-branch-matrix-result.v1
  favored-path-collapsed?: #f
  missing-claim-likelihood-inferred?: #f
  authenticates-evidence?: #f
  establishes-attribution?: #f
  grants-tool-execution?: #f
  authorizes-effect?: #f
  runtime-executed?: #f)

(define-type (HypothesisBranchMatrixResultType @ Type.)
  .element?: (lambda (value)
               (and (%slots? value '(kind hypotheses branches cells branch-verdicts
                                     surviving-hypothesis-ids contradicted-hypothesis-ids
                                     lineage-invalidated-hypothesis-ids
                                     invalidated-evidence-ids claims-exhaustive?
                                     omitted-hypothesis-ids semantic-digest
                                     authenticates-evidence? establishes-attribution?
                                     grants-tool-execution? authorizes-effect?
                                     runtime-executed?))
                    (eq? (.ref value 'kind)
                         'agentic-ai-lab.evidence-assessment.hypothesis-branch-matrix-result.v1)
                    (not (.ref value 'authenticates-evidence?))
                    (not (.ref value 'establishes-attribution?))
                    (not (.ref value 'grants-tool-execution?))
                    (not (.ref value 'authorizes-effect?))
                    (not (.ref value 'runtime-executed?)))))

(def (hypothesis-branch-matrix-result? value) => :boolean
  (if ((.ref HypothesisBranchMatrixResultType '.element?) value) #t #f))

;;; ---------------------------------------------------------------------------
;;; Mutex-Guarded Prepared-Session ASCENT Relational Fixpoint Engine
;;; ---------------------------------------------------------------------------

(def *hypothesis-matrix-session-mutex* (make-mutex 'hypothesis-matrix-session))
(def *hypothesis-matrix-session-state* #f)

(def (ensure-hypothesis-matrix-session! (limit : :fixnum))
  (if (and *hypothesis-matrix-session-state*
           (fx>= (vector-ref *hypothesis-matrix-session-state* 0) limit))
    *hypothesis-matrix-session-state*
    (let* ((frag
              (relational-fragment
               (import)
               (source
                (ev_node (e strong_b fresh_b retracted_b) '())
                (ev_premise (e p) '())
                (ev_ref (e) '())
                (hyp_node (h) '())
                (hyp_support (h e) '())
                (hyp_contra (h e) '())
                (branch_ev (b e) '())
                (cell_obs (b h obs) '())
                (cell_destructive (b h) '()))
               (private
                (ev_known (e))
                (ev_direct_invalid (e))
                (lineage_invalid (e))
                (live_strong_ev (e))
                (hyp_stale_ref (h e))
                (hyp_lineage_stale (h))
                (hyp_contra_witness (h e))
                (hyp_has_contra (h))
                (hyp_surviving (h))
                (branch_stale_ref (b e))
                (branch_lineage_stale (b))
                (branch_unsafe_for_surviving (b h))
                (branch_discriminates_pair (b h1 h2)))
               (export
                (ev_node ev_node)
                (ev_premise ev_premise)
                (ev_ref ev_ref)
                (hyp_node hyp_node)
                (hyp_support hyp_support)
                (hyp_contra hyp_contra)
                (branch_ev branch_ev)
                (cell_obs cell_obs)
                (cell_destructive cell_destructive)
                (lineage_invalid lineage_invalid)
                (live_strong_ev live_strong_ev)
                (hyp_stale_ref hyp_stale_ref)
                (hyp_lineage_stale hyp_lineage_stale)
                (hyp_contra_witness hyp_contra_witness)
                (hyp_surviving hyp_surviving)
                (branch_stale_ref branch_stale_ref)
                (branch_lineage_stale branch_lineage_stale)
                (branch_unsafe_for_surviving branch_unsafe_for_surviving)
                (branch_discriminates_pair branch_discriminates_pair))
               ;; Stratum 0: known evidence & direct invalidation (fail-closed on missing refs)
               (rule (ev_known ?e)
                     (ev_node ?e ?s ?f ?r))
               (rule (ev_direct_invalid ?e)
                     (ev_node ?e ?s ?f 1))
               (rule (ev_direct_invalid ?e)
                     (ev_node ?e ?s 0 ?r))
               (rule (ev_direct_invalid ?e)
                     (ev_ref ?e)
                     (not (ev_known ?e)))
               ;; Stratum 1: N-hop recursive transitive evidence-lineage invalidation
               (rule (lineage_invalid ?e)
                     (ev_direct_invalid ?e))
               (rule (lineage_invalid ?e)
                     (ev_premise ?e ?p)
                     (not (ev_known ?p)))
               (rule (lineage_invalid ?e)
                     (ev_premise ?e ?p)
                     (lineage_invalid ?p))
               ;; Stratum 2: Live strong evidence (weak, stale, retracted, or tainted excluded)
               (rule (live_strong_ev ?e)
                     (ev_node ?e 1 1 0)
                     (not (lineage_invalid ?e)))
               ;; Stratum 3: Hypothesis lineage & strong contradiction witnesses
               (rule (hyp_stale_ref ?h ?e)
                     (hyp_support ?h ?e)
                     (lineage_invalid ?e))
               (rule (hyp_lineage_stale ?h)
                     (hyp_stale_ref ?h ?e))
               (rule (hyp_contra_witness ?h ?e)
                     (hyp_contra ?h ?e)
                     (live_strong_ev ?e))
               (rule (hyp_has_contra ?h)
                     (hyp_contra_witness ?h ?e))
               ;; Stratum 4: Surviving hypotheses & branch safety / discrimination matrix
               (rule (hyp_surviving ?h)
                     (hyp_node ?h)
                     (not (hyp_lineage_stale ?h))
                     (not (hyp_has_contra ?h)))
               (rule (branch_stale_ref ?b ?e)
                     (branch_ev ?b ?e)
                     (lineage_invalid ?e))
               (rule (branch_lineage_stale ?b)
                     (branch_stale_ref ?b ?e))
               (rule (branch_unsafe_for_surviving ?b ?h)
                     (hyp_surviving ?h)
                     (cell_destructive ?b ?h))
               (rule (branch_discriminates_pair ?b ?h1 ?h2)
                     (hyp_surviving ?h1)
                     (hyp_surviving ?h2)
                     (cell_obs ?b ?h1 ?o1)
                     (cell_obs ?b ?h2 ?o2)
                     (where (< ?h1 ?h2))
                     (where (< ?o1 ?o2)))
               (rule (branch_discriminates_pair ?b ?h1 ?h2)
                     (hyp_surviving ?h1)
                     (hyp_surviving ?h2)
                     (cell_obs ?b ?h1 ?o1)
                     (cell_obs ?b ?h2 ?o2)
                     (where (< ?h1 ?h2))
                     (where (< ?o2 ?o1)))))
             (composed (relational-compose (list frag) limit (fxquotient limit 2) limit))
             (sess (relational-open-session composed))
             (replacer (relational-session-prepare-replacements sess frag))
             (queries (relational-prepare-queries
                       frag
                       '(lineage_invalid live_strong_ev hyp_stale_ref hyp_lineage_stale
                         hyp_contra_witness hyp_surviving branch_stale_ref
                         branch_lineage_stale branch_unsafe_for_surviving
                         branch_discriminates_pair)))
             (state (vector limit replacer queries)))
        (set! *hypothesis-matrix-session-state* state)
        state)))

(def (run-hypothesis-matrix-ascent!
      ev-node-rows ev-premise-rows ev-ref-rows hyp-node-rows
      hyp-support-rows hyp-contra-rows branch-ev-rows
      cell-obs-rows cell-destructive-rows)
  (let* ((total-in (fx+ (length ev-node-rows)
                        (length ev-premise-rows)
                        (length ev-ref-rows)
                        (length hyp-node-rows)
                        (length hyp-support-rows)
                        (length hyp-contra-rows)
                        (length branch-ev-rows)
                        (length cell-obs-rows)
                        (length cell-destructive-rows)))
         (needed-limit (max 8192 (fx* 16 (max 1 total-in))))
         (replacements
          (list (cons 'ev_node ev-node-rows)
                (cons 'ev_premise ev-premise-rows)
                (cons 'ev_ref ev-ref-rows)
                (cons 'hyp_node hyp-node-rows)
                (cons 'hyp_support hyp-support-rows)
                (cons 'hyp_contra hyp-contra-rows)
                (cons 'branch_ev branch-ev-rows)
                (cons 'cell_obs cell-obs-rows)
                (cons 'cell_destructive cell-destructive-rows))))
    (mutex-lock! *hypothesis-matrix-session-mutex*)
    (try
     (let* ((state (ensure-hypothesis-matrix-session! needed-limit))
            (sol ((vector-ref state 1) replacements))
            (qres ((vector-ref state 2) sol)))
       (list->hash-table
        (list (cons 'lineage_invalid (list-ref qres 0))
              (cons 'live_strong_ev (list-ref qres 1))
              (cons 'hyp_stale_ref (list-ref qres 2))
              (cons 'hyp_lineage_stale (list-ref qres 3))
              (cons 'hyp_contra_witness (list-ref qres 4))
              (cons 'hyp_surviving (list-ref qres 5))
              (cons 'branch_stale_ref (list-ref qres 6))
              (cons 'branch_lineage_stale (list-ref qres 7))
              (cons 'branch_unsafe_for_surviving (list-ref qres 8))
              (cons 'branch_discriminates_pair (list-ref qres 9)))))
     (catch (e)
       (set! *hypothesis-matrix-session-state* #f)
       (raise e))
     (finally
      (mutex-unlock! *hypothesis-matrix-session-mutex*)))))

(def (make-string-interner)
  (let ((str->id (make-hash-table))
        (id->str (make-hash-table))
        (next 1))
    (values
     (lambda (s)
       (using (s : :string)
         (or (hash-get str->id s)
             (let ((i next))
               (set! next (fx+ next 1))
               (hash-put! str->id s i)
               (hash-put! id->str i s)
               i))))
     (lambda (i)
       (hash-ref id->str i)))))

(def (%lookup-alist alist key default)
  (let ((p (assoc key alist)))
    (if p (cdr p) default)))

(def (%assert-unique-ids items id-fn label)
  (using ((items : :list) (id-fn : :procedure) (label : :string))
    (let ((seen (make-hash-table)))
      (for-each
       (lambda (item)
         (let ((id (id-fn item)))
           (when (hash-key? seen id)
             (error (string-append label ": duplicate id") id))
           (hash-put! seen id #t)))
       items))))

(def (%group-rows-by-first rows key-decode val-decode)
  (let ((tbl (make-hash-table)))
    (for-each
     (lambda (row)
       (let ((k (key-decode (car row)))
             (v (val-decode (cadr row))))
         (hash-put! tbl k (cons v (or (hash-get tbl k) '())))))
     rows)
    (let ((out (make-hash-table)))
      (for-each
       (lambda (k)
         (hash-put! out k (%sorted-unique-strings (hash-ref tbl k))))
       (hash-keys tbl))
      out)))

(def (evaluate-competing-hypothesis-matrix
      (evidence-nodes : :list)
      (hypotheses : :list)
      (branches : :list)
      policy: (policy DefaultHypothesisBranchMatrixPolicy))
  (unless (every evidence-lineage-node? evidence-nodes)
    (error "evaluate-competing-hypothesis-matrix: invalid evidence-nodes"))
  (unless (every competing-hypothesis-spec? hypotheses)
    (error "evaluate-competing-hypothesis-matrix: invalid hypotheses"))
  (unless (every hypothesis-branch-proposal-spec? branches)
    (error "evaluate-competing-hypothesis-matrix: invalid branches"))
  (unless (hypothesis-branch-matrix-policy? policy)
    (error "evaluate-competing-hypothesis-matrix: invalid policy" policy))
  (%assert-unique-ids evidence-nodes (lambda (n) (.ref n 'evidence-id)) "evidence-nodes")
  (%assert-unique-ids hypotheses (lambda (h) (.ref h 'hypothesis-id)) "hypotheses")
  (%assert-unique-ids branches (lambda (b) (.ref b 'branch-id)) "branches")
  (let ((max-branches (.ref policy 'max-branches)))
    (when (fx> (length branches) max-branches)
      (error "evaluate-competing-hypothesis-matrix: bounded branch limit exceeded"
             (length branches) max-branches)))
  (let* ((sorted-hyps
          (list-sort (lambda (a b) (string<? (.ref a 'hypothesis-id) (.ref b 'hypothesis-id)))
                     hypotheses))
         (sorted-branches
          (list-sort (lambda (a b) (string<? (.ref a 'branch-id) (.ref b 'branch-id)))
                     branches))
         (omitted-ids (%sorted-unique-strings (.ref policy 'omitted-hypothesis-ids)))
         (claims-exhaustive? (and (.ref policy 'claims-exhaustive?) (null? omitted-ids))))
    (let-values (((intern-ev decode-ev) (make-string-interner))
                 ((intern-hyp decode-hyp) (make-string-interner))
                 ((intern-br decode-br) (make-string-interner))
                 ((intern-obs _decode-obs) (make-string-interner)))
      (let ((ev-node-rows '())
            (ev-premise-rows '())
            (ev-ref-rows '())
            (hyp-node-rows '())
            (hyp-support-rows '())
            (hyp-contra-rows '())
            (branch-ev-rows '())
            (cell-obs-rows '())
            (cell-destructive-rows '()))
        ;; Populate evidence nodes and premise edges
        (for-each
         (lambda (node)
           (let ((ei (intern-ev (.ref node 'evidence-id))))
             (set! ev-node-rows
               (cons (list ei
                           (if (.ref node 'strong?) 1 0)
                           (if (.ref node 'fresh?) 1 0)
                           (if (.ref node 'retracted?) 1 0))
                     ev-node-rows))
             (for-each
              (lambda (pid)
                (let ((pi (intern-ev pid)))
                  (set! ev-premise-rows (cons (list ei pi) ev-premise-rows))))
              (.ref node 'premise-ids))))
         evidence-nodes)
        ;; Populate hypotheses & their support/contradiction refs
        (for-each
         (lambda (h)
           (let ((hi (intern-hyp (.ref h 'hypothesis-id))))
             (set! hyp-node-rows (cons (list hi) hyp-node-rows))
             (for-each
              (lambda (eid)
                (let ((ei (intern-ev eid)))
                  (set! ev-ref-rows (cons (list ei) ev-ref-rows))
                  (set! hyp-support-rows (cons (list hi ei) hyp-support-rows))))
              (.ref h 'supporting-evidence-ids))
             (for-each
              (lambda (eid)
                (let ((ei (intern-ev eid)))
                  (set! ev-ref-rows (cons (list ei) ev-ref-rows))
                  (set! hyp-contra-rows (cons (list hi ei) hyp-contra-rows))))
              (.ref h 'contradicting-evidence-ids))))
         sorted-hyps)
        ;; Populate branches & full Branch x Hypothesis cells
        (for-each
         (lambda (b)
           (let* ((bi (intern-br (.ref b 'branch-id)))
                  (bkind (.ref b 'branch-kind))
                  (preds (.ref b 'predicted-observations))
                  (impacts (.ref b 'cell-impacts))
                  (default-impact (if (eq? bkind 'destructive-remediation)
                                    'destructive-under-alternative
                                    'benign-observation)))
             (for-each
              (lambda (eid)
                (let ((ei (intern-ev eid)))
                  (set! ev-ref-rows (cons (list ei) ev-ref-rows))
                  (set! branch-ev-rows (cons (list bi ei) branch-ev-rows))))
              (.ref b 'evidence-refs))
             (for-each
              (lambda (h)
                (let* ((hid (.ref h 'hypothesis-id))
                       (hi (intern-hyp hid))
                       (obs (%lookup-alist preds hid ""))
                       (imp (%lookup-alist impacts hid default-impact)))
                  (when (%text? obs)
                    (set! cell-obs-rows (cons (list bi hi (intern-obs obs)) cell-obs-rows)))
                  (when (eq? imp 'destructive-under-alternative)
                    (set! cell-destructive-rows (cons (list bi hi) cell-destructive-rows)))))
              sorted-hyps)))
         sorted-branches)
        ;; Run Prepared ASCENT Fixpoint
        (let* ((rows-ht (run-hypothesis-matrix-ascent!
                         ev-node-rows ev-premise-rows ev-ref-rows hyp-node-rows
                         hyp-support-rows hyp-contra-rows branch-ev-rows
                         cell-obs-rows cell-destructive-rows))
               (invalid-ev-ids
                (%sorted-unique-strings
                 (map (lambda (r) (decode-ev (car r)))
                      (or (hash-get rows-ht 'lineage_invalid) '()))))
               (hyp-stale-map
                (%group-rows-by-first (or (hash-get rows-ht 'hyp_stale_ref) '())
                                      decode-hyp decode-ev))
               (hyp-contra-map
                (%group-rows-by-first (or (hash-get rows-ht 'hyp_contra_witness) '())
                                      decode-hyp decode-ev))
               (branch-stale-map
                (%group-rows-by-first (or (hash-get rows-ht 'branch_stale_ref) '())
                                      decode-br decode-ev))
               (branch-unsafe-map
                (%group-rows-by-first (or (hash-get rows-ht 'branch_unsafe_for_surviving) '())
                                      decode-br decode-hyp))
               (disc-map (make-hash-table))
               (_fill-disc
                (for-each
                 (lambda (r)
                   (let ((bid (decode-br (car r)))
                         (pair-str (string-append (decode-hyp (cadr r)) "<>" (decode-hyp (caddr r)))))
                     (hash-put! disc-map bid (cons pair-str (or (hash-get disc-map bid) '())))))
                 (or (hash-get rows-ht 'branch_discriminates_pair) '())))
               (surviving-set (make-hash-table))
               (_fill-surv
                (for-each
                 (lambda (r) (hash-put! surviving-set (decode-hyp (car r)) #t))
                 (or (hash-get rows-ht 'hyp_surviving) '())))
               (hyp-status-map (make-hash-table))
               (hyp-views
                (map (lambda (h)
                       (let* ((hid (.ref h 'hypothesis-id))
                              (stale-refs (or (hash-get hyp-stale-map hid) '()))
                              (witnesses (or (hash-get hyp-contra-map hid) '()))
                              (status (cond
                                       ((pair? stale-refs) 'lineage-invalidated)
                                       ((pair? witnesses) 'contradicted-with-witness)
                                       (else 'surviving))))
                         (hash-put! hyp-status-map hid status)
                         (.o (:: @ HypothesisStatusView.)
                             (hypothesis-id := hid)
                             (claim := (.ref h 'claim))
                             (status := status)
                             (supporting-evidence-ids := (.ref h 'supporting-evidence-ids))
                             (contradicting-evidence-ids := (.ref h 'contradicting-evidence-ids))
                             (strong-contradiction-witnesses := witnesses)
                             (stale-lineage-refs := stale-refs)
                             (open-questions := (.ref h 'open-questions)))))
                     sorted-hyps))
               (any-hyp-stale?
                (let loop ((rest hyp-views))
                  (cond
                   ((null? rest) #f)
                   ((eq? (.ref (car rest) 'status) 'lineage-invalidated) #t)
                   (else (loop (cdr rest))))))
               (cells
                (append-map
                 (lambda (b)
                   (let* ((bid (.ref b 'branch-id))
                          (bkind (.ref b 'branch-kind))
                          (preds (.ref b 'predicted-observations))
                          (impacts (.ref b 'cell-impacts))
                          (default-impact (if (eq? bkind 'destructive-remediation)
                                            'destructive-under-alternative
                                            'benign-observation))
                          (b-stale (or (hash-get branch-stale-map bid) '())))
                     (map (lambda (h)
                            (let* ((hid (.ref h 'hypothesis-id))
                                   (h-stale (or (hash-get hyp-stale-map hid) '()))
                                   (witnesses (or (hash-get hyp-contra-map hid) '()))
                                   (obs (%lookup-alist preds hid ""))
                                   (imp (%lookup-alist impacts hid default-impact))
                                   (combined-lineage
                                    (%sorted-unique-strings
                                     (append (.ref h 'supporting-evidence-ids)
                                             (.ref b 'evidence-refs))))
                                   (combined-stale
                                    (%sorted-unique-strings (append h-stale b-stale))))
                              (.o (:: @ HypothesisBranchMatrixCell.)
                                  (branch-id := bid)
                                  (hypothesis-id := hid)
                                  (hypothesis-status := (hash-ref hyp-status-map hid))
                                  (predicted-observation := obs)
                                  (cell-impact := imp)
                                  (evidence-lineage := combined-lineage)
                                  (stale-lineage-refs := combined-stale)
                                  (lineage-stale? := (pair? combined-stale))
                                  (strong-contradiction-witnesses := witnesses)
                                  (open-questions := (.ref h 'open-questions)))))
                          sorted-hyps)))
                 sorted-branches))
               (branch-verdicts
                (map (lambda (b)
                       (let* ((bid (.ref b 'branch-id))
                              (bkind (.ref b 'branch-kind))
                              (b-stale (or (hash-get branch-stale-map bid) '()))
                              (unsafe-hyps (or (hash-get branch-unsafe-map bid) '()))
                              (disc-pairs (%sorted-unique-strings (or (hash-get disc-map bid) '())))
                              (evaluated-count (length sorted-hyps))
                              (complete-matrix? #t)
                              (lineage-blocked? (or (pair? b-stale) any-hyp-stale?))
                              (safe-for-all? (null? unsafe-hyps))
                              (omission-blocked? (and (eq? bkind 'destructive-remediation)
                                                      (not claims-exhaustive?)))
                              (destructive-admissible?
                               (and (eq? bkind 'destructive-remediation)
                                    claims-exhaustive?
                                    complete-matrix?
                                    (not lineage-blocked?)
                                    safe-for-all?)))
                         (.o (:: @ HypothesisBranchVerdict.)
                             (branch-id := bid)
                             (question := (.ref b 'question))
                             (proposer := (.ref b 'proposer))
                             (branch-kind := bkind)
                             (evaluated-hypothesis-count := evaluated-count)
                             (matrix-complete? := complete-matrix?)
                             (discriminating-pairs := disc-pairs)
                             (discriminates-surviving-pair? := (pair? disc-pairs))
                             (unsafe-surviving-hypotheses := unsafe-hyps)
                             (safe-for-all-surviving? := safe-for-all?)
                             (stale-lineage-refs := b-stale)
                             (lineage-blocked? := lineage-blocked?)
                             (omission-blocked? := omission-blocked?)
                             (destructive-admissible? := destructive-admissible?))))
                     sorted-branches))
               (surviving-ids
                (map (lambda (v) (.ref v 'hypothesis-id))
                     (filter (lambda (v) (eq? (.ref v 'status) 'surviving)) hyp-views)))
               (contradicted-ids
                (map (lambda (v) (.ref v 'hypothesis-id))
                     (filter (lambda (v) (eq? (.ref v 'status) 'contradicted-with-witness)) hyp-views)))
               (lineage-invalidated-ids
                (map (lambda (v) (.ref v 'hypothesis-id))
                     (filter (lambda (v) (eq? (.ref v 'status) 'lineage-invalidated)) hyp-views)))
               ;; Semantic digest deliberately excludes missing-claim-count & model-fit-score
               ;; (Lean 4 Slice 77 missing_claim_and_model_fit_invariance_verdict).
               (semantic-digest
                (%digest
                 (list 'hypothesis-branch-matrix-result.v1
                       claims-exhaustive?
                       omitted-ids
                       invalid-ev-ids
                       (map (lambda (v)
                              (list (.ref v 'hypothesis-id)
                                    (.ref v 'status)
                                    (.ref v 'strong-contradiction-witnesses)
                                    (.ref v 'stale-lineage-refs)
                                    (.ref v 'open-questions)))
                            hyp-views)
                       (map (lambda (c)
                              (list (.ref c 'branch-id)
                                    (.ref c 'hypothesis-id)
                                    (.ref c 'hypothesis-status)
                                    (.ref c 'predicted-observation)
                                    (.ref c 'cell-impact)
                                    (.ref c 'lineage-stale?)))
                            cells)
                       (map (lambda (bv)
                              (list (.ref bv 'branch-id)
                                    (.ref bv 'branch-kind)
                                    (.ref bv 'discriminating-pairs)
                                    (.ref bv 'safe-for-all-surviving?)
                                    (.ref bv 'lineage-blocked?)
                                    (.ref bv 'omission-blocked?)
                                    (.ref bv 'destructive-admissible?)))
                            branch-verdicts)))))
          (.o (:: @ HypothesisBranchMatrixResult.)
              (hypotheses := hyp-views)
              (branches := sorted-branches)
              (cells := cells)
              (branch-verdicts := branch-verdicts)
              (hypothesis-count := (length hyp-views))
              (branch-count := (length sorted-branches))
              (cell-count := (length cells))
              (surviving-hypothesis-ids := surviving-ids)
              (contradicted-hypothesis-ids := contradicted-ids)
              (lineage-invalidated-hypothesis-ids := lineage-invalidated-ids)
              (invalidated-evidence-ids := invalid-ev-ids)
              (claims-exhaustive? := claims-exhaustive?)
              (omitted-hypothesis-ids := omitted-ids)
              (semantic-digest := semantic-digest)))))))
