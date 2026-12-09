;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;;
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Boundary: product descriptor to Core option/schema value projection.
;;; Invariant: option projection returns inspectable POO values only.
;; | PooModuleOptionConfigCandidate = Value
;; | PooModuleOptionSchemaCandidate = Value
;; | PooModuleOptionValidationReceiptCandidate = Value

(import (only-in :clan/poo/mop .new/checked)
        (only-in :clan/poo/object object? .o .all-slots .ref .slot?)
        :tao3k/agentic-ai-lab/modules/module-authoring/module-descriptor
        :tao3k/yuanxu/module-system/projection/option-objects
        (only-in :tao3k/yuanxu/module-system/projection/option-validation
                 yuanxu-module-config-validation-receipts))

(export agentic-ai-lab-module-option-configs
        agentic-ai-lab-module-option-schemas
        agentic-ai-lab-module-option-validation-receipts
        agentic-ai-lab-module-validation-receipts)

;;; Boundary: option ids use the public slot name form.
(def (agentic-ai-lab-module-option-id slot-name)
  (if (symbol? slot-name)
    (symbol->string slot-name)
    slot-name))

;;; Effective runtime Slot descriptors own Type, presence, defaults and constants.
;;; The projection adds module identity; diagnostic metadata stays on the Slot.
(def (agentic-ai-lab-module-schema-from-spec module-id-value option-id-value field-value)
  (using (option-id-value : :string)
    (.new/checked ModuleOptionSchema
    id: option-id-value source-module: module-id-value field: field-value)))

;;; Project final POO fields in their runtime order; receipts add source identity.
(def (agentic-ai-lab-module-option-configs (module :~ object?)) => :list
  (def owner (agentic-ai-lab-module-name module))
  (def config (agentic-ai-lab-module-config module))
  (if (object? config)
    (map (lambda (name)
           (.o id: (agentic-ai-lab-module-option-id name)
               value: (.ref config name)
               source-module: owner
               metadata: '()))
         (.all-slots config))
    '()))

(def (agentic-ai-lab-module-option-schemas (module :~ object?)) => :list
  (def declaration (agentic-ai-lab-module-schemas module))
  (unless (object? declaration)
    (error "module descriptor schemas must be a POO Record object" declaration))
  (let ((owner (agentic-ai-lab-module-name module))
        (slots (.ref declaration 'effective-slots)))
    (map (lambda (name)
           (agentic-ai-lab-module-schema-from-spec
             owner (agentic-ai-lab-module-option-id name) (.ref slots name)))
         (.all-slots slots))))

(def (agentic-ai-lab-module-option-validation-receipts (module :~ object?))
  (def declaration (agentic-ai-lab-module-schemas module))
  (unless (object? declaration)
    (error "module descriptor schemas must be a POO Record object" declaration))
  (def config (agentic-ai-lab-module-config module))
  (def owner (agentic-ai-lab-module-name module))
  (def fields (.ref declaration 'effective-slots))
  (def (field-ref id)
    (and (string? id)
      (let (name (string->symbol id))
        (and (.slot? fields name) (.ref fields name)))))
  ;; Core owns POO Record validation and diagnostic attribution.
  (yuanxu-module-config-validation-receipts declaration field-ref config owner))

;;; Boundary: module validation stays recursive over inline import profiles.
(def (agentic-ai-lab-module-validation-receipts (module :~ object?)) => :list
  (append
   (foldr append
          '()
          (map agentic-ai-lab-module-validation-receipts
               (agentic-ai-lab-module-import-configs (yuanxu-module-imports module))))
   (agentic-ai-lab-module-option-validation-receipts module)))
