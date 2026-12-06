;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Produce the native C library and Scheme projection wheel handoffs in pure
;;; Gerbil Scheme using `:std/crypto/digest` (`sha256`).

(import (only-in :std/crypto/digest sha256)
        (only-in :std/list/list filter)
        (only-in :std/misc/ports read-all-as-string read-all-as-u8vector)
        (only-in :std/misc/process run-process)
        (only-in :std/source this-source-file)
        (only-in :std/string/misc string-trim))

(export sha256-hex-bytes
        sha256-hex-file
        json-encode-object
        main)

(def +repo-root+
  (path-normalize (path-expand "../.." (path-directory (this-source-file)))))

(def +hex-chars+ "0123456789abcdef")

(def (sha256-hex-bytes (bytes : :u8vector)) => :string
  (let* ((digest (sha256 bytes))
         (len (u8vector-length digest))
         (out (make-string (* len 2))))
    (let loop ((i 0))
      (when (< i len)
        (let ((b (u8vector-ref digest i)))
          (string-set! out (* i 2) (string-ref +hex-chars+ (arithmetic-shift b -4)))
          (string-set! out (+ (* i 2) 1) (string-ref +hex-chars+ (bitwise-and b 15)))
          (loop (+ i 1)))))
    out))

(def (sha256-hex-file (path : :string)) => :string
  (sha256-hex-bytes (call-with-input-file path read-all-as-u8vector)))

(def (json-quote (s : :string)) => :string
  (let ((out (open-output-string)))
    (write-char #\" out)
    (for-each
     (lambda (c)
       (cond
         ((char=? c #\") (display "\\\"" out))
         ((char=? c #\\) (display "\\\\" out))
         ((char=? c #\newline) (display "\\n" out))
         (else (write-char c out))))
     (string->list s))
    (write-char #\" out)
    (get-output-string out)))

(def (json-encode-val v) => :string
  (cond
    ((string? v) (json-quote v))
    ((eq? v #t) "true")
    ((eq? v #f) "false")
    ((number? v) (number->string v))
    (else (json-quote (object->string v)))))

(def (json-encode-object (alist : :list)) => :string
  (string-append
    "{\n"
    (string-join
      (map (lambda (kv)
             (string-append "  " (json-quote (car kv)) ": " (json-encode-val (cdr kv))))
           alist)
      ",\n")
    "\n}\n"))

(def (write-json-file! (path : :string) (alist : :list))
  (create-directory* (path-directory path))
  (call-with-output-file path
    (lambda (port) (display (json-encode-object alist) port))))

(def (exit-code<-status (st : :fixnum)) => :fixnum
  (if (= (bitwise-and st 127) 0)
    (arithmetic-shift st -8)
    (+ 128 (bitwise-and st 127))))

(def (run-with-budget! (cmd : :list) (budget : :fixnum)) => :list
  (let* ((started (time->seconds (current-time)))
         (timeout-cmd (append (list "timeout" "--foreground" "--signal=TERM" "--kill-after=5s"
                                    (string-append (number->string budget) "s"))
                              cmd))
         (proc (open-process
                 (list path: (car timeout-cmd)
                       arguments: (cdr timeout-cmd)
                       directory: +repo-root+
                       stdin-redirection: #f
                       stdout-redirection: #f
                       stderr-redirection: #f)))
         (st (process-status proc))
         (code (exit-code<-status st))
         (elapsed (- (time->seconds (current-time)) started)))
    (close-port proc)
    (list (cons "status" code)
          (cons "elapsedSeconds" elapsed)
          (cons "budgetSeconds" budget)
          (cons "withinBudget" (<= elapsed budget)))))

(def (dedup-sorted-strings (xs : :list)) => :list
  (let ((sorted (list-sort string<? xs)))
    (let loop ((rest sorted) (prev #f) (acc '()))
      (if (null? rest)
        (reverse acc)
        (if (and prev (string=? (car rest) prev))
          (loop (cdr rest) prev acc)
          (loop (cdr rest) (car rest) (cons (car rest) acc)))))))

(def (main . _args)
  (let* ((head (or (let ((s (getenv "GITHUB_SHA" #f))) (and s (not (string-empty? s)) s))
                   (string-trim (run-process '("git" "rev-parse" "HEAD")
                                             directory: +repo-root+
                                             coprocess: read-all-as-string))))
         (runtime (path-expand ".ci/runtime-c" +repo-root+)))
    (create-directory* runtime)
    (let ((build (run-with-budget!
                   (list "just" "--set" "runtime_c_output" runtime "build-runtime-c" "build-bundle-v1")
                   90)))
      (when (or (not (= (cdr (assoc "status" build)) 0))
                (not (cdr (assoc "withinBudget" build))))
        (write-json-file! (path-expand "build-receipt.json" runtime) build)
        (exit (if (= (cdr (assoc "status" build)) 0) 1 (cdr (assoc "status" build)))))
      (let ((acceptance (run-with-budget!
                          (list "just" "--set" "runtime_c_output" runtime
                                "test-runtime-c" "test-bundle-v1" "test-runtime-c-sanitizers")
                          540)))
        (write-json-file! (path-expand "acceptance-receipt.json" runtime) acceptance)
        (when (or (not (= (cdr (assoc "status" acceptance)) 0))
                  (not (cdr (assoc "withinBudget" acceptance))))
          (exit (if (= (cdr (assoc "status" acceptance)) 0) 1 (cdr (assoc "status" acceptance)))))
        (let* ((library (path-expand "libagentic_ai_lab_runtime_v0.so" runtime))
               (nm-out (run-process (list "nm" "-D" "--defined-only" library)
                                    coprocess: read-all-as-string))
               (names (dedup-sorted-strings
                        (filter (lambda (x) x)
                                (map (lambda (ln)
                                       (let ((parts (filter (lambda (s) (not (string-empty? s)))
                                                            (string-split ln #\space))))
                                         (and (pair? parts) (car (reverse parts)))))
                                     (string-split nm-out #\newline)))))
               (sym-digest (sha256-hex-bytes (string->utf8 (string-append (string-join names "\n") "\n")))))
          (write-json-file!
            (path-expand "producer-receipt.json" runtime)
            (append
              (list (cons "schema" "agentic-ai-lab.ci.runtime-c-handoff.v1")
                    (cons "producerJob" "runtime-gerbil-tests")
                    (cons "producerTarget" "make runtime")
                    (cons "currentHeadSha" head)
                    (cons "artifactPath" "libagentic_ai_lab_runtime_v0.so")
                    (cons "artifactDigest" (sha256-hex-file library))
                    (cons "artifactBytes" (file-info-size (file-info library)))
                    (cons "exportedSymbolsDigest" sym-digest)
                    (cons "exportedSymbolCount" (length names))
                    (cons "artifactAvailable" #t)
                    (cons "acceptanceReceiptDigest" (sha256-hex-file (path-expand "acceptance-receipt.json" runtime))))
              build))
          (let* ((projection (path-expand ".ci/python-wheel-projection" +repo-root+))
                 (output (path-expand "wheel_smoke.ss.agentic-ai-lab-projection.sexp" projection)))
            (create-directory* projection)
            (let ((compile-profile
                   (run-with-budget!
                     (list "gerbil" "-:max-heap=2G,debug=q" "env" "gxi" "-e"
                           "(import :std/make) (make (quote (\"modules/workflow/profiles/funflow-library\")) srcdir: \".\" libdir: \".gerbil/lib\" prefix: \"tao3k/agentic-ai-lab\")")
                     60)))
              (when (or (not (= (cdr (assoc "status" compile-profile)) 0))
                        (not (cdr (assoc "withinBudget" compile-profile))))
                (write-json-file!
                  (path-expand "producer-receipt.json" projection)
                  (append
                    (list (cons "schema" "agentic-ai-lab.ci.scheme-projection-handoff.v1")
                          (cons "producerJob" "runtime-gerbil-tests")
                          (cons "compileOwner" "gerbil build")
                          (cons "currentHeadSha" head)
                          (cons "artifactAvailable" #f)
                          (cons "artifactDigest" ""))
                    compile-profile))
                (exit (if (= (cdr (assoc "status" compile-profile)) 0) 1 (cdr (assoc "status" compile-profile)))))
              (let* ((source (path-expand "packages/python-runtime/src/agentic_ai_lab_runtime/projections/wheel_smoke.ss" +repo-root+))
                     (py (or (getenv "PYTHON" #f) "python3"))
                     (res (run-with-budget!
                            (list py "-m" "agentic_ai_lab_runtime.scheme_projection_artifact"
                                  "export" source "--cwd" +repo-root+ "--output" output "--force")
                            120))
                     (avail? (file-exists? output)))
                (write-json-file!
                  (path-expand "producer-receipt.json" projection)
                  (append
                    (list (cons "schema" "agentic-ai-lab.ci.scheme-projection-handoff.v1")
                          (cons "producerJob" "runtime-gerbil-tests")
                          (cons "compileOwner" "gerbil build")
                          (cons "currentHeadSha" head)
                          (cons "artifactAvailable" avail?)
                          (cons "artifactDigest" (if avail? (sha256-hex-file output) "")))
                    res))
                (unless (and (= (cdr (assoc "status" res)) 0)
                             (cdr (assoc "withinBudget" res))
                             avail?)
                  (exit (if (= (cdr (assoc "status" res)) 0) 1 (cdr (assoc "status" res)))))))))))))
