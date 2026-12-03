;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;;
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Boundary: flow declaration descriptors and registry metadata.
;;; Invariant: this owner does not define flow record classes or execute tasks.

(import :tao3k/yuanxu/composition/roles
        (only-in :clan/poo/object .@ object?)
        :tao3k/agentic-ai-lab/modules/funflow/control-plane/projection-syntax
        :tao3k/agentic-ai-lab/modules/funflow/control-plane/roles
        :tao3k/agentic-ai-lab/modules/funflow/control-plane/failure
        :tao3k/agentic-ai-lab/modules/funflow/control-plane/task
        :tao3k/yuanxu/object/role-syntax)

(export make-flow-declaration-descriptor
        flow-declaration-descriptor?
        flow-declaration-descriptor-prototype
        make-flow-declaration-registry
        flow-declaration-registry?
        flow-declaration-registry-prototype
        default-flow-declaration-registry
        flow-declaration-registry-name
        flow-declaration-registry-descriptors
        flow-declaration-registry-extend
        task-flow-descriptor
        sequential-flow-descriptor
        branch-flow-descriptor
        empty-flow-descriptor
        flow-declaration-descriptors
        flow-declaration-name
        flow-declaration-kind
        flow-declaration-planner
        flow-extension-policy
        flow-declaration-capability
        flow-declaration-for-kind-in)

;;; Flow descriptors are POO declaration metadata: they select planning policy
;;; without changing the stable flow record or running any task.
;; : (-> Unit FlowDeclarationDescriptorPrototype)
(def flow-declaration-descriptor-prototype
  (poo-core-role-object
   (slots ((kind 'flow-declaration)
           (planner 'linear-dag)
           (extension-policy 'descriptor-prototype)))
   (supers flow-role)))

;;; Descriptor supers are a pair-tree on purpose: gerbil-poo flattens supers
;;; before C4 linearization, so extension descriptors can add role parents
;;; without this module reimplementing inheritance order.
(def (flow-declaration-descriptor-supers role-supers)
  (using (role-supers : :list)
    (cons flow-declaration-descriptor-prototype role-supers)))

;;; Boundary: make flow declaration descriptor is the policy-visible edge for
;;; core behavior, keeping validation, lookup, or projection responsibilities
;;; centralized for callers.
(def (make-flow-declaration-descriptor descriptor-name descriptor-kind descriptor-planner descriptor-extension-policy . maybe-role-supers)
  (using ((descriptor-name : :symbol)
          (descriptor-kind : :symbol)
          (descriptor-planner : :symbol)
          (descriptor-extension-policy : :symbol))
    (let (role-supers (if (null? maybe-role-supers) '() (car maybe-role-supers)))
      (poo-core-role-object
       (slots ((name descriptor-name)
               (declaration-kind descriptor-kind)
               (planner descriptor-planner)
               (extension-policy descriptor-extension-policy)
               (responsibility
                (list 'flow-declaration descriptor-kind descriptor-planner))))
       (supers (flow-declaration-descriptor-supers role-supers))))))

(def (flow-declaration-descriptor? descriptor) => :boolean
  (if (and (object? descriptor)
           (eq? (.@ descriptor kind) 'flow-declaration))
    #t #f))

;;; Flow declaration registries are immutable extension bundles. Strategy code
;;; can consume a registry without knowing which module contributed descriptors.
;; : (-> Unit FlowDeclarationRegistryPrototype)
(def flow-declaration-registry-prototype
  (poo-core-role-object
   (slots ((kind 'flow-declaration-registry)
           (descriptors '())
           (extension-policy 'immutable-registry)))
   (supers flow-role)))

(def (make-flow-declaration-registry (registry-name : :symbol) (registry-descriptors : :list))
  (poo-core-role-object
   (slots ((name registry-name)
           (descriptors registry-descriptors)
           (responsibility
            (list 'flow-declaration-registry registry-name))))
   (supers flow-declaration-registry-prototype)))

(def (flow-declaration-registry? registry) => :boolean
  (if (and (object? registry)
           (eq? (.@ registry kind) 'flow-declaration-registry))
    #t #f))

(def (flow-declaration-registry-name (registry :~ flow-declaration-registry?))
  (.@ registry name))

(def (flow-declaration-registry-descriptors (registry :~ flow-declaration-registry?))
  (.@ registry descriptors))

(def (flow-declaration-registry-extend (registry :~ flow-declaration-registry?)
                                       (descriptor :~ flow-declaration-descriptor?))
  (make-flow-declaration-registry
   (flow-declaration-registry-name registry)
   (append (flow-declaration-registry-descriptors registry)
           (list descriptor))))

;; : (-> Unit FlowDeclarationDescriptor)
(def task-flow-descriptor
  (make-flow-declaration-descriptor 'task-flow 'task 'linear-dag 'closed
                                    (list task-role)))

;; : (-> Unit FlowDeclarationDescriptor)
(def sequential-flow-descriptor
  (make-flow-declaration-descriptor 'sequential-flow 'sequential 'linear-dag 'composable))

;; : (-> Unit FlowDeclarationDescriptor)
(def branch-flow-descriptor
  (make-flow-declaration-descriptor 'branch-flow 'branch 'linear-dag 'parallelizable
                                    (list branch-role)))

;; : (-> Unit FlowDeclarationDescriptor)
(def empty-flow-descriptor
  (make-flow-declaration-descriptor 'empty-flow 'empty 'linear-dag 'identity))

;; : (-> Unit FlowDeclarationRegistry)
(def default-flow-declaration-registry
  (make-flow-declaration-registry
   'default-flow-declarations
   (list task-flow-descriptor
         sequential-flow-descriptor
         branch-flow-descriptor
         empty-flow-descriptor)))

;; : (-> Unit [FlowDeclarationDescriptor])
(def flow-declaration-descriptors
  (flow-declaration-registry-descriptors default-flow-declaration-registry))

(def (flow-declaration-name (descriptor :~ flow-declaration-descriptor?))
  (.@ descriptor name))

(def (flow-declaration-kind (descriptor :~ flow-declaration-descriptor?))
  (.@ descriptor declaration-kind))

(def (flow-declaration-planner (descriptor :~ flow-declaration-descriptor?))
  (.@ descriptor planner))

(def (flow-extension-policy (descriptor :~ flow-declaration-descriptor?))
  (.@ descriptor extension-policy))

(def (flow-declaration-capability (descriptor :~ flow-declaration-descriptor?) (slot : :symbol) default)
  (role-slot/default descriptor slot default))

;;; Boundary: find flow declaration is the policy-visible edge for core
;;; behavior, keeping validation, lookup, or projection responsibilities
;;; centralized for callers.
(def (find-flow-declaration kind descriptors)
  (using ((kind : :symbol) (descriptors :- :list))
    (cond
   ((null? descriptors) #f)
   ((eq? kind (flow-declaration-kind (car descriptors))) (car descriptors))
   (else (find-flow-declaration kind (cdr descriptors))))))

;;; Boundary: flow declaration for kind in is the policy-visible edge for core
;;; behavior, keeping validation, lookup, or projection responsibilities
;;; centralized for callers.
;; : (-> FlowDeclarationRegistry Symbol Alist)
(defpoo-core-receipt-projection
  unknown-flow-declaration-detail (registry kind)
  (bindings ())
  (fields ((registry (flow-declaration-registry-name registry))
           (kind kind))))

(def (flow-declaration-for-kind-in (registry :~ flow-declaration-registry?) (kind : :symbol))
  (let ((descriptor (find-flow-declaration
                     kind
                     (flow-declaration-registry-descriptors registry))))
    (if descriptor
      descriptor
      (raise-control-plane-failure
       'flow-registry
       'unknown-flow-declaration
       "unknown flow declaration kind"
       (unknown-flow-declaration-detail registry kind)))))
