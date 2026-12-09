;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;;
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

(import (only-in :clan/poo/object .ref .slot? object?)
        (only-in :clan/poo/type define-type Type. element?)
        (only-in :std/list/list every)
        (only-in :tao3k/agentic-ai-lab/modules/temporal-causality/time/types
                 agentic-ai-lab-temporal-instant?))
(export AgenticAILabTemporalTrajectorySample AgenticAILabTemporalTrajectorySeries
        agentic-ai-lab-temporal-trajectory-sample?
        agentic-ai-lab-temporal-trajectory-series?)

(def (text? value) => :boolean (if (and (string? value) (> (string-length value) 0)) #t #f))
(def (exact-rational? value) => :boolean (if (and (rational? value) (exact? value)) #t #f))
(def (slots? value names)
  (using (names : :list)
    (if (and (object? value) (every (lambda (name) (.slot? value name)) names)) #t #f)))

(def (sample-shape? value) => :boolean
  (if (and (slots? value '(kind instant outcome))
           (eq? (.ref value 'kind) 'agentic-ai-lab.temporal-causality.trajectory-sample)
           (agentic-ai-lab-temporal-instant? (.ref value 'instant))
           (exact-rational? (.ref value 'outcome)))
    #t
    #f))
(define-type (AgenticAILabTemporalTrajectorySample @ Type.)
  .element?: sample-shape?)
(def (agentic-ai-lab-temporal-trajectory-sample? value) => :boolean
  (if (element? AgenticAILabTemporalTrajectorySample value) #t #f))

(def (series-shape? value) => :boolean
  (if (and (slots? value '(kind identity semantic-digest subject-identity
                                scenario-identity outcome-identity unit-identity
                                source-cut-digest source-projection-digest
                                time-domain-identity modality samples))
           (eq? (.ref value 'kind) 'agentic-ai-lab.temporal-causality.trajectory-series)
           (every text? (map (lambda (slot) (.ref value slot))
                             '(identity semantic-digest subject-identity
                               scenario-identity outcome-identity unit-identity
                               source-cut-digest source-projection-digest
                               time-domain-identity)))
           (memq (.ref value 'modality) '(observed predicted counterfactual))
           (list? (.ref value 'samples))
           (>= (length (.ref value 'samples)) 2)
           (every agentic-ai-lab-temporal-trajectory-sample? (.ref value 'samples)))
    #t
    #f))
(define-type (AgenticAILabTemporalTrajectorySeries @ Type.)
  .element?: series-shape?)
(def (agentic-ai-lab-temporal-trajectory-series? value) => :boolean
  (if (element? AgenticAILabTemporalTrajectorySeries value) #t #f))
