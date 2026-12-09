;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later
(import :std/test
        (only-in "../../../../qualification/testing/qualification.ss"
                 macos-qualification-timing? qualification-timing-profile)
        (only-in :clan/poo/object .get .cc .o .call)
        (only-in :std/source this-source-file)
        (only-in :gerbil/runtime/loader load-path set-load-path!)
        (only-in :gerbil/expander __module-registry expander-context-id
                 module-context? module-context-path)
        (only-in :std/io/tempfile call-with-temporary-directory)
        (only-in :std/misc/ports read-all-as-u8vector read-all-as-string)
        (only-in :std/misc/process run-process)
        (only-in :std/crypto/digest sha256)
        (only-in :tao3k/yuanxu/ops/progress current-execution-progress execution-progress!
                 call-with-execution-watchdog make-test-progress-reader)
        (only-in :tao3k/yuanxu/observability/testing-script TestingScript. make-compiler-progress-reader)
        (only-in :tao3k/yuanxu/module-system/building/source-closure yuanxu-bootstrap-contexts)
        (only-in :tao3k/yuanxu/module-system/building/products artifact-files)
        (only-in :tao3k/yuanxu/module-system/building/products current-build-output-directory)
        (only-in :tao3k/yuanxu/module-system/source/observations module-source-read
                 call-with-module-source-operation-measurement call-with-module-source-read-cache)
        (only-in "../../../../qualification/yuanxu-build-events.ss" compile-events)
        (only-in "../../../../qualification/yuanxu-deployment-consumer/init.ss" yuanxu-deployment-consumer.init.exports)
        (rename-in (only-in "../../../../qualification/yuanxu-deployment-consumer/build.ss" main)
                   (main deployment-build-main)))
(export opentofu-deployment-test)

(def (report-specification-work times)
  ;; Nested spans are inclusive. Print only fixed stage names, never source
  ;; paths or the private accounting table.
  (for-each
    (lambda (stage)
      (let (calls (hash-ref times (list 'calls stage) 0))
        (when (positive? calls)
          (let (user (hash-get times (list 'cpu-user stage)))
            (write (append (list 'LAB-DEPLOYMENT-SPEC-WORK stage
                                 (cons 'calls calls)
                                 (cons 'wall (hash-ref times stage)))
                           (if user
                             (list (cons 'cpu (+ user (hash-ref times (list 'cpu-system stage)))))
                             '()))))
          (newline))))
    '(build-main build-specification build-selected-graph build-projection
      reader-bootstrap reader-native-import reader-role-import reader-preparation-start
      reader-interface-start reader-admission-start metadata-replay build-current))
  (force-output))

(def (measure-phase name action)
  ;; One native sample per coarse phase, with no read observer or scope demand.
  (def failed? #f)
  (def failure #f)
  (def stats
    (##exec-stats
      (lambda ()
        (with-catch
          (lambda (error) (set! failed? #t) (set! failure error) '())
          (lambda () (call-with-values action list))))))
  (write (list 'LAB-DEPLOYMENT-PHASE name
               (cons 'wall (cdr (assq 'real-time stats)))
               (cons 'user (cdr (assq 'user-time stats)))
               (cons 'system (cdr (assq 'sys-time stats)))
               (cons 'gc-wall (cdr (assq 'gc-real-time stats)))
               (cons 'failed? failed?)))
  (newline) (force-output)
  (if failed? (raise failure) (apply values (cdr (assq 'result stats)))))

;; Relay completed native compiler work while retaining its exact transcript.
(def (call-with-compiler-output phase libdir action observe-context)
  (def diagnostic (current-output-port))
  (def started (real-time))
  (call-with-output-string
    (lambda (output)
      (defvalues (reader writer) (open-string-pipe '(direction: input)))
      (def progress (current-execution-progress))
      (def receive (make-compiler-progress-reader))
      (def jobs (make-hash-table))
      (def drain
        (make-thread
          (lambda ()
            (parameterize ((current-execution-progress progress))
              (let loop ((line (read-line reader #\newline #t)) (reported? #f))
                (unless (eof-object? line)
                  (let (first-compile? (and (not reported?) (string-prefix? "... compile " line)))
                    (when first-compile?
                      (parameterize ((current-output-port diagnostic))
                        (displayln "LAB-DEPLOYMENT-FIRST-COMPILE " phase " seconds="
                                   (- (real-time) started))
                        (force-output)))
                    (when (and (eq? phase 'cold-a)
                               (string-prefix? "... compile " line))
                      (observe-context line)
                      (parameterize ((current-output-port diagnostic))
                        (display (string-append "LAB-DEPLOYMENT-COMPILE-TARGET "
                                   (symbol->string phase) " seconds="
                                   (number->string (- (real-time) started)) " " line))
                        (force-output)))
                    (when (string-prefix? "... execute compile job " line)
                      (let (job (with-catch (lambda (_) #f)
                                   (lambda ()
                                     (call-with-input-string
                                       (substring line (string-length "... execute compile job "))
                                       read))))
                        (when (and (pair? job) (eq? (car job) 'compile-file)
                                   (pair? (cdr job)))
                          (let (source (cadr job))
                            (when (or (string? source) (symbol? source))
                              (let (file (if (symbol? source) (symbol->string source) source))
                                (hash-put! jobs file (time->seconds (current-time)))
                                ;; Keep start evidence even if the process
                                ;; deadline interrupts compiler unwinding.
                                (when (eq? phase 'cold-a)
                                  (parameterize ((current-output-port diagnostic))
                                    (displayln "LAB-DEPLOYMENT-COMPILE-START " phase " "
                                               (path-strip-directory file) " seconds="
                                               (- (real-time) started))
                                    (force-output)))))))))
                    (receive line)
                    (display line output)
                    (loop (read-line reader #\newline #t) (or reported? first-compile?)))))))))
      (thread-start! drain)
      (dynamic-wind void
        (lambda () (parameterize ((current-output-port writer)) (action)))
        (lambda ()
          (close-output-port writer)
          (dynamic-wind void (lambda () (thread-join! drain))
            (lambda () (close-input-port reader)))
          (when (memq phase '(cold-a cold-b))
            (hash-for-each
              (lambda (source begin)
                (def path (string-append (path-strip-extension source) ".o1"))
                (when (string-prefix? libdir source)
                  (let (finished (and (file-exists? path)
                                    (time->seconds (file-info-last-modification-time (file-info path)))))
                    (parameterize ((current-output-port diagnostic))
                      (displayln "LAB-DEPLOYMENT-COMPILE-JOB " phase " "
                                 (path-strip-directory source) " elapsed="
                                 (and finished (>= finished begin) (- finished begin)))))))
              jobs)
            (force-output diagnostic)))))))

(def (interface-products directory (prefix ""))
  (list-sort string<?
    (foldl (lambda (name found)
             (let ((path (path-expand name directory)) (id (string-append prefix name)))
               (cond ((eq? (file-info-type (file-info path)) 'directory)
                      (append (interface-products path (string-append id "/")) found))
                     ((string-suffix? ".ssi" name) (cons (path-strip-extension id) found))
                     (else found))))
           '() (directory-files directory))))
(def (product-digests files)
  (map (lambda (path) (cons path (sha256 (call-with-input-file path read-all-as-u8vector)))) files))

(def opentofu-deployment-test
  (test-suite "OpenTofu service deployment"
    (test-case "first business read, selected native build and isolated cleanup"
      (check-equal?
        (compile-events
          (string-append
            "... compile ... execute compile job (compile-file example.scm)\nexample/target\n"
            "... compile example/other... execute compile job (compile-file other.scm)\n"
            "... execute compile job (... compile example/inside\ncompile-file inside.scm)\n"))
        '("example/inside" "example/other" "example/target"))
      ;; The native harness has finished importing the suite. Report that
      ;; boundary before beginning a separate source projection phase.
      (execution-progress! 'lab-deployment-suite 1)
      (def root (path-normalize (path-expand "../../../../.." (path-directory (this-source-file)))))
      (def consumer (path-expand "t/qualification/yuanxu-deployment-consumer" root))
      (def prerequisites (load-path))
      (def runtime-options (getenv "GAMBOPT"))
      (call-with-temporary-directory "lab-deployment-"
        (lambda (temporary)
          (def a (path-expand "a" temporary))
          (def b (path-expand "b" temporary))
          (def a-lib (path-expand "lib" a))
          (def b-lib (path-expand "lib" b))
          (for-each create-directory* (list a-lib b-lib))
          (def completed 0)
          (def compiler-contexts '())
          (def prelude-row #f)
          (def prelude-digest #f)
          (def last-context-check #f)
          (def context-change-reported? #f)
          (def diagnostics-port (current-output-port))
          (def (describe-context context)
            (and (module-context? context)
                 (list (object->serial-number context)
                       (expander-context-id context) (module-context-path context))))
          (def (report-context stage actual)
            (def path (car prelude-row))
            (parameterize ((current-output-port diagnostics-port))
              (write (list 'LAB-DEPLOYMENT-PRELUDE-CONTEXT stage last-context-check path
                           (list 'expected (describe-context (cdr prelude-row)))
                           (list 'actual (describe-context actual))
                           (list 'by-id (describe-context (hash-get __module-registry 'tao3k/yuanxu/prelude)))
                           (list 'by-import (describe-context (hash-get __module-registry ':tao3k/yuanxu/prelude)))
                           (list 'same-file-bytes
                                 (with-catch (lambda (_) 'unreadable)
                                   (lambda () (equal? prelude-digest (cdar (product-digests (list path)))))))))
              (newline) (force-output)))
          (def (observe-context stage)
            (when (and prelude-row (not context-change-reported?))
              (let (actual (hash-get __module-registry (car prelude-row)))
                (if (eq? (cdr prelude-row) actual)
                  (set! last-context-check stage)
                  (begin
                    (set! context-change-reported? #t)
                    (report-context stage actual))))))
          (def (check-compiler-contexts!)
            (for-each
              (lambda (row)
                (unless (eq? (cdr row) (hash-get __module-registry (car row)))
                  (displayln "LAB-DEPLOYMENT-COMPILER-CONTEXT-CHANGED " (car row))
                  (force-output))
                (check-equal? (eq? (cdr row) (hash-get __module-registry (car row))) #t))
              compiler-contexts))
          (def (from-source-plan state operation phase)
            ;; The same init-owned plan can address independent output roots.
            ;; Start output-first as the subprocess does. The native entry still
            ;; checks source authority before and after every artifact effect.
            (check-compiler-contexts!)
            (def libdir (path-expand "lib" state))
            (def previous (load-path))
            (def diagnostics (current-output-port))
            (def started (real-time))
            (def (observe-phase stage)
              (when (eq? phase 'cold-a) (observe-context stage)))
            (def (observe-make action)
              (observe-phase 'before-make)
              (parameterize ((current-output-port diagnostics))
                (displayln "LAB-DEPLOYMENT-MAKE-START " phase " seconds=" (- (real-time) started))
                (force-output))
              (let (make-started (real-time))
                (begin0 (action)
                  (observe-phase 'after-make)
                  (parameterize ((current-output-port diagnostics))
                    (displayln "LAB-DEPLOYMENT-MAKE-RETURN " phase " seconds=" (- (real-time) make-started))
                    (force-output)))))
            (observe-phase 'before-build)
            (displayln "LAB-DEPLOYMENT-ACTION-START " phase)
            (force-output)
            (def output
              (measure-phase phase
                (lambda ()
                  (call-with-execution-watchdog
                    (and (not (macos-qualification-timing?)) 60000)
                    (and (not (macos-qualification-timing?)) 120000)
                    (lambda ()
                      (call-with-compiler-output phase libdir
                        (lambda ()
                          (parameterize ((current-build-output-directory libdir)
                                         (current-directory consumer))
                            (dynamic-wind
                              (lambda () (set-load-path! (cons libdir prerequisites)))
                              (lambda () (deployment-build-main operation observe-make))
                              (lambda () (set-load-path! previous)))))
                        observe-phase))))))
            (observe-phase 'after-build)
            (check-compiler-contexts!)
            (display output) (force-output)
            (set! completed (1+ completed))
            (execution-progress! 'lab-deployment-actions completed)
            output)
          ;; Source projection must not first warm business scopes. All first
          ;; .get/lazy/identity assertions execute in the independent B runtime.
          (displayln "LAB-DEPLOYMENT-SPEC-START")
          (force-output)
          (def spec
            (measure-phase 'specification
              (lambda ()
                ;; Keep partial stage accounting when the real specification
                ;; action fails. The original exception still fails the Case.
                (def failed? #f)
                (def cause #f)
                (defvalues (specification times)
                  (call-with-module-source-operation-measurement
                    (lambda ()
                      (with-catch
                        (lambda (failure) (set! failed? #t) (set! cause failure) #f)
                        (lambda ()
                          (call-with-output-string
                            (lambda (out)
                              (parameterize ((current-output-port out) (current-directory consumer)
                                             (current-build-output-directory a-lib))
                                (deployment-build-main "spec")))))))
                    accounting?: 'stages))
                (report-specification-work times)
                (when failed? (raise cause))
                (check-equal? (hash-ref times '(calls scope-factory) 0) 0)
                (check-equal? (hash-ref times '(calls candidate-read) 0) 4)
                specification)))
          ;; Capture the exact native prerequisites of the source plan before
          ;; either output exists. A/B may resolve new products; they may not
          ;; replace the compiler contexts already bound to this plan.
          (hash-for-each
            (lambda (_ context)
              (when (module-context? context)
                (let (path (module-context-path context))
                  (when (and (string? path) (eq? context (hash-get __module-registry path)))
                    (check-equal? (string-prefix? temporary path) #f)
                    (set! compiler-contexts (cons (cons path context) compiler-contexts))))))
            (yuanxu-bootstrap-contexts))
          (check-equal? (pair? compiler-contexts) #t)
          (when (equal? (getenv "LAB_TRACE_PRELUDE_CONTEXT" #f) "1")
            (set! prelude-row
              (let loop ((rows compiler-contexts))
                (and (pair? rows)
                     (if (string-suffix? "/tao3k/yuanxu/prelude.ssi" (caar rows))
                       (car rows)
                       (loop (cdr rows))))))
            (if prelude-row
              (begin
                (set! prelude-digest (cdar (product-digests (list (car prelude-row)))))
                (report-context 'after-projection (hash-get __module-registry (car prelude-row))))
              (begin (displayln "LAB-DEPLOYMENT-PRELUDE-CONTEXT no-captured-ssi") (force-output))))
          (execution-progress! 'lab-deployment-spec 1)
          (def targets (list-sort string<? (map (lambda (row) (if (pair? row) (cadr row) row)) (call-with-input-string spec read))))
          (check-equal? (and (member "tao3k/agentic-ai-lab/modules/funflow/store-flow" targets) #t) #t)
          (for-each (lambda (target) (check-equal? (member target targets) #f))
                    '("tao3k/agentic-ai-lab/modules/funflow/store"
                      "tao3k/agentic-ai-lab/modules/funflow/control-plane/run-config"
                      "tao3k/agentic-ai-lab/modules/funflow/control-plane/agent-harness"))
          (def selected-owners '(tao3k/agentic-ai-lab/modules/nix/interface
                                 tao3k/yuanxu/modules/json-schema/interface
                                 tao3k/agentic-ai-lab/modules/funflow/interface
                                 tao3k/agentic-ai-lab/modules/services/opentofu/interface))
          (def owner-prefixes '("tao3k/agentic-ai-lab/modules/nix/" "tao3k/agentic-ai-lab/modules/services/opentofu/"
                                "tao3k/yuanxu/modules/json-schema/" "tao3k/agentic-ai-lab/modules/funflow/"))
          (def (selected-target? target) (ormap (cut string-prefix? <> target) owner-prefixes))
          (def selected-tests (.get yuanxu-deployment-consumer.init.exports tests))
          (def test-files (measure-phase 'test-discovery
                            (lambda () (.get (.call selected-tests .select) spec))))
          (def qualification-tests (.get selected-tests qualification))
          (def runtime-tests (measure-phase 'qualification-discovery (lambda () (.get qualification-tests spec))))
          (check-equal? runtime-tests
            (list (path-expand "t/yanxu/Lab/services/opentofu/runtime-test.ss" consumer)))
          (check-equal? (.get qualification-tests selected-graph module-order) selected-owners)
          (def opentofu-tests
            (list (path-expand "modules/services/opentofu/tests/module-test.ss" root)))
          (def acceptance-files
            ;; Check the full discovery below. Core owns execution of its
            ;; JsonSchema and Funflow unit tests through its own test entry.
            (.call selected-tests .for-files (append runtime-tests opentofu-tests)))
          (def module-current! (.get selected-tests admit-current))
          (def qualification-current! (.get qualification-tests admit-current))
          (def files-current! (.get acceptance-files admit-current))
          ;; One source object retains ALL discovery guards. The harness checks
          ;; it independently before/after execution; only pure reads within
          ;; each boundary share the existing observation window.
          (def acceptance-tests
            (.cc acceptance-files 'admit-current
              (lambda ()
                (measure-phase 'test-source-current
                  (lambda ()
                    (call-with-module-source-read-cache
                      (lambda () (module-current!) (qualification-current!) (files-current!))))))))
          (check-equal? (.get acceptance-tests selected-graph module-order) selected-owners)
          (check-equal? (.get selected-tests selected-graph module-order) selected-owners)
          (check-equal? (list-sort string<? test-files)
            (list-sort string<? (map (cut path-expand <> root)
              '("core/modules/json-schema/tests/atomic-test.ss"
                "modules/funflow/tests/atomic-test.ss"
                "modules/services/opentofu/tests/module-test.ss"))))
          ;; Dependency edges, not matching tags, bring these owners into Make.
          (for-each (lambda (prefix)
                      (check-equal? (and (member (string-append prefix "interface") targets) #t) #t))
                    owner-prefixes)
          (check-equal? (and (member "yuanxu-deployment-consumer/main" targets) #t) #t)
          (check-equal? (and (member "yuanxu-deployment-consumer/init" targets) #t) #t)
          (for-each (lambda (target) (check-equal? (and (member target targets) #t) #t))
                    '("tao3k/agentic-ai-lab/modules/nix/contracts"
                      "tao3k/agentic-ai-lab/modules/services/opentofu/contracts"))
          ;; Package-kernel libraries may join through native
          ;; imports; unrelated managed Module roots may never enter this set.
          (check-equal? (filter (lambda (target)
                                (and (string-prefix? "tao3k/agentic-ai-lab/modules/" target)
                                     (not (selected-target? target)))) targets) '())
          (check-equal? (filter (lambda (target)
                                (and (string-prefix? "tao3k/yuanxu/" target)
                                     (not (selected-target? target)))) targets) '())
          (def identities (map string->symbol targets))
          (def (installed-products)
            (foldr append '() (map (lambda (directory) (artifact-files identities directory #f)) prerequisites)))
          (def installed-before (measure-phase 'prerequisite-hashes-before (lambda () (product-digests (installed-products)))))
          (def inputs
            (cons (path-expand "init.ss" root)
              (cons (path-expand "init.ss" consumer)
                (filter-map (lambda (target)
                              (cond
                               ((string-prefix? "tao3k/agentic-ai-lab/" target)
                                (path-expand (string-append (substring target (string-length "tao3k/agentic-ai-lab/") (string-length target)) ".ss") root))
                               ((string-prefix? "tao3k/yuanxu/" target)
                                (path-expand (string-append "core/" (substring target (string-length "tao3k/yuanxu/") (string-length target)) ".ss") root))
                               (else #f))) targets))))
          (def source-before
            (measure-phase 'source-inputs-before (lambda () (map module-source-read inputs))))
          (check-equal? (interface-products a-lib) '())
          (for-each (lambda (state)
                      (def library (path-expand "lib" state))
                      (check-equal? (interface-products library) '())
                      (check-equal? (compile-events (from-source-plan state "compile" (if (equal? state a) 'cold-a 'cold-b))) targets)
                      (check-equal? (interface-products library) targets)
                      (check-equal? (pair? (artifact-files identities library)) #t))
                    (list a b))
          (def b-products (measure-phase 'b-hashes-before (lambda () (product-digests (artifact-files identities b-lib)))))
          (def sentinel (path-expand "unrelated.ssi" a-lib))
          (call-with-output-file sentinel (lambda (port) (display "unrelated product" port)))
          (from-source-plan a "clean" 'clean-a)
          (check-equal? (interface-products a-lib) '("unrelated"))
          (check-equal? (artifact-files identities a-lib #f) '())
          (check-equal? (module-source-read sentinel) "unrelated product")
          (check-equal? (measure-phase 'b-hashes-after-clean (lambda () (product-digests (artifact-files identities b-lib)))) b-products)
          (check-equal? (compile-events (from-source-plan b "compile" 'hot-b)) '())
          (displayln "LAB-DEPLOYMENT-STAGE test-start at=" (real-time)) (force-output)
          (def child-ok-at #f)
          (def child-pid #f)
          (def child-pids #f)
          (def test-returned? #f)
          (def (sample-exit)
            (when child-pids
              ;; Run beside the existing output reader. Diagnostics never count
              ;; as progress and do not delay or substitute for the child's exit.
              (thread-start!
                (make-thread
                  (lambda ()
                    (thread-sleep! .15)
                    (unless test-returned?
                      (with-catch
                        (lambda (failure)
                          (displayln "LAB-DEPLOYMENT-EXIT-PROBE failed " failure))
                        (lambda ()
                          (def rows
                            (run-process
                              (list "/bin/ps" "-p" child-pids "-o" "pid=,ppid=,pgid=,stat=,comm=")
                              coprocess: read-all-as-string check-status: #f))
                          (displayln "LAB-DEPLOYMENT-EXIT-PROBE child,parent=" child-pids
                                     " at=" (real-time) " rows=" (object->string rows))
                          (force-output)
                          (when (and (not test-returned?)
                                     (string-contains rows (string-append child-pid " ")))
                            (run-process
                              (list "/usr/bin/sample" child-pid "1" "10" "-mayDie" "-file" "/dev/stdout")
                              stdout-redirection: #f check-status: #f))))
                      (force-output)))))))
          (def test-result
            ;; The selected Suite consumes B's production products through the
            ;; existing harness. Test discovery supplies the exact file list.
            (.call (.o (:: script TestingScript.) source: acceptance-tests
                     profile: (qualification-timing-profile (.get TestingScript. profile))
                     timeout: (and (not (macos-qualification-timing?)) 120)
                     idle-timeout: (and (not (macos-qualification-timing?)) 60)
                     command: (append '("gerbil") (.get script runtime-options)
                                      '("test" "-D" "lab-deployment-test-import-timing")
                                      (.get script source spec))
                     progress: (lambda ()
                                 (make-test-progress-reader
                                   (lambda (line)
                                     (cond
                                      ((string-prefix? "LAB-DEPLOYMENT-PID " line)
                                       (let (pids (call-with-input-string
                                                    (substring line (string-length "LAB-DEPLOYMENT-PID ")
                                                               (string-length line)) read-all))
                                         (when (and (= (length pids) 2)
                                                    (andmap (lambda (pid) (and (fixnum? pid) (positive? pid))) pids))
                                           (set! child-pid (number->string (car pids)))
                                           (set! child-pids (string-join (map number->string pids) ","))
                                           (display line)
                                           (force-output))))
                                      ((or (string=? line "OK\n") (string=? line "OK"))
                                       (set! child-ok-at (real-time))
                                       (displayln "LAB-DEPLOYMENT-STAGE child-ok at=" child-ok-at)
                                       (force-output)
                                       (sample-exit))
                                      ((or (string-prefix? "HARNESS " line)
                                           (string-prefix? "MODULE " line)
                                           (string-prefix? "LAB-DEPLOYMENT-IMPORT " line)
                                           (string-prefix? "LAB-DEPLOYMENT-USE " line)
                                           (string-prefix? "LAB-DEPLOYMENT-GET " line))
                                       ;; Keep real child boundaries visible even if .run is interrupted.
                                       (display (string-append "LAB-DEPLOYMENT-CHILD at="
                                                  (number->string (real-time)) " " line))
                                       (force-output))))))
                     environment: (.o GERBIL_PATH: b GAMBOPT: runtime-options
                       GERBIL_LOADPATH: (string-join (cons b-lib prerequisites) ":"))) .run))
          (set! test-returned? #t)
          (check-equal? (.get test-result status) 0)
          (displayln "LAB-DEPLOYMENT-STAGE test-return at=" (real-time)) (force-output)
          ;; Ops measures spawn through process status. Its fixture release
          ;; checks source currentness after the process has already exited.
          (when child-ok-at
            (displayln "LAB-DEPLOYMENT-PROCESS wall=" (.get test-result seconds)
                       " ok-to-exit-upper-bound=" (- (real-time) child-ok-at))
            (force-output))
          (check-equal? (compile-events (.get test-result output)) '())
          (display (.get test-result output))
          (execution-progress! 'lab-deployment-selected-tests 1)
          (for-each (lambda (marker)
                      (check-equal? (and (string-contains (.get test-result output) marker) #t) #t))
                    '("schema=map-string" "LAB-DEPLOYMENT-PRODUCT-USE-OK"))
          (check-equal? (product-digests (installed-products)) installed-before)
          (displayln "LAB-DEPLOYMENT-STAGE prerequisite-hashes at=" (real-time)) (force-output)
          (check-equal? (map module-source-read inputs) source-before)
          (displayln "LAB-DEPLOYMENT-DOWNSTREAM-OK targets=" (length targets)
                     " profile=deployment roots=1 owners=4 discovered-tests=3 lab-tests=1 runtime-qualification=1 cold=A/B hot=0 clean-isolation=ok"))))))
