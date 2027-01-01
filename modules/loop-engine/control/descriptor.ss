;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;;
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Boundary: loop-agent descriptors are policy composition data.
;;; Invariant: scheduling, persistence, and execution stay in marlin-agent-core.

(import :tao3k/yuanxu/composition/roles
        (only-in :clan/poo/object .o object?)
        :tao3k/agentic-ai-lab/modules/funflow/control-plane/roles
        :tao3k/agentic-ai-lab/modules/funflow/control-plane/failure
        :tao3k/yuanxu/object/role-syntax)

(export +loop-pattern-schema+
        +loop-levels+
        +loop-policy-roles+
        +loop-default-human-gates+
        loop-agent-role
        loop-purpose-role
        loop-level-role
        loop-schedule-role
        loop-state-role
        loop-budget-role
        loop-isolation-role
        loop-skill-role
        loop-connector-role
        loop-maker-role
        loop-checker-role
        loop-safety-role
        loop-observability-role
        loop-pattern-descriptor-prototype
        make-loop-pattern-descriptor
        loop-pattern-descriptor?
        loop-pattern-descriptor-slot
        loop-pattern-name
        loop-pattern-goal
        loop-pattern-level
        loop-pattern-priority
        loop-pattern-watched-scope
        loop-pattern-non-goals
        loop-pattern-schedule
        loop-pattern-state
        loop-pattern-budget
        loop-pattern-isolation
        loop-pattern-skills
        loop-pattern-connectors
        loop-pattern-maker
        loop-pattern-checker
        loop-pattern-safety
        loop-pattern-observability
        loop-pattern-policy-order
        loop-pattern-control-owner
        loop-pattern-execution-owner
        loop-pattern-metadata
        loop-pattern-level?
        loop-pattern-level-rank
        loop-pattern-level<=?
        loop-pattern-report-only?
        loop-pattern-actionable?
        loop-pattern-safety-human-gates
        loop-pattern-human-gate-required?
        loop-pattern-validation-errors
        validate-loop-pattern-descriptor
        loop-pattern-descriptor->contract)

;; : (-> Unit Symbol)
(def +loop-pattern-schema+ 'agentic-ai-lab.loop-pattern.v1)

;; : (-> Unit [Symbol])
(def +loop-levels+ '(l1 l2 l2+ l3))

;; : (-> Unit [Symbol])
(def +loop-policy-roles+
  '(safety budget level checker maker state schedule purpose observability connector skill isolation))

;; : (-> Unit [Symbol])
(def +loop-default-human-gates+
  '(security authentication authorization payments pii infrastructure dependency-upgrade large-change repeated-failure))

;; : (-> Unit Role)
(def loop-agent-role
  (.o (:: @ control-plane-role)
      (name 'loop-agent)
      (kind 'loop-control)
      (responsibility 'loop-policy-composition)
      (runtime-owner 'gerbil)
      (loop-capability 'policy-composition)))

;; : (-> Unit Role)
(def loop-purpose-role
  (.o (:: @ loop-agent-role)
      (name 'loop-purpose)
      (kind 'loop-policy)
      (responsibility 'goal-and-scope)
      (loop-policy-slot 'purpose)))

;; : (-> Unit Role)
(def loop-level-role
  (.o (:: @ loop-agent-role)
      (name 'loop-level)
      (kind 'loop-policy)
      (responsibility 'autonomy-level-gates)
      (loop-policy-slot 'level)))

;; : (-> Unit Role)
(def loop-schedule-role
  (.o (:: @ loop-agent-role)
      (name 'loop-schedule)
      (kind 'loop-policy)
      (responsibility 'wake-up-policy)
      (loop-policy-slot 'schedule)))

;; : (-> Unit Role)
(def loop-state-role
  (.o (:: @ loop-agent-role)
      (name 'loop-state)
      (kind 'loop-policy)
      (responsibility 'durable-state-contract)
      (loop-policy-slot 'state)))

;; : (-> Unit Role)
(def loop-budget-role
  (.o (:: @ loop-agent-role)
      (name 'loop-budget)
      (kind 'loop-policy)
      (responsibility 'cost-and-attempt-gates)
      (loop-policy-slot 'budget)))

;; : (-> Unit Role)
(def loop-isolation-role
  (.o (:: @ loop-agent-role)
      (name 'loop-isolation)
      (kind 'loop-policy)
      (responsibility 'worktree-and-session-isolation)
      (loop-policy-slot 'isolation)))

;; : (-> Unit Role)
(def loop-skill-role
  (.o (:: @ loop-agent-role)
      (name 'loop-skill)
      (kind 'loop-policy)
      (responsibility 'intent-memory)
      (loop-policy-slot 'skills)))

;; : (-> Unit Role)
(def loop-connector-role
  (.o (:: @ loop-agent-role)
      (name 'loop-connector)
      (kind 'loop-policy)
      (responsibility 'external-surface-scopes)
      (loop-policy-slot 'connectors)))

;; : (-> Unit Role)
(def loop-maker-role
  (.o (:: @ loop-agent-role)
      (name 'loop-maker)
      (kind 'loop-policy)
      (responsibility 'action-agent)
      (loop-policy-slot 'maker)))

;; : (-> Unit Role)
(def loop-checker-role
  (.o (:: @ loop-agent-role)
      (name 'loop-checker)
      (kind 'loop-policy)
      (responsibility 'verification-agent)
      (loop-policy-slot 'checker)))

;; : (-> Unit Role)
(def loop-safety-role
  (.o (:: @ loop-agent-role)
      (name 'loop-safety)
      (kind 'loop-policy)
      (responsibility 'human-gates-and-denylists)
      (loop-policy-slot 'safety)))

;; : (-> Unit Role)
(def loop-observability-role
  (.o (:: @ loop-agent-role)
      (name 'loop-observability)
      (kind 'loop-policy)
      (responsibility 'run-receipts-and-metrics)
      (loop-policy-slot 'observability)))

;;; Boundary: default loop pattern slots are inert policy data.
;;; Intent: C4/POO composition ranks policy defaults before Marlin executes.
;; : (-> Unit LoopPatternDescriptorPrototype)
(def loop-pattern-descriptor-prototype
  (poo-core-role-object
   (slots ((schema +loop-pattern-schema+)
           (kind 'loop-pattern)
           (name #f)
           (goal #f)
           (level 'l1)
           (priority 50)
           (watched-scope '())
           (non-goals '())
           (schedule '((mode . manual)))
           (state '((store . file) (path . "STATE.md")))
           (budget '((max-attempts . 1)))
           (isolation '((mode . none)))
           (skills '())
           (connectors '())
           (maker '((enabled . #f)))
           (checker '((required . #t)))
           (safety
            (list (cons 'human-gates +loop-default-human-gates+)
                  (cons 'denylist '())
                  (cons 'auto-merge #f)))
           (observability '((run-log . "loop-run-log.md")))
           (policy-order +loop-policy-roles+)
           (control-owner 'gerbil)
           (execution-owner 'marlin-agent-core)
           (metadata '())))
   (supers loop-safety-role
           loop-budget-role
           loop-level-role
           loop-checker-role
           loop-maker-role
           loop-state-role
           loop-schedule-role
           loop-purpose-role
           loop-observability-role
           loop-connector-role
           loop-skill-role
           loop-isolation-role
           loop-agent-role)))

;;; Boundary: constructor accepts only descriptor-policy overrides.
;;; Runtime commands, timers, and connector handles belong to marlin-agent-core.
(def (make-loop-pattern-descriptor name goal . maybe-overrides)
  (poo-core-role-object
   (slot-rows
    (append
     (list (cons 'name name)
           (cons 'goal goal))
     (if (null? maybe-overrides) '() (car maybe-overrides))))
   (supers loop-pattern-descriptor-prototype)))

(def (loop-pattern-descriptor? descriptor) => :boolean
  (if (and (object? descriptor)
           (eq? (loop-pattern-descriptor-slot descriptor 'kind #f)
                'loop-pattern))
    #t #f))

(def (loop-pattern-descriptor-slot descriptor (slot : :symbol) default)
  (role-slot/default descriptor slot default))

;;; Boundary: loop alist ref is the policy-visible edge for loop behavior,
;;; keeping validation, lookup, or projection responsibilities centralized for
;;; callers.
(def (loop-alist-ref alist key default)
  (using ((alist : :list) (key : :symbol))
    (cond
   ((assoc key alist) => cdr)
   (else default))))

(def (loop-pattern-name descriptor)
  (loop-pattern-descriptor-slot descriptor 'name #f))

(def (loop-pattern-goal descriptor)
  (loop-pattern-descriptor-slot descriptor 'goal #f))

(def (loop-pattern-level descriptor)
  (loop-pattern-descriptor-slot descriptor 'level #f))

(def (loop-pattern-priority descriptor)
  (loop-pattern-descriptor-slot descriptor 'priority #f))

(def (loop-pattern-watched-scope descriptor)
  (loop-pattern-descriptor-slot descriptor 'watched-scope '()))

(def (loop-pattern-non-goals descriptor)
  (loop-pattern-descriptor-slot descriptor 'non-goals '()))

(def (loop-pattern-schedule descriptor)
  (loop-pattern-descriptor-slot descriptor 'schedule '()))

(def (loop-pattern-state descriptor)
  (loop-pattern-descriptor-slot descriptor 'state '()))

(def (loop-pattern-budget descriptor)
  (loop-pattern-descriptor-slot descriptor 'budget '()))

(def (loop-pattern-isolation descriptor)
  (loop-pattern-descriptor-slot descriptor 'isolation '()))

(def (loop-pattern-skills descriptor)
  (loop-pattern-descriptor-slot descriptor 'skills '()))

(def (loop-pattern-connectors descriptor)
  (loop-pattern-descriptor-slot descriptor 'connectors '()))

(def (loop-pattern-maker descriptor)
  (loop-pattern-descriptor-slot descriptor 'maker '()))

(def (loop-pattern-checker descriptor)
  (loop-pattern-descriptor-slot descriptor 'checker '()))

(def (loop-pattern-safety descriptor)
  (loop-pattern-descriptor-slot descriptor 'safety '()))

(def (loop-pattern-observability descriptor)
  (loop-pattern-descriptor-slot descriptor 'observability '()))

(def (loop-pattern-policy-order descriptor)
  (loop-pattern-descriptor-slot descriptor 'policy-order '()))

(def (loop-pattern-control-owner descriptor)
  (loop-pattern-descriptor-slot descriptor 'control-owner #f))

(def (loop-pattern-execution-owner descriptor)
  (loop-pattern-descriptor-slot descriptor 'execution-owner #f))

(def (loop-pattern-metadata descriptor)
  (loop-pattern-descriptor-slot descriptor 'metadata '()))

(def (loop-pattern-level? level) => :boolean
  (if (memq level +loop-levels+) #t #f))

;;; Boundary: loop pattern level rank is the policy-visible edge for loop
;;; behavior, keeping validation, lookup, or projection responsibilities
;;; centralized for callers.
(def (loop-pattern-level-rank level) => :fixnum
  (case level
    ((l1) 1)
    ((l2) 2)
    ((l2+) 3)
    ((l3) 4)
    (else 0)))

(def (loop-pattern-level<=? lower upper) => :boolean
  (<= (loop-pattern-level-rank lower)
      (loop-pattern-level-rank upper)))

(def (loop-pattern-report-only? descriptor) => :boolean
  (eq? (loop-pattern-level descriptor) 'l1))

(def (loop-pattern-actionable? descriptor) => :boolean
  (let (level (loop-pattern-level descriptor))
    (if (and (loop-pattern-level? level)
             (not (eq? level 'l1)))
      #t #f)))

(def (loop-pattern-safety-human-gates descriptor)
  (loop-alist-ref (loop-pattern-safety descriptor) 'human-gates '()))

(def (loop-pattern-human-gate-required? descriptor (gate : :symbol)) => :boolean
  (if (memq gate (loop-pattern-safety-human-gates descriptor)) #t #f))

(def (loop-pattern-descriptor-projection-slots descriptor) => :list
  (list (cons 'name (loop-pattern-name descriptor))
        (cons 'goal (loop-pattern-goal descriptor))
        (cons 'level (loop-pattern-level descriptor))
        (cons 'priority (loop-pattern-priority descriptor))
        (cons 'watched-scope (loop-pattern-watched-scope descriptor))
        (cons 'non-goals (loop-pattern-non-goals descriptor))
        (cons 'schedule (loop-pattern-schedule descriptor))
        (cons 'state (loop-pattern-state descriptor))
        (cons 'budget (loop-pattern-budget descriptor))
        (cons 'isolation (loop-pattern-isolation descriptor))
        (cons 'skills (loop-pattern-skills descriptor))
        (cons 'connectors (loop-pattern-connectors descriptor))
        (cons 'maker (loop-pattern-maker descriptor))
        (cons 'checker (loop-pattern-checker descriptor))
        (cons 'safety (loop-pattern-safety descriptor))
        (cons 'observability (loop-pattern-observability descriptor))
        (cons 'policy-order (loop-pattern-policy-order descriptor))
        (cons 'control-owner (loop-pattern-control-owner descriptor))
        (cons 'execution-owner (loop-pattern-execution-owner descriptor))
        (cons 'metadata (loop-pattern-metadata descriptor))))

;;; Boundary: loop required field error is the policy-visible edge for loop
;;; behavior, keeping validation, lookup, or projection responsibilities
;;; centralized for callers.
(def (loop-required-field-error field value)
  (using (field : :symbol)
    (if value
    '()
    (list (list (cons 'field field)
                (cons 'code 'required))))))

;;; Boundary: loop field validation error unless is the policy-visible edge for
;;; loop behavior, keeping validation, lookup, or projection responsibilities
;;; centralized for callers.
(def (loop-field-validation-error/unless valid? field code value)
  (using ((field : :symbol) (code : :symbol))
    (if valid?
    '()
    (list (list (cons 'field field)
                (cons 'code code)
                (cons 'value value))))))

;;; Boundary: loop pattern validation errors fields is the policy-visible edge
;;; for loop behavior, keeping validation, lookup, or projection
;;; responsibilities centralized for callers.
(def (loop-pattern-validation-errors/slots descriptor slots)
  (using (slots : :list)
    (loop-pattern-validation-errors/fields
   descriptor
   (loop-alist-ref slots 'name #f)
   (loop-alist-ref slots 'goal #f)
   (loop-alist-ref slots 'level #f)
   (loop-alist-ref slots 'priority #f)
   (loop-alist-ref slots 'policy-order '()))))

;;; Boundary: loop pattern validation errors fields is the policy-visible edge
;;; for loop behavior, keeping validation, lookup, or projection
;;; responsibilities centralized for callers.
(def (loop-pattern-validation-errors/fields descriptor name goal level priority policy-order)
  (if (loop-pattern-descriptor? descriptor)
    (append
     (loop-required-field-error 'name name)
     (loop-required-field-error 'goal goal)
     (loop-field-validation-error/unless
      (loop-pattern-level? level)
      'level
      'unsupported-level
      level)
     (loop-field-validation-error/unless
      (integer? priority)
      'priority
      'not-integer
      priority)
     (loop-field-validation-error/unless
      (list? policy-order)
      'policy-order
      'not-list
      policy-order))
    (list '((field . descriptor) (code . not-loop-pattern-descriptor)))))

(def (loop-pattern-validation-errors descriptor)
  (loop-pattern-validation-errors/slots
   descriptor
   (loop-pattern-descriptor-projection-slots descriptor)))

;;; Boundary: validate loop pattern descriptor slots is the policy-visible edge
;;; for loop behavior, keeping validation, lookup, or projection
;;; responsibilities centralized for callers.
(def (validate-loop-pattern-descriptor/slots descriptor slots)
  (using (slots : :list)
    (let (errors
        (loop-pattern-validation-errors/slots descriptor slots))
    (if (null? errors)
      descriptor
      (raise-control-plane-failure
       'loop-pattern
       'invalid-loop-pattern-descriptor
       "invalid loop pattern descriptor"
       (list (cons 'errors errors)))))))

;;; Boundary: validate loop pattern descriptor fields is the policy-visible
;;; edge for loop behavior, keeping validation, lookup, or projection
;;; responsibilities centralized for callers.
(def (validate-loop-pattern-descriptor/fields descriptor name goal level priority policy-order)
  (let (errors
        (loop-pattern-validation-errors/fields
         descriptor name goal level priority policy-order))
    (if (null? errors)
      descriptor
      (raise-control-plane-failure
       'loop-pattern
       'invalid-loop-pattern-descriptor
       "invalid loop pattern descriptor"
       (list (cons 'errors errors))))))

(def (validate-loop-pattern-descriptor descriptor)
  (validate-loop-pattern-descriptor/slots
   descriptor
   (loop-pattern-descriptor-projection-slots descriptor)))

;;; Boundary: contract projection is inert data for Marlin.
;;; Invariant: no scheduler, connector, or worktree side effect happens here.
(def (loop-pattern-descriptor->contract descriptor) => :list
  (let ((name (loop-pattern-name descriptor))
        (goal (loop-pattern-goal descriptor))
        (level (loop-pattern-level descriptor))
        (priority (loop-pattern-priority descriptor))
        (watched-scope (loop-pattern-watched-scope descriptor))
        (non-goals (loop-pattern-non-goals descriptor))
        (schedule (loop-pattern-schedule descriptor))
        (state (loop-pattern-state descriptor))
        (budget (loop-pattern-budget descriptor))
        (isolation (loop-pattern-isolation descriptor))
        (skills (loop-pattern-skills descriptor))
        (connectors (loop-pattern-connectors descriptor))
        (maker (loop-pattern-maker descriptor))
        (checker (loop-pattern-checker descriptor))
        (safety (loop-pattern-safety descriptor))
        (observability (loop-pattern-observability descriptor))
        (policy-order (loop-pattern-policy-order descriptor))
        (control-owner (loop-pattern-control-owner descriptor))
        (execution-owner (loop-pattern-execution-owner descriptor))
        (metadata (loop-pattern-metadata descriptor)))
    (validate-loop-pattern-descriptor/fields
     descriptor name goal level priority policy-order)
    (list (cons 'schema +loop-pattern-schema+)
          (cons 'kind 'loop-pattern)
          (cons 'name name)
          (cons 'goal goal)
          (cons 'level level)
          (cons 'priority priority)
          (cons 'watched-scope watched-scope)
          (cons 'non-goals non-goals)
          (cons 'schedule schedule)
          (cons 'state state)
          (cons 'budget budget)
          (cons 'isolation isolation)
          (cons 'skills skills)
          (cons 'connectors connectors)
          (cons 'maker maker)
          (cons 'checker checker)
          (cons 'safety safety)
          (cons 'observability observability)
          (cons 'policy-order policy-order)
          (cons 'control-owner control-owner)
          (cons 'execution-owner execution-owner)
          (cons 'metadata metadata))))
