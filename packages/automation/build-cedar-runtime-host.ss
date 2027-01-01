;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Build the Cedar AOT Runtime Host from its Rust and Lean owners in pure
;;; Gerbil Scheme (stdlib-only, zero external package dependencies).

(import (only-in :std/misc/process run-process/batch)
        (only-in :std/source this-source-file))

(export resolve-cedar-build-profile
        main)

(def +repo-root+
  (path-normalize (path-expand "../.." (path-directory (this-source-file)))))

(def (resolve-cedar-build-profile raw-profile) => :string
  (let ((profile (or raw-profile "release")))
    (unless (or (string=? profile "dev") (string=? profile "release"))
      (error "AGENTIC_AI_LAB_CEDAR_BUILD_PROFILE must be dev or release" profile))
    profile))

(def (main . args)
  (when (null? args)
    (error "usage: build-cedar-runtime-host.ss <output-path>"))
  (let* ((output (car args))
         (profile (resolve-cedar-build-profile (getenv "AGENTIC_AI_LAB_CEDAR_BUILD_PROFILE" #f)))
         (workspace (path-expand "bindings/cedar-gerbil" +repo-root+))
         (proof (path-expand "packages/proofs/lean" +repo-root+))
         (cargo-target (or (getenv "CARGO_TARGET_DIR" #f)
                           (path-expand "target" workspace)))
         (cargo-cmd (append
                      (list "cargo" "build" "--locked"
                            "--manifest-path" (path-expand "Cargo.toml" workspace)
                            "-p" "agentic-ai-lab-cedar-authority"
                            "--features" "aot-runtime-host" "--lib")
                      (if (string=? profile "release") '("--release") '())))
         (archive-profile (if (string=? profile "release") "release" "debug"))
         (archive (path-expand (string-append archive-profile "/libagentic_ai_lab_cedar_authority.a")
                               cargo-target)))
    (run-process/batch cargo-cmd directory: +repo-root+)
    (unless (file-exists? archive)
      (error "Cargo did not produce the declared runtime core archive" archive))
    (setenv "AGENTIC_AI_LAB_CEDAR_RUNTIME_CORE_ARCHIVE" archive)
    (run-process/batch '("lake" "build" "cedarRuntimeHost") directory: proof)
    (let ((host (path-expand ".lake/build/bin/cedarRuntimeHost" proof)))
      (unless (file-exists? host)
        (error "Lake did not produce the declared Runtime Host" host))
      (create-directory* (path-directory output))
      (when (file-exists? output)
        (delete-file output))
      (copy-file host output)
      (run-process/batch (list "chmod" "755" output))
      (displayln output))))
