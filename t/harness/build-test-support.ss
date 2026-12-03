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
  (let* ((tmp-dir (or (getenv "TMPDIR" #f) "/tmp"))
         (tag (string-append (number->string (##os-getpid)) "-" (number->string idx)))
         (spec-file (string-append tmp-dir "/lab-test-support-chunk-" tag ".scm"))
         (driver-file (string-append tmp-dir "/lab-test-support-driver-" tag ".ss")))
    (try
      (call-with-output-file spec-file
        (lambda (port) (write chunk port)))
      (call-with-output-file driver-file
        (lambda (port)
          (display "(import (only-in :std/make make))\n" port)
          (display "(export main)\n" port)
          (display "(def (main)\n" port)
          (display "  (make (call-with-input-file " port)
          (write spec-file port)
          (display " read) srcdir: " port)
          (write root port)
          (display " parallelize: #f))\n" port)))
      (force-output)
      (run-process/batch
        (list "gerbil"
              "-:max-heap=4G,live-ratio=50,debug=q"
              "interactive"
              driver-file))
      (finally
        (when (file-exists? driver-file) (delete-file driver-file))
        (when (file-exists? spec-file) (delete-file spec-file))))))

(def (main . files)
  (def root (path-expand "../.." (path-directory (this-source-file))))
  ;; Compile declared Core module prerequisites (e.g. YuanxuModules/json-schema)
  ;; before compiling test-support targets such as modules/services/opentofu/objects.
  (.call tao3k/agentic-ai-lab.init.exports .compile-selection
    '(YuanxuModules/json-schema) '()
    (lambda (targets target-root) (make targets srcdir: target-root parallelize: #f))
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
  ;; Compile test-support closures serially (parallelize: #f) in bounded 16-target
  ;; isolated child processes so concurrent gxc macro expansion never breaches 4G.
  (let loop ((chunks (partition-targets spec 16)) (idx 1))
    (unless (null? chunks)
      (compile-chunk-isolated! root (car chunks) idx)
      (loop (cdr chunks) (+ idx 1)))))
