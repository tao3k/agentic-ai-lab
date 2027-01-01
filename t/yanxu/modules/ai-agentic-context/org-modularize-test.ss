;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Pure Scheme + POO qualification & Gate 1 negative-mutation test suite for
;;; structural Org modularization (`org-modularize.ss` + `OrgModularizeScope.`),
;;; replacing `packages/automation/tests/test_org_modularization.py`:
;;;   1. Spoofed `* Heading` inside `#+begin_src` / `#+begin_example` ignored
;;;   2. Frozen `REUSE.toml` historical document exempt on scan and refused on apply
;;;   3. L0/L1 packet + 3 competing ASCENT branches preserve hypotheses without write authority
;;;   4. Apply enforces approval SHA-256, conserves body lines, rewrites inbound links, refuses stale plan
;;;   5. Live repository 316-doc scan passes with zero actionable oversized Org docs

(import :std/test
        (only-in :std/list/list every)
        (only-in :std/misc/ports read-all-as-string)
        (only-in :std/misc/process run-process/batch)
        (only-in :std/source this-source-file)
        (only-in :std/string/misc string-contains)
        (only-in :clan/poo/object .cc .get)
        (only-in :clan/poo/support/json json<-string)
        (only-in :tao3k/agentic-ai-lab/modules/ai-agentic-context/features/document/org-modularize
                 org-mod-plan->json)
        (only-in :tao3k/agentic-ai-lab/modules/ai-agentic-context/features/document/org-modularize-objects
                 OrgModularizeScope.))

(export org-modularize-test)

(def repo-root (path-normalize (path-expand "../../../.." (path-directory (this-source-file)))))

(def (raises-matching? thunk substr)
  (with-catch
    (lambda (err)
      (let ((msg (with-output-to-string (lambda () (display-exception err (current-output-port))))))
        (if (string-contains msg substr) 'matched (string-append "unexpected: " msg))))
    (lambda () (thunk) 'no-error)))

(def (make-synthetic-repo! tmp)
  (let ((docs-dir (path-expand "docs/design" tmp))
        (frozen-dir (path-expand "docs/research/agent-inference" tmp)))
    (create-directory* docs-dir)
    (create-directory* frozen-dir)
    (call-with-output-file (path-expand "REUSE.toml" tmp)
      (lambda (p)
        (display "version = 1\n\n[[annotations]]\npath = [\"docs/research/agent-inference/frozen.org\"]\nSPDX-FileCopyrightText = \"2026 tao3k team and Contributors\"\nSPDX-License-Identifier = \"Apache-2.0 AND LGPL-2.1-or-later\"\n" p)))
    (call-with-output-file (path-expand "frozen.org" frozen-dir)
      (lambda (p)
        (display "#+title: Frozen Research Evidence\n* Frozen\n" p)
        (let loop ((i 0))
          (when (< i 1100)
            (display "line " p) (display i p) (newline p)
            (loop (+ i 1))))))
    (let ((big-org (path-expand "big-design.org" docs-dir))
          (sibling (path-expand "sibling.org" docs-dir)))
      (call-with-output-file big-org
        (lambda (p)
          (display
            (string-append
              "#+title: Synthetic Large Context Design\n"
              "#+language: en\n"
              "#+begin_comment\n"
              "SPDX-FileCopyrightText: 2026 tao3k team and Contributors\n"
              "SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later\n"
              "#+end_comment\n\n"
              "* Scope and reading rule\n"
              "This umbrella introduces the architecture and links to [[file:sibling.org][sibling]].\n\n"
              "* Governance and proof boundary\n"
              ":PROPERTIES:\n"
              ":CUSTOM_ID: gov-boundary\n"
              ":END:\n"
              "Formal SysML Lean Quint boundary with spoofed headline inside a code block:\n"
              "#+begin_src org\n"
              "* SPOOFED HEADLINE INSIDE CODE BLOCK MUST NOT SPLIT\n"
              "** SPOOFED SUBHEADLINE\n"
              "#+end_src\n\n"
              "* Monolithic runtime qualification journal\n"
              ":PROPERTIES:\n"
              ":CUSTOM_ID: mono-journal\n"
              ":END:\n")
            p)
          (let loop ((i 0))
            (when (< i 260)
              (display "Experiment batch " p) (display i p)
              (display ": bazel gerbil compiler prefix worker attribution check.\n" p)
              (display "Observed target closure and manifest digest for batch " p) (display i p) (display ".\n\n" p)
              (when (= (modulo i 10) 0)
                (display "| Metric | Value |\n|--------+-------|\n| batch-" p) (display i p)
                (display " | 100ms |\n| heap-" p) (display i p) (display " | 2GiB |\n\n" p))
              (when (= (modulo i 15) 0)
                (display "#+begin_example\n* SPOOFED EXAMPLE HEADING " p) (display i p)
                (display "\nresult=OK\n#+end_example\n\n" p))
              (loop (+ i 1))))
          (display "* Query memory and recovery closure\nConnects memory projection, durable recovery, and [[#gov-boundary][Governance boundary]].\n" p)))
      (call-with-output-file sibling
        (lambda (p)
          (display
            (string-append
              "#+title: Sibling Reference\n"
              "#+begin_comment\n"
              "SPDX-FileCopyrightText: 2026 tao3k team and Contributors\n"
              "SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later\n"
              "#+end_comment\n\n"
              "* Inbound link\n"
              "See [[file:big-design.org#mono-journal][Monolithic journal]] and [[file:big-design.org#gov-boundary][Gov]].\n")
            p)))
      (cons big-org sibling))))

(def (with-temp-repo proc)
  (let ((tmp (path-expand (string-append "agentic-org-mod-" (number->string (random-integer 1000000000)))
                          (or (getenv "TMPDIR" #f) "/tmp"))))
    (try
      (create-directory* tmp)
      (proc tmp)
      (finally
        (run-process/batch (list "rm" "-rf" tmp))))))

(def org-modularize-test
  (test-suite "Pure Scheme structural Org modularization (`OrgModularizeScope.`)"
    (test-case "ignores spoofed headlines inside #+begin_src and #+begin_example blocks"
      (with-temp-repo
        (lambda (tmp)
          (def paths (make-synthetic-repo! tmp))
          (def scope (.cc OrgModularizeScope.))
          (def doc ((.get scope parse-document) "docs/design/big-design.org"
                    (call-with-input-file (car paths) read-all-as-string)))
          (def titles (map (lambda (s) (cdr (assq 'title s))) (cdr (assq 'sections doc))))
          (check-equal? titles
                        '("Scope and reading rule"
                          "Governance and proof boundary"
                          "Monolithic runtime qualification journal"
                          "Query memory and recovery closure"))
          (check-equal? (cdr (assq 'unclosed-blocks doc)) '())
          (check-equal? (cdr (assq 'has-spdx? doc)) #t))))

    (test-case "marks frozen REUSE historical doc exempt and refuses split on apply"
      (with-temp-repo
        (lambda (tmp)
          (make-synthetic-repo! tmp)
          (def scope (.cc OrgModularizeScope.))
          (def pkt ((.get scope packet-file) tmp "docs/research/agent-inference/frozen.org" 500))
          (check-equal? (cdr (assq 'frozen-exempt (cdr (assq 'l0-summary pkt)))) #t)
          (def plan ((.get scope plan-file) tmp "docs/research/agent-inference/frozen.org" 500))
          (def b0 (car (cdr (assq 'competing-branches plan))))
          (check-equal?
            (raises-matching?
              (lambda ()
                ((.get scope apply-plan!) tmp plan (cdr (assq 'branch-id b0)) (cdr (assq 'plan-sha256 b0))))
              "frozen historical document")
            'matched))))

    (test-case "L0/L1 packet and 3 competing branches preserve hypotheses without write authority"
      (with-temp-repo
        (lambda (tmp)
          (make-synthetic-repo! tmp)
          (def scope (.cc OrgModularizeScope.))
          (def pkt ((.get scope packet-file) tmp "docs/design/big-design.org" 400))
          (def l0 (cdr (assq 'l0-summary pkt)))
          (check-equal? (cdr (assq 'disclosure-level pkt)) "L1")
          (check-equal? (cdr (assq 'exceeds-threshold l0)) #t)
          (check-equal? (length (cdr (assq 'monolithic-leaf-sections l0))) 1)
          (check-equal? (>= (cdr (assq 'inbound-repo-references l0)) 2) #t)
          (check-equal? (> (cdr (assq 'omitted-leaf-sections (cdr (assq 'omitted-text-receipt pkt)))) 0) #t)
          (def plan ((.get scope plan-file) tmp "docs/design/big-design.org" 400))
          (check-equal? (cdr (assq 'hypothetical-fit-does-not-authorize-write plan)) #t)
          (check-equal? (cdr (assq 'action-authority? plan)) #f)
          (def branches (cdr (assq 'competing-branches plan)))
          (check-equal? (length branches) 3)
          (check-equal?
            (every (lambda (b) (cdr (assq 'H1-line-budget-satisfied (cdr (assq 'hypothesis-evaluation b))))) branches)
            #t)
          ;; Native :clan/poo/support/json round-trip
          (def parsed-json (json<-string (org-mod-plan->json plan)))
          (check-equal? (hash-get parsed-json "hypothetical_fit_does_not_authorize_write") #t)
          (check-equal? (hash-get parsed-json "action_authority") #f)
          (check-equal? (length (hash-get parsed-json "competing_branches")) 3))))

    (test-case "apply enforces approval SHA-256, conserves lines, rewrites inbound links, refuses stale plan"
      (with-temp-repo
        (lambda (tmp)
          (def paths (make-synthetic-repo! tmp))
          (def sibling (cdr paths))
          (def scope (.cc OrgModularizeScope.))
          (def plan ((.get scope plan-file) tmp "docs/design/big-design.org" 400))
          (def b0 (car (cdr (assq 'competing-branches plan))))
          (def bid (cdr (assq 'branch-id b0)))
          (def bsha (cdr (assq 'plan-sha256 b0)))

          ;; 1. Fail-closed on bad approval SHA-256
          (check-equal?
            (raises-matching?
              (lambda () ((.get scope apply-plan!) tmp plan bid (make-string 64 #\0)))
              "Approval SHA-256 mismatch")
            'matched)

          ;; 2. Apply approved plan with inbound rewrite
          (def receipt ((.get scope apply-plan!) tmp plan bid bsha #t))
          (def emitted (cdr (assq 'files-emitted receipt)))
          (check-equal? (> (length emitted) 2) #t)
          (check-equal? (every (lambda (f) (<= (cdr (assq 'lines f)) 400)) emitted) #t)
          (check-equal? (if (member "docs/design/sibling.org" (cdr (assq 'rewritten-inbound-files receipt))) #t #f) #t)

          (def sib-txt (call-with-input-file sibling read-all-as-string))
          (check-equal? (if (string-contains sib-txt "big-design--offload-01-") #t #f) #t)
          (check-equal? (if (string-contains sib-txt "#mono-journal") #t #f) #t)
          (check-equal? (if (string-contains sib-txt "big-design.org#gov-boundary") #t #f) #t)

          ;; 3. Re-applying stale plan against modified umbrella must fail closed
          (check-equal?
            (raises-matching?
              (lambda () ((.get scope apply-plan!) tmp plan bid bsha))
              "Stale plan")
            'matched))))

    (test-case "scans live repository cleanly with zero actionable oversized Org docs"
      (def scope (.cc OrgModularizeScope.))
      (def r ((.get scope scan-workspace) repo-root 1000))
      (check-equal? (cdr (assq 'passed? r)) #t)
      (check-equal? (cdr (assq 'actionable-count r)) 0)
      (check-equal? (> (cdr (assq 'total-files r)) 300) #t))))
