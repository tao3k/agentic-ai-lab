;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;;
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Boundary: public POO sandbox profile authoring interface.
;;; Invariant: users write Gerbil POO objects; projection stays report-only.

(import
        :clan/poo/object
        :tao3k/agentic-ai-lab/modules/sandbox/policy-support/projection-syntax)

(export (import: :clan/poo/object)
        deny-network
        allowlisted-network
        runtime-volume-filesystem
        runtime-volume-resources
        readonly-project-workspace-filesystem
        readonly-project-workspace-resources
        readwrite-project-workspace-filesystem
        readwrite-project-workspace-resources
        sandbox-profile
        profile-metadata-without
        profile-derivation-path
        profile-derivation-step
        profile-derivation-metadata)

(def (deny-network) => :list
  '(deny-by-default))

;; : (-> String... NetworkPolicy)
(def (allowlisted-network . hosts)
  (cons 'allowlisted hosts))

;; : PooSandboxFilesystemPrototype
(def runtime-volume-filesystem
  (.o
  scope: 'volume
  materialized-by: 'runtime
  mounts: 'runtime))

;; : PooSandboxResourcesPrototype
(def runtime-volume-resources
  (.o
  filesystem: runtime-volume-filesystem
  cpu: 2
  memory: "4Gi"))

;; : PooSandboxFilesystemPrototype
(def readonly-project-workspace-filesystem
  (.o
  scope: 'project-workspace
  paths: '(((role . project-workspace)
            (source . ".")
            (project-marker . "gerbil.pkg")
            (mode . read-only)))
  access: 'read-only))

;; : PooSandboxResourcesPrototype
(def readonly-project-workspace-resources
  (.o
  filesystem: readonly-project-workspace-filesystem
  cpu: 1
  memory: "1Gi"
  timeout-ms: 90000))

;; : PooSandboxFilesystemPrototype
(def readwrite-project-workspace-filesystem
  (.o
  scope: 'project-workspace
  paths: '(((role . project-workspace)
            (source . ".")
            (project-marker . "gerbil.pkg")
            (mode . read-write)))
  access: 'read-write))

;; : PooSandboxResourcesPrototype
(def readwrite-project-workspace-resources
  (.o
  filesystem: readwrite-project-workspace-filesystem
  cpu: 2
  memory: "4Gi"
  timeout-ms: 300000))

;; : PooSandboxProfilePrototype
(def sandbox-profile
  (.o
  backend-kind: 'sandbox
  backend-ref: #f
  network: (deny-network)
  capabilities: '(process-run filesystem-read tmpdir)
  resources: runtime-volume-resources
  metadata: '((declared-by . agentic-ai-lab-poo-prototype)
              (runtime-executed . #f))))

(def (profile-metadata-remove-key? (key : :symbol) (keys : :list)) => :boolean
  (if (member key keys) #t #f))

(def (profile-metadata-without/filter (metadata : :list) (keys : :list))
  (filter (lambda (entry)
            (not (and (pair? entry)
                      (profile-metadata-remove-key? (car entry) keys))))
          metadata))

;;; Boundary: profile metadata without is the policy-visible edge for sandbox,
;;; core behavior, keeping validation, lookup, or projection responsibilities
;;; centralized for callers.
(def (profile-metadata-without/rev (metadata : :list) (keys : :list) (result-rev : :list))
  (append (reverse (profile-metadata-without/filter metadata keys))
          result-rev))

(def (profile-metadata-without (metadata : :list) (keys : :list))
  (profile-metadata-without/filter metadata keys))

;;; Boundary: profile derivation path is the policy-visible edge for sandbox,
;;; core behavior, keeping validation, lookup, or projection responsibilities
;;; centralized for callers.
(def (profile-derivation-path (metadata : :list))
  (let (entry (assoc 'derivation-path metadata))
    (if (and entry (list? (cdr entry))) (cdr entry) '())))

;;; Boundary: profile derivation step is the policy-visible edge for sandbox,
;;; core behavior, keeping validation, lookup, or projection responsibilities
;;; centralized for callers.
(def (profile-derivation-step (profile-name : :symbol) (parent-profile : :symbol) (scope : :symbol) scope-ref)
  (agentic-ai-lab-sandbox-profile-field-rows/tail
   (if scope-ref
     (agentic-ai-lab-sandbox-profile-field-rows (scope-ref scope-ref))
     '())
   (profile profile-name)
   (parent-profile parent-profile)
   (scope scope)
   (derived-by 'poo-profile-object)))

;;; Boundary: profile derivation metadata is the policy-visible edge for
;;; sandbox, core behavior, keeping validation, lookup, or projection
;;; responsibilities centralized for callers.
;; : (-> Alist Symbol Symbol Symbol Value Alist... Alist)
(def (profile-derivation-metadata parent-metadata
                                  profile-name
                                  parent-profile
                                  scope
                                  scope-ref
                                  . maybe-extra)
  (let (extra (if (null? maybe-extra) '() (car maybe-extra)))
    (agentic-ai-lab-sandbox-profile-rows/tail
     (profile-metadata-without parent-metadata
                               '(derivation-path runtime-executed))
     (agentic-ai-lab-sandbox-profile-field-rows/tail
      extra
      (derivation-path
       (agentic-ai-lab-sandbox-profile-rows/tail
        (profile-derivation-path parent-metadata)
        (list
         (profile-derivation-step profile-name
                                  parent-profile
                                  scope
                                  scope-ref))))
      (runtime-executed #f)))))
