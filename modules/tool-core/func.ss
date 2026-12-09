;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;;
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Boundary: pure tool-core spec/catalog conversion and validation functions.

(import (only-in :clan/poo/object .ref)
        :tao3k/agentic-ai-lab/modules/module-authoring/module-config-syntax
        :tao3k/agentic-ai-lab/modules/tool-core/objects-spec
        :tao3k/agentic-ai-lab/modules/tool-core/objects-catalog
        :tao3k/agentic-ai-lab/modules/tool-core/objects-handoff
        :tao3k/agentic-ai-lab/modules/tool-core/objects-receipt)

(export tool-catalog-validation
        tool-catalog-validation-row
        agentic-ai-lab-tool-core-poo-spec?
        agentic-ai-lab-tool-core-poo-catalog?
        agentic-ai-lab-tool-core-poo-spec->tool-spec
        agentic-ai-lab-tool-core-poo-catalog->catalog
        agentic-ai-lab-tool-core-poo-config-flags)

(def (tool-catalog-validation validation-id
                              catalog
                              agent-tool-policy
                              hook-tool-policy
                              . maybe-metadata)
  (apply agentic-ai-lab-tool-policy-catalog-validation-receipt
         validation-id
         catalog
         agent-tool-policy
         hook-tool-policy
         maybe-metadata))

(def (tool-catalog-validation-row receipt)
  (agentic-ai-lab-tool-policy-catalog-validation-receipt->alist receipt))

(defpoo-module-config-kind-predicate
  agentic-ai-lab-tool-core-poo-spec?
  +agentic-ai-lab-tool-core-spec-kind+)

(defpoo-module-config-kind-predicate
  agentic-ai-lab-tool-core-poo-catalog?
  +agentic-ai-lab-tool-core-catalog-kind+)

(defpoo-module-config-converter
  agentic-ai-lab-tool-core-poo-spec->tool-spec (spec)
  (constructor agentic-ai-lab-tool-spec)
  (arguments (slot tool-ref)
             (slot tool-kind)
             (slot actions)
             (slot input-schema)
             (slot output-schema)
             (slot runtime-owner)
             (slot handoff-operation)
             (slot sandbox-required?)
             (slot sandbox-profile-ref)
             (slot runtime-backend)
             (slot metadata)))

(def (agentic-ai-lab-tool-core-poo-specs->tool-specs specs)
  (cond
   ((null? specs) '())
   ((pair? specs)
    (cons (agentic-ai-lab-tool-core-poo-spec->tool-spec (car specs))
          (agentic-ai-lab-tool-core-poo-specs->tool-specs (cdr specs))))
   (else
    (error "tool-core POO specs must be a list" specs))))

(defpoo-module-config-converter
  agentic-ai-lab-tool-core-poo-catalog->catalog (catalog specs)
  (constructor agentic-ai-lab-tool-catalog)
  (arguments (slot catalog-ref)
             (value specs)
             (slot metadata)))

(def (agentic-ai-lab-tool-core-poo-config-specs prototypes)
  (using (prototypes : :list)
    (filter agentic-ai-lab-tool-core-poo-spec? prototypes)))

(def (agentic-ai-lab-tool-core-poo-config-catalogs prototypes)
  (using (prototypes : :list)
    (filter agentic-ai-lab-tool-core-poo-catalog? prototypes)))

(def (agentic-ai-lab-tool-core-catalog-manifest spec)
  (using (spec :~ agentic-ai-lab-tool-spec?)
    (agentic-ai-lab-tool-handoff-manifest->alist
     (agentic-ai-lab-tool-handoff-manifest
      (string->symbol
       (string-append
        "tool/request/"
        (symbol->string (agentic-ai-lab-tool-spec-ref spec))))
      spec))))

(def (agentic-ai-lab-tool-core-catalog-manifests/rev specs manifests-rev)
  (using ((specs :- :list) (manifests-rev :- :list))
    (if (null? specs)
      manifests-rev
      (agentic-ai-lab-tool-core-catalog-manifests/rev
       (cdr specs)
       (cons (agentic-ai-lab-tool-core-catalog-manifest (car specs))
             manifests-rev)))))

(def (agentic-ai-lab-tool-core-catalog-manifests catalog)
  (using (catalog :~ agentic-ai-lab-tool-catalog?)
    (reverse
     (agentic-ai-lab-tool-core-catalog-manifests/rev
      (.ref catalog 'tools)
      '()))))

(def (agentic-ai-lab-tool-core-poo-config-flags (prototypes : :list) (user-config : :list)) => :list
  (let* ((specs
          (agentic-ai-lab-tool-core-poo-specs->tool-specs
           (agentic-ai-lab-tool-core-poo-config-specs prototypes)))
         (catalogs (agentic-ai-lab-tool-core-poo-config-catalogs prototypes))
         (catalog
          (if (null? catalogs)
            (agentic-ai-lab-tool-catalog 'tool-core/user specs)
            (agentic-ai-lab-tool-core-poo-catalog->catalog (car catalogs) specs))))
    (list '+catalog
          '+typed-receipts
          '+runtime-manifest
          (cons ':config (list catalog))
          (cons ':tool-catalog catalog)
          (cons ':tool-manifests
                (agentic-ai-lab-tool-core-catalog-manifests catalog))
          (cons ':user-config user-config))))
