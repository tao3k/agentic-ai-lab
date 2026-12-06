;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Materialize the compiler-owned semantic AOT closure in pure Gerbil Scheme;
;;; never inspect Scheme IR. Replaces legacy `build-semantic.py` with native
;;; `:std/crypto/digest` SHA-256 and native Scheme ABI 1 datum output.

(import (only-in :std/crypto/digest sha256)
        (only-in :std/list/list filter take)
        (only-in :std/misc/ports read-all-as-string read-all-as-u8vector)
        (only-in :std/misc/process run-process run-process/batch)
        (only-in :std/source this-source-file)
        (only-in :std/string/misc string-join string-prefix? string-split string-trim))

(export split-shell-tokens
        read-ldd-flags
        runtime-link-flags
        parse-linker-define
        build-semantic-manifest-datum
        format-semantic-manifest
        main)

(def +repo-root+
  (path-normalize (path-expand "../../.." (path-directory (this-source-file)))))

(def +hex-chars+ "0123456789abcdef")

(def (sha256-hex-u8vector (bytes : :u8vector)) => :string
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
  (sha256-hex-u8vector (call-with-input-file path read-all-as-u8vector)))

(def (concat-u8vectors (vecs : :list)) => :u8vector
  (let* ((total (foldl (lambda (v acc) (+ acc (u8vector-length v))) 0 vecs))
         (out (make-u8vector total)))
    (let loop ((rest vecs) (offset 0))
      (if (null? rest)
        out
        (let* ((v (car rest))
               (n (u8vector-length v)))
          (subu8vector-move! v 0 n out offset)
          (loop (cdr rest) (+ offset n)))))))

(def (split-shell-tokens (s : :string)) => :list
  (let ((n (string-length s)))
    (let loop ((i 0) (cur #f) (quote-ch #f) (acc '()))
      (cond
        ((>= i n)
         (when quote-ch
           (error "unterminated quote in linker flags" s))
         (reverse (if cur (cons (get-output-string cur) acc) acc)))
        (else
         (let ((c (string-ref s i)))
           (cond
             ((and quote-ch (char=? quote-ch #\'))
              (if (char=? c #\')
                (loop (+ i 1) cur #f acc)
                (begin (write-char c cur) (loop (+ i 1) cur quote-ch acc))))
             ((and quote-ch (char=? quote-ch #\"))
              (cond
                ((char=? c #\")
                 (loop (+ i 1) cur #f acc))
                ((and (char=? c #\\) (< (+ i 1) n))
                 (write-char (string-ref s (+ i 1)) cur)
                 (loop (+ i 2) cur quote-ch acc))
                (else
                 (write-char c cur)
                 (loop (+ i 1) cur quote-ch acc))))
             ((char-whitespace? c)
              (if cur
                (loop (+ i 1) #f #f (cons (get-output-string cur) acc))
                (loop (+ i 1) #f #f acc)))
             ((or (char=? c #\') (char=? c #\"))
              (loop (+ i 1) (or cur (open-output-string)) c acc))
             ((and (char=? c #\\) (< (+ i 1) n))
              (let ((port (or cur (open-output-string))))
                (write-char (string-ref s (+ i 1)) port)
                (loop (+ i 2) port #f acc)))
             (else
              (let ((port (or cur (open-output-string))))
                (write-char c port)
                (loop (+ i 1) port #f acc))))))))))

(def (strip-outer-parens (s : :string)) => :string
  (let* ((trimmed (string-trim s))
         (n (string-length trimmed)))
    (if (and (>= n 2)
             (char=? (string-ref trimmed 0) #\()
             (char=? (string-ref trimmed (- n 1)) #\)))
      (substring trimmed 1 (- n 1))
      trimmed)))

(def (read-ldd-flags (home : :string)) => :list
  (let ((raw (call-with-input-file (path-expand "lib/libgerbil.ldd" home)
               read-all-as-string)))
    (split-shell-tokens (strip-outer-parens raw))))

(def (default-probe-openssl-libs) => :string
  (run-process '("pkg-config" "--libs-only-L" "openssl")
               coprocess: read-all-as-string))

(def (runtime-link-flags (home : :string) (system : :string)
                         probe-openssl: (probe-openssl default-probe-openssl-libs)) => :list
  (let ((flags (read-ldd-flags home)))
    (if (string=? system "Darwin")
      ;; A portable SDK can retain its producer's versioned Homebrew paths.
      ;; Host pkg-config supplies current OpenSSL search paths; keep the SDK's
      ;; complete dependency flags and fail closed if the host provider is unavailable.
      (let ((current (probe-openssl)))
        (append (split-shell-tokens current) flags))
      flags)))

(def (ident-char? (c : :char)) => :boolean
  (or (char-alphabetic? c) (char-numeric? c) (char=? c #\_)))

(def (split-lines (text : :string)) => :list
  (map (lambda (line)
         (let ((n (string-length line)))
           (if (and (> n 0) (char=? (string-ref line (- n 1)) #\return))
             (substring line 0 (- n 1))
             line)))
       (string-split text #\newline)))

(def (parse-linker-define (text : :string) (name : :string)) => :string
  (let ((prefix (string-append "#define " name " ")))
    (let loop ((lines (split-lines text)))
      (if (null? lines)
        (error "missing Gambit linker metadata" name)
        (let ((line (car lines)))
          (if (string-prefix? prefix line)
            (let ((val (substring line (string-length prefix) (string-length line))))
              (if (and (> (string-length val) 0)
                       (andmap ident-char? (string->list val)))
                val
                (loop (cdr lines))))
            (loop (cdr lines))))))))

(def (build-semantic-manifest-datum
       (modules : :list)
       (artifact-sha256 : :string)
       (source-sha256 : :string)
       (host-sha256 : :string)
       (header-sha256 : :string)
       (compiler-sha256 : :string))
  ;; ABI 1 inert Scheme datum with lexicographically sorted object keys.
  `(object
    ("artifactSha256" ,artifact-sha256)
    ("compilerSha256" ,compiler-sha256)
    ("headerSha256" ,header-sha256)
    ("hostSha256" ,host-sha256)
    ("modules" (list ,@(map (lambda (entry)
                              `(object ("module" ,(car entry))
                                       ("sha256" ,(cdr entry))))
                            modules)))
    ("schema" "agentic-ai-lab.semantic-aot-artifact")
    ("sourceSha256" ,source-sha256)
    ("version" 1)))

(def (format-semantic-manifest datum) => :string
  (call-with-output-string
    (lambda (port)
      (write datum port)
      (newline port))))

(def (run-build-cmd (argv : :list) capture?: (capture? #f))
  (let ((preview (take (cdr argv) (min 2 (length (cdr argv))))))
    (display "BUILD ")
    (display (car argv))
    (display " ")
    (write preview)
    (newline)
    (force-output))
  (if capture?
    (run-process argv directory: +repo-root+ coprocess: read-all-as-string)
    (begin
      (run-process/batch argv directory: +repo-root+)
      "")))

(def (which-program (name : :string))
  (let* ((path-env (or (getenv "PATH" #f) ""))
         (dirs (filter (lambda (d) (> (string-length d) 0))
                       (string-split path-env #\:))))
    (let loop ((rest dirs))
      (if (null? rest)
        #f
        (let ((cand (path-expand name (car rest))))
          (if (and (file-exists? cand)
                   (eq? (file-type cand) 'regular))
            cand
            (loop (cdr rest))))))))

(def (find-char-left (s : :string) (ch : :char))
  (let ((n (string-length s)))
    (let loop ((i 0))
      (cond
        ((>= i n) #f)
        ((char=? (string-ref s i) ch) i)
        (else (loop (+ i 1)))))))

(def (find-char-right (s : :string) (ch : :char))
  (let loop ((i (- (string-length s) 1)))
    (cond
      ((< i 0) #f)
      ((char=? (string-ref s i) ch) i)
      (else (loop (- i 1))))))

(def (with-suffix (path : :string) (new-ext : :string)) => :string
  (let* ((dir (path-directory path))
         (base (path-strip-directory path))
         (dot (find-char-right base #\.)))
    (path-expand
      (if (and dot (> dot 0))
        (string-append (substring base 0 dot) new-ext)
        (string-append base new-ext))
      dir)))

(def (copy-file-overwrite! (src : :string) (dst : :string))
  (when (file-exists? dst)
    (delete-file dst))
  (copy-file src dst))

(def (parse-output-arg (args : :list)) => :string
  (let loop ((rest args))
    (cond
      ((null? rest)
       (error "usage: build-semantic.ss --output <path>"))
      ((and (string=? (car rest) "--output") (pair? (cdr rest)))
       (cadr rest))
      (else (loop (cdr rest))))))

(def (detect-uname-s) => :string
  (string-trim (run-process '("uname" "-s") coprocess: read-all-as-string)))

(def (detect-platform-id) => :string
  (string-trim (run-process '("uname" "-srm") coprocess: read-all-as-string)))

(def (detect-darwin-deployment-target) => :string
  (let* ((ver (string-trim (run-process '("sw_vers" "-productVersion")
                                        coprocess: read-all-as-string)))
         (dot (find-char-left ver #\.)))
    (string-append (if dot (substring ver 0 dot) ver) ".0")))

(def (main . args)
  (let* ((output-arg (parse-output-arg args))
         (frontend (or (which-program "gerbil")
                       (error "selected Gerbil package frontend is unavailable")))
         (home (string-trim
                 (run-build-cmd '("gxi" "-e" "(displayln (gerbil-home))") capture?: #t)))
         (system (detect-uname-s))
         (darwin? (string=? system "Darwin")))
    (when darwin?
      (for-each setenv '("SDKROOT" "NIX_CFLAGS_COMPILE" "NIX_CFLAGS_COMPILE_FOR_BUILD"
                         "NIX_LDFLAGS" "NIX_LDFLAGS_FOR_BUILD"))
      (setenv "CC" "/usr/bin/clang")
      (setenv "PATH" (string-append "/usr/bin:/bin:/opt/homebrew/bin:"
                                    (or (getenv "PATH" #f) "")))
      (setenv "MACOSX_DEPLOYMENT_TARGET" (detect-darwin-deployment-target))
      (let ((dev-dir "/Applications/Xcode.app/Contents/Developer"))
        (when (and (file-exists? dev-dir) (eq? (file-type dev-dir) 'directory))
          (setenv "DEVELOPER_DIR" dev-dir))))
    (let* ((output (path-normalize (path-expand output-arg (current-directory))))
           (stage (path-expand "semantic-build" (path-directory output)))
           (gsc (path-expand "bin/gsc" home)))
      (create-directory* stage)
      (setenv "GAMBOPT"
              (string-append "~~=" home ",~~bin=" (path-expand "bin" home)
                             ",~~lib=" (path-expand "lib" home)))
      ;; This AOT consumer owns one entry. Gerbil discovers its native closure.
      (let* ((expression
              (string-append
                "(let* ((root (current-directory))"
                " (entry \"modules/workflow/runtime/semantic.ss\")"
                " (targets (package-library-spec root 'tao3k/agentic-ai-lab (list entry)))"
                " (spec (map (lambda (target)"
                " (if (and " (if darwin? "#t" "#f")
                " (member target '(\"modules/workflow/runtime/semantic\""
                " \"modules/workflow/runtime/runtime-v0-ffi\")))"
                " (list gxc: target \"-ld-options\" \"-Wl,-undefined,dynamic_lookup\")"
                " target)) targets)))"
                " (parameterize ((current-output-port (current-error-port)))"
                " (make spec srcdir: root))"
                " (let* ((ctx (import-module entry))"
                " (deps (gxc#find-runtime-module-deps ctx)))"
                " (for-each (lambda (dep)"
                " (displayln (expander-context-id dep) \"\\t\""
                " (gxc#find-static-module-file dep))) deps)"
                " (displayln \"ROOT\\t\" (gxc#find-static-module-file ctx))))"))
             (closure
              (run-build-cmd
                (list frontend "env" (path-expand "bin/gxi" home)
                      "-:max-heap=4G,live-ratio=50,debug=q"
                      "-e" "(import :gerbil/compiler/driver :gerbil/expander :std/make :tao3k/yuanxu/module-system/building/source-package :tao3k/yuanxu/module-system/building/source-closure)"
                      "-e" "(register-module-build-source! (current-directory) 'tao3k/agentic-ai-lab)"
                      "-e" expression)
                capture?: #t))
             (seen (make-hash-table))
             (system-mods '())
             (user-mods '())
             (inputs '()))
        (for-each
          (lambda (line)
            (let ((tab (find-char-left line #\tab)))
              (when tab
                (let* ((name (substring line 0 tab))
                       (raw-path (substring line (+ tab 1) (string-length line)))
                       (source (path-normalize raw-path)))
                  (unless (or (hash-key? seen source)
                              (string-prefix? "gerbil/core" name))
                    (hash-put! seen source #t)
                    (unless (and (file-exists? source) (eq? (file-type source) 'regular))
                      (error "missing compiler closure source" name source))
                    (let ((size (file-info-size (file-info source))))
                      (when (> size 0)
                        (set! inputs (cons (cons name (sha256-hex-file source)) inputs))
                        (if (or (string-prefix? "gerbil/" name)
                                (string-prefix? "std/" name))
                          (set! system-mods (cons source system-mods))
                          (let ((target (path-expand
                                          (string-append "module-"
                                                         (number->string (length user-mods))
                                                         ".scm")
                                          stage)))
                            (copy-file-overwrite! source target)
                            (set! user-mods (cons target user-mods)))))))))))
          (split-lines closure))
        (let* ((system-list (reverse system-mods))
               (user-list (reverse user-mods))
               (inputs-list (reverse inputs))
               (linker (path-expand "semantic_.c" stage)))
          (run-build-cmd
            (append (list gsc "-link" "-o" linker)
                    (map (lambda (p) (with-suffix p ".c")) system-list)
                    user-list))
          (let* ((linker-text (call-with-input-file linker read-all-as-string))
                 (gambit-ver (parse-linker-define linker-text "___VERSION"))
                 (linker-id (parse-linker-define linker-text "___LINKER_ID"))
                 (gsc-bytes (call-with-input-file gsc read-all-as-u8vector))
                 (gambit-h-bytes (call-with-input-file (path-expand "include/gambit.h" home)
                                   read-all-as-u8vector))
                 (platform-bytes (string->utf8 (detect-platform-id)))
                 (fpic-bytes (string->utf8 "-fPIC"))
                 (user-objs
                  (map (lambda (source)
                         (let* ((target (with-suffix source ".o"))
                                (cache (with-suffix target ".sha256"))
                                (fp (sha256-hex-u8vector
                                      (concat-u8vectors
                                        (list (call-with-input-file source read-all-as-u8vector)
                                              gsc-bytes gambit-h-bytes fpic-bytes platform-bytes))))
                                (cached-ok?
                                 (and (file-exists? target)
                                      (file-exists? cache)
                                      (string=? (call-with-input-file cache read-all-as-string) fp))))
                           (unless cached-ok?
                             (run-build-cmd
                               (list gsc "-cc-options" "-fPIC" "-obj" "-o" target
                                     (with-suffix source ".c")))
                             (call-with-output-file cache (lambda (p) (display fp p))))
                           target))
                       user-list))
                 (sys-objs
                  (map (lambda (source)
                         (let ((obj (with-suffix source ".o")))
                           (unless (and (file-exists? obj) (eq? (file-type obj) 'regular))
                             (error "missing installed system object" obj))
                           obj))
                       system-list))
                 (objects (append user-objs sys-objs))
                 (link-object (path-expand "link.o" stage))
                 (host-object (path-expand "host.o" stage)))
            (run-build-cmd
              (list gsc "-cc-options" "-fPIC -D___LIBRARY" "-obj" "-o" link-object linker))
            (let ((host-opts
                   (string-append "-fPIC -D___VERSION=" gambit-ver
                                  " -DAGENTIC_AI_LAB_SEMANTIC_LINKER=" linker-id
                                  " -I" (path-expand "bindings/runtime-c/include" +repo-root+))))
              (run-build-cmd
                (list gsc "-cc-options" host-opts "-obj" "-o" host-object
                      (path-expand "bindings/runtime-c/src/semantic_host.c" +repo-root+))))
            (let* ((flags (runtime-link-flags home system))
                   (shared (if darwin?
                             '("-dynamiclib" "-Wl,-no_compact_unwind")
                             '("-shared")))
                   (cc (or (getenv "CC" #f) "cc")))
              (run-build-cmd
                (append (list cc) shared (list "-o" output)
                        objects (list link-object host-object
                                      "-L" (path-expand "lib" home) "-lgambit")
                        flags)))
            (let* ((artifact-sha (sha256-hex-file output))
                   (manifest-datum
                    (build-semantic-manifest-datum
                      inputs-list
                      artifact-sha
                      (sha256-hex-file (path-expand "modules/workflow/runtime/semantic.ss" +repo-root+))
                      (sha256-hex-file (path-expand "bindings/runtime-c/src/semantic_host.c" +repo-root+))
                      (sha256-hex-file (path-expand "bindings/runtime-c/include/agentic_ai_lab/semantic.h" +repo-root+))
                      (sha256-hex-u8vector gsc-bytes)))
                   (manifest-path (string-append output ".ss")))
              (call-with-output-file manifest-path
                (lambda (p) (display (format-semantic-manifest manifest-datum) p)))
              (displayln "BUILD-OK " output " " artifact-sha)
              (force-output))))))))
