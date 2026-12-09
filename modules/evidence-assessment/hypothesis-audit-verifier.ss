;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Pure POO Offline Deterministic Cross-Session Audit Archive Verification
;;; & Multi-Archive Chain-of-Custody Compliance Diff
;;; (`modules/evidence-assessment/hypothesis-audit-verifier.ss`, Lean 4 Slice 87).
;;;
;;; Built natively on true Gerbil POO incremental prototype inheritance from
;;; `hypothesis-governance-base.ss` (`HypotheticalReadOnlyResult.`), inheriting
;;; `non-authoritative?`, `json-alist`, `object->json-table`, and `refine`.

(import (only-in :clan/poo/object .o .ref)
        (only-in :std/list/list every)
        "hypothesis-governance-base.ss"
        "hypothesis-handover-envelope.ss"
        "hypothesis-handoff-redemption.ss"
        "hypothesis-audit-archive.ss")

(export +audit-archive-verification-statuses+
        +audit-archive-tamper-reasons+
        +audit-archive-custody-diff-kinds+
        +audit-archive-custody-divergence-reasons+
        ClaimedAuditArchiveSurface.
        ClaimedAuditArchiveSurfaceType
        claimed-audit-archive-surface?
        make-claimed-audit-archive-surface
        project-archive-to-claimed-surface
        AuditArchiveVerificationReport.
        AuditArchiveVerificationReportType
        audit-archive-verification-report?
        AuditArchiveCustodyDiff.
        AuditArchiveCustodyDiffType
        audit-archive-custody-diff?
        verify-investigation-audit-archive
        diff-investigation-audit-archives)

(def +audit-archive-verification-statuses+
  '(verified-authentic tampered-or-drifted))

(def +audit-archive-tamper-reasons+
  '(archive-digest-mismatch
    envelope-digest-mismatch
    ticket-digest-mismatch
    zone1-prefix-drift
    lifecycle-state-mismatch
    verification-status-mismatch
    ledger-count-mismatch
    competing-hypothesis-collapsed
    authority-escalation-detected))

(def +audit-archive-custody-diff-kinds+
  '(identical-replay
    monotone-lifecycle-advance
    regression-reopened
    custody-divergence))

(def +audit-archive-custody-divergence-reasons+
  '(envelope-digest-mismatch
    ticket-digest-mismatch
    zone1-prefix-drift
    redemption-ledger-rollback
    revocation-ledger-rollback
    competing-hypothesis-count-drift
    non-monotone-audit-timestamp
    authority-escalation-detected))

;;; ---------------------------------------------------------------------------
;;; 1. Incrementally Inherited POO Prototypes & Composed Types
;;; ---------------------------------------------------------------------------

;;; Untrusted wire/serialized surface of an `InvestigationAuditArchiveBundle.`.
;;; Intentionally permits arbitrary boolean authority/collapse flags at the type
;;; boundary (`require-non-auth?: #f`) so adversarial tampered payloads can be
;;; represented and fail-closed rejected by `verify-investigation-audit-archive`
;;; and `diff-investigation-audit-archives`.
(def ClaimedAuditArchiveSurface.
  (.o (:: self HypotheticalReadOnlyResult.)
      kind: 'agentic-ai-lab.evidence-assessment.claimed-audit-archive-surface.v1
      archive-digest: ""
      envelope-digest: ""
      verdict-status: 'rejected
      ticket-digest: ""
      approval-time: 0
      expires-at: 0
      audit-time: 0
      lifecycle-state: 'awaiting-redemption
      redemption-status: 'rejected
      redemption-count: 0
      revocation-count: 0
      verification-status: 'awaiting-redemption
      competing-hypothesis-count: 0
      zone1-prefix-digest: ""
      follow-up-auto-authorized?: #f
      retroactive-hypothesis-authenticated?: #f
      (non-authoritative? (sup)
        (and (sup)
             (not (.ref self 'follow-up-auto-authorized?))
             (not (.ref self 'retroactive-hypothesis-authenticated?))))
      (json-alist (sup)
        (append
         (list (cons "kind" (symbol->string (.ref self 'kind)))
               (cons "archive_digest" (.ref self 'archive-digest))
               (cons "envelope_digest" (.ref self 'envelope-digest))
               (cons "verdict_status" (symbol->string (.ref self 'verdict-status)))
               (cons "ticket_digest" (.ref self 'ticket-digest))
               (cons "approval_time" (.ref self 'approval-time))
               (cons "expires_at" (.ref self 'expires-at))
               (cons "audit_time" (.ref self 'audit-time))
               (cons "lifecycle_state" (symbol->string (.ref self 'lifecycle-state)))
               (cons "redemption_status" (symbol->string (.ref self 'redemption-status)))
               (cons "redemption_count" (.ref self 'redemption-count))
               (cons "revocation_count" (.ref self 'revocation-count))
               (cons "verification_status"
                     (symbol->string (.ref self 'verification-status)))
               (cons "competing_hypothesis_count"
                     (.ref self 'competing-hypothesis-count))
               (cons "zone1_prefix_digest" (.ref self 'zone1-prefix-digest))
               (cons "follow_up_auto_authorized"
                     (.ref self 'follow-up-auto-authorized?))
               (cons "retroactive_hypothesis_authenticated"
                     (.ref self 'retroactive-hypothesis-authenticated?)))
         (sup)))))

(def ClaimedAuditArchiveSurfaceType
  (make-governance-type
   'agentic-ai-lab.evidence-assessment.claimed-audit-archive-surface.v1
   '(archive-digest envelope-digest verdict-status ticket-digest
     approval-time expires-at audit-time lifecycle-state redemption-status
     redemption-count revocation-count verification-status
     competing-hypothesis-count zone1-prefix-digest
     favored-path-collapsed? action-authorized? runtime-executed? wal-mutated?
     follow-up-auto-authorized? retroactive-hypothesis-authenticated?
     authenticates-evidence? establishes-attribution? grants-tool-execution?
     authorizes-effect? destructive-auto-authorized? scope)
   (lambda (v)
     (and (every (lambda (s) (non-empty-text? (.ref v s)))
                 '(archive-digest envelope-digest))
          (string? (.ref v 'ticket-digest))
          (string? (.ref v 'zone1-prefix-digest))
          (if (memq (.ref v 'verdict-status) +external-handoff-statuses+) #t #f)
          (if (memq (.ref v 'lifecycle-state) +audit-archive-lifecycle-states+) #t #f)
          (if (memq (.ref v 'redemption-status) +ticket-redemption-statuses+) #t #f)
          (if (memq (.ref v 'verification-status) +post-execution-verification-statuses+)
            #t #f)
          (every (lambda (s)
                   (and (exact-integer? (.ref v s)) (>= (.ref v s) 0)))
                 '(approval-time expires-at audit-time redemption-count
                   revocation-count competing-hypothesis-count))
          (every (lambda (s) (boolean? (.ref v s)))
                 '(favored-path-collapsed? action-authorized? runtime-executed?
                   wal-mutated? follow-up-auto-authorized?
                   retroactive-hypothesis-authenticated?
                   authenticates-evidence? establishes-attribution?
                   grants-tool-execution? authorizes-effect?
                   destructive-auto-authorized?))
          (symbol? (.ref v 'scope))))
   require-non-auth?: #f))

(def (claimed-audit-archive-surface? v) => :boolean
  (if ((.ref ClaimedAuditArchiveSurfaceType '.element?) v) #t #f))

(def (make-claimed-audit-archive-surface
      (archive-digest : :string)
      (envelope-digest : :string)
      verdict-status: (verdict-status 'handoff-ready)
      ticket-digest: (ticket-digest "")
      approval-time: (approval-time 0)
      expires-at: (expires-at 0)
      audit-time: (audit-time 0)
      lifecycle-state: (lifecycle-state 'awaiting-redemption)
      redemption-status: (redemption-status 'rejected)
      redemption-count: (redemption-count 0)
      revocation-count: (revocation-count 0)
      verification-status: (verification-status 'awaiting-redemption)
      competing-hypothesis-count: (competing-hypothesis-count 0)
      zone1-prefix-digest: (zone1-prefix-digest "")
      favored-path-collapsed?: (favored-path-collapsed? #f)
      action-authorized?: (action-authorized? #f)
      follow-up-auto-authorized?: (follow-up-auto-authorized? #f)
      retroactive-hypothesis-authenticated?: (retroactive-hypothesis-authenticated? #f)
      runtime-executed?: (runtime-executed? #f)
      wal-mutated?: (wal-mutated? #f)
      authenticates-evidence?: (authenticates-evidence? #f)
      establishes-attribution?: (establishes-attribution? #f)
      grants-tool-execution?: (grants-tool-execution? #f)
      authorizes-effect?: (authorizes-effect? #f)
      destructive-auto-authorized?: (destructive-auto-authorized? #f)
      scope: (scope 'hypothetical))
  (let ((surface
         (.o (:: @ ClaimedAuditArchiveSurface.)
             (archive-digest := archive-digest)
             (envelope-digest := envelope-digest)
             (verdict-status := verdict-status)
             (ticket-digest := ticket-digest)
             (approval-time := approval-time)
             (expires-at := expires-at)
             (audit-time := audit-time)
             (lifecycle-state := lifecycle-state)
             (redemption-status := redemption-status)
             (redemption-count := redemption-count)
             (revocation-count := revocation-count)
             (verification-status := verification-status)
             (competing-hypothesis-count := competing-hypothesis-count)
             (zone1-prefix-digest := zone1-prefix-digest)
             (favored-path-collapsed? := favored-path-collapsed?)
             (action-authorized? := action-authorized?)
             (follow-up-auto-authorized? := follow-up-auto-authorized?)
             (retroactive-hypothesis-authenticated?
              := retroactive-hypothesis-authenticated?)
             (runtime-executed? := runtime-executed?)
             (wal-mutated? := wal-mutated?)
             (authenticates-evidence? := authenticates-evidence?)
             (establishes-attribution? := establishes-attribution?)
             (grants-tool-execution? := grants-tool-execution?)
             (authorizes-effect? := authorizes-effect?)
             (destructive-auto-authorized? := destructive-auto-authorized?)
             (scope := scope))))
    (unless (claimed-audit-archive-surface? surface)
      (error "invalid claimed audit archive surface" archive-digest envelope-digest))
    surface))

(def (project-archive-to-claimed-surface bundle)
  (unless (investigation-audit-archive-bundle? bundle)
    (error "invalid investigation audit archive bundle"))
  (make-claimed-audit-archive-surface
   (.ref bundle 'archive-digest)
   (.ref bundle 'envelope-digest)
   verdict-status: (.ref bundle 'verdict-status)
   ticket-digest: (.ref bundle 'ticket-digest)
   approval-time: (.ref bundle 'approval-time)
   expires-at: (.ref bundle 'expires-at)
   audit-time: (.ref bundle 'audit-time)
   lifecycle-state: (.ref bundle 'lifecycle-state)
   redemption-status: (.ref bundle 'redemption-status)
   redemption-count: (.ref bundle 'redemption-count)
   revocation-count: (.ref bundle 'revocation-count)
   verification-status: (.ref bundle 'verification-status)
   competing-hypothesis-count: (.ref bundle 'competing-hypothesis-count)
   zone1-prefix-digest: (.ref bundle 'zone1-prefix-digest)
   favored-path-collapsed?: (.ref bundle 'favored-path-collapsed?)
   action-authorized?: (.ref bundle 'action-authorized?)
   follow-up-auto-authorized?: (.ref bundle 'follow-up-auto-authorized?)
   retroactive-hypothesis-authenticated?:
   (.ref bundle 'retroactive-hypothesis-authenticated?)
   runtime-executed?: (.ref bundle 'runtime-executed?)
   wal-mutated?: (.ref bundle 'wal-mutated?)
   authenticates-evidence?: (.ref bundle 'authenticates-evidence?)
   establishes-attribution?: (.ref bundle 'establishes-attribution?)
   grants-tool-execution?: (.ref bundle 'grants-tool-execution?)
   authorizes-effect?: (.ref bundle 'authorizes-effect?)
   destructive-auto-authorized?: (.ref bundle 'destructive-auto-authorized?)
   scope: (.ref bundle 'scope)))

(def (ensure-claimed-audit-archive-surface value)
  (cond
   ((claimed-audit-archive-surface? value) value)
   ((investigation-audit-archive-bundle? value)
    (project-archive-to-claimed-surface value))
   (else
    (error "expected claimed audit archive surface or investigation audit archive bundle"))))

(def AuditArchiveVerificationReport.
  (.o (:: self HypotheticalReadOnlyResult.)
      kind: 'agentic-ai-lab.evidence-assessment.audit-archive-verification-report.v1
      report-digest: ""
      status: 'tampered-or-drifted
      tamper-reasons: '()
      claimed-archive-digest: ""
      recomputed-archive-digest: ""
      envelope-digest: ""
      zone1-zero-drift?: #f
      competing-hypotheses-preserved?: #f
      zero-authority-verified?: #f
      follow-up-auto-authorized?: #f
      retroactive-hypothesis-authenticated?: #f
      (non-authoritative? (sup)
        (and (sup)
             (not (.ref self 'follow-up-auto-authorized?))
             (not (.ref self 'retroactive-hypothesis-authenticated?))))
      (json-alist (sup)
        (append
         (list (cons "kind" (symbol->string (.ref self 'kind)))
               (cons "report_digest" (.ref self 'report-digest))
               (cons "status" (symbol->string (.ref self 'status)))
               (cons "tamper_reasons"
                     (map symbol->string (.ref self 'tamper-reasons)))
               (cons "claimed_archive_digest" (.ref self 'claimed-archive-digest))
               (cons "recomputed_archive_digest"
                     (.ref self 'recomputed-archive-digest))
               (cons "envelope_digest" (.ref self 'envelope-digest))
               (cons "zone1_zero_drift" (.ref self 'zone1-zero-drift?))
               (cons "competing_hypotheses_preserved"
                     (.ref self 'competing-hypotheses-preserved?))
               (cons "zero_authority_verified"
                     (.ref self 'zero-authority-verified?))
               (cons "follow_up_auto_authorized"
                     (.ref self 'follow-up-auto-authorized?))
               (cons "retroactive_hypothesis_authenticated"
                     (.ref self 'retroactive-hypothesis-authenticated?)))
         (sup)))))

(def AuditArchiveVerificationReportType
  (make-governance-type
   'agentic-ai-lab.evidence-assessment.audit-archive-verification-report.v1
   '(report-digest status tamper-reasons claimed-archive-digest
     recomputed-archive-digest envelope-digest zone1-zero-drift?
     competing-hypotheses-preserved? zero-authority-verified?
     follow-up-auto-authorized? retroactive-hypothesis-authenticated?)
   (lambda (v)
     (and (every (lambda (s) (non-empty-text? (.ref v s)))
                 '(report-digest claimed-archive-digest
                   recomputed-archive-digest envelope-digest))
          (if (memq (.ref v 'status) +audit-archive-verification-statuses+) #t #f)
          (list? (.ref v 'tamper-reasons))
          (every (lambda (r) (if (memq r +audit-archive-tamper-reasons+) #t #f))
                 (.ref v 'tamper-reasons))
          (every (lambda (s) (boolean? (.ref v s)))
                 '(zone1-zero-drift? competing-hypotheses-preserved?
                   zero-authority-verified?))))))

(def (audit-archive-verification-report? v) => :boolean
  (if ((.ref AuditArchiveVerificationReportType '.element?) v) #t #f))

(def AuditArchiveCustodyDiff.
  (.o (:: self HypotheticalReadOnlyResult.)
      kind: 'agentic-ai-lab.evidence-assessment.audit-archive-custody-diff.v1
      diff-digest: ""
      diff-kind: 'custody-divergence
      divergence-reasons: '()
      before-archive-digest: ""
      after-archive-digest: ""
      envelope-digest: ""
      before-lifecycle: 'awaiting-redemption
      after-lifecycle: 'awaiting-redemption
      redemption-delta: 0
      revocation-delta: 0
      zone1-zero-drift?: #f
      monotone-ledger-counters?: #f
      follow-up-auto-authorized?: #f
      retroactive-hypothesis-authenticated?: #f
      (non-authoritative? (sup)
        (and (sup)
             (not (.ref self 'follow-up-auto-authorized?))
             (not (.ref self 'retroactive-hypothesis-authenticated?))))
      (json-alist (sup)
        (append
         (list (cons "kind" (symbol->string (.ref self 'kind)))
               (cons "diff_digest" (.ref self 'diff-digest))
               (cons "diff_kind" (symbol->string (.ref self 'diff-kind)))
               (cons "divergence_reasons"
                     (map symbol->string (.ref self 'divergence-reasons)))
               (cons "before_archive_digest" (.ref self 'before-archive-digest))
               (cons "after_archive_digest" (.ref self 'after-archive-digest))
               (cons "envelope_digest" (.ref self 'envelope-digest))
               (cons "before_lifecycle"
                     (symbol->string (.ref self 'before-lifecycle)))
               (cons "after_lifecycle"
                     (symbol->string (.ref self 'after-lifecycle)))
               (cons "redemption_delta" (.ref self 'redemption-delta))
               (cons "revocation_delta" (.ref self 'revocation-delta))
               (cons "zone1_zero_drift" (.ref self 'zone1-zero-drift?))
               (cons "monotone_ledger_counters"
                     (.ref self 'monotone-ledger-counters?))
               (cons "follow_up_auto_authorized"
                     (.ref self 'follow-up-auto-authorized?))
               (cons "retroactive_hypothesis_authenticated"
                     (.ref self 'retroactive-hypothesis-authenticated?)))
         (sup)))))

(def AuditArchiveCustodyDiffType
  (make-governance-type
   'agentic-ai-lab.evidence-assessment.audit-archive-custody-diff.v1
   '(diff-digest diff-kind divergence-reasons before-archive-digest
     after-archive-digest envelope-digest before-lifecycle after-lifecycle
     redemption-delta revocation-delta zone1-zero-drift?
     monotone-ledger-counters? follow-up-auto-authorized?
     retroactive-hypothesis-authenticated?)
   (lambda (v)
     (and (every (lambda (s) (non-empty-text? (.ref v s)))
                 '(diff-digest before-archive-digest after-archive-digest
                   envelope-digest))
          (if (memq (.ref v 'diff-kind) +audit-archive-custody-diff-kinds+) #t #f)
          (list? (.ref v 'divergence-reasons))
          (every (lambda (r)
                   (if (memq r +audit-archive-custody-divergence-reasons+) #t #f))
                 (.ref v 'divergence-reasons))
          (if (memq (.ref v 'before-lifecycle) +audit-archive-lifecycle-states+) #t #f)
          (if (memq (.ref v 'after-lifecycle) +audit-archive-lifecycle-states+) #t #f)
          (exact-integer? (.ref v 'redemption-delta))
          (>= (.ref v 'redemption-delta) 0)
          (exact-integer? (.ref v 'revocation-delta))
          (>= (.ref v 'revocation-delta) 0)
          (boolean? (.ref v 'zone1-zero-drift?))
          (boolean? (.ref v 'monotone-ledger-counters?))))))

(def (audit-archive-custody-diff? v) => :boolean
  (if ((.ref AuditArchiveCustodyDiffType '.element?) v) #t #f))

;;; ---------------------------------------------------------------------------
;;; 2. Offline Audit Archive Integrity & Cold-Replay Verifier (Slice 87 Part 2)
;;; ---------------------------------------------------------------------------

(def (claimed-has-authority-escalation? surface) => :boolean
  (or (.ref surface 'action-authorized?)
      (.ref surface 'follow-up-auto-authorized?)
      (.ref surface 'retroactive-hypothesis-authenticated?)
      (.ref surface 'runtime-executed?)
      (.ref surface 'wal-mutated?)
      (.ref surface 'authenticates-evidence?)
      (.ref surface 'establishes-attribution?)
      (.ref surface 'grants-tool-execution?)
      (.ref surface 'authorizes-effect?)
      (.ref surface 'destructive-auto-authorized?)
      (not (eq? (.ref surface 'scope) 'hypothetical))))

(def (collect-audit-archive-tamper-reasons expected claimed) => :list
  (append
   (if (string=? (.ref claimed 'archive-digest) (.ref expected 'archive-digest))
     '() '(archive-digest-mismatch))
   (if (string=? (.ref claimed 'envelope-digest) (.ref expected 'envelope-digest))
     '() '(envelope-digest-mismatch))
   (if (string=? (.ref claimed 'ticket-digest) (.ref expected 'ticket-digest))
     '() '(ticket-digest-mismatch))
   (if (string=? (.ref claimed 'zone1-prefix-digest)
                 (.ref expected 'zone1-prefix-digest))
     '() '(zone1-prefix-drift))
   (if (eq? (.ref claimed 'lifecycle-state) (.ref expected 'lifecycle-state))
     '() '(lifecycle-state-mismatch))
   (if (eq? (.ref claimed 'verification-status) (.ref expected 'verification-status))
     '() '(verification-status-mismatch))
   (if (and (= (.ref claimed 'redemption-count) (.ref expected 'redemption-count))
            (= (.ref claimed 'revocation-count) (.ref expected 'revocation-count)))
     '() '(ledger-count-mismatch))
   (if (and (= (.ref claimed 'competing-hypothesis-count)
               (.ref expected 'competing-hypothesis-count))
            (not (.ref claimed 'favored-path-collapsed?)))
     '() '(competing-hypothesis-collapsed))
   (if (not (claimed-has-authority-escalation? claimed))
     '() '(authority-escalation-detected))))

(def (verify-investigation-audit-archive expected-bundle claimed-or-bundle)
  (unless (investigation-audit-archive-bundle? expected-bundle)
    (error "invalid expected investigation audit archive bundle"))
  (let* ((claimed (ensure-claimed-audit-archive-surface claimed-or-bundle))
         (reasons (collect-audit-archive-tamper-reasons expected-bundle claimed))
         (status (if (null? reasons) 'verified-authentic 'tampered-or-drifted))
         (z1-zero-drift?
          (string=? (.ref claimed 'zone1-prefix-digest)
                    (.ref expected-bundle 'zone1-prefix-digest)))
         (comp-preserved?
          (and (= (.ref claimed 'competing-hypothesis-count)
                  (.ref expected-bundle 'competing-hypothesis-count))
               (not (.ref claimed 'favored-path-collapsed?))))
         (zero-auth? (not (claimed-has-authority-escalation? claimed)))
         (recomputed-digest (.ref expected-bundle 'archive-digest))
         (claimed-digest (.ref claimed 'archive-digest))
         (env-digest (.ref expected-bundle 'envelope-digest))
         (report-digest
          (canonical-sha256-digest
           (list 'audit-archive-verification-report-v1
                 status reasons claimed-digest recomputed-digest env-digest
                 z1-zero-drift? comp-preserved? zero-auth?))))
    (.o (:: @ AuditArchiveVerificationReport.)
        (report-digest := report-digest)
        (status := status)
        (tamper-reasons := reasons)
        (claimed-archive-digest := claimed-digest)
        (recomputed-archive-digest := recomputed-digest)
        (envelope-digest := env-digest)
        (zone1-zero-drift? := z1-zero-drift?)
        (competing-hypotheses-preserved? := comp-preserved?)
        (zero-authority-verified? := zero-auth?))))

;;; ---------------------------------------------------------------------------
;;; 3. Cross-Session Multi-Archive Custody Diff (Slice 87 Part 3)
;;; ---------------------------------------------------------------------------

(def (collect-custody-divergence-reasons before after) => :list
  (append
   (if (string=? (.ref before 'envelope-digest) (.ref after 'envelope-digest))
     '() '(envelope-digest-mismatch))
   (if (string=? (.ref before 'ticket-digest) (.ref after 'ticket-digest))
     '() '(ticket-digest-mismatch))
   (if (string=? (.ref before 'zone1-prefix-digest)
                 (.ref after 'zone1-prefix-digest))
     '() '(zone1-prefix-drift))
   (if (<= (.ref before 'redemption-count) (.ref after 'redemption-count))
     '() '(redemption-ledger-rollback))
   (if (<= (.ref before 'revocation-count) (.ref after 'revocation-count))
     '() '(revocation-ledger-rollback))
   (if (= (.ref before 'competing-hypothesis-count)
          (.ref after 'competing-hypothesis-count))
     '() '(competing-hypothesis-count-drift))
   (if (<= (.ref before 'audit-time) (.ref after 'audit-time))
     '() '(non-monotone-audit-timestamp))
   (if (and (not (claimed-has-authority-escalation? before))
            (not (claimed-has-authority-escalation? after))
            (not (.ref before 'favored-path-collapsed?))
            (not (.ref after 'favored-path-collapsed?)))
     '() '(authority-escalation-detected))))

(def (diff-investigation-audit-archives before-or-bundle after-or-bundle)
  (let* ((before (ensure-claimed-audit-archive-surface before-or-bundle))
         (after (ensure-claimed-audit-archive-surface after-or-bundle))
         (reasons (collect-custody-divergence-reasons before after))
         (before-digest (.ref before 'archive-digest))
         (after-digest (.ref after 'archive-digest))
         (before-life (.ref before 'lifecycle-state))
         (after-life (.ref after 'lifecycle-state))
         (before-red (.ref before 'redemption-count))
         (after-red (.ref after 'redemption-count))
         (before-rev (.ref before 'revocation-count))
         (after-rev (.ref after 'revocation-count))
         (diff-kind
          (cond
           ((not (null? reasons)) 'custody-divergence)
           ((and (string=? before-digest after-digest)
                 (eq? before-life after-life)
                 (= before-red after-red)
                 (= before-rev after-rev))
            'identical-replay)
           ((eq? after-life 'reopened-for-regression)
            'regression-reopened)
           (else 'monotone-lifecycle-advance)))
         (red-delta (max 0 (- after-red before-red)))
         (rev-delta (max 0 (- after-rev before-rev)))
         (z1-zero-drift?
          (string=? (.ref before 'zone1-prefix-digest)
                    (.ref after 'zone1-prefix-digest)))
         (monotone? (and (<= before-red after-red) (<= before-rev after-rev)))
         (env-digest (.ref before 'envelope-digest))
         (diff-digest
          (canonical-sha256-digest
           (list 'audit-archive-custody-diff-v1
                 diff-kind reasons before-digest after-digest env-digest
                 before-life after-life red-delta rev-delta
                 z1-zero-drift? monotone?))))
    (.o (:: @ AuditArchiveCustodyDiff.)
        (diff-digest := diff-digest)
        (diff-kind := diff-kind)
        (divergence-reasons := reasons)
        (before-archive-digest := before-digest)
        (after-archive-digest := after-digest)
        (envelope-digest := env-digest)
        (before-lifecycle := before-life)
        (after-lifecycle := after-life)
        (redemption-delta := red-delta)
        (revocation-delta := rev-delta)
        (zone1-zero-drift? := z1-zero-drift?)
        (monotone-ledger-counters? := monotone?))))
