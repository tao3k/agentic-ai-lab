;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Pure Gerbil Scheme unit tests for `packages/automation/progress-watch.ss`:
;;; verifies all 6 watchdog admission invariants (late success cannot override
;;; idle failure, process-group kill, interrupted wait retry, bounded Darwin
;;; stack capture, normal EOF exit preservation, and real outer SIGTERM
;;; reaping the entire worker process group).

(import :std/test
        (only-in :std/misc/ports read-all-as-string)
        (only-in :std/misc/process run-process/batch)
        (only-in :std/os/error os-error? OSError-errno ESRCH)
        (only-in :std/os/signal kill SIGTERM SIGKILL)
        (only-in :std/source this-source-file)
        (only-in :std/string/misc string-contains string-trim)
        (only-in "../../../packages/automation/progress-watch.ss"
                 +idle-seconds+
                 capture-failed-process
                 watch-loop))

(export progress-watch-test)

(def +repo-root+
  (path-normalize (path-expand "../../.." (path-directory (this-source-file)))))

(def (make-scripted-clock times)
  (let ((rest times))
    (lambda ()
      (if (pair? rest)
        (let ((v (car rest)))
          (set! rest (cdr rest))
          v)
        (error "scripted clock exhausted")))))

(def (pid-alive? (pid : :fixnum)) => :boolean
  (with-catch
    (lambda (err)
      (if (and (os-error? err) (= (OSError-errno err) ESRCH))
        #f
        #t))
    (lambda ()
      (kill pid 0)
      #t)))

(def (exit-code<-status (st : :fixnum)) => :fixnum
  (let ((sig (bitwise-and st 127)))
    (if (= sig 0)
      (arithmetic-shift st -8)
      (+ 128 sig))))

(def progress-watch-test
  (test-suite "Pure Scheme process-group progress watchdog (`packages/automation/progress-watch.ss`)"
    (test-case "late child success cannot override an expired idle deadline"
      (def err-port (open-output-string))
      (def out-port (open-output-string))
      (def diag-called #f)
      (def observed-timeout #f)
      (def clock (make-scripted-clock (list 100.0 100.0 (+ 100.0 +idle-seconds+))))
      (def code
        (watch-loop
          42
          (lambda (remaining)
            (set! observed-timeout remaining)
            'timeout)
          (lambda () 0)
          (lambda (_pid) (error "already-exited child should not need killpg"))
          (lambda () 0)
          (lambda (pid)
            (set! diag-called pid)
            (check-equal?
              (if (string-contains (get-output-string err-port)
                                   (string-append "FAIL: " (number->string +idle-seconds+) " seconds"))
                #t #f)
              #t))
          clock
          +idle-seconds+
          err-port
          out-port))
      (check-equal? code 124)
      (check-equal? diag-called 42)
      (check-equal? observed-timeout (exact->inexact +idle-seconds+)))

    (test-case "failed live process group is still terminated with SIGKILL"
      (def err-port (open-output-string))
      (def out-port (open-output-string))
      (def killed-pids '())
      (def polls (list #f #f 0))
      (def clock (make-scripted-clock (list 100.0 100.0 (+ 100.0 +idle-seconds+))))
      (def code
        (watch-loop
          42
          (lambda (_remaining) 'timeout)
          (lambda ()
            (let ((v (car polls)))
              (set! polls (cdr polls))
              v))
          (lambda (pid) (set! killed-pids (cons pid killed-pids)))
          (lambda () 0)
          (lambda (_pid) (void))
          clock
          +idle-seconds+
          err-port
          out-port))
      (check-equal? code 124)
      (check-equal? killed-pids '(42)))

    (test-case "interrupted wait wakeup does not expire an unelapsed deadline"
      (def err-port (open-output-string))
      (def out-port (open-output-string))
      (def timeouts '())
      (def events (list 'timeout 'eof))
      (def diag-calls 0)
      (def clock (make-scripted-clock (list 100.0 100.0 100.1 100.1)))
      (def code
        (watch-loop
          42
          (lambda (remaining)
            (set! timeouts (append timeouts (list remaining)))
            (let ((ev (car events)))
              (set! events (cdr events))
              ev))
          (lambda () 0)
          (lambda (_pid) (error "should not kill on early EOF"))
          (lambda () 0)
          (lambda (_pid) (set! diag-calls (+ diag-calls 1)))
          clock
          +idle-seconds+
          err-port
          out-port))
      (check-equal? code 0)
      (check-equal? diag-calls 0)
      (check-equal? (length timeouts) 2)
      (check-equal? (< (abs (- (car timeouts) +idle-seconds+)) 0.001) #t)
      (check-equal? (< (abs (- (cadr timeouts) (- +idle-seconds+ 0.1))) 0.001) #t))

    (test-case "bounded Darwin sample failure is retained in stall diagnostics"
      (def tmp-dir (path-expand
                     (string-append "agentic-watch-diag-test-"
                                    (number->string (random-integer 1000000000)))
                     (or (getenv "TMPDIR" #f) "/tmp")))
      (try
        (def seen-timeout #f)
        (capture-failed-process
          42
          platform: "Darwin"
          diagnostics-dir: tmp-dir
          sample-runner: (lambda (_pid timeout-sec)
                           (set! seen-timeout timeout-sec)
                           (error "sample command timed out")))
        (check-equal? seen-timeout 10)
        (def content (call-with-input-file (path-expand "stall-42.txt" tmp-dir) read-all-as-string))
        (check-equal? (if (string-contains content "Stack capture failed") #t #f) #t)
        (finally
          (run-process/batch (list "rm" "-rf" tmp-dir)))))

    (test-case "normal EOF preserves child exit status without sampling"
      (for-each
        (lambda (expected-status)
          (def err-port (open-output-string))
          (def out-port (open-output-string))
          (def diag-calls 0)
          (def clock (make-scripted-clock (list 100.0 100.0)))
          (def code
            (watch-loop
              42
              (lambda (_remaining) 'eof)
              (lambda () expected-status)
              (lambda (_pid) (error "should not kill on EOF"))
              (lambda () expected-status)
              (lambda (_pid) (set! diag-calls (+ diag-calls 1)))
              clock
              +idle-seconds+
              err-port
              out-port))
          (check-equal? code expected-status)
          (check-equal? diag-calls 0))
        '(0 7)))

    (test-case "outer SIGTERM cancellation reaps the real worker process group"
      (def aot-bin (path-expand ".gerbil/bin/progress-watch" +repo-root+))
      (def script-path (path-expand "packages/automation/progress-watch.ss" +repo-root+))
      (def use-aot? (file-exists? aot-bin))
      (def proc
        (open-process
          (list path: (if use-aot? aot-bin "gxi")
                arguments: (append
                             (if use-aot? '() (list script-path))
                             (list "/bin/sh" "-c" "echo $$; sleep 60"))
                stdin-redirection: #f
                stdout-redirection: #t
                stderr-redirection: #t)))
      (def worker-pid #f)
      (try
        (let ((line (read-line proc)))
          (set! worker-pid (string->number (string-trim line)))
          (check-equal? (and (fixnum? worker-pid) (> worker-pid 0)) #t)
          (kill (process-pid proc) SIGTERM)
          (let ((code (exit-code<-status (process-status proc))))
            (check-equal? code (+ 128 SIGTERM)))
          ;; Allow brief OS reap window then assert the worker process is gone.
          (let loop ((attempts 0))
            (when (and (< attempts 20) (pid-alive? worker-pid))
              (thread-sleep! 0.05)
              (loop (+ attempts 1))))
          (check-equal? (pid-alive? worker-pid) #f)
          (set! worker-pid #f))
        (finally
          (when (and (fixnum? worker-pid) (pid-alive? worker-pid))
            (with-catch (lambda (_e) (void)) (lambda () (kill worker-pid SIGKILL))))
          (close-port proc))))))
