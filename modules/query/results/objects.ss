;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;;
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Boundary: POO query-result prototypes; validated constructors live in func.ss.

(import (only-in :clan/poo/object .o)
        (only-in "func.ss"
                 agentic-ai-lab-query-result-cell-value
                 agentic-ai-lab-query-result-row-value
                 agentic-ai-lab-query-result-set-value))
(export AgenticAILabQueryResultCell. AgenticAILabQueryResultRow.
        AgenticAILabQueryResultSet.
        agentic-ai-lab-query-result-cell-value
        agentic-ai-lab-query-result-row-value
        agentic-ai-lab-query-result-set-value)

(def AgenticAILabQueryResultCell.
  (.o kind: 'agentic-ai-lab.query.result-cell
      semantic-digest: #f field: #f value: #f))
(def AgenticAILabQueryResultRow.
  (.o kind: 'agentic-ai-lab.query.result-row
      semantic-digest: #f identity: #f cells: '()))
(def AgenticAILabQueryResultSet.
  (.o kind: 'agentic-ai-lab.query.result-set
      identity: #f semantic-digest: #f
      query-identity: #f query-version: #f semantic-revision: #f
      result-contract-identity: #f rows: '()
      result-count: 0 result-digest: #f complete?: #f))
