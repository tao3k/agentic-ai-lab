;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;;
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Boundary: execution policies package strategy evidence for runtime handoff.
;;; Invariant: policies are immutable snapshots, not schedulers or executors.

(import :tao3k/agentic-ai-lab/modules/funflow/control-plane/strategy
        :tao3k/agentic-ai-lab/modules/funflow/control-plane/projection-syntax)

(export execution-policy make-execution-policy
        execution-policy?
        execution-policy-strategy
        execution-policy-cache-policy
        execution-policy-failure-policy
        execution-policy-capabilities
        execution-policy-frontier
        strategy-execution-policy
        execution-policy->alist
        execution-policy-allows?
        execution-policy-cache-enabled?)

;;; A policy snapshot is the Rust-facing view of strategy metadata at a single
;;; execution frontier.
;; : (-> Strategy CachePolicy FailurePolicy [Symbol] [Id] ExecutionPolicy)
(defstruct execution-policy
  (strategy
   cache-policy
   failure-policy
   capabilities
   frontier)
  transparent: #t
  final: #t)

;;; Strategy-owned metadata is frozen at the runner boundary before an adapter
;;; receives a request, so host runtimes do not need to inspect Scheme objects.
(def (strategy-execution-policy strategy (frontier : :list)) => execution-policy
  (make-execution-policy (strategy-name strategy)
                         (strategy-cache-policy strategy)
                         (strategy-failure-policy strategy)
                         (strategy-capabilities strategy)
                         frontier))

;;; The alist form is the stable request/receipt shape for future Rust
;;; serialization; it intentionally avoids embedding Gerbil structs.
;; : (-> ExecutionPolicy Alist)
(defpoo-core-receipt-projection
  execution-policy->alist (policy)
  (bindings ())
  (fields ((strategy (execution-policy-strategy policy))
           (cache-policy (execution-policy-cache-policy policy))
           (failure-policy (execution-policy-failure-policy policy))
           (capabilities (execution-policy-capabilities policy))
           (frontier (execution-policy-frontier policy)))))

(def (execution-policy-allows? (policy : execution-policy) (capability : :symbol)) => :boolean
  (using (policy :- execution-policy)
    (if (memq capability (execution-policy-capabilities policy)) #t #f)))

(def (execution-policy-cache-enabled? (policy : execution-policy)) => :boolean
  (using (policy :- execution-policy)
    (not (eq? (execution-policy-cache-policy policy) 'no-cache))))
