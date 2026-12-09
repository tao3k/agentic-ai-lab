;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;;
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Boundary: formal contract qualification for `(sandbox +nono +fanout)` (RFC 40.186).
;;; Exercises POO `(.def (Name @ Prototype.) ...)` declarations, MOP `.defgeneric`/`.defmethod`
;;; schedule-mode dispatch, POO `.new/checked` contracts, and fail-closed safety invariants.

(import :std/test
        (only-in :clan/poo/object .call .cc .def .o .ref)
        (only-in :clan/poo/mop .new/checked)
        (only-in :tao3k/yuanxu/observability/testing-case yuanxu-test-case)
        :tao3k/agentic-ai-lab/modules/sandbox/features/fanout/types
        :tao3k/agentic-ai-lab/modules/sandbox/features/fanout/objects
        :tao3k/agentic-ai-lab/modules/sandbox/features/fanout/func)

(export sandbox-fanout-closure-test)

(.def (SmokeClosureSpec. @ SandboxClosure.)
  readonly-inputs: '("/nix/store/demo-toolchain" "/workspace/repo")
  scope-level: 'readonly-closure
  network-mode: 'blocked
  private-data-present?: #t
  untrusted-input-present?: #t
  external-egress-enabled?: #f
  cpu-budget: 4
  memory-mb-budget: 4096
  timeout-ms: 120000
  acl-epoch: 7
  kv-prefix-digest: "sha256:shared-ctx-prefix-v1")

(def BaseSmokeClosure.
  (sandbox-closure-freeze SmokeClosureSpec.))

(def (make-scenario id worker-id scratch-dir . maybe-core)
  (.new/checked FanoutScenarioContract
    (scenario-id := id)
    (worker-id := worker-id)
    (command := "cargo")
    (args := (list "test" "--test" id))
    (scratch-dir := scratch-dir)
    (requested-scope-level := 'scratch-only)
    (requested-network-mode := 'blocked)
    (requested-cpu-budget := 1)
    (requested-memory-mb := 1024)
    (requested-timeout-ms := 60000)
    (requested-capabilities := '(process-run filesystem-read tmpdir))
    (cpu-pin-core := (if (null? maybe-core) #f (car maybe-core)))))

(.def (SmokeSharedContext. @ SharedContextBinding.)
  session-id: "sess-smoke-01"
  base-context-cut: 10
  kv-prefix-digest: (.ref BaseSmokeClosure. 'kv-prefix-digest)
  acl-epoch: (.ref BaseSmokeClosure. 'acl-epoch)
  disclosure-floor: 'l1-summary
  taint-check-required?: #t)

(.def (SmokeBarrier. @ BarrierWritebackContract.)
  expected-worker-ids: '("worker-1" "worker-2" "worker-3" "worker-4" "worker-5")
  atomic-commit?: #t
  next-context-cut: 11
  min-disclosure-on-failure: 'l3-defeater)

(.def (SmokeMatrixPlan. @ FanoutPlan.)
  plan-id: "smoke-matrix-5x"
  closure: BaseSmokeClosure.
  schedule-mode: 'parallel-matrix
  max-concurrency: 5
  max-process-budget: 8
  scenarios: (list (make-scenario "smoke-1" "worker-1" "/tmp/nono/w1")
                   (make-scenario "smoke-2" "worker-2" "/tmp/nono/w2")
                   (make-scenario "smoke-3" "worker-3" "/tmp/nono/w3")
                   (make-scenario "smoke-4" "worker-4" "/tmp/nono/w4")
                   (make-scenario "smoke-5" "worker-5" "/tmp/nono/w5"))
  shared-context: SmokeSharedContext.
  barrier-writeback: SmokeBarrier.)

(def sandbox-fanout-closure-test
  (test-suite "Sandbox +fanout declarative closure & SharedContext contracts"
    (yuanxu-test-case "freezes deterministic closure digest via POO .def + .freeze and denies Lethal Trifecta"
      (let ((c2 (.call (.cc SmokeClosureSpec.
                            readonly-inputs: '("/workspace/repo" "/nix/store/demo-toolchain"))
                       .freeze)))
        (check-equal? (.ref BaseSmokeClosure. 'frozen?) #t)
        (check-equal? (.ref BaseSmokeClosure. 'closure-digest) (.ref c2 'closure-digest))
        (check-equal? (sandbox-closure-lethal-trifecta-safe? BaseSmokeClosure.) #t))
      ;; POO Contract rejects invalid network mode at .new/checked time
      (check-exception
       (.new/checked SandboxClosureContract
         (closure-digest := #f)
         (frozen? := #f)
         (readonly-inputs := '("/workspace/repo"))
         (scope-level := 'readonly-closure)
         (network-mode := 'invalid-mode)
         (private-data-present? := #t)
         (untrusted-input-present? := #t)
         (external-egress-enabled? := #f)
         (cpu-budget := 4)
         (memory-mb-budget := 4096)
         (timeout-ms := 120000)
         (acl-epoch := 1)
         (kv-prefix-digest := "sha256:bad"))
       true)
      ;; Negative control: private + untrusted + external egress MUST fail closed
      (let ((unsafe (.cc SmokeClosureSpec.
                         network-mode: 'allow-all
                         external-egress-enabled?: #t)))
        (check-equal? (sandbox-closure-lethal-trifecta-safe? unsafe) #f)
        (check-exception (sandbox-closure-freeze unsafe) true)))

    (yuanxu-test-case "enforces fail-closed monotonic capability attenuation"
      (let* ((good (make-scenario "ok" "worker-ok" "/tmp/nono/ok"))
             (attenuated (.call BaseSmokeClosure. .derive good)))
        (check-equal? (.ref attenuated 'attenuation-verified?) #t)
        (check-equal? (.ref attenuated 'parent-closure-digest) (.ref BaseSmokeClosure. 'closure-digest))
        ;; Scope widening denied
        (check-exception
         (.call BaseSmokeClosure. .derive (.cc good requested-scope-level: 'project-workspace))
         true)
        ;; Network widening denied
        (check-exception
         (.call BaseSmokeClosure. .derive (.cc good requested-network-mode: 'proxy-only))
         true)
        ;; CPU / memory / timeout widening denied
        (check-exception
         (.call BaseSmokeClosure. .derive (.cc good requested-cpu-budget: 8))
         true)
        (check-exception
         (.call BaseSmokeClosure. .derive (.cc good requested-memory-mb: 8192))
         true)
        (check-exception
         (.call BaseSmokeClosure. .derive (.cc good requested-timeout-ms: 240000))
         true)))

    (yuanxu-test-case "validates parallel-matrix vs serialized-pinned via MOP .defmethod and emits Marlin envelope"
      (let ((envelope (sandbox-fanout-admit SmokeMatrixPlan.)))
        (check-equal? (.ref envelope 'schema) +sandbox-fanout-admission-schema+)
        (check-equal? (.ref envelope 'schedule-mode) 'parallel-matrix)
        (check-equal? (.ref envelope 'next-context-cut) 11)
        (check-equal? (length (.ref envelope 'workers)) 5)
        ;; Negative control: shared writable scratch dir forbidden
        (check-exception
         (sandbox-fanout-validate
          (.cc SmokeMatrixPlan.
               scenarios: (list (make-scenario "a" "w1" "/tmp/shared")
                                (make-scenario "b" "w2" "/tmp/shared"))
               barrier-writeback: (.cc SmokeBarrier. expected-worker-ids: '("w1" "w2"))))
         true)
        ;; Negative control: serialized-pinned with concurrency > 1 MUST fail closed
        (check-exception
         (sandbox-fanout-validate
          (.cc SmokeMatrixPlan.
               schedule-mode: 'serialized-pinned
               max-concurrency: 2
               scenarios: (list (make-scenario "b1" "w1" "/tmp/b1" 0)
                                (make-scenario "b2" "w2" "/tmp/b2" 0))
               barrier-writeback: (.cc SmokeBarrier. expected-worker-ids: '("w1" "w2"))))
         true)
        ;; Valid serialized-pinned benchmark sweep (concurrency = 1, explicit core pin)
        (.def (BenchSweepPlan. @ SmokeMatrixPlan.)
          plan-id: "bench-sweep-pinned"
          schedule-mode: 'serialized-pinned
          max-concurrency: 1
          scenarios: (list (make-scenario "bench-1" "w1" "/tmp/b1" 2)
                           (make-scenario "bench-2" "w2" "/tmp/b2" 2))
          barrier-writeback: (.cc SmokeBarrier. expected-worker-ids: '("w1" "w2")))
        (let ((bench-env (.call BenchSweepPlan. .admit)))
          (check-equal? (.ref bench-env 'schedule-mode) 'serialized-pinned)
          (check-equal? (.ref bench-env 'max-concurrency) 1))))

    (yuanxu-test-case "gates SharedContext barrier writeback on ACL epoch, taint, and L3 failure floor"
      (check-equal?
       (sandbox-fanout-receipt-admitted?
        SmokeSharedContext. SmokeBarrier.
        (.o (worker-id := "worker-1") (acl-epoch := 7) (tainted? := #f)
            (status := 'passed) (disclosure-level := 'l1-summary)))
       #t)
      (check-equal?
       (sandbox-fanout-receipt-admitted?
        SmokeSharedContext. SmokeBarrier.
        (.o (worker-id := "worker-1") (acl-epoch := 6) (tainted? := #f)
            (status := 'passed) (disclosure-level := 'l1-summary)))
       #f)
      (check-equal?
       (sandbox-fanout-receipt-admitted?
        SmokeSharedContext. SmokeBarrier.
        (.o (worker-id := "worker-1") (acl-epoch := 7) (tainted? := #t)
            (status := 'passed) (disclosure-level := 'l1-summary)))
       #f)
      (check-equal?
       (sandbox-fanout-receipt-admitted?
        SmokeSharedContext. SmokeBarrier.
        (.o (worker-id := "worker-2") (acl-epoch := 7) (tainted? := #f)
            (status := 'failed) (disclosure-level := 'l1-summary)))
       #f)
      (check-equal?
       (sandbox-fanout-receipt-admitted?
        SmokeSharedContext. SmokeBarrier.
        (.o (worker-id := "worker-2") (acl-epoch := 7) (tainted? := #f)
            (status := 'failed) (disclosure-level := 'l3-defeater)))
       #t))

    (yuanxu-test-case "computes linear token savings from shared KV prefix across N workers"
      (let ((savings (sandbox-fanout-estimate-token-savings 6 40000 500)))
        (check-equal? (.ref savings 'naive-input-tokens) 240000)
        (check-equal? (.ref savings 'shared-input-tokens) 43000)
        (check-equal? (.ref savings 'tokens-saved) 197000)
        (check-equal? (> (.ref savings 'linear-savings-ratio) 0.82) #t)))))
