;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;;
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Boundary: POO ObjectContracts (.new/checked) and domain types for
;;; `(sandbox +fanout)` (RFC 40.186).
;;; Invariant: pure declarative types; zero OS process or filesystem execution.

(import (only-in :clan/poo/object .cc .ref .slot? object?)
        (only-in :clan/poo/type Bool List OrFalse Record String Symbol Type. define-type))

(export NonemptyString
        NonnegativeInteger
        PositiveInteger
        SandboxScheduleMode
        SandboxNetworkPolicyMode
        SandboxFilesystemScopeLevel
        SandboxDisclosureLevel
        SandboxClosureContract
        AttenuatedChildProfileContract
        FanoutScenarioContract
        SharedContextBindingContract
        BarrierWritebackContract
        FanoutPlanContract
        SandboxFanoutFeatureContract)

(define-type (NonemptyString @ Type.)
  identity: 'sandbox/fanout/nonempty-string
  .element?: (lambda (v) (and (string? v) (> (string-length v) 0))))

(define-type (NonnegativeInteger @ Type.)
  identity: 'sandbox/fanout/nonnegative-integer
  .element?: (lambda (v) (and (exact-integer? v) (>= v 0))))

(define-type (PositiveInteger @ Type.)
  identity: 'sandbox/fanout/positive-integer
  .element?: (lambda (v) (and (exact-integer? v) (> v 0))))

(define-type (SandboxScheduleMode @ Type.)
  identity: 'sandbox/fanout/schedule-mode
  .element?: (lambda (v) (and (memq v '(parallel-matrix serialized-pinned)) #t)))

(define-type (SandboxNetworkPolicyMode @ Type.)
  identity: 'sandbox/fanout/network-policy-mode
  .element?: (lambda (v) (and (memq v '(blocked proxy-only allow-all)) #t)))

(define-type (SandboxFilesystemScopeLevel @ Type.)
  identity: 'sandbox/fanout/filesystem-scope-level
  .element?: (lambda (v)
               (and (memq v '(scratch-only readonly-closure project-workspace host-unrestricted))
                    #t)))

(define-type (SandboxDisclosureLevel @ Type.)
  identity: 'sandbox/fanout/disclosure-level
  .element?: (lambda (v)
               (and (memq v '(l0-digest l1-summary l2-structured l3-defeater l4-raw))
                    #t)))

(def SandboxClosureContract
  (.cc (Record closure-digest: [(OrFalse NonemptyString) optional: #t]
               frozen?: [Bool]
               readonly-inputs: [(List NonemptyString)]
               scope-level: [SandboxFilesystemScopeLevel]
               network-mode: [SandboxNetworkPolicyMode]
               private-data-present?: [Bool]
               untrusted-input-present?: [Bool]
               external-egress-enabled?: [Bool]
               cpu-budget: [PositiveInteger]
               memory-mb-budget: [PositiveInteger]
               timeout-ms: [PositiveInteger]
               acl-epoch: [NonnegativeInteger]
               kv-prefix-digest: [NonemptyString])
       identity: 'sandbox/fanout/closure))

(def AttenuatedChildProfileContract
  (.cc (Record worker-id: [NonemptyString]
               parent-closure-digest: [NonemptyString]
               scope-level: [SandboxFilesystemScopeLevel]
               network-mode: [SandboxNetworkPolicyMode]
               scratch-dir: [NonemptyString]
               cpu-budget: [PositiveInteger]
               memory-mb-budget: [PositiveInteger]
               timeout-ms: [PositiveInteger]
               capabilities: [(List Symbol)]
               attenuation-verified?: [Bool])
       identity: 'sandbox/fanout/attenuated-child-profile))

(def FanoutScenarioContract
  (.cc (Record scenario-id: [NonemptyString]
               worker-id: [NonemptyString]
               command: [NonemptyString]
               args: [(List String)]
               scratch-dir: [NonemptyString]
               requested-scope-level: [SandboxFilesystemScopeLevel]
               requested-network-mode: [SandboxNetworkPolicyMode]
               requested-cpu-budget: [PositiveInteger]
               requested-memory-mb: [PositiveInteger]
               requested-timeout-ms: [PositiveInteger]
               requested-capabilities: [(List Symbol)]
               cpu-pin-core: [(OrFalse NonnegativeInteger)])
       identity: 'sandbox/fanout/scenario))

(def SharedContextBindingContract
  (.cc (Record session-id: [NonemptyString]
               base-context-cut: [NonnegativeInteger]
               kv-prefix-digest: [NonemptyString]
               acl-epoch: [NonnegativeInteger]
               disclosure-floor: [SandboxDisclosureLevel]
               taint-check-required?: [Bool])
       identity: 'sandbox/fanout/shared-context-binding))

(def BarrierWritebackContract
  (.cc (Record schema: [Symbol]
               expected-worker-ids: [(List NonemptyString)]
               atomic-commit?: [Bool]
               next-context-cut: [PositiveInteger]
               min-disclosure-on-failure: [SandboxDisclosureLevel]
               max-output-tokens-per-worker: [PositiveInteger])
       identity: 'sandbox/fanout/barrier-writeback-contract))

(def FanoutPlanContract
  (.cc (Record plan-id: [NonemptyString]
               closure: [SandboxClosureContract]
               schedule-mode: [SandboxScheduleMode]
               max-concurrency: [PositiveInteger]
               max-process-budget: [PositiveInteger]
               scenarios: [(List FanoutScenarioContract)]
               shared-context: [SharedContextBindingContract]
               barrier-writeback: [BarrierWritebackContract])
       identity: 'sandbox/fanout/plan))

(define-type (SandboxFanoutFeatureContract @ Type.)
  identity: 'sandbox/fanout-feature
  .element?: (lambda (scope)
               (and (object? scope)
                    (.slot? scope 'fanout)
                    (object? (.ref scope 'fanout))
                    (.slot? (.ref scope 'fanout) 'freeze-closure)
                    (procedure? (.ref (.ref scope 'fanout) 'freeze-closure)))))
