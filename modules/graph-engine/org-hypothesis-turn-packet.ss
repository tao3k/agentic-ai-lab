;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Pure POO Two-Zone KV-Prefix-Stable Hypothesis & Read-Discriminator Turn Packet
;;; (`modules/graph-engine/org-hypothesis-turn-packet.ss`, Lean 4 Slice 79 / Stage 20).
;;;
;;; Boundary & Core Invariants (AGENTS.md Core Invariant #7 + Slice 79):
;;;   1. 100% pure Scheme / POO — ZERO SQLite, ZERO disk I/O, ZERO eval, ZERO
;;;      silent exception swallowing. Composes a solved `OrgContextSession.`
;;;      (via `org-context-session->turn-packet`) with a Stage 19
;;;      `JournalProjectedHypothesisResult.`.
;;;   2. Zone-1 KV-Prefix Zero-Drift Invariance: `zone1-prefix-text` and
;;;      `zone1-prefix-digest` are copied bit-for-bit verbatim from the base
;;;      `OrgContextSession.` turn packet with zero dependence on WAL bitemporal
;;;      mutations, reopened evidence lineages, `L3` escalations, drill-downs, or
;;;      discriminator rankings.
;;;   3. Selective Zone-2 `L3` Escalation & Closed-Subgraph Isolation:
;;;      - Any hypothesis with stale lineage refs (or explicit drill-down)
;;;        escalates deterministically to `'L3` (`omitted-at-l1?: #f`) and
;;;        surfaces its stale lineage evidence refs, contradictions, and open
;;;        questions.
;;;      - Contested hypotheses without stale lineage surface at `'L2`.
;;;      - Clean surviving hypotheses stay compact at `'L1` (`omitted-at-l1?: #t`)
;;;        with an exact lossless omission receipt for caller drill-down.
;;;   4. Competing-Hypothesis Preservation, Heuristic Invariance & Zero Authority:
;;;      Every competing hypothesis is preserved 1-to-1 (never collapsed to a
;;;      single favored path), disclosure & ranking are strictly invariant to
;;;      `missing-claim-count` and `model-fit-score`, and all authority flags
;;;      are unconditionally `#f`.

(import (only-in :clan/poo/object .def .o .ref .slot? object?)
        (only-in :clan/poo/type Type. define-type)
        (only-in :std/crypto/digest sha256)
        (only-in :std/encoding/hex hex-encode)
        (only-in :std/list/list delete-duplicates/hash every filter)
        (only-in :std/string/misc string-join)
        (only-in :tao3k/agentic-ai-lab/modules/evidence-assessment/hypothesis-journal-projection
                 journal-projected-hypothesis-result?)
        "org-context-session.ss")

(export Zone2HypothesisCard.
        Zone2HypothesisCardType
        zone2-hypothesis-card?
        Zone2HypothesisOmissionEntry.
        Zone2HypothesisOmissionEntryType
        zone2-hypothesis-omission-entry?
        TwoZoneHypothesisTurnPacket.
        TwoZoneHypothesisTurnPacketType
        two-zone-hypothesis-turn-packet?
        build-two-zone-hypothesis-turn-packet)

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

(def (%utf8-bytes (s : :string)) => :fixnum
  (u8vector-length (string->utf8 s)))

(def (%join-csv (xs : :list)) => :string
  (if (null? xs) "none" (string-join xs ",")))

(def (%disclosure-level? v) => :boolean
  (if (memq v '(L1 L2 L3)) #t #f))

;;; ---------------------------------------------------------------------------
;;; POO Prototypes & Runtime Type Contracts
;;; ---------------------------------------------------------------------------

(.def Zone2HypothesisCard.
  kind: 'agentic-ai-lab.graph-engine.zone2-hypothesis-card.v1
  hypothesis-id: ""
  claim: ""
  status: 'surviving
  disclosure-level: 'L1
  escalation-reason: 'clean-surviving
  stale-lineage-refs: '()
  supporting-evidence-ids: '()
  surfaced-contradiction-ids: '()
  surfaced-strong-witnesses: '()
  surfaced-open-questions: '()
  support-count: 0
  contradiction-count: 0
  open-question-count: 0
  omitted-at-l1?: #t
  evidence-authenticated?: #f
  attribution-established?: #f
  tool-execution-granted?: #f
  action-authorized?: #f)

(define-type (Zone2HypothesisCardType @ Type.)
  .element?: (lambda (value)
               (and (%slots? value '(kind hypothesis-id claim status disclosure-level
                                     escalation-reason stale-lineage-refs
                                     supporting-evidence-ids surfaced-contradiction-ids
                                     surfaced-strong-witnesses surfaced-open-questions
                                     support-count contradiction-count open-question-count
                                     omitted-at-l1? evidence-authenticated?
                                     attribution-established? tool-execution-granted?
                                     action-authorized?))
                    (eq? (.ref value 'kind)
                         'agentic-ai-lab.graph-engine.zone2-hypothesis-card.v1)
                    (%text? (.ref value 'hypothesis-id))
                    (%disclosure-level? (.ref value 'disclosure-level))
                    (boolean? (.ref value 'omitted-at-l1?))
                    (not (.ref value 'evidence-authenticated?))
                    (not (.ref value 'attribution-established?))
                    (not (.ref value 'tool-execution-granted?))
                    (not (.ref value 'action-authorized?)))))

(def (zone2-hypothesis-card? value) => :boolean
  (if ((.ref Zone2HypothesisCardType '.element?) value) #t #f))

(.def Zone2HypothesisOmissionEntry.
  kind: 'agentic-ai-lab.graph-engine.zone2-hypothesis-omission-entry.v1
  hypothesis-id: ""
  disclosure-level: 'L1
  reason: 'clean-surviving-l1
  support-count: 0
  open-question-count: 0
  drillable?: #t)

(define-type (Zone2HypothesisOmissionEntryType @ Type.)
  .element?: (lambda (value)
               (and (%slots? value '(kind hypothesis-id disclosure-level reason
                                     support-count open-question-count drillable?))
                    (eq? (.ref value 'kind)
                         'agentic-ai-lab.graph-engine.zone2-hypothesis-omission-entry.v1)
                    (%text? (.ref value 'hypothesis-id))
                    (eq? (.ref value 'disclosure-level) 'L1)
                    (eq? (.ref value 'drillable?) #t))))

(def (zone2-hypothesis-omission-entry? value) => :boolean
  (if ((.ref Zone2HypothesisOmissionEntryType '.element?) value) #t #f))

(.def TwoZoneHypothesisTurnPacket.
  kind: 'agentic-ai-lab.graph-engine.two-zone-hypothesis-turn-packet.v1
  entry-path: ""
  cut: 1
  generation: 1
  frontier-mode: 'active-frontier
  ledger-mode: "inline"
  zone1-prefix-text: ""
  zone1-prefix-digest: ""
  base-zone2-frontier-text: ""
  zone2-hypothesis-text: ""
  zone2-frontier-text: ""
  zone2-hypothesis-digest: ""
  hypothesis-cards: '()
  escalated-l3-hypothesis-ids: '()
  contested-l2-hypothesis-ids: '()
  folded-l1-hypothesis-ids: '()
  hypothesis-omission-receipt: '()
  read-discriminators: '()
  reopened-evidence-ids: '()
  invalidating-mutation-ids: '()
  cone-uncertain-evidence-ids: '()
  journal-mutation-count: 0
  query-valid-time: 0
  query-knowledge-time: 0
  query-clock-domain: ""
  full-unfiltered-hypothesis-bytes: 0
  zone2-hypothesis-bytes: 0
  hypothesis-compression-ratio-pct: 0
  base-turn-packet: #f
  journal-hypothesis-result: #f
  favored-path-collapsed?: #f
  missing-claim-likelihood-inferred?: #f
  destructive-ranked?: #f
  evidence-authenticated?: #f
  attribution-established?: #f
  tool-execution-granted?: #f
  action-authorized?: #f
  runtime-executed?: #f)

(define-type (TwoZoneHypothesisTurnPacketType @ Type.)
  .element?: (lambda (value)
               (and (%slots? value '(kind entry-path cut generation frontier-mode ledger-mode
                                     zone1-prefix-text zone1-prefix-digest
                                     base-zone2-frontier-text zone2-hypothesis-text
                                     zone2-frontier-text zone2-hypothesis-digest
                                     hypothesis-cards escalated-l3-hypothesis-ids
                                     contested-l2-hypothesis-ids folded-l1-hypothesis-ids
                                     hypothesis-omission-receipt read-discriminators
                                     reopened-evidence-ids invalidating-mutation-ids
                                     cone-uncertain-evidence-ids journal-mutation-count
                                     query-valid-time query-knowledge-time query-clock-domain
                                     full-unfiltered-hypothesis-bytes zone2-hypothesis-bytes
                                     hypothesis-compression-ratio-pct
                                     base-turn-packet journal-hypothesis-result
                                     favored-path-collapsed? missing-claim-likelihood-inferred?
                                     destructive-ranked? evidence-authenticated?
                                     attribution-established? tool-execution-granted?
                                     action-authorized? runtime-executed?))
                    (eq? (.ref value 'kind)
                         'agentic-ai-lab.graph-engine.two-zone-hypothesis-turn-packet.v1)
                    (string? (.ref value 'zone1-prefix-text))
                    (string? (.ref value 'zone1-prefix-digest))
                    (list? (.ref value 'hypothesis-cards))
                    (every zone2-hypothesis-card? (.ref value 'hypothesis-cards))
                    (list? (.ref value 'hypothesis-omission-receipt))
                    (every zone2-hypothesis-omission-entry? (.ref value 'hypothesis-omission-receipt))
                    (not (.ref value 'favored-path-collapsed?))
                    (not (.ref value 'missing-claim-likelihood-inferred?))
                    (not (.ref value 'destructive-ranked?))
                    (not (.ref value 'evidence-authenticated?))
                    (not (.ref value 'attribution-established?))
                    (not (.ref value 'tool-execution-granted?))
                    (not (.ref value 'action-authorized?))
                    (not (.ref value 'runtime-executed?)))))

(def (two-zone-hypothesis-turn-packet? value) => :boolean
  (if ((.ref TwoZoneHypothesisTurnPacketType '.element?) value) #t #f))

;;; ---------------------------------------------------------------------------
;;; Selective Zone-2 Projection & Deterministic Progressive Rendering
;;; ---------------------------------------------------------------------------

(def (%project-hypothesis-card hv (drill-ids : :list))
  (let* ((hid (.ref hv 'hypothesis-id))
         (claim (.ref hv 'claim))
         (status (.ref hv 'status))
         (sup-ids (.ref hv 'supporting-evidence-ids))
         (contra-ids (.ref hv 'contradicting-evidence-ids))
         (witnesses (.ref hv 'strong-contradiction-witnesses))
         (stale-refs (.ref hv 'stale-lineage-refs))
         (open-qs (.ref hv 'open-questions))
         (has-stale? (pair? stale-refs))
         (drilled? (if (member hid drill-ids) #t #f))
         (has-contra? (pair? contra-ids))
         (lvl (cond
               ((or has-stale? drilled?) 'L3)
               (has-contra? 'L2)
               (else 'L1)))
         (reason (cond
                  ((and has-stale? drilled?) 'wal-lineage-invalidation-and-drill-down)
                  (has-stale? 'wal-lineage-invalidation)
                  (drilled? 'explicit-drill-down)
                  (has-contra? 'contested-contradictions)
                  (else 'clean-surviving))))
    (case lvl
      ((L1)
       (.o (:: @ Zone2HypothesisCard.)
           (hypothesis-id := hid)
           (claim := "")
           (status := status)
           (disclosure-level := 'L1)
           (escalation-reason := reason)
           (stale-lineage-refs := '())
           (supporting-evidence-ids := '())
           (surfaced-contradiction-ids := '())
           (surfaced-strong-witnesses := '())
           (surfaced-open-questions := '())
           (support-count := (length sup-ids))
           (contradiction-count := 0)
           (open-question-count := (length open-qs))
           (omitted-at-l1? := #t)))
      ((L2)
       (.o (:: @ Zone2HypothesisCard.)
           (hypothesis-id := hid)
           (claim := claim)
           (status := status)
           (disclosure-level := 'L2)
           (escalation-reason := reason)
           (stale-lineage-refs := '())
           (supporting-evidence-ids := '())
           (surfaced-contradiction-ids := contra-ids)
           (surfaced-strong-witnesses := witnesses)
           (surfaced-open-questions := open-qs)
           (support-count := (length sup-ids))
           (contradiction-count := (length contra-ids))
           (open-question-count := (length open-qs))
           (omitted-at-l1? := #f)))
      (else
       (.o (:: @ Zone2HypothesisCard.)
           (hypothesis-id := hid)
           (claim := claim)
           (status := status)
           (disclosure-level := 'L3)
           (escalation-reason := reason)
           (stale-lineage-refs := stale-refs)
           (supporting-evidence-ids := sup-ids)
           (surfaced-contradiction-ids := contra-ids)
           (surfaced-strong-witnesses := witnesses)
           (surfaced-open-questions := open-qs)
           (support-count := (length sup-ids))
           (contradiction-count := (length contra-ids))
           (open-question-count := (length open-qs))
           (omitted-at-l1? := #f))))))

(def (%render-card-line card) => :string
  (let ((hid (.ref card 'hypothesis-id))
        (lvl (.ref card 'disclosure-level))
        (status (symbol->string (.ref card 'status))))
    (case lvl
      ((L1)
       (string-append
        "  - [L1] " hid
        " status=" status
        " supports=" (number->string (.ref card 'support-count))
        " (folded; drillable via omission receipt)"))
      ((L2)
       (string-append
        "  - [L2] " hid
        " status=" status
        " claim=" (.ref card 'claim)
        " contradictions=[" (%join-csv (.ref card 'surfaced-contradiction-ids)) "]"
        " strong_witnesses=[" (%join-csv (.ref card 'surfaced-strong-witnesses)) "]"
        " open_questions=[" (%join-csv (.ref card 'surfaced-open-questions)) "]"))
      (else
       (string-append
        "  - [L3:" (symbol->string (.ref card 'escalation-reason)) "] " hid
        " status=" status
        " claim=" (.ref card 'claim)
        " stale_lineage=[" (%join-csv (.ref card 'stale-lineage-refs)) "]"
        " supporting=[" (%join-csv (.ref card 'supporting-evidence-ids)) "]"
        " contradictions=[" (%join-csv (.ref card 'surfaced-contradiction-ids)) "]"
        " strong_witnesses=[" (%join-csv (.ref card 'surfaced-strong-witnesses)) "]"
        " open_questions=[" (%join-csv (.ref card 'surfaced-open-questions)) "]")))))

(def (%render-full-unfiltered-hv-line hv) => :string
  (string-append
   "  - [FULL] " (.ref hv 'hypothesis-id)
   " status=" (symbol->string (.ref hv 'status))
   " claim=" (.ref hv 'claim)
   " stale_lineage=[" (%join-csv (.ref hv 'stale-lineage-refs)) "]"
   " supporting=[" (%join-csv (.ref hv 'supporting-evidence-ids)) "]"
   " contradictions=[" (%join-csv (.ref hv 'contradicting-evidence-ids)) "]"
   " strong_witnesses=[" (%join-csv (.ref hv 'strong-contradiction-witnesses)) "]"
   " open_questions=[" (%join-csv (.ref hv 'open-questions)) "]"))

(def (%render-discriminator-line disc) => :string
  (string-append
   "  - [READ-DISCRIMINATOR] " (.ref disc 'branch-id)
   " cost=" (number->string (.ref disc 'observation-cost))
   " pairs=" (number->string (.ref disc 'discriminating-pair-count))
   " question=" (.ref disc 'question)))

(def (%render-unfiltered-branch-line bv) => :string
  (string-append
   "  - [BRANCH:" (symbol->string (.ref bv 'branch-kind)) "] " (.ref bv 'branch-id)
   " proposer=" (.ref bv 'proposer)
   " pairs=[" (%join-csv (.ref bv 'discriminating-pairs)) "]"
   " stale=[" (%join-csv (.ref bv 'stale-lineage-refs)) "]"
   " unsafe=[" (%join-csv (.ref bv 'unsafe-surviving-hypotheses)) "]"
   " question=" (.ref bv 'question)))

(def (%render-zone2-hypothesis-block jres (cards : :list) (discs : :list)) => :string
  (let* ((header
          (list
           "# ZONE-2 COMPETING HYPOTHESES & READ-ONLY DISCRIMINATORS (NON-AUTHORITATIVE)"
           (string-append
            "journal_query: vt=" (number->string (.ref jres 'query-valid-time))
            " kt=" (number->string (.ref jres 'query-knowledge-time))
            " clock=" (.ref jres 'query-clock-domain)
            " wal_mutations=" (number->string (.ref jres 'journal-mutation-count))
            " reopened=[" (%join-csv (.ref jres 'reopened-evidence-ids)) "]"
            " invalidating_mutations=[" (%join-csv (.ref jres 'invalidating-mutation-ids)) "]")
           "hypotheses:"))
         (card-lines (if (null? cards) (list "  - (none)") (map %render-card-line cards)))
         (disc-header (list "read_discriminators:"))
         (disc-lines (if (null? discs)
                       (list "  - (none eligible)")
                       (map %render-discriminator-line discs))))
    (string-join (append header card-lines disc-header disc-lines) "\n")))

(def (%render-full-unfiltered-hypothesis-block jres) => :string
  (let* ((mat (.ref jres 'matrix-result))
         (hvs (.ref mat 'hypotheses))
         (bvs (.ref mat 'branch-verdicts))
         (header
          (list
           "# ZONE-2 COMPETING HYPOTHESES & READ-ONLY DISCRIMINATORS (NON-AUTHORITATIVE)"
           (string-append
            "journal_query: vt=" (number->string (.ref jres 'query-valid-time))
            " kt=" (number->string (.ref jres 'query-knowledge-time))
            " clock=" (.ref jres 'query-clock-domain)
            " wal_mutations=" (number->string (.ref jres 'journal-mutation-count))
            " reopened=[" (%join-csv (.ref jres 'reopened-evidence-ids)) "]"
            " invalidating_mutations=[" (%join-csv (.ref jres 'invalidating-mutation-ids)) "]")
           "hypotheses:"))
         (hv-lines (if (null? hvs) (list "  - (none)") (map %render-full-unfiltered-hv-line hvs)))
         (bv-header (list "all_branches:"))
         (bv-lines (if (null? bvs) (list "  - (none)") (map %render-unfiltered-branch-line bvs))))
    (string-join (append header hv-lines bv-header bv-lines) "\n")))

;;; Composes a solved `OrgContextSession.` (Zone-1 frozen topology prefix) with a
;;; `JournalProjectedHypothesisResult.` (Zone-2 selective L1/L2/L3 hypothesis
;;; cards + lossless omission receipt + clean ranked read-only discriminators).
(def (build-two-zone-hypothesis-turn-packet
      (session :~ org-context-session?)
      (journal-result :~ journal-projected-hypothesis-result?)
      drill-down-hypothesis-ids: (drill-down-hypothesis-ids '()))
  (unless (and (list? drill-down-hypothesis-ids)
               (every %text? drill-down-hypothesis-ids))
    (error "build-two-zone-hypothesis-turn-packet: drill-down-hypothesis-ids must be a list of non-empty strings"
           drill-down-hypothesis-ids))
  (let* ((drill-ids (%sorted-unique-strings drill-down-hypothesis-ids))
         (base-pkt (org-context-session->turn-packet session))
         (zone1-txt (.ref base-pkt 'zone1-prefix-text))
         (zone1-dig (.ref base-pkt 'zone1-prefix-digest))
         (base-zone2 (.ref base-pkt 'zone2-frontier-text))
         (mat (.ref journal-result 'matrix-result))
         (hvs (.ref mat 'hypotheses))
         (cards (map (lambda (hv) (%project-hypothesis-card hv drill-ids)) hvs))
         (l3-ids (map (lambda (c) (.ref c 'hypothesis-id))
                      (filter (lambda (c) (eq? (.ref c 'disclosure-level) 'L3)) cards)))
         (l2-ids (map (lambda (c) (.ref c 'hypothesis-id))
                      (filter (lambda (c) (eq? (.ref c 'disclosure-level) 'L2)) cards)))
         (l1-ids (map (lambda (c) (.ref c 'hypothesis-id))
                      (filter (lambda (c) (eq? (.ref c 'disclosure-level) 'L1)) cards)))
         (omissions
          (map (lambda (c)
                 (.o (:: @ Zone2HypothesisOmissionEntry.)
                     (hypothesis-id := (.ref c 'hypothesis-id))
                     (disclosure-level := 'L1)
                     (reason := 'clean-surviving-l1)
                     (support-count := (.ref c 'support-count))
                     (open-question-count := (.ref c 'open-question-count))
                     (drillable? := #t)))
               (filter (lambda (c) (.ref c 'omitted-at-l1?)) cards)))
         (discs (.ref journal-result 'read-discriminators))
         (zone2-hyp-txt (%render-zone2-hypothesis-block journal-result cards discs))
         (full-unfiltered-txt (%render-full-unfiltered-hypothesis-block journal-result))
         (full-bytes (%utf8-bytes full-unfiltered-txt))
         (actual-bytes (%utf8-bytes zone2-hyp-txt))
         (saved-bytes (max 0 (fx- full-bytes actual-bytes)))
         (ratio-pct (if (fx> full-bytes 0)
                      (quotient (* 100 saved-bytes) full-bytes)
                      0))
         (combined-zone2
          (if (string-empty? base-zone2)
            zone2-hyp-txt
            (string-append base-zone2 "\n" zone2-hyp-txt)))
         (z2-digest
          (%digest
           (list 'two-zone-hypothesis-turn-packet.v1
                 (.ref journal-result 'query-valid-time)
                 (.ref journal-result 'query-knowledge-time)
                 (.ref journal-result 'query-clock-domain)
                 (.ref journal-result 'reopened-evidence-ids)
                 (.ref journal-result 'invalidating-mutation-ids)
                 (.ref journal-result 'cone-uncertain-evidence-ids)
                 (map (lambda (c)
                        (list (.ref c 'hypothesis-id)
                              (.ref c 'disclosure-level)
                              (.ref c 'escalation-reason)
                              (.ref c 'status)
                              (.ref c 'stale-lineage-refs)
                              (.ref c 'surfaced-contradiction-ids)
                              (.ref c 'surfaced-strong-witnesses)
                              (.ref c 'surfaced-open-questions)
                              (.ref c 'omitted-at-l1?)))
                      cards)
                 (map (lambda (d)
                        (list (.ref d 'branch-id)
                              (.ref d 'observation-cost)
                              (.ref d 'discriminating-pairs)))
                      discs)))))
    (.o (:: @ TwoZoneHypothesisTurnPacket.)
        (entry-path := (.ref base-pkt 'entry-path))
        (cut := (.ref base-pkt 'cut))
        (generation := (.ref base-pkt 'generation))
        (frontier-mode := (.ref base-pkt 'frontier-mode))
        (ledger-mode := (.ref base-pkt 'ledger-mode))
        (zone1-prefix-text := zone1-txt)
        (zone1-prefix-digest := zone1-dig)
        (base-zone2-frontier-text := base-zone2)
        (zone2-hypothesis-text := zone2-hyp-txt)
        (zone2-frontier-text := combined-zone2)
        (zone2-hypothesis-digest := z2-digest)
        (hypothesis-cards := cards)
        (escalated-l3-hypothesis-ids := l3-ids)
        (contested-l2-hypothesis-ids := l2-ids)
        (folded-l1-hypothesis-ids := l1-ids)
        (hypothesis-omission-receipt := omissions)
        (read-discriminators := discs)
        (reopened-evidence-ids := (.ref journal-result 'reopened-evidence-ids))
        (invalidating-mutation-ids := (.ref journal-result 'invalidating-mutation-ids))
        (cone-uncertain-evidence-ids := (.ref journal-result 'cone-uncertain-evidence-ids))
        (journal-mutation-count := (.ref journal-result 'journal-mutation-count))
        (query-valid-time := (.ref journal-result 'query-valid-time))
        (query-knowledge-time := (.ref journal-result 'query-knowledge-time))
        (query-clock-domain := (.ref journal-result 'query-clock-domain))
        (full-unfiltered-hypothesis-bytes := full-bytes)
        (zone2-hypothesis-bytes := actual-bytes)
        (hypothesis-compression-ratio-pct := ratio-pct)
        (base-turn-packet := base-pkt)
        (journal-hypothesis-result := journal-result))))
