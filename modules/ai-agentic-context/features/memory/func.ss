;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;;
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Boundary: pure Context Memory Feature spec/catalog conversion functions.

(import (only-in :clan/poo/object .ref)
        :tao3k/agentic-ai-lab/modules/module-authoring/module-config-syntax
        :tao3k/agentic-ai-lab/modules/ai-agentic-context/features/memory/objects-core
        :tao3k/agentic-ai-lab/modules/ai-agentic-context/features/memory/objects-handoff
        :tao3k/agentic-ai-lab/modules/ai-agentic-context/features/memory/objects-catalog
        :tao3k/agentic-ai-lab/modules/ai-agentic-context/features/memory/objects-validation
        :tao3k/agentic-ai-lab/modules/session/durable-policy)

(export memory-catalog-validation-row
        agentic-ai-lab-ai-agentic-context-memory-poo-store-spec?
        agentic-ai-lab-ai-agentic-context-memory-poo-catalog?
        agentic-ai-lab-ai-agentic-context-memory-poo-store-spec->store-spec
        agentic-ai-lab-ai-agentic-context-memory-poo-catalog->catalog
        agentic-ai-lab-ai-agentic-context-memory-prototype-super
        agentic-ai-lab-ai-agentic-context-memory-poo-config-flags)

(def (memory-catalog-validation-row receipt)
  (agentic-ai-lab-memory-policy-catalog-validation-receipt->alist receipt))

(def (agentic-ai-lab-ai-agentic-context-memory-prototype-super (name : :symbol))
  (cond
   ((eq? name 'memory-store-spec) memory-store-spec)
   ((eq? name 'memory-catalog) memory-catalog)
   (else
    (error "unknown Context Memory Feature prototype super" name))))

(defpoo-module-config-kind-predicate
  agentic-ai-lab-ai-agentic-context-memory-poo-store-spec?
  +agentic-ai-lab-ai-agentic-context-memory-store-spec-kind+)

(defpoo-module-config-kind-predicate
  agentic-ai-lab-ai-agentic-context-memory-poo-catalog?
  +agentic-ai-lab-ai-agentic-context-memory-catalog-kind+)

(defpoo-module-config-converter
  agentic-ai-lab-ai-agentic-context-memory-poo-store-spec->store-spec (spec)
  (constructor agentic-ai-lab-memory-store-spec)
  (arguments (slot store-ref)
             (slot store-kind)
             (slot namespace)
             (slot scopes)
             (slot recall-policies)
             (slot commit-policies)
             (slot runtime-owner)
             (slot handoff-operation)
             (slot durable?)
             (slot runtime-backend)
             (slot metadata)))

(def (agentic-ai-lab-ai-agentic-context-memory-poo-store-specs->store-specs specs)
  (cond
   ((null? specs) '())
   ((pair? specs)
    (cons (agentic-ai-lab-ai-agentic-context-memory-poo-store-spec->store-spec (car specs))
          (agentic-ai-lab-ai-agentic-context-memory-poo-store-specs->store-specs
           (cdr specs))))
   (else
    (error "Context Memory Feature POO store specs must be a list" specs))))

(defpoo-module-config-converter
  agentic-ai-lab-ai-agentic-context-memory-poo-catalog->catalog (catalog specs)
  (constructor agentic-ai-lab-memory-catalog)
  (arguments (slot catalog-ref)
             (value specs)
             (slot metadata)))

(def (agentic-ai-lab-ai-agentic-context-memory-poo-config-store-specs prototypes)
  (using (prototypes : :list)
    (filter agentic-ai-lab-ai-agentic-context-memory-poo-store-spec? prototypes)))

(def (agentic-ai-lab-ai-agentic-context-memory-poo-config-catalogs prototypes)
  (using (prototypes : :list)
    (filter agentic-ai-lab-ai-agentic-context-memory-poo-catalog? prototypes)))

(def (agentic-ai-lab-ai-agentic-context-memory-catalog-manifest spec)
  (agentic-ai-lab-memory-handoff-manifest->alist
   (agentic-ai-lab-memory-handoff-manifest
    (string->symbol
     (string-append
      "memory/request/"
      (symbol->string (agentic-ai-lab-memory-store-spec-ref spec))))
    spec)))

(def (agentic-ai-lab-ai-agentic-context-memory-catalog-manifests/rev specs manifests-rev)
  (using ((specs :- :list) (manifests-rev :- :list))
    (if (null? specs)
      manifests-rev
      (agentic-ai-lab-ai-agentic-context-memory-catalog-manifests/rev
       (cdr specs)
       (cons (agentic-ai-lab-ai-agentic-context-memory-catalog-manifest (car specs))
             manifests-rev)))))

(def (agentic-ai-lab-ai-agentic-context-memory-catalog-manifests catalog) => :list
  (reverse
   (agentic-ai-lab-ai-agentic-context-memory-catalog-manifests/rev
    (.ref catalog 'stores)
    '())))

(def (memory-config-payload prototypes user-config)
  (using ((prototypes : :list) (user-config : :list))
    (let* ((store-specs
            (agentic-ai-lab-ai-agentic-context-memory-poo-store-specs->store-specs
             (agentic-ai-lab-ai-agentic-context-memory-poo-config-store-specs prototypes)))
           (catalogs (agentic-ai-lab-ai-agentic-context-memory-poo-config-catalogs prototypes))
           (catalog
            (if (null? catalogs)
              (agentic-ai-lab-memory-catalog 'memory-core/user store-specs)
              (agentic-ai-lab-ai-agentic-context-memory-poo-catalog->catalog
               (car catalogs)
               store-specs))))
      (list '+catalog
            '+typed-receipts
            '+runtime-manifest
            (cons ':config (list catalog))
            (cons ':memory-catalog catalog)
            (cons ':memory-manifests
                  (agentic-ai-lab-ai-agentic-context-memory-catalog-manifests catalog))
            (cons ':user-config user-config)))))

(def (agentic-ai-lab-ai-agentic-context-memory-poo-config-flags (prototypes : :list) (user-config : :list))
  (cons '+memory (memory-config-payload prototypes user-config)))
