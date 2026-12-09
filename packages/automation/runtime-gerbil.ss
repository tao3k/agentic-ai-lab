;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Run a Gerbil command with the package-local load path in pure Gerbil Scheme.

(import (only-in :std/misc/ports read-all-as-string)
        (only-in :std/misc/process run-process)
        (only-in :std/source this-source-file)
        (only-in :std/string/misc string-trim string-prefix?))

(export compute-loadpath
        main)

(def +repo-root+
  (path-normalize (path-expand "../.." (path-directory (this-source-file)))))

(def (strip-slash (p : :string)) => :string
  (let ((n (string-length p)))
    (if (and (> n 1) (char=? (string-ref p (- n 1)) #\/))
      (substring p 0 (- n 1))
      p)))

(def (compute-loadpath (repo-root : :string) (source-first? : :boolean) existing-loadpath) => :string
  (let* ((clean-root (strip-slash repo-root))
         (source-root (strip-slash (path-directory clean-root)))
         (build-lib (strip-slash (path-expand ".gerbil/lib" clean-root)))
         (base (if source-first?
                 (list source-root build-lib)
                 (list build-lib source-root)))
         (parts (if (and (string? existing-loadpath) (not (string-empty? existing-loadpath)))
                  (append base (list existing-loadpath))
                  base)))
    (string-join parts ":")))

(def (dir-exists? (p : :string)) => :boolean
  (and (not (string-empty? p))
       (file-exists? p)
       (eq? (file-info-type (file-info p)) 'directory)))

(def (darwin-sdk-overrides) => :list
  (let* ((dev-dir (or (getenv "DEVELOPER_DIR" #f) ""))
         (sdkroot (or (getenv "SDKROOT" #f) ""))
         (refresh-dev? (or (string-empty? dev-dir)
                           (string-prefix? "/nix/store/" dev-dir)
                           (not (dir-exists? dev-dir))))
         (final-dev (if refresh-dev?
                      (string-trim
                        (run-process '("env" "-u" "DEVELOPER_DIR" "-u" "SDKROOT"
                                       "/usr/bin/xcode-select" "--print-path")
                                     coprocess: read-all-as-string))
                      dev-dir))
         (final-sdk (if (or refresh-dev?
                            (string-empty? sdkroot)
                            (string-prefix? "/nix/store/" sdkroot)
                            (not (dir-exists? sdkroot)))
                      (string-trim
                        (run-process (list "env" "-u" "SDKROOT"
                                           (string-append "DEVELOPER_DIR=" final-dev)
                                           "/usr/bin/xcrun" "--sdk" "macosx" "--show-sdk-path")
                                     coprocess: read-all-as-string))
                      sdkroot)))
    (list (string-append "DEVELOPER_DIR=" final-dev)
          (string-append "SDKROOT=" final-sdk))))

(def (exit-code<-status (st : :fixnum)) => :fixnum
  (if (= (bitwise-and st 127) 0)
    (arithmetic-shift st -8)
    (+ 128 (bitwise-and st 127))))

(def (main . args)
  (let* ((source-first? (and (pair? args) (string=? (car args) "--source-first")))
         (cmd (if source-first? (cdr args) args)))
    (when (null? cmd)
      (error "usage: runtime-gerbil.ss [--source-first] <command ...>"))
    (let* ((system (string-trim (run-process '("uname" "-s") coprocess: read-all-as-string)))
           (darwin? (string=? system "Darwin")))
      (unless (or darwin? (string=? system "Linux"))
        (error "unsupported Gerbil host system" system))
      (let* ((lp (compute-loadpath +repo-root+ source-first? (getenv "GERBIL_LOADPATH" #f)))
             (overrides (cons (string-append "GERBIL_LOADPATH=" lp)
                              (if darwin? (darwin-sdk-overrides) '())))
             (full-cmd (append '("gxpkg" "env" "env") overrides cmd))
             (proc (open-process
                     (list path: (car full-cmd)
                           arguments: (cdr full-cmd)
                           stdin-redirection: #f
                           stdout-redirection: #f
                           stderr-redirection: #f)))
             (st (process-status proc)))
        (close-port proc)
        (exit (exit-code<-status st))))))
