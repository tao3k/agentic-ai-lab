;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later
(import :std/test
        (only-in "../../../qualification/testing/qualification.ss"
                 macos-qualification-timing?)
        (only-in :clan/poo/object .get .cc .o)
        (only-in :std/source this-source-file)
        (only-in :std/io/tempfile call-with-temporary-directory)
        (only-in :std/misc/ports read-all-as-u8vector)
        (only-in :std/crypto/digest sha256)
        (only-in :tao3k/yuanxu/ops/interface Ops)
        (only-in :tao3k/yuanxu/ops/func run-script)
        (only-in :tao3k/yuanxu/ops/progress execution-progress!)
        (only-in :tao3k/yuanxu/observability/testing-script make-compiler-progress-reader)
        (only-in :tao3k/yuanxu/module-system/source/observations module-source-read)
        (only-in :tao3k/yuanxu/module-system/building/products artifact-files)
        (only-in "../../../qualification/yuanxu-build-events.ss" compile-events))
(export yuanxu-context-memory-downstream-test)

(def (copy-source from to)
  (if (eq? (file-info-type (file-info from)) 'directory)
    (begin
      (create-directory to)
      (for-each (lambda (name) (copy-source (path-expand name from) (path-expand name to)))
                (directory-files from)))
    (copy-file from to)))

(def (rewrite path old new)
  (def text (module-source-read path))
  (def at (string-contains text old))
  (unless at (error "Context fixture declaration missing" path old))
  (call-with-output-file (list path: path truncate: #t)
    (lambda (out)
      (display (substring text 0 at) out)
      (display new out)
      (display (substring text (+ at (string-length old)) (string-length text)) out))))

(def (product-digests targets library)
  (map (lambda (path) (cons path (sha256 (call-with-input-file path read-all-as-u8vector))))
       (list-sort string<? (artifact-files (map string->symbol targets) library))))

(def base-compile-targets
  '("tao3k/agentic-ai-lab/modules/ai-agentic-context/config"
    "tao3k/agentic-ai-lab/modules/ai-agentic-context/func"
    "tao3k/agentic-ai-lab/modules/ai-agentic-context/funs-anchors"
    "tao3k/agentic-ai-lab/modules/ai-agentic-context/funs-assembly-pipeline"
    "tao3k/agentic-ai-lab/modules/ai-agentic-context/funs-delta"
    "tao3k/agentic-ai-lab/modules/ai-agentic-context/funs-epistemic-consolidation"
    "tao3k/agentic-ai-lab/modules/ai-agentic-context/funs-features"
    "tao3k/agentic-ai-lab/modules/ai-agentic-context/funs-governance-graph"
    "tao3k/agentic-ai-lab/modules/ai-agentic-context/funs-org-elements-gql"
    "tao3k/agentic-ai-lab/modules/ai-agentic-context/funs-org-elements-projection"
    "tao3k/agentic-ai-lab/modules/ai-agentic-context/funs-org-progressive-render"
    "tao3k/agentic-ai-lab/modules/ai-agentic-context/funs-org-progressive-rules"
    "tao3k/agentic-ai-lab/modules/ai-agentic-context/funs-org-properties"
    "tao3k/agentic-ai-lab/modules/ai-agentic-context/funs-org-repair"
    "tao3k/agentic-ai-lab/modules/ai-agentic-context/funs-projection"
    "tao3k/agentic-ai-lab/modules/ai-agentic-context/funs-scope"
    "tao3k/agentic-ai-lab/modules/ai-agentic-context/funs-session"
    "tao3k/agentic-ai-lab/modules/ai-agentic-context/funs-subtree-mediation"
    "tao3k/agentic-ai-lab/modules/ai-agentic-context/funs-temporal"
    "tao3k/agentic-ai-lab/modules/ai-agentic-context/funs-trust-lattice"
    "tao3k/agentic-ai-lab/modules/ai-agentic-context/governance-host"
    "tao3k/agentic-ai-lab/modules/ai-agentic-context/interface"
    "tao3k/agentic-ai-lab/modules/ai-agentic-context/objects"
    "tao3k/agentic-ai-lab/modules/ai-agentic-context/org-contract/descendants"
    "tao3k/agentic-ai-lab/modules/ai-agentic-context/org-contract/doc-ast"
    "tao3k/agentic-ai-lab/modules/ai-agentic-context/org-contract/elements"
    "tao3k/agentic-ai-lab/modules/ai-agentic-context/org-contract/inline-rules"
    "tao3k/agentic-ai-lab/modules/ai-agentic-context/org-contract/layers"
    "tao3k/agentic-ai-lab/modules/ai-agentic-context/org-contract/paths"
    "tao3k/agentic-ai-lab/modules/ai-agentic-context/org-contract/schemas"
    "tao3k/agentic-ai-lab/modules/ai-agentic-context/prototypes"
    "tao3k/agentic-ai-lab/modules/ai-agentic-context/query-provider"
    "tao3k/agentic-ai-lab/modules/ai-agentic-context/recovery-observation"
    "tao3k/agentic-ai-lab/modules/ai-agentic-context/types"
    "tao3k/agentic-ai-lab/modules/ai-agentic-context/use-host"
    "tao3k/agentic-ai-lab/modules/governance/policy/authorized-effect-token"
    "tao3k/agentic-ai-lab/modules/governance/policy/strict-mediation"
    "tao3k/agentic-ai-lab/modules/query/contracts"
    "tao3k/agentic-ai-lab/modules/query/func"
    "tao3k/agentic-ai-lab/modules/query/gql"
    "tao3k/agentic-ai-lab/modules/query/languages"
    "tao3k/agentic-ai-lab/modules/query/objects"
    "tao3k/agentic-ai-lab/modules/query/orgize-source"
    "tao3k/agentic-ai-lab/modules/query/prototypes"
    "tao3k/agentic-ai-lab/modules/query/results/func"
    "tao3k/agentic-ai-lab/modules/query/results/objects"
    "tao3k/agentic-ai-lab/modules/query/results/types"
    "tao3k/agentic-ai-lab/modules/query/scheme-graph"
    "tao3k/agentic-ai-lab/modules/query/scheme-select"
    "tao3k/agentic-ai-lab/modules/query/semantic/org-native-projection-scan"
    "tao3k/agentic-ai-lab/modules/query/semantic/org-native-scan"
    "tao3k/agentic-ai-lab/modules/query/semantic/orgize-source-interface"
    "tao3k/agentic-ai-lab/modules/query/types"
    "tao3k/agentic-ai-lab/modules/temporal-causality/evaluator/positive-proof"
    "tao3k/agentic-ai-lab/modules/temporal-causality/revisions/func"
    "tao3k/agentic-ai-lab/modules/temporal-causality/revisions/interface"
    "tao3k/agentic-ai-lab/modules/temporal-causality/revisions/objects"
    "tao3k/agentic-ai-lab/modules/temporal-causality/revisions/types"
    "tao3k/agentic-ai-lab/modules/temporal-causality/runtime/change-feed"
    "tao3k/agentic-ai-lab/modules/temporal-causality/time/func"
    "tao3k/agentic-ai-lab/modules/temporal-causality/time/objects"
    "tao3k/agentic-ai-lab/modules/temporal-causality/time/types"
    "tao3k/agentic-ai-lab/modules/temporal-causality/truth-maintenance/func"
    "tao3k/agentic-ai-lab/modules/temporal-causality/truth-maintenance/support/func"
    "tao3k/agentic-ai-lab/modules/temporal-causality/truth-maintenance/support/interface"
    "tao3k/agentic-ai-lab/modules/temporal-causality/truth-maintenance/support/objects"
    "tao3k/agentic-ai-lab/modules/temporal-causality/truth-maintenance/support/policy"
    "tao3k/agentic-ai-lab/modules/temporal-causality/truth-maintenance/support/policy-host"
    "tao3k/agentic-ai-lab/modules/temporal-causality/truth-maintenance/support/types"
    "tao3k/agentic-ai-lab/modules/temporal-causality/truth-maintenance/types"
    "yuanxu-context-consumer/init"
    "yuanxu-context-consumer/main"
    "yuanxu-context-consumer/modules/review/config"
    "yuanxu-context-consumer/modules/review/interface"
    "yuanxu-context-consumer/modules/review/objects"
    "yuanxu-context-consumer/modules/review/types"))

(def memory-compile-targets
  (append
    (map (cut string-append "tao3k/agentic-ai-lab/modules/ai-agentic-context/features/memory/" <>)
         '("config" "func" "interface" "objects" "objects-builtin" "objects-catalog" "objects-core"
           "objects-durable" "objects-handoff" "objects-validation" "org-selection"
           "session-selection" "syntax"))
    '("tao3k/agentic-ai-lab/modules/durable/config"
      "tao3k/agentic-ai-lab/modules/durable/func"
      "tao3k/agentic-ai-lab/modules/durable/interface"
      "tao3k/agentic-ai-lab/modules/durable/objects"
      "tao3k/agentic-ai-lab/modules/durable/policy"
      "tao3k/agentic-ai-lab/modules/durable/types"
      "tao3k/agentic-ai-lab/modules/durable/work"
      "tao3k/agentic-ai-lab/modules/durable/work/claims-engine"
      "tao3k/agentic-ai-lab/modules/durable/work/contracts"
      "tao3k/agentic-ai-lab/modules/durable/work/detour-engine"
      "tao3k/agentic-ai-lab/modules/durable/work/entities"
      "tao3k/agentic-ai-lab/modules/durable/work/scheduler"
      "tao3k/agentic-ai-lab/modules/funflow/durable-dag"
      "tao3k/agentic-ai-lab/modules/funflow/durable-dag-effects"
      "tao3k/agentic-ai-lab/modules/governance/policy/recovery-decision"
      "tao3k/agentic-ai-lab/modules/module-authoring/module-config-syntax"
      "tao3k/agentic-ai-lab/modules/session/durable-policy"
      "tao3k/agentic-ai-lab/modules/session/objects-core"
      "tao3k/agentic-ai-lab/modules/session/transform-support/memory-intent"
      "tao3k/agentic-ai-lab/modules/temporal-causality/runtime/durable-journal"
      "tao3k/agentic-ai-lab/modules/workflow/runtime/scheme-wire")))

(def yuanxu-context-memory-downstream-test
  (test-suite "Agentic Context Memory in an independent Gerbil package"
    (test-case "selected scope and compiler closure agree through enable, refinement and withdrawal"
      (def lab (path-normalize (path-expand "../../../.." (path-directory (this-source-file)))))
      (def fixture (path-expand "t/qualification/yuanxu-context-consumer" lab))
      (def packages (path-expand "pkg" (gerbil-path)))
      (def installed-lab (path-expand "github.com/tao3k/agentic-ai-lab" packages))
      (unless (and (file-exists? installed-lab)
                   (let ((actual (file-info installed-lab)) (expected (file-info lab)))
                     (and (= (file-info-device actual) (file-info-device expected))
                          (= (file-info-inode actual) (file-info-inode expected)))))
        (error "install the Lab package under test before running the downstream acceptance" lab installed-lab))
      (def prerequisites (load-path))
      (def runtime-options (getenv "GAMBOPT"))
      (def completed 0)
      (call-with-temporary-directory "lab-context-memory-"
        (lambda (temporary)
          (def (state name flag)
            (def directory (path-expand name temporary))
            (def source (path-expand "source" directory))
            (def prefix (path-expand "prefix" directory))
            (create-directory* (path-expand "lib" prefix))
            ;; Reuse Gerbil's installed package set. Only the source fixture
            ;; and generated products belong to this downstream environment.
            (create-symbolic-link packages (path-expand "pkg" prefix))
            (copy-source fixture source)
            ;; The fixture lives in Lab. Preserve that source window when
            ;; copying its consumer into an independent build directory.
            (def init (path-expand "init.ss" source))
            (def context "modules/ai-agentic-context")
            (def relative (object->string (string-append "../../../" context)))
            (def absolute (object->string (path-expand context lab)))
            (rewrite init relative absolute)
            (rewrite init relative absolute)
            (rewrite init " +memory" flag)
            (.o name source prefix library: (path-expand "lib" prefix)))
          (def (action state command)
            (def started (real-time))
            (def build? (or (equal? (car command) "gerbil") (equal? command '("gxi" "build.ss" "clean"))))
            (displayln "LAB-CONTEXT-ACTION enter state=" (.get state name) " command=" command
                       " at=" started " epoch=" (time->seconds (current-time)))
            (force-output)
            (def result
              (run-script
                (.cc (.get Ops prototypes Script)
                  ;; Wall-clock build budget widened 120->240 for v0.19 typed-gerbil ~1.scm C-codegen volume (tao3k/gerbil#26); idle-timeout stays 60s.
                  command: command directory: (.get state source) timeout: (and (not (macos-qualification-timing?)) 240)
                  idle-timeout: (and (not (macos-qualification-timing?)) 60)
                  progress: make-compiler-progress-reader
                  environment: (.o GERBIL_PATH: (.get state prefix) GAMBOPT: runtime-options
                    GERBIL_BUILD_VERBOSE: (if build? "2" "0")
                    GERBIL_LOADPATH: (string-join (cons (.get state library) prerequisites) ":")))
                '() output-port: (current-error-port)))
            (def output (.get result output))
            (when (ormap (cut string-contains output <>)
                         '("*** ERROR" "ERROR CASE" "ERROR CHECK" "ERROR HARNESS" "Heap overflow" "Stack overflow"))
              (error "Context downstream action failed" command output))
            (set! completed (1+ completed))
            (execution-progress! 'lab-context-memory-actions completed)
            (displayln "LAB-CONTEXT-ACTION return state=" (.get state name) " command=" command
                       " seconds=" (- (real-time) started) " process=" (.get result seconds)
                       " epoch=" (time->seconds (current-time)))
            (force-output)
            output)
          (def (build! state (operation "build"))
            ;; gerbil clean delegates to this exact script and operation.
            ;; Keep the native cleaner and its independent exit without the extra package process.
            (def command (if (equal? operation "clean") '("gxi" "build.ss" "clean")
                             (list "gerbil" operation)))
            (def output (action state command))
            (check-equal? (and (string-contains output "BUILD-STAGE main return") #t) #t)
            (check-equal? (string-contains output "scope-factory") #f)
            (compile-events output))
          (def (use! state name)
            (check-equal?
              (and (string-contains (action state (list "gxi" "use.ss" name))
                                    (string-append "LAB-CONTEXT-USE-OK mode=" name)) #t) #t))
          (def base (state "base" ""))
          (def enabled (state "enabled" " +memory"))
          (def withdrawn (state "withdrawn" " -memory"))
          (def memory-prefix "tao3k/agentic-ai-lab/modules/ai-agentic-context/features/memory/")
          (def base-targets (build! base))
          (check-equal? base-targets base-compile-targets)
          (def enabled-targets (build! enabled))
          (check-equal?
            (member "tao3k/agentic-ai-lab/modules/workflow/scenario/configuration/selection-policy"
                    enabled-targets)
            #f)
          (check-equal?
            (filter (cut string-prefix? (string-append memory-prefix "durable/") <>)
                    enabled-targets)
            '())
          ;; Exact lists also reject duplicate dispatch and equal-count substitutions.
          (check-equal? enabled-targets
            (list-sort string<? (append base-compile-targets memory-compile-targets)))
          (def withdrawn-targets (build! withdrawn))
          (def added (filter (lambda (target) (not (member target base-targets))) enabled-targets))
          (check-equal? base-targets withdrawn-targets)
          (check-equal? (artifact-files (map string->symbol added) (.get withdrawn library) #f) '())
          (def enabled-products (product-digests enabled-targets (.get enabled library)))
          (check-equal? (pair? enabled-products) #t)
          (use! base "base")
          (use! enabled "enabled")
          (use! withdrawn "withdrawn")
          (check-equal? (build! enabled) '())
          (check-equal? (build! withdrawn "clean") '())
          (check-equal? (artifact-files (map string->symbol withdrawn-targets) (.get withdrawn library) #f) '())
          (def refused (state "refused" " +memory"))
          (rewrite (path-expand "modules/review/objects.ss" (.get refused source))
                   "config: (.o (:: @ (.get scope config)) review: #t)"
                   "profile: (.o accepted?: #t feature-ids: '(ai-agentic-context/core))")
          (check-equal? (and (string-contains (action refused '("gxi" "refuse.ss"))
                                              "LAB-CONTEXT-REFUSAL-OK owner=ai-agentic-context feature=memory") #t) #t)
          (check-equal? (product-digests enabled-targets (.get enabled library)) enabled-products)
          (displayln "LAB-CONTEXT-MEMORY-DOWNSTREAM-OK base=" (length base-targets)
                     " enabled=" (length enabled-targets) " exclusive=" (length added)
                     " withdrawn=" (length withdrawn-targets) " hot=0 clean-isolation=ok scopes-during-build=0"))))))
