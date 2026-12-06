;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Declarative User Configuration: pure POO composition over Yuanxu init.exports.
(import (only-in :clan/poo/object .def .get)
        (only-in :tao3k/agentic-ai-lab/init tao3k/agentic-ai-lab.init.exports))

(export default-agent-control-plane)

(.def (default-agent-control-plane @ [(.get tao3k/agentic-ai-lab.init.exports scenarios control-plane)])
  control: (.get tao3k/agentic-ai-lab.init.exports Profiles langgraph defaults)
  tools: (.get tao3k/agentic-ai-lab.init.exports Profiles tool-calling defaults))
