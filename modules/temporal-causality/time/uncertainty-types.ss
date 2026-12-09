;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;;
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; An observation bounds one coordinate; its receipt and attestation names
;;; are declarations, not authentication of an external clock.
(import (only-in :clan/poo/object .ref .slot? object?)
        (only-in :clan/poo/type define-type Type. element?)
        (only-in :std/list/list every)
        (only-in :tao3k/agentic-ai-lab/modules/temporal-causality/time/types
                 agentic-ai-lab-temporal-instant?))

(export agentic-ai-lab-temporal-bounded-observation-kind
        agentic-ai-lab-temporal-duration-assessment-kind
        AgenticAILabTemporalBoundedObservation AgenticAILabTemporalDurationAssessment
        agentic-ai-lab-temporal-bounded-observation?
        agentic-ai-lab-temporal-duration-assessment?)

(def agentic-ai-lab-temporal-bounded-observation-kind
  'agentic-ai-lab.temporal-causality.bounded-time-observation)
(def agentic-ai-lab-temporal-duration-assessment-kind
  'agentic-ai-lab.temporal-causality.duration-assessment)

(def (text? value) => :boolean
  (if (and (string? value) (> (string-length value) 0)) #t #f))

(def (observed? value) => :boolean
  (if (and (agentic-ai-lab-temporal-instant? value)
           (eq? (.ref value 'modality) 'observed))
    #t
    #f))

(def (observation-shape? value) => :boolean
  (if (and (object? value)
           (every (lambda (name) (.slot? value name))
                  '(kind identity semantic-digest clock-role source-identity
                         earliest latest precision acquisition-instant
                         receipt-identity attestation-identity attempt-identity
                         schema-identity))
           (eq? (.ref value 'kind) agentic-ai-lab-temporal-bounded-observation-kind)
           (every text? (list (.ref value 'identity)
                              (.ref value 'semantic-digest)
                              (.ref value 'source-identity)
                              (.ref value 'receipt-identity)
                              (.ref value 'attempt-identity)
                              (.ref value 'schema-identity)))
           (or (not (.ref value 'attestation-identity))
               (text? (.ref value 'attestation-identity)))
           (symbol? (.ref value 'clock-role))
           (observed? (.ref value 'earliest))
           (observed? (.ref value 'latest))
           (observed? (.ref value 'acquisition-instant))
           (equal? (.ref (.ref value 'earliest) 'domain-identity)
                   (.ref (.ref value 'latest) 'domain-identity))
           (<= (.ref (.ref value 'earliest) 'coordinate)
               (.ref (.ref value 'latest) 'coordinate))
           (exact-integer? (.ref value 'precision))
           (>= (.ref value 'precision) 0))
    #t
    #f))

(define-type (AgenticAILabTemporalBoundedObservation @ Type.)
  .element?: observation-shape?)
(def (agentic-ai-lab-temporal-bounded-observation? value) => :boolean
  (if (element? AgenticAILabTemporalBoundedObservation value) #t #f))

(def (duration-shape? value) => :boolean
  (if (and (object? value)
           (every (lambda (name) (.slot? value name))
                  '(kind identity semantic-digest status start-observation-digest
                         end-observation-digest domain-identity minimum maximum))
           (eq? (.ref value 'kind) agentic-ai-lab-temporal-duration-assessment-kind)
           (every text? (list (.ref value 'identity)
                              (.ref value 'semantic-digest)
                              (.ref value 'start-observation-digest)
                              (.ref value 'end-observation-digest)))
           (memq (.ref value 'status)
                 '(bounded unknown incomparable unsupported-clock reversed))
           (or (not (.ref value 'domain-identity))
               (text? (.ref value 'domain-identity)))
           (if (eq? (.ref value 'status) 'bounded)
             (and (text? (.ref value 'domain-identity))
                  (exact-integer? (.ref value 'minimum))
                  (>= (.ref value 'minimum) 0)
                  (exact-integer? (.ref value 'maximum))
                  (>= (.ref value 'maximum) (.ref value 'minimum)))
             (and (not (.ref value 'minimum))
                  (not (.ref value 'maximum)))))
    #t
    #f))

(define-type (AgenticAILabTemporalDurationAssessment @ Type.)
  .element?: duration-shape?)
(def (agentic-ai-lab-temporal-duration-assessment? value) => :boolean
  (if (element? AgenticAILabTemporalDurationAssessment value) #t #f))
