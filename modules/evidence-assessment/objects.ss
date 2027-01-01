;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;;
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Boundary: canonical POO evidence-assessment case prototype.
;;; Invariant: pure constructors and evaluation functions live in `func.ss`.
(import (only-in :clan/poo/object .def))

(export AgenticAILabEvidenceAssessmentCase.)

(.def AgenticAILabEvidenceAssessmentCase.
  kind: 'agentic-ai-lab.evidence-assessment.case
  claims: '()
  steps: '()
  query: #f
  hypotheses: '()
  unresolved: '())
