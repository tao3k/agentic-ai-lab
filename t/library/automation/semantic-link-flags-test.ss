;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Pure Gerbil Scheme unit tests for `bindings/runtime-c/tools/build-semantic.ss`:
;;; portable SDK link flags, fail-closed host provider checks, Gambit linker
;;; `#define` parsing, and ABI 1 Scheme datum manifest formatting.

(import :std/test
        (only-in :std/misc/process run-process/batch)
        (only-in "../../../bindings/runtime-c/tools/build-semantic.ss"
                 runtime-link-flags
                 parse-linker-define
                 build-semantic-manifest-datum
                 format-semantic-manifest))

(export semantic-link-flags-test)

(def (raises-error? thunk)
  (with-catch
    (lambda (_err) 'raised)
    (lambda () (thunk) 'ok)))

(def (with-temp-sdk ldd-text proc)
  (let ((tmp-dir (path-expand
                   (string-append "agentic-semantic-flags-test-"
                                  (number->string (random-integer 1000000000)))
                   (or (getenv "TMPDIR" #f) "/tmp"))))
    (try
      (create-directory* (path-expand "lib" tmp-dir))
      (call-with-output-file (path-expand "lib/libgerbil.ldd" tmp-dir)
        (lambda (p) (display ldd-text p)))
      (proc tmp-dir)
      (finally
        (run-process/batch (list "rm" "-rf" tmp-dir))))))

(def semantic-link-flags-test
  (test-suite "Pure Scheme semantic AOT build helpers (`bindings/runtime-c/tools/build-semantic.ss`)"
    (test-case "Darwin adds current OpenSSL provider without dropping SDK dependencies"
      (with-temp-sdk
        "(-L/absent/producer/openssl/lib -lcrypto -lssl -lz -lsqlite3 -lm)"
        (lambda (root)
          (def probe-calls 0)
          (def flags
            (runtime-link-flags
              root "Darwin"
              probe-openssl: (lambda ()
                               (set! probe-calls (+ probe-calls 1))
                               "-L/current/openssl/lib\n")))
          (check-equal? probe-calls 1)
          (check-equal? (car flags) "-L/current/openssl/lib")
          (check-equal? (cdr flags)
                        '("-L/absent/producer/openssl/lib" "-lcrypto" "-lssl"
                          "-lz" "-lsqlite3" "-lm")))))

    (test-case "Linux preserves SDK flags without invoking host OpenSSL probe"
      (with-temp-sdk
        "(-ldl -lm -lcrypto)"
        (lambda (root)
          (def probe-calls 0)
          (def flags
            (runtime-link-flags
              root "Linux"
              probe-openssl: (lambda ()
                               (set! probe-calls (+ probe-calls 1))
                               "-L/unexpected")))
          (check-equal? probe-calls 0)
          (check-equal? flags '("-ldl" "-lm" "-lcrypto")))))

    (test-case "missing Darwin host provider is rejected fail-closed"
      (with-temp-sdk
        "(-lcrypto)"
        (lambda (root)
          (check-equal?
            (raises-error?
              (lambda ()
                (runtime-link-flags
                  root "Darwin"
                  probe-openssl: (lambda () (error "pkg-config failed")))))
            'raised))))

    (test-case "parse-linker-define extracts exact macros and fails closed when missing"
      (def sample-c
        (string-append "/* generated */\n"
                       "#define ___VERSION 409007\n"
                       "#define ___LINKER_ID ____20_semantic__\n"))
      (check-equal? (parse-linker-define sample-c "___VERSION") "409007")
      (check-equal? (parse-linker-define sample-c "___LINKER_ID") "____20_semantic__")
      (check-equal?
        (raises-error? (lambda () (parse-linker-define sample-c "___MISSING")))
        'raised))

    (test-case "format-semantic-manifest emits readable ABI 1 Scheme datum with sorted keys"
      (def datum
        (build-semantic-manifest-datum
          '(("ROOT" . "aa11") ("std/misc/ports" . "bb22"))
          "art-sha" "src-sha" "host-sha" "hdr-sha" "comp-sha"))
      (def rendered (format-semantic-manifest datum))
      (def parsed (call-with-input-string rendered read))
      (check-equal? parsed datum)
      (check-equal? (car parsed) 'object)
      (check-equal? (map car (cdr parsed))
                    '("artifactSha256" "compilerSha256" "headerSha256" "hostSha256"
                      "modules" "schema" "sourceSha256" "version")))))
