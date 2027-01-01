;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Fail a test process group after 30 seconds without genuine command output.
;;; Pure Gerbil Scheme replacement for legacy `packages/python-runtime/tools/watch.py`.
;;; Compiles cleanly to standalone AOT `.gerbil/bin/progress-watch` and runs
;;; directly under `gxi` with zero C FFI and zero Python dependency.

(import (only-in :std/os/error os-error? OSError-errno ESRCH)
        (only-in :std/os/signal kill SIGKILL SIGTERM)
        (only-in :std/os/signal-handler add-signal-handler! remove-signal-handler!))

(export +idle-seconds+
        monotonic-seconds-now
        report-failure
        capture-failed-process
        watch-loop
        run-watched-command
        main)

;; Shared CI runners can spend seconds in native startup or image unloading.
;; The watchdog still requires real output and rejects an actual stalled worker.
(def +idle-seconds+ 30)

(def (monotonic-seconds-now) => :flonum
  (/ (exact->inexact (current-jiffy))
     (exact->inexact (jiffies-per-second))))

(def (exit-code<-wait-status (st : :fixnum)) => :fixnum
  (let ((sig (bitwise-and st 127)))
    (if (= sig 0)
      (arithmetic-shift st -8)
      (+ 128 sig))))

(def (report-failure (message : :string) (err-port : :port := (current-error-port)))
  ;; Keep watchdog diagnostics on stderr, separate from child test output.
  (display "FAIL: " err-port)
  (display message err-port)
  (newline err-port)
  (force-output err-port))

(def (detect-uname-s) => :string
  (with-catch
    (lambda (_err) "unknown")
    (lambda ()
      (let* ((p (open-process (list path: "uname" arguments: '("-s")
                                    stdin-redirection: #f stdout-redirection: #t
                                    stderr-redirection: #f)))
             (line (read-line p)))
        (process-status p)
        (close-port p)
        (if (string? line) line "unknown")))))

(def (run-bounded-sample (pid : :fixnum) (timeout-seconds : :fixnum)) => :string
  ;; Bounded Darwin stack capture using coreutils `timeout`.
  (let* ((p (open-process
              (list path: "timeout"
                    arguments: (list "--signal=TERM" "--kill-after=1s"
                                     (string-append (number->string timeout-seconds) "s")
                                     "/usr/bin/sample" (number->string pid) "1" "10")
                    stdin-redirection: #f
                    stdout-redirection: #t
                    stderr-redirection: #t)))
         (out (open-output-string)))
    (let loop ()
      (let ((line (read-line p #\newline #t)))
        (unless (eof-object? line)
          (display line out)
          (loop))))
    (let ((code (exit-code<-wait-status (process-status p))))
      (close-port p)
      (when (= code 124)
        (error "sample command timed out" timeout-seconds))
      (get-output-string out))))

(def (capture-failed-process (pid : :fixnum)
                             platform: (platform #f)
                             diagnostics-dir: (diagnostics-dir #f)
                             sample-runner: (sample-runner #f))
  ;; Collect a bounded Darwin stack after admission has already failed.
  (let ((plat (or platform (detect-uname-s)))
        (dir (or diagnostics-dir
                 (getenv "AGENTIC_AI_LAB_TEST_STALL_DIAGNOSTICS" #f))))
    (when (and (string=? plat "Darwin")
               (string? dir)
               (> (string-length dir) 0))
      (with-catch
        (lambda (_err) (void))
        (lambda ()
          (create-directory* dir)
          (let ((out-path (path-expand (string-append "stall-" (number->string pid) ".txt") dir))
                (runner (or sample-runner run-bounded-sample)))
            (call-with-output-file out-path
              (lambda (port)
                (with-catch
                  (lambda (err)
                    (display "Stack capture failed: " port)
                    (display (error-message err) port)
                    (newline port))
                  (lambda ()
                    (display (runner pid 10) port)))))))))))

(def (kill-process-group! (pid : :fixnum))
  ;; `timeout` owns a dedicated process group (pgid == pid); `-pid` reaps all descendants.
  (with-catch
    (lambda (err)
      (unless (and (os-error? err) (= (OSError-errno err) ESRCH))
        (raise err)))
    (lambda ()
      (kill (- pid) SIGKILL))))

(def (watch-loop (pid : :fixnum)
                 read-chunk!
                 poll-exit
                 kill-group!
                 wait-exit
                 capture-diag!
                 clock
                 (idle-seconds : :real := +idle-seconds+)
                 (err-port : :port := (current-error-port))
                 (out-port : :port := (current-output-port))) => :fixnum
  (let loop ((deadline (+ (clock) idle-seconds)))
    (let* ((remaining (max 0.0 (- deadline (clock))))
           (ev (read-chunk! remaining)))
      (cond
        ((eq? ev 'timeout)
         (let ((now (clock)))
           ;; Spurious/interrupted wakeups must retry only the ORIGINAL
           ;; deadline's remaining time; an empty wakeup is neither progress
           ;; nor proof of expiry.
           (if (< now deadline)
             (loop deadline)
             (let ((silent (+ (- now deadline) idle-seconds))
                   (child-exit (poll-exit)))
               (report-failure
                 (string-append (number->string idle-seconds) " seconds without test progress")
                 err-port)
               ;; Separate a live/hung worker from an exited worker whose
               ;; output pipe remains open. This never overrides failure.
               (display "WATCHDOG-STATE pid=" err-port)
               (display pid err-port)
               (display " child-exit=" err-port)
               (display (if child-exit child-exit "None") err-port)
               (display " silent-seconds=" err-port)
               (display silent err-port)
               (newline err-port)
               (force-output err-port)
               ;; Failure-only work, never extra time to earn a pass.
               (capture-diag! pid)
               (unless (poll-exit)
                 (kill-group! pid))
               (wait-exit)
               124))))
        ((eq? ev 'eof)
         (wait-exit))
        ((u8vector? ev)
         (let ((n (u8vector-length ev)))
           (when (> n 0)
             (write-subu8vector ev 0 n out-port)
             (force-output out-port)))
         (loop (+ (clock) idle-seconds)))
        ((and (pair? ev) (u8vector? (car ev)) (fixnum? (cdr ev)))
         (let ((buf (car ev))
               (n (cdr ev)))
           (when (> n 0)
             (write-subu8vector buf 0 n out-port)
             (force-output out-port)))
         (loop (+ (clock) idle-seconds)))
        (else
         (error "unexpected watch event" ev))))))

(def (run-watched-command (argv : :list) idle-seconds: (idle-seconds +idle-seconds+)) => :fixnum
  (when (null? argv)
    (error "usage: progress-watch <command> [args...]"))
  ;; Launch through `timeout 86400s` (without `--foreground`) so the child runs
  ;; in its own dedicated process group (`pgid == pid`). Killing `-pid` then
  ;; reaps the entire worker process tree cleanly on both Darwin and Linux.
  (let* ((proc (open-process
                 (list path: "timeout"
                       arguments: (cons "86400s" argv)
                       stdin-redirection: #f
                       stdout-redirection: #t
                       stderr-redirection: #t)))
         (pid (process-pid proc))
         (buf (make-u8vector 65536))
         (reaped-status #f)
         (cancelled-tag (gensym 'watch-cancelled))
         (owner (current-thread)))
    (def (poll-exit)
      (or reaped-status
          (let ((st (process-status proc 0 'running)))
            (if (eq? st 'running)
              #f
              (begin
                (set! reaped-status (exit-code<-wait-status st))
                reaped-status)))))
    (def (wait-exit)
      (or reaped-status
          (let ((code (exit-code<-wait-status (process-status proc))))
            (set! reaped-status code)
            code)))
    (def (read-chunk! remaining)
      (let ((timed-out? #f))
        (input-port-timeout-set! proc remaining (lambda () (set! timed-out? #t) #f))
        (let ((got (read-subu8vector buf 0 65536 proc 1)))
          (cond
            ((> got 0) (cons buf got))
            (timed-out? 'timeout)
            (else 'eof)))))
    (def (cleanup!)
      (unless (poll-exit)
        (kill-process-group! pid)
        (wait-exit))
      (close-port proc))
    (def (on-sigterm)
      ;; Outer native `timeout` cancels this process with TERM. Kill the child
      ;; process group immediately and interrupt the owner thread so cleanup
      ;; finishes and exits 128 + SIGTERM.
      (kill-process-group! pid)
      (with-catch
        (lambda (_err) (void))
        (lambda ()
          (thread-interrupt! owner (lambda () (raise cancelled-tag))))))
    (dynamic-wind
      (lambda () (add-signal-handler! SIGTERM on-sigterm))
      (lambda ()
        (with-catch
          (lambda (err)
            (if (eq? err cancelled-tag)
              (+ 128 SIGTERM)
              (raise err)))
          (lambda ()
            (watch-loop pid read-chunk! poll-exit kill-process-group! wait-exit
                        capture-failed-process monotonic-seconds-now
                        idle-seconds (current-error-port) (current-output-port)))))
      (lambda ()
        (remove-signal-handler! SIGTERM)
        (cleanup!)))))

(def (main . args)
  (let ((code (run-watched-command args)))
    (exit code)))
