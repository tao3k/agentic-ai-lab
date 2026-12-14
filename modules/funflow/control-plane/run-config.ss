;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;;
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Boundary: configured entrypoints assemble strategies and runtime adapters.
;;; Invariant: config data selects components but never executes workflow tasks.

(import :tao3k/agentic-ai-lab/modules/funflow/control-plane/failure
        :tao3k/agentic-ai-lab/modules/funflow/control-plane/strategy
        :tao3k/agentic-ai-lab/modules/funflow/control-plane/runtime-adapter
        :tao3k/agentic-ai-lab/modules/funflow/control-plane/task
        :tao3k/agentic-ai-lab/modules/funflow/control-plane/flow
        :tao3k/agentic-ai-lab/modules/funflow/control-plane/runner
        :tao3k/agentic-ai-lab/modules/funflow/control-plane/projection-syntax)

(export config-requirement config-preflight config-argument run-config-state make-config-requirement
        config-requirement?
        config-requirement-source
        config-requirement-key
        config-requirement-secret
        config-requirement-secret?
        config-requirement->alist
        make-config-preflight
        config-preflight?
        config-preflight-requirements
        config-preflight-missing
        config-preflight-status
        config-preflight-ok?
        config-preflight->alist
        make-config-argument
        config-argument?
        config-argument-kind
        config-argument-value
        config-argument-secret
        config-argument-secret?
        config-argument->requirement
        config-arguments->requirements
        render-config-argument
        render-config-arguments
        make-run-config
        run-config?
        run-config-name
        run-config-strategy
        run-config-adapter
        run-config-options
        run-config-task-registry
        run-config-flow-registry
        run-config-registry-policy
        run-config-config-requirements
        run-config-config-source
        run-config-preflight
        run-config-validate-preflight
        run-config-validate-registries
        make-request-only-run-config
        make-rust-run-config
        run-config->runner
        run-config-runtime-owner
        run-flow-with-config)

;;; Config requirements describe what a runtime needs without loading or
;;; persisting the secret values themselves.
;; : (-> Symbol Symbol Boolean ConfigRequirement)
(defstruct config-requirement
  (source
   key
   secret)
  transparent: #t
  final: #t)

(def (config-requirement-secret? (requirement : config-requirement)) => :boolean
  (using (requirement :- config-requirement)
    (if (config-requirement-secret requirement) #t #f)))

;; : (-> ConfigRequirement Alist)
(defpoo-core-receipt-projection
  config-requirement->alist (requirement)
  (bindings ())
  (fields ((source (config-requirement-source requirement))
           (key (config-requirement-key requirement))
           (secret (config-requirement-secret requirement)))))

;;; Preflight reports only requirement identity and missing keys; raw values
;;; remain in the runtime adapter or caller-owned config source.
;; : (-> [ConfigRequirement] [ConfigRequirement] ConfigPreflight)
(defstruct config-preflight
  (requirements
   missing)
  transparent: #t
  final: #t)

;;; Boundary: config preflight status is the policy-visible edge for core
;;; behavior, keeping validation, lookup, or projection responsibilities
;;; centralized for callers.
(def (config-preflight-status (preflight : config-preflight)) => :symbol
  (using (preflight :- config-preflight)
    (if (null? (config-preflight-missing preflight))
      'ok
      'missing)))

(def (config-preflight-ok? (preflight : config-preflight)) => :boolean
  (eq? (config-preflight-status preflight) 'ok))

;;; Boundary: config requirements to alist is the policy-visible edge for core
;;; behavior, keeping validation, lookup, or projection responsibilities
;;; centralized for callers.
;; : (-> ConfigPreflight Alist)
(defpoo-core-receipt-projection
  config-preflight->alist (preflight)
  (bindings ((requirements
              (config-requirement-alists
               (config-preflight-requirements preflight)))
             (missing
              (config-requirement-alists
               (config-preflight-missing preflight)))))
  (fields ((status (config-preflight-status preflight))
           (requirements requirements)
           (missing missing))))

;;; Config arguments mirror Funflow's configurable arguments while keeping
;;; source loading and secret materialization outside the Scheme control plane.
;; : (-> Symbol Value Boolean ConfigArgument)
(defstruct config-argument
  (kind
   value
   secret)
  transparent: #t
  final: #t)

(def (config-argument-secret? (argument : config-argument)) => :boolean
  (using (argument :- config-argument)
    (if (config-argument-secret argument) #t #f)))

;;; Only env/file arguments produce key requirements; literal and placeholder
;;; arguments are already representable without config source lookup.
(def (config-argument->requirement (argument : config-argument))
  (using (argument :- config-argument)
    (let ((kind (config-argument-kind argument))
          (value (config-argument-value argument)))
      (cond
       ((or (eq? kind 'env) (eq? kind 'file))
        (make-config-requirement kind value (config-argument-secret? argument)))
       (else #f)))))

;;; Requirement derivation keeps env/file ordering stable while dropping
;;; literals and placeholders that do not require caller-supplied config keys.
(def (config-arguments->requirements (arguments : :list))
  (filter-map config-argument->requirement arguments))

;;; Rendering keeps placeholder arguments as symbolic runtime references.
;;; Secret source-backed arguments render as redacted references so receipts and
;;; request envelopes do not persist raw secret values.
(def (render-config-argument (source : :list) (argument : config-argument))
  (using (argument :- config-argument)
    (let ((kind (config-argument-kind argument))
          (value (config-argument-value argument)))
      (cond
       ((eq? kind 'literal) value)
       ((eq? kind 'placeholder)
        (yuanxu-product-field-rows
         (placeholder value)))
       ((or (eq? kind 'env) (eq? kind 'file))
        (if (config-argument-secret? argument)
          (yuanxu-product-field-rows
           (source kind)
           (key value)
           (secret #t))
          (config-source-ref source kind value)))
       (else
        (raise-control-plane-failure
         'config
         'unsupported-config-argument
         "unsupported config argument kind"
         (yuanxu-product-field-rows
          (kind kind)
          (value value))))))))

;;; Boundary: render config arguments is the policy-visible edge for core
;;; behavior, keeping validation, lookup, or projection responsibilities
;;; centralized for callers.
(def (render-config-arguments (source : :list) (arguments : :list)) => :list
  (map (lambda (argument) (render-config-argument source argument))
       arguments))

;;; A run config is the inspectable data form of a Funflow-style configured
;;; execution entrypoint.
;; : (-> Symbol Strategy RuntimeAdapter Alist TaskFamilyRegistry FlowDeclarationRegistry RunConfigState)
(defstruct run-config-state
  (name
   strategy
   adapter
   options
   task-registry
   flow-registry)
  transparent: #t
  final: #t)

;;; Public config construction keeps existing callers on default POO registries
;;; while allowing extensions to install descriptor bundles at the run boundary.
(def (make-run-config name strategy adapter options . registries)
  (make-run-config-state name
                         strategy
                         adapter
                         options
                         (if (null? registries)
                           default-task-family-registry
                           (car registries))
                         (if (or (null? registries) (null? (cdr registries)))
                           default-flow-declaration-registry
                           (cadr registries))))

(def (run-config? config) => :boolean
  (if (run-config-state? config) #t #f))

(def (run-config-name (config : run-config-state))
  (using (config :- run-config-state)
    (run-config-state-name config)))

(def (run-config-strategy (config : run-config-state))
  (using (config :- run-config-state)
    (run-config-state-strategy config)))

(def (run-config-adapter (config : run-config-state))
  (using (config :- run-config-state)
    (run-config-state-adapter config)))

;;; Boundary: run config option is the policy-visible edge for core behavior,
;;; keeping validation, lookup, or projection responsibilities centralized for
;;; callers.
(def (run-config-options (config : run-config-state))
  (using (config :- run-config-state)
    (run-config-state-options config)))

(def (run-config-task-registry (config : run-config-state))
  (using (config :- run-config-state)
    (run-config-state-task-registry config)))

(def (run-config-flow-registry (config : run-config-state))
  (using (config :- run-config-state)
    (run-config-state-flow-registry config)))

;;; Registry policy is the configured handoff receipt for descriptor bundles.
;;; It is report-only data, so callers can inspect extension boundaries before
;;; creating runtime adapter requests.
(def (run-config-registry-policy (config : run-config-state))
  (yuanxu-product-field-rows
   (task-registry
    (task-family-registry-name
     (run-config-task-registry config)))
   (flow-registry
    (flow-declaration-registry-name
     (run-config-flow-registry config)))))

;;; Boundary: run config option is the policy-visible edge for core behavior,
;;; keeping validation, lookup, or projection responsibilities centralized for
;;; callers.
(def (run-config-option options key default)
  (using ((options : :list) (key : :symbol))
    (let (entry (assoc key options))
    (if entry
      (cdr entry)
      default))))

(def (run-config-config-requirements (config : run-config-state))
  (run-config-option (run-config-options config) 'config-requirements '()))

(def (run-config-config-source (config : run-config-state))
  (run-config-option (run-config-options config) 'config-source '()))

;;; Preflight keeps the Funflow-style missing-input check before execution.
;;; It checks caller-supplied source keys but does not read files or env vars.
(def (run-config-preflight (config : run-config-state)) => config-preflight
  (let ((requirements (run-config-config-requirements config))
        (source (run-config-config-source config)))
    (make-config-preflight
     requirements
     (missing-config-requirements requirements source))))

;;; Boundary: run config validate preflight is the policy-visible edge for core
;;; behavior, keeping validation, lookup, or projection responsibilities
;;; centralized for callers.
(def (run-config-validate-preflight (config : run-config-state))
  (let (preflight (run-config-preflight config))
    (if (config-preflight-ok? preflight)
      #t
      (raise-control-plane-failure
       'config
       'missing-config-keys
       "missing config keys"
       (config-preflight->alist preflight)
       #t))))

;;; Registry validation lowers through the runner but stops before execution.
;;; Missing task-family or flow-declaration descriptors therefore fail while
;;; the system is still in the Scheme control plane.
(def (run-config-validate-registries (config : run-config-state) flow)
  (runner-validate (run-config->runner config) flow))

;;; The request-only config records adapter envelopes for tests without claiming
;;; to run store or external work.
(def (make-request-only-run-config)
  (make-run-config 'request-only
                   (make-local-eager-strategy)
                   (make-request-only-adapter)
                   '((runtime . request-only))))

;;; The Rust config selects the handoff adapter while Scheme keeps ownership of
;;; declaration, planning, and audit evidence.
(def (make-rust-run-config . maybe-options)
  (let* ((options (if (null? maybe-options) '() (car maybe-options)))
         (command (run-config-option options 'runtime-command #f)))
    (make-run-config 'rust
                     (make-local-eager-strategy)
                     (make-rust-adapter command)
                     (yuanxu-product-field-rows/tail
                      options
                      (runtime 'rust)))))

;;; Lowering config through the existing runner keeps validation behavior
;;; identical for configured and direct execution.
(def (run-config->runner (config : run-config-state))
  (make-runner (run-config-strategy config)
               (run-config-adapter config)
               (run-config-task-registry config)
               (run-config-flow-registry config)))

;;; Runtime ownership is derived from the selected adapter instead of copied
;;; into config options.
(def (run-config-runtime-owner (config : run-config-state))
  (runtime-adapter-name (run-config-adapter config)))

;;; The configured entrypoint mirrors Funflow's run-with-config shape while
;;; reusing the normal runner interpreter and receipt schema.
(def (run-flow-with-config (config : run-config-state) flow input)
  (run-config-validate-preflight config)
  (run-config-validate-registries config flow)
  (runner-run (run-config->runner config) flow input))

;;; Boundary: config requirement collection projection is the policy-visible edge for core
;;; behavior, keeping validation, lookup, or projection responsibilities
;;; centralized for callers.
;; config-requirement-alists
;;   : (forall (requirement row) (-> [requirement] [row]))
;;   : (-> List Alist)
;;   : (-> [ConfigRequirement] [Alist])
;;   | doc m%
;;       Project config requirement objects into ordered boundary alists.
;;
;;       # Examples
;;       ```scheme
;;       (config-requirement-alists '())
;;       ;; => ()
;;       ```
;;     %
(def (config-requirement-alists requirements)
  (using (requirements : :list)
    (map config-requirement->alist requirements)))

(def (missing-config-requirements requirements source)
  (using ((requirements : :list) (source : :list))
    (filter (lambda (requirement)
            (not (config-source-satisfies? source requirement)))
          requirements)))

;;; Literal requirements are already satisfied; file/env requirements are
;;; satisfied only by key presence in their source bucket.
(def (config-source-satisfies? source requirement)
  (using ((source : :list) (requirement : config-requirement))
    (using (requirement :- config-requirement)
    (let ((source-kind (config-requirement-source requirement))
          (key (config-requirement-key requirement)))
      (if (eq? source-kind 'literal)
        #t
        (let (bucket (config-source-bucket source source-kind))
          (if (and bucket
                   (config-source-entry bucket key))
            #t #f)))))))

;;; Boundary: config source ref is the policy-visible edge for core behavior,
;;; keeping validation, lookup, or projection responsibilities centralized for
;;; callers.
(def (config-source-ref source source-kind key)
  (using ((source : :list) (source-kind : :symbol))
    (let* ((bucket (config-source-bucket source source-kind))
         (entry (and bucket (config-source-entry bucket key))))
    (if entry
      (config-source-entry-value entry)
      (raise-missing-config-value source-kind key)))))

(def (config-source-bucket source source-kind)
  (using ((source : :list) (source-kind : :symbol))
    (assoc source-kind source)))

(def (config-source-bucket-entries bucket)
  (using (bucket : :pair)
    (cdr bucket)))

(def (config-source-entry bucket key)
  (using (bucket : :pair)
    (assoc key (config-source-bucket-entries bucket))))

(def (config-source-entry-value entry)
  (using (entry : :pair)
    (cdr entry)))

(def (raise-missing-config-value source-kind key)
  (using (source-kind : :symbol)
    (raise-control-plane-failure
   'config
   'missing-config-keys
   "missing config key"
   (yuanxu-product-field-rows
    (status 'missing)
    (missing
     (list (config-requirement->alist
            (make-config-requirement source-kind key #f)))))
   #t)))
