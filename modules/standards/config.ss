;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;;
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Boundary: pure declarative configuration defaults for `standards`.
;;; Invariant: prototypes and runtime module objects live in `objects.ss`.
(import (only-in :clan/poo/object .def)
        (only-in "objects.ss"
                 agentic-ai-lab-standard-default-budget
                 agentic-ai-lab-standard-empty-catalog))

(export Config)

(.def Config
  budget: agentic-ai-lab-standard-default-budget
  catalog: agentic-ai-lab-standard-empty-catalog)
