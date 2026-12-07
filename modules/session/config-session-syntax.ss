;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;;
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Boundary: config-session syntax aggregates the session module macro facade
;;; while keeping category/module configuration separate from runtime state.
;;; Invariant: this owner must preserve the compact init/config shape expected
;;; by the module loader.
(import :tao3k/agentic-ai-lab/modules/session/config-session-runtime
        :tao3k/agentic-ai-lab/modules/session/config-session-syntax-core
        :tao3k/agentic-ai-lab/modules/session/config-session-syntax-communication
        :tao3k/agentic-ai-lab/modules/session/config-session-syntax-selector
        :tao3k/agentic-ai-lab/modules/session/config-session-syntax-materialization
        :tao3k/agentic-ai-lab/modules/session/config-session-syntax-agent-node)

(export (import: :tao3k/agentic-ai-lab/modules/session/config-session-runtime)
        (import: :tao3k/agentic-ai-lab/modules/session/config-session-syntax-core)
        (import: :tao3k/agentic-ai-lab/modules/session/config-session-syntax-communication)
        (import: :tao3k/agentic-ai-lab/modules/session/config-session-syntax-selector)
        (import: :tao3k/agentic-ai-lab/modules/session/config-session-syntax-materialization)
        (import: :tao3k/agentic-ai-lab/modules/session/config-session-syntax-agent-node))
