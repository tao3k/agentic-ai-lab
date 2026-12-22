;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;;
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

(import (only-in :clan/poo/object .def .o)
        "types.ss" "objects.ss" "func.ss" "config.ss" "time/interface.ss"
        "revisions/interface.ss" "truth-maintenance/interface.ss"
        "conclusions/interface.ss" "trajectory/interface.ss" "impact/interface.ss"
        "evidence/interface.ss" "candidates/types.ss" "candidates/objects.ss" "candidates/func.ss" "admission/interface.ss"
        "applicability/interface.ss" "lifecycle/interface.ss"
        "ascent-exchange.ss")
(export TemporalCausality
        (import: "types.ss")
        (import: "objects.ss")
        (import: "func.ss")
        (import: "config.ss")
        (import: "time/interface.ss")
        (import: "revisions/interface.ss")
        (import: "truth-maintenance/interface.ss")
        (import: "conclusions/interface.ss")
        (import: "trajectory/interface.ss" "impact/interface.ss"
                 "evidence/interface.ss" "candidates/types.ss" "candidates/objects.ss" "candidates/func.ss" "admission/interface.ss"
                 "applicability/interface.ss" "lifecycle/interface.ss"
                 "ascent-exchange.ss"))

(.def TemporalCausality
  identity: 'temporal-causality
  tags: '(temporal causality)
  core:
  (.o scope-contract: TemporalCausalityScopeContract
      exports:
      (.o ascent-exchange: agentic-ai-lab-ascent-exchange
          ascent-event-binding: agentic-ai-lab-ascent-event-binding
          ascent-exchange-solve: agentic-ai-lab-ascent-exchange-solve
          ascent-exchange-verify: agentic-ai-lab-ascent-exchange-verify
          structural-impact-analyze: agentic-ai-lab-structural-impact-analyze
          causal-event-graph: agentic-ai-lab-causal-event-graph
          causal-trajectory-assess: agentic-ai-lab-causal-trajectory-assess
          causal-trajectory-assessment-digest: agentic-ai-lab-causal-trajectory-assessment-digest
          causal-cut: agentic-ai-lab-causal-cut
          temporal-causal-classify: agentic-ai-lab-temporal-causal-classify
          temporal-model: agentic-ai-lab-temporal-model
          temporal-overlapping-model: agentic-ai-lab-temporal-overlapping-model
          temporal-model-replay: agentic-ai-lab-temporal-model-replay
          temporal-model-classify: agentic-ai-lab-temporal-model-classify
          bitemporal-mutation: agentic-ai-lab-bitemporal-mutation
          bitemporal-cone-assess: agentic-ai-lab-bitemporal-cone-assess
          evidence-calibration-spec: agentic-ai-lab-evidence-calibration-spec
          evidence-calibrate: agentic-ai-lab-evidence-calibrate
          evidence-rank-candidates: agentic-ai-lab-evidence-rank-candidates
          solve-causal-tiers: agentic-ai-lab-solve-causal-tiers))
  features: (.o))
