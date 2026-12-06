# SPDX-FileCopyrightText: 2026 tao3k team and Contributors
# SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

# Start a persistent warm JSON-Lines stdio server sharing content-addressed contract memo.
[group('org-context')]
org-context-serve-stdio:
    @GERBIL_PATH="{{ agentic_ai_lab_gerbil_path }}" GERBIL_LOADPATH="{{ agentic_ai_lab_dev_library_path }}:{{ justfile_directory() }}" {{ gerbil_darwin_env }} gxi {{ gerbil_test_runtime_options }} dev/durable/org-context-host.ss serve-stdio

# Inspect a confined multi-file Org Context workspace and emit canonical JSON.
[group('org-context')]
org-context-inspect workspace entry signals="" focus="":
    @GERBIL_PATH="{{ agentic_ai_lab_gerbil_path }}" GERBIL_LOADPATH="{{ agentic_ai_lab_dev_library_path }}:{{ justfile_directory() }}" {{ gerbil_darwin_env }} timeout --foreground --signal=TERM --kill-after=5s 120s gxi {{ gerbil_test_runtime_options }} dev/durable/org-context-host.ss inspect "{{ workspace }}" "{{ entry }}" "{{ signals }}" "{{ focus }}"

# Sweep dependent vs unaffected workspace Org files after upstream Org edits.
[group('org-context')]
org-context-sweep workspace entries updated:
    @GERBIL_PATH="{{ agentic_ai_lab_gerbil_path }}" GERBIL_LOADPATH="{{ agentic_ai_lab_dev_library_path }}:{{ justfile_directory() }}" {{ gerbil_darwin_env }} timeout --foreground --signal=TERM --kill-after=5s 120s gxi {{ gerbil_test_runtime_options }} dev/durable/org-context-host.ss sweep "{{ workspace }}" "{{ entries }}" "{{ updated }}"

# Cold-recover an Org workspace from SQLite WAL and emit canonical JSON.
[group('org-context')]
org-context-recover workspace entry journal:
    @GERBIL_PATH="{{ agentic_ai_lab_gerbil_path }}" GERBIL_LOADPATH="{{ agentic_ai_lab_dev_library_path }}:{{ justfile_directory() }}" {{ gerbil_darwin_env }} timeout --foreground --signal=TERM --kill-after=5s 120s gxi {{ gerbil_test_runtime_options }} dev/durable/org-context-host.ss recover "{{ workspace }}" "{{ entry }}" "{{ journal }}"

# Project solved frontier onto an Org workspace via SQLite WAL + CAS rename from JSON request.
[group('org-context')]
org-context-project-commit workspace entry journal request_json:
    @GERBIL_PATH="{{ agentic_ai_lab_gerbil_path }}" GERBIL_LOADPATH="{{ agentic_ai_lab_dev_library_path }}:{{ justfile_directory() }}" {{ gerbil_darwin_env }} timeout --foreground --signal=TERM --kill-after=5s 120s gxi {{ gerbil_test_runtime_options }} dev/durable/org-context-host.ss project-and-commit "{{ workspace }}" "{{ entry }}" "{{ journal }}" "{{ request_json }}"

# Apply governed Orgize edits onto an Org workspace via SQLite WAL + CAS rename from JSON request.
[group('org-context')]
org-context-apply-edits workspace entry journal request_json:
    @GERBIL_PATH="{{ agentic_ai_lab_gerbil_path }}" GERBIL_LOADPATH="{{ agentic_ai_lab_dev_library_path }}:{{ justfile_directory() }}" {{ gerbil_darwin_env }} timeout --foreground --signal=TERM --kill-after=5s 120s gxi {{ gerbil_test_runtime_options }} dev/durable/org-context-host.ss apply-edits "{{ workspace }}" "{{ entry }}" "{{ journal }}" "{{ request_json }}"

# Atomically claim a durable Org anchor lease from a JSON request.
[group('org-context')]
org-context-claim workspace entry journal request_json:
    @GERBIL_PATH="{{ agentic_ai_lab_gerbil_path }}" GERBIL_LOADPATH="{{ agentic_ai_lab_dev_library_path }}:{{ justfile_directory() }}" {{ gerbil_darwin_env }} timeout --foreground --signal=TERM --kill-after=5s 120s gxi {{ gerbil_test_runtime_options }} dev/durable/org-context-host.ss claim "{{ workspace }}" "{{ entry }}" "{{ journal }}" "{{ request_json }}"

# Atomically transfer custody of a durable Org anchor lease from a JSON request.
[group('org-context')]
org-context-handover workspace entry journal request_json:
    @GERBIL_PATH="{{ agentic_ai_lab_gerbil_path }}" GERBIL_LOADPATH="{{ agentic_ai_lab_dev_library_path }}:{{ justfile_directory() }}" {{ gerbil_darwin_env }} timeout --foreground --signal=TERM --kill-after=5s 120s gxi {{ gerbil_test_runtime_options }} dev/durable/org-context-host.ss handover "{{ workspace }}" "{{ entry }}" "{{ journal }}" "{{ request_json }}"

# Rebase and atomically commit concurrent multi-worktree Org proposals from a JSON request.
[group('org-context')]
org-context-fleet-rebase workspace entry journal request_json:
    @GERBIL_PATH="{{ agentic_ai_lab_gerbil_path }}" GERBIL_LOADPATH="{{ agentic_ai_lab_dev_library_path }}:{{ justfile_directory() }}" {{ gerbil_darwin_env }} timeout --foreground --signal=TERM --kill-after=5s 120s gxi {{ gerbil_test_runtime_options }} dev/durable/org-context-host.ss fleet-rebase "{{ workspace }}" "{{ entry }}" "{{ journal }}" "{{ request_json }}"

# Audit Core Yuanxu + Agentic AI Lab Org documents via `Profiles/document` (heap-fenced, read-only).
[group('org-context')]
org-context-audit-docs workspace=".":
    @if [ -f "{{ agentic_ai_lab_library_path }}/tao3k/agentic-ai-lab/dev/durable/org-doc-audit-driver.o1" ]; then GERBIL_PATH="{{ agentic_ai_lab_gerbil_path }}" GERBIL_LOADPATH="{{ agentic_ai_lab_dev_library_path }}:{{ justfile_directory() }}" {{ gerbil_darwin_env }} timeout --foreground --signal=TERM --kill-after=5s 120s gxi {{ gerbil_test_runtime_options }} -e '(begin (load-module "tao3k/agentic-ai-lab/dev/durable/org-doc-audit-driver") (tao3k/agentic-ai-lab/dev/durable/org-doc-audit-driver#main "{{ workspace }}") (exit 0))'; else GERBIL_PATH="{{ agentic_ai_lab_gerbil_path }}" GERBIL_LOADPATH="{{ agentic_ai_lab_dev_library_path }}:{{ justfile_directory() }}" {{ gerbil_darwin_env }} timeout --foreground --signal=TERM --kill-after=5s 120s gxi {{ gerbil_test_runtime_options }} dev/durable/org-doc-audit.ss "{{ workspace }}"; fi

# Project NixOS-style Org-Contract module README.org files from Scheme AST via native `(read)` (heap-fenced).
[group('org-context')]
project-module-readmes:
    @if [ -x "{{ agentic_ai_lab_gerbil_path }}/bin/module-readme-projector" ]; then GAMBOPT="max-heap=2G,debug=q" timeout --foreground --signal=TERM --kill-after=5s 120s "{{ agentic_ai_lab_gerbil_path }}/bin/module-readme-projector" --write; else GERBIL_PATH="{{ agentic_ai_lab_gerbil_path }}" GERBIL_LOADPATH="{{ agentic_ai_lab_dev_library_path }}:{{ justfile_directory() }}" {{ gerbil_darwin_env }} timeout --foreground --signal=TERM --kill-after=5s 120s gxi {{ gerbil_test_runtime_options }} dev/durable/module-readme-projector.ss --write; fi

# Verify zero AST drift across all primary module README.org files via native Scheme `(read)` (heap-fenced).
[group('org-context')]
check-module-readmes:
    @if [ -x "{{ agentic_ai_lab_gerbil_path }}/bin/module-readme-projector" ]; then GAMBOPT="max-heap=2G,debug=q" timeout --foreground --signal=TERM --kill-after=5s 120s "{{ agentic_ai_lab_gerbil_path }}/bin/module-readme-projector" --check; else GERBIL_PATH="{{ agentic_ai_lab_gerbil_path }}" GERBIL_LOADPATH="{{ agentic_ai_lab_dev_library_path }}:{{ justfile_directory() }}" {{ gerbil_darwin_env }} timeout --foreground --signal=TERM --kill-after=5s 120s gxi {{ gerbil_test_runtime_options }} dev/durable/module-readme-projector.ss --check; fi
