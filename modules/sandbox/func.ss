;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;;
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Boundary: user-facing agent sandbox profile declarations.
;;; Invariant: profiles are inert data until a runtime bridge consumes them.

(import (only-in :clan/poo/object .o .ref object<-alist object?)
        (only-in :clan/poo/type element?)
        (only-in :tao3k/agentic-ai-lab/modules/sandbox/profile-data
                 make-agent-sandbox-backend-profile)
        (only-in :tao3k/agentic-ai-lab/modules/sandbox/profile-descriptor
                 agent-sandbox-profile-descriptor->profile
                 make-agent-sandbox-profile-descriptor)
        (only-in :tao3k/agentic-ai-lab/modules/sandbox/profile-projection
                 agent-sandbox-profile-handoff-summary
                 agent-sandbox-profile-runtime-summary)
        :tao3k/agentic-ai-lab/modules/sandbox/profile-contract
        :tao3k/agentic-ai-lab/modules/sandbox/projection-syntax
        (only-in :tao3k/agentic-ai-lab/modules/sandbox/policy-support/policy-backend-capability
                 agentic-ai-lab-sandbox-backend-capability-registry-ref
                 agentic-ai-lab-sandbox-backend-capability-registry/default)
        (only-in :tao3k/agentic-ai-lab/modules/sandbox/policy-support/policy-profile-core
                 agentic-ai-lab-sandbox-profile-policy/default)
        (only-in :tao3k/agentic-ai-lab/modules/sandbox/policy-support/policy-profile-validation
                 agentic-ai-lab-sandbox-profile-policy-projection
                 agentic-ai-lab-sandbox-profile-policy-projection-diagnostics
                 agentic-ai-lab-sandbox-profile-policy-projection-valid?
                 agentic-ai-lab-sandbox-profile-policy-validation)
        :tao3k/yuanxu/utilities/final-projection-syntax)

(import :tao3k/agentic-ai-lab/modules/sandbox/config-form-support)
;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later
;;; Pure data refinement and Contract admission; no module selection or effects.
(import (only-in :clan/poo/object .mix)
        (only-in :clan/poo/type validate)
        (only-in "types.ss" AgenticAILabSandboxProfileContract))
(export normalize-sandbox-profile agentic-ai-lab-sandbox-profile?
        agentic-ai-lab-sandbox-profile-name
        agentic-ai-lab-sandbox-profile-backend-kind
        agentic-ai-lab-sandbox-profile-backend-ref
        agentic-ai-lab-sandbox-profile-network-policy
        agentic-ai-lab-sandbox-profile-capabilities
        agentic-ai-lab-sandbox-profile-resource-policy
        agentic-ai-lab-sandbox-profile-metadata
        agentic-ai-lab-sandbox-profile-recipe-portable?
        agentic-ai-lab-sandbox-profile->descriptor
        agentic-ai-lab-sandbox-profile->profile
        agentic-ai-lab-sandbox-profile->alist
        agentic-ai-lab-sandbox-profile-backend-capability/registry
        agentic-ai-lab-sandbox-profile-backend-capability
        agentic-ai-lab-sandbox-profile-policy-validation-receipt/registry
        agentic-ai-lab-sandbox-profile-policy-validation-receipt
        agentic-ai-lab-sandbox-profile-policy-projection-receipt/registry
        agentic-ai-lab-sandbox-profile-policy-projection-receipt
        agentic-ai-lab-sandbox-profile-policy-projections-valid?
        agentic-ai-lab-sandbox-profile-policy-presentation-diagnostics
        agentic-ai-lab-sandbox-profile-runtime-intent/registry
        agentic-ai-lab-sandbox-profile-runtime-intent
        agentic-ai-lab-sandbox-profile-runtime-summary
        agentic-ai-lab-sandbox-profile-handoff-summary
        agentic-ai-lab-sandbox-profile-names
        agentic-ai-lab-sandbox-profile-alists
        agentic-ai-lab-sandbox-profile-by-name
        agenticAiLabSandboxProfilesPresentation/registry
        agenticAiLabSandboxProfilesPresentation)
(def (normalize-sandbox-profile defaults config)
  (validate AgenticAILabSandboxProfileContract
    (if (eq? defaults config) config (.mix config defaults))))

;;; Kind guards keep downstream tools independent of constructor identity while
;;; still allowing POO slot extension behind the public recipe surface.
(def (agentic-ai-lab-sandbox-profile? value) => :boolean
  (if (element? AgenticAILabSandboxProfileContract value) #t #f))

;;; Accessors stay as thin `.ref` wrappers so callers do not reach into the POO
;;; object directly or duplicate slot names across tests and runtime bridges.
(def (agentic-ai-lab-sandbox-profile-name (profile :~ object?))
  (.ref profile 'name))

(def (agentic-ai-lab-sandbox-profile-backend-kind (profile :~ object?))
  (.ref profile 'backend-kind))

(def (agentic-ai-lab-sandbox-profile-backend-ref (profile :~ object?))
  (.ref profile 'backend-ref))

(def (agentic-ai-lab-sandbox-profile-network-policy (profile :~ object?))
  (.ref profile 'network-policy))

(def (agentic-ai-lab-sandbox-profile-capabilities (profile :~ object?))
  (.ref profile 'capabilities))

(def (agentic-ai-lab-sandbox-profile-resource-policy (profile :~ object?))
  (.ref profile 'resource-policy))

(def (agentic-ai-lab-sandbox-profile-metadata (profile :~ object?))
  (.ref profile 'metadata))

;;; Descriptor projection is the boundary where inert user recipes start
;;; participating in the existing sandbox profile validation contract.
(def (agentic-ai-lab-sandbox-profile-recipe-path-separator? character)
  (using (character : :char)
    (if (or (char=? character #\/)
          (char=? character #\\))
    #t #f)))

(def (agentic-ai-lab-sandbox-profile-recipe-ascii-letter? character)
  (using (character : :char)
    (if (or (and (char>=? character #\a) (char<=? character #\z))
          (and (char>=? character #\A) (char<=? character #\Z)))
    #t #f)))

(def (agentic-ai-lab-sandbox-profile-recipe-file-uri? value)
  (using (value : :string)
    (if (and (>= (string-length value) 5)
           (char-ci=? (string-ref value 0) #\f)
           (char-ci=? (string-ref value 1) #\i)
           (char-ci=? (string-ref value 2) #\l)
           (char-ci=? (string-ref value 3) #\e)
           (char=? (string-ref value 4) #\:))
    #t #f)))

(def (agentic-ai-lab-sandbox-profile-recipe-absolute-path? value)
  (using (value : :string)
    (let (length (string-length value))
    (if (or (and (> length 0)
                 (agentic-ai-lab-sandbox-profile-recipe-path-separator?
                  (string-ref value 0)))
            (and (>= length 3)
                 (agentic-ai-lab-sandbox-profile-recipe-ascii-letter?
                  (string-ref value 0))
                 (char=? (string-ref value 1) #\:)
                 (agentic-ai-lab-sandbox-profile-recipe-path-separator?
                  (string-ref value 2)))
            (agentic-ai-lab-sandbox-profile-recipe-file-uri? value))
      #t #f))))

(def (agentic-ai-lab-sandbox-profile-recipe-source-segment-portable? value start end)
  (using ((value : :string) (start : :integer) (end : :integer))
    (let (length (- end start))
    (if (and (> length 0)
             (not (and (= length 1)
                       (char=? (string-ref value start) #\.)))
             (not (and (= length 2)
                       (char=? (string-ref value start) #\.)
                       (char=? (string-ref value (+ start 1)) #\.))))
      #t #f))))

(def (agentic-ai-lab-sandbox-profile-recipe-source-portable? value) => :boolean
  (if (and (string? value)
           (not (agentic-ai-lab-sandbox-profile-recipe-absolute-path? value))
           (or (string=? value ".")
               (let (length (string-length value))
                 (and (> length 0)
                      (let loop ((index 0) (segment-start 0))
                        (cond
                         ((= index length)
                          (agentic-ai-lab-sandbox-profile-recipe-source-segment-portable?
                           value segment-start index))
                         ((or (char=? (string-ref value index) #\\)
                              (char=? (string-ref value index) #\:))
                          #f)
                         ((char=? (string-ref value index) #\/)
                          (and
                           (agentic-ai-lab-sandbox-profile-recipe-source-segment-portable?
                            value segment-start index)
                           (loop (+ index 1) (+ index 1))))
                         (else
                          (loop (+ index 1) segment-start))))))))
    #t #f))

(def (agentic-ai-lab-sandbox-profile-recipe-project-marker-portable? value) => :boolean
  (if (and (agentic-ai-lab-sandbox-profile-recipe-project-marker-name-portable? value)
           (andmap
            agentic-ai-lab-sandbox-profile-recipe-project-marker-character-portable?
            (string->list value)))
    #t #f))

(def (agentic-ai-lab-sandbox-profile-recipe-project-marker-name-portable? value) => :boolean
  (if (and (string? value)
           (not (member value '("" "." ".."))))
    #t #f))

(def (agentic-ai-lab-sandbox-profile-recipe-project-marker-character-portable? value)
  (using (value : :char)
    (if (and (not (agentic-ai-lab-sandbox-profile-recipe-path-separator? value))
           (not (char=? value #\:)))
    #t #f)))

(def (agentic-ai-lab-sandbox-profile-recipe-datum-portable? datum) => :boolean
  (cond
   ((string? datum)
    (not (agentic-ai-lab-sandbox-profile-recipe-absolute-path? datum)))
   ((pair? datum)
    (if (and
         (not (and (symbol? (car datum))
                   (eq? (car datum) 'target)))
         (or (not (and (symbol? (car datum))
                       (eq? (car datum) 'source)))
             (agentic-ai-lab-sandbox-profile-recipe-source-portable? (cdr datum)))
         (or (not (and (symbol? (car datum))
                       (eq? (car datum) 'project-marker)))
             (agentic-ai-lab-sandbox-profile-recipe-project-marker-portable? (cdr datum)))
         (agentic-ai-lab-sandbox-profile-recipe-datum-portable? (car datum))
         (agentic-ai-lab-sandbox-profile-recipe-datum-portable? (cdr datum)))
      #t #f))
   (else #t)))

;; Recipes are portable declarations. Concrete sandbox mount paths belong to
;; the backend materialization boundary, never to the composable POO object.
(def (agentic-ai-lab-sandbox-profile-recipe-portable? profile) => :boolean
  (if (and (agentic-ai-lab-sandbox-profile? profile)
           (agentic-ai-lab-sandbox-profile-recipe-datum-portable?
            (agentic-ai-lab-sandbox-profile-name profile))
           (agentic-ai-lab-sandbox-profile-recipe-datum-portable?
            (agentic-ai-lab-sandbox-profile-backend-ref profile))
           (agentic-ai-lab-sandbox-profile-recipe-datum-portable?
            (agentic-ai-lab-sandbox-profile-network-policy profile))
           (agentic-ai-lab-sandbox-profile-recipe-datum-portable?
            (agentic-ai-lab-sandbox-profile-capabilities profile))
           (agentic-ai-lab-sandbox-profile-recipe-datum-portable?
            (agentic-ai-lab-sandbox-profile-resource-policy profile))
           (agentic-ai-lab-sandbox-profile-recipe-datum-portable?
            (agentic-ai-lab-sandbox-profile-metadata profile)))
    #t #f))

(def (agentic-ai-lab-sandbox-profile->descriptor profile)
  (let (admitted-profile
        (agentic-ai-lab-require-sandbox-profile-contract! profile))
    (unless (agentic-ai-lab-sandbox-profile-recipe-portable? admitted-profile)
      (error "sandbox profile recipe contains an absolute path"
             (agentic-ai-lab-sandbox-profile-name admitted-profile)))
    (make-agent-sandbox-profile-descriptor
     (agentic-ai-lab-sandbox-profile-name admitted-profile)
     (agentic-ai-lab-sandbox-profile-backend-kind admitted-profile)
     (agentic-ai-lab-sandbox-profile-backend-ref admitted-profile)
     (agentic-ai-lab-sandbox-profile-network-policy admitted-profile)
     (agentic-ai-lab-sandbox-profile-capabilities admitted-profile)
     (agentic-ai-lab-sandbox-profile-resource-policy admitted-profile)
     (agentic-ai-lab-sandbox-profile-metadata admitted-profile))))

;;; Profile projection is the last Scheme-side step before the shared sandbox
;;; contract takes over validation and runtime adapter handoff.
;; : (-> PooSandboxProfile AgentSandboxProfile)
(def (agentic-ai-lab-sandbox-profile->profile profile)
  (agent-sandbox-profile-descriptor->profile
   (agentic-ai-lab-sandbox-profile->descriptor profile)))

;;; Runtime summaries must be report-only: they project enough profile shape for
;;; validation diagnostics without raising the strict handoff failure path.
;; : (-> PooSandboxProfile AgentSandboxProfile)
(def (agentic-ai-lab-sandbox-profile->unchecked-profile profile)
  (make-agent-sandbox-backend-profile
   (agentic-ai-lab-sandbox-profile-backend-kind profile)
   (agentic-ai-lab-sandbox-profile-backend-ref profile)
   (agentic-ai-lab-sandbox-profile-network-policy profile)
   (agentic-ai-lab-sandbox-profile-capabilities profile)
   (agentic-ai-lab-sandbox-profile-resource-policy profile)
   (agentic-ai-lab-sandbox-profile-metadata profile)))

;;; Alist conversion is presentation-only. Keeping it separate from the POO
;;; recipe avoids flattening the extension point that nono/cubeSandbox can use.
;; : (-> PooSandboxProfile Alist)
(defpoo-final-projection
  agentic-ai-lab-sandbox-profile->alist (profile)
  (bindings ())
  (fields ((kind agentic-ai-lab-sandbox-profile-kind)
           (name (agentic-ai-lab-sandbox-profile-name profile))
           (backend-kind (agentic-ai-lab-sandbox-profile-backend-kind profile))
           (backend-ref (agentic-ai-lab-sandbox-profile-backend-ref profile))
           (network-policy (agentic-ai-lab-sandbox-profile-network-policy profile))
           (capabilities (agentic-ai-lab-sandbox-profile-capabilities profile))
           (resource-policy (agentic-ai-lab-sandbox-profile-resource-policy profile))
           (metadata (agentic-ai-lab-sandbox-profile-metadata profile)))))

;;; Backend capability receipts are static control-plane facts. They make
;;; OpenRath-style capability boundaries visible without selecting a runtime.
(def (agentic-ai-lab-sandbox-profile-backend-capability/registry (profile :~ object?) registry)
  (agentic-ai-lab-sandbox-backend-capability-registry-ref
   registry
   (agentic-ai-lab-sandbox-profile-backend-kind profile)))

(def (agentic-ai-lab-sandbox-profile-backend-capability (profile :~ object?))
  (agentic-ai-lab-sandbox-profile-backend-capability/registry
   profile
   agentic-ai-lab-sandbox-backend-capability-registry/default))

;;; Policy validation is report-only for public user profiles. Backend profile
;;; objects can hard-gate resolution, while presentation keeps diagnostics
;;; visible for users and agents.
(def (agentic-ai-lab-sandbox-profile-policy-validation-receipt/registry (profile :~ object?)
                                                                   registry)
  (agentic-ai-lab-sandbox-profile-policy-validation
   (agentic-ai-lab-sandbox-profile-name profile)
   (agentic-ai-lab-sandbox-profile-backend-kind profile)
   (agentic-ai-lab-sandbox-profile-backend-ref profile)
   (agentic-ai-lab-sandbox-profile-backend-capability/registry profile registry)
   agentic-ai-lab-sandbox-profile-policy/default
   (agentic-ai-lab-sandbox-profile-capabilities profile)
   (agentic-ai-lab-sandbox-profile-resource-policy profile)))

(def (agentic-ai-lab-sandbox-profile-policy-validation-receipt (profile :~ object?))
  (agentic-ai-lab-sandbox-profile-policy-validation-receipt/registry
   profile
   agentic-ai-lab-sandbox-backend-capability-registry/default))

(def (agentic-ai-lab-sandbox-profile-policy-projection-receipt/registry (profile :~ object?)
                                                                   registry)
  (agentic-ai-lab-sandbox-profile-policy-projection
   (agentic-ai-lab-sandbox-profile-name profile)
   (agentic-ai-lab-sandbox-profile-backend-kind profile)
   (agentic-ai-lab-sandbox-profile-backend-ref profile)
   (agentic-ai-lab-sandbox-profile-backend-capability/registry profile registry)
   agentic-ai-lab-sandbox-profile-policy/default
   (agentic-ai-lab-sandbox-profile-capabilities profile)
   (agentic-ai-lab-sandbox-profile-resource-policy profile)))

(def (agentic-ai-lab-sandbox-profile-policy-projection-receipt (profile :~ object?))
  (agentic-ai-lab-sandbox-profile-policy-projection-receipt/registry
   profile
   agentic-ai-lab-sandbox-backend-capability-registry/default))

(def (agentic-ai-lab-sandbox-profile-policy-projections-valid? (projections : :list)) => :boolean
  (cond
   ((null? projections) #t)
   ((agentic-ai-lab-sandbox-profile-policy-projection-valid? (car projections))
    (agentic-ai-lab-sandbox-profile-policy-projections-valid? (cdr projections)))
   (else #f)))

;; Optimization boundary: the recursive branch accumulates reversed rows so the
;; public projection pays one final reverse instead of appending per projection.
(def (agentic-ai-lab-sandbox-profile-policy-presentation-diagnostics-rev projections diagnostics-rev)
  (using ((projections :- :list) (diagnostics-rev :- :list))
    (if (null? projections)
    diagnostics-rev
    (agentic-ai-lab-sandbox-profile-policy-presentation-diagnostics-rev
     (cdr projections)
     (agent-sandbox-rows-into/rev
      (agentic-ai-lab-sandbox-profile-policy-projection-diagnostics
       (car projections))
      diagnostics-rev)))))

(def (agentic-ai-lab-sandbox-profile-policy-presentation-diagnostics (projections : :list))
  (reverse
   (agentic-ai-lab-sandbox-profile-policy-presentation-diagnostics-rev
    projections
    '())))

;;; Runtime intent is a receipt shape for agents and CLI tooling. It names the
;;; backend handoff target without manufacturing a runtime command in Scheme.
(def (agentic-ai-lab-sandbox-profile-runtime-intent/registry (profile :~ object?) registry) => :list
  (let ((policy-projection
         (agentic-ai-lab-sandbox-profile-policy-projection-receipt/registry
          profile
          registry)))
    (agent-sandbox-field-rows
     (profile-name (agentic-ai-lab-sandbox-profile-name profile))
     (backend-kind (agentic-ai-lab-sandbox-profile-backend-kind profile))
     (backend-ref (agentic-ai-lab-sandbox-profile-backend-ref profile))
     (network-policy
      (agentic-ai-lab-sandbox-profile-network-policy profile))
     (capabilities (agentic-ai-lab-sandbox-profile-capabilities profile))
     (resource-policy
      (agentic-ai-lab-sandbox-profile-resource-policy profile))
     (policy-projection policy-projection)
     (policy-valid?
      (agentic-ai-lab-sandbox-profile-policy-projection-valid?
       policy-projection))
     (durable-policy-ref
      (.ref policy-projection 'durable-policy-ref))
     (durable-policy-summary
      (.ref policy-projection 'durable-policy-summary))
     (durable-valid?
      (.ref policy-projection 'durable-valid?))
     (sandbox-handle-class
      (.ref policy-projection 'sandbox-handle-class))
     (runtime-owner "marlin-agent-core")
     (descriptor-realized? #f)
     (runtime-executed #f))))

(def (agentic-ai-lab-sandbox-profile-runtime-intent (profile :~ object?)) => :list
  (agentic-ai-lab-sandbox-profile-runtime-intent/registry
   profile
   agentic-ai-lab-sandbox-backend-capability-registry/default))

;;; Runtime summaries deliberately cross the validation boundary: callers get
;;; the sandbox-owned summary of the realized agent profile, while the public
;;; POO profile name remains visible for user-interface projections.
(def (agentic-ai-lab-sandbox-profile-runtime-summary (profile :~ object?))
  (agent-sandbox-field-rows/tail
   (agent-sandbox-profile-runtime-summary
    (agentic-ai-lab-sandbox-profile->unchecked-profile profile))
   (profile-name (agentic-ai-lab-sandbox-profile-name profile))
   (descriptor-realized? #t)))

;;; Handoff summaries are the stricter bridge-facing form. Invalid profile rows
;;; fail at the sandbox profile owner before workflow code sees them.
(def (agentic-ai-lab-sandbox-profile-handoff-summary profile)
  (agent-sandbox-field-rows/tail
   (agent-sandbox-profile-handoff-summary
    (agentic-ai-lab-sandbox-profile->profile profile))
   (profile-name (agentic-ai-lab-sandbox-profile-name profile))
   (descriptor-realized? #t)))

;;; Name projection is kept separate from alist projection so tools can inspect
;;; selectable profiles without forcing full descriptor conversion.
(def (agentic-ai-lab-sandbox-profile-names (profile-list : :list)) => :list
  (map agentic-ai-lab-sandbox-profile-name profile-list))

;;; Alist lists are presentation receipts only; runtime bridges consume
;;; descriptors or profile objects instead.
;; : (-> [PooSandboxProfile] [Alist])
(defpoo-final-projection-batch
  agentic-ai-lab-sandbox-profile-alists (profile-list)
  (projector agentic-ai-lab-sandbox-profile->alist)
  (error-message "sandbox profile alist presentation requires a list"))

;;; Missing profile names are normal during agent negotiation, so lookup returns
;;; `#f` and leaves diagnostics to the caller-facing doctor/presentation path.
(def (agentic-ai-lab-sandbox-profile-by-name (profiles : :list) (name : :symbol))
  (cond
   ((null? profiles) #f)
   ((eq? (agentic-ai-lab-sandbox-profile-name (car profiles)) name)
    (car profiles))
   (else
    (agentic-ai-lab-sandbox-profile-by-name (cdr profiles) name))))

;;; Keep the parameter name distinct from the `profiles:` slot. gerbil-poo lazy
;;; slot resolution can otherwise capture the slot name and recurse on read.
(def (agentic-ai-lab-sandbox-profile-presentation-bundle/rev profile-list registry policies-rev intents-rev summaries-rev handoffs-rev)
  (using ((profile-list :- :list) (policies-rev :- :list) (intents-rev :- :list) (summaries-rev :- :list) (handoffs-rev :- :list))
    (if (null? profile-list)
    (list (reverse policies-rev)
          (reverse intents-rev)
          (reverse summaries-rev)
          (reverse handoffs-rev))
    (let (profile (car profile-list))
      (agentic-ai-lab-sandbox-profile-presentation-bundle/rev
       (cdr profile-list)
       registry
       (cons (agentic-ai-lab-sandbox-profile-policy-projection-receipt/registry
              profile
              registry)
             policies-rev)
       (cons (agentic-ai-lab-sandbox-profile-runtime-intent/registry
              profile
              registry)
             intents-rev)
       (cons (agentic-ai-lab-sandbox-profile-runtime-summary profile)
             summaries-rev)
       (cons (agentic-ai-lab-sandbox-profile-handoff-summary profile)
             handoffs-rev))))))

(def (agentic-ai-lab-sandbox-profile-presentation-bundle profile-list registry)
  (using (profile-list : :list)
    (agentic-ai-lab-sandbox-profile-presentation-bundle/rev
   profile-list
   registry
   '()
   '()
   '()
   '())))

(def (agenticAiLabSandboxProfilesPresentation/registry (profile-list : :list) registry)
  (let* ((presentation-bundle
          (agentic-ai-lab-sandbox-profile-presentation-bundle profile-list registry))
         (policy-projections (car presentation-bundle))
         (runtime-intents (cadr presentation-bundle))
         (runtime-summaries (caddr presentation-bundle))
         (handoff-summaries (cadddr presentation-bundle)))
    (object<-alist
     (list
      (cons 'kind agentic-ai-lab-sandbox-profiles-presentation-kind)
      (cons 'profile-count (length profile-list))
      (cons 'profile-names (agentic-ai-lab-sandbox-profile-names profile-list))
      (cons 'profiles (agentic-ai-lab-sandbox-profile-alists profile-list))
      (cons 'runtime-intents runtime-intents)
      (cons 'runtime-summaries runtime-summaries)
      (cons 'handoff-summaries handoff-summaries)
      (cons 'policy-projections policy-projections)
      (cons 'policy-valid?
            (agentic-ai-lab-sandbox-profile-policy-projections-valid?
             policy-projections))
      (cons 'policy-diagnostics
            (agentic-ai-lab-sandbox-profile-policy-presentation-diagnostics
             policy-projections))
      (cons 'runtime-owner "marlin-agent-core")
      (cons 'package-management? #f)
      (cons 'dependency-installation? #f)
      (cons 'descriptor-realized? #f)
      (cons 'runtime-executed #f)
      (cons 'replayable #t)))))

(def (agenticAiLabSandboxProfilesPresentation (profile-list : :list))
  (agenticAiLabSandboxProfilesPresentation/registry
   profile-list
   agentic-ai-lab-sandbox-backend-capability-registry/default))

;; : [Symbol]
