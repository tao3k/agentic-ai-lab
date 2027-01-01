;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;;
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Boundary: serializes validated feature compositions as Bundle v1 images.
;;; Invariant: writing preserves the lowering result and canonical content identity.
(export scenario->bundle-v1-image
        write-scenario-bundle-v1!
        agentic-ai-lab-write-composition-bundle-v1/from-environment!)

(import (only-in :std/format format)
        (only-in :clan/poo/object .ref .slot?)
        :tao3k/agentic-ai-lab/modules/funflow/control-plane/graph
        :tao3k/yuanxu/module-system/feature/bundle-v1-lowering
        :tao3k/yuanxu/module-system/feature/bundle-v1-foreign-arena
        :tao3k/yuanxu/module-system/feature/bundle-v1-writer)

(def (plan-node-semantic-id node)
  (using (node :~ plan-node?)
    (format "%s" (plan-node-id node))))

;;; Guard declarations are data. Agentic AI Lab compiles them into Bundle v1
;;; policy metadata; an admitted receipt is supplied by the execution runtime.
(def +bundle-v1-guard-symbol-kind+ 2)

(def (guard->string guard)
  (if (string? guard)
    guard
    (call-with-output-string (lambda (port) (write guard port)))))

(def (stage-guard stage)
  (and (.slot? stage 'guard)
       (guard->string (.ref stage 'guard))))

(def (profile-guard composition profile-name)
  (using (profile-name : :symbol)
    (let loop ((profiles (.ref composition 'profiles)))
    (cond
     ((null? profiles) #f)
     ((eq? (.ref (car profiles)
                 (if (.slot? (car profiles) 'identity) 'identity 'name))
           profile-name)
      (let ((profile (car profiles)))
        (if (and (.slot? profile 'guard) (.ref profile 'guard))
          (guard->string (.ref profile 'guard))
          #f)))
     (else (loop (cdr profiles)))))))

(def (plan-node-guard composition node)
  (using (node :~ plan-node?)
    (case (plan-node-kind node)
    ((case) (stage-guard (plan-node-step node)))
    ((profile-instance) (profile-guard composition (plan-node-name node)))
    (else #f))))

(def (plan-node-policy-id node)
  (using (node :~ plan-node?)
    (string-append (plan-node-semantic-id node) ".guard")))

(def (plan-components plan composition)
  (using (plan :~ execution-plan?)
    (map
   (lambda (node)
     (let* ((semantic-id (plan-node-semantic-id node))
            (guard (plan-node-guard composition node))
            (policy-id (if guard (plan-node-policy-id node) 'yuanxu.funflow.policy.none)))
       (feature-bundle-v1-component
        (execution-plan-flow-name plan)
        semantic-id
        semantic-id
        (plan-node-kind node)
        'yuanxu.funflow.contract.none
        (plan-node-kind node)
        (plan-node-name node)
        policy-id
        'yuanxu.funflow.strategy.none
        +feature-bundle-v1-no-adapter-id+
        +feature-bundle-v1-no-projection-id+
        (plan-node-ordinal node))))
   (execution-plan-nodes plan))))

(def (plan-symbols plan composition)
  (using (plan :~ execution-plan?)
    (append
   (map
    (lambda (node)
      (feature-bundle-v1-symbol
       'component
       (plan-node-semantic-id node)
       (symbol->string (plan-node-name node))
       1))
    (execution-plan-nodes plan))
   (filter-map
    (lambda (node)
      (let (guard (plan-node-guard composition node))
        (and guard
             (feature-bundle-v1-symbol
              'policy
              (plan-node-policy-id node)
              guard
              +bundle-v1-guard-symbol-kind+))))
    (execution-plan-nodes plan)))))

(def (plan-edges plan)
  (using (plan :~ execution-plan?)
    (let (order+edges-reversed
        (foldl
         (lambda (edge state)
           (let (order (car state))
             (cons
              (+ order 1)
              (cons
               (feature-bundle-v1-edge
                (execution-plan-flow-name plan)
                (format "%s" (car edge))
                (format "%s" (cadr edge))
                'yuanxu.funflow.bundle-v1.plan-dependency
                order)
               (cdr state)))))
         (cons 0 '())
         (execution-plan-dependency-edges plan)))
    (reverse (cdr order+edges-reversed)))))

(def (scenario->bundle-v1-image composition (bundle-id : :symbol) (bundle-epoch : :integer))
  (let* ((plan (.ref composition 'execution-plan))
         (lowering
          (require-feature-bundle-v1-lowering-plan
           (feature-bundle-v1-lowering/with-symbols
            bundle-id
            bundle-epoch
            (plan-symbols plan composition)
            (plan-components plan composition)
            (plan-edges plan)
            '())))
         (image
          (require-feature-bundle-v1-foreign-arena-image
           (feature-bundle-v1-write-foreign-arena lowering))))
    (values plan image)))

(def (write-scenario-bundle-v1!
      composition (bundle-id : :symbol) (bundle-epoch : :integer) (descriptor-path : :string) (arena-path : :string))
  (let-values (((plan image)
                (scenario->bundle-v1-image
                 composition bundle-id bundle-epoch)))
    (write-feature-bundle-v1-image! image descriptor-path arena-path)
    plan))

(def (required-environment-value name)
  (using (name : :string)
    (let (value (getenv name))
    (unless (and value (> (string-length value) 0))
      (error "Bundle v1 composition environment value is required" name))
    (using (value : :string) value))))

(def (agentic-ai-lab-write-composition-bundle-v1/from-environment! composition)
  (let* ((bundle-id
          (string->symbol
           (required-environment-value "AGENTIC_AI_LAB_BUNDLE_V1_ID")))
         (bundle-epoch-text
          (required-environment-value "AGENTIC_AI_LAB_BUNDLE_V1_EPOCH"))
         (bundle-epoch (string->number bundle-epoch-text))
         (descriptor-path
          (required-environment-value "YUANXU_BUNDLE_V1_DESCRIPTOR_OUT"))
         (arena-path
          (required-environment-value "YUANXU_BUNDLE_V1_ARENA_OUT")))
    (unless (and bundle-epoch
                 (integer? bundle-epoch)
                 (>= bundle-epoch 0))
      (error "Bundle v1 epoch must be a non-negative integer"
             bundle-epoch-text))
    (let (plan
          (write-scenario-bundle-v1!
           composition bundle-id bundle-epoch descriptor-path arena-path))
      (display "AGENTIC_AI_LAB_BUNDLE_V1_RECEIPT bundle=")
      (display bundle-id)
      (display " nodes=")
      (display (length (execution-plan-nodes plan)))
      (display " edges=")
      (display (length (execution-plan-dependency-edges plan)))
      (display " symbols=")
      (display (length (plan-symbols plan composition)))
      (newline)
      plan)))
