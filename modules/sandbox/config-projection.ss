;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;;
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Boundary: pure projection from the typed sandbox Profile configuration
;;; (config-contract.ss) to the profile objects and resource alists that the
;;; sandbox runtime already consumes.
;;; Invariant: projection adds no field vocabulary. A config published as a
;;; plain list of profile objects (no `profile-order`) passes through unchanged.

(import (only-in :clan/poo/object .ref .slot? .all-slots object<-alist)
        (only-in :clan/poo/type validate)
        (only-in "config-contract.ss" SandboxProfilesConfigContract))

(export sandbox-config-profile-list
        sandbox-profile-config->profile
        sandbox-resource-config->alist)

;; One optional slot as zero or one alist rows, keeping the declared row order.
(def (optional-row object slot)
  (if (.slot? object slot) (list (cons slot (.ref object slot))) '()))

(def (path-config->alist path)
  (append (list (cons 'role (.ref path 'role)) (cons 'source (.ref path 'source)))
          (optional-row path 'project-marker)
          (list (cons 'mode (.ref path 'mode)))))

;; Row order is fixed to the order the existing profile recipes use.
(def (filesystem-config->alist filesystem)
  (append (list (cons 'scope (.ref filesystem 'scope)))
          (optional-row filesystem 'snapshot)
          (optional-row filesystem 'materialized-by)
          (optional-row filesystem 'mounts)
          (if (.slot? filesystem 'paths)
            (list (cons 'paths (map path-config->alist (.ref filesystem 'paths))))
            '())
          (optional-row filesystem 'access)))

;; : (-> SandboxResourceConfig Alist)
(def (sandbox-resource-config->alist resource)
  (append (if (.slot? resource 'filesystem)
            (list (cons 'filesystem (filesystem-config->alist (.ref resource 'filesystem))))
            '())
          (optional-row resource 'cpu)
          (optional-row resource 'memory)
          (optional-row resource 'timeout-ms)))

(def (network-config->policy network)
  (cons (.ref network 'mode)
        (if (.slot? network 'hosts) (.ref network 'hosts) '())))

;; Slots left absent keep the SandboxProfile. defaults when normalized.
;; : (-> Symbol SandboxProfileConfig PooObject)
(def (sandbox-profile-config->profile name config)
  (object<-alist
   (append
    (list (cons 'name name)
          (cons 'backend-kind (.ref config 'backend-kind))
          (cons 'backend-ref (.ref config 'backend-ref)))
    (if (.slot? config 'network)
      (list (cons 'network-policy (network-config->policy (.ref config 'network))))
      '())
    (optional-row config 'capabilities)
    (if (.slot? config 'resource)
      (list (cons 'resource-policy (sandbox-resource-config->alist (.ref config 'resource))))
      '()))))

;; The typed configuration is admitted once, here, at publication.
;; : (-> PooObject [PooObject])
(def (sandbox-config-profile-list config)
  (if (.slot? config 'profile-order)
    (let ((admitted (validate SandboxProfilesConfigContract config)))
      (let ((profiles (.ref admitted 'profiles))
            (order (.ref admitted 'profile-order)))
        (for-each
         (lambda (name)
           (unless (memq name order)
             (error "sandbox profile is not listed in profile-order" name)))
         (.all-slots profiles))
        (map (lambda (name)
               (unless (.slot? profiles name)
                 (error "profile-order names a profile that is not defined" name))
               (sandbox-profile-config->profile name (.ref profiles name)))
             order)))
    (.ref config 'profiles)))
