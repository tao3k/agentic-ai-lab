;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;;
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Boundary: POO prototypes (with receiver slots `.freeze`, `.derive`,
;;; `.validate`, `.admit`) and Yuanxu Feature refinement for `(sandbox +fanout)`.

(import (only-in :clan/poo/object .def .o object?)
        "func.ss")

(export SandboxClosure.
        FanoutScenario.
        SharedContextBinding.
        BarrierWritebackContract.
        FanoutPlan.
        SandboxFanoutExports
        EnableSandboxFanout)

(.def (SandboxClosure. self [])
  closure-digest: #f
  frozen?: #f
  readonly-inputs: '()
  scope-level: 'readonly-closure
  network-mode: 'blocked
  private-data-present?: #t
  untrusted-input-present?: #t
  external-egress-enabled?: #f
  cpu-budget: 4
  memory-mb-budget: 4096
  timeout-ms: 120000
  acl-epoch: 1
  kv-prefix-digest: "sha256:unset"
  .freeze: (lambda () (sandbox-closure-freeze-value self))
  .derive: (lambda (scenario) (sandbox-derive-attenuated-profile self scenario)))

(.def FanoutScenario.
  scenario-id: "scenario"
  worker-id: "worker-1"
  command: "sh"
  args: '()
  scratch-dir: "/tmp/nono-scratch/worker-1"
  requested-scope-level: 'scratch-only
  requested-network-mode: 'blocked
  requested-cpu-budget: 1
  requested-memory-mb: 1024
  requested-timeout-ms: 60000
  requested-capabilities: '(process-run filesystem-read tmpdir)
  cpu-pin-core: #f)

(.def SharedContextBinding.
  session-id: "session-default"
  base-context-cut: 0
  kv-prefix-digest: "sha256:unset"
  acl-epoch: 1
  disclosure-floor: 'l1-summary
  taint-check-required?: #t)

(.def BarrierWritebackContract.
  schema: +sandbox-barrier-writeback-schema+
  expected-worker-ids: '()
  atomic-commit?: #t
  next-context-cut: 1
  min-disclosure-on-failure: 'l3-defeater
  max-output-tokens-per-worker: 2048)

(.def (FanoutPlan. self [])
  plan-id: "fanout-plan"
  closure: SandboxClosure.
  schedule-mode: 'parallel-matrix
  max-concurrency: 4
  max-process-budget: 8
  scenarios: '()
  shared-context: SharedContextBinding.
  barrier-writeback: BarrierWritebackContract.
  .validate: (lambda () (sandbox-fanout-plan-validate self))
  .admit: (lambda () (sandbox-fanout->marlin-admission-envelope self)))

(def SandboxFanoutExports
  (.o (feature := 'fanout)
      (library := 'tao3k/agentic-ai-lab/modules/sandbox/features/fanout/interface)
      (admission-schema := +sandbox-fanout-admission-schema+)
      (barrier-schema := +sandbox-barrier-writeback-schema+)
      (closure-prototype := SandboxClosure.)
      (scenario-prototype := FanoutScenario.)
      (shared-context-prototype := SharedContextBinding.)
      (barrier-writeback-prototype := BarrierWritebackContract.)
      (plan-prototype := FanoutPlan.)
      (freeze-closure := sandbox-closure-freeze)
      (lethal-trifecta-safe? := sandbox-closure-lethal-trifecta-safe?)
      (derive-attenuated-profile := sandbox-derive-attenuated-profile)
      (attenuation-errors := sandbox-attenuation-errors)
      (validate-fanout-plan := sandbox-fanout-plan-validate)
      (fanout-plan-errors := sandbox-fanout-plan-errors)
      (receipt-admitted? := sandbox-fanout-receipt-admitted?)
      (estimate-token-savings := sandbox-fanout-estimate-token-savings)
      (->marlin-admission-envelope := sandbox-fanout->marlin-admission-envelope)))

(def (EnableSandboxFanout (inherited :~ object?))
  (.o (:: self inherited)
      (fanout := SandboxFanoutExports)))
