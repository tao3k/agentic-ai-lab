;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Real-Case qualification + Gate 1 negative-mutation test for
;;; `user-interface/profiles/repo-contracts`:
;;;   1. Loads THIS repository's own declarative `repo-contracts.json` via
;;;      Yuanxu's built-in `json-proto` config prelude and verifies all 5
;;;      repository contracts cleanly on the live repo (license/REUSE,
;;;      version/ABI, namespace/proof-pin, Scheme modularity, Org modularity).
;;;   2. Verifies fail-closed rejection on synthetic adversarial mutations:
;;;      - TOML parser & Cargo/pyproject/REUSE license mismatches
;;;      - SemVer parser & Scheme `(read)` ABI extraction mismatches
;;;      - Obsolete product identity & Lean proof-pin mismatches + evidence exclusion
;;;      - Glob matcher edge cases (`*`, `**`, `?`) and line-count modularity budget

(import :std/test
        (only-in :std/source this-source-file)
        (only-in :clan/poo/object .get .ref)
        (only-in :clan/poo/type validate)
        (only-in :tao3k/yuanxu/module-system/interface yuanxu-load-modules)
        (only-in :tao3k/yuanxu/observability/testing-case yuanxu-test-case)
        (only-in :tao3k/agentic-ai-lab/modules/ai-agentic-context/features/document/types
                 RepoContractsScopeContract
                 RepoContractsReceiptType)
        (only-in :tao3k/agentic-ai-lab/modules/ai-agentic-context/features/document/repo-contracts
                 parse-toml
                 toml-nested-ref
                 glob-match?
                 parse-semver
                 count-source-lines
                 extract-scheme-abi-pair
                 audit-reuse-toml-text
                 audit-cargo-toml-license
                 audit-pyproject-toml-license
                 audit-package-json-license
                 audit-proof-pin-texts
                 build-obsolete-identity-matcher
                 audit-namespace-path-and-text))

(export repo-contracts-profile-test)

(def repo-root (path-normalize (path-expand "../../../.." (path-directory (this-source-file)))))
(def audit-init (path-expand "dev/durable/org-doc-audit-init.ss" repo-root))

(def repo-contracts-profile-test
  (test-suite "Real-Case User Interface Repo Contracts Profile (`Profiles/repo-contracts`)"
    (yuanxu-test-case "loads L1 repo-contracts.json via json-proto and passes all 5 live repo contracts"
      (def view (yuanxu-load-modules audit-init))
      (def scope (.get view modules Profiles repo-contracts))
      (check-equal? (object? (validate RepoContractsScopeContract scope)) #t)
      (def preview (.get scope preview))
      (check-equal? (.ref preview 'license-expression) "Apache-2.0 AND LGPL-2.1-or-later")
      (check-equal? (.ref preview 'scheme-max-lines) 1000)
      (check-equal? (.ref preview 'org-max-lines) 1000)

      (def receipt ((.get scope audit-all) repo-root))
      (check-equal? (object? (validate RepoContractsReceiptType receipt)) #t)
      (check-equal? (.ref receipt 'passed?) #t)
      (check-equal? (.ref (.ref receipt 'license) 'passed?) #t)
      (check-equal? (> (.ref (.ref receipt 'license) 'file-count) 4000) #t)
      (check-equal? (.ref (.ref receipt 'version) 'passed?) #t)
      (check-equal? (.ref (.ref receipt 'version) 'version) "0.1.0")
      (check-equal? (.ref (.ref receipt 'namespace) 'passed?) #t)
      (check-equal? (.ref (.ref receipt 'scheme-modularity) 'passed?) #t)
      (check-equal? (.ref (.ref receipt 'scheme-modularity) 'oversized-count) 0)
      (check-equal? (.ref (.ref receipt 'org-modularity) 'passed?) #t)
      (check-equal? (.ref (.ref receipt 'org-modularity) 'actionable-count) 0)
      (check-equal? (.ref receipt 'action-authority?) #f))

    (yuanxu-test-case "rejects synthetic license, version/ABI, namespace, proof-pin, and modularity mutations"
      (def view (yuanxu-load-modules audit-init))
      (def scope (.get view modules Profiles repo-contracts))
      (def cfg (.get scope config))

      ;; SemVer & Scheme `(read)` ABI extraction
      (check-equal? (parse-semver "0.1.0\n") '("0.1.0" 0 1 0))
      (check-equal? (parse-semver "01.2.3") #f)
      (check-equal? (parse-semver "1.2") #f)
      (check-equal? (extract-scheme-abi-pair "(def s (.o (abi-major 0) (abi-minor 1)))") '(0 . 1))
      (check-equal? (extract-scheme-abi-pair "(def s (.o (abi-major 0)))") #f)

      ;; Pure Scheme TOML + REUSE + Cargo/pyproject/package.json license mutations
      (def sample-toml
        "version = 1\n[[annotations]]\npath = [\"a/*.json\", \"b/**\"]\nSPDX-FileCopyrightText = \"2026 tao3k team and Contributors\"\nSPDX-License-Identifier = \"MIT\"\n")
      (def bad-reuse (audit-reuse-toml-text "REUSE.toml" sample-toml
                                            "2026 tao3k team and Contributors"
                                            "Apache-2.0 AND LGPL-2.1-or-later" '()))
      (check-equal? (pair? (.ref bad-reuse 'errors)) #t)
      (check-equal? (glob-match? "**/*.json" "a/b/c.json") #t)
      (check-equal? (glob-match? "*.lock" "Cargo.lock") #t)
      (check-equal? (glob-match? "a/?.ss" "a/x.ss") #t)
      (check-equal? (glob-match? "a/?.ss" "a/xy.ss") #f)

      (check-equal? (null? (audit-cargo-toml-license "Cargo.toml" "[package]\nlicense.workspace = true\n" "Apache-2.0 AND LGPL-2.1-or-later")) #t)
      (check-equal? (null? (audit-cargo-toml-license "Cargo.toml" "[package]\nlicense = { workspace = true }\n" "Apache-2.0 AND LGPL-2.1-or-later")) #t)
      (check-equal? (pair? (audit-cargo-toml-license "Cargo.toml" "[package]\nlicense = \"MIT\"\n" "Apache-2.0 AND LGPL-2.1-or-later")) #t)
      (check-equal? (pair? (audit-pyproject-toml-license "pyproject.toml" "[project]\nlicense = \"MIT\"\nlicense-files = [\"LICENSE\"]\n" "Apache-2.0 AND LGPL-2.1-or-later")) #t)
      (check-equal? (pair? (audit-package-json-license "package.json" "{\"license\":\"MIT\"}" "Apache-2.0 AND LGPL-2.1-or-later")) #t)

      ;; Obsolete namespace identity + evidence exclusion + Lean proof pin
      (def matcher (build-obsolete-identity-matcher cfg))
      (def synthetic-obsolete (string-append "import :" "poo" "-" "flow/x"))
      (def synthetic-core (string-append "(import :co" "re/types)"))
      (def allowed-pr-ref (string-append "branch: research/ascent-" "poo" "-flow"))
      (check-equal? (pair? (audit-namespace-path-and-text "modules/x.ss" synthetic-obsolete matcher '(".log"))) #t)
      (check-equal? (pair? (audit-namespace-path-and-text "modules/x.ss" synthetic-core matcher '(".log"))) #t)
      (check-equal? (null? (audit-namespace-path-and-text "modules/x.ss" allowed-pr-ref matcher '(".log"))) #t)
      (check-equal? (null? (audit-namespace-path-and-text "t/qualification/2026-04-01-run/out.txt" synthetic-obsolete matcher '(".log"))) #t)

      (def good-rev "c4e2c5ff1b09c41bafc10d2fead2d642493a1f67")
      (def bad-rev  "0000000000000000000000000000000000000000")
      (def sample-lf (string-append "require YuanxuProof from git \"https://github.com/tao3k/gebril-yuanxu.git\" @ \"" good-rev "\" / \"dev/proofs/lean\"\n"))
      (def sample-mf (string-append "{\"packages\":[{\"name\":\"YuanxuProof\",\"type\":\"git\",\"url\":\"https://github.com/tao3k/gebril-yuanxu.git\",\"rev\":\"" good-rev "\",\"subDir\":\"dev/proofs/lean\"}]}"))
      (check-equal? (null? (audit-proof-pin-texts good-rev "https://github.com/tao3k/gebril-yuanxu.git" "YuanxuProof" "dev/proofs/lean" sample-lf sample-mf)) #t)
      (check-equal? (pair? (audit-proof-pin-texts bad-rev "https://github.com/tao3k/gebril-yuanxu.git" "YuanxuProof" "dev/proofs/lean" sample-lf sample-mf)) #t)

      ;; Line counter parity with splitlines()
      (check-equal? (count-source-lines "") 0)
      (check-equal? (count-source-lines "a\nb\n") 2)
      (check-equal? (count-source-lines "a\nb") 2))))
