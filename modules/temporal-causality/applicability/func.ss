;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

(import (only-in :clan/poo/object .ref)
        (only-in :tao3k/agentic-ai-lab/modules/temporal-causality/admission/interface
                 agentic-ai-lab-temporal-family-admission-replay
                 agentic-ai-lab-temporal-source-snapshot-replay))

(import (only-in :clan/poo/object .o)
        (only-in :clan/poo/type validate)
        (only-in :tao3k/agentic-ai-lab/modules/temporal-causality/applicability/types
                 AgenticAILabTemporalFamilyApplicability))

(export agentic-ai-lab-temporal-family-applicability-value)

(export agentic-ai-lab-temporal-family-applicability)

(def (agentic-ai-lab-temporal-family-applicability-value admission original current status-value)
  (validate AgenticAILabTemporalFamilyApplicability
    (.o kind: 'agentic-ai-lab.temporal-causality.family-applicability.v1
        admission-digest: admission original-source-digest: original
        current-source-digest: current status: status-value
        runtime-executed?: #f source-authenticated?: #f action-authorized?: #f)))

(def (agentic-ai-lab-temporal-family-applicability admission current-source)
  (let* ((original (agentic-ai-lab-temporal-family-admission-replay admission))
         (current (agentic-ai-lab-temporal-source-snapshot-replay current-source)))
    (unless (equal? (.ref (.ref original 'source) 'identity) (.ref current 'identity))
      (error "applicability requires the same logical source"))
    (agentic-ai-lab-temporal-family-applicability-value
     (.ref original 'semantic-digest) (.ref original 'source-digest)
     (.ref current 'semantic-digest)
     (if (equal? (.ref original 'source-digest) (.ref current 'semantic-digest))
       'current 'stale))))
