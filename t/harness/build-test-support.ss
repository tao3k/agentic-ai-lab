;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later
;;; Compile only the native dependencies of the maintained Harness inputs.
(import (only-in :std/make make)
        (only-in :std/source this-source-file)
        (only-in :gerbil/expander __module-registry module-context? module-context-path)
        (only-in :gerbil/compiler/optimize-base current-compile-optimizer-info)
        (only-in :clan/poo/object .get .call)
        (only-in "../../init.ss" tao3k/agentic-ai-lab.init.exports)
        (only-in "./run-lab-tests.ss" default-test-files))

(def +compile-wave-size+ 20)
(def +full-prune-live-mb+ 750)

(def (current-live-mb) => :fixnum
  (let ((stats (##process-statistics)))
    (quotient (inexact->exact (floor (f64vector-ref stats 17))) (* 1024 1024))))

(def (snapshot-registry-keys)
  (let ((keys (make-hash-table)))
    (hash-for-each (lambda (k _v) (hash-put! keys k #t)) __module-registry)
    keys))

(def (compiled-ssi-entry? k v) => :boolean
  (and (module-context? v)
       (let ((p (module-context-path v)))
         (and (string? p) (string-suffix? ".ssi" p)))
       (or (symbol? k)
           (and (string? k) (string-suffix? ".ssi" k)))))

;; Reclaim transient expansion/compiler contexts retained in __module-registry
;; and current-compile-optimizer-info. After each concurrent wave, always evict
;; source-expanded (.ss) contexts so newly compiled .ssi artifacts are loaded
;; cleanly without retaining ~20MB/module source ASTs; keep compiled .ssi library
;; entries warm across waves unless live heap exceeds +full-prune-live-mb+ (or
;; full?: #t is requested).
(def (prune-compiler-caches! (baseline-keys :~ hash-table?) (full? : :boolean := #f))
  (def (evict-matching! keep-ssi?)
    (let ((evict '()))
      (hash-for-each
        (lambda (k v)
          (unless (or (hash-key? baseline-keys k)
                      (and keep-ssi? (compiled-ssi-entry? k v)))
            (set! evict (cons k evict))))
        __module-registry)
      (for-each (lambda (k) (hash-remove! __module-registry k)) evict)))
  (evict-matching! (not full?))
  (when full?
    (current-compile-optimizer-info #f))
  (##gc)
  (when (and (not full?) (> (current-live-mb) +full-prune-live-mb+))
    (evict-matching! #f)
    (current-compile-optimizer-info #f)
    (##gc)))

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
  (prune-compiler-caches! baseline-keys #t)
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
  (prune-compiler-caches! baseline-keys #t)
  ;; Compile topologically ordered waves with full GERBIL_BUILD_CORES concurrency,
  ;; reclaiming per-wave source ASTs and adaptively flushing caches under 4G.
  (for-each
    (lambda (wave)
      (make wave srcdir: root)
      (prune-compiler-caches! baseline-keys #f))
    (partition-build-waves spec +compile-wave-size+)))
