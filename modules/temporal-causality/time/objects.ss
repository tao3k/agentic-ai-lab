;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;;
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Boundary: temporal value facade; pure constructors live in `func.ss`.
(import (only-in "./func.ss"
                 agentic-ai-lab-temporal-instant
                 agentic-ai-lab-temporal-interval
                 agentic-ai-lab-temporal-axes))

(export agentic-ai-lab-temporal-instant
        agentic-ai-lab-temporal-interval
        agentic-ai-lab-temporal-axes)
