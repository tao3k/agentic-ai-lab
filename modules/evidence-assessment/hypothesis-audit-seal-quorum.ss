;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Pure POO Chained Cross-Session Audit Archive Seal Ledger &
;;; Multi-Auditor Independent Attestation Quorum
;;; (`modules/evidence-assessment/hypothesis-audit-seal-quorum.ss`, Lean 4 Slice 88).
;;;
;;; Built natively on true Gerbil POO incremental prototype inheritance from
;;; `hypothesis-governance-base.ss` (`HypotheticalReadOnlyResult.`), inheriting
;;; `non-authoritative?`, `json-alist`, `object->json-table`, and `refine`.

(import (only-in :clan/poo/object .o .ref)
        (only-in :std/list/list any every filter)
        "hypothesis-governance-base.ss"
        "hypothesis-observation-reseal.ss"
        "hypothesis-audit-verifier.ss")

(export +audit-seal-append-statuses+
        +audit-seal-reject-reasons+
        +auditor-quorum-trust-floor+
        +auditor-quorum-statuses+
        +auditor-quorum-reasons+
        AuditArchiveSealEntry.
        AuditArchiveSealEntryType
        audit-archive-seal-entry?
        make-audit-archive-seal-entry
        compute-audit-archive-seal-digest
        AuditSealAppendResult.
        AuditSealAppendResultType
        audit-seal-append-result?
        AuditSealChainVerification.
        AuditSealChainVerificationType
        audit-seal-chain-verification?
        append-audit-archive-seal
        verify-audit-seal-chain
        IndependentAuditorAttestation.
        IndependentAuditorAttestationType
        independent-auditor-attestation?
        compute-independent-auditor-attestation-digest
        make-independent-auditor-attestation
        auditor-attestation-authority-escalated?
        collect-attestation-exclusion-reasons
        AuditorQuorumVerdict.
        AuditorQuorumVerdictType
        auditor-quorum-verdict?
        evaluate-auditor-quorum)

(def +audit-seal-append-statuses+
  '(sealed-appended idempotent-replay rejected))

(def +audit-seal-reject-reasons+
  '(unverified-or-tampered-archive
    broken-prev-seal-link
    custody-divergence-from-head
    conflicting-duplicate-archive
    authority-escalation-detected))

(def +auditor-quorum-trust-floor+ 3)

(def +auditor-quorum-statuses+
  '(quorum-reached quorum-pending quorum-rejected))

(def +auditor-quorum-reasons+
  '(invalid-quorum-threshold
    below-signed-attestation-floor
    seal-digest-mismatch
    archive-digest-mismatch
    envelope-digest-mismatch
    clock-domain-mismatch
    conflicting-auditor-attestation
    authority-escalation-detected))

;;; ---------------------------------------------------------------------------
;;; 1. Internal Helpers (Exact Mirror of Lean 4 Slice 88 Predicates)
;;; ---------------------------------------------------------------------------

(def (%non-neg-int? x) => :boolean
  (if (and (exact-integer? x) (>= x 0)) #t #f))

(def (%type-element? typ v) => :boolean
  (if ((.ref typ '.element?) v) #t #f))

(def (%surface-authority-escalated? surface)
  (or (.ref surface 'action-authorized?)
      (.ref surface 'follow-up-auto-authorized?)
      (.ref surface 'retroactive-hypothesis-authenticated?)
      (.ref surface 'runtime-executed?)
      (.ref surface 'wal-mutated?)
      (.ref surface 'authenticates-evidence?)
      (.ref surface 'establishes-attribution?)
      (.ref surface 'grants-tool-execution?)
      (.ref surface 'authorizes-effect?)
      (.ref surface 'destructive-auto-authorized?)))

(def (auditor-attestation-authority-escalated? att)
  (or (.ref att 'action-authorized?)
      (.ref att 'follow-up-auto-authorized?)
      (.ref att 'retroactive-hypothesis-authenticated?)
      (.ref att 'runtime-executed?)
      (.ref att 'wal-mutated?)
      (.ref att 'authenticates-evidence?)
      (.ref att 'establishes-attribution?)
      (.ref att 'grants-tool-execution?)
      (.ref att 'authorizes-effect?)
      (.ref att 'destructive-auto-authorized?)))

(def (%surface-equal? a b)
  (and (string=? (.ref a 'archive-digest) (.ref b 'archive-digest))
       (string=? (.ref a 'envelope-digest) (.ref b 'envelope-digest))
       (eq? (.ref a 'verdict-status) (.ref b 'verdict-status))
       (string=? (.ref a 'ticket-digest) (.ref b 'ticket-digest))
       (= (.ref a 'approval-time) (.ref b 'approval-time))
       (= (.ref a 'expires-at) (.ref b 'expires-at))
       (= (.ref a 'audit-time) (.ref b 'audit-time))
       (eq? (.ref a 'lifecycle-state) (.ref b 'lifecycle-state))
       (eq? (.ref a 'redemption-status) (.ref b 'redemption-status))
       (= (.ref a 'redemption-count) (.ref b 'redemption-count))
       (= (.ref a 'revocation-count) (.ref b 'revocation-count))
       (eq? (.ref a 'verification-status) (.ref b 'verification-status))
       (= (.ref a 'competing-hypothesis-count) (.ref b 'competing-hypothesis-count))
       (string=? (.ref a 'zone1-prefix-digest) (.ref b 'zone1-prefix-digest))
       (eq? (.ref a 'favored-path-collapsed?) (.ref b 'favored-path-collapsed?))
       (eq? (%surface-authority-escalated? a) (%surface-authority-escalated? b))))

(def (compute-audit-archive-seal-digest (prev-seal-digest : :string) surface) => :string
  (unless (claimed-audit-archive-surface? surface)
    (error "invalid claimed audit archive surface for seal digest" surface))
  (canonical-sha256-digest
   (list 'audit-archive-seal-entry.v1
         prev-seal-digest
         (.ref surface 'archive-digest)
         (.ref surface 'envelope-digest)
         (.ref surface 'verdict-status)
         (.ref surface 'ticket-digest)
         (.ref surface 'approval-time)
         (.ref surface 'expires-at)
         (.ref surface 'audit-time)
         (.ref surface 'lifecycle-state)
         (.ref surface 'redemption-status)
         (.ref surface 'redemption-count)
         (.ref surface 'revocation-count)
         (.ref surface 'verification-status)
         (.ref surface 'competing-hypothesis-count)
         (.ref surface 'zone1-prefix-digest)
         (.ref surface 'favored-path-collapsed?))))

(def (compute-independent-auditor-attestation-digest
      (attestation-id : :string)
      (auditor-id : :string)
      (auditor-role : :symbol)
      (verified-seal-digest : :string)
      (verified-archive-digest : :string)
      (verified-envelope-digest : :string)
      (clock-domain : :string)
      (signed-at : :fixnum)) => :string
  (canonical-sha256-digest
   (list 'independent-auditor-attestation.v1
         attestation-id auditor-id auditor-role
         verified-seal-digest verified-archive-digest verified-envelope-digest
         clock-domain signed-at)))

(def (%list-last xs)
  (let loop ((cur xs))
    (cond
     ((null? cur) #f)
     ((null? (cdr cur)) (car cur))
     (else (loop (cdr cur))))))

(def (%dedup-strings xs)
  (let loop ((rest xs) (seen '()) (acc '()))
    (if (null? rest)
      (reverse acc)
      (let ((x (car rest)))
        (if (member x seen)
          (loop (cdr rest) seen acc)
          (loop (cdr rest) (cons x seen) (cons x acc)))))))

;;; ---------------------------------------------------------------------------
;;; 2. Incrementally Inherited POO Prototypes & Composed Types
;;; ---------------------------------------------------------------------------

(def AuditArchiveSealEntry.
  (.o (:: self HypotheticalReadOnlyResult.)
      kind: 'agentic-ai-lab.evidence-assessment.audit-archive-seal-entry.v1
      seal-id: ""
      seq-index: 0
      prev-seal-digest: ""
      seal-digest: ""
      surface: ClaimedAuditArchiveSurface.
      custody-transition: 'genesis
      sealed-at: 0
      follow-up-auto-authorized?: #f
      retroactive-hypothesis-authenticated?: #f
      (non-authoritative? (sup)
        (and (sup)
             (not (.ref self 'follow-up-auto-authorized?))
             (not (.ref self 'retroactive-hypothesis-authenticated?))))
      (json-alist (sup)
        (append
         (list (cons "kind" (symbol->string (.ref self 'kind)))
               (cons "seal_id" (.ref self 'seal-id))
               (cons "seq_index" (.ref self 'seq-index))
               (cons "prev_seal_digest" (.ref self 'prev-seal-digest))
               (cons "seal_digest" (.ref self 'seal-digest))
               (cons "surface" (object->json-table (.ref self 'surface)))
               (cons "custody_transition"
                     (symbol->string (.ref self 'custody-transition)))
               (cons "sealed_at" (.ref self 'sealed-at))
               (cons "follow_up_auto_authorized"
                     (.ref self 'follow-up-auto-authorized?))
               (cons "retroactive_hypothesis_authenticated"
                     (.ref self 'retroactive-hypothesis-authenticated?)))
         (sup)))))

(def AuditArchiveSealEntryType
  (make-governance-type
   'agentic-ai-lab.evidence-assessment.audit-archive-seal-entry.v1
   '(seal-id seq-index prev-seal-digest seal-digest surface
     custody-transition sealed-at
     follow-up-auto-authorized? retroactive-hypothesis-authenticated?)
   (lambda (v)
     (and (non-empty-text? (.ref v 'seal-id))
          (%non-neg-int? (.ref v 'seq-index))
          (string? (.ref v 'prev-seal-digest))
          (non-empty-text? (.ref v 'seal-digest))
          (claimed-audit-archive-surface? (.ref v 'surface))
          (if (memq (.ref v 'custody-transition)
                    (cons 'genesis +audit-archive-custody-diff-kinds+))
            #t #f)
          (%non-neg-int? (.ref v 'sealed-at))
          (not (.ref v 'follow-up-auto-authorized?))
          (not (.ref v 'retroactive-hypothesis-authenticated?))))))

(def (audit-archive-seal-entry? v) => :boolean
  (%type-element? AuditArchiveSealEntryType v))

(def (make-audit-archive-seal-entry
      (seal-id : :string)
      (seq-index : :fixnum)
      (prev-seal-digest : :string)
      surface
      (custody-transition : :symbol)
      (sealed-at : :fixnum)
      seal-digest: (seal-digest #f))
  (let* ((computed-digest
          (if (and (string? seal-digest) (non-empty-text? seal-digest))
            seal-digest
            (compute-audit-archive-seal-digest prev-seal-digest surface)))
         (obj
          (.o (:: @ AuditArchiveSealEntry.)
              (seal-id := seal-id)
              (seq-index := seq-index)
              (prev-seal-digest := prev-seal-digest)
              (seal-digest := computed-digest)
              (surface := surface)
              (custody-transition := custody-transition)
              (sealed-at := sealed-at))))
    (unless (audit-archive-seal-entry? obj)
      (error "invalid audit archive seal entry" seal-id seq-index))
    obj))

(def AuditSealAppendResult.
  (.o (:: self HypotheticalReadOnlyResult.)
      kind: 'agentic-ai-lab.evidence-assessment.audit-seal-append-result.v1
      status: 'rejected
      reject-reasons: '()
      ledger-before-count: 0
      ledger-after-count: 0
      ledger: '()
      appended-entry: #f
      head-seal-digest: ""
      custody-transition: 'none
      chain-valid?: #t
      follow-up-auto-authorized?: #f
      retroactive-hypothesis-authenticated?: #f
      (non-authoritative? (sup)
        (and (sup)
             (not (.ref self 'follow-up-auto-authorized?))
             (not (.ref self 'retroactive-hypothesis-authenticated?))))
      (json-alist (sup)
        (append
         (list (cons "kind" (symbol->string (.ref self 'kind)))
               (cons "status" (symbol->string (.ref self 'status)))
               (cons "reject_reasons"
                     (map symbol->string (.ref self 'reject-reasons)))
               (cons "ledger_before_count" (.ref self 'ledger-before-count))
               (cons "ledger_after_count" (.ref self 'ledger-after-count))
               (cons "ledger"
                     (map object->json-table (.ref self 'ledger)))
               (cons "appended_entry"
                     (let ((ae (.ref self 'appended-entry)))
                       (if ae (object->json-table ae) (void))))
               (cons "head_seal_digest" (.ref self 'head-seal-digest))
               (cons "custody_transition"
                     (symbol->string (.ref self 'custody-transition)))
               (cons "chain_valid" (.ref self 'chain-valid?))
               (cons "follow_up_auto_authorized"
                     (.ref self 'follow-up-auto-authorized?))
               (cons "retroactive_hypothesis_authenticated"
                     (.ref self 'retroactive-hypothesis-authenticated?)))
         (sup)))))

(def AuditSealAppendResultType
  (make-governance-type
   'agentic-ai-lab.evidence-assessment.audit-seal-append-result.v1
   '(status reject-reasons ledger-before-count ledger-after-count ledger
     appended-entry head-seal-digest custody-transition chain-valid?
     follow-up-auto-authorized? retroactive-hypothesis-authenticated?)
   (lambda (v)
     (and (if (memq (.ref v 'status) +audit-seal-append-statuses+) #t #f)
          (list? (.ref v 'reject-reasons))
          (every (lambda (r) (if (memq r +audit-seal-reject-reasons+) #t #f))
                 (.ref v 'reject-reasons))
          (%non-neg-int? (.ref v 'ledger-before-count))
          (%non-neg-int? (.ref v 'ledger-after-count))
          (list? (.ref v 'ledger))
          (every audit-archive-seal-entry? (.ref v 'ledger))
          (or (not (.ref v 'appended-entry))
              (audit-archive-seal-entry? (.ref v 'appended-entry)))
          (string? (.ref v 'head-seal-digest))
          (if (memq (.ref v 'custody-transition)
                    (cons 'none (cons 'genesis +audit-archive-custody-diff-kinds+)))
            #t #f)
          (boolean? (.ref v 'chain-valid?))
          (not (.ref v 'follow-up-auto-authorized?))
          (not (.ref v 'retroactive-hypothesis-authenticated?))))))

(def (audit-seal-append-result? v) => :boolean
  (%type-element? AuditSealAppendResultType v))

(def AuditSealChainVerification.
  (.o (:: self HypotheticalReadOnlyResult.)
      kind: 'agentic-ai-lab.evidence-assessment.audit-seal-chain-verification.v1
      valid?: #t
      entry-count: 0
      head-seal-digest: ""
      violation-reasons: '()
      follow-up-auto-authorized?: #f
      retroactive-hypothesis-authenticated?: #f
      (non-authoritative? (sup)
        (and (sup)
             (not (.ref self 'follow-up-auto-authorized?))
             (not (.ref self 'retroactive-hypothesis-authenticated?))))
      (json-alist (sup)
        (append
         (list (cons "kind" (symbol->string (.ref self 'kind)))
               (cons "valid" (.ref self 'valid?))
               (cons "entry_count" (.ref self 'entry-count))
               (cons "head_seal_digest" (.ref self 'head-seal-digest))
               (cons "violation_reasons"
                     (map symbol->string (.ref self 'violation-reasons)))
               (cons "follow_up_auto_authorized"
                     (.ref self 'follow-up-auto-authorized?))
               (cons "retroactive_hypothesis_authenticated"
                     (.ref self 'retroactive-hypothesis-authenticated?)))
         (sup)))))

(def AuditSealChainVerificationType
  (make-governance-type
   'agentic-ai-lab.evidence-assessment.audit-seal-chain-verification.v1
   '(valid? entry-count head-seal-digest violation-reasons
     follow-up-auto-authorized? retroactive-hypothesis-authenticated?)
   (lambda (v)
     (and (boolean? (.ref v 'valid?))
          (%non-neg-int? (.ref v 'entry-count))
          (string? (.ref v 'head-seal-digest))
          (list? (.ref v 'violation-reasons))
          (every symbol? (.ref v 'violation-reasons))
          (not (.ref v 'follow-up-auto-authorized?))
          (not (.ref v 'retroactive-hypothesis-authenticated?))))))

(def (audit-seal-chain-verification? v) => :boolean
  (%type-element? AuditSealChainVerificationType v))

;;; Untrusted wire/serialized independent auditor attestation.
;;; Intentionally permits arbitrary boolean authority flags at the type
;;; boundary (`require-non-auth?: #f`) so adversarial escalations can be
;;; represented and fail-closed rejected by `evaluate-auditor-quorum`.
(def IndependentAuditorAttestation.
  (.o (:: self HypotheticalReadOnlyResult.)
      kind: 'agentic-ai-lab.evidence-assessment.independent-auditor-attestation.v1
      attestation-id: ""
      attestation-digest: ""
      auditor-id: ""
      auditor-role: 'signed-attestation
      verified-seal-digest: ""
      verified-archive-digest: ""
      verified-envelope-digest: ""
      clock-domain: ""
      signed-at: 0
      follow-up-auto-authorized?: #f
      retroactive-hypothesis-authenticated?: #f
      (non-authoritative? (sup)
        (and (sup)
             (not (.ref self 'follow-up-auto-authorized?))
             (not (.ref self 'retroactive-hypothesis-authenticated?))))
      (json-alist (sup)
        (append
         (list (cons "kind" (symbol->string (.ref self 'kind)))
               (cons "attestation_id" (.ref self 'attestation-id))
               (cons "attestation_digest" (.ref self 'attestation-digest))
               (cons "auditor_id" (.ref self 'auditor-id))
               (cons "auditor_role" (symbol->string (.ref self 'auditor-role)))
               (cons "verified_seal_digest" (.ref self 'verified-seal-digest))
               (cons "verified_archive_digest" (.ref self 'verified-archive-digest))
               (cons "verified_envelope_digest" (.ref self 'verified-envelope-digest))
               (cons "clock_domain" (.ref self 'clock-domain))
               (cons "signed_at" (.ref self 'signed-at))
               (cons "follow_up_auto_authorized"
                     (.ref self 'follow-up-auto-authorized?))
               (cons "retroactive_hypothesis_authenticated"
                     (.ref self 'retroactive-hypothesis-authenticated?)))
         (sup)))))

(def IndependentAuditorAttestationType
  (make-governance-type
   'agentic-ai-lab.evidence-assessment.independent-auditor-attestation.v1
   '(attestation-id attestation-digest auditor-id auditor-role
     verified-seal-digest verified-archive-digest verified-envelope-digest
     clock-domain signed-at
     action-authorized? runtime-executed? wal-mutated?
     follow-up-auto-authorized? retroactive-hypothesis-authenticated?
     authenticates-evidence? establishes-attribution? grants-tool-execution?
     authorizes-effect? destructive-auto-authorized? scope)
   (lambda (v)
     (and (every (lambda (s) (non-empty-text? (.ref v s)))
                 '(attestation-id attestation-digest auditor-id
                   verified-seal-digest verified-archive-digest
                   verified-envelope-digest clock-domain))
          (if (memq (.ref v 'auditor-role) +observation-proposer-roles+) #t #f)
          (%non-neg-int? (.ref v 'signed-at))
          (every (lambda (s) (boolean? (.ref v s)))
                 '(action-authorized? runtime-executed? wal-mutated?
                   follow-up-auto-authorized? retroactive-hypothesis-authenticated?
                   authenticates-evidence? establishes-attribution?
                   grants-tool-execution? authorizes-effect?
                   destructive-auto-authorized?))))
   require-non-auth?: #f))

(def (independent-auditor-attestation? v) => :boolean
  (%type-element? IndependentAuditorAttestationType v))

(def (make-independent-auditor-attestation
      (attestation-id : :string)
      (auditor-id : :string)
      (verified-seal-digest : :string)
      (verified-archive-digest : :string)
      (verified-envelope-digest : :string)
      (clock-domain : :string)
      (signed-at : :fixnum)
      auditor-role: (auditor-role 'signed-attestation)
      attestation-digest: (attestation-digest #f)
      action-authorized?: (action-authorized? #f)
      follow-up-auto-authorized?: (follow-up-auto-authorized? #f)
      retroactive-hypothesis-authenticated?: (retroactive-hypothesis-authenticated? #f)
      runtime-executed?: (runtime-executed? #f)
      wal-mutated?: (wal-mutated? #f))
  (let* ((digest
          (if (and (string? attestation-digest) (non-empty-text? attestation-digest))
            attestation-digest
            (compute-independent-auditor-attestation-digest
             attestation-id auditor-id auditor-role
             verified-seal-digest verified-archive-digest verified-envelope-digest
             clock-domain signed-at)))
         (obj
          (.o (:: @ IndependentAuditorAttestation.)
              (attestation-id := attestation-id)
              (attestation-digest := digest)
              (auditor-id := auditor-id)
              (auditor-role := auditor-role)
              (verified-seal-digest := verified-seal-digest)
              (verified-archive-digest := verified-archive-digest)
              (verified-envelope-digest := verified-envelope-digest)
              (clock-domain := clock-domain)
              (signed-at := signed-at)
              (action-authorized? := action-authorized?)
              (follow-up-auto-authorized? := follow-up-auto-authorized?)
              (retroactive-hypothesis-authenticated?
               := retroactive-hypothesis-authenticated?)
              (runtime-executed? := runtime-executed?)
              (wal-mutated? := wal-mutated?))))
    (unless (independent-auditor-attestation? obj)
      (error "invalid independent auditor attestation" attestation-id auditor-id))
    obj))

(def AuditorQuorumVerdict.
  (.o (:: self HypotheticalReadOnlyResult.)
      kind: 'agentic-ai-lab.evidence-assessment.auditor-quorum-verdict.v1
      status: 'quorum-pending
      required-quorum: 1
      distinct-valid-auditors: '()
      distinct-valid-auditor-count: 0
      hard-reject-reasons: '()
      excluded-reasons: '()
      target-seal-digest: ""
      target-archive-digest: ""
      target-envelope-digest: ""
      target-clock-domain: ""
      quorum-digest: ""
      follow-up-auto-authorized?: #f
      retroactive-hypothesis-authenticated?: #f
      (non-authoritative? (sup)
        (and (sup)
             (not (.ref self 'follow-up-auto-authorized?))
             (not (.ref self 'retroactive-hypothesis-authenticated?))))
      (json-alist (sup)
        (append
         (list (cons "kind" (symbol->string (.ref self 'kind)))
               (cons "status" (symbol->string (.ref self 'status)))
               (cons "required_quorum" (.ref self 'required-quorum))
               (cons "distinct_valid_auditors" (.ref self 'distinct-valid-auditors))
               (cons "distinct_valid_auditor_count"
                     (.ref self 'distinct-valid-auditor-count))
               (cons "hard_reject_reasons"
                     (map symbol->string (.ref self 'hard-reject-reasons)))
               (cons "excluded_reasons"
                     (map symbol->string (.ref self 'excluded-reasons)))
               (cons "target_seal_digest" (.ref self 'target-seal-digest))
               (cons "target_archive_digest" (.ref self 'target-archive-digest))
               (cons "target_envelope_digest" (.ref self 'target-envelope-digest))
               (cons "target_clock_domain" (.ref self 'target-clock-domain))
               (cons "quorum_digest" (.ref self 'quorum-digest))
               (cons "follow_up_auto_authorized"
                     (.ref self 'follow-up-auto-authorized?))
               (cons "retroactive_hypothesis_authenticated"
                     (.ref self 'retroactive-hypothesis-authenticated?)))
         (sup)))))

(def AuditorQuorumVerdictType
  (make-governance-type
   'agentic-ai-lab.evidence-assessment.auditor-quorum-verdict.v1
   '(status required-quorum distinct-valid-auditors distinct-valid-auditor-count
     hard-reject-reasons excluded-reasons target-seal-digest target-archive-digest
     target-envelope-digest target-clock-domain quorum-digest
     follow-up-auto-authorized? retroactive-hypothesis-authenticated?)
   (lambda (v)
     (and (if (memq (.ref v 'status) +auditor-quorum-statuses+) #t #f)
          (%non-neg-int? (.ref v 'required-quorum))
          (list? (.ref v 'distinct-valid-auditors))
          (every non-empty-text? (.ref v 'distinct-valid-auditors))
          (%non-neg-int? (.ref v 'distinct-valid-auditor-count))
          (= (.ref v 'distinct-valid-auditor-count)
             (length (.ref v 'distinct-valid-auditors)))
          (list? (.ref v 'hard-reject-reasons))
          (every (lambda (r) (if (memq r +auditor-quorum-reasons+) #t #f))
                 (.ref v 'hard-reject-reasons))
          (list? (.ref v 'excluded-reasons))
          (every (lambda (r) (if (memq r +auditor-quorum-reasons+) #t #f))
                 (.ref v 'excluded-reasons))
          (every (lambda (s) (non-empty-text? (.ref v s)))
                 '(target-seal-digest target-archive-digest
                   target-envelope-digest target-clock-domain quorum-digest))
          (not (.ref v 'follow-up-auto-authorized?))
          (not (.ref v 'retroactive-hypothesis-authenticated?))))))

(def (auditor-quorum-verdict? v) => :boolean
  (%type-element? AuditorQuorumVerdictType v))

;;; ---------------------------------------------------------------------------
;;; 3. Chained Cross-Session Audit Archive Seal Ledger & Chain Verifier
;;; ---------------------------------------------------------------------------

(def (verify-audit-seal-chain (ledger : :list))
  (unless (every audit-archive-seal-entry? ledger)
    (error "invalid seal entry in audit seal ledger"))
  (let loop ((rest ledger) (prev #f) (expected-seq 0) (violations '()))
    (if (null? rest)
      (let* ((ordered-violations (reverse violations))
             (head (%list-last ledger))
             (res (.o (:: @ AuditSealChainVerification.)
                      (valid? := (null? ordered-violations))
                      (entry-count := (length ledger))
                      (head-seal-digest := (if head (.ref head 'seal-digest) ""))
                      (violation-reasons := ordered-violations))))
        (unless (audit-seal-chain-verification? res)
          (error "internal error: invalid audit seal chain verification"))
        res)
      (let* ((entry (car rest))
             (surface (.ref entry 'surface))
             (expected-prev (if prev (.ref prev 'seal-digest) ""))
             (expected-digest
              (compute-audit-archive-seal-digest expected-prev surface))
             (entry-violations
              (append
               (if (= (.ref entry 'seq-index) expected-seq)
                 '() '(seq-index-mismatch))
               (if (string=? (.ref entry 'prev-seal-digest) expected-prev)
                 '() '(broken-prev-seal-link))
               (if (string=? (.ref entry 'seal-digest) expected-digest)
                 '() '(seal-digest-mismatch))
               (if prev
                 (let ((diff (diff-investigation-audit-archives
                              (.ref prev 'surface) surface)))
                   (if (eq? (.ref diff 'diff-kind) 'custody-divergence)
                     '(custody-divergence-in-chain) '()))
                 '())
               (if (%surface-authority-escalated? surface)
                 '(authority-escalation-detected) '()))))
        (loop (cdr rest)
              entry
              (+ expected-seq 1)
              (append (reverse entry-violations) violations))))))

(def (append-audit-archive-seal
      (ledger : :list)
      (seal-id : :string)
      (claimed-prev-seal-digest : :string)
      verification-report
      candidate-surface
      (sealed-at : :fixnum))
  (unless (every audit-archive-seal-entry? ledger)
    (error "invalid audit archive seal ledger"))
  (unless (non-empty-text? seal-id)
    (error "seal-id must be non-empty" seal-id))
  (unless (audit-archive-verification-report? verification-report)
    (error "invalid audit archive verification report" verification-report))
  (unless (claimed-audit-archive-surface? candidate-surface)
    (error "invalid claimed audit archive surface" candidate-surface))
  (unless (%non-neg-int? sealed-at)
    (error "sealed-at must be non-negative integer" sealed-at))
  (let* ((before-count (length ledger))
         (head (%list-last ledger))
         (head-digest (if head (.ref head 'seal-digest) ""))
         (verified-ok?
          (and (eq? (.ref verification-report 'status) 'verified-authentic)
               (string=? (.ref verification-report 'claimed-archive-digest)
                         (.ref candidate-surface 'archive-digest))))
         (escalated? (%surface-authority-escalated? candidate-surface))
         (idempotent-replay?
          (and head
               verified-ok?
               (not escalated?)
               (string=? claimed-prev-seal-digest (.ref head 'prev-seal-digest))
               (%surface-equal? candidate-surface (.ref head 'surface)))))
    (if idempotent-replay?
      (let* ((chain-ver (verify-audit-seal-chain ledger))
             (res (.o (:: @ AuditSealAppendResult.)
                      (status := 'idempotent-replay)
                      (reject-reasons := '())
                      (ledger-before-count := before-count)
                      (ledger-after-count := before-count)
                      (ledger := ledger)
                      (appended-entry := head)
                      (head-seal-digest := head-digest)
                      (custody-transition := 'identical-replay)
                      (chain-valid? := (.ref chain-ver 'valid?)))))
        (unless (audit-seal-append-result? res)
          (error "internal error: invalid audit seal append result"))
        res)
      (let* ((diff-from-head
              (if head
                (diff-investigation-audit-archives (.ref head 'surface)
                                                   candidate-surface)
                #f))
             (reasons
              (append
               (if verified-ok? '() '(unverified-or-tampered-archive))
               (if (string=? claimed-prev-seal-digest head-digest)
                 '() '(broken-prev-seal-link))
               (if (and diff-from-head
                        (eq? (.ref diff-from-head 'diff-kind) 'custody-divergence))
                 '(custody-divergence-from-head) '())
               (if (any (lambda (e)
                          (string=? (.ref (.ref e 'surface) 'archive-digest)
                                    (.ref candidate-surface 'archive-digest)))
                        ledger)
                 '(conflicting-duplicate-archive) '())
               (if escalated? '(authority-escalation-detected) '()))))
        (if (null? reasons)
          (let* ((transition (if diff-from-head
                               (.ref diff-from-head 'diff-kind)
                               'genesis))
                 (entry (make-audit-archive-seal-entry
                         seal-id before-count head-digest candidate-surface
                         transition sealed-at))
                 (new-ledger (append ledger (list entry)))
                 (chain-ver (verify-audit-seal-chain new-ledger))
                 (res (.o (:: @ AuditSealAppendResult.)
                          (status := 'sealed-appended)
                          (reject-reasons := '())
                          (ledger-before-count := before-count)
                          (ledger-after-count := (+ before-count 1))
                          (ledger := new-ledger)
                          (appended-entry := entry)
                          (head-seal-digest := (.ref entry 'seal-digest))
                          (custody-transition := transition)
                          (chain-valid? := (.ref chain-ver 'valid?)))))
            (unless (audit-seal-append-result? res)
              (error "internal error: invalid audit seal append result"))
            res)
          (let* ((chain-ver (verify-audit-seal-chain ledger))
                 (res (.o (:: @ AuditSealAppendResult.)
                          (status := 'rejected)
                          (reject-reasons := reasons)
                          (ledger-before-count := before-count)
                          (ledger-after-count := before-count)
                          (ledger := ledger)
                          (appended-entry := #f)
                          (head-seal-digest := head-digest)
                          (custody-transition := 'none)
                          (chain-valid? := (.ref chain-ver 'valid?)))))
            (unless (audit-seal-append-result? res)
              (error "internal error: invalid audit seal append result"))
            res))))))

;;; ---------------------------------------------------------------------------
;;; 4. Multi-Auditor Independent Attestation Quorum Evaluation
;;; ---------------------------------------------------------------------------

(def (collect-attestation-exclusion-reasons
      target-seal-entry (target-clock-domain : :string) att)
  (unless (audit-archive-seal-entry? target-seal-entry)
    (error "invalid target audit archive seal entry" target-seal-entry))
  (unless (non-empty-text? target-clock-domain)
    (error "target-clock-domain must be non-empty" target-clock-domain))
  (unless (independent-auditor-attestation? att)
    (error "invalid independent auditor attestation" att))
  (let ((surface (.ref target-seal-entry 'surface)))
    (append
     (if (>= (observation-proposer-rank (.ref att 'auditor-role))
             +auditor-quorum-trust-floor+)
       '() '(below-signed-attestation-floor))
     (if (string=? (.ref att 'verified-seal-digest)
                   (.ref target-seal-entry 'seal-digest))
       '() '(seal-digest-mismatch))
     (if (string=? (.ref att 'verified-archive-digest)
                   (.ref surface 'archive-digest))
       '() '(archive-digest-mismatch))
     (if (string=? (.ref att 'verified-envelope-digest)
                   (.ref surface 'envelope-digest))
       '() '(envelope-digest-mismatch))
     (if (string=? (.ref att 'clock-domain) target-clock-domain)
       '() '(clock-domain-mismatch))
     (if (auditor-attestation-authority-escalated? att)
       '(authority-escalation-detected) '()))))

(def (%attestations-conflict? a b)
  (and (string=? (.ref a 'auditor-id) (.ref b 'auditor-id))
       (or (not (string=? (.ref a 'verified-seal-digest)
                          (.ref b 'verified-seal-digest)))
           (not (string=? (.ref a 'verified-archive-digest)
                          (.ref b 'verified-archive-digest)))
           (not (string=? (.ref a 'verified-envelope-digest)
                          (.ref b 'verified-envelope-digest)))
           (not (string=? (.ref a 'clock-domain)
                          (.ref b 'clock-domain))))))

(def (%has-conflicting-auditor-attestation? atts)
  (any (lambda (a)
         (any (lambda (b) (%attestations-conflict? a b)) atts))
       atts))

(def (evaluate-auditor-quorum
      target-seal-entry
      (target-clock-domain : :string)
      (required-quorum : :fixnum)
      (attestations : :list))
  (unless (audit-archive-seal-entry? target-seal-entry)
    (error "invalid target audit archive seal entry" target-seal-entry))
  (unless (non-empty-text? target-clock-domain)
    (error "target-clock-domain must be non-empty" target-clock-domain))
  (unless (%non-neg-int? required-quorum)
    (error "required-quorum must be non-negative integer" required-quorum))
  (unless (every independent-auditor-attestation? attestations)
    (error "invalid independent auditor attestation in list"))
  (let* ((surface (.ref target-seal-entry 'surface))
         (hard-reasons
          (append
           (if (>= required-quorum 1) '() '(invalid-quorum-threshold))
           (if (%has-conflicting-auditor-attestation? attestations)
             '(conflicting-auditor-attestation) '())
           (if (any auditor-attestation-authority-escalated? attestations)
             '(authority-escalation-detected) '())))
         (per-att-exclusions
          (map (lambda (att)
                 (cons att
                       (collect-attestation-exclusion-reasons
                        target-seal-entry target-clock-domain att)))
               attestations))
         (excluded-reasons
          (apply append (map cdr per-att-exclusions)))
         (valid-atts
          (map car (filter (lambda (pair) (null? (cdr pair)))
                           per-att-exclusions)))
         (distinct-auditors
          (%dedup-strings (map (lambda (a) (.ref a 'auditor-id)) valid-atts)))
         (valid-count (length distinct-auditors))
         (status
          (cond
           ((pair? hard-reasons) 'quorum-rejected)
           ((>= valid-count required-quorum) 'quorum-reached)
           (else 'quorum-pending)))
         (quorum-digest
          (canonical-sha256-digest
           (list 'auditor-quorum-verdict.v1
                 status required-quorum distinct-auditors
                 hard-reasons excluded-reasons
                 (.ref target-seal-entry 'seal-digest)
                 (.ref surface 'archive-digest)
                 (.ref surface 'envelope-digest)
                 target-clock-domain)))
         (res (.o (:: @ AuditorQuorumVerdict.)
                  (status := status)
                  (required-quorum := required-quorum)
                  (distinct-valid-auditors := distinct-auditors)
                  (distinct-valid-auditor-count := valid-count)
                  (hard-reject-reasons := hard-reasons)
                  (excluded-reasons := excluded-reasons)
                  (target-seal-digest := (.ref target-seal-entry 'seal-digest))
                  (target-archive-digest := (.ref surface 'archive-digest))
                  (target-envelope-digest := (.ref surface 'envelope-digest))
                  (target-clock-domain := target-clock-domain)
                  (quorum-digest := quorum-digest))))
    (unless (auditor-quorum-verdict? res)
      (error "internal error: invalid auditor quorum verdict"))
    res))
