;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;;
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Boundary: typed Record Contract for the sandbox Profile configuration layer.
;;; Invariant: every field has a Type with a JSON codec, so the same Contract
;;; admits Scheme layers and JSON layers (Yuanxu 11.72). Name-keyed profiles
;;; use MonomorphicObject; publication order is data (`profile-order`).
;;; The runtime keeps its existing resource-policy alist; the projection from
;;; these Records lives in config-projection.ss.

(import (only-in :clan/poo/type Record MonomorphicObject List String Symbol)
        (only-in :clan/poo/number UInt))

(export SandboxFilesystemPathConfig
        SandboxFilesystemPolicyConfig
        SandboxResourceConfig
        SandboxNetworkConfig
        SandboxProfileConfig
        SandboxProfilesConfigContract)

(def SandboxFilesystemPathConfig
  (Record role: (list Symbol)
          source: (list String)
          project-marker: (list String optional: #t)
          mode: (list Symbol)))

(def SandboxFilesystemPolicyConfig
  (Record scope: (list Symbol)
          snapshot: (list Symbol optional: #t)
          materialized-by: (list Symbol optional: #t)
          mounts: (list Symbol optional: #t)
          paths: (list (List SandboxFilesystemPathConfig) optional: #t)
          access: (list Symbol optional: #t)))

(def SandboxResourceConfig
  (Record filesystem: (list SandboxFilesystemPolicyConfig optional: #t)
          cpu: (list UInt optional: #t)
          memory: (list String optional: #t)
          timeout-ms: (list UInt optional: #t)))

;; `mode` is the policy symbol (for example allowlisted); `hosts` are data.
(def SandboxNetworkConfig
  (Record mode: (list Symbol)
          hosts: (list (List String) optional: #t)))

(def SandboxProfileConfig
  (Record backend-kind: (list Symbol)
          backend-ref: (list Symbol)
          network: (list SandboxNetworkConfig optional: #t)
          capabilities: (list (List Symbol) optional: #t)
          resource: (list SandboxResourceConfig optional: #t)))

(def SandboxProfilesConfigContract
  (Record profiles: (list (MonomorphicObject SandboxProfileConfig))
          profile-order: (list (List Symbol))))
