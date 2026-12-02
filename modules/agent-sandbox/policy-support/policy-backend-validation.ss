;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;;
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Boundary: backend validation keeps sandbox provider checks separate from
;;; profile authoring syntax and runtime execution.
;;; Invariant: validation receipts must be deterministic policy evidence for
;;; every sandbox backend object.

(import :gerbil/core
        (only-in :clan/poo/object object<-alist object? .slot? .ref)
        :tao3k/agentic-ai-lab/modules/agent-sandbox/policy-support/policy-core
        :tao3k/agentic-ai-lab/modules/agent-sandbox/policy-support/policy-backend-capability
        :tao3k/agentic-ai-lab/modules/agent-sandbox/policy-support/projection-syntax)

(export agentic-ai-lab-sandbox-backend-capability-registry-diagnostic-entry agentic-ai-lab-sandbox-backend-capability-registry-diagnostic
        agentic-ai-lab-sandbox-backend-capability-registry-diagnostic?
        agentic-ai-lab-sandbox-backend-capability-registry-validation
        agentic-ai-lab-sandbox-backend-capability-registries-validation
        agentic-ai-lab-sandbox-backend-capability-registry-validation?
        agentic-ai-lab-sandbox-backend-capability-registry-validation-valid?
        agentic-ai-lab-sandbox-backend-capability-registry-validation-diagnostics
        agentic-ai-lab-sandbox-backend-capability-registry-validation-diagnostic-count)

;;; Backend registry diagnostics are fixed internal structs until validation
;;; projects them to alists at the receipt boundary.
;; agentic-ai-lab-sandbox-backend-capability-registry-diagnostic-entry
;;   : PooSandboxBackendCapabilityRegistryDiagnosticStruct
;;   | contract: fixed diagnostic fields for backend capability registry checks
;;   | result: struct value consumed by the explicit diagnostic ->alist projector
;;   | doc m%
;;       # Examples
;;
;;       ```scheme
;;       (agentic-ai-lab-sandbox-backend-capability-registry-diagnostic?
;;        (agentic-ai-lab-sandbox-backend-capability-registry-diagnostic
;;         'missing-entry 'capabilities 'error '()))
;;       ;; => #t
;;       ```
;;     %
;;; Registry diagnostics are internal receipts for backend capability policy validation.
;;; - Keep duplicate entry and alias reports bounded before projecting validation rows.
(defstruct agentic-ai-lab-sandbox-backend-capability-registry-diagnostic-entry
  (kind schema code phase slot severity payload)
  final: #t)

(def (agentic-ai-lab-sandbox-backend-capability-registry-diagnostic->alist
      (diagnostic : agentic-ai-lab-sandbox-backend-capability-registry-diagnostic-entry))
  (using ((diagnostic :- agentic-ai-lab-sandbox-backend-capability-registry-diagnostic-entry))
    (agentic-ai-lab-sandbox-profile-field-rows/tail
     diagnostic.payload
     (kind diagnostic.kind)
     (schema diagnostic.schema)
     (code diagnostic.code)
     (phase diagnostic.phase)
     (slot diagnostic.slot)
     (severity diagnostic.severity)
     (payload diagnostic.payload))))

(def (agentic-ai-lab-sandbox-backend-capability-registry-diagnostic (code : :symbol)
                                                              (slot : :symbol)
                                                              (severity : :symbol)
                                                              (payload : :list))
  => agentic-ai-lab-sandbox-backend-capability-registry-diagnostic-entry
  (make-agentic-ai-lab-sandbox-backend-capability-registry-diagnostic-entry
   agentic-ai-lab-sandbox-backend-capability-registry-diagnostic-kind
   agentic-ai-lab-sandbox-backend-capability-registry-diagnostic-kind
   code
   'backend-capability-registry
   slot
   severity
   payload))

(def (agentic-ai-lab-sandbox-backend-capability-registry-diagnostic? value) => :boolean
  (if (agentic-ai-lab-sandbox-backend-capability-registry-diagnostic-entry? value) #t #f))

(def (agentic-ai-lab-sandbox-backend-capability-registry-invalid-diagnostics registry
                                                                       (index : :integer)) => :list
  (if (agentic-ai-lab-sandbox-backend-capability-registry? registry)
    '()
    (list
     (agentic-ai-lab-sandbox-backend-capability-registry-diagnostic
      'invalid-backend-capability-registry
      'registry
      'error
      (agentic-ai-lab-sandbox-profile-field-rows
       (registry-index index)
       (recoverable? #t))))))

(def (agentic-ai-lab-sandbox-backend-capability-registries-invalid-diagnostics
      (registries : :list)
      (index : :integer))
  (cond
   ((null? registries) '())
   (else
    (agentic-ai-lab-sandbox-profile-rows/tail
     (agentic-ai-lab-sandbox-backend-capability-registry-invalid-diagnostics
      (car registries)
      index)
     (agentic-ai-lab-sandbox-backend-capability-registries-invalid-diagnostics
      (cdr registries)
      (+ index 1))))))

(def (agentic-ai-lab-sandbox-backend-capability-registries-entries (registries : :list))
  (agentic-ai-lab-sandbox-backend-capability-registries-entries/add
   registries
   '()))

(def (agentic-ai-lab-sandbox-backend-capability-registries-entries/add (registries : :list)
                                                                 (entries : :list))
  (cond
   ((null? registries) (reverse entries))
   ((agentic-ai-lab-sandbox-backend-capability-registry? (car registries))
    (agentic-ai-lab-sandbox-backend-capability-registries-entries/add
     (cdr registries)
     (agentic-ai-lab-sandbox-backend-capability-registry-prepend
      (agentic-ai-lab-sandbox-backend-capability-registry-entries (car registries))
      entries)))
   (else
    (agentic-ai-lab-sandbox-backend-capability-registries-entries/add
     (cdr registries)
     entries))))

(def (agentic-ai-lab-sandbox-backend-capability-registry-prepend (vals : :list) (result : :list)) => :list
  (cond
   ((null? vals) result)
   (else
    (agentic-ai-lab-sandbox-backend-capability-registry-prepend
     (cdr vals)
     (cons (car vals) result)))))

(def (agentic-ai-lab-sandbox-backend-capability-registries-aliases (registries : :list))
  (agentic-ai-lab-sandbox-backend-capability-registries-aliases/add
   registries
   '()))

(def (agentic-ai-lab-sandbox-backend-capability-registries-aliases/add (registries : :list)
                                                                 (aliases : :list))
  (cond
   ((null? registries) (reverse aliases))
   ((agentic-ai-lab-sandbox-backend-capability-registry? (car registries))
    (agentic-ai-lab-sandbox-backend-capability-registries-aliases/add
     (cdr registries)
     (agentic-ai-lab-sandbox-backend-capability-registry-prepend
      (agentic-ai-lab-sandbox-backend-capability-registry-aliases (car registries))
      aliases)))
   (else
    (agentic-ai-lab-sandbox-backend-capability-registries-aliases/add
     (cdr registries)
     aliases))))

(def (agentic-ai-lab-sandbox-backend-capability-registry-member? value (vals : :list)) => :boolean
  (if (member value vals) #t #f))

(def (agentic-ai-lab-sandbox-backend-capability-registry-duplicate-keys/add (entries : :list)
                                                                       (seen :~ hash-table?)
                                                                       (duplicate-index :~ hash-table?)
                                                                       (result : :list)) => :list
  (cond
   ((null? entries) result)
   ((not (pair? (car entries)))
    (agentic-ai-lab-sandbox-backend-capability-registry-duplicate-keys/add
     (cdr entries)
     seen
     duplicate-index
     result))
   ((hash-get seen (caar entries))
    (agentic-ai-lab-sandbox-backend-capability-registry-duplicate-keys/add
     (cdr entries)
     seen
     duplicate-index
     (if (hash-get duplicate-index (caar entries))
       result
       (begin
         (hash-put! duplicate-index (caar entries) #t)
         (cons (caar entries) result)))))
   (else
    (hash-put! seen (caar entries) #t)
    (agentic-ai-lab-sandbox-backend-capability-registry-duplicate-keys/add
     (cdr entries)
     seen
     duplicate-index
     result))))

(def (agentic-ai-lab-sandbox-backend-capability-registry-duplicate-keys (entries : :list))
  (reverse
   (agentic-ai-lab-sandbox-backend-capability-registry-duplicate-keys/add
    entries
    (make-hash-table)
    (make-hash-table)
    '())))

(def (agentic-ai-lab-sandbox-backend-capability-registry-duplicate-diagnostics (code : :symbol)
                                                                         (slot : :symbol)
                                                                         (keys : :list)) => :list
  (cond
   ((null? keys) '())
   (else
    (cons
     (agentic-ai-lab-sandbox-backend-capability-registry-diagnostic
      code
      slot
      'error
      (agentic-ai-lab-sandbox-profile-field-rows
       (key (car keys))
       (recoverable? #t)))
     (agentic-ai-lab-sandbox-backend-capability-registry-duplicate-diagnostics
      code
      slot
      (cdr keys))))))

(def (agentic-ai-lab-sandbox-backend-capability-registry-entry-diagnostics (entries : :list)) => :list
  (cond
   ((null? entries) '())
   ((not (pair? (car entries)))
    (cons
     (agentic-ai-lab-sandbox-backend-capability-registry-diagnostic
      'invalid-backend-capability-entry
      'entries
      'error
      (agentic-ai-lab-sandbox-profile-field-rows
       (entry (car entries))
       (recoverable? #t)))
     (agentic-ai-lab-sandbox-backend-capability-registry-entry-diagnostics
      (cdr entries))))
   ((not (agentic-ai-lab-sandbox-backend-capability? (cdar entries)))
    (cons
     (agentic-ai-lab-sandbox-backend-capability-registry-diagnostic
      'invalid-backend-capability-entry
      'entries
      'error
      (agentic-ai-lab-sandbox-profile-field-rows
       (backend-kind (caar entries))
       (recoverable? #t)))
     (agentic-ai-lab-sandbox-backend-capability-registry-entry-diagnostics
      (cdr entries))))
   ((not (equal? (caar entries)
                 (agentic-ai-lab-sandbox-backend-capability/backend-kind
                  (cdar entries))))
    (cons
     (agentic-ai-lab-sandbox-backend-capability-registry-diagnostic
      'backend-capability-entry-key-mismatch
      'entries
      'error
      (list
       (cons 'entry-key (caar entries))
       (cons 'backend-kind
             (agentic-ai-lab-sandbox-backend-capability/backend-kind
              (cdar entries)))
       (cons 'recoverable? #t)))
     (agentic-ai-lab-sandbox-backend-capability-registry-entry-diagnostics
      (cdr entries))))
   (else
    (agentic-ai-lab-sandbox-backend-capability-registry-entry-diagnostics
     (cdr entries)))))

(def (agentic-ai-lab-sandbox-backend-capability-registry-entry-keys/rev (entries : :list)
                                                                 (keys-rev : :list)) => :list
  (cond
   ((null? entries) keys-rev)
   ((pair? (car entries))
    (agentic-ai-lab-sandbox-backend-capability-registry-entry-keys/rev
     (cdr entries)
     (cons (caar entries) keys-rev)))
   (else
    (agentic-ai-lab-sandbox-backend-capability-registry-entry-keys/rev
     (cdr entries)
     keys-rev))))

(def (agentic-ai-lab-sandbox-backend-capability-registry-entry-keys (entries : :list))
  (reverse
   (agentic-ai-lab-sandbox-backend-capability-registry-entry-keys/rev
    entries
    '())))

(def (agentic-ai-lab-sandbox-backend-capability-registry-alias-diagnostics (aliases : :list)
                                                                      (entry-index :~ hash-table?)) => :list
  (cond
   ((null? aliases) '())
   ((not (and (pair? (car aliases))
              (symbol? (caar aliases))
              (symbol? (cdar aliases))))
    (cons
     (agentic-ai-lab-sandbox-backend-capability-registry-diagnostic
      'invalid-backend-capability-alias
      'aliases
      'error
      (agentic-ai-lab-sandbox-profile-field-rows
       (alias (car aliases))
       (recoverable? #t)))
     (agentic-ai-lab-sandbox-backend-capability-registry-alias-diagnostics
      (cdr aliases)
      entry-index)))
   ((not (hash-get entry-index (cdar aliases)))
    (cons
     (agentic-ai-lab-sandbox-backend-capability-registry-diagnostic
      'backend-capability-alias-target-missing
      'aliases
      'error
       (agentic-ai-lab-sandbox-profile-field-rows
        (alias (caar aliases))
        (target (cdar aliases))
        (recoverable? #t)))
     (agentic-ai-lab-sandbox-backend-capability-registry-alias-diagnostics
      (cdr aliases)
      entry-index)))
   (else
    (agentic-ai-lab-sandbox-backend-capability-registry-alias-diagnostics
     (cdr aliases)
     entry-index))))

;; : (-> PooSandboxBackendCapabilityRegistry PooSandboxBackendCapabilityRegistryValidation)
(def (agentic-ai-lab-sandbox-backend-capability-registry-validation registry)
  (agentic-ai-lab-sandbox-backend-capability-registries-validation (list registry)))

(def (agentic-ai-lab-sandbox-backend-capability-registries-validation (registries : :list))
  (let* ((entries
          (agentic-ai-lab-sandbox-backend-capability-registries-entries registries))
         (aliases
          (agentic-ai-lab-sandbox-backend-capability-registries-aliases registries))
         (entry-keys
          (agentic-ai-lab-sandbox-backend-capability-registry-entry-keys entries))
         (entry-index
          (agentic-ai-lab-sandbox-policy-value-index entry-keys))
         (diagnostics
          (agentic-ai-lab-sandbox-profile-rows/tail
           (agentic-ai-lab-sandbox-backend-capability-registries-invalid-diagnostics
            registries
            0)
           (agentic-ai-lab-sandbox-profile-rows/tail
            (agentic-ai-lab-sandbox-backend-capability-registry-entry-diagnostics
             entries)
            (agentic-ai-lab-sandbox-profile-rows/tail
             (agentic-ai-lab-sandbox-backend-capability-registry-duplicate-diagnostics
              'duplicate-backend-capability-id
              'entries
              (agentic-ai-lab-sandbox-backend-capability-registry-duplicate-keys
               entries))
             (agentic-ai-lab-sandbox-profile-rows/tail
              (agentic-ai-lab-sandbox-backend-capability-registry-duplicate-diagnostics
               'duplicate-backend-capability-alias
               'aliases
               (agentic-ai-lab-sandbox-backend-capability-registry-duplicate-keys
                aliases))
              (agentic-ai-lab-sandbox-backend-capability-registry-alias-diagnostics
               aliases
               entry-index)))))))
    (object<-alist
     (agentic-ai-lab-sandbox-profile-field-rows
      (kind agentic-ai-lab-sandbox-backend-capability-registry-validation-kind)
      (schema agentic-ai-lab-sandbox-backend-capability-registry-validation-kind)
      (valid? (null? diagnostics))
      (registry-count (length registries))
      (entry-count (length entries))
      (alias-count (length aliases))
      (diagnostics
       (map agentic-ai-lab-sandbox-backend-capability-registry-diagnostic->alist
            diagnostics))
      (diagnostic-count (length diagnostics))
      (runtime-executed #f)))))

(def (agentic-ai-lab-sandbox-backend-capability-registry-validation? value) => :boolean
  (if (agentic-ai-lab-sandbox-policy-object-kind?
       value
       agentic-ai-lab-sandbox-backend-capability-registry-validation-kind)
    #t
    #f))

(def (agentic-ai-lab-sandbox-backend-capability-registry-validation-valid? validation) => :boolean
  (if (and (object? validation)
           (.slot? validation 'valid?)
           (.ref validation 'valid?))
    #t #f))

;; : (-> PooSandboxBackendCapabilityRegistryValidation [PooSandboxBackendCapabilityRegistryDiagnostic])
(def (agentic-ai-lab-sandbox-backend-capability-registry-validation-diagnostics
      validation)
  (agentic-ai-lab-sandbox-profile-policy-object-slot/default
   validation
   'diagnostics
   '()))

;; : (-> PooSandboxBackendCapabilityRegistryValidation Fixnum)
(def (agentic-ai-lab-sandbox-backend-capability-registry-validation-diagnostic-count
      validation)
  (agentic-ai-lab-sandbox-profile-policy-object-slot/default
   validation
   'diagnostic-count
   0))
