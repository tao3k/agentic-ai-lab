(import (only-in :tao3k/agentic-ai-lab/modules/agent-sandbox/func agentic-ai-lab-sandbox-profile? agentic-ai-lab-sandbox-profile-name agentic-ai-lab-sandbox-profile-backend-kind agentic-ai-lab-sandbox-profile-backend-ref agentic-ai-lab-sandbox-profile-metadata))
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;;
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Module boundary: shared presentation projection helpers stay here so facade
;;; and focused runtime leaf modules preserve one stable slot vocabulary.

(export agentic-ai-lab-user-config-presentation-workflow-cicd-check-map-names/rev
        agentic-ai-lab-user-config-presentation-workflow-cicd-check-map-names
        agentic-ai-lab-user-sandbox-profile-derivation-last-step
        agentic-ai-lab-user-sandbox-profile-derivation-path
        agentic-ai-lab-user-sandbox-profile-derivation-row
        agentic-ai-lab-user-module-selection-sandbox-config-profiles
        agentic-ai-lab-user-module-selection-sandbox-profile-derivations/rev
        agentic-ai-lab-user-module-selection-sandbox-profile-derivations
        agentic-ai-lab-user-config-sandbox-profile-derivations/rev
        agentic-ai-lab-user-config-sandbox-profile-derivations
        agentic-ai-lab-user-config-presentation-trace
        agentic-ai-lab-user-config-presentation-empty-field-values
        agentic-ai-lab-user-config-presentation-accumulate-field-values
        agentic-ai-lab-user-config-presentation-accumulate-rows
        agentic-ai-lab-user-config-presentation-reverse-field-values
        agentic-ai-lab-user-config-presentation-field-values
        agentic-ai-lab-user-config-presentation-field-values-ref
        agentic-ai-lab-user-config-presentation-loop-engine-slots
        +agentic-ai-lab-user-config-presentation-loop-engine-fields+)

(import :tao3k/agentic-ai-lab/modules/agent-sandbox/policy-support/policy
        
        (only-in :tao3k/agentic-ai-lab/modules/funflow/check-objects yuanxu-cicd-check-map-name)
        (only-in :tao3k/agentic-ai-lab/modules/workflow/cicd-config agentic-ai-lab-user-alist-ref)
        :tao3k/agentic-ai-lab/modules/module-authoring/module-interface
        :tao3k/yuanxu/module-system/selection/objects
        (only-in :tao3k/agentic-ai-lab/modules/workflow/cicd-runtime-command-config
                 agentic-ai-lab-user-alist-ref)
        :tao3k/yuanxu/module-system/observability/presentation)

(def (agentic-ai-lab-user-config-presentation-workflow-cicd-check-map-names/rev
      (check-maps : :list)
      (names-rev : :list))
  (if (null? check-maps)
    names-rev
    (agentic-ai-lab-user-config-presentation-workflow-cicd-check-map-names/rev
     (cdr check-maps)
     (cons (yuanxu-cicd-check-map-name (car check-maps)) names-rev))))

(def (agentic-ai-lab-user-config-presentation-workflow-cicd-check-map-names
      (check-maps : :list))
  (map yuanxu-cicd-check-map-name check-maps))

(def (agentic-ai-lab-user-sandbox-profile-derivation-last-step (derivation-path : :list))
  (if (null? derivation-path)
    #f
    (car (reverse derivation-path))))

(def (agentic-ai-lab-user-sandbox-profile-derivation-path (profile :~ agentic-ai-lab-sandbox-profile?))
  (let ((derivation-path
         (agentic-ai-lab-user-alist-ref
          (agentic-ai-lab-sandbox-profile-metadata profile)
          'derivation-path
          '())))
    (if (list? derivation-path) derivation-path '())))

(def (agentic-ai-lab-user-sandbox-profile-derivation-row (selection :~ yuanxu-user-module-selection?)
                                                         (profile :~ agentic-ai-lab-sandbox-profile?))
  (let* ((module-key (yuanxu-user-module-selection-key selection))
         (derivation-path
          (agentic-ai-lab-user-sandbox-profile-derivation-path profile))
         (last-step
          (agentic-ai-lab-user-sandbox-profile-derivation-last-step
           derivation-path)))
    (if last-step
      (list
       (cons 'key module-key)
       (cons 'group (car module-key))
       (cons 'module (cdr module-key))
       (cons 'profile-name (agentic-ai-lab-sandbox-profile-name profile))
       (cons 'backend-kind (agentic-ai-lab-sandbox-profile-backend-kind profile))
       (cons 'backend-ref (agentic-ai-lab-sandbox-profile-backend-ref profile))
       (cons 'parent-profile
             (agentic-ai-lab-user-alist-ref last-step 'parent-profile #f))
       (cons 'scope (agentic-ai-lab-user-alist-ref last-step 'scope #f))
       (cons 'scope-ref (agentic-ai-lab-user-alist-ref last-step 'scope-ref #f))
       (cons 'derivation-depth (length derivation-path))
       (cons 'derivation-path derivation-path)
       (cons 'runtime-owner "marlin-agent-core")
       (cons 'descriptor-realized? #f)
       (cons 'runtime-executed #f))
      #f)))

(def (agentic-ai-lab-user-module-selection-sandbox-config-profiles (selection :~ yuanxu-user-module-selection?))
  (let ((entry (yuanxu-user-module-selection-flag-entry selection ':config)))
    (if (and entry (pair? entry))
      (filter agentic-ai-lab-sandbox-profile? (cdr entry))
      '())))

(def (agentic-ai-lab-user-module-selection-sandbox-profile-derivations/rev
      (selection :~ yuanxu-user-module-selection?)
      (profiles : :list)
      (results : :list))
  (cond
   ((null? profiles) results)
   (else
    (let ((row (agentic-ai-lab-user-sandbox-profile-derivation-row
                selection
                (car profiles))))
      (if row
        (agentic-ai-lab-user-module-selection-sandbox-profile-derivations/rev
         selection
         (cdr profiles)
         (cons row results))
        (agentic-ai-lab-user-module-selection-sandbox-profile-derivations/rev
         selection
         (cdr profiles)
         results))))))

(def (agentic-ai-lab-user-module-selection-sandbox-profile-derivations (selection :~ yuanxu-user-module-selection?))
  (filter (lambda (row) row)
          (map (lambda (profile)
                 (agentic-ai-lab-user-sandbox-profile-derivation-row
                  selection
                  profile))
               (agentic-ai-lab-user-module-selection-sandbox-config-profiles
                selection))))

(def (agentic-ai-lab-user-config-sandbox-profile-derivations/rev (selected-modules : :list)
                                                                 (results : :list))
  (cond
   ((null? selected-modules) results)
   (else
    (agentic-ai-lab-user-config-sandbox-profile-derivations/rev
     (cdr selected-modules)
     (agentic-ai-lab-user-module-selection-sandbox-profile-derivations/rev
      (car selected-modules)
      (agentic-ai-lab-user-module-selection-sandbox-config-profiles
       (car selected-modules))
      results)))))

(def (agentic-ai-lab-user-config-sandbox-profile-derivations (selected-modules : :list))
  (if (null? selected-modules)
    '()
    (apply append
           (map agentic-ai-lab-user-module-selection-sandbox-profile-derivations
                selected-modules))))

;; Engineering note: trace construction is a count-only projection so presentation
;; callers can observe large configs without retaining the source rows again.
(def (agentic-ai-lab-user-config-presentation-trace
      (selected-modules : :list)
      (feature-fact-rows : :list)
      (sandbox-profile-derivation-rows : :list)
      (session-intent-rows : :list)
      (cicd-intent-rows : :list)
      (workflow-cicd-check-maps : :list)
      (workflow-cicd-functional-dag-rows : :list)
      (workflow-cicd-pipeline-run-rows : :list)
      (workflow-cicd-pipeline-result-rows : :list)
      (workflow-cicd-readiness-rows : :list)
      (workflow-cicd-runtime-command-manifest-rows : :list)
      (workflow-cicd-runtime-command-manifest-summary-rows : :list)
      (workflow-cicd-runtime-command-manifest-agreement-report : :list)
      (workflow-cicd-marlin-runtime-handoff-abi-rows : :list)
      (workflow-cicd-receipt-rows : :list)
      (workflow-cicd-marlin-handoff-receipt-bundle : :list)
      (loop-engine-intent-rows : :list)
      (public-setting-keys : :list))
  (yuanxu-module-presentation-trace
   'user-config-presentation
   (list (cons 'selected-modules (length selected-modules))
         (cons 'feature-facts (length feature-fact-rows))
         (cons 'sandbox-profile-derivations
               (length sandbox-profile-derivation-rows))
         (cons 'session-intents (length session-intent-rows))
         (cons 'cicd-intents (length cicd-intent-rows))
         (cons 'workflow-cicd-pipelines
               (length workflow-cicd-check-maps))
         (cons 'workflow-cicd-functional-dags
               (length workflow-cicd-functional-dag-rows))
         (cons 'workflow-cicd-pipeline-runs
               (length workflow-cicd-pipeline-run-rows))
         (cons 'workflow-cicd-pipeline-results
               (length workflow-cicd-pipeline-result-rows))
         (cons 'workflow-cicd-runtime-readiness
               (length workflow-cicd-readiness-rows))
         (cons 'workflow-cicd-runtime-command-manifest-maps
               (length workflow-cicd-runtime-command-manifest-rows))
         (cons 'workflow-cicd-runtime-command-manifest-summaries
               (length workflow-cicd-runtime-command-manifest-summary-rows))
         (cons 'workflow-cicd-runtime-command-manifest-agreement
               (if (agentic-ai-lab-user-alist-ref
                    workflow-cicd-runtime-command-manifest-agreement-report
                    'valid?
                    #f)
                 1
                 0))
         (cons 'workflow-cicd-marlin-runtime-handoff-abis
               (length workflow-cicd-marlin-runtime-handoff-abi-rows))
         (cons 'workflow-cicd-receipts
               (length workflow-cicd-receipt-rows))
         (cons 'workflow-cicd-marlin-handoff-receipt-bundle
               (if (agentic-ai-lab-user-alist-ref
                    workflow-cicd-marlin-handoff-receipt-bundle
                    'runtime-executed
                    #t)
                 0
                 1))
         (cons 'loop-engine-intents (length loop-engine-intent-rows))
         (cons 'settings (length public-setting-keys)))))

(def (agentic-ai-lab-user-config-presentation-empty-field-values (fields : :list))
  (map (lambda (field) (cons field '())) fields))

(def (agentic-ai-lab-user-config-presentation-accumulate-field-values
      row
      (field-values : :list)
      (row-ref : :procedure))
  (map (lambda (field-value)
         (let ((field (car field-value))
               (values (cdr field-value)))
           (cons field (cons (row-ref row field #f) values))))
       field-values))

(def (agentic-ai-lab-user-config-presentation-accumulate-rows
      (rows : :list)
      (field-values : :list)
      (row-ref : :procedure))
  (cond
   ((null? rows) field-values)
   (else
    (agentic-ai-lab-user-config-presentation-accumulate-rows
     (cdr rows)
     (agentic-ai-lab-user-config-presentation-accumulate-field-values
      (car rows)
      field-values
      row-ref)
     row-ref))))

(def (agentic-ai-lab-user-config-presentation-reverse-field-values (field-values : :list))
  (map (lambda (field-value)
         (cons (car field-value) (reverse (cdr field-value))))
       field-values))

(def (agentic-ai-lab-user-config-presentation-field-values (rows : :list) (fields : :list) (row-ref : :procedure))
  (agentic-ai-lab-user-config-presentation-reverse-field-values
   (agentic-ai-lab-user-config-presentation-accumulate-rows
    rows
    (agentic-ai-lab-user-config-presentation-empty-field-values fields)
    row-ref)))

(def (agentic-ai-lab-user-config-presentation-field-values-ref (field-values : :list) (field : :symbol))
  (agentic-ai-lab-user-alist-ref field-values field '()))

;; Engineering note: loop-engine slots are centralized because the mixed facade
;; and loop-only summary must expose the same field vocabulary.
(def (agentic-ai-lab-user-config-presentation-loop-engine-slots
      (loop-engine-field-values : :list)
      (loop-engine-intent-rows : :list)) => :list
  ;; Engineering note: keeping the vocabulary as one alist builder prevents the
  ;; mixed and summary presentations from drifting field-by-field.
  (def (field key)
    (using (key : :symbol)
      (agentic-ai-lab-user-config-presentation-field-values-ref
     loop-engine-field-values
     key)))
  (list
   (cons 'loop-engine-intent-count (length loop-engine-intent-rows))
   (cons 'loop-engine-intents loop-engine-intent-rows)
   (cons 'loop-engine-runtime-handoff-count
         (length loop-engine-intent-rows))
   (cons 'loop-engine-runtime-handoffs (field 'runtime-handoff-facts))
   (cons 'loop-engine-workflow-agreements (field 'workflow-agreement))
   (cons 'loop-engine-workflow-functional-dag-counts
         (field 'workflow-functional-dag-count))
   (cons 'loop-engine-workflow-functional-dags
         (field 'workflow-functional-dags))
   (cons 'loop-engine-receipt-contracts (field 'receipt-contracts))
   (cons 'loop-engine-result-contracts (field 'result-contract))
   (cons 'loop-engine-agent-profiles (field 'agent-profiles))
   (cons 'loop-engine-agent-harnesses (field 'agent-harnesses))
   (cons 'loop-engine-agent-sessions (field 'agent-sessions))
   (cons 'loop-engine-session-agent-graphs (field 'session-agent-graph))
   (cons 'loop-engine-session-agent-topology-traces
         (field 'session-agent-topology-trace))
   (cons 'loop-engine-workflow-runs (field 'workflow-run))
   (cons 'loop-engine-dispatch-receipts (field 'dispatch-receipt))
   (cons 'loop-engine-agent-operations (field 'agent-operation))
   (cons 'loop-engine-delegated-operations (field 'delegated-operation))
   (cons 'loop-engine-lineage-receipts (field 'lineage-receipt))
   (cons 'loop-engine-selector-receipts (field 'selector-receipt))
   (cons 'loop-engine-resource-dispatch-receipts
         (field 'resource-dispatch-receipt))
   (cons 'loop-engine-capability-receipts (field 'capability-receipt))
   (cons 'loop-engine-memory-receipts (field 'memory-receipt))
   (cons 'loop-engine-compression-receipts (field 'compression-receipt))
   (cons 'loop-engine-session-selector-receipts
         (field 'session-selector-receipts))
   (cons 'loop-engine-session-materialization-receipts
         (field 'session-materialization-receipts))
   (cons 'loop-engine-policy-extension-receipts
         (field 'policy-extension-receipts))
   (cons 'loop-engine-spec-evolution-reviews
         (field 'spec-evolution-reviews))
   (cons 'loop-engine-spec-evolution-human-audit-review-items
         (field 'spec-evolution-human-audit-review-items))
   (cons 'loop-engine-spec-evolution-runtime-manifest-rows
         (field 'spec-evolution-runtime-manifest-rows))
   (cons 'loop-engine-runtime-command-manifests
         (field 'runtime-command-manifest))
   (cons 'loop-engine-runtime-command-manifest-summaries
         (field 'runtime-command-manifest-summary))
   (cons 'loop-engine-sandbox-runtime-summaries
         (field 'sandbox-runtime-summaries))
   (cons 'loop-engine-sandbox-handoff-summaries
         (field 'sandbox-handoff-summaries))
   (cons 'loop-engine-sandbox-handoff-agreements
         (field 'sandbox-handoff-agreement))
   (cons 'loop-engine-sandbox-unresolved-profile-refs
         (field 'sandbox-unresolved-profile-refs))
   (cons 'loop-engine-runtime-snapshot-count
         (length loop-engine-intent-rows))
   (cons 'loop-engine-runtime-snapshots (field 'runtime-snapshot))))

;; : LoopEngineFieldNames
(def +agentic-ai-lab-user-config-presentation-loop-engine-fields+
  '(runtime-handoff-facts
    workflow-agreement
    workflow-functional-dag-count
    workflow-functional-dags
    receipt-contracts
    result-contract
    agent-profiles
    agent-harnesses
    agent-sessions
    session-agent-graph
    session-agent-topology-trace
    workflow-run
    dispatch-receipt
    agent-operation
    delegated-operation
    lineage-receipt
    selector-receipt
    resource-dispatch-receipt
    capability-receipt
    memory-receipt
    compression-receipt
    session-selector-receipts
    session-materialization-receipts
    policy-extension-receipts
    spec-evolution-reviews
    spec-evolution-human-audit-review-items
    spec-evolution-runtime-manifest-rows
    runtime-command-manifest
    runtime-command-manifest-summary
    sandbox-runtime-summaries
    sandbox-handoff-summaries
    sandbox-handoff-agreement
    sandbox-unresolved-profile-refs
    runtime-snapshot))
