;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;;
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Pure bi-temporal (`valid-time x knowledge-time`) causal-cone dirtiness
;;; assessment built strictly on `AgenticAILabTemporalAxes` and
;;; `agentic-ai-lab-temporal-compare`.
;;;
;;; Invariants:
;;;   1. Valid-time (`event-instant`) and knowledge-time (`ingress-instant`)
;;;      are compared independently in their declared clock domains; never
;;;      collapsed or auto-converted.
;;;   2. Any `'incomparable` or `'unknown` comparison fails closed (marks the
;;;      causal cone dirty rather than silently permitting bypass).
;;;   3. Pure observation receipt (`runtime-executed?: #f`).

(import (only-in :clan/poo/object .o .ref .slot? object?)
        (only-in :clan/poo/type define-type Type. element?)
        (only-in :std/crypto/digest sha256)
        (only-in :std/encoding/hex hex-encode)
        (only-in :std/list/list every)
        "types.ss"
        "func.ss")

(export agentic-ai-lab-bitemporal-mutation-kind
        agentic-ai-lab-bitemporal-cone-receipt-kind
        AgenticAILabBitemporalMutation
        AgenticAILabBitemporalConeReceipt
        agentic-ai-lab-bitemporal-mutation?
        agentic-ai-lab-bitemporal-cone-receipt?
        agentic-ai-lab-bitemporal-mutation
        agentic-ai-lab-bitemporal-invalidates-since?
        agentic-ai-lab-bitemporal-cone-assess)

(def agentic-ai-lab-bitemporal-mutation-kind
  'agentic-ai-lab.temporal-causality.bitemporal-mutation)

(def agentic-ai-lab-bitemporal-cone-receipt-kind
  'agentic-ai-lab.temporal-causality.bitemporal-cone-receipt)

(def (%text? x) => :boolean
  (if (and (string? x) (> (string-length x) 0)) #t #f))

(def (%texts? xs) => :boolean
  (if (and (list? xs) (every %text? xs)) #t #f))

(def (%slots? value names)
  (using (names : :list)
    (if (and (object? value) (every (lambda (name) (.slot? value name)) names)) #t #f)))

(def (%digest datum) => :string
  (string-append
    "sha256:"
    (hex-encode
      (sha256
        (string->utf8
          (call-with-output-string (lambda (port) (write datum port))))))))

(def (%observed-bitemporal-axes? axes) => :boolean
  (if (and (agentic-ai-lab-temporal-axes? axes)
           (let ((ev (.ref axes 'event-instant))
                 (ig (.ref axes 'ingress-instant)))
             (and (agentic-ai-lab-temporal-instant? ev)
                  (agentic-ai-lab-temporal-instant? ig)
                  (eq? (.ref ev 'modality) 'observed)
                  (eq? (.ref ig 'modality) 'observed))))
    #t
    #f))

(def (%axes-digest-data axes) => :list
  (let ((ev (.ref axes 'event-instant))
        (ig (.ref axes 'ingress-instant)))
    (list (.ref axes 'identity)
          (and ev (list (.ref ev 'domain-identity) (.ref ev 'coordinate) (.ref ev 'modality)))
          (and ig (list (.ref ig 'domain-identity) (.ref ig 'coordinate) (.ref ig 'modality))))))

(def (%mutation-shape? value) => :boolean
  (if (and (%slots? value '(kind identity semantic-digest subject-identity axes))
           (eq? (.ref value 'kind) agentic-ai-lab-bitemporal-mutation-kind)
           (%text? (.ref value 'identity))
           (%text? (.ref value 'semantic-digest))
           (%text? (.ref value 'subject-identity))
           (%observed-bitemporal-axes? (.ref value 'axes)))
    #t
    #f))

(define-type (AgenticAILabBitemporalMutation @ Type.)
  .element?: %mutation-shape?)

(def (agentic-ai-lab-bitemporal-mutation? value) => :boolean
  (if (element? AgenticAILabBitemporalMutation value) #t #f))

(def (%cone-receipt-shape? value) => :boolean
  (if (and (%slots? value
                    '(kind identity semantic-digest sealed-axes query-axes
                           dependency-subjects invalidating-mutation-ids
                           cone-dirty? incomparable-or-unknown? runtime-executed?))
           (eq? (.ref value 'kind) agentic-ai-lab-bitemporal-cone-receipt-kind)
           (%text? (.ref value 'identity))
           (%text? (.ref value 'semantic-digest))
           (agentic-ai-lab-temporal-axes? (.ref value 'sealed-axes))
           (agentic-ai-lab-temporal-axes? (.ref value 'query-axes))
           (%texts? (.ref value 'dependency-subjects))
           (%texts? (.ref value 'invalidating-mutation-ids))
           (boolean? (.ref value 'cone-dirty?))
           (boolean? (.ref value 'incomparable-or-unknown?))
           (eq? (.ref value 'runtime-executed?) #f))
    #t
    #f))

(define-type (AgenticAILabBitemporalConeReceipt @ Type.)
  .element?: %cone-receipt-shape?)

(def (agentic-ai-lab-bitemporal-cone-receipt? value) => :boolean
  (if (element? AgenticAILabBitemporalConeReceipt value) #t #f))

(def (agentic-ai-lab-bitemporal-mutation id subj ax)
  (unless (and (%text? id)
               (%text? subj)
               (%observed-bitemporal-axes? ax))
    (error "invalid bitemporal mutation: requires observed event and ingress instants"))
  (let ((dig
          (%digest (list 'agentic-ai-lab.bitemporal-mutation.v1
                         id subj (%axes-digest-data ax)))))
    (.o kind: agentic-ai-lab-bitemporal-mutation-kind
        identity: id
        semantic-digest: dig
        subject-identity: subj
        axes: ax)))

;;; Compare a single bi-temporal mutation against `(sealed-axes, query-axes)`.
;;; Returns `(values invalidates? uncertain?)`.
;;; Fails closed (`invalidates?: #t, uncertain?: #t`) if any axis comparison is
;;; `'incomparable` or `'unknown` or missing observed coordinates.
(def (agentic-ai-lab-bitemporal-invalidates-since? sealed-axes query-axes mutation)
  (unless (and (agentic-ai-lab-temporal-axes? sealed-axes)
               (agentic-ai-lab-temporal-axes? query-axes)
               (agentic-ai-lab-bitemporal-mutation? mutation))
    (error "bitemporal invalidation check requires axes and a bitemporal mutation"))
  (let ((s-vt (.ref sealed-axes 'event-instant))
        (s-kt (.ref sealed-axes 'ingress-instant))
        (q-vt (.ref query-axes 'event-instant))
        (q-kt (.ref query-axes 'ingress-instant))
        (e-vt (.ref (.ref mutation 'axes) 'event-instant))
        (e-kt (.ref (.ref mutation 'axes) 'ingress-instant)))
    (if (not (and s-vt s-kt q-vt q-kt e-vt e-kt))
      (values #t #t)
      (let ((c-ev-qv (agentic-ai-lab-temporal-compare e-vt q-vt))
            (c-ek-qk (agentic-ai-lab-temporal-compare e-kt q-kt))
            (c-sv-ev (agentic-ai-lab-temporal-compare s-vt e-vt))
            (c-sk-ek (agentic-ai-lab-temporal-compare s-kt e-kt)))
        (if (or (memq c-ev-qv '(incomparable unknown))
                (memq c-ek-qk '(incomparable unknown))
                (memq c-sv-ev '(incomparable unknown))
                (memq c-sk-ek '(incomparable unknown)))
          (values #t #t)
          (values
            (and (and (memq c-ev-qv '(before equal)) #t)
                 (and (memq c-ek-qk '(before equal)) #t)
                 (or (eq? c-sv-ev 'before)
                     (eq? c-sk-ek 'before)))
            #f))))))

;;; Assess whether any mutation in `mutations` invalidates `dependency-subjects`
;;; between `sealed-axes` and `query-axes` on either valid-time or knowledge-time.
(def (agentic-ai-lab-bitemporal-cone-assess id dependency-subjects s-axes q-axes mutations)
  (unless (and (%text? id)
               (%texts? dependency-subjects)
               (agentic-ai-lab-temporal-axes? s-axes)
               (agentic-ai-lab-temporal-axes? q-axes)
               (list? mutations)
               (every agentic-ai-lab-bitemporal-mutation? mutations))
    (error "invalid bitemporal cone assessment input"))
  (let ((ordered-deps (list-sort string<? dependency-subjects))
        (ordered-muts (list-sort
                        (lambda (a b) (string<? (.ref a 'identity) (.ref b 'identity)))
                        mutations)))
    (let loop ((rest ordered-muts) (hits '()) (uncertain? #f))
      (if (null? rest)
        (let* ((inv-ids (list-sort string<? hits))
               (dirty? (or uncertain? (pair? inv-ids)))
               (dig
                 (%digest (list 'agentic-ai-lab.bitemporal-cone-receipt.v1
                                id ordered-deps
                                (%axes-digest-data s-axes)
                                (%axes-digest-data q-axes)
                                inv-ids dirty? uncertain?))))
          (.o kind: agentic-ai-lab-bitemporal-cone-receipt-kind
              identity: id
              semantic-digest: dig
              sealed-axes: s-axes
              query-axes: q-axes
              dependency-subjects: ordered-deps
              invalidating-mutation-ids: inv-ids
              cone-dirty?: dirty?
              incomparable-or-unknown?: uncertain?
              runtime-executed?: #f))
        (let* ((m (car rest))
               (subj (.ref m 'subject-identity)))
          (if (member subj ordered-deps)
            (let-values (((inv? unc?)
                          (agentic-ai-lab-bitemporal-invalidates-since?
                            s-axes q-axes m)))
              (loop (cdr rest)
                    (if inv? (cons (.ref m 'identity) hits) hits)
                    (or uncertain? unc?)))
            (loop (cdr rest) hits uncertain?)))))))
