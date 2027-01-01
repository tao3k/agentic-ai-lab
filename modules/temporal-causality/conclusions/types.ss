;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;;
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Immutable conclusion revisions and inert active-pointer plans.
(import (only-in :clan/poo/object .ref .slot? object?)
        (only-in :clan/poo/type define-type Type. element?)
        (only-in :std/list/list every))

(export AgenticAILabTemporalConclusionRevision AgenticAILabTemporalConclusionJournal
        AgenticAILabTemporalSelectionObservation AgenticAILabTemporalSelectionPlan
        agentic-ai-lab-temporal-conclusion-revision?
        agentic-ai-lab-temporal-conclusion-journal?
        agentic-ai-lab-temporal-selection-observation?
        agentic-ai-lab-temporal-selection-plan?)

(def (text? value) => :boolean (if (and (string? value) (> (string-length value) 0)) #t #f))
(def (natural? value) => :boolean
  (if (and (integer? value) (exact? value) (>= value 0)) #t #f))
(def (slots? value names)
  (using (names : :list)
    (if (and (object? value) (every (lambda (name) (.slot? value name)) names)) #t #f)))

(def (revision-shape? value) => :boolean
  (if (and (slots? value '(kind identity subject-identity scope-identity
                                cut-digest projection-digest policy-identity
                                generation-identity
                                operation predecessor-identity result-identity
                                proof-identity invalidation-index-digest))
           (eq? (.ref value 'kind) 'agentic-ai-lab.temporal-causality.conclusion-revision)
           (every text? (list (.ref value 'identity) (.ref value 'subject-identity)
                              (.ref value 'scope-identity) (.ref value 'cut-digest)
                              (.ref value 'projection-digest)
                              (.ref value 'policy-identity)
                              (.ref value 'generation-identity)
                              (.ref value 'proof-identity)))
           (case (.ref value 'operation)
             ((assert)
              (and (not (.ref value 'predecessor-identity))
                   (text? (.ref value 'result-identity))
                   (not (.ref value 'invalidation-index-digest))))
             ((correct)
              (and (text? (.ref value 'predecessor-identity))
                   (text? (.ref value 'result-identity))
                   (text? (.ref value 'invalidation-index-digest))))
             ((retract)
              (and (text? (.ref value 'predecessor-identity))
                   (not (.ref value 'result-identity))
                   (text? (.ref value 'invalidation-index-digest))))
             (else #f)))
    #t
    #f))
(define-type (AgenticAILabTemporalConclusionRevision @ Type.)
  .element?: revision-shape?)
(def (agentic-ai-lab-temporal-conclusion-revision? value) => :boolean
  (if (element? AgenticAILabTemporalConclusionRevision value) #t #f))

(def (journal-shape? value) => :boolean
  (if (and (slots? value '(kind identity semantic-digest revisions))
           (eq? (.ref value 'kind) 'agentic-ai-lab.temporal-causality.conclusion-journal)
           (text? (.ref value 'identity))
           (text? (.ref value 'semantic-digest))
           (list? (.ref value 'revisions))
           (every agentic-ai-lab-temporal-conclusion-revision?
                  (.ref value 'revisions)))
    #t
    #f))
(define-type (AgenticAILabTemporalConclusionJournal @ Type.)
  .element?: journal-shape?)
(def (agentic-ai-lab-temporal-conclusion-journal? value) => :boolean
  (if (element? AgenticAILabTemporalConclusionJournal value) #t #f))

(def (observation-shape? value) => :boolean
  (if (and (slots? value '(kind identity subject-identity scope-identity
                                version selected-revision-identity))
           (eq? (.ref value 'kind) 'agentic-ai-lab.temporal-causality.selection-observation)
           (every text? (list (.ref value 'identity) (.ref value 'subject-identity)
                              (.ref value 'scope-identity)))
           (natural? (.ref value 'version))
           (or (not (.ref value 'selected-revision-identity))
               (text? (.ref value 'selected-revision-identity))))
    #t
    #f))
(define-type (AgenticAILabTemporalSelectionObservation @ Type.)
  .element?: observation-shape?)
(def (agentic-ai-lab-temporal-selection-observation? value) => :boolean
  (if (element? AgenticAILabTemporalSelectionObservation value) #t #f))

(def (plan-shape? value) => :boolean
  (if (and (slots? value '(kind journal-digest observation-identity
                                subject-identity scope-identity
                                expected-version expected-revision-identity
                                observed-version observed-revision-identity
                                proposed-version proposed-revision-identity
                                change-proof-identity status
                                requires-atomic-cas? runtime-executed?))
           (eq? (.ref value 'kind) 'agentic-ai-lab.temporal-causality.selection-plan)
           (every text? (list (.ref value 'journal-digest)
                              (.ref value 'observation-identity)
                              (.ref value 'subject-identity)
                              (.ref value 'scope-identity)
                              (.ref value 'expected-revision-identity)
                              (.ref value 'proposed-revision-identity)
                              (.ref value 'change-proof-identity)))
           (natural? (.ref value 'expected-version))
           (natural? (.ref value 'observed-version))
           (or (not (.ref value 'observed-revision-identity))
               (text? (.ref value 'observed-revision-identity)))
           (memq (.ref value 'status) '(cas-ready conflict))
           (if (eq? (.ref value 'status) 'cas-ready)
             (and (natural? (.ref value 'proposed-version))
                  (= (.ref value 'proposed-version)
                     (+ 1 (.ref value 'expected-version))))
             (not (.ref value 'proposed-version)))
           (eq? (.ref value 'requires-atomic-cas?) #t)
           (eq? (.ref value 'runtime-executed?) #f))
    #t
    #f))
(define-type (AgenticAILabTemporalSelectionPlan @ Type.)
  .element?: plan-shape?)
(def (agentic-ai-lab-temporal-selection-plan? value) => :boolean
  (if (element? AgenticAILabTemporalSelectionPlan value) #t #f))
