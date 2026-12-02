;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Pure Org Discharge Attestation, Headline Clean-Org Classification &
;;; Bitemporal Causal-Cone Verification (`modules/graph-engine/org-context-attestation.ss`).

(import (only-in :clan/poo/object .o .ref .slot? object?)
        (only-in :std/list/list every filter filter-map find delete-duplicates/hash)
        (only-in :std/string/misc string-trim string-contains)
        (only-in :tao3k/agentic-ai-lab/modules/ai-agentic-context/types
                 agentic-ai-lab-ai-agentic-context-trust-role?)
        (only-in :tao3k/agentic-ai-lab/modules/ai-agentic-context/funs-scope
                 agentic-ai-lab-ai-agentic-context-digest)
        (only-in :tao3k/agentic-ai-lab/modules/ai-agentic-context/org-contract/imports
                 normalize-confined-org-path)
        "obligation-graph.ss"
        "org-temporal-gql-context.ss")

(export opt-ref
        split-csv-strings
        org-source-cut?
        parse-trust-role-strict
        infer-trust-role-from-headline
        internal-ledger-headline?
        headline-is-clean-obligation?
        headline-raw-deps
        headline-effective-required-evidence
        attestation-field
        find-external-attestation
        parse-disclosure-floor-strict
        sort-unique-strings
        compute-org-discharge-receipt
        compute-org-imported-discharge-receipt
        parse-optional-trust-role-or-false
        parse-imported-discharge-ledger
        format-imported-discharge-ledger
        extract-entry-imported-attestations
        check-attested-bitemporal-cone
        verify-persisted-headline-discharge)

(def digest agentic-ai-lab-ai-agentic-context-digest)

(def (opt-ref obj (key : :symbol) default)
  (if (and (object? obj) (.slot? obj key))
    (.ref obj key)
    default))

(def (split-csv-strings (text : :string)) => :list
  (if (string-empty? (string-trim text))
    '()
    (filter-map
     (lambda (part)
       (let ((s (string-trim part)))
         (and (not (string-empty? s)) s)))
     (string-split text #\,))))

(def (org-source-cut? v) => :boolean
  (if (and (object? v)
           (.slot? v 'kind)
           (eq? (.ref v 'kind) 'context.org-source.v1)
           (eq? (.ref v 'active?) #t))
    #t #f))

(def (parse-trust-role-strict (raw : :string) (context-id : :string)) => :symbol
  (let ((trimmed (string-trim raw)))
    (if (string-empty? trimmed)
      'observed-fact
      (let ((sym (string->symbol trimmed)))
        (unless (agentic-ai-lab-ai-agentic-context-trust-role? sym)
          (error "Invalid :MIN_TRUST_ROLE: in Org Context" context-id trimmed))
        sym))))

;;; Natural-language Org tag -> trust-tier derivation (`:human:` -> `user-intent`,
;;; `:model:` -> `model-proposal`, `:tool:` or default -> `observed-fact`), while
;;; honoring explicit `:MIN_TRUST_ROLE:` strictly Fail-Closed when declared.
(def (infer-trust-role-from-headline h (pid : :string)) => :symbol
  (let ((explicit (string-trim (opt-ref h 'minTrustRole ""))))
    (if (not (string-empty? explicit))
      (parse-trust-role-strict explicit pid)
      (let ((tags (string-downcase (opt-ref h 'tagsCsv ""))))
        (cond
         ((or (string-contains tags ":human:")
              (string-contains tags ":user:")
              (string-contains tags ":user-intent:"))
          'user-intent)
         ((or (string-contains tags ":model:")
              (string-contains tags ":model-proposal:"))
          'model-proposal)
         (else 'observed-fact))))))

(def (internal-ledger-headline? h) => :boolean
  (equal? (string-trim (opt-ref h 'attestationLedger "")) "imported-gates"))

(def (headline-is-clean-obligation? h) => :boolean
  (let ((todo-type (string-trim (opt-ref h 'todoType "")))
        (pid (string-trim (opt-ref h 'propertyId ""))))
    (if (and (not (internal-ledger-headline? h))
             (not (string-empty? pid))
             (member todo-type '("todo" "done")))
      #t #f)))

(def (headline-raw-deps h) => :list
  (let (res (delete-duplicates/hash
             (append (split-csv-strings (opt-ref h 'dependsOnCsv ""))
                     (split-csv-strings (opt-ref h 'afterCsv "")))))
    (using (res : :list) res)))

(def (headline-effective-required-evidence h (pid : :string)) => :list
  (let* ((explicit (split-csv-strings (opt-ref h 'requiredEvidenceCsv "")))
         (res (if (pair? explicit)
                explicit
                (if (headline-is-clean-obligation? h)
                  (list (string-append "ev:complete:" pid))
                  '()))))
    (using (res : :list) res)))

(def (attestation-field rec (key : :symbol) default)
  (cond
   ((object? rec) (if (.slot? rec key) (.ref rec key) default))
   ((list? rec)
    (let ((pr (assq key rec)))
      (if pr (cdr pr) default)))
   (else default)))

(def (find-external-attestation (external-attestations : :list) (canonical-entry : :string) (pid : :string))
  (find (lambda (rec)
          (and (equal? (attestation-field rec 'entry-path "") canonical-entry)
               (equal? (attestation-field rec 'obligation-id "") pid)))
        external-attestations))

(def (parse-disclosure-floor-strict (raw : :string) (context-id : :string)) => :fixnum
  (let ((trimmed (string-trim raw)))
    (if (string-empty? trimmed)
      2
      (let ((n (string->number trimmed)))
        (unless (disclosure-floor? n)
          (error "Invalid :DISCLOSURE_FLOOR: in Org Context (expected 0..3)" context-id trimmed))
        n))))


(def (sort-unique-strings (xs : :list)) => :list
  (list-sort string<? (delete-duplicates/hash xs)))

;;; Canonical SHA-256 commitment binding an attested durable Org discharge
;;; strictly to the obligation's live contract (`ob-id`, `req-ev`, `min-role`,
;;; `premises`, `ev-ids`, `trust-tier`) — Lean 4 Slice 71 Section 1.
(def (compute-org-discharge-receipt
      (ob-id : :string)
      (req-ev : :list)
      (min-role : :symbol)
      (premises : :list)
      (ev-ids : :list)
      (trust-tier : :symbol)) => :string
  (let (s (digest (list 'org-attested-discharge-receipt.v1
                        ob-id
                        (sort-unique-strings req-ev)
                        min-role
                        (sort-unique-strings premises)
                        (sort-unique-strings ev-ids)
                        trust-tier)))
    (using (s : :string) s)))

;;; Canonical SHA-256 commitment for a consumer-local imported-gate discharge
;;; attestation strictly bound to `(entry-path, ob-id, req-ev, min-role,
;;; premises, ev-ids, trust-tier)` — Lean 4 Slice 72 Section 1.
(def (compute-org-imported-discharge-receipt
      (entry-path : :string)
      (ob-id : :string)
      (req-ev : :list)
      (min-role : :symbol)
      (premises : :list)
      (ev-ids : :list)
      (trust-tier : :symbol)) => :string
  (let* ((norm-entry (normalize-confined-org-path "" entry-path))
         (s (digest (list 'org-imported-discharge-receipt.v1
                          norm-entry
                          ob-id
                          (sort-unique-strings req-ev)
                          min-role
                          (sort-unique-strings premises)
                          (sort-unique-strings ev-ids)
                          trust-tier))))
    (using (s : :string) s)))

(def (parse-optional-trust-role-or-false (raw : :string))
  (let (trimmed (string-trim raw))
    (if (string-empty? trimmed)
      #f
      (let (sym (string->symbol trimmed))
        (and (agentic-ai-lab-ai-agentic-context-trust-role? sym) sym)))))

;;; Parses `:ATTESTED_IMPORTED_DISCHARGES:` (`ob-id|tier|ev1,ev2|receipt;...`)
;;; Fail-Closed into an alist `((ob-id . (tier-sym ev-ids receipt)) ...)`.
(def (parse-imported-discharge-ledger (raw : :string)) => :list
  (if (string-empty? (string-trim raw))
    '()
    (filter-map
     (lambda (rec)
       (let ((trimmed (string-trim rec)))
         (and (not (string-empty? trimmed))
              (let ((parts (string-split trimmed #\|)))
                (and (fx= (length parts) 4)
                     (let* ((oid (string-trim (car parts)))
                            (tier (parse-optional-trust-role-or-false (cadr parts)))
                            (evs (sort-unique-strings (split-csv-strings (caddr parts))))
                            (rcpt (string-trim (cadddr parts))))
                       (and (not (string-empty? oid))
                            (symbol? tier)
                            (pair? evs)
                            (not (string-empty? rcpt))
                            (cons oid (list tier evs rcpt)))))))))
     (string-split raw #\;))))

;;; Canonically encodes an imported-gate attestation alist sorted by `ob-id`.
(def (format-imported-discharge-ledger (entries : :list)) => :string
  (let ((sorted (list-sort (lambda (a b) (string<? (car a) (car b))) entries)))
    (string-join
     (map (lambda (entry)
            (let* ((oid (car entry))
                   (meta (cdr entry))
                   (tier (car meta))
                   (evs (sort-unique-strings (cadr meta)))
                   (rcpt (caddr meta)))
              (string-append oid "|" (symbol->string tier) "|"
                             (string-join evs ",") "|" rcpt)))
          sorted)
     "; ")))

;;; Extracts consumer-local imported-gate attestations ONLY from `canonical-entry`'s
;;; own `:ATTESTATION_LEDGER: imported-gates` headlines (`ob-id -> (tier evs rcpt)`).
(def (extract-entry-imported-attestations (headlines : :list) (canonical-entry : :string))
  (let ((tbl (make-hash-table)))
    (for-each
     (lambda (h)
       (when (and (equal? (.ref h 'sourceId) canonical-entry)
                  (equal? (string-trim (opt-ref h 'attestationLedger "")) "imported-gates"))
         (for-each
          (lambda (pr)
            (hash-put! tbl (car pr) (cdr pr)))
          (parse-imported-discharge-ledger (opt-ref h 'attestedImportedDischarges "")))))
     headlines)
    tbl))

;;; Checks an attested discharge's bitemporal causal cone (`valid-time x knowledge-time`)
;;; via real `agentic-ai-lab-bitemporal-cone-assess` (Lean 4 Slice 73).
;;; Returns `(values clean? cone-receipt-or-#f)`.
(def (check-attested-bitemporal-cone
      (pid : :string)
      (dep-subjects : :list)
      (sealed-vt : :fixnum)
      (sealed-kt : :fixnum)
      (sealed-domain : :string)
      (query-vt :? :fixnum)
      (query-kt :? :fixnum)
      (mutations : :list))
  (if (null? mutations)
    (values #t #f)
    (let* ((qvt (if (fixnum? query-vt)
                  query-vt
                  (foldl (lambda (m acc)
                           (let ((v (.ref (.ref (.ref m 'axes) 'event-instant) 'coordinate)))
                             (if (and (fixnum? v) (fx> v acc)) v acc)))
                         sealed-vt mutations)))
           (qkt (if (fixnum? query-kt)
                  query-kt
                  (foldl (lambda (m acc)
                           (let ((k (.ref (.ref (.ref m 'axes) 'ingress-instant) 'coordinate)))
                             (if (and (fixnum? k) (fx> k acc)) k acc)))
                         sealed-kt mutations)))
           (cone (assess-org-bitemporal-cone
                  (string-append "cone:" pid)
                  (delete-duplicates/hash dep-subjects)
                  sealed-vt sealed-kt qvt qkt mutations
                  sealed-clock-domain: sealed-domain
                  query-clock-domain: +default-org-bitemporal-clock-domain+)))
      (values (and (not (.ref cone 'cone-dirty?))
                   (not (.ref cone 'incomparable-or-unknown?)))
              cone))))

;;; Verifies an Org headline's persisted discharge strictly Fail-Closed (Slices 71–73):
;;;   1. External SQLite WAL Journal attestation (`external-attestations`, ZERO hashes in `.org`)
;;;   2. Entry-local inline `:DISCHARGE_RECEIPT:` fallback (stateless mode)
;;;   3. Consumer-local inline imported-gate ledger fallback (stateless mode)
;;; Every matching attestation is gated by real `assess-org-bitemporal-cone` when
;;; `bitemporal-mutations` are observed (dirty/incomparable cone -> Fail-Closed reopen!).
;;; Returns `(values valid? synthesized-evidence-facts bitemporal-invalidated? cone-receipt cascade-only?)`.
(def (verify-persisted-headline-discharge
      h
      (canonical-entry : :string)
      (imported-attestations :~ hash-table?)
      (external-attestations : :list)
      (pid : :string)
      (req-ev : :list)
      (min-role : :symbol)
      (premises : :list)
      (resolved-deps : :list)
      (allowed-persisted-ids : :t)
      (query-valid-time :? :fixnum := #f)
      (query-knowledge-time :? :fixnum := #f)
      (bitemporal-mutations : :list := '()))
  (let* ((allowed? (or (eq? allowed-persisted-ids #t)
                       (and (list? allowed-persisted-ids)
                            (and (member pid allowed-persisted-ids) #t))))
         (ext-att (and allowed?
                       (find-external-attestation external-attestations canonical-entry pid)))
         (own-subjs (cons pid premises)))
    (cond
     ;; 1. Externalized SQLite WAL Journal Attestation (Clean Org Mode — ZERO hashes in `.org`!)
     ((and ext-att
           (let* ((raw-tier (attestation-field ext-att 'trust-tier #f))
                  (tier-sym (cond ((symbol? raw-tier) raw-tier)
                                  ((string? raw-tier) (parse-optional-trust-role-or-false raw-tier))
                                  (else #f)))
                  (ev-ids (attestation-field ext-att 'evidence-ids '()))
                  (rcpt (attestation-field ext-att 'receipt "")))
             (and (symbol? tier-sym)
                  (>= (evidence-authority-rank tier-sym) (evidence-authority-rank min-role))
                  (pair? req-ev)
                  (list? ev-ids)
                  (every (lambda (e) (and (member e ev-ids) #t)) req-ev)
                  (equal? rcpt
                          (compute-org-imported-discharge-receipt
                           canonical-entry pid req-ev min-role premises ev-ids tier-sym)))))
      (let* ((raw-tier (attestation-field ext-att 'trust-tier 'observed-fact))
             (tier-sym (if (symbol? raw-tier) raw-tier (string->symbol raw-tier)))
             (rcpt (attestation-field ext-att 'receipt ""))
             (svt (let (v (attestation-field ext-att 'sealed-valid-time 0))
                    (if (fixnum? v) v 0)))
             (skt (let (v (attestation-field ext-att 'sealed-knowledge-time 0))
                    (if (fixnum? v) v 0)))
             (sdom (let (d (attestation-field ext-att 'clock-domain +default-org-bitemporal-clock-domain+))
                     (if (string? d) d +default-org-bitemporal-clock-domain+)))
             (extra-deps (let (ds (attestation-field ext-att 'dependency-subjects '()))
                           (if (list? ds) ds '())))
             (dep-subjs (append own-subjs resolved-deps extra-deps)))
        (let-values (((clean? cone-rec)
                      (check-attested-bitemporal-cone
                       pid dep-subjs svt skt sdom
                       query-valid-time query-knowledge-time bitemporal-mutations)))
          (if clean?
            (values #t
                    (map (lambda (eid)
                           (make-evidence-fact
                            eid
                            (list 'journal-attested-org-discharge canonical-entry pid rcpt)
                            origin-tier: tier-sym
                            endorsed?: #t
                            retracted?: #f
                            premise-ids: premises))
                         req-ev)
                    #f
                    cone-rec
                    #f)
            (let-values (((own-clean? _own-cone)
                          (check-attested-bitemporal-cone
                           pid own-subjs svt skt sdom
                           query-valid-time query-knowledge-time bitemporal-mutations)))
              (values #f '() #t cone-rec own-clean?))))))
     (else
      ;; 2. Legacy stateless inline Org receipt / imported-ledger fallback
      (let* ((todo-type (string-trim (opt-ref h 'todoType "")))
             (fstatus (string-trim (opt-ref h 'frontierStatus "")))
             (rcpt (string-trim (opt-ref h 'dischargeReceipt "")))
             (ev-ids (split-csv-strings (opt-ref h 'dischargeEvidenceCsv "")))
             (tier-sym (parse-optional-trust-role-or-false (opt-ref h 'dischargeTrustTier "")))
             (direct-valid?
              (and allowed?
                   (equal? todo-type "done")
                   (equal? fstatus "discharged")
                   (not (string-empty? rcpt))
                   (symbol? tier-sym)
                   (>= (evidence-authority-rank tier-sym) (evidence-authority-rank min-role))
                   (pair? req-ev)
                   (every (lambda (e) (and (member e ev-ids) #t)) req-ev)
                   (equal? rcpt (compute-org-discharge-receipt pid req-ev min-role premises ev-ids tier-sym))))
             (dep-subjs (append own-subjs resolved-deps)))
        (if direct-valid?
          (let-values (((clean? cone-rec)
                        (check-attested-bitemporal-cone
                         pid dep-subjs 0 0 +default-org-bitemporal-clock-domain+
                         query-valid-time query-knowledge-time bitemporal-mutations)))
            (if clean?
              (values #t
                      (map (lambda (eid)
                             (make-evidence-fact
                              eid
                              (list 'persisted-org-discharge pid rcpt)
                              origin-tier: tier-sym
                              endorsed?: #t
                              retracted?: #f
                              premise-ids: premises))
                           req-ev)
                      #f
                      cone-rec
                      #f)
              (let-values (((own-clean? _own-cone)
                            (check-attested-bitemporal-cone
                             pid own-subjs 0 0 +default-org-bitemporal-clock-domain+
                             query-valid-time query-knowledge-time bitemporal-mutations)))
                (values #f '() #t cone-rec own-clean?))))
          (let ((imp-hit (and allowed?
                              (not (equal? (.ref h 'sourceId) canonical-entry))
                              (hash-get imported-attestations pid))))
            (if (and imp-hit
                     (let* ((imp-tier (car imp-hit))
                            (imp-evs (cadr imp-hit))
                            (imp-rcpt (caddr imp-hit)))
                       (and (symbol? imp-tier)
                            (>= (evidence-authority-rank imp-tier) (evidence-authority-rank min-role))
                            (pair? req-ev)
                            (every (lambda (e) (and (member e imp-evs) #t)) req-ev)
                            (equal? imp-rcpt
                                    (compute-org-imported-discharge-receipt
                                     canonical-entry pid req-ev min-role premises imp-evs imp-tier)))))
              (let ((imp-tier (car imp-hit))
                    (imp-rcpt (caddr imp-hit)))
                (let-values (((clean? cone-rec)
                              (check-attested-bitemporal-cone
                               pid dep-subjs 0 0 +default-org-bitemporal-clock-domain+
                               query-valid-time query-knowledge-time bitemporal-mutations)))
                  (if clean?
                    (values #t
                            (map (lambda (eid)
                                   (make-evidence-fact
                                    eid
                                    (list 'persisted-imported-org-discharge canonical-entry pid imp-rcpt)
                                    origin-tier: imp-tier
                                    endorsed?: #t
                                    retracted?: #f
                                    premise-ids: premises))
                                 req-ev)
                            #f
                            cone-rec
                            #f)
                    (let-values (((own-clean? _own-cone)
                                  (check-attested-bitemporal-cone
                                   pid own-subjs 0 0 +default-org-bitemporal-clock-domain+
                                   query-valid-time query-knowledge-time bitemporal-mutations)))
                      (values #f '() #t cone-rec own-clean?)))))
              (values #f '() #f #f #f)))))))))

;;; Pure, Fail-Closed single-source compiler from Org Context -> ObligationGraph.
;;; Supports BOTH full explicit governance Org files AND zero-boilerplate clean
;;; natural-language Org (`* TODO` + `:tool:`/`:human:` tags + `:AFTER:` + native
;;; `SCHEDULED`/`DEADLINE` + externalized SQLite Journal attestations).
