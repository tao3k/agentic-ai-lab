;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Pure Agentic Evidence-Chain & Bi-Temporal Frontier Reconciliation Library
;;; (`modules/evidence-assessment/evidence-chain-frontier.ss`).
;;;
;;; Boundary:
;;;   1. 100% pure Scheme / POO / Gerbil-ASCENT / Bi-Temporal Causality — ZERO
;;;      disk I/O, ZERO VCS subprocesses, ZERO domain-specific assumptions.
;;;   2. Reconciles prior verified evidence-chain entries against currently
;;;      observed subject digests & working-tree dirtiness flags using:
;;;      - Stratified `gerbil-ascent` relational derivation (`covered-unchanged`,
;;;        `stale-dirty`, `stale-changed`, `stale-missing-digest`, `unexplored`),
;;;      - Real `modules/temporal-causality/time/bitemporal-cone` causal-cone
;;;        assessment (`agentic-ai-lab-bitemporal-mutation` +
;;;        `agentic-ai-lab-bitemporal-cone-assess`).
;;;   3. Fail-closed on missing or mismatched digests: missing digests NEVER
;;;      silently suppress re-verification.
;;;   4. Read-only receipt (`action-authorized?: #f`, `runtime-executed?: #f`).
;;;      Downstream host runtimes (such as `marlin-agent-core`) compose this
;;;      library with host-side VCS observations and `OrgContextSession.`.

(import (only-in :clan/poo/object .def .o .ref .slot? object?)
        (only-in :clan/poo/type Type. define-type)
        (only-in :std/crypto/digest sha256)
        (only-in :std/encoding/hex hex-encode)
        (only-in :std/list/list delete-duplicates/hash every filter)
        (only-in :gerbil-ascent/program/api
                 relational-fragment relational-compose
                 relational-prepare-queries relational-open-session
                 relational-session-prepare-replacements)
        (only-in :tao3k/agentic-ai-lab/modules/temporal-causality/time/objects
                 agentic-ai-lab-temporal-instant
                 agentic-ai-lab-temporal-axes)
        (only-in :tao3k/agentic-ai-lab/modules/temporal-causality/time/bitemporal-cone
                 agentic-ai-lab-bitemporal-mutation
                 agentic-ai-lab-bitemporal-cone-assess))

(export +evidence-chain-bitemporal-clock-domain+
        +evidence-chain-strong-strengths+
        +evidence-chain-strong-evidence-kinds+
        strong-witness-digest?
        EvidenceChainEntry.
        EvidenceChainEntryType
        evidence-chain-entry?
        make-evidence-chain-entry
        EvidenceChainSubjectState.
        EvidenceChainSubjectStateType
        evidence-chain-subject-state?
        make-evidence-chain-subject-state
        EvidenceChainFrontierPolicy.
        EvidenceChainFrontierPolicyType
        evidence-chain-frontier-policy?
        DefaultEvidenceChainFrontierPolicy
        StrictCodingReviewFrontierPolicy
        EvidenceChainFrontierResult.
        EvidenceChainFrontierResultType
        evidence-chain-frontier-result?
        reconcile-evidence-chain-frontier
        evidence-chain-frontier->wire-alist)

(def +evidence-chain-bitemporal-clock-domain+
  "agentic-ai-lab.evidence-chain.bitemporal.v1")

(def +evidence-chain-strong-strengths+
  '(strong-executable strong-formal strong-dual))

(def +evidence-chain-strong-evidence-kinds+
  '(differential-o0-o1
    compiler-rejection
    quint-soundness-invariant
    lean-soundness-theorem
    native-unit-test-probe
    aitia-9layer-witness
    certified-dossier
    git-blob-unchanged))

(def (%text? x) => :boolean
  (if (and (string? x) (> (string-length x) 0)) #t #f))

(def (%opt-text? x) => :boolean
  (if (or (not x) (string? x)) #t #f))

(def (%hex-char? ch) => :boolean
  (if (or (and (char>=? ch #\0) (char<=? ch #\9))
          (and (char>=? ch #\a) (char<=? ch #\f))
          (and (char>=? ch #\A) (char<=? ch #\F)))
    #t #f))

(def (strong-witness-digest? x) => :boolean
  (if (and (string? x)
           (>= (string-length x) 71)
           (string=? (substring x 0 7) "sha256:")
           (let loop ((i 7) (n (string-length x)))
             (cond
              ((>= i n) #t)
              ((%hex-char? (string-ref x i)) (loop (+ i 1) n))
              (else #f))))
    #t
    #f))

(def (%slots? value (names : :list)) => :boolean
  (if (and (object? value) (every (lambda (name) (.slot? value name)) names)) #t #f))

(def (%digest datum) => :string
  (string-append
   "sha256:"
   (hex-encode
    (sha256
     (string->utf8
      (call-with-output-string "" (lambda (port) (write datum port))))))))

(def (%sorted-unique-strings (xs : :list)) => :list
  (list-sort string<? (delete-duplicates/hash xs)))

(def *evidence-frontier-session-mutex* (make-mutex 'evidence-frontier-session))
(def *evidence-frontier-session-state* #f)

(def (ensure-evidence-frontier-session!)
  (or *evidence-frontier-session-state*
      (let* ((frag
              (relational-fragment
               (import)
               (source
                (prior_entry (eid subj rec_dig dir_code weak_rc) '())
                (subject_state (subj cur_dig dirty_bit) '())
                (candidate (subj) '())
                (requested_subject (subj) '())
                (equal_digest (d1 d2) '())
                (policy_flag (flag) '()))
               (private
                (has_state (subj))
                (weak_evidence_entry (eid subj weak_rc))
                (strong_entry (eid subj rec_dig dir_code))
                (stale_entry (eid subj reason_code))
                (covered_entry (eid subj))
                (wrong_direction_entry (eid subj))
                (covered_subject (subj))
                (stale_subject (subj))
                (backtrack_violation (subj eid))
                (unexplored_subject (subj)))
               (export
                (prior_entry prior_entry)
                (subject_state subject_state)
                (candidate candidate)
                (requested_subject requested_subject)
                (equal_digest equal_digest)
                (policy_flag policy_flag)
                (covered_entry covered_entry)
                (wrong_direction_entry wrong_direction_entry)
                (weak_evidence_entry weak_evidence_entry)
                (stale_entry stale_entry)
                (backtrack_violation backtrack_violation)
                (unexplored_subject unexplored_subject)
                (covered_subject covered_subject))
               (rule (has_state ?subj)
                     (subject_state ?subj ?cur ?dirty))
               ;; 0. Partition prior entries into strong vs weak-evidence (weak NEVER seals!)
               (rule (strong_entry ?eid ?subj ?rec ?dir)
                     (prior_entry ?eid ?subj ?rec ?dir 0))
               (rule (weak_evidence_entry ?eid ?subj 1)
                     (prior_entry ?eid ?subj ?rec ?dir 1))
               (rule (weak_evidence_entry ?eid ?subj 2)
                     (prior_entry ?eid ?subj ?rec ?dir 2))
               (rule (weak_evidence_entry ?eid ?subj 3)
                     (prior_entry ?eid ?subj ?rec ?dir 3))
               ;; 1. Missing current subject observation -> fail-closed stale (reason 1)
               (rule (stale_entry ?eid ?subj 1)
                     (strong_entry ?eid ?subj ?rec ?dir)
                     (not (has_state ?subj)))
               ;; 2. Working-tree dirty when reopen-on-dirty enabled -> stale (reason 2)
               (rule (stale_entry ?eid ?subj 2)
                     (policy_flag 3)
                     (strong_entry ?eid ?subj ?rec ?dir)
                     (subject_state ?subj ?cur 1))
               ;; 3. Missing or changed digest when reopen-on-digest-change enabled -> stale (reason 3)
               (rule (stale_entry ?eid ?subj 3)
                     (policy_flag 2)
                     (strong_entry ?eid ?subj ?rec ?dir)
                     (subject_state ?subj ?cur ?dirty)
                     (not (equal_digest ?rec ?cur)))
               ;; 4. Covered & unchanged (monotonic seal): ONLY strong entries with matching digest & clean tree
               (rule (covered_entry ?eid ?subj)
                     (policy_flag 1)
                     (strong_entry ?eid ?subj ?rec ?dir)
                     (subject_state ?subj ?cur 0)
                     (equal_digest ?rec ?cur))
               (rule (covered_entry ?eid ?subj)
                     (policy_flag 1)
                     (not (policy_flag 3))
                     (strong_entry ?eid ?subj ?rec ?dir)
                     (subject_state ?subj ?cur 1)
                     (equal_digest ?rec ?cur))
               ;; 4b. Sealed wrong-direction refutations (backed by strong evidence & unchanged)
               (rule (wrong_direction_entry ?eid ?subj)
                     (covered_entry ?eid ?subj)
                     (strong_entry ?eid ?subj ?rec 1))
               (rule (covered_subject ?subj)
                     (covered_entry ?eid ?subj))
               (rule (stale_subject ?subj)
                     (stale_entry ?eid ?subj ?rc))
               ;; 5. Monotonic No-Backtracking Violation: requested subject hits a sealed covered subject
               ;;    without any bi-temporal stale reopening!
               (rule (backtrack_violation ?subj ?eid)
                     (policy_flag 4)
                     (requested_subject ?subj)
                     (covered_entry ?eid ?subj)
                     (not (stale_subject ?subj)))
               ;; 6. Unexplored frontier: candidate not covered and not stale-reopened
               (rule (unexplored_subject ?subj)
                     (candidate ?subj)
                     (not (covered_subject ?subj))
                     (not (stale_subject ?subj)))))
             (composed (relational-compose (list frag) 8192 4096 8192))
             (sess (relational-open-session composed))
             (prep-rep (relational-session-prepare-replacements sess frag))
             (prep-q (relational-prepare-queries
                      frag
                      '(covered_entry
                        wrong_direction_entry
                        weak_evidence_entry
                        stale_entry
                        backtrack_violation
                        unexplored_subject
                        covered_subject)))
             (state (vector prep-rep prep-q)))
        (set! *evidence-frontier-session-state* state)
        state)))

;; ============================================================================
;; 1. POO Prototypes & Types
;; ============================================================================

(.def EvidenceChainEntry.
  kind: 'agentic-ai-lab.evidence-chain.entry.v1
  entry-id: ""
  subject: ""
  recorded-digest: ""
  status: 'verified
  source-kind: 'evidence-record
  direction: 'verified
  evidence-strength: 'strong-executable
  evidence-kind: 'certified-dossier
  witness-digest: ""
  loc-weight: 1
  valid-time: 1
  knowledge-time: 1)

(def (evidence-chain-entry? v) => :boolean
  (if (and (%slots? v '(kind entry-id subject recorded-digest status source-kind
                        direction evidence-strength evidence-kind witness-digest
                        loc-weight valid-time knowledge-time))
           (eq? (.ref v 'kind) 'agentic-ai-lab.evidence-chain.entry.v1)
           (%text? (.ref v 'entry-id))
           (%text? (.ref v 'subject))
           (string? (.ref v 'recorded-digest))
           (symbol? (.ref v 'status))
           (symbol? (.ref v 'source-kind))
           (symbol? (.ref v 'direction))
           (symbol? (.ref v 'evidence-strength))
           (symbol? (.ref v 'evidence-kind))
           (string? (.ref v 'witness-digest))
           (exact-integer? (.ref v 'loc-weight))
           (> (.ref v 'loc-weight) 0)
           (exact-integer? (.ref v 'valid-time))
           (exact-integer? (.ref v 'knowledge-time)))
    #t #f))

(define-type (EvidenceChainEntryType @ Type.)
  .element?: evidence-chain-entry?)

(def (make-evidence-chain-entry
      id-val subject-val digest-val
      status: (status-val 'verified)
      source-kind: (source-kind-val 'evidence-record)
      direction: (direction-val #f)
      evidence-strength: (strength-val 'strong-executable)
      evidence-kind: (ev-kind-val 'certified-dossier)
      witness-digest: (witness-val "")
      loc-weight: (loc-val 1)
      valid-time: (vt-val 1)
      knowledge-time: (kt-val 1))
  (let* ((eff-dir (cond
                   ((symbol? direction-val) direction-val)
                   ((memq status-val '(refuted-sound wrong-direction-refuted wrong-direction))
                    'wrong-direction-refuted)
                   ((memq status-val '(confirmed confirmed-defect confirmed-and-proven))
                    'confirmed-defect)
                   (else 'verified)))
         (obj (.o (:: @ EvidenceChainEntry.)
                  entry-id: id-val
                  subject: subject-val
                  recorded-digest: (if (string? digest-val) digest-val "")
                  status: status-val
                  source-kind: source-kind-val
                  direction: eff-dir
                  evidence-strength: strength-val
                  evidence-kind: ev-kind-val
                  witness-digest: (if (string? witness-val) witness-val "")
                  loc-weight: (if (and (exact-integer? loc-val) (> loc-val 0)) loc-val 1)
                  valid-time: vt-val
                  knowledge-time: kt-val)))
    (unless (evidence-chain-entry? obj)
      (error "invalid EvidenceChainEntry" id-val subject-val))
    obj))

(.def EvidenceChainSubjectState.
  kind: 'agentic-ai-lab.evidence-chain.subject-state.v1
  subject: ""
  current-digest: ""
  dirty?: #f
  loc-weight: 1)

(def (evidence-chain-subject-state? v) => :boolean
  (if (and (%slots? v '(kind subject current-digest dirty? loc-weight))
           (eq? (.ref v 'kind) 'agentic-ai-lab.evidence-chain.subject-state.v1)
           (%text? (.ref v 'subject))
           (%opt-text? (.ref v 'current-digest))
           (boolean? (.ref v 'dirty?))
           (exact-integer? (.ref v 'loc-weight))
           (> (.ref v 'loc-weight) 0))
    #t #f))

(define-type (EvidenceChainSubjectStateType @ Type.)
  .element?: evidence-chain-subject-state?)

(def (make-evidence-chain-subject-state
      subject-val digest-val
      dirty?: (dirty-val #f)
      loc-weight: (loc-val 1))
  (let ((obj (.o (:: @ EvidenceChainSubjectState.)
                 subject: subject-val
                 current-digest: (if (string? digest-val) digest-val "")
                 dirty?: (if dirty-val #t #f)
                 loc-weight: (if (and (exact-integer? loc-val) (> loc-val 0)) loc-val 1))))
    (unless (evidence-chain-subject-state? obj)
      (error "invalid EvidenceChainSubjectState" subject-val))
    obj))

(.def EvidenceChainFrontierPolicy.
  kind: 'agentic-ai-lab.evidence-chain.frontier-policy.v1
  skip-covered-unchanged?: #t
  reopen-on-digest-change?: #t
  reopen-on-dirty?: #t
  propagate-bitemporal-mutations?: #t
  forbid-backtracking?: #t
  require-strong-refutation-evidence?: #t
  require-strong-evidence-for-all?: #f
  exit-gate-target-pct: 90)

(def (evidence-chain-frontier-policy? v) => :boolean
  (if (and (%slots? v '(kind skip-covered-unchanged? reopen-on-digest-change?
                        reopen-on-dirty? propagate-bitemporal-mutations?
                        forbid-backtracking? require-strong-refutation-evidence?
                        require-strong-evidence-for-all? exit-gate-target-pct))
           (eq? (.ref v 'kind) 'agentic-ai-lab.evidence-chain.frontier-policy.v1)
           (boolean? (.ref v 'skip-covered-unchanged?))
           (boolean? (.ref v 'reopen-on-digest-change?))
           (boolean? (.ref v 'reopen-on-dirty?))
           (boolean? (.ref v 'propagate-bitemporal-mutations?))
           (boolean? (.ref v 'forbid-backtracking?))
           (boolean? (.ref v 'require-strong-refutation-evidence?))
           (boolean? (.ref v 'require-strong-evidence-for-all?))
           (exact-integer? (.ref v 'exit-gate-target-pct))
           (>= (.ref v 'exit-gate-target-pct) 1)
           (<= (.ref v 'exit-gate-target-pct) 100))
    #t #f))

(define-type (EvidenceChainFrontierPolicyType @ Type.)
  .element?: evidence-chain-frontier-policy?)

(def DefaultEvidenceChainFrontierPolicy
  (.o (:: @ EvidenceChainFrontierPolicy.)))

(def StrictCodingReviewFrontierPolicy
  (.o (:: @ EvidenceChainFrontierPolicy.)
      skip-covered-unchanged?: #t
      reopen-on-digest-change?: #t
      reopen-on-dirty?: #t
      propagate-bitemporal-mutations?: #t
      forbid-backtracking?: #t
      require-strong-refutation-evidence?: #t
      require-strong-evidence-for-all?: #t
      exit-gate-target-pct: 90))

(.def EvidenceChainFrontierResult.
  kind: 'agentic-ai-lab.evidence-chain.frontier-result.v1
  action-authorized?: #f
  runtime-executed?: #f)

(def (evidence-chain-frontier-result? v) => :boolean
  (if (and (%slots? v '(kind action-authorized? runtime-executed?
                        evidence-chain-digest cut policy
                        covered-unchanged wrong-direction-sealed
                        weak-evidence-rejected backtrack-violations
                        stale-reverify unexplored-frontier
                        progress-review
                        bitemporal-mutations bitemporal-mutation-subjects
                        bitemporal-cone-receipt bitemporal-cone-dirty?
                        ascent-derived-counts))
           (eq? (.ref v 'kind) 'agentic-ai-lab.evidence-chain.frontier-result.v1)
           (eq? (.ref v 'action-authorized?) #f)
           (eq? (.ref v 'runtime-executed?) #f)
           (%text? (.ref v 'evidence-chain-digest))
           (boolean? (.ref v 'bitemporal-cone-dirty?)))
    #t #f))

(define-type (EvidenceChainFrontierResultType @ Type.)
  .element?: evidence-chain-frontier-result?)

;; ============================================================================
;; 2. Stratified Gerbil-ASCENT + Bi-Temporal Causal-Cone Reconciliation
;; ============================================================================

(def (%index-strings (items : :list))
  (let* ((uniq (%sorted-unique-strings items))
         (str->i (make-hash-table))
         (i->str (make-vector (length uniq))))
    (let loop ((i 0) (rest uniq))
      (when (pair? rest)
        (hash-put! str->i (car rest) i)
        (vector-set! i->str i (car rest))
        (loop (+ i 1) (cdr rest))))
    (values str->i i->str)))

(def (%entry-strength-ok? entry (req-strong-refut? : :boolean) (req-strong-all? : :boolean))
  ;; Returns (values ok? weak-reason-code)
  ;; weak-reason-code: 0=strong, 1=weak-prose-strength, 2=missing-strong-witness-digest, 3=unrecognized-evidence-kind
  (let* ((dir (.ref entry 'direction))
         (strg (.ref entry 'evidence-strength))
         (evk (.ref entry 'evidence-kind))
         (wdig (.ref entry 'witness-digest))
         (is-wrong-dir? (eq? dir 'wrong-direction-refuted))
         (needs-witness? (or req-strong-all? (and is-wrong-dir? req-strong-refut?))))
    (cond
     ((not (memq strg +evidence-chain-strong-strengths+))
      (values #f 1))
     ((and needs-witness? (not (strong-witness-digest? wdig)))
      (values #f 2))
     ((and needs-witness? (not (memq evk +evidence-chain-strong-evidence-kinds+)))
      (values #f 3))
     (else
      (values #t 0)))))

(def (%pct (num : :fixnum) (denom : :fixnum)) => :fixnum
  (if (<= denom 0)
    100
    (quotient (* num 100) denom)))

(def (reconcile-evidence-chain-frontier
      prior-entries
      subject-states
      candidate-subjects
      policy: (policy-val DefaultEvidenceChainFrontierPolicy)
      cut: (cut-val 1)
      requested-subjects: (requested-subjects-val '())
      subject-loc-weights: (subject-loc-weights-val '()))
  (unless (and (list? prior-entries) (every evidence-chain-entry? prior-entries)
               (list? subject-states) (every evidence-chain-subject-state? subject-states)
               (list? candidate-subjects) (every %text? candidate-subjects)
               (list? requested-subjects-val) (every %text? requested-subjects-val)
               (evidence-chain-frontier-policy? policy-val)
               (exact-integer? cut-val) (> cut-val 0))
    (error "invalid reconcile-evidence-chain-frontier inputs"))
  (let* ((skip-covered? (.ref policy-val 'skip-covered-unchanged?))
         (reopen-change? (.ref policy-val 'reopen-on-digest-change?))
         (reopen-dirty? (.ref policy-val 'reopen-on-dirty?))
         (propagate-muts? (.ref policy-val 'propagate-bitemporal-mutations?))
         (forbid-backtrack? (.ref policy-val 'forbid-backtracking?))
         (req-strong-refut? (.ref policy-val 'require-strong-refutation-evidence?))
         (req-strong-all? (.ref policy-val 'require-strong-evidence-for-all?))
         (exit-gate-target (.ref policy-val 'exit-gate-target-pct))
         (all-subjects
          (append (map (lambda (e) (.ref e 'subject)) prior-entries)
                  (map (lambda (s) (.ref s 'subject)) subject-states)
                  candidate-subjects
                  requested-subjects-val))
         (all-entry-ids (map (lambda (e) (.ref e 'entry-id)) prior-entries))
         (all-digests
          (filter %text?
                  (append (map (lambda (e) (.ref e 'recorded-digest)) prior-entries)
                          (map (lambda (s) (.ref s 'current-digest)) subject-states)))))
    (let-values (((subj->i i->subj) (%index-strings all-subjects))
                 ((eid->i i->eid) (%index-strings all-entry-ids))
                 ((dig->i _i->dig) (%index-strings all-digests)))
      (let* ((entry-meta (make-hash-table))
             (loc-weight-tbl (make-hash-table))
             (_fill-weights
              (begin
                (for-each (lambda (e)
                            (let ((w (.ref e 'loc-weight)))
                              (when (> w 1)
                                (hash-put! loc-weight-tbl (.ref e 'subject) w))))
                          prior-entries)
                (for-each (lambda (s)
                            (let ((w (.ref s 'loc-weight)))
                              (when (or (> w 1) (not (hash-get loc-weight-tbl (.ref s 'subject))))
                                (hash-put! loc-weight-tbl (.ref s 'subject) w))))
                          subject-states)
                (for-each (lambda (kv)
                            (when (and (pair? kv) (%text? (car kv))
                                       (exact-integer? (cdr kv)) (> (cdr kv) 0))
                              (hash-put! loc-weight-tbl (car kv) (cdr kv))))
                          (if (list? subject-loc-weights-val) subject-loc-weights-val '()))))
             (weight-of (lambda (subj) (or (hash-get loc-weight-tbl subj) 1)))
             (_fill-meta
              (for-each
               (lambda (e)
                 (hash-put! entry-meta (list (.ref e 'entry-id) (.ref e 'subject))
                            (list (.ref e 'status)
                                  (.ref e 'source-kind)
                                  (.ref e 'direction)
                                  (.ref e 'evidence-strength)
                                  (.ref e 'evidence-kind)
                                  (.ref e 'witness-digest))))
               prior-entries))
             ;; Digest index -1 represents missing digest (NEVER in `equal-digest`, fail-closed!).
             (dig-idx (lambda (d) (if (%text? d) (hash-ref dig->i d) -1)))
             ;; Direction codes: 0=verified/confirmed, 1=wrong-direction-refuted
             ;; Strength codes: 0=strong, >0=weak reason code
             (prior-rows
              (map (lambda (e)
                     (let-values (((ok? weak-rc)
                                   (%entry-strength-ok? e req-strong-refut? req-strong-all?)))
                       (list (hash-ref eid->i (.ref e 'entry-id))
                             (hash-ref subj->i (.ref e 'subject))
                             (dig-idx (.ref e 'recorded-digest))
                             (if (eq? (.ref e 'direction) 'wrong-direction-refuted) 1 0)
                             (if ok? 0 weak-rc))))
                   prior-entries))
             (state-rows
              (map (lambda (s)
                     (list (hash-ref subj->i (.ref s 'subject))
                           (dig-idx (.ref s 'current-digest))
                           (if (.ref s 'dirty?) 1 0)))
                   subject-states))
             (candidate-rows
              (map (lambda (s) (list (hash-ref subj->i s)))
                   (%sorted-unique-strings candidate-subjects)))
             (requested-rows
              (map (lambda (s) (list (hash-ref subj->i s)))
                   (%sorted-unique-strings requested-subjects-val)))
             (equal-digest-rows
              (let loop ((i 0) (n (vector-length _i->dig)) (acc '()))
                (if (>= i n) acc (loop (+ i 1) n (cons (list i i) acc)))))
             ;; Policy flags: 1=skip-covered, 2=reopen-change, 3=reopen-dirty, 4=forbid-backtrack
             (policy-flag-rows
              (append (if skip-covered? '((1)) '())
                      (if reopen-change? '((2)) '())
                      (if reopen-dirty? '((3)) '())
                      (if forbid-backtrack? '((4)) '())))
             ;; Reason codes (stale): 1=missing-subject-state, 2=working-tree-dirty, 3=digest-changed-or-missing
             ;; Reason codes (weak):  1=weak-prose-strength, 2=missing-strong-witness-digest, 3=unrecognized-evidence-kind
             (replacements
              (list (cons 'prior_entry prior-rows)
                    (cons 'subject_state state-rows)
                    (cons 'candidate candidate-rows)
                    (cons 'requested_subject requested-rows)
                    (cons 'equal_digest equal-digest-rows)
                    (cons 'policy_flag policy-flag-rows)))
             (qres
              (begin
                (mutex-lock! *evidence-frontier-session-mutex*)
                (try
                 (let* ((state (ensure-evidence-frontier-session!))
                        (sol ((vector-ref state 0) replacements)))
                   ((vector-ref state 1) sol))
                 (catch (e)
                   (set! *evidence-frontier-session-state* #f)
                   (raise e))
                 (finally
                  (mutex-unlock! *evidence-frontier-session-mutex*)))))
             (raw-covered (list-ref qres 0))
             (raw-wrong-dir (list-ref qres 1))
             (raw-weak (list-ref qres 2))
             (raw-stale (list-ref qres 3))
             (raw-backtrack (list-ref qres 4))
             (raw-unexplored (list-ref qres 5))
             (raw-covered-subj (list-ref qres 6))
             (reason-sym (lambda (rc)
                           (cond ((= rc 1) 'missing-subject-state)
                                 ((= rc 2) 'working-tree-dirty)
                                 (else 'digest-changed-or-missing))))
             (weak-reason-sym (lambda (rc)
                                (cond ((= rc 1) 'weak-prose-only)
                                      ((= rc 2) 'missing-strong-witness-digest)
                                      (else 'unrecognized-evidence-kind))))
             (sort-eid-subj
              (lambda (rows)
                (list-sort
                 (lambda (a b)
                   (or (string<? (cadr a) (cadr b))
                       (and (string=? (cadr a) (cadr b))
                            (string<? (car a) (car b)))))
                 rows)))
             (covered-rows
              (sort-eid-subj
               (map (lambda (r)
                      (let* ((eid (vector-ref i->eid (car r)))
                             (subj (vector-ref i->subj (cadr r)))
                             (meta (or (hash-get entry-meta (list eid subj))
                                       '(verified evidence-record verified strong-executable certified-dossier ""))))
                        (list eid subj (car meta) (cadr meta) (caddr meta) (list-ref meta 4) (list-ref meta 5))))
                    raw-covered)))
             (wrong-dir-rows
              (sort-eid-subj
               (map (lambda (r)
                      (let* ((eid (vector-ref i->eid (car r)))
                             (subj (vector-ref i->subj (cadr r)))
                             (meta (or (hash-get entry-meta (list eid subj))
                                       '(refuted-sound probe wrong-direction-refuted strong-executable differential-o0-o1 ""))))
                        (list eid subj (list-ref meta 4) (list-ref meta 5))))
                    raw-wrong-dir)))
             (weak-rows
              (sort-eid-subj
               (map (lambda (r)
                      (let* ((eid (vector-ref i->eid (car r)))
                             (subj (vector-ref i->subj (cadr r)))
                             (wrc (caddr r))
                             (meta (or (hash-get entry-meta (list eid subj))
                                       '(refuted-sound probe wrong-direction-refuted weak-prose none ""))))
                        (list eid subj (weak-reason-sym wrc) (caddr meta))))
                    raw-weak)))
             (stale-rows
              (sort-eid-subj
               (map (lambda (r)
                      (let* ((eid (vector-ref i->eid (car r)))
                             (subj (vector-ref i->subj (cadr r)))
                             (rc (caddr r))
                             (meta (or (hash-get entry-meta (list eid subj))
                                       '(verified evidence-record verified strong-executable certified-dossier ""))))
                        (list eid subj (reason-sym rc) (car meta) (cadr meta))))
                    raw-stale)))
             (backtrack-rows
              (list-sort
               (lambda (a b)
                 (or (string<? (car a) (car b))
                     (and (string=? (car a) (car b))
                          (string<? (cadr a) (cadr b)))))
               (map (lambda (r)
                      (let* ((subj (vector-ref i->subj (car r)))
                             (eid (vector-ref i->eid (cadr r)))
                             (meta (or (hash-get entry-meta (list eid subj))
                                       '(verified evidence-record verified strong-executable certified-dossier ""))))
                        (list subj eid (caddr meta) (list-ref meta 5))))
                    raw-backtrack)))
             (unexplored-list
              (%sorted-unique-strings
               (map (lambda (r) (vector-ref i->subj (car r)))
                    raw-unexplored)))
             (stale-subjects
              (%sorted-unique-strings (map cadr stale-rows)))
             ;; Progress Review & Finite Exit-Gate Burndown
             (scope-subjects
              (%sorted-unique-strings
               (if (pair? candidate-subjects)
                 candidate-subjects
                 all-subjects)))
             (covered-subject-set
              (%sorted-unique-strings
               (map (lambda (r) (vector-ref i->subj (car r)))
                    raw-covered-subj)))
             (wrong-dir-subject-set (%sorted-unique-strings (map cadr wrong-dir-rows)))
             (confirmed-covered-subjects
              (filter (lambda (s) (not (member s wrong-dir-subject-set))) covered-subject-set))
             (scope-covered-subjects
              (filter (lambda (s) (and (member s covered-subject-set) (not (member s stale-subjects))))
                      scope-subjects))
             (sum-loc (lambda (xs) (foldl (lambda (s acc) (+ acc (weight-of s))) 0 xs)))
             (total-scope-count (length scope-subjects))
             (covered-scope-count (length scope-covered-subjects))
             (total-loc (sum-loc scope-subjects))
             (covered-loc (sum-loc scope-covered-subjects))
             (subj-pct (%pct covered-scope-count total-scope-count))
             (loc-pct (%pct covered-loc total-loc))
             (exit-gate-reached?
              (and (> total-scope-count 0)
                   (>= loc-pct exit-gate-target)
                   (null? stale-rows)
                   (null? weak-rows)
                   (null? backtrack-rows)))
             (phase-decision
              (cond
               ((pair? backtrack-rows) 'refused-backtrack)
               ((pair? weak-rows) 'refused-weak-evidence)
               (exit-gate-reached? 'exit-gate-reached)
               (else 'advance-unexplored-frontier)))
             (progress-review
              (.o (total-scope-subjects := total-scope-count)
                  (covered-scope-subjects := covered-scope-count)
                  (sealed-confirmed-count := (length confirmed-covered-subjects))
                  (sealed-wrong-direction-count := (length wrong-dir-subject-set))
                  (stale-reopened-count := (length stale-subjects))
                  (unexplored-count := (length unexplored-list))
                  (weak-evidence-rejected-count := (length weak-rows))
                  (backtrack-violation-count := (length backtrack-rows))
                  (covered-loc := covered-loc)
                  (total-loc := total-loc)
                  (subject-coverage-pct := subj-pct)
                  (loc-coverage-pct := loc-pct)
                  (exit-gate-target-pct := exit-gate-target)
                  (exit-gate-reached? := exit-gate-reached?)
                  (review-phase-decision := phase-decision)))
             ;; Build real Bi-Temporal Causality mutations & assess causal cone
             ;; using `agentic-ai-lab/modules/temporal-causality/time/bitemporal-cone`.
             (eff-cut (max 2 (+ cut-val 1)))
             (sealed-vt (agentic-ai-lab-temporal-instant
                         "evidence-chain:vt:sealed" +evidence-chain-bitemporal-clock-domain+
                         1 "agentic-ai-lab:evidence-chain" 'observed))
             (sealed-kt (agentic-ai-lab-temporal-instant
                         "evidence-chain:kt:sealed" +evidence-chain-bitemporal-clock-domain+
                         1 "agentic-ai-lab:evidence-chain" 'observed))
             (query-vt (agentic-ai-lab-temporal-instant
                        (string-append "evidence-chain:vt:query:" (number->string eff-cut))
                        +evidence-chain-bitemporal-clock-domain+
                        eff-cut "agentic-ai-lab:evidence-chain" 'observed))
             (query-kt (agentic-ai-lab-temporal-instant
                        (string-append "evidence-chain:kt:query:" (number->string eff-cut))
                        +evidence-chain-bitemporal-clock-domain+
                        eff-cut "agentic-ai-lab:evidence-chain" 'observed))
             (sealed-axes (agentic-ai-lab-temporal-axes "evidence-chain:sealed" sealed-vt sealed-kt #f))
             (query-axes (agentic-ai-lab-temporal-axes "evidence-chain:query" query-vt query-kt #f))
             (bitemp-muts
              (if propagate-muts?
                (map (lambda (subj)
                       (let* ((mid (string-append "ev-chain-mut:" subj))
                              (m-vt (agentic-ai-lab-temporal-instant
                                     (string-append mid ":vt")
                                     +evidence-chain-bitemporal-clock-domain+
                                     eff-cut "agentic-ai-lab:evidence-chain" 'observed))
                              (m-kt (agentic-ai-lab-temporal-instant
                                     (string-append mid ":kt")
                                     +evidence-chain-bitemporal-clock-domain+
                                     eff-cut "agentic-ai-lab:evidence-chain" 'observed))
                              (m-axes (agentic-ai-lab-temporal-axes mid m-vt m-kt #f)))
                         (agentic-ai-lab-bitemporal-mutation mid subj m-axes)))
                     stale-subjects)
                '()))
             (dep-subjects
              (let ((all-prior (%sorted-unique-strings (map (lambda (e) (.ref e 'subject)) prior-entries))))
                (if (pair? all-prior) all-prior '("evidence-chain:empty"))))
             (cone-receipt
              (agentic-ai-lab-bitemporal-cone-assess
               (string-append "evidence-chain:cone:" (number->string eff-cut))
               dep-subjects sealed-axes query-axes bitemp-muts))
             (cone-dirty? (.ref cone-receipt 'cone-dirty?))
             (counts
              (.o (prior-entries := (length prior-entries))
                  (subject-states := (length subject-states))
                  (candidates := (length candidate-rows))
                  (covered-unchanged := (length covered-rows))
                  (wrong-direction-sealed := (length wrong-dir-rows))
                  (weak-evidence-rejected := (length weak-rows))
                  (backtrack-violations := (length backtrack-rows))
                  (stale-reverify := (length stale-rows))
                  (unexplored-frontier := (length unexplored-list))
                  (bitemporal-mutations := (length bitemp-muts))))
             (chain-digest
              (%digest (list 'agentic-ai-lab.evidence-chain.frontier.v2
                             cut-val covered-rows wrong-dir-rows weak-rows
                             backtrack-rows stale-rows unexplored-list
                             loc-pct exit-gate-reached? phase-decision
                             (.ref cone-receipt 'semantic-digest)))))
        (.o (:: @ EvidenceChainFrontierResult.)
            (evidence-chain-digest := chain-digest)
            (cut := cut-val)
            (policy := policy-val)
            (covered-unchanged := covered-rows)
            (wrong-direction-sealed := wrong-dir-rows)
            (weak-evidence-rejected := weak-rows)
            (backtrack-violations := backtrack-rows)
            (stale-reverify := stale-rows)
            (unexplored-frontier := unexplored-list)
            (progress-review := progress-review)
            (bitemporal-mutations := bitemp-muts)
            (bitemporal-mutation-subjects := (if propagate-muts? stale-subjects '()))
            (bitemporal-cone-receipt := cone-receipt)
            (bitemporal-cone-dirty? := cone-dirty?)
            (ascent-derived-counts := counts))))))

(def (evidence-chain-frontier->wire-alist res) => :list
  (unless (evidence-chain-frontier-result? res)
    (error "expected EvidenceChainFrontierResult" res))
  (let ((counts (.ref res 'ascent-derived-counts))
        (cone (.ref res 'bitemporal-cone-receipt))
        (prog (.ref res 'progress-review)))
    (list
     (cons 'kind (.ref res 'kind))
     (cons 'action-authorized? #f)
     (cons 'runtime-executed? #f)
     (cons 'evidence-chain-digest (.ref res 'evidence-chain-digest))
     (cons 'bitemporal-cone-digest (.ref cone 'semantic-digest))
     (cons 'bitemporal-cone-dirty? (.ref res 'bitemporal-cone-dirty?))
     (cons 'covered-unchanged (.ref res 'covered-unchanged))
     (cons 'wrong-direction-sealed (.ref res 'wrong-direction-sealed))
     (cons 'weak-evidence-rejected (.ref res 'weak-evidence-rejected))
     (cons 'backtrack-violations (.ref res 'backtrack-violations))
     (cons 'stale-reverify (.ref res 'stale-reverify))
     (cons 'unexplored-frontier (.ref res 'unexplored-frontier))
     (cons 'bitemporal-mutation-subjects (.ref res 'bitemporal-mutation-subjects))
     (cons 'progress-review
           (list (cons 'total-scope-subjects (.ref prog 'total-scope-subjects))
                 (cons 'covered-scope-subjects (.ref prog 'covered-scope-subjects))
                 (cons 'sealed-confirmed-count (.ref prog 'sealed-confirmed-count))
                 (cons 'sealed-wrong-direction-count (.ref prog 'sealed-wrong-direction-count))
                 (cons 'stale-reopened-count (.ref prog 'stale-reopened-count))
                 (cons 'unexplored-count (.ref prog 'unexplored-count))
                 (cons 'weak-evidence-rejected-count (.ref prog 'weak-evidence-rejected-count))
                 (cons 'backtrack-violation-count (.ref prog 'backtrack-violation-count))
                 (cons 'covered-loc (.ref prog 'covered-loc))
                 (cons 'total-loc (.ref prog 'total-loc))
                 (cons 'subject-coverage-pct (.ref prog 'subject-coverage-pct))
                 (cons 'loc-coverage-pct (.ref prog 'loc-coverage-pct))
                 (cons 'exit-gate-target-pct (.ref prog 'exit-gate-target-pct))
                 (cons 'exit-gate-reached? (.ref prog 'exit-gate-reached?))
                 (cons 'review-phase-decision (.ref prog 'review-phase-decision))))
     (cons 'counts (list (cons 'prior-entries (.ref counts 'prior-entries))
                         (cons 'covered-unchanged (.ref counts 'covered-unchanged))
                         (cons 'wrong-direction-sealed (.ref counts 'wrong-direction-sealed))
                         (cons 'weak-evidence-rejected (.ref counts 'weak-evidence-rejected))
                         (cons 'backtrack-violations (.ref counts 'backtrack-violations))
                         (cons 'stale-reverify (.ref counts 'stale-reverify))
                         (cons 'unexplored-frontier (.ref counts 'unexplored-frontier))
                         (cons 'bitemporal-mutations (.ref counts 'bitemporal-mutations)))))))
