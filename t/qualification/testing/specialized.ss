;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later
;;; Entry projection only: installed runtime harnesses still own the suites.
(import :clan/poo/object
        (only-in "./qualification.ss" qualification-script
                 macos-qualification-timing? qualification-timing-profile)
        (only-in :tao3k/yuanxu/ops/progress make-test-progress-reader)
        (only-in :std/source this-source-file))
(def root (path-expand "../../.." (path-directory (this-source-file))))
(def watch "packages/automation/progress-watch.ss")
(def (watched command)
  (let ((aot (path-expand ".gerbil/bin/progress-watch" root)))
    (if (file-exists? aot)
      (cons aot command)
      (append (list "gxi" (path-expand watch root)) command))))
(def (absolute file) (path-expand file root))

(def (selected-script name vm arguments)
  (def (interpreted file) (list "gxi" vm file))
  (def (runtime files command seconds count (inputs '()) (lines '()))
    (qualification-script files command seconds case-count: count
      inputs: (cons (this-source-file) inputs) required-lines: lines))
  (def (runner file test count (lines '()) (command (interpreted file)))
    (runtime (list test) (watched command) 45 count (list file watch) lines))
  (case (string->symbol name)
    ((gerbil-runtime)
     (runtime '("t/integration/lab/core/gerbil-runtime-import-test.ss")
       (list "gerbil" vm "test" "t/integration/lab/core/gerbil-runtime-import-test.ss") 90 #f))
    ((gerbil-tool)
     (let* ((executable (car arguments))
            (file (cadr arguments))
            (home (getenv "GERBIL_HOME")))
       (unless (file-exists? executable) (error "test executable is missing" executable))
       (.cc (runtime (list file) (list executable vm file) 90 #f)
         'environment (.o GERBIL_HOME: home
                          GAMBOPT: (string-append "~~=" home ",~~bin=" home "/bin,~~lib=" home "/lib")))))
    ((runtime-ffi)
     (let (file (car arguments))
       (runtime (list file) (list "gerbil" vm "env" "gxtest" file) 120 #f)))
    ((module-ownership)
     (let (file "t/qualification/module-ownership/run.ss")
       (runtime (list file) (list "gerbil" vm "test" file) 120 #f)))
    ((query-runtime temporal-runtime)
     (let* ((query? (equal? name "query-runtime"))
            (files (map absolute
                     (if query?
                       '("t/library/query/query-core-test.ss" "t/library/query/query-orgize-source-test.ss" "t/library/evidence-assessment/evidence-assessment-core-test.ss")
                       '("t/yanxu/modules/temporal-causality/temporal-applicability-test.ss" "t/yanxu/modules/temporal-causality/temporal-lifecycle-test.ss"))))
            (executable (car arguments)))
       (unless (file-exists? executable) (error "test executable is missing" executable))
       (.cc (runtime files
              (watched (append (list executable vm "-v" "5") files))
              45 (if query? 24 13) (list watch))
         'environment (.o AGENTIC_AI_LAB_TEST_PROGRESS: "1"))))
    ((query-source)
     (runner "t/harness/query-orgize-source-runner.ss" "t/library/query/query-orgize-source-test.ss" 4))
    ((temporal-support)
     (runner "t/harness/temporal-support-runner.ss" "t/yanxu/modules/temporal-causality/temporal-support-test.ss" 9 '()
       (list "gerbil" vm "env" "gerbil" vm "t/harness/temporal-support-runner.ss")))
    ((temporal-evaluator)
     (runner "t/harness/temporal-evaluator-runner.ss" "t/yanxu/modules/temporal-causality/temporal-evaluator-test.ss" 58))
    ((ascent-temporal)
     (let (file (absolute "t/integration/lab/dependencies/ascent-temporal-lens-test.ss"))
       ;; The native Harness owns imports, Suite discovery and exit status.
       ;; Preserve both original Cases and the existing worker deadlines.
       (runtime (list file)
         (watched (list "gerbil" vm "test" "-v" "5" "-D"
                        "yuanxu-module-test-observation" file))
         45 2 (list (absolute watch))
         '("CASE-OK POO values keep runtime evidence separate from cut authority"
           "CASE-OK explicit cut bridge preserves uncertainty and original identity binding"))))
    ((context-temporal)
     (let* ((source (absolute "t/qualification/context-temporal/interface.ss"))
            (compiled (getenv "LAB_CONTEXT_TEMPORAL_INTERFACE" #f))
            (files (list (or compiled source)))
            (command (append (list "gerbil" vm "test" "-v" "5") files)))
       (def measure? (macos-qualification-timing?))
       (def qualified
         (qualification-script files (if measure? command (watched command)) 240
           inputs: (list source (this-source-file) (absolute watch)) case-count: 100))
       (def script
         (if measure?
           (.cc qualified profile: (qualification-timing-profile (.get qualified profile)))
           qualified))
       (if (not compiled)
         script
         (.cc script progress:
           (lambda ()
             (def started (real-time))
             (make-test-progress-reader
               (lambda (line)
                 (when (ormap (lambda (prefix) (string-prefix? prefix line))
                              '("HARNESS " "SUITE " "CASE " "CASE-OK " "ERROR CASE " "OK"))
                   (display "LAB-TEMPORAL at=")
                   (display (- (real-time) started))
                   (display " ")
                   (display line)
                   (force-output)))))))))
    (else (error "unknown specialized qualification" name))))

(def (main name vm . arguments)
  (def compile? (and (pair? arguments) (equal? (car arguments) "--compile")))
  (def script (selected-script name vm (if compile? (cdr arguments) arguments)))
  (if compile?
    (begin
      ;; Preparation and execution consume the same init-owned demand.
      (.call script .compile)
      (displayln "TEST-COMPILE-OK " name))
    (display (.get (.call script .run) output))))
;; gxi invokes main after loading the script; never invoke it again here.
