;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Repository-owned CI gate helpers in pure Gerbil Scheme (stdlib-only,
;;; zero regex, zero external package dependencies).
;;; Both local `just ci-*` recipes and `.github/workflows/ci.yml` call this
;;; module so receipt verification, downstream qualification, and dynamic
;;; Lean proof discovery share one authoritative Scheme implementation.

(import (only-in :std/list/list any filter filter-map)
        (only-in :std/misc/ports read-all-as-string)
        (only-in :std/misc/process run-process run-process/batch)
        (only-in :std/source this-source-file)
        (only-in :std/string/misc string-trim string-prefix? string-suffix? string-contains))

(export +forbidden-test-markers+
        +downstream-suites+
        +downstream-receipt-markers+
        camel->kebab
        verify-focused-log-text
        verify-downstream-log-text
        discover-lean-matrix
        lean-matrix->json
        main)

(def +repo-root+
  (path-normalize (path-expand "../.." (path-directory (this-source-file)))))

(def +lean-lakefile+
  (path-expand "packages/proofs/lean/lakefile.lean" +repo-root+))

(def +forbidden-test-markers+
  '("ERROR CASE"
    "ERROR CHECK"
    "ERROR HARNESS"
    "Heap overflow"
    "Stack overflow"))

(def +downstream-suites+
  '(("context-memory" . "t/integration/lab/dependencies/yuanxu-context-memory-downstream-test.ss")
    ("governance"     . "t/integration/lab/dependencies/yuanxu-governance-downstream-test.ss")
    ("deployment"     . "t/yanxu/modules/services/opentofu/deployment-test.ss")))

(def +downstream-receipt-markers+
  '(("governance" .
     ("LAB-GOVERNANCE-PRODUCT-USE-OK"
      "profile=governance roots=1 selected-tests=1 cold=A/B hot=0 clean-isolation=ok"))
    ("deployment" .
     ("LAB-DEPLOYMENT-PRODUCT-USE-OK"
      "profile=deployment roots=1 owners=4 discovered-tests=3 lab-tests=1 runtime-qualification=1 cold=A/B hot=0 clean-isolation=ok"))
    ("context-memory" .
     ("LAB-CONTEXT-USE-OK mode=base"
      "LAB-CONTEXT-USE-OK mode=enabled"
      "LAB-CONTEXT-USE-OK mode=withdrawn"
      "LAB-CONTEXT-REFUSAL-OK owner=ai-agentic-context feature=memory"
      "LAB-CONTEXT-MEMORY-DOWNSTREAM-OK"
      "hot=0 clean-isolation=ok scopes-during-build=0"))))

(def (split-lines-lf (text : :string)) => :list
  (map (lambda (ln)
         (let ((n (string-length ln)))
           (if (and (> n 0) (char=? (string-ref ln (- n 1)) #\return))
             (substring ln 0 (- n 1))
             ln)))
       (string-split text #\newline)))

(def (digit-char? c) => :boolean
  (and (char>=? c #\0) (char<=? c #\9)))

(def (alnum-char? c) => :boolean
  (or (char-alphabetic? c) (digit-char? c)))

(def (camel->kebab (name : :string)) => :string
  (let ((out (open-output-string))
        (n (string-length name)))
    (let loop ((i 0))
      (if (>= i n)
        (get-output-string out)
        (let ((c (string-ref name i)))
          (when (and (> i 0) (char-upper-case? c))
            (write-char #\- out))
          (write-char (char-downcase c) out)
          (loop (+ i 1)))))))

(def (line-is-final-ok? (ln : :string)) => :boolean
  (string=? (string-trim ln) "OK"))

(def (verify-focused-log-text (text : :string) (extra-markers : :list := '()))
  (let* ((required (append '("MODULE-OK" "HARNESS-OK") extra-markers))
         (missing (filter (lambda (m) (not (string-contains text m))) required))
         (present-bad (filter (lambda (m) (string-contains text m)) +forbidden-test-markers+))
         (lines (split-lines-lf text)))
    (when (pair? missing)
      (error (string-append "missing required receipt markers: " (string-join missing ", "))))
    (when (pair? present-bad)
      (error (string-append "forbidden test error markers present: " (string-join present-bad ", "))))
    (unless (any line-is-final-ok? lines)
      (error "missing final OK line"))
    #t))

(def (deployment-target-line-valid? (ln : :string) (suffix-marker : :string)) => :boolean
  (let ((trimmed (string-trim ln))
        (prefix "LAB-DEPLOYMENT-DOWNSTREAM-OK targets="))
    (and (string-prefix? prefix trimmed)
         (let* ((rest (substring trimmed (string-length prefix) (string-length trimmed)))
                (sp (string-contains rest " ")))
           (and sp (> sp 0)
                (let* ((num-str (substring rest 0 sp))
                       (tail (substring rest (+ sp 1) (string-length rest)))
                       (n (string->number num-str)))
                  (and (integer? n) (> n 0)
                       (not (char=? (string-ref num-str 0) #\0))
                       (string=? tail suffix-marker))))))))

(def (verify-downstream-log-text (category : :string) (text : :string))
  (let ((entry (assoc category +downstream-receipt-markers+)))
    (unless entry
      (error "unknown downstream category" category))
    (let ((markers (cdr entry)))
      (verify-focused-log-text text markers)
      (when (string=? category "deployment")
        (let ((suffix-marker (cadr markers)))
          (unless (any (lambda (ln) (deployment-target-line-valid? ln suffix-marker))
                       (split-lines-lf text))
            (error "deployment downstream target receipt is missing"))))
      #t)))

;; Parse `lean_lib AgenticAILab(Module|Scenario)(<Stem>)Proof where` without regex
(def (parse-lean-lib-target (ln : :string))
  (let* ((trimmed (string-trim ln))
         (tokens (filter (lambda (s) (not (string-empty? s)))
                         (string-split trimmed #\space))))
    (and (>= (length tokens) 3)
         (string=? (car tokens) "lean_lib")
         (string=? (caddr tokens) "where")
         (let ((target (cadr tokens)))
           (and (string-suffix? "Proof" target)
                (let ((kind-and-stem
                       (cond
                         ((string-prefix? "AgenticAILabModule" target)
                          (cons "Module"
                                (substring target (string-length "AgenticAILabModule")
                                           (- (string-length target) (string-length "Proof")))))
                         ((string-prefix? "AgenticAILabScenario" target)
                          (cons "Scenario"
                                (substring target (string-length "AgenticAILabScenario")
                                           (- (string-length target) (string-length "Proof")))))
                         (else #f))))
                  (and kind-and-stem
                       (let ((kind (car kind-and-stem))
                             (stem (cdr kind-and-stem)))
                         (and (> (string-length stem) 0)
                              (andmap alnum-char? (string->list stem))
                              (let* ((base (camel->kebab stem))
                                     (owner (if (string=? kind "Scenario")
                                              (string-append base "-scenario")
                                              base))
                                     (ffi? (string=? target "AgenticAILabModuleGovernanceProof")))
                                (list owner target ffi?)))))))))))

(def (discover-lean-matrix (lakefile : :string := +lean-lakefile+)) => :list
  (let* ((text (call-with-input-file lakefile read-all-as-string))
         (entries (filter-map parse-lean-lib-target (split-lines-lf text))))
    (when (null? entries)
      (error "no Lean module/scenario targets discovered" lakefile))
    entries))

(def (json-quote-str (s : :string)) => :string
  (let ((out (open-output-string)))
    (write-char #\" out)
    (for-each
     (lambda (c)
       (cond
         ((char=? c #\") (display "\\\"" out))
         ((char=? c #\\) (display "\\\\" out))
         ((char=? c #\newline) (display "\\n" out))
         (else (write-char c out))))
     (string->list s))
    (write-char #\" out)
    (get-output-string out)))

(def (lean-matrix->json (entries : :list)) => :string
  (string-append
    "{\"include\":["
    (string-join
      (map (lambda (e)
             (string-append "{\"owner\":" (json-quote-str (car e))
                            ",\"target\":" (json-quote-str (cadr e))
                            ",\"ffi\":" (if (caddr e) "true" "false") "}"))
           entries)
      ",")
    "]}"))

(def (exit-code<-status (st : :fixnum)) => :fixnum
  (if (= (bitwise-and st 127) 0)
    (arithmetic-shift st -8)
    (+ 128 (bitwise-and st 127))))

(def (run-and-tee! (cmd : :list) (log-path : :string) (extra-env : :list := '())) => :fixnum
  (create-directory* (path-directory log-path))
  (let* ((proc (open-process
                 (append (list path: (car cmd)
                               arguments: (cdr cmd)
                               directory: +repo-root+
                               stdin-redirection: #f
                               stdout-redirection: #t
                               stderr-redirection: #t)
                         (if (pair? extra-env) (list environment: extra-env) '()))))
         (log-out (open-output-file log-path)))
    (let loop ()
      (let ((line (read-line proc)))
        (unless (eof-object? line)
          (displayln line)
          (force-output)
          (display line log-out)
          (newline log-out)
          (loop))))
    (close-output-port log-out)
    (let ((st (process-status proc)))
      (close-port proc)
      (exit-code<-status st))))

(def (run-qualify-downstreams! (log-dir : :string)) => :fixnum
  (run-process/batch '("gerbil" "env" "gerbil" "pkg" "build" "github.com/tao3k/agentic-ai-lab")
                     directory: +repo-root+)
  (run-process/batch '("gerbil" "env" "just" "clean")
                     directory: +repo-root+)
  (unless (getenv "LAB_TEST_FILE_BUDGET" #f)
    (setenv "LAB_TEST_FILE_BUDGET" "600s"))
  (let ((status 0))
    (for-each
     (lambda (category)
       (let* ((suite (cdr (assoc category +downstream-suites+)))
              (log-path (path-expand (string-append "lab-" category "-downstream.log") log-dir))
              (code (run-and-tee!
                      (list "/usr/bin/time" "-p" "gerbil" "env" "just" "test-file" suite)
                      log-path)))
         (unless (= code 0)
           (set! status code))))
     '("context-memory" "governance" "deployment"))
    (if (not (= status 0))
      status
      (begin
        (for-each
         (lambda (category)
           (let ((log-path (path-expand (string-append "lab-" category "-downstream.log") log-dir)))
             (verify-downstream-log-text category (call-with-input-file log-path read-all-as-string))))
         '("governance" "deployment" "context-memory"))
        0))))

(def (main . args)
  (when (null? args)
    (error "usage: ci-gates.ss <verify-focused-log|qualify-downstreams|lean-matrix> ..."))
  (let ((cmd (car args))
        (rest (cdr args)))
    (cond
      ((string=? cmd "verify-focused-log")
       (when (null? rest)
         (error "verify-focused-log requires <log-path>"))
       (let ((log-path (car rest)))
         (verify-focused-log-text (call-with-input-file log-path read-all-as-string))))
      ((string=? cmd "qualify-downstreams")
       (let ((log-dir (let loop ((r rest) (d (or (getenv "RUNNER_TEMP" #f) "/tmp")))
                        (cond
                          ((null? r) d)
                          ((and (string=? (car r) "--log-dir") (pair? (cdr r)))
                           (loop (cddr r) (cadr r)))
                          (else (loop (cdr r) d))))))
         (let ((code (run-qualify-downstreams! log-dir)))
           (unless (= code 0) (exit code)))))
      ((string=? cmd "lean-matrix")
       (let ((lf (let loop ((r rest) (p +lean-lakefile+))
                   (cond
                     ((null? r) p)
                     ((and (string=? (car r) "--lakefile") (pair? (cdr r)))
                      (loop (cddr r) (cadr r)))
                     (else (loop (cdr r) p))))))
         (displayln (lean-matrix->json (discover-lean-matrix lf)))))
      (else
       (error "unknown ci-gates command" cmd)))))
