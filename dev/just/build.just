# SPDX-FileCopyrightText: 2026 tao3k team and Contributors
# SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

# Build the full Scheme project, including the Core modules Lab imports.
[group('build')]
build:
    just build-core
    just build-library

# Compile the full product library and its declared Core module dependencies.
[group('build')]
build-library:
    GERBIL_BUILD_VERBOSE="${GERBIL_BUILD_VERBOSE:-1}" {{ lab_build_env }} timeout --foreground --signal=TERM --kill-after=5s 600s ./build.ss compile

# Compile the pinned local Core using Gerbil's incremental outputs.
# Explicit cleanup remains available when replacing a bootstrap artifact cohort.
[group('build')]
build-core:
    cd "{{ justfile_directory() }}/core" && GERBIL_PATH="{{ agentic_ai_lab_gerbil_path }}" GERBIL_LOADPATH="{{ agentic_ai_lab_library_path }}" GERBIL_BUILD_VERBOSE="${GERBIL_BUILD_VERBOSE:-1}" {{ gerbil_darwin_env }} gerbil build

# Native clean owns the current spec; discard retired Core package products too.
# Gerbil's native gxc clean leaves dynamic images and removed module names.
[group('build')]
clean-core:
    cd "{{ justfile_directory() }}/core" && {{ lab_build_env }} {{ gerbil_test_timeout }} 600s gerbil {{ gerbil_test_runtime_options }} clean
    rm -rf "{{ agentic_ai_lab_gerbil_path }}/lib/tao3k/yuanxu"
    rm -f "{{ agentic_ai_lab_gerbil_path }}/lib/static/tao3k__yuanxu__"*

# Native clean owns the declared spec; remove retired optional Lab products too.
[group('build')]
clean:
    {{ lab_build_env }} {{ gerbil_test_timeout }} 600s gerbil {{ gerbil_test_runtime_options }} clean
    rm -rf "{{ agentic_ai_lab_gerbil_path }}/lib/tao3k/agentic-ai-lab"
    rm -f "{{ agentic_ai_lab_gerbil_path }}/lib/static/tao3k__agentic-ai-lab__"*

# Build the runtime-C library target.
[group('build')]
build-runtime-c:
    {{ gerbil_darwin_env }} make -C bindings/runtime-c OUT="{{ runtime_c_output }}" runtime

# Build the Bundle v1 C library target.
[group('build')]
build-bundle-v1:
    {{ gerbil_darwin_env }} make -C bindings/runtime-c OUT="{{ runtime_c_output }}" bundle

# Build the single Lean-linked Cedar Runtime Host at an explicit output path (Nix: $out/bin/cedarRuntimeHost).
[group('build')]
build-cedar-runtime-host out:
    gxi packages/automation/build-cedar-runtime-host.ss "{{ out }}"

[group('build')]
build-semantic-runtime output:
    gxi {{ gerbil_test_runtime_options }} bindings/runtime-c/tools/build-semantic.ss --output "{{ output }}"

# An explicit AOT caller consumes the published library; it owns no module list.
[group('build')]
build-context-actor-runtime executable:
    {{ gerbil_darwin_env }} gxc -:max-heap=1G,debug=q -O -exe -o '{{executable}}' t/harness/context-actor-runtime-driver.ss

# Focused producer compilation for the existing Durable owner. This is not
# whole-package acceptance; runtime crash receipts bind these exact products.
[group('build')]
build-context-workspace-owner:
    GERBIL_PATH="{{ agentic_ai_lab_gerbil_path }}" GERBIL_LOADPATH="{{ agentic_ai_lab_library_path }}" {{ gerbil_darwin_env }} timeout --foreground --signal=TERM --kill-after=5s 120s gxc {{ gerbil_test_runtime_options }} -O -d "{{ agentic_ai_lab_library_path }}" modules/ai-agentic-context/recovery-observation.ss modules/ai-agentic-context/durable-owner.ss

# Incrementally compile the Scheme document/contract/architecture audit library
# and durable CLI modules to native C (.o1), and link standalone zero-Orgize-fold
# AOT binaries `.gerbil/bin/{repo-contracts-audit,module-readme-projector,progress-watch}`.
[group('build')]
build-governance-tools:
    rm -rf "{{ agentic_ai_lab_library_path }}/tao3k/agentic-ai-lab/modules/ai-agentic-context/features/document"
    rm -f "{{ agentic_ai_lab_library_path }}/tao3k/agentic-ai-lab/dev/durable/module-arch-audit"* "{{ agentic_ai_lab_library_path }}/tao3k/agentic-ai-lab/dev/durable/org-doc-audit"* "{{ agentic_ai_lab_library_path }}/static/"*.o.lock
    mkdir -p "{{ agentic_ai_lab_gerbil_path }}/bin"
    GERBIL_PATH="{{ agentic_ai_lab_gerbil_path }}" GERBIL_LOADPATH="{{ agentic_ai_lab_library_path }}:{{ justfile_directory() }}" {{ gerbil_darwin_env }} timeout --foreground --signal=TERM --kill-after=5s 300s gerbil {{ gerbil_test_runtime_options }} interactive -e '(import :std/make) (make (quote ("modules/query/semantic/org-native-scan" "modules/query/semantic/org-native-projection-scan" "modules/query/semantic/orgize-source-interface" "modules/ai-agentic-context/features/document/confined-fs" "modules/ai-agentic-context/features/document/scheme-reader" "modules/ai-agentic-context/org-contract/doc-ast" "modules/ai-agentic-context/features/document/org-events-ast" "modules/ai-agentic-context/features/document/types" "modules/ai-agentic-context/features/document/func" "modules/ai-agentic-context/features/document/doc-governance-workspace" "modules/ai-agentic-context/features/document/doc-governance-objects" "modules/ai-agentic-context/features/document/readme-projector" "modules/ai-agentic-context/features/document/arch-audit" "modules/ai-agentic-context/features/document/arch-audit-workspace" "modules/ai-agentic-context/features/document/arch-audit-objects" "modules/ai-agentic-context/features/document/repo-contracts" "modules/ai-agentic-context/features/document/repo-contracts-workspace" "modules/ai-agentic-context/features/document/repo-contracts-objects" "modules/ai-agentic-context/features/document/readme-projector-workspace" "modules/ai-agentic-context/features/document/readme-projector-objects" "modules/ai-agentic-context/features/document/org-modularize" "modules/ai-agentic-context/features/document/org-modularize-workspace" "modules/ai-agentic-context/features/document/org-modularize-objects" "modules/ai-agentic-context/features/document/workspace" "modules/ai-agentic-context/features/document/objects" "dev/durable/module-arch-audit" "dev/durable/org-doc-audit" "dev/durable/org-doc-audit-driver")) srcdir: "." libdir: "{{ agentic_ai_lab_library_path }}" prefix: "tao3k/agentic-ai-lab" verbose: #t)'
    GERBIL_PATH="{{ agentic_ai_lab_gerbil_path }}" GERBIL_LOADPATH="{{ agentic_ai_lab_library_path }}:{{ justfile_directory() }}" {{ gerbil_darwin_env }} timeout --foreground --signal=TERM --kill-after=5s 300s gxc {{ gerbil_test_runtime_options }} -exe -o "{{ agentic_ai_lab_gerbil_path }}/bin/repo-contracts-audit" dev/durable/repo-contracts-audit.ss
    GERBIL_PATH="{{ agentic_ai_lab_gerbil_path }}" GERBIL_LOADPATH="{{ agentic_ai_lab_library_path }}:{{ justfile_directory() }}" {{ gerbil_darwin_env }} timeout --foreground --signal=TERM --kill-after=5s 300s gxc {{ gerbil_test_runtime_options }} -exe -o "{{ agentic_ai_lab_gerbil_path }}/bin/module-readme-projector" dev/durable/module-readme-projector.ss
    GERBIL_PATH="{{ agentic_ai_lab_gerbil_path }}" GERBIL_LOADPATH="{{ agentic_ai_lab_library_path }}:{{ justfile_directory() }}" {{ gerbil_darwin_env }} timeout --foreground --signal=TERM --kill-after=5s 300s gxc {{ gerbil_test_runtime_options }} -exe -o "{{ agentic_ai_lab_gerbil_path }}/bin/progress-watch" packages/automation/progress-watch.ss
