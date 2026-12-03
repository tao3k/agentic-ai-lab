;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;;
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Cut-bound, inert reverse-dependency scheduling.
(import (only-in :clan/poo/object .ref .slot? object?)
        (only-in :clan/poo/type define-type Type. element?)
        (only-in :std/list/list every))

(export AgenticAILabTemporalDerivation AgenticAILabTemporalDependencyIndex
        AgenticAILabTemporalInvalidationPlan
        agentic-ai-lab-temporal-derivation? agentic-ai-lab-temporal-dependency-index?
        agentic-ai-lab-temporal-invalidation-plan?)

(def (text? value) => :boolean (if (and (string? value) (> (string-length value) 0)) #t #f))
(def (text-list? value) => :boolean
  (if (and (list? value) (every text? value)) #t #f))
(def (slots? value names)
  (using (names : :list)
    (if (and (object? value) (every (lambda (name) (.slot? value name)) names)) #t #f)))

(def (derivation-shape? value) => :boolean
  (if (and (slots? value '(kind identity cut-digest projection-digest policy-identity
                                subject-premises conclusion-premises))
           (eq? (.ref value 'kind) 'agentic-ai-lab.temporal-causality.derivation)
           (every text? (list (.ref value 'identity) (.ref value 'cut-digest)
                              (.ref value 'projection-digest)
                              (.ref value 'policy-identity)))
           (text-list? (.ref value 'subject-premises))
           (text-list? (.ref value 'conclusion-premises)))
    #t
    #f))
(define-type (AgenticAILabTemporalDerivation @ Type.)
  .element?: derivation-shape?)
(def (agentic-ai-lab-temporal-derivation? value) => :boolean
  (if (element? AgenticAILabTemporalDerivation value) #t #f))

(def (index-shape? value) => :boolean
  (if (and (slots? value '(kind identity semantic-digest cut-digest
                                projection-digest
                                inventory-complete? derivations))
           (eq? (.ref value 'kind) 'agentic-ai-lab.temporal-causality.dependency-index)
           (every text? (list (.ref value 'identity) (.ref value 'semantic-digest)
                              (.ref value 'cut-digest)
                              (.ref value 'projection-digest)))
           (boolean? (.ref value 'inventory-complete?))
           (list? (.ref value 'derivations))
           (every agentic-ai-lab-temporal-derivation? (.ref value 'derivations)))
    #t
    #f))
(define-type (AgenticAILabTemporalDependencyIndex @ Type.)
  .element?: index-shape?)
(def (agentic-ai-lab-temporal-dependency-index? value) => :boolean
  (if (element? AgenticAILabTemporalDependencyIndex value) #t #f))

(def (plan-shape? value) => :boolean
  (if (and (slots? value '(kind index-identity index-digest previous-cut-digest
                                revised-cut-digest previous-projection-digest
                                revised-projection-digest changed-subject-identities
                                affected-conclusion-identities
                                scheduled-for-reevaluation-identities
                                inventory-complete? trigger status runtime-executed?))
           (eq? (.ref value 'kind) 'agentic-ai-lab.temporal-causality.invalidation-plan)
           (every text? (list (.ref value 'index-identity)
                              (.ref value 'index-digest)
                              (.ref value 'previous-cut-digest)
                              (.ref value 'revised-cut-digest)
                              (.ref value 'previous-projection-digest)
                              (.ref value 'revised-projection-digest)))
           (every (lambda (name) (text-list? (.ref value name)))
                  '(changed-subject-identities affected-conclusion-identities
                    scheduled-for-reevaluation-identities))
           (boolean? (.ref value 'inventory-complete?))
           (memq (.ref value 'trigger) '(premise-delta valid-time-reprojection))
           (memq (.ref value 'status) '(scoped-complete partial))
           (eq? (.ref value 'runtime-executed?) #f))
    #t
    #f))
(define-type (AgenticAILabTemporalInvalidationPlan @ Type.)
  .element?: plan-shape?)
(def (agentic-ai-lab-temporal-invalidation-plan? value) => :boolean
  (if (element? AgenticAILabTemporalInvalidationPlan value) #t #f))
