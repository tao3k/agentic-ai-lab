;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Pure POO Chained Checkpoint Relay & CRL-Issuer Key-Rotation Epoch Fence
;;; (`modules/evidence-assessment/hypothesis-audit-crl-relay.ss`,
;;;  Lean 4 Slice 93 / Stage 34).
;;;
;;; Built natively on true Gerbil POO incremental prototype inheritance:
;;; - All entities extend `AuditCrlGovernanceEntity.` (`hypothesis-audit-crl.ss`).
;;; - Both `RelayCrlCertificateReport.` and `RelayCrlFederatedPortfolioReport.`
;;;   incrementally inherit shared relay telemetry slots and `json-alist`
;;;   serialization from `RelayCrlVerificationBase.` with zero duplication.
;;; - Reuses Slice 90/91/92 primitives (`+auditor-key-epoch-statuses+`,
;;;   `revocation-set-monotone?`, `compromised-auditors-monotone?`,
;;;   `crl-checkpoint-valid?`, `compacted-crl-head`,
;;;   `verify-compacted-crl-suffix-links?`).

(import (only-in :clan/poo/object .call .o .ref)
        (only-in :std/list/list any every filter)
        "hypothesis-governance-base.ss"
        "hypothesis-observation-reseal.ss"
        "hypothesis-audit-seal-quorum.ss"
        "hypothesis-audit-certificate.ss"
        "hypothesis-audit-crl.ss"
        "hypothesis-audit-crl-chain.ss"
        "hypothesis-audit-crl-checkpoint.ss")

(export +crl-relay-violations+
        +relay-crl-certificate-statuses+
        +relay-crl-federated-portfolio-statuses+
        CrlIssuerKeyEpochEntry.
        CrlIssuerKeyEpochEntryType
        crl-issuer-key-epoch-entry?
        make-crl-issuer-key-epoch-entry
        crl-issuer-has-compromised-key?
        crl-issuer-key-valid-at?
        CrlCheckpointRelayLink.
        CrlCheckpointRelayLinkType
        crl-checkpoint-relay-link?
        compute-crl-relay-link-digest
        make-crl-checkpoint-relay-link
        create-crl-checkpoint-relay-link
        CrlRelayPolicy.
        CrlRelayPolicyType
        crl-relay-policy?
        make-crl-relay-policy
        distinct-valid-checkpoint-key-epoch-issuers
        crl-checkpoint-quorum-key-epoch-reached?
        distinct-valid-head-key-epoch-issuers
        crl-head-quorum-key-epoch-reached?
        distinct-valid-relay-issuers
        crl-relay-quorum-reached?
        crl-checkpoint-relay-link-valid?
        verify-checkpoint-relay-links?
        relay-final-checkpoint
        RelayCrlVerificationBase.
        RelayCrlCertificateReport.
        RelayCrlCertificateReportType
        relay-crl-certificate-report?
        verify-audit-certificate-with-checkpoint-relay
        RelayCrlFederatedPortfolioReport.
        RelayCrlFederatedPortfolioReportType
        relay-crl-federated-portfolio-report?
        evaluate-federated-portfolio-with-checkpoint-relay)

(def +crl-relay-violations+
  '(invalid-trust-anchor-checkpoint
    trust-anchor-quorum-below-threshold
    relay-hops-exceed-max-length
    invalid-checkpoint-relay-chain
    suffix-window-exceeds-max-length
    invalid-compacted-suffix-chain
    relay-policy-authority-escalation
    issuer-key-epoch-authority-escalation
    trust-anchor-attestation-authority-escalation
    head-issuer-attestation-authority-escalation
    crl-clock-domain-mismatch
    crl-sequence-rollback-detected
    crl-snapshot-from-future
    crl-snapshot-stale
    head-issuer-quorum-below-threshold
    certificate-crl-verification-failed
    federated-portfolio-crl-verification-failed))

(def +relay-crl-certificate-statuses+
  '(valid-relay-fresh-unrevoked rejected-by-relay-crl-or-key-epoch))

(def +relay-crl-federated-portfolio-statuses+
  '(all-certificates-relay-fresh-valid-unrevoked
    portfolio-rejected-by-relay-crl-or-key-epoch))

;;; ---------------------------------------------------------------------------
;;; 1. Internal Helpers & Canonical Relay Digest (Mirror of Lean 4 Slice 93)
;;; ---------------------------------------------------------------------------

(def (%non-neg-int? x) => :boolean
  (if (and (exact-integer? x) (>= x 0)) #t #f))

(def (%type-element? typ v) => :boolean
  (if ((.ref typ '.element?) v) #t #f))

(def +crl-relay-authority-flag-slots+
  '(action-authorized? runtime-executed? wal-mutated?
    follow-up-auto-authorized? retroactive-hypothesis-authenticated?
    authenticates-evidence? establishes-attribution?
    grants-tool-execution? authorizes-effect?
    destructive-auto-authorized?))

(def (%all-authority-flags-boolean? obj) => :boolean
  (if (every (lambda (s) (boolean? (.ref obj s))) +crl-relay-authority-flag-slots+)
    #t #f))

(def (%entity-authority-escalated? obj) => :boolean
  (if (any (lambda (s) (and (.ref obj s) #t)) +crl-relay-authority-flag-slots+)
    #t #f))

(def (%crl-checkpoint-authority-escalated? cp) => :boolean
  (let ((pol (.ref cp 'anchor-policy)))
    (if (or (%entity-authority-escalated? cp)
            (%entity-authority-escalated? pol)
            (any %entity-authority-escalated? (.ref pol 'key-epochs))
            (any %entity-authority-escalated? (.ref pol 'revocations)))
      #t #f)))

(def (%crl-relay-link-authority-escalated? link) => :boolean
  (if (or (%entity-authority-escalated? link)
          (%crl-checkpoint-authority-escalated? (.ref link 'next-checkpoint)))
    #t #f))

(def (%crl-relay-policy-authority-escalated? rp) => :boolean
  (let* ((cp-pol (.ref rp 'compaction-policy))
         (fp (.ref cp-pol 'freshness-policy)))
    (if (or (%entity-authority-escalated? rp)
            (%entity-authority-escalated? cp-pol)
            (%entity-authority-escalated? fp))
      #t #f)))

(def (%dedup-by pred xs)
  (let loop ((rest xs) (seen '()) (acc '()))
    (cond
     ((null? rest) (reverse acc))
     ((any (lambda (x) (pred x (car rest))) seen) (loop (cdr rest) seen acc))
     (else (loop (cdr rest) (cons (car rest) seen) (cons (car rest) acc))))))

(def (compute-crl-relay-link-digest
      (prev-checkpoint-digest : :string)
      (next-checkpoint-digest : :string)
      (next-anchor-seq-index : :fixnum)) => :string
  (unless (non-empty-text? prev-checkpoint-digest)
    (error "prev-checkpoint-digest must be non-empty string" prev-checkpoint-digest))
  (unless (non-empty-text? next-checkpoint-digest)
    (error "next-checkpoint-digest must be non-empty string" next-checkpoint-digest))
  (unless (%non-neg-int? next-anchor-seq-index)
    (error "next-anchor-seq-index must be non-negative integer" next-anchor-seq-index))
  (canonical-sha256-digest
   (list 'crl-checkpoint-relay-link.v1
         prev-checkpoint-digest
         next-checkpoint-digest
         next-anchor-seq-index)))

;;; ---------------------------------------------------------------------------
;;; 2. Pure POO Prototypes Extending AuditCrlGovernanceEntity.
;;; ---------------------------------------------------------------------------

(def CrlIssuerKeyEpochEntry.
  (.o (:: self AuditCrlGovernanceEntity.)
      kind: 'agentic-ai-lab.evidence-assessment.crl-issuer-key-epoch-entry.v1
      issuer-id: ""
      key-epoch: 1
      status: 'active
      valid-from: 0
      valid-until: 0
      (json-alist (sup)
        (append
         (list (cons "kind" (symbol->string (.ref self 'kind)))
               (cons "issuer_id" (.ref self 'issuer-id))
               (cons "key_epoch" (.ref self 'key-epoch))
               (cons "status" (symbol->string (.ref self 'status)))
               (cons "valid_from" (.ref self 'valid-from))
               (cons "valid_until" (.ref self 'valid-until)))
         (sup)))))

(def CrlIssuerKeyEpochEntryType
  (make-governance-type
   'agentic-ai-lab.evidence-assessment.crl-issuer-key-epoch-entry.v1
   (append '(issuer-id key-epoch status valid-from valid-until scope)
           +crl-relay-authority-flag-slots+)
   (lambda (v)
     (and (non-empty-text? (.ref v 'issuer-id))
          (%non-neg-int? (.ref v 'key-epoch))
          (memq (.ref v 'status) +auditor-key-epoch-statuses+)
          (%non-neg-int? (.ref v 'valid-from))
          (%non-neg-int? (.ref v 'valid-until))
          (%all-authority-flags-boolean? v)))
   require-non-auth?: #f))

(def (crl-issuer-key-epoch-entry? v) => :boolean
  (%type-element? CrlIssuerKeyEpochEntryType v))

(def (make-crl-issuer-key-epoch-entry
      (issuer-id : :string)
      (status : :symbol)
      key-epoch: (key-epoch 1)
      valid-from: (valid-from 0)
      valid-until: (valid-until 0)
      action-authorized?: (action-authorized? #f)
      follow-up-auto-authorized?: (follow-up-auto-authorized? #f)
      retroactive-hypothesis-authenticated?: (retroactive-hypothesis-authenticated? #f)
      runtime-executed?: (runtime-executed? #f)
      wal-mutated?: (wal-mutated? #f))
  (let ((entry
         (.call CrlIssuerKeyEpochEntry. refine
          (.o (issuer-id := issuer-id)
              (key-epoch := key-epoch)
              (status := status)
              (valid-from := valid-from)
              (valid-until := valid-until)
              (action-authorized? := (if action-authorized? #t #f))
              (follow-up-auto-authorized? := (if follow-up-auto-authorized? #t #f))
              (retroactive-hypothesis-authenticated? :=
               (if retroactive-hypothesis-authenticated? #t #f))
              (runtime-executed? := (if runtime-executed? #t #f))
              (wal-mutated? := (if wal-mutated? #t #f))))))
    (unless (crl-issuer-key-epoch-entry? entry)
      (error "invalid CrlIssuerKeyEpochEntry" issuer-id status key-epoch valid-from valid-until))
    entry))

(def CrlCheckpointRelayLink.
  (.o (:: self AuditCrlGovernanceEntity.)
      kind: 'agentic-ai-lab.evidence-assessment.crl-checkpoint-relay-link.v1
      link-id: ""
      prev-checkpoint-digest: ""
      next-checkpoint: #f
      relay-link-digest: ""
      relay-attestations: '()
      (json-alist (sup)
        (append
         (list (cons "kind" (symbol->string (.ref self 'kind)))
               (cons "link_id" (.ref self 'link-id))
               (cons "prev_checkpoint_digest" (.ref self 'prev-checkpoint-digest))
               (cons "next_checkpoint" (.call (.ref self 'next-checkpoint) ->json-table))
               (cons "relay_link_digest" (.ref self 'relay-link-digest))
               (cons "relay_attestations"
                     (map (lambda (a) (.call a ->json-table))
                          (.ref self 'relay-attestations))))
         (sup)))))

(def CrlCheckpointRelayLinkType
  (make-governance-type
   'agentic-ai-lab.evidence-assessment.crl-checkpoint-relay-link.v1
   (append '(link-id prev-checkpoint-digest next-checkpoint relay-link-digest
             relay-attestations scope)
           +crl-relay-authority-flag-slots+)
   (lambda (v)
     (and (non-empty-text? (.ref v 'link-id))
          (non-empty-text? (.ref v 'prev-checkpoint-digest))
          (crl-checkpoint-anchor? (.ref v 'next-checkpoint))
          (non-empty-text? (.ref v 'relay-link-digest))
          (list? (.ref v 'relay-attestations))
          (every crl-issuer-attestation? (.ref v 'relay-attestations))
          (%all-authority-flags-boolean? v)))
   require-non-auth?: #f))

(def (crl-checkpoint-relay-link? v) => :boolean
  (%type-element? CrlCheckpointRelayLinkType v))

(def (make-crl-checkpoint-relay-link
      (link-id : :string)
      (prev-checkpoint-digest : :string)
      next-checkpoint
      (relay-attestations : :list)
      relay-link-digest: (relay-link-digest #f)
      action-authorized?: (action-authorized? #f)
      follow-up-auto-authorized?: (follow-up-auto-authorized? #f)
      retroactive-hypothesis-authenticated?: (retroactive-hypothesis-authenticated? #f)
      runtime-executed?: (runtime-executed? #f)
      wal-mutated?: (wal-mutated? #f))
  (unless (crl-checkpoint-anchor? next-checkpoint)
    (error "next-checkpoint must be a CrlCheckpointAnchor" next-checkpoint))
  (let* ((resolved-digest
          (if (and (string? relay-link-digest) (non-empty-text? relay-link-digest))
            relay-link-digest
            (compute-crl-relay-link-digest
             prev-checkpoint-digest
             (.ref next-checkpoint 'checkpoint-digest)
             (.ref next-checkpoint 'anchor-seq-index))))
         (link
          (.call CrlCheckpointRelayLink. refine
           (.o (link-id := link-id)
               (prev-checkpoint-digest := prev-checkpoint-digest)
               (next-checkpoint := next-checkpoint)
               (relay-link-digest := resolved-digest)
               (relay-attestations := relay-attestations)
               (action-authorized? := (if action-authorized? #t #f))
               (follow-up-auto-authorized? := (if follow-up-auto-authorized? #t #f))
               (retroactive-hypothesis-authenticated? :=
                (if retroactive-hypothesis-authenticated? #t #f))
               (runtime-executed? := (if runtime-executed? #t #f))
               (wal-mutated? := (if wal-mutated? #t #f))))))
    (unless (crl-checkpoint-relay-link? link)
      (error "invalid CrlCheckpointRelayLink" link-id prev-checkpoint-digest))
    link))

(def (create-crl-checkpoint-relay-link
      (link-id : :string)
      prev-checkpoint
      next-checkpoint
      (relay-attestations : :list))
  (unless (crl-checkpoint-anchor? prev-checkpoint)
    (error "prev-checkpoint must be a CrlCheckpointAnchor" prev-checkpoint))
  (unless (crl-checkpoint-anchor? next-checkpoint)
    (error "next-checkpoint must be a CrlCheckpointAnchor" next-checkpoint))
  (make-crl-checkpoint-relay-link
   link-id (.ref prev-checkpoint 'checkpoint-digest) next-checkpoint relay-attestations))

(def CrlRelayPolicy.
  (.o (:: self AuditCrlGovernanceEntity.)
      kind: 'agentic-ai-lab.evidence-assessment.crl-relay-policy.v1
      compaction-policy: #f
      required-relay-quorum: 1
      max-relay-hops: 0
      (json-alist (sup)
        (append
         (list (cons "kind" (symbol->string (.ref self 'kind)))
               (cons "compaction_policy" (.call (.ref self 'compaction-policy) ->json-table))
               (cons "required_relay_quorum" (.ref self 'required-relay-quorum))
               (cons "max_relay_hops" (.ref self 'max-relay-hops)))
         (sup)))))

(def CrlRelayPolicyType
  (make-governance-type
   'agentic-ai-lab.evidence-assessment.crl-relay-policy.v1
   (append '(compaction-policy required-relay-quorum max-relay-hops scope)
           +crl-relay-authority-flag-slots+)
   (lambda (v)
     (and (crl-compaction-policy? (.ref v 'compaction-policy))
          (%non-neg-int? (.ref v 'required-relay-quorum))
          (%non-neg-int? (.ref v 'max-relay-hops))
          (%all-authority-flags-boolean? v)))
   require-non-auth?: #f))

(def (crl-relay-policy? v) => :boolean
  (%type-element? CrlRelayPolicyType v))

(def (make-crl-relay-policy
      compaction-policy
      (required-relay-quorum : :fixnum)
      (max-relay-hops : :fixnum)
      action-authorized?: (action-authorized? #f)
      follow-up-auto-authorized?: (follow-up-auto-authorized? #f)
      retroactive-hypothesis-authenticated?: (retroactive-hypothesis-authenticated? #f)
      runtime-executed?: (runtime-executed? #f)
      wal-mutated?: (wal-mutated? #f))
  (unless (crl-compaction-policy? compaction-policy)
    (error "compaction-policy must be a CrlCompactionPolicy" compaction-policy))
  (let ((rp
         (.call CrlRelayPolicy. refine
          (.o (compaction-policy := compaction-policy)
              (required-relay-quorum := required-relay-quorum)
              (max-relay-hops := max-relay-hops)
              (action-authorized? := (if action-authorized? #t #f))
              (follow-up-auto-authorized? := (if follow-up-auto-authorized? #t #f))
              (retroactive-hypothesis-authenticated? :=
               (if retroactive-hypothesis-authenticated? #t #f))
              (runtime-executed? := (if runtime-executed? #t #f))
              (wal-mutated? := (if wal-mutated? #t #f))))))
    (unless (crl-relay-policy? rp)
      (error "invalid CrlRelayPolicy" required-relay-quorum max-relay-hops))
    rp))

;;; ---------------------------------------------------------------------------
;;; 3. CRL-Issuer Key-Epoch Fence & Multi-Epoch Relay Predicates
;;; ---------------------------------------------------------------------------

(def (crl-issuer-has-compromised-key? (issuer-key-epochs : :list) (issuer-id : :string)) => :boolean
  (if (any (lambda (e)
             (and (crl-issuer-key-epoch-entry? e)
                  (string=? (.ref e 'issuer-id) issuer-id)
                  (eq? (.ref e 'status) 'compromised-revoked)))
           issuer-key-epochs)
    #t #f))

(def (crl-issuer-key-valid-at?
      (issuer-key-epochs : :list)
      (issuer-id : :string)
      (signed-at : :fixnum)) => :boolean
  (if (and (not (crl-issuer-has-compromised-key? issuer-key-epochs issuer-id))
           (any (lambda (e)
                  (and (crl-issuer-key-epoch-entry? e)
                       (string=? (.ref e 'issuer-id) issuer-id)
                       (not (eq? (.ref e 'status) 'compromised-revoked))
                       (<= (.ref e 'valid-from) signed-at)
                       (<= signed-at (.ref e 'valid-until))
                       (not (%entity-authority-escalated? e))))
                issuer-key-epochs))
    #t #f))

(def (%signed-key-epoch-attestation-valid?
      (expected-digest : :string)
      (target-clock-domain : :string)
      (issuer-key-epochs : :list)
      (min-signed-at : :fixnum)
      att) => :boolean
  (if (and (crl-issuer-attestation? att)
           (>= (observation-proposer-rank (.ref att 'issuer-role))
               +auditor-quorum-trust-floor+)
           (string=? (.ref att 'signed-snapshot-digest) expected-digest)
           (string=? (.ref att 'clock-domain) target-clock-domain)
           (<= min-signed-at (.ref att 'signed-at))
           (not (%entity-authority-escalated? att))
           (crl-issuer-key-valid-at? issuer-key-epochs
                                     (.ref att 'issuer-id)
                                     (.ref att 'signed-at)))
    #t #f))

(def (%distinct-key-epoch-issuers
      expected-digest target-clock-domain issuer-key-epochs min-signed-at attestations)
  (%dedup-by string=?
   (map (lambda (a) (.ref a 'issuer-id))
        (filter (lambda (a)
                  (%signed-key-epoch-attestation-valid?
                   expected-digest target-clock-domain issuer-key-epochs min-signed-at a))
                attestations))))

(def (distinct-valid-checkpoint-key-epoch-issuers
      cp (target-clock-domain : :string) (issuer-key-epochs : :list) (attestations : :list))
  (if (crl-checkpoint-anchor? cp)
    (%distinct-key-epoch-issuers (.ref cp 'checkpoint-digest) target-clock-domain
                                 issuer-key-epochs (.ref cp 'anchor-published-at) attestations)
    '()))

(def (crl-checkpoint-quorum-key-epoch-reached?
      cp (target-clock-domain : :string) (issuer-key-epochs : :list)
      (required-quorum : :fixnum) (attestations : :list)) => :boolean
  (if (and (> required-quorum 0)
           (>= (length (distinct-valid-checkpoint-key-epoch-issuers
                        cp target-clock-domain issuer-key-epochs attestations))
               required-quorum))
    #t #f))

(def (distinct-valid-head-key-epoch-issuers
      head (target-clock-domain : :string) (issuer-key-epochs : :list) (attestations : :list))
  (if (crl-snapshot-entry? head)
    (%distinct-key-epoch-issuers (.ref head 'snapshot-digest) target-clock-domain
                                 issuer-key-epochs (.ref head 'published-at) attestations)
    '()))

(def (crl-head-quorum-key-epoch-reached?
      head (target-clock-domain : :string) (issuer-key-epochs : :list)
      (required-quorum : :fixnum) (attestations : :list)) => :boolean
  (if (and (> required-quorum 0)
           (>= (length (distinct-valid-head-key-epoch-issuers
                        head target-clock-domain issuer-key-epochs attestations))
               required-quorum))
    #t #f))

(def (distinct-valid-relay-issuers
      (target-clock-domain : :string) (issuer-key-epochs : :list)
      (prev-published-at : :fixnum) (next-published-at : :fixnum)
      (relay-link-digest : :string) (attestations : :list))
  (%distinct-key-epoch-issuers relay-link-digest target-clock-domain issuer-key-epochs
                               (max prev-published-at next-published-at) attestations))

(def (crl-relay-quorum-reached?
      (target-clock-domain : :string) (issuer-key-epochs : :list)
      (prev-published-at : :fixnum) (next-published-at : :fixnum)
      (relay-link-digest : :string) (required-quorum : :fixnum)
      (attestations : :list)) => :boolean
  (if (and (> required-quorum 0)
           (>= (length (distinct-valid-relay-issuers
                        target-clock-domain issuer-key-epochs
                        prev-published-at next-published-at relay-link-digest attestations))
               required-quorum))
    #t #f))

(def (crl-checkpoint-relay-link-valid?
      (target-clock-domain : :string) (issuer-key-epochs : :list)
      (required-relay-quorum : :fixnum) prev-cp link) => :boolean
  (if (and (crl-checkpoint-anchor? prev-cp) (crl-checkpoint-relay-link? link))
    (let* ((next-cp (.ref link 'next-checkpoint))
           (expected-digest
            (compute-crl-relay-link-digest
             (.ref prev-cp 'checkpoint-digest)
             (.ref next-cp 'checkpoint-digest)
             (.ref next-cp 'anchor-seq-index))))
      (if (and (crl-checkpoint-valid? next-cp)
               (string=? (.ref link 'prev-checkpoint-digest) (.ref prev-cp 'checkpoint-digest))
               (string=? (.ref link 'relay-link-digest) expected-digest)
               (< (.ref prev-cp 'anchor-seq-index) (.ref next-cp 'anchor-seq-index))
               (<= (.ref prev-cp 'anchor-published-at) (.ref next-cp 'anchor-published-at))
               (revocation-set-monotone? (.ref prev-cp 'anchor-policy) (.ref next-cp 'anchor-policy))
               (compromised-auditors-monotone? (.ref prev-cp 'anchor-policy) (.ref next-cp 'anchor-policy))
               (crl-relay-quorum-reached?
                target-clock-domain issuer-key-epochs
                (.ref prev-cp 'anchor-published-at) (.ref next-cp 'anchor-published-at)
                (.ref link 'relay-link-digest) required-relay-quorum
                (.ref link 'relay-attestations))
               (not (%crl-relay-link-authority-escalated? link))
               (not (any %entity-authority-escalated? (.ref link 'relay-attestations))))
        #t #f))
    #f))

(def (verify-checkpoint-relay-links?
      (target-clock-domain : :string) (issuer-key-epochs : :list)
      (required-relay-quorum : :fixnum) trust-anchor-cp (relay-links : :list)) => :boolean
  (if (not (crl-checkpoint-anchor? trust-anchor-cp))
    #f
    (let loop ((prev-cp trust-anchor-cp) (rest relay-links))
      (cond
       ((null? rest) #t)
       ((not (crl-checkpoint-relay-link-valid?
              target-clock-domain issuer-key-epochs required-relay-quorum prev-cp (car rest)))
        #f)
       (else (loop (.ref (car rest) 'next-checkpoint) (cdr rest)))))))

(def (relay-final-checkpoint trust-anchor-cp (relay-links : :list))
  (unless (crl-checkpoint-anchor? trust-anchor-cp)
    (error "trust-anchor-cp must be a CrlCheckpointAnchor" trust-anchor-cp))
  (let loop ((cp trust-anchor-cp) (rest relay-links))
    (if (null? rest) cp (loop (.ref (car rest) 'next-checkpoint) (cdr rest)))))

;;; ---------------------------------------------------------------------------
;;; 4. Shared Relay Base Prototype & Zero-WAL Incremental Report Subclasses
;;; ---------------------------------------------------------------------------

(def +relay-verification-base-slots+
  '(status violations trust-anchor-checkpoint-id final-checkpoint-id
    relay-hop-count max-relay-hops suffix-window-length max-suffix-window-length
    head-snapshot-id head-seq-index head-published-at head-snapshot-digest crl-age
    trust-anchor-valid? trust-anchor-quorum-reached?
    distinct-trust-anchor-issuers distinct-trust-anchor-issuer-count
    relay-hops-bounded? relay-chain-valid? suffix-window-bounded? suffix-chain-valid?
    head-issuer-quorum-reached? distinct-head-issuers distinct-head-issuer-count scope))

(def (%relay-verification-base-valid? v) => :boolean
  (if (and (list? (.ref v 'violations))
           (every (lambda (x) (memq x +crl-relay-violations+)) (.ref v 'violations))
           (non-empty-text? (.ref v 'trust-anchor-checkpoint-id))
           (non-empty-text? (.ref v 'final-checkpoint-id))
           (%non-neg-int? (.ref v 'relay-hop-count))
           (%non-neg-int? (.ref v 'max-relay-hops))
           (%non-neg-int? (.ref v 'suffix-window-length))
           (%non-neg-int? (.ref v 'max-suffix-window-length))
           (non-empty-text? (.ref v 'head-snapshot-id))
           (%non-neg-int? (.ref v 'head-seq-index))
           (%non-neg-int? (.ref v 'head-published-at))
           (non-empty-text? (.ref v 'head-snapshot-digest))
           (%non-neg-int? (.ref v 'crl-age))
           (boolean? (.ref v 'trust-anchor-valid?))
           (boolean? (.ref v 'trust-anchor-quorum-reached?))
           (list? (.ref v 'distinct-trust-anchor-issuers))
           (%non-neg-int? (.ref v 'distinct-trust-anchor-issuer-count))
           (boolean? (.ref v 'relay-hops-bounded?))
           (boolean? (.ref v 'relay-chain-valid?))
           (boolean? (.ref v 'suffix-window-bounded?))
           (boolean? (.ref v 'suffix-chain-valid?))
           (boolean? (.ref v 'head-issuer-quorum-reached?))
           (list? (.ref v 'distinct-head-issuers))
           (%non-neg-int? (.ref v 'distinct-head-issuer-count)))
    #t #f))

;; Parent POO prototype capturing all shared relay verification telemetry and
;; JSON serialization; certificate & federated reports extend this incrementally.
(def RelayCrlVerificationBase.
  (.o (:: self AuditCrlGovernanceEntity.)
      kind: 'agentic-ai-lab.evidence-assessment.relay-crl-verification-base.v1
      status: 'rejected-by-relay-crl-or-key-epoch
      violations: '()
      trust-anchor-checkpoint-id: ""
      final-checkpoint-id: ""
      relay-hop-count: 0
      max-relay-hops: 0
      suffix-window-length: 0
      max-suffix-window-length: 0
      head-snapshot-id: ""
      head-seq-index: 0
      head-published-at: 0
      head-snapshot-digest: ""
      crl-age: 0
      trust-anchor-valid?: #f
      trust-anchor-quorum-reached?: #f
      distinct-trust-anchor-issuers: '()
      distinct-trust-anchor-issuer-count: 0
      relay-hops-bounded?: #f
      relay-chain-valid?: #f
      suffix-window-bounded?: #f
      suffix-chain-valid?: #f
      head-issuer-quorum-reached?: #f
      distinct-head-issuers: '()
      distinct-head-issuer-count: 0
      (json-alist (sup)
        (append
         (list (cons "kind" (symbol->string (.ref self 'kind)))
               (cons "status" (symbol->string (.ref self 'status)))
               (cons "violations" (map symbol->string (.ref self 'violations)))
               (cons "trust_anchor_checkpoint_id" (.ref self 'trust-anchor-checkpoint-id))
               (cons "final_checkpoint_id" (.ref self 'final-checkpoint-id))
               (cons "relay_hop_count" (.ref self 'relay-hop-count))
               (cons "max_relay_hops" (.ref self 'max-relay-hops))
               (cons "suffix_window_length" (.ref self 'suffix-window-length))
               (cons "max_suffix_window_length" (.ref self 'max-suffix-window-length))
               (cons "head_snapshot_id" (.ref self 'head-snapshot-id))
               (cons "head_seq_index" (.ref self 'head-seq-index))
               (cons "head_published_at" (.ref self 'head-published-at))
               (cons "head_snapshot_digest" (.ref self 'head-snapshot-digest))
               (cons "crl_age" (.ref self 'crl-age))
               (cons "trust_anchor_valid" (.ref self 'trust-anchor-valid?))
               (cons "trust_anchor_quorum_reached" (.ref self 'trust-anchor-quorum-reached?))
               (cons "distinct_trust_anchor_issuers" (.ref self 'distinct-trust-anchor-issuers))
               (cons "distinct_trust_anchor_issuer_count" (.ref self 'distinct-trust-anchor-issuer-count))
               (cons "relay_hops_bounded" (.ref self 'relay-hops-bounded?))
               (cons "relay_chain_valid" (.ref self 'relay-chain-valid?))
               (cons "suffix_window_bounded" (.ref self 'suffix-window-bounded?))
               (cons "suffix_chain_valid" (.ref self 'suffix-chain-valid?))
               (cons "head_issuer_quorum_reached" (.ref self 'head-issuer-quorum-reached?))
               (cons "distinct_head_issuers" (.ref self 'distinct-head-issuers))
               (cons "distinct_head_issuer_count" (.ref self 'distinct-head-issuer-count)))
         (sup)))))

(def RelayCrlCertificateReport.
  (.o (:: self RelayCrlVerificationBase.)
      kind: 'agentic-ai-lab.evidence-assessment.relay-crl-certificate-report.v1
      certificate-id: ""
      workspace-id: ""
      crl-report-status: 'rejected-by-revocation-or-key-epoch
      certificate-crl-report: #f
      (json-alist (sup)
        (append
         (list (cons "certificate_id" (.ref self 'certificate-id))
               (cons "workspace_id" (.ref self 'workspace-id))
               (cons "crl_report_status" (symbol->string (.ref self 'crl-report-status)))
               (cons "certificate_crl_report"
                     (.call (.ref self 'certificate-crl-report) ->json-table)))
         (sup)))))

(def RelayCrlCertificateReportType
  (make-governance-type
   'agentic-ai-lab.evidence-assessment.relay-crl-certificate-report.v1
   (append '(certificate-id workspace-id crl-report-status certificate-crl-report)
           +relay-verification-base-slots+
           +crl-relay-authority-flag-slots+)
   (lambda (v)
     (and (memq (.ref v 'status) +relay-crl-certificate-statuses+)
          (%relay-verification-base-valid? v)
          (non-empty-text? (.ref v 'certificate-id))
          (non-empty-text? (.ref v 'workspace-id))
          (revocation-aware-certificate-report? (.ref v 'certificate-crl-report))))
   require-non-auth?: #t))

(def (relay-crl-certificate-report? v) => :boolean
  (%type-element? RelayCrlCertificateReportType v))

(def RelayCrlFederatedPortfolioReport.
  (.o (:: self RelayCrlVerificationBase.)
      kind: 'agentic-ai-lab.evidence-assessment.relay-crl-federated-portfolio-report.v1
      status: 'portfolio-rejected-by-relay-crl-or-key-epoch
      target-clock-domain: ""
      verified-unrevoked-count: 0
      revoked-or-invalid-count: 0
      portfolio-status: 'portfolio-rejected-by-revocation-or-key-epoch
      federated-crl-report: #f
      (json-alist (sup)
        (append
         (list (cons "target_clock_domain" (.ref self 'target-clock-domain))
               (cons "verified_unrevoked_count" (.ref self 'verified-unrevoked-count))
               (cons "revoked_or_invalid_count" (.ref self 'revoked-or-invalid-count))
               (cons "portfolio_status" (symbol->string (.ref self 'portfolio-status)))
               (cons "federated_crl_report"
                     (.call (.ref self 'federated-crl-report) ->json-table)))
         (sup)))))

(def RelayCrlFederatedPortfolioReportType
  (make-governance-type
   'agentic-ai-lab.evidence-assessment.relay-crl-federated-portfolio-report.v1
   (append '(target-clock-domain verified-unrevoked-count revoked-or-invalid-count
             portfolio-status federated-crl-report)
           +relay-verification-base-slots+
           +crl-relay-authority-flag-slots+)
   (lambda (v)
     (and (memq (.ref v 'status) +relay-crl-federated-portfolio-statuses+)
          (%relay-verification-base-valid? v)
          (non-empty-text? (.ref v 'target-clock-domain))
          (%non-neg-int? (.ref v 'verified-unrevoked-count))
          (%non-neg-int? (.ref v 'revoked-or-invalid-count))
          (revocation-aware-federated-portfolio-report? (.ref v 'federated-crl-report))))
   require-non-auth?: #t))

(def (relay-crl-federated-portfolio-report? v) => :boolean
  (%type-element? RelayCrlFederatedPortfolioReportType v))

(def (%evaluate-relay-base
      relay-policy issuer-key-epochs trust-anchor-cp
      trust-anchor-attestations relay-links suffix head-issuer-attestations)
  (unless (crl-relay-policy? relay-policy)
    (error "relay-policy must be a CrlRelayPolicy" relay-policy))
  (unless (every crl-issuer-key-epoch-entry? issuer-key-epochs)
    (error "issuer-key-epochs must be a list of CrlIssuerKeyEpochEntry"))
  (unless (crl-checkpoint-anchor? trust-anchor-cp)
    (error "trust-anchor-cp must be a CrlCheckpointAnchor" trust-anchor-cp))
  (unless (every crl-issuer-attestation? trust-anchor-attestations)
    (error "trust-anchor-attestations must be a list of CrlIssuerAttestation"))
  (unless (every crl-checkpoint-relay-link? relay-links)
    (error "relay-links must be a list of CrlCheckpointRelayLink"))
  (unless (every crl-snapshot-entry? suffix)
    (error "suffix must be a list of CrlSnapshotEntry"))
  (unless (every crl-issuer-attestation? head-issuer-attestations)
    (error "head-issuer-attestations must be a list of CrlIssuerAttestation"))
  (let* ((cp-pol (.ref relay-policy 'compaction-policy))
         (fp (.ref cp-pol 'freshness-policy))
         (domain (.ref fp 'target-clock-domain))
         (final-cp (relay-final-checkpoint trust-anchor-cp relay-links))
         (head (compacted-crl-head final-cp suffix))
         (head-pol (.ref head 'policy))
         (pub (.ref head 'published-at))
         (now (.ref fp 'verifier-now))
         (age (max 0 (- now pub)))
         (anchor-valid? (crl-checkpoint-valid? trust-anchor-cp))
         (anchor-issuers (distinct-valid-checkpoint-key-epoch-issuers
                          trust-anchor-cp domain issuer-key-epochs trust-anchor-attestations))
         (anchor-quorum? (crl-checkpoint-quorum-key-epoch-reached?
                          trust-anchor-cp domain issuer-key-epochs
                          (.ref cp-pol 'required-checkpoint-quorum) trust-anchor-attestations))
         (hops-bounded? (<= (length relay-links) (.ref relay-policy 'max-relay-hops)))
         (relay-valid? (verify-checkpoint-relay-links?
                        domain issuer-key-epochs (.ref relay-policy 'required-relay-quorum)
                        trust-anchor-cp relay-links))
         (win-bounded? (<= (length suffix) (.ref cp-pol 'max-suffix-window-length)))
         (suff-valid? (verify-compacted-crl-suffix-links? final-cp suffix))
         (head-issuers (distinct-valid-head-key-epoch-issuers
                        head domain issuer-key-epochs head-issuer-attestations))
         (head-quorum? (crl-head-quorum-key-epoch-reached?
                        head domain issuer-key-epochs
                        (.ref fp 'required-issuer-quorum) head-issuer-attestations))
         (base-violations
          (%dedup-by eq?
           (append
            (if anchor-valid? '() '(invalid-trust-anchor-checkpoint))
            (if anchor-quorum? '() '(trust-anchor-quorum-below-threshold))
            (if hops-bounded? '() '(relay-hops-exceed-max-length))
            (if relay-valid? '() '(invalid-checkpoint-relay-chain))
            (if win-bounded? '() '(suffix-window-exceeds-max-length))
            (if suff-valid? '() '(invalid-compacted-suffix-chain))
            (if (%crl-relay-policy-authority-escalated? relay-policy)
              '(relay-policy-authority-escalation) '())
            (if (any %entity-authority-escalated? issuer-key-epochs)
              '(issuer-key-epoch-authority-escalation) '())
            (if (any %entity-authority-escalated? trust-anchor-attestations)
              '(trust-anchor-attestation-authority-escalation) '())
            (if (any %entity-authority-escalated? head-issuer-attestations)
              '(head-issuer-attestation-authority-escalation) '())
            (if (string=? (.ref head-pol 'policy-clock-domain) domain)
              '() '(crl-clock-domain-mismatch))
            (if (>= (.ref head 'crl-seq-index) (.ref fp 'min-crl-seq-index))
              '() '(crl-sequence-rollback-detected))
            (if (<= pub now) '() '(crl-snapshot-from-future))
            (if (<= age (.ref fp 'max-crl-age)) '() '(crl-snapshot-stale))
            (if head-quorum? '() '(head-issuer-quorum-below-threshold))))))
    (values domain head base-violations
            (.o (trust-anchor-checkpoint-id := (.ref trust-anchor-cp 'checkpoint-id))
                (final-checkpoint-id := (.ref final-cp 'checkpoint-id))
                (relay-hop-count := (length relay-links))
                (max-relay-hops := (.ref relay-policy 'max-relay-hops))
                (suffix-window-length := (length suffix))
                (max-suffix-window-length := (.ref cp-pol 'max-suffix-window-length))
                (head-snapshot-id := (.ref head 'snapshot-id))
                (head-seq-index := (.ref head 'crl-seq-index))
                (head-published-at := pub)
                (head-snapshot-digest := (.ref head 'snapshot-digest))
                (crl-age := age)
                (trust-anchor-valid? := anchor-valid?)
                (trust-anchor-quorum-reached? := anchor-quorum?)
                (distinct-trust-anchor-issuers := anchor-issuers)
                (distinct-trust-anchor-issuer-count := (length anchor-issuers))
                (relay-hops-bounded? := hops-bounded?)
                (relay-chain-valid? := relay-valid?)
                (suffix-window-bounded? := win-bounded?)
                (suffix-chain-valid? := suff-valid?)
                (head-issuer-quorum-reached? := head-quorum?)
                (distinct-head-issuers := head-issuers)
                (distinct-head-issuer-count := (length head-issuers))))))

(def (verify-audit-certificate-with-checkpoint-relay
      relay-policy (issuer-key-epochs : :list) trust-anchor-cp
      (trust-anchor-attestations : :list) (relay-links : :list)
      (suffix : :list) (head-issuer-attestations : :list) certificate)
  (unless (audit-quorum-certificate? certificate)
    (error "certificate must be an AuditQuorumCertificate" certificate))
  (let-values (((_domain head base-violations shared-patch)
                (%evaluate-relay-base relay-policy issuer-key-epochs trust-anchor-cp
                                      trust-anchor-attestations relay-links suffix
                                      head-issuer-attestations)))
    (let* ((cert-report (verify-audit-certificate-against-crl (.ref head 'policy) certificate))
           (cert-status (.ref cert-report 'status))
           (all-violations
            (%dedup-by eq?
             (append base-violations
                     (if (eq? cert-status 'valid-unrevoked)
                       '() '(certificate-crl-verification-failed)))))
           (status (if (null? all-violations)
                     'valid-relay-fresh-unrevoked
                     'rejected-by-relay-crl-or-key-epoch))
           (base-refined (.call RelayCrlCertificateReport. refine shared-patch))
           (report
            (.call base-refined refine
             (.o (status := status)
                 (violations := all-violations)
                 (certificate-id := (.ref certificate 'certificate-id))
                 (workspace-id := (.ref certificate 'workspace-id))
                 (crl-report-status := cert-status)
                 (certificate-crl-report := cert-report)))))
      (unless (relay-crl-certificate-report? report)
        (error "failed to construct valid RelayCrlCertificateReport"
               (.ref certificate 'certificate-id)))
      report)))

(def (evaluate-federated-portfolio-with-checkpoint-relay
      relay-policy (issuer-key-epochs : :list) trust-anchor-cp
      (trust-anchor-attestations : :list) (relay-links : :list)
      (suffix : :list) (head-issuer-attestations : :list) (certificates : :list))
  (unless (every audit-quorum-certificate? certificates)
    (error "certificates must be a list of AuditQuorumCertificate"))
  (let-values (((domain head base-violations shared-patch)
                (%evaluate-relay-base relay-policy issuer-key-epochs trust-anchor-cp
                                      trust-anchor-attestations relay-links suffix
                                      head-issuer-attestations)))
    (let* ((fed-report (evaluate-federated-portfolio-against-crl
                        domain (.ref head 'policy) certificates))
           (fed-status (.ref fed-report 'status))
           (all-violations
            (%dedup-by eq?
             (append base-violations
                     (if (eq? fed-status 'all-certificates-valid-unrevoked)
                       '() '(federated-portfolio-crl-verification-failed)))))
           (ok? (null? all-violations))
           (status (if ok?
                     'all-certificates-relay-fresh-valid-unrevoked
                     'portfolio-rejected-by-relay-crl-or-key-epoch))
           (base-refined (.call RelayCrlFederatedPortfolioReport. refine shared-patch))
           (report
            (.call base-refined refine
             (.o (status := status)
                 (violations := all-violations)
                 (target-clock-domain := domain)
                 (verified-unrevoked-count := (if ok? (.ref fed-report 'verified-unrevoked-count) 0))
                 (revoked-or-invalid-count :=
                  (if ok? (.ref fed-report 'revoked-or-invalid-count) (length certificates)))
                 (portfolio-status := fed-status)
                 (federated-crl-report := fed-report)))))
      (unless (relay-crl-federated-portfolio-report? report)
        (error "failed to construct valid RelayCrlFederatedPortfolioReport" domain))
      report)))
