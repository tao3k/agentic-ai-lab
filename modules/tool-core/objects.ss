;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;;
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Boundary: stable facade for POO tool specs, catalogs, and receipts.

(import :tao3k/agentic-ai-lab/modules/module-authoring/module-config-syntax
        :tao3k/agentic-ai-lab/modules/tool-core/objects-spec
        :tao3k/agentic-ai-lab/modules/tool-core/objects-catalog
        :tao3k/agentic-ai-lab/modules/tool-core/objects-handoff
        :tao3k/agentic-ai-lab/modules/tool-core/objects-receipt
        :tao3k/agentic-ai-lab/modules/tool-core/objects-builtin)

(export +agentic-ai-lab-tool-core-spec-kind+
        +agentic-ai-lab-tool-core-catalog-kind+
        +agentic-ai-lab-tool-core-handoff-manifest-kind+
        +agentic-ai-lab-tool-core-policy-validation-receipt-kind+
        agentic-ai-lab-tool-spec
        agentic-ai-lab-tool-spec?
        agentic-ai-lab-tool-spec-ref
        agentic-ai-lab-tool-spec-tool-kind
        agentic-ai-lab-tool-spec-actions
        agentic-ai-lab-tool-spec-sandbox-required?
        agentic-ai-lab-tool-spec-sandbox-profile-ref
        agentic-ai-lab-tool-spec->alist
        agentic-ai-lab-tool-handoff-manifest
        agentic-ai-lab-tool-handoff-manifest?
        agentic-ai-lab-tool-handoff-manifest->alist
        agentic-ai-lab-tool-catalog
        agentic-ai-lab-tool-catalog?
        agentic-ai-lab-tool-catalog-ref
        agentic-ai-lab-tool-catalog-tool-refs
        agentic-ai-lab-tool-catalog-tool-count
        agentic-ai-lab-tool-catalog-find
        agentic-ai-lab-tool-catalog->alist
        agentic-ai-lab-tool-policy-catalog-validation-receipt
        agentic-ai-lab-tool-policy-catalog-validation-receipt?
        agentic-ai-lab-tool-policy-catalog-validation-receipt-valid?
        agentic-ai-lab-tool-policy-catalog-validation-receipt-diagnostics
        agentic-ai-lab-tool-policy-catalog-validation-receipt->alist
        agentic-ai-lab-tool-core-builtin-read-workspace-file
        agentic-ai-lab-tool-core-builtin-write-workspace-file
        agentic-ai-lab-tool-core-builtin-run-shell-command
        agentic-ai-lab-tool-core-mcp-tool
        agentic-ai-lab-tool-core-default-catalog
        tool-spec
        tool-catalog)

;; : PooToolSpecPrototype
(defpoo-module-config-prototype
  tool-spec
  (slots ((kind +agentic-ai-lab-tool-core-spec-kind+)
          (tool-ref #f)
          (tool-kind 'custom)
          (actions '())
          (input-schema '())
          (output-schema '())
          (runtime-owner "marlin-agent-core")
          (handoff-operation 'tool/custom)
          (sandbox-required? #f)
          (sandbox-profile-ref #f)
          (runtime-backend 'marlin-tool-adapter)
          (metadata '())
          (runtime-executed #f))))

;; : PooToolCatalogPrototype
(defpoo-module-config-prototype
  tool-catalog
  (slots ((kind +agentic-ai-lab-tool-core-catalog-kind+)
          (catalog-ref 'tool-core/catalog)
          (tools '())
          (metadata '())
          (runtime-owner "marlin-agent-core")
          (runtime-executed #f))))
