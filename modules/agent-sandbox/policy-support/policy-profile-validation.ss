;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;;
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Boundary: sandbox profile validation is the policy gate between inherited
;;; profile objects and runtime sandbox execution.
;;; Invariant: profile validation must reject unsafe partial profiles before a
;;; backend can materialize filesystem or resource isolation.

(import :gerbil/core
        (only-in :clan/poo/object object? .slot? .ref object<-alist)
        :tao3k/agentic-ai-lab/modules/agent-sandbox/policy-support/policy-core
        :tao3k/agentic-ai-lab/modules/agent-sandbox/policy-support/policy-backend-capability
        :tao3k/agentic-ai-lab/modules/agent-sandbox/policy-support/policy-backend-validation
        :tao3k/agentic-ai-lab/modules/agent-sandbox/policy-support/policy-profile-core
        :tao3k/agentic-ai-lab/modules/agent-sandbox/policy-support/projection-syntax
        (only-in :tao3k/agentic-ai-lab/modules/durable/interface
                 agentic-ai-lab-durable-policy?
                 agentic-ai-lab-durable-policy-diagnostic->alist
                 agentic-ai-lab-durable-policy-diagnostics
                 agentic-ai-lab-durable-policy->receipt
                 agentic-ai-lab-durable-policy-name
                 agentic-ai-lab-durable-policy-receipt->alist)
        (only-in :tao3k/agentic-ai-lab/modules/agent-sandbox/profile-validation
                 agent-sandbox-profile-resource-policy-filesystem-entry?
                 agent-sandbox-profile-resource-policy-filesystem-diagnostics))

(export agentic-ai-lab-sandbox-profile-policy-diagnostic-entry agentic-ai-lab-sandbox-profile-policy-diagnostic
        agentic-ai-lab-sandbox-profile-policy-diagnostic?
        agentic-ai-lab-sandbox-profile-policy-diagnostics
        agentic-ai-lab-sandbox-profile-policy-validation
        agentic-ai-lab-sandbox-profile-policy-validation-valid?
        agentic-ai-lab-sandbox-profile-policy-validation-diagnostics
        agentic-ai-lab-sandbox-profile-policy-validation-diagnostic-count
        agentic-ai-lab-sandbox-profile-policy-projection-validation
        agentic-ai-lab-sandbox-profile-policy-projection-valid?
        agentic-ai-lab-sandbox-profile-policy-projection-diagnostics
        agentic-ai-lab-sandbox-profile-policy-projection)

;; agentic-ai-lab-sandbox-profile-policy-diagnostic-entry
;;   : PooSandboxProfilePolicyDiagnosticStruct
;;   | contract: fixed diagnostic fields for sandbox profile policy checks
;;   | result: struct value consumed by the explicit diagnostic ->alist projector
;;   | doc m%
;;       # Examples
;;
;;       ```scheme
;;       (agentic-ai-lab-sandbox-profile-policy-diagnostic?
;;        (agentic-ai-lab-sandbox-profile-policy-diagnostic
;;         'missing-resource 'resource-policy 'error '()))
;;       ;; => #t
;;       ```
;;     %
;;; Profile validation diagnostics keep sandbox resource and durable checks explicit.
;;; - Keep filesystem capability failures visible before runtime profile projection.
(defstruct agentic-ai-lab-sandbox-profile-policy-diagnostic-entry
  (kind schema code phase severity payload)
  final: #t)

(def (agentic-ai-lab-sandbox-profile-policy-diagnostic->alist
      (diagnostic : agentic-ai-lab-sandbox-profile-policy-diagnostic-entry))
  (using ((diagnostic :- agentic-ai-lab-sandbox-profile-policy-diagnostic-entry))
    (agentic-ai-lab-sandbox-profile-field-rows/tail
     diagnostic.payload
     (kind diagnostic.kind)
     (schema diagnostic.schema)
     (code diagnostic.code)
     (phase diagnostic.phase)
     (severity diagnostic.severity)
     (payload diagnostic.payload))))

(def (agentic-ai-lab-sandbox-profile-policy-diagnostic (code : :symbol)
                                                 (phase : :symbol)
                                                 (severity : :symbol)
                                                 (payload : :list))
  => agentic-ai-lab-sandbox-profile-policy-diagnostic-entry
  (make-agentic-ai-lab-sandbox-profile-policy-diagnostic-entry
   agentic-ai-lab-sandbox-profile-policy-diagnostic-kind
   agentic-ai-lab-sandbox-profile-policy-diagnostic-kind
   code
   phase
   severity
   payload))

(def (agentic-ai-lab-sandbox-profile-policy-diagnostic? value) => :boolean
  (if (agentic-ai-lab-sandbox-profile-policy-diagnostic-entry? value) #t #f))

(def (agentic-ai-lab-sandbox-profile-policy-filesystem-capability? capability) => :boolean
  (cond
   ((symbol? capability)
    (if (or (eq? capability 'filesystem)
            (eq? capability 'filesystem-read)
            (eq? capability 'filesystem-write))
      #t #f))
   ((pair? capability)
    (agentic-ai-lab-sandbox-profile-policy-filesystem-capability? (car capability)))
   (else #f)))

(def (agentic-ai-lab-sandbox-profile-policy-capabilities-have-filesystem?
      capabilities) => :boolean
  (cond
   ((null? capabilities) #f)
   ((not (pair? capabilities)) #f)
   ((agentic-ai-lab-sandbox-profile-policy-filesystem-capability?
     (car capabilities))
    #t)
   (else
    (agentic-ai-lab-sandbox-profile-policy-capabilities-have-filesystem?
     (cdr capabilities)))))

(def (agentic-ai-lab-sandbox-profile-policy-resource-policy-has-filesystem?
      resource-policy) => :boolean
  (cond
   ((null? resource-policy) #f)
   ((not (pair? resource-policy)) #f)
   ((agent-sandbox-profile-resource-policy-filesystem-entry?
     (car resource-policy))
    #t)
   (else
    (agentic-ai-lab-sandbox-profile-policy-resource-policy-has-filesystem?
     (cdr resource-policy)))))

(def (agentic-ai-lab-sandbox-profile-policy-alist-ref (entries : :list) (key : :symbol) default-value)
  (let (entry (assoc key entries))
    (if entry (cdr entry) default-value)))

(def (agentic-ai-lab-sandbox-profile-policy-resource-diagnostic (profile-name : :symbol)
                                                          (backend-kind : :symbol)
                                                          (diagnostic : :list))
  => agentic-ai-lab-sandbox-profile-policy-diagnostic-entry
  (agentic-ai-lab-sandbox-profile-policy-diagnostic
   (agentic-ai-lab-sandbox-profile-policy-alist-ref
    diagnostic
    'code
    'invalid-resource-policy)
   'resource
   'error
   (agentic-ai-lab-sandbox-profile-field-rows
    (profile profile-name)
    (backend-kind backend-kind)
    (slot
     (agentic-ai-lab-sandbox-profile-policy-alist-ref
      diagnostic
      'field
      'resource-policy))
    (detail diagnostic)
    (recoverable? #t))))

(def (agentic-ai-lab-sandbox-profile-policy-resource-diagnostics (profile-name : :symbol)
                                                           (backend-kind : :symbol)
                                                           capabilities
                                                           (resource-policy : :list))
  (let ((has-filesystem-capability?
         (agentic-ai-lab-sandbox-profile-policy-capabilities-have-filesystem?
          capabilities))
        (has-filesystem-resource?
         (agentic-ai-lab-sandbox-profile-policy-resource-policy-has-filesystem?
          resource-policy)))
    (agentic-ai-lab-sandbox-profile-rows/tail
     (if (and (not (null? resource-policy))
              (not has-filesystem-capability?))
       (list
        (agentic-ai-lab-sandbox-profile-policy-diagnostic
         'missing-filesystem-sandbox-capability
         'resource
         'error
         (agentic-ai-lab-sandbox-profile-field-rows
          (profile profile-name)
          (backend-kind backend-kind)
          (slot 'capabilities)
          (requires 'resource-policy)
          (resource-policy resource-policy)
          (recoverable? #t))))
       '())
     (agentic-ai-lab-sandbox-profile-rows/tail
      (if (and has-filesystem-capability?
               (not has-filesystem-resource?))
        (list
         (agentic-ai-lab-sandbox-profile-policy-diagnostic
          'missing-filesystem-sandbox-resource
          'resource
          'error
          (agentic-ai-lab-sandbox-profile-field-rows
           (profile profile-name)
           (backend-kind backend-kind)
           (slot 'resource-policy)
           (requires 'filesystem)
           (resource-policy resource-policy)
           (recoverable? #t))))
        '())
      (agentic-ai-lab-sandbox-profile-policy-resource-diagnostic-rows
       profile-name
       backend-kind
       (agent-sandbox-profile-resource-policy-filesystem-diagnostics
        resource-policy))))))

(def (agentic-ai-lab-sandbox-profile-policy-resource-diagnostic-rows/rev (profile-name : :symbol)
                                                                    (backend-kind : :symbol)
                                                                    (diagnostics : :list)
                                                                    (rows-rev : :list)) => :list
  (if (null? diagnostics)
    rows-rev
    (agentic-ai-lab-sandbox-profile-policy-resource-diagnostic-rows/rev
     profile-name
     backend-kind
     (cdr diagnostics)
     (cons (agentic-ai-lab-sandbox-profile-policy-resource-diagnostic
            profile-name
            backend-kind
            (car diagnostics))
           rows-rev))))

(def (agentic-ai-lab-sandbox-profile-policy-resource-diagnostic-rows (profile-name : :symbol)
                                                               (backend-kind : :symbol)
                                                               (diagnostics : :list))
  (reverse
   (agentic-ai-lab-sandbox-profile-policy-resource-diagnostic-rows/rev
    profile-name
    backend-kind
    diagnostics
    '())))

(def (agentic-ai-lab-sandbox-profile-policy-durable-summary profile-policy
                                                      (profile-name : :symbol)
                                                      (backend-kind : :symbol)
                                                      backend-ref) => :list
  (let (durable-policy
        (agentic-ai-lab-sandbox-profile-policy-durable-policy profile-policy))
    (if (agentic-ai-lab-durable-policy? durable-policy)
      (let (receipt
            (agentic-ai-lab-durable-policy->receipt
             durable-policy
             (list (cons 'session-id profile-name)
                   (cons 'loop-run-id backend-ref))))
        (let (receipt-alist
              (agentic-ai-lab-durable-policy-receipt->alist receipt))
          (list
           (cons 'policy-id
                 (agentic-ai-lab-sandbox-profile-policy-alist-ref
                  receipt-alist
                  'policy-id
                  #f))
           (cons 'backend-kind backend-kind)
           (cons 'backend-ref backend-ref)
           (cons 'sandbox-handle-class
                 (agentic-ai-lab-sandbox-profile-policy-sandbox-handle-class
                  profile-policy))
           (cons 'journal-owner
                 (agentic-ai-lab-sandbox-profile-policy-alist-ref
                  receipt-alist
                  'journal-owner
                  #f))
           (cons 'checkpoint-store
                 (agentic-ai-lab-sandbox-profile-policy-alist-ref
                  receipt-alist
                  'checkpoint-store
                  #f))
           (cons 'repair-mode
                 (agentic-ai-lab-sandbox-profile-policy-alist-ref
                  receipt-alist
                  'repair-mode
                  #f))
           (cons 'action-classes
                 (agentic-ai-lab-sandbox-profile-policy-alist-ref
                  receipt-alist
                  'action-classes
                  '()))
           (cons 'runtime-owner
                 (agentic-ai-lab-sandbox-profile-policy-alist-ref
                  receipt-alist
                  'runtime-owner
                  #f))
           (cons 'valid?
                 (agentic-ai-lab-sandbox-profile-policy-alist-ref
                  receipt-alist
                  'valid?
                  #f))
           (cons 'diagnostic-count
                 (agentic-ai-lab-sandbox-profile-policy-alist-ref
                  receipt-alist
                  'diagnostic-count
                  0))
           (cons 'runtime-executed #f))))
      (list
       (cons 'policy-id #f)
       (cons 'backend-kind backend-kind)
       (cons 'backend-ref backend-ref)
       (cons 'sandbox-handle-class
             (agentic-ai-lab-sandbox-profile-policy-sandbox-handle-class
              profile-policy))
       (cons 'valid? #f)
       (cons 'diagnostic-count 1)
       (cons 'runtime-executed #f)))))

(def (agentic-ai-lab-sandbox-profile-policy-durable-diagnostics (profile-name : :symbol)
                                                          (backend-kind : :symbol)
                                                          profile-policy) => :list
  (let (durable-policy
        (agentic-ai-lab-sandbox-profile-policy-durable-policy profile-policy))
    (cond
     ((not durable-policy)
      (list
       (agentic-ai-lab-sandbox-profile-policy-diagnostic
        'missing-durable-placement-policy
        'durable
        'error
        (list
         (cons 'profile profile-name)
         (cons 'backend-kind backend-kind)
         (cons 'slot 'durable-policy)
         (cons 'requires 'sandbox-durable-placement)
         (cons 'recoverable? #t)))))
     ((not (agentic-ai-lab-durable-policy? durable-policy))
      (list
       (agentic-ai-lab-sandbox-profile-policy-diagnostic
        'invalid-durable-placement-policy
        'durable
        'error
        (list
         (cons 'profile profile-name)
         (cons 'backend-kind backend-kind)
         (cons 'slot 'durable-policy)
         (cons 'value durable-policy)
         (cons 'expected 'agentic-ai-lab-durable-policy)
         (cons 'recoverable? #t)))))
     (else
      (let (durable-diagnostics
            (agentic-ai-lab-durable-policy-diagnostics durable-policy))
        (if (null? durable-diagnostics)
          '()
          (list
           (agentic-ai-lab-sandbox-profile-policy-diagnostic
            'invalid-durable-placement-policy
            'durable
            'error
            (list
             (cons 'profile profile-name)
             (cons 'backend-kind backend-kind)
             (cons 'slot 'durable-policy)
             (cons 'policy
                   (agentic-ai-lab-durable-policy-name durable-policy))
             (cons 'diagnostics
                   (map agentic-ai-lab-durable-policy-diagnostic->alist
                        durable-diagnostics))
             (cons 'recoverable? #t))))))))))

;; agentic-ai-lab-sandbox-profile-policy-diagnostics
;;   : (-> Symbol Symbol PooSandboxBackendCapability PooSandboxProfilePolicy [Symbol] [POOObject])
;;   | doc m%
;;       `agentic-ai-lab-sandbox-profile-policy-diagnostics` compares effective
;;       profile capabilities with the selected backend's static POO capability
;;       object and returns POO diagnostic objects for unsupported capabilities
;;       and invalid resource policy.
;;
;;       # Examples
;;       ```scheme
;;       (agentic-ai-lab-sandbox-profile-policy-diagnostics
;;        'agent/gpu 'nono agentic-ai-lab-sandbox-backend-capability/nono
;;        (agentic-ai-lab-sandbox-profile-policy '(gpu-device)) '())
;;       ;; => POO diagnostic objects
;;       ```
(def (agentic-ai-lab-sandbox-profile-policy-diagnostics profile-name
                                                  backend-kind
                                                  backend-capability
                                                  profile-policy
                                                  profile-capabilities
                                                  .
                                                  maybe-resource-policy)
  (let* ((required
          (agentic-ai-lab-sandbox-profile-policy-effective-required
           profile-policy
           profile-capabilities))
         (resource-policy
          (if (null? maybe-resource-policy)
            (agentic-ai-lab-sandbox-profile-policy-resource-policy profile-policy)
            (car maybe-resource-policy))))
    (agentic-ai-lab-sandbox-profile-rows/tail
     (agentic-ai-lab-sandbox-profile-policy-required-capability-diagnostics
      profile-name
      backend-kind
      backend-capability
      required)
     (agentic-ai-lab-sandbox-profile-rows/tail
      (agentic-ai-lab-sandbox-profile-policy-resource-diagnostics
       profile-name
       backend-kind
       profile-capabilities
       resource-policy)
      (agentic-ai-lab-sandbox-profile-policy-durable-diagnostics
       profile-name
       backend-kind
       profile-policy)))))

(def (agentic-ai-lab-sandbox-profile-policy-required-capability-diagnostics/rev
      (profile-name : :symbol)
      (backend-kind : :symbol)
      (backend-capability :~ agentic-ai-lab-sandbox-backend-capability?)
      (required : :list)
      (diagnostics-rev : :list)) => :list
  (cond
   ((null? required) diagnostics-rev)
   ((agentic-ai-lab-sandbox-backend-capability-supports?
     backend-capability
     (car required))
    (agentic-ai-lab-sandbox-profile-policy-required-capability-diagnostics/rev
     profile-name
     backend-kind
     backend-capability
     (cdr required)
     diagnostics-rev))
   (else
    (agentic-ai-lab-sandbox-profile-policy-required-capability-diagnostics/rev
     profile-name
     backend-kind
     backend-capability
     (cdr required)
     (cons
      (agentic-ai-lab-sandbox-profile-policy-diagnostic
       'missing-backend-capability
       'capability
       'error
       (agentic-ai-lab-sandbox-profile-field-rows
        (profile profile-name)
        (backend-kind backend-kind)
        (slot 'capabilities)
        (required (car required))
        (supported
         (agentic-ai-lab-sandbox-backend-capability/capabilities
          backend-capability))
        (recoverable? #t)))
      diagnostics-rev)))))

(def (agentic-ai-lab-sandbox-profile-policy-required-capability-diagnostics
      (profile-name : :symbol)
      (backend-kind : :symbol)
      (backend-capability :~ agentic-ai-lab-sandbox-backend-capability?)
      (required : :list))
  (reverse
   (agentic-ai-lab-sandbox-profile-policy-required-capability-diagnostics/rev
    profile-name
    backend-kind
    backend-capability
    required
    '())))

;;; Boundary: sandbox profile policy validation binds backend capabilities to
;;; inherited profile policy before runtime sandbox materialization.
;; : (-> Symbol Symbol Symbol PooSandboxBackendCapability PooSandboxProfilePolicy [Symbol] POOObject)
(def (agentic-ai-lab-sandbox-profile-policy-validation profile-name
                                                 backend-kind
                                                 backend-ref
                                                 backend-capability
                                                 profile-policy
                                                 profile-capabilities
                                                 .
                                                 maybe-resource-policy)
  (let* ((resource-policy
          (if (null? maybe-resource-policy)
            (agentic-ai-lab-sandbox-profile-policy-resource-policy profile-policy)
            (car maybe-resource-policy)))
         (diagnostics
          (agentic-ai-lab-sandbox-profile-policy-diagnostics
           profile-name
           backend-kind
           backend-capability
           profile-policy
           profile-capabilities
           resource-policy))
         (valid? (null? diagnostics)))
    (object<-alist
     (list
      (cons 'kind agentic-ai-lab-sandbox-profile-policy-validation-kind)
      (cons 'schema agentic-ai-lab-sandbox-profile-policy-validation-kind)
      (cons 'valid? valid?)
      (cons 'profile profile-name)
      (cons 'backend-kind backend-kind)
      (cons 'backend-ref backend-ref)
      (cons 'required-capabilities
            (agentic-ai-lab-sandbox-profile-policy-effective-required
             profile-policy
             profile-capabilities))
      (cons 'backend-capabilities
            (agentic-ai-lab-sandbox-backend-capability/capabilities
             backend-capability))
      (cons 'resource-policy resource-policy)
      (cons 'durable-policy-ref
            (agentic-ai-lab-sandbox-profile-policy-durable-policy-ref
             profile-policy))
      (cons 'durable-policy-summary
            (agentic-ai-lab-sandbox-profile-policy-durable-summary
             profile-policy
             profile-name
             backend-kind
             backend-ref))
      (cons 'durable-valid?
            (and (agentic-ai-lab-sandbox-profile-policy-durable-policy-ref
                  profile-policy)
                 (null? (agentic-ai-lab-sandbox-profile-policy-durable-diagnostics
                         profile-name
                         backend-kind
                         profile-policy))))
      (cons 'sandbox-handle-class
            (agentic-ai-lab-sandbox-profile-policy-sandbox-handle-class
             profile-policy))
      (cons 'diagnostics
            (map agentic-ai-lab-sandbox-profile-policy-diagnostic->alist
                 diagnostics))
      (cons 'diagnostic-count (length diagnostics))
      (cons 'runtime-executed #f)))))

(def (agentic-ai-lab-sandbox-profile-policy-validation-valid? validation) => :boolean
  (if (and (object? validation)
           (.slot? validation 'valid?)
           (.ref validation 'valid?))
    #t #f))

;; : (-> PooSandboxProfilePolicyValidation [PooSandboxProfilePolicyDiagnostic])
(def (agentic-ai-lab-sandbox-profile-policy-validation-diagnostics validation)
  (agentic-ai-lab-sandbox-profile-policy-object-slot/default
   validation
   'diagnostics
   '()))

;; : (-> PooSandboxProfilePolicyValidation Fixnum)
(def (agentic-ai-lab-sandbox-profile-policy-validation-diagnostic-count validation)
  (agentic-ai-lab-sandbox-profile-policy-object-slot/default
   validation
   'diagnostic-count
   0))

;; : (-> PooSandboxProfilePolicyProjection PooSandboxProfilePolicyValidation)
(def (agentic-ai-lab-sandbox-profile-policy-projection-validation projection)
  (agentic-ai-lab-sandbox-profile-policy-object-slot/default
   projection
   'validation
   #f))

(def (agentic-ai-lab-sandbox-profile-policy-projection-valid? projection) => :boolean
  (if (and (object? projection)
           (.slot? projection 'valid?)
           (.ref projection 'valid?))
    #t #f))

;; : (-> PooSandboxProfilePolicyProjection [PooSandboxProfilePolicyDiagnostic])
(def (agentic-ai-lab-sandbox-profile-policy-projection-diagnostics projection)
  (let (validation
        (agentic-ai-lab-sandbox-profile-policy-projection-validation projection))
    (if validation
      (agentic-ai-lab-sandbox-profile-policy-validation-diagnostics validation)
      '())))

;; : (-> Symbol Symbol Symbol PooSandboxBackendCapability PooSandboxProfilePolicy [Symbol] POOObject)
(def (agentic-ai-lab-sandbox-profile-policy-projection profile-name
                                                 backend-kind
                                                 backend-ref
                                                 backend-capability
                                                 profile-policy
                                                 profile-capabilities
                                                 .
                                                 maybe-resource-policy)
  (let (validation
        (agentic-ai-lab-sandbox-profile-policy-validation
         profile-name
         backend-kind
         backend-ref
         backend-capability
         profile-policy
         profile-capabilities
         (if (null? maybe-resource-policy)
           (agentic-ai-lab-sandbox-profile-policy-resource-policy profile-policy)
           (car maybe-resource-policy))))
    (object<-alist
     (list
      (cons 'kind agentic-ai-lab-sandbox-profile-policy-projection-kind)
      (cons 'schema agentic-ai-lab-sandbox-profile-policy-projection-kind)
      (cons 'profile profile-name)
      (cons 'backend-kind backend-kind)
      (cons 'backend-ref backend-ref)
      (cons 'validation validation)
      (cons 'valid?
            (agentic-ai-lab-sandbox-profile-policy-validation-valid? validation))
      (cons 'durable-policy-ref
            (agentic-ai-lab-sandbox-profile-policy-durable-policy-ref
             profile-policy))
      (cons 'durable-policy-summary
            (agentic-ai-lab-sandbox-profile-policy-durable-summary
             profile-policy
             profile-name
             backend-kind
             backend-ref))
      (cons 'durable-valid?
            (agentic-ai-lab-sandbox-profile-policy-object-slot/default
             validation
             'durable-valid?
             #f))
      (cons 'sandbox-handle-class
            (agentic-ai-lab-sandbox-profile-policy-sandbox-handle-class
             profile-policy))
      (cons 'runtime-owner "marlin-agent-core")
      (cons 'runtime-executed #f)))))
