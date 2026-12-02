# SPDX-FileCopyrightText: 2026 tao3k team and Contributors
# SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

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
