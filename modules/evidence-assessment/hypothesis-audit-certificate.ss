;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Pure POO Portable Cross-Workspace Audit Quorum Certificate Bundle,
;;; Zero-WAL Offline Certificate Verifier & Federated Multi-Workspace Portfolio
;;; Aggregator (`modules/evidence-assessment/hypothesis-audit-certificate.ss`,
;;; Lean 4 Slice 89).
;;;
;;; Built natively on true Gerbil POO incremental prototype inheritance from
;;; `hypothesis-governance-base.ss` (`HypotheticalReadOnlyResult.`), inheriting
;;; `non-authoritative?`, `json-alist`, `object->json-table`, and `refine`.

(import (only-in :clan/poo/object .o .ref)
        (only-in :std/list/list any every filter)
        "hypothesis-governance-base.ss"
        "hypothesis-audit-verifier.ss"
        "hypothesis-audit-seal-quorum.ss")

(export +audit-certificate-verification-statuses+
        +audit-certificate-violation-reasons+
        +federated-audit-portfolio-statuses+
        +federated-portfolio-violations+
        AuditQuorumCertificate.
        AuditQuorumCertificateType
        audit-quorum-certificate?
        compute-audit-quorum-certificate-digest
        make-audit-quorum-certificate
        certificate-authority-escalated?
        find-target-seal-entry
        AuditCertificateVerificationReport.
        AuditCertificateVerificationReportType
        audit-certificate-verification-report?
        export-audit-quorum-certificate
        verify-audit-quorum-certificate-offline
        FederatedAuditPortfolioReport.
        FederatedAuditPortfolioReportType
        federated-audit-portfolio-report?
        evaluate-federated-audit-portfolio)

(def +audit-certificate-verification-statuses+
  '(certificate-valid certificate-invalid))

(def +audit-certificate-violation-reasons+
  '(certificate-digest-mismatch
    empty-seal-chain
    invalid-seal-chain
    target-seal-not-in-chain
    quorum-verdict-mismatch
    quorum-not-reached
    authority-escalation-detected))

(def +federated-audit-portfolio-statuses+
  '(all-certificates-verified portfolio-rejected))

(def +federated-portfolio-violations+
  '(empty-portfolio
    duplicate-workspace-conflict
    certificate-verification-failed
    clock-domain-inconsistent
    authority-escalation-detected))

;;; ---------------------------------------------------------------------------
;;; 1. Internal Helpers (Exact Mirror of Lean 4 Slice 89 Predicates)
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

(def (%surface-authority-escalated? surface) => :boolean
  (if (or (.ref surface 'action-authorized?)
          (.ref surface 'follow-up-auto-authorized?)
          (.ref surface 'retroactive-hypothesis-authenticated?)
          (.ref surface 'runtime-executed?)
          (.ref surface 'wal-mutated?)
          (.ref surface 'authenticates-evidence?)
          (.ref surface 'establishes-attribution?)
          (.ref surface 'grants-tool-execution?)
          (.ref surface 'authorizes-effect?)
          (.ref surface 'destructive-auto-authorized?))
    #t #f))

(def (%seal-entry-authority-escalated? entry) => :boolean
  (if (or (%surface-authority-escalated? (.ref entry 'surface))
          (.ref entry 'action-authorized?)
          (.ref entry 'follow-up-auto-authorized?)
          (.ref entry 'retroactive-hypothesis-authenticated?)
          (.ref entry 'runtime-executed?)
          (.ref entry 'wal-mutated?)
          (.ref entry 'authenticates-evidence?)
          (.ref entry 'establishes-attribution?)
          (.ref entry 'grants-tool-execution?)
          (.ref entry 'authorizes-effect?)
          (.ref entry 'destructive-auto-authorized?))
    #t #f))

(def (certificate-authority-escalated? cert) => :boolean
  (if (or (.ref cert 'action-authorized?)
          (.ref cert 'follow-up-auto-authorized?)
          (.ref cert 'retroactive-hypothesis-authenticated?)
          (.ref cert 'runtime-executed?)
          (.ref cert 'wal-mutated?)
          (.ref cert 'authenticates-evidence?)
          (.ref cert 'establishes-attribution?)
          (.ref cert 'grants-tool-execution?)
          (.ref cert 'authorizes-effect?)
          (.ref cert 'destructive-auto-authorized?)
          (any %seal-entry-authority-escalated? (.ref cert 'seal-chain))
          (any auditor-attestation-authority-escalated? (.ref cert 'attestations)))
    #t #f))

(def (%seal-entry-digest-tuple entry)
  (let ((s (.ref entry 'surface)))
    (list (.ref entry 'seal-id)
          (.ref entry 'seq-index)
          (.ref entry 'prev-seal-digest)
          (.ref entry 'seal-digest)
          (.ref entry 'custody-transition)
          (.ref entry 'sealed-at)
          (.ref s 'archive-digest)
          (.ref s 'envelope-digest)
          (.ref s 'lifecycle-state)
          (.ref s 'redemption-status)
          (.ref s 'redemption-count)
          (.ref s 'revocation-count)
          (.ref s 'verification-status)
          (.ref s 'competing-hypothesis-count)
          (.ref s 'zone1-prefix-digest)
          (.ref s 'favored-path-collapsed?))))

(def (%attestation-digest-tuple att)
  (list (.ref att 'attestation-id)
        (.ref att 'attestation-digest)
        (.ref att 'auditor-id)
        (.ref att 'auditor-role)
        (.ref att 'verified-seal-digest)
        (.ref att 'verified-archive-digest)
        (.ref att 'verified-envelope-digest)
        (.ref att 'clock-domain)
        (.ref att 'signed-at)))

(def (compute-audit-quorum-certificate-digest
      (workspace-id : :string)
      (target-seal-digest : :string)
      (target-clock-domain : :string)
      (required-quorum : :fixnum)
      (seal-chain : :list)
      (attestations : :list)) => :string
  (canonical-sha256-digest
   (list 'audit-quorum-certificate.v1
         workspace-id
         target-seal-digest
         target-clock-domain
         required-quorum
         (map %seal-entry-digest-tuple seal-chain)
         (map %attestation-digest-tuple attestations))))

(def (find-target-seal-entry (seal-chain : :list) (target-seal-digest : :string))
  (let loop ((rest seal-chain))
    (cond
     ((null? rest) #f)
     ((string=? (.ref (car rest) 'seal-digest) target-seal-digest) (car rest))
     (else (loop (cdr rest))))))

(def (%certificates-workspace-conflict? a b) => :boolean
  (if (and (string=? (.ref a 'workspace-id) (.ref b 'workspace-id))
           (or (not (string=? (.ref a 'claimed-certificate-digest)
                              (.ref b 'claimed-certificate-digest)))
               (not (string=? (.ref a 'target-seal-digest)
                              (.ref b 'target-seal-digest)))
               (not (string=? (.ref a 'target-clock-domain)
                              (.ref b 'target-clock-domain)))))
    #t #f))

(def (%has-duplicate-workspace-conflict? certs) => :boolean
  (if (any (lambda (a)
             (any (lambda (b) (%certificates-workspace-conflict? a b)) certs))
           certs)
    #t #f))

;;; ---------------------------------------------------------------------------
;;; 2. Incrementally Inherited POO Prototypes & Composed Types
;;; ---------------------------------------------------------------------------

(def AuditQuorumCertificate.
  (.o (:: self HypotheticalReadOnlyResult.)
      kind: 'agentic-ai-lab.evidence-assessment.audit-quorum-certificate.v1
      certificate-id: ""
      workspace-id: ""
      target-seal-digest: ""
      target-clock-domain: ""
      required-quorum: 1
      seal-chain: '()
      attestations: '()
      claimed-chain-valid?: #f
      claimed-quorum-status: 'quorum-rejected
      claimed-valid-auditor-count: 0
      claimed-certificate-digest: ""
      exported-at: 0
      follow-up-auto-authorized?: #f
      retroactive-hypothesis-authenticated?: #f
      (non-authoritative? (sup)
        (and (sup)
             (not (.ref self 'follow-up-auto-authorized?))
             (not (.ref self 'retroactive-hypothesis-authenticated?))))
      (json-alist (sup)
        (append
         (list (cons "kind" (symbol->string (.ref self 'kind)))
               (cons "certificate_id" (.ref self 'certificate-id))
               (cons "workspace_id" (.ref self 'workspace-id))
               (cons "target_seal_digest" (.ref self 'target-seal-digest))
               (cons "target_clock_domain" (.ref self 'target-clock-domain))
               (cons "required_quorum" (.ref self 'required-quorum))
               (cons "seal_chain"
                     (map object->json-table (.ref self 'seal-chain)))
               (cons "attestations"
                     (map object->json-table (.ref self 'attestations)))
               (cons "claimed_chain_valid" (.ref self 'claimed-chain-valid?))
               (cons "claimed_quorum_status"
                     (symbol->string (.ref self 'claimed-quorum-status)))
               (cons "claimed_valid_auditor_count"
                     (.ref self 'claimed-valid-auditor-count))
               (cons "claimed_certificate_digest"
                     (.ref self 'claimed-certificate-digest))
               (cons "exported_at" (.ref self 'exported-at))
               (cons "follow_up_auto_authorized"
                     (.ref self 'follow-up-auto-authorized?))
               (cons "retroactive_hypothesis_authenticated"
                     (.ref self 'retroactive-hypothesis-authenticated?)))
         (sup)))))

(def AuditQuorumCertificateType
  (make-governance-type
   'agentic-ai-lab.evidence-assessment.audit-quorum-certificate.v1
   '(certificate-id workspace-id target-seal-digest target-clock-domain
     required-quorum seal-chain attestations
     claimed-chain-valid? claimed-quorum-status claimed-valid-auditor-count
     claimed-certificate-digest exported-at
     action-authorized? runtime-executed? wal-mutated?
     follow-up-auto-authorized? retroactive-hypothesis-authenticated?
     authenticates-evidence? establishes-attribution? grants-tool-execution?
     authorizes-effect? destructive-auto-authorized? scope)
   (lambda (v)
     (and (every (lambda (s) (non-empty-text? (.ref v s)))
                 '(certificate-id workspace-id target-seal-digest
                   target-clock-domain claimed-certificate-digest))
          (%non-neg-int? (.ref v 'required-quorum))
          (list? (.ref v 'seal-chain))
          (every audit-archive-seal-entry? (.ref v 'seal-chain))
          (list? (.ref v 'attestations))
          (every independent-auditor-attestation? (.ref v 'attestations))
          (boolean? (.ref v 'claimed-chain-valid?))
          (if (memq (.ref v 'claimed-quorum-status) +auditor-quorum-statuses+) #t #f)
          (%non-neg-int? (.ref v 'claimed-valid-auditor-count))
          (%non-neg-int? (.ref v 'exported-at))
          (every (lambda (s) (boolean? (.ref v s)))
                 '(action-authorized? runtime-executed? wal-mutated?
                   follow-up-auto-authorized? retroactive-hypothesis-authenticated?
                   authenticates-evidence? establishes-attribution?
                   grants-tool-execution? authorizes-effect?
                   destructive-auto-authorized?))))
   require-non-auth?: #f))

(def (audit-quorum-certificate? v) => :boolean
  (%type-element? AuditQuorumCertificateType v))

(def (make-audit-quorum-certificate
      (certificate-id : :string)
      (workspace-id : :string)
      (target-seal-digest : :string)
      (target-clock-domain : :string)
      (required-quorum : :fixnum)
      (seal-chain : :list)
      (attestations : :list)
      (claimed-chain-valid? : :boolean)
      (claimed-quorum-status : :symbol)
      (claimed-valid-auditor-count : :fixnum)
      (exported-at : :fixnum)
      claimed-certificate-digest: (claimed-certificate-digest #f)
      action-authorized?: (action-authorized? #f)
      follow-up-auto-authorized?: (follow-up-auto-authorized? #f)
      retroactive-hypothesis-authenticated?: (retroactive-hypothesis-authenticated? #f)
      runtime-executed?: (runtime-executed? #f)
      wal-mutated?: (wal-mutated? #f))
  (let* ((digest
          (if (and (string? claimed-certificate-digest)
                   (non-empty-text? claimed-certificate-digest))
            claimed-certificate-digest
            (compute-audit-quorum-certificate-digest
             workspace-id target-seal-digest target-clock-domain
             required-quorum seal-chain attestations)))
         (obj
          (.o (:: @ AuditQuorumCertificate.)
              (certificate-id := certificate-id)
              (workspace-id := workspace-id)
              (target-seal-digest := target-seal-digest)
              (target-clock-domain := target-clock-domain)
              (required-quorum := required-quorum)
              (seal-chain := seal-chain)
              (attestations := attestations)
              (claimed-chain-valid? := claimed-chain-valid?)
              (claimed-quorum-status := claimed-quorum-status)
              (claimed-valid-auditor-count := claimed-valid-auditor-count)
              (claimed-certificate-digest := digest)
              (exported-at := exported-at)
              (action-authorized? := action-authorized?)
              (follow-up-auto-authorized? := follow-up-auto-authorized?)
              (retroactive-hypothesis-authenticated? := retroactive-hypothesis-authenticated?)
              (runtime-executed? := runtime-executed?)
              (wal-mutated? := wal-mutated?))))
    (unless (audit-quorum-certificate? obj)
      (error "invalid audit quorum certificate" certificate-id workspace-id))
    obj))

(def AuditCertificateVerificationReport.
  (.o (:: self HypotheticalReadOnlyResult.)
      kind: 'agentic-ai-lab.evidence-assessment.audit-certificate-verification-report.v1
      status: 'certificate-invalid
      violations: '()
      certificate-id: ""
      workspace-id: ""
      target-seal-digest: ""
      target-clock-domain: ""
      recomputed-chain-valid?: #f
      recomputed-quorum-status: 'quorum-rejected
      recomputed-distinct-valid-auditors: '()
      recomputed-distinct-valid-auditor-count: 0
      recomputed-certificate-digest: ""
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
               (cons "violations" (map symbol->string (.ref self 'violations)))
               (cons "certificate_id" (.ref self 'certificate-id))
               (cons "workspace_id" (.ref self 'workspace-id))
               (cons "target_seal_digest" (.ref self 'target-seal-digest))
               (cons "target_clock_domain" (.ref self 'target-clock-domain))
               (cons "recomputed_chain_valid" (.ref self 'recomputed-chain-valid?))
               (cons "recomputed_quorum_status"
                     (symbol->string (.ref self 'recomputed-quorum-status)))
               (cons "recomputed_distinct_valid_auditors"
                     (.ref self 'recomputed-distinct-valid-auditors))
               (cons "recomputed_distinct_valid_auditor_count"
                     (.ref self 'recomputed-distinct-valid-auditor-count))
               (cons "recomputed_certificate_digest"
                     (.ref self 'recomputed-certificate-digest))
               (cons "follow_up_auto_authorized"
                     (.ref self 'follow-up-auto-authorized?))
               (cons "retroactive_hypothesis_authenticated"
                     (.ref self 'retroactive-hypothesis-authenticated?)))
         (sup)))))

(def AuditCertificateVerificationReportType
  (make-governance-type
   'agentic-ai-lab.evidence-assessment.audit-certificate-verification-report.v1
   '(status violations certificate-id workspace-id target-seal-digest
     target-clock-domain recomputed-chain-valid? recomputed-quorum-status
     recomputed-distinct-valid-auditors recomputed-distinct-valid-auditor-count
     recomputed-certificate-digest
     follow-up-auto-authorized? retroactive-hypothesis-authenticated?)
   (lambda (v)
     (and (if (memq (.ref v 'status) +audit-certificate-verification-statuses+) #t #f)
          (list? (.ref v 'violations))
          (every (lambda (r)
                   (if (memq r +audit-certificate-violation-reasons+) #t #f))
                 (.ref v 'violations))
          (every (lambda (s) (non-empty-text? (.ref v s)))
                 '(certificate-id workspace-id target-seal-digest
                   target-clock-domain recomputed-certificate-digest))
          (boolean? (.ref v 'recomputed-chain-valid?))
          (if (memq (.ref v 'recomputed-quorum-status) +auditor-quorum-statuses+) #t #f)
          (list? (.ref v 'recomputed-distinct-valid-auditors))
          (every non-empty-text? (.ref v 'recomputed-distinct-valid-auditors))
          (%non-neg-int? (.ref v 'recomputed-distinct-valid-auditor-count))
          (= (.ref v 'recomputed-distinct-valid-auditor-count)
             (length (.ref v 'recomputed-distinct-valid-auditors)))
          (not (.ref v 'follow-up-auto-authorized?))
          (not (.ref v 'retroactive-hypothesis-authenticated?))))))

(def (audit-certificate-verification-report? v) => :boolean
  (%type-element? AuditCertificateVerificationReportType v))

(def FederatedAuditPortfolioReport.
  (.o (:: self HypotheticalReadOnlyResult.)
      kind: 'agentic-ai-lab.evidence-assessment.federated-audit-portfolio-report.v1
      status: 'portfolio-rejected
      violations: '()
      expected-clock-domain: ""
      certificate-count: 0
      verified-certificate-count: 0
      failed-certificate-count: 0
      distinct-workspace-ids: '()
      certificate-reports: '()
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
               (cons "violations" (map symbol->string (.ref self 'violations)))
               (cons "expected_clock_domain" (.ref self 'expected-clock-domain))
               (cons "certificate_count" (.ref self 'certificate-count))
               (cons "verified_certificate_count"
                     (.ref self 'verified-certificate-count))
               (cons "failed_certificate_count"
                     (.ref self 'failed-certificate-count))
               (cons "distinct_workspace_ids"
                     (.ref self 'distinct-workspace-ids))
               (cons "certificate_reports"
                     (map object->json-table (.ref self 'certificate-reports)))
               (cons "follow_up_auto_authorized"
                     (.ref self 'follow-up-auto-authorized?))
               (cons "retroactive_hypothesis_authenticated"
                     (.ref self 'retroactive-hypothesis-authenticated?)))
         (sup)))))

(def FederatedAuditPortfolioReportType
  (make-governance-type
   'agentic-ai-lab.evidence-assessment.federated-audit-portfolio-report.v1
   '(status violations expected-clock-domain certificate-count
     verified-certificate-count failed-certificate-count
     distinct-workspace-ids certificate-reports
     follow-up-auto-authorized? retroactive-hypothesis-authenticated?)
   (lambda (v)
     (and (if (memq (.ref v 'status) +federated-audit-portfolio-statuses+) #t #f)
          (list? (.ref v 'violations))
          (every (lambda (r)
                   (if (memq r +federated-portfolio-violations+) #t #f))
                 (.ref v 'violations))
          (non-empty-text? (.ref v 'expected-clock-domain))
          (%non-neg-int? (.ref v 'certificate-count))
          (%non-neg-int? (.ref v 'verified-certificate-count))
          (%non-neg-int? (.ref v 'failed-certificate-count))
          (= (.ref v 'certificate-count)
             (+ (.ref v 'verified-certificate-count)
                (.ref v 'failed-certificate-count)))
          (list? (.ref v 'distinct-workspace-ids))
          (every non-empty-text? (.ref v 'distinct-workspace-ids))
          (list? (.ref v 'certificate-reports))
          (every audit-certificate-verification-report? (.ref v 'certificate-reports))
          (= (.ref v 'certificate-count) (length (.ref v 'certificate-reports)))
          (not (.ref v 'follow-up-auto-authorized?))
          (not (.ref v 'retroactive-hypothesis-authenticated?))))))

(def (federated-audit-portfolio-report? v) => :boolean
  (%type-element? FederatedAuditPortfolioReportType v))

;;; ---------------------------------------------------------------------------
;;; 3. Pure Certificate Export, Zero-WAL Offline Verifier & Federated Aggregator
;;; ---------------------------------------------------------------------------

(def (export-audit-quorum-certificate
      (certificate-id : :string)
      (workspace-id : :string)
      (target-seal-digest : :string)
      (target-clock-domain : :string)
      (required-quorum : :fixnum)
      (seal-chain : :list)
      (attestations : :list)
      (exported-at : :fixnum))
  (unless (every audit-archive-seal-entry? seal-chain)
    (error "invalid audit archive seal chain"))
  (unless (every independent-auditor-attestation? attestations)
    (error "invalid independent auditor attestations"))
  (let* ((chain-ver (verify-audit-seal-chain seal-chain))
         (chain-ok? (and (not (null? seal-chain)) (.ref chain-ver 'valid?)))
         (target (find-target-seal-entry seal-chain target-seal-digest))
         (quorum (if target
                   (evaluate-auditor-quorum target target-clock-domain
                                            required-quorum attestations)
                   #f))
         (claimed-status (if quorum (.ref quorum 'status) 'quorum-rejected))
         (claimed-count (if quorum (.ref quorum 'distinct-valid-auditor-count) 0)))
    (make-audit-quorum-certificate
     certificate-id
     workspace-id
     target-seal-digest
     target-clock-domain
     required-quorum
     seal-chain
     attestations
     chain-ok?
     claimed-status
     claimed-count
     exported-at)))

(def (verify-audit-quorum-certificate-offline cert)
  (unless (audit-quorum-certificate? cert)
    (error "invalid audit quorum certificate" cert))
  (let* ((workspace-id (.ref cert 'workspace-id))
         (target-seal-digest (.ref cert 'target-seal-digest))
         (target-clock-domain (.ref cert 'target-clock-domain))
         (required-quorum (.ref cert 'required-quorum))
         (seal-chain (.ref cert 'seal-chain))
         (attestations (.ref cert 'attestations))
         (recomputed-digest
          (compute-audit-quorum-certificate-digest
           workspace-id target-seal-digest target-clock-domain
           required-quorum seal-chain attestations))
         (chain-ver (verify-audit-seal-chain seal-chain))
         (chain-valid? (.ref chain-ver 'valid?))
         (non-empty-chain? (not (null? seal-chain)))
         (effective-chain-valid? (and non-empty-chain? chain-valid?))
         (target (find-target-seal-entry seal-chain target-seal-digest))
         (quorum (if target
                   (evaluate-auditor-quorum target target-clock-domain
                                            required-quorum attestations)
                   #f))
         (recomputed-q-status (if quorum (.ref quorum 'status) 'quorum-rejected))
         (recomputed-auditors
          (if quorum (.ref quorum 'distinct-valid-auditors) '()))
         (recomputed-count
          (if quorum (.ref quorum 'distinct-valid-auditor-count) 0))
         (violations
          (%dedup-symbols
           (append
            (if (string=? (.ref cert 'claimed-certificate-digest) recomputed-digest)
              '() '(certificate-digest-mismatch))
            (if non-empty-chain? '() '(empty-seal-chain))
            (if chain-valid? '() '(invalid-seal-chain))
            (if target
              (append
               (if (and (eq? (.ref cert 'claimed-chain-valid?) effective-chain-valid?)
                        (eq? (.ref cert 'claimed-quorum-status) recomputed-q-status)
                        (= (.ref cert 'claimed-valid-auditor-count) recomputed-count))
                 '() '(quorum-verdict-mismatch))
               (if (eq? recomputed-q-status 'quorum-reached)
                 '() '(quorum-not-reached)))
              '(target-seal-not-in-chain))
            (if (certificate-authority-escalated? cert)
              '(authority-escalation-detected) '()))))
         (status (if (null? violations) 'certificate-valid 'certificate-invalid))
         (report
          (.o (:: @ AuditCertificateVerificationReport.)
              (status := status)
              (violations := violations)
              (certificate-id := (.ref cert 'certificate-id))
              (workspace-id := workspace-id)
              (target-seal-digest := target-seal-digest)
              (target-clock-domain := target-clock-domain)
              (recomputed-chain-valid? := effective-chain-valid?)
              (recomputed-quorum-status := recomputed-q-status)
              (recomputed-distinct-valid-auditors := recomputed-auditors)
              (recomputed-distinct-valid-auditor-count := recomputed-count)
              (recomputed-certificate-digest := recomputed-digest))))
    (unless (audit-certificate-verification-report? report)
      (error "internal error: invalid audit certificate verification report"))
    report))

(def (evaluate-federated-audit-portfolio
      (expected-clock-domain : :string)
      (certificates : :list))
  (unless (non-empty-text? expected-clock-domain)
    (error "expected-clock-domain must be non-empty" expected-clock-domain))
  (unless (every audit-quorum-certificate? certificates)
    (error "invalid audit quorum certificate list"))
  (let* ((reports (map verify-audit-quorum-certificate-offline certificates))
         (verified-reports
          (filter (lambda (r) (eq? (.ref r 'status) 'certificate-valid)) reports))
         (verified-count (length verified-reports))
         (failed-count (- (length reports) verified-count))
         (distinct-ws
          (%dedup-strings (map (lambda (c) (.ref c 'workspace-id)) certificates)))
         (violations
          (%dedup-symbols
           (append
            (if (null? certificates) '(empty-portfolio) '())
            (if (%has-duplicate-workspace-conflict? certificates)
              '(duplicate-workspace-conflict) '())
            (if (every (lambda (r) (eq? (.ref r 'status) 'certificate-valid)) reports)
              '() '(certificate-verification-failed))
            (if (every (lambda (c)
                         (string=? (.ref c 'target-clock-domain) expected-clock-domain))
                       certificates)
              '() '(clock-domain-inconsistent))
            (if (any certificate-authority-escalated? certificates)
              '(authority-escalation-detected) '()))))
         (status (if (null? violations)
                   'all-certificates-verified
                   'portfolio-rejected))
         (report
          (.o (:: @ FederatedAuditPortfolioReport.)
              (status := status)
              (violations := violations)
              (expected-clock-domain := expected-clock-domain)
              (certificate-count := (length certificates))
              (verified-certificate-count := verified-count)
              (failed-certificate-count := failed-count)
              (distinct-workspace-ids := distinct-ws)
              (certificate-reports := reports))))
    (unless (federated-audit-portfolio-report? report)
      (error "internal error: invalid federated audit portfolio report"))
    report))
