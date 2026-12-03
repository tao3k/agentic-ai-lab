;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;;
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Boundary: structured agent-sandbox profile validation.
;;; Invariant: invalid filesystem/resource markers are reported before runtime handoff.

(import (only-in :tao3k/agentic-ai-lab/modules/funflow/control-plane/failure raise-control-plane-failure)
        :tao3k/agentic-ai-lab/modules/agent-sandbox/alist
        :tao3k/agentic-ai-lab/modules/agent-sandbox/projection-syntax
        :tao3k/agentic-ai-lab/modules/agent-sandbox/profile-data)

(export agent-sandbox-required-field-errors
        agent-sandbox-profile-validation-errors
        agent-sandbox-profile-resource-policy-filesystem-entry?
        agent-sandbox-profile-resource-policy-filesystem-entry
        agent-sandbox-profile-resource-policy-structured-filesystem-entry?
        agent-sandbox-profile-resource-policy-has-structured-filesystem?
        agent-sandbox-profile-resource-policy-filesystem-diagnostics
        agent-sandbox-validate-profile)

(def (agent-sandbox-validation-error field code)
  (using ((field : :symbol) (code : :symbol))
    (agent-sandbox-field-rows
   (field field)
   (code code))))

;;; Validation errors are data, not strings, so tests and Marlin bridge code can
;;; distinguish missing fields from schema mismatch without parsing messages.
(def (agent-sandbox-required-field-errors/rev alist specs errors-rev)
  (using ((specs :- :list) (errors-rev :- :list))
    (if (null? specs)
    errors-rev
    (let* ((spec (car specs))
           (key (car spec))
           (valid? (cdr spec))
           (entry (and alist (assoc key alist))))
      (agent-sandbox-required-field-errors/rev
       alist
       (cdr specs)
       (if (and entry (valid? (cdr entry)))
         errors-rev
         (cons (agent-sandbox-validation-error key 'missing-or-invalid)
               errors-rev)))))))

(def (agent-sandbox-required-field-errors alist (specs : :list))
  (reverse (agent-sandbox-required-field-errors/rev alist specs '())))

;;; Profile validation checks the contract-owned fields only. Backend-specific
;;; policy contents remain descriptor/runtime concerns.
;; | AgentSandboxRequiredFieldValue = (U Symbol String Pair #f)
(def (agent-sandbox-profile-required-value? value) => :boolean
  (if value #t #f))

;;; Boundary: agent sandbox profile validation errors is the policy-visible
;;; edge for sandbox behavior, keeping validation, lookup, or projection
;;; responsibilities centralized for callers.
;; : (-> AgentSandboxProfile [ValidationError])
(def (agent-sandbox-profile-validation-errors profile)
  (let* ((errors-rev
          (if (eq? (agent-sandbox-profile-ref profile 'schema #f)
                   +agent-sandbox-profile-schema+)
            '()
            (list (agent-sandbox-validation-error 'schema
                                                  'schema-mismatch))))
         (errors-rev
          (agent-sandbox-rows-into/rev
           (agent-sandbox-required-field-errors
            profile
            (list (cons 'backend-kind agent-sandbox-profile-required-value?)
                  (cons 'backend-ref agent-sandbox-profile-required-value?)))
           errors-rev))
         (errors-rev
          (agent-sandbox-rows-into/rev
           (agent-sandbox-profile-filesystem-sandbox-errors profile)
           errors-rev)))
    (reverse errors-rev)))

;;; Resource policies only make sense when the profile also declares a
;;; filesystem sandbox capability and a concrete filesystem resource boundary.
;;; A bare symbol or `(filesystem . scoped)` is an unsafe marker: it says a
;;; filesystem sandbox exists without naming the scope and materialization hook.
;; | AgentSandboxCapability = (U Symbol Pair)
(def (agent-sandbox-profile-filesystem-capability? capability) => :boolean
  (cond
   ((symbol? capability)
    (if (or (eq? capability 'filesystem)
            (eq? capability 'filesystem-read)
            (eq? capability 'filesystem-write))
      #t
      #f))
   ((pair? capability)
    (agent-sandbox-profile-filesystem-capability? (car capability)))
   (else #f)))

;;; Boundary: agent sandbox profile capabilities have filesystem predicate is
;;; the policy-visible edge for sandbox behavior, keeping validation, lookup,
;;; or projection responsibilities centralized for callers.
(def (agent-sandbox-profile-capabilities-have-filesystem? capabilities) => :boolean
  (cond
   ((null? capabilities) #f)
   ((not (pair? capabilities)) #f)
   ((agent-sandbox-profile-filesystem-capability? (car capabilities)) #t)
   (else
    (agent-sandbox-profile-capabilities-have-filesystem? (cdr capabilities)))))

;; | AgentSandboxResourcePolicyEntry = (U Symbol Pair)
;;; Boundary: agent sandbox profile resource policy filesystem entry is the
;;; policy-visible edge for sandbox behavior, keeping validation, lookup, or
;;; projection responsibilities centralized for callers.
(def (agent-sandbox-profile-resource-policy-filesystem-entry? resource) => :boolean
  (cond
   ((symbol? resource)
    (eq? resource 'filesystem))
   ((pair? resource)
    (eq? (car resource) 'filesystem))
   (else #f)))

;;; Boundary: agent sandbox profile resource policy has filesystem predicate is
;;; the policy-visible edge for sandbox behavior, keeping validation, lookup,
;;; or projection responsibilities centralized for callers.
(def (agent-sandbox-profile-resource-policy-has-filesystem? resource-policy) => :boolean
  (cond
   ((null? resource-policy) #f)
   ((not (pair? resource-policy)) #f)
   ((agent-sandbox-profile-resource-policy-filesystem-entry?
     (car resource-policy)) #t)
   (else
    (agent-sandbox-profile-resource-policy-has-filesystem?
     (cdr resource-policy)))))

;;; Boundary: agent sandbox profile resource policy spec has key predicate is
;;; the policy-visible edge for sandbox behavior, keeping validation, lookup,
;;; or projection responsibilities centralized for callers.
(def (agent-sandbox-profile-resource-policy-spec-has-key? spec key)
  (using (key : :symbol)
    (cond
   ((null? spec) #f)
   ((not (pair? spec)) #f)
   ((and (pair? (car spec))
         (eq? (caar spec) key))
    #t)
   (else
    (agent-sandbox-profile-resource-policy-spec-has-key? (cdr spec) key)))))

(def (agent-sandbox-profile-resource-policy-spec-has-anchor? spec) => :boolean
  (if (or (agent-sandbox-profile-resource-policy-spec-has-key? spec 'mounts)
          (agent-sandbox-profile-resource-policy-spec-has-key? spec 'workspace)
          (agent-sandbox-profile-resource-policy-spec-has-key? spec 'paths)
          (agent-sandbox-profile-resource-policy-spec-has-key? spec 'root)
          (agent-sandbox-profile-resource-policy-spec-has-key? spec 'volume)
          (agent-sandbox-profile-resource-policy-spec-has-key? spec 'snapshot))
    #t
    #f))

(def (agent-sandbox-profile-string-prefix? prefix value)
  (using ((prefix : :string) (value : :string))
    (let ((prefix-length (string-length prefix))
        (value-length (string-length value)))
    (if (and (<= prefix-length value-length)
             (string=? (substring value 0 prefix-length) prefix))
      #t
      #f))))

(def (agent-sandbox-profile-string-suffix? suffix value)
  (using ((suffix : :string) (value : :string))
    (let ((suffix-length (string-length suffix))
        (value-length (string-length value)))
    (if (and (<= suffix-length value-length)
             (string=?
              (substring value (- value-length suffix-length) value-length)
              suffix))
      #t
      #f))))

(def (agent-sandbox-profile-string-at? needle value index)
  (using ((needle : :string) (value : :string) (index : :fixnum))
    (let (needle-length (string-length needle))
    (if (and (<= (+ index needle-length) (string-length value))
             (string=? (substring value index (+ index needle-length))
                       needle))
      #t
      #f))))

;; agent-sandbox-profile-string-contains?
;;   : (-> String String Boolean)
;;   | contract: checks whether value contains needle without regex semantics.
;;   | doc m%
;;     # Examples
;;     ```scheme
;;     (agent-sandbox-profile-string-contains? "sandbox" "agent-sandbox-profile")
;;     ;; result: #t
;;     (agent-sandbox-profile-string-contains? "nono" "agent-sandbox-profile")
;;     ;; result: #f
;;     ```
(def (agent-sandbox-profile-string-contains? needle value)
  (using ((needle : :string) (value : :string))
    (if (string-contains value needle) #t #f)))

(def (agent-sandbox-profile-absolute-path? value)
  (using (value : :string)
    (if (and (> (string-length value) 0)
           (char=? (string-ref value 0) #\/))
    #t
    #f)))

(def (agent-sandbox-profile-parent-path? value)
  (using (value : :string)
    (if (or (string=? value "..")
          (agent-sandbox-profile-string-prefix? "../" value)
          (agent-sandbox-profile-string-suffix? "/.." value)
          (agent-sandbox-profile-string-contains? "/../" value))
    #t
    #f)))

(def (agent-sandbox-profile-relative-path-shape? value) => :boolean
  (if (and (string? value)
           (> (string-length value) 0)
           (not (agent-sandbox-profile-absolute-path? value))
           (not (agent-sandbox-profile-parent-path? value)))
    #t
    #f))

(def (agent-sandbox-profile-static-source-path? value) => :boolean
  (if (and (agent-sandbox-profile-relative-path-shape? value)
           (file-exists? value))
    #t
    #f))

(def (agent-sandbox-profile-sandbox-target-path? value) => :boolean
  (if (and (string? value)
           (> (string-length value) 0)
           (agent-sandbox-profile-absolute-path? value)
           (not (agent-sandbox-profile-parent-path? value)))
    #t
    #f))

(def (agent-sandbox-profile-env-source? value) => :boolean
  (if (and (string? value)
           (agent-sandbox-profile-string-prefix? "$" value)
           (> (string-length value) 1))
    #t
    #f))

;;; Boundary: agent sandbox profile path join is the policy-visible edge for
;;; sandbox behavior, keeping validation, lookup, or projection
;;; responsibilities centralized for callers.
(def (agent-sandbox-profile-path-join base path)
  (using ((base : :string) (path : :string))
    (if (string=? base ".")
    path
    (string-append base "/" path))))

(def (agent-sandbox-profile-path-entry-ref key entry default)
  (using (key : :symbol)
    (agent-sandbox-alist-ref entry key default)))

(def (agent-sandbox-profile-filesystem-diagnostic code payload)
  (using ((code : :symbol) (payload : :list))
    (agent-sandbox-field-rows/tail
   payload
   (field 'resource-policy)
   (code code))))

;;; Static source diagnostics distinguish runtime/env/static paths before path
;;; existence checks, preserving the original resource entry in every error.
(def (agent-sandbox-profile-static-source-diagnostics entry)
  (using (entry : :list)
    (let* ((source (agent-sandbox-profile-path-entry-ref 'source entry #f))
         (source-kind
          (agent-sandbox-profile-path-entry-ref 'source-kind entry 'static))
         (role (agent-sandbox-profile-path-entry-ref 'role entry #f))
         (marker (agent-sandbox-profile-path-entry-ref 'project-marker
                                                       entry
                                                       #f)))
    (cond
     ((eq? source-kind 'runtime) '())
     ((eq? source-kind 'env)
      (let* ((errors-rev
              (if (agent-sandbox-profile-env-source? source)
                '()
                (list (agent-sandbox-profile-filesystem-diagnostic
                       'invalid-env-source
                       (agent-sandbox-field-rows
                        (source source)
                        (entry entry))))))
             (errors-rev
              (if (eq? role 'project-workspace)
                (cons (agent-sandbox-profile-filesystem-diagnostic
                       'dynamic-project-workspace-source
                       (agent-sandbox-field-rows
                        (source source)
                        (entry entry)))
                      errors-rev)
                errors-rev)))
        (reverse errors-rev)))
     ((not (agent-sandbox-profile-static-source-path? source))
      (list (agent-sandbox-profile-filesystem-diagnostic
             'invalid-static-source-path
             (agent-sandbox-field-rows
              (source source)
              (entry entry)))))
     ((and (eq? role 'project-workspace)
           (not (and (agent-sandbox-profile-relative-path-shape? marker)
                     (file-exists?
                      (agent-sandbox-profile-path-join source marker)))))
      (list (agent-sandbox-profile-filesystem-diagnostic
             'missing-project-workspace-marker
             (agent-sandbox-field-rows
              (source source)
              (project-marker marker)
              (entry entry)))))
     (else '())))))

;;; Boundary: agent sandbox profile target path diagnostics is the policy-
;;; visible edge for sandbox behavior, keeping validation, lookup, or
;;; projection responsibilities centralized for callers.
(def (agent-sandbox-profile-target-path-diagnostics entry)
  (using (entry : :list)
    (let (target (agent-sandbox-profile-path-entry-ref 'target entry #f))
    (if (or (not target)
            (agent-sandbox-profile-sandbox-target-path? target))
      '()
      (list (agent-sandbox-profile-filesystem-diagnostic
             'invalid-sandbox-target-path
             (agent-sandbox-field-rows
              (target target)
              (entry entry))))))))

;;; Boundary: agent sandbox profile filesystem path entry diagnostics is the
;;; policy-visible edge for sandbox behavior, keeping validation, lookup, or
;;; projection responsibilities centralized for callers.
;; : (-> Alist [ValidationError])
(def (agent-sandbox-profile-filesystem-path-entry-diagnostics entry)
  (if (list? entry)
    (let* ((errors-rev
            (agent-sandbox-rows-into/rev
             (agent-sandbox-profile-static-source-diagnostics entry)
             '()))
           (errors-rev
            (agent-sandbox-rows-into/rev
             (agent-sandbox-profile-target-path-diagnostics entry)
             errors-rev)))
      (reverse errors-rev))
    (list (agent-sandbox-profile-filesystem-diagnostic
           'invalid-filesystem-path-entry
           (agent-sandbox-field-rows
            (entry entry))))))

(def (agent-sandbox-profile-project-workspace-path-entry? entry) => :boolean
  (if (and (list? entry)
           (eq? (agent-sandbox-profile-path-entry-ref 'role entry #f)
                'project-workspace))
    #t
    #f))

;;; Boundary: agent sandbox profile paths have project workspace predicate is
;;; the policy-visible edge for sandbox behavior, keeping validation, lookup,
;;; or projection responsibilities centralized for callers.
(def (agent-sandbox-profile-paths-have-project-workspace? entries) => :boolean
  (cond
   ((null? entries) #f)
   ((not (pair? entries)) #f)
   ((agent-sandbox-profile-project-workspace-path-entry? (car entries)) #t)
   (else
    (agent-sandbox-profile-paths-have-project-workspace? (cdr entries)))))

;;; Path diagnostics fan out over every declared path entry so sandbox profiles
;;; can report all bad mounts instead of failing on the first row.
(def (agent-sandbox-profile-entry-diagnostics/rev entry-diagnostics entry errors)
  (using ((entry-diagnostics : :procedure) (errors : :list))
    (foldl cons errors (entry-diagnostics entry))))

(def (agent-sandbox-profile-entries-diagnostics entry-diagnostics entries)
  (using ((entry-diagnostics : :procedure) (entries : :list))
    (foldr
   (lambda (entry tail)
     (foldr cons tail (entry-diagnostics entry)))
   '()
   entries)))

;; : (-> [Alist] [ValidationError])
(def (agent-sandbox-profile-filesystem-paths-diagnostics entries)
  (cond
   ((not (pair? entries))
    (list (agent-sandbox-profile-filesystem-diagnostic
           'missing-filesystem-paths
           (agent-sandbox-field-rows
            (paths entries)))))
   (else
    (agent-sandbox-profile-entries-diagnostics
     agent-sandbox-profile-filesystem-path-entry-diagnostics
     entries))))

;;; Boundary: agent sandbox profile filesystem mount entry diagnostics is the
;;; policy-visible edge for sandbox behavior, keeping validation, lookup, or
;;; projection responsibilities centralized for callers.
;; : (-> Alist [ValidationError])
(def (agent-sandbox-profile-filesystem-mount-entry-diagnostics entry)
  (if (list? entry)
    (let* ((errors-rev
            (agent-sandbox-rows-into/rev
             (agent-sandbox-profile-static-source-diagnostics entry)
             '()))
           (errors-rev
            (agent-sandbox-rows-into/rev
             (agent-sandbox-profile-target-path-diagnostics entry)
             errors-rev)))
      (reverse errors-rev))
    (list (agent-sandbox-profile-filesystem-diagnostic
           'invalid-filesystem-mount-entry
           (agent-sandbox-field-rows
            (entry entry))))))

;;; Mount diagnostics mirror path diagnostics because project-copy and runtime
;;; mounts share validation shape but keep separate error codes.
;; : (-> [Alist] [ValidationError])
(def (agent-sandbox-profile-filesystem-mounts-diagnostics entries)
  (cond
   ((not (pair? entries))
    (list (agent-sandbox-profile-filesystem-diagnostic
           'missing-filesystem-mounts
           (agent-sandbox-field-rows
            (mounts entries)))))
   (else
    (agent-sandbox-profile-entries-diagnostics
     agent-sandbox-profile-filesystem-mount-entry-diagnostics
     entries))))

(def (agent-sandbox-profile-resource-policy-entry-value resource-policy key default)
  (using (key : :symbol)
    (agent-sandbox-alist-ref resource-policy key default)))

;;; Boundary: agent sandbox profile resource policy filesystem entry is the
;;; policy-visible edge for sandbox behavior, keeping validation, lookup, or
;;; projection responsibilities centralized for callers.
;; : (-> ResourcePolicy MaybeAgentSandboxResourcePolicyEntry)
(def (agent-sandbox-profile-resource-policy-filesystem-entry resource-policy)
  (cond
   ((null? resource-policy) #f)
   ((not (pair? resource-policy)) #f)
   ((agent-sandbox-profile-resource-policy-filesystem-entry?
     (car resource-policy))
    (car resource-policy))
   (else
    (agent-sandbox-profile-resource-policy-filesystem-entry
     (cdr resource-policy)))))

;;; Boundary: agent sandbox profile resource path diagnostics is the policy-
;;; visible edge for sandbox behavior, keeping validation, lookup, or
;;; projection responsibilities centralized for callers.
;; : (-> MaybeAgentSandboxPaths [ValidationError])
(def (agent-sandbox-profile-resource-path-diagnostics paths)
  (if paths
    (agent-sandbox-profile-filesystem-paths-diagnostics paths)
    '()))

;;; Boundary: agent sandbox profile resource mount diagnostics is the policy-
;;; visible edge for sandbox behavior, keeping validation, lookup, or
;;; projection responsibilities centralized for callers.
;; : (-> MaybeAgentSandboxMounts MaybeAgentSandboxMounts [ValidationError])
(def (agent-sandbox-profile-resource-mount-diagnostics mounts top-level-mounts)
  (cond
   ((list? mounts)
    (agent-sandbox-profile-filesystem-mounts-diagnostics mounts))
   ((eq? mounts 'declared)
    (agent-sandbox-profile-filesystem-mounts-diagnostics top-level-mounts))
   (else '())))

;;; Materialization diagnostics are the structured sandbox gate: a filesystem
;;; scope is only valid when at least one concrete anchor can produce it.
(def (agent-sandbox-profile-resource-policy-materialization-diagnostics spec resource-policy)
  (using (spec : :list)
    (let* ((scope (agent-sandbox-alist-ref spec 'scope #f))
         (paths (agent-sandbox-alist-ref spec 'paths #f))
         (mounts (agent-sandbox-alist-ref spec 'mounts #f))
         (top-level-mounts
          (agent-sandbox-profile-resource-policy-entry-value
           resource-policy
           'mounts
           #f))
         (materialized-by
          (agent-sandbox-alist-ref spec 'materialized-by #f))
         (path-errors
          (agent-sandbox-profile-resource-path-diagnostics paths))
         (mount-errors
          (agent-sandbox-profile-resource-mount-diagnostics
           mounts
           top-level-mounts))
         (has-path-anchor? (and paths #t))
         (has-mount-anchor?
          (or (list? mounts) (eq? mounts 'declared)))
         (has-dynamic-runtime-anchor?
          (and (eq? mounts 'runtime)
               (eq? materialized-by 'runtime)))
         (has-provider-anchor?
          (or (agent-sandbox-alist-ref spec 'snapshot #f)
              (agent-sandbox-alist-ref spec 'volume #f))))
    (let* ((errors-rev
            (if scope
              '()
              (list (agent-sandbox-profile-filesystem-diagnostic
                     'missing-filesystem-scope
                     (agent-sandbox-field-rows
                      (filesystem spec))))))
           (errors-rev
            (if (and (eq? scope 'project-workspace)
                     (not (agent-sandbox-profile-paths-have-project-workspace?
                           paths)))
              (cons (agent-sandbox-profile-filesystem-diagnostic
                     'missing-project-workspace-path
                     (agent-sandbox-field-rows
                      (paths paths)))
                    errors-rev)
              errors-rev))
           (errors-rev
            (agent-sandbox-rows-into/rev path-errors errors-rev))
           (errors-rev
            (agent-sandbox-rows-into/rev mount-errors errors-rev))
           (errors-rev
            (if (or has-path-anchor?
                    has-mount-anchor?
                    has-dynamic-runtime-anchor?
                    has-provider-anchor?)
              errors-rev
              (cons (agent-sandbox-profile-filesystem-diagnostic
                     'missing-filesystem-materialization
                     (agent-sandbox-field-rows
                      (filesystem spec)))
                    errors-rev))))
      (reverse errors-rev)))))

;;; Boundary: agent sandbox profile resource policy filesystem diagnostics is
;;; the policy-visible edge for sandbox behavior, keeping validation, lookup,
;;; or projection responsibilities centralized for callers.
;; : (-> ResourcePolicy [ValidationError])
(def (agent-sandbox-profile-resource-policy-filesystem-diagnostics
      resource-policy)
  (let (filesystem-entry
        (agent-sandbox-profile-resource-policy-filesystem-entry
         resource-policy))
    (cond
     ((not filesystem-entry) '())
     ((not (agent-sandbox-profile-resource-policy-structured-filesystem-entry?
            filesystem-entry))
      (list (agent-sandbox-profile-filesystem-diagnostic
             'unsafe-filesystem-sandbox-resource
             (agent-sandbox-field-rows
              (requires '(filesystem scope materialization-anchor))
              (resource-policy resource-policy)))))
     (else
      (agent-sandbox-profile-resource-policy-materialization-diagnostics
       (cdr filesystem-entry)
       resource-policy)))))

(def (agent-sandbox-profile-resource-policy-structured-filesystem-entry?
      resource) => :boolean
  (if (and (pair? resource)
           (eq? (car resource) 'filesystem)
           (list? (cdr resource))
           (agent-sandbox-profile-resource-policy-spec-has-key? (cdr resource)
                                                                'scope)
           (agent-sandbox-profile-resource-policy-spec-has-anchor?
            (cdr resource)))
    #t
    #f))

;;; Boundary: agent sandbox profile resource policy has structured filesystem
;;; predicate is the policy-visible edge for sandbox behavior, keeping
;;; validation, lookup, or projection responsibilities centralized for callers.
(def (agent-sandbox-profile-resource-policy-has-structured-filesystem?
      resource-policy) => :boolean
  (cond
   ((null? resource-policy) #f)
   ((not (pair? resource-policy)) #f)
   ((agent-sandbox-profile-resource-policy-structured-filesystem-entry?
     (car resource-policy))
    #t)
   (else
    (agent-sandbox-profile-resource-policy-has-structured-filesystem?
     (cdr resource-policy)))))

;;; Filesystem sandbox errors cross-check capability and resource policy so a
;;; profile cannot claim isolation without a materialized filesystem boundary.
;; : (-> AgentSandboxProfile [ValidationError])
(def (agent-sandbox-profile-filesystem-sandbox-errors profile)
  (let* ((resource-policy (agent-sandbox-profile-resource-policy profile))
         (capabilities (agent-sandbox-profile-capabilities profile))
         (has-filesystem-capability?
          (agent-sandbox-profile-capabilities-have-filesystem? capabilities))
         (has-filesystem-resource?
          (agent-sandbox-profile-resource-policy-has-filesystem?
           resource-policy)))
    (let* ((errors-rev
            (if (and (not (null? resource-policy))
                     (not has-filesystem-capability?))
              (list (agent-sandbox-field-rows
                     (field 'capabilities)
                     (code 'missing-filesystem-sandbox-capability)
                     (requires 'resource-policy)
                     (resource-policy resource-policy)))
              '()))
           (errors-rev
            (if (and has-filesystem-capability?
                     (not has-filesystem-resource?))
              (cons (agent-sandbox-field-rows
                     (field 'resource-policy)
                     (code 'missing-filesystem-sandbox-resource)
                     (requires 'filesystem)
                     (resource-policy resource-policy))
                    errors-rev)
              errors-rev))
           (errors-rev
            (if has-filesystem-resource?
              (agent-sandbox-rows-into/rev
               (agent-sandbox-profile-resource-policy-filesystem-diagnostics
                resource-policy)
               errors-rev)
              errors-rev)))
      (reverse errors-rev))))

;;; Validation raises typed control-plane failures at the Scheme boundary before
;;; malformed profile data reaches adapter or Marlin bridge code.
;; : (-> AgentSandboxProfile AgentSandboxProfile)
(def (agent-sandbox-validate-profile profile)
  (let (errors (agent-sandbox-profile-validation-errors profile))
    (if (null? errors)
      profile
      (raise-control-plane-failure
       'agent-sandbox
       'invalid-agent-sandbox-profile
       "invalid agent sandbox profile"
       (agent-sandbox-field-rows
        (errors errors)
        (profile profile))))))
