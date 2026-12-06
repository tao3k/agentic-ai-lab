;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;;
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Boundary: quotation macros for nono sandbox profile rows.

(import :tao3k/agentic-ai-lab/modules/sandbox/core-objects
        "func.ss")

(export agentic-ai-lab-nono-sandbox-profile
        agentic-ai-lab-nono-sandbox-profile-derive
        agentic-ai-lab-nono-sandbox-profiles)

(defrules agentic-ai-lab-nono-sandbox-profile ()
  ((_ name form ...)
   (agentic-ai-lab-nono-sandbox-profile-config 'name '(form ...))))

(defrules agentic-ai-lab-nono-sandbox-profile-derive ()
  ((_ parent name (option ...) form ...)
   (agentic-ai-lab-nono-sandbox-profile-derive-config
    parent 'name '(form ...) '(option ...)))
  ((_ parent name form ...)
   (agentic-ai-lab-nono-sandbox-profile-derive-config
    parent 'name '(form ...) '())))

(defrules agentic-ai-lab-nono-sandbox-profiles ()
  ((_)
   '())
  ((_ profile-clause ...)
   (agentic-ai-lab-sandbox-profile-object-profiles
    agentic-ai-lab-nono-sandbox-profile-config
    agentic-ai-lab-nono-sandbox-profile-derive-config
    profile-clause ...)))
