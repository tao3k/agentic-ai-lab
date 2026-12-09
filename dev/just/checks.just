# SPDX-FileCopyrightText: 2026 tao3k team and Contributors
# SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

# Run the cold runtime lifecycle in order; stop on the first failure.
[group('check')]
rebuild:
    just clean
    just clean-core
    just deps
    just build
    just test

# Run the Scheme build and ordinary-test convergence gate.
[group('check')]
check: build test

# Admit gerbil-parser through Agentic AI Lab's current V19 dependency environment.
# The sibling remains the parser source owner; qualification imports only the
# demanded modules and never builds a second stale package cache.
_prepare-gerbil-parser:
    test -f "{{ gerbil_parser_dir }}/gerbil.pkg"
    GERBIL_PATH="{{ gerbil_parser_path }}" GERBIL_LOADPATH="{{ gerbil_parser_library_path }}" {{ gerbil_darwin_env }} timeout --foreground --signal=TERM --kill-after=3s 60s gerbil interactive -e '(begin (import :gerbil-parser/src/runtime/artifact) (displayln "gerbil-parser-v19-ready"))'

[group('check')]
check-governance-model:
    PYTHONPATH="{{ justfile_directory() }}/packages/python-testing/src" python3 -m agentic_ai_lab_testing.checks.quint --group governance

# Validate the repository and published-package license contract via pure Scheme (`Profiles/repo-contracts`).
[group('check')]
check-license-contract:
    @if [ -x "{{ agentic_ai_lab_gerbil_path }}/bin/repo-contracts-audit" ]; then GAMBOPT="max-heap=2G,debug=q" timeout --foreground --signal=TERM --kill-after=5s 120s "{{ agentic_ai_lab_gerbil_path }}/bin/repo-contracts-audit" --license; else GERBIL_PATH="{{ agentic_ai_lab_gerbil_path }}" GERBIL_LOADPATH="{{ agentic_ai_lab_dev_library_path }}:{{ justfile_directory() }}" {{ gerbil_darwin_env }} timeout --foreground --signal=TERM --kill-after=5s 120s gxi {{ gerbil_test_runtime_options }} dev/durable/repo-contracts-audit.ss --license; fi

# Gate 2: enforce RFC 169 source-role purity and Library-vs-UI isolation invariants via pure Scheme AST + Orgize.
[group('check')]
check-module-architecture:
    @if [ -f "{{ agentic_ai_lab_library_path }}/tao3k/agentic-ai-lab/dev/durable/module-arch-audit.o1" ]; then GERBIL_PATH="{{ agentic_ai_lab_gerbil_path }}" GERBIL_LOADPATH="{{ agentic_ai_lab_dev_library_path }}:{{ justfile_directory() }}" {{ gerbil_darwin_env }} timeout --foreground --signal=TERM --kill-after=5s 120s gxi {{ gerbil_test_runtime_options }} -e '(begin (load-module "tao3k/agentic-ai-lab/dev/durable/module-arch-audit") (tao3k/agentic-ai-lab/dev/durable/module-arch-audit#main "{{ justfile_directory() }}") (exit 0))'; else GERBIL_PATH="{{ agentic_ai_lab_gerbil_path }}" GERBIL_LOADPATH="{{ agentic_ai_lab_dev_library_path }}:{{ justfile_directory() }}" {{ gerbil_darwin_env }} timeout --foreground --signal=TERM --kill-after=5s 120s gxi {{ gerbil_test_runtime_options }} dev/durable/module-arch-audit.ss "{{ justfile_directory() }}"; fi

# Validate every first-party manifest and Runtime ABI projection against VERSION via pure Scheme (`Profiles/repo-contracts`).
[group('check')]
check-version-contract:
    @if [ -x "{{ agentic_ai_lab_gerbil_path }}/bin/repo-contracts-audit" ]; then GAMBOPT="max-heap=2G,debug=q" timeout --foreground --signal=TERM --kill-after=5s 120s "{{ agentic_ai_lab_gerbil_path }}/bin/repo-contracts-audit" --version; else GERBIL_PATH="{{ agentic_ai_lab_gerbil_path }}" GERBIL_LOADPATH="{{ agentic_ai_lab_dev_library_path }}:{{ justfile_directory() }}" {{ gerbil_darwin_env }} timeout --foreground --signal=TERM --kill-after=5s 120s gxi {{ gerbil_test_runtime_options }} dev/durable/repo-contracts-audit.ss --version; fi

# Validate obsolete product identity exclusion and Lean Core gitlink proof pin via pure Scheme (`Profiles/repo-contracts`).
[group('check')]
check-namespace-contract:
    @if [ -x "{{ agentic_ai_lab_gerbil_path }}/bin/repo-contracts-audit" ]; then GAMBOPT="max-heap=2G,debug=q" timeout --foreground --signal=TERM --kill-after=5s 120s "{{ agentic_ai_lab_gerbil_path }}/bin/repo-contracts-audit" --namespace; else GERBIL_PATH="{{ agentic_ai_lab_gerbil_path }}" GERBIL_LOADPATH="{{ agentic_ai_lab_dev_library_path }}:{{ justfile_directory() }}" {{ gerbil_darwin_env }} timeout --foreground --signal=TERM --kill-after=5s 120s gxi {{ gerbil_test_runtime_options }} dev/durable/repo-contracts-audit.ss --namespace; fi

# Enforce the repository Scheme (`.ss`) modularity budget (<=1000 lines) via pure Scheme (`Profiles/repo-contracts`).
[group('check')]
check-scheme-modularity threshold="1000":
    @if [ -x "{{ agentic_ai_lab_gerbil_path }}/bin/repo-contracts-audit" ]; then GAMBOPT="max-heap=2G,debug=q" timeout --foreground --signal=TERM --kill-after=5s 120s "{{ agentic_ai_lab_gerbil_path }}/bin/repo-contracts-audit" --scheme-modularity "{{ threshold }}"; else GERBIL_PATH="{{ agentic_ai_lab_gerbil_path }}" GERBIL_LOADPATH="{{ agentic_ai_lab_dev_library_path }}:{{ justfile_directory() }}" {{ gerbil_darwin_env }} timeout --foreground --signal=TERM --kill-after=5s 120s gxi {{ gerbil_test_runtime_options }} dev/durable/repo-contracts-audit.ss --scheme-modularity "{{ threshold }}"; fi

# Enforce the repository ORG modularity budget (<=1000 lines; frozen REUSE paths exempt) via pure Scheme (`Profiles/repo-contracts`).
[group('check')]
check-org-modularity threshold="1000":
    @if [ -x "{{ agentic_ai_lab_gerbil_path }}/bin/repo-contracts-audit" ]; then GAMBOPT="max-heap=2G,debug=q" timeout --foreground --signal=TERM --kill-after=5s 120s "{{ agentic_ai_lab_gerbil_path }}/bin/repo-contracts-audit" --org-modularity "{{ threshold }}"; else GERBIL_PATH="{{ agentic_ai_lab_gerbil_path }}" GERBIL_LOADPATH="{{ agentic_ai_lab_dev_library_path }}:{{ justfile_directory() }}" {{ gerbil_darwin_env }} timeout --foreground --signal=TERM --kill-after=5s 120s gxi {{ gerbil_test_runtime_options }} dev/durable/repo-contracts-audit.ss --org-modularity "{{ threshold }}"; fi

# Generate an ASCENT competing-branch modularization plan (read-only) via pure Scheme + Orgize AST.
[group('check')]
plan-org-modularization file threshold="1000":
    @GERBIL_PATH="{{ agentic_ai_lab_gerbil_path }}" GERBIL_LOADPATH="{{ agentic_ai_lab_dev_library_path }}:{{ justfile_directory() }}" {{ gerbil_darwin_env }} timeout --foreground --signal=TERM --kill-after=5s 120s gxi {{ gerbil_test_runtime_options }} packages/automation/org-modularization.ss plan "{{ file }}" --max-lines "{{ threshold }}"

# Bootstrap the expander in Gxi, then use the upstream GxTest entry point.
# No private assertion runner; require all Cases and the final harness receipt.
[group('check')]
check-search-attempt-scheme:
    #!/usr/bin/env bash
    set -euo pipefail
    log="$(mktemp)"
    trap 'rm -f "$log"' EXIT
    {{ gerbil_darwin_env }} timeout --foreground --signal=TERM --kill-after=1s 45s gerbil {{ gerbil_test_runtime_options }} env gxi -e '(import (only-in :gerbil/tools/gxtest main)) (main "-v" "5" "t/library/search-engine/search-attempt-test.ss")' 2>&1 | tee "$log"
    if grep -Eq 'ERROR (CHECK|CASE|HARNESS|MODULE)|Heap overflow|Stack overflow' "$log"; then exit 1; fi
    test "$(grep -c '^CASE-OK ' "$log")" = 8
    grep -Fx 'MODULE-OK t/library/search-engine/search-attempt-test.ss' "$log"
    grep -F 'HARNESS-OK' "$log"
    grep -x 'OK' "$log"

[group('check')]
check-search-dag-scheme:
    #!/usr/bin/env bash
    set -euo pipefail
    log="$(mktemp)"
    trap 'rm -f "$log"' EXIT
    {{ gerbil_darwin_env }} timeout --foreground --signal=TERM --kill-after=1s 45s gerbil {{ gerbil_test_runtime_options }} env gxi -e '(import (only-in :gerbil/tools/gxtest main)) (main "-v" "5" "t/library/search-engine/search-engine-test.ss")' 2>&1 | tee "$log"
    if grep -Eq 'ERROR (CHECK|CASE|HARNESS|MODULE)|Heap overflow|Stack overflow' "$log"; then exit 1; fi
    test "$(grep -c '^CASE-OK ' "$log")" = 8
    grep -Fx 'MODULE-OK t/library/search-engine/search-engine-test.ss' "$log"
    grep -F 'HARNESS-OK' "$log"
    grep -x 'OK' "$log"

[group('check')]
check-search-framework-scheme:
    #!/usr/bin/env bash
    set -euo pipefail
    log="$(mktemp)"
    trap 'rm -f "$log"' EXIT
    {{ gerbil_darwin_env }} timeout --foreground --signal=TERM --kill-after=1s 45s gerbil {{ gerbil_test_runtime_options }} env gxi -e '(import (only-in :gerbil/tools/gxtest main)) (main "-v" "5" "t/library/search-engine/search-framework-test.ss")' 2>&1 | tee "$log"
    if grep -Eq 'ERROR (CHECK|CASE|HARNESS|MODULE)|Heap overflow|Stack overflow' "$log"; then exit 1; fi
    test "$(grep -c '^CASE-OK ' "$log")" = 6
    grep -Fx 'MODULE-OK t/library/search-engine/search-framework-test.ss' "$log"
    grep -F 'HARNESS-OK' "$log"
    grep -x 'OK' "$log"

[group('check')]
check-search-evidence-scheme:
    #!/usr/bin/env bash
    set -euo pipefail
    log="$(mktemp)"
    trap 'rm -f "$log"' EXIT
    {{ gerbil_darwin_env }} timeout --foreground --signal=TERM --kill-after=1s 45s gerbil {{ gerbil_test_runtime_options }} env gxi -e '(import (only-in :gerbil/tools/gxtest main)) (main "-v" "5" "t/library/search-engine/search-evidence-test.ss")' 2>&1 | tee "$log"
    if grep -Eq 'ERROR (CHECK|CASE|HARNESS|MODULE)|Heap overflow|Stack overflow' "$log"; then exit 1; fi
    test "$(grep -c '^CASE-OK ' "$log")" = 10
    grep -Fx 'MODULE-OK t/library/search-engine/search-evidence-test.ss' "$log"
    grep -F 'HARNESS-OK' "$log"
    grep -x 'OK' "$log"

# Runtime Core build projection must load without an ASP build facade.
[group('check')]
check-production-build:
    {{ gerbil_darwin_env }} timeout --foreground --signal=TERM --kill-after=5s 120s gerbil {{ gerbil_test_runtime_options }} env gxi {{ gerbil_test_runtime_options }} build.ss spec
