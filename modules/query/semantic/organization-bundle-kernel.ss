;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;;
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Boundary: applies canonical organization bundles to the semantic kernel state.
;;; Invariant: transitions retain bundle identity and emit explicit acceptance receipts.
(export +agentic-ai-lab-organization-bundle-kernel-state-schema+
        +agentic-ai-lab-organization-bundle-kernel-receipt-schema+
        kernel-state
        agentic-ai-lab-organization-bundle-kernel-open
        agentic-ai-lab-organization-bundle-kernel-validate
        agentic-ai-lab-organization-bundle-kernel-advance)

(import (only-in :clan/poo/object .o .ref object?)
        :tao3k/agentic-ai-lab/modules/query/semantic/organization-bundle)

(def +agentic-ai-lab-organization-bundle-kernel-state-schema+
  'agentic-ai-lab.organization-bundle-kernel-state.v1)
(def +agentic-ai-lab-organization-bundle-kernel-receipt-schema+
  'agentic-ai-lab.organization-bundle-kernel-receipt.v1)

(def (kernel-diagnostic (code-value : :symbol) expected-value observed-value)
  (.o (kind 'agentic-ai-lab.organization-bundle-kernel-diagnostic.v1)
      (code code-value) (expected expected-value) (observed observed-value)))

(def (kernel-receipt (operation-value : :symbol) (accepted-value? : :boolean)
                     (code-value : :symbol)
                     before-identity-value after-identity-value
                     before-epoch-value after-epoch-value
                     validation-receipt-value (diagnostics-value : :list))
  (.o (kind 'agentic-ai-lab.organization-bundle-kernel-receipt)
      (schema +agentic-ai-lab-organization-bundle-kernel-receipt-schema+)
      (operation operation-value) (accepted? accepted-value?) (code code-value)
      (before-identity before-identity-value)
      (after-identity after-identity-value)
      (before-epoch before-epoch-value) (after-epoch after-epoch-value)
      (validation-receipt validation-receipt-value)
      (diagnostics diagnostics-value)))

(def (kernel-state (phase-value : :symbol) bundle-value canonical-value identity-value
                   (epoch-value : :integer) previous-identity-value
                   (operation-value : :symbol) validation-receipt-value)
  (.o (kind 'agentic-ai-lab.organization-bundle-kernel-state)
      (schema +agentic-ai-lab-organization-bundle-kernel-state-schema+)
      (phase phase-value) (bundle bundle-value)
      (canonical-payload canonical-value) (identity identity-value)
      (epoch epoch-value) (previous-identity previous-identity-value)
      (operation operation-value)
      (validation-receipt validation-receipt-value)))

(def (kernel-identity=? left right) => :boolean
  (if (and left right
           (equal? (agentic-ai-lab-organization-bundle-identity->alist left)
                   (agentic-ai-lab-organization-bundle-identity->alist right)))
    #t #f))

(def (agentic-ai-lab-organization-bundle-kernel-open bundle)
  (with-catch
   (lambda (_failure)
     (values #f (kernel-receipt 'open #f 'kernel-canonicalization-failed
                                #f #f #f #f #f
                                (list (kernel-diagnostic
                                       'kernel-canonicalization-failed
                                       'canonical-bundle 'invalid)))))
   (lambda ()
     (let* ((canonical (agentic-ai-lab-organization-bundle-normalize bundle))
            (identity (agentic-ai-lab-organization-bundle-identity bundle))
            (state (kernel-state 'candidate bundle canonical identity 0 #f
                                 'open #f)))
       (values state (kernel-receipt 'open #t 'kernel-opened #f identity
                                     #f 0 #f '()))))))

(def (kernel-phase-allowed? state (phases : :list)) => :boolean
  (if (memq (.ref state 'phase) phases) #t #f))

(def (agentic-ai-lab-organization-bundle-kernel-validate state)
  (if (not (kernel-phase-allowed? state '(candidate validated)))
    (values #f (kernel-receipt 'validate #f 'kernel-invalid-phase
                               (.ref state 'identity) #f (.ref state 'epoch) #f
                               #f (list (kernel-diagnostic
                                         'kernel-invalid-phase
                                         '(candidate validated)
                                         (.ref state 'phase)))))
    (let* ((bundle (.ref state 'bundle))
           (validation (agentic-ai-lab-organization-bundle-validate
                        bundle (.ref state 'identity))))
      (if (agentic-ai-lab-organization-validation-accepted? validation)
        (let (next (kernel-state 'validated bundle
                                 (.ref state 'canonical-payload)
                                 (.ref state 'identity) (.ref state 'epoch)
                                 (.ref state 'previous-identity) 'validate
                                 validation))
          (values next (kernel-receipt 'validate #t 'kernel-validated
                                       (.ref state 'identity) (.ref state 'identity)
                                       (.ref state 'epoch) (.ref state 'epoch)
                                       validation '())))
        (values #f (kernel-receipt 'validate #f 'kernel-bundle-rejected
                                   (.ref state 'identity) #f (.ref state 'epoch) #f
                                   validation '()))))))

(def (kernel-reject-advance state (code : :symbol) expected observed)
  (values #f (kernel-receipt 'advance #f code (.ref state 'identity) #f
                             (.ref state 'epoch) #f #f
                             (list (kernel-diagnostic code expected observed)))))

(def (kernel-finish-validated-advance (state :~ object?) validated (validation-receipt :~ object?))
  (if (not validated)
    (values #f (kernel-receipt 'advance #f 'kernel-next-bundle-rejected
                               (.ref state 'identity) #f
                               (.ref state 'epoch) #f
                               (.ref validation-receipt 'validation-receipt)
                               '()))
    (let* ((next-epoch (+ (.ref state 'epoch) 1))
           (next (kernel-state 'advanced (.ref validated 'bundle)
                               (.ref validated 'canonical-payload)
                               (.ref validated 'identity) next-epoch
                               (.ref state 'identity) 'advance
                               (.ref validated 'validation-receipt))))
      (values next (kernel-receipt 'advance #t 'kernel-advanced
                                   (.ref state 'identity)
                                   (.ref next 'identity)
                                   (.ref state 'epoch) next-epoch
                                   (.ref next 'validation-receipt) '())))))

(def (kernel-finish-opened-advance (state :~ object?) (opened :~ object?))
  (if (equal? (.ref opened 'canonical-payload)
              (.ref state 'canonical-payload))
    (values state (kernel-receipt 'advance #t 'kernel-noop
                                  (.ref state 'identity) (.ref state 'identity)
                                  (.ref state 'epoch) (.ref state 'epoch)
                                  #f '()))
    (let-values (((validated validation-receipt)
                  (agentic-ai-lab-organization-bundle-kernel-validate opened)))
      (kernel-finish-validated-advance state validated validation-receipt))))

(def (kernel-advance-next-bundle (state :~ object?) next-bundle)
  (let-values (((opened open-receipt)
                (agentic-ai-lab-organization-bundle-kernel-open next-bundle)))
    (if opened
      (kernel-finish-opened-advance state opened)
      (values #f open-receipt))))

(def (agentic-ai-lab-organization-bundle-kernel-advance state expected-identity
                                                  expected-epoch next-bundle)
  (cond
   ((not (kernel-phase-allowed? state '(validated advanced)))
    (kernel-reject-advance state 'kernel-invalid-phase
                           '(validated advanced) (.ref state 'phase)))
   ((not (kernel-identity=? expected-identity (.ref state 'identity)))
    (kernel-reject-advance state 'kernel-identity-conflict
                           (agentic-ai-lab-organization-bundle-identity->alist
                            (.ref state 'identity))
                           (and expected-identity
                                (agentic-ai-lab-organization-bundle-identity->alist
                                 expected-identity))))
   ((not (equal? expected-epoch (.ref state 'epoch)))
    (kernel-reject-advance state 'kernel-stale-epoch
                           (.ref state 'epoch) expected-epoch))
   (else
    (kernel-advance-next-bundle state next-bundle))))
