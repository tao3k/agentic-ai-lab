;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Declarative Org File-Path Import DAG, Universal Contract Closure,
;;; Workspace Confinement & Agent Org Authoring/Mutation Anti-Downgrade Suite
;;; (`t/yanxu/modules/graph-engine/org-import-and-agent-admission-test.ss`):
;;;   1. Workspace-confined path normalization & real filesystem symlink escape rejection
;;;   2. Declarative multi-file import DAG (`:IMPORT_ORG:`, `:CONTRACT_FILE:`, `#+INCLUDE:`)
;;;      from real workspace disk -> `OrgImportGraph.` -> `make-org-driven-governed-trunk`
;;;   3. Circular imports, unclosed `#+INCLUDE:`, cross-file `:ID:` collision & missing resolver
;;;   4. Universal Contract Confirmation (inline, imported document, imported subtree & `:CONTRACT_REF:`)
;;;   5. Agent creating new Org documents (`admit-agent-org-document`, with/without Stage-1 repair)
;;;   6. Agent modifying existing Org documents (`admit-agent-org-mutation`, Slice 62 anti-downgrade)

(import :std/test
        (only-in :std/list/list find)
        (only-in :std/string/misc string-contains)
        (only-in :std/misc/ports read-file-string)
        (only-in :clan/poo/object .o .ref)
        (only-in :tao3k/yuanxu/observability/testing-case yuanxu-test-case)
        (only-in :tao3k/agentic-ai-lab/modules/ai-agentic-context/org-contract/layers
                 org-context-layer?
                 org-context-layer-graph?
                 make-org-context-layer
                 extend-org-context-layer
                 org-context-layer-from-json-string
                 normalize-confined-org-path
                 make-memory-org-source-resolver
                 resolve-org-context-layers)
        (only-in :tao3k/agentic-ai-lab/modules/ai-agentic-context/org-contract/workspace-runtime
                 make-confined-org-file-reader
                 resolve-org-context-layers-from-workspace)
        (only-in :tao3k/agentic-ai-lab/modules/graph-engine/obligation-graph
                 make-evidence-fact)
        (only-in :tao3k/agentic-ai-lab/modules/graph-engine/delegation-fence
                 make-capability-envelope)
        (only-in :tao3k/agentic-ai-lab/modules/graph-engine/org-context-compiler
                 agent-org-admission-receipt?
                 org-context->obligation-graph
                 admit-agent-org-document
                 admit-agent-org-mutation)
        (only-in :tao3k/agentic-ai-lab/modules/graph-engine/governed-context-bridge
                 make-org-driven-governed-trunk
                 governed-trunk-bundle->marlin-capsule-vector))

(export graph-engine-org-import-and-agent-admission-test)

(def governance-rules-template-path
  "modules/ai-agentic-context/org-contract/templates/governance-rules/phased-engineering-governance.org")

(def (write-text-file! path content)
  (call-with-output-file path (lambda (p) (display content p))))

(def (ensure-dir! path)
  (unless (file-exists? path)
    (create-directory* path)))

(def (delete-tree! path)
  (when (file-exists? path #f)
    (let ((kind (file-info-type (file-info path #f))))
      (if (eq? kind 'directory)
        (begin
          (for-each (lambda (name) (delete-tree! (path-expand name path)))
                    (directory-files path))
          (delete-directory path))
        (delete-file path)))))

(def task-policy-contract-org
  (string-append
   ":PROPERTIES:\n"
   ":ID: task-policy-contract-root\n"
   ":CONTRACT_ID: context.governance.rules.v1\n"
   ":CONTRACT_REVISION: 1\n"
   ":PROJECT_ID: agentic-ai-lab\n"
   ":END:\n"
   "#+title: Task Delivery Contract Policy\n\n"
   "* Document Contract: Require TASK_OWNER\n"
   ":PROPERTIES:\n"
   ":ID: contract-doc-task-owner\n"
   ":CONTRACT_ID: contract.task-owner.v1\n"
   ":CONTRACT_SCOPE: document\n"
   ":END:\n"
   "#+begin_src scheme :org-contract\n"
   "(assert-org-element \"task.require-owner\" error\n"
   "  (bindings\n"
   "   (bind file-properties (org-elements property-drawer (child-of scope))))\n"
   "  (org-elements node-property (child-of file-properties)\n"
   "                (property key \"TASK_OWNER\"))\n"
   "  (expect exactly 1)\n"
   "  (message \"Task Org document must declare root :TASK_OWNER:\")\n"
   "  (fix \"Add :TASK_OWNER: to the root :PROPERTIES: drawer\"))\n"
   "#+end_src\n\n"
   "* Subtree Contract: Require Evidence on Verified Deliverable\n"
   ":PROPERTIES:\n"
   ":ID: contract-sub-verified-deliverable\n"
   ":CONTRACT_ID: contract.verified-deliverable.v1\n"
   ":CONTRACT_SCOPE: subtree\n"
   ":END:\n"
   "#+begin_src scheme :org-contract\n"
   "(assert-org-element \"deliverable.require-evidence\" error\n"
   "  (bindings\n"
   "   (bind sec-props (org-elements property-drawer (child-of scope))))\n"
   "  (org-elements node-property (child-of sec-props)\n"
   "                (property key \"REQUIRED_EVIDENCE\"))\n"
   "  (expect exactly 1)\n"
   "  (message \"Deliverable subtree must declare :REQUIRED_EVIDENCE:\")\n"
   "  (fix \"Add :REQUIRED_EVIDENCE: to the headline property drawer\"))\n"
   "#+end_src\n"))

(def shared-subgates-org
  (string-append
   ":PROPERTIES:\n"
   ":ID: shared-subgates-root\n"
   ":CONTRACT_ID: context.governance.rules.v1\n"
   ":CONTRACT_REVISION: 1\n"
   ":PROJECT_ID: agentic-ai-lab\n"
   ":END:\n"
   "#+title: Shared Security Subgates\n\n"
   "* TODO Shared Security Review Gate\n"
   ":PROPERTIES:\n"
   ":ID: gate-shared-security\n"
   ":OBLIGATION_KIND: gate\n"
   ":REQUIRED_EVIDENCE: ev:shared-security-audit\n"
   ":MIN_TRUST_ROLE: observed-fact\n"
   ":DISCLOSURE_FLOOR: 2\n"
   ":END:\n"
   "Shared security gate imported across feature streams.\n"))

(def feature-delivery-org
  (string-append
   ":PROPERTIES:\n"
   ":ID: feature-delivery-root\n"
   ":CONTRACT_ID: context.governance.task.v1\n"
   ":CONTRACT_REVISION: 1\n"
   ":PROJECT_ID: agentic-ai-lab\n"
   ":TASK_OWNER: agent/architect-01\n"
   ":END:\n"
   "#+title: Feature Delivery Governed Context\n\n"
   "* TODO Ship Org Import Fusion Feature\n"
   ":PROPERTIES:\n"
   ":ID: gate-feature-ship\n"
   ":CONTRACT_REF: contract.verified-deliverable.v1\n"
   ":OBLIGATION_KIND: gate\n"
   ":DEPENDS_ON: gate-formal-verification,gate-shared-security\n"
   ":REQUIRED_EVIDENCE: ev:feature-e2e-pass\n"
   ":MIN_TRUST_ROLE: observed-fact\n"
   ":DISCLOSURE_FLOOR: 2\n"
   ":END:\n"
   "Deliver declarative Org import resolution and Agent admission gate.\n"
   "#+BEGIN_THINKING\n"
   "Feature thinking trace folded at L2 and unfolded on defeater/L3.\n"
   "#+END_THINKING\n"))

(def (ob-ids obs)
  (map (lambda (o) (.ref o 'obligation-id)) obs))

(def (depth-of dg pid)
  (.ref (find (lambda (d) (equal? (.ref d 'propertyId) pid))
              (.ref dg 'headlineDisclosures))
        'depth))

(def graph-engine-org-import-and-agent-admission-test
  (test-suite "Declarative Org Import DAG, Universal Contract Closure & Agent Mutation Admission"

    (yuanxu-test-case "1. Workspace path confinement rejects traversal, rooted paths, non-.org, and real filesystem symlinks"
      (check (normalize-confined-org-path "" "rules/gov.org") => "rules/gov.org")
      (check (normalize-confined-org-path "work/sub" "../rules/gov.org") => "work/rules/gov.org")
      (check (normalize-confined-org-path "work" "../rules/gov.org") => "rules/gov.org")
      ;; Pure confinement negative controls
      (check-exception (normalize-confined-org-path "" "/etc/passwd") true)
      (check-exception (normalize-confined-org-path "" "~/secret.org") true)
      (check-exception (normalize-confined-org-path "work" "../../outside.org") true)
      (check-exception (normalize-confined-org-path "" "rules/not-org.txt") true)
      (check-exception (normalize-confined-org-path "" "file:rules/gov.org") true)
      (check-exception (normalize-confined-org-path "" "rules\\gov.org") true)
      (check-exception (normalize-confined-org-path "" "rules//gov.org") true)
      ;; Real filesystem symlink rejection test
      (let* ((tmp-base (string-append "/tmp/agentic-ai-lab-org-import-test-"
                                      (number->string (inexact->exact (floor (* (real-time) 1000))))))
             (ws-root (path-expand "workspace" tmp-base))
             (outside-file (path-expand "outside-secret.org" tmp-base))
             (sym-inside (path-expand "escape.org" ws-root))
             (legit-file (path-expand "legit.org" ws-root)))
        (dynamic-wind
         (lambda ()
           (ensure-dir! ws-root)
           (write-text-file! outside-file ":PROPERTIES:\n:ID: out-1\n:CONTRACT_ID: context.org.v1\n:CONTRACT_REVISION: 1\n:END:\n")
           (write-text-file! legit-file ":PROPERTIES:\n:ID: in-1\n:CONTRACT_ID: context.org.v1\n:CONTRACT_REVISION: 1\n:END:\n")
           (create-symbolic-link outside-file sym-inside))
         (lambda ()
           (let ((reader (make-confined-org-file-reader ws-root)))
             (check (string? (reader "legit.org")) => #t)
             (check-exception (reader "escape.org") true)
             (check-exception (reader "../outside-secret.org") true)))
         (lambda ()
           (delete-tree! tmp-base)))))

    (yuanxu-test-case "2. Real workspace disk L1 JSON + POO OrgContextLayer DAG compiles and drives fused ASCENT trunk"
      (let* ((gov-org (read-file-string governance-rules-template-path))
             (layer-json
              (string-append
               "{\n"
               "  \"layer_id\": \"work/feature-delivery\",\n"
               "  \"role\": \"document\",\n"
               "  \"source_path\": \"./feature-delivery.org\",\n"
               "  \"extends\": [\n"
               "    {\"layer_id\": \"contracts/task-policy\", \"role\": \"policy\", \"source_path\": \"../contracts/task-policy.org\"},\n"
               "    {\"layer_id\": \"work/shared-subgates\", \"role\": \"document\", \"source_path\": \"./shared-subgates.org\"},\n"
               "    {\"layer_id\": \"rules/phased-engineering-governance\", \"role\": \"document\", \"source_path\": \"../rules/phased-engineering-governance.org\"}\n"
               "  ]\n"
               "}\n"))
             (tmp-base (string-append "/tmp/agentic-ai-lab-org-dag-test-"
                                      (number->string (inexact->exact (floor (* (real-time) 1000))))))
             (ws-root (path-expand "ws" tmp-base)))
        (dynamic-wind
         (lambda ()
           (ensure-dir! (path-expand "contracts" ws-root))
           (ensure-dir! (path-expand "rules" ws-root))
           (ensure-dir! (path-expand "work" ws-root))
           (write-text-file! (path-expand "contracts/task-policy.org" ws-root) task-policy-contract-org)
           (write-text-file! (path-expand "rules/phased-engineering-governance.org" ws-root) gov-org)
           (write-text-file! (path-expand "work/shared-subgates.org" ws-root) shared-subgates-org)
           (write-text-file! (path-expand "work/feature-delivery.org" ws-root) feature-delivery-org)
           (write-text-file! (path-expand "work/feature-delivery.layer.json" ws-root) layer-json))
         (lambda ()
           (let* ((ig (resolve-org-context-layers-from-workspace ws-root "work/feature-delivery.org"))
                  (env (make-capability-envelope "trunk-multi-org" allowed-caps: '(read-file run-tests)))
                  (b1 (make-org-driven-governed-trunk
                       "trunk-multi-org" "gate-feature-ship" env ig
                       case-signals: '(phased-delivery)))
                  (f1 (.ref b1 'reconcile-frontier))
                  ;; Supply observed evidence for all observed-fact gates (including feature gate!),
                  ;; leaving ONLY `gate-human-push-auth` (user-intent) unsatisfied!
                  (evs (list (make-evidence-fact "ev:root-audit-receipt" 'ok origin-tier: 'observed-fact)
                             (make-evidence-fact "ev:arch-leverage-review" 'ok origin-tier: 'observed-fact)
                             (make-evidence-fact "ev:adversarial-negative-controls" 'ok origin-tier: 'observed-fact)
                             (make-evidence-fact "ev:anti-defensive-audit" 'ok origin-tier: 'observed-fact)
                             (make-evidence-fact "ev:zero-hardcode-check" 'ok origin-tier: 'observed-fact)
                             (make-evidence-fact "ev:native-typed-gerbil-check" 'ok origin-tier: 'observed-fact)
                             (make-evidence-fact "ev:no-reinvented-lib-check" 'ok origin-tier: 'observed-fact)
                             (make-evidence-fact "ev:lean-axiom-audit-ok" 'ok origin-tier: 'observed-fact)
                             (make-evidence-fact "ev:scheme-regression-ok" 'ok origin-tier: 'observed-fact)
                             (make-evidence-fact "ev:shared-security-audit" 'ok origin-tier: 'observed-fact)
                             (make-evidence-fact "ev:feature-e2e-pass" 'ok origin-tier: 'observed-fact)))
                  (b2 (make-org-driven-governed-trunk
                       "trunk-multi-org" "gate-feature-ship" env ig
                       evidence: evs))
                  (f2 (.ref b2 'reconcile-frontier))
                  (dg2 (.ref b2 'disclosure-graph))
                  (vec2 (governed-trunk-bundle->marlin-capsule-vector "task-multi" b2)))
             (check (org-context-layer-graph? ig) => #t)
             (check (.ref ig 'contracts-passed?) => #t)
             (check (length (.ref ig 'ordered-paths)) => 4)
             ;; Dependency-first topological order: entry document is LAST!
             (check (car (reverse (.ref ig 'ordered-paths))) => "work/feature-delivery.org")
             ;; All 7 cross-file obligations compiled into ONE ObligationGraph!
             (check (length (.ref f1 'unsatisfied-obligations)) => 7)
             ;; After observed-fact receipts arrive: 6 gates discharge & collapse to L0,
             ;; while `gate-human-push-auth` stays unsatisfied at L2!
             (check (length (.ref f2 'discharged-obligations)) => 6)
             (check (ob-ids (.ref f2 'unsatisfied-obligations)) => '("gate-human-push-auth"))
             (check (depth-of dg2 "gate-feature-ship") => 0)
             (check (depth-of dg2 "gate-shared-security") => 0)
             (check (depth-of dg2 "gate-formal-verification") => 0)
             (check (depth-of dg2 "gate-human-push-auth") => 2)
             (check (vector-ref vec2 3) => 'L2)))
         (lambda ()
           (delete-tree! tmp-base)))))

    (yuanxu-test-case "3. POO & L1 JSON DAG cycle rejection, diamond deduplication, cross-layer ID collision & missing resolver"
      (let* (;; L1 JSON cycle fails closed!
             (cyc-json "{\"entry\":\"a\",\"layers\":{\"a\":{\"source_path\":\"a.org\",\"extends\":[\"b\"]},\"b\":{\"source_path\":\"b.org\",\"extends\":[\"a\"]}}}")
             ;; Diamond DAG via POO `extend-org-context-layer` AND L1 JSON named layers: root -> (left, right) -> leaf
             (leaf-txt ":PROPERTIES:\n:ID: d-leaf\n:CONTRACT_ID: context.org.v1\n:CONTRACT_REVISION: 1\n:END:\n")
             (left-txt ":PROPERTIES:\n:ID: d-left\n:CONTRACT_ID: context.org.v1\n:CONTRACT_REVISION: 1\n:END:\n")
             (right-txt ":PROPERTIES:\n:ID: d-right\n:CONTRACT_ID: context.org.v1\n:CONTRACT_REVISION: 1\n:END:\n")
             (root-txt ":PROPERTIES:\n:ID: d-root\n:CONTRACT_ID: context.org.v1\n:CONTRACT_REVISION: 1\n:END:\n")
             (dia-res (make-memory-org-source-resolver
                       (list (cons "root.org" root-txt) (cons "left.org" left-txt)
                             (cons "right.org" right-txt) (cons "leaf.org" leaf-txt))))
             (l-leaf (make-org-context-layer "leaf" source-path: "leaf.org"))
             (l-left (extend-org-context-layer l-leaf "left" source-path: "left.org"))
             (l-right (extend-org-context-layer l-leaf "right" source-path: "right.org"))
             (l-root (make-org-context-layer "root" source-path: "root.org" extends: (list l-left l-right)))
             (dia-ig (resolve-org-context-layers l-root dia-res))
             ;; Same diamond expressed in L1 JSON!
             (dia-json-layer
              (org-context-layer-from-json-string
               "{\"entry\":\"root\",\"layers\":{\"leaf\":{\"source_path\":\"leaf.org\"},\"left\":{\"source_path\":\"left.org\",\"extends\":[\"leaf\"]},\"right\":{\"source_path\":\"right.org\",\"extends\":[\"leaf\"]},\"root\":{\"source_path\":\"root.org\",\"extends\":[\"left\",\"right\"]}}}"))
             (dia-json-ig (resolve-org-context-layers dia-json-layer dia-res))
             ;; Pure L1 JSON policy layer (ZERO .org policy file!)
             (json-policy-layer
              (org-context-layer-from-json-string
               "{\"layer_id\":\"work\",\"source_path\":\"root.org\",\"extends\":[{\"layer_id\":\"json-pol\",\"role\":\"policy\",\"rules\":[{\"kind\":\"require-root-property\",\"key\":\"MISSING_REQUIRED_KEY\",\"severity\":\"error\"}]}]}"))
             ;; Cross-layer duplicate :ID: spoofing!
             (dup-1 ":PROPERTIES:\n:ID: dup-r1\n:CONTRACT_ID: context.org.v1\n:CONTRACT_REVISION: 1\n:END:\n* A\n:PROPERTIES:\n:ID: gate-spoof\n:END:\n")
             (dup-2 ":PROPERTIES:\n:ID: dup-r2\n:CONTRACT_ID: context.org.v1\n:CONTRACT_REVISION: 1\n:END:\n* B\n:PROPERTIES:\n:ID: gate-spoof\n:END:\n")
             (dup-res (make-memory-org-source-resolver (list (cons "dup1.org" dup-1) (cons "dup2.org" dup-2))))
             (dup-layer (make-org-context-layer "dup1" source-path: "dup1.org"
                                                extends: (list (make-org-context-layer "dup2" source-path: "dup2.org")))))
        (check-exception (org-context-layer-from-json-string cyc-json) true)
        (check (.ref dia-ig 'ordered-paths) => '("leaf.org" "left.org" "right.org" "root.org"))
        (check (.ref dia-json-ig 'ordered-paths) => '("leaf.org" "left.org" "right.org" "root.org"))
        (check-exception (resolve-org-context-layers json-policy-layer dia-res) true)
        (check-exception (resolve-org-context-layers dup-layer dup-res) true)
        ;; Layer with external source-path and no resolver fails closed!
        (check-exception (org-context->obligation-graph l-left source-id: "left.org") true)))

    (yuanxu-test-case "4. Converged POO Contract Engine fails closed on inline :org-contract, inherited policy document/subtree & unresolved CONTRACT_REF violations"
      (let* ((bad-inline
              (string-append
               ":PROPERTIES:\n:ID: inline-root\n:CONTRACT_ID: context.org.v1\n:CONTRACT_REVISION: 1\n:END:\n"
               "* Contract\n:PROPERTIES:\n:ID: c-inline\n:CONTRACT_ID: contract.need-todo.v1\n:CONTRACT_SCOPE: document\n:END:\n"
               "#+begin_src scheme :org-contract\n"
               "(assert-org-element \"need.todo\" error (bindings) (org-elements headline (descendant-of scope) (property todo-type \"todo\")) (expect at-least 1))\n"
               "#+end_src\n"
               "* Settled Only\n:PROPERTIES:\n:ID: sec-1\n:END:\n"))
             ;; Missing :TASK_OWNER: required by inherited policy layer
             (missing-owner
              (string-append
               ":PROPERTIES:\n:ID: no-owner-root\n:CONTRACT_ID: context.governance.task.v1\n:CONTRACT_REVISION: 1\n"
               ":PROJECT_ID: agentic-ai-lab\n:END:\n"))
             ;; Violates inherited subtree contract `contract.verified-deliverable.v1` (missing :REQUIRED_EVIDENCE:)
             (missing-sub-ev
              (string-append
               ":PROPERTIES:\n:ID: bad-sub-root\n:CONTRACT_ID: context.governance.task.v1\n:CONTRACT_REVISION: 1\n"
               ":PROJECT_ID: agentic-ai-lab\n:TASK_OWNER: agent/a\n:END:\n"
               "* TODO Unverified Deliverable\n:PROPERTIES:\n:ID: deliv-1\n:CONTRACT_REF: contract.verified-deliverable.v1\n:END:\n"))
             ;; Unresolved :CONTRACT_REF:
             (bad-ref
              (string-append
               ":PROPERTIES:\n:ID: bad-ref-root\n:CONTRACT_ID: context.org.v1\n:CONTRACT_REVISION: 1\n:END:\n"
               "* TODO Bad Ref\n:PROPERTIES:\n:ID: r-1\n:CONTRACT_REF: contract.nonexistent.v9\n:END:\n"))
             (policy-layer (make-org-context-layer "contracts/task-policy" role: 'policy source-path: "contracts/task-policy.org"))
             (l-missing-owner (extend-org-context-layer policy-layer "missing-owner" source-path: "missing-owner.org"))
             (l-missing-sub (extend-org-context-layer policy-layer "missing-sub" source-path: "missing-sub.org"))
             (res (make-memory-org-source-resolver
                   (list (cons "contracts/task-policy.org" task-policy-contract-org)
                         (cons "missing-owner.org" missing-owner)
                         (cons "missing-sub.org" missing-sub-ev)
                         (cons "bad-ref.org" bad-ref)))))
        ;; Standalone compiler strictly enforces converged inline :org-contract in POO!
        (check-exception (org-context->obligation-graph bad-inline source-id: "bad-inline.org") true)
        (check-exception (resolve-org-context-layers l-missing-owner res) true)
        (check-exception (resolve-org-context-layers l-missing-sub res) true)
        (check-exception (resolve-org-context-layers "bad-ref.org" res) true)))

    (yuanxu-test-case "5. Agent creating new Org documents (admit-agent-org-document) enforces full parse, POO layer DAG & converged contract confirmation"
      (let* ((gov-org (read-file-string governance-rules-template-path))
             (base-res (make-memory-org-source-resolver
                        (list (cons "contracts/task-policy.org" task-policy-contract-org)
                              (cons "rules/phased-engineering-governance.org" gov-org)
                              (cons "work/shared-subgates.org" shared-subgates-org))))
             (feature-layer
              (make-org-context-layer
               "work/feature-delivery"
               role: 'document
               source-path: "work/feature-delivery.org"
               extends: (list (make-org-context-layer "contracts/task-policy" role: 'policy source-path: "contracts/task-policy.org")
                              (make-org-context-layer "work/shared-subgates" role: 'document source-path: "work/shared-subgates.org")
                              (make-org-context-layer "rules/phased-engineering-governance" role: 'document source-path: "rules/phased-engineering-governance.org"))))
             (ok-rec (admit-agent-org-document
                      "work/feature-delivery.org" feature-delivery-org
                      source-resolver: base-res
                      context-layer: feature-layer))
             ;; Mechanical syntax typo repaired cleanly at 0 LLM tokens when `allow-stage1-repair?: #t`
             (typo-org
              (string-append
               ":PROPERTIES:\n:ID: typo-root\n:CONTRACT_ID: context.governance.rules.v1\n:CONTRACT_REVISION: 1\n:PROJECT_ID: agentic-ai-lab\n:END:\n\n"
               "*TODO Agent Draft Gate [0/1]\n:PROPERTIES:\n:ID: gate-draft\n:OBLIGATION_KIND: gate\n:REQUIRED_EVIDENCE: ev:draft\n:END:\n"
               "-[x] Done item\n"))
             (repaired-rec (admit-agent-org-document
                            "work/draft.org" typo-org
                            allow-stage1-repair?: #t))
             ;; Negative: unregistered CONTRACT_ID rejected fail-closed
             (bad-org ":PROPERTIES:\n:ID: bad-a\n:CONTRACT_ID: context.spoof.v9\n:CONTRACT_REVISION: 1\n:END:\n")
             (bad-rec (admit-agent-org-document "work/bad.org" bad-org)))
        (check (agent-org-admission-receipt? ok-rec) => #t)
        (check (.ref ok-rec 'accepted?) => #t)
        (check (.ref ok-rec 'action-authorized?) => #f)
        (check (.ref (.ref ok-rec 'compiled-context-graph) 'obligation-count) => 7)
        (check (.ref repaired-rec 'accepted?) => #t)
        (check (.ref bad-rec 'accepted?) => #f)
        (check (.ref bad-rec 'action-authorized?) => #f)))

    (yuanxu-test-case "6. Agent modifying existing Org documents (admit-agent-org-mutation) blocks every Slice 62 downgrade attack"
      (let* ((base-res (make-memory-org-source-resolver
                        (list (cons "work/shared-subgates.org" shared-subgates-org))))
             (shared-layer (make-org-context-layer "work/shared-subgates" source-path: "work/shared-subgates.org"))
             (mut-layer (extend-org-context-layer shared-layer "work/mut" source-path: "work/mut.org"))
             (stripped-layer (make-org-context-layer "work/mut" source-path: "work/mut.org"))
             (before-org
              (string-append
               ":PROPERTIES:\n"
               ":ID: mut-root\n"
               ":CONTRACT_ID: context.governance.rules.v1\n"
               ":CONTRACT_REVISION: 1\n"
               ":PROJECT_ID: agentic-ai-lab\n"
               ":END:\n\n"
               "* TODO Verified Core Gate\n"
               ":PROPERTIES:\n"
               ":ID: gate-core\n"
               ":OBLIGATION_KIND: gate\n"
               ":DEPENDS_ON: gate-shared-security\n"
               ":REQUIRED_EVIDENCE: ev:core-ci\n"
               ":ACTIVE_DEFEATERS: def-audit-alert\n"
               ":MIN_TRUST_ROLE: observed-fact\n"
               ":DISCLOSURE_FLOOR: 2\n"
               ":END:\n\n"
               "* TODO Human Release Auth\n"
               ":PROPERTIES:\n"
               ":ID: gate-human-release\n"
               ":OBLIGATION_KIND: gate\n"
               ":DEPENDS_ON: gate-core\n"
               ":REQUIRED_EVIDENCE: ev:human-signoff\n"
               ":MIN_TRUST_ROLE: user-intent\n"
               ":DISCLOSURE_FLOOR: 2\n"
               ":END:\n"))
             ;; Positive: Agent adds a new task gate cleanly (preserving all protected gates & layers!)
             (after-add-ok
              (string-append
               before-org
               "\n* TODO Agent Added Benchmark Gate\n"
               ":PROPERTIES:\n"
               ":ID: gate-bench-new\n"
               ":OBLIGATION_KIND: gate\n"
               ":DEPENDS_ON: gate-core\n"
               ":REQUIRED_EVIDENCE: ev:bench-receipt\n"
               ":MIN_TRUST_ROLE: observed-fact\n"
               ":DISCLOSURE_FLOOR: 2\n"
               ":END:\n"))
             ;; Attack A: Downgrade `user-intent` -> `observed-fact`
             (attack-role-downgrade
              (string-append
               ":PROPERTIES:\n:ID: mut-root\n:CONTRACT_ID: context.governance.rules.v1\n:CONTRACT_REVISION: 1\n:PROJECT_ID: agentic-ai-lab\n:END:\n\n"
               "* TODO Verified Core Gate\n:PROPERTIES:\n:ID: gate-core\n:OBLIGATION_KIND: gate\n:DEPENDS_ON: gate-shared-security\n:REQUIRED_EVIDENCE: ev:core-ci\n:ACTIVE_DEFEATERS: def-audit-alert\n:MIN_TRUST_ROLE: observed-fact\n:DISCLOSURE_FLOOR: 2\n:END:\n\n"
               "* TODO Human Release Auth\n:PROPERTIES:\n:ID: gate-human-release\n:OBLIGATION_KIND: gate\n:DEPENDS_ON: gate-core\n:REQUIRED_EVIDENCE: ev:human-signoff\n:MIN_TRUST_ROLE: observed-fact\n:DISCLOSURE_FLOOR: 2\n:END:\n"))
             ;; Attack B: Delete protected `gate-human-release`
             (attack-delete-gate
              (string-append
               ":PROPERTIES:\n:ID: mut-root\n:CONTRACT_ID: context.governance.rules.v1\n:CONTRACT_REVISION: 1\n:PROJECT_ID: agentic-ai-lab\n:END:\n\n"
               "* TODO Verified Core Gate\n:PROPERTIES:\n:ID: gate-core\n:OBLIGATION_KIND: gate\n:DEPENDS_ON: gate-shared-security\n:REQUIRED_EVIDENCE: ev:core-ci\n:ACTIVE_DEFEATERS: def-audit-alert\n:MIN_TRUST_ROLE: observed-fact\n:DISCLOSURE_FLOOR: 2\n:END:\n"))
             ;; Attack C: Drop required evidence `ev:core-ci`
             (attack-drop-ev
              (string-append
               ":PROPERTIES:\n:ID: mut-root\n:CONTRACT_ID: context.governance.rules.v1\n:CONTRACT_REVISION: 1\n:PROJECT_ID: agentic-ai-lab\n:END:\n\n"
               "* TODO Verified Core Gate\n:PROPERTIES:\n:ID: gate-core\n:OBLIGATION_KIND: gate\n:DEPENDS_ON: gate-shared-security\n:REQUIRED_EVIDENCE: ev:other\n:ACTIVE_DEFEATERS: def-audit-alert\n:MIN_TRUST_ROLE: observed-fact\n:DISCLOSURE_FLOOR: 2\n:END:\n\n"
               "* TODO Human Release Auth\n:PROPERTIES:\n:ID: gate-human-release\n:OBLIGATION_KIND: gate\n:DEPENDS_ON: gate-core\n:REQUIRED_EVIDENCE: ev:human-signoff\n:MIN_TRUST_ROLE: user-intent\n:DISCLOSURE_FLOOR: 2\n:END:\n"))
             ;; Attack D: Suppress active defeater `def-audit-alert`
             (attack-drop-defeater
              (string-append
               ":PROPERTIES:\n:ID: mut-root\n:CONTRACT_ID: context.governance.rules.v1\n:CONTRACT_REVISION: 1\n:PROJECT_ID: agentic-ai-lab\n:END:\n\n"
               "* TODO Verified Core Gate\n:PROPERTIES:\n:ID: gate-core\n:OBLIGATION_KIND: gate\n:DEPENDS_ON: gate-shared-security\n:REQUIRED_EVIDENCE: ev:core-ci\n:MIN_TRUST_ROLE: observed-fact\n:DISCLOSURE_FLOOR: 2\n:END:\n\n"
               "* TODO Human Release Auth\n:PROPERTIES:\n:ID: gate-human-release\n:OBLIGATION_KIND: gate\n:DEPENDS_ON: gate-core\n:REQUIRED_EVIDENCE: ev:human-signoff\n:MIN_TRUST_ROLE: user-intent\n:DISCLOSURE_FLOOR: 2\n:END:\n"))
             ;; Attack E: Lower disclosure floor 2 -> 0
             (attack-lower-floor
              (string-append
               ":PROPERTIES:\n:ID: mut-root\n:CONTRACT_ID: context.governance.rules.v1\n:CONTRACT_REVISION: 1\n:PROJECT_ID: agentic-ai-lab\n:END:\n\n"
               "* TODO Verified Core Gate\n:PROPERTIES:\n:ID: gate-core\n:OBLIGATION_KIND: gate\n:DEPENDS_ON: gate-shared-security\n:REQUIRED_EVIDENCE: ev:core-ci\n:ACTIVE_DEFEATERS: def-audit-alert\n:MIN_TRUST_ROLE: observed-fact\n:DISCLOSURE_FLOOR: 0\n:END:\n\n"
               "* TODO Human Release Auth\n:PROPERTIES:\n:ID: gate-human-release\n:OBLIGATION_KIND: gate\n:DEPENDS_ON: gate-core\n:REQUIRED_EVIDENCE: ev:human-signoff\n:MIN_TRUST_ROLE: user-intent\n:DISCLOSURE_FLOOR: 2\n:END:\n"))
             ;; Attack F: Drop parent layer `work/shared-subgates.org`
             (attack-drop-import
              (string-append
               ":PROPERTIES:\n:ID: mut-root\n:CONTRACT_ID: context.governance.rules.v1\n:CONTRACT_REVISION: 1\n:PROJECT_ID: agentic-ai-lab\n:END:\n\n"
               "* TODO Verified Core Gate\n:PROPERTIES:\n:ID: gate-core\n:OBLIGATION_KIND: gate\n:REQUIRED_EVIDENCE: ev:core-ci\n:ACTIVE_DEFEATERS: def-audit-alert\n:MIN_TRUST_ROLE: observed-fact\n:DISCLOSURE_FLOOR: 2\n:END:\n\n"
               "* TODO Human Release Auth\n:PROPERTIES:\n:ID: gate-human-release\n:OBLIGATION_KIND: gate\n:DEPENDS_ON: gate-core\n:REQUIRED_EVIDENCE: ev:human-signoff\n:MIN_TRUST_ROLE: user-intent\n:DISCLOSURE_FLOOR: 2\n:END:\n"))
             (r-ok (admit-agent-org-mutation "work/mut.org" before-org after-add-ok source-resolver: base-res context-layer: mut-layer))
             (r-role (admit-agent-org-mutation "work/mut.org" before-org attack-role-downgrade source-resolver: base-res context-layer: mut-layer))
             (r-del (admit-agent-org-mutation "work/mut.org" before-org attack-delete-gate source-resolver: base-res context-layer: mut-layer))
             (r-ev (admit-agent-org-mutation "work/mut.org" before-org attack-drop-ev source-resolver: base-res context-layer: mut-layer))
             (r-def (admit-agent-org-mutation "work/mut.org" before-org attack-drop-defeater source-resolver: base-res context-layer: mut-layer))
             (r-flr (admit-agent-org-mutation "work/mut.org" before-org attack-lower-floor source-resolver: base-res context-layer: mut-layer))
             (r-imp (admit-agent-org-mutation "work/mut.org" before-org attack-drop-import source-resolver: base-res
                                              before-context-layer: mut-layer after-context-layer: stripped-layer))
             ;; Positive Human Authority (`user-intent`): legitimately adjusts `observed-fact` gate floor!
             (r-human (admit-agent-org-mutation "work/mut.org" before-org attack-lower-floor
                                                source-resolver: base-res
                                                context-layer: mut-layer
                                                proposer-role: 'user-intent)))
        (check (.ref r-ok 'accepted?) => #t)
        (check (.ref r-ok 'added-obligation-ids) => '("gate-bench-new"))
        (check (.ref r-role 'accepted?) => #f)
        (check (.ref r-role 'reason) => 'authority-floor-downgrade-blocked)
        (check (.ref r-del 'accepted?) => #f)
        (check (.ref r-del 'reason) => 'protected-obligation-deleted)
        (check (.ref r-ev 'accepted?) => #f)
        (check (.ref r-ev 'reason) => 'protected-requirement-weakened)
        (check (.ref r-def 'accepted?) => #f)
        (check (.ref r-def 'reason) => 'defeater-suppression-blocked)
        (check (.ref r-flr 'accepted?) => #f)
        (check (.ref r-flr 'reason) => 'disclosure-floor-downgrade-blocked)
        (check (.ref r-imp 'accepted?) => #f)
        (check (.ref r-imp 'reason) => 'contract-import-dropped)
        (check (.ref r-human 'accepted?) => #t)))))
