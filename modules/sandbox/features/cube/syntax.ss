;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;;
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Boundary: quotation macros for CubeSandbox profile rows.

(import :tao3k/agentic-ai-lab/modules/sandbox/core-objects
        "func.ss")

(export agentic-ai-lab-cubeSandbox-profile
        agentic-ai-lab-cubeSandbox-profile-derive
        agentic-ai-lab-cubeSandbox-profiles)

(defrules agentic-ai-lab-cubeSandbox-profile ()
  ((_ name form ...)
   (agentic-ai-lab-cubeSandbox-profile-config 'name '(form ...))))

(defrules agentic-ai-lab-cubeSandbox-profile-derive ()
  ((_ parent name (option ...) form ...)
   (agentic-ai-lab-cubeSandbox-profile-derive-config
    parent 'name '(form ...) '(option ...)))
  ((_ parent name form ...)
   (agentic-ai-lab-cubeSandbox-profile-derive-config
    parent 'name '(form ...) '())))

(defrules agentic-ai-lab-cubeSandbox-profiles ()
  ((_)
   '())
  ((_ profile-clause ...)
   (agentic-ai-lab-sandbox-profile-object-profiles
    agentic-ai-lab-cubeSandbox-profile-config
    agentic-ai-lab-cubeSandbox-profile-derive-config
    profile-clause ...)))
