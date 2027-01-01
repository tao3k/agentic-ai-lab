;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Ultra-lightweight (<0.2s startup) parallel coordinator for
;;; `just org-context-audit-docs`.
;;; Imports ZERO Orgize and ZERO `:clan/poo/type`, so all adaptive heap-fenced
;;; compiled `org-doc-audit.o1` shard workers launch immediately at t ~= 0.15s.
;;; Every shard worker still executes the full `json-proto-at` +
;;; `DocGovernanceScope.` + Orgize `parse-org-native-events` + TOCTOU double-read
;;; + symlink/1MiB confinement pipeline.

(import (only-in :clan/poo/support/json json<-string)
        (only-in :std/list/list every filter take)
        (only-in :std/misc/ports read-all-as-string)
        (only-in :std/string/misc string-prefix? string-suffix? string-trim))

(export main)

(def +worker-module-id+
  "tao3k/agentic-ai-lab/dev/durable/org-doc-audit")

(def +aggregate-worker-heap-mb+ 2048)

(def +ignored-dirs+
  '(".git" ".gerbil" ".jj" "node_modules" "target" "_build"))

(def (probe-positive-int cmd args)
  (with-catch
    (lambda (_err) #f)
    (lambda ()
      (let* ((p (open-process (list path: cmd arguments: args
                                    stdout-redirection: #t
                                    stderr-redirection: #t)))
             (out (string-trim (read-all-as-string p)))
             (st (process-status p))
             (n (and (= st 0) (string->number out))))
        (if (and (fixnum? n) (> n 0)) n #f)))))

(def (detect-host-cpus)
  (or (probe-positive-int "sysctl" '("-n" "hw.ncpu"))
      (probe-positive-int "nproc" '())
      1))

(def (count-org-files-under abs-dir)
  (if (not (and (file-exists? abs-dir)
                (eq? (file-info-type (file-info abs-dir #f)) 'directory)))
    0
    (let loop ((rest (directory-files abs-dir)) (acc 0))
      (if (null? rest)
        acc
        (let* ((name (car rest))
               (full (path-expand name abs-dir)))
          (if (or (string-prefix? "." name) (member name +ignored-dirs+))
            (loop (cdr rest) acc)
            (let ((k (file-info-type (file-info full #f))))
              (cond
                ((eq? k 'directory)
                 (loop (cdr rest) (+ acc (count-org-files-under full))))
                ((and (eq? k 'regular) (string-suffix? ".org" name))
                 (loop (cdr rest) (+ acc 1)))
                (else (loop (cdr rest) acc))))))))))

(def (estimate-org-doc-count norm-ws)
  (let ((cfg-path (path-expand "user-interface/profiles/document/document.json" norm-ws)))
    (if (not (file-exists? cfg-path))
      0
      (let* ((raw (json<-string (call-with-input-file cfg-path read-all-as-string)))
             (repos (and (hash-table? raw) (hash-get raw "repos"))))
        (if (not (hash-table? repos))
          0
          (let ((total 0))
            (hash-for-each
             (lambda (_k v)
               (when (hash-table? v)
                 (let ((roots (hash-get v "roots")))
                   (when (list? roots)
                     (for-each
                      (lambda (r)
                        (when (string? r)
                          (set! total (+ total (count-org-files-under (path-expand r norm-ws))))))
                      roots)))))
             repos)
            total))))))

(def (adaptive-worker-count ncpu est-docs)
  (if (or (<= ncpu 1) (< est-docs 240))
    1
    (let* ((by-work (max 2 (quotient (+ est-docs 199) 200)))
           ;; Cap at ncpu; scale smoothly with workload without hardcoding cores.
           (w (min ncpu by-work)))
      (max 1 w))))

(def (compiled-worker-present? norm-ws)
  (let ((gp (or (getenv "GERBIL_PATH" #f)
                (path-expand ".gerbil" norm-ws))))
    (file-exists? (path-expand (string-append "lib/" +worker-module-id+ ".o1") gp))))

(def (spawn-shard-worker norm-ws shard-idx shard-count per-worker-mb)
  (let* ((heap-opt (string-append "-:m" (number->string per-worker-mb)
                                  "M,h" (number->string per-worker-mb) "M"))
         (expr (string-append
                "(begin (load-module " (object->string +worker-module-id+) ") "
                "(apply " +worker-module-id+ "#main "
                "(list \"--shard\" " (object->string norm-ws) " "
                (object->string (number->string shard-idx)) " "
                (object->string (number->string shard-count)) ")) "
                "(exit 0))")))
    (open-process (list path: "gxi"
                        arguments: (list heap-opt "-e" expr)
                        stdout-redirection: #t
                        stderr-redirection: #f))))

(def (compute-rule-breakdown rows)
  (let ((counts (make-hash-table)))
    (for-each
     (lambda (r)
       (for-each
        (lambda (d)
          (let ((rid (hash-ref d "rule-id")))
            (hash-put! counts rid (+ 1 (or (hash-get counts rid) 0)))))
        (hash-ref r "diagnostics" '())))
     rows)
    (list-sort (lambda (a b)
                 (if (= (cdr a) (cdr b))
                   (string<? (car a) (car b))
                   (> (cdr a) (cdr b))))
               (hash->list counts))))

(def (sample-violating-rows rows rule-id (limit 30))
  (let ((matches
         (filter
          (lambda (r)
            (let loop ((ds (hash-ref r "diagnostics" '())))
              (cond
                ((null? ds) #f)
                ((string=? (hash-ref (car ds) "rule-id") rule-id) #t)
                (else (loop (cdr ds))))))
          rows)))
    (let ((shown (if (> (length matches) limit) (take matches limit) matches)))
      (values (length matches)
              (map (lambda (r)
                     (let* ((ds (filter (lambda (d) (string=? (hash-ref d "rule-id") rule-id))
                                        (hash-ref r "diagnostics" '())))
                            (subjects (filter string? (map (lambda (d) (hash-ref d "subject" #f)) ds))))
                       (cons (hash-ref r "rel-path") subjects)))
                   shown)))))

(def (print-repo-summary repo-key rmeta rows)
  (let* ((total (length rows))
         (clean (length (filter (lambda (r) (hash-ref r "clean" #f)) rows)))
         (violating (- total clean))
         (errs (foldl (lambda (r acc) (+ acc (hash-ref r "error-count" 0))) 0 rows))
         (warns (foldl (lambda (r acc) (+ acc (hash-ref r "warning-count" 0))) 0 rows))
         (passed? (every (lambda (r) (if (hash-ref r "passed" #f) #t #f)) rows))
         (breakdown (compute-rule-breakdown rows)))
    (displayln "=== REPO: " repo-key
               " (owner=" (hash-ref rmeta "owner-repo")
               " mode=" (hash-ref rmeta "mode")
               " passed=" passed? ") ===")
    (displayln "  roots: " (hash-ref rmeta "roots"))
    (displayln "  total=" total
               " clean=" clean
               " violating=" violating
               " errors=" errs
               " warnings=" warns)
    (displayln "  rule-breakdown:")
    (for-each
     (lambda (pair)
       (displayln "    - " (car pair) ": " (cdr pair)))
     breakdown)
    (for-each
     (lambda (focus-suffix)
       (let* ((rid (if (string-prefix? "org." focus-suffix)
                     focus-suffix
                     (string-append repo-key "." focus-suffix))))
         (let-values (((cnt samples) (sample-violating-rows rows rid 30)))
           (when (> cnt 0)
             (displayln "  samples[" rid "] (" (length samples) "/" cnt "):")
             (for-each
              (lambda (entry)
                (displayln "    * " (car entry)
                           (if (pair? (cdr entry))
                             (string-append " -> " (string-join (cdr entry) ", "))
                             "")))
              samples)))))
     '("term-isolation" "link-confinement" "duplicate-spec"
       "org.parse-error" "org.workspace-symlink" "org.file-too-large"))))

(def (run-parallel norm-ws workers)
  (let* ((per-worker-mb (max 128 (quotient +aggregate-worker-heap-mb+ workers)))
         (procs
          (let loop ((i 0) (acc '()))
            (if (>= i workers)
              (reverse acc)
              (loop (+ i 1)
                    (cons (cons i (spawn-shard-worker norm-ws i workers per-worker-mb)) acc)))))
         (meta #f)
         (all-rows '()))
    (for-each
     (lambda (pair)
       (let* ((shard-idx (car pair))
              (p (cdr pair))
              (out (read-all-as-string p))
              (st (process-status p)))
         (unless (= st 0)
           (error "org-doc-audit shard worker failed" shard-idx st))
         (let ((payload (json<-string (string-trim out))))
           (unless (and (hash-table? payload)
                        (hash-table? (hash-get payload "meta"))
                        (list? (hash-get payload "rows")))
             (error "org-doc-audit shard worker emitted invalid JSON payload" shard-idx))
           (when (not meta)
             (set! meta (hash-get payload "meta")))
           (for-each
            (lambda (row) (set! all-rows (cons row all-rows)))
            (hash-get payload "rows")))))
     procs)
    (let* ((sorted (list-sort (lambda (a b) (< (hash-ref a "idx") (hash-ref b "idx"))) all-rows))
           (repo-order (hash-ref meta "repo-order"))
           (repo-metas (hash-ref meta "repos"))
           (by-repo (make-hash-table)))
      (for-each (lambda (rk) (hash-put! by-repo rk '())) repo-order)
      (for-each
       (lambda (row)
         (let ((rk (hash-ref row "repo-key")))
           (hash-put! by-repo rk (cons row (hash-ref by-repo rk '())))))
       sorted)
      (let* ((total (length sorted))
             (clean (length (filter (lambda (r) (hash-ref r "clean" #f)) sorted)))
             (violating (- total clean))
             (passed? (every (lambda (r) (if (hash-ref r "passed" #f) #t #f)) sorted)))
        (displayln "ORG-DOC-AUDIT-START workspace=" (hash-ref meta "workspace-root")
                   " repos=" (map string->symbol repo-order)
                   " total=" total
                   " clean=" clean
                   " violating=" violating
                   " passed=" passed?
                   " action-authority=#f")
        (for-each
         (lambda (rk)
           (print-repo-summary rk (hash-ref repo-metas rk) (reverse (hash-ref by-repo rk '()))))
         repo-order)
        (displayln "ORG-DOC-AUDIT-OK passed=" passed?)
        (unless passed?
          (exit 1))))))

(def (main . args)
  (let* ((serial? (and (pair? args) (string=? (car args) "--serial")))
         (rest (if serial? (cdr args) args))
         (workspace (if (and (pair? rest) (not (string-empty? (car rest))))
                      (car rest)
                      "."))
         (norm-ws (path-normalize workspace))
         (workers (if (and (not serial?) (compiled-worker-present? norm-ws))
                    (adaptive-worker-count (detect-host-cpus) (estimate-org-doc-count norm-ws))
                    1)))
    (if (> workers 1)
      (run-parallel norm-ws workers)
      (begin
        (load-module +worker-module-id+)
        (apply (eval (string->symbol (string-append +worker-module-id+ "#main")))
               (list "--serial" norm-ws))))))
