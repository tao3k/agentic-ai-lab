;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;;
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Owner: sandbox resource bindings live in this domain module.
;;; Boundary: backend extensions consume these POO data objects and project them
;;; into Docker, Cube, nono, or Marlin-specific request shapes.
;;; Invariant: this module never starts a sandbox, opens ports, mounts paths, or
;;; resolves store items; it only preserves declarative resource intent.

(import :tao3k/agentic-ai-lab/modules/agent-sandbox/projection-syntax)

(export sandbox-volume-binding sandbox-port-binding sandbox-env-binding sandbox-resource-set +sandbox-volume-modes+
        +sandbox-port-protocols+
        +sandbox-env-sources+
        make-sandbox-volume-binding
        sandbox-volume-binding?
        sandbox-volume-binding-store-item
        sandbox-volume-binding-mount-path
        sandbox-volume-binding-mode
        sandbox-volume-binding-read-only?
        make-sandbox-port-binding
        sandbox-port-binding?
        sandbox-port-binding-name
        sandbox-port-binding-container-port
        sandbox-port-binding-host-port
        sandbox-port-binding-protocol
        make-sandbox-env-binding
        sandbox-env-binding?
        sandbox-env-binding-name
        sandbox-env-binding-value
        sandbox-env-binding-source
        make-sandbox-resource-set
        sandbox-resource-set?
        sandbox-resource-set-volumes
        sandbox-resource-set-ports
        sandbox-resource-set-env
        make-empty-sandbox-resource-set
        sandbox-volume-binding->request
        sandbox-port-binding->request
        sandbox-env-binding->request
        sandbox-volume-bindings->request
        sandbox-port-bindings->request
        sandbox-env-bindings->request
        sandbox-resource-set->request
        sandbox-volume-bindings-merge
        sandbox-port-bindings-merge
        sandbox-env-bindings-merge
        sandbox-resource-set-merge)

;;; Boundary: volume modes are backend-neutral filesystem grants. Docker can
;;; derive read-only flags, while Cube and nono can preserve symbolic modes.
;; : [Symbol]
(def +sandbox-volume-modes+
  '(read write read-write))

;;; Boundary: port protocols stay declarative so Marlin decides whether a
;;; backend can actually expose or forward a requested network endpoint.
;; : [Symbol]
(def +sandbox-port-protocols+
  '(tcp udp))

;;; Boundary: environment sources distinguish literal values from values a
;;; runtime must resolve from secret/config stores.
;; : [Symbol]
(def +sandbox-env-sources+
  '(literal secret config runtime))

;;; Sandbox volume bindings describe a store item mounted at a sandbox path.
;;; Backend projection owns provider flags and path resolution.
;; : (-> StoreItem MountPath Symbol SandboxVolumeBinding)
(defstruct sandbox-volume-binding
  (store-item
   mount-path
   mode)
  transparent: #t
  final: #t)

;;; Sandbox port bindings describe a desired container endpoint. Host port may
;;; be false when the runtime should allocate or map provider-side ports.
;; : (-> Symbol Integer (U Integer #f) Symbol SandboxPortBinding)
(defstruct sandbox-port-binding
  (name
   container-port
   host-port
   protocol)
  transparent: #t
  final: #t)

;;; Sandbox env bindings keep value source explicit so secret/config resolution
;;; does not leak into user-facing flow composition.
;; : (-> Symbol Value Symbol SandboxEnvBinding)
(defstruct sandbox-env-binding
  (name
   value
   source)
  transparent: #t
  final: #t)

;;; Resource sets are the reusable POO aggregate passed between sandbox-backed
;;; extensions before any backend-specific request projection.
;; : (-> [SandboxVolumeBinding] [SandboxPortBinding] [SandboxEnvBinding] SandboxResourceSet)
(defstruct sandbox-resource-set
  (volumes
   ports
   env)
  transparent: #t
  final: #t)

;;; Boundary: empty resource sets are the monoidal zero for sandbox resource
;;; composition across Docker, nono, and Cube setup layers.
(def (make-empty-sandbox-resource-set) => sandbox-resource-set
  (make-sandbox-resource-set '() '() '()))

;;; Boundary: Docker read-only flags are a backend projection of neutral
;;; sandbox volume modes, not a separate binding type.
(def (sandbox-volume-binding-read-only? (binding : sandbox-volume-binding)) => :boolean
  (using ((binding :- sandbox-volume-binding))
    (eq? binding.mode 'read)))

;;; Boundary: shared volume request data includes both neutral mode and Docker's
;;; derived read-only flag so backend adapters can choose their runtime field.
(def (sandbox-volume-binding->request (binding : sandbox-volume-binding)) => :list
  (using ((binding :- sandbox-volume-binding))
    (agent-sandbox-field-rows
     (store-item binding.store-item)
     (mount-path binding.mount-path)
     (mode binding.mode)
     (read-only? (sandbox-volume-binding-read-only? binding)))))

;;; Boundary: port request data is neutral enough for Docker port publishing,
;;; Cube network declarations, and nono sandbox request projection.
(def (sandbox-port-binding->request (binding : sandbox-port-binding)) => :list
  (using ((binding :- sandbox-port-binding))
    (agent-sandbox-field-rows
     (name binding.name)
     (container-port binding.container-port)
     (host-port binding.host-port)
     (protocol binding.protocol))))

;;; Boundary: env request data keeps the source tag attached to the value so
;;; runtime adapters can resolve secrets without Scheme-side IO.
(def (sandbox-env-binding->request (binding : sandbox-env-binding)) => :list
  (using ((binding :- sandbox-env-binding))
    (agent-sandbox-field-rows
     (name binding.name)
     (value binding.value)
     (source binding.source))))

;;; Boundary: sequence projection stays a pure map over POO bindings; backend
;;; adapters receive plain request data after this edge.
(def (sandbox-volume-bindings->request (bindings : :list)) => :list
  (map sandbox-volume-binding->request bindings))

;;; Boundary: port projection is shared by sandbox backends and avoids each
;;; extension open-coding the same request field names.
(def (sandbox-port-bindings->request (bindings : :list)) => :list
  (map sandbox-port-binding->request bindings))

;;; Boundary: env projection is shared by sandbox backends and preserves source
;;; metadata through the runtime handoff.
(def (sandbox-env-bindings->request (bindings : :list)) => :list
  (map sandbox-env-binding->request bindings))

;;; Boundary: resource-set projection is report-only request data, not sandbox
;;; setup; execution remains in Rust/Marlin runtime adapters.
(def (sandbox-resource-set->request (resource-set : sandbox-resource-set)) => :list
  (using ((resource-set :- sandbox-resource-set))
    (agent-sandbox-field-rows
     (volumes (sandbox-volume-bindings->request resource-set.volumes))
     (ports (sandbox-port-bindings->request resource-set.ports))
     (env (sandbox-env-bindings->request resource-set.env)))))

;;; Boundary: sandbox volume mount seen predicate is the policy-visible edge
;;; for sandbox behavior, keeping validation, lookup, or projection
;;; responsibilities centralized for callers.
(def (sandbox-volume-mount-seen? mount bindings)
  (using (bindings :- :list)
    (cond
   ((not mount) #f)
   ((null? bindings) #f)
   ((equal? mount (sandbox-volume-binding-mount-path (car bindings))) #t)
   (else (sandbox-volume-mount-seen? mount (cdr bindings))))))

;;; Boundary: volume merge is left-biased by mount path so earlier composition
;;; layers keep priority when several sandbox modules bind the same path.
(def (sandbox-volume-bindings-merge/rev seen right additions-rev)
  (using ((seen :- :list) (right :- :list) (additions-rev :- :list))
    (if (null? right)
    additions-rev
    (let (binding (car right))
      (if (sandbox-volume-mount-seen?
           (sandbox-volume-binding-mount-path binding)
           seen)
        (sandbox-volume-bindings-merge/rev seen (cdr right) additions-rev)
        (sandbox-volume-bindings-merge/rev
         (cons binding seen)
         (cdr right)
         (cons binding additions-rev)))))))

(def (sandbox-volume-bindings-merge (left : :list) (right : :list))
  (agent-sandbox-rows/tail
   left
   (reverse (sandbox-volume-bindings-merge/rev left right '()))))

;;; Boundary: sandbox port seen predicate is the policy-visible edge for
;;; sandbox behavior, keeping validation, lookup, or projection
;;; responsibilities centralized for callers.
(def (sandbox-port-seen? binding bindings)
  (using ((binding : sandbox-port-binding) (bindings :- :list))
    (using ((binding :- sandbox-port-binding))
    (cond
     ((null? bindings) #f)
     ((and (equal? binding.container-port
                   (sandbox-port-binding-container-port (car bindings)))
           (equal? binding.protocol
                   (sandbox-port-binding-protocol (car bindings))))
      #t)
     (else (sandbox-port-seen? binding (cdr bindings)))))))

;;; Boundary: port merge is left-biased by container port and protocol, which
;;; matches provider behavior where one endpoint cannot have two meanings.
(def (sandbox-port-bindings-merge/rev seen right additions-rev)
  (using ((seen :- :list) (right :- :list) (additions-rev :- :list))
    (if (null? right)
    additions-rev
    (let (binding (car right))
      (if (sandbox-port-seen? binding seen)
        (sandbox-port-bindings-merge/rev seen (cdr right) additions-rev)
        (sandbox-port-bindings-merge/rev
         (cons binding seen)
         (cdr right)
         (cons binding additions-rev)))))))

(def (sandbox-port-bindings-merge (left : :list) (right : :list))
  (agent-sandbox-rows/tail
   left
   (reverse (sandbox-port-bindings-merge/rev left right '()))))

;;; Boundary: sandbox env name seen predicate is the policy-visible edge for
;;; sandbox behavior, keeping validation, lookup, or projection
;;; responsibilities centralized for callers.
(def (sandbox-env-name-seen? name bindings)
  (using (bindings :- :list)
    (cond
   ((null? bindings) #f)
   ((equal? name (sandbox-env-binding-name (car bindings))) #t)
   (else (sandbox-env-name-seen? name (cdr bindings))))))

;;; Boundary: env merge is left-biased by variable name so outer policy can
;;; deliberately override inner module defaults.
(def (sandbox-env-bindings-merge/rev seen right additions-rev)
  (using ((seen :- :list) (right :- :list) (additions-rev :- :list))
    (if (null? right)
    additions-rev
    (let (binding (car right))
      (if (sandbox-env-name-seen? (sandbox-env-binding-name binding) seen)
        (sandbox-env-bindings-merge/rev seen (cdr right) additions-rev)
        (sandbox-env-bindings-merge/rev
         (cons binding seen)
         (cdr right)
         (cons binding additions-rev)))))))

(def (sandbox-env-bindings-merge (left : :list) (right : :list))
  (agent-sandbox-rows/tail
   left
   (reverse (sandbox-env-bindings-merge/rev left right '()))))

;;; Boundary: full resource-set merge composes the three reusable sandbox axes
;;; without knowing which backend will later consume the request.
(def (sandbox-resource-set-merge (left : sandbox-resource-set) (right : sandbox-resource-set))
  => sandbox-resource-set
  (using ((left :- sandbox-resource-set)
          (right :- sandbox-resource-set))
    (make-sandbox-resource-set
     (sandbox-volume-bindings-merge left.volumes right.volumes)
     (sandbox-port-bindings-merge left.ports right.ports)
     (sandbox-env-bindings-merge left.env right.env))))
