;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later
;;; Compile only the native dependencies of the maintained Harness inputs.
(import (only-in :std/make make)
        (only-in :std/misc/process run-process/batch)
        (only-in :std/source this-source-file)
        (only-in :clan/poo/object .get .call)
        (only-in "../../init.ss" tao3k/agentic-ai-lab.init.exports)
        (only-in "./run-lab-tests.ss" default-test-files))

(def (partition-targets targets chunk-size)
  (let loop ((rest targets) (chunks '()))
    (if (null? rest)
      (reverse chunks)
      (let take ((xs rest) (n chunk-size) (chunk '()))
        (if (or (null? xs) (<= n 0))
          (loop xs (cons (reverse chunk) chunks))
          (take (cdr xs) (- n 1) (cons (car xs) chunk)))))))

(def (compile-chunk-isolated! root chunk idx)
  (let ((spec-file (string-append (or (getenv "TMPDIR" #f) "/tmp")
                                  "/lab-test-support-chunk-"
                                  (number->string (##os-getpid)) "-"
                                  (number->string idx) ".scm")))
    (try
      (call-with-output-file spec-file
        (lambda (port) (write chunk port)))
      (run-process/batch
        (list (path-expand "bin/gxi" (gerbil-home))
              "-:max-heap=3G,live-ratio=50,debug=q"
              "-e"
              (string-append
                "(import (only-in :std/make make)) "
                "(make (call-with-input-file " (object->string spec-file) " read) "
                "srcdir: " (object->string root) ")")))
      (finally
        (when (file-exists? spec-file) (delete-file spec-file))))))

(def (main . files)
  (def root (path-expand "../.." (path-directory (this-source-file))))
  ;; Compile declared Core module prerequisites (e.g. YuanxuModules/json-schema)
  ;; before compiling test-support targets such as modules/services/opentofu/objects.
  (.call tao3k/agentic-ai-lab.init.exports .compile-selection
    '(YuanxuModules/json-schema) '()
    (lambda (targets target-root) (make targets srcdir: target-root))
    package-roots?: #t)
  (##gc)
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
  (##gc)
  ;; Compile test-support closures in bounded 64-target isolated child processes
  ;; so gx#__module-registry and .for-files state never breach the 4G heap ceiling.
  (let loop ((chunks (partition-targets spec 64)) (idx 1))
    (unless (null? chunks)
      (compile-chunk-isolated! root (car chunks) idx)
      (loop (cdr chunks) (+ idx 1)))))
