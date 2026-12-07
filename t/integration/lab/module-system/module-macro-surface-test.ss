;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;;
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Boundary: executable contracts for the public module/profile macro surface.
;;; Invariant: syntax lowers to ordinary POO objects and pure projection values.

(import (only-in :tao3k/yuanxu/observability/testing-case yuanxu-test-case)
         (only-in :std/test
                 check-equal?
                 test-suite)
        (only-in :clan/poo/object .ref)
        (only-in :tao3k/yuanxu/utilities/final-projection-syntax
                 yuanxu-product-field-rows/tail)
        (only-in :tao3k/agentic-ai-lab/modules/ai-agentic-context/features/memory/durable/artifact-policy
                 artifact-module
                 database-module
                 agentic-ai-lab-artifact-profile?
                 agentic-ai-lab-artifact-database-profile?)
        :tao3k/agentic-ai-lab/modules/sandbox/features/cube/config
        :tao3k/agentic-ai-lab/modules/sandbox/features/docker/config
        :tao3k/agentic-ai-lab/modules/sandbox/features/nono/config
        (only-in :tao3k/agentic-ai-lab/modules/sandbox/profile-support/resolve
                 agentic-ai-lab-sandbox-profile-object-profiles)
        (only-in :tao3k/agentic-ai-lab/modules/sandbox/func
                 agentic-ai-lab-sandbox-profile-backend-kind
                 agentic-ai-lab-sandbox-profile-name))

(export module-macro-surface-test)

;;; Each backend profile helper is called through its functional constructor,
;;; while the collection forms exercise the shared ordered build recursion.
(def cube-direct-profile
  (agentic-ai-lab-cubeSandbox-profile-config
   'cube/direct
   '((metadata (declared-by . macro-surface-test)))))

(def cube-derived-profile
  (agentic-ai-lab-cubeSandbox-profile-derive-config
   cube-direct-profile
   'cube/derived
   '((metadata (derived-by . macro-surface-test)))
   '((scope . session))))

(def cube-profile-list
  (agentic-ai-lab-sandbox-profile-object-profiles
   agentic-ai-lab-cubeSandbox-profile-config
   agentic-ai-lab-cubeSandbox-profile-derive-config
   (cube/list (metadata (declared-by . collection)))
   (cube/list-derived
    (:derive cube/list (scope . task))
    (metadata (derived-by . collection)))))

(def docker-direct-profile
  (agentic-ai-lab-docker-sandbox-profile-config
   'docker/direct
   '((metadata (declared-by . macro-surface-test)))))

(def docker-derived-profile
  (agentic-ai-lab-docker-sandbox-profile-derive-config
   docker-direct-profile
   'docker/derived
   '((metadata (derived-by . macro-surface-test)))
   '((scope . session))))

(def docker-profile-list
  (agentic-ai-lab-sandbox-profile-object-profiles
   agentic-ai-lab-docker-sandbox-profile-config
   agentic-ai-lab-docker-sandbox-profile-derive-config
   (docker/list (metadata (declared-by . collection)))
   (docker/list-derived
    (:derive docker/list (scope . task))
    (metadata (derived-by . collection)))))

(def nono-direct-profile
  (agentic-ai-lab-nono-sandbox-profile-config
   'nono/direct
   '((metadata (declared-by . macro-surface-test)))))

(def nono-derived-profile
  (agentic-ai-lab-nono-sandbox-profile-derive-config
   nono-direct-profile
   'nono/derived
   '((metadata (derived-by . macro-surface-test)))
   '((scope . session))))

(def nono-profile-list
  (agentic-ai-lab-sandbox-profile-object-profiles
   agentic-ai-lab-nono-sandbox-profile-config
   agentic-ai-lab-nono-sandbox-profile-derive-config
   (nono/list (metadata (declared-by . collection)))
   (nono/list-derived
    (:derive nono/list (scope . task))
    (metadata (derived-by . collection)))))

;;; Durable module macros lower their named rows to fixed POO profile values.
(def durable-artifact-module-witness
  (artifact-module
    (profile macro-artifact :scope (session) :storage (file-system))))

(def durable-database-module-witness
  (database-module
    (profile macro-database :kind libsql :storage (file-system))))

;; : (-> [PooSandboxProfile] [Symbol])
(def (profile-names profiles)
  (map agentic-ai-lab-sandbox-profile-name profiles))

;; : TestSuite
(def module-macro-surface-test
  (test-suite "agentic-ai-lab public module macro surface"
    (yuanxu-test-case "field-row tail projection preserves fixed-first ordering"
      (check-equal?
       (yuanxu-product-field-rows/tail
        '((tail . value))
        (kind 'module)
        (name 'syntax-surface))
       '((kind . module) (name . syntax-surface) (tail . value))))
    (yuanxu-test-case "durable module macros expose POO named profiles"
      (check-equal?
       (agentic-ai-lab-artifact-profile?
        (.ref durable-artifact-module-witness 'macro-artifact))
       #t)
      (check-equal?
       (agentic-ai-lab-artifact-database-profile?
        (.ref durable-database-module-witness 'macro-database))
       #t))
    (yuanxu-test-case "backend profile macros construct and derive POO profiles"
      (check-equal? (agentic-ai-lab-sandbox-profile-backend-kind
                     cube-direct-profile)
                    'cube)
      (check-equal? (agentic-ai-lab-sandbox-profile-name cube-derived-profile)
                    'cube/derived)
      (check-equal? (agentic-ai-lab-sandbox-profile-backend-kind
                     docker-direct-profile)
                    'docker)
      (check-equal? (agentic-ai-lab-sandbox-profile-name docker-derived-profile)
                    'docker/derived)
      (check-equal? (agentic-ai-lab-sandbox-profile-backend-kind
                     nono-direct-profile)
                    'nono)
      (check-equal? (agentic-ai-lab-sandbox-profile-name nono-derived-profile)
                    'nono/derived))
    (yuanxu-test-case "backend profile collections preserve declaration order"
      (check-equal? (profile-names cube-profile-list)
                    '(cube/list cube/list-derived))
      (check-equal? (profile-names docker-profile-list)
                    '(docker/list docker/list-derived))
      (check-equal? (profile-names nono-profile-list)
                    '(nono/list nono/list-derived)))))
