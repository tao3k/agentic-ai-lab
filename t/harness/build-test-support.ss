;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later
;;; Compile only the native dependencies of the maintained Harness inputs.
(import (only-in :std/make make)
        (only-in :std/source this-source-file)
        (only-in :gerbil/expander __module-registry)
        (only-in :gerbil/compiler/optimize-base current-compile-optimizer-info)
        (only-in :clan/poo/object .get .call)
        (only-in "../../init.ss" tao3k/agentic-ai-lab.init.exports)
        (only-in "./run-lab-tests.ss" default-test-files))

(def +compile-wave-size+ 12)

(def (snapshot-registry-keys)
  (let ((keys (make-hash-table)))
    (hash-for-each (lambda (k _v) (hash-put! keys k #t)) __module-registry)
    keys))

;; Reclaim transient expansion/compiler contexts retained in __module-registry
;; and current-compile-optimizer-info after a completed compilation or
;; discovery stage, keeping baseline startup contexts intact.
(def (prune-compiler-caches! (baseline-keys :~ hash-table?))
  (let ((evict '()))
    (hash-for-each
      (lambda (k _v)
        (unless (hash-key? baseline-keys k)
          (set! evict (cons k evict))))
      __module-registry)
    (for-each (lambda (k) (hash-remove! __module-registry k)) evict))
  (current-compile-optimizer-info #f)
  (##gc))

(def (submodule-prefix-spec? spec) => :boolean
  (and (pair? spec)
       (memq (car spec) '(gsc: static-include: copy:))
       #t))

;; Partition a topologically ordered buildspec into bounded concurrent waves
;; without splitting gsc:/static-include:/copy: prefixes from their owner spec.
(def (partition-build-waves (targets : :list) (wave-size : :fixnum)) => :list
  (let loop ((rest targets) (current '()) (count 0) (waves '()))
    (cond
      ((null? rest)
       (reverse (if (null? current) waves (cons (reverse current) waves))))
      ((and (>= count wave-size)
            (not (null? current))
            (not (submodule-prefix-spec? (car current))))
       (loop rest '() 0 (cons (reverse current) waves)))
      (else
       (let ((item (car rest)))
         (loop (cdr rest)
               (cons item current)
               (if (submodule-prefix-spec? item) count (+ count 1))
               waves))))))

(def (main . files)
  (def root (path-expand "../.." (path-directory (this-source-file))))
  (def baseline-keys (snapshot-registry-keys))
  ;; Compile declared Core module prerequisites (e.g. YuanxuModules/json-schema)
  ;; before compiling test-support targets such as modules/services/opentofu/objects.
  (.call tao3k/agentic-ai-lab.init.exports .compile-selection
    '(YuanxuModules/json-schema) '()
    (lambda (targets target-root) (make targets srcdir: target-root))
    package-roots?: #t)
  (prune-compiler-caches! baseline-keys)
  (def spec
    (let ((tests
            (.call (.get tao3k/agentic-ai-lab.init.exports tests) .for-files
              (if (null? files) (default-test-files) files) '()
              (append
                (map (lambda (target)
                       (cons (car target)
                         (cons (string-append "modules/nono-sandbox/" (cadr target))
                               (cddr target))))
                  (.get tao3k/agentic-ai-lab.init.exports modules nono-sandbox __std-make-spec))
                `((gxc: "t/qualification/context-temporal/c-abi-caller"
                      "-cc-options"
                      ,(string-append "-I" root " -I" (path-expand "bindings/runtime-c/include" root))))))))
      (.get tests std-make-spec)))
  ;; Release source-expansion contexts from .for-files before concurrent make.
  (prune-compiler-caches! baseline-keys)
  ;; Compile topologically ordered waves with full GERBIL_BUILD_CORES concurrency,
  ;; reclaiming per-wave expander/optimizer caches so live heap stays bounded.
  (for-each
    (lambda (wave)
      (make wave srcdir: root)
      (prune-compiler-caches! baseline-keys))
    (partition-build-waves spec +compile-wave-size+)))
