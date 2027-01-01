;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later
(import (only-in :clan/poo/object .def .get object?)
        (only-in "./types.ss" DeveloperScopeContract)
        (only-in :tao3k/agentic-ai-lab/modules/workflow/scenario/configuration/presentation-config
                 agenticAiLabUserConfigPresentation)
        (only-in :tao3k/agentic-ai-lab/modules/workflow/scenario/configuration/declaration-case
                 agenticAiLabDeclarationCase
                 agentic-ai-lab-declaration-case-default-setting-keys
                 agentic-ai-lab-declaration-case-default-module-keys
                 agentic-ai-lab-declaration-case-default-trace-stages))
(export Developer. agenticAiLabRootDeveloperDeclarationCase)

(def (agenticAiLabRootDeveloperDeclarationCase (config :~ object?))
  (agenticAiLabDeclarationCase
   'developer
   "user-interface/scenarios/developer/objects.ss"
   "init.ss"
   "user-interface/custom/my-module/interface.ss"
   config
   (agentic-ai-lab-declaration-case-default-setting-keys)
   (agentic-ai-lab-declaration-case-default-module-keys)
   (agentic-ai-lab-declaration-case-default-trace-stages)))

(.def (Developer. @ (.get DeveloperScopeContract proto) config)
  preview: (agenticAiLabUserConfigPresentation config
             '(surface profile flow-mode loop-strategy sandbox-policy sandbox-backends mode-lock))
  declaration: (agenticAiLabRootDeveloperDeclarationCase config))
