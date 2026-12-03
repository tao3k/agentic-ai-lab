;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later
(import (only-in :std/misc/process run-process)
        (only-in :clan/poo/object .get .call)
        (only-in :std/source this-source-file)
        (only-in :tao3k/yuanxu/module-system/source/directory module-directory-context)
        (only-in :tao3k/yuanxu/module-system/building/test-projection admit-module-test-layout!)
        (only-in "../../init.ss" tao3k/agentic-ai-lab.init.exports))
(export main default-test-files admit-lab-test-layout!)

(def (admit-lab-test-layout!)
  (def init (path-normalize (path-expand "../../init.ss" (path-directory (this-source-file)))))
  (def context
    (module-directory-context init
      (lambda (_) (error "test roster must leave publications cold"))
      publication-prepares-source?: #t))
  (def tests
    (.call (.get tao3k/agentic-ai-lab.init.exports tests qualification)
      .select (.get context loader-roots)))
  (def files (.get tests spec))
  ((.get tests admit-current))
  (admit-module-test-layout! context files
    require-owner-tests?: #t
    independent-directories:
    '("contribution" "fixtures" "harness" "integration" "library" "model-study"
      "module-system-poo-performance-test-support" "performance" "qualification"
      "research" "scenarios" "support")))

(def (default-test-files)
  (def root (path-normalize (current-directory)))
  (def (local-path file)
    (unless (string-prefix? root file)
      (error "Loader published a test outside Lab" file))
    (substring file (string-length root) (string-length file)))
  (def (directory-tests dir)
    (map (lambda (name) (string-append dir "/" name))
         (filter (cut string-suffix? "-test.ss" <>) (directory-files dir))))
  (def (grouped-tests dir)
    (foldr append '()
      (map (lambda (group) (directory-tests (path-expand group dir)))
           (list-sort string<? (directory-files dir)))))
  (append (list-sort string<? (map local-path (admit-lab-test-layout!)))
          (list-sort string<? (map local-path (grouped-tests (path-expand "t/library" root))))
          (list-sort string<? (map local-path (grouped-tests (path-expand "t/integration/lab" root))))
          (list-sort string<? (directory-tests "t/integration/nix"))
          (list-sort string<? (directory-tests "t/integration/testing"))))

(def (independent-test? file)
  (member file '("t/library/session/session-independent-test.ss"
                 "t/yanxu/modules/services/opentofu/deployment-test.ss"
                 "t/yanxu/modules/services/opentofu/publication-test.ss"
                 "t/yanxu/modules/services/opentofu/selected-graph-test.ss")))

(def (test-batches files)
  ;; Gerbil imports the entire batch before running its Harness.
  ;; Singleton `t/yanxu/modules/*/module-test.ss` publication checks share the
  ;; same `Lab` init facade; group them in bounded batches of 11 so `test-root`
  ;; does not pay cold `init` projection 20+ times for one-line assertions.
  ;; Similarly compact tiny `t/library/*` suites into batches of 8.
  (def dir-counts (make-hash-table))
  (for-each (lambda (file)
              (def dir (path-directory file))
              (hash-put! dir-counts dir (1+ (hash-ref dir-counts dir 0))))
            files)
  (def (singleton-module-publication-test? file)
    (and (string-prefix? "t/yanxu/modules/" file)
         (string-suffix? "/module-test.ss" file)
         (= (hash-ref dir-counts (path-directory file) 0) 1)))
  (def (library-compact-test? file)
    (and (string-prefix? "t/library/" file)
         (not (independent-test? file))))
  (def (chunk-n limit xs)
    (let loop ((rem xs) (acc '()))
      (if (null? rem)
        (reverse acc)
        (let take ((n 0) (r rem) (chunk '()))
          (if (or (= n limit) (null? r))
            (loop r (cons (reverse chunk) acc))
            (take (1+ n) (cdr r) (cons (car r) chunk)))))))
  (def smoke-files (filter singleton-module-publication-test? files))
  (def library-files (filter library-compact-test? files))
  (def regular-files
    (filter (lambda (f)
              (and (not (singleton-module-publication-test? f))
                   (not (library-compact-test? f))))
            files))
  (append
    (chunk-n 11 smoke-files)
    (let loop ((remaining regular-files) (batch '()) (size 0) (batches '()))
      (match remaining
        ([] (reverse (if (null? batch) batches (cons (reverse batch) batches))))
        ([file . rest]
         (cond
           ((independent-test? file)
            (loop rest '() 0 (cons [file] (if (null? batch) batches (cons (reverse batch) batches)))))
           ((and (pair? batch)
                 (or (= size (if (or (string-contains file "/opentofu/")
                                     (string-contains file "/nix/")
                                     (string-contains file "/aws/"))
                               2
                               8))
                     (not (equal? (path-directory file) (path-directory (car batch))))))
            (loop remaining '() 0 (cons (reverse batch) batches)))
           (else
            (loop rest (cons file batch) (1+ size) batches))))))
    (chunk-n 8 library-files)))

(def (parse-heap-mb text)
  (and (string? text)
       (let* ((len (string-length text)))
         (and (> len 0)
              (let ((last (string-ref text (- len 1))))
                (cond
                  ((or (char=? last #\G) (char=? last #\g))
                   (let (n (string->number (substring text 0 (- len 1))))
                     (and (number? n) (> n 0) (inexact->exact (floor (* n 1024))))))
                  ((or (char=? last #\M) (char=? last #\m))
                   (let (n (string->number (substring text 0 (- len 1))))
                     (and (number? n) (> n 0) (inexact->exact (floor n)))))
                  (else
                   (let (n (string->number text))
                     (and (number? n) (> n 0) (inexact->exact (floor n)))))))))))

(def (scheduled-worker-count)
  ;; Default strictly serial (1 worker) unless an explicit aggregate memory
  ;; budget is provided, guaranteeing workers * per-process-heap <= budget.
  (def aggregate-mb (parse-heap-mb (getenv "LAB_TEST_AGGREGATE_MAX_HEAP_MB" #f)))
  (def process-mb (or (parse-heap-mb (getenv "GERBIL_TEST_MAX_HEAP" "2G")) 2048))
  (if (and aggregate-mb (> aggregate-mb 0) (> process-mb 0))
    (max 1 (min 4 (quotient aggregate-mb process-mb)))
    1))

(def (serial-only-batch? files)
  (ormap (lambda (file)
           (or (independent-test? file)
               (string-contains file "/opentofu/")
               (string-contains file "/nix/")
               (string-contains file "/aws/")
               (string-contains file "opentofu")
               (string-contains file "module-object-practice-test.ss")
               (string-contains file "yuanxu-context-memory-downstream-test.ss")
               (string-contains file "yuanxu-package-integration-test.ss")))
         files))

(def (run-batch vm file-budget files (output-lock #f))
  (def buffered? (and output-lock #t))
  (def out (if buffered? (open-output-string) (current-output-port)))
  (def (emit . parts)
    (for-each (lambda (p) (display p out)) parts)
    (newline out)
    (unless buffered? (force-output out)))
  (emit "LAB-TEST-BATCH " (string-join files " "))
  (def test-command ["gerbil" vm "test" . files])
  (def command
    (if (and (independent-test? (car files))
             (not (cond-expand
                    (darwin (equal? (getenv "LAB_MACOS_QUALIFICATION_TIMING" #f) "1"))
                    (else #f))))
      ["timeout" "--foreground" "--signal=TERM" "--kill-after=5s" file-budget . test-command]
      test-command))
  (def expected (filter (cut string-suffix? "-test.ss" <>) files))
  (def harness-receipt (string-append "HARNESS-OK " (object->string files)))
  (def status #f)
  (def module-ok? #f)
  (def harness-ok? #f)
  (def final-ok? #f)
  (def failed? #f)
  (run-process command stdin-redirection: #f stderr-redirection: #t
    check-status: (lambda (result _) (set! status result))
    coprocess:
    (lambda (port)
      (let next ((line (read-line port)))
        (unless (eof-object? line)
          (emit line)
          (cond
            ((string-prefix? "MODULE-OK " line)
             (set! module-ok? #t)
             (set! expected (filter (lambda (file) (not (string=? line (string-append "MODULE-OK " file)))) expected)))
            ((string=? harness-receipt line) (set! harness-ok? #t))
            ((and harness-ok? (string=? line "OK")) (set! final-ok? #t))
            ((or (ormap (lambda (marker) (string-prefix? marker line))
                        '("ERROR CASE" "ERROR CHECK" "ERROR HARNESS" "ERROR MODULE"))
                 (string-contains line "Heap overflow")
                 (string-contains line "Stack overflow"))
             (set! failed? #t)))
          (next (read-line port))))))
  (def ok? (and (eqv? status 0) module-ok? harness-ok? final-ok? (null? expected) (not failed?)))
  (unless ok?
    (emit "LAB-TEST-BATCH-FAILED status=" status " missing-module-receipts=" expected))
  (when buffered?
    (mutex-lock! output-lock)
    (dynamic-wind void
      (lambda ()
        (display (get-output-string out))
        (force-output))
      (lambda () (mutex-unlock! output-lock))))
  ok?)

(def (main vm file-budget . paths)
  (def files (if (null? paths) (default-test-files) paths))
  (def batches (test-batches files))
  (def workers (scheduled-worker-count))
  (def failed? #f)
  (if (or (<= workers 1) (<= (length batches) 1))
    (for-each (lambda (batch)
                (unless (run-batch vm file-budget batch #f) (set! failed? #t)))
              batches)
    (let* ((serial-batches (filter serial-only-batch? batches))
           (parallel-batches (filter (lambda (b) (not (serial-only-batch? b))) batches))
           (queue parallel-batches)
           (queue-lock (make-mutex 'lab-test-queue))
           (output-lock (make-mutex 'lab-test-output))
           (fail-lock (make-mutex 'lab-test-fail)))
      (displayln "LAB-TEST-SCHEDULER workers=" workers
                 " parallel-batches=" (length parallel-batches)
                 " serial-batches=" (length serial-batches))
      (force-output)
      ;; Run bounded parallel batches under the aggregate heap budget first.
      (let ((threads
             (let loop ((i 0) (acc '()))
               (if (= i workers)
                 (reverse acc)
                 (loop (1+ i)
                       (cons
                         (thread-start!
                           (make-thread
                             (lambda ()
                               (let next ()
                                 (def item #f)
                                 (mutex-lock! queue-lock)
                                 (when (pair? queue)
                                   (set! item (car queue))
                                   (set! queue (cdr queue)))
                                 (mutex-unlock! queue-lock)
                                 (when item
                                   (unless (run-batch vm file-budget item output-lock)
                                     (mutex-lock! fail-lock)
                                     (set! failed? #t)
                                     (mutex-unlock! fail-lock))
                                   (next))))))
                         acc))))))
        (for-each thread-join! threads))
      ;; Run independent, Nix, OpenTofu, and AWS batches strictly serially.
      (for-each (lambda (batch)
                  (unless (run-batch vm file-budget batch #f) (set! failed? #t)))
                serial-batches)))
  (when failed? (exit 1)))
