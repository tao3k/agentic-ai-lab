;;; -*- Gerbil -*-
;;; SPDX-FileCopyrightText: 2026 tao3k team and Contributors
;;; SPDX-License-Identifier: Apache-2.0 AND LGPL-2.1-or-later

;;; Heap-fenced CLI entrypoint for multi-repo Org document governance auditing.
;;; Decodes `user-interface/profiles/document/document.json` via `json-proto-at`
;;; + decoupled `DocGovernanceScope.` and emits either a structured human
;;; summary (default / `--serial`) or a deterministic shard JSON payload
;;; (`--shard <workspace> <idx> <count>`) for `org-doc-audit-driver.ss`.

(import (only-in :clan/poo/object .cc .get .ref)
        (only-in :clan/poo/support/json string<-json)
        (only-in :std/list/list filter take)
        (only-in :std/string/misc string-prefix?)
        (only-in :tao3k/yuanxu/modules/json-schema/json-proto json-proto-at)
        (only-in :tao3k/agentic-ai-lab/modules/ai-agentic-context/features/document/types
                 OrgDocGovernanceConfigContract)
        (only-in :tao3k/agentic-ai-lab/modules/ai-agentic-context/features/document/doc-governance-workspace
                 org-doc-collect-repo-entries
                 org-doc-evaluate-confined-entry)
        (only-in :tao3k/agentic-ai-lab/modules/ai-agentic-context/features/document/doc-governance-objects
                 DocGovernanceScope.))

(export main)

(def (diag->json-table d)
  (let ((ht (make-hash-table)))
    (hash-put! ht "rule-id" (.ref d 'rule-id))
    (hash-put! ht "severity" (symbol->string (.ref d 'severity)))
    (hash-put! ht "message" (.ref d 'message))
    (hash-put! ht "fix" (or (.ref d 'fix) ""))
    (hash-put! ht "path" (or (.ref d 'path) ""))
    (hash-put! ht "subject" (or (.ref d 'subject) #f))
    ht))

(def (receipt->json-table idx repo-key r)
  (let ((ht (make-hash-table)))
    (hash-put! ht "idx" idx)
    (hash-put! ht "repo-key" (symbol->string repo-key))
    (hash-put! ht "rel-path" (.ref r 'rel-path))
    (hash-put! ht "owner-repo" (symbol->string (.ref r 'owner-repo)))
    (hash-put! ht "mode" (symbol->string (.ref r 'mode)))
    (hash-put! ht "doc-kind" (.ref r 'doc-kind))
    (hash-put! ht "status" (.ref r 'status))
    (hash-put! ht "passed" (.ref r 'passed?))
    (hash-put! ht "clean" (.ref r 'clean?))
    (hash-put! ht "error-count" (.ref r 'error-count))
    (hash-put! ht "warning-count" (.ref r 'warning-count))
    (hash-put! ht "diagnostics" (map diag->json-table (.ref r 'diagnostics)))
    ht))

(def (collect-all-work-items compiled norm-ws)
  (let* ((order (.ref compiled 'repo-order))
         (contracts (.ref compiled 'contracts))
         (items '())
         (idx 0))
    (for-each
     (lambda (repo-key)
       (let* ((profile (.ref contracts repo-key))
              (entries (org-doc-collect-repo-entries profile norm-ws)))
         (for-each
          (lambda (e)
            (set! items (cons (list idx repo-key profile e) items))
            (set! idx (+ idx 1)))
          entries)))
     order)
    (reverse items)))

;; Deterministic LPT (Longest-Processing-Time) byte-size bin-packing across
;; `shard-count` shards so large Org specs never cluster onto one straggler worker.
(def (select-balanced-shard-items items shard-idx shard-count)
  (let* ((sorted (list-sort
                  (lambda (a b)
                    (let ((sa (cadddr (cadddr a)))
                          (sb (cadddr (cadddr b))))
                      (if (= sa sb)
                        (< (car a) (car b))
                        (> sa sb))))
                  items))
         (loads (make-vector shard-count 0))
         (mine '()))
    (for-each
     (lambda (item)
       (let ((sz (cadddr (cadddr item)))
             (best-s 0)
             (best-load (vector-ref loads 0)))
         (let loop ((s 1))
           (when (< s shard-count)
             (let ((l (vector-ref loads s)))
               (when (< l best-load)
                 (set! best-s s)
                 (set! best-load l)))
             (loop (+ s 1))))
         (vector-set! loads best-s (+ best-load sz))
         (when (= best-s shard-idx)
           (set! mine (cons item mine)))))
     sorted)
    (reverse mine)))

(def (run-shard-worker norm-ws shard-idx shard-count)
  (let* ((cfg (json-proto-at OrgDocGovernanceConfigContract
                             "user-interface/profiles/document/document.json"
                             norm-ws))
         (doc-scope (.cc DocGovernanceScope. 'config cfg))
         (compiled (.ref doc-scope 'compiled))
         (order (.ref compiled 'repo-order))
         (contracts (.ref compiled 'contracts))
         (repos-meta (make-hash-table))
         (meta (make-hash-table))
         (items (collect-all-work-items compiled norm-ws))
         (my-items (select-balanced-shard-items items shard-idx shard-count))
         (rows
          (map (lambda (item)
                 (let* ((idx (car item))
                        (repo-key (cadr item))
                        (profile (caddr item))
                        (entry (cadddr item))
                        (rec (org-doc-evaluate-confined-entry profile entry)))
                   (receipt->json-table idx repo-key rec)))
               my-items))
         (payload (make-hash-table)))
    (for-each
     (lambda (rk)
       (let ((c (.ref contracts rk))
             (rm (make-hash-table)))
         (hash-put! rm "owner-repo" (symbol->string (.ref c 'owner-repo)))
         (hash-put! rm "mode" (symbol->string (.ref c 'mode)))
         (hash-put! rm "roots" (.ref c 'roots))
         (hash-put! repos-meta (symbol->string rk) rm)))
     order)
    (hash-put! meta "workspace-root" norm-ws)
    (hash-put! meta "repo-order" (map symbol->string order))
    (hash-put! meta "repos" repos-meta)
    (hash-put! payload "meta" meta)
    (hash-put! payload "rows" rows)
    (displayln (string<-json payload))))

(def (sample-violating-files repo-receipt rule-id (limit 25))
  (let ((matches
         (filter
          (lambda (r)
            (let loop ((ds (.ref r 'diagnostics)))
              (cond
                ((null? ds) #f)
                ((string=? (.ref (car ds) 'rule-id) rule-id) #t)
                (else (loop (cdr ds))))))
          (.ref repo-receipt 'receipts))))
    (let ((shown (if (> (length matches) limit) (take matches limit) matches)))
      (values (length matches)
              (map (lambda (r)
                     (let* ((ds (filter (lambda (d) (string=? (.ref d 'rule-id) rule-id))
                                        (.ref r 'diagnostics)))
                            (subjects (filter string? (map (lambda (d) (.ref d 'subject)) ds))))
                       (cons (.ref r 'rel-path) subjects)))
                   shown)))))

(def (print-repo-summary repo-key rr)
  (displayln "=== REPO: " repo-key
             " (owner=" (.ref rr 'owner-repo)
             " mode=" (.ref rr 'mode)
             " passed=" (.ref rr 'passed?) ") ===")
  (displayln "  roots: " (.ref rr 'roots))
  (displayln "  total=" (.ref rr 'total-documents)
             " clean=" (.ref rr 'clean-documents)
             " violating=" (.ref rr 'violating-documents)
             " errors=" (.ref rr 'total-errors)
             " warnings=" (.ref rr 'total-warnings))
  (displayln "  rule-breakdown:")
  (for-each
   (lambda (pair)
     (displayln "    - " (car pair) ": " (cdr pair)))
   (.ref rr 'rule-breakdown))
  (for-each
   (lambda (focus-suffix)
     (let* ((rid (if (string-prefix? "org." focus-suffix)
                   focus-suffix
                   (string-append (symbol->string repo-key) "." focus-suffix))))
       (let-values (((total samples) (sample-violating-files rr rid 30)))
         (when (> total 0)
           (displayln "  samples[" rid "] (" (length samples) "/" total "):")
           (for-each
            (lambda (entry)
              (displayln "    * " (car entry)
                         (if (pair? (cdr entry))
                           (string-append " -> " (string-join (cdr entry) ", "))
                           "")))
            samples)))))
   '("term-isolation" "link-confinement" "duplicate-spec"
     "org.parse-error" "org.workspace-symlink" "org.file-too-large")))

(def (main . args)
  (cond
    ((and (>= (length args) 4) (string=? (car args) "--shard"))
     (let ((norm-ws (path-normalize (cadr args)))
           (shard-idx (string->number (caddr args)))
           (shard-count (string->number (cadddr args))))
       (unless (and (fixnum? shard-idx) (fixnum? shard-count) (> shard-count 0)
                    (>= shard-idx 0) (< shard-idx shard-count))
         (error "invalid --shard parameters" args))
       (run-shard-worker norm-ws shard-idx shard-count)))
    (else
     (let* ((serial? (and (pair? args) (string=? (car args) "--serial")))
            (rest (if serial? (cdr args) args))
            (workspace (if (and (pair? rest) (not (string-empty? (car rest))))
                         (car rest)
                         "."))
            (norm-ws (path-normalize workspace))
            (cfg (json-proto-at OrgDocGovernanceConfigContract
                                "user-interface/profiles/document/document.json"
                                norm-ws))
            (doc-scope (.cc DocGovernanceScope. 'config cfg))
            (receipt ((.get doc-scope validate-workspace) workspace)))
       (displayln "ORG-DOC-AUDIT-START workspace=" (.ref receipt 'workspace-root)
                  " repos=" (.ref receipt 'repo-order)
                  " total=" (.ref receipt 'total-documents)
                  " clean=" (.ref receipt 'clean-documents)
                  " violating=" (.ref receipt 'violating-documents)
                  " passed=" (.ref receipt 'passed?)
                  " action-authority=" (.ref receipt 'action-authority?))
       (let ((repo-receipts (.ref receipt 'repo-receipts)))
         (for-each
          (lambda (rk)
            (print-repo-summary rk (.ref repo-receipts rk)))
          (.ref receipt 'repo-order)))
       (displayln "ORG-DOC-AUDIT-OK passed=" (.ref receipt 'passed?))
       (unless (.ref receipt 'passed?)
         (exit 1))))))
