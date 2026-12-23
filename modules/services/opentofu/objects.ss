;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Boundary: OpenTofu POO prototypes; schema/provider/classification functions
;;; live in func.ss.

(import :clan/poo/object
        (only-in "./execution.ss" OpenTofuExecution. NullExecution. opentofu-execution)
        (only-in :tao3k/yuanxu/types/contracts YuanxuContract.)
        "./func.ss" "./source.ss" "./types.ss" "./config.ss"
        (only-in :tao3k/yuanxu/modules/json-schema/config JsonSchemaScope))

(export JsonSchemaScope
        agentic-ai-lab-opentofu-block-contract
        agentic-ai-lab-opentofu-configuration-contract
        agentic-ai-lab-opentofu-configuration-from-types
        agentic-ai-lab-opentofu-normalize-block
        agentic-ai-lab-opentofu-provider-from-directory
        OpenTofuModule.
        OpenTofuScope.
        OpenTofuConfiguration.)

;; The build/environment supplies config; bounded use-module merely binds this
;; lazy receiver. Neither module import nor alias binding reads the artifact.
(.def OpenTofuModule.
  config: OpenTofuProviderConfig
  provider: (opentofu-required-provider (.get config provider-artifact))
  source: (.get provider source)
  types: (.get provider types))

;; A module-level Contract; each admission discovers only the current
;; candidate's names. No SelectedTypes list or whole-catalog compilation.
(.def OpenTofuConfiguration.
  .build-inputs: opentofu-configuration-build-inputs
  modules: (.o)
  types:
  (.o configuration:
      (.cc YuanxuContract. 'identity 'opentofu/configuration
           'value-contract (.get ConfigurationEnvelopeContract value-contract)
           '.classify (cut opentofu-configuration-classify modules <> <>))))

(.def (OpenTofuScope. scope OpenTofuConfiguration.)
  config: Config
  modules: (opentofu-artifact-modules (.get config artifact) OpenTofuModule. OpenTofuProviderConfig)
  ;; Both exports stay lazy while the source publication is still being linked.
  Null: (.o (:: @ NullExecution.)
          message: (let (settings (.get scope config services opentofu Null))
                     (if settings (.get settings message) (.get NullExecution. message)))
          provider: (.get scope modules null provider)
          derivation-command:
          (let (source (.get scope config source))
            (and source (.slot? source 'expression) (string? (.get source expression))
                 (.slot? source 'config) (.get source config instantiate))))
  types: =>.+ (.o config: OpenTofuConfigContract
                  Services: ServicesContract OpenTofu: OpenTofuContract
                  Null: (execution-admission (.get scope Null provider types resources null_resource)))
  prototypes: (.o provider: OpenTofuModule. configuration: OpenTofuConfiguration.
                   execution: OpenTofuExecution.)
  execution: opentofu-execution
  schema: (.o type: agentic-ai-lab-opentofu-cty->schema block: agentic-ai-lab-opentofu-block->schema)
  normalize: agentic-ai-lab-opentofu-normalize-block
  configuration-from-types: agentic-ai-lab-opentofu-configuration-from-types
  provider-from-directory: agentic-ai-lab-opentofu-provider-from-directory)
