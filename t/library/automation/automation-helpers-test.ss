;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Pure Gerbil Scheme unit tests for `packages/automation/*.ss`:
;;;   - `ci-gates.ss` (focused log receipts, downstream deployment markers, real Lean lakefile matrix)
;;;   - `gerbil-test-inputs.ss` (symlinked canonical fixture producer resolution & fail-closed refusal)
;;;   - `build-cedar-runtime-host.ss` (profile validation)
;;;   - `native-library-handoff.ss` (SHA-256 hex digest & JSON receipt encoding)
;;;   - `runtime-gerbil.ss` (package-local GERBIL_LOADPATH ordering)

(import :std/test
        (only-in :std/list/list find)
        (only-in :std/misc/ports read-all-as-string)
        (only-in :std/misc/process run-process/batch)
        (only-in :std/source this-source-file)
        (only-in :std/string/misc string-contains)
        (only-in "../../../packages/automation/ci-gates.ss"
                 +downstream-receipt-markers+
                 verify-focused-log-text
                 verify-downstream-log-text
                 discover-lean-matrix
                 lean-matrix->json)
        (only-in "../../../packages/automation/gerbil-test-inputs.ss"
                 fixture-environment)
        (only-in "../../../packages/automation/build-cedar-runtime-host.ss"
                 resolve-cedar-build-profile)
        (only-in "../../../packages/automation/native-library-handoff.ss"
                 sha256-hex-bytes)
        (only-in "../../../packages/automation/runtime-gerbil.ss"
                 compute-loadpath))

(export automation-helpers-test)

(def (raises-error? thunk)
  (with-catch
    (lambda (_err) 'raised)
    (lambda () (thunk) 'ok)))

(def automation-helpers-test
  (test-suite "Pure Scheme automation helpers (`packages/automation/*.ss`)"
    (test-case "ci-gates verify-focused-log accepts complete receipt and rejects errors/missing OK"
      (check-equal? (verify-focused-log-text "MODULE-OK t/foo-test.ss\nHARNESS-OK\nOK\n") #t)
      (check-equal?
        (raises-error?
          (lambda () (verify-focused-log-text "MODULE-OK t/foo-test.ss\nERROR CHECK failure\nHARNESS-OK\nOK\n")))
        'raised)
      (check-equal?
        (raises-error?
          (lambda () (verify-focused-log-text "MODULE-OK t/foo-test.ss\nHARNESS-OK\n")))
        'raised))

    (test-case "ci-gates verify-downstream-log enforces deployment target count line"
      (def marker (cadr (cdr (assoc "deployment" +downstream-receipt-markers+))))
      (def valid
        (string-append "MODULE-OK t/yanxu/modules/services/opentofu/deployment-test.ss\n"
                       "LAB-DEPLOYMENT-PRODUCT-USE-OK\n"
                       "LAB-DEPLOYMENT-DOWNSTREAM-OK targets=12 " marker "\n"
                       "HARNESS-OK\nOK\n"))
      (check-equal? (verify-downstream-log-text "deployment" valid) #t)
      (def missing-count
        (string-append "MODULE-OK t/yanxu/modules/services/opentofu/deployment-test.ss\n"
                       "LAB-DEPLOYMENT-PRODUCT-USE-OK\n"
                       marker "\nHARNESS-OK\nOK\n"))
      (check-equal?
        (raises-error? (lambda () (verify-downstream-log-text "deployment" missing-count)))
        'raised))

    (test-case "ci-gates discover-lean-matrix reads real lakefile and emits compact JSON"
      (def entries (discover-lean-matrix))
      (def targets (map cadr entries))
      (check-equal? (if (member "AgenticAILabModuleGovernanceProof" targets) #t #f) #t)
      (check-equal? (if (member "AgenticAILabScenarioHealthcareProof" targets) #t #f) #t)
      (check-equal? (if (member "AgenticAILabModuleMemoryCoreProof" targets) #t #f) #t)
      (def gov (find (lambda (e) (string=? (cadr e) "AgenticAILabModuleGovernanceProof")) entries))
      (check-equal? (car gov) "governance")
      (check-equal? (caddr gov) #t)
      (def hc (find (lambda (e) (string=? (cadr e) "AgenticAILabScenarioHealthcareProof")) entries))
      (check-equal? (car hc) "healthcare-scenario")
      (check-equal? (caddr hc) #f)
      (def json-str (lean-matrix->json entries))
      (check-equal? (if (string-contains json-str "\"owner\":\"governance\"") #t #f) #t))

    (test-case "gerbil-test-inputs resolves symlinked fixture producer and refuses incomplete inputs"
      (def tmp-dir (path-expand (string-append "agentic-auto-test-" (number->string (random-integer 1000000000)))
                                (or (getenv "TMPDIR" #f) "/tmp")))
      (try
        (let ((artifact (path-expand "artifact" tmp-dir))
              (alias (path-expand "inputs" tmp-dir))
              (tools "{\"shell\":\"/store/bash\",\"system\":\"fixture\",\"nixpkgs\":\"/nix/store/fixture-package-set\"}"))
          (for-each (lambda (sub) (create-directory* (path-expand sub artifact)))
                    '("families/aws" "awsOnly" "awsNull" "parent" "child" "binary"))
          (call-with-output-file (path-expand "families/aws/schema.json" artifact)
            (lambda (p) (display "{}" p)))
          (call-with-output-file (path-expand "binary/provider" artifact)
            (lambda (p) (display "recorded bytes" p)))
          (call-with-output-file (path-expand "tools" artifact)
            (lambda (p) (display tools p) (newline p)))
          (run-process/batch (list "ln" "-s" artifact alias))
          (def env (fixture-environment alias))
          (check-equal? (cdr (assoc "AGENTIC_AI_LAB_OPENTOFU_ARTIFACT" env))
                        (cdr (assoc "AGENTIC_AI_LAB_OPENTOFU_FLAKE_ARTIFACT" env)))
          (check-equal? (equal? (cdr (assoc "AGENTIC_AI_LAB_OPENTOFU_TEST_AWS_ONLY_ARTIFACT" env))
                                (cdr (assoc "AGENTIC_AI_LAB_OPENTOFU_ARTIFACT" env)))
                        #f)
          (check-equal? (equal? (cdr (assoc "AGENTIC_AI_LAB_OPENTOFU_TEST_REBUILT" env))
                                (cdr (assoc "AGENTIC_AI_LAB_OPENTOFU_TEST_AWS_ONLY_ARTIFACT" env)))
                        #f)
          (check-equal? (call-with-input-file (cdr (assoc "YUANXU_AWS_BINARY" env)) read-all-as-string)
                        "recorded bytes")
          (check-equal? (call-with-input-file (cdr (assoc "YUANXU_JSON_SCHEMA_AWS_EXPORT" env)) read-all-as-string)
                        "{}")
          (check-equal? (cdr (assoc "AGENTIC_AI_LAB_NIX_TEST_TOOLS" env)) tools)
          (check-equal? (cdr (assoc "NIX_PATH" env)) "nixpkgs=/nix/store/fixture-package-set")
          ;; Incomplete directory must fail closed
          (def empty-dir (path-expand "empty" tmp-dir))
          (create-directory* empty-dir)
          (check-equal? (raises-error? (lambda () (fixture-environment empty-dir))) 'raised))
        (finally
          (run-process/batch (list "rm" "-rf" tmp-dir)))))

    (test-case "cedar build profile, sha256 digest, and runtime-gerbil loadpath helpers"
      (check-equal? (resolve-cedar-build-profile #f) "release")
      (check-equal? (resolve-cedar-build-profile "dev") "dev")
      (check-equal? (raises-error? (lambda () (resolve-cedar-build-profile "nightly"))) 'raised)
      ;; Known SHA-256 of "ok"
      (check-equal? (sha256-hex-bytes (string->utf8 "ok"))
                    "2689367b205c16ce32ed4200942b8b8b1e262dfc70d9bc9fbc77c49699a4f1df")
      (check-equal? (compute-loadpath "/opt/ws/repo" #f #f) "/opt/ws/repo/.gerbil/lib:/opt/ws")
      (check-equal? (compute-loadpath "/opt/ws/repo" #t "/extra") "/opt/ws:/opt/ws/repo/.gerbil/lib:/extra"))))
