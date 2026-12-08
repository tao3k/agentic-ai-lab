;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

(import (only-in :clan/poo/object .def .o)
        "types.ss" "objects.ss" "func.ss" "config.ss"
        "evidence-chain-frontier.ss" "hypothesis-governance-base.ss"
        "hypothesis-branch-matrix.ss"
        "hypothesis-journal-projection.ss" "hypothesis-observation-reseal.ss"
        "hypothesis-counterfactual-fork.ss" "hypothesis-decision-tree.ss"
        "hypothesis-tree-cursor.ss"
        "hypothesis-handover-envelope.ss"
        "hypothesis-handoff-redemption.ss"
        "hypothesis-audit-archive.ss"
        "hypothesis-audit-verifier.ss"
        "hypothesis-audit-seal-quorum.ss"
        "hypothesis-audit-certificate.ss"
        "hypothesis-audit-crl.ss"
        "hypothesis-audit-crl-chain.ss"
        "hypothesis-audit-crl-checkpoint.ss"
        "hypothesis-audit-crl-relay.ss")
(export EvidenceAssessment
        (import: "types.ss")
        (import: "objects.ss")
        (import: "func.ss")
        (import: "config.ss")
        (import: "evidence-chain-frontier.ss")
        (import: "hypothesis-governance-base.ss")
        (import: "hypothesis-branch-matrix.ss")
        (import: "hypothesis-journal-projection.ss")
        (import: "hypothesis-observation-reseal.ss")
        (import: "hypothesis-counterfactual-fork.ss")
        (import: "hypothesis-decision-tree.ss")
        (import: "hypothesis-tree-cursor.ss")
        (import: "hypothesis-handover-envelope.ss")
        (import: "hypothesis-handoff-redemption.ss")
        (import: "hypothesis-audit-archive.ss")
        (import: "hypothesis-audit-verifier.ss")
        (import: "hypothesis-audit-seal-quorum.ss")
        (import: "hypothesis-audit-certificate.ss")
        (import: "hypothesis-audit-crl.ss")
        (import: "hypothesis-audit-crl-chain.ss")
        (import: "hypothesis-audit-crl-checkpoint.ss")
        (import: "hypothesis-audit-crl-relay.ss"))

(.def EvidenceAssessment
  identity: 'evidence-assessment
  tags: '(evidence assessment reasoning)
  core: (.o scope-contract: EvidenceAssessmentScope
            exports: (.o library: 'tao3k/agentic-ai-lab/modules/evidence-assessment/interface
                         Case.: AgenticAILabEvidenceAssessmentCase.
                         reference: agentic-ai-lab-evidence-reference
                         claim: agentic-ai-lab-evidence-claim
                         step: agentic-ai-lab-evidence-step
                         hypothesis: agentic-ai-lab-evidence-hypothesis
                         branch: agentic-ai-lab-evidence-branch
                         evaluate: agentic-ai-lab-evidence-assessment-evaluate
                         hypothesis-result: agentic-ai-lab-evidence-hypothesis-result
                         explore: agentic-ai-lab-evidence-assessment-explore))
  features: (.o))
