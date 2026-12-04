;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later
;;; Compile only the native dependencies of the maintained Harness inputs.
(import (only-in :std/make make)
        (only-in :std/misc/process run-process/batch)
        (only-in :std/source this-source-file)
        (only-in :gerbil/expander __module-registry)
        (only-in :gerbil/compiler/optimize-base current-compile-optimizer-info)
        (only-in :clan/poo/object .get .call)
        (only-in "../../init.ss" tao3k/agentic-ai-lab.init.exports)
        (only-in "./run-lab-tests.ss" default-test-files))

(def +compile-wave-size+ 96)

(def (snapshot-registry-keys)
  (let ((keys (make-hash-table)))
    (hash-for-each (lambda (k _v) (hash-put! keys k #t)) __module-registry)
    keys))

;; Reclaim transient expansion/compiler contexts retained in __module-registry
;; and current-compile-optimizer-info, keeping baseline startup contexts intact.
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

(def (parent-owned-target-spec? spec) => :boolean
  (let ((name (cond
                ((string? spec) spec)
                ((and (pair? spec) (pair? (cdr spec)) (string? (cadr spec)))
                 (cadr spec))
                (else #f))))
    (if (and name
             (or (member name
                         '("init"
                           "t/yanxu/interface"
                           "t/fixtures/opentofu/opentofu-rounds"
                           "t/qualification/testing/native-progress-admission"
                           "user-interface/config"
                           "user-interface/custom/my-module/interface"))
                 (string-prefix? "user-interface/profiles/" name)
                 (string-prefix? "user-interface/scenarios/" name)))
      #t #f)))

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

;; Separate parent-owned init targets ("init", "t/yanxu/interface") from the
;; clean-heap worker spec so the worker never re-expands init.ss cold while
;; every other module compiles concurrently in bounded waves.
(def (partition-worker-and-parent-targets (targets : :list))
  (let loop ((rest targets) (worker '()) (parent '()))
    (cond
      ((null? rest)
       (values (reverse worker) (reverse parent)))
      ((parent-owned-target-spec? (car rest))
       (loop (cdr rest) worker (cons (car rest) parent)))
      (else
       (loop (cdr rest) (cons (car rest) worker) parent)))))

;; Run concurrent std/make waves in a clean Gerbil process (~18MB baseline
;; instead of the ~421MB Yuanxu discovery heap), reclaiming __module-registry
;; and optimizer-info after every wave while preserving full GERBIL_BUILD_CORES
;; parallelism and staying comfortably inside the 4G ceiling.
(def (compile-waves-clean! (root : :string) (targets : :list) (tag-suffix : :string))
  (unless (null? targets)
    (let* ((waves (partition-build-waves targets +compile-wave-size+))
           (tmp-dir (or (getenv "TMPDIR" #f) "/tmp"))
           (tag (string-append (number->string (##os-getpid)) "-" tag-suffix))
           (waves-file (string-append tmp-dir "/lab-test-support-waves-" tag ".scm"))
           (driver-file (string-append tmp-dir "/lab-test-support-worker-" tag ".ss")))
      (try
        (call-with-output-file waves-file
          (lambda (port) (write waves port)))
        (call-with-output-file driver-file
          (lambda (port)
            (display "(import (only-in :std/make make)\n" port)
            (display "        (only-in :gerbil/expander __module-registry)\n" port)
            (display "        (only-in :gerbil/compiler/optimize-base current-compile-optimizer-info))\n" port)
            (display "(export main)\n" port)
            (display "(def (main)\n" port)
            (display "  (def waves (call-with-input-file " port)
            (write waves-file port)
            (display " read))\n" port)
            (display "  (def baseline (make-hash-table))\n" port)
            (display "  (hash-for-each (lambda (k _v) (hash-put! baseline k #t)) __module-registry)\n" port)
            (display "  (for-each\n" port)
            (display "    (lambda (wave)\n" port)
            (display "      (make wave srcdir: " port)
            (write root port)
            (display ")\n" port)
            (display "      (let ((evict '()))\n" port)
            (display "        (hash-for-each (lambda (k _v) (unless (hash-key? baseline k) (set! evict (cons k evict)))) __module-registry)\n" port)
            (display "        (for-each (lambda (k) (hash-remove! __module-registry k)) evict))\n" port)
            (display "      (current-compile-optimizer-info #f)\n" port)
            (display "      (##gc))\n" port)
            (display "    waves))\n" port)))
        (force-output)
        (run-process/batch
          (list "gerbil"
                "-:max-heap=4G,live-ratio=50,debug=q"
                "interactive"
                driver-file))
        (finally
          (when (file-exists? driver-file) (delete-file driver-file))
          (when (file-exists? waves-file) (delete-file waves-file)))))))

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
                         (cons (string-append "modules/sandbox/features/nono/" (cadr target))
                               (cddr target))))
                  (.get tao3k/agentic-ai-lab.init.exports modules nono-sandbox __std-make-spec))
                `((gxc: "t/qualification/context-temporal/c-abi-caller"
                      "-cc-options"
                      ,(string-append "-I" root " -I" (path-expand "bindings/runtime-c/include" root))))))))
      (.get tests std-make-spec)))
  ;; Release source-expansion contexts from .for-files before compiling.
  (prune-compiler-caches! baseline-keys)
  (let-values (((worker-targets parent-targets)
                (partition-worker-and-parent-targets spec)))
    (compile-waves-clean! root worker-targets "pre")
    ;; Targets that own or directly import init.ss compile last in the parent
    ;; (where init.ss is already loaded in baseline-keys) after all worker
    ;; prerequisites are compiled on disk.
    (for-each
      (lambda (wave)
        (make wave srcdir: root)
        (prune-compiler-caches! baseline-keys))
      (partition-build-waves parent-targets 8))))
