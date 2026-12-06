;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Product-owned selection; Core prepares sources without runtime activation.
(import (only-in :tao3k/yuanxu/lang yuanxu!))
(yuanxu!
  :test-independent-dirs
  ("contribution" "fixtures" "harness" "integration" "library" "model-study"
   "module-system-poo-performance-test-support" "performance" "qualification"
   "research" "scenarios" "support")
  require-owner-tests?: #t
  :load-modules "./modules" mode: auto export: ModulesSource :test-dir "./t"
  (ai-agentic-context +memory +document)
  (gitops +worktrunk)
  (sandbox +nono +docker +cube +fanout)
  (my-module @ "./user-interface/custom/my-module")
  :load-modules "./modules/c-abi" mode: auto mount: CAbi
  :load-modules "./scenarios" mode: explicit mount: scenarios :test-dir "./t"
  (null)
  (aws-validation)
  (aws)
  (developer @ "./user-interface/scenarios/developer")
  (control-plane @ "./user-interface/scenarios/control-plane")
  (langchain @ "./user-interface/scenarios/langchain")
  (langgraph @ "./user-interface/scenarios/langgraph")
  (crewai @ "./user-interface/scenarios/crewai")
  (tool-calling-agent-loop @ "./user-interface/scenarios/tool-calling-agent-loop")
  :load-modules "./user-interface/profiles" mode: explicit mount: Profiles :test-dir "./t"
  (sandbox)
  (document)
  (module-readme)
  (module-architecture)
  (repo-contracts)
  (langchain)
  (langgraph)
  (crewai)
  (tool-calling)
  :load-modules (from: :tao3k/yuanxu/init ModulesSource)
  mode: explicit mount: YuanxuModules
  (json-schema))
