;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Pure POO Cross-Workspace Audit Certificate Revocation List (CRL),
;;; Auditor Key-Rotation Epoch Fence & Zero-WAL Offline Revocation-Aware
;;; Certificate / Federated Portfolio Verifier
;;; (`modules/evidence-assessment/hypothesis-audit-crl.ss`, Lean 4 Slice 90).
;;;
;;; Built natively on true Gerbil POO incremental prototype inheritance from
;;; `hypothesis-governance-base.ss` (`HypotheticalReadOnlyResult.`) via a shared
;;; `AuditCrlGovernanceEntity.` intermediate prototype, inheriting
;;; `non-authoritative?`, `json-alist`, `object->json-table`, and `refine`.

(import (only-in :clan/poo/object .call .o .ref)
        (only-in :std/list/list any every filter)
        "hypothesis-governance-base.ss"
        "hypothesis-observation-reseal.ss"
        "hypothesis-audit-seal-quorum.ss"
        "hypothesis-audit-certificate.ss")

(export +auditor-key-epoch-statuses+
        +revocation-aware-certificate-statuses+
        +revocation-aware-certificate-violations+
        +revocation-aware-portfolio-statuses+
        +revocation-aware-portfolio-violations+
        AuditCrlGovernanceEntity.
        AuditorKeyEpochEntry.
        AuditorKeyEpochEntryType
        auditor-key-epoch-entry?
        make-auditor-key-epoch-entry
        CertificateRevocationEntry.
        CertificateRevocationEntryType
        certificate-revocation-entry?
        make-certificate-revocation-entry
        AuditRevocationPolicyBundle.
        AuditRevocationPolicyBundleType
        audit-revocation-policy-bundle?
        make-audit-revocation-policy-bundle
        revocation-policy-authority-escalated?
        revocation-entry-trusted?
        certificate-explicitly-revoked?
        auditor-has-compromised-key?
        attestation-survives-crl?
        filter-attestations-by-crl
        RevocationAwareCertificateReport.
        RevocationAwareCertificateReportType
        revocation-aware-certificate-report?
        verify-audit-certificate-against-crl
        RevocationAwareFederatedPortfolioReport.
        RevocationAwareFederatedPortfolioReportType
        revocation-aware-federated-portfolio-report?
        evaluate-federated-portfolio-against-crl)

(def +auditor-key-epoch-statuses+
  '(active rotated-out compromised-revoked))

(def +revocation-aware-certificate-statuses+
  '(valid-unrevoked revoked-or-invalid))

(def +revocation-aware-certificate-violations+
  '(base-certificate-invalid
    revocation-policy-clock-mismatch
    policy-authority-escalation-detected
    certificate-explicitly-revoked
    effective-quorum-below-threshold-after-crl))

(def +revocation-aware-portfolio-statuses+
  '(all-certificates-valid-unrevoked portfolio-rejected-by-crl))

(def +revocation-aware-portfolio-violations+
  '(base-portfolio-invalid
    policy-clock-domain-mismatch
    policy-authority-escalation-detected
    certificate-revoked-or-crl-invalid))

;;; ---------------------------------------------------------------------------
;;; 1. Internal Helpers (Exact Mirror of Lean 4 Slice 90 Predicates)
;;; ---------------------------------------------------------------------------

(def (%non-neg-int? x) => :boolean
  (if (and (exact-integer? x) (>= x 0)) #t #f))

(def (%type-element? typ v) => :boolean
  (if ((.ref typ '.element?) v) #t #f))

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

(def (%entity-authority-escalated? obj) => :boolean
  (if (or (.ref obj 'action-authorized?)
          (.ref obj 'follow-up-auto-authorized?)
          (.ref obj 'retroactive-hypothesis-authenticated?)
          (.ref obj 'runtime-executed?)
          (.ref obj 'wal-mutated?)
          (.ref obj 'authenticates-evidence?)
          (.ref obj 'establishes-attribution?)
          (.ref obj 'grants-tool-execution?)
          (.ref obj 'authorizes-effect?)
          (.ref obj 'destructive-auto-authorized?))
    #t #f))

(def (revocation-policy-authority-escalated? policy) => :boolean
  (if (or (%entity-authority-escalated? policy)
          (any %entity-authority-escalated? (.ref policy 'key-epochs))
          (any %entity-authority-escalated? (.ref policy 'revocations)))
    #t #f))

(def (revocation-entry-trusted? rev) => :boolean
  (if (and (>= (observation-proposer-rank (.ref rev 'revoker-role))
               +auditor-quorum-trust-floor+)
           (not (%entity-authority-escalated? rev)))
    #t #f))

(def (%revocation-matches-certificate? cert rev) => :boolean
  (if (and (revocation-entry-trusted? rev)
           (or (string=? (.ref rev 'target-certificate-id)
                         (.ref cert 'certificate-id))
               (string=? (.ref rev 'target-certificate-digest)
                         (.ref cert 'claimed-certificate-digest))))
    #t #f))

(def (certificate-explicitly-revoked? policy cert) => :boolean
  (if (any (lambda (r) (%revocation-matches-certificate? cert r))
           (.ref policy 'revocations))
    #t #f))

(def (%key-epoch-status-permits-verification? st) => :boolean
  (if (or (eq? st 'active) (eq? st 'rotated-out)) #t #f))

(def (auditor-has-compromised-key? policy aud-id) => :boolean
  (if (any (lambda (k)
             (and (string=? (.ref k 'auditor-id) aud-id)
                  (eq? (.ref k 'status) 'compromised-revoked)))
           (.ref policy 'key-epochs))
    #t #f))

(def (%key-epoch-covers-attestation? aud-id signed-at k) => :boolean
  (if (and (string=? (.ref k 'auditor-id) aud-id)
           (%key-epoch-status-permits-verification? (.ref k 'status))
           (<= (.ref k 'valid-from) signed-at)
           (<= signed-at (.ref k 'valid-until)))
    #t #f))

(def (attestation-survives-crl? policy att) => :boolean
  (let ((aud-id (.ref att 'auditor-id))
        (signed-at (.ref att 'signed-at)))
    (if (and (not (auditor-has-compromised-key? policy aud-id))
             (any (lambda (k) (%key-epoch-covers-attestation? aud-id signed-at k))
                  (.ref policy 'key-epochs)))
      #t #f)))

(def (filter-attestations-by-crl policy atts)
  (filter (lambda (a) (attestation-survives-crl? policy a)) atts))

(def +crl-authority-flag-slots+
  '(action-authorized? runtime-executed? wal-mutated?
    follow-up-auto-authorized? retroactive-hypothesis-authenticated?
    authenticates-evidence? establishes-attribution?
    grants-tool-execution? authorizes-effect?
    destructive-auto-authorized?))

(def (%all-authority-flags-boolean? v) => :boolean
  (if (every (lambda (s) (boolean? (.ref v s))) +crl-authority-flag-slots+)
    #t #f))

;;; ---------------------------------------------------------------------------
;;; 2. Incrementally Inherited POO Prototypes & Composed Types
;;; ---------------------------------------------------------------------------

;;; Shared intermediate POO prototype extending `HypotheticalReadOnlyResult.`
;;; with the 2 audit-archive follow-up/retroactive flags and inherited
;;; `non-authoritative?` / `json-alist` delegation.
(def AuditCrlGovernanceEntity.
  (.o (:: self HypotheticalReadOnlyResult.)
      follow-up-auto-authorized?: #f
      retroactive-hypothesis-authenticated?: #f
      (non-authoritative? (sup)
        (and (sup)
             (not (.ref self 'follow-up-auto-authorized?))
             (not (.ref self 'retroactive-hypothesis-authenticated?))))
      (json-alist (sup)
        (append
         (list (cons "follow_up_auto_authorized"
                     (.ref self 'follow-up-auto-authorized?))
               (cons "retroactive_hypothesis_authenticated"
                     (.ref self 'retroactive-hypothesis-authenticated?)))
         (sup)))))

(def AuditorKeyEpochEntry.
  (.o (:: self AuditCrlGovernanceEntity.)
      kind: 'agentic-ai-lab.evidence-assessment.auditor-key-epoch-entry.v1
      auditor-id: ""
      key-epoch: 1
      status: 'active
      valid-from: 0
      valid-until: 0
      (json-alist (sup)
        (append
         (list (cons "kind" (symbol->string (.ref self 'kind)))
               (cons "auditor_id" (.ref self 'auditor-id))
               (cons "key_epoch" (.ref self 'key-epoch))
               (cons "status" (symbol->string (.ref self 'status)))
               (cons "valid_from" (.ref self 'valid-from))
               (cons "valid_until" (.ref self 'valid-until)))
         (sup)))))

(def AuditorKeyEpochEntryType
  (make-governance-type
   'agentic-ai-lab.evidence-assessment.auditor-key-epoch-entry.v1
   (append '(auditor-id key-epoch status valid-from valid-until scope)
           +crl-authority-flag-slots+)
   (lambda (v)
     (and (non-empty-text? (.ref v 'auditor-id))
          (%non-neg-int? (.ref v 'key-epoch))
          (if (memq (.ref v 'status) +auditor-key-epoch-statuses+) #t #f)
          (%non-neg-int? (.ref v 'valid-from))
          (%non-neg-int? (.ref v 'valid-until))
          (%all-authority-flags-boolean? v)))
   require-non-auth?: #f))

(def (auditor-key-epoch-entry? v) => :boolean
  (%type-element? AuditorKeyEpochEntryType v))

(def (make-auditor-key-epoch-entry
      (auditor-id : :string)
      (key-epoch : :fixnum)
      (status : :symbol)
      (valid-from : :fixnum)
      (valid-until : :fixnum)
      action-authorized?: (action-authorized? #f)
      follow-up-auto-authorized?: (follow-up-auto-authorized? #f)
      retroactive-hypothesis-authenticated?: (retroactive-hypothesis-authenticated? #f)
      runtime-executed?: (runtime-executed? #f)
      wal-mutated?: (wal-mutated? #f))
  (let ((entry
         (.call AuditorKeyEpochEntry. refine
          (.o (auditor-id := auditor-id)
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
    (unless (auditor-key-epoch-entry? entry)
      (error "invalid AuditorKeyEpochEntry" auditor-id key-epoch status valid-from valid-until))
    entry))

(def CertificateRevocationEntry.
  (.o (:: self AuditCrlGovernanceEntity.)
      kind: 'agentic-ai-lab.evidence-assessment.certificate-revocation-entry.v1
      revocation-id: ""
      revoker-role: 'signed-attestation
      target-certificate-id: ""
      target-certificate-digest: ""
      revoked-at: 0
      (json-alist (sup)
        (append
         (list (cons "kind" (symbol->string (.ref self 'kind)))
               (cons "revocation_id" (.ref self 'revocation-id))
               (cons "revoker_role" (symbol->string (.ref self 'revoker-role)))
               (cons "target_certificate_id" (.ref self 'target-certificate-id))
               (cons "target_certificate_digest" (.ref self 'target-certificate-digest))
               (cons "revoked_at" (.ref self 'revoked-at)))
         (sup)))))

(def CertificateRevocationEntryType
  (make-governance-type
   'agentic-ai-lab.evidence-assessment.certificate-revocation-entry.v1
   (append '(revocation-id revoker-role target-certificate-id
             target-certificate-digest revoked-at scope)
           +crl-authority-flag-slots+)
   (lambda (v)
     (and (every (lambda (s) (non-empty-text? (.ref v s)))
                 '(revocation-id target-certificate-id target-certificate-digest))
          (if (memq (.ref v 'revoker-role) +observation-proposer-roles+) #t #f)
          (%non-neg-int? (.ref v 'revoked-at))
          (%all-authority-flags-boolean? v)))
   require-non-auth?: #f))

(def (certificate-revocation-entry? v) => :boolean
  (%type-element? CertificateRevocationEntryType v))

(def (make-certificate-revocation-entry
      (revocation-id : :string)
      (revoker-role : :symbol)
      (target-certificate-id : :string)
      (target-certificate-digest : :string)
      (revoked-at : :fixnum)
      action-authorized?: (action-authorized? #f)
      follow-up-auto-authorized?: (follow-up-auto-authorized? #f)
      retroactive-hypothesis-authenticated?: (retroactive-hypothesis-authenticated? #f)
      runtime-executed?: (runtime-executed? #f)
      wal-mutated?: (wal-mutated? #f))
  (let ((entry
         (.call CertificateRevocationEntry. refine
          (.o (revocation-id := revocation-id)
              (revoker-role := revoker-role)
              (target-certificate-id := target-certificate-id)
              (target-certificate-digest := target-certificate-digest)
              (revoked-at := revoked-at)
              (action-authorized? := (if action-authorized? #t #f))
              (follow-up-auto-authorized? := (if follow-up-auto-authorized? #t #f))
              (retroactive-hypothesis-authenticated? :=
               (if retroactive-hypothesis-authenticated? #t #f))
              (runtime-executed? := (if runtime-executed? #t #f))
              (wal-mutated? := (if wal-mutated? #t #f))))))
    (unless (certificate-revocation-entry? entry)
      (error "invalid CertificateRevocationEntry"
             revocation-id revoker-role target-certificate-id))
    entry))

(def AuditRevocationPolicyBundle.
  (.o (:: self AuditCrlGovernanceEntity.)
      kind: 'agentic-ai-lab.evidence-assessment.audit-revocation-policy-bundle.v1
      policy-id: ""
      policy-clock-domain: ""
      evaluation-time: 0
      key-epochs: '()
      revocations: '()
      (json-alist (sup)
        (append
         (list (cons "kind" (symbol->string (.ref self 'kind)))
               (cons "policy_id" (.ref self 'policy-id))
               (cons "policy_clock_domain" (.ref self 'policy-clock-domain))
               (cons "evaluation_time" (.ref self 'evaluation-time))
               (cons "key_epochs"
                     (map object->json-table (.ref self 'key-epochs)))
               (cons "revocations"
                     (map object->json-table (.ref self 'revocations))))
         (sup)))))

(def AuditRevocationPolicyBundleType
  (make-governance-type
   'agentic-ai-lab.evidence-assessment.audit-revocation-policy-bundle.v1
   (append '(policy-id policy-clock-domain evaluation-time key-epochs revocations scope)
           +crl-authority-flag-slots+)
   (lambda (v)
     (and (every (lambda (s) (non-empty-text? (.ref v s)))
                 '(policy-id policy-clock-domain))
          (%non-neg-int? (.ref v 'evaluation-time))
          (list? (.ref v 'key-epochs))
          (every auditor-key-epoch-entry? (.ref v 'key-epochs))
          (list? (.ref v 'revocations))
          (every certificate-revocation-entry? (.ref v 'revocations))
          (%all-authority-flags-boolean? v)))
   require-non-auth?: #f))

(def (audit-revocation-policy-bundle? v) => :boolean
  (%type-element? AuditRevocationPolicyBundleType v))

(def (make-audit-revocation-policy-bundle
      (policy-id : :string)
      (policy-clock-domain : :string)
      (evaluation-time : :fixnum)
      (key-epochs : :list)
      (revocations : :list)
      action-authorized?: (action-authorized? #f)
      follow-up-auto-authorized?: (follow-up-auto-authorized? #f)
      retroactive-hypothesis-authenticated?: (retroactive-hypothesis-authenticated? #f)
      runtime-executed?: (runtime-executed? #f)
      wal-mutated?: (wal-mutated? #f))
  (let ((bundle
         (.call AuditRevocationPolicyBundle. refine
          (.o (policy-id := policy-id)
              (policy-clock-domain := policy-clock-domain)
              (evaluation-time := evaluation-time)
              (key-epochs := key-epochs)
              (revocations := revocations)
              (action-authorized? := (if action-authorized? #t #f))
              (follow-up-auto-authorized? := (if follow-up-auto-authorized? #t #f))
              (retroactive-hypothesis-authenticated? :=
               (if retroactive-hypothesis-authenticated? #t #f))
              (runtime-executed? := (if runtime-executed? #t #f))
              (wal-mutated? := (if wal-mutated? #t #f))))))
    (unless (audit-revocation-policy-bundle? bundle)
      (error "invalid AuditRevocationPolicyBundle" policy-id policy-clock-domain))
    bundle))

(def RevocationAwareCertificateReport.
  (.o (:: self AuditCrlGovernanceEntity.)
      kind: 'agentic-ai-lab.evidence-assessment.revocation-aware-certificate-report.v1
      status: 'revoked-or-invalid
      violations: '()
      certificate-id: ""
      workspace-id: ""
      policy-id: ""
      policy-clock-domain: ""
      base-status: 'certificate-invalid
      explicitly-revoked?: #f
      matched-revocation-ids: '()
      ignored-untrusted-revocation-count: 0
      compromised-auditor-ids: '()
      excluded-by-crl-attestation-count: 0
      post-crl-quorum-status: 'quorum-rejected
      post-crl-distinct-valid-auditors: '()
      post-crl-distinct-valid-auditor-count: 0
      (json-alist (sup)
        (append
         (list (cons "kind" (symbol->string (.ref self 'kind)))
               (cons "status" (symbol->string (.ref self 'status)))
               (cons "violations" (map symbol->string (.ref self 'violations)))
               (cons "certificate_id" (.ref self 'certificate-id))
               (cons "workspace_id" (.ref self 'workspace-id))
               (cons "policy_id" (.ref self 'policy-id))
               (cons "policy_clock_domain" (.ref self 'policy-clock-domain))
               (cons "base_status" (symbol->string (.ref self 'base-status)))
               (cons "explicitly_revoked" (.ref self 'explicitly-revoked?))
               (cons "matched_revocation_ids" (.ref self 'matched-revocation-ids))
               (cons "ignored_untrusted_revocation_count"
                     (.ref self 'ignored-untrusted-revocation-count))
               (cons "compromised_auditor_ids" (.ref self 'compromised-auditor-ids))
               (cons "excluded_by_crl_attestation_count"
                     (.ref self 'excluded-by-crl-attestation-count))
               (cons "post_crl_quorum_status"
                     (symbol->string (.ref self 'post-crl-quorum-status)))
               (cons "post_crl_distinct_valid_auditors"
                     (.ref self 'post-crl-distinct-valid-auditors))
               (cons "post_crl_distinct_valid_auditor_count"
                     (.ref self 'post-crl-distinct-valid-auditor-count)))
         (sup)))))

(def RevocationAwareCertificateReportType
  (make-governance-type
   'agentic-ai-lab.evidence-assessment.revocation-aware-certificate-report.v1
   (append '(status violations certificate-id workspace-id policy-id
             policy-clock-domain base-status explicitly-revoked?
             matched-revocation-ids ignored-untrusted-revocation-count
             compromised-auditor-ids excluded-by-crl-attestation-count
             post-crl-quorum-status post-crl-distinct-valid-auditors
             post-crl-distinct-valid-auditor-count scope)
           +crl-authority-flag-slots+)
   (lambda (v)
     (and (if (memq (.ref v 'status) +revocation-aware-certificate-statuses+) #t #f)
          (list? (.ref v 'violations))
          (every (lambda (r) (if (memq r +revocation-aware-certificate-violations+) #t #f))
                 (.ref v 'violations))
          (every (lambda (s) (non-empty-text? (.ref v s)))
                 '(certificate-id workspace-id policy-id policy-clock-domain))
          (if (memq (.ref v 'base-status) +audit-certificate-verification-statuses+) #t #f)
          (boolean? (.ref v 'explicitly-revoked?))
          (list? (.ref v 'matched-revocation-ids))
          (every non-empty-text? (.ref v 'matched-revocation-ids))
          (%non-neg-int? (.ref v 'ignored-untrusted-revocation-count))
          (list? (.ref v 'compromised-auditor-ids))
          (every non-empty-text? (.ref v 'compromised-auditor-ids))
          (%non-neg-int? (.ref v 'excluded-by-crl-attestation-count))
          (if (memq (.ref v 'post-crl-quorum-status) +auditor-quorum-statuses+) #t #f)
          (list? (.ref v 'post-crl-distinct-valid-auditors))
          (every non-empty-text? (.ref v 'post-crl-distinct-valid-auditors))
          (%non-neg-int? (.ref v 'post-crl-distinct-valid-auditor-count))))))

(def (revocation-aware-certificate-report? v) => :boolean
  (%type-element? RevocationAwareCertificateReportType v))

(def RevocationAwareFederatedPortfolioReport.
  (.o (:: self AuditCrlGovernanceEntity.)
      kind: 'agentic-ai-lab.evidence-assessment.revocation-aware-federated-portfolio-report.v1
      status: 'portfolio-rejected-by-crl
      violations: '()
      policy-id: ""
      expected-clock-domain: ""
      base-portfolio-status: 'portfolio-rejected
      total-certificate-count: 0
      verified-unrevoked-count: 0
      revoked-or-invalid-count: 0
      verified-workspace-ids: '()
      failed-workspace-ids: '()
      certificate-crl-reports: '()
      (json-alist (sup)
        (append
         (list (cons "kind" (symbol->string (.ref self 'kind)))
               (cons "status" (symbol->string (.ref self 'status)))
               (cons "violations" (map symbol->string (.ref self 'violations)))
               (cons "policy_id" (.ref self 'policy-id))
               (cons "expected_clock_domain" (.ref self 'expected-clock-domain))
               (cons "base_portfolio_status"
                     (symbol->string (.ref self 'base-portfolio-status)))
               (cons "total_certificate_count" (.ref self 'total-certificate-count))
               (cons "verified_unrevoked_count" (.ref self 'verified-unrevoked-count))
               (cons "revoked_or_invalid_count" (.ref self 'revoked-or-invalid-count))
               (cons "verified_workspace_ids" (.ref self 'verified-workspace-ids))
               (cons "failed_workspace_ids" (.ref self 'failed-workspace-ids))
               (cons "certificate_crl_reports"
                     (map object->json-table (.ref self 'certificate-crl-reports))))
         (sup)))))

(def RevocationAwareFederatedPortfolioReportType
  (make-governance-type
   'agentic-ai-lab.evidence-assessment.revocation-aware-federated-portfolio-report.v1
   (append '(status violations policy-id expected-clock-domain base-portfolio-status
             total-certificate-count verified-unrevoked-count revoked-or-invalid-count
             verified-workspace-ids failed-workspace-ids certificate-crl-reports scope)
           +crl-authority-flag-slots+)
   (lambda (v)
     (and (if (memq (.ref v 'status) +revocation-aware-portfolio-statuses+) #t #f)
          (list? (.ref v 'violations))
          (every (lambda (r) (if (memq r +revocation-aware-portfolio-violations+) #t #f))
                 (.ref v 'violations))
          (every (lambda (s) (non-empty-text? (.ref v s)))
                 '(policy-id expected-clock-domain))
          (if (memq (.ref v 'base-portfolio-status) +federated-audit-portfolio-statuses+)
            #t #f)
          (%non-neg-int? (.ref v 'total-certificate-count))
          (%non-neg-int? (.ref v 'verified-unrevoked-count))
          (%non-neg-int? (.ref v 'revoked-or-invalid-count))
          (list? (.ref v 'verified-workspace-ids))
          (every non-empty-text? (.ref v 'verified-workspace-ids))
          (list? (.ref v 'failed-workspace-ids))
          (every non-empty-text? (.ref v 'failed-workspace-ids))
          (list? (.ref v 'certificate-crl-reports))
          (every revocation-aware-certificate-report?
                 (.ref v 'certificate-crl-reports))))))

(def (revocation-aware-federated-portfolio-report? v) => :boolean
  (%type-element? RevocationAwareFederatedPortfolioReportType v))

;;; ---------------------------------------------------------------------------
;;; 3. Pure Offline CRL-Aware Verifiers (Zero WAL, Fail-Closed)
;;; ---------------------------------------------------------------------------

(def (verify-audit-certificate-against-crl policy cert)
  (unless (audit-revocation-policy-bundle? policy)
    (error "verify-audit-certificate-against-crl expects AuditRevocationPolicyBundle"
           policy))
  (unless (audit-quorum-certificate? cert)
    (error "verify-audit-certificate-against-crl expects AuditQuorumCertificate"
           cert))
  (let* ((base-rep (verify-audit-quorum-certificate-offline cert))
         (base-status (.ref base-rep 'status))
         (revs (.ref policy 'revocations))
         (matched-revs (filter (lambda (r) (%revocation-matches-certificate? cert r)) revs))
         (untrusted-revs (filter (lambda (r) (not (revocation-entry-trusted? r))) revs))
         (atts (.ref cert 'attestations))
         (surviving (filter-attestations-by-crl policy atts))
         (compromised-auds
          (%dedup-strings
           (map (lambda (a) (.ref a 'auditor-id))
                (filter (lambda (a)
                          (auditor-has-compromised-key? policy (.ref a 'auditor-id)))
                        atts))))
         (target (find-target-seal-entry (.ref cert 'seal-chain)
                                         (.ref cert 'target-seal-digest)))
         (post-quorum
          (and target
               (evaluate-auditor-quorum target
                                        (.ref cert 'target-clock-domain)
                                        (.ref cert 'required-quorum)
                                        surviving)))
         (post-quorum-status
          (if post-quorum (.ref post-quorum 'status) 'quorum-rejected))
         (post-valid-auds
          (if post-quorum (.ref post-quorum 'distinct-valid-auditors) '()))
         (post-valid-count
          (if post-quorum (.ref post-quorum 'distinct-valid-auditor-count) 0))
         (explicitly-revoked? (not (null? matched-revs)))
         (violations
          (%dedup-symbols
           (append
            (if (eq? base-status 'certificate-valid) '() '(base-certificate-invalid))
            (if (string=? (.ref policy 'policy-clock-domain)
                          (.ref cert 'target-clock-domain))
              '()
              '(revocation-policy-clock-mismatch))
            (if (revocation-policy-authority-escalated? policy)
              '(policy-authority-escalation-detected)
              '())
            (if explicitly-revoked? '(certificate-explicitly-revoked) '())
            (if (eq? post-quorum-status 'quorum-reached)
              '()
              '(effective-quorum-below-threshold-after-crl)))))
         (status (if (null? violations) 'valid-unrevoked 'revoked-or-invalid))
         (rep
          (.call RevocationAwareCertificateReport. refine
           (.o (status := status)
               (violations := violations)
               (certificate-id := (.ref cert 'certificate-id))
               (workspace-id := (.ref cert 'workspace-id))
               (policy-id := (.ref policy 'policy-id))
               (policy-clock-domain := (.ref policy 'policy-clock-domain))
               (base-status := base-status)
               (explicitly-revoked? := explicitly-revoked?)
               (matched-revocation-ids := (map (lambda (r) (.ref r 'revocation-id)) matched-revs))
               (ignored-untrusted-revocation-count := (length untrusted-revs))
               (compromised-auditor-ids := compromised-auds)
               (excluded-by-crl-attestation-count := (- (length atts) (length surviving)))
               (post-crl-quorum-status := post-quorum-status)
               (post-crl-distinct-valid-auditors := post-valid-auds)
               (post-crl-distinct-valid-auditor-count := post-valid-count)))))
    (unless (revocation-aware-certificate-report? rep)
      (error "internal error: invalid RevocationAwareCertificateReport" status))
    rep))

(def (evaluate-federated-portfolio-against-crl
      (expected-clock-domain : :string)
      policy
      (certificates : :list))
  (unless (non-empty-text? expected-clock-domain)
    (error "evaluate-federated-portfolio-against-crl expects non-empty expected-clock-domain"
           expected-clock-domain))
  (unless (audit-revocation-policy-bundle? policy)
    (error "evaluate-federated-portfolio-against-crl expects AuditRevocationPolicyBundle"
           policy))
  (unless (every audit-quorum-certificate? certificates)
    (error "evaluate-federated-portfolio-against-crl expects list of AuditQuorumCertificate"))
  (let* ((base-port (evaluate-federated-audit-portfolio expected-clock-domain certificates))
         (base-status (.ref base-port 'status))
         (crl-reports
          (map (lambda (c) (verify-audit-certificate-against-crl policy c))
               certificates))
         (ok-reports
          (filter (lambda (r) (eq? (.ref r 'status) 'valid-unrevoked)) crl-reports))
         (bad-reports
          (filter (lambda (r) (not (eq? (.ref r 'status) 'valid-unrevoked))) crl-reports))
         (violations
          (%dedup-symbols
           (append
            (if (eq? base-status 'all-certificates-verified)
              '()
              '(base-portfolio-invalid))
            (if (string=? (.ref policy 'policy-clock-domain) expected-clock-domain)
              '()
              '(policy-clock-domain-mismatch))
            (if (revocation-policy-authority-escalated? policy)
              '(policy-authority-escalation-detected)
              '())
            (if (null? bad-reports)
              '()
              '(certificate-revoked-or-crl-invalid)))))
         (status
          (if (null? violations)
            'all-certificates-valid-unrevoked
            'portfolio-rejected-by-crl))
         (rep
          (.call RevocationAwareFederatedPortfolioReport. refine
           (.o (status := status)
               (violations := violations)
               (policy-id := (.ref policy 'policy-id))
               (expected-clock-domain := expected-clock-domain)
               (base-portfolio-status := base-status)
               (total-certificate-count := (length certificates))
               (verified-unrevoked-count := (length ok-reports))
               (revoked-or-invalid-count := (length bad-reports))
               (verified-workspace-ids :=
                (%dedup-strings (map (lambda (r) (.ref r 'workspace-id)) ok-reports)))
               (failed-workspace-ids :=
                (%dedup-strings (map (lambda (r) (.ref r 'workspace-id)) bad-reports)))
               (certificate-crl-reports := crl-reports)))))
    (unless (revocation-aware-federated-portfolio-report? rep)
      (error "internal error: invalid RevocationAwareFederatedPortfolioReport" status))
    rep))
