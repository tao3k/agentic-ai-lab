;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;;
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

(import "types.ss")
(export agentic-ai-lab-custom-my-module-identity?)

(def (agentic-ai-lab-custom-my-module-identity? value) => :boolean
  (eq? value +agentic-ai-lab-custom-my-module-identity+))
