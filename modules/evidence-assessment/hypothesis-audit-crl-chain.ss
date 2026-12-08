;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Pure POO Hash-Chained Monotonic CRL Snapshots, Signed CRL Issuer Quorum &
;;; Anti-Rollback Freshness Fence for Zero-WAL Offline Verification
;;; (`modules/evidence-assessment/hypothesis-audit-crl-chain.ss`,
;;;  Lean 4 Slice 91 / Stage 32).
;;;
;;; Built natively on true Gerbil POO incremental prototype inheritance from
;;; `AuditCrlGovernanceEntity.` (`hypothesis-audit-crl.ss`), inheriting
;;; `non-authoritative?`, `json-alist`, `object->json-table`, and `refine`.

(import (only-in :clan/poo/object .call .o .ref)
        (only-in :std/list/list any every filter)
        "hypothesis-governance-base.ss"
        "hypothesis-observation-reseal.ss"
        "hypothesis-audit-seal-quorum.ss"
        "hypothesis-audit-certificate.ss"
        "hypothesis-audit-crl.ss")

(export +crl-chain-freshness-violations+
        +freshness-verified-certificate-statuses+
        +freshness-verified-federated-portfolio-statuses+
        CrlSnapshotEntry.
        CrlSnapshotEntryType
        crl-snapshot-entry?
        crl-policy-digest-tuple
        compute-crl-snapshot-digest
        make-crl-snapshot-entry
        append-crl-snapshot-entry
        CrlIssuerAttestation.
        CrlIssuerAttestationType
        crl-issuer-attestation?
        make-crl-issuer-attestation
        CrlFreshnessPolicy.
        CrlFreshnessPolicyType
        crl-freshness-policy?
        make-crl-freshness-policy
        revocation-set-monotone?
        compromised-auditors-monotone?
        verify-crl-snapshot-chain-links?
        verify-crl-snapshot-chain?
        crl-chain-head
        distinct-valid-crl-issuers
        crl-issuer-quorum-reached?
        FreshnessVerifiedCertificateReport.
        FreshnessVerifiedCertificateReportType
        freshness-verified-certificate-report?
        verify-audit-certificate-with-crl-chain
        FreshnessVerifiedFederatedPortfolioReport.
        FreshnessVerifiedFederatedPortfolioReportType
        freshness-verified-federated-portfolio-report?
        evaluate-federated-portfolio-with-crl-chain)

(def +crl-chain-freshness-violations+
  '(empty-crl-snapshot-chain
    invalid-crl-snapshot-chain
    crl-freshness-policy-authority-escalation
    crl-issuer-attestation-authority-escalation
    crl-clock-domain-mismatch
    crl-sequence-rollback-detected
    crl-snapshot-from-future
    crl-snapshot-stale
    crl-issuer-quorum-below-threshold
    certificate-crl-verification-failed
    federated-portfolio-crl-verification-failed))

(def +freshness-verified-certificate-statuses+
  '(valid-fresh-unrevoked rejected-by-crl-chain-or-freshness))

(def +freshness-verified-federated-portfolio-statuses+
  '(all-certificates-fresh-valid-unrevoked portfolio-rejected-by-crl-chain-or-freshness))

;;; ---------------------------------------------------------------------------
;;; 1. Internal Helpers & Canonical Digest (Exact Mirror of Lean 4 Slice 91)
;;; ---------------------------------------------------------------------------

(def (%non-neg-int? x) => :boolean
  (if (and (exact-integer? x) (>= x 0)) #t #f))

(def (%type-element? typ v) => :boolean
  (if ((.ref typ '.element?) v) #t #f))

(def +crl-chain-authority-flag-slots+
  '(action-authorized? runtime-executed? wal-mutated?
    follow-up-auto-authorized? retroactive-hypothesis-authenticated?
    authenticates-evidence? establishes-attribution?
    grants-tool-execution? authorizes-effect?
    destructive-auto-authorized?))

(def (%all-authority-flags-boolean? v) => :boolean
  (if (every (lambda (s) (boolean? (.ref v s))) +crl-chain-authority-flag-slots+)
    #t #f))

(def (%entity-authority-escalated? obj) => :boolean
  (if (any (lambda (s) (.ref obj s)) +crl-chain-authority-flag-slots+)
    #t #f))

(def (%dedup-strings xs)
  (let loop ((rest xs) (seen '()) (acc '()))
    (if (null? rest)
      (reverse acc)
      (let ((x (car rest)))
        (if (member x seen)
          (loop (cdr rest) seen acc)
          (loop (cdr rest) (cons x seen) (cons x acc)))))))

(def (%dedup-symbols xs)
  (let loop ((rest xs) (seen '()) (acc '()))
    (if (null? rest)
      (reverse acc)
      (let ((x (car rest)))
        (if (memq x seen)
          (loop (cdr rest) seen acc)
          (loop (cdr rest) (cons x seen) (cons x acc)))))))

(def (%key-epoch-digest-tuple k)
  (list (.ref k 'auditor-id)
        (.ref k 'key-epoch)
        (.ref k 'status)
        (.ref k 'valid-from)
        (.ref k 'valid-until)
        (.ref k 'action-authorized?)
        (.ref k 'follow-up-auto-authorized?)
        (.ref k 'retroactive-hypothesis-authenticated?)
        (.ref k 'runtime-executed?)
        (.ref k 'wal-mutated?)))

(def (%revocation-digest-tuple r)
  (list (.ref r 'revocation-id)
        (.ref r 'revoker-role)
        (.ref r 'target-certificate-id)
        (.ref r 'target-certificate-digest)
        (.ref r 'revoked-at)
        (.ref r 'action-authorized?)
        (.ref r 'follow-up-auto-authorized?)
        (.ref r 'retroactive-hypothesis-authenticated?)
        (.ref r 'runtime-executed?)
        (.ref r 'wal-mutated?)))

(def (crl-policy-digest-tuple policy)
  (list (.ref policy 'policy-id)
        (.ref policy 'policy-clock-domain)
        (.ref policy 'evaluation-time)
        (map %key-epoch-digest-tuple (.ref policy 'key-epochs))
        (map %revocation-digest-tuple (.ref policy 'revocations))
        (.ref policy 'action-authorized?)
        (.ref policy 'follow-up-auto-authorized?)
        (.ref policy 'retroactive-hypothesis-authenticated?)
        (.ref policy 'runtime-executed?)
        (.ref policy 'wal-mutated?)))

(def (compute-crl-snapshot-digest
      prev-snapshot-digest
      (crl-seq-index : :fixnum)
      (published-at : :fixnum)
      policy)
  (unless (or (not prev-snapshot-digest)
              (string? prev-snapshot-digest))
    (error "prev-snapshot-digest must be #f or string" prev-snapshot-digest))
  (unless (audit-revocation-policy-bundle? policy)
    (error "policy must be an AuditRevocationPolicyBundle" policy))
  (canonical-sha256-digest
   (list 'crl-snapshot-entry.v1
         (if (and (string? prev-snapshot-digest)
                  (non-empty-text? prev-snapshot-digest))
           prev-snapshot-digest
           "")
         crl-seq-index
         published-at
         (crl-policy-digest-tuple policy))))

(def (%crl-snapshot-authority-escalated? s) => :boolean
  (if (or (%entity-authority-escalated? s)
          (revocation-policy-authority-escalated? (.ref s 'policy)))
    #t #f))

(def (%revocation-entry-preserved? cur-revs prev-rev) => :boolean
  (if (any (lambda (r)
             (and (revocation-entry-trusted? r)
                  (string=? (.ref r 'revocation-id)
                            (.ref prev-rev 'revocation-id))
                  (string=? (.ref r 'target-certificate-id)
                            (.ref prev-rev 'target-certificate-id))
                  (string=? (.ref r 'target-certificate-digest)
                            (.ref prev-rev 'target-certificate-digest))))
           cur-revs)
    #t #f))

(def (revocation-set-monotone? prev-policy cur-policy) => :boolean
  (let ((cur-revs (.ref cur-policy 'revocations)))
    (if (every (lambda (r)
                 (or (not (revocation-entry-trusted? r))
                     (%revocation-entry-preserved? cur-revs r)))
               (.ref prev-policy 'revocations))
      #t #f)))

(def (compromised-auditors-monotone? prev-policy cur-policy) => :boolean
  (if (every (lambda (k)
               (or (not (eq? (.ref k 'status) 'compromised-revoked))
                   (auditor-has-compromised-key? cur-policy (.ref k 'auditor-id))))
             (.ref prev-policy 'key-epochs))
    #t #f))

(def (%crl-snapshot-digest-valid? s) => :boolean
  (if (string=? (.ref s 'snapshot-digest)
                (compute-crl-snapshot-digest
                 (.ref s 'prev-snapshot-digest)
                 (.ref s 'crl-seq-index)
                 (.ref s 'published-at)
                 (.ref s 'policy)))
    #t #f))

(def (%crl-genesis-valid? g) => :boolean
  (let ((prev (.ref g 'prev-snapshot-digest))
        (pub (.ref g 'published-at))
        (pol (.ref g 'policy)))
    (if (and (= (.ref g 'crl-seq-index) 0)
             (or (not prev) (and (string? prev) (string=? prev "")))
             (<= pub (.ref pol 'evaluation-time))
             (%crl-snapshot-digest-valid? g)
             (not (%crl-snapshot-authority-escalated? g)))
      #t #f)))

(def (%crl-snapshot-link-valid? prev cur) => :boolean
  (let ((prev-pol (.ref prev 'policy))
        (cur-pol (.ref cur 'policy))
        (cur-prev (.ref cur 'prev-snapshot-digest)))
    (if (and (= (.ref cur 'crl-seq-index) (+ (.ref prev 'crl-seq-index) 1))
             (string? cur-prev)
             (string=? cur-prev (.ref prev 'snapshot-digest))
             (<= (.ref prev 'published-at) (.ref cur 'published-at))
             (string=? (.ref cur-pol 'policy-clock-domain)
                       (.ref prev-pol 'policy-clock-domain))
             (<= (.ref cur 'published-at) (.ref cur-pol 'evaluation-time))
             (revocation-set-monotone? prev-pol cur-pol)
             (compromised-auditors-monotone? prev-pol cur-pol)
             (%crl-snapshot-digest-valid? cur)
             (not (%crl-snapshot-authority-escalated? cur)))
      #t #f)))

(def (verify-crl-snapshot-chain-links? prev (suffix : :list)) => :boolean
  (cond
   ((not (crl-snapshot-entry? prev)) #f)
   ((not (every crl-snapshot-entry? suffix)) #f)
   (else
    (let loop ((cur-prev prev) (rest suffix))
      (cond
       ((null? rest) #t)
       ((not (%crl-snapshot-link-valid? cur-prev (car rest))) #f)
       (else (loop (car rest) (cdr rest))))))))

(def (verify-crl-snapshot-chain? (chain : :list)) => :boolean
  (cond
   ((null? chain) #f)
   ((not (every crl-snapshot-entry? chain)) #f)
   ((not (%crl-genesis-valid? (car chain))) #f)
   (else
    (verify-crl-snapshot-chain-links? (car chain) (cdr chain)))))

(def (crl-chain-head (chain : :list))
  (let loop ((rest chain))
    (cond
     ((null? rest) #f)
     ((null? (cdr rest)) (car rest))
     (else (loop (cdr rest))))))

(def (%crl-issuer-attestation-valid? head target-clock-domain att) => :boolean
  (if (and (>= (observation-proposer-rank (.ref att 'issuer-role))
               +auditor-quorum-trust-floor+)
           (string=? (.ref att 'signed-snapshot-digest)
                     (.ref head 'snapshot-digest))
           (string=? (.ref att 'clock-domain) target-clock-domain)
           (<= (.ref head 'published-at) (.ref att 'signed-at))
           (not (%entity-authority-escalated? att)))
    #t #f))

(def (distinct-valid-crl-issuers head (target-clock-domain : :string) (attestations : :list))
  (%dedup-strings
   (map (lambda (a) (.ref a 'issuer-id))
        (filter (lambda (a)
                  (%crl-issuer-attestation-valid? head target-clock-domain a))
                attestations))))

(def (crl-issuer-quorum-reached?
      head
      (target-clock-domain : :string)
      (required-quorum : :fixnum)
      (attestations : :list)) => :boolean
  (if (and (> required-quorum 0)
           (>= (length (distinct-valid-crl-issuers head target-clock-domain attestations))
               required-quorum))
    #t #f))

;;; ---------------------------------------------------------------------------
;;; 2. Incrementally Inherited POO Prototypes (Extending AuditCrlGovernanceEntity.)
;;; ---------------------------------------------------------------------------

(def CrlSnapshotEntry.
  (.o (:: self AuditCrlGovernanceEntity.)
      kind: 'agentic-ai-lab.evidence-assessment.crl-snapshot-entry.v1
      snapshot-id: ""
      crl-seq-index: 0
      prev-snapshot-digest: #f
      snapshot-digest: ""
      published-at: 0
      policy: AuditRevocationPolicyBundle.
      (json-alist (sup)
        (append
         (list (cons "kind" (symbol->string (.ref self 'kind)))
               (cons "snapshot_id" (.ref self 'snapshot-id))
               (cons "crl_seq_index" (.ref self 'crl-seq-index))
               (cons "prev_snapshot_digest" (.ref self 'prev-snapshot-digest))
               (cons "snapshot_digest" (.ref self 'snapshot-digest))
               (cons "published_at" (.ref self 'published-at))
               (cons "policy" (object->json-table (.ref self 'policy))))
         (sup)))))

(def CrlSnapshotEntryType
  (make-governance-type
   'agentic-ai-lab.evidence-assessment.crl-snapshot-entry.v1
   (append '(snapshot-id crl-seq-index prev-snapshot-digest snapshot-digest
             published-at policy scope)
           +crl-chain-authority-flag-slots+)
   (lambda (v)
     (and (non-empty-text? (.ref v 'snapshot-id))
          (%non-neg-int? (.ref v 'crl-seq-index))
          (or (not (.ref v 'prev-snapshot-digest))
              (string? (.ref v 'prev-snapshot-digest)))
          (non-empty-text? (.ref v 'snapshot-digest))
          (%non-neg-int? (.ref v 'published-at))
          (audit-revocation-policy-bundle? (.ref v 'policy))
          (%all-authority-flags-boolean? v)))
   require-non-auth?: #f))

(def (crl-snapshot-entry? v) => :boolean
  (%type-element? CrlSnapshotEntryType v))

(def (make-crl-snapshot-entry
      (snapshot-id : :string)
      (crl-seq-index : :fixnum)
      prev-snapshot-digest
      (published-at : :fixnum)
      policy
      snapshot-digest: (snapshot-digest #f)
      action-authorized?: (action-authorized? #f)
      follow-up-auto-authorized?: (follow-up-auto-authorized? #f)
      retroactive-hypothesis-authenticated?: (retroactive-hypothesis-authenticated? #f)
      runtime-executed?: (runtime-executed? #f)
      wal-mutated?: (wal-mutated? #f))
  (let* ((norm-prev
          (if (and (string? prev-snapshot-digest)
                   (non-empty-text? prev-snapshot-digest))
            prev-snapshot-digest
            #f))
         (digest
          (if (and (string? snapshot-digest) (non-empty-text? snapshot-digest))
            snapshot-digest
            (compute-crl-snapshot-digest norm-prev crl-seq-index published-at policy)))
         (entry
          (.call CrlSnapshotEntry. refine
           (.o (snapshot-id := snapshot-id)
               (crl-seq-index := crl-seq-index)
               (prev-snapshot-digest := norm-prev)
               (snapshot-digest := digest)
               (published-at := published-at)
               (policy := policy)
               (action-authorized? := (if action-authorized? #t #f))
               (follow-up-auto-authorized? := (if follow-up-auto-authorized? #t #f))
               (retroactive-hypothesis-authenticated? :=
                (if retroactive-hypothesis-authenticated? #t #f))
               (runtime-executed? := (if runtime-executed? #t #f))
               (wal-mutated? := (if wal-mutated? #t #f))))))
    (unless (crl-snapshot-entry? entry)
      (error "invalid CrlSnapshotEntry" snapshot-id crl-seq-index))
    entry))

(def (append-crl-snapshot-entry
      (prev-chain : :list)
      (snapshot-id : :string)
      (published-at : :fixnum)
      policy)
  (let* ((head (crl-chain-head prev-chain))
         (seq-idx (if head (+ (.ref head 'crl-seq-index) 1) 0))
         (prev-digest (if head (.ref head 'snapshot-digest) #f))
         (entry (make-crl-snapshot-entry
                 snapshot-id seq-idx prev-digest published-at policy)))
    (append prev-chain (list entry))))

(def CrlIssuerAttestation.
  (.o (:: self AuditCrlGovernanceEntity.)
      kind: 'agentic-ai-lab.evidence-assessment.crl-issuer-attestation.v1
      attestation-id: ""
      issuer-id: ""
      issuer-role: 'signed-attestation
      signed-snapshot-digest: ""
      clock-domain: ""
      signed-at: 0
      (json-alist (sup)
        (append
         (list (cons "kind" (symbol->string (.ref self 'kind)))
               (cons "attestation_id" (.ref self 'attestation-id))
               (cons "issuer_id" (.ref self 'issuer-id))
               (cons "issuer_role" (symbol->string (.ref self 'issuer-role)))
               (cons "signed_snapshot_digest" (.ref self 'signed-snapshot-digest))
               (cons "clock_domain" (.ref self 'clock-domain))
               (cons "signed_at" (.ref self 'signed-at)))
         (sup)))))

(def CrlIssuerAttestationType
  (make-governance-type
   'agentic-ai-lab.evidence-assessment.crl-issuer-attestation.v1
   (append '(attestation-id issuer-id issuer-role signed-snapshot-digest
             clock-domain signed-at scope)
           +crl-chain-authority-flag-slots+)
   (lambda (v)
     (and (non-empty-text? (.ref v 'attestation-id))
          (non-empty-text? (.ref v 'issuer-id))
          (if (memq (.ref v 'issuer-role) +observation-proposer-roles+) #t #f)
          (non-empty-text? (.ref v 'signed-snapshot-digest))
          (non-empty-text? (.ref v 'clock-domain))
          (%non-neg-int? (.ref v 'signed-at))
          (%all-authority-flags-boolean? v)))
   require-non-auth?: #f))

(def (crl-issuer-attestation? v) => :boolean
  (%type-element? CrlIssuerAttestationType v))

(def (make-crl-issuer-attestation
      (attestation-id : :string)
      (issuer-id : :string)
      (issuer-role : :symbol)
      (signed-snapshot-digest : :string)
      (clock-domain : :string)
      (signed-at : :fixnum)
      action-authorized?: (action-authorized? #f)
      follow-up-auto-authorized?: (follow-up-auto-authorized? #f)
      retroactive-hypothesis-authenticated?: (retroactive-hypothesis-authenticated? #f)
      runtime-executed?: (runtime-executed? #f)
      wal-mutated?: (wal-mutated? #f))
  (let ((att
         (.call CrlIssuerAttestation. refine
          (.o (attestation-id := attestation-id)
              (issuer-id := issuer-id)
              (issuer-role := issuer-role)
              (signed-snapshot-digest := signed-snapshot-digest)
              (clock-domain := clock-domain)
              (signed-at := signed-at)
              (action-authorized? := (if action-authorized? #t #f))
              (follow-up-auto-authorized? := (if follow-up-auto-authorized? #t #f))
              (retroactive-hypothesis-authenticated? :=
               (if retroactive-hypothesis-authenticated? #t #f))
              (runtime-executed? := (if runtime-executed? #t #f))
              (wal-mutated? := (if wal-mutated? #t #f))))))
    (unless (crl-issuer-attestation? att)
      (error "invalid CrlIssuerAttestation" attestation-id issuer-id issuer-role))
    att))

(def CrlFreshnessPolicy.
  (.o (:: self AuditCrlGovernanceEntity.)
      kind: 'agentic-ai-lab.evidence-assessment.crl-freshness-policy.v1
      target-clock-domain: ""
      verifier-now: 0
      max-crl-age: 0
      min-crl-seq-index: 0
      required-issuer-quorum: 1
      (json-alist (sup)
        (append
         (list (cons "kind" (symbol->string (.ref self 'kind)))
               (cons "target_clock_domain" (.ref self 'target-clock-domain))
               (cons "verifier_now" (.ref self 'verifier-now))
               (cons "max_crl_age" (.ref self 'max-crl-age))
               (cons "min_crl_seq_index" (.ref self 'min-crl-seq-index))
               (cons "required_issuer_quorum" (.ref self 'required-issuer-quorum)))
         (sup)))))

(def CrlFreshnessPolicyType
  (make-governance-type
   'agentic-ai-lab.evidence-assessment.crl-freshness-policy.v1
   (append '(target-clock-domain verifier-now max-crl-age
             min-crl-seq-index required-issuer-quorum scope)
           +crl-chain-authority-flag-slots+)
   (lambda (v)
     (and (non-empty-text? (.ref v 'target-clock-domain))
          (%non-neg-int? (.ref v 'verifier-now))
          (%non-neg-int? (.ref v 'max-crl-age))
          (%non-neg-int? (.ref v 'min-crl-seq-index))
          (%non-neg-int? (.ref v 'required-issuer-quorum))
          (%all-authority-flags-boolean? v)))
   require-non-auth?: #f))

(def (crl-freshness-policy? v) => :boolean
  (%type-element? CrlFreshnessPolicyType v))

(def (make-crl-freshness-policy
      (target-clock-domain : :string)
      (verifier-now : :fixnum)
      (max-crl-age : :fixnum)
      (min-crl-seq-index : :fixnum)
      (required-issuer-quorum : :fixnum)
      action-authorized?: (action-authorized? #f)
      follow-up-auto-authorized?: (follow-up-auto-authorized? #f)
      retroactive-hypothesis-authenticated?: (retroactive-hypothesis-authenticated? #f)
      runtime-executed?: (runtime-executed? #f)
      wal-mutated?: (wal-mutated? #f))
  (let ((fp
         (.call CrlFreshnessPolicy. refine
          (.o (target-clock-domain := target-clock-domain)
              (verifier-now := verifier-now)
              (max-crl-age := max-crl-age)
              (min-crl-seq-index := min-crl-seq-index)
              (required-issuer-quorum := required-issuer-quorum)
              (action-authorized? := (if action-authorized? #t #f))
              (follow-up-auto-authorized? := (if follow-up-auto-authorized? #t #f))
              (retroactive-hypothesis-authenticated? :=
               (if retroactive-hypothesis-authenticated? #t #f))
              (runtime-executed? := (if runtime-executed? #t #f))
              (wal-mutated? := (if wal-mutated? #t #f))))))
    (unless (crl-freshness-policy? fp)
      (error "invalid CrlFreshnessPolicy" target-clock-domain verifier-now max-crl-age))
    fp))

;;; ---------------------------------------------------------------------------
;;; 3. Shared Violation Collector & Zero-WAL Freshness-Fenced Verifiers
;;; ---------------------------------------------------------------------------

(def (%collect-crl-chain-and-freshness-violations fp chain issuer-attestations)
  (let* ((chain-valid? (verify-crl-snapshot-chain? chain))
         (head (crl-chain-head chain))
         (base-esc
          (append
           (if (%entity-authority-escalated? fp)
             '(crl-freshness-policy-authority-escalation)
             '())
           (if (any %entity-authority-escalated? issuer-attestations)
             '(crl-issuer-attestation-authority-escalation)
             '()))))
    (if (not head)
      (%dedup-symbols (cons 'empty-crl-snapshot-chain base-esc))
      (let* ((head-pol (.ref head 'policy))
             (pub (.ref head 'published-at))
             (now (.ref fp 'verifier-now))
             (age (max 0 (- now pub))))
        (%dedup-symbols
         (append
          (if chain-valid? '() '(invalid-crl-snapshot-chain))
          base-esc
          (if (string=? (.ref head-pol 'policy-clock-domain)
                        (.ref fp 'target-clock-domain))
            '()
            '(crl-clock-domain-mismatch))
          (if (<= (.ref fp 'min-crl-seq-index) (.ref head 'crl-seq-index))
            '()
            '(crl-sequence-rollback-detected))
          (if (<= pub now)
            '()
            '(crl-snapshot-from-future))
          (if (<= age (.ref fp 'max-crl-age))
            '()
            '(crl-snapshot-stale))
          (if (crl-issuer-quorum-reached?
               head
               (.ref fp 'target-clock-domain)
               (.ref fp 'required-issuer-quorum)
               issuer-attestations)
            '()
            '(crl-issuer-quorum-below-threshold))))))))

(def FreshnessVerifiedCertificateReport.
  (.o (:: self AuditCrlGovernanceEntity.)
      kind: 'agentic-ai-lab.evidence-assessment.freshness-verified-certificate-report.v1
      status: 'rejected-by-crl-chain-or-freshness
      violations: '()
      certificate-id: ""
      workspace-id: ""
      target-clock-domain: ""
      head-snapshot-id: #f
      head-crl-seq-index: #f
      head-published-at: #f
      crl-age: #f
      crl-chain-valid?: #f
      issuer-quorum-reached?: #f
      distinct-valid-issuers: '()
      distinct-valid-issuer-count: 0
      crl-report-status: #f
      crl-report: #f
      (json-alist (sup)
        (append
         (list (cons "kind" (symbol->string (.ref self 'kind)))
               (cons "status" (symbol->string (.ref self 'status)))
               (cons "violations" (map symbol->string (.ref self 'violations)))
               (cons "certificate_id" (.ref self 'certificate-id))
               (cons "workspace_id" (.ref self 'workspace-id))
               (cons "target_clock_domain" (.ref self 'target-clock-domain))
               (cons "head_snapshot_id" (.ref self 'head-snapshot-id))
               (cons "head_crl_seq_index" (.ref self 'head-crl-seq-index))
               (cons "head_published_at" (.ref self 'head-published-at))
               (cons "crl_age" (.ref self 'crl-age))
               (cons "crl_chain_valid" (.ref self 'crl-chain-valid?))
               (cons "issuer_quorum_reached" (.ref self 'issuer-quorum-reached?))
               (cons "distinct_valid_issuers" (.ref self 'distinct-valid-issuers))
               (cons "distinct_valid_issuer_count" (.ref self 'distinct-valid-issuer-count))
               (cons "crl_report_status"
                     (let ((st (.ref self 'crl-report-status)))
                       (if st (symbol->string st) #f)))
               (cons "crl_report"
                     (let ((rep (.ref self 'crl-report)))
                       (if rep (object->json-table rep) #f))))
         (sup)))))

(def FreshnessVerifiedCertificateReportType
  (make-governance-type
   'agentic-ai-lab.evidence-assessment.freshness-verified-certificate-report.v1
   (append '(status violations certificate-id workspace-id target-clock-domain
             head-snapshot-id head-crl-seq-index head-published-at crl-age
             crl-chain-valid? issuer-quorum-reached?
             distinct-valid-issuers distinct-valid-issuer-count
             crl-report-status crl-report scope)
           +crl-chain-authority-flag-slots+)
   (lambda (v)
     (and (if (memq (.ref v 'status) +freshness-verified-certificate-statuses+) #t #f)
          (list? (.ref v 'violations))
          (every (lambda (x) (if (memq x +crl-chain-freshness-violations+) #t #f))
                 (.ref v 'violations))
          (non-empty-text? (.ref v 'certificate-id))
          (non-empty-text? (.ref v 'workspace-id))
          (non-empty-text? (.ref v 'target-clock-domain))
          (boolean? (.ref v 'crl-chain-valid?))
          (boolean? (.ref v 'issuer-quorum-reached?))
          (list? (.ref v 'distinct-valid-issuers))
          (%non-neg-int? (.ref v 'distinct-valid-issuer-count))))
   require-non-auth?: #t))

(def (freshness-verified-certificate-report? v) => :boolean
  (%type-element? FreshnessVerifiedCertificateReportType v))

(def (verify-audit-certificate-with-crl-chain
      fp
      (chain : :list)
      (issuer-attestations : :list)
      cert)
  (unless (crl-freshness-policy? fp)
    (error "verify-audit-certificate-with-crl-chain requires CrlFreshnessPolicy" fp))
  (unless (every crl-snapshot-entry? chain)
    (error "verify-audit-certificate-with-crl-chain requires list of CrlSnapshotEntry" chain))
  (unless (every crl-issuer-attestation? issuer-attestations)
    (error "verify-audit-certificate-with-crl-chain requires list of CrlIssuerAttestation"
           issuer-attestations))
  (unless (audit-quorum-certificate? cert)
    (error "verify-audit-certificate-with-crl-chain requires AuditQuorumCertificate" cert))
  (let* ((chain-valid? (verify-crl-snapshot-chain? chain))
         (head (crl-chain-head chain))
         (chain-viols (%collect-crl-chain-and-freshness-violations
                       fp chain issuer-attestations))
         (crl-rep (if head
                    (verify-audit-certificate-against-crl (.ref head 'policy) cert)
                    #f))
         (cert-viols (if (and crl-rep (eq? (.ref crl-rep 'status) 'valid-unrevoked))
                       '()
                       '(certificate-crl-verification-failed)))
         (violations (%dedup-symbols (append chain-viols cert-viols)))
         (issuers (if head
                    (distinct-valid-crl-issuers
                     head (.ref fp 'target-clock-domain) issuer-attestations)
                    '()))
         (quorum-ok? (if head
                       (crl-issuer-quorum-reached?
                        head
                        (.ref fp 'target-clock-domain)
                        (.ref fp 'required-issuer-quorum)
                        issuer-attestations)
                       #f))
         (status (if (null? violations)
                   'valid-fresh-unrevoked
                   'rejected-by-crl-chain-or-freshness))
         (report
          (.call FreshnessVerifiedCertificateReport. refine
           (.o (status := status)
               (violations := violations)
               (certificate-id := (.ref cert 'certificate-id))
               (workspace-id := (.ref cert 'workspace-id))
               (target-clock-domain := (.ref fp 'target-clock-domain))
               (head-snapshot-id := (if head (.ref head 'snapshot-id) #f))
               (head-crl-seq-index := (if head (.ref head 'crl-seq-index) #f))
               (head-published-at := (if head (.ref head 'published-at) #f))
               (crl-age := (if head
                             (max 0 (- (.ref fp 'verifier-now) (.ref head 'published-at)))
                             #f))
               (crl-chain-valid? := chain-valid?)
               (issuer-quorum-reached? := quorum-ok?)
               (distinct-valid-issuers := issuers)
               (distinct-valid-issuer-count := (length issuers))
               (crl-report-status := (if crl-rep (.ref crl-rep 'status) #f))
               (crl-report := crl-rep)))))
    (unless (freshness-verified-certificate-report? report)
      (error "verify-audit-certificate-with-crl-chain failed contract" report))
    report))

(def FreshnessVerifiedFederatedPortfolioReport.
  (.o (:: self AuditCrlGovernanceEntity.)
      kind: 'agentic-ai-lab.evidence-assessment.freshness-verified-federated-portfolio-report.v1
      status: 'portfolio-rejected-by-crl-chain-or-freshness
      violations: '()
      target-clock-domain: ""
      head-snapshot-id: #f
      head-crl-seq-index: #f
      head-published-at: #f
      crl-age: #f
      crl-chain-valid?: #f
      issuer-quorum-reached?: #f
      distinct-valid-issuers: '()
      distinct-valid-issuer-count: 0
      verified-unrevoked-count: 0
      revoked-or-invalid-count: 0
      portfolio-status: #f
      portfolio-report: #f
      (json-alist (sup)
        (append
         (list (cons "kind" (symbol->string (.ref self 'kind)))
               (cons "status" (symbol->string (.ref self 'status)))
               (cons "violations" (map symbol->string (.ref self 'violations)))
               (cons "target_clock_domain" (.ref self 'target-clock-domain))
               (cons "head_snapshot_id" (.ref self 'head-snapshot-id))
               (cons "head_crl_seq_index" (.ref self 'head-crl-seq-index))
               (cons "head_published_at" (.ref self 'head-published-at))
               (cons "crl_age" (.ref self 'crl-age))
               (cons "crl_chain_valid" (.ref self 'crl-chain-valid?))
               (cons "issuer_quorum_reached" (.ref self 'issuer-quorum-reached?))
               (cons "distinct_valid_issuers" (.ref self 'distinct-valid-issuers))
               (cons "distinct_valid_issuer_count" (.ref self 'distinct-valid-issuer-count))
               (cons "verified_unrevoked_count" (.ref self 'verified-unrevoked-count))
               (cons "revoked_or_invalid_count" (.ref self 'revoked-or-invalid-count))
               (cons "portfolio_status"
                     (let ((st (.ref self 'portfolio-status)))
                       (if st (symbol->string st) #f)))
               (cons "portfolio_report"
                     (let ((rep (.ref self 'portfolio-report)))
                       (if rep (object->json-table rep) #f))))
         (sup)))))

(def FreshnessVerifiedFederatedPortfolioReportType
  (make-governance-type
   'agentic-ai-lab.evidence-assessment.freshness-verified-federated-portfolio-report.v1
   (append '(status violations target-clock-domain
             head-snapshot-id head-crl-seq-index head-published-at crl-age
             crl-chain-valid? issuer-quorum-reached?
             distinct-valid-issuers distinct-valid-issuer-count
             verified-unrevoked-count revoked-or-invalid-count
             portfolio-status portfolio-report scope)
           +crl-chain-authority-flag-slots+)
   (lambda (v)
     (and (if (memq (.ref v 'status) +freshness-verified-federated-portfolio-statuses+) #t #f)
          (list? (.ref v 'violations))
          (every (lambda (x) (if (memq x +crl-chain-freshness-violations+) #t #f))
                 (.ref v 'violations))
          (non-empty-text? (.ref v 'target-clock-domain))
          (boolean? (.ref v 'crl-chain-valid?))
          (boolean? (.ref v 'issuer-quorum-reached?))
          (list? (.ref v 'distinct-valid-issuers))
          (%non-neg-int? (.ref v 'distinct-valid-issuer-count))
          (%non-neg-int? (.ref v 'verified-unrevoked-count))
          (%non-neg-int? (.ref v 'revoked-or-invalid-count))))
   require-non-auth?: #t))

(def (freshness-verified-federated-portfolio-report? v) => :boolean
  (%type-element? FreshnessVerifiedFederatedPortfolioReportType v))

(def (evaluate-federated-portfolio-with-crl-chain
      fp
      (chain : :list)
      (issuer-attestations : :list)
      (certs : :list))
  (unless (crl-freshness-policy? fp)
    (error "evaluate-federated-portfolio-with-crl-chain requires CrlFreshnessPolicy" fp))
  (unless (every crl-snapshot-entry? chain)
    (error "evaluate-federated-portfolio-with-crl-chain requires list of CrlSnapshotEntry" chain))
  (unless (every crl-issuer-attestation? issuer-attestations)
    (error "evaluate-federated-portfolio-with-crl-chain requires list of CrlIssuerAttestation"
           issuer-attestations))
  (unless (every audit-quorum-certificate? certs)
    (error "evaluate-federated-portfolio-with-crl-chain requires list of AuditQuorumCertificate"
           certs))
  (let* ((chain-valid? (verify-crl-snapshot-chain? chain))
         (head (crl-chain-head chain))
         (chain-viols (%collect-crl-chain-and-freshness-violations
                       fp chain issuer-attestations))
         (port-rep (if head
                     (evaluate-federated-portfolio-against-crl
                      (.ref fp 'target-clock-domain)
                      (.ref head 'policy)
                      certs)
                     #f))
         (port-viols (if (and port-rep
                              (eq? (.ref port-rep 'status) 'all-certificates-valid-unrevoked))
                       '()
                       '(federated-portfolio-crl-verification-failed)))
         (violations (%dedup-symbols (append chain-viols port-viols)))
         (issuers (if head
                    (distinct-valid-crl-issuers
                     head (.ref fp 'target-clock-domain) issuer-attestations)
                    '()))
         (quorum-ok? (if head
                       (crl-issuer-quorum-reached?
                        head
                        (.ref fp 'target-clock-domain)
                        (.ref fp 'required-issuer-quorum)
                        issuer-attestations)
                       #f))
         (status (if (null? violations)
                   'all-certificates-fresh-valid-unrevoked
                   'portfolio-rejected-by-crl-chain-or-freshness))
         (report
          (.call FreshnessVerifiedFederatedPortfolioReport. refine
           (.o (status := status)
               (violations := violations)
               (target-clock-domain := (.ref fp 'target-clock-domain))
               (head-snapshot-id := (if head (.ref head 'snapshot-id) #f))
               (head-crl-seq-index := (if head (.ref head 'crl-seq-index) #f))
               (head-published-at := (if head (.ref head 'published-at) #f))
               (crl-age := (if head
                             (max 0 (- (.ref fp 'verifier-now) (.ref head 'published-at)))
                             #f))
               (crl-chain-valid? := chain-valid?)
               (issuer-quorum-reached? := quorum-ok?)
               (distinct-valid-issuers := issuers)
               (distinct-valid-issuer-count := (length issuers))
               (verified-unrevoked-count :=
                (if port-rep (.ref port-rep 'verified-unrevoked-count) 0))
               (revoked-or-invalid-count :=
                (if port-rep (.ref port-rep 'revoked-or-invalid-count) (length certs)))
               (portfolio-status := (if port-rep (.ref port-rep 'status) #f))
               (portfolio-report := port-rep)))))
    (unless (freshness-verified-federated-portfolio-report? report)
      (error "evaluate-federated-portfolio-with-crl-chain failed contract" report))
    report))
