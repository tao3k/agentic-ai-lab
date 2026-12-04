;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later
;;; Workflow composition is a typed value, not a Module kind or a runtime.
(import (only-in :clan/poo/object .o .ref)
        (only-in :clan/poo/mop .new)
        (only-in :clan/poo/type define-type validate Bool Record Symbol)
        (only-in :tao3k/yuanxu/profile-composition/profile-bundle YuanxuProfileBundle))
(export composition-plan-target composition-plan-descriptor composition-plan-edge composition-plan-state composition-plan-stage-view Scenario .new)

(def scenario-kind 'yuanxu.funflow.scenario.v1)

;; One native Class owns contracts and receiver-dependent projections. Inherited
;; proto computation sees the derived descriptor's effective Record slots.
(define-type (Scenario descriptor
              (Record name: [Symbol]
                      config: [YuanxuProfileBundle]
                      kind: [Symbol constant: scenario-kind]
                      runtime-executed?: [Bool constant: #f]))
  proto: =>.+
  (.o (:: self)
      modules: (.ref (.ref self 'config) 'module-bindings)
      profiles: (.ref (.ref self 'config) 'profiles)
      stages: (.ref (.ref self 'config) 'stages)
      profile-bindings: (.ref (.ref self 'config) 'profile-bindings)
      imports: (.ref (.ref self 'config) 'imports)
      capabilities: (.ref (.ref self 'config) 'capabilities)
      selection-proofs: (.ref (.ref self 'config) 'selection-proofs)
      provenance: (.ref (.ref self 'config) 'provenance)
      execution-plan:
      (scenario->execution-plan (validate descriptor self))))

;; Private pure projection; only the Type's checked plan slot invokes it.
;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;;
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

(import (only-in :tao3k/agentic-ai-lab/modules/funflow/control-plane/signatures
                 Fun Any Number Integer String Symbol List Pair Null Unit)
        (only-in :tao3k/agentic-ai-lab/modules/funflow/control-plane/flow flow-output-contract)
        (only-in :tao3k/agentic-ai-lab/modules/funflow/control-plane/runtime-protocol AdapterResult))
;;; Boundary: Funflow Scenario projection from a closed Case into its
;;; product-owned ExecutionPlan.
;;; Invariant: internal traversal records are compact structs; public Plan
;;; nodes remain owned by src/core/plan.ss.

(import (only-in :clan/poo/object .all-slots .slot? object?)
        (only-in :gerbil/runtime/hash list->hash-table-eq)
        (only-in :std/list/list delete-duplicates/hash)
        (only-in :std/list/list append-map filter-map fold)
        :tao3k/agentic-ai-lab/modules/funflow/control-plane/graph)



;;; Boundary: a composition lowers into the canonical execution-plan before
;;; any consumer observes it. Bundle/WASM and future projections consume the
;;; same dependency graph rather than reinterpreting composition clauses.

(defstruct composition-plan-target (kind name clause-kind) transparent: #t final: #t)
(defstruct composition-plan-descriptor (key name kind source) transparent: #t final: #t)
(defstruct composition-plan-edge (source-key target-key) transparent: #t final: #t)
(defstruct composition-plan-state (descriptors edges) transparent: #t final: #t)
(defstruct composition-plan-stage-view (name value) transparent: #t final: #t)

;; The Gerbil hash constructor keeps the last duplicate key. Reversing the
;; source entries preserves the first declared target, stage, or binding.
(def (composition-plan-leftmost-index-by key-of vals)
  (using ((key-of : :procedure) (vals : :list))
    (list->hash-table-eq
   (reverse (map (lambda (value) (cons (key-of value) value)) vals)))))

(def (composition-plan-stage-name stage)
  (using (stage : composition-plan-stage-view)
    (using (stage :- composition-plan-stage-view)
    (composition-plan-stage-view-name stage))))
(def (composition-plan-stage-target-clauses stage slot kind)
  (using ((stage : composition-plan-stage-view) (slot : :symbol) (kind : :symbol))
    (using (stage :- composition-plan-stage-view)
    (let (stage-value (composition-plan-stage-view-value stage))
      (if (and (object? stage-value) (.slot? stage-value slot))
        (map (lambda (target)
               (.o clause-kind: kind payload: (list target)))
             (.all-slots (.ref stage-value slot)))
        '())))))
(def (composition-plan-stage-clauses stage)
  (using (stage : composition-plan-stage-view)
    (using (stage :- composition-plan-stage-view)
    (let (stage-value (composition-plan-stage-view-value stage))
      (append
       (composition-plan-stage-target-clauses stage 'steps 'step)
       (composition-plan-stage-target-clauses stage 'handoffs 'handoff)
       (if (and (object? stage-value) (.slot? stage-value 'edges))
         (list
          (.o clause-kind: 'edges
              payload:
              (map (lambda (edge-name)
                     (.ref (.ref stage-value 'edges) edge-name))
                   (.all-slots (.ref stage-value 'edges)))))
         '()))))))
(def (composition-plan-clause-kind clause) (using (clause :~ object?)
    (.ref clause 'clause-kind)))
(def (composition-plan-clause-payload clause) (using (clause :~ object?)
    (.ref clause 'payload)))

(def (composition-plan-target-clause? kind) => :boolean
  (if (or (eq? kind 'step) (eq? kind 'handoff)) #t #f))

(def (composition-plan-stage-target clause stage stage-index binding-index)
  (using ((clause :~ object?) (stage : composition-plan-stage-view) (stage-index :~ hash-table?) (binding-index :~ hash-table?))
    (let (kind (composition-plan-clause-kind clause))
    (if (not (composition-plan-target-clause? kind))
      #f
      (let (payload (composition-plan-clause-payload clause))
        (unless (and (pair? payload)
                     (null? (cdr payload))
                     (symbol? (car payload)))
          (error "FUNFLOW-PLAN-E101 target requires one symbol"
                 (composition-plan-stage-name stage) kind payload))
        (let (target (car payload))
          (cond
           ((hash-get stage-index target)
            (make-composition-plan-target 'case target kind))
           ((hash-get binding-index target)
            (make-composition-plan-target 'profile target kind))
           (else
            (error "FUNFLOW-PLAN-E102 unknown Case or Profile target"
                   (composition-plan-stage-name stage) kind target)))))))))

(def (composition-plan-stage-targets stage stage-index binding-index)
  (using ((stage : composition-plan-stage-view) (stage-index :~ hash-table?) (binding-index :~ hash-table?))
    (filter-map
   (lambda (clause)
     (composition-plan-stage-target clause stage stage-index binding-index))
   (composition-plan-stage-clauses stage))))

(def (composition-plan-explicit-edges stage)
  (using (stage : composition-plan-stage-view)
    (append-map
   (lambda (clause)
     (if (not (eq? (composition-plan-clause-kind clause) 'edges))
       '()
       (map
        (lambda (edge)
          (unless (and (pair? edge)
                       (pair? (cdr edge))
                       (null? (cddr edge))
                       (symbol? (car edge))
                       (symbol? (cadr edge)))
            (error "FUNFLOW-PLAN-E103 edge requires two symbols"
                   (composition-plan-stage-name stage) edge))
          (make-composition-plan-edge (car edge) (cadr edge)))
        (composition-plan-clause-payload clause))))
   (composition-plan-stage-clauses stage))))

(def (composition-plan-case-target-names stage stage-index binding-index)
  (using ((stage : composition-plan-stage-view) (stage-index :~ hash-table?) (binding-index :~ hash-table?))
    (filter-map
   (lambda (target)
     (using (target :- composition-plan-target)
       (and (eq? (composition-plan-target-kind target) 'case)
            (composition-plan-target-name target))))
   (composition-plan-stage-targets stage stage-index binding-index))))

(def (composition-plan-referenced-case-names stages stage-index binding-index)
  (using ((stages : :list) (stage-index :~ hash-table?) (binding-index :~ hash-table?))
    (delete-duplicates/hash
   (append-map
    (lambda (stage)
      (composition-plan-case-target-names stage stage-index binding-index))
    stages)
   table: (make-hash-table-eq)
   from-end?: #t)))

(def (composition-plan-root-stage-names stages stage-index binding-index)
  (using ((stages : :list) (stage-index :~ hash-table?) (binding-index :~ hash-table?))
    (let* ((referenced
          (composition-plan-referenced-case-names
           stages stage-index binding-index))
         (referenced-index
          (composition-plan-leftmost-index-by
           (lambda (name) name) referenced)))
    (filter-map
     (lambda (stage)
       (let (name (composition-plan-stage-name stage))
         (and (not (hash-key? referenced-index name)) name)))
     stages))))

(def (composition-plan-path-child path name)
  (using ((path : :string) (name : :symbol))
    (string-append path "/" (symbol->string name))))
(def (composition-plan-case-key path)
  (using (path : :string)
    (string-append "case:" path)))
(def (composition-plan-profile-key path name)
  (using ((path : :string) (name : :symbol))
    (string-append "profile:" (composition-plan-path-child path name))))

(def (composition-plan-target-key path target-index name stage-name)
  (using ((path : :string) (target-index :~ hash-table?) (name : :symbol) (stage-name : :symbol))
    (let (target (hash-get target-index name))
    (unless target
      (error "FUNFLOW-PLAN-E104 edge endpoint is not a direct target"
             stage-name name))
    (using (target :- composition-plan-target)
      (if (eq? (composition-plan-target-kind target) 'case)
        (composition-plan-case-key (composition-plan-path-child path name))
        (composition-plan-profile-key path name))))))

(def (composition-plan-stage-edges stage path targets)
  (using ((stage : composition-plan-stage-view) (path : :string) (targets : :list))
    (let (target-index
        (composition-plan-leftmost-index-by
         composition-plan-target-name targets))
    (map
     (lambda (edge)
       (using (edge :- composition-plan-edge)
         (make-composition-plan-edge
          (composition-plan-target-key
           path target-index
           (composition-plan-edge-source-key edge)
           (composition-plan-stage-name stage))
          (composition-plan-target-key
           path target-index
           (composition-plan-edge-target-key edge)
           (composition-plan-stage-name stage)))))
     (composition-plan-explicit-edges stage)))))

;; Prepend a forward-ordered chunk to reversed accumulated state.  The final
;; boundary performs one reverse, avoiding quadratic append growth while
;; preserving the source traversal order.
(def (composition-plan-accumulate chunk reversed)
  (using ((chunk : :list) (reversed : :list))
    (fold cons reversed chunk)))

(def (composition-plan-build-case stage-name path parent-key stage-index binding-index active)
  (using ((stage-name : :symbol) (path : :string) (stage-index :~ hash-table?) (binding-index :~ hash-table?) (active :- :list))
    (when (memq stage-name active)
    (error "FUNFLOW-PLAN-E105 recursive Case cycle"
           (reverse (cons stage-name active))))
  (let* ((stage (hash-get stage-index stage-name))
         (key (composition-plan-case-key path))
         (targets
          (composition-plan-stage-targets
           stage stage-index binding-index))
         (descriptor
          (using (stage :- composition-plan-stage-view)
            (make-composition-plan-descriptor
             key stage-name 'case (composition-plan-stage-view-value stage)))))
    (let (descriptors+edges
          (fold
           (lambda (target state)
             (using ((target :- composition-plan-target)
                     (state :- composition-plan-state))
               (let ((descriptors (composition-plan-state-descriptors state))
                     (edges (composition-plan-state-edges state))
                     (target-kind (composition-plan-target-kind target))
                     (target-name (composition-plan-target-name target)))
                 (if (eq? target-kind 'case)
                   (let (child-path
                         (composition-plan-path-child path target-name))
                     (let-values
                         (((child-descriptors child-edges)
                           (composition-plan-build-case
                            target-name child-path key stage-index binding-index
                            (cons stage-name active))))
                       (make-composition-plan-state
                        (composition-plan-accumulate
                         child-descriptors descriptors)
                        (composition-plan-accumulate child-edges edges))))
                   (let* ((binding
                           (hash-get binding-index target-name))
                          (profile-key
                           (composition-plan-profile-key path target-name))
                          (profile-descriptor
                           (make-composition-plan-descriptor
                            profile-key target-name 'profile-instance binding)))
                     (make-composition-plan-state
                      (cons profile-descriptor descriptors)
                      (cons (make-composition-plan-edge key profile-key)
                            edges)))))))
           (make-composition-plan-state
            (list descriptor)
            (if parent-key
              (list (make-composition-plan-edge parent-key key))
              '()))
           targets))
      (using (descriptors+edges :- composition-plan-state)
        (values
         (reverse (composition-plan-state-descriptors descriptors+edges))
         (reverse
          (composition-plan-accumulate
           (composition-plan-stage-edges stage path targets)
           (composition-plan-state-edges descriptors+edges)))))))))

(def (composition-plan-descriptor-index descriptors)
  (using (descriptors : :list)
    (let (index (make-hash-table))
    (let loop ((rest descriptors) (ordinal 1))
      (unless (null? rest)
        (let (descriptor (car rest))
          (using (descriptor :- composition-plan-descriptor)
            (hash-put! index
                       (composition-plan-descriptor-key descriptor)
                       (cons ordinal descriptor))))
        (loop (cdr rest) (+ ordinal 1))))
    index)))

(def (composition-plan-incoming-index edges)
  (using (edges : :list)
    (let (index (make-hash-table))
    (for-each
     (lambda (edge)
       (using (edge :- composition-plan-edge)
         (let ((source-key (composition-plan-edge-source-key edge))
               (target-key (composition-plan-edge-target-key edge)))
           (hash-put! index target-key
                      (cons source-key (or (hash-get index target-key) '()))))))
     edges)
    index)))

(def (composition-plan-node-id flow-name descriptor-index key)
  (using ((flow-name : :symbol) (descriptor-index :~ hash-table?) (key : :string))
    (let (entry (hash-get descriptor-index key))
    (unless entry
      (error "FUNFLOW-PLAN-E106 unresolved descriptor" key))
    (let ((ordinal (car entry))
          (descriptor (cdr entry)))
      (using (descriptor :- composition-plan-descriptor)
        (list 'node flow-name ordinal
              (composition-plan-descriptor-kind descriptor)
              (composition-plan-descriptor-name descriptor)))))))

(def (composition-plan-dependencies flow-name descriptor-index incoming-index target-key)
  (using ((flow-name : :symbol) (descriptor-index :~ hash-table?) (incoming-index :~ hash-table?) (target-key : :string))
    (map (lambda (source-key)
         (composition-plan-node-id flow-name descriptor-index source-key))
       (reverse (or (hash-get incoming-index target-key) '())))))

(def (composition-plan-make-nodes flow-name descriptors edges)
  (using ((flow-name : :symbol) (descriptors : :list) (edges : :list))
    (let ((descriptor-index (composition-plan-descriptor-index descriptors))
        (incoming-index (composition-plan-incoming-index edges)))
    (reverse
     (cdr
      (fold
       (lambda (descriptor ordinal+nodes)
         (using (descriptor :- composition-plan-descriptor)
           (let ((ordinal (car ordinal+nodes))
                 (key (composition-plan-descriptor-key descriptor)))
             (cons
              (+ ordinal 1)
              (cons
               (make-plan-node
                (composition-plan-node-id flow-name descriptor-index key)
                ordinal
                (composition-plan-descriptor-source descriptor)
                (composition-plan-descriptor-kind descriptor)
                (composition-plan-descriptor-name descriptor)
                (composition-plan-dependencies
                 flow-name descriptor-index incoming-index key))
               (cdr ordinal+nodes))))))
       (cons 1 '())
       descriptors))))))

(def (scenario->execution-plan composition)
  (using (composition :~ object?)
    (let* ((name (.ref composition 'name))
         (stage-space (.ref composition 'stages))
         (stages
          (map (lambda (stage-name)
                 (make-composition-plan-stage-view
                  stage-name (.ref stage-space stage-name)))
               (.all-slots stage-space)))
         (bindings (.ref composition 'profile-bindings))
         (stage-index
          (composition-plan-leftmost-index-by
           composition-plan-stage-name stages))
         (binding-index
          (composition-plan-leftmost-index-by
           (lambda (binding) (.ref binding 'slot)) bindings))
         (root-key (string-append "composition:" (symbol->string name)))
         (root-descriptor
          (make-composition-plan-descriptor root-key name 'composition composition))
         (roots
          (composition-plan-root-stage-names
           stages stage-index binding-index)))
    (when (null? roots)
      (error "FUNFLOW-PLAN-E107 composition has no acyclic root Case" name))
    (let (descriptors+edges
          (fold
           (lambda (root-name state)
             (using (state :- composition-plan-state)
               (let (root-path (symbol->string root-name))
                 (let-values
                     (((case-descriptors case-edges)
                       (composition-plan-build-case
                        root-name root-path root-key
                        stage-index binding-index '())))
                   (make-composition-plan-state
                    (composition-plan-accumulate
                     case-descriptors
                     (composition-plan-state-descriptors state))
                    (composition-plan-accumulate
                     case-edges
                     (composition-plan-state-edges state)))))))
           (make-composition-plan-state (list root-descriptor) '())
           roots))
      (using (descriptors+edges :- composition-plan-state)
        (make-execution-plan
         name
         (composition-plan-make-nodes
          name
          (reverse (composition-plan-state-descriptors descriptors+edges))
          (reverse (composition-plan-state-edges descriptors+edges)))
         Any
         Any))))))
