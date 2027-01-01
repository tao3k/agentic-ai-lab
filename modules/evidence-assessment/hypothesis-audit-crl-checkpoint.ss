;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Pure POO CRL Checkpoint Anchoring & Bounded-Window Snapshot Compaction
;;; (`modules/evidence-assessment/hypothesis-audit-crl-checkpoint.ss`,
;;;  Lean 4 Slice 92 / Stage 33).
;;;
;;; Built natively on true Gerbil POO incremental prototype inheritance from
;;; `AuditCrlGovernanceEntity.` (`hypothesis-audit-crl.ss`) and reusing
;;; `verify-crl-snapshot-chain-links?` / `crl-policy-digest-tuple` from
;;; `hypothesis-audit-crl-chain.ss` with zero duplicated link or digest logic.

(import (only-in :clan/poo/object .call .o .ref)
        (only-in :std/list/list any every filter)
        "hypothesis-governance-base.ss"
        "hypothesis-observation-reseal.ss"
        "hypothesis-audit-seal-quorum.ss"
        "hypothesis-audit-certificate.ss"
        "hypothesis-audit-crl.ss"
        "hypothesis-audit-crl-chain.ss")

(export +crl-compaction-violations+
        +compacted-crl-certificate-statuses+
        +compacted-crl-federated-portfolio-statuses+
        CrlCheckpointAnchor.
        CrlCheckpointAnchorType
        crl-checkpoint-anchor?
        compute-crl-checkpoint-digest
        make-crl-checkpoint-anchor
        create-crl-checkpoint-anchor
        checkpoint->virtual-snapshot
        CrlCompactionPolicy.
        CrlCompactionPolicyType
        crl-compaction-policy?
        make-crl-compaction-policy
        CompactedCrlWindowBundle.
        CompactedCrlWindowBundleType
        compacted-crl-window-bundle?
        compact-crl-snapshot-chain
        crl-checkpoint-valid?
        distinct-valid-checkpoint-issuers
        crl-checkpoint-quorum-reached?
        compacted-crl-head
        verify-compacted-crl-suffix-links?
        verify-compacted-crl-window?
        CompactedCrlCertificateReport.
        CompactedCrlCertificateReportType
        compacted-crl-certificate-report?
        verify-audit-certificate-with-compacted-crl
        CompactedCrlFederatedPortfolioReport.
        CompactedCrlFederatedPortfolioReportType
        compacted-crl-federated-portfolio-report?
        evaluate-federated-portfolio-with-compacted-crl)

(def +crl-compaction-violations+
  '(invalid-crl-checkpoint-anchor
    checkpoint-quorum-below-threshold
    suffix-window-exceeds-max-length
    invalid-compacted-suffix-chain
    compaction-policy-authority-escalation
    checkpoint-attestation-authority-escalation
    head-issuer-attestation-authority-escalation
    crl-clock-domain-mismatch
    crl-sequence-rollback-detected
    crl-snapshot-from-future
    crl-snapshot-stale
    head-issuer-quorum-below-threshold
    certificate-crl-verification-failed
    federated-portfolio-crl-verification-failed))

(def +compacted-crl-certificate-statuses+
  '(valid-compacted-fresh-unrevoked rejected-by-compacted-crl-or-freshness))

(def +compacted-crl-federated-portfolio-statuses+
  '(all-certificates-compacted-fresh-valid-unrevoked
    portfolio-rejected-by-compacted-crl-or-freshness))

;;; ---------------------------------------------------------------------------
;;; 1. Internal Helpers & Canonical Checkpoint Digest (Mirror of Lean 4 Slice 92)
;;; ---------------------------------------------------------------------------

(def (%non-neg-int? x) => :boolean
  (if (and (exact-integer? x) (>= x 0)) #t #f))

(def (%type-element? typ v) => :boolean
  (if ((.ref typ '.element?) v) #t #f))

(def +crl-checkpoint-authority-flag-slots+
  '(action-authorized? runtime-executed? wal-mutated?
    follow-up-auto-authorized? retroactive-hypothesis-authenticated?
    authenticates-evidence? establishes-attribution?
    grants-tool-execution? authorizes-effect?
    destructive-auto-authorized?))

(def (%all-authority-flags-boolean? v) => :boolean
  (if (every (lambda (s) (boolean? (.ref v s))) +crl-checkpoint-authority-flag-slots+)
    #t #f))

(def (%entity-authority-escalated? obj) => :boolean
  (if (any (lambda (s) (.ref obj s)) +crl-checkpoint-authority-flag-slots+)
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

(def (compute-crl-checkpoint-digest
      (anchor-seq-index : :fixnum)
      (anchor-snapshot-digest : :string)
      (anchor-published-at : :fixnum)
      anchor-policy)
  (unless (%non-neg-int? anchor-seq-index)
    (error "anchor-seq-index must be non-negative integer" anchor-seq-index))
  (unless (non-empty-text? anchor-snapshot-digest)
    (error "anchor-snapshot-digest must be non-empty string" anchor-snapshot-digest))
  (unless (%non-neg-int? anchor-published-at)
    (error "anchor-published-at must be non-negative integer" anchor-published-at))
  (unless (audit-revocation-policy-bundle? anchor-policy)
    (error "anchor-policy must be an AuditRevocationPolicyBundle" anchor-policy))
  (canonical-sha256-digest
   (list 'crl-checkpoint-anchor.v1
         anchor-seq-index
         anchor-snapshot-digest
         anchor-published-at
         (crl-policy-digest-tuple anchor-policy))))

(def (%crl-checkpoint-authority-escalated? cp) => :boolean
  (if (or (%entity-authority-escalated? cp)
          (revocation-policy-authority-escalated? (.ref cp 'anchor-policy)))
    #t #f))

(def (%crl-compaction-policy-authority-escalated? cp-pol) => :boolean
  (if (or (%entity-authority-escalated? cp-pol)
          (%entity-authority-escalated? (.ref cp-pol 'freshness-policy)))
    #t #f))

;;; ---------------------------------------------------------------------------
;;; 2. POO Prototypes (Incremental Inheritance from `AuditCrlGovernanceEntity.`)
;;; ---------------------------------------------------------------------------

(def CrlCheckpointAnchor.
  (.o (:: self AuditCrlGovernanceEntity.)
      kind: 'agentic-ai-lab.evidence-assessment.crl-checkpoint-anchor.v1
      checkpoint-id: ""
      anchor-snapshot-id: ""
      anchor-seq-index: 0
      anchor-snapshot-digest: ""
      anchor-published-at: 0
      anchor-policy: #f
      checkpoint-digest: ""
      (json-alist (sup)
        (append
         (list (cons "kind" (symbol->string (.ref self 'kind)))
               (cons "checkpoint_id" (.ref self 'checkpoint-id))
               (cons "anchor_snapshot_id" (.ref self 'anchor-snapshot-id))
               (cons "anchor_seq_index" (.ref self 'anchor-seq-index))
               (cons "anchor_snapshot_digest" (.ref self 'anchor-snapshot-digest))
               (cons "anchor_published_at" (.ref self 'anchor-published-at))
               (cons "anchor_policy" (.call (.ref self 'anchor-policy) ->json-table))
               (cons "checkpoint_digest" (.ref self 'checkpoint-digest)))
         (sup)))))

(def CrlCheckpointAnchorType
  (make-governance-type
   'agentic-ai-lab.evidence-assessment.crl-checkpoint-anchor.v1
   (append '(checkpoint-id anchor-snapshot-id anchor-seq-index
             anchor-snapshot-digest anchor-published-at
             anchor-policy checkpoint-digest scope)
           +crl-checkpoint-authority-flag-slots+)
   (lambda (v)
     (and (non-empty-text? (.ref v 'checkpoint-id))
          (non-empty-text? (.ref v 'anchor-snapshot-id))
          (%non-neg-int? (.ref v 'anchor-seq-index))
          (non-empty-text? (.ref v 'anchor-snapshot-digest))
          (%non-neg-int? (.ref v 'anchor-published-at))
          (audit-revocation-policy-bundle? (.ref v 'anchor-policy))
          (non-empty-text? (.ref v 'checkpoint-digest))
          (%all-authority-flags-boolean? v)))
   require-non-auth?: #f))

(def (crl-checkpoint-anchor? v) => :boolean
  (%type-element? CrlCheckpointAnchorType v))

(def (make-crl-checkpoint-anchor
      (checkpoint-id : :string)
      (anchor-snapshot-id : :string)
      (anchor-seq-index : :fixnum)
      (anchor-snapshot-digest : :string)
      (anchor-published-at : :fixnum)
      anchor-policy
      checkpoint-digest: (checkpoint-digest #f)
      action-authorized?: (action-authorized? #f)
      follow-up-auto-authorized?: (follow-up-auto-authorized? #f)
      retroactive-hypothesis-authenticated?: (retroactive-hypothesis-authenticated? #f)
      runtime-executed?: (runtime-executed? #f)
      wal-mutated?: (wal-mutated? #f))
  (unless (audit-revocation-policy-bundle? anchor-policy)
    (error "anchor-policy must be an AuditRevocationPolicyBundle" anchor-policy))
  (let* ((resolved-digest
          (if (and (string? checkpoint-digest) (non-empty-text? checkpoint-digest))
            checkpoint-digest
            (compute-crl-checkpoint-digest
             anchor-seq-index anchor-snapshot-digest anchor-published-at anchor-policy)))
         (cp
          (.call CrlCheckpointAnchor. refine
           (.o (checkpoint-id := checkpoint-id)
               (anchor-snapshot-id := anchor-snapshot-id)
               (anchor-seq-index := anchor-seq-index)
               (anchor-snapshot-digest := anchor-snapshot-digest)
               (anchor-published-at := anchor-published-at)
               (anchor-policy := anchor-policy)
               (checkpoint-digest := resolved-digest)
               (action-authorized? := (if action-authorized? #t #f))
               (follow-up-auto-authorized? := (if follow-up-auto-authorized? #t #f))
               (retroactive-hypothesis-authenticated? :=
                (if retroactive-hypothesis-authenticated? #t #f))
               (runtime-executed? := (if runtime-executed? #t #f))
               (wal-mutated? := (if wal-mutated? #t #f))))))
    (unless (crl-checkpoint-anchor? cp)
      (error "invalid CrlCheckpointAnchor" checkpoint-id anchor-snapshot-id anchor-seq-index))
    cp))

(def (create-crl-checkpoint-anchor (checkpoint-id : :string) anchor-entry)
  (unless (crl-snapshot-entry? anchor-entry)
    (error "anchor-entry must be a CrlSnapshotEntry" anchor-entry))
  (make-crl-checkpoint-anchor
   checkpoint-id
   (.ref anchor-entry 'snapshot-id)
   (.ref anchor-entry 'crl-seq-index)
   (.ref anchor-entry 'snapshot-digest)
   (.ref anchor-entry 'published-at)
   (.ref anchor-entry 'policy)))

(def (checkpoint->virtual-snapshot cp)
  (unless (crl-checkpoint-anchor? cp)
    (error "cp must be a CrlCheckpointAnchor" cp))
  (.call CrlSnapshotEntry. refine
   (.o (snapshot-id := (.ref cp 'anchor-snapshot-id))
       (crl-seq-index := (.ref cp 'anchor-seq-index))
       (prev-snapshot-digest := #f)
       (snapshot-digest := (.ref cp 'anchor-snapshot-digest))
       (published-at := (.ref cp 'anchor-published-at))
       (policy := (.ref cp 'anchor-policy))
       (action-authorized? := #f)
       (follow-up-auto-authorized? := #f)
       (retroactive-hypothesis-authenticated? := #f)
       (runtime-executed? := #f)
       (wal-mutated? := #f))))

(def CrlCompactionPolicy.
  (.o (:: self AuditCrlGovernanceEntity.)
      kind: 'agentic-ai-lab.evidence-assessment.crl-compaction-policy.v1
      freshness-policy: #f
      required-checkpoint-quorum: 1
      max-suffix-window-length: 0
      (json-alist (sup)
        (append
         (list (cons "kind" (symbol->string (.ref self 'kind)))
               (cons "freshness_policy" (.call (.ref self 'freshness-policy) ->json-table))
               (cons "required_checkpoint_quorum" (.ref self 'required-checkpoint-quorum))
               (cons "max_suffix_window_length" (.ref self 'max-suffix-window-length)))
         (sup)))))

(def CrlCompactionPolicyType
  (make-governance-type
   'agentic-ai-lab.evidence-assessment.crl-compaction-policy.v1
   (append '(freshness-policy required-checkpoint-quorum max-suffix-window-length scope)
           +crl-checkpoint-authority-flag-slots+)
   (lambda (v)
     (and (crl-freshness-policy? (.ref v 'freshness-policy))
          (%non-neg-int? (.ref v 'required-checkpoint-quorum))
          (%non-neg-int? (.ref v 'max-suffix-window-length))
          (%all-authority-flags-boolean? v)))
   require-non-auth?: #f))

(def (crl-compaction-policy? v) => :boolean
  (%type-element? CrlCompactionPolicyType v))

(def (make-crl-compaction-policy
      freshness-policy
      (required-checkpoint-quorum : :fixnum)
      (max-suffix-window-length : :fixnum)
      action-authorized?: (action-authorized? #f)
      follow-up-auto-authorized?: (follow-up-auto-authorized? #f)
      retroactive-hypothesis-authenticated?: (retroactive-hypothesis-authenticated? #f)
      runtime-executed?: (runtime-executed? #f)
      wal-mutated?: (wal-mutated? #f))
  (unless (crl-freshness-policy? freshness-policy)
    (error "freshness-policy must be a CrlFreshnessPolicy" freshness-policy))
  (let ((pol
         (.call CrlCompactionPolicy. refine
          (.o (freshness-policy := freshness-policy)
              (required-checkpoint-quorum := required-checkpoint-quorum)
              (max-suffix-window-length := max-suffix-window-length)
              (action-authorized? := (if action-authorized? #t #f))
              (follow-up-auto-authorized? := (if follow-up-auto-authorized? #t #f))
              (retroactive-hypothesis-authenticated? :=
               (if retroactive-hypothesis-authenticated? #t #f))
              (runtime-executed? := (if runtime-executed? #t #f))
              (wal-mutated? := (if wal-mutated? #t #f))))))
    (unless (crl-compaction-policy? pol)
      (error "invalid CrlCompactionPolicy" required-checkpoint-quorum max-suffix-window-length))
    pol))

(def CompactedCrlWindowBundle.
  (.o (:: self AuditCrlGovernanceEntity.)
      kind: 'agentic-ai-lab.evidence-assessment.compacted-crl-window-bundle.v1
      checkpoint: #f
      suffix-chain: '()
      original-chain-length: 0
      compacted-suffix-length: 0
      pruned-prefix-count: 0
      (json-alist (sup)
        (append
         (list (cons "kind" (symbol->string (.ref self 'kind)))
               (cons "checkpoint" (.call (.ref self 'checkpoint) ->json-table))
               (cons "suffix_chain"
                     (map (lambda (s) (.call s ->json-table)) (.ref self 'suffix-chain)))
               (cons "original_chain_length" (.ref self 'original-chain-length))
               (cons "compacted_suffix_length" (.ref self 'compacted-suffix-length))
               (cons "pruned_prefix_count" (.ref self 'pruned-prefix-count)))
         (sup)))))

(def CompactedCrlWindowBundleType
  (make-governance-type
   'agentic-ai-lab.evidence-assessment.compacted-crl-window-bundle.v1
   '(checkpoint suffix-chain original-chain-length
     compacted-suffix-length pruned-prefix-count scope)
   (lambda (v)
     (and (crl-checkpoint-anchor? (.ref v 'checkpoint))
          (list? (.ref v 'suffix-chain))
          (every crl-snapshot-entry? (.ref v 'suffix-chain))
          (%non-neg-int? (.ref v 'original-chain-length))
          (%non-neg-int? (.ref v 'compacted-suffix-length))
          (%non-neg-int? (.ref v 'pruned-prefix-count))))))

(def (compacted-crl-window-bundle? v) => :boolean
  (%type-element? CompactedCrlWindowBundleType v))

;;; ---------------------------------------------------------------------------
;;; 3. Compaction & Verification Predicates (Exact Mirror of Lean 4 Slice 92)
;;; ---------------------------------------------------------------------------

(def (crl-checkpoint-valid? cp) => :boolean
  (if (not (crl-checkpoint-anchor? cp))
    #f
    (let ((pol (.ref cp 'anchor-policy)))
      (if (and (<= (.ref cp 'anchor-published-at) (.ref pol 'evaluation-time))
               (string=? (.ref cp 'checkpoint-digest)
                         (compute-crl-checkpoint-digest
                          (.ref cp 'anchor-seq-index)
                          (.ref cp 'anchor-snapshot-digest)
                          (.ref cp 'anchor-published-at)
                          pol))
               (not (%crl-checkpoint-authority-escalated? cp)))
        #t #f))))

(def (%crl-checkpoint-attestation-valid? cp target-clock-domain att) => :boolean
  (if (and (crl-issuer-attestation? att)
           (>= (observation-proposer-rank (.ref att 'issuer-role))
               +auditor-quorum-trust-floor+)
           (string=? (.ref att 'signed-snapshot-digest)
                     (.ref cp 'checkpoint-digest))
           (string=? (.ref att 'clock-domain) target-clock-domain)
           (<= (.ref cp 'anchor-published-at) (.ref att 'signed-at))
           (not (%entity-authority-escalated? att)))
    #t #f))

(def (distinct-valid-checkpoint-issuers
      cp
      (target-clock-domain : :string)
      (attestations : :list))
  (unless (crl-checkpoint-anchor? cp)
    (error "cp must be a CrlCheckpointAnchor" cp))
  (%dedup-strings
   (map (lambda (a) (.ref a 'issuer-id))
        (filter (lambda (a) (%crl-checkpoint-attestation-valid? cp target-clock-domain a))
                attestations))))

(def (crl-checkpoint-quorum-reached?
      cp
      (target-clock-domain : :string)
      (required-quorum : :fixnum)
      (attestations : :list)) => :boolean
  (if (and (> required-quorum 0)
           (>= (length (distinct-valid-checkpoint-issuers cp target-clock-domain attestations))
               required-quorum))
    #t #f))

(def (compacted-crl-head cp (suffix : :list))
  (unless (crl-checkpoint-anchor? cp)
    (error "cp must be a CrlCheckpointAnchor" cp))
  (let ((h (crl-chain-head suffix)))
    (if h h (checkpoint->virtual-snapshot cp))))

(def (verify-compacted-crl-suffix-links? cp (suffix : :list)) => :boolean
  (if (not (crl-checkpoint-anchor? cp))
    #f
    (verify-crl-snapshot-chain-links? (checkpoint->virtual-snapshot cp) suffix)))

(def (verify-compacted-crl-window?
      cp
      (suffix : :list)
      (max-suffix-window-length : :fixnum)) => :boolean
  (if (and (%non-neg-int? max-suffix-window-length)
           (crl-checkpoint-valid? cp)
           (<= (length suffix) max-suffix-window-length)
           (verify-compacted-crl-suffix-links? cp suffix))
    #t #f))

(def (compact-crl-snapshot-chain
      (checkpoint-id : :string)
      (chain : :list)
      anchor-seq-index: (anchor-seq-index #f))
  (unless (non-empty-text? checkpoint-id)
    (error "checkpoint-id must be non-empty string" checkpoint-id))
  (unless (verify-crl-snapshot-chain? chain)
    (error "cannot compact invalid CRL snapshot chain" (length chain)))
  (let* ((n (length chain))
         (target-seq (if (integer? anchor-seq-index) anchor-seq-index (- n 1))))
    (unless (and (%non-neg-int? target-seq) (< target-seq n))
      (error "anchor-seq-index out of range for CRL chain" target-seq n))
    (let loop ((rest chain) (prefix-count 0))
      (let ((cur (car rest))
            (tail (cdr rest)))
        (if (= (.ref cur 'crl-seq-index) target-seq)
          (let* ((cp (create-crl-checkpoint-anchor checkpoint-id cur))
                 (bundle
                  (.call CompactedCrlWindowBundle. refine
                   (.o (checkpoint := cp)
                       (suffix-chain := tail)
                       (original-chain-length := n)
                       (compacted-suffix-length := (length tail))
                       (pruned-prefix-count := prefix-count)))))
            (unless (compacted-crl-window-bundle? bundle)
              (error "failed to construct valid CompactedCrlWindowBundle" checkpoint-id))
            bundle)
          (loop tail (+ prefix-count 1)))))))

;;; ---------------------------------------------------------------------------
;;; 4. Shared Violation Collector & Zero-WAL Bounded-Window Verifiers
;;; ---------------------------------------------------------------------------

(def (%collect-compacted-crl-violations
      cp-pol cp checkpoint-attestations suffix head-issuer-attestations)
  (let* ((fp (.ref cp-pol 'freshness-policy))
         (domain (.ref fp 'target-clock-domain))
         (head (compacted-crl-head cp suffix))
         (head-pol (.ref head 'policy))
         (pub (.ref head 'published-at))
         (now (.ref fp 'verifier-now))
         (age (max 0 (- now pub))))
    (%dedup-symbols
     (append
      (if (crl-checkpoint-valid? cp) '() '(invalid-crl-checkpoint-anchor))
      (if (crl-checkpoint-quorum-reached?
           cp domain (.ref cp-pol 'required-checkpoint-quorum) checkpoint-attestations)
        '()
        '(checkpoint-quorum-below-threshold))
      (if (<= (length suffix) (.ref cp-pol 'max-suffix-window-length))
        '()
        '(suffix-window-exceeds-max-length))
      (if (verify-compacted-crl-suffix-links? cp suffix)
        '()
        '(invalid-compacted-suffix-chain))
      (if (%crl-compaction-policy-authority-escalated? cp-pol)
        '(compaction-policy-authority-escalation)
        '())
      (if (any %entity-authority-escalated? checkpoint-attestations)
        '(checkpoint-attestation-authority-escalation)
        '())
      (if (any %entity-authority-escalated? head-issuer-attestations)
        '(head-issuer-attestation-authority-escalation)
        '())
      (if (string=? (.ref head-pol 'policy-clock-domain) domain)
        '()
        '(crl-clock-domain-mismatch))
      (if (<= (.ref fp 'min-crl-seq-index) (.ref head 'crl-seq-index))
        '()
        '(crl-sequence-rollback-detected))
      (if (<= pub now) '() '(crl-snapshot-from-future))
      (if (<= age (.ref fp 'max-crl-age)) '() '(crl-snapshot-stale))
      (if (crl-issuer-quorum-reached?
           head domain (.ref fp 'required-issuer-quorum) head-issuer-attestations)
        '()
        '(head-issuer-quorum-below-threshold))))))

(def CompactedCrlCertificateReport.
  (.o (:: self AuditCrlGovernanceEntity.)
      kind: 'agentic-ai-lab.evidence-assessment.compacted-crl-certificate-report.v1
      status: 'rejected-by-compacted-crl-or-freshness
      violations: '()
      certificate-id: ""
      workspace-id: ""
      checkpoint-id: ""
      anchor-seq-index: 0
      head-snapshot-id: ""
      head-crl-seq-index: 0
      head-published-at: 0
      suffix-length: 0
      max-suffix-window-length: 0
      crl-age: 0
      checkpoint-valid?: #f
      checkpoint-quorum-reached?: #f
      distinct-checkpoint-issuers: '()
      distinct-checkpoint-issuer-count: 0
      window-bounded?: #f
      suffix-chain-valid?: #f
      head-issuer-quorum-reached?: #f
      distinct-head-issuers: '()
      distinct-head-issuer-count: 0
      crl-report-status: 'rejected-by-crl-or-key-epoch
      crl-report: #f
      (json-alist (sup)
        (append
         (list (cons "kind" (symbol->string (.ref self 'kind)))
               (cons "status" (symbol->string (.ref self 'status)))
               (cons "violations" (map symbol->string (.ref self 'violations)))
               (cons "certificate_id" (.ref self 'certificate-id))
               (cons "workspace_id" (.ref self 'workspace-id))
               (cons "checkpoint_id" (.ref self 'checkpoint-id))
               (cons "anchor_seq_index" (.ref self 'anchor-seq-index))
               (cons "head_snapshot_id" (.ref self 'head-snapshot-id))
               (cons "head_crl_seq_index" (.ref self 'head-crl-seq-index))
               (cons "head_published_at" (.ref self 'head-published-at))
               (cons "suffix_length" (.ref self 'suffix-length))
               (cons "max_suffix_window_length" (.ref self 'max-suffix-window-length))
               (cons "crl_age" (.ref self 'crl-age))
               (cons "checkpoint_valid" (.ref self 'checkpoint-valid?))
               (cons "checkpoint_quorum_reached" (.ref self 'checkpoint-quorum-reached?))
               (cons "distinct_checkpoint_issuers" (.ref self 'distinct-checkpoint-issuers))
               (cons "distinct_checkpoint_issuer_count"
                     (.ref self 'distinct-checkpoint-issuer-count))
               (cons "window_bounded" (.ref self 'window-bounded?))
               (cons "suffix_chain_valid" (.ref self 'suffix-chain-valid?))
               (cons "head_issuer_quorum_reached" (.ref self 'head-issuer-quorum-reached?))
               (cons "distinct_head_issuers" (.ref self 'distinct-head-issuers))
               (cons "distinct_head_issuer_count" (.ref self 'distinct-head-issuer-count))
               (cons "crl_report_status" (symbol->string (.ref self 'crl-report-status)))
               (cons "crl_report" (.call (.ref self 'crl-report) ->json-table)))
         (sup)))))

(def CompactedCrlCertificateReportType
  (make-governance-type
   'agentic-ai-lab.evidence-assessment.compacted-crl-certificate-report.v1
   '(status violations certificate-id workspace-id checkpoint-id anchor-seq-index
     head-snapshot-id head-crl-seq-index head-published-at
     suffix-length max-suffix-window-length crl-age
     checkpoint-valid? checkpoint-quorum-reached?
     distinct-checkpoint-issuers distinct-checkpoint-issuer-count
     window-bounded? suffix-chain-valid?
     head-issuer-quorum-reached? distinct-head-issuers distinct-head-issuer-count
     crl-report-status crl-report scope)
   (lambda (v)
     (and (memq (.ref v 'status) +compacted-crl-certificate-statuses+)
          (list? (.ref v 'violations))
          (every (lambda (x) (memq x +crl-compaction-violations+)) (.ref v 'violations))
          (non-empty-text? (.ref v 'certificate-id))
          (non-empty-text? (.ref v 'workspace-id))
          (non-empty-text? (.ref v 'checkpoint-id))
          (%non-neg-int? (.ref v 'anchor-seq-index))
          (non-empty-text? (.ref v 'head-snapshot-id))
          (%non-neg-int? (.ref v 'head-crl-seq-index))
          (%non-neg-int? (.ref v 'head-published-at))
          (%non-neg-int? (.ref v 'suffix-length))
          (%non-neg-int? (.ref v 'max-suffix-window-length))
          (%non-neg-int? (.ref v 'crl-age))
          (boolean? (.ref v 'checkpoint-valid?))
          (boolean? (.ref v 'checkpoint-quorum-reached?))
          (list? (.ref v 'distinct-checkpoint-issuers))
          (every non-empty-text? (.ref v 'distinct-checkpoint-issuers))
          (= (.ref v 'distinct-checkpoint-issuer-count)
             (length (.ref v 'distinct-checkpoint-issuers)))
          (boolean? (.ref v 'window-bounded?))
          (boolean? (.ref v 'suffix-chain-valid?))
          (boolean? (.ref v 'head-issuer-quorum-reached?))
          (list? (.ref v 'distinct-head-issuers))
          (every non-empty-text? (.ref v 'distinct-head-issuers))
          (= (.ref v 'distinct-head-issuer-count)
             (length (.ref v 'distinct-head-issuers)))
          (revocation-aware-certificate-report? (.ref v 'crl-report))))))

(def (compacted-crl-certificate-report? v) => :boolean
  (%type-element? CompactedCrlCertificateReportType v))

(def (verify-audit-certificate-with-compacted-crl
      cp-pol
      cp
      (checkpoint-attestations : :list)
      (suffix : :list)
      (head-issuer-attestations : :list)
      cert)
  (unless (crl-compaction-policy? cp-pol)
    (error "cp-pol must be a CrlCompactionPolicy" cp-pol))
  (unless (crl-checkpoint-anchor? cp)
    (error "cp must be a CrlCheckpointAnchor" cp))
  (unless (every crl-issuer-attestation? checkpoint-attestations)
    (error "checkpoint-attestations must be list of CrlIssuerAttestation"))
  (unless (every crl-snapshot-entry? suffix)
    (error "suffix must be list of CrlSnapshotEntry"))
  (unless (every crl-issuer-attestation? head-issuer-attestations)
    (error "head-issuer-attestations must be list of CrlIssuerAttestation"))
  (unless (audit-quorum-certificate? cert)
    (error "cert must be an AuditQuorumCertificate" cert))
  (let* ((fp (.ref cp-pol 'freshness-policy))
         (domain (.ref fp 'target-clock-domain))
         (head (compacted-crl-head cp suffix))
         (cp-valid? (crl-checkpoint-valid? cp))
         (cp-issuers (distinct-valid-checkpoint-issuers cp domain checkpoint-attestations))
         (cp-quorum? (crl-checkpoint-quorum-reached?
                      cp domain (.ref cp-pol 'required-checkpoint-quorum)
                      checkpoint-attestations))
         (win-bounded? (if (<= (length suffix) (.ref cp-pol 'max-suffix-window-length)) #t #f))
         (suff-valid? (verify-compacted-crl-suffix-links? cp suffix))
         (head-issuers (distinct-valid-crl-issuers head domain head-issuer-attestations))
         (head-quorum? (crl-issuer-quorum-reached?
                        head domain (.ref fp 'required-issuer-quorum)
                        head-issuer-attestations))
         (win-violations
          (%collect-compacted-crl-violations
           cp-pol cp checkpoint-attestations suffix head-issuer-attestations))
         (cert-rep (verify-audit-certificate-against-crl (.ref head 'policy) cert))
         (cert-violations
          (if (eq? (.ref cert-rep 'status) 'valid-unrevoked)
            '()
            '(certificate-crl-verification-failed)))
         (violations (%dedup-symbols (append win-violations cert-violations)))
         (status (if (null? violations)
                   'valid-compacted-fresh-unrevoked
                   'rejected-by-compacted-crl-or-freshness))
         (age (max 0 (- (.ref fp 'verifier-now) (.ref head 'published-at))))
         (report
          (.call CompactedCrlCertificateReport. refine
           (.o (status := status)
               (violations := violations)
               (certificate-id := (.ref cert 'certificate-id))
               (workspace-id := (.ref cert 'workspace-id))
               (checkpoint-id := (.ref cp 'checkpoint-id))
               (anchor-seq-index := (.ref cp 'anchor-seq-index))
               (head-snapshot-id := (.ref head 'snapshot-id))
               (head-crl-seq-index := (.ref head 'crl-seq-index))
               (head-published-at := (.ref head 'published-at))
               (suffix-length := (length suffix))
               (max-suffix-window-length := (.ref cp-pol 'max-suffix-window-length))
               (crl-age := age)
               (checkpoint-valid? := cp-valid?)
               (checkpoint-quorum-reached? := cp-quorum?)
               (distinct-checkpoint-issuers := cp-issuers)
               (distinct-checkpoint-issuer-count := (length cp-issuers))
               (window-bounded? := win-bounded?)
               (suffix-chain-valid? := suff-valid?)
               (head-issuer-quorum-reached? := head-quorum?)
               (distinct-head-issuers := head-issuers)
               (distinct-head-issuer-count := (length head-issuers))
               (crl-report-status := (.ref cert-rep 'status))
               (crl-report := cert-rep)))))
    (unless (compacted-crl-certificate-report? report)
      (error "failed to construct valid CompactedCrlCertificateReport"))
    report))

(def CompactedCrlFederatedPortfolioReport.
  (.o (:: self AuditCrlGovernanceEntity.)
      kind: 'agentic-ai-lab.evidence-assessment.compacted-crl-federated-portfolio-report.v1
      status: 'portfolio-rejected-by-compacted-crl-or-freshness
      violations: '()
      target-clock-domain: ""
      checkpoint-id: ""
      anchor-seq-index: 0
      head-snapshot-id: ""
      head-crl-seq-index: 0
      head-published-at: 0
      suffix-length: 0
      max-suffix-window-length: 0
      crl-age: 0
      checkpoint-valid?: #f
      checkpoint-quorum-reached?: #f
      distinct-checkpoint-issuers: '()
      distinct-checkpoint-issuer-count: 0
      window-bounded?: #f
      suffix-chain-valid?: #f
      head-issuer-quorum-reached?: #f
      distinct-head-issuers: '()
      distinct-head-issuer-count: 0
      verified-unrevoked-count: 0
      revoked-or-invalid-count: 0
      portfolio-status: 'portfolio-rejected-by-crl-or-key-epoch
      portfolio-report: #f
      (json-alist (sup)
        (append
         (list (cons "kind" (symbol->string (.ref self 'kind)))
               (cons "status" (symbol->string (.ref self 'status)))
               (cons "violations" (map symbol->string (.ref self 'violations)))
               (cons "target_clock_domain" (.ref self 'target-clock-domain))
               (cons "checkpoint_id" (.ref self 'checkpoint-id))
               (cons "anchor_seq_index" (.ref self 'anchor-seq-index))
               (cons "head_snapshot_id" (.ref self 'head-snapshot-id))
               (cons "head_crl_seq_index" (.ref self 'head-crl-seq-index))
               (cons "head_published_at" (.ref self 'head-published-at))
               (cons "suffix_length" (.ref self 'suffix-length))
               (cons "max_suffix_window_length" (.ref self 'max-suffix-window-length))
               (cons "crl_age" (.ref self 'crl-age))
               (cons "checkpoint_valid" (.ref self 'checkpoint-valid?))
               (cons "checkpoint_quorum_reached" (.ref self 'checkpoint-quorum-reached?))
               (cons "distinct_checkpoint_issuers" (.ref self 'distinct-checkpoint-issuers))
               (cons "distinct_checkpoint_issuer_count"
                     (.ref self 'distinct-checkpoint-issuer-count))
               (cons "window_bounded" (.ref self 'window-bounded?))
               (cons "suffix_chain_valid" (.ref self 'suffix-chain-valid?))
               (cons "head_issuer_quorum_reached" (.ref self 'head-issuer-quorum-reached?))
               (cons "distinct_head_issuers" (.ref self 'distinct-head-issuers))
               (cons "distinct_head_issuer_count" (.ref self 'distinct-head-issuer-count))
               (cons "verified_unrevoked_count" (.ref self 'verified-unrevoked-count))
               (cons "revoked_or_invalid_count" (.ref self 'revoked-or-invalid-count))
               (cons "portfolio_status" (symbol->string (.ref self 'portfolio-status)))
               (cons "portfolio_report" (.call (.ref self 'portfolio-report) ->json-table)))
         (sup)))))

(def CompactedCrlFederatedPortfolioReportType
  (make-governance-type
   'agentic-ai-lab.evidence-assessment.compacted-crl-federated-portfolio-report.v1
   '(status violations target-clock-domain checkpoint-id anchor-seq-index
     head-snapshot-id head-crl-seq-index head-published-at
     suffix-length max-suffix-window-length crl-age
     checkpoint-valid? checkpoint-quorum-reached?
     distinct-checkpoint-issuers distinct-checkpoint-issuer-count
     window-bounded? suffix-chain-valid?
     head-issuer-quorum-reached? distinct-head-issuers distinct-head-issuer-count
     verified-unrevoked-count revoked-or-invalid-count
     portfolio-status portfolio-report scope)
   (lambda (v)
     (and (memq (.ref v 'status) +compacted-crl-federated-portfolio-statuses+)
          (list? (.ref v 'violations))
          (every (lambda (x) (memq x +crl-compaction-violations+)) (.ref v 'violations))
          (non-empty-text? (.ref v 'target-clock-domain))
          (non-empty-text? (.ref v 'checkpoint-id))
          (%non-neg-int? (.ref v 'anchor-seq-index))
          (non-empty-text? (.ref v 'head-snapshot-id))
          (%non-neg-int? (.ref v 'head-crl-seq-index))
          (%non-neg-int? (.ref v 'head-published-at))
          (%non-neg-int? (.ref v 'suffix-length))
          (%non-neg-int? (.ref v 'max-suffix-window-length))
          (%non-neg-int? (.ref v 'crl-age))
          (boolean? (.ref v 'checkpoint-valid?))
          (boolean? (.ref v 'checkpoint-quorum-reached?))
          (list? (.ref v 'distinct-checkpoint-issuers))
          (every non-empty-text? (.ref v 'distinct-checkpoint-issuers))
          (= (.ref v 'distinct-checkpoint-issuer-count)
             (length (.ref v 'distinct-checkpoint-issuers)))
          (boolean? (.ref v 'window-bounded?))
          (boolean? (.ref v 'suffix-chain-valid?))
          (boolean? (.ref v 'head-issuer-quorum-reached?))
          (list? (.ref v 'distinct-head-issuers))
          (every non-empty-text? (.ref v 'distinct-head-issuers))
          (= (.ref v 'distinct-head-issuer-count)
             (length (.ref v 'distinct-head-issuers)))
          (%non-neg-int? (.ref v 'verified-unrevoked-count))
          (%non-neg-int? (.ref v 'revoked-or-invalid-count))
          (revocation-aware-federated-portfolio-report? (.ref v 'portfolio-report))))))

(def (compacted-crl-federated-portfolio-report? v) => :boolean
  (%type-element? CompactedCrlFederatedPortfolioReportType v))

(def (evaluate-federated-portfolio-with-compacted-crl
      cp-pol
      cp
      (checkpoint-attestations : :list)
      (suffix : :list)
      (head-issuer-attestations : :list)
      (certificates : :list))
  (unless (crl-compaction-policy? cp-pol)
    (error "cp-pol must be a CrlCompactionPolicy" cp-pol))
  (unless (crl-checkpoint-anchor? cp)
    (error "cp must be a CrlCheckpointAnchor" cp))
  (unless (every crl-issuer-attestation? checkpoint-attestations)
    (error "checkpoint-attestations must be list of CrlIssuerAttestation"))
  (unless (every crl-snapshot-entry? suffix)
    (error "suffix must be list of CrlSnapshotEntry"))
  (unless (every crl-issuer-attestation? head-issuer-attestations)
    (error "head-issuer-attestations must be list of CrlIssuerAttestation"))
  (unless (every audit-quorum-certificate? certificates)
    (error "certificates must be list of AuditQuorumCertificate"))
  (let* ((fp (.ref cp-pol 'freshness-policy))
         (domain (.ref fp 'target-clock-domain))
         (head (compacted-crl-head cp suffix))
         (cp-valid? (crl-checkpoint-valid? cp))
         (cp-issuers (distinct-valid-checkpoint-issuers cp domain checkpoint-attestations))
         (cp-quorum? (crl-checkpoint-quorum-reached?
                      cp domain (.ref cp-pol 'required-checkpoint-quorum)
                      checkpoint-attestations))
         (win-bounded? (if (<= (length suffix) (.ref cp-pol 'max-suffix-window-length)) #t #f))
         (suff-valid? (verify-compacted-crl-suffix-links? cp suffix))
         (head-issuers (distinct-valid-crl-issuers head domain head-issuer-attestations))
         (head-quorum? (crl-issuer-quorum-reached?
                        head domain (.ref fp 'required-issuer-quorum)
                        head-issuer-attestations))
         (win-violations
          (%collect-compacted-crl-violations
           cp-pol cp checkpoint-attestations suffix head-issuer-attestations))
         (port-rep (evaluate-federated-portfolio-against-crl domain (.ref head 'policy) certificates))
         (port-violations
          (if (eq? (.ref port-rep 'status) 'all-certificates-valid-unrevoked)
            '()
            '(federated-portfolio-crl-verification-failed)))
         (violations (%dedup-symbols (append win-violations port-violations)))
         (status (if (null? violations)
                   'all-certificates-compacted-fresh-valid-unrevoked
                   'portfolio-rejected-by-compacted-crl-or-freshness))
         (age (max 0 (- (.ref fp 'verifier-now) (.ref head 'published-at))))
         (report
          (.call CompactedCrlFederatedPortfolioReport. refine
           (.o (status := status)
               (violations := violations)
               (target-clock-domain := domain)
               (checkpoint-id := (.ref cp 'checkpoint-id))
               (anchor-seq-index := (.ref cp 'anchor-seq-index))
               (head-snapshot-id := (.ref head 'snapshot-id))
               (head-crl-seq-index := (.ref head 'crl-seq-index))
               (head-published-at := (.ref head 'published-at))
               (suffix-length := (length suffix))
               (max-suffix-window-length := (.ref cp-pol 'max-suffix-window-length))
               (crl-age := age)
               (checkpoint-valid? := cp-valid?)
               (checkpoint-quorum-reached? := cp-quorum?)
               (distinct-checkpoint-issuers := cp-issuers)
               (distinct-checkpoint-issuer-count := (length cp-issuers))
               (window-bounded? := win-bounded?)
               (suffix-chain-valid? := suff-valid?)
               (head-issuer-quorum-reached? := head-quorum?)
               (distinct-head-issuers := head-issuers)
               (distinct-head-issuer-count := (length head-issuers))
               (verified-unrevoked-count := (.ref port-rep 'verified-unrevoked-count))
               (revoked-or-invalid-count := (.ref port-rep 'revoked-or-invalid-count))
               (portfolio-status := (.ref port-rep 'status))
               (portfolio-report := port-rep)))))
    (unless (compacted-crl-federated-portfolio-report? report)
      (error "failed to construct valid CompactedCrlFederatedPortfolioReport"))
    report))
