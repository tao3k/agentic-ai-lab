;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Thin heap-fenced Scheme CLI entrypoint for `just check-module-architecture`.
;;; Decodes `user-interface/profiles/module-architecture/module-architecture.json`
;;; via `json-proto-at` + compiled `ModuleArchitectureScope.`.

(import (only-in :clan/poo/object .cc .get .ref)
        (only-in :tao3k/yuanxu/modules/json-schema/json-proto json-proto-at)
        (only-in :tao3k/agentic-ai-lab/modules/ai-agentic-context/features/document/types
                 ModuleArchitectureConfigContract)
        (only-in :tao3k/agentic-ai-lab/modules/ai-agentic-context/features/document/arch-audit-objects
                 ModuleArchitectureScope.))

(export main)

(def (main . args)
  (let* ((workspace (path-normalize (if (pair? args) (car args) ".")))
         (cfg (json-proto-at ModuleArchitectureConfigContract
                             "user-interface/profiles/module-architecture/module-architecture.json"
                             workspace))
         (scope (.cc ModuleArchitectureScope. 'config cfg))
         (receipt ((.get scope audit-workspace) workspace)))
    (displayln "GATE-2-MODULE-ARCHITECTURE: scanned_files=" (.ref receipt 'scanned-files)
               " procedures=" (.ref receipt 'procedures)
               " modules=" (.ref receipt 'modules)
               " primary_readmes=" (.ref receipt 'primary-readmes)
               " exemptions=" (.ref receipt 'exemptions)
               " enforced_violations=" (.ref receipt 'enforced-violations))
    (if (.ref receipt 'passed?)
      (displayln "GATE-2-MODULE-ARCHITECTURE-OK violations=0")
      (begin
        (displayln "VIOLATIONS:")
        (for-each (lambda (v) (displayln "  - " v)) (.ref receipt 'violations))
        (exit 1)))))
