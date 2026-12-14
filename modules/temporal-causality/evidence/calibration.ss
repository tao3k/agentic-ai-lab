;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;;
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Declarative ASCENT Dusa Evidence Calibration, Anti-Hallucination Provenance
;;; Audit, Divergence-Preserving Weighted Ranking & Tiered Causal Routing.
;;;
;;; Invariants:
;;;   1. LLM self-claimed pass status is NEVER an input to the ASCENT Dusa
;;;      promotion choice rules; promotion depends solely on verified ground-truth
;;;      evidence edges (`broken-edges` empty AND `taint-clean?`).
;;;   2. Every calibration receipt embeds live ASCENT Dusa provenance
;;;      (`provenance?: #t`) AND a SHA-256 `PooFlowEvidenceUseAudit` over its
;;;      `PooFlowEvidenceLineage`.
;;;   3. Zero `Any` types; every contract is a sealed POO `Type.` predicate.
;;;   4. Pure decision/audit objects (`release-authorized?: #f`, `runtime-executed?: #f`).

(import (only-in :clan/poo/object .o .ref .slot? object?)
        (only-in :clan/poo/type define-type Type. element?)
        (only-in :std/crypto/digest sha256)
        (only-in :std/encoding/hex hex-encode)
        (only-in :std/list/list every)
        (only-in :gerbil-ascent/program/api
                 relational-choice-program
                 relational-choice-solve
                 relational-program-query)
        "types.ss"
        "func.ss")

(export PooFlowEvidenceCalibrationSpec
        PooFlowEvidenceCalibrationReceipt
        PooFlowCausalTierReceipt
        agentic-ai-lab-evidence-calibration-spec?
        agentic-ai-lab-evidence-calibration-receipt?
        agentic-ai-lab-causal-tier-receipt?
        agentic-ai-lab-evidence-calibration-spec
        agentic-ai-lab-evidence-broken-edges
        agentic-ai-lab-evidence-calibrate
        agentic-ai-lab-evidence-rank-candidates
        agentic-ai-lab-solve-causal-tiers)

(def %spec-kind    'poo-flow.temporal-causality.evidence-calibration-spec)
(def %receipt-kind 'poo-flow.temporal-causality.evidence-calibration-receipt)
(def %tier-kind    'poo-flow.temporal-causality.causal-tier-receipt)

(def (%text? x) => :boolean (if (and (string? x) (> (string-length x) 0)) #t #f))
(def (%slots? value names)
  (using (names : :list)
    (if (and (object? value) (every (lambda (name) (.slot? value name)) names)) #t #f)))
(def (%bool->bit b) (using (b : :boolean)
    (if b 1 0)))

(def (%digest datum) => :string
  (string-append
    "sha256:"
    (hex-encode
      (sha256
        (string->utf8
          (call-with-output-string (lambda (port) (write datum port))))))))

(def (%extract-slot0-codes models rel-name)
  (using ((models : :list) (rel-name : :symbol))
    (let loop ((ms models) (acc '()))
    (if (null? ms)
      (reverse acc)
      (let* ((rows (relational-program-query (car ms) rel-name))
             (code (if (pair? rows) (cadr (car rows)) 0)))
        (loop (cdr ms)
              (if (memv code acc) acc (cons code acc))))))))

(def (%spec-shape? value) => :boolean
  (if (and (%slots? value
                    '(kind identity semantic-digest candidate-identity
                           expected-artifact-digest receipt-artifact-digest
                           expected-producer-digest receipt-producer-digest
                           command-receipt-verified? hardware-receipt-verified?
                           specification-verified? bitemporal-cone-clean?
                           taint-clean?))
           (eq? (.ref value 'kind) %spec-kind)
           (every %text?
                  (list (.ref value 'identity)
                        (.ref value 'semantic-digest)
                        (.ref value 'candidate-identity)
                        (.ref value 'expected-artifact-digest)
                        (.ref value 'receipt-artifact-digest)
                        (.ref value 'expected-producer-digest)
                        (.ref value 'receipt-producer-digest)))
           (every boolean?
                  (list (.ref value 'command-receipt-verified?)
                        (.ref value 'hardware-receipt-verified?)
                        (.ref value 'specification-verified?)
                        (.ref value 'bitemporal-cone-clean?)
                        (.ref value 'taint-clean?))))
    #t
    #f))

(define-type (PooFlowEvidenceCalibrationSpec @ Type.)
  .element?: %spec-shape?)

(def (agentic-ai-lab-evidence-calibration-spec? value) => :boolean
  (if (element? PooFlowEvidenceCalibrationSpec value) #t #f))

(def (%receipt-shape? value) => :boolean
  (if (and (%slots? value
                    '(kind identity semantic-digest candidate-identity
                           verdict admissible-verdicts hallucination-caught?
                           broken-edges effective-score dusa-provenance
                           lineage-audit release-authorized? runtime-executed?))
           (eq? (.ref value 'kind) %receipt-kind)
           (every %text?
                  (list (.ref value 'identity)
                        (.ref value 'semantic-digest)
                        (.ref value 'candidate-identity)))
           (memq (.ref value 'verdict) '(promote calibrated-reject decline))
           (list? (.ref value 'admissible-verdicts))
           (every (lambda (v) (memq v '(promote calibrated-reject decline)))
                  (.ref value 'admissible-verdicts))
           (boolean? (.ref value 'hallucination-caught?))
           (list? (.ref value 'broken-edges))
           (every symbol? (.ref value 'broken-edges))
           (exact-integer? (.ref value 'effective-score))
           (>= (.ref value 'effective-score) 0)
           (list? (.ref value 'dusa-provenance))
           (agentic-ai-lab-evidence-use-audit? (.ref value 'lineage-audit))
           (eq? (.ref value 'release-authorized?) #f)
           (eq? (.ref value 'runtime-executed?) #f))
    #t
    #f))

(define-type (PooFlowEvidenceCalibrationReceipt @ Type.)
  .element?: %receipt-shape?)

(def (agentic-ai-lab-evidence-calibration-receipt? value) => :boolean
  (if (element? PooFlowEvidenceCalibrationReceipt value) #t #f))

(def (%tier-receipt-shape? value) => :boolean
  (if (and (%slots? value
                    '(kind identity semantic-digest selected-tier admissible-tiers
                           cone-dirty? dusa-provenance runtime-executed?))
           (eq? (.ref value 'kind) %tier-kind)
           (every %text? (list (.ref value 'identity) (.ref value 'semantic-digest)))
           (memq (.ref value 'selected-tier)
                 '(tier-bypass tier-linear-delta tier-full-cold tier-decline))
           (list? (.ref value 'admissible-tiers))
           (every (lambda (t)
                    (memq t '(tier-bypass tier-linear-delta tier-full-cold tier-decline)))
                  (.ref value 'admissible-tiers))
           (boolean? (.ref value 'cone-dirty?))
           (list? (.ref value 'dusa-provenance))
           (eq? (.ref value 'runtime-executed?) #f))
    #t
    #f))

(define-type (PooFlowCausalTierReceipt @ Type.)
  .element?: %tier-receipt-shape?)

(def (agentic-ai-lab-causal-tier-receipt? value) => :boolean
  (if (element? PooFlowCausalTierReceipt value) #t #f))

(def (agentic-ai-lab-evidence-calibration-spec
      id cid
      exp-art rec-art
      exp-prod rec-prod
      cmd-ok? hw-ok? spec-ok? bt-ok? taint-ok?)
  (unless (and (every %text? (list id cid exp-art rec-art exp-prod rec-prod))
               (every boolean? (list cmd-ok? hw-ok? spec-ok? bt-ok? taint-ok?)))
    (error "invalid evidence calibration spec"))
  (let ((dig
          (%digest (list 'poo-flow.evidence-calibration-spec.v1
                         id cid exp-art rec-art exp-prod rec-prod
                         cmd-ok? hw-ok? spec-ok? bt-ok? taint-ok?))))
    (.o kind: %spec-kind
        identity: id
        semantic-digest: dig
        candidate-identity: cid
        expected-artifact-digest: exp-art
        receipt-artifact-digest: rec-art
        expected-producer-digest: exp-prod
        receipt-producer-digest: rec-prod
        command-receipt-verified?: cmd-ok?
        hardware-receipt-verified?: hw-ok?
        specification-verified?: spec-ok?
        bitemporal-cone-clean?: bt-ok?
        taint-clean?: taint-ok?)))

;;; Exact broken-edge extractor: empty iff all ground-truth evidence edges hold.
(def (agentic-ai-lab-evidence-broken-edges spec)
  (unless (agentic-ai-lab-evidence-calibration-spec? spec)
    (error "broken-edges requires a PooFlowEvidenceCalibrationSpec"))
  (let ((acc '()))
    (unless (.ref spec 'taint-clean?)
      (set! acc (cons 'tainted acc)))
    (unless (.ref spec 'bitemporal-cone-clean?)
      (set! acc (cons 'bitemporal-dirty acc)))
    (unless (.ref spec 'specification-verified?)
      (set! acc (cons 'spec-violated acc)))
    (unless (.ref spec 'hardware-receipt-verified?)
      (set! acc (cons 'hw-unverified acc)))
    (unless (.ref spec 'command-receipt-verified?)
      (set! acc (cons 'cmd-unverified acc)))
    (unless (string=? (.ref spec 'receipt-producer-digest)
                      (.ref spec 'expected-producer-digest))
      (set! acc (cons 'producer-mismatch acc)))
    (unless (string=? (.ref spec 'receipt-artifact-digest)
                      (.ref spec 'expected-artifact-digest))
      (set! acc (cons 'sha-mismatch acc)))
    acc))

(def (%code->verdict code)
  (using (code : :integer)
    (cond
    ((= code 2) 'promote)
    ((= code 1) 'calibrated-reject)
    (else       'decline))))

;;; Calibrate a candidate proposal strictly via ASCENT Dusa closed-set
;;; intersection + SHA-256 `PooFlowEvidenceLineage` audit.
;;; `llm-claimed-pass?` is ONLY used to detect hallucination after Dusa solves
;;; ground-truth admissibility.
(def (agentic-ai-lab-evidence-calibrate id spec llm-claimed-pass? raw-score)
  (unless (and (%text? id)
               (agentic-ai-lab-evidence-calibration-spec? spec)
               (boolean? llm-claimed-pass?)
               (exact-integer? raw-score)
               (>= raw-score 0))
    (error "invalid evidence calibration arguments"))
  (let* ((edges    (agentic-ai-lab-evidence-broken-edges spec))
         (gt-ok?   (null? edges))
         (taint?   (.ref spec 'taint-clean?))
         (row      (list (%bool->bit taint?) (%bool->bit gt-ok?)))
         (prog
          (relational-choice-program
            (relation cgctx (taint-ok gt-ok) (list row))
            (choice verdict (slot code))
            ;; 0=decline, 1=calibrated-reject, 2=promote
            (rule (closed (verdict 0) (0 1 2)))
            (rule (closed (verdict 0) (0))   (cgctx 0 ?_))
            (rule (closed (verdict 0) (0 2)) (cgctx 1 1))
            (rule (closed (verdict 0) (0 1)) (cgctx 1 0))
            (limits 64 64 64)))
         (models   (relational-choice-solve prog state-budget: 32))
         (codes    (%extract-slot0-codes models 'verdict))
         (verdicts (map %code->verdict codes))
         (chosen   (cond
                     ((memq 'promote verdicts)           'promote)
                     ((memq 'calibrated-reject verdicts) 'calibrated-reject)
                     (else                               'decline)))
         (prov     (if (pair? models)
                     (relational-program-query (car models) 'verdict provenance?: #t)
                     '()))
         (halluc?  (and llm-claimed-pass? (not gt-ok?)))
         (eff-sc   (if (eq? chosen 'promote) raw-score 0))
         (cid      (.ref spec 'candidate-identity))
         (ev-id    (string-append "ev:" cid))
         (claim-id (string-append "claim:" cid))
         (ret      (agentic-ai-lab-evidence-retrieval
                     (string-append "ret:" id)
                     (string-append "query:" cid)
                     ev-id
                     (.ref spec 'receipt-artifact-digest)))
         (use      (agentic-ai-lab-evidence-use
                     (string-append "use:" id)
                     ev-id
                     claim-id
                     (.ref spec 'receipt-artifact-digest)
                     (.ref spec 'expected-artifact-digest)))
         (assess-v (if (eq? chosen 'promote) 'supports 'refutes))
         (basis    (if (null? edges)
                     "ground-truth-verified"
                     (string-append "broken-edges:" (number->string (length edges)))))
         (assess   (agentic-ai-lab-evidence-assessment
                     (string-append "assess:" id)
                     use
                     "agentic-ai-lab.temporal-causality"
                     "ascent-dusa-evidence-calibration"
                     assess-v
                     basis))
         (lineage  (agentic-ai-lab-evidence-lineage
                     (string-append "lineage:" id)
                     (list ret)
                     (list use)
                     (list assess)
                     '()))
         (audit    (agentic-ai-lab-evidence-use-audit
                     (string-append "audit:" id)
                     lineage))
         (dig
          (%digest (list 'poo-flow.evidence-calibration-receipt.v1
                         id cid (.ref spec 'semantic-digest)
                         chosen verdicts halluc? edges eff-sc
                         (.ref audit 'semantic-digest)))))
    (.o kind: %receipt-kind
        identity: id
        semantic-digest: dig
        candidate-identity: cid
        verdict: chosen
        admissible-verdicts: verdicts
        hallucination-caught?: halluc?
        broken-edges: edges
        effective-score: eff-sc
        dusa-provenance: prov
        lineage-audit: audit
        release-authorized?: #f
        runtime-executed?: #f)))

;;; Divergence-preserving weighted ranking over calibrated candidate proposals.
;;; Each entry is `(list spec llm-claimed-pass? raw-score)`.
;;; Only candidates whose ASCENT Dusa verdict is `'promote` survive, ordered by
;;; descending `effective-score` with deterministic tie-break on `candidate-identity`.
(def (agentic-ai-lab-evidence-rank-candidates entries)
  (unless (list? entries)
    (error "rank-candidates expects a list of (spec llm-claimed-pass? raw-score) entries"))
  (let* ((promoted
          (let loop ((xs entries) (idx 0) (acc '()))
            (if (null? xs)
              acc
              (let* ((e   (car xs))
                     (sp  (car e))
                     (cl  (cadr e))
                     (sc  (caddr e))
                     (rep (agentic-ai-lab-evidence-calibrate
                            (string-append "rank:" (number->string idx) ":"
                                           (.ref sp 'candidate-identity))
                            sp cl sc)))
                (loop (cdr xs) (+ idx 1)
                      (if (eq? (.ref rep 'verdict) 'promote)
                        (cons rep acc)
                        acc)))))))
    (list-sort
      (lambda (a b)
        (let ((sa (.ref a 'effective-score))
              (sb (.ref b 'effective-score)))
          (if (= sa sb)
            (string<? (.ref a 'candidate-identity) (.ref b 'candidate-identity))
            (> sa sb))))
      promoted)))

(def (%code->tier code)
  (using (code : :integer)
    (cond
    ((= code 1) 'tier-bypass)
    ((= code 2) 'tier-linear-delta)
    ((= code 3) 'tier-full-cold)
    (else       'tier-decline))))

;;; Declarative ASCENT Dusa closed-set solver for 3-tier causal execution bypass
;;; (`tier-bypass` > `tier-linear-delta` > `tier-full-cold` > `tier-decline`).
(def (agentic-ai-lab-solve-causal-tiers
      id policy-authorized? taint-clean? dirty?
      verified-provenance? query-match? producer-match? kv-prefix-clean?)
  (unless (and (%text? id)
               (every boolean?
                      (list policy-authorized? taint-clean? dirty?
                            verified-provenance? query-match? producer-match?
                            kv-prefix-clean?)))
    (error "invalid causal tier solver inputs"))
  (let* ((row (list (%bool->bit policy-authorized?)
                    (%bool->bit taint-clean?)
                    (%bool->bit dirty?)
                    (%bool->bit verified-provenance?)
                    (%bool->bit query-match?)
                    (%bool->bit producer-match?)
                    (%bool->bit kv-prefix-clean?)))
         (prog
          (relational-choice-program
            (relation mctx (auth taint dirty prov qmatch pmatch kvok) (list row))
            (choice tier (slot code))
            (rule (closed (tier 0) (0 1 2 3)))
            (rule (closed (tier 0) (0))     (mctx 0 ?_ ?_ ?_ ?_ ?_ ?_))
            (rule (closed (tier 0) (0))     (mctx ?_ 0 ?_ ?_ ?_ ?_ ?_))
            (rule (closed (tier 0) (0 2 3)) (mctx ?_ ?_ 1 ?_ ?_ ?_ ?_))
            (rule (closed (tier 0) (0 2 3)) (mctx ?_ ?_ ?_ 0 ?_ ?_ ?_))
            (rule (closed (tier 0) (0 2 3)) (mctx ?_ ?_ ?_ ?_ 0 ?_ ?_))
            (rule (closed (tier 0) (0 2 3)) (mctx ?_ ?_ ?_ ?_ ?_ 0 ?_))
            (rule (closed (tier 0) (0 1 3)) (mctx ?_ ?_ ?_ ?_ ?_ ?_ 0))
            (limits 64 64 64)))
         (models (relational-choice-solve prog state-budget: 32))
         (codes  (%extract-slot0-codes models 'tier))
         (tiers  (map %code->tier codes))
         (chosen (cond
                   ((memq 'tier-bypass tiers)       'tier-bypass)
                   ((memq 'tier-linear-delta tiers) 'tier-linear-delta)
                   ((memq 'tier-full-cold tiers)    'tier-full-cold)
                   (else                            'tier-decline)))
         (prov   (if (pair? models)
                   (relational-program-query (car models) 'tier provenance?: #t)
                   '()))
         (dig
          (%digest (list 'poo-flow.causal-tier-receipt.v1
                         id row chosen tiers))))
    (.o kind: %tier-kind
        identity: id
        semantic-digest: dig
        selected-tier: chosen
        admissible-tiers: tiers
        cone-dirty?: dirty?
        dusa-provenance: prov
        runtime-executed?: #f)))
